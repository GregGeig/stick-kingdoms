extends Node
## Game server: accounts, kingdoms (6-digit PINs), inventories, resources,
## buildings, animals. Persists everything to user://server/*.json.

const DATA_DIR := "user://server"
const ACCOUNTS_FILE := "user://server/accounts.json"
const KINGDOMS_FILE := "user://server/kingdoms.json"
const NODE_RESPAWN := 300.0
const ANIMAL_RESPAWN := 90.0
const HUNGER_DRAIN := 100.0 / 1200.0 # empty after 20 minutes
const COWS := 14
const CHICKENS := 18
const TICK := 0.1
const ANIMAL_VIEW := 90.0
const ANIMAL_RELOCATE := 170.0 # animals farther than this from every player get moved
const SHADOW_BASE := 3 # enemies alive per kingdom at night...
const SHADOW_PER_PLAYER := 3 # ...plus this many per player online
const SHADOW_MAX := 15
const SHADOW_SPAWN_EVERY := 4.0
const SHADOW_SIGHT := 26.0
const SHADOW_BITE_RANGE := 1.5
const SHADOW_BITE_COOLDOWN := 1.2
const HP_REGEN := 1.0 # per second while fed and unhurt for a few seconds

var accounts := {} # user_lower -> {name, salt, hash, token, kingdoms: [pin]}
var kingdoms := {} # pin -> persistent kingdom dict
var sessions := {} # peer -> {user, pin, pos, rot, moving, last_hit}
var runtime := {} # pin -> {gen, peers: {}, drops: {}, next_drop, animals: {}, next_animal, node_hits: {}}

var _dirty := false
var _save_timer := 0.0
var _tick_acc := 0.0
var _hunger_send := 0.0
var rng := RandomNumberGenerator.new()
var _stop_file := "" # --stop-file=PATH: save and quit as soon as this file exists
var time_scale := 1.0 # dev/testing: --time-scale=N makes days pass N times faster


func _ready() -> void:
	rng.randomize()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--time-scale="):
			time_scale = maxf(0.01, float(a.get_slice("=", 1)))
		elif a.begins_with("--stop-file="):
			_stop_file = a.trim_prefix("--stop-file=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DATA_DIR))
	accounts = _load_json(ACCOUNTS_FILE)
	kingdoms = _load_json(KINGDOMS_FILE)
	print("[server] data dir: %s (%d accounts, %d kingdoms)" % [ProjectSettings.globalize_path(DATA_DIR), accounts.size(), kingdoms.size()])


func _exit_tree() -> void:
	for peer in sessions.keys():
		_save_player(peer)
	_save_all()


# ================================================================ persistence

func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(txt)
	if data is Dictionary:
		return data
	# never overwrite an unreadable save: keep it next to the new one
	var backup := "%s.corrupt-%d" % [path, int(Time.get_unix_time_from_system())]
	DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(backup))
	printerr("[server] could not read %s, kept a copy as %s" % [path, backup])
	return {}


## Writes to a temporary file first, so a crash while saving can't destroy the old save.
func _write_file(path: String, text: String) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		printerr("[server] could not write %s (error %d)" % [tmp, FileAccess.get_open_error()])
		return false
	f.store_string(text)
	f.flush()
	var err := f.get_error()
	f.close()
	if err == OK:
		err = DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	if err != OK:
		printerr("[server] could not save %s (error %d)" % [path, err])
	return err == OK


## Accounts are saved right away: losing one means the player can't log in any more.
func _save_accounts() -> bool:
	return _write_file(ACCOUNTS_FILE, JSON.stringify(accounts, "\t"))


func _save_all() -> void:
	var accounts_ok := _save_accounts()
	var kingdoms_ok := _write_file(KINGDOMS_FILE, JSON.stringify(kingdoms))
	_dirty = not (accounts_ok and kingdoms_ok) # failed: try again at the next autosave


## JSON turns ints into floats: normalise inventory stacks.
static func _fix_inv(inv: Array) -> Array:
	var out: Array = []
	for s in inv:
		if s is Dictionary and not s.is_empty():
			var c := {"id": String(s.id), "n": int(s.n)}
			if s.has("d"):
				c["d"] = int(s.d)
			out.append(c)
		else:
			out.append({})
	while out.size() < Items.TOTAL_SLOTS:
		out.append({})
	return out


# ================================================================ accounts

func _hash(salt: String, password: String) -> String:
	var h := salt + password
	for i in 2000:
		h = (salt + h).sha256_text()
	return h


func _valid_name(user: String) -> bool:
	if user.length() < 3 or user.length() > 16:
		return false
	var re := RegEx.new()
	re.compile("^[A-Za-z0-9_]+$")
	return re.search(user) != null


func _user_online(key: String) -> bool:
	for p in sessions:
		if sessions[p].user == key:
			return true
	return false


func register(peer: int, user: String, password: String) -> void:
	user = user.strip_edges()
	if not _valid_name(user):
		Net.s_auth.rpc_id(peer, false, "ERR_BAD_NAME", "", "", [])
		return
	if password.length() < 4:
		Net.s_auth.rpc_id(peer, false, "ERR_SHORT_PASSWORD", "", "", [])
		return
	var key := user.to_lower()
	if accounts.has(key):
		Net.s_auth.rpc_id(peer, false, "ERR_NAME_TAKEN", "", "", [])
		return
	var salt := Crypto.new().generate_random_bytes(16).hex_encode()
	accounts[key] = {"name": user, "salt": salt, "hash": _hash(salt, password), "token": "", "kingdoms": []}
	_finish_login(peer, key)


