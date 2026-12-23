extends Control
## Window of the castle's chair: buys upgrades with what lies in the chest next to it.

var game
var castle_id := -1
## the chest stays open while this window is shown (Game closes it again)
var chest_mode := true
var _rows: Array = [] # [{upgrade, button, cost}]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := UIStyle.modal(720)
	add_child(m.root)
	var box: VBoxContainer = m.box
	box.add_child(UIStyle.heading("UPGRADE_TITLE", 40))
	var info := UIStyle.label("UPGRADE_INFO", 18)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.modulate = Color(1, 1, 1, 0.8)
	box.add_child(info)
	for u in Items.UPGRADES:
		box.add_child(_row(u))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	var chest := UIStyle.wood_button("UPGRADE_CHEST", Vector2(260, 56), 22)
	chest.pressed.connect(func(): game.open_chest_from_chair(castle_id))
	buttons.add_child(chest)
	var close := UIStyle.wood_button("CLOSE", Vector2(200, 56), 22)
	close.pressed.connect(func(): game._toggle_inventory())
	buttons.add_child(close)
	Net.chest_changed.connect(func(_id): refresh())
	refresh()


func _row(u: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var icon := ItemIcon.new(u.id)
	icon.custom_minimum_size = Vector2(64, 64)
	row.add_child(icon)
	var txt := VBoxContainer.new()
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.add_theme_constant_override("separation", 0)
	var key := "UPGRADE_" + String(u.id).to_upper()
	txt.add_child(UIStyle.label(key, 24))
	var note := UIStyle.label(key + "_NOTE", 16)
	note.modulate = Color(1, 1, 1, 0.8)
	txt.add_child(note)
	var cost := UIStyle.label("", 18)
	txt.add_child(cost)
	row.add_child(txt)
	var b := UIStyle.wood_button("UPGRADE_BUY", Vector2(150, 56), 22)
	b.pressed.connect(func(): Net.c_upgrade.rpc_id(1, castle_id, u.id))
	row.add_child(b)
	_rows.append({"upgrade": u, "button": b, "cost": cost})
	return row


func refresh() -> void:
	var castle: Dictionary = game.building_by_id(castle_id)
	for row in _rows:
		var u: Dictionary = row.upgrade
		var parts: Array = []
		for item in u.cost:
			parts.append("%d/%d %s" % [mini(Items.count(Net.chest, item), u.cost[item]), u.cost[item], tr(Items.name_key(item))])
		row.cost.text = ", ".join(parts)
		var bought := Items.has_upgrade(castle, u.id)
		row.cost.visible = not bought
		row.button.text = "UPGRADE_DONE" if bought else "UPGRADE_BUY"
		row.button.disabled = bought or not Items.can_afford(Net.chest, u.cost)
