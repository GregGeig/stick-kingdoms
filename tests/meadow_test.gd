extends Node3D
# Flower meadows: how far they are from spawn, what grows there, and pictures (windowed):
#   godot --path . res://tests/meadow_test.tscn -- /folder/for/screenshots

var failed := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://shots"
	DirAccess.make_dir_recursive_absolute(out)
	var nearest: Array = []
	var share := 0.0
	var snow := 0.0
	for s in [1, 777, 500, 9000, 424242, 31337, 5, 86]:
		var g := WorldGen.new(s)
		var best := INF
		var inside := 0
		for i in range(-50, 51):
			for j in range(-50, 51):
				var p := Vector2(i, j) * 12.0
				if g.snow_region(p.x, p.y) > 0.5:
					snow += 1 / 10201.0 / 8.0
				if g.meadow_region(p.x, p.y) > 0.5:
					inside += 1
					best = minf(best, p.length())
		nearest.append(int(best))
		share += inside / 10201.0 / 8.0
	print("nearest meadow in 8 worlds: %s m" % [nearest])
	_check(share < snow * 0.5 and snow < 1.0 - snow - share and share > 0.04, "rarest biome: meadow %.0f%%, snow %.0f%%, normal %.0f%%" % [share * 100.0, snow * 100.0, (1.0 - snow - share) * 100.0])
	_check(nearest.max() < 500 and nearest.min() >= 30, "every world has one in reach, but not at spawn")
	var gen := WorldGen.new(777)
	var count := {"grove": 0, "field": 0, "trees outside": 0, "pines inside": 0}
	var grove := Vector3.INF
	var field := Vector3.INF
	for cx in range(-12, 13):
		for cz in range(-12, 13):
			for n in gen.chunk_nodes(Vector2i(cx, cz)):
				var inside: bool = gen.meadow_region(n.pos.x, n.pos.z) > 0.5
				if n.type == "big_tree":
					count["grove" if gen.grove_at(n.pos.x, n.pos.z) > 0.5 else "field"] += 1
					if not inside:
						count["trees outside"] += 1
				elif n.type == "tree" and inside:
					count["pines inside"] += 1
			var m := Vector3((cx + 0.5) * 32.0, 0, (cz + 0.5) * 32.0)
			var v := gen.grove_at(m.x, m.z)
			if gen.meadow_region(m.x, m.z) > 0.95 and gen.ground_y(m.x, m.z) < 6.0:
				if v > 0.95 and m.length() < grove.length():
					grove = m
				if v < 0.05 and m.length() < field.length():
					field = m
	print(count)
	_check(count["trees outside"] == 0 and count["pines inside"] == 0, "big trees only in meadows, pines only outside")
	_check(count.grove > count.field * 3 and count.grove > 10, "most big trees stand in groves")
	WorldBuilder.make_environment(self)
	var cam := Camera3D.new()
	cam.fov = 70
	add_child(cam)
	cam.current = true
	for shot in [["meadow_field", field, 1.9, 0.0], ["meadow_grove", grove, 1.9, 2.0], ["meadow_above", field, 26.0, 1.0]]:
		var chunks := ChunkWorld.new()
		chunks.setup(gen)
		add_child(chunks)
		var at: Vector3 = shot[1]
		at.y = gen.ground_y(at.x, at.z)
		chunks.load_now(at, 4)
		var stick := Stickman.new()
		var d := Vector3.FORWARD.rotated(Vector3.UP, shot[3])
		stick.position = at + d * 5.0
		stick.position.y = gen.ground_y(stick.position.x, stick.position.z)
		add_child(stick)
		cam.look_at_from_position(at + Vector3(0, shot[2], 0), at + d * 12.0 + Vector3(0, 3.0 if shot[2] < 5.0 else 0.0, 0))
		await get_tree().create_timer(0.7).timeout
		RenderingServer.force_draw()
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, shot[0]])
		chunks.queue_free()
		stick.queue_free()
		await get_tree().process_frame
	print("ALL TESTS PASSED" if failed == 0 else "TESTS FAILED: %d" % failed)
	get_tree().quit(failed)


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failed += 1
