class_name WorldBuilder
extends RefCounted
## Turns WorldGen data into visible, collidable scenery (client side only).

const CaveModel := preload("res://scripts/models/cave_model.gd")
const GRASS_A := Color(0.36, 0.62, 0.2)
const GRASS_B := Color(0.22, 0.47, 0.15)
const MEADOW_GRASS := Color(0.45, 0.68, 0.22)
## Flowers grow in patches of these colours.
const FLOWERS := [Color(0.98, 0.83, 0.2), Color(0.93, 0.25, 0.25), Color(0.62, 0.4, 0.9), Color(1.0, 0.98, 0.94), Color(0.98, 0.55, 0.75), Color(0.35, 0.5, 0.95)]
const DIRT := Color(0.6, 0.42, 0.27)
const DIRT_DARK := Color(0.36, 0.22, 0.16)
const CLIFF := Color(0.45, 0.29, 0.23)
const ROCK := Color(0.5, 0.47, 0.48)
const SNOW := Color(0.93, 0.95, 1.0)
const SNOW_SHADE := Color(0.72, 0.8, 0.95)
const SKY_TOP := Color(0.2, 0.36, 0.68)
const SKY_HORIZON := Color(0.66, 0.76, 0.9)
const FOG_DAY := Color(0.66, 0.74, 0.86)
const CLOUD_SPAN := 240.0
## Distance where the streamed world ends; depth fog fully hides the edge before it.
const VIEW_DISTANCE := 7 * WorldGen.CHUNK_SIZE


## Returns {env, sky, sun, moon} so the game can animate day and night.
static func make_environment(parent: Node) -> Dictionary:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = SKY_TOP
	sky_mat.sky_horizon_color = SKY_HORIZON
	sky_mat.ground_horizon_color = SKY_HORIZON
	sky_mat.ground_bottom_color = Color(0.3, 0.4, 0.25)
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = FOG_DAY
	# depth fog that is fully opaque just before the edge of the loaded chunks
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_density = 1.0
	env.fog_depth_begin = 60.0
	env.fog_depth_end = VIEW_DISTANCE - WorldGen.CHUNK_SIZE * 1.2
	env.fog_depth_curve = 1.4
	env.fog_sky_affect = 0.2
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.82)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 90.0
	parent.add_child(sun)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-55, 140, 0)
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.light_energy = 0.0
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_max_distance = 60.0
	parent.add_child(moon)
	return {"env": env, "sky": sky_mat, "sun": sun, "moon": moon}


static var _noise_cache := {} # seed -> [path noise, shade noise]


static func _colour_noises(gen: WorldGen) -> Array:
	if not _noise_cache.has(gen.seed_value):
		var path_noise := FastNoiseLite.new()
		path_noise.seed = gen.seed_value + 5
		path_noise.frequency = 0.03
		var shade_noise := FastNoiseLite.new()
		shade_noise.seed = gen.seed_value + 6
		shade_noise.frequency = 0.06
		_noise_cache[gen.seed_value] = [path_noise, shade_noise]
	return _noise_cache[gen.seed_value]


## Terrain heights of one chunk on its grid plus a one-cell border (for normals), so the
## mesh, the grass and the normals all reuse one set of samples.
class ChunkHeights:
	const W := WorldGen.CHUNK + 3
	var hs := PackedFloat32Array()
	var i0: int
	var j0: int

	func _init(gen: WorldGen, c: Vector2i) -> void:
		i0 = c.x * WorldGen.CHUNK
		j0 = c.y * WorldGen.CHUNK
		hs.resize(W * W)
		for j in W:
			for i in W:
				hs[j * W + i] = gen.vertex_height(i0 + i - 1, j0 + j - 1)

	## Height of local grid vertex (i, j), i and j in -1..CHUNK+1.
	func at(i: int, j: int) -> float:
		return hs[(j + 1) * W + (i + 1)]

	## Same triangulation as WorldGen.ground_y, for points inside this chunk.
	func ground(x: float, z: float) -> float:
		var gx := x / WorldGen.CELL - i0
		var gz := z / WorldGen.CELL - j0
		var i := clampi(int(floor(gx)), 0, WorldGen.CHUNK - 1)
		var j := clampi(int(floor(gz)), 0, WorldGen.CHUNK - 1)
		var fx := gx - i
		var fz := gz - j
		var a := at(i, j)
		var b := at(i + 1, j)
		var c := at(i, j + 1)
		var d := at(i + 1, j + 1)
		if fx >= fz:
			return a + (b - a) * fx + (d - b) * fz
		return a + (c - a) * fz + (d - c) * fx

	func normal(i: int, j: int) -> Vector3:
		return Vector3(at(i - 1, j) - at(i + 1, j), 2.0 * WorldGen.CELL, at(i, j - 1) - at(i, j + 1)).normalized()


