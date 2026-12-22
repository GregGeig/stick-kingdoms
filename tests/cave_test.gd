extends Node3D
# Renders a cave from outside and inside (screenshots to the folder given after --) and
# prints how often each ore appears over many caves.

func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://shots"
	var gen := WorldGen.new(777)
	# ore statistics over a big area
	var counts := {}
	var caves := 0
	for cx in range(-60, 60):
		for cz in range(-60, 60):
			var cave := gen.chunk_cave(Vector2i(cx, cz))
			if cave.is_empty():
				continue
			caves += 1
			for o in cave.ores:
				counts[o.type] = counts.get(o.type, 0) + 1
	var total := 0
	for k in counts:
		total += counts[k]
	print("caves in 120x120 chunks: %d (%.1f%% of chunks)" % [caves, 100.0 * caves / 14400.0])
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
	world.load_now(best.pos, 2)
	var cam := Camera3D.new()
	cam.fov = 70
	add_child(cam)
	var door: Vector3 = Basis(Vector3.UP, best.rot) * Vector3(0, 0, -1)
	var c: Vector3 = best.pos
	var outside := c + door * 16.0 + Vector3(0, 0, 0)
	outside.y = gen.ground_y(outside.x, outside.z) + 3.0
	cam.look_at_from_position(outside, c + Vector3(0, 2.0, 0))
	await _settle()
	await _shot(out, "cave_outside")
	var side := Basis(Vector3.UP, 1.9) * door
	var outside2 := c + side * 18.0
	outside2.y = gen.ground_y(outside2.x, outside2.z) + 6.0
	cam.look_at_from_position(outside2, c + Vector3(0, 2.0, 0))
	await _settle()
	await _shot(out, "cave_side")
	var inside := c + door * 1.5
	inside.y = gen.ground_y(inside.x, inside.z) + 1.7
	cam.look_at_from_position(inside, c - door * 6.0 + Vector3(0, 0.5, 0))
	await _settle()
	await _shot(out, "cave_inside")
	var back := c - door * 5.0
	back.y = gen.ground_y(back.x, back.z) + 1.7
	cam.look_at_from_position(back, c + door * 8.0 + Vector3(0, 1.2, 0))
	await _settle()
	await _shot(out, "cave_inside_out")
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
	get_tree().quit()


func _settle() -> void:
	for k in 20:
		await get_tree().process_frame


func _shot(out: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)
