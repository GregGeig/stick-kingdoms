class_name WorldGen
extends RefCounted
## Deterministic world layout from a seed. Pure data: used by server and client.

const HALF := 160.0
const CELL := 1.0
const N := 320 # cells per side (fine grid so hills look smooth instead of faceted)
const SPAWN_FLAT := 14.0
const MOUNTAIN := Vector2(78, -92)
const MOUNTAIN2 := Vector2(-104, 96)
const PLAY_LIMIT := 150.0
const AREA_SCALE := 3.0 # roughly how much bigger than the original 160 m map

var seed_value: int
var heights := PackedFloat32Array()
var nodes: Array = [] # {id, type, pos, rot, scale, variant}
var spires: Array = [] # unused (kept empty: the map only has trees and stones)
var pebbles: Array = [] # tiny decorative rocks {pos, rot, scale, color}
var _snow_noise := FastNoiseLite.new()


func _init(p_seed: int) -> void:
	seed_value = p_seed
	_snow_noise.seed = p_seed + 11
	_snow_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_snow_noise.frequency = 0.006
	_snow_noise.fractal_octaves = 2
	_build_heights()
	_build_nodes()


func _build_heights() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.018
	noise.fractal_octaves = 3
	var detail := FastNoiseLite.new()
	detail.seed = seed_value + 99
	detail.frequency = 0.12
	heights.resize((N + 1) * (N + 1))
	for j in N + 1:
		for i in N + 1:
			var x := -HALF + i * CELL
			var z := -HALF + j * CELL
			var h := noise.get_noise_2d(x, z) * 4.5 + detail.get_noise_2d(x, z) * 0.35
			# flatten the spawn area
			var d := Vector2(x, z).length()
			var flat := lerpf(0.3, 1.0, smoothstep(SPAWN_FLAT * 0.6, SPAWN_FLAT * 1.6, d))
			h *= flat
			# snowy hill regions (never right at spawn)
			h += snow_region(x, z) * (3.0 + (noise.get_noise_2d(x * 1.7, z * 1.7) * 0.5 + 0.5) * 7.0)
			# mountain
			var md := Vector2(x, z).distance_to(MOUNTAIN)
			h += maxf(0.0, 1.0 - md / 34.0) ** 1.6 * 30.0
			var md2 := Vector2(x, z).distance_to(MOUNTAIN2)
			h += maxf(0.0, 1.0 - md2 / 42.0) ** 1.5 * 24.0
			# rim: a ring of snowy mountains around the playable area
			var edge := maxf(absf(x), absf(z))
			var rim := smoothstep(PLAY_LIMIT - 10.0, HALF, edge)
			h += rim * (16.0 + (noise.get_noise_2d(x * 2.5, z * 2.5) * 0.5 + 0.5) * 14.0)
			heights[j * (N + 1) + i] = h


## 0..1: how much a spot belongs to a snowy biome (snowy hills, snow-covered pines).
func snow_region(x: float, z: float) -> float:
	var away := smoothstep(35.0, 65.0, Vector2(x, z).length())
	return smoothstep(0.1, 0.28, _snow_noise.get_noise_2d(x, z)) * away


## 0..1 snow cover at a point with ground height h (snowy biome or high up).
func snow_at(x: float, z: float, h: float) -> float:
	return maxf(snow_region(x, z), smoothstep(17.0, 21.0, h))


func vertex_height(i: int, j: int) -> float:
	i = clampi(i, 0, N)
	j = clampi(j, 0, N)
	return heights[j * (N + 1) + i]


## Exact height of the flat-shaded terrain mesh (matches triangulation).
func ground_y(x: float, z: float) -> float:
	var gx := (x + HALF) / CELL
	var gz := (z + HALF) / CELL
	var i := clampi(int(floor(gx)), 0, N - 1)
	var j := clampi(int(floor(gz)), 0, N - 1)
	var fx := clampf(gx - i, 0.0, 1.0)
	var fz := clampf(gz - j, 0.0, 1.0)
	var a := vertex_height(i, j)
	var b := vertex_height(i + 1, j)
	var c := vertex_height(i, j + 1)
	var d := vertex_height(i + 1, j + 1)
	if fx >= fz:
		return a + (b - a) * fx + (d - b) * fz
	return a + (c - a) * fz + (d - c) * fx