## Ground mesh + collision of one chunk. Vertices on chunk borders get the same height,
## normal and colour from both sides, so there are no gaps between chunks.
static func build_chunk_terrain(gen: WorldGen, ch: ChunkHeights) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.set_meta("kind", "ground")
	var nz: Array = _colour_noises(gen)
	var n := WorldGen.CHUNK
	var row := n + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	verts.resize(row * row)
	normals.resize(row * row)
	colors.resize(row * row)
	for j in row:
		for i in row:
			var v := Vector3((ch.i0 + i) * WorldGen.CELL, ch.at(i, j), (ch.j0 + j) * WorldGen.CELL)
			var nrm := ch.normal(i, j)
			var k := j * row + i
			verts[k] = v
			normals[k] = nrm
			colors[k] = _flower_tint(gen, v, _ground_color(gen, v, nrm, nz[0], nz[1]), nz[1])
	var idx := PackedInt32Array()
	idx.resize(n * n * 6)
	var wi := 0
	var cave := gen.chunk_cave(Vector2i(floori(float(ch.i0) / n), floori(float(ch.j0) / n)))
	for j in n:
		for i in n:
			if not cave.is_empty():
				# hole for the entrance: the metre between the cut and the mountain above
				var p := WorldGen.cave_local(cave, (ch.i0 + i + 0.5) * WorldGen.CELL, (ch.j0 + j + 0.5) * WorldGen.CELL)
				if p.y > 0.0 and p.y < 1.0 and absf(p.x) < 2.0:
					continue
			var a := j * row + i
			var b := a + 1
			var c := a + row
			var d := c + 1
			# same split as WorldGen.ground_y: (a, b, d) and (a, d, c)
			idx[wi] = a
			idx[wi + 1] = b
			idx[wi + 2] = d
			idx[wi + 3] = a
			idx[wi + 4] = d
			idx[wi + 5] = c
			wi += 6
	idx.resize(wi)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, terrain_material())
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	return body


static var _terrain_mat: StandardMaterial3D


## Vertex-coloured ground with a world-space noise normal map: gives grass and snow a soft,
## rippled surface up close without any texture files.
static func terrain_material() -> StandardMaterial3D:
	if _terrain_mat:
		return _terrain_mat
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.92
	m.metallic_specular = 0.25
	var bump := FastNoiseLite.new()
	bump.noise_type = FastNoiseLite.TYPE_CELLULAR
	bump.frequency = 0.03
	bump.fractal_type = FastNoiseLite.FRACTAL_FBM
	bump.fractal_octaves = 3
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 10.0
	nt.noise = bump
	m.normal_enabled = true
	m.normal_texture = nt
	m.normal_scale = 1.1
	# soft light/dark mottling multiplied over the vertex colours
	var mottle := FastNoiseLite.new()
	mottle.frequency = 0.02
	mottle.fractal_octaves = 4
	var mt := NoiseTexture2D.new()
	mt.width = 512
	mt.height = 512
	mt.seamless = true
	mt.noise = mottle
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.82, 0.82, 0.82))
	ramp.set_color(1, Color(1, 1, 1))
	mt.color_ramp = ramp
	m.detail_enabled = true
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
	m.detail_albedo = mt
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.18, 0.18, 0.18)
	_terrain_mat = m
	return m