func login(peer: int, user: String, password: String) -> void:
	var key := user.strip_edges().to_lower()
	if not accounts.has(key) or accounts[key].hash != _hash(accounts[key].salt, password):
		Net.s_auth.rpc_id(peer, false, "ERR_WRONG_LOGIN", "", "", [])
		return
	_finish_login(peer, key)


func token_login(peer: int, user: String, token: String) -> void:
	var key := user.strip_edges().to_lower()
	if token == "" or not accounts.has(key) or accounts[key].token != token:
		Net.s_auth.rpc_id(peer, false, "ERR_SESSION_EXPIRED", "", "", [])
		return
	_finish_login(peer, key)


func _finish_login(peer: int, key: String) -> void:
	if _user_online(key):
		Net.s_auth.rpc_id(peer, false, "ERR_ALREADY_ONLINE", "", "", [])
		return
	var token := Crypto.new().generate_random_bytes(24).hex_encode()
	accounts[key].token = token
	if not _save_accounts():
		_dirty = true
	sessions[peer] = {"user": key, "pin": "", "pos": Vector3.ZERO, "rot": 0.0, "moving": 0.0, "last_hit": 0.0}
	Net.s_auth.rpc_id(peer, true, "", accounts[key].name, token, _kingdom_list(key))
	print("[server] %s logged in (peer %d)" % [accounts[key].name, peer])


func _kingdom_list(key: String) -> Array:
	var out: Array = []
	for pin in accounts[key].kingdoms:
		if kingdoms.has(pin):
			var k: Dictionary = kingdoms[pin]
			out.append({"pin": pin, "owner": accounts.get(k.owner, {}).get("name", "?"), "mine": k.owner == key})
	return out


func on_peer_connected(peer: int) -> void:
	print("[server] peer %d connected" % peer)


func on_peer_disconnected(peer: int) -> void:
	if sessions.has(peer):
		leave_kingdom(peer)
		sessions.erase(peer)
		if _dirty:
			_save_all()
	print("[server] peer %d disconnected" % peer)


# ================================================================ kingdoms

func _session(peer: int) -> Dictionary:
	return sessions.get(peer, {})


func create_kingdom(peer: int) -> void:
	var s := _session(peer)
	if s.is_empty():
		return
	var pin := ""
	while pin == "" or kingdoms.has(pin):
		pin = "%06d" % rng.randi_range(100000, 999999)
	kingdoms[pin] = {
		"pin": pin,
		"owner": s.user,
		"seed": rng.randi_range(1, 2000000000),
		"removed": {},
		"buildings": [],
		"next_bid": 1,
		"players": {},
		"time": 0.08,
		"day": 1,
	}
	accounts[s.user].kingdoms.append(pin)
	_save_all()
	Net.s_kingdom.rpc_id(peer, true, "", _kingdom_list(s.user))
	_enter(peer, pin)


func join_kingdom(peer: int, pin: String) -> void:
	var s := _session(peer)
	if s.is_empty():
		return
	pin = pin.strip_edges()
	if not kingdoms.has(pin):
		Net.s_kingdom.rpc_id(peer, false, "ERR_NO_KINGDOM", [])
		return
	if not pin in accounts[s.user].kingdoms:
		accounts[s.user].kingdoms.append(pin)
		if not _save_accounts():
			_dirty = true
	Net.s_kingdom.rpc_id(peer, true, "", _kingdom_list(s.user))
	_enter(peer, pin)


func _rt(pin: String) -> Dictionary:
	if not runtime.has(pin):
		var k: Dictionary = kingdoms[pin]
		var rt := {"gen": WorldGen.new(int(k.seed)), "peers": {}, "drops": {}, "next_drop": 1, "animals": {}, "next_animal": 1, "node_hits": {}, "animal_respawn": [], "shadow_timer": 0.0, "was_night": false}
		runtime[pin] = rt
		for i in COWS:
			_spawn_animal(pin, "cow")
		for i in CHICKENS:
			_spawn_animal(pin, "chicken")
	return runtime[pin]


