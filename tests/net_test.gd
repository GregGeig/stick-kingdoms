extends Node
# Headless test against a running server:
#   godot --headless --path . -- --server   (other terminal)
#   godot --headless --path . res://tests/net_test.tscn

var world: Dictionary
var gen: WorldGen
var drops := {}


var _placed: Array = [] # buildings this test placed, so new spots don't overlap them


func _ready() -> void:
	Net.remember_login = false
	Net.drop_added.connect(func(id, item, n, pos): drops[id] = {"item": item, "pos": pos})
	Net.drop_removed.connect(func(id): drops.erase(id))
	Net.toast.connect(func(k, a): print("toast: ", k, " ", a))
	# optional server address after --, e.g. wss://host/stick-kingdoms
	var args := OS.get_cmdline_user_args()
	Net.connect_to(args[0] if args.size() > 0 else "127.0.0.1")
	await Net.connection_ok
	var user := "tester%d" % (randi() % 100000)
	Net.c_register.rpc_id(1, user, "secret1")
	var res: Array = await Net.auth_result
	_check(res[0], "register " + str(res))
	Net.c_create_kingdom.rpc_id(1)
	await Net.kingdom_result
	world = await Net.world_init
	print("kingdom pin: ", world.pin, " seed ", world.seed)
	_check(world.pin.length() == 6, "pin length")
	gen = WorldGen.new(int(world.seed))
	_check(Net.inventory.all(func(st): return st.is_empty()), "no starting tools")
	await _gather("stick", 2)
	await _gather("small_rock", 2)
	_check(Items.count(Net.inventory, "wood") == 2, "2 sticks give 2 wood")
	_check(Items.count(Net.inventory, "stone") == 2, "2 small rocks give 2 stone")
	await _harvest("tree", 3, "")
	await _harvest("stone", 3, "")
	print("inv: ", Net.inventory.slice(0, 6))
	_check(Items.count(Net.inventory, "wood") == 11, "3 trees give 9 wood")
	_check(Items.count(Net.inventory, "stone") == 11, "3 big rocks give 9 stone")
	Net.c_craft.rpc_id(1, "sword")
	await get_tree().create_timer(0.3).timeout
	_check(Items.count(Net.inventory, "sword") == 0, "sword needs station")
	Net.c_craft.rpc_id(1, "workbench")
	await Net.inventory_changed
	_check(Items.count(Net.inventory, "workbench") == 1, "crafted workbench")
	var slot := _slot_of("workbench")
	var p := _free_spot()
	Net.c_state.rpc_id(1, p + Vector3(3, 0, 0), 0.0, 0.0)
	await get_tree().create_timer(0.2).timeout
	Net.c_place.rpc_id(1, slot, p, 0.0)
	var b: Dictionary = await Net.building_added
	_check(b.type == "workbench", "placed workbench")
	_placed.append(b)
	# a few metres away is not enough: you have to stand at the station
	Net.c_state.rpc_id(1, p + Vector3(7, 0, 0), 0.0, 0.0)
	await get_tree().create_timer(0.3).timeout
	Net.c_craft.rpc_id(1, "sword")
	await get_tree().create_timer(0.3).timeout
	_check(Items.count(Net.inventory, "sword") == 0, "sword needs you to stand at the station")
	Net.c_state.rpc_id(1, p + Vector3(2, 0, 0), 0.0, 0.0)
	await get_tree().create_timer(0.3).timeout
	Net.c_craft.rpc_id(1, "sword")
	await get_tree().create_timer(0.3).timeout
	_check(Items.count(Net.inventory, "sword") == 1, "crafted sword near station")
	for tool in ["axe", "pickaxe"]:
		Net.c_craft.rpc_id(1, tool)
		await get_tree().create_timer(0.3).timeout
		_check(Items.count(Net.inventory, tool) == 1, "crafted %s near station" % tool)
	_infinite_world_checks()
	await _hunt_test()
	await _cave_test()
	await _castle_test()
	await _night_test()
	print("ALL TESTS PASSED")
	get_tree().quit(0)


func _slot_of(id: String) -> int:
	for i in Net.inventory.size():
		if not Net.inventory[i].is_empty() and Net.inventory[i].id == id:
			return i
	return -1


func _free_spot() -> Vector3:
	for r in range(4, 40):
		for a in 16:
			var v := Vector3(cos(a * TAU / 16) * r, 0, sin(a * TAU / 16) * r)
			v.y = gen.ground_y(v.x, v.z)
			if Net.server == null and preload("res://scripts/server/server.gd").placement_ok([], gen, {}, "workbench", v):
				return v
	return Vector3.ZERO


