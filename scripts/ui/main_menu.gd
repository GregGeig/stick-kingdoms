extends Node3D
## Start screen: slowly orbiting view over a kingdom, wooden buttons, login and kingdom selection.

const SettingsPanel := preload("res://scripts/ui/settings_panel.gd")

const SAVE_SLOTS := 5 # shown at least

var main: Node
var start_message := ""

var _cam: Camera3D
var _clouds: Array = []
var _chunks: ChunkWorld
var _t := 0.0
var _ui: Control
var _buttons: VBoxContainer
var _status: Label
var _overlay: Control
var _busy := false
var _kingdom_status: Label


func _ready() -> void:
	# background world
	var gen := WorldGen.new(424242)
	WorldBuilder.make_environment(self)
	_clouds = WorldBuilder.build_scenery(gen, self)
	_chunks = ChunkWorld.new()
	_chunks.setup(gen)
	add_child(_chunks)
	_chunks.load_now(Vector3.ZERO, 2)
	for k in 3:
		var stick := Stickman.new()
		stick.position = Vector3(-2 + k * 2.2, gen.ground_y(-2 + k * 2.2, 2), 2)
		stick.rotation.y = 0.4 - k * 0.4
		add_child(stick)
		stick.set_held(["axe", "sword", "pickaxe"][k])
	_cam = Camera3D.new()
	_cam.fov = 60
	add_child(_cam)
	# ui
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_ui)
	var title := UIStyle.title_label("Stick Kingdoms", 110)
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	title.offset_top = 50
	_ui.add_child(title)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 150
	_ui.add_child(center)
	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 18)
	center.add_child(_buttons)
	_add_button("MENU_PLAY", _on_play, 44)
	_add_button("MENU_SETTINGS", _on_settings)
	_add_button("MENU_HELP", _on_help)
	_add_button("MENU_EXIT", func(): main.quit_game())
	_status = UIStyle.hud_label("", 22)
	_status.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_status.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_status.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.offset_bottom = -20
	_ui.add_child(_status)
	_refresh_status()
	Lang.changed.connect(_refresh_status)
	Net.kingdom_result.connect(_on_kingdom_result)
	if start_message != "":
		_message(start_message)


func _add_button(key: String, cb: Callable, font_size: int = 36) -> void:
	var b := UIStyle.wood_button(key, Vector2(400, 84), font_size)
	b.pressed.connect(cb)
	_buttons.add_child(b)


func _process(delta: float) -> void:
	_t += delta * 0.04
	var r := 30.0
	_cam.position = Vector3(cos(_t) * r, 11.0 + sin(_t * 2.0), sin(_t) * r)
	_cam.look_at(Vector3(0, 2.5, 0))
	_chunks.update_focus(Vector3.ZERO)
	WorldBuilder.drift_clouds(_clouds, delta)


func _refresh_status() -> void:
	if Net.logged_in:
		_status.text = tr("MENU_LOGGED_IN") % Net.username
	else:
		_status.text = ""


func _close_overlay() -> void:
	if _overlay and is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = null
	_buttons.visible = true


func _open_overlay(c: Control) -> void:
	_close_overlay()
	_overlay = c
	_buttons.visible = false
	_ui.add_child(c)


func _message(key: String) -> void:
	var m := UIStyle.modal(520)
	var l := UIStyle.label(key, 26, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m.box.add_child(l)
	var ok := UIStyle.wood_button("OK", Vector2(200, 60), 28)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.pressed.connect(_close_overlay)
	m.box.add_child(ok)
	_open_overlay(m.root)


# ------------------------------------------------------------------ settings / help

func _on_settings() -> void:
	var p := SettingsPanel.new()
	p.closed.connect(func(): _buttons.visible = true)
	_buttons.visible = false
	_ui.add_child(p)


func _on_help() -> void:
	var m := UIStyle.modal(820)
	m.box.add_child(UIStyle.heading("HELP_TITLE"))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 400)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.custom_minimum_size = Vector2(740, 0)
	text.add_theme_color_override("default_color", UIStyle.INK)
	text.add_theme_font_size_override("normal_font_size", 22)
	text.add_theme_font_size_override("bold_font_size", 26)
	text.add_theme_font_override("bold_font", UIStyle.font)
	text.text = tr("HELP_TEXT")
	scroll.add_child(text)
	m.box.add_child(scroll)
	var back := UIStyle.wood_button("CLOSE", Vector2(240, 60), 28)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_close_overlay)
	m.box.add_child(back)
	_open_overlay(m.root)


