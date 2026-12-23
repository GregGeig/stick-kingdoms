extends Node3D
# Plays through a finished castle in the real game (windowed): gate, stairs, chair, upgrades,
# chests and a house door. Starts its own server with a prepared kingdom, so it needs an
# empty user folder and refuses to run on your real saves:
#   HOME=/some/empty/folder godot --path . res://tests/castle_play_test.tscn -- /folder/for/screenshots stairs 24601
# Parts: stairs, chests, house, upgrades, cannons. Each takes well under a minute, and they can run at the
# same time with a HOME and a port of their own.

const ServerLogic := preload("res://scripts/server/server.gd")
const UpgradeUI := preload("res://scripts/ui/upgrade_ui.gd")
const PIN := "123456"

var out := ""
var game
var player
var castle: Dictionary
var failed := 0
var part := "stairs"
var port := 24601
var _server_pid := -1


func _ready() -> void:
	Net.remember_login = false
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else "user://shots"
	part = args[1] if args.size() > 1 else part
	port = int(args[2]) if args.size() > 2 else port
	DirAccess.make_dir_recursive_absolute(out)
	if FileAccess.file_exists(ServerLogic.KINGDOMS_FILE) or FileAccess.file_exists(ServerLogic.ACCOUNTS_FILE):
		print("FAIL there are saves in this user folder, use an empty HOME")
		get_tree().quit(1)
		return
	_prepare_kingdom()
	_server_pid = OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--", "--server", "--port=%d" % port])
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _wait(3.0)
	Net.connect_to("127.0.0.1:%d" % port)
	await Net.connection_ok
	Net.toast.connect(func(k, a): print("toast: ", k, " ", a))
	Net.c_register.rpc_id(1, "tester", "secret1")
	var res: Array = await Net.auth_result
	_check(res[0], "logged in")
	Net.c_join_kingdom.rpc_id(1, PIN)
	await Net.world_init
	await _wait(1.5)
	game = main.current
	player = game.player
	castle = game._buildings[0]
	match part:
		"stairs":
			await _gate_and_stairs()
		"chests":
			await _chests()
		"house":
			await _house()
		"upgrades":
			await _upgrades()
		"cannons":
			await _cannons()
		_:
			_check(false, "unknown part " + part)
	print(part, ": ALL TESTS PASSED" if failed == 0 else ": TESTS FAILED: %d" % failed)
	OS.kill(_server_pid)
	get_tree().quit(failed)


func _prepare_kingdom() -> void:
	var gen := WorldGen.new(777)
	var p := Vector3.INF
	for r in range(10, 400, 3):
		for k in 24:
			var c := Vector3(cos(k * TAU / 24.0) * r, 0, sin(k * TAU / 24.0) * r)
			if p == Vector3.INF and ServerLogic.placement_ok([], gen, {}, "castle", c):
				p = c
	var inv := Items.new_inventory()
	inv[0] = Items.make_stack("wood", 64)
	inv[1] = Items.make_stack("iron", 10)
	inv[2] = Items.make_stack("house", 1)
	var removed := {}
	for n in gen.nodes_near(p, 16.0):
		removed[str(n.id)] = 1.0e12
	var got := {"id": 1, "type": "castle", "x": p.x, "y": gen.building_y("castle", p.x, p.z, 0.6), "z": p.z, "rot": 0.6, "owner": "nobody", "got": Items.def("castle").build_cost}
	var buildings: Array = [got]
	var chests := {}
	if part == "cannons":
		got["upgrades"] = {"cannons": true}
	if part == "upgrades":
		chests["1"] = [Items.make_stack("iron", 64), Items.make_stack("iron", 64), Items.make_stack("iron", 11)]
		for k in 5:
			chests["1"].append(Items.make_stack("wood", 60))
		# a house with a chest in it, right where the moat goes
		var h := Items.to_world(got, Vector3(14.0, 0, 3.0))
		h.y = gen.building_y("house", h.x, h.z, 0.6)
		buildings.append({"id": 2, "type": "house", "x": h.x, "y": h.y, "z": h.z, "rot": 0.6, "owner": "nobody"})
		buildings.append({"id": 3, "type": "chest", "x": h.x, "y": h.y + 0.07, "z": h.z, "rot": 0.6, "owner": "nobody", "indoor": true})
	var kingdoms := {PIN: {
		"pin": PIN, "owner": "nobody", "seed": 777, "removed": removed, "next_bid": 4, "time": 0.6 if part == "cannons" else 0.3, "day": 1,
		"buildings": buildings, "chests": chests,
		"players": {"tester": {"inv": inv, "sel": 4, "hunger": 100.0, "pos": [p.x, 60.0, p.z]}},
	}}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ServerLogic.DATA_DIR))
	var f := FileAccess.open(ServerLogic.KINGDOMS_FILE, FileAccess.WRITE)
	f.store_string(JSON.stringify(kingdoms))
	f.close()


