extends Node3D
# Plays through a finished castle in the real game (windowed): gate, stairs, chair, upgrades,
# chests and a house door. Starts its own server with a prepared kingdom, so it needs an
# empty user folder and refuses to run on your real saves:
#   HOME=/some/empty/folder godot --path . res://tests/castle_play_test.tscn -- /folder/for/screenshots stairs 24601
# Parts: stairs, chests, house, upgrades, cannons, catapult, ores (mining in a cave), menu (save slots),
# craft (ore tools, rings and their slot), anvil (reforging swords),
# plant (whip plants), map (minimap, needs no sight of the castle). Each takes well under a minute, and they can run at the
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
	if part == "menu":
		await _menu(main)
		_finish()
		return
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
		"catapult":
			await _catapult()
		"cannons":
			await _cannons()
		"plant":
			await _plant()
		"map":
			await _map()
		"anvil":
			await _anvil()
		"craft":
			await _craft()
		"ores":
			await _ores()
		_:
			_check(false, "unknown part " + part)
	_finish()


func _finish() -> void:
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
	inv[3] = Items.make_stack("pickaxe", 1)
	var removed := {}
	for n in gen.nodes_near(p, 16.0):
		removed[str(n.id)] = 1.0e12
	var got := {"id": 1, "type": "castle", "x": p.x, "y": gen.building_y("castle", p.x, p.z, 0.6), "z": p.z, "rot": 0.6, "owner": "nobody", "got": Items.def("castle").build_cost}
	var buildings: Array = [got]
	var chests := {}
	if part == "catapult":
		got["upgrades"] = {"catapult": true}
	if part == "cannons":
		got["upgrades"] = {"cannons": true}
	if part == "upgrades":
		chests["1"] = [Items.make_stack("iron", 64), Items.make_stack("iron", 64), Items.make_stack("iron", 31), Items.make_stack("stone", 40)]
		for k in 8:
			chests["1"].append(Items.make_stack("wood", 60 if k < 7 else 30))
		# a house with a chest in it, right where the moat goes
		var h := Items.to_world(got, Vector3(14.0, 0, 3.0))
		h.y = gen.building_y("house", h.x, h.z, 0.6)
		buildings.append({"id": 2, "type": "house", "x": h.x, "y": h.y, "z": h.z, "rot": 0.6, "owner": "nobody"})
		buildings.append({"id": 3, "type": "chest", "x": h.x, "y": h.y + 0.07, "z": h.z, "rot": 0.6, "owner": "nobody", "indoor": true})
	if part == "craft":
		var k := 0
		for id in ["wood", "copper", "iron", "gold", "emerald", "diamond", "ruby"]:
			inv[k] = Items.make_stack(id, 40)
			k += 1
		inv.resize(Items.TOTAL_SLOTS) # like a save from before there were rings
		var w := Items.to_world(got, Vector3(-3, 0, -3))
		buildings.append({"id": 2, "type": "workbench", "x": w.x, "y": got.y, "z": w.z, "rot": 0.6, "owner": "nobody"})
	if part == "plant":
		inv[0] = Items.make_stack("axe", 1)
	if part == "anvil":
		inv[0] = Items.make_stack("iron", 20)
		inv[1] = Items.make_stack("iron_sword", 1)
		inv[1].d = 100
		inv[2] = {}
		inv[3] = {}
		var w := Items.to_world(got, Vector3(-3, 0, -3))
		buildings.append({"id": 2, "type": "anvil", "x": w.x, "y": got.y, "z": w.z, "rot": 0.6, "owner": "nobody"})
	var kingdoms := {PIN: {
		"pin": PIN, "owner": "nobody", "seed": 777, "removed": removed, "next_bid": 4, "time": 0.6 if part in ["cannons", "catapult"] else 0.3, "day": 1,
		"buildings": buildings, "chests": chests,
		"players": {"tester": {"inv": inv, "sel": 4, "hunger": 100.0, "hp": 40.0 if part == "craft" else 100.0, "pos": [p.x, 60.0, p.z]}},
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


## Saves in the menu: start two kingdoms with the real buttons, both stay listed.
func _menu(main) -> void:
	for n in 2:
		main.current._show_kingdoms()
		await _wait(0.4)
		var empty: Array = _slots(main).filter(func(b): return b.text == tr("KINGDOM_SLOT_EMPTY") % (n + 1))
		_check(empty.size() == 1, "save %d is empty" % (n + 1))
		empty[0].pressed.emit()
		await Net.world_init
		await _wait(1.0)
		main.leave_game()
		await _wait(0.6)
	main.current._show_kingdoms()
	await _wait(0.6)
	await _shot("menu_saves")
	_check(Net.my_kingdoms.size() == 2, "two saves")
	var pin: String = Net.my_kingdoms[0].pin
	_slots(main)[0].pressed.emit()
	await Net.world_init
	_check(Net.current_pin == pin, "save 1 opens the first kingdom")


func _slots(main) -> Array:
	return main.current._overlay.find_children("*", "Button", true, false)


func _plant() -> void:
	# the closest tree with a plant
	var tree := {}
	for n in game.gen.nodes_near(Vector3(castle.x, 0, castle.z), 150.0):
		if n.type in ["tree", "big_tree"] and int(n.seed) % ServerLogic.PLANT_ONE_IN == 0:
			var p := ServerLogic.plant_spot(game.gen, n)
			if p != Vector3.INF and p.distance_to(_world(Vector3.ZERO)) > 25.0 and (tree.is_empty() or n.pos.distance_to(_world(Vector3.ZERO)) < tree.pos.distance_to(_world(Vector3.ZERO))):
				tree = n
	_check(not tree.is_empty(), "there is a tree with a plant")
	var spot := ServerLogic.plant_spot(game.gen, tree)
	var out: Vector3 = (spot - tree.pos) * Vector3(1, 0, 1)
	out = out.normalized()
	var id := -1
	for k in 60:
		_stand(spot + out * 14.0)
		await _wait(0.2)
		for i in game._animals:
			if game._animals[i].type == "plant" and game._animals[i].pos.distance_to(spot) < 0.5:
				id = i
		if id >= 0:
			break
	_check(id >= 0, "a plant grows next to the tree")
	if id < 0:
		return
	# too far away for its vines, but awake
	_stand(spot + out * 8.2)
	await _wait(3.0)
	_check(Net.health > 99.0, "8 m away is safe")
	_check(game._animals[id].moving == 2.0, "it noticed the player")
	await _plant_shot(spot, out, "plant_awake")
	# within reach of the vines, but out of reach for the axe
	_stand(spot + out * 5.8)
	for k in 40:
		await _wait(0.05)
		if game._animals[id].moving == 3.0:
			break
	_check(game._animals[id].moving == 3.0 and Net.health > 99.0, "raises its vines first")
	await _wait(0.2)
	await _plant_shot(spot, out, "plant_raised", 0.0)
	for k in 40:
		await _wait(0.05)
		if Net.health < 95.0:
			break
	_check(absf(Net.health - 88.0) < 2.0, "the lash hits from 5.8 m (health %.0f)" % Net.health)
	await _wait(0.1)
	await _plant_shot(spot, out, "plant_lash", 0.0)
	# dodge: step back as soon as the vines go up
	_stand(spot + out * 8.2)
	await _wait(2.5)
	var before := Net.health
	_stand(spot + out * 6.0)
	for k in 60:
		await get_tree().process_frame
		if game._animals[id].moving == 3.0:
			break
	_stand(spot + out * 8.2)
	await _wait(1.0)
	_check(Net.health >= before - 0.1, "stepping back in time dodges it")
	_check(game._animals[id].pos.distance_to(spot) < 0.1, "it never moves")
	# 6 hits with an axe, seen from the player: aimed with the crosshair
	Net.c_select.rpc_id(1, 0)
	await _wait(0.3)
	var swings := 0
	while game._animals.has(id) and swings < 12:
		_stand(spot + out * 2.0)
		player.yaw = atan2(out.x, out.z)
		player.pitch = -0.15
		await _wait(0.1)
		if not game._animals.has(id):
			break
		swings += 1
		player._primary()
		await _wait(0.4)
	_check(swings >= 6 and swings <= 8, "the axe kills it with 6 hits (%d swings)" % swings)
	await _wait(0.3)
	_check(game._drops.values().any(func(d): return d.item == "wood"), "it drops wood")
	_check(Items.plant_damage("axe") == 3 and Items.plant_damage("iron_sword") == 5 and Items.plant_damage("pickaxe") == 1 and Items.plant_damage("") == 1, "axe and sword hurt it most")


func _map() -> void:
	var map = game.hud.map
	await _wait(4.0) # a window in the background draws fewer frames
	_check(map._tiles.size() >= 16, "the land is painted (%d tiles)" % map._tiles.size())
	_check(map.deaths.is_empty(), "no deaths yet")
	_check(map._on_map(player.global_position.x, player.global_position.z).distance_to(Vector2(110, 110)) < 0.5, "the player is in the middle")
	await _shot("map_castle")
	# the castle is out of range
	_stand(_world(Vector3.ZERO) + Vector3(100, 0, 60))
	await _wait(3.0)
	await _shot("map_far")
	# let a whip plant defeat the player
	var spot := Vector3.INF
	for n in game.gen.nodes_near(Vector3(castle.x, 0, castle.z), 150.0):
		if n.type in ["tree", "big_tree"] and int(n.seed) % ServerLogic.PLANT_ONE_IN == 0:
			var p := ServerLogic.plant_spot(game.gen, n)
			if p != Vector3.INF and p.distance_to(_world(Vector3.ZERO)) > 25.0:
				spot = p
				break
	var died := [false]
	Net.respawned.connect(func(_p): died[0] = true)
	_stand(spot + Vector3(0, 0, 14))
	await _wait(2.0)
	for k in 120:
		if died[0]:
			break
		_stand(spot + Vector3(0, 0, 3))
		await _wait(0.25)
	_check(died[0] and map.deaths.size() == 1, "defeated once")
	if map.deaths.is_empty():
		return
	_check(Vector2(map.deaths[0][0] - spot.x, map.deaths[0][1] - spot.z).length() < 5.0, "the skull is at the right place")
	await _wait(2.0)
	await _shot("map_skull_far")
	_stand(spot + Vector3(0, 0, 25))
	await _wait(2.5)
	await _shot("map_skull")
	# only the last ones are kept
	for k in 9:
		map.add_death(Vector3(k, 0, k))
	_check(map.deaths.size() == Items.DEATHS_SHOWN and map.deaths[-1][0] == 8.0, "shows the last 5")
	# still there after coming back
	var got := []
	Net.world_init.connect(func(d): got.append(d.me.deaths), CONNECT_ONE_SHOT)
	Net.c_leave_kingdom.rpc_id(1)
	await _wait(0.5)
	Net.c_join_kingdom.rpc_id(1, PIN)
	await _wait(2.0)
	_check(got.size() == 1 and got[0].size() == 1 and Vector2(got[0][0][0] - spot.x, got[0][0][1] - spot.z).length() < 5.0, "the server remembers it")


func _stand(pos: Vector3) -> void:
	pos.y = game.gen.floor_at(pos) + 0.1
	player.global_position = pos
	player.velocity = Vector3.ZERO


func _plant_shot(spot: Vector3, out_dir: Vector3, name: String, settle := 0.3) -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 60
	var side := out_dir.cross(Vector3.UP)
	cam.look_at_from_position(spot + side * 7.5 + out_dir * 3.0 + Vector3(0, 2.8, 0), spot + out_dir * 3.0 + Vector3(0, 1.2, 0))
	cam.current = true
	if settle > 0.0:
		await _wait(settle)
	await _shot(name)
	player.camera.current = true
	cam.queue_free()


func _anvil() -> void:
	_put(Vector3(-3, 0.3, -1.4))
	await _look(Vector3(-3, 0, -3), -0.35)
	await _shot("anvil")
	await _use("anvil", 0)
	await _wait(0.5)
	_check(Net.held_item_id() == "iron_sword", "the sword is taken into the hand")
	var iron := 20
	for shape in ["longsword", "katana", "ottoman", ""]:
		for row in game.inventory_ui._rows:
			if row.shape == shape:
				_check(not row.button.disabled, "can reforge to '%s'" % shape)
				row.button.pressed.emit()
		await _wait(0.4)
		iron -= 2
		_check(Net.held_item_id() == Items.reshaped("iron_sword", shape) and Net.inventory[1].d == 100, "is now %s, as worn as before" % Net.held_item_id())
		_check(Items.count(Net.inventory, "iron") == iron, "took 2 iron")
		_check(tr(Items.name_key(Net.held_item_id())).find("ITEM_") < 0, "it is called " + tr(Items.name_key(Net.held_item_id())))
		if shape == "katana":
			await _shot("anvil_window")
		if shape != "":
			game._toggle_inventory()
			await _use("anvil", 0)
	game._toggle_inventory()
	_put(Vector3(5, 0.3, 5))
	await _wait(0.4)
	Net.c_craft.rpc_id(1, "@katana")
	await _wait(0.4)
	_check(Net.held_item_id() == "iron_sword", "only next to the anvil")
	# the ottoman sword also hurts the closest second enemy of the same kind
	var logic = ServerLogic.new()
	var foes := {}
	for f in [[1, "golem", 0.0], [2, "golem", 2.0], [3, "golem", 1.0], [4, "bear", 0.5], [5, "golem", 9.0]]:
		foes[f[0]] = {"type": f[1], "pos": Vector3(f[2], 0, 0), "hp": 18}
	logic.runtime["x"] = {"animals": foes, "peers": {}}
	logic._sweep("x", foes[1], "iron_sword@katana", 4)
	_check(foes.values().all(func(f): return f.hp == 18), "a katana only hits one enemy")
	logic._sweep("x", foes[1], "iron_sword@ottoman", 4)
	_check(foes[3].hp == 14 and foes[1].hp == 18 and foes[2].hp == 18 and foes[4].hp == 18, "the ottoman sword cuts one more")
	logic.runtime.clear()
	logic.free()
	# hits a cow (30 hp) needs with an iron sword: 10 damage, long sword 13, katana 8
	_check(Items.hunt_damage("iron_sword@longsword") == 13 and Items.hunt_damage("iron_sword@katana") == 8 and Items.hunt_damage("iron_sword") == 10, "damage of the shapes")


func _make(id: String) -> bool:
	Net.c_craft.rpc_id(1, id)
	await _wait(0.25)
	return _slot_of(id) >= 0


func _craft() -> void:
	_check(Net.inventory.size() == Items.ALL_SLOTS, "an old save gets the ring slot")
	_put(Vector3(-3, 0.3, -1.6))
	await _wait(0.6)
	for id in ["ring_healing", "ring_protection", "ring_strength", "copper_pickaxe", "iron_sword", "gold_axe", "emerald_axe", "diamond_pickaxe", "diamond_sword"]:
		_check(await _make(id), "made " + id)
	_check(Items.count(Net.inventory, "ruby") == 37 and Items.count(Net.inventory, "gold") == 28, "3 rings took 3 rubies and 9 gold, the axe 3 gold")
	_check(Items.RECIPES.all(func(r): return not r.cost.has("ruby") or Items.def(r.id).kind == "accessory"), "rubies are only for rings")
	var ring := Items.ACCESSORY_SLOT
	Net.c_move_slot.rpc_id(1, _slot_of("iron_sword"), ring)
	await _wait(0.3)
	_check(Net.inventory[ring].is_empty(), "no sword in the ring slot")
	# without a ring, then with the one for healing
	await _wait(5.0)
	var hp := Net.health
	await _wait(4.0)
	var slow := Net.health - hp
	Net.c_move_slot.rpc_id(1, _slot_of("ring_healing"), ring)
	await _wait(2.1)
	hp = Net.health
	await _wait(4.0)
	_check(Net.health - hp > slow * 2.0 and slow > 0.0, "healing: %.1f instead of %.1f health in 4 s" % [Net.health - hp, slow])
	Net.c_move_slot.rpc_id(1, ring, _slot_of("wood"))
	await _wait(0.3)
	_check(not Net.inventory[ring].is_empty() and Net.inventory[ring].id == "ring_healing", "wood can't be swapped into the ring slot")
	await _shot("craft_hotbar")
	_check(game.hud._slots.size() == Items.HOTBAR_SIZE, "no ring slot in the hotbar while playing")
	_check(Models.held_item("ring_healing").get_child_count() == 0, "a ring is never shown on the player")
	game._toggle_inventory()
	await _wait(0.5)
	await _shot("craft_inventory")
	var ui = game.inventory_ui
	ui._on_slot(ring, MOUSE_BUTTON_RIGHT)
	await _wait(0.3)
	_check(Net.inventory[ring].is_empty() and _slot_of("ring_healing") >= 0, "right click takes the ring off")
	ui._on_slot(_slot_of("ring_strength"), MOUSE_BUTTON_RIGHT)
	await _wait(0.3)
	_check(_slot_of("ring_strength") == ring, "right click puts a ring on")
	game._toggle_inventory()
	player._interact()
	await _wait(0.5)
	await _shot("craft_station")
	if game.inventory_ui:
		game._toggle_inventory()
	# a cow has 30 hp: an iron sword (10) with the ring (15) needs 2 hits instead of 3
	Net.c_move_slot.rpc_id(1, _slot_of("iron_sword"), 0)
	Net.c_select.rpc_id(1, 0)
	await _wait(0.3)
	_check(await _hits("cow", 5) == 2, "strength: iron sword kills a cow with 2 hits")
	# a bear takes 14 health, 9.8 with the ring for protection
	Net.c_move_slot.rpc_id(1, _slot_of("ring_protection"), ring)
	await _wait(0.3)
	var before := Net.health
	await _hits("bear", 1)
	for k in 60:
		if Net.health < before - 5.0:
			break
		await _wait(0.1)
	# up to 3.5 health came back since the last update; without the ring it would be more than 10.4
	var took := before - Net.health
	_check(took > 6.2 and took < 10.3, "protection: a bear takes %.1f health" % (before - Net.health))


## Walks up to the closest animal of a type and hits it, at most n times. Returns the hits.
func _hits(type: String, n: int) -> int:
	var id := -1
	for i in game._animals:
		if game._animals[i].type == type and (id < 0 or game._animals[i].root.global_position.distance_to(player.global_position) < game._animals[id].root.global_position.distance_to(player.global_position)):
			id = i
	if id < 0:
		return -1
	for k in n:
		if not game._animals.has(id):
			return k
		player.global_position = game._animals[id].root.global_position + Vector3(1.0, 0.3, 0)
		await _wait(0.2)
		Net.c_attack.rpc_id(1, "animal", id)
		await _wait(0.35)
	return n


## Mines ores in a cave with the real camera, crosshair and attack.
func _ores() -> void:
	var gen: WorldGen = game.gen
	var cave := {}
	for r in range(2, 20):
		for cx in range(-r, r + 1):
			for cz in range(-r, r + 1):
				if cave.is_empty():
					cave = gen.chunk_cave(Vector2i(cx, cz))
	Net.c_select.rpc_id(1, 3)
	var mined := 0
	var tried := 0
	for ore in cave.ores.slice(0, 5):
		tried += 1
		var before := Items.count(Net.inventory, ore.type)
		# stand towards the middle of the closest room or tunnel
		var side := Vector3.ZERO
		var best := INF
		for part in cave.parts:
			var c := Geometry3D.get_closest_point_to_segment(ore.pos, part.a, part.b)
			if c.distance_to(ore.pos) < best:
				best = c.distance_to(ore.pos)
				side = c - ore.pos
		side.y = 0
		var at: Vector3 = ore.pos + side.normalized() * 1.9
		at.y = gen.floor_at(at) + 0.2
		player.global_position = at
		player.velocity = Vector3.ZERO
		await _wait(1.5)
		for k in 60:
			var to: Vector3 = ore.pos + Vector3(0, 0.6, 0) - player.camera.global_position
			player.yaw = atan2(-to.x, -to.z)
			player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
			await get_tree().process_frame
		var hit: Dictionary = player.aim()
		print("  %s: aims at %s" % [ore.type, hit.collider.get_meta("kind", "rock") if not hit.is_empty() else "nothing"])
		if tried == 1:
			await _shot("ore")
		var hits := [0]
		var count := func(id: int): if id == ore.id: hits[0] += 1
		Net.node_hit.connect(count)
		for k in 40: # a golem in the way takes a few swings too, or sends the player home
			if player.global_position.distance_to(at) > 5.0:
				player.global_position = at
				player.velocity = Vector3.ZERO
				await _wait(0.5)
				var to: Vector3 = ore.pos + Vector3(0, 0.6, 0) - player.camera.global_position
				player.yaw = atan2(-to.x, -to.z)
				player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
			player._primary()
			await _wait(0.5)
			if game._removed.has(str(ore.id)):
				break
		Net.node_hit.disconnect(count)
		print("  %d hits of %d, broken: %s, health %d" % [hits[0], Items.NODES[ore.type].hits, game._removed.has(str(ore.id)), Net.health])
		for id in game._drops.keys():
			Net.c_pickup.rpc_id(1, id)
		await _wait(0.4)
		if Items.count(Net.inventory, ore.type) > before:
			mined += 1
	_check(mined == tried, "mined %d of %d ores" % [mined, tried])


func _chests() -> void:
	_put(Vector3(1.6, 9.1, 3.6))
	await _wait(0.4)
	await _use("chest", 0)
	await _wait(0.5)
	_check(game.inventory_ui != null and game.inventory_ui.chest_mode, "chest opened")
	_check(Net.chest.size() == 20, "chest has %d slots" % Net.chest.size())
	Net.c_chest_move.rpc_id(1, 1, Items.ALL_SLOTS + 19)
	await _wait(0.3)
	_check(Items.count(Net.chest, "iron") == 10 and Items.count(Net.inventory, "iron") == 0, "iron moved into the chest")
	await _shot("7_chest")
	Net.c_chest_move.rpc_id(1, Items.ALL_SLOTS + 19, 1)
	await _wait(0.3)
	_check(Items.count(Net.chest, "iron") == 0 and Items.count(Net.inventory, "iron") == 10, "and back")
	Net.c_chest_move.rpc_id(1, 0, 99)
	Net.c_chest_move.rpc_id(1, 0, Items.ALL_SLOTS + 3)
	await _wait(0.3)
	game._toggle_inventory()
	await _wait(0.2)
	Net.c_chest_move.rpc_id(1, 1, Items.ALL_SLOTS)
	await _wait(0.3)
	_check(Items.count(Net.inventory, "iron") == 10, "a closed chest takes nothing")
	await _use("chest", 0)
	await _wait(0.4)
	_check(Items.count(Net.chest, "wood") == 64, "contents stay in the chest")
	Net.c_chest_move.rpc_id(1, Items.ALL_SLOTS + 3, 0)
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
	for u in ["cannons", "catapult", "strong_door", "extra_door"]:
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
	Net.c_chest_move.rpc_id(1, 1, Items.ALL_SLOTS + 19)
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


func _catapult() -> void:
	var shots := []
	var kills := []
	Net.cannon_shot.connect(func(_i, k, p): if k == Items.CATAPULT_IDX: shots.append(p))
	Net.animal_removed.connect(func(id, killed): if killed: kills.append(id))
	# it leaves room to walk past, and nobody walks through it
	_put(Vector3(2.0, 0.2, -4.6))
	await _wait(0.4)
	_check(await _walk(Vector3(2.4, 0, -0.8)), "past the catapult")
	await _walk(Items.CATAPULT, 1.5)
	_check(Vector2(_local().x - Items.CATAPULT.x, _local().z - Items.CATAPULT.z).length() > 1.0, "it is solid (%s)" % _local())
	_check(not game.placement_ok("chest", _world(Items.CATAPULT)), "nothing can be put on it")
	_put(Vector3(4.0, 4.6, -6.7))
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(_world(Vector3(-2.5, 3.6, -5.5)), _world(Items.CATAPULT + Vector3(0, 1.4, 0)))
	cam.current = true
	await _wait(0.2)
	await _shot("27_catapult")
	var t0 := Time.get_ticks_msec()
	var pictured := false
	while (kills.is_empty() or shots.size() < 2) and Time.get_ticks_msec() - t0 < 60000:
		await _wait(0.03)
		if shots.size() > 0 and not pictured:
			pictured = true
			await _wait(0.1)
			await _shot("28_thrown")
	_check(shots.size() >= 2 and not kills.is_empty(), "boulders hit (%d thrown, %d killed)" % [shots.size(), kills.size()])
	_check(shots.all(func(p): return Vector2(p.x - castle.x, p.z - castle.z).length() > Items.CATAPULT_MIN - 0.1), "none on the castle")
	cam.queue_free()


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