func _enter(peer: int, pin: String) -> void:
	var s := _session(peer)
	if s.pin != "":
		leave_kingdom(peer)
	var k: Dictionary = kingdoms[pin]
	var rt := _rt(pin)
	var gen: WorldGen = rt.gen
	if not k.players.has(s.user):
		var sp := Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3))
		sp.y = gen.ground_y(sp.x, sp.z) + 0.2
		k.players[s.user] = {"inv": Items.new_inventory(), "sel": 0, "hunger": 100.0, "pos": [sp.x, sp.y, sp.z]}
		_dirty = true
	var pd: Dictionary = k.players[s.user]
	if not pd.has("hp"):
		pd.hp = Items.MAX_HP
	s.last_hurt = 0.0
	s.dead = false
	rt.was_night = Items.is_night(float(k.get("time", 0.08)))
	pd.inv = _fix_inv(pd.inv)
	pd.sel = int(pd.sel)
	s.pin = pin
	s.pos = Vector3(pd.pos[0], pd.pos[1], pd.pos[2])
	rt.peers[peer] = true
	var now := Time.get_unix_time_from_system()
	var removed: Array = []
	for id in k.removed:
		if float(k.removed[id]) > now:
			removed.append(int(id))
	var drops: Array = []
	for id in rt.drops:
		var d: Dictionary = rt.drops[id]
		drops.append([id, d.item, d.n, d.pos])
	var players: Array = []
	for p in rt.peers:
		if p != peer:
			players.append([p, accounts[sessions[p].user].name, sessions[p].pos])
	Net.s_world.rpc_id(peer, {
		"pin": pin,
		"seed": int(k.seed),
		"owner": accounts.get(k.owner, {}).get("name", "?"),
		"removed": removed,
		"buildings": k.buildings,
		"drops": drops,
		"players": players,
		"time": float(k.get("time", 0.08)),
		"day": int(k.get("day", 1)),
		"me": {"inv": pd.inv, "sel": pd.sel, "hunger": float(pd.hunger), "hp": float(pd.hp), "pos": s.pos},
	})
	for p in rt.peers:
		if p != peer:
			Net.s_player_joined.rpc_id(p, peer, accounts[s.user].name, s.pos)
	print("[server] %s entered kingdom %s" % [accounts[s.user].name, pin])


func leave_kingdom(peer: int) -> void:
	var s := _session(peer)
	if s.is_empty() or s.pin == "":
		return
	_save_player(peer)
	var rt: Dictionary = runtime.get(s.pin, {})
	if not rt.is_empty():
		rt.peers.erase(peer)
		for p in rt.peers:
			Net.s_player_left.rpc_id(p, peer)
	s.pin = ""


func _save_player(peer: int) -> void:
	var s := _session(peer)
	if s.is_empty() or s.pin == "" or not kingdoms.has(s.pin):
		return
	var pd: Dictionary = kingdoms[s.pin].players[s.user]
	pd.pos = [s.pos.x, s.pos.y, s.pos.z]
	_dirty = true


func _pd(peer: int) -> Dictionary:
	var s := _session(peer)
	if s.is_empty() or s.pin == "":
		return {}
	return kingdoms[s.pin].players[s.user]


func _broadcast(pin: String, method: String, args: Array, except: int = 0) -> void:
	var rt: Dictionary = runtime.get(pin, {})
	if rt.is_empty():
		return
	for p in rt.peers:
		if p != except:
			Net.callv("rpc_id", [p, method] + args)


func _send_inv(peer: int) -> void:
	var pd := _pd(peer)
	Net.s_inventory.rpc_id(peer, pd.inv, pd.sel)
	_dirty = true


func _toast(peer: int, key: String, args: Array = []) -> void:
	Net.s_toast.rpc_id(peer, key, args)


# ================================================================ gameplay

func player_state(peer: int, pos: Vector3, rot: float, moving: float) -> void:
	var s := _session(peer)
	if s.is_empty() or s.pin == "":
		return
	var gen: WorldGen = runtime[s.pin].gen
	s.pos = pos
	s.rot = rot
	s.moving = moving
	var held := _held(peer)
	_broadcast(s.pin, "s_player_state", [peer, s.pos, rot, moving, held], peer)


func _held(peer: int) -> String:
	var pd := _pd(peer)
	if pd.is_empty():
		return ""
	var st: Dictionary = pd.inv[pd.sel]
	return "" if st.is_empty() else String(st.id)


func select_slot(peer: int, slot: int) -> void:
	var pd := _pd(peer)
	if pd.is_empty() or slot < 0 or slot >= Items.HOTBAR_SIZE:
		return
	pd.sel = slot
	_send_inv(peer)


func move_slot(peer: int, from: int, to: int) -> void:
	var pd := _pd(peer)
	if pd.is_empty() or from == to or from < 0 or to < 0 or from >= Items.TOTAL_SLOTS or to >= Items.TOTAL_SLOTS:
		return
	var inv: Array = pd.inv
	var a: Dictionary = inv[from]
	var b: Dictionary = inv[to]
	if not a.is_empty() and not b.is_empty() and a.id == b.id and Items.max_stack(a.id) > 1:
		var room: int = Items.max_stack(a.id) - b.n
		var mv: int = mini(room, a.n)
		b.n += mv
		a.n -= mv
		if a.n <= 0:
			inv[from] = {}
	else:
		inv[from] = b
		inv[to] = a
	_send_inv(peer)


func attack(peer: int, kind: String, id: int) -> void:
	var s := _session(peer)
	if s.is_empty() or s.pin == "":
		return
	if Items.is_pickup(kind):
		_gather(peer, id)
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - s.last_hit < 0.3:
		return
	s.last_hit = now
	_broadcast(s.pin, "s_player_action", [peer, "attack"], peer)
	match kind:
		"animal":
			_hit_animal(peer, id)
		_:
			if Items.NODES.has(kind):
				_hit_node(peer, id)


## Picks up a stick or small rock lying on the ground.
func _gather(peer: int, id: int) -> void:
	var s := _session(peer)
	var node := _live_node(s, id)
	if node.is_empty() or not Items.is_pickup(node.type):
		return
	if Items.add(_pd(peer).inv, Items.NODES[node.type].drop, 1) > 0:
		_toast(peer, "TOAST_INV_FULL")
		return
	_remove_node(s.pin, id)
	_send_inv(peer)


