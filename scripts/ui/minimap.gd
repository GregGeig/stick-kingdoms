extends Control
## Map of the surroundings, north is up. Shows the land, buildings, friends, the castle and the
## places where you were defeated. Castles and the last defeat stick to the edge while they are
## too far away, with their distance.

const WorldBuilder := preload("res://scripts/world/world_builder.gd")
const SIZE := 220.0
const RANGE := 70.0 # metres from the middle to the edge
const PIXELS := 16 # per chunk side
const STEP := WorldGen.CHUNK_SIZE / PIXELS
const MAX_TILES := 200
const FRAME := Color(0.38, 0.22, 0.1)
const DARK := Color(0.15, 0.08, 0.03)
const WATER := Color(0.22, 0.45, 0.72)

var game
var deaths: Array = [] # [[x, z], ...], the newest last
var _tiles := {} # Vector2i -> ImageTexture
var _row := {} # the tile being painted: {c, y, img}


func _ready() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func add_death(pos: Vector3) -> void:
	deaths.append([pos.x, pos.z])
	while deaths.size() > Items.DEATHS_SHOWN:
		deaths.pop_front()


## Forgets the painted land around a building, for example when a moat was dug.
func repaint(pos: Vector3, r: float) -> void:
	var lo := WorldGen.chunk_of(pos.x - r, pos.z - r)
	var hi := WorldGen.chunk_of(pos.x + r, pos.z + r)
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			_tiles.erase(Vector2i(x, y))
	_row = {}


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or game == null or game.player == null:
		return
	_paint()
	queue_redraw()


## Paints rows of the closest missing tile for about a millisecond per frame, so walking stays
## smooth.
func _paint() -> void:
	var gen: WorldGen = game.gen
	var start := Time.get_ticks_usec()
	if _row.is_empty():
		var at: Vector3 = game.player.global_position
		var lo := WorldGen.chunk_of(at.x - RANGE, at.z - RANGE)
		var hi := WorldGen.chunk_of(at.x + RANGE, at.z + RANGE)
		var best := INF
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				var c := Vector2i(x, y)
				var d := (Vector2(c) + Vector2(0.5, 0.5)).distance_to(Vector2(at.x, at.z) / WorldGen.CHUNK_SIZE)
				if d < best and not _tiles.has(c):
					best = d
					_row = {"c": c, "y": 0}
		if _row.is_empty():
			return
		_row.img = Image.create(PIXELS, PIXELS, false, Image.FORMAT_RGB8)
	while _row.y < PIXELS and Time.get_ticks_usec() - start < 1000:
		var z: float = _row.c.y * WorldGen.CHUNK_SIZE + (_row.y + 0.5) * STEP
		for px in PIXELS:
			_row.img.set_pixel(px, _row.y, _land_color(gen, _row.c.x * WorldGen.CHUNK_SIZE + (px + 0.5) * STEP, z))
		_row.y += 1
	if _row.y >= PIXELS:
		if _tiles.size() >= MAX_TILES:
			_tiles.clear()
		_tiles[_row.c] = ImageTexture.create_from_image(_row.img)
		_row = {}


static func _land_color(gen: WorldGen, x: float, z: float) -> Color:
	if not is_nan(gen.water_y(x, z)):
		return WATER
	var h := gen.height_at(x, z)
	# light from the north west shows the hills
	var slope := h - gen.height_at(x - STEP, z - STEP)
	var col := WorldBuilder.GRASS_A.lerp(WorldBuilder.GRASS_B, 0.5)
	var meadow := gen.meadow_region(x, z)
	col = col.lerp(WorldBuilder.MEADOW_GRASS, meadow)
	if meadow > 0.5 and posmod(hash(Vector2i(floori(x / STEP), floori(z / STEP))), 9) == 0:
		col = WorldBuilder.FLOWERS[4]
	col = col.lerp(WorldBuilder.ROCK, clampf((h - 7.0) / 4.0, 0.0, 1.0))
	col = col.lerp(WorldBuilder.SNOW, gen.snow_at(x, z, h))
	if slope > 0.0:
		return col.lightened(minf(slope * 0.12, 0.25))
	return col.darkened(minf(-slope * 0.16, 0.4))


## Where a place is on the map.
func _on_map(x: float, z: float) -> Vector2:
	var at: Vector3 = game.player.global_position
	return Vector2(SIZE, SIZE) / 2.0 + Vector2(x - at.x, z - at.z) * (SIZE / 2.0 / RANGE)