## Trees and stones around spawn, nearest first.
func _nodes_by_distance() -> Array:
	var list := gen.nodes_near(Vector3.ZERO, 120.0)
	list.sort_custom(func(a, b): return a.pos.length() < b.pos.length())
	return list


## The world is endless: far-away chunks generate on demand, the same way every time,
## and a node can be found again from its id alone.
func _infinite_world_checks() -> void:
	for spot in [Vector3(5000, 0, -7000), Vector3(-123456, 0, 98765)]:
		var near := gen.nodes_near(spot, 60.0)
		_check(near.size() > 0, "trees/stones far away at %s (%d)" % [spot, near.size()])
		var again := WorldGen.new(gen.seed_value).nodes_near(spot, 60.0)
		_check(again.size() == near.size() and again[0].id == near[0].id and again[0].pos == near[0].pos, "far chunk is deterministic")
		_check(gen.node_by_id(near[0].id).pos == near[0].pos, "node found from its id")
		_check(absf(gen.ground_y(spot.x, spot.z)) < 80.0, "ground exists far away")


## Caves: ores need a pickaxe, and mining one drops the matching item.
func _cave_test() -> void:
	var cave := {}
	for r in range(2, 30):
		for cx in range(-r, r + 1):
			for cz in range(-r, r + 1):
				if cave.is_empty():
					cave = gen.chunk_cave(Vector2i(cx, cz))
	_check(not cave.is_empty() and cave.ores.size() >= 5, "found a cave with %d ores" % cave.get("ores", []).size())
	var ore: Dictionary = cave.ores[0]
	await _stand(ore.pos + Vector3(1.2, 0, 0))
	# by hand: refused
	var empty := -1
	for i in Items.HOTBAR_SIZE:
		if Net.inventory[i].is_empty():
			empty = i
			break
	Net.c_select.rpc_id(1, empty)
	await get_tree().create_timer(0.2).timeout
	var before := Items.count(Net.inventory, ore.type)
	for h in 12:
		Net.c_attack.rpc_id(1, ore.type, ore.id)
		await get_tree().create_timer(0.35).timeout
	_check(not drops.values().any(func(d): return d.item == ore.type), "%s cannot be mined by hand" % ore.type)
	# with the pickaxe
	Net.c_select.rpc_id(1, _slot_of("pickaxe"))
	await get_tree().create_timer(0.2).timeout
	# the server ignores hits that arrive too close together, which can happen under load
	var swings := 0
	while not drops.values().any(func(d): return d.item == ore.type) and swings < Items.NODES[ore.type].hits + 3:
		swings += 1
		Net.c_attack.rpc_id(1, ore.type, ore.id)
		await get_tree().create_timer(0.4).timeout
	_check(swings >= Items.NODES[ore.type].hits, "%s broke after %d swings" % [ore.type, swings])
	for id in drops.keys():
		Net.c_pickup.rpc_id(1, id)
	await get_tree().create_timer(0.4).timeout
	_check(Items.count(Net.inventory, ore.type) == before + 1, "mined 1 %s with the pickaxe" % ore.type)
	_check(not preload("res://scripts/server/server.gd").placement_ok([], gen, {}, "campfire", cave.pos), "can't build inside a cave")


## A castle is crafted for free, placed as a building site, and gets materials with E.
func _castle_test() -> void:
	Net.c_craft.rpc_id(1, "castle")
	await get_tree().create_timer(0.4).timeout
	_check(Items.count(Net.inventory, "castle") == 1, "crafted a castle site for free")
	var cp := _free_spot_for("castle")
	_check(cp != Vector3.ZERO, "found a spot for the castle")
	Net.c_state.rpc_id(1, cp + Vector3(6, 0, 0), 0.0, 0.0)
	await get_tree().create_timer(0.2).timeout
	var cleared := [0]
	var on_node := func(id, alive):
		if not alive:
			cleared[0] += 1
			_used[id] = true
	Net.node_state.connect(on_node)
	Net.c_place.rpc_id(1, _slot_of("castle"), cp, 0.0)
	var b: Dictionary = await Net.building_added
	await get_tree().create_timer(0.3).timeout
	Net.node_state.disconnect(on_node)
	_check(b.type == "castle" and not Items.building_done(b), "castle placed as an unfinished site")
	_placed.append(b)
	_check(b.y >= gen.footprint_range(cp.x, cp.z, 0.0, Items.def("castle").foot).y, "castle stands on the highest ground under it")
	print("  trees/stones cleared under the castle: ", cleared[0])
	var stone_before := Items.count(Net.inventory, "stone")
	var wood_before := Items.count(Net.inventory, "wood")
	Net.c_contribute.rpc_id(1, int(b.id))
	var up: Dictionary = await Net.building_updated
	await get_tree().create_timer(0.2).timeout
	_check(int(up.got.get("stone", 0)) == stone_before and int(up.got.get("wood", 0)) == wood_before, "site took %d stone and %d wood" % [stone_before, wood_before])
	_check(Items.count(Net.inventory, "stone") == 0 and Items.count(Net.inventory, "wood") == 0, "materials left the inventory")
	_check(not Items.building_done(up), "castle still unfinished")
	var done := Items.building_done({"type": "castle", "got": Items.def("castle").build_cost})
	_check(done, "castle counts as finished once everything arrived")