## The node if it is there right now and the player is close enough, else {}.
func _live_node(s: Dictionary, id: int) -> Dictionary:
	var node: Dictionary = runtime[s.pin].gen.node_by_id(id)
	var removed: Dictionary = kingdoms[s.pin].removed
	if node.is_empty() or float(removed.get(str(id), 0.0)) > Time.get_unix_time_from_system():
		return {}
	return node if s.pos.distance_to(node.pos) <= Items.REACH + 2.0 else {}


func _remove_node(pin: String, id: int) -> void:
	kingdoms[pin].removed[str(id)] = Time.get_unix_time_from_system() + NODE_RESPAWN
	_dirty = true
	_broadcast(pin, "s_node", [id, false])


func _hit_node(peer: int, id: int) -> void:
	var s := _session(peer)
	var rt: Dictionary = runtime[s.pin]
	var node := _live_node(s, id)
	if node.is_empty() or Items.is_pickup(node.type):
		return
	var pd := _pd(peer)
	var stack: Dictionary = pd.inv[pd.sel]
	var nd: Dictionary = Items.NODES[node.type]
	var right_tool: bool = not stack.is_empty() and Items.def(stack.id).get("harvests", "") == nd.tool
	if not right_tool and not nd.hand:
		_toast(peer, "TOAST_NEED_PICKAXE")
		return
	var need: int = int(nd.hits) if right_tool else Items.HITS_BY_HAND
	rt.node_hits[id] = rt.node_hits.get(id, 0) + 1
	_broadcast(s.pin, "s_node_hit", [id])
	if rt.node_hits[id] < need:
		return
	rt.node_hits.erase(id)
	_remove_node(s.pin, id)
	var item: String = nd.drop
	_spawn_drop(s.pin, item, int(nd.get("n", 1)), node.pos + Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6)))
	if right_tool:
		_wear(peer, pd.sel)


func _wear(peer: int, slot: int) -> void:
	var pd := _pd(peer)
	var stack: Dictionary = pd.inv[slot]
	if stack.is_empty() or not stack.has("d"):
		return
	stack.d -= 1
	if stack.d <= 0:
		_toast(peer, "TOAST_TOOL_BROKE", [Items.name_key(stack.id)])
		pd.inv[slot] = {}
	_send_inv(peer)


func _spawn_drop(pin: String, item: String, n: int, pos: Vector3) -> void:
	var rt: Dictionary = runtime[pin]
	var gen: WorldGen = rt.gen
	pos.y = gen.ground_y(pos.x, pos.z)
	var id: int = rt.next_drop
	rt.next_drop += 1
	rt.drops[id] = {"item": item, "n": n, "pos": pos}
	_broadcast(pin, "s_drop_add", [id, item, n, pos])


func pickup(peer: int, drop_id: int) -> void:
	var s := _session(peer)
	if s.is_empty() or s.pin == "":
		return
	var rt: Dictionary = runtime[s.pin]
	if not rt.drops.has(drop_id):
		return
	var d: Dictionary = rt.drops[drop_id]
	if s.pos.distance_to(d.pos) > 3.5:
		return
	var pd := _pd(peer)
	var left := Items.add(pd.inv, d.item, d.n)
	if left == d.n:
		_toast(peer, "TOAST_INV_FULL")
		return
	rt.drops.erase(drop_id)
	_broadcast(s.pin, "s_drop_remove", [drop_id])
	if left > 0:
		_spawn_drop(s.pin, d.item, left, d.pos)
	_send_inv(peer)


func _near_building(pin: String, pos: Vector3, type: String, dist: float) -> Dictionary:
	for b in kingdoms[pin].buildings:
		if b.type == type and Vector3(b.x, b.y, b.z).distance_to(pos) <= dist:
			return b
	return {}


func craft(peer: int, recipe_id: String) -> void:
	var s := _session(peer)
	var pd := _pd(peer)
	if pd.is_empty():
		return
	var r := Items.recipe(recipe_id)
	if r.is_empty():
		return
	if r.station and _near_building(s.pin, s.pos, "workbench", Items.STATION_USE_RANGE + 1.5).is_empty():
		_toast(peer, "TOAST_NEED_STATION")
		return
	if not Items.can_afford(pd.inv, r.cost):
		_toast(peer, "TOAST_MISSING")
		return
	var backup: Array = pd.inv.duplicate(true)
	for item in r.cost:
		Items.remove(pd.inv, item, int(r.cost[item]))
	if Items.add(pd.inv, r.id, 1) > 0:
		pd.inv = backup
		_toast(peer, "TOAST_INV_FULL")
		return
	_toast(peer, "TOAST_CRAFTED", [Items.name_key(r.id)])
	_send_inv(peer)