static func _ground_color(gen: WorldGen, v: Vector3, nrm: Vector3, pn: FastNoiseLite, sn: FastNoiseLite) -> Color:
	var steep := 1.0 - nrm.y
	var sh := sn.get_noise_2d(v.x, v.z)
	var col := GRASS_A.lerp(GRASS_B, clampf(sh * 0.9 + 0.5, 0.0, 1.0))
	col = col.lerp(MEADOW_GRASS, gen.meadow_region(v.x, v.z) * 0.55)
	# winding dirt paths with dark muddy borders, and a dirt clearing around spawn
	var p := absf(pn.get_noise_2d(v.x, v.z))
	var clearing := Vector2(v.x, v.z).length() + sh * 4.0
	var path := maxf(1.0 - smoothstep(0.035, 0.055, p), 1.0 - smoothstep(8.0, 9.5, clearing))
	var border := maxf(1.0 - smoothstep(0.06, 0.085, p), 1.0 - smoothstep(10.0, 11.5, clearing))
	col = col.lerp(DIRT_DARK, border)
	col = col.lerp(DIRT.lerp(DIRT.darkened(0.12), clampf(sh + 0.5, 0.0, 1.0)), path)
	# bare earth on steep slopes, rock higher up
	col = col.lerp(CLIFF.lerp(DIRT_DARK, clampf(sh + 0.5, 0.0, 1.0)), smoothstep(0.25, 0.45, steep))
	col = col.lerp(ROCK, clampf((v.y - 8.0) / 5.0, 0.0, 1.0) * 0.8)
	# snow (snowy biome or high up), slightly blue in the hollows
	var snow := gen.snow_at(v.x, v.z, v.y) * (1.0 - smoothstep(0.55, 0.8, steep))
	col = col.lerp(SNOW.lerp(SNOW_SHADE, clampf(-sh, 0.0, 1.0)), snow)
	# rocky, dusty way to the entrance of a cave
	var cave := gen.cave_at(v.x, v.z, 2.0)
	if not cave.is_empty():
		var q := WorldGen.cave_local(cave, v.x, v.z)
		if q.y < 1.5:
			var way := (1.0 - smoothstep(1.4, 4.0, absf(q.x))) * smoothstep(-cave.cut - 3.0, -cave.cut + 2.0, q.y)
			col = col.lerp(Color(0.36, 0.31, 0.27).lerp(Color(0.28, 0.24, 0.21), clampf(sh + 0.5, 0.0, 1.0)), way)
	return col


## The colour of most flowers around a spot.
static func _flower_color(noise: FastNoiseLite, x: float, z: float) -> Color:
	var f := (noise.get_noise_2d(x * 0.45 + 300.0, z * 0.45) * 0.9 + 0.5) * FLOWERS.size()
	return FLOWERS[clampi(floori(f), 0, FLOWERS.size() - 1)]


## Fields of flowers also show from far away, where the flowers themselves aren't drawn.
static func _flower_tint(gen: WorldGen, v: Vector3, col: Color, noise: FastNoiseLite) -> Color:
	var field := gen.meadow_region(v.x, v.z)
	if field < 0.05 or col.g < col.r + 0.12 or col.g < col.b + 0.12:
		return col
	field *= 1.0 - gen.grove_at(v.x, v.z)
	return col.lerp(_flower_color(noise, v.x, v.z), field * (0.07 + 0.1 * MeshBuilder.hash3(Vector3(v.x, 0, v.z), 3)))


static func make_resource_node(n: Dictionary) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.set_meta("kind", n.type)
	body.set_meta("id", n.id)
	body.position = n.pos
	body.rotation.y = n.rot
	var holder := Node3D.new()
	holder.name = "Visual"
	holder.scale = Vector3.ONE * n.scale
	body.add_child(holder)
	var cs := CollisionShape3D.new()
	if Items.is_pickup(n.type):
		var mesh := Models.stick_mesh(int(n.seed) % 3) if n.type == "stick" else Models.small_rock_mesh(int(n.seed) % 3)
		var mi := MeshBuilder.mesh_instance(mesh, false)
		mi.visibility_range_end = 80.0
		holder.add_child(mi)
		# only the crosshair sees it, players walk over it
		body.collision_layer = 2
		body.collision_mask = 0
		var psh := SphereShape3D.new()
		psh.radius = 0.35
		cs.shape = psh
		cs.position.y = 0.1
		body.add_child(cs)
		return body
	if Items.ORES.has(n.type):
		holder.add_child(Models.ore_node(n.type, int(n.seed) % 5))
		var osh := SphereShape3D.new()
		osh.radius = 0.65 * n.scale
		cs.shape = osh
		cs.position.y = 0.3
		body.add_child(cs)
		return body
	if n.type == "big_tree":
		holder.add_child(MeshBuilder.mesh_instance(Models.big_tree_mesh(int(n.seed) % Models.BIG_TREE_KINDS)))
		var sh := CylinderShape3D.new()
		sh.radius = 0.62 * n.scale
		sh.height = 4.6 * n.scale
		cs.shape = sh
		cs.position.y = sh.height / 2
	elif n.type == "tree":
		holder.add_child(MeshBuilder.mesh_instance(Models.tree_mesh(int(n.seed) % 6, n.get("snowy", false))))
		var sh := CylinderShape3D.new()
		sh.radius = 0.3 * n.scale
		sh.height = 3.2 * n.scale
		cs.shape = sh
		cs.position.y = sh.height / 2
	else:
		holder.add_child(MeshBuilder.mesh_instance(Models.rock_mesh(int(n.seed) % 4)))
		var sh := SphereShape3D.new()
		sh.radius = 0.8 * n.scale
		cs.shape = sh
		cs.position.y = 0.25
	body.add_child(cs)
	return body


