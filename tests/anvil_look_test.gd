extends Node3D
# Picture of the anvil and all sword shapes, held and close up (windowed):
#   godot --path . res://tests/anvil_look_test.tscn -- /folder/for/screenshots

func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	WorldBuilder.make_environment(self)
	var cam := Camera3D.new()
	cam.fov = 50
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.6, 6.2), Vector3(0, 1.25, 0))
	var ids := ["sword", "iron_sword@longsword", "iron_sword@katana", "gold_sword@ottoman", "diamond_sword@katana"]
	for k in ids.size():
		var x := (k - 2) * 1.5
		var stick := Stickman.new()
		stick.position = Vector3(x, 0, 0)
		stick.rotation.y = PI / 2
		add_child(stick)
		stick.set_held(ids[k])
		var mi := MeshBuilder.mesh_instance(Models.tool_mesh(ids[k]))
		mi.position = Vector3(x, 2.35, 0)
		add_child(mi)
	var anvil := Models.anvil()
	anvil.position = Vector3(0.75, 0, 1.8)
	add_child(anvil)
	await get_tree().create_timer(1.0).timeout
	RenderingServer.force_draw()
	get_viewport().get_texture().get_image().save_png(out + "/anvil_look.png")
	get_tree().quit()
