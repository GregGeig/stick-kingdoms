class_name WorldBuilder
extends RefCounted
## Turns WorldGen data into visible, collidable scenery (client side only).

const GRASS_A := Color(0.36, 0.62, 0.2)
const GRASS_B := Color(0.22, 0.47, 0.15)
const DIRT := Color(0.6, 0.42, 0.27)
const DIRT_DARK := Color(0.36, 0.22, 0.16)
const CLIFF := Color(0.45, 0.29, 0.23)
const ROCK := Color(0.5, 0.47, 0.48)
const SNOW := Color(0.93, 0.95, 1.0)
const SNOW_SHADE := Color(0.72, 0.8, 0.95)
const SKY_TOP := Color(0.2, 0.36, 0.68)
const SKY_HORIZON := Color(0.66, 0.76, 0.9)
const FOG_DAY := Color(0.66, 0.74, 0.86)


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
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = FOG_DAY
	env.fog_density = 0.004
	env.fog_sky_affect = 0.2
	env.ssao_enabled = true
	env.ssao_intensity = 1.2
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.82)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	parent.add_child(sun)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-55, 140, 0)
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.light_energy = 0.0
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 60.0
	parent.add_child(moon)
	return {"env": env, "sky": sky_mat, "sun": sun, "moon": moon}


static func build_terrain(gen: WorldGen) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.set_meta("kind", "ground")
	var path_noise := FastNoiseLite.new()
	path_noise.seed = gen.seed_value + 5
	path_noise.frequency = 0.03
	var shade_noise := FastNoiseLite.new()
	shade_noise.seed = gen.seed_value + 6
	shade_noise.frequency = 0.06
	# one shared vertex per grid point with its own colour and a smooth normal, so the
	# ground reads as soft rolling hills instead of flat-shaded facets
	var n := WorldGen.N
	var row := n + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	verts.resize(row * row)
	normals.resize(row * row)
	colors.resize(row * row)
	for j in row:
		for i in row:
			var v := _v(gen, i, j)
			var nx := gen.vertex_height(i - 1, j) - gen.vertex_height(i + 1, j)
			var nz := gen.vertex_height(i, j - 1) - gen.vertex_height(i, j + 1)
			var nrm := Vector3(nx, 2.0 * WorldGen.CELL, nz).normalized()
			var k := j * row + i
			verts[k] = v
			normals[k] = nrm
			colors[k] = _ground_color(gen, v, nrm, path_noise, shade_noise)
	var idx := PackedInt32Array()
	idx.resize(n * n * 6)
	var wi := 0
	for j in n:
		for i in n:
			var a := j * row + i
			var b := a + 1
			var c := a + row
			var d := c + 1
			# same split as WorldGen.ground_y: (a, b, d) and (a, d, c)
			for q in [a, b, d, a, d, c]:
				idx[wi] = q
				wi += 1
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
	# invisible walls at the edge of the playable area
	var lim := WorldGen.PLAY_LIMIT + 1.0
	for w in [[Vector3(lim, 20, 0), Vector3(1, 80, lim * 2)], [Vector3(-lim, 20, 0), Vector3(1, 80, lim * 2)], [Vector3(0, 20, lim), Vector3(lim * 2, 80, 1)], [Vector3(0, 20, -lim), Vector3(lim * 2, 80, 1)]]:
		var wc := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = w[1]
		wc.shape = bs
		wc.position = w[0]
		body.add_child(wc)
	return body


