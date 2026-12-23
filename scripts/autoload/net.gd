extends Node
## Network layer. The same script runs on the dedicated server and on every client:
## c_* RPCs go client -> server, s_* RPCs go server -> client.

signal connection_ok
signal connection_failed
signal disconnected
signal auth_result(ok: bool, msg: String)
signal kingdom_result(ok: bool, msg: String)
signal world_init(data: Dictionary)
signal inventory_changed
signal hunger_changed(value: float)
signal node_state(id: int, alive: bool)
signal node_hit(id: int)
signal drop_added(id: int, item: String, n: int, pos: Vector3)
signal drop_removed(id: int)
signal building_added(data: Dictionary)
signal building_updated(data: Dictionary)
signal door_changed(building_id: int, idx: int, state: int)
signal chest_changed(building_id: int)
signal cannon_shot(building_id: int, idx: int, target: Vector3)
signal animals_update(list: Array) # [[id, type, pos, rot, moving, sound], ...]
signal animal_hit(id: int)
signal animal_removed(id: int, killed: bool)
signal player_joined(peer: int, name: String, pos: Vector3)
signal player_left(peer: int)
signal player_state(peer: int, pos: Vector3, rot: float, moving: float, held: String)
signal player_action(peer: int, action: String)
signal toast(key: String, args: Array)
signal health_changed(value: float, hurt: bool)
signal time_changed(t: float, day: int)
signal respawned(pos: Vector3)

const PORT := 24565
## Count this up whenever server and client have to match (new caves, animals, recipes ...).
## The server sends it as the message of a successful login; servers before v3 sent "".
const VERSION := "v5"
const SESSION_PATH := "user://session.cfg"
const ServerLogic := preload("res://scripts/server/server.gd")

var is_server := false
var server: Node

# client state
var username := ""
var logged_in := false
var my_kingdoms: Array = []
var current_pin := ""
var connected_address := "" # the address given to connect_to
var inventory: Array = []
var selected := 0
var chest: Array = [] # slots of the chest that was opened last
var hunger := 100.0
var health := 100.0
var time_of_day := 0.08
var day := 1
var _local_server_pid := -1
var remember_login := true # tests turn this off so they don't replace the player's saved login


func _ready() -> void:
	multiplayer.connected_to_server.connect(func(): connection_ok.emit())
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


# ================================================================ setup

## websocket = true serves WebSocket (TCP) instead of ENet (UDP): needed behind an HTTP
## ingress such as LeoCloud, where clients connect with a ws:// or wss:// address.
func host(port: int = PORT, websocket: bool = false) -> Error:
	var peer: MultiplayerPeer
	var err: Error
	if websocket:
		var ws := WebSocketMultiplayerPeer.new()
		err = ws.create_server(port)
		peer = ws
	else:
		var en := ENetMultiplayerPeer.new()
		err = en.create_server(port, 64)
		peer = en
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	is_server = true
	Engine.max_fps = 30 # the server only ticks 10 times per second
	server = ServerLogic.new()
	server.name = "ServerLogic"
	add_child(server)
	multiplayer.peer_connected.connect(server.on_peer_connected)
	multiplayer.peer_disconnected.connect(server.on_peer_disconnected)
	print("[server] Stick Kingdoms server listening on port %d (%s)" % [port, "WebSocket/TCP" if websocket else "ENet/UDP"])
	return OK


func connect_to(address: String) -> Error:
	close()
	connected_address = address
	var addr := address.strip_edges()
	# an address with a path but no scheme ("host/path" or "//host/path") is a WebSocket
	# server behind HTTPS, e.g. it220215.cloud.htl-leonding.ac.at/stick-kingdoms
	if not "://" in addr and "/" in addr:
		addr = "wss://" + addr.trim_prefix("//")
	# ws://host:port/path or wss://host/path -> WebSocket (e.g. a server on LeoCloud)
	if addr.begins_with("ws://") or addr.begins_with("wss://"):
		var ws := WebSocketMultiplayerPeer.new()
		var ws_err := ws.create_client(addr)
		if ws_err != OK:
			return ws_err
		multiplayer.multiplayer_peer = ws
		return OK
	var host_part := addr
	var port := PORT
	if ":" in host_part:
		port = int(host_part.get_slice(":", 1))
		host_part = host_part.get_slice(":", 0)
	if host_part == "":
		host_part = "127.0.0.1"
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host_part, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	return OK


