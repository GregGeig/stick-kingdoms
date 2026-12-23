class_name WorldGen
extends RefCounted
## Deterministic, infinite world from a seed. Pure data: used by server and client.
## Everything is a function of position, so any part of the world can be generated on
## demand. Trees and stones are generated per CHUNK-sized square; their ids encode the
## chunk, so the server can find a node from its id without generating the whole world.

const CELL := 1.0 # terrain grid spacing in metres
const CHUNK := 32 # cells per chunk side
const CHUNK_SIZE := CELL * CHUNK
const SPAWN_FLAT := 14.0
const NODE_ATTEMPTS := 11 # tree/stone placement attempts per chunk
const ID_SPAN := 2000000 # chunk coordinate range used to encode node ids
const ID_SLOTS := 128 # max nodes per chunk
const _CACHE_MAX := 4096
const _HEIGHTS_MAX := 512 # chunks, 8 KB each
# Caves go into mountainsides: a cut in the slope leads to the entrance, behind it a system
# of tunnels and rooms goes down below the untouched mountain (cave_gen.gd).
const Caves := preload("res://scripts/world/cave_gen.gd")
const CAVE_TRIES := 30 # places per chunk that are tried for an entrance
const CAVE_CUT := 8 # the entrance is at most this far into the slope
const CAVE_HOLLOW := 7.5 # half width of the hollow in front of the entrance
const CAVE_SPACING := Caves.REACH * 2.0 + 4.0 # between the middles of two systems
const CAVE_CHUNKS := 4 # a system reaches at most this many chunks from its entrance
const SMALL_SLOT := 24 # node index of the first stick/small rock of a chunk
const SMALL_COUNT := 7 # sticks and small rocks per chunk (a few more at spawn)
const ORE_SLOT := 40 # node index of the first ore of a chunk's cave

var seed_value: int
var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _snow_noise := FastNoiseLite.new()
var _mountain_noise := FastNoiseLite.new()
var _meadow_noise := FastNoiseLite.new()
var _grove_noise := FastNoiseLite.new()
var _chunk_cache := {} # Vector2i -> Array of node dicts
var _cave_cache := {} # Vector2i -> cave dict ({} = no cave)
var _grown_cache := {} # Vector2i -> cave dict, also of caves that are left out
var _site_cache := {} # Vector2i -> place for an entrance ({} = none)
var _cover_cache := {} # Vector2i -> caves that reach into the chunk
var _no_caves := {} # chunks whose cave would be below an older building
var _moats: Array = [] # castles with a moat, see add_moat
var _heights := {} # Vector2i -> PackedFloat64Array, see vertex_height
var _open := PackedFloat64Array() # the chunk used last, taken out of _heights so writing doesn't copy it
var _open_c := Vector2i(1 << 30, 0)
var _natural := false # true while trees and caves are generated: they ignore moats


func _init(p_seed: int) -> void:
	seed_value = p_seed
	_noise.seed = p_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.018
	_noise.fractal_octaves = 3
	_detail.seed = p_seed + 99
	_detail.frequency = 0.12
	_snow_noise.seed = p_seed + 11
	_snow_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_snow_noise.frequency = 0.006
	_snow_noise.fractal_octaves = 2
	_meadow_noise.seed = p_seed + 41
	_meadow_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_meadow_noise.frequency = 0.005
	# without this every world has a meadow right next to spawn
	_meadow_noise.offset = Vector3(1370.0, 910.0, 0.0)
	_meadow_noise.fractal_octaves = 2
	_grove_noise.seed = p_seed + 43
	_grove_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_grove_noise.frequency = 0.016
	_grove_noise.fractal_octaves = 1
	# mountain ranges: ridged noise, sparse and large
	_mountain_noise.seed = p_seed + 23
	_mountain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_mountain_noise.frequency = 0.0045
	_mountain_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_mountain_noise.fractal_octaves = 3


# ---------------------------------------------------------------- terrain

