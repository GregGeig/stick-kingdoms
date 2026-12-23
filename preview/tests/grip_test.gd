extends Node3D
# Close-up renders of the stick man holding each tool (side and front), saved to the given folder.

func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.6, 0.7, 0.85)
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	add_child(sun)
	var cam := Camera3D.new()
	add_child(cam)
	var man := Stickman.new()
	add_child(man)
	for id in ["axe", "pickaxe"]:
		man.set_held(id)
		for view in [["side", Vector3(3, 1.2, 0)], ["front", Vector3(0.6, 1.2, -3)]]:
			cam.look_at_from_position(view[1], Vector3(0, 1.0, 0))
			for t in [0.0, 0.12, 0.2]:
				if t > 0.0:
					man.play_attack()
					await get_tree().create_timer(t).timeout
				else:
					await get_tree().create_timer(0.3).timeout
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/%s_%s_%d.png" % [out, id, view[0], int(t * 100)])
				await get_tree().create_timer(0.5).timeout
	get_tree().quit()