func place(peer: int, slot: int, pos: Vector3, rot: float) -> void:
	var s := _session(peer)
	var pd := _pd(peer)
	if pd.is_empty() or slot < 0 or slot >= Items.TOTAL_SLOTS:
		return
	var stack: Dictionary = pd.inv[slot]
	if stack.is_empty() or Items.def(stack.id).kind != "placeable":
		return
	var gen: WorldGen = runtime[s.pin].gen
	if s.pos.distance_to(pos) > 12.0 or not can_place(s.pin, stack.id, pos):
		_toast(peer, "TOAST_CANT_PLACE")
		return
	pos.y = gen.building_y(String(stack.id), pos.x, pos.z, rot)
	var k: Dictionary = kingdoms[s.pin]
	var b := {"id": int(k.next_bid), "type": String(stack.id), "x": pos.x, "y": pos.y, "z": pos.z, "rot": rot, "owner": s.user}
	if Items.def(stack.id).has("build_cost"):
		b["got"] = {}
	k.next_bid = int(k.next_bid) + 1
	if Items.def(stack.id).get("clears", false):
		_clear_footprint(s.pin, String(stack.id), pos, rot)
	k.buildings.append(b)
	stack.n -= 1
	if stack.n <= 0:
		pd.inv[slot] = {}
	_dirty = true
	_broadcast(s.pin, "s_building", [b])
	_send_inv(peer)


## Removes trees, stones and pickups under a building for good.
func _clear_footprint(pin: String, type: String, pos: Vector3, rot: float) -> void:
	var gen: WorldGen = runtime[pin].gen
	var half: Vector2 = Items.def(type).foot + Vector2(1.0, 1.0)
	var inv := Basis(Vector3.UP, -rot)
	for n in gen.nodes_near(pos, half.length()):
		var local: Vector3 = inv * (n.pos - pos)
		if absf(local.x) <= half.x and absf(local.z) <= half.y:
			kingdoms[pin].removed[str(n.id)] = 1.0e12
			_broadcast(pin, "s_node", [int(n.id), false])


## Moves what the player carries of a building site's missing materials into it.
func contribute(peer: int, building_id: int) -> void:
	var s := _session(peer)
	var pd := _pd(peer)
	if pd.is_empty():
		return
	var site := {}
	for b in kingdoms[s.pin].buildings:
		if int(b.id) == building_id:
			site = b
	if site.is_empty() or Items.building_done(site):
		return
	if Vector2(site.x, site.z).distance_to(Vector2(s.pos.x, s.pos.z)) > Items.SITE_RANGE + 1.5:
		return
	var cost: Dictionary = Items.def(site.type).build_cost
	var got: Dictionary = site.got
	var moved := 0
	for item in cost:
		var want: int = int(cost[item]) - int(got.get(item, 0))
		var n: int = mini(want, Items.count(pd.inv, item))
		if n > 0:
			Items.remove(pd.inv, item, n)
			got[item] = int(got.get(item, 0)) + n
			moved += n
	if moved == 0:
		_toast(peer, "TOAST_SITE_NOTHING")
		return
	_dirty = true
	if Items.building_done(site):
		_toast(peer, "TOAST_SITE_DONE", [Items.name_key(site.type)])
	else:
		_toast(peer, "TOAST_SITE_ADDED", [moved])
	_broadcast(s.pin, "s_building_update", [site])
	_send_inv(peer)


func can_place(pin: String, type: String, pos: Vector3) -> bool:
	return placement_ok(kingdoms[pin].buildings, runtime[pin].gen, kingdoms[pin].removed, type, pos)


## Shared with the client for the green/red ghost preview.
static func placement_ok(buildings: Array, gen: WorldGen, removed: Dictionary, type: String, pos: Vector3) -> bool:
	var d := Items.def(type)
	var r: float = d.get("radius", 1.0)
	var flat := Vector2(pos.x, pos.z)
	for b in buildings:
		var br: float = Items.def(b.type).get("radius", 1.0)
		if flat.distance_to(Vector2(b.x, b.z)) < r + br:
			return false
	var now := Time.get_unix_time_from_system()
	if not gen.caves_near(pos, r + WorldGen.CAVE_RADIUS).is_empty():
		return false
	for n in ([] if d.get("clears", false) else gen.nodes_near(pos, r + 1.0)):
		if Items.is_pickup(n.type):
			continue
		if removed.has(str(n.id)) and float(removed[str(n.id)]) > now:
			continue
		if flat.distance_to(Vector2(n.pos.x, n.pos.z)) < r + 0.7:
			return false
	# not on steep ground
	var hs := [gen.ground_y(pos.x - r * 0.7, pos.z), gen.ground_y(pos.x + r * 0.7, pos.z), gen.ground_y(pos.x, pos.z - r * 0.7), gen.ground_y(pos.x, pos.z + r * 0.7)]
	return hs.max() - hs.min() < float(d.get("slope", 1.2))


func cook(peer: int, building_id: int) -> void:
	var s := _session(peer)
	var pd := _pd(peer)
	if pd.is_empty():
		return
	var fire := {}
	for b in kingdoms[s.pin].buildings:
		if int(b.id) == building_id and b.type == "campfire":
			fire = b
	if fire.is_empty() or Vector3(fire.x, fire.y, fire.z).distance_to(s.pos) > 4.0:
		return
	var stack: Dictionary = pd.inv[pd.sel]
	if stack.is_empty() or not Items.def(stack.id).has("cooks_to"):
		_toast(peer, "TOAST_HOLD_RAW")
		return
	var cooked: String = Items.def(stack.id).cooks_to
	stack.n -= 1
	if stack.n <= 0:
		pd.inv[pd.sel] = {}
	var left := Items.add(pd.inv, cooked, 1)
	if left > 0:
		_spawn_drop(s.pin, cooked, left, s.pos)
	_toast(peer, "TOAST_COOKED", [Items.name_key(cooked)])
	_send_inv(peer)