## Lowest terrain height under a building's rotated rectangular footprint, so no corner
## of the building ever floats above the ground.
func footprint_y(x: float, z: float, rot: float, half: Vector2) -> float:
	var b := Basis(Vector3.UP, rot)
	var lo := ground_y(x, z)
	var nx := maxi(2, int(ceil(half.x / 0.4)))
	var nz := maxi(2, int(ceil(half.y / 0.4)))
	for a in nx + 1:
		for c in nz + 1:
			var off := b * Vector3(lerpf(-half.x, half.x, float(a) / nx), 0, lerpf(-half.y, half.y, float(c) / nz))
			lo = minf(lo, ground_y(x + off.x, z + off.z))
	return lo


## Height a placed building of this type stands at (its base touches the lowest ground).
func building_y(type: String, x: float, z: float, rot: float) -> float:
	return footprint_y(x, z, rot, Items.def(type).get("foot", Vector2(1, 1))) - 0.04


func _ok_spot(p: Vector2, min_gap: float, taken: Array) -> bool:
	if absf(p.x) > PLAY_LIMIT - 6 or absf(p.y) > PLAY_LIMIT - 6:
		return false
	if p.distance_to(MOUNTAIN) < 26.0 or p.distance_to(MOUNTAIN2) < 30.0:
		return false
	for t in taken:
		if p.distance_to(t) < min_gap:
			return false
	return true


func _build_nodes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var taken: Array = []
	var id := 0
	# guaranteed resources around spawn
	for k in 16:
		var type := "tree" if k % 2 == 0 else "stone"
		for attempt in 30:
			var ang := rng.randf() * TAU
			var r := rng.randf_range(6.0, 16.0)
			var p := Vector2(cos(ang), sin(ang)) * r
			if _ok_spot(p, 3.2, taken):
				taken.append(p)
				nodes.append(_mk_node(id, type, p, rng))
				id += 1
				break
	for k in int(260 * AREA_SCALE):
		var type := "tree" if rng.randf() < 0.55 else "stone"
		var p := Vector2(rng.randf_range(-PLAY_LIMIT, PLAY_LIMIT), rng.randf_range(-PLAY_LIMIT, PLAY_LIMIT))
		if p.length() < 5.0 or not _ok_spot(p, 3.0, taken):
			continue
		taken.append(p)
		nodes.append(_mk_node(id, type, p, rng))
		id += 1
	for k in 360:
		var p := Vector2(rng.randf_range(-PLAY_LIMIT, PLAY_LIMIT), rng.randf_range(-PLAY_LIMIT, PLAY_LIMIT))
		pebbles.append({
			"pos": Vector3(p.x, ground_y(p.x, p.y), p.y),
			"rot": rng.randf() * TAU,
			"scale": rng.randf_range(0.15, 0.4),
			"seed": rng.randi(),
		})


func _mk_node(id: int, type: String, p: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	# stones sit on the lowest point under them so they never hover on slopes
	var y := ground_y(p.x, p.y) if type == "tree" else footprint_y(p.x, p.y, 0.0, Vector2(0.7, 0.7)) + 0.05
	return {
		"id": id,
		"type": type,
		"pos": Vector3(p.x, y, p.y),
		"snowy": snow_at(p.x, p.y, y) > 0.5,
		"rot": rng.randf() * TAU,
		"scale": rng.randf_range(0.85, 1.25),
		"seed": rng.randi(),
	}


func random_open_point(rng: RandomNumberGenerator, max_r: float) -> Vector3:
	for attempt in 40:
		var p := Vector2(rng.randf_range(-max_r, max_r), rng.randf_range(-max_r, max_r))
		if _ok_spot(p, 0.0, []):
			return Vector3(p.x, ground_y(p.x, p.y), p.y)
	return Vector3(0, ground_y(0, 0), 0)


func clamp_to_world(p: Vector3) -> Vector3:
	p.x = clampf(p.x, -PLAY_LIMIT, PLAY_LIMIT)
	p.z = clampf(p.z, -PLAY_LIMIT, PLAY_LIMIT)
	return p
