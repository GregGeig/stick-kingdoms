extends Node3D
# Walks a player-sized body into many caves and over the mountain above them, prints how often
# each ore appears, and renders a cave from outside and inside (screenshots to the folder
# given after --).

var failed := 0

func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://shots"
	var gen := WorldGen.new(777)
	# ore statistics over a big area
	var counts := {}
	var caves := 0
	var close: Array = []
	var t0 := Time.get_ticks_msec()
	for cx in range(-25, 25):
		for cz in range(-25, 25):
			var cave := gen.chunk_cave(Vector2i(cx, cz))
			if cave.is_empty():
				continue
			caves += 1
			close.append(cave)
			for o in cave.ores:
				counts[o.type] = counts.get(o.type, 0) + 1
	close.sort_custom(func(a, b): return a.entrance.length() < b.entrance.length())
	print("searched in %d ms, nearest caves at %s m" % [Time.get_ticks_msec() - t0, close.slice(0, 5).map(func(c): return int(c.entrance.length()))])
	var rooms := 0
	var depth := 0.0
	var deepest := 0.0
	var length := 0.0
	var ores := 0
	var most := [0, 0.0, 0]
	for c in close:
		rooms += c.rooms.size()
		ores += c.ores.size()
		var low := 0.0
		for room in c.rooms:
			low = maxf(low, c.entrance.y - room.p.y)
		depth += low
		deepest = maxf(deepest, low)
		var tunnels := 0.0
		for l in c.links:
			tunnels += c.rooms[l.x].p.distance_to(c.rooms[l.y].p)
		length += tunnels
		most = [maxi(most[0], c.rooms.size()), maxf(most[1], tunnels), maxi(most[2], c.ores.size())]
	print("on average: %.1f rooms, %.0f m of tunnels, %.1f m deep (at most %.0f), %.1f ores" % [rooms / float(caves), length / caves, depth / caves, deepest, ores / float(caves)])
	# the longest wait while walking into chunks that were never looked at
	var fresh := WorldGen.new(4242)
	var worst := 0
	for k in 60:
		var t2 := Time.get_ticks_usec()
		for n in range(-8, 9):
			fresh.chunk_cave(Vector2i(k, n))
		if k > 0:
			worst = maxi(worst, Time.get_ticks_usec() - t2)
	print("finding caves for a new row of 17 chunks takes up to %.0f ms" % (worst / 1000.0))
	print("the biggest: %d rooms, %.0f m of tunnels, %d ores" % most)
	t0 = Time.get_ticks_msec()
	var ready_made: Array = []
	for k in 5:
		ready_made.append(WorldBuilder.CaveModel.prepare(close[k]))
	var t1 := Time.get_ticks_msec()
	for k in 5:
		var body: StaticBody3D = WorldBuilder.CaveModel.build(close[k], ready_made[k])
		WorldBuilder.CaveModel.add_details(gen, close[k], body)
		body.free()
	print("building one takes %.0f ms in a thread and %.0f ms in the game" % [(t1 - t0) / 5.0, (Time.get_ticks_msec() - t1) / 5.0])
	var total := 0
	for k in counts:
		total += counts[k]
	print("caves in 50x50 chunks: %d (%.1f%% of chunks)" % [caves, 100.0 * caves / 2500.0])
	for o in Items.ORES:
		print("  %-8s %5d  %.1f%%" % [o, counts.get(o, 0), 100.0 * counts.get(o, 0) / maxf(total, 1)])
	# nearest cave with a gem, for the pictures
	var best := {}
	for r in range(2, 40):
		for cx in range(-r, r + 1):
			for cz in range(-r, r + 1):
				var cave := gen.chunk_cave(Vector2i(cx, cz))
				if cave.is_empty():
					continue
				for o in cave.ores:
					if o.type in Items.GEMS:
						best = cave
		if not best.is_empty():
			break
	WorldBuilder.make_environment(self)
	var world := ChunkWorld.new()
	world.setup(gen)
	add_child(world)
	world.load_now(best.entrance, 2)
	var cam := Camera3D.new()
	cam.fov = 70
	add_child(cam)
	await _views(cam, gen, best, out, "cave")
	for k in 5:
		world.load_now(close[k].entrance, 1)
		await _views(cam, gen, close[k], out, "cave%d" % k, false)
	for k in 8:
		world.load_now(close[k].entrance, 4)
		await get_tree().physics_frame
		await get_tree().physics_frame
		_walk_in(gen, close[k])
	print("ALL TESTS PASSED" if failed == 0 else "TESTS FAILED: %d" % failed)
	# the new item icons
	var bar := HBoxContainer.new()
	bar.position = Vector2(20, 20)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(bar)
	for o in Items.ORES:
		var ic := ItemIcon.new(o)
		ic.custom_minimum_size = Vector2(110, 110)
		bar.add_child(ic)
	await _settle()
	await _shot(out, "ore_icons")
	get_tree().quit(failed)