func _gate_and_stairs() -> void:
	_put(Vector3(0, 0.2, -9.0))
	await _wait(0.5)
	await _shot("1_gate_closed")
	await _walk(Vector3(0, 0, -5.0), 1.5)
	_check(_local().z < -8.0, "closed gate stops the player (z %.1f)" % _local().z)
	await _use("door", 0)
	await _wait(0.7)
	_check(Items.door_state(castle, 0) == 1, "gate is open")
	await _shot("2_gate_open")
	_check(await _walk(Vector3(0, 0, -4.0)), "walked through the gate")
	await _look(Vector3(-1, 1.5, 4), -0.1)
	await _shot("3_courtyard")
	# outer stairs to the second floor, then once around the walls
	_check(await _walk(Vector3(-5.3, 0, -1.2)), "foot of the outer stairs")
	_check(await _walk(Vector3(-5.3, 4.5, 6.6)), "climbed to the second floor (y %.2f)" % _local().y)
	for c in [Vector3(-6.4, 4.5, 6.4), Vector3(-6.6, 4.5, 0), Vector3(-6.4, 4.5, -6.4), Vector3(0, 4.5, -6.7), Vector3(6.4, 4.5, -6.4), Vector3(6.6, 4.5, 0), Vector3(6.4, 4.5, 6.4), Vector3(0, 4.5, 6.7)]:
		_check(await _walk(c), "walkway %s" % c)
		if c.x < -6.5:
			await _look(Vector3(-8, 5, -8), -0.15)
			await _shot("4_walkway")
	# into the big tower on the second floor, up to the roof
	_check(await _walk(Vector3(-2.4, 4.5, 6.6)) and await _walk(Vector3(-2.4, 4.5, 4.9)), "through the exit into the tower")
	_check(await _walk(Vector3(-2.4, 6.4, 1.1)), "third flight")
	_check(await _walk(Vector3(2.4, 9, 1.1)), "reached the roof (y %.2f)" % _local().y)
	_check(await _walk(Vector3(2.4, 9, 2.5)) and await _walk(Vector3(0.6, 9, 3.2)), "in front of the chair")
	await _use("chair", 0)
	_check(player.sitting, "sitting on the chair")
	await _wait(0.3)
	_check(game.inventory_ui is UpgradeUI, "upgrade window opened")
	_check(game.inventory_ui._rows.all(func(row): return row.button.disabled), "nothing to buy with an empty chest")
	Net.c_upgrade.rpc_id(1, 1, "cannons")
	await _wait(0.3)
	_check(not Items.has_upgrade(game._buildings[0], "cannons"), "server refuses an upgrade without materials")
	game._toggle_inventory()
	player.yaw = float(castle.rot) + PI + 0.6
	player.pitch = -0.25
	await _wait(0.6)
	await _shot("5_chair")
	player._interact()
	await _wait(0.3)
	_check(not player.sitting and _local().y > 8.9, "stood up again")
	# down the whole tower and out of its door
	for c in [Vector3(2.3, 9, 2.4), Vector3(2.4, 9, 1.1), Vector3(-2.4, 6.4, 1.1), Vector3(-2.4, 4.5, 4.9), Vector3(2.4, 1.9, 4.9), Vector3(2.4, 0, 1.2), Vector3(0.4, 0, 1.6)]:
		_check(await _walk(c), "down the tower %s" % c)
	await _look(Vector3(2.4, 1.5, 4.9), -0.1)
	await _shot("6_tower_inside")
	_check(Items.door_state(castle, 1) == 0, "tower door is closed")
	await _use("door", 1)
	await _wait(0.7)
	_check(await _walk(Vector3(0.2, 0, -1.5)), "out of the tower door")
	_check(await _walk(Vector3(0.2, 0, 1.2)) and await _walk(Vector3(2.4, 0, 1.2)) and await _walk(Vector3(2.4, 1.9, 4.9)) and await _walk(Vector3(-2.4, 4.5, 4.9)), "and up the tower from the ground")


