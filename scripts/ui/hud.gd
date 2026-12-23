extends Control
## In-game HUD: kingdom PIN, crosshair, 5-slot hotbar, food bar, hints and toast messages.

const Minimap := preload("res://scripts/ui/minimap.gd")

var game
var map: Minimap
var _pin: Label
var _slots: Array[ItemSlot] = []
var _hint: Label
var _toasts: VBoxContainer
var _food: Control
var _food_label: Label
var _starving: Label
var _pin_value := ""
var _health: Control
var _clock: Label
var _clock_icon: Control
var _clock_t := 0.0
var _clock_key := ""
var _flash: ColorRect


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# PIN badge
	var badge := PanelContainer.new()
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(0.2, 0.12, 0.06, 0.75)
	bs.border_color = Color(0.75, 0.55, 0.25)
	bs.set_border_width_all(3)
	bs.set_corner_radius_all(8)
	bs.set_content_margin_all(10)
	badge.add_theme_stylebox_override("panel", bs)
	badge.position = Vector2(20, 20)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin = UIStyle.hud_label("", 26)
	badge.add_child(_pin)
	add_child(badge)
	# crosshair
	var cross := Control.new()
	cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.draw.connect(func():
		cross.draw_circle(Vector2.ZERO, 4.0, Color(0, 0, 0, 0.5))
		cross.draw_circle(Vector2.ZERO, 2.5, Color(1, 0.95, 0.8, 0.95))
	)
	add_child(cross)
	# bottom area
	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -18
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 8)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	_starving = UIStyle.hud_label("HUD_STARVING", 24)
	_starving.add_theme_color_override("font_color", Color(1, 0.45, 0.35))
	_starving.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_starving.visible = false
	bottom.add_child(_starving)
	_hint = UIStyle.hud_label("", 24)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(_hint)
	var hp_row := HBoxContainer.new()
	hp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hp_row.add_theme_constant_override("separation", 10)
	hp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_row.add_child(UIStyle.hud_label("HUD_HEALTH", 20))
	_health = Control.new()
	_health.custom_minimum_size = Vector2(300, 16)
	_health.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health.draw.connect(_draw_health)
	hp_row.add_child(_health)
	bottom.add_child(hp_row)
	var food_row := HBoxContainer.new()
	food_row.alignment = BoxContainer.ALIGNMENT_CENTER
	food_row.add_theme_constant_override("separation", 10)
	food_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_food_label = UIStyle.hud_label("HUD_HUNGER", 20)
	food_row.add_child(_food_label)
	_food = Control.new()
	_food.custom_minimum_size = Vector2(300, 16)
	_food.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_food.draw.connect(_draw_food)
	food_row.add_child(_food)
	bottom.add_child(food_row)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 6)
	bottom.add_child(bar)
	for k in Items.HOTBAR_SIZE:
		var s := ItemSlot.new(k, 78)
		s.key_hint = str(k + 1)
		s.clicked.connect(func(i, _b): game.select_slot(i))
		bar.add_child(s)
		_slots.append(s)
	# day / night clock (top right)
	var clock_box := HBoxContainer.new()
	clock_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	clock_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	clock_box.offset_right = -20
	clock_box.offset_top = 20
	clock_box.add_theme_constant_override("separation", 10)
	clock_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_icon = Control.new()
	_clock_icon.custom_minimum_size = Vector2(40, 40)
	_clock_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_icon.draw.connect(_draw_clock_icon)
	clock_box.add_child(_clock_icon)
	_clock = UIStyle.hud_label("", 26)
	clock_box.add_child(_clock)
	add_child(clock_box)
	# map below the clock
	map = Minimap.new()
	map.game = game
	map.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	map.offset_left = -20 - Minimap.SIZE
	map.offset_right = -20
	map.offset_top = 72
	map.offset_bottom = 72 + Minimap.SIZE
	add_child(map)
	# red flash when hurt
	_flash = ColorRect.new()
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(0.8, 0.0, 0.0, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)
	Net.health_changed.connect(func(_v, _h): _health.queue_redraw())
	# toasts
	_toasts = VBoxContainer.new()
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toasts.offset_top = 90
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)
	Net.inventory_changed.connect(refresh)
	Net.hunger_changed.connect(func(_v): _food.queue_redraw())
	Net.toast.connect(func(key, args): toast(key, args))
	Lang.changed.connect(_refresh_pin)
	refresh()


