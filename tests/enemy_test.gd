extends Node
# Bears and stone golems against a running server (address after --): a bear leaves players
# alone until it is hit, golems guard the halls of a cave, follow through tunnels and stay in.

var gen: WorldGen
var animals := {}
var gone := {}
var drops := {}
var hurt := 0.0
var failed := 0


func _ready() -> void:
	Net.remember_login = false
	Net.animals_update.connect(func(list):
		animals.clear()
		for e in list:
			animals[e[0]] = {"type": Items.ANIMAL_TYPES[e[1]], "pos": e[2], "moving": e[4]})
	Net.animal_removed.connect(func(id, killed): gone[id] = killed)
	Net.drop_added.connect(func(id, item, n, _pos): drops[id] = [item, n])
	Net.health_changed.connect(func(_v, was_hurt): if was_hurt: hurt += 1)
	Net.connect_to(OS.get_cmdline_user_args()[0])
	await Net.connection_ok
	Net.c_register.rpc_id(1, "tester%d" % (randi() % 100000), "secret1")
	await Net.auth_result
	Net.c_create_kingdom.rpc_id(1)
	await Net.kingdom_result
	var world: Dictionary = await Net.world_init
	gen = WorldGen.new(int(world.seed))
	print("seed ", world.seed)
	await _bear()
	await _golem()
	print("ALL TESTS PASSED" if failed == 0 else "TESTS FAILED: %d" % failed)
	get_tree().quit(failed)


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failed += 1


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _stand(pos: Vector3, t := 0.15) -> void:
	Net.c_state.rpc_id(1, pos, 0.0, 0.0)
	await _wait(t)


func _closest(type: String, pos: Vector3) -> int:
	var best := -1
	for id in animals:
		if animals[id].type == type and (best < 0 or animals[id].pos.distance_to(pos) < animals[best].pos.distance_to(pos)):
			best = id
	return best


func _bear() -> void:
	var id := -1
	for k in 40:
		await _wait(0.25)
		id = _closest("bear", Vector3.ZERO)
		if id >= 0:
			break
	_check(id >= 0, "found a bear")
	if id < 0:
		return
	var spawn := Vector3.ZERO
	print("  %d bears within 90 m of spawn, closest %.0f m" % [animals.values().filter(func(a): return a.type == "bear").size(), animals[id].pos.distance_to(spawn)])
	hurt = 0
	for k in 25:
		await _stand(animals[id].pos + Vector3(1.0, 0, 0))
	_check(hurt == 0, "it does nothing for 4 seconds with a player next to it")
	Net.c_attack.rpc_id(1, "animal", id)
	for k in 20:
		await _stand(animals[id].pos + Vector3(1.0, 0, 0))
	_check(hurt >= 1, "hits back after it was hit (%d times)" % hurt)
	# runs after the player
	var start: Vector3 = animals[id].pos
	var to := start + Vector3(12, 0, 0)
	to.y = gen.ground_y(to.x, to.z)
	await _stand(to, 1.5)
	_check(animals.has(id) and animals[id].pos.distance_to(start) > 2.0, "runs after the player")
	# far away it gives up
	var far := start + Vector3(50, 0, 0)
	far.y = gen.ground_y(far.x, far.z)
	await _stand(far, 1.0)
	hurt = 0
	for k in 14:
		if animals.has(id):
			await _stand(animals[id].pos + Vector3(1.0, 0, 0))
	_check(hurt == 0, "calm again after the player got away")


func _golems_in(cave: Dictionary) -> int:
	var n := 0
	for g in animals:
		var p: Vector3 = animals[g].pos
		if animals[g].type == "golem" and WorldGen.Caves.field(cave, p.x, p.z).z <= 1.0:
			n += 1
	return n