func _chests() -> void:
	_put(Vector3(1.6, 9.1, 3.6))
	await _wait(0.4)
	await _use("chest", 0)
	await _wait(0.5)
	_check(game.inventory_ui != null and game.inventory_ui.chest_mode, "chest opened")
	_check(Net.chest.size() == 20, "chest has %d slots" % Net.chest.size())
	Net.c_chest_move.rpc_id(1, 1, Items.TOTAL_SLOTS + 19)
	await _wait(0.3)
	_check(Items.count(Net.chest, "iron") == 10 and Items.count(Net.inventory, "iron") == 0, "iron moved into the chest")
	await _shot("7_chest")
	Net.c_chest_move.rpc_id(1, Items.TOTAL_SLOTS + 19, 1)
	await _wait(0.3)
	_check(Items.count(Net.chest, "iron") == 0 and Items.count(Net.inventory, "iron") == 10, "and back")
	Net.c_chest_move.rpc_id(1, 0, 99)
	Net.c_chest_move.rpc_id(1, 0, Items.TOTAL_SLOTS + 3)
	await _wait(0.3)
	game._toggle_inventory()
	await _wait(0.2)
	Net.c_chest_move.rpc_id(1, 1, Items.TOTAL_SLOTS)
	await _wait(0.3)
	_check(Items.count(Net.inventory, "iron") == 10, "a closed chest takes nothing")
	await _use("chest", 0)
	await _wait(0.4)
	_check(Items.count(Net.chest, "wood") == 64, "contents stay in the chest")
	Net.c_chest_move.rpc_id(1, Items.TOTAL_SLOTS + 3, 0)
	await _wait(0.3)
	game._toggle_inventory()
	game._toggle_inventory()
	await _wait(0.6)
	await _shot("8_crafting")
	game._toggle_inventory()
	Net.c_craft.rpc_id(1, "chest")
	await _wait(0.4)
	_check(Items.count(Net.inventory, "chest") == 1 and Items.count(Net.inventory, "wood") == 54 and Items.count(Net.inventory, "iron") == 7, "chest costs 10 wood and 3 iron")
	# on the walkway: in the way of the stairs is refused, next to them is fine
	_put(Vector3(3.0, 4.6, 6.8))
	await _wait(0.3)
	var slot := _slot_of("chest")
	Net.c_place.rpc_id(1, slot, _world(Vector3(-2.4, 4.5, 6.8)), float(castle.rot))
	await _wait(0.4)
	_check(game._buildings.size() == 1, "no chest in a doorway")
	Net.c_select.rpc_id(1, slot)
	await _look(Vector3(5.5, 4.5, 6.0), -0.6)
	await _wait(0.4)
	_check(player._ghost != null and player._ghost_ok, "preview says the chest fits on the walkway")
	await _shot("9_chest_preview")
	Net.c_place.rpc_id(1, slot, player._ghost.global_position, player._ghost.rotation.y)
	await _wait(0.5)
	_check(game._buildings.size() == 2, "chest placed on the walkway")
	if game._buildings.size() == 2:
		_check(absf(game._buildings[1].y - castle.y - 4.5) < 0.01, "it stands on the second floor")
	await _shot("10_chest_placed")