func eat(peer: int, slot: int) -> void:
	var pd := _pd(peer)
	if pd.is_empty() or slot < 0 or slot >= Items.TOTAL_SLOTS:
		return
	var stack: Dictionary = pd.inv[slot]
	if stack.is_empty() or Items.def(stack.id).kind != "food":
		return
	if float(pd.hunger) >= 99.5:
		_toast(peer, "TOAST_NOT_HUNGRY")
		return
	pd.hunger = minf(100.0, float(pd.hunger) + float(Items.def(stack.id).food))
	stack.n -= 1
	if stack.n <= 0:
		pd.inv[slot] = {}
	_send_inv(peer)
	Net.s_hunger.rpc_id(peer, float(pd.hunger))


# ================================================================ animals

func _spawn_animal(pin: String, type: String) -> void:
	var rt: Dictionary = runtime[pin]
	var gen: WorldGen = rt.gen
	# the world is endless: animals live around the players (or around spawn)
	var center := Vector3.ZERO
	if not rt.peers.is_empty():
		var peers: Array = rt.peers.keys()
		center = sessions[peers[rng.randi() % peers.size()]].pos
	var p := gen.random_open_point(rng, 90.0, center)
	if p.distance_to(center) < 8.0:
		p = gen.random_open_point(rng, 90.0, center + Vector3(20, 0, 20))
	var id: int = rt.next_animal
	rt.next_animal += 1
	rt.animals[id] = {"type": type, "pos": p, "target": p, "rot": rng.randf() * TAU, "hp": Items.ANIMALS[type].hp * (1 if type == "shadow" else Items.HUNT_SWORD), "wait": rng.randf_range(0, 4), "flee": 0.0, "sound": rng.randf_range(5, 20)}


func _hit_animal(peer: int, id: int) -> void:
	var s := _session(peer)
	var rt: Dictionary = runtime[s.pin]
	if not rt.animals.has(id):
		return
	var a: Dictionary = rt.animals[id]
	if s.pos.distance_to(a.pos) > Items.REACH + 2.0:
		return
	var pd := _pd(peer)
	var stack: Dictionary = pd.inv[pd.sel]
	var has_sword: bool = not stack.is_empty() and stack.id == "sword"
	if a.type == "shadow":
		# anything hurts a shadow bush, the sword hurts most
		a.hp -= 2 if has_sword else 1
		if has_sword:
			_wear(peer, pd.sel)
		_broadcast(s.pin, "s_animal_hit", [id])
		var back: Vector3 = a.pos - s.pos
		back.y = 0
		if back.length() > 0.01:
			a.pos = a.pos + back.normalized() * 1.2
		a.bite_cd = maxf(a.bite_cd, 0.8)
		if a.hp <= 0:
			rt.animals.erase(id)
			_broadcast(s.pin, "s_animal_removed", [id, true])
			_spawn_drop(s.pin, Items.ANIMALS.shadow.drop, 1, a.pos)
		return
	a.hp -= Items.hunt_damage(_held(peer))
	# a sword wears with every hit, other tools once per animal
	if has_sword or a.hp <= 0:
		_wear(peer, pd.sel)
	_broadcast(s.pin, "s_animal_hit", [id])
	# flee
	var away: Vector3 = (a.pos - s.pos)
	away.y = 0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	a.target = a.pos + away * 12.0
	a.flee = 3.0
	a.wait = 0.0
	if a.hp <= 0:
		rt.animals.erase(id)
		_broadcast(s.pin, "s_animal_removed", [id, true])
		var drop: String = Items.ANIMALS[a.type].drop
		_spawn_drop(s.pin, drop, 2 if a.type == "cow" else 1, a.pos)
		rt.animal_respawn.append({"type": a.type, "t": ANIMAL_RESPAWN})