func is_online() -> bool:
	var p := multiplayer.multiplayer_peer
	return p != null and not (p is OfflineMultiplayerPeer) and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func close() -> void:
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	logged_in = false
	current_pin = ""


## Launches a headless copy of this game as a local server (for playing on this PC / LAN).
func start_local_server() -> bool:
	if _local_server_pid > 0 and OS.is_process_running(_local_server_pid):
		return true
	var args := PackedStringArray(["--headless"])
	if OS.has_feature("editor"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	DirAccess.remove_absolute(_stop_file_path())
	args.append_array(["--", "--server", "--stop-file=" + _stop_file_path()])
	_local_server_pid = OS.create_process(OS.get_executable_path(), args)
	return _local_server_pid > 0


func _stop_file_path() -> String:
	return ProjectSettings.globalize_path("user://stop_server_%d" % OS.get_process_id())


## Asks the local server to save and quit. OS.kill would lose everything since the last
## autosave, so it is only the fallback for a server that doesn't react.
func stop_local_server() -> void:
	if _local_server_pid > 0 and OS.is_process_running(_local_server_pid):
		var f := FileAccess.open(_stop_file_path(), FileAccess.WRITE)
		if f:
			f.close()
			var deadline := Time.get_ticks_msec() + 3000
			while OS.is_process_running(_local_server_pid) and Time.get_ticks_msec() < deadline:
				OS.delay_msec(20)
		if OS.is_process_running(_local_server_pid):
			OS.kill(_local_server_pid)
		DirAccess.remove_absolute(_stop_file_path())
	_local_server_pid = -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		stop_local_server()


func _on_connection_failed() -> void:
	close()
	connection_failed.emit()


func _on_server_disconnected() -> void:
	close()
	disconnected.emit()


# ================================================================ session token (remember login)

func save_session(token: String) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("session", "user", username)
	cfg.set_value("session", "token", token)
	cfg.set_value("session", "server", Settings.server_address)
	cfg.save(SESSION_PATH)


func load_session() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(SESSION_PATH) != OK:
		return {}
	return {"user": cfg.get_value("session", "user", ""), "token": cfg.get_value("session", "token", ""), "server": cfg.get_value("session", "server", "")}


func logout() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SESSION_PATH))
	close()
	username = ""
	my_kingdoms = []


# ================================================================ client -> server

@rpc("any_peer", "call_remote", "reliable")
func c_register(user: String, password: String) -> void:
	if is_server:
		server.register(multiplayer.get_remote_sender_id(), user, password)


@rpc("any_peer", "call_remote", "reliable")
func c_login(user: String, password: String) -> void:
	if is_server:
		server.login(multiplayer.get_remote_sender_id(), user, password)


@rpc("any_peer", "call_remote", "reliable")
func c_token_login(user: String, token: String) -> void:
	if is_server:
		server.token_login(multiplayer.get_remote_sender_id(), user, token)