## Raw terrain height at a world position (the mesh samples this on the CELL grid).
func height_at(x: float, z: float) -> float:
	var h := _noise.get_noise_2d(x, z) * 4.5 + _detail.get_noise_2d(x, z) * 0.35
	# flatten the spawn area
	var d := Vector2(x, z).length()
	h *= lerpf(0.3, 1.0, smoothstep(SPAWN_FLAT * 0.6, SPAWN_FLAT * 1.6, d))
	# snowy hill regions (never right at spawn)
	h += snow_region(x, z) * (3.0 + (_noise.get_noise_2d(x * 1.7, z * 1.7) * 0.5 + 0.5) * 7.0)
	# mountain ranges, kept away from spawn
	var m := smoothstep(0.25, 0.85, _mountain_noise.get_noise_2d(x, z))
	h += pow(m, 1.6) * 15.0 * smoothstep(70.0, 130.0, d)
	return h


## 0..1: how much a spot belongs to a snowy biome (snowy hills, snow-covered pines).
func snow_region(x: float, z: float) -> float:
	var away := smoothstep(35.0, 65.0, Vector2(x, z).length())
	return smoothstep(0.1, 0.28, _snow_noise.get_noise_2d(x, z)) * away


## 0..1: how much a spot belongs to the flower meadows (big trees and fields of flowers), the
## rarest biome.
func meadow_region(x: float, z: float) -> float:
	var away := smoothstep(30.0, 55.0, Vector2(x, z).length())
	return smoothstep(0.3, 0.4, _meadow_noise.get_noise_2d(x, z)) * away * (1.0 - snow_region(x, z))


## In the meadows: 0 in an open field of flowers, 1 in a grove of big trees.
func grove_at(x: float, z: float) -> float:
	return smoothstep(-0.05, 0.15, _grove_noise.get_noise_2d(x, z))


## 0..1 snow cover at a point with ground height h (snowy biome or high up).
func snow_at(x: float, z: float, h: float) -> float:
	return maxf(snow_region(x, z), smoothstep(12.5, 15.5, h))


## Without moats.
func _natural_height(i: int, j: int) -> float:
	var h := height_at(i * CELL, j * CELL)
	# the cut that leads to a cave's entrance; above the cave itself the mountain stays
	var cave := chunk_cave(chunk_of(i * CELL, j * CELL))
	if not cave.is_empty():
		var p := cave_local(cave, i * CELL, j * CELL)
		if p.y < 0.5 and p.y > -cave.cut - 0.5 and absf(p.x) < CAVE_HOLLOW:
			# a hollow: level in the middle, its sides rise more and more, and it gets narrower
			# towards the entrance
			var side := maxf(absf(p.x) - 2.2, 0.0)
			h = minf(h, cave.entrance.y + (side * 0.25 + side * side * 0.3) * (1.0 + 3.0 * smoothstep(-5.0, 0.0, p.y)))
	return h


## Height of a grid point. Every point is only worked out once: placing things, the terrain mesh
## and walking all ask for the same ones. Moats are not remembered, they can come later.
func vertex_height(i: int, j: int) -> float:
	var c := Vector2i(i >> 5, j >> 5) # CHUNK is 32
	if c != _open_c:
		_open_heights(c)
	var k := (j & 31) * CHUNK + (i & 31)
	var h := _open[k]
	if is_nan(h):
		h = _natural_height(i, j)
		if c != _open_c: # looking for caves can ask for heights elsewhere
			_open_heights(c)
		_open[k] = h
	if not _natural:
		for m in _moats:
			h = _moat_height(m, i * CELL, j * CELL, h)
	return h


func _open_heights(c: Vector2i) -> void:
	if not _open.is_empty():
		if _heights.size() >= _HEIGHTS_MAX:
			_heights.clear()
		_heights[_open_c] = _open
	_open_c = c
	if _heights.has(c):
		_open = _heights[c]
		_heights.erase(c)
	else:
		_open = PackedFloat64Array()
		_open.resize(CHUNK * CHUNK)
		_open.fill(NAN)


const MOAT_REACH := 24.0 # the ground around a moat is evened out up to here


## Digs the moat of a castle (a building with the "moat" upgrade) into the terrain. Server
## and clients do this with the same data, so they agree on the ground.
func add_moat(b: Dictionary) -> void:
	_moats.append(b)
	_chunk_cache.clear()