func _tick_animals(pin: String, dt: float) -> void:
	var rt: Dictionary = runtime[pin]
	var gen: WorldGen = rt.gen
	var list: Array = []
	var player_pos: Array = []
	for p in rt.peers:
		player_pos.append(sessions[p].pos)
	for id in rt.animals:
		var a: Dictionary = rt.animals[id]
		var moving := 0.0
		# endless world: cows and chickens far from every player move to a new spot near one
		if a.type != "shadow" and not player_pos.is_empty() and rng.randf() < 0.05:
			var far := true
			for pp in player_pos:
				if pp.distance_to(a.pos) < ANIMAL_RELOCATE:
					far = false
					break
			if far:
				var center: Vector3 = player_pos[rng.randi() % player_pos.size()]
				var ang := rng.randf() * TAU
				var np := gen.random_open_point(rng, 15.0, center + Vector3(cos(ang), 0, sin(ang)) * rng.randf_range(ANIMAL_VIEW, ANIMAL_VIEW + 30.0))
				a.pos = np
				a.target = np
		if a.type == "shadow":
			moving = _tick_shadow(pin, a, dt)
		elif a.wait > 0.0:
			a.wait -= dt
		else:
			var to: Vector3 = a.target - a.pos
			to.y = 0
			if to.length() < 0.3:
				a.wait = rng.randf_range(2.0, 7.0)
				var tp: Vector3 = a.pos + Vector3(rng.randf_range(-10, 10), 0, rng.randf_range(-10, 10))
				a.target = tp
				if gen.is_rough(tp.x, tp.z):
					a.target = a.pos
			else:
				var spd: float = Items.ANIMALS[a.type].speed * (2.3 if a.flee > 0.0 else 1.0)
				var step := to.normalized() * minf(spd * dt, to.length())
				a.pos += step
				a.rot = lerp_angle(a.rot, atan2(-to.x, -to.z), 0.4)
				moving = 2.0 if a.flee > 0.0 else 1.0
		a.flee = maxf(0.0, a.flee - dt)
		a.pos.y = gen.ground_y(a.pos.x, a.pos.z)
		a.sound -= dt
		var snd := 0
		if a.sound <= 0.0:
			a.sound = rng.randf_range(8.0, 25.0)
			snd = 1
		list.append([id, Items.ANIMAL_TYPES.find(a.type), a.pos, a.rot, moving, snd])
	for r in rt.animal_respawn:
		r.t -= dt
	for r in rt.animal_respawn.duplicate():
		if r.t <= 0.0:
			rt.animal_respawn.erase(r)
			_spawn_animal(pin, r.type)
	# per player: only nearby animals, packed as floats to stay below the network MTU
	for p in rt.peers:
		var ppos: Vector3 = sessions[p].pos
		var packed := PackedFloat32Array()
		for e in list:
			if ppos.distance_squared_to(e[2]) < ANIMAL_VIEW * ANIMAL_VIEW:
				packed.append_array([e[0], e[1], e[2].x, e[2].y, e[2].z, e[3], e[4], e[5]])
		Net.s_animals.rpc_id(p, packed)


func _tick_nodes(pin: String) -> void:
	var k: Dictionary = kingdoms[pin]
	var now := Time.get_unix_time_from_system()
	for id in k.removed.keys():
		if float(k.removed[id]) <= now:
			k.removed.erase(id)
			_dirty = true
			_broadcast(pin, "s_node", [int(id), true])


func _process(delta: float) -> void:
	_tick_acc += delta
	_hunger_send += delta
	_save_timer += delta
	if _tick_acc >= TICK:
		var dt := _tick_acc
		_tick_acc = 0.0
		if _stop_file != "" and FileAccess.file_exists(_stop_file):
			_stop_file = ""
			get_tree().quit() # _exit_tree saves everything
			return
		for pin in runtime:
			if runtime[pin].peers.is_empty():
				continue
			_tick_time(pin, dt)
			_tick_animals(pin, dt)
			_tick_nodes(pin)
		var now_s := Time.get_ticks_msec() / 1000.0
		for peer in sessions:
			var pd := _pd(peer)
			if not pd.is_empty():
				pd.hunger = maxf(0.0, float(pd.hunger) - HUNGER_DRAIN * dt)
				if float(pd.hp) < Items.MAX_HP and float(pd.hunger) > 25.0 and now_s - float(sessions[peer].get("last_hurt", 0.0)) > 5.0:
					pd.hp = minf(Items.MAX_HP, float(pd.hp) + HP_REGEN * dt)
	if _hunger_send >= 2.0:
		_hunger_send = 0.0
		for peer in sessions:
			var pd := _pd(peer)
			if not pd.is_empty():
				Net.s_hunger.rpc_id(peer, float(pd.hunger))
				Net.s_health.rpc_id(peer, float(pd.hp))
		for pin in runtime:
			if not runtime[pin].peers.is_empty():
				_broadcast(pin, "s_time", [float(kingdoms[pin].get("time", 0.08)), int(kingdoms[pin].get("day", 1))])
	if _save_timer >= 20.0:
		_save_timer = 0.0
		for peer in sessions:
			_save_player(peer)
		if _dirty:
			_save_all()


# ================================================================ day / night + shadow bushes

func _tick_time(pin: String, dt: float) -> void:
	var k: Dictionary = kingdoms[pin]
	var rt: Dictionary = runtime[pin]
	k.time = float(k.get("time", 0.08)) + dt * time_scale / Items.DAY_LENGTH
	if k.time >= 1.0:
		k.time -= 1.0
		k.day = int(k.get("day", 1)) + 1
		_broadcast(pin, "s_time", [float(k.time), int(k.day)])
	var night := Items.is_night(k.time)
	if night != rt.was_night:
		rt.was_night = night
		print("[server] kingdom %s: %s" % [pin, "night" if night else "day"])
		_broadcast(pin, "s_time", [float(k.time), int(k.day)])
		for p in rt.peers:
			_toast(p, "TOAST_NIGHT" if night else "TOAST_DAWN")
		if not night:
			# the sun burns every shadow bush away
			for id in rt.animals.keys():
				if rt.animals[id].type == "shadow":
					rt.animals.erase(id)
					_broadcast(pin, "s_animal_removed", [id, false])
	if night:
		rt.shadow_timer -= dt
		if rt.shadow_timer <= 0.0:
			rt.shadow_timer = SHADOW_SPAWN_EVERY
			var count := 0
			for id in rt.animals:
				if rt.animals[id].type == "shadow":
					count += 1
			if count < mini(SHADOW_MAX, SHADOW_BASE + SHADOW_PER_PLAYER * rt.peers.size()):
				_spawn_shadow(pin)