func _draw() -> void:
	draw_rect(Rect2(0, 0, SIZE, SIZE), Color(0.3, 0.34, 0.24))
	if game == null or game.player == null:
		return
	var side := WorldGen.CHUNK_SIZE * SIZE / 2.0 / RANGE
	var area := Rect2(0, 0, SIZE, SIZE)
	for c in _tiles:
		var r := Rect2(_on_map(c.x * WorldGen.CHUNK_SIZE, c.y * WorldGen.CHUNK_SIZE), Vector2(side, side))
		if r.intersects(area):
			draw_texture_rect(_tiles[c], r, false)
	var castles: Array = []
	for b in game._buildings:
		var p := _on_map(b.x, b.z)
		if b.type == "castle":
			castles.append(b)
		elif b.type == "house":
			_house(p)
		elif area.has_point(p):
			draw_rect(Rect2(p - Vector2(2.5, 2.5), Vector2(5, 5)), DARK)
			draw_rect(Rect2(p - Vector2(1.5, 1.5), Vector2(3, 3)), Color(0.8, 0.55, 0.28))
	for k in deaths.size():
		var newest := k == deaths.size() - 1
		if newest or area.grow(12.0).has_point(_on_map(deaths[k][0], deaths[k][1])):
			_marker(deaths[k][0], deaths[k][1], _skull.bind(1.0 if newest else 0.6))
	for b in castles:
		_marker(b.x, b.z, _castle.bind(1.0 if Items.building_done(b) else 0.55))
	for peer in game._players:
		var p := _on_map(game._players[peer].pos.x, game._players[peer].pos.z)
		draw_circle(p, 5.0, DARK)
		draw_circle(p, 3.5, Color(0.4, 0.75, 1.0))
	_arrow(Vector2(SIZE, SIZE) / 2.0, Vector2(-sin(game.player.yaw), -cos(game.player.yaw)))
	draw_rect(Rect2(2, 2, SIZE - 4, SIZE - 4), FRAME, false, 5.0)
	draw_string_outline(UIStyle.font, Vector2(SIZE / 2.0 - 6, 22), tr("MAP_NORTH"), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, DARK)
	draw_string(UIStyle.font, Vector2(SIZE / 2.0 - 6, 22), tr("MAP_NORTH"), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UIStyle.CREAM)


## Draws a sign at a place, or at the edge of the map with the distance if it is further away.
func _marker(x: float, z: float, sign_at: Callable) -> void:
	var mid := Vector2(SIZE, SIZE) / 2.0
	var off := _on_map(x, z) - mid
	var most := maxf(absf(off.x), absf(off.y))
	var edge := SIZE / 2.0 - 20.0
	if most <= edge:
		sign_at.call(mid + off)
		return
	var p := mid + off * (edge / most)
	sign_at.call(p)
	var at: Vector3 = game.player.global_position
	var text := "%d m" % roundi(Vector2(x - at.x, z - at.z).length())
	var w := UIStyle.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var tp := Vector2(clampf(p.x - w / 2.0, 8.0, SIZE - w - 8.0), p.y + 25.0 if p.y < SIZE - 40.0 else p.y - 15.0)
	draw_string_outline(UIStyle.font, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, DARK)
	draw_string(UIStyle.font, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UIStyle.CREAM)


func _house(p: Vector2) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(-8, 0), p + Vector2(0, -9), p + Vector2(8, 0), p + Vector2(6, 7), p + Vector2(-6, 7)]), DARK)
	draw_rect(Rect2(p + Vector2(-4, -1), Vector2(8, 6)), Color(0.8, 0.55, 0.28))
	draw_colored_polygon(PackedVector2Array([p + Vector2(-5.5, -1), p + Vector2(0, -6.5), p + Vector2(5.5, -1)]), Color(0.75, 0.25, 0.15))


func _castle(p: Vector2, alpha: float) -> void:
	for grow in [2.0, 0.0]:
		var c := Color(DARK, alpha) if grow > 0.0 else Color(0.88, 0.88, 0.94, alpha)
		draw_rect(Rect2(p + Vector2(-9, -3), Vector2(18, 11)).grow(grow), c)
		for x in [-10.0, -2.5, 5.0]:
			draw_rect(Rect2(p + Vector2(x, -9), Vector2(5, 7)).grow(grow), c)
	draw_rect(Rect2(p + Vector2(-2.5, 2), Vector2(5, 6)), Color(DARK, alpha))


func _skull(p: Vector2, alpha: float) -> void:
	for grow in [2.0, 0.0]:
		var c := Color(DARK, alpha) if grow > 0.0 else Color(1.0, 0.93, 0.88, alpha)
		draw_circle(p + Vector2(0, -2), 7.0 + grow, c)
		draw_rect(Rect2(p + Vector2(-4, 3), Vector2(8, 5)).grow(grow), c)
	for x in [-3.0, 3.0]:
		draw_circle(p + Vector2(x, -1.5), 2.0, Color(0.7, 0.08, 0.05, alpha))
	draw_line(p + Vector2(0, 4), p + Vector2(0, 8), Color(DARK, alpha), 1.5)


func _arrow(p: Vector2, dir: Vector2) -> void:
	var side := dir.orthogonal()
	for s in [1.45, 1.0]:
		var tip: Vector2 = p + dir * 10.0 * s
		var col := DARK if s > 1.0 else UIStyle.GOLD
		draw_colored_polygon(PackedVector2Array([tip, p - dir * 7.0 * s + side * 7.0 * s, p - dir * 3.0 * s]), col)
		draw_colored_polygon(PackedVector2Array([tip, p - dir * 3.0 * s, p - dir * 7.0 * s - side * 7.0 * s]), col)