func _moat_height(b: Dictionary, x: float, z: float, h: float) -> float:
	if absf(x - b.x) > MOAT_REACH * 1.42 or absf(z - b.z) > MOAT_REACH * 1.42:
		return h
	var local := Basis(Vector3.UP, -float(b.rot)) * Vector3(x - b.x, 0, z - b.z)
	var d := maxf(absf(local.x), absf(local.z))
	if d < Items.MOAT_IN or d > MOAT_REACH or not cave_at(x, z, 2.0).is_empty():
		return h
	var bank: float = b.y + Items.MOAT_BANK
	if d <= Items.MOAT_OUT:
		# buildings that were there first keep standing on small islands
		for i in b.get("islands", []):
			if Vector2(x - i[0], z - i[1]).length() < i[2]:
				return bank
		return b.y + Items.MOAT_BED
	# level bank, then slopes you can walk up and down to the natural ground
	var lo := bank - maxf(d - 14.6, 0.0) * 0.8
	var hi := bank + (d - Items.MOAT_OUT) * 0.8
	if absf(local.x) < 3.5 and local.z < 0.0:
		# level ground in front of the drawbridge
		lo = bank - maxf(-local.z - 17.5, 0.0) * 0.7
		hi = bank + maxf(-local.z - 17.5, 0.0) * 0.7
	return clampf(h, lo, hi)


## Height of the water here, NAN if there is none.
func water_y(x: float, z: float) -> float:
	for b in _moats:
		var d := Items.square_distance(b, x, z)
		if d > 8.6 and d < Items.MOAT_OUT + 1.0:
			return b.y + Items.MOAT_WATER
	return NAN


## Height of the ground on the surface. Matches the triangulation of the terrain mesh.
func ground_y(x: float, z: float) -> float:
	var gx := x / CELL
	var gz := z / CELL
	var i := int(floor(gx))
	var j := int(floor(gz))
	var fx := gx - i
	var fz := gz - j
	var a := vertex_height(i, j)
	var b := vertex_height(i + 1, j)
	var c := vertex_height(i, j + 1)
	var d := vertex_height(i + 1, j + 1)
	if fx >= fz:
		return a + (b - a) * fx + (d - b) * fz
	return a + (c - a) * fz + (d - c) * fx


## Lowest (x) and highest (y) terrain height under a building's rotated rectangular footprint.
func footprint_range(x: float, z: float, rot: float, half: Vector2) -> Vector2:
	var b := Basis(Vector3.UP, rot)
	var lo := ground_y(x, z)
	var hi := lo
	# the ground is flat between 1 m grid points, so ~0.5 m steps find its highest point
	var nx := maxi(2, int(ceil(half.x / 0.5)))
	var nz := maxi(2, int(ceil(half.y / 0.5)))
	for a in nx + 1:
		for c in nz + 1:
			var off := b * Vector3(lerpf(-half.x, half.x, float(a) / nx), 0, lerpf(-half.y, half.y, float(c) / nz))
			var h := ground_y(x + off.x, z + off.z)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return Vector2(lo, hi)


func footprint_y(x: float, z: float, rot: float, half: Vector2) -> float:
	return footprint_range(x, z, rot, half).x


## Height a placed building of this type stands at. Small things touch the lowest ground
## under them; raised buildings (houses, castles) stand on the highest ground so nothing of
## them is buried, and get supports down to the ground (Models.add_supports).
func building_y(type: String, x: float, z: float, rot: float) -> float:
	var d := Items.def(type)
	var r := footprint_range(x, z, rot, d.get("foot", Vector2(1, 1)))
	return r.y + 0.06 if d.get("raised", false) else r.x - 0.04


## True where it is too high or steep for trees, stones and animals (or at the entrance of a cave).
func is_rough(x: float, z: float) -> bool:
	if not cave_at(x, z, 1.5).is_empty() or not _natural and Items.in_moat(_moats, x, z):
		return true
	var h := ground_y(x, z)
	if h > 21.0:
		return true
	var e := 1.0
	return absf(ground_y(x + e, z) - ground_y(x - e, z)) > 2.2 or absf(ground_y(x, z + e) - ground_y(x, z - e)) > 2.2


# ---------------------------------------------------------------- chunks

