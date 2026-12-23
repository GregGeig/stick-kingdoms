extends Control
## Settings: music/sfx volume, mouse sensitivity, invert Y, language and a controls overview.

signal closed


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := UIStyle.modal(760)
	add_child(m.root)
	var box: VBoxContainer = m.box
	box.add_child(UIStyle.heading("SET_TITLE"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	_slider(grid, "SET_MUSIC", Settings.music_volume, 0.0, 1.0, func(v): Settings.music_volume = v)
	_slider(grid, "SET_SFX", Settings.sfx_volume, 0.0, 1.0, func(v): Settings.sfx_volume = v)
	_slider(grid, "SET_SENS", Settings.mouse_sensitivity, 0.05, 1.0, func(v): Settings.mouse_sensitivity = v)
	grid.add_child(UIStyle.label("SET_INVERT"))
	var inv := CheckBox.new()
	inv.button_pressed = Settings.invert_y
	inv.toggled.connect(func(on):
		Settings.invert_y = on
		Settings.save_settings())
	grid.add_child(inv)
	grid.add_child(UIStyle.label("SET_LANG"))
	var lang := OptionButton.new()
	lang.add_item("English")
	lang.add_item("Deutsch")
	lang.selected = 1 if Settings.language == "de" else 0
	lang.custom_minimum_size = Vector2(260, 54)
	lang.item_selected.connect(func(i):
		Settings.language = "de" if i == 1 else "en"
		Settings.save_settings())
	grid.add_child(lang)
	box.add_child(HSeparator.new())
	box.add_child(UIStyle.heading("SET_CONTROLS", 30))
	var cg := GridContainer.new()
	cg.columns = 2
	cg.add_theme_constant_override("h_separation", 30)
	box.add_child(cg)
	var rows := [
		["W A S D", "CTRL_MOVE"], ["KEY_MOUSE", "CTRL_LOOK"], ["KEY_SPACE", "CTRL_JUMP"], ["KEY_SHIFT", "CTRL_SPRINT"],
		["KEY_LMB", "CTRL_ATTACK"], ["KEY_RMB", "CTRL_USE"], ["E", "CTRL_PICKUP"], ["TAB", "CTRL_INV"],
		["KEY_WHEEL", "CTRL_SLOTS"], ["R", "CTRL_ROTATE"], ["ESC", "CTRL_PAUSE"],
	]
	for r in rows:
		var k := UIStyle.label(r[0], 20)
		k.add_theme_color_override("font_color", Color(0.55, 0.25, 0.05))
		cg.add_child(k)
		cg.add_child(UIStyle.label(r[1], 20))
	var close := UIStyle.wood_button("CLOSE", Vector2(240, 60), 28)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func():
		Settings.save_settings()
		closed.emit()
		queue_free())
	box.add_child(close)


func _slider(grid: GridContainer, key: String, value: float, lo: float, hi: float, setter: Callable) -> void:
	grid.add_child(UIStyle.label(key))
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.01
	s.value = value
	s.custom_minimum_size = Vector2(300, 30)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(func(v):
		setter.call(v)
		Settings.changed.emit())
	s.drag_ended.connect(func(_c): Settings.save_settings())
	grid.add_child(s)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		Settings.save_settings()
		closed.emit()
		queue_free()
		get_viewport().set_input_as_handled()
