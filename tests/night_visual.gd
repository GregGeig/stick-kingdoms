extends Node
# Windowed screenshots of dusk and night (server: --time-scale=8).

var out := ""

func _ready() -> void:
	Net.remember_login = false
	out = OS.get_cmdline_user_args()[0]
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(2.0).timeout
	Net.connect_to("127.0.0.1")
	await Net.connection_ok
	Net.c_register.rpc_id(1, "night%d" % (randi() % 10000), "secret1")
	await Net.auth_result
	Net.c_create_kingdom.rpc_id(1)
	await Net.world_init
	await get_tree().create_timer(2.0).timeout
	var game = main.current
	game.player.pitch = -0.15
	_shot("n0_day")
	while Net.time_of_day < 0.58:
		await get_tree().create_timer(0.5).timeout
	_shot("n1_dusk")
	while not Items.is_night(Net.time_of_day):
		await get_tree().create_timer(0.5).timeout
	await get_tree().create_timer(9.0).timeout
	# look at the nearest shadow bush
	var best = null
	for id in game._animals:
		if game._animals[id].type == "shadow":
			best = game._animals[id].root
	if best:
		var d: Vector3 = best.global_position - game.player.global_position
		game.player.yaw = atan2(-d.x, -d.z)
	await get_tree().create_timer(0.6).timeout
	_shot("n2_night")
	await get_tree().create_timer(2.5).timeout
	_shot("n3_night_close")
	get_tree().quit()


func _shot(name: String) -> void:
	get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("shot ", name, " t=", Net.time_of_day, " hp=", Net.health)
