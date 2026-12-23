extends Node3D
## Client game scene: builds the kingdom from server data and mirrors server state.

const Player := preload("res://scripts/game/player.gd")
const Hud := preload("res://scripts/ui/hud.gd")
const InventoryUI := preload("res://scripts/ui/inventory_ui.gd")
const UpgradeUI := preload("res://scripts/ui/upgrade_ui.gd")
const AnvilUI := preload("res://scripts/ui/anvil_ui.gd")
const SettingsPanel := preload("res://scripts/ui/settings_panel.gd")
const ServerLogic := preload("res://scripts/server/server.gd")

var main
var data: Dictionary
var gen: WorldGen
var player
var hud
var inventory_ui: Control
var pause_ui: Control

var _ui_layer: CanvasLayer
var _clouds: Array = []
var _nodes := {} # id -> StaticBody3D (only trees/stones in loaded chunks)
var chunks: ChunkWorld
var _removed := {} # str(id) -> expiry (client: huge number while removed)
var _buildings: Array = [] # dicts
var _building_nodes := {} # id -> Node3D
var _drops := {} # id -> {node, item, n, pos}
var _animals := {} # id -> {...}
var _players := {} # peer -> {model, label, pos, rot, moving}
var _t := 0.0
var _env: Dictionary # {env, sky, sun, moon}
var _stars: MeshInstance3D
var _daylight_wait := 0.0
const ANIMAL_SOUND := {"cow": "moo", "chicken": "cluck", "shadow": "growl", "bear": "roar", "golem": "rumble", "plant": "hiss"}


func _ready() -> void:
	gen = WorldGen.new(int(data.seed))
	gen.keep_clear(data.buildings)
	_env = WorldBuilder.make_environment(self)
	_stars = _make_stars()
	add_child(_stars)
	_clouds = WorldBuilder.build_scenery(gen, self)
	for id in data.removed:
		_removed[str(id)] = 1e18
	# endless world, streamed in chunks around the player
	for b in data.buildings:
		if Items.has_upgrade(b, "moat"):
			gen.add_moat(b)
	chunks = ChunkWorld.new()
	chunks.name = "Chunks"
	chunks.setup(gen, _on_chunk_node_added, func(id: int): _nodes.erase(id))
	add_child(chunks)
	chunks.load_now(data.me.pos, 2)
	for b in data.buildings:
		_add_building(b)
	for d in data.drops:
		_add_drop(d[0], d[1], d[2], d[3])
	for p in data.players:
		_add_player(p[0], p[1], p[2])
	# local player
	player = Player.new()
	player.game = self
	var me: Dictionary = data.me
	player.position = me.pos + Vector3(0, 0.3, 0)
	add_child(player)
	# ui
	_ui_layer = CanvasLayer.new()
	add_child(_ui_layer)
	hud = Hud.new()
	hud.game = self
	_ui_layer.add_child(hud)
	hud.set_pin(data.pin)
	hud.map.deaths = me.get("deaths", []).duplicate()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# network
	Net.node_state.connect(_on_node_state)
	Net.node_hit.connect(_on_node_hit)
	Net.drop_added.connect(_add_drop)
	Net.drop_removed.connect(_on_drop_removed)
	Net.building_added.connect(_add_building)
	Net.building_updated.connect(_update_building)
	Net.door_changed.connect(_on_door)
	Net.chest_changed.connect(_on_chest)
	Net.cannon_shot.connect(_on_cannon_shot)
	Net.animals_update.connect(_on_animals)
	Net.animal_hit.connect(_on_animal_hit)
	Net.animal_removed.connect(_on_animal_removed)
	Net.player_joined.connect(func(peer, n, pos):
		_add_player(peer, n, pos)
		hud.toast("TOAST_JOINED", [n])
	)
	Net.player_left.connect(_on_player_left)
	Net.player_state.connect(_on_player_state)
	Net.player_action.connect(_on_player_action)
	Net.respawned.connect(_on_respawned)
	Net.health_changed.connect(func(_v, hurt):
		if hurt:
			hud.damage_flash()
			Audio.play("hurt")
	)
	_apply_daylight(Net.time_of_day)


func ui_open() -> bool:
	return inventory_ui != null or pause_ui != null


# ================================================================ input / menus

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		if pause_ui == null:
			_toggle_inventory()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		if inventory_ui:
			_toggle_inventory()
		elif pause_ui:
			_close_pause()
		else:
			_open_pause()
		get_viewport().set_input_as_handled()


