extends Control
## Window of an anvil: gives the sword in the player's hand another shape.

var game
var chest_mode := false # Game asks every window whether a chest is open
var _sword: ItemIcon
var _name: Label
var _rows: Array = [] # [{shape, icon, button}]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := UIStyle.modal(720)
	add_child(m.root)
	var box: VBoxContainer = m.box
	box.add_child(UIStyle.heading("ITEM_ANVIL", 40))
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 14)
	box.add_child(top)
	_sword = ItemIcon.new()
	_sword.custom_minimum_size = Vector2(56, 56)
	top.add_child(_sword)
	_name = UIStyle.label("", 24)
	top.add_child(_name)
	for shape in Items.SWORD_SHAPES:
		box.add_child(_row(shape))
	var close := UIStyle.wood_button("CLOSE", Vector2(200, 56), 22)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func(): game._toggle_inventory())
	box.add_child(close)
	Net.inventory_changed.connect(refresh)
	refresh()


func _row(shape: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var icon := ItemIcon.new()
	icon.custom_minimum_size = Vector2(64, 64)
	row.add_child(icon)
	var txt := VBoxContainer.new()
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.add_theme_constant_override("separation", 0)
	var key := "SHAPE_" + (shape if shape != "" else "normal").to_upper()
	txt.add_child(UIStyle.label(key, 24))
	var note := UIStyle.label(key + "_NOTE", 16)
	note.modulate = Color(1, 1, 1, 0.8)
	txt.add_child(note)
	var cost := UIStyle.label("", 18)
	txt.add_child(cost)
	row.add_child(txt)
	var b := UIStyle.wood_button("REFORGE", Vector2(190, 56), 22)
	b.pressed.connect(func():
		Net.c_craft.rpc_id(1, "@" + shape)
		Audio.play("craft", 0.0))
	row.add_child(b)
	_rows.append({"shape": shape, "icon": icon, "button": b, "cost": cost})
	return row


func refresh() -> void:
	var held := Net.held_item_id()
	var ok := Items.base(held) == "sword"
	_sword.visible = ok
	_sword.item_id = held if ok else ""
	_name.text = Items.name_key(held) if ok else "ANVIL_NO_SWORD"
	var parts: Array = []
	for item in Items.REFORGE_COST:
		parts.append("%d/%d %s" % [mini(Items.count(Net.inventory, item), Items.REFORGE_COST[item]), Items.REFORGE_COST[item], tr(Items.name_key(item))])
	for row in _rows:
		row.icon.item_id = Items.reshaped(held if ok else "sword", row.shape)
		var same: bool = ok and Items.shape_name(held) == row.shape
		row.cost.text = "" if same else ", ".join(parts)
		row.button.text = "REFORGE_CURRENT" if same else "REFORGE"
		row.button.disabled = not ok or same or not Items.can_afford(Net.inventory, Items.REFORGE_COST)
