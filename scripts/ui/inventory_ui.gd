extends Control
## TAB screen: crafting on the left, 16-slot inventory + hotbar in the middle, character on the right.

var game
## true when opened with E at a tool station: lists only tool recipes (which can only be
## crafted there). The TAB inventory lists only the recipes that need no station.
var station_mode := false
## true when a chest is open: its slots take the place of the crafting list.
var chest_mode := false
var _slots: Array[ItemSlot] = []
var _picked := -1
var _craft_rows: Array = [] # [{recipe, button, note}]
var _preview: Stickman
var _check_acc := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := UIStyle.modal(0)
	add_child(m.root)
	var box: VBoxContainer = m.box
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 34)
	box.add_child(cols)
	_slots.resize(Items.ALL_SLOTS + (Items.CHEST_SLOTS if chest_mode else 0))
	cols.add_child(_build_chest() if chest_mode else _build_crafting())
	cols.add_child(VSeparator.new())
	cols.add_child(_build_inventory())
	cols.add_child(VSeparator.new())
	cols.add_child(_build_character())
	var hint := UIStyle.label("INV_HINT", 18)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate = Color(1, 1, 1, 0.75)
	box.add_child(hint)
	Net.inventory_changed.connect(refresh)
	Net.chest_changed.connect(func(_id): refresh())
	refresh()


func _build_crafting() -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(440, 0)
	v.add_theme_constant_override("separation", 8)
	v.add_child(UIStyle.heading("STATION_TITLE" if station_mode else "CRAFT_TITLE", 34))
	var list := v
	if station_mode: # too many for the screen
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size = Vector2(470, 470)
		v.add_child(scroll)
		list = VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 8)
		scroll.add_child(list)
	for r in Items.RECIPES:
		if bool(r.station) != station_mode:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var icon := ItemIcon.new(r.id)
		icon.custom_minimum_size = Vector2(58, 58)
		row.add_child(icon)
		var txt := VBoxContainer.new()
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt.add_theme_constant_override("separation", 0)
		txt.add_child(UIStyle.label(Items.name_key(r.id), 22))
		var cost := UIStyle.label("", 17)
		cost.modulate = Color(1, 1, 1, 0.8)
		txt.add_child(cost)
		var about := ItemSlot.describe(r.id)
		if about != "":
			var what := UIStyle.label(about, 15, true)
			what.modulate = Color(1, 1, 1, 0.8)
			txt.add_child(what)
		var note := UIStyle.label("CRAFT_NEEDS_STATION", 15)
		note.add_theme_color_override("font_color", Color(0.7, 0.15, 0.05))
		note.visible = false
		txt.add_child(note)
		row.add_child(txt)
		var b := UIStyle.wood_button("CRAFT", Vector2(130, 52), 22)
		b.pressed.connect(func():
			Net.c_craft.rpc_id(1, r.id)
			Audio.play("craft", 0.0)
		)
		row.add_child(b)
		list.add_child(row)
		_craft_rows.append({"recipe": r, "button": b, "note": note, "cost": cost})
	if not station_mode:
		var tip := UIStyle.label("CRAFT_TOOLS_AT_STATION", 16)
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip.modulate = Color(1, 1, 1, 0.75)
		v.add_child(tip)
	return v


## The open chest: slots after the inventory's.
func _build_chest() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.add_child(UIStyle.heading("ITEM_CHEST", 34))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	v.add_child(grid)
	for k in Items.CHEST_SLOTS:
		var idx := Items.ALL_SLOTS + k
		var s := ItemSlot.new(idx, 80)
		s.clicked.connect(_on_slot)
		grid.add_child(s)
		_slots[idx] = s
	return v


func _build_inventory() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.add_child(UIStyle.heading("INV_TITLE", 34))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	v.add_child(grid)
	for k in Items.BACKPACK_SIZE:
		var idx := Items.HOTBAR_SIZE + k
		var s := ItemSlot.new(idx, 80)
		s.clicked.connect(_on_slot)
		grid.add_child(s)
		_slots[idx] = s
	var hb_label := UIStyle.label("HOTBAR", 22)
	hb_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hb_label)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(hb)
	for k in Items.HOTBAR_SIZE:
		var s := ItemSlot.new(k, 64)
		s.key_hint = str(k + 1)
		s.clicked.connect(_on_slot)
		hb.add_child(s)
		_slots[k] = s
	# slot 6 is for the ring; it only shows up here, not in the hotbar while playing
	hb.add_child(VSeparator.new())
	var ring := ItemSlot.new(Items.ACCESSORY_SLOT, 64)
	ring.key_hint = "6"
	ring.empty_icon = "ring_healing"
	ring.empty_tip = "TIP_ACCESSORY_SLOT"
	ring.clicked.connect(_on_slot)
	hb.add_child(ring)
	_slots[Items.ACCESSORY_SLOT] = ring
	return v