func _toggle_inventory(station := false, chest := false) -> void:
	if inventory_ui:
		if inventory_ui.chest_mode:
			Net.c_chest_close.rpc_id(1)
			Audio.play("door")
		inventory_ui.queue_free()
		inventory_ui = null
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		inventory_ui = InventoryUI.new()
		inventory_ui.game = self
		inventory_ui.station_mode = station
		inventory_ui.chest_mode = chest
		_ui_layer.add_child(inventory_ui)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _open_pause() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var m := UIStyle.modal(480)
	pause_ui = m.root
	var box: VBoxContainer = m.box
	box.add_child(UIStyle.heading("PAUSE_TITLE", 48))
	var items := [
		["PAUSE_CONTINUE", _close_pause],
		["MENU_SETTINGS", _open_settings],
		["PAUSE_MENU", func(): main.leave_game()],
		["MENU_EXIT", func(): main.quit_game()],
	]
	for it in items:
		var b := UIStyle.wood_button(it[0], Vector2(400, 72), 30)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(it[1])
		box.add_child(b)
	_ui_layer.add_child(pause_ui)


func _close_pause() -> void:
	if pause_ui:
		pause_ui.queue_free()
		pause_ui = null
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _open_settings() -> void:
	pause_ui.visible = false
	var p := SettingsPanel.new()
	p.closed.connect(func():
		if pause_ui:
			pause_ui.visible = true
	)
	_ui_layer.add_child(p)


func select_slot(k: int) -> void:
	if k == Net.selected:
		return
	Net.selected = k
	Net.inventory_changed.emit()
	Net.c_select.rpc_id(1, k)


# ================================================================ queries used by the player

func nearest_drop(pos: Vector3, max_d: float) -> int:
	var best := -1
	var bd := max_d
	for id in _drops:
		var d: float = _drops[id].pos.distance_to(pos)
		if d < bd:
			bd = d
			best = id
	return best


## The closest ore in reach that the player looks towards, {} if there is none.
func ore_ahead(pos: Vector3, yaw: float) -> Dictionary:
	var ahead := Vector2(-sin(yaw), -cos(yaw))
	var best := {}
	var bd := Items.REACH - 0.5
	for id in _nodes:
		var body: StaticBody3D = _nodes[id]
		var type: String = body.get_meta("kind")
		if not type in Items.ORES or _removed.has(str(id)):
			continue
		var to := body.global_position - pos
		var flat := Vector2(to.x, to.z)
		if to.length() < bd and (flat.length() < 0.5 or absf(ahead.angle_to(flat)) < 0.7):
			bd = to.length()
			best = {"type": type, "id": id}
	return best


## The closest stick or small rock lying around, or {}.
func nearest_pickup(pos: Vector3, max_d: float) -> Dictionary:
	var best := {}
	var bd := max_d
	for n in gen.nodes_near(pos, max_d):
		var d: float = n.pos.distance_to(pos)
		if d < bd and Items.is_pickup(n.type) and not _removed.has(str(n.id)):
			bd = d
			best = n
	return best


func nearest_building(pos: Vector3, type: String, max_d: float) -> Dictionary:
	var best := {}
	var bd := max_d
	for b in _buildings:
		if b.type != type:
			continue
		var d := Vector3(b.x, b.y, b.z).distance_to(pos)
		if d < bd:
			bd = d
			best = b
	return best


## E at a tool station opens its crafting menu (tools can only be made there).
func open_station() -> void:
	if inventory_ui == null and pause_ui == null:
		_toggle_inventory(true)
		Audio.play("click", 0.0)


func open_anvil() -> void:
	if inventory_ui != null or pause_ui != null:
		return
	# take a sword from the hotbar into the hand if there is one
	if Items.base(Net.held_item_id()) != "sword":
		for k in Items.HOTBAR_SIZE:
			if not Net.inventory[k].is_empty() and Items.base(Net.inventory[k].id) == "sword":
				select_slot(k)
				break
	inventory_ui = AnvilUI.new()
	inventory_ui.game = self
	_ui_layer.add_child(inventory_ui)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Audio.play("click", 0.0)


func station_in_reach() -> bool:
	return not nearest_building(player.global_position, "workbench", Items.STATION_USE_RANGE).is_empty()


## The closest door, chest or chair in reach: {kind, idx, building} or {}.
func nearest_use(pos: Vector3) -> Dictionary:
	var best := {}
	var best_d := INF
	for b in _buildings:
		if not Items.USES.has(b.type) or Vector2(b.x - pos.x, b.z - pos.z).length() > 20.0:
			continue
		for u in Items.uses(b):
			var d := Items.use_distance(b, u, pos)
			if d <= u.reach and d < best_d:
				best_d = d
				best = {"kind": u.kind, "idx": u.idx, "building": b}
	return best