## A point in the cave's coordinates (z = metres behind the entrance), in the world.
func _at(cave: Dictionary, p: Vector3) -> Vector3:
	return cave.entrance + Basis(Vector3.UP, cave.rot) * p


func _views(cam: Camera3D, gen: WorldGen, c: Dictionary, out: String, name: String, inside := true) -> void:
	var from := _at(c, Vector3(3, 0, -c.cut - 12.0))
	from.y = gen.ground_y(from.x, from.z) + 3.5
	cam.look_at_from_position(from, _at(c, Vector3(0, 3, 0)))
	await _settle()
	await _shot(out, name + "_outside")
	if not inside:
		return
	cam.look_at_from_position(_at(c, Vector3(0, 1.7, -3)), _at(c, Vector3(0, 1.6, 5)))
	await _settle()
	await _shot(out, name + "_entrance")
	cam.look_at_from_position(_at(c, Vector3(0, 1.7, 5)), _at(c, Vector3(0, 1.7, -3)))
	await _settle()
	await _shot(out, name + "_way_out")
	# the biggest hall from its wall, the deepest room, and down a tunnel
	var deepest := 0
	var biggest := 0
	for k in c.rooms.size():
		if c.rooms[k].p.y < c.rooms[deepest].p.y:
			deepest = k
		if c.rooms[k].r > c.rooms[biggest].r:
			biggest = k
	for v in [[biggest, "_hall"], [deepest, "_deepest"]]:
		var room: Dictionary = c.rooms[v[0]]
		var d: Vector3 = Vector3(cos(room.head), 0, sin(room.head)) * (room.r - 1.2)
		cam.look_at_from_position(room.p - d + Vector3(0, 1.9, 0), room.p + d + Vector3(0, 1.2, 0))
		await _settle()
		await _shot(out, name + v[1])
	var link: Vector2i = c.links[2]
	cam.look_at_from_position(c.rooms[link.x].p + Vector3(0, 1.7, 0), c.rooms[link.y].p + Vector3(0, 1.2, 0))
	await _settle()
	await _shot(out, name + "_tunnel")
	# from above without the mountain, to see the whole system
	var hidden: Array = []
	for n in get_tree().get_root().find_children("*", "StaticBody3D", true, false):
		if n.get_meta("kind", "") != "cave":
			hidden.append(n)
			n.visible = false
	var mid := _at(c, Vector3(0, -15, 42))
	cam.look_at_from_position(mid + Vector3(30, -75, 60), mid)
	await _settle()
	await _shot(out, name + "_map")
	for n in hidden:
		n.visible = true


func _body() -> CharacterBody3D:
	var body := CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	body.add_child(cs)
	body.floor_snap_length = 0.3
	add_child(body)
	return body


## Walks the body straight to a point; true if it got within near metres.
func _walk(body: CharacterBody3D, to: Vector3, near := 0.6) -> bool:
	for k in 60 + int(body.global_position.distance_to(to) * 14.0):
		var d := to - body.global_position
		d.y = 0
		if d.length() < near:
			return absf(body.global_position.y - to.y) < 1.2
		d = d.normalized() * 7.0
		body.velocity = Vector3(d.x, body.velocity.y - 16.0 / 60.0, d.z)
		body.move_and_slide()
	return false