## Clouds (returned so the caller can drift them along with the player). The ground,
## trees and stones are streamed in chunks by ChunkWorld.
static func build_scenery(gen: WorldGen, parent: Node3D) -> Array:
	var clouds: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value
	for k in 30:
		var c := MeshBuilder.mesh_instance(Models.cloud_mesh(k % 5), false)
		c.position = Vector3(rng.randf_range(-CLOUD_SPAN, CLOUD_SPAN), rng.randf_range(38, 60), rng.randf_range(-CLOUD_SPAN, CLOUD_SPAN))
		c.rotation.y = rng.randf() * TAU
		parent.add_child(c)
		clouds.append(c)
	return clouds


static var _grass_mat: StandardMaterial3D
static var _tuft: ArrayMesh


## A small tuft of five curved grass blades (white, tinted per instance).
static func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 5:
		var a := k * TAU / 5.0 + 0.4
		var dir := Vector3(cos(a), 0, sin(a))
		var side := dir.cross(Vector3.UP) * 0.035
		var base := dir * 0.05
		var h := 0.32 + (k % 3) * 0.08
		var tip := base + dir * 0.16 + Vector3(0, h, 0)
		var mid := base + dir * 0.05 + Vector3(0, h * 0.5, 0)
		for v in [[base - side, 0.55], [base + side, 0.55], [mid + side * 0.6, 0.8], [base - side, 0.55], [mid + side * 0.6, 0.8], [mid - side * 0.6, 0.8], [mid - side * 0.6, 0.8], [mid + side * 0.6, 0.8], [tip, 1.0]]:
			st.set_normal(Vector3.UP)
			st.set_color(Color(v[1], v[1], v[1]))
			st.add_vertex(v[0])
	var m := st.commit()
	if _grass_mat == null:
		_grass_mat = StandardMaterial3D.new()
		_grass_mat.vertex_color_use_as_albedo = true
		_grass_mat.vertex_color_is_srgb = true
		_grass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_grass_mat.roughness = 1.0
	m.surface_set_material(0, _grass_mat)
	return m


static var _petals: ArrayMesh
static var _stem: ArrayMesh


## A flower head (white, tinted per instance) and its stem with two leaves.
static func _flower_meshes() -> void:
	var head := SurfaceTool.new()
	head.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0, 0.46, 0)
	for k in 6:
		var a := k * TAU / 6.0
		var dir := Vector3(cos(a), 0, sin(a))
		var side := dir.cross(Vector3.UP) * 0.055
		var tip := top + dir * 0.12 + Vector3(0, 0.085, 0)
		for v in [[top, 0.7], [tip - side, 1.0], [tip + side, 1.0]]:
			head.set_normal(Vector3.UP)
			head.set_color(Color(v[1], v[1], v[1]))
			head.add_vertex(v[0])
	_petals = head.commit()
	_petals.surface_set_material(0, _grass_mat)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for pts in [[Vector3(-0.012, 0, 0), Vector3(0.012, 0, 0), top], [Vector3(0, 0, -0.012), Vector3(0, 0, 0.012), top],
			[Vector3(0, 0.05, 0), Vector3(0.05, 0.16, 0.05), Vector3(0.13, 0.2, 0)], [Vector3(0, 0.09, 0), Vector3(-0.05, 0.2, -0.05), Vector3(-0.13, 0.23, 0)]]:
		for p in pts:
			st.set_normal(Vector3.UP)
			st.set_color(Color(0.25, 0.5, 0.16))
			st.add_vertex(p)
	_stem = st.commit()
	_stem.surface_set_material(0, _grass_mat)