func _build_character() -> Control:
	var v := VBoxContainer.new()
	v.add_child(UIStyle.heading("CHAR_TITLE", 34))
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = Vector2(300, 460)
	v.add_child(svc)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	svc.add_child(vp)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.1, 3.0)
	cam.fov = 45
	vp.add_child(cam)
	cam.look_at_from_position(cam.position, Vector3(0, 0.95, 0))
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 30, 0)
	vp.add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.9, 0.85, 0.75)
	env.environment.ambient_light_energy = 0.7
	vp.add_child(env)
	var disc := MeshBuilder.mesh_instance(MeshBuilder.new().add(MeshBuilder.cyl(0.7, 0.75, 0.08, 10), Transform3D(Basis(), Vector3(0, -0.04, 0)), WorldBuilder.GRASS_B).commit())
	vp.add_child(disc)
	_preview = Stickman.new()
	vp.add_child(_preview)
	var name_l := UIStyle.label(Net.username, 26)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name_l)
	return v


func _process(delta: float) -> void:
	if _preview:
		_preview.rotation.y += delta * 0.6
		_preview.set_held(Net.held_item_id())
	_check_acc += delta
	if _check_acc > 0.4:
		_check_acc = 0.0
		_refresh_crafting()


func refresh() -> void:
	for k in _slots.size():
		_slots[k].set_stack(_stack(k))
		_slots[k].selected = k == Net.selected
		_slots[k].picked = k == _picked
	_refresh_crafting()


## What lies in a slot of the inventory or, after those, of the open chest.
func _stack(k: int) -> Dictionary:
	var inv := Net.inventory
	if k >= Items.ALL_SLOTS:
		inv = Net.chest
		k -= Items.ALL_SLOTS
	return inv[k] if k < inv.size() else {}


func _refresh_crafting() -> void:
	var near: bool = game.station_in_reach() if game else false
	for row in _craft_rows:
		var r: Dictionary = row.recipe
		var parts: Array = []
		for item in r.cost:
			var have := Items.count(Net.inventory, item)
			parts.append("%d/%d %s" % [mini(have, r.cost[item]), r.cost[item], tr(Items.name_key(item))])
		row.cost.text = ", ".join(parts)
		var site_cost: Dictionary = Items.def(r.id).get("build_cost", {})
		if r.cost.is_empty() and not site_cost.is_empty():
			var need: Array = []
			for item in site_cost:
				need.append("%d %s" % [site_cost[item], tr(Items.name_key(item))])
			row.cost.text = tr("CRAFT_SITE_NOTE") % ", ".join(need)
			row.cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var blocked: bool = r.station and not near
		if r.has("needs") and not (game and Items.has_finished(game._buildings, r.needs)):
			blocked = true
			row.note.text = "CRAFT_NEEDS_CASTLE"
		row.note.visible = blocked
		row.button.disabled = blocked or not Items.can_afford(Net.inventory, r.cost)


## Puts a ring on, or takes it off into the first free slot.
func _wear_ring(index: int) -> void:
	var to := Items.ACCESSORY_SLOT
	if index == Items.ACCESSORY_SLOT:
		to = -1
		for k in Items.TOTAL_SLOTS:
			if _stack(k).is_empty():
				to = k
				break
	if to >= 0:
		Net.c_move_slot.rpc_id(1, index, to)
		Audio.play("pickup", 0.0)


func _on_slot(index: int, button: int) -> void:
	var st := _stack(index)
	if button == MOUSE_BUTTON_RIGHT:
		if index < Items.TOTAL_SLOTS and not st.is_empty() and Items.def(st.id).kind == "food":
			Net.c_eat.rpc_id(1, index)
			Audio.play("eat")
		elif index < Items.ALL_SLOTS and not st.is_empty() and Items.def(st.id).kind == "accessory":
			_wear_ring(index)
		return
	if button != MOUSE_BUTTON_LEFT:
		return
	if _picked < 0:
		if not st.is_empty():
			_picked = index
			Audio.play("click", 0.0)
	else:
		if _picked != index:
			if chest_mode:
				Net.c_chest_move.rpc_id(1, _picked, index)
			else:
				Net.c_move_slot.rpc_id(1, _picked, index)
			Audio.play("pickup", 0.0)
		_picked = -1
	refresh()
