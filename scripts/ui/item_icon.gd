class_name ItemIcon
extends Control
## Vector-drawn item icons (no image files needed).

var item_id := "":
	set(v):
		item_id = v
		queue_redraw()


func _init(id: String = "") -> void:
	item_id = id
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if item_id == "":
		return
	var s := minf(size.x, size.y)
	var o := (size - Vector2(s, s)) / 2.0
	draw_set_transform(o, 0.0, Vector2(s / 100.0, s / 100.0))
	var wood := Color(0.62, 0.4, 0.2)
	var wood_d := Color(0.38, 0.22, 0.1)
	var stone := Color(0.62, 0.62, 0.66)
	var mat: String = Items.def(item_id).get("mat", "")
	if mat != "":
		stone = Models.MATERIAL_COLORS[mat]
	var stone_d := Color(0.36, 0.36, 0.4)
	var outline := Color(0.15, 0.08, 0.04)
	var kind := Items.base(item_id)
	if Items.shape_name(item_id) != "":
		kind = Items.shape_name(item_id)
	var brass := Color(0.92, 0.72, 0.22)
	match kind:
		"longsword":
			_poly(PackedVector2Array([Vector2(33, 61), Vector2(82, 8), Vector2(94, 5), Vector2(91, 17), Vector2(39, 67)]), stone, outline)
			draw_line(Vector2(40, 60), Vector2(84, 14), stone_d, 2)
			draw_line(Vector2(20, 48), Vector2(52, 80), outline, 10)
			draw_line(Vector2(20, 48), Vector2(52, 80), stone_d, 6)
			draw_line(Vector2(35, 65), Vector2(12, 90), outline, 11)
			draw_line(Vector2(35, 65), Vector2(12, 90), wood_d, 7)
			draw_circle(Vector2(11, 91), 7, outline)
			draw_circle(Vector2(11, 91), 4.5, stone)
		"katana":
			_poly(PackedVector2Array([Vector2(34, 62), Vector2(56, 44), Vector2(75, 24), Vector2(90, 5), Vector2(86, 22), Vector2(66, 44), Vector2(40, 68)]), stone, outline)
			draw_line(Vector2(36, 66), Vector2(12, 90), outline, 12)
			draw_line(Vector2(36, 66), Vector2(12, 90), Color(0.2, 0.17, 0.26), 8)
			for k in 3:
				draw_circle(Vector2(30 - k * 7, 72 + k * 7), 2.2, Color(0.85, 0.8, 0.7))
			draw_line(Vector2(29, 57), Vector2(45, 73), outline, 9)
			draw_line(Vector2(30, 58), Vector2(44, 72), brass, 5)
		"ottoman":
			_poly(PackedVector2Array([Vector2(32, 60), Vector2(50, 48), Vector2(62, 32), Vector2(68, 14), Vector2(72, 4), Vector2(86, 22), Vector2(82, 40), Vector2(66, 58), Vector2(40, 69)]), stone, outline)
			draw_polyline(PackedVector2Array([Vector2(38, 63), Vector2(58, 50), Vector2(70, 34), Vector2(75, 16)]), stone_d, 2)
			draw_polyline(PackedVector2Array([Vector2(35, 65), Vector2(18, 80), Vector2(20, 93)]), outline, 12)
			draw_polyline(PackedVector2Array([Vector2(35, 65), Vector2(18, 80), Vector2(20, 92)]), wood_d, 8)
			draw_line(Vector2(24, 53), Vector2(47, 78), outline, 9)
			draw_line(Vector2(25, 54), Vector2(46, 77), brass, 5)
		"anvil":
			_poly(PackedVector2Array([Vector2(28, 72), Vector2(72, 72), Vector2(76, 94), Vector2(24, 94)]), wood, outline)
			_poly(PackedVector2Array([Vector2(6, 34), Vector2(30, 28), Vector2(90, 28), Vector2(90, 44), Vector2(66, 50), Vector2(64, 60), Vector2(76, 72), Vector2(26, 72), Vector2(38, 60), Vector2(36, 50), Vector2(18, 44)]), Color(0.4, 0.41, 0.46), outline)
			draw_line(Vector2(32, 33), Vector2(86, 33), Color(0.65, 0.66, 0.72), 3)
		"wood":
			draw_line(Vector2(18, 70), Vector2(80, 36), outline, 30)
			draw_line(Vector2(20, 69), Vector2(78, 37), Color(0.58, 0.27, 0.2), 24)
			draw_circle(Vector2(80, 36), 15, outline)
			draw_circle(Vector2(80, 36), 12, Color(0.85, 0.65, 0.4))
			draw_arc(Vector2(80, 36), 7, 0, TAU, 16, wood, 2)
		"stone":
			var pts := PackedVector2Array([Vector2(20, 70), Vector2(28, 38), Vector2(52, 24), Vector2(76, 34), Vector2(84, 62), Vector2(62, 80), Vector2(32, 80)])
			_poly(pts, stone, outline)
			draw_polyline(PackedVector2Array([Vector2(28, 38), Vector2(48, 50), Vector2(76, 34)]), stone_d, 3)
			draw_line(Vector2(48, 50), Vector2(52, 78), stone_d, 3)
		"iron", "copper", "gold":
			var c: Color = Models.ORE_COLORS[item_id]
			_poly(_blob(Vector2(50, 56), 34, 26), Color(0.36, 0.34, 0.33), outline)
			for p in [Vector2(36, 48), Vector2(58, 44), Vector2(48, 66), Vector2(68, 62), Vector2(30, 64)]:
				draw_circle(p, 8, c.darkened(0.3))
				draw_circle(p - Vector2(1.5, 1.5), 6, c)
			if item_id == "gold":
				draw_circle(Vector2(56, 42), 2.5, Color(1, 1, 0.85))
		"diamond", "emerald", "ruby":
			var c: Color = Models.ORE_COLORS[item_id]
			var gem := PackedVector2Array([Vector2(30, 34), Vector2(70, 34), Vector2(86, 50), Vector2(50, 90), Vector2(14, 50)])
			_poly(gem, c, outline)
			_poly(PackedVector2Array([Vector2(30, 34), Vector2(70, 34), Vector2(60, 50), Vector2(40, 50)]), c.lightened(0.35), c.darkened(0.3))
			draw_line(Vector2(14, 50), Vector2(86, 50), c.darkened(0.3), 2)
			draw_line(Vector2(40, 50), Vector2(50, 90), c.darkened(0.3), 2)
			draw_line(Vector2(60, 50), Vector2(50, 90), c.darkened(0.3), 2)
			draw_circle(Vector2(38, 40), 3, Color(1, 1, 1, 0.9))
		"axe":
			draw_line(Vector2(28, 88), Vector2(64, 16), outline, 12)
			draw_line(Vector2(28, 88), Vector2(64, 16), wood, 7)
			_poly(PackedVector2Array([Vector2(56, 26), Vector2(86, 22), Vector2(90, 50), Vector2(66, 46)]), stone, outline)
		"pickaxe":
			draw_line(Vector2(26, 88), Vector2(62, 24), outline, 12)
			draw_line(Vector2(26, 88), Vector2(62, 24), wood, 7)
			var arc := PackedVector2Array([Vector2(22, 34), Vector2(40, 18), Vector2(62, 14), Vector2(84, 22), Vector2(94, 40)])
			draw_polyline(arc, outline, 15)
			draw_polyline(arc, stone, 9)
		"sword":
			_poly(PackedVector2Array([Vector2(36, 60), Vector2(78, 14), Vector2(88, 12), Vector2(86, 22), Vector2(40, 64)]), stone, outline)
			draw_line(Vector2(28, 52), Vector2(48, 72), outline, 10)
			draw_line(Vector2(28, 52), Vector2(48, 72), wood, 6)
			draw_line(Vector2(38, 62), Vector2(18, 84), outline, 11)
			draw_line(Vector2(38, 62), Vector2(18, 84), wood_d, 7)
		"ring_healing", "ring_protection", "ring_strength":
			draw_arc(Vector2(50, 60), 25, 0, TAU, 32, outline, 15, true)
			draw_arc(Vector2(50, 60), 25, 0, TAU, 32, Color(1.0, 0.8, 0.2), 9, true)
			_poly(PackedVector2Array([Vector2(38, 14), Vector2(62, 14), Vector2(72, 26), Vector2(50, 46), Vector2(28, 26)]), Color(0.92, 0.1, 0.22), outline)
			draw_line(Vector2(28, 26), Vector2(72, 26), Color(0.6, 0.02, 0.1), 2)
			var sign_c := Color(1, 1, 1, 0.95)
			if item_id == "ring_healing": # plus
				draw_line(Vector2(74, 78), Vector2(96, 78), Color(0.2, 0.7, 0.25), 8)
				draw_line(Vector2(85, 67), Vector2(85, 89), Color(0.2, 0.7, 0.25), 8)
			elif item_id == "ring_protection": # shield
				_poly(PackedVector2Array([Vector2(73, 66), Vector2(97, 66), Vector2(95, 82), Vector2(85, 93), Vector2(75, 82)]), Color(0.35, 0.55, 0.85), sign_c)
			else: # blade
				draw_line(Vector2(76, 92), Vector2(96, 66), sign_c, 7)
				draw_line(Vector2(76, 78), Vector2(90, 90), Color(0.38, 0.22, 0.1), 5)
		"raw_beef", "cooked_beef":
			var c := Color(0.82, 0.28, 0.3) if item_id == "raw_beef" else Color(0.5, 0.27, 0.12)
			_poly(_blob(Vector2(46, 52), 30, 22), c, outline)
			draw_circle(Vector2(46, 52), 9, Color(0.98, 0.9, 0.85) if item_id == "raw_beef" else Color(0.7, 0.45, 0.25))
			draw_line(Vector2(70, 46), Vector2(90, 36), outline, 10)
			draw_line(Vector2(70, 46), Vector2(90, 36), Color(0.96, 0.94, 0.86), 6)
		"raw_chicken", "cooked_chicken":
			var c := Color(0.97, 0.75, 0.68) if item_id == "raw_chicken" else Color(0.78, 0.48, 0.18)
			_poly(_blob(Vector2(40, 40), 24, 26), c, outline)
			draw_line(Vector2(56, 58), Vector2(80, 84), outline, 12)
			draw_line(Vector2(56, 58), Vector2(80, 84), Color(0.96, 0.94, 0.86), 7)
			draw_circle(Vector2(82, 86), 7, Color(0.96, 0.94, 0.86))
		"house":
			_poly(PackedVector2Array([Vector2(22, 50), Vector2(78, 50), Vector2(78, 88), Vector2(22, 88)]), wood, outline)
			_poly(PackedVector2Array([Vector2(12, 52), Vector2(50, 16), Vector2(88, 52)]), Color(0.36, 0.22, 0.14), outline)
			draw_rect(Rect2(42, 64, 16, 24), wood_d)
			for y in [58, 68, 78]:
				draw_line(Vector2(24, y), Vector2(40, y), wood_d, 2)
				draw_line(Vector2(60, y), Vector2(76, y), wood_d, 2)
		"castle":
			var cs := Color(0.68, 0.66, 0.62)
			var red := Color(0.62, 0.17, 0.14)
			_poly(PackedVector2Array([Vector2(26, 50), Vector2(74, 50), Vector2(74, 90), Vector2(26, 90)]), cs, outline)
			for x in [30, 44, 58]:
				draw_rect(Rect2(x, 42, 8, 9), cs)
			for x in [12, 72]:
				_poly(PackedVector2Array([Vector2(x, 40), Vector2(x + 16, 40), Vector2(x + 16, 90), Vector2(x, 90)]), cs, outline)
				_poly(PackedVector2Array([Vector2(x - 3, 42), Vector2(x + 8, 16), Vector2(x + 19, 42)]), red, outline)
			draw_rect(Rect2(42, 66, 16, 24), Color(0.3, 0.2, 0.12))
			draw_circle(Vector2(50, 66), 8, Color(0.3, 0.2, 0.12))
		"chest":
			_poly(PackedVector2Array([Vector2(14, 48), Vector2(86, 48), Vector2(86, 84), Vector2(14, 84)]), wood, outline)
			_poly(PackedVector2Array([Vector2(14, 48), Vector2(18, 30), Vector2(30, 22), Vector2(70, 22), Vector2(82, 30), Vector2(86, 48)]), wood.darkened(0.15), outline)
			for x in [24, 70]:
				draw_rect(Rect2(x, 24, 7, 59), stone_d)
			draw_line(Vector2(14, 48), Vector2(86, 48), outline, 4)
			draw_rect(Rect2(43, 42, 14, 17), Color(0.9, 0.7, 0.2))
			draw_circle(Vector2(50, 51), 2.5, outline)
		"cannons":
			draw_line(Vector2(24, 62), Vector2(84, 34), outline, 30)
			draw_line(Vector2(26, 61), Vector2(82, 35), stone_d, 23)
			draw_circle(Vector2(83, 34), 9, outline)
			draw_circle(Vector2(38, 74), 17, outline)
			draw_circle(Vector2(38, 74), 13, wood)
			draw_circle(Vector2(38, 74), 4, wood_d)
		"catapult":
			draw_line(Vector2(34, 40), Vector2(20, 80), outline, 12)
			draw_line(Vector2(34, 40), Vector2(56, 80), outline, 12)
			draw_line(Vector2(34, 40), Vector2(20, 80), wood_d, 7)
			draw_line(Vector2(34, 40), Vector2(56, 80), wood_d, 7)
			draw_line(Vector2(18, 52), Vector2(76, 24), outline, 13)
			draw_line(Vector2(19, 51), Vector2(76, 24), wood, 8)
			_poly(PackedVector2Array([Vector2(6, 76), Vector2(80, 76), Vector2(80, 88), Vector2(6, 88)]), wood, outline)
			draw_circle(Vector2(80, 19), 14, outline)
			draw_circle(Vector2(80, 19), 10, stone_d)
		"moat":
			_poly(PackedVector2Array([Vector2(8, 58), Vector2(92, 58), Vector2(92, 88), Vector2(8, 88)]), Color(0.2, 0.5, 0.75), outline)
			for y in [68, 78]:
				draw_polyline(PackedVector2Array([Vector2(14, y), Vector2(28, y - 4), Vector2(42, y), Vector2(56, y - 4), Vector2(70, y), Vector2(86, y - 4)]), Color(0.7, 0.88, 1.0), 3)
			_poly(PackedVector2Array([Vector2(14, 48), Vector2(86, 48), Vector2(86, 60), Vector2(14, 60)]), wood, outline)
			draw_line(Vector2(18, 14), Vector2(82, 48), outline, 4)
			draw_line(Vector2(18, 10), Vector2(18, 48), wood_d, 9)
		"strong_door", "extra_door":
			for x in ([30] if item_id == "strong_door" else [12, 52]):
				_poly(PackedVector2Array([Vector2(x, 26), Vector2(x + 18, 12), Vector2(x + 36, 26), Vector2(x + 36, 90), Vector2(x, 90)]), wood_d, outline)
				for y in [36, 70]:
					draw_rect(Rect2(x + 3, y, 30, 10), stone)
					draw_circle(Vector2(x + 9, y + 5), 2.5, outline)
					draw_circle(Vector2(x + 27, y + 5), 2.5, outline)
				draw_circle(Vector2(x + 28, 58), 3.5, Color(0.9, 0.7, 0.2))
		"workbench":
			_poly(PackedVector2Array([Vector2(10, 44), Vector2(90, 44), Vector2(90, 54), Vector2(10, 54)]), wood, outline)
			draw_line(Vector2(18, 54), Vector2(18, 90), outline, 9)
			draw_line(Vector2(82, 54), Vector2(82, 90), outline, 9)
			draw_line(Vector2(18, 54), Vector2(18, 88), wood_d, 5)
			draw_line(Vector2(82, 54), Vector2(82, 88), wood_d, 5)
			_poly(PackedVector2Array([Vector2(48, 44), Vector2(50, 32), Vector2(40, 26), Vector2(84, 26), Vector2(74, 32), Vector2(76, 44)]), stone, outline)
		"campfire":
			draw_line(Vector2(16, 86), Vector2(84, 66), outline, 13)
			draw_line(Vector2(16, 66), Vector2(84, 86), outline, 13)
			draw_line(Vector2(16, 86), Vector2(84, 66), Color(0.3, 0.2, 0.15), 8)
			draw_line(Vector2(16, 66), Vector2(84, 86), Color(0.3, 0.2, 0.15), 8)
			_poly(PackedVector2Array([Vector2(30, 74), Vector2(34, 44), Vector2(44, 54), Vector2(50, 14), Vector2(60, 50), Vector2(66, 40), Vector2(70, 74)]), Color(1, 0.55, 0.1), outline)
			_poly(PackedVector2Array([Vector2(40, 74), Vector2(50, 40), Vector2(60, 74)]), Color(1, 0.88, 0.2), Color(1, 0.6, 0.1))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _poly(pts: PackedVector2Array, fill: Color, line: Color) -> void:
	draw_colored_polygon(pts, fill)
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, line, 3.5, true)


func _blob(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 12:
		var a := k * TAU / 12.0
		var r := 1.0 + sin(a * 3.0) * 0.08
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry) * r)
	return pts