static func chunk_of(x: float, z: float) -> Vector2i:
	return Vector2i(int(floor(x / CHUNK_SIZE)), int(floor(z / CHUNK_SIZE)))


static func node_id(c: Vector2i, k: int) -> int:
	return ((c.x + ID_SPAN / 2) * ID_SPAN + (c.y + ID_SPAN / 2)) * ID_SLOTS + k


static func chunk_of_id(id: int) -> Vector2i:
	var cc := id / ID_SLOTS
	return Vector2i(cc / ID_SPAN - ID_SPAN / 2, cc % ID_SPAN - ID_SPAN / 2)


func _chunk_rng(c: Vector2i, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	# plain integer mixing (identical on every platform, unlike hash())
	rng.seed = (seed_value * 73856093) ^ (c.x * 19349663) ^ (c.y * 83492791) ^ (salt * 2654435761)
	return rng


## The cave whose entrance is in a chunk, or {}:
## {entrance: Vector3, dir: Vector2i (into the mountain, along the terrain grid), cut: int
## (length of the cut in front of the entrance), tops: heights of the mountain above the
## entrance, rot: float, seed: int, and from cave_gen.gd: pos (floor of the biggest room),
## rooms, links, parts, buckets, chunks, ores, lights}. The entrance faces local -Z.
func chunk_cave(c: Vector2i) -> Dictionary:
	if _cave_cache.has(c):
		return _cave_cache[c]
	if _cave_cache.size() > _CACHE_MAX:
		_cave_cache.clear()
	var cave := {} if _no_caves.has(c) else _grown_cave(c)
	_cave_cache[c] = cave
	return cave


func _grown_cave(c: Vector2i) -> Dictionary:
	if _grown_cache.has(c):
		return _grown_cache[c]
	if _grown_cache.size() > _CACHE_MAX:
		_grown_cache.clear()
	var cave := {}
	var site := _cave_site(c)
	if not site.is_empty() and _is_best_site(c, site):
		cave = site.duplicate()
		if not Caves.grow(self, cave, _chunk_rng(c, 4), node_id(c, ORE_SLOT)):
			cave = {}
	_grown_cache[c] = cave
	return cave


## Looks for the caves of all chunks within r chunks of c. Slow, see cave_scout.gd: a thread
## does this with a WorldGen of its own and the result goes to adopt().
func scout(c: Vector2i, r: int) -> Dictionary:
	var out := {}
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			out[c + Vector2i(dx, dz)] = _grown_cave(c + Vector2i(dx, dz))
	return out


func adopt(found: Dictionary) -> void:
	_grown_cache.merge(found)


## Systems must not run into each other: a site gets no cave if there is one with a higher
## rank too close to it. Sites that got none themselves don't count, so the world is filled as
## densely as possible. (The rank rises with every step, so this always comes to an end.)
func _is_best_site(c: Vector2i, site: Dictionary) -> bool:
	const FAR := 7 # chunks, enough for CAVE_SPACING with both entrances on the outside
	for dx in range(-FAR, FAR + 1):
		for dz in range(-FAR, FAR + 1):
			var other := _cave_site(c + Vector2i(dx, dz))
			if not other.is_empty() and other.rank > site.rank and other.middle.distance_to(site.middle) < CAVE_SPACING and not _grown_cave(c + Vector2i(dx, dz)).is_empty():
				return false
	return true


## A place for an entrance in this chunk, or {}.
func _cave_site(c: Vector2i) -> Dictionary:
	if _site_cache.has(c):
		return _site_cache[c]
	if _site_cache.size() > _CACHE_MAX * 4:
		_site_cache.clear()
	var site := {}
	var rng := _chunk_rng(c, 3)
	for k in CAVE_TRIES:
		# cut and entrance stay inside the chunk
		var dir: Vector2i = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)][rng.randi_range(0, 3)]
		var along := rng.randi_range(2, 18)
		var side := rng.randi_range(8, CHUNK - 8)
		var start := Vector2i(side, along if dir.y > 0 else CHUNK - along)
		if dir.y == 0:
			start = Vector2i(along if dir.x > 0 else CHUNK - along, side)
		site = _try_site(c * CHUNK + start, dir, CHUNK - 2 - along)
		if not site.is_empty():
			break
	if not site.is_empty():
		site["rot"] = atan2(site.dir.x, site.dir.y)
		site["seed"] = rng.randi()
		site["rank"] = rng.randi()
		site["middle"] = Vector2(site.entrance.x, site.entrance.z) + Vector2(site.dir) * Caves.REACH_CENTER
	_site_cache[c] = site
	return site


