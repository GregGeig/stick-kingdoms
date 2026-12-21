extends Node
## Entry point. `--server` (after `--`) runs the headless dedicated server,
## otherwise the client starts at the main menu.

const MainMenu := preload("res://scripts/ui/main_menu.gd")
const Game := preload("res://scripts/game/game.gd")

var current: Node
var pending_message := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--server" in args or DisplayServer.get_name() == "headless" and not "--client" in args:
		var port := Net.PORT
		for a in args:
			if a.begins_with("--port="):
				port = int(a.get_slice("=", 1))
		var err := Net.host(port, "--websocket" in args)
		if err != OK:
			printerr("[server] could not open port %d (error %d) - is a server already running?" % [port, err])
			get_tree().quit(1)
		return
	get_window().title = "Stick Kingdoms"
	# CanvasLayers break theme inheritance, so merge the medieval theme into the default one.
	ThemeDB.get_default_theme().merge_with(UIStyle.theme())
	ThemeDB.get_default_theme().default_font = UIStyle.font
	get_tree().root.theme = UIStyle.theme()
	Net.world_init.connect(_on_world_init)
	Net.disconnected.connect(_on_disconnected)
	show_menu()


func _swap(node: Node) -> void:
	if current:
		current.queue_free()
	current = node
	add_child(node)


func show_menu(message: String = "") -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var menu := MainMenu.new()
	menu.main = self
	menu.start_message = message
	_swap(menu)


func _on_world_init(data: Dictionary) -> void:
	var game := Game.new()
	game.main = self
	game.data = data
	_swap(game)


func _on_disconnected() -> void:
	show_menu("ERR_DISCONNECTED")


func leave_game() -> void:
	if Net.is_online():
		Net.c_leave_kingdom.rpc_id(1)
	show_menu()


func quit_game() -> void:
	Net.stop_local_server()
	get_tree().quit()