## The flowers of one chunk (parent: its grass): many in the fields of the meadows, a few between their trees.
static func add_flowers(gen: WorldGen, c: Vector2i, ch: ChunkHeights, parent: Node3D) -> void:
	var size := WorldGen.CHUNK_SIZE
	var here := 0.0
	for p in [Vector2(0.5, 0.5), Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		here = maxf(here, gen.meadow_region((c.x + p.x) * size, (c.y + p.y) * size))
	if here < 0.05:
		return
	if _petals == null:
		_flower_meshes()
	var nz: Array = _colour_noises(gen)
	var rng := RandomNumberGenerator.new()
	rng.seed = (gen.seed_value * 17 + c.x * 6151) ^ (c.y * 98317)
	var xfs: Array = []
	var cols: Array = []
	for k in 2400:
		var x := rng.randf() * size
		var z := rng.randf() * size
		var chance := rng.randf()
		var own := rng.randf()
		var other: Color = FLOWERS[rng.randi() % FLOWERS.size()]
		var s := rng.randf_range(0.8, 1.5)
		var rot := rng.randf() * TAU
		var lean := rng.randf_range(0.0, 0.35)
		var wx := c.x * size + x
		var wz := c.y * size + z
		if chance > gen.meadow_region(wx, wz) * lerpf(1.0, 0.12, gen.grove_at(wx, wz)):
			continue
		var y := ch.ground(wx, wz)
		var gi := clampi(int(round(wx / WorldGen.CELL)) - ch.i0, 0, WorldGen.CHUNK)
		var gj := clampi(int(round(wz / WorldGen.CELL)) - ch.j0, 0, WorldGen.CHUNK)
		var col := _ground_color(gen, Vector3(wx, y, wz), ch.normal(gi, gj), nz[0], nz[1])
		if col.g < col.r + 0.12 or col.g < col.b + 0.12:
			continue
		xfs.append(Transform3D((Basis(Vector3.UP, rot) * Basis(Vector3.RIGHT, lean)).scaled(Vector3.ONE * s), Vector3(x, y - 0.02, z)))
		cols.append(other if own < 0.15 else _flower_color(nz[1], wx, wz))
	if xfs.is_empty():
		return
	for mesh in [_petals, _stem]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = mesh == _petals
		mm.mesh = mesh
		mm.instance_count = xfs.size()
		for k in xfs.size():
			mm.set_instance_transform(k, xfs[k])
			if mesh == _petals:
				mm.set_instance_color(k, cols[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Flowers" if mesh == _petals else "Stems"
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 75.0 if mesh == _petals else 40.0
		mmi.visibility_range_end_margin = 10.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		parent.add_child(mmi)


## Grass tufts on the grassy parts of one chunk (null if there is no grass).
static func build_chunk_grass(gen: WorldGen, c: Vector2i, ch: ChunkHeights) -> MultiMeshInstance3D:
	if _tuft == null:
		_tuft = _tuft_mesh()
	var nz: Array = _colour_noises(gen)
	var rng := RandomNumberGenerator.new()
	rng.seed = (gen.seed_value * 31 + c.x * 7919) ^ (c.y * 104729) ^ 77
	var size := WorldGen.CHUNK_SIZE
	var cx := c.x * size
	var cz := c.y * size
	var xfs: Array = []
	var cols: Array = []
	for k in 700:
		var x := cx + rng.randf() * size
		var z := cz + rng.randf() * size
		var rot := rng.randf() * TAU
		var s := rng.randf_range(0.7, 1.4)
		var sy := rng.randf_range(0.8, 1.3)
		var light := rng.randf_range(0.0, 0.18)
		var y := ch.ground(x, z)
		var gi := clampi(int(round(x / WorldGen.CELL)) - ch.i0, 0, WorldGen.CHUNK)
		var gj := clampi(int(round(z / WorldGen.CELL)) - ch.j0, 0, WorldGen.CHUNK)
		var col := _ground_color(gen, Vector3(x, y, z), ch.normal(gi, gj), nz[0], nz[1])
		# only on green grass (not on paths, cliffs or snow)
		if col.g < col.r + 0.12 or col.g < col.b + 0.12:
			continue
		xfs.append(Transform3D(Basis(Vector3.UP, rot).scaled(Vector3(s, s * sy, s)), Vector3(x - cx, y - 0.02, z - cz)))
		cols.append(col.lightened(light))
	if xfs.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _tuft
	mm.instance_count = xfs.size()
	for k in xfs.size():
		mm.set_instance_transform(k, xfs[k])
		mm.set_instance_color(k, cols[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.position = Vector3(cx, 0, cz)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 75.0
	mmi.visibility_range_end_margin = 10.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return mmi


## Clouds drift east and wrap around the given centre (the player), so the sky stays
## full however far you walk.
static func drift_clouds(clouds: Array, delta: float, center: Vector3 = Vector3.ZERO) -> void:
	for c in clouds:
		c.position.x += delta * 1.5
		c.position.x = center.x + wrapf(c.position.x - center.x, -CLOUD_SPAN, CLOUD_SPAN)
		c.position.z = center.z + wrapf(c.position.z - center.z, -CLOUD_SPAN, CLOUD_SPAN)