## Picks up sticks or small rocks: one item each, straight into the inventory.
## Positions go over an unreliable channel, so one packet can get lost: send a few like the game.
func _stand(pos: Vector3) -> void:
	for k in 4:
		Net.c_state.rpc_id(1, pos, 0.0, 0.0)
		await get_tree().create_timer(0.04).timeout


func _gather(type: String, count: int) -> void:
	for n in _nodes_by_distance():
		if count <= 0:
			break
		if n.type != type:
			continue
		await _stand(n.pos + Vector3(1, 0, 0))
		Net.c_attack.rpc_id(1, type, n.id)
		Net.c_attack.rpc_id(1, type, n.id) # the second one must not count
		await get_tree().create_timer(0.2).timeout
		count -= 1


var _used := {}


## tool "" = by hand.
func _harvest(type: String, count: int, tool: String) -> void:
	await _hold(tool)
	for n in _nodes_by_distance():
		if count <= 0:
			break
		if n.type != type or _used.has(n.id):
			continue
		_used[n.id] = true
		await _stand(n.pos + Vector3(1.5, 0, 0))
		for h in Items.HITS_WITH_TOOL if tool != "" else Items.HITS_BY_HAND:
			Net.c_attack.rpc_id(1, type, n.id)
			await get_tree().create_timer(0.35).timeout
		await get_tree().create_timer(0.2).timeout
		for id in drops.keys():
			Net.c_pickup.rpc_id(1, id)
		await get_tree().create_timer(0.2).timeout
		count -= 1


func _hold(item: String) -> void:
	var slot := _slot_of(item)
	if item == "":
		slot = _slot_of("wood") # counts as bare hands when no slot is free
		for i in Items.HOTBAR_SIZE:
			if Net.inventory[i].is_empty():
				slot = i
	if slot >= Items.HOTBAR_SIZE:
		Net.c_move_slot.rpc_id(1, slot, Items.HOTBAR_SIZE - 1)
		slot = Items.HOTBAR_SIZE - 1
	_check(slot >= 0, "holding '%s'" % item)
	Net.c_select.rpc_id(1, slot)
	await get_tree().create_timer(0.2).timeout


## Chickens take 3 sword hits, 6 with another tool and 9 by hand (cows 5, 10, 15).
func _hunt_test() -> void:
	var animals := {}
	var hits := {}
	var dead := {}
	var on_list := func(list):
		for e in list:
			animals[e[0]] = {"type": e[1], "pos": e[2], "seen": Time.get_ticks_msec()}
	var on_hit := func(id): hits[id] = hits.get(id, 0) + 1
	var on_gone := func(id, killed):
		animals.erase(id)
		if killed:
			dead[id] = true
	Net.animals_update.connect(on_list)
	Net.animal_hit.connect(on_hit)
	Net.animal_removed.connect(on_gone)
	await get_tree().create_timer(0.5).timeout
	for c in [["sword", 1, 3], ["axe", 1, 6], ["", 1, 9], ["", 0, 15]]:
		await _hold(c[0])
		var target := -1
		for id in animals:
			if animals[id].type == c[1] and Time.get_ticks_msec() - animals[id].seen < 500: # still around
				target = id
		_check(target >= 0, "found an animal")
		var swings := 0
		for i in 30:
			if dead.has(target) or not animals.has(target):
				break
			await _stand(animals[target].pos)
			if dead.has(target):
				break
			swings += 1
			Net.c_attack.rpc_id(1, "animal", target)
			await get_tree().create_timer(0.33).timeout
		# hits are reported over an unreliable channel: some can be missing, but never too many.
		# A swing can come too soon after the last one and not count.
		var got: int = hits.get(target, 0)
		_check(dead.has(target) and got <= c[2] and swings >= c[2] and swings <= c[2] + 2, "%s killed with '%s' in %d swings (%d hits seen), expected %d" % [Items.ANIMAL_TYPES[c[1]], c[0], swings, got, c[2]])
	Net.animals_update.disconnect(on_list)
	Net.animal_hit.disconnect(on_hit)
	Net.animal_removed.disconnect(on_gone)


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		print("TESTS FAILED")
		get_tree().quit(1)
		await get_tree().process_frame