# ------------------------------------------------------------------ play / login

func _on_play() -> void:
	if _busy:
		return
	if Net.logged_in and Net.is_online():
		_show_kingdoms()
		return
	var problem := ""
	var sess := Net.load_session()
	if not sess.is_empty() and sess.token != "":
		if sess.server != "":
			Settings.server_address = sess.server
		_busy = true
		_show_wait("CONNECTING")
		if await _ensure_connected():
			Net.c_token_login.rpc_id(1, sess.user, sess.token)
			var res: Array = await Net.auth_result
			_busy = false
			if res[0]:
				_refresh_status()
				_show_kingdoms()
				return
			problem = res[1]
		else:
			problem = "ERR_CONNECT"
		_busy = false
	_show_login(problem)


func _show_wait(key: String) -> void:
	var m := UIStyle.modal(480)
	var l := UIStyle.label(key, 28)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m.box.add_child(l)
	_open_overlay(m.root)


func _is_local(addr: String) -> bool:
	var h := addr.get_slice(":", 0).strip_edges()
	return h in ["", "127.0.0.1", "localhost"]


## Connects to Settings.server_address, starting a local server first if wanted.
func _ensure_connected() -> bool:
	if Net.is_online() and Net.connected_address == Settings.server_address:
		return true
	var attempts := 1
	if Settings.host_local and _is_local(Settings.server_address):
		if Net.start_local_server():
			attempts = 6
	for i in attempts:
		if Net.connect_to(Settings.server_address) != OK:
			await get_tree().create_timer(0.6).timeout
			continue
		var done := [0]
		var ok_cb := func(): done[0] = 1
		var fail_cb := func(): done[0] = 2
		Net.connection_ok.connect(ok_cb, CONNECT_ONE_SHOT)
		Net.connection_failed.connect(fail_cb, CONNECT_ONE_SHOT)
		var waited := 0.0
		while done[0] == 0 and waited < 6.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
		if Net.connection_ok.is_connected(ok_cb):
			Net.connection_ok.disconnect(ok_cb)
		if Net.connection_failed.is_connected(fail_cb):
			Net.connection_failed.disconnect(fail_cb)
		if done[0] == 1:
			return true
		Net.close()
		await get_tree().create_timer(0.7).timeout
	return false


func _show_login(problem: String = "") -> void:
	var m := UIStyle.modal(600)
	var box: VBoxContainer = m.box
	box.add_child(UIStyle.heading("LOGIN_TITLE"))
	var info := UIStyle.label("LOGIN_INFO", 22, true)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(info)
	var user := LineEdit.new()
	user.placeholder_text = "USERNAME"
	user.text = Settings.last_username
	user.max_length = 16
	box.add_child(user)
	var pw := LineEdit.new()
	pw.placeholder_text = "PASSWORD"
	pw.secret = true
	box.add_child(pw)
	var srv_row := HBoxContainer.new()
	srv_row.add_child(UIStyle.label("SERVER", 20))
	var srv := LineEdit.new()
	srv.text = Settings.server_address
	srv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	srv_row.add_child(srv)
	box.add_child(srv_row)
	var host := CheckBox.new()
	host.text = "HOST_LOCAL"
	host.button_pressed = Settings.host_local
	box.add_child(host)
	# the address goes with the box, so nobody plays on the wrong server by accident
	host.toggled.connect(func(on: bool):
		if on != _is_local(srv.text):
			srv.text = "127.0.0.1" if on else Settings.OFFICIAL_SERVER)
	var status := UIStyle.label(problem, 22, true)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_color_override("font_color", Color(0.7, 0.1, 0.05))
	box.add_child(status)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var login := UIStyle.wood_button("LOGIN", Vector2(240, 64), 28)
	var reg := UIStyle.wood_button("REGISTER", Vector2(260, 64), 26)
	row.add_child(login)
	row.add_child(reg)
	var back := UIStyle.wood_button("BACK", Vector2(200, 56), 24)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_close_overlay)
	box.add_child(back)
	var submit := func(is_register: bool) -> void:
		if _busy:
			return
		_busy = true
		Settings.server_address = srv.text.strip_edges()
		Settings.host_local = host.button_pressed
		Settings.last_username = user.text.strip_edges()
		Settings.save_settings()
		status.add_theme_color_override("font_color", UIStyle.INK)
		status.text = "CONNECTING"
		login.disabled = true
		reg.disabled = true
		var ok: bool = await _ensure_connected()
		if ok:
			if is_register:
				Net.c_register.rpc_id(1, user.text, pw.text)
			else:
				Net.c_login.rpc_id(1, user.text, pw.text)
			var res: Array = await Net.auth_result
			ok = res[0]
			if not ok:
				status.text = res[1]
		else:
			status.text = "ERR_CONNECT"
		_busy = false
		if not is_instance_valid(login):
			return
		login.disabled = false
		reg.disabled = false
		status.add_theme_color_override("font_color", Color(0.7, 0.1, 0.05))
		if ok:
			_refresh_status()
			_show_kingdoms()
	login.pressed.connect(submit.bind(false))
	reg.pressed.connect(submit.bind(true))
	pw.text_submitted.connect(func(_t): submit.call(false))
	_open_overlay(m.root)
	if user.text == "":
		user.grab_focus()
	else:
		pw.grab_focus()


