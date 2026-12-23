class_name ItemSlot
extends Control
## One inventory/hotbar slot: wooden frame, icon, stack count, durability bar.

signal clicked(index: int, button: int)

var index := 0
var stack: Dictionary = {}
var selected := false:
	set(v):
		selected = v
		queue_redraw()
var picked := false:
	set(v):
		picked = v
		queue_redraw()
var key_hint := ""
var empty_icon := "" # shown faintly while the slot is empty
var empty_tip := ""

var _icon: ItemIcon
var _count: Label


func _init(p_index: int = 0, p_size: float = 72.0) -> void:
	index = p_index
	custom_minimum_size = Vector2(p_size, p_size)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_icon = ItemIcon.new()
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon.offset_left = 8
	_icon.offset_top = 8
	_icon.offset_right = -8
	_icon.offset_bottom = -8
	add_child(_icon)
	_count = UIStyle.hud_label("", 20)
	_count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_count.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_count.offset_right = -6
	_count.offset_bottom = -2
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_count)


## What a tool made from ore or a ring does.
static func describe(id: String) -> String:
	var d := Items.def(id)
	var about: Array = []
	if Items.shape_name(id) != "":
		about.append(TranslationServer.translate("SHAPE_%s_NOTE" % Items.shape_name(id).to_upper()))
	if d.has("power"):
		about.append(TranslationServer.translate("DESC_TOOL") % [String.num(d.power, 1), int(d.durability)])
	if not about.is_empty():
		return "\n".join(about)
	if d.kind == "accessory":
		return TranslationServer.translate("DESC_" + id.to_upper())
	return ""


func set_stack(s: Dictionary) -> void:
	stack = s
	_icon.item_id = empty_icon if s.is_empty() else String(s.id)
	_icon.modulate = Color(1, 1, 1, 0.22) if s.is_empty() else Color.WHITE
	_count.text = str(s.n) if not s.is_empty() and int(s.n) > 1 else ""
	if s.is_empty():
		tooltip_text = tr(empty_tip) if empty_tip != "" else ""
	else:
		var tip := tr(Items.name_key(s.id))
		var about := describe(s.id)
		if about != "":
			tip += "\n" + about
		if s.has("d"):
			tip += "\n" + tr("TIP_DURABILITY") % [int(s.d), int(Items.def(s.id).durability)]
		if Items.def(s.id).kind == "food":
			tip += "\n" + tr("TIP_EAT")
		tooltip_text = tip
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var bg := Color(0.3, 0.2, 0.12, 0.85)
	draw_rect(r, bg)
	draw_rect(r.grow(-3), Color(0.45, 0.3, 0.17, 0.6), false, 2)
	var border := Color(1, 0.82, 0.3) if selected else Color(0.16, 0.09, 0.04)
	if picked:
		border = Color(0.4, 0.9, 1)
	draw_rect(r, border, false, 5 if selected or picked else 3)
	if not stack.is_empty() and stack.has("d"):
		var maxd := float(Items.def(stack.id).durability)
		var f := clampf(float(stack.d) / maxd, 0.0, 1.0)
		var bar := Rect2(Vector2(8, size.y - 10), Vector2(size.x - 16, 5))
		draw_rect(bar, Color(0, 0, 0, 0.6))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * f, bar.size.y)), Color(1 - f, f, 0.15).lightened(0.15))
	if key_hint != "":
		draw_string(UIStyle.font, Vector2(6, 18), key_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.95, 0.8, 0.85))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		clicked.emit(index, event.button_index)
		accept_event()