# Needs the server started with --time-scale=8 (night after ~40 s, lasts ~25 s).
func _night_test() -> void:
	var enemies := {}
	Net.animals_update.connect(func(list):
		enemies.clear()
		for e in list:
			if e[1] == 2:
				enemies[e[0]] = e[2]
	)
	# materials for a house
	await _harvest("tree", 2, "axe")
	await _harvest("stone", 1, "pickaxe")
	_check(Net.inventory[_slot_of("pickaxe")].d < 20, "tools wear")
	Net.c_craft.rpc_id(1, "house")
	await get_tree().create_timer(0.4).timeout
	_check(Items.count(Net.inventory, "house") == 1, "crafted house")
	var hp := _free_spot_for("house")
	Net.c_state.rpc_id(1, hp + Vector3(5, 0, 0), 0.0, 0.0)
	await get_tree().create_timer(0.2).timeout
	Net.c_place.rpc_id(1, _slot_of("house"), hp, 0.0)
	await get_tree().create_timer(0.4).timeout
	# wait for the start of a night, standing in the open
	var t0 := Time.get_ticks_msec()
	while Items.is_night(Net.time_of_day) and Time.get_ticks_msec() - t0 < 60000:
		await get_tree().create_timer(0.5).timeout
	t0 = Time.get_ticks_msec()
	while not Items.is_night(Net.time_of_day) and Time.get_ticks_msec() - t0 < 90000:
		await get_tree().create_timer(0.5).timeout
	_check(Items.is_night(Net.time_of_day), "night came (t=%.2f)" % Net.time_of_day)
	var out := hp + Vector3(8, 0, 0)
	out.y = gen.ground_y(out.x, out.z)
	var hp_before := Net.health
	t0 = Time.get_ticks_msec()
	while Net.health >= hp_before and Time.get_ticks_msec() - t0 < 20000:
		Net.c_state.rpc_id(1, out, 0.0, 0.0)
		await get_tree().create_timer(0.3).timeout
	_check(not enemies.is_empty(), "shadow bushes spawned (%d)" % enemies.size())
	_check(Net.health < hp_before, "got bitten: hp %.0f -> %.0f" % [hp_before, Net.health])
	# fight one with the sword (slot of sword)
	Net.c_select.rpc_id(1, _slot_of("sword"))
	await get_tree().create_timer(0.3).timeout
	var target: int = enemies.keys()[0]
	var killed := [false]
	Net.animal_removed.connect(func(id, k): if id == target and k: killed[0] = true)
	for i in 6:
		if killed[0] or not enemies.has(target):
			break
		Net.c_state.rpc_id(1, enemies[target], 0.0, 0.0)
		await get_tree().create_timer(0.1).timeout
		Net.c_attack.rpc_id(1, "animal", target)
		await get_tree().create_timer(0.4).timeout
	_check(killed[0], "killed a shadow bush with the sword")
	# hide in the house: no more bites
	Net.c_state.rpc_id(1, hp + Vector3(0, 0.1, 0), 0.0, 0.0)
	await get_tree().create_timer(2.0).timeout
	var hp_inside := Net.health
	for i in 20:
		Net.c_state.rpc_id(1, hp + Vector3(0, 0.1, 0), 0.0, 0.0)
		await get_tree().create_timer(0.3).timeout
	_check(Net.health >= hp_inside, "safe inside the house (hp %.0f -> %.0f)" % [hp_inside, Net.health])


func _free_spot_for(type: String) -> Vector3:
	var script := preload("res://scripts/server/server.gd")
	for r in range(10, 60, 2):
		for a in 16:
			var v := Vector3(cos(a * TAU / 16) * r, 0, sin(a * TAU / 16) * r)
			v.y = gen.ground_y(v.x, v.z)
			if script.placement_ok(_placed, gen, {}, type, v):
				return v
	return Vector3.ZERO