func _golem() -> void:
	var cave := {}
	for r in range(2, 20):
		for cx in range(-r, r + 1):
			for cz in range(-r, r + 1):
				if cave.is_empty():
					cave = gen.chunk_cave(Vector2i(cx, cz))
	# from the middle of the cave: golems appear in the rooms around
	# (the server looks for caves in a thread, after a jump like this that takes a moment)
	var id := -1
	var mid: Vector3 = cave.rooms[cave.rooms.size() / 2].p
	var t := Time.get_ticks_msec()
	while id < 0 and Time.get_ticks_msec() - t < 12000:
		await _stand(mid, 0.3)
		id = _closest("golem", mid)
	print("  golem there after %d ms, %d golems" % [Time.get_ticks_msec() - t, _golems_in(cave)])
	_check(id >= 0, "golems in the cave")
	if id < 0:
		return
	var hall := 0
	for i in cave.rooms.size():
		if cave.rooms[i].p.distance_to(animals[id].pos) < cave.rooms[hall].p.distance_to(animals[id].pos):
			hall = i
	var room: Dictionary = cave.rooms[hall]
	_check(animals[id].pos.distance_to(room.p) < 9.0, "golem is in its room")
	var next := -1
	for l in cave.links:
		if l.x == hall or l.y == hall:
			var o: int = l.y if l.x == hall else l.x
			if next < 0 or cave.rooms[o].p.distance_to(room.p) < cave.rooms[next].p.distance_to(room.p):
				next = o
	print("  next room is %.1f m away" % cave.rooms[next].p.distance_to(room.p))
	hurt = 0
	# into the hall: it comes and hits
	await _stand(room.p + Vector3(room.r - 1.5, 0, 0), 0.1)
	for k in 40:
		await _stand(room.p + Vector3(room.r - 1.5, 0, 0), 0.1)
		if hurt > 0:
			break
	_check(hurt > 0, "it attacks")
	# out into the next room: it follows through the tunnel, always inside the cave
	var before: Vector3 = animals[id].pos if animals.has(id) else room.p
	var outside := 0
	var closest := INF
	Net.c_attack.rpc_id(1, "animal", id)
	for k in 60:
		await _stand(cave.rooms[next].p, 0.1)
		if not animals.has(id):
			break
		var p: Vector3 = animals[id].pos
		closest = minf(closest, p.distance_to(cave.rooms[next].p))
		if WorldGen.Caves.field(cave, p.x, p.z).z > 1.0 or absf(p.y - gen.floor_at(p)) > 0.6:
			outside += 1
		if closest < 2.5:
			break
	_check(closest < before.distance_to(cave.rooms[next].p) - 3.0, "follows through the tunnel (up to %.1f m)" % closest)
	_check(outside == 0, "stays inside the cave")
	# 18 hits by hand
	drops.clear()
	var last := before
	for k in 60:
		if gone.has(id):
			break
		# defeated players wake up at home: go back
		last = animals[id].pos if animals.has(id) else last
		Net.c_state.rpc_id(1, last + Vector3(0.5, 0, 0), 0.0, 0.0)
		Net.c_attack.rpc_id(1, "animal", id)
		await _wait(0.33)
	await _wait(0.3)
	_check(gone.get(id, false), "golem defeated")
	_check(drops.values().has(["stone", 3]), "dropped 3 stone: %s" % [drops.values()])
	# through all rooms: golems in many of them, never more than 4 at once
	var most := 0
	var homes := {}
	for i in cave.rooms.size():
		for k in 4:
			await _stand(cave.rooms[i].p, 0.3)
			most = maxi(most, _golems_in(cave))
			for g in animals:
				if animals[g].type == "golem":
					homes[g] = true
	_check(most >= 2 and most <= 4, "at most 4 golems at once (%d), %d different ones on a tour of %d rooms" % [most, homes.size(), cave.rooms.size()])
	# outside the cave they are gone
	await _stand(Vector3(0, gen.ground_y(0, 0), 0) - cave.entrance.normalized() * 60.0, 2.5)
	var out := 0
	for g in animals:
		if animals[g].type == "golem" and is_nan(gen.cave_floor(animals[g].pos)):
			out += 1
	_check(out == 0, "no golems outside of caves")