func sit_down(b: Dictionary) -> void:
	var seat := Items.to_world(b, Vector3(0, Models.KEEP_TOP, 4.35))
	for peer in _players:
		if _players[peer].moving < 0.0 and _players[peer].pos.distance_to(seat) < 0.6:
			hud.toast("TOAST_CHAIR_TAKEN")
			return
	player.sit(seat, float(b.rot))
	# the upgrades are paid from the chest next to the chair: open it, the window follows
	Net.c_chest_open.rpc_id(1, int(b.id))


func placement_ok(type: String, pos: Vector3, rot: float = 0.0) -> bool:
	return ServerLogic.placement_ok(_buildings, gen, _removed, type, pos, rot)


# ================================================================ per-frame

func _process(delta: float) -> void:
	_t += delta
	chunks.update_focus(player.global_position)
	WorldBuilder.drift_clouds(_clouds, delta, player.global_position)
	# drops bob and spin
	for id in _drops:
		var d: Dictionary = _drops[id]
		d.node.position = d.pos + Vector3(0, 0.25 + sin(_t * 2.5 + id) * 0.08, 0)
		d.node.rotation.y += delta * 1.2
	# campfire flicker
	for id in _building_nodes:
		var n: Node3D = _building_nodes[id]
		var fl := n.get_node_or_null("Flames")
		if fl:
			var s := 1.0 + sin(_t * 13.0 + id) * 0.08 + sin(_t * 7.3 + id * 2.0) * 0.06
			fl.scale = Vector3(1.0 / s, s, 1.0 / s)
			var light: OmniLight3D = n.get_node("Light")
			light.light_energy = 1.8 + sin(_t * 17.0 + id) * 0.3
	# animals interpolate
	for id in _animals:
		var a: Dictionary = _animals[id]
		var root: Node3D = a.root
		root.position = root.position.lerp(a.pos, clampf(delta * 8.0, 0, 1))
		root.rotation.y = lerp_angle(root.rotation.y, a.rot, clampf(delta * 8.0, 0, 1))
		a.phase += delta * (6.0 + a.moving * 6.0) * (1.0 if a.moving > 0 else 0.0)
		var hits: bool = a.moving > 2.5
		a.hit = move_toward(a.get("hit", 0.0), 1.0 if hits else 0.0, delta * (7.0 if hits else 3.0))
		var sw := sin(a.phase) * 0.5 * (0.0 if hits else minf(a.moving, 1.0))
		for k in a.legs.size():
			a.legs[k].rotation.x = sw if k % 2 == 0 else -sw
		if a.type == "shadow":
			# hop and squash, shiver when idle
			var hop := absf(sin(a.phase * 0.9)) * 0.28 * minf(a.moving, 1.0)
			a.head.position.y = hop
			var sq := 1.0 + sin(a.phase * 1.8) * 0.08 * minf(a.moving, 1.0)
			a.head.scale = Vector3(1.0 / sq, sq, 1.0 / sq)
			a.head.rotation.z = sin(_t * 25.0 + id) * 0.03
		elif a.type == "golem":
			a.head.rotation.y = sin(_t * 0.7 + id) * 0.25 * (1.0 if a.moving < 1.5 else 0.0)
			for k in 2:
				# both fists up, then down on the player
				a.arms[k].rotation.x = (sw if k == 0 else -sw) * 0.8 + sin(a.hit * PI) * 2.6 + a.hit * 0.7
		elif a.type == "plant":
			var lashing: bool = a.moving > 3.5
			if lashing and a.get("lash", 0.0) == 0.0 and a.get("raised", 0.0) > 0.1:
				Audio.play_at("whip", root.position + Vector3(0, 1, 0), self)
			a.lash = move_toward(a.get("lash", 0.0), 1.0 if lashing else 0.0, delta * (8.0 if lashing else 2.2))
			a.raised = move_toward(a.get("raised", 0.0), 1.0 if a.moving > 2.5 else 0.35 if a.moving > 1.5 else 0.0, delta * (3.5 if a.moving > 2.5 else 1.5))
			Models.pose_vines(a.vines, a.raised, a.lash, _t + id)
			# the mouth opens when somebody is close
			var gape: float = (0.12 + 0.04 * sin(_t * 1.5 + id)) + a.raised * 0.35 + a.lash * 0.2
			a.head.get_node("Upper").rotation.x = gape
			a.head.get_node("Lower").rotation.x = -gape
			a.head.rotation.z = sin(_t * 0.9 + id) * 0.1
		elif a.type == "bear":
			a.head.rotation.x = sin(_t * 1.3 + id) * 0.08 + a.hit * 0.5 - (0.15 if a.moving > 1.5 else 0.0)
			a.body.rotation.x = sin(a.hit * PI) * 0.35
		else:
			a.head.rotation.x = sin(_t * 1.3 + id) * 0.1 + (0.0 if a.moving > 0 else 0.25)
	# remote players interpolate
	for peer in _players:
		var p: Dictionary = _players[peer]
		var m: Stickman = p.model
		m.position = m.position.lerp(p.pos, clampf(delta * 10.0, 0, 1))
		m.rotation.y = lerp_angle(m.rotation.y, p.rot, clampf(delta * 10.0, 0, 1))
		m.sitting = p.moving < 0.0
		m.speed_factor = lerpf(m.speed_factor, maxf(p.moving, 0.0), 0.2)
	_update_hint()
	Net.time_of_day = fmod(Net.time_of_day + delta / Items.DAY_LENGTH, 1.0)
	# every change makes Godot redraw the sky lighting, so don't do it each frame
	_daylight_wait -= delta
	if _daylight_wait <= 0.0:
		_daylight_wait = 0.25
		_apply_daylight(Net.time_of_day)
	_stars.global_position = player.global_position


