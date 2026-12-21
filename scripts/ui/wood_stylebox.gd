class_name WoodStyleBox
extends StyleBox
## A wooden plank button/panel drawn entirely in code: planks, grain, dark rim and iron nails.

var base_color := Color(0.62, 0.4, 0.2)
var planks := 2
var nails := true
var grain_seed := 3
var corner := 10
var rim := 4

var _flat := StyleBoxFlat.new()


func _init(p_color: Color = Color(0.62, 0.4, 0.2), p_planks: int = 2) -> void:
	base_color = p_color
	planks = p_planks
	content_margin_left = 18
	content_margin_right = 18
	content_margin_top = 10
	content_margin_bottom = 10


func _draw(ci: RID, rect: Rect2) -> void:
	# drop shadow + body
	_flat.bg_color = base_color
	_flat.border_color = base_color.darkened(0.55)
	_flat.set_border_width_all(rim)
	_flat.set_corner_radius_all(corner)
	_flat.shadow_color = Color(0, 0, 0, 0.35)
	_flat.shadow_size = 6
	_flat.shadow_offset = Vector2(0, 4)
	_flat.anti_aliasing = true
	_flat.draw(ci, rect)
	var inner := rect.grow(-rim - 1)
	var dark := base_color.darkened(0.3)
	dark.a = 0.55
	# plank seams
	var ph := inner.size.y / planks
	for k in range(1, planks):
		var y := inner.position.y + ph * k
		RenderingServer.canvas_item_add_line(ci, Vector2(inner.position.x, y), Vector2(inner.end.x, y), base_color.darkened(0.5), 2.0)
		RenderingServer.canvas_item_add_line(ci, Vector2(inner.position.x, y + 2), Vector2(inner.end.x, y + 2), base_color.lightened(0.15), 1.0)
	# wood grain: gently wavy lines per plank
	for k in planks:
		var top := inner.position.y + ph * k
		for g in 3:
			var gy := top + ph * (0.25 + g * 0.25)
			var pts := PackedVector2Array()
			var steps := 12
			for s in steps + 1:
				var x := inner.position.x + 6 + (inner.size.x - 12) * s / steps
				var wob := sin(float(s) * 0.9 + g * 2.1 + k * 1.3 + grain_seed) * ph * 0.06
				pts.append(Vector2(x, gy + wob))
			RenderingServer.canvas_item_add_polyline(ci, pts, PackedColorArray([dark]), 1.2)
		# a knot
		var kx := inner.position.x + inner.size.x * fmod(0.23 + k * 0.41 + grain_seed * 0.17, 0.8) + 10
		RenderingServer.canvas_item_add_circle(ci, Vector2(kx, top + ph * 0.5), ph * 0.09, dark)
	if nails and rect.size.x > 60 and rect.size.y > 30:
		for p in [Vector2(inner.position.x + 9, inner.position.y + 9), Vector2(inner.end.x - 9, inner.position.y + 9), Vector2(inner.position.x + 9, inner.end.y - 9), Vector2(inner.end.x - 9, inner.end.y - 9)]:
			RenderingServer.canvas_item_add_circle(ci, p, 3.6, Color(0.18, 0.16, 0.15))
			RenderingServer.canvas_item_add_circle(ci, p - Vector2(1, 1), 1.4, Color(0.6, 0.6, 0.62))