func set_pin(pin: String) -> void:
	_pin_value = pin
	_refresh_pin()


func _refresh_pin() -> void:
	_pin.text = tr("HUD_PIN") % _pin_value


func refresh() -> void:
	for k in _slots.size():
		_slots[k].set_stack(Net.inventory[k] if k < Net.inventory.size() else {})
		_slots[k].selected = k == Net.selected
	_food.queue_redraw()


func _draw_food() -> void:
	var r := Rect2(Vector2.ZERO, _food.size)
	_food.draw_rect(r.grow(2), Color(0.15, 0.08, 0.03, 0.9))
	var f := clampf(Net.hunger / 100.0, 0.0, 1.0)
	var c := Color(0.85, 0.55, 0.2).lerp(Color(0.95, 0.25, 0.15), 1.0 - f) if f < 0.3 else Color(0.85, 0.55, 0.2)
	_food.draw_rect(Rect2(r.position, Vector2(r.size.x * f, r.size.y)), c)
	_starving.visible = Net.hunger <= 0.0


func set_hint(text: String) -> void:
	if _hint.text != text:
		_hint.text = text


func toast(key: String, args: Array = []) -> void:
	var targs: Array = []
	for a in args:
		targs.append(tr(a) if a is String else a)
	var text := tr(key)
	if not targs.is_empty():
		text = text % targs
	var l := UIStyle.hud_label(text, 26)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toasts.add_child(l)
	if _toasts.get_child_count() > 4:
		_toasts.get_child(0).queue_free()
	var tw := l.create_tween()
	tw.tween_interval(2.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


func _draw_health() -> void:
	var r := Rect2(Vector2.ZERO, _health.size)
	_health.draw_rect(r.grow(2), Color(0.15, 0.08, 0.03, 0.9))
	var f := clampf(Net.health / Items.MAX_HP, 0.0, 1.0)
	_health.draw_rect(Rect2(r.position, Vector2(r.size.x * f, r.size.y)), Color(0.85, 0.15, 0.12).lightened(0.15 * f))


func damage_flash() -> void:
	_health.queue_redraw()
	_flash.color.a = 0.35
	var tw := _flash.create_tween()
	tw.tween_property(_flash, "color:a", 0.0, 0.5)


func set_clock(t: float, day: int) -> void:
	_clock_t = t
	var key := "PHASE_NIGHT"
	if not Items.is_night(t):
		if t < 0.2 or t >= Items.NIGHT_END:
			key = "PHASE_MORNING"
		elif t < 0.45:
			key = "PHASE_NOON"
		else:
			key = "PHASE_EVENING"
	var text := tr("HUD_DAY") % day + "  ·  " + tr(key)
	if text != _clock.text:
		_clock.text = text
	_clock_icon.queue_redraw()


func _draw_clock_icon() -> void:
	var c := _clock_icon.size / 2.0
	_clock_icon.draw_circle(c, 19, Color(0.15, 0.08, 0.03, 0.85))
	if Items.is_night(_clock_t):
		_clock_icon.draw_circle(c, 13, Color(0.92, 0.92, 1.0))
		_clock_icon.draw_circle(c + Vector2(6, -4), 11, Color(0.15, 0.08, 0.03))
	else:
		for k in 8:
			var a := k * TAU / 8.0
			_clock_icon.draw_line(c + Vector2(cos(a), sin(a)) * 11, c + Vector2(cos(a), sin(a)) * 16, Color(1, 0.8, 0.2), 2.5)
		_clock_icon.draw_circle(c, 9, Color(1, 0.85, 0.25))