## In through the entrance, through every tunnel in both directions, against the walls and
## over the mountain above.
func _walk_in(gen: WorldGen, c: Dictionary) -> void:
	var body := _body()
	var start := _at(c, Vector3(0, 0, -c.cut - 3.0))
	body.global_position = Vector3(start.x, gen.ground_y(start.x, start.z) + 0.3, start.z)
	var where := str(c.entrance.round())
	_check(_walk(body, c.rooms[0].p), "walked in at %s" % where)
	var stuck := 0
	for l in c.links:
		for way in [[l.x, l.y], [l.y, l.x]]:
			body.global_position = c.rooms[way[0]].p + Vector3(0, 0.4, 0)
			body.velocity = Vector3.ZERO
			if not _walk(body, c.rooms[way[1]].p):
				stuck += 1
				print("  stuck between rooms ", way, " at ", body.global_position)
	_check(stuck == 0, "all %d tunnels can be walked" % c.links.size())
	# every wall holds, and the game knows it is in a cave everywhere inside
	var free := 0
	var lost := 0
	for room in c.rooms:
		for k in 10:
			body.global_position = room.p + Vector3(0, 0.4, 0)
			body.velocity = Vector3.ZERO
			var dir := Vector3(cos(k * TAU / 10), 0, sin(k * TAU / 10))
			for n in 110:
				body.velocity = Vector3(dir.x * 7, body.velocity.y - 16.0 / 60.0, dir.z * 7)
				body.move_and_slide()
				if n % 8 == 0 and WorldGen.cave_local(c, body.global_position.x, body.global_position.z).y > 1.0:
					var y := gen.floor_at(body.global_position)
					if absf(y - body.global_position.y) > 1.6:
						lost += 1
			var at := WorldGen.cave_local(c, body.global_position.x, body.global_position.z)
			if at.y > 0.5 and WorldGen.Caves.field(c, body.global_position.x, body.global_position.z).z > 1.1 or body.global_position.y < room.p.y - 40.0:
				free += 1
	_check(free == 0, "walls hold (%d ways out)" % free)
	_check(lost == 0, "floor height known everywhere (%d wrong)" % lost)
	var far := 0
	for o in c.ores:
		if WorldGen.Caves.field(c, o.pos.x, o.pos.z).z > 0.9 or gen.node_by_id(o.id) != o:
			far += 1
	_check(far == 0, "all %d ores are inside" % c.ores.size())
	# the mountain above is solid and higher than every ceiling
	var thin := 0
	for part in c.parts.slice(2):
		var p: Vector3 = part.a.lerp(part.b, 0.5)
		body.global_position = Vector3(p.x, gen.ground_y(p.x, p.z) + 1.0, p.z)
		body.velocity = Vector3.ZERO
		for n in 60:
			body.velocity.y -= 16.0 / 60.0
			body.move_and_slide()
			if body.is_on_floor():
				break
		# it can slide down a steep slope
		p = body.global_position
		var f := WorldGen.Caves.field(c, p.x, p.z)
		if p.y < gen.ground_y(p.x, p.z) - 0.6 or body.global_position.y < f.x + f.y + 0.8 or not is_nan(gen.cave_floor(body.global_position)):
			thin += 1
			var hit := body.get_last_slide_collision()
			print("  above ", p.round(), ": body ", body.global_position.y, " ground ", gen.ground_y(p.x, p.z), " ceiling ", f.x + f.y, " on ", hit.get_collider().get_meta("kind", "?") if hit else "nothing")
	_check(thin == 0, "mountain above is solid (%d thin spots)" % thin)
	body.free()


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failed += 1


func _settle() -> void:
	for k in 6:
		await get_tree().process_frame


func _shot(out: String, name: String) -> void:
	RenderingServer.force_draw() # also draws when the window is hidden behind another one
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)