func _spawn_shadow(pin: String) -> void:
	var rt: Dictionary = runtime[pin]
	var gen: WorldGen = rt.gen
	var peers: Array = rt.peers.keys()
	var target_pos: Vector3 = sessions[peers[rng.randi() % peers.size()]].pos
	for attempt in 12:
		var ang := rng.randf() * TAU
		var r := rng.randf_range(18.0, 30.0)
		var p := target_pos + Vector3(cos(ang) * r, 0, sin(ang) * r)
		p.y = gen.ground_y(p.x, p.z)
		if _blocked(pin, p):
			continue
		var id: int = rt.next_animal
		rt.next_animal += 1
		rt.animals[id] = {"type": "shadow", "pos": p, "target": p, "rot": rng.randf() * TAU, "hp": Items.ANIMALS.shadow.hp, "wait": 0.0, "flee": 0.0, "sound": rng.randf_range(3, 10), "bite_cd": 0.0, "hop": 0.0}
		return


## A player is sheltered while standing inside one of the kingdom's houses.
func _sheltered(pin: String, pos: Vector3) -> bool:
	for b in kingdoms[pin].buildings:
		var inner := 1.9 if b.type == "house" else 7.4 if b.type == "castle" and Items.building_done(b) else 0.0
		if inner == 0.0:
			continue
		var local := Basis(Vector3.UP, -float(b.rot)) * (pos - Vector3(b.x, b.y, b.z))
		if absf(local.x) < inner and absf(local.z) < inner:
			return true
	return false


## Shadow bushes can't walk into houses and fear campfires.
func _blocked(pin: String, pos: Vector3) -> bool:
	for b in kingdoms[pin].buildings:
		var c := Vector3(b.x, b.y, b.z)
		if b.type == "house" or b.type == "castle" and Items.building_done(b):
			var half := 2.5 if b.type == "house" else 9.0
			var local := Basis(Vector3.UP, -float(b.rot)) * (pos - c)
			if absf(local.x) < half and absf(local.z) < half:
				return true
		elif b.type == "campfire" and Vector2(pos.x, pos.z).distance_to(Vector2(c.x, c.z)) < 3.5:
			return true
	return false


## Returns the "moving" value for clients (0 idle, 1 walk, 2 chase).
func _tick_shadow(pin: String, a: Dictionary, dt: float) -> float:
	var rt: Dictionary = runtime[pin]
	var gen: WorldGen = rt.gen
	a.bite_cd = maxf(0.0, a.bite_cd - dt)
	# find the closest player that is out in the open
	var best := -1
	var bd := SHADOW_SIGHT
	for p in rt.peers:
		var s: Dictionary = sessions[p]
		if s.get("dead", false) or _sheltered(pin, s.pos):
			continue
		var d: float = a.pos.distance_to(s.pos)
		if d < bd:
			bd = d
			best = p
	var goal: Vector3
	var spd: float = Items.ANIMALS.shadow.speed
	var moving := 1.0
	if best >= 0:
		goal = sessions[best].pos
		moving = 2.0
		if bd <= SHADOW_BITE_RANGE:
			if a.bite_cd <= 0.0:
				a.bite_cd = SHADOW_BITE_COOLDOWN
				_damage(best, float(Items.ANIMALS.shadow.damage))
				_broadcast(pin, "s_player_action", [best, "hurt"])
			var face: Vector3 = goal - a.pos
			a.rot = lerp_angle(a.rot, atan2(-face.x, -face.z), 0.5)
			return 2.0
	else:
		# lurk around
		if a.pos.distance_to(a.target) < 0.5 or a.wait <= 0.0:
			a.wait = rng.randf_range(3.0, 6.0)
			a.target = a.pos + Vector3(rng.randf_range(-8, 8), 0, rng.randf_range(-8, 8))
		a.wait -= dt
		goal = a.target
		spd *= 0.45
	var to: Vector3 = goal - a.pos
	to.y = 0
	if to.length() < 0.05:
		return 0.0
	var step := to.normalized() * minf(spd * dt, to.length())
	var next: Vector3 = a.pos + step
	if _blocked(pin, next):
		# try to slide around the obstacle
		var side := Vector3(-step.z, 0, step.x)
		if not _blocked(pin, a.pos + side):
			next = a.pos + side
		elif not _blocked(pin, a.pos - side):
			next = a.pos - side
		else:
			next = a.pos
			moving = 0.0
	a.pos = next
	a.rot = lerp_angle(a.rot, atan2(-to.x, -to.z), 0.4)
	return moving


func _damage(peer: int, amount: float) -> void:
	var s := _session(peer)
	var pd := _pd(peer)
	if pd.is_empty() or s.get("dead", false):
		return
	s.last_hurt = Time.get_ticks_msec() / 1000.0
	pd.hp = float(pd.hp) - amount
	if pd.hp > 0.0:
		Net.s_health.rpc_id(peer, float(pd.hp))
		return
	# defeated: back to the middle of the kingdom, inventory is kept
	var gen: WorldGen = runtime[s.pin].gen
	var sp := Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-3, 3))
	sp.y = gen.ground_y(sp.x, sp.z) + 0.3
	pd.hp = Items.MAX_HP
	s.pos = sp
	pd.pos = [sp.x, sp.y, sp.z]
	_dirty = true
	Net.s_respawn.rpc_id(peer, sp, float(pd.hp))
