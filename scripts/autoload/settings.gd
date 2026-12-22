extends Node
## Persistent client settings + input map registration.

signal changed

const PATH := "user://settings.cfg"
const OFFICIAL_SERVER := "wss://it220215.cloud.htl-leonding.ac.at/stick-kingdoms"
const MAX_FPS := 60 # saves a lot of power on 120 Hz laptops
const MAX_FPS_BACKGROUND := 15
const MAX_3D_HEIGHT := 1080.0 # bigger windows render the 3D world smaller and upscale it
const NETWORK_VERSION := 2 # 2: the online server became the default

var music_volume: float = 0.6
var sfx_volume: float = 0.8
var mouse_sensitivity: float = 0.25
var invert_y: bool = false
var language: String = "en"
var server_address: String = OFFICIAL_SERVER
var last_username: String = ""
var host_local: bool = false


func _ready() -> void:
	_register_inputs()
	load_settings()
	if DisplayServer.get_name() != "headless":
		Engine.max_fps = MAX_FPS
		get_tree().root.size_changed.connect(_update_3d_scale)
		_update_3d_scale()


func _notification(what: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		Engine.max_fps = MAX_FPS_BACKGROUND
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		Engine.max_fps = MAX_FPS


## The UI stays at full resolution, only the 3D view is upscaled.
func _update_3d_scale() -> void:
	var root := get_tree().root
	var s := clampf(MAX_3D_HEIGHT / maxf(1.0, root.size.y), 0.5, 1.0)
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if s < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	root.scaling_3d_scale = s


func _register_inputs() -> void:
	var keys := {
		"move_forward": [KEY_W],
		"move_back": [KEY_S],
		"move_left": [KEY_A],
		"move_right": [KEY_D],
		"jump": [KEY_SPACE],
		"sprint": [KEY_SHIFT],
		"interact": [KEY_E],
		"inventory": [KEY_TAB],
		"pause": [KEY_ESCAPE],
		"rotate_build": [KEY_R],
		"slot_1": [KEY_1],
		"slot_2": [KEY_2],
		"slot_3": [KEY_3],
		"slot_4": [KEY_4],
		"slot_5": [KEY_5],
	}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	var mouse := {"attack": MOUSE_BUTTON_LEFT, "use": MOUSE_BUTTON_RIGHT}
	for action in mouse:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var mb := InputEventMouseButton.new()
		mb.button_index = mouse[action]
		InputMap.action_add_event(action, mb)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		music_volume = cfg.get_value("audio", "music", music_volume)
		sfx_volume = cfg.get_value("audio", "sfx", sfx_volume)
		mouse_sensitivity = cfg.get_value("controls", "sensitivity", mouse_sensitivity)
		invert_y = cfg.get_value("controls", "invert_y", invert_y)
		language = cfg.get_value("general", "language", language)
		server_address = cfg.get_value("network", "server", server_address)
		last_username = cfg.get_value("network", "username", last_username)
		host_local = cfg.get_value("network", "host_local", host_local)
		if int(cfg.get_value("network", "version", 1)) < NETWORK_VERSION:
			# settings from before the online server was the default: switch over once and
			# forget the login that belongs to the old server
			server_address = OFFICIAL_SERVER
			host_local = false
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://session.cfg"))
			save_settings()
	changed.emit()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("controls", "sensitivity", mouse_sensitivity)
	cfg.set_value("controls", "invert_y", invert_y)
	cfg.set_value("general", "language", language)
	cfg.set_value("network", "version", NETWORK_VERSION)
	cfg.set_value("network", "server", server_address)
	cfg.set_value("network", "username", last_username)
	cfg.set_value("network", "host_local", host_local)
	cfg.save(PATH)
	changed.emit()
