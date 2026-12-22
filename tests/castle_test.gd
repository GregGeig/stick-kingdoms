extends Node3D
const ServerLogic := preload("res://scripts/server/server.gd")
# Renders a finished castle, a castle building site and a house on a slope with its wooden
# supports (screenshots to the folder given after --).

func _find(gen: WorldGen, type: String, min_gap: float) -> Vector3:
	var half: Vector2 = Items.def(type).foot
	for r in range(10, 400, 3):
		for k in 24:
			var a := k * TAU / 24.0
			var p := Vector3(cos(a) * r, 0, sin(a) * r)
			if not ServerLogic.placement_ok([], gen, {}, type, p):
				continue
			var fr := gen.footprint_range(p.x, p.z, 0.0, half)
			if fr.y - fr.x >= min_gap:
				p.y = gen.building_y(type, p.x, p.z, 0.0)
				return p
	return Vector3.INF


func _place(gen: WorldGen, type: String, p: Vector3, done: bool) -> Node3D:
	var n := Models.building(type)
	n.position = p
	add_child(n)
	Models.add_supports(n, gen, type, p, 0.0, true)
	if not done:
		Models.make_site(n)
	return n


func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://shots"
	var gen := WorldGen.new(777)
	WorldBuilder.make_environment(self)
	var world := ChunkWorld.new()
	world.setup(gen)
	add_child(world)
	var cam := Camera3D.new()
	cam.fov = 60
	add_child(cam)
	var house := _find(gen, "house", 1.6)
	print("house spot ", house, " gap ", gen.footprint_range(house.x, house.z, 0.0, Items.def("house").foot))
	world.load_now(house, 2)
	_place(gen, "house", house, true)
	for v in [[Vector3(-7, 2.5, -7), "house_slope_a"], [Vector3(7, 1.5, 6), "house_slope_b"], [Vector3(0, 1.0, -8), "house_front"]]:
		var e: Vector3 = house + v[0]
		e.y = maxf(e.y, gen.ground_y(e.x, e.z) + 1.6)
		cam.look_at_from_position(e, house + Vector3(0, 1.0, 0))
		await _settle()
		await _shot(out, v[1])
	var castle := _find(gen, "castle", 2.0)
	print("castle spot ", castle, " gap ", gen.footprint_range(castle.x, castle.z, 0.0, Items.def("castle").foot))
	world.load_now(castle, 3)
	var c := _place(gen, "castle", castle, true)
	for v in [[Vector3(-14, 9, -28), "castle_front"], [Vector3(26, 14, 18), "castle_back"]]:
		var e: Vector3 = castle + v[0]
		e.y = maxf(e.y, gen.ground_y(e.x, e.z) + 2.0)
		cam.look_at_from_position(e, castle + Vector3(0, 3.0, 0))
		await _settle()
		await _shot(out, v[1])
	c.free()
	_place(gen, "castle", castle, false)
	var e2: Vector3 = castle + Vector3(-14, 9, -28)
	e2.y = maxf(e2.y, gen.ground_y(e2.x, e2.z) + 2.0)
	cam.look_at_from_position(e2, castle + Vector3(0, 3.0, 0))
	await _settle()
	await _shot(out, "castle_site")
	get_tree().quit()


func _settle() -> void:
	for k in 20:
		await get_tree().process_frame


func _shot(out: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)