@rpc("any_peer", "call_remote", "reliable")
func c_create_kingdom() -> void:
	if is_server:
		server.create_kingdom(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func c_join_kingdom(pin: String) -> void:
	if is_server:
		server.join_kingdom(multiplayer.get_remote_sender_id(), pin)


@rpc("any_peer", "call_remote", "reliable")
func c_leave_kingdom() -> void:
	if is_server:
		server.leave_kingdom(multiplayer.get_remote_sender_id())


## moving: 0 standing .. 1 running, -1 sitting on a chair.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func c_state(pos: Vector3, rot: float, moving: float) -> void:
	if is_server:
		server.player_state(multiplayer.get_remote_sender_id(), pos, rot, moving)


@rpc("any_peer", "call_remote", "reliable")
func c_attack(kind: String, id: int) -> void:
	if is_server:
		server.attack(multiplayer.get_remote_sender_id(), kind, id)


@rpc("any_peer", "call_remote", "reliable")
func c_pickup(drop_id: int) -> void:
	if is_server:
		server.pickup(multiplayer.get_remote_sender_id(), drop_id)


@rpc("any_peer", "call_remote", "reliable")
func c_craft(recipe_id: String) -> void:
	if is_server:
		server.craft(multiplayer.get_remote_sender_id(), recipe_id)


@rpc("any_peer", "call_remote", "reliable")
func c_place(slot: int, pos: Vector3, rot: float) -> void:
	if is_server:
		server.place(multiplayer.get_remote_sender_id(), slot, pos, rot)


@rpc("any_peer", "call_remote", "reliable")
func c_cook(building_id: int) -> void:
	if is_server:
		server.cook(multiplayer.get_remote_sender_id(), building_id)


@rpc("any_peer", "call_remote", "reliable")
func c_contribute(building_id: int) -> void:
	if is_server:
		server.contribute(multiplayer.get_remote_sender_id(), building_id)


@rpc("any_peer", "call_remote", "reliable")
func c_door(building_id: int, idx: int) -> void:
	if is_server:
		server.use_door(multiplayer.get_remote_sender_id(), building_id, idx)


@rpc("any_peer", "call_remote", "reliable")
func c_chest_open(building_id: int) -> void:
	if is_server:
		server.open_chest(multiplayer.get_remote_sender_id(), building_id)


@rpc("any_peer", "call_remote", "reliable")
func c_chest_close() -> void:
	if is_server:
		server.close_chest(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func c_chest_move(from: int, to: int) -> void:
	if is_server:
		server.chest_move(multiplayer.get_remote_sender_id(), from, to)


@rpc("any_peer", "call_remote", "reliable")
func c_upgrade(building_id: int, upgrade: String) -> void:
	if is_server:
		server.buy_upgrade(multiplayer.get_remote_sender_id(), building_id, upgrade)


@rpc("any_peer", "call_remote", "reliable")
func c_eat(slot: int) -> void:
	if is_server:
		server.eat(multiplayer.get_remote_sender_id(), slot)


@rpc("any_peer", "call_remote", "reliable")
func c_move_slot(from: int, to: int) -> void:
	if is_server:
		server.move_slot(multiplayer.get_remote_sender_id(), from, to)


@rpc("any_peer", "call_remote", "reliable")
func c_select(slot: int) -> void:
	if is_server:
		server.select_slot(multiplayer.get_remote_sender_id(), slot)


# ================================================================ server -> client

@rpc("authority", "call_remote", "reliable")
func s_auth(ok: bool, msg: String, user: String, token: String, kingdoms: Array) -> void:
	logged_in = ok
	if ok:
		username = user
		my_kingdoms = kingdoms
		if token != "" and remember_login:
			save_session(token)
		if msg != VERSION:
			# would look fine but ores, caves and animals wouldn't match
			close.call_deferred()
			auth_result.emit(false, "ERR_VERSION")
			return
	auth_result.emit(ok, msg)


@rpc("authority", "call_remote", "reliable")
func s_kingdom(ok: bool, msg: String, kingdoms: Array) -> void:
	if ok:
		my_kingdoms = kingdoms
	kingdom_result.emit(ok, msg)


@rpc("authority", "call_remote", "reliable")
func s_world(data: Dictionary) -> void:
	current_pin = data.pin
	inventory = data.me.inv
	selected = data.me.sel
	hunger = data.me.hunger
	health = data.me.hp
	time_of_day = data.time
	day = data.day
	world_init.emit(data)


@rpc("authority", "call_remote", "reliable")
func s_inventory(inv: Array, sel: int) -> void:
	inventory = inv
	selected = sel
	inventory_changed.emit()


@rpc("authority", "call_remote", "unreliable_ordered")
func s_hunger(value: float) -> void:
	hunger = value
	hunger_changed.emit(value)


@rpc("authority", "call_remote", "reliable")
func s_health(value: float) -> void:
	var hurt := value < health - 0.5
	health = value
	health_changed.emit(value, hurt)


@rpc("authority", "call_remote", "reliable")
func s_respawn(pos: Vector3, hp: float) -> void:
	health = hp
	respawned.emit(pos)
	health_changed.emit(hp, false)


@rpc("authority", "call_remote", "reliable")
func s_time(t: float, d: int) -> void:
	time_of_day = t
	day = d
	time_changed.emit(t, d)


@rpc("authority", "call_remote", "reliable")
func s_node(id: int, alive: bool) -> void:
	node_state.emit(id, alive)


@rpc("authority", "call_remote", "unreliable")
func s_node_hit(id: int) -> void:
	node_hit.emit(id)


@rpc("authority", "call_remote", "reliable")
func s_drop_add(id: int, item: String, n: int, pos: Vector3) -> void:
	drop_added.emit(id, item, n, pos)


@rpc("authority", "call_remote", "reliable")
func s_drop_remove(id: int) -> void:
	drop_removed.emit(id)


@rpc("authority", "call_remote", "reliable")
func s_building(data: Dictionary) -> void:
	building_added.emit(data)


@rpc("authority", "call_remote", "reliable")
func s_building_update(data: Dictionary) -> void:
	building_updated.emit(data)


@rpc("authority", "call_remote", "reliable")
func s_door(building_id: int, idx: int, state: int) -> void:
	door_changed.emit(building_id, idx, state)


@rpc("authority", "call_remote", "reliable")
func s_chest(building_id: int, slots: Array) -> void:
	chest = slots
	chest_changed.emit(building_id)


@rpc("authority", "call_remote", "unreliable")
func s_cannon(building_id: int, idx: int, target: Vector3) -> void:
	cannon_shot.emit(building_id, idx, target)


@rpc("authority", "call_remote", "unreliable_ordered")
func s_animals(packed: PackedFloat32Array) -> void:
	var list: Array = []
	for i in range(0, packed.size() - 7, 8):
		list.append([int(packed[i]), int(packed[i + 1]), Vector3(packed[i + 2], packed[i + 3], packed[i + 4]), packed[i + 5], packed[i + 6], int(packed[i + 7])])
	animals_update.emit(list)


@rpc("authority", "call_remote", "unreliable")
func s_animal_hit(id: int) -> void:
	animal_hit.emit(id)


@rpc("authority", "call_remote", "reliable")
func s_animal_removed(id: int, killed: bool) -> void:
	animal_removed.emit(id, killed)


@rpc("authority", "call_remote", "reliable")
func s_player_joined(peer: int, name: String, pos: Vector3) -> void:
	player_joined.emit(peer, name, pos)


@rpc("authority", "call_remote", "reliable")
func s_player_left(peer: int) -> void:
	player_left.emit(peer)


@rpc("authority", "call_remote", "unreliable_ordered")
func s_player_state(peer: int, pos: Vector3, rot: float, moving: float, held: String) -> void:
	player_state.emit(peer, pos, rot, moving, held)


@rpc("authority", "call_remote", "unreliable")
func s_player_action(peer: int, action: String) -> void:
	player_action.emit(peer, action)


@rpc("authority", "call_remote", "reliable")
func s_toast(key: String, args: Array) -> void:
	toast.emit(key, args)


# ================================================================ client helpers

func held_item_id() -> String:
	if selected < 0 or selected >= inventory.size():
		return ""
	var s: Dictionary = inventory[selected]
	return "" if s.is_empty() else String(s.id)