func _house() -> void:
	var gen: WorldGen = game.gen
	var spot := Vector3.INF
	for r in range(26, 60):
		for k in 24:
			var c := Vector3(castle.x + cos(k * TAU / 24.0) * r, 0, castle.z + sin(k * TAU / 24.0) * r)
			if spot == Vector3.INF and game.placement_ok("house", c):
				spot = c
	player.global_position = Vector3(spot.x + 5, gen.ground_y(spot.x + 5, spot.z) + 0.5, spot.z)
	await _wait(0.4)
	Net.c_place.rpc_id(1, _slot_of("house"), spot, 0.0)
	await _wait(0.6)
	var b: Dictionary = game._buildings[-1]
	_check(b.type == "house", "house placed")
	var at := func(v: Vector3) -> Vector3: return Items.to_world(b, v)
	player.global_position = at.call(Vector3(0, 0.3, 0))
	await _wait(0.4)
	await _walk_world(at.call(Vector3(0, 0, -3.5)), 1.2)
	_check((player.global_position - at.call(Vector3.ZERO)).z > -2.0, "closed house door keeps the player in")
	var use: Dictionary = game.nearest_use(player.global_position)
	_check(use.get("kind", "") == "door", "house door in reach")
	player._interact()
	await _wait(0.7)
	_check(await _walk_world(at.call(Vector3(0.1, 0, -2.4)), 3.0), "out of the open house door")
	player.global_position = at.call(Vector3(1.0, 0.0, -5.0))
	player.global_position.y = maxf(gen.ground_y(player.global_position.x, player.global_position.z), b.y) + 0.3
	player.yaw = PI
	player.pitch = -0.1
	await _wait(0.6)
	await _shot("11_house_open")
	player.global_position = at.call(Vector3(0, 0.3, -2.7))
	await _wait(0.2)
	player._interact()
	await _wait(0.7)
	await _shot("12_house_closed")
	_check(Items.door_state(b, 0) == 0, "house door closed again")