func _show_kingdoms() -> void:
	var m := UIStyle.modal(640)
	var box: VBoxContainer = m.box
	box.add_child(UIStyle.heading("KINGDOM_TITLE"))
	# own kingdoms are the saves; there is always an empty one left
	var own := Net.my_kingdoms.filter(func(k): return k.mine)
	var joined := Net.my_kingdoms.filter(func(k): return not k.mine)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	rows.add_child(UIStyle.label("KINGDOM_SAVES", 24))
	for i in maxi(SAVE_SLOTS, own.size() + 1):
		var b := UIStyle.wood_button("", Vector2(580, 50), 22)
		if i < own.size():
			var saved: Dictionary = own[i]
			b.text = tr("KINGDOM_SLOT") % [i + 1, int(saved.get("day", 1)), saved.pin]
			b.pressed.connect(func(): _enter(saved.pin))
		else:
			b.text = tr("KINGDOM_SLOT_EMPTY") % (i + 1)
			b.modulate = Color(1, 1, 1, 0.85)
			b.pressed.connect(func(): Net.c_create_kingdom.rpc_id(1))
		rows.add_child(b)
	if not joined.is_empty():
		rows.add_child(UIStyle.label("KINGDOM_JOINED", 24))
		for k in joined:
			var b := UIStyle.wood_button(tr("KINGDOM_ENTRY") % [k.pin, k.owner], Vector2(580, 50), 22)
			b.pressed.connect(func(): _enter(k.pin))
			rows.add_child(b)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(600, 330)
	scroll.add_child(rows)
	box.add_child(scroll)
	box.add_child(HSeparator.new())
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 12)
	var pin := LineEdit.new()
	pin.placeholder_text = "KINGDOM_PIN"
	pin.max_length = 6
	pin.custom_minimum_size = Vector2(250, 60)
	pin.add_theme_font_size_override("font_size", 30)
	pin.alignment = HORIZONTAL_ALIGNMENT_CENTER
	pin.text_changed.connect(func(t):
		var digits := ""
		for ch in t:
			if ch >= "0" and ch <= "9":
				digits += ch
		if digits != t:
			pin.text = digits
			pin.caret_column = digits.length())
	join_row.add_child(pin)
	var join := UIStyle.wood_button("KINGDOM_JOIN", Vector2(318, 60), 26)
	join_row.add_child(join)
	box.add_child(join_row)
	var status := UIStyle.label("", 22, true)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_color_override("font_color", Color(0.7, 0.1, 0.05))
	box.add_child(status)
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 16)
	var back := UIStyle.wood_button("BACK", Vector2(200, 56), 24)
	back.pressed.connect(_close_overlay)
	bottom.add_child(back)
	var logout := UIStyle.wood_button("MENU_LOGOUT", Vector2(200, 56), 24)
	logout.pressed.connect(func():
		Net.logout()
		_refresh_status()
		_close_overlay())
	bottom.add_child(logout)
	box.add_child(bottom)
	join.pressed.connect(func():
		if pin.text.length() != 6:
			status.text = "ERR_PIN_FORMAT"
			return
		_enter(pin.text))
	pin.text_submitted.connect(func(_t): join.pressed.emit())
	_kingdom_status = status
	_open_overlay(m.root)


func _on_kingdom_result(ok: bool, msg: String) -> void:
	if not ok and is_instance_valid(_kingdom_status):
		_kingdom_status.text = msg


func _enter(pin: String) -> void:
	Net.c_join_kingdom.rpc_id(1, pin)