func _update_hint() -> void:
	var text := ""
	var held := Net.held_item_id()
	var drop := nearest_drop(player.global_position, 2.8)
	var small := nearest_pickup(player.global_position, 2.2)
	var use := nearest_use(player.global_position)
	if player.sitting:
		text = tr("HINT_STAND")
	elif drop >= 0:
		text = tr("HINT_PICKUP") % tr(Items.name_key(_drops[drop].item))
		if _drops[drop].n > 1:
			text += " x%d" % _drops[drop].n
	elif not small.is_empty():
		text = tr("HINT_PICKUP") % tr("NODE_" + String(small.type).to_upper())
	elif held != "" and Items.def(held).has("cooks_to") and not nearest_building(player.global_position, "campfire", 3.8).is_empty():
		text = tr("HINT_COOK") % tr(Items.name_key(held))
	elif not use.is_empty():
		match use.kind:
			"door":
				text = tr("HINT_DOOR_OPEN" if Items.door_state(use.building, use.idx) == 0 else "HINT_DOOR_CLOSE")
			"bridge":
				text = tr("HINT_BRIDGE_UP" if Items.door_state(use.building, use.idx) == 0 else "HINT_BRIDGE_DOWN")
			"chest":
				text = tr("HINT_CHEST")
			"chair":
				text = tr("HINT_SIT")
			"anvil":
				text = tr("HINT_ANVIL")
		if held == "chest":
			text += "   " + tr("HINT_PLACE")
	elif station_in_reach():
		text = tr("HINT_STATION")
	elif not nearest_site(player.global_position).is_empty():
		var site := nearest_site(player.global_position)
		text = tr("HINT_SITE") % [tr(Items.name_key(site.type)), site_progress(site)]
	elif held != "" and Items.def(held).kind == "placeable":
		text = tr("HINT_PLACE")
	elif held != "" and Items.def(held).kind == "food":
		text = tr("HINT_EAT")
	hud.set_hint(text)


# ================================================================ resource nodes

func _on_chunk_node_added(id: int, body: StaticBody3D) -> void:
	_nodes[id] = body
	if _removed.has(str(id)):
		_set_node_visible(id, false)


func _set_node_visible(id: int, alive: bool) -> void:
	var body: StaticBody3D = _nodes.get(id)
	if body == null:
		return
	body.visible = alive
	for c in body.get_children():
		if c is CollisionShape3D:
			c.set_deferred("disabled", not alive)


