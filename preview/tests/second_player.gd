extends Node
# Dev helper: opens a second client that registers its own account and joins a kingdom.
#   godot --path . res://tests/second_player.tscn -- <PIN>

func _ready() -> void:
	var pin: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else ""
	Net.remember_login = false
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	get_window().title = "Stick Kingdoms - Player 2"
	Net.connect_to("127.0.0.1")
	await Net.connection_ok
	Net.c_register.rpc_id(1, "player2_%d" % (randi() % 10000), "player2")
	var res: Array = await Net.auth_result
	print("player2 auth: ", res)
	Net.c_join_kingdom.rpc_id(1, pin)
	var k: Array = await Net.kingdom_result
	print("player2 join ", pin, ": ", k)
