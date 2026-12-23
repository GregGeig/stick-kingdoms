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
const ID_SLOTS := 64 # max nodes per chunk
const _CACHE_MAX := 4096
const CAVE_CHANCE := 0.11 # share of chunks with a cave
const CAVE_RADIUS := 8.0 # dome radius in metres
const CAVE_HEIGHT := 7.0
const CAVE_DOOR_HEIGHT := 4.6
const CAVE_DOOR := 0.34 # half-width of the entrance (radians around the dome)
const SMALL_SLOT := 24 # node index of the first stick/small rock of a chunk
const SMALL_COUNT := 7 # sticks and small rocks per chunk (a few more at spawn)
const ORE_SLOT := 40 # node index of the first ore of a chunk's cave

var seed_value: int
var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _snow_noise := FastNoiseLite.new()
var _mountain_noise := FastNoiseLite.new()
var _chunk_cache := {} # Vector2i -> Array of node dicts
var _cave_cache := {} # Vector2i -> cave dict ({} = no cave)
var _moats: Array = [] # castles with a moat, see add_moat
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


## 0..1 snow cover at a point with ground height h (snowy biome or high up).
func snow_at(x: float, z: float, h: float) -> float:
	return maxf(snow_region(x, z), smoothstep(12.5, 15.5, h))


func vertex_height(i: int, j: int) -> float:
	var h := height_at(i * CELL, j * CELL)
	if not _natural:
		for m in _moats:
			h = _moat_height(m, i * CELL, j * CELL, h)
	return h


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


## Exact height of the terrain mesh (matches its triangulation).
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


## True where it is too high or steep for trees, stones and animals (or inside a cave).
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


## The cave of a chunk, or {} if it has none:
## {pos: Vector3 (centre, base height), rot: float, seed: int, ores: Array of node dicts}.
## The entrance faces the cave's local -Z. Caves sit on fairly flat ground away from spawn.
func chunk_cave(c: Vector2i) -> Dictionary:
	if _cave_cache.has(c):
		return _cave_cache[c]
	if _cave_cache.size() > _CACHE_MAX:
		_cave_cache.clear()
	var was_natural := _natural
	_natural = true
	var cave := {}
	var rng := _chunk_rng(c, 3)
	var roll := rng.randf()
	var origin := Vector2(c.x, c.y) * CHUNK_SIZE
	# keep the whole dome inside its chunk
	var p := origin + Vector2(rng.randf_range(CAVE_RADIUS + 1.5, CHUNK_SIZE - CAVE_RADIUS - 1.5), rng.randf_range(CAVE_RADIUS + 1.5, CHUNK_SIZE - CAVE_RADIUS - 1.5))
	var rot := rng.randf() * TAU
	var sd := rng.randi()
	if roll < CAVE_CHANCE and p.length() > 45.0:
		var lo := ground_y(p.x, p.y)
		var hi := lo
		var sum := lo
		for k in 12:
			var a := k * TAU / 12.0
			for r in [CAVE_RADIUS * 0.5, CAVE_RADIUS]:
				var h := ground_y(p.x + cos(a) * r, p.y + sin(a) * r)
				lo = minf(lo, h)
				hi = maxf(hi, h)
				sum += h
		if hi - lo < 3.6 and hi < 18.0:
			# base a little below the average ground: the shell's skirt reaches lower spots
			cave = {"pos": Vector3(p.x, sum / 25.0 - 0.4, p.y), "rot": rot, "seed": sd, "ores": []}
			var door := Basis(Vector3.UP, rot) * Vector3(0, 0, -1)
			var door_ang := atan2(door.z, door.x)
			var count := rng.randi_range(5, 9)
			for k in count:
				# spread around the inside wall, away from the entrance
				var a := door_ang + rng.randf_range(0.7, TAU - 0.7)
				var r := rng.randf_range(2.6, CAVE_RADIUS - 2.0)
				var type := Items.pick_ore(rng.randf())
				var op := Vector2(p.x + cos(a) * r, p.y + sin(a) * r)
				cave.ores.append({
					"id": node_id(c, ORE_SLOT + k),
					"type": type,
					"pos": Vector3(op.x, ground_y(op.x, op.y), op.y),
					"snowy": false,
					"rot": rng.randf() * TAU,
					"scale": rng.randf_range(0.85, 1.15),
					"seed": rng.randi(),
				})
	_natural = was_natural
	_cave_cache[c] = cave
	return cave


## The cave whose dome covers (x, z), widened by margin, or {}.
func cave_at(x: float, z: float, margin: float = 0.0) -> Dictionary:
	var cave := chunk_cave(chunk_of(x, z))
	if not cave.is_empty() and Vector2(x, z).distance_to(Vector2(cave.pos.x, cave.pos.z)) < CAVE_RADIUS + margin:
		return cave
	return {}


## Caves whose centre is within r metres of pos.
func caves_near(pos: Vector3, r: float) -> Array:
	var out: Array = []
	var lo := chunk_of(pos.x - r, pos.z - r)
	var hi := chunk_of(pos.x + r, pos.z + r)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var cave := chunk_cave(Vector2i(cx, cz))
			if not cave.is_empty() and Vector2(pos.x, pos.z).distance_to(Vector2(cave.pos.x, cave.pos.z)) <= r:
				out.append(cave)
	return out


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
		if p.length() < 5.0 or is_rough(p.x, p.y) or not cave_at(p.x, p.y, 4.5).is_empty():
			continue
		var ok := true
		for t in taken:
			if p.distance_to(t) < 3.0:
				ok = false
				break
		if not ok:
			continue
		taken.append(p)
		# stones sit on the lowest point under them so they never hover on slopes
		var y := ground_y(p.x, p.y) if type == "tree" else footprint_y(p.x, p.y, 0.0, Vector2(0.7, 0.7)) + 0.05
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
	# ores inside this chunk's cave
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
			if absf(dy) > 0.001:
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


## All trees and stones within r metres (horizontally) of pos.
func nodes_near(pos: Vector3, r: float) -> Array:
	var out: Array = []
	var lo := chunk_of(pos.x - r, pos.z - r)
	var hi := chunk_of(pos.x + r, pos.z + r)
	var c2 := Vector2(pos.x, pos.z)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			for n in chunk_nodes(Vector2i(cx, cz)):
				if c2.distance_to(Vector2(n.pos.x, n.pos.z)) <= r:
					out.append(n)
	return out


## A random walkable point within max_r of center.
func random_open_point(rng: RandomNumberGenerator, max_r: float, center: Vector3 = Vector3.ZERO) -> Vector3:
	for attempt in 40:
		var p := Vector2(center.x + rng.randf_range(-max_r, max_r), center.z + rng.randf_range(-max_r, max_r))
		if not is_rough(p.x, p.y):
			return Vector3(p.x, ground_y(p.x, p.y), p.y)
	return Vector3(center.x, ground_y(center.x, center.z), center.z)