## Can a cut start at grid point g and go into the mountain along dir? The slope has to rise
## fast enough and be thick enough above the first metres of the tunnel.
func _try_site(g: Vector2i, dir: Vector2i, room: int) -> Dictionary:
	if Vector2(g).length() * CELL < 45.0:
		return {}
	var side := Vector2i(dir.y, -dir.x)
	var at := func(t: int, u: int) -> float:
		var v := g + dir * t + side * u
		return height_at(v.x * CELL, v.y * CELL)
	var floor_h: float = at.call(0, 0)
	if at.call(CAVE_CUT + 8, 0) < floor_h + 6.0:
		return {}
	# easy to walk up to
	if absf(at.call(-3, 0) - floor_h) > 2.2 or absf(at.call(0, -2) - at.call(0, 2)) > 2.0:
		return {}
	# the entrance is where the slope has become high enough for the tunnel
	var cut := -1
	var tops: Array = []
	for t in range(2, CAVE_CUT + 2):
		tops = []
		for u in range(-3, 4):
			tops.append(at.call(t, u))
		if tops.min() >= floor_h + Caves.ENTRANCE_HEIGHT + 0.3:
			cut = t - 1
			break
	if cut < 0 or tops.max() > floor_h + 8.0 or cut + 2 > room:
		return {}
	for s in range(2, 10):
		for u in range(-4, 5):
			if at.call(cut + s, u) < floor_h + Caves.ENTRANCE_HEIGHT + (0.3 if s < 4 else 1.6):
				return {}
	var e := g + dir * cut
	return {"entrance": Vector3(e.x * CELL, floor_h, e.y * CELL), "dir": dir, "cut": cut, "tops": tops}


## A point in a cave's coordinates: x sideways, y how far behind the entrance.
static func cave_local(cave: Dictionary, x: float, z: float) -> Vector2:
	var dx: float = x - cave.entrance.x
	var dz: float = z - cave.entrance.z
	return Vector2(dx * cave.dir.y - dz * cave.dir.x, dx * cave.dir.x + dz * cave.dir.y)


## All caves with a part below this chunk.
func caves_below(c: Vector2i) -> Array:
	if _cover_cache.has(c):
		return _cover_cache[c]
	if _cover_cache.size() > _CACHE_MAX:
		_cover_cache.clear()
	var out: Array = []
	for dx in range(-CAVE_CHUNKS, CAVE_CHUNKS + 1):
		for dz in range(-CAVE_CHUNKS, CAVE_CHUNKS + 1):
			var cave := chunk_cave(c + Vector2i(dx, dz))
			if not cave.is_empty() and cave.chunks.has(c):
				out.append(cave)
	_cover_cache[c] = out
	return out


## Floor of the cave that pos is in, NAN if it is not in a cave (but on the surface).
func cave_floor(pos: Vector3) -> float:
	for cave in caves_below(chunk_of(pos.x, pos.z)):
		var f := Caves.field(cave, pos.x, pos.z)
		# a little beyond the wall still counts, and so does having fallen through the floor
		if f.z < 1.4 and pos.y < f.x + maxf(f.y, 1.5) + 0.8 and pos.y < ground_y(pos.x, pos.z) - 1.5:
			return f.x
	return NAN


## Height of whatever is below pos: the floor of a cave or the surface.
func floor_at(pos: Vector3) -> float:
	var y := cave_floor(pos)
	return ground_y(pos.x, pos.z) if is_nan(y) else y


## True if a step from a point in a cave to another point would go through its wall.
func crosses_cave_wall(from: Vector3, to: Vector3) -> bool:
	for cave in caves_below(chunk_of(from.x, from.z)):
		var f := Caves.field(cave, from.x, from.z)
		if f.z < 1.4 and from.y < f.x + f.y + 0.8 and cave_local(cave, to.x, to.z).y > 0.3:
			return Caves.field(cave, to.x, to.z).z > 0.88
	return false