## Buys everything from the chair, then uses the bridge, the moat and the new doors.
func _upgrades() -> void:
	var gen: WorldGen = game.gen
	_put(Vector3(0, 9.1, 3.4))
	await _wait(0.4)
	await _use("chair", 0)
	await _wait(0.4)
	_check(game.inventory_ui is UpgradeUI, "upgrade window opened")
	await _shot("20_upgrades")
	for u in ["cannons", "strong_door", "extra_door"]:
		for row in game.inventory_ui._rows:
			if row.upgrade.id == u:
				row.button.pressed.emit()
		await _wait(0.4)
		castle = game.building_by_id(1)
		_check(Items.has_upgrade(castle, u), "bought " + u)
	_check(Items.count(Net.chest, "iron") == 19 and Items.count(Net.chest, "wood") == 200, "paid from the chest (%d iron, %d wood left)" % [Items.count(Net.chest, "iron"), Items.count(Net.chest, "wood")])
	Net.c_upgrade.rpc_id(1, 1, "moat")
	await _wait(0.4)
	_check(not Items.has_upgrade(game.building_by_id(1), "moat"), "one iron short: no moat")
	game.open_chest_from_chair(1)
	await _wait(0.4)
	_check(player.sitting and game.inventory_ui.chest_mode and not game.inventory_ui is UpgradeUI, "chest opened from the chair")
	Net.c_chest_move.rpc_id(1, 1, Items.TOTAL_SLOTS + 15)
	await _wait(0.3)
	var house: Dictionary = game.building_by_id(2)
	var chest: Dictionary = game.building_by_id(3)
	var in_house: float = chest.y - house.y
	Net.c_upgrade.rpc_id(1, 1, "moat")
	await _wait(1.0)
	castle = game.building_by_id(1)
	_check(Items.has_upgrade(castle, "moat"), "bought the moat")
	_check(Items.count(Net.chest, "iron") == 9 and Items.count(Net.chest, "wood") == 0, "moat paid with 20 iron and 200 wood")
	game._toggle_inventory()
	player.stand_up()
	_check(absf(game.building_by_id(3).y - game.building_by_id(2).y - in_house) < 0.01, "chest is still on the floor of the house by the moat")
	# all the way around: water level with a bed below it, and a bank to walk on
	var wet := 0
	var dry := 0
	for k in 160:
		var a := k * TAU / 160.0
		var out := Vector3(cos(a), 0, sin(a)) / maxf(absf(cos(a)), absf(sin(a)))
		var m := _world(out * 11.0)
		if gen.ground_y(m.x, m.z) < castle.y + Items.MOAT_WATER - 1.0:
			wet += 1
		var o := _world(out * 14.4)
		if gen.ground_y(o.x, o.z) > castle.y + Items.MOAT_WATER + 0.2:
			dry += 1
	_check(wet > 135 and dry == 160, "water around the castle (%d of 160 points, bank %d)" % [wet, dry])
	_check(not game.placement_ok("campfire", _world(Vector3(-11, 0, 0))), "nobody can build in the moat")
	await _view(Vector3(-20, 13, -27), "21_moat")
	await _view(Vector3(26, 8, 14), "22_moat_house")
	# over the bridge, through both gates
	_put(Vector3(0, 0.3, -20.0))
	await _wait(0.5)
	_check(await _walk(Vector3(0.0, 0, -12.0)), "onto the drawbridge (y %.2f)" % _local().y)
	await _walk(Vector3(0, 0, -8.6), 2.0)
	await _use("door", 0)
	await _wait(0.7)
	_check(await _walk(Vector3(0, 0, -6.6)), "through the first gate")
	await _use("door", 2)
	await _wait(0.7)
	_check(await _walk(Vector3(0, 0, -4.4)), "through the extra gate")
	_check(await _walk(Vector3(0, 0, -3.6)) and await _walk(Vector3(3.2, 0, -3.6)) and await _walk(Vector3(3.2, 0, -5.5)), "to the winch")
	await _look(Vector3(0, 1, -8), -0.15)
	await _shot("23_gates")
	await _use("bridge", 3)
	await _wait(1.5)
	_check(Items.door_state(castle, 3) == 1, "drawbridge is up")
	await _view(Vector3(-10, 5, -24), "24_bridge_up")
	# into the water, and out again on the far side
	_put(Vector3(-4, 0.2, -11.0))
	await _wait(1.5)
	_check(_local().y < Items.MOAT_WATER - 0.8, "in the water (y %.2f)" % _local().y)
	await _shot("25_water")
	Input.action_press("jump")
	var out_there := await _walk_world(_world(Vector3(-4, 0, -15.0)), 6.0)
	Input.action_release("jump")
	await _wait(0.8)
	_check(out_there or _local().z < -14.0 and _local().y > -1.0, "climbed out of the moat (%s)" % _local())
	_put(Vector3(1.0, 0.0, -16.5))
	await _wait(0.4)
	await _use("bridge", 3)
	await _wait(1.5)
	_check(Items.door_state(castle, 3) == 0, "lever lowers the drawbridge again")
	# after coming back the world looks the same
	var probe := _world(Vector3(-11, 0, 4))
	var before := gen.ground_y(probe.x, probe.z)
	var y: float = castle.y
	Net.c_leave_kingdom.rpc_id(1)
	await _wait(0.3)
	Net.c_join_kingdom.rpc_id(1, PIN)
	await Net.world_init
	await _wait(1.5)
	game = get_child(0).current
	player = game.player
	castle = game.building_by_id(1)
	_check(absf(game.gen.ground_y(probe.x, probe.z) - before) < 0.001 and absf(castle.y - y) < 0.001, "moat is still there after joining again")
	_check(Items.UPGRADES.all(func(u): return Items.has_upgrade(castle, u.id)), "all upgrades kept")