static func _v(gen: WorldGen, i: int, j: int) -> Vector3:
	return Vector3(-WorldGen.HALF + i * WorldGen.CELL, gen.vertex_height(i, j), -WorldGen.HALF + j * WorldGen.CELL)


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
	# winding dirt paths with dark muddy borders, and a dirt clearing around spawn
	var p := absf(pn.get_noise_2d(v.x, v.z))
	var clearing := Vector2(v.x, v.z).length() + sh * 4.0
	var path := maxf(1.0 - smoothstep(0.035, 0.055, p), 1.0 - smoothstep(8.0, 9.5, clearing))
	var border := maxf(1.0 - smoothstep(0.06, 0.085, p), 1.0 - smoothstep(10.0, 11.5, clearing))
	col = col.lerp(DIRT_DARK, border)
	col = col.lerp(DIRT.lerp(DIRT.darkened(0.12), clampf(sh + 0.5, 0.0, 1.0)), path)
	# bare earth on steep slopes, rock higher up
	col = col.lerp(CLIFF.lerp(DIRT_DARK, clampf(sh + 0.5, 0.0, 1.0)), smoothstep(0.25, 0.45, steep))
	col = col.lerp(ROCK, clampf((v.y - 12.0) / 6.0, 0.0, 1.0) * 0.8)
	# snow (snowy biome or high up), slightly blue in the hollows
	var snow := gen.snow_at(v.x, v.z, v.y) * (1.0 - smoothstep(0.55, 0.8, steep))
	col = col.lerp(SNOW.lerp(SNOW_SHADE, clampf(-sh, 0.0, 1.0)), snow)
	return col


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
	if n.type == "tree":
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


static func build_scenery(gen: WorldGen, parent: Node3D) -> Array:
	parent.add_child(build_terrain(gen))
	_add_grass(gen, parent)
	for p in gen.pebbles:
		var mi := MeshBuilder.mesh_instance(Models.pebble_mesh(int(p.seed) % 3), false)
		mi.position = p.pos
		mi.rotation.y = p.rot
		mi.scale = Vector3.ONE * p.scale
		parent.add_child(mi)
	# clouds (returned so the caller can drift them)
	var clouds: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value
	for k in 30:
		var c := MeshBuilder.mesh_instance(Models.cloud_mesh(k % 5), false)
		c.position = Vector3(rng.randf_range(-220, 220), rng.randf_range(38, 60), rng.randf_range(-220, 220))
		c.rotation.y = rng.randf() * TAU
		parent.add_child(c)
		clouds.append(c)
	return clouds


static var _grass_mat: StandardMaterial3D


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


## Scatters grass tufts on grassy ground in 32 m chunks that fade out with distance.
static func _add_grass(gen: WorldGen, parent: Node3D) -> void:
	var tuft := _tuft_mesh()
	var pn := FastNoiseLite.new()
	pn.seed = gen.seed_value + 5
	pn.frequency = 0.03
	var sn := FastNoiseLite.new()
	sn.seed = gen.seed_value + 6
	sn.frequency = 0.06
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value + 77
	var chunk := 32.0
	var per_chunk := 700
	var cx := -WorldGen.PLAY_LIMIT
	while cx < WorldGen.PLAY_LIMIT:
		var cz := -WorldGen.PLAY_LIMIT
		while cz < WorldGen.PLAY_LIMIT:
			var xfs: Array = []
			var cols: Array = []
			for k in per_chunk:
				var x := cx + rng.randf() * chunk
				var z := cz + rng.randf() * chunk
				var y := gen.ground_y(x, z)
				var e := 0.6
				var nrm := Vector3(gen.ground_y(x - e, z) - gen.ground_y(x + e, z), 2.0 * e, gen.ground_y(x, z - e) - gen.ground_y(x, z + e)).normalized()
				var col := _ground_color(gen, Vector3(x, y, z), nrm, pn, sn)
				# only on green grass (not on paths, cliffs or snow)
				if col.g < col.r + 0.12 or col.g < col.b + 0.12:
					continue
				var s := rng.randf_range(0.7, 1.4)
				xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s)), Vector3(x - cx, y - 0.02, z - cz)))
				cols.append(col.lightened(rng.randf_range(0.0, 0.18)))
			if not xfs.is_empty():
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.mesh = tuft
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
				parent.add_child(mmi)
			cz += chunk
		cx += chunk


static func drift_clouds(clouds: Array, delta: float) -> void:
	for c in clouds:
		c.position.x += delta * 1.5
		if c.position.x > 240:
			c.position.x = -240