## The cave whose cut and entrance cover (x, z), widened by margin, or {}.
func cave_at(x: float, z: float, margin: float = 0.0) -> Dictionary:
	var near := caves_near(Vector3(x, 0, z), margin)
	return {} if near.is_empty() else near[0]


## True on the way to the entrance of a cave, which stays free of trees and stones.
func _before_cave(p: Vector2) -> bool:
	for cave in caves_near(Vector3(p.x, 0, p.y), 14.0):
		var q := cave_local(cave, p.x, p.y)
		if absf(q.x) < 4.5 and q.y < 0.0 and q.y > -cave.cut - 14.0:
			return true
	return false


## Caves whose cut and entrance are within r metres of pos.
func caves_near(pos: Vector3, r: float) -> Array:
	var out: Array = []
	var lo := chunk_of(pos.x - r, pos.z - r)
	var hi := chunk_of(pos.x + r, pos.z + r)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var cave := chunk_cave(Vector2i(cx, cz))
			if cave.is_empty():
				continue
			var p := cave_local(cave, pos.x, pos.z)
			var d := Vector2(maxf(absf(p.x) - 5.0, 0.0), maxf(maxf(-cave.cut - 1.0 - p.y, p.y - 3.0), 0.0))
			if d.length() <= r:
				out.append(cave)
	return out


## Caves that are in the way of a building of this type at (x, z): their entrance or a tunnel
## right below the ground. Castles need more room, because a moat can be dug around them.
func caves_under(type: String, x: float, z: float, shrink: float = 0.0) -> Array:
	var r: float = float(Items.def(type).get("radius", 1.0)) - shrink
	var castle := type == "castle"
	var reach := MOAT_REACH * 1.42 - shrink if castle else r
	var out := caves_near(Vector3(x, 0, z), r)
	var shallow := height_at(x, z) - (8.0 if castle else 4.5)
	var lo := chunk_of(x - reach, z - reach)
	var hi := chunk_of(x + reach, z + reach)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			for cave in caves_below(Vector2i(cx, cz)):
				if not out.has(cave) and (Caves.distance(cave, x, z, shallow) < reach or castle and Caves.distance(cave, x, z) < 21.0 - shrink):
					out.append(cave)
	return out


## Leaves out caves that would be below buildings from before caves were in the mountains.
## Server and clients call this first, with the kingdom's buildings. Newer buildings can't be
## that close to a cave (see placement_ok), so the result never changes.
func keep_clear(buildings: Array) -> void:
	for b in buildings:
		if not b.get("indoor", false):
			for cave in caves_under(String(b.type), b.x, b.z, 0.1):
				_no_caves[chunk_of(cave.entrance.x, cave.entrance.z)] = true
	_cave_cache.clear()
	_cover_cache.clear()
	_chunk_cache.clear()
	_heights.clear()
	_open.fill(NAN)


