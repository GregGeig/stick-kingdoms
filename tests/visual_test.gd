extends Node
# Windowed smoke test that saves screenshots to user://shots/ (needs a running server).

var out := ""

func _ready() -> void:
	Net.remember_login = false
	out = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://shots"
	DirAccess.make_dir_recursive_absolute(out)
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(4.0).timeout
	_shot("1_menu")
	main.current._on_help()
	await get_tree().create_timer(0.5).timeout
	_shot("2_help")
	main.current._close_overlay()
	main.current._show_login()
	await get_tree().create_timer(0.5).timeout
	_shot("3_login")
	Net.connect_to("127.0.0.1")
	await Net.connection_ok
	Net.c_register.rpc_id(1, "visual%d" % (randi() % 10000), "secret1")
	await Net.auth_result
	main.current._show_kingdoms()
	await get_tree().create_timer(0.5).timeout
	_shot("4_kingdoms")
	Net.c_create_kingdom.rpc_id(1)
	await Net.world_init
	await get_tree().create_timer(3.0).timeout
	_shot("5_game")
	var game = main.current
	game.player.yaw = 2.2
	game.player.pitch = -0.1
	await get_tree().create_timer(1.0).timeout
	_shot("6_game_turned")
	# gather 7 wood + 2 stone, build a house and a campfire
	var gen: WorldGen = game.gen
	for type in ["tree", "stone"]:
		var want := 7 if type == "tree" else 2
		Net.c_select.rpc_id(1, 0 if type == "tree" else 1)
		var near := gen.nodes_near(Vector3.ZERO, 120.0)
		near.sort_custom(func(a, b): return a.pos.length() < b.pos.length())
		for n in near:
			if want <= 0:
				break
			if n.type != type:
				continue
			game.player.global_position = n.pos + Vector3(1.4, 0.5, 0)
			await get_tree().create_timer(0.3).timeout
			for h in Items.HITS_WITH_TOOL:
				Net.c_attack.rpc_id(1, type, n.id)
				await get_tree().create_timer(0.35).timeout
			await get_tree().create_timer(0.3).timeout
			for id in game._drops.keys():
				Net.c_pickup.rpc_id(1, id)
			want -= 1
	await get_tree().create_timer(0.5).timeout
	Net.c_craft.rpc_id(1, "house")
	Net.c_craft.rpc_id(1, "campfire")
	await get_tree().create_timer(0.5).timeout
	game.player.global_position = Vector3(0, gen.ground_y(0, 0) + 0.5, 0)
	await get_tree().create_timer(0.5).timeout
	for id in ["house", "campfire"]:
		for i in Net.inventory.size():
			if not Net.inventory[i].is_empty() and Net.inventory[i].id == id:
				var p := Vector3.ZERO
				for r in range(4, 30):
					for a in 24:
						var c := Vector3(sin(a * TAU / 24) * -r, 0, cos(a * TAU / 24) * -r)
						c.y = gen.ground_y(c.x, c.z)
						if game.placement_ok(id, c) and c.distance_to(game.player.global_position) > 3.0:
							p = c
							break
					if p != Vector3.ZERO:
						break
				print("placing ", id, " at ", p)
				Net.c_place.rpc_id(1, i, p, 0.4)
	await get_tree().create_timer(0.5).timeout
	Net.c_select.rpc_id(1, 0)
	var hp: Vector3 = game._buildings[0].x * Vector3.RIGHT + game._buildings[0].z * Vector3.BACK if game._buildings.size() > 0 else Vector3.ZERO
	game.player.global_position = hp + Vector3(2, gen.ground_y(hp.x + 2, hp.z - 7) + 0.5, -7)
	game.player.yaw = PI
	game.player.pitch = -0.2
	await get_tree().create_timer(1.0).timeout
	_shot("7a_buildings")
	game.player.model.play_attack()
	await get_tree().create_timer(0.15).timeout
	_shot("7b_swing")
	game._toggle_inventory()
	await get_tree().create_timer(1.0).timeout
	_shot("7_inventory")
	game._toggle_inventory()
	game._toggle_inventory(true)
	await get_tree().create_timer(0.8).timeout
	_shot("7c_station")
	game._toggle_inventory()
	# streaming: run 180 m east at twice sprint speed (15 m/s) and record frame hitches
	var worst := 0.0
	var frames := 0
	var slow: Array = []
	var t0 := Time.get_ticks_msec()
	var from: Vector3 = game.player.global_position
	while Time.get_ticks_msec() - t0 < 12000:
		var f := (Time.get_ticks_msec() - t0) / 12000.0
		var x := from.x + f * 180.0
		game.player.global_position = Vector3(x, gen.ground_y(x, from.z) + 0.5, from.z)
		game.player.velocity = Vector3.ZERO
		await get_tree().process_frame
		frames += 1
		if frames > 5:
			worst = maxf(worst, get_process_delta_time())
			if get_process_delta_time() > 0.04:
				slow.append("%.1fs:%.0fms" % [(Time.get_ticks_msec() - t0) / 1000.0, get_process_delta_time() * 1000.0])
	print("streaming: %d frames in 12 s, worst frame %.0f ms, %d chunks loaded, frames over 40 ms: %s" % [frames, worst * 1000.0, game.chunks.loaded_count(), slow])
	game.player.yaw = 0.6
	game.player.pitch = -0.15
	await get_tree().create_timer(2.0).timeout
	_shot("9_far_away")
	game._open_pause()
	await get_tree().create_timer(0.5).timeout
	_shot("8_pause")
	get_tree().quit()


func _shot(name: String) -> void:
	get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("shot ", name)