func _cannons() -> void:
	var shots := [0]
	var kills := [0]
	var pictured := false
	Net.cannon_shot.connect(func(_i, _k, _p): shots[0] += 1)
	Net.animal_removed.connect(func(_id, killed): if killed: kills[0] += 1)
	_put(Vector3(4.0, 4.6, -6.7))
	player.yaw = float(castle.rot) - PI / 2 + 0.3
	player.pitch = -0.15
	var t0 := Time.get_ticks_msec()
	while kills[0] == 0 and Time.get_ticks_msec() - t0 < 45000:
		await _wait(0.03)
		if shots[0] > 0 and not pictured:
			pictured = true
			await _shot("26_cannons")
	_check(shots[0] > 0 and kills[0] > 0, "cannons shot shadow bushes (%d shots, %d killed)" % [shots[0], kills[0]])
	_check(Net.health >= Items.MAX_HP - 0.1, "nobody bit the player on the wall")


## A picture from a point next to the castle, looking at it.
func _view(from: Vector3, name: String) -> void:
	var cam := Camera3D.new()
	add_child(cam)
	var at := _world(from)
	at.y = maxf(at.y, game.gen.ground_y(at.x, at.z) + 2.0)
	cam.look_at_from_position(at, _world(Vector3(0, 1, 0)))
	cam.current = true
	await _wait(0.3)
	await _shot(name)
	player.camera.current = true
	cam.queue_free()


# ---------------------------------------------------------------- helpers

func _world(local: Vector3) -> Vector3:
	return Items.to_world(castle, local)


func _local() -> Vector3:
	return Basis(Vector3.UP, -float(castle.rot)) * (player.global_position - Vector3(castle.x, castle.y, castle.z))


func _put(local: Vector3) -> void:
	player.global_position = _world(local)
	player.velocity = Vector3.ZERO


func _look(local: Vector3, pitch: float) -> void:
	var d: Vector3 = _world(local) - player.global_position
	player.yaw = atan2(-d.x, -d.z)
	player.pitch = pitch
	await _wait(0.4)


func _walk(local: Vector3, limit: float = 6.0) -> bool:
	return await _walk_world(_world(local), limit)


## Walks with the real controls, true if the player got there (height included).
func _walk_world(to: Vector3, limit: float) -> bool:
	var t := 0.0
	Input.action_press("move_forward")
	var there := false
	while t < limit:
		Input.action_press("move_forward") # again: losing the window focus lets go of it
		var d: Vector3 = to - player.global_position
		if Vector2(d.x, d.z).length() < 0.2:
			there = true
			break
		player.yaw = atan2(-d.x, -d.z)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	Input.action_release("move_forward")
	for k in 12:
		await get_tree().physics_frame
	if absf(to.y - player.global_position.y) > 0.5 and to.y != 0.0:
		there = false
	if not there:
		print("  stopped at ", _local())
	return there


func _use(kind: String, idx: int) -> void:
	var use: Dictionary = game.nearest_use(player.global_position)
	_check(use.get("kind", "") == kind and use.get("idx", -1) == idx, "%s %d in reach" % [kind, idx])
	if use.is_empty():
		print("  nothing to use at ", _local())
	player._interact()
	await _wait(0.2)


func _slot_of(id: String) -> int:
	for i in Net.inventory.size():
		if not Net.inventory[i].is_empty() and Net.inventory[i].id == id:
			return i
	return -1


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failed += 1


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