## Trees, stones, sticks, small rocks and ores of one chunk: [{id, type, pos, rot, scale, seed, snowy}].
func chunk_nodes(c: Vector2i) -> Array:
	if _chunk_cache.has(c):
		return _chunk_cache[c]
	if _chunk_cache.size() > _CACHE_MAX:
		_chunk_cache.clear()
	_natural = true
	var rng := _chunk_rng(c, 1)
	var out: Array = []
	var taken: Array = []
	var origin := Vector2(c.x, c.y) * CHUNK_SIZE
	var attempts := NODE_ATTEMPTS
	# guaranteed resources close to spawn
	var near_spawn := origin.distance_to(Vector2.ZERO) < CHUNK_SIZE * 1.5
	if near_spawn:
		attempts += 8
	for k in attempts:
		var type := "tree" if rng.randf() < 0.58 else "stone"
		# keep a margin to the chunk edge so nodes of neighbouring chunks never overlap
		var p := origin + Vector2(rng.randf_range(1.5, CHUNK_SIZE - 1.5), rng.randf_range(1.5, CHUNK_SIZE - 1.5))
		var rot := rng.randf() * TAU
		var sc := rng.randf_range(0.85, 1.25)
		var sd := rng.randi()
		# keep caves (and the space in front of their entrance) clear
		if p.length() < 5.0 or is_rough(p.x, p.y) or not cave_at(p.x, p.y, 4.5).is_empty() or _before_cave(p):
			continue
		# the meadows have big trees in groves and nearly nothing in the fields of flowers
		if meadow_region(p.x, p.y) > 0.5:
			if grove_at(p.x, p.y) > 0.5:
				type = "big_tree" if type == "tree" or sd % 3 > 0 else "stone"
			elif sd % 6 > 0:
				continue
			elif type == "tree":
				type = "big_tree"
		var ok := true
		for t in taken:
			if p.distance_to(t) < (5.0 if type == "big_tree" else 3.0):
				ok = false
				break
		if not ok:
			continue
		taken.append(p)
		# stones sit on the lowest point under them so they never hover on slopes
		var y := ground_y(p.x, p.y) if type != "stone" else footprint_y(p.x, p.y, 0.0, Vector2(0.7, 0.7)) + 0.05
		out.append({
			"id": node_id(c, k),
			"type": type,
			"pos": Vector3(p.x, y, p.y),
			"snowy": snow_at(p.x, p.y, y) > 0.5,
			"rot": rot,
			"scale": sc,
			"seed": sd,
		})
	# sticks and small rocks to pick up (own random numbers, so trees stay where they were)
	var small := _chunk_rng(c, 2)
	for k in SMALL_COUNT + (5 if near_spawn else 0):
		var type := "stick" if small.randf() < 0.5 else "small_rock"
		var p := origin + Vector2(small.randf() * CHUNK_SIZE, small.randf() * CHUNK_SIZE)
		var rot := small.randf() * TAU
		var sc := small.randf_range(0.85, 1.25)
		var sd := small.randi()
		var blocked := is_rough(p.x, p.y)
		for t in taken:
			blocked = blocked or p.distance_to(t) < 1.4
		if not blocked:
			var at := Vector3(p.x, ground_y(p.x, p.y), p.y)
			out.append({"id": node_id(c, SMALL_SLOT + k), "type": type, "pos": at, "snowy": false, "rot": rot, "scale": sc, "seed": sd})
	# ores of the cave that starts in this chunk (they can be a few chunks away)
	var cave := chunk_cave(c)
	if not cave.is_empty():
		out.append_array(cave.ores)
	# move them along with the ground near a moat
	if not _moats.is_empty():
		var before := PackedFloat32Array()
		for n in out:
			before.append(ground_y(n.pos.x, n.pos.z))
		_natural = false
		for k in out.size():
			var dy := ground_y(out[k].pos.x, out[k].pos.z) - before[k]
			if absf(dy) > 0.001 and not Items.ORES.has(out[k].type):
				out[k].pos.y += dy
	_natural = false
	_chunk_cache[c] = out
	return out


func node_by_id(id: int) -> Dictionary:
	if id < 0:
		return {}
	for n in chunk_nodes(chunk_of_id(id)):
		if int(n.id) == id:
			return n
	return {}


## Everything but ores within r metres (horizontally) of pos.
func nodes_near(pos: Vector3, r: float) -> Array:
	var out: Array = []
	var lo := chunk_of(pos.x - r, pos.z - r)
	var hi := chunk_of(pos.x + r, pos.z + r)
	var c2 := Vector2(pos.x, pos.z)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			for n in chunk_nodes(Vector2i(cx, cz)):
				if c2.distance_to(Vector2(n.pos.x, n.pos.z)) <= r and not Items.ORES.has(n.type):
					out.append(n)
	return out


## A random walkable point within max_r of center.
func random_open_point(rng: RandomNumberGenerator, max_r: float, center: Vector3 = Vector3.ZERO) -> Vector3:
	for attempt in 40:
		var p := Vector2(center.x + rng.randf_range(-max_r, max_r), center.z + rng.randf_range(-max_r, max_r))
		if not is_rough(p.x, p.y):
			return Vector3(p.x, ground_y(p.x, p.y), p.y)
	return Vector3(center.x, ground_y(center.x, center.z), center.z)
