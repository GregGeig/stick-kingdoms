class_name UIStyle
extends RefCounted
## Builds the medieval theme (wooden buttons, parchment panels) in code.

const INK := Color(0.24, 0.14, 0.07)
const CREAM := Color(1.0, 0.95, 0.8)
const GOLD := Color(1.0, 0.8, 0.32)
const PARCHMENT := Color(0.93, 0.85, 0.66)

static var _theme: Theme
static var font: Font = preload("res://assets/fonts/MedievalSharp.ttf")


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = 24
	# buttons
	var normal := WoodStyleBox.new(Color(0.6, 0.38, 0.19))
	var hover := WoodStyleBox.new(Color(0.72, 0.48, 0.25))
	var pressed := WoodStyleBox.new(Color(0.48, 0.3, 0.15))
	pressed.content_margin_top = 13
	pressed.content_margin_bottom = 7
	var disabled := WoodStyleBox.new(Color(0.36, 0.31, 0.26))
	for type in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type, normal)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		t.set_stylebox("disabled", type, disabled)
		t.set_stylebox("focus", type, StyleBoxEmpty.new())
		t.set_color("font_color", type, CREAM)
		t.set_color("font_hover_color", type, Color(1, 1, 0.9))
		t.set_color("font_pressed_color", type, GOLD)
		t.set_color("font_focus_color", type, CREAM)
		t.set_color("font_hover_pressed_color", type, GOLD)
		t.set_color("font_disabled_color", type, Color(0.68, 0.64, 0.58))
		t.set_color("font_outline_color", type, Color(0.2, 0.1, 0.04))
		t.set_constant("outline_size", type, 5)
	# panels: parchment with dark wooden frame
	var parch := StyleBoxFlat.new()
	parch.bg_color = PARCHMENT
	parch.border_color = Color(0.38, 0.22, 0.1)
	parch.set_border_width_all(8)
	parch.set_corner_radius_all(14)
	parch.shadow_color = Color(0, 0, 0, 0.45)
	parch.shadow_size = 14
	parch.set_content_margin_all(28)
	t.set_stylebox("panel", "PanelContainer", parch)
	t.set_stylebox("panel", "Panel", parch)
	t.set_stylebox("panel", "PopupMenu", parch)
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", Color(0.55, 0.2, 0.05))
	t.set_color("font_color", "Label", INK)
	t.set_color("font_color", "CheckBox", INK)
	t.set_color("font_hover_color", "CheckBox", Color(0.45, 0.2, 0.05))
	t.set_color("font_pressed_color", "CheckBox", INK)
	t.set_color("font_hover_pressed_color", "CheckBox", INK)
	t.set_color("font_focus_color", "CheckBox", INK)
	t.set_stylebox("focus", "CheckBox", StyleBoxEmpty.new())
	# text fields
	var field := StyleBoxFlat.new()
	field.bg_color = Color(0.99, 0.95, 0.85)
	field.border_color = Color(0.45, 0.28, 0.13)
	field.set_border_width_all(3)
	field.set_corner_radius_all(6)
	field.set_content_margin_all(10)
	var field_focus: StyleBoxFlat = field.duplicate()
	field_focus.border_color = Color(0.75, 0.45, 0.1)
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", field_focus)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color(0.45, 0.35, 0.25, 0.7))
	t.set_color("caret_color", "LineEdit", INK)
	# sliders
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.4, 0.25, 0.12)
	track.set_corner_radius_all(4)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var fill: StyleBoxFlat = track.duplicate()
	fill.bg_color = Color(0.85, 0.6, 0.25)
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	# scroll / tooltip
	var tip: StyleBoxFlat = parch.duplicate()
	tip.set_content_margin_all(10)
	tip.set_border_width_all(3)
	tip.shadow_size = 4
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", INK)
	_theme = t
	return t


static func title_label(text: String, size: int = 96) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", GOLD)
	l.add_theme_color_override("font_outline_color", Color(0.22, 0.11, 0.04))
	l.add_theme_constant_override("outline_size", int(size * 0.2))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	l.add_theme_constant_override("shadow_offset_x", 4)
	l.add_theme_constant_override("shadow_offset_y", 6)
	return l


static func heading(text: String, size: int = 40) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.45, 0.2, 0.06))
	return l


static func hud_label(text: String = "", size: int = 22) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", CREAM)
	l.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.03))
	l.add_theme_constant_override("outline_size", 6)
	return l


static func wood_button(text: String, size: Vector2 = Vector2(320, 70), font_size: int = 32) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.add_theme_font_size_override("font_size", font_size)
	b.pressed.connect(func(): Audio.play("click", 0.0))
	return b


static func label(text: String, size: int = 24, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## Centered parchment panel inside a full-screen dimmer. Returns {root, box}.
static func modal(min_width: float = 560.0, dim: bool = true) -> Dictionary:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	if dim:
		var shade := ColorRect.new()
		shade.color = Color(0, 0, 0, 0.45)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(min_width, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	return {"root": root, "box": box, "panel": panel}