func _on_node_state(id: int, alive: bool) -> void:
	if alive:
		_removed.erase(str(id))
		var body: StaticBody3D = _nodes.get(id)
		if body:
			_set_node_visible(id, true)
			var vis: Node3D = body.get_node("Visual")
			var s := vis.scale
			vis.scale = s * 0.05
			vis.create_tween().tween_property(vis, "scale", s, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_removed[str(id)] = 1e18
		var body: StaticBody3D = _nodes.get(id)
		if body and Items.is_pickup(body.get_meta("kind")):
			_set_node_visible(id, false)
		elif body:
			Audio.play_at("fall" if body.get_meta("kind") in ["tree", "big_tree"] else "break", body.global_position, self)
			var vis: Node3D = body.get_node("Visual")
			var s := vis.scale
			var tw := vis.create_tween()
			if body.get_meta("kind") in ["tree", "big_tree"]:
				tw.tween_property(vis, "rotation:x", PI / 2.1, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			else:
				tw.tween_property(vis, "scale", s * 0.1, 0.35)
			tw.tween_callback(func():
				_set_node_visible(id, false)
				vis.rotation.x = 0
				vis.scale = s
			)


func _on_node_hit(id: int) -> void:
	var body: StaticBody3D = _nodes.get(id)
	if body == null:
		return
	var vis: Node3D = body.get_node("Visual")
	var tw := vis.create_tween()
	tw.tween_property(vis, "rotation:z", 0.06, 0.05)
	tw.tween_property(vis, "rotation:z", -0.04, 0.07)
	tw.tween_property(vis, "rotation:z", 0.0, 0.08)
	var pos := body.global_position + Vector3(0, 1.0, 0)
	if player.global_position.distance_to(pos) > 5.0:
		Audio.play_at("chop" if body.get_meta("kind") in ["tree", "big_tree"] else "mine", pos, self)


# ================================================================ drops & buildings

func _add_drop(id: int, item: String, n: int, pos: Vector3) -> void:
	if _drops.has(id):
		return
	var mi := MeshBuilder.mesh_instance(Models.item_drop_mesh(item))
	mi.position = pos
	# a pile shows up to three pieces
	for k in range(1, mini(n, 3)):
		var more := MeshBuilder.mesh_instance(mi.mesh)
		more.position = Vector3(0, 0.0, 0.26) if k == 1 else Vector3(0, 0.2, 0.13)
		mi.add_child(more)
	add_child(mi)
	_drops[id] = {"node": mi, "item": item, "n": n, "pos": pos}
	mi.scale = Vector3.ONE * 0.01
	mi.create_tween().tween_property(mi, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A building site got materials (or was finished): rebuild it from the new data.
func _update_building(b: Dictionary) -> void:
	var id := int(b.id)
	var old := building_by_id(id)
	var was_done := old.is_empty() or Items.building_done(old)
	var new_moat := Items.has_upgrade(b, "moat") and not Items.has_upgrade(old, "moat")
	_remove_building(id)
	_add_building(b)
	if new_moat:
		_dig_moat(b)
	if not was_done and Items.building_done(b) or old.get("upgrades", {}) != b.get("upgrades", {}):
		Audio.play_at("place", Vector3(b.x, b.y, b.z), self)
	if inventory_ui is UpgradeUI:
		inventory_ui.refresh()


## Nearest unfinished building site within reach of pos.
func nearest_site(pos: Vector3) -> Dictionary:
	var best := {}
	var best_d := Items.SITE_RANGE
	for b in _buildings:
		if Items.building_done(b):
			continue
		var d := Vector2(b.x, b.z).distance_to(Vector2(pos.x, pos.z))
		if d <= best_d:
			best_d = d
			best = b
	return best


## "12/300 Stone, 0/150 Wood, ..." for what a site still needs.
func site_progress(b: Dictionary) -> String:
	var cost: Dictionary = Items.def(b.type).get("build_cost", {})
	var got: Dictionary = b.get("got", {})
	var parts: Array = []
	for item in cost:
		parts.append("%d/%d %s" % [int(got.get(item, 0)), int(cost[item]), tr(Items.name_key(item))])
	return ", ".join(parts)


func _on_drop_removed(id: int) -> void:
	if _drops.has(id):
		_drops[id].node.queue_free()
		_drops.erase(id)


func _add_building(b: Dictionary) -> void:
	if _building_nodes.has(int(b.id)):
		return
	_buildings.append(b)
	var node := Models.building(b.type, b)
	var moat := Items.has_upgrade(b, "moat")
	# recomputed from the terrain so buildings always rest on the ground (also fixes old saves)
	# (chests inside a building stand on its floor instead)
	if not b.get("indoor", false) and not moat:
		b.y = gen.building_y(b.type, b.x, b.z, b.rot)
	node.position = Vector3(b.x, b.y, b.z)
	node.rotation.y = b.rot
	if Items.def(b.type).get("raised", false):
		Models.add_supports(node, gen, b.type, node.position, b.rot, true, moat)
	for u in Items.uses(b):
		if u.kind in ["door", "bridge"]:
			Models.set_door(node, u.idx, Items.door_state(b, u.idx), false)
	if not Items.building_done(b):
		Models.make_site(node)
	node.set_meta("kind", "building")
	node.set_meta("id", int(b.id))
	add_child(node)
	_building_nodes[int(b.id)] = node


func _on_door(id: int, idx: int, state: int) -> void:
	for b in _buildings:
		if int(b.id) != id:
			continue
		Items.set_door_state(b, idx, state)
		Models.set_door(_building_nodes[id], idx, state, true)
		for u in Items.uses(b):
			if u.kind in ["door", "bridge"] and u.idx == idx:
				Audio.play_at("door", Items.to_world(b, u.pos), self)
				break


## The server opened a chest for us, or its contents changed (the panel refreshes itself).
## On the chair this shows the castle's upgrades, otherwise the chest.
func _on_chest(id: int) -> void:
	if inventory_ui != null or pause_ui != null:
		return
	if player.sitting:
		inventory_ui = UpgradeUI.new()
		inventory_ui.game = self
		inventory_ui.castle_id = id
		_ui_layer.add_child(inventory_ui)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_toggle_inventory(false, true)
		Audio.play("door")


## From the upgrade window to the chest itself, without getting up.
func open_chest_from_chair(id: int) -> void:
	_toggle_inventory()
	_toggle_inventory(false, true)
	Net.c_chest_open.rpc_id(1, id)


func building_by_id(id: int) -> Dictionary:
	for b in _buildings:
		if int(b.id) == id:
			return b
	return {}


## A castle got its moat: dig it into the ground and put everything around it back on top.
func _dig_moat(b: Dictionary) -> void:
	gen.add_moat(b)
	hud.map.repaint(Vector3(b.x, b.y, b.z), WorldGen.MOAT_REACH)
	var center := Vector3(b.x, b.y, b.z)
	chunks.rebuild(center, WorldGen.MOAT_REACH * 1.45)
	ServerLogic.reseat(_buildings, gen)
	for o in _buildings.duplicate():
		if Vector2(o.x - b.x, o.z - b.z).length() < WorldGen.MOAT_REACH * 1.6:
			_remove_building(int(o.id))
			_add_building(o)
	var p: Vector3 = player.global_position
	if Items.square_distance(b, p.x, p.z) > 9.0:
		player.global_position.y = maxf(p.y, gen.ground_y(p.x, p.z) + 0.2)


func _remove_building(id: int) -> void:
	for k in _buildings.size():
		if int(_buildings[k].id) == id:
			_buildings.remove_at(k)
			break
	if _building_nodes.has(id):
		_building_nodes[id].queue_free()
		_building_nodes.erase(id)


## A castle cannon turns to its target, fires a ball and rolls back.
func _on_cannon_shot(id: int, idx: int, target: Vector3) -> void:
	var node: Node3D = _building_nodes.get(id)
	if node == null:
		return
	if idx == Items.CATAPULT_IDX:
		_throw_boulder(node.get_node_or_null("Catapult"), target)
		return
	var cannon: Node3D = node.get_node_or_null("Cannon%d" % idx)
	if cannon == null:
		return
	var dir := target - cannon.global_position
	cannon.global_rotation.y = atan2(-dir.x, -dir.z)
	var from := cannon.to_global(Vector3(0, 0.85, -1.2))
	Audio.play_at("cannon", from, self)
	var place: Vector3 = Items.CANNONS[idx]
	var recoil := cannon.create_tween()
	recoil.tween_property(cannon, "position", place + cannon.basis.z * 0.3, 0.06)
	recoil.tween_property(cannon, "position", place, 0.5)
	var ball := MeshBuilder.mesh_instance(Models.cannonball_mesh())
	add_child(ball)
	ball.global_position = from
	var time := clampf(dir.length() / 30.0, 0.1, 1.0)
	var fly := func(t: float) -> void:
		ball.global_position = from.lerp(target, t) + Vector3(0, sin(t * PI) * time * 1.5, 0)
	var tw := ball.create_tween()
	tw.tween_method(fly, 0.0, 1.0, time)
	tw.tween_callback(func(): Audio.play_at("break", target, self))
	tw.tween_callback(ball.queue_free)


## The catapult turns, swings its arm and is loaded again. The boulder flies as long as on the
## server, high enough to clear the walls.
func _throw_boulder(catapult: Node3D, target: Vector3) -> void:
	if catapult == null:
		return
	var dir := target - catapult.global_position
	catapult.global_rotation.y = atan2(-dir.x, -dir.z)
	var arm: Node3D = catapult.get_node("Arm")
	var stone: Node3D = arm.get_node("Load")
	var from := catapult.to_global(Vector3(0, 3.3, -0.1))
	Audio.play_at("catapult", from, self)
	stone.visible = false
	var swing := arm.create_tween()
	swing.tween_property(arm, "rotation:x", Models.CATAPULT_THROWN, 0.14)
	swing.tween_interval(0.7)
	swing.tween_property(arm, "rotation:x", Models.CATAPULT_REST, 2.5)
	swing.tween_callback(func(): stone.visible = true)
	var ball := MeshBuilder.mesh_instance(Models.boulder_mesh())
	add_child(ball)
	ball.global_position = from
	var dist := Vector2(dir.x, dir.z).length()
	var fly := func(t: float) -> void:
		ball.global_position = from.lerp(target, t) + Vector3(0, 4.0 * t * (1.0 - t) * (9.0 + dist * 0.12), 0)
		ball.rotation = Vector3(-t * 9.0, 0, t * 3.0)
	var tw := ball.create_tween()
	tw.tween_method(fly, 0.0, 1.0, Items.boulder_time(dist))
	tw.tween_callback(func(): Audio.play_at("boulder", target, self))
	# it breaks into pieces that fly apart
	tw.tween_callback(func():
		ball.visible = false
		for k in 7:
			var bit := MeshBuilder.mesh_instance(Models.boulder_mesh(), false)
			add_child(bit)
			bit.scale = Vector3.ONE * 0.4
			bit.global_position = target + Vector3(0, 0.2, 0)
			var out := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 7.0) * Items.CATAPULT_SPLASH * 0.8
			var hop := func(t: float) -> void: bit.global_position = target + out * t + Vector3(0, 0.2 + 5.0 * t * (1.0 - t), 0)
			var bt := bit.create_tween()
			bt.tween_method(hop, 0.0, 1.0, 0.5)
			bt.tween_property(bit, "scale", Vector3.ONE * 0.01, 0.4)
			bt.tween_callback(bit.queue_free)
	)
	tw.tween_callback(ball.queue_free)


# ================================================================ animals

func _make_animal(type_idx: int) -> Dictionary:
	var parts: Dictionary
	match type_idx:
		0:
			parts = Models.cow()
		1:
			parts = Models.chicken()
		3:
			parts = Models.bear()
		4:
			parts = Models.golem()
		5:
			parts = Models.plant()
		_:
			parts = Models.shadow_bush()
	var area := Area3D.new()
	area.collision_layer = 2
	area.collision_mask = 0
	area.monitoring = false
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = [Vector3(1.0, 1.5, 2.0), Vector3(0.5, 0.8, 0.6), Vector3(1.0, 1.1, 1.0), Vector3(1.3, 1.6, 2.3), Vector3(1.6, 2.3, 1.2), Vector3(1.3, 2.1, 1.3)][clampi(type_idx, 0, 5)]
	cs.shape = sh
	cs.position.y = sh.size.y / 2
	area.add_child(cs)
	area.add_child(parts.root)
	area.set_meta("kind", "animal")
	parts.root = area
	parts.type = Items.ANIMAL_TYPES[clampi(type_idx, 0, 5)]
	parts.phase = 0.0
	parts.moving = 0.0
	return parts


func _on_animals(list: Array) -> void:
	var seen := {}
	for e in list:
		var id: int = e[0]
		seen[id] = true
		if not _animals.has(id):
			var a := _make_animal(e[1])
			a.root.set_meta("id", id)
			a.root.position = e[2]
			a.root.rotation.y = e[3]
			add_child(a.root)
			_animals[id] = a
		var a: Dictionary = _animals[id]
		a.pos = e[2]
		a.rot = e[3]
		a.moving = e[4]
		if e[5] == 1 and player.global_position.distance_to(e[2]) < 25.0:
			Audio.play_at(ANIMAL_SOUND[a.type], e[2], self)
	for id in _animals.keys():
		if not seen.has(id):
			_animals[id].root.queue_free()
			_animals.erase(id)


func _on_animal_hit(id: int) -> void:
	if not _animals.has(id):
		return
	var a: Dictionary = _animals[id]
	var root: Node3D = a.root
	var tw := root.create_tween()
	tw.tween_property(root, "scale", Vector3(1.15, 0.85, 1.15), 0.06)
	tw.tween_property(root, "scale", Vector3.ONE, 0.12)
	Audio.play_at(ANIMAL_SOUND[a.type], root.global_position, self)


func _on_animal_removed(id: int, killed: bool) -> void:
	if not _animals.has(id):
		return
	var root: Node3D = _animals[id].root
	var type: String = _animals[id].type
	_animals.erase(id)
	if type in ["golem", "plant"] and not killed:
		root.queue_free() # too far away
		return
	var tw := root.create_tween()
	if not killed or type in ["shadow", "golem", "plant"]:
		# golems and shadow bushes crumble (killed), the bushes also burn in the sunrise
		Audio.play_at("sizzle" if not killed else "break", root.global_position, self)
		tw.tween_property(root, "scale", Vector3(1.3, 0.2, 1.3), 0.35)
		tw.tween_property(root, "scale", Vector3.ONE * 0.01, 0.25)
		tw.tween_callback(root.queue_free)
		return
	tw.tween_property(root, "rotation:z", PI / 2, 0.3)
	tw.tween_interval(0.4)
	tw.tween_property(root, "scale", Vector3.ONE * 0.01, 0.3)
	tw.tween_callback(root.queue_free)


# ================================================================ other players

func _add_player(peer: int, pname: String, pos: Vector3) -> void:
	if _players.has(peer):
		return
	var m := Stickman.new()
	m.position = pos
	add_child(m)
	var label := Label3D.new()
	label.text = pname
	label.font = UIStyle.font
	label.font_size = 48
	label.outline_size = 12
	label.modulate = UIStyle.CREAM
	label.outline_modulate = Color(0.2, 0.1, 0.04)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, 2.15, 0)
	label.pixel_size = 0.006
	m.add_child(label)
	_players[peer] = {"model": m, "pos": pos, "rot": 0.0, "moving": 0.0, "name": pname}


func _on_player_left(peer: int) -> void:
	if _players.has(peer):
		hud.toast("TOAST_LEFT", [_players[peer].name])
		_players[peer].model.queue_free()
		_players.erase(peer)


func _on_player_state(peer: int, pos: Vector3, rot: float, moving: float, held: String) -> void:
	if not _players.has(peer):
		return
	var p: Dictionary = _players[peer]
	p.pos = pos
	p.rot = rot
	p.moving = moving
	p.model.set_held(held)


func _on_player_action(peer: int, action: String) -> void:
	if action == "attack" and _players.has(peer):
		_players[peer].model.play_attack()
	elif action == "hurt" and _players.has(peer):
		Audio.play_at("hurt", _players[peer].model.global_position + Vector3(0, 1, 0), self)


func _on_respawned(pos: Vector3) -> void:
	if inventory_ui and inventory_ui.chest_mode:
		_toggle_inventory()
	hud.map.add_death(player.global_position)
	player.stand_up()
	player.global_position = pos
	player.velocity = Vector3.ZERO
	hud.toast("TOAST_DEFEATED")


# ================================================================ day / night

func _make_stars() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_POINTS)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for k in 900:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.05, 1), rng.randf_range(-1, 1)).normalized()
		st.add_vertex(dir * 450.0)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.use_point_size = true
	m.point_size = 2.5
	m.disable_fog = true
	m.albedo_color = Color(1, 1, 0.95, 0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## t: 0..1 through the full cycle. The sun is up from t=-0.03 to t=0.66.
func _apply_daylight(t: float) -> void:
	var tt := t - 1.0 if t > 0.98 else t
	var st := (tt + 0.03) / 0.69
	var elev := sin(st * PI) if st >= 0.0 and st <= 1.0 else -0.4
	var daylight := smoothstep(-0.08, 0.3, elev)
	var warm := daylight * (1.0 - smoothstep(0.05, 0.4, elev))
	var sun: DirectionalLight3D = _env.sun
	var moon: DirectionalLight3D = _env.moon
	var env: Environment = _env.env
	var sky: ProceduralSkyMaterial = _env.sky
	sun.rotation = Vector3(-lerpf(0.05, PI - 0.05, clampf(st, 0.0, 1.0)), -0.6, 0)
	sun.light_energy = 1.25 * daylight
	sun.light_color = Color(1.0, 0.95, 0.82).lerp(Color(1.0, 0.6, 0.35), warm)
	sun.visible = daylight > 0.01
	moon.light_energy = 0.4 * (1.0 - daylight)
	moon.visible = daylight < 0.99
	var night_top := Color(0.02, 0.03, 0.08)
	var night_hor := Color(0.06, 0.08, 0.15)
	var top := night_top.lerp(WorldBuilder.SKY_TOP, daylight)
	var hor := night_hor.lerp(WorldBuilder.SKY_HORIZON, daylight).lerp(Color(0.95, 0.55, 0.35), warm * 0.8)
	sky.sky_top_color = top
	sky.sky_horizon_color = hor
	sky.ground_horizon_color = hor
	sky.ground_bottom_color = Color(0.05, 0.06, 0.05).lerp(Color(0.3, 0.4, 0.25), daylight)
	env.ambient_light_color = Color(0.32, 0.38, 0.62)
	env.ambient_light_sky_contribution = daylight
	env.ambient_light_energy = lerpf(0.55, 0.9, daylight)
	env.fog_light_color = Color(0.05, 0.07, 0.12).lerp(WorldBuilder.FOG_DAY, daylight).lerp(Color(0.9, 0.6, 0.45), warm * 0.5)
	var star_mat: StandardMaterial3D = _stars.material_override
	star_mat.albedo_color = Color(1, 1, 0.95, clampf(1.0 - daylight * 1.6, 0.0, 1.0))
	hud.set_clock(t, Net.day)
