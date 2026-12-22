class_name Models
extends RefCounted
## Every 3D asset in the game is generated here from primitives (no external models).

const BARK := Color(0.42, 0.43, 0.34)
const BARK_DARK := Color(0.3, 0.29, 0.22)
const TWINE := Color(0.27, 0.17, 0.11)
const TRUNK := Color(0.58, 0.27, 0.2)
const WOOD := Color(0.66, 0.45, 0.25)
const WOOD_DARK := Color(0.42, 0.27, 0.15)
const ROOF := Color(0.36, 0.22, 0.14)
const STONE := Color(0.56, 0.56, 0.6)
const STONE_DARK := Color(0.4, 0.4, 0.44)
const CREAM := Color(0.95, 0.9, 0.72)

static var _flame_mat: StandardMaterial3D
static var _ghost_mats := {}


# ---------------------------------------------------------------- tools

static func tool_mesh(id: String) -> ArrayMesh:
	var key := "tool_" + id
	if MeshBuilder.cached(key):
		return MeshBuilder.cached(key)
	var mb := MeshBuilder.new(3)
	match id:
		"axe":
			mb.stick(Vector3(0, -0.05, 0), Vector3(0, 0.62, 0), 0.03, 0.026, WOOD)
			# binding + chipped stone blade
			mb.add(MeshBuilder.cyl(0.04, 0.04, 0.08, 6), Transform3D(Basis(), Vector3(0, 0.52, 0)), TWINE)
			mb.add(MeshBuilder.prism(Vector3(0.22, 0.24, 0.07)), Transform3D(Basis(Vector3.BACK, -PI / 2), Vector3(0.12, 0.52, 0)), STONE, 0.12, 0.02)
		"pickaxe":
			mb.stick(Vector3(0, -0.05, 0), Vector3(0, 0.66, 0), 0.03, 0.026, WOOD)
			mb.add(MeshBuilder.cyl(0.04, 0.04, 0.08, 6), Transform3D(Basis(), Vector3(0, 0.6, 0)), TWINE)
			mb.add(MeshBuilder.cyl(0.05, 0.012, 0.3, 5), Transform3D(Basis(Vector3.BACK, -PI / 2.2), Vector3(0.15, 0.6, 0)), STONE, 0.12, 0.01)
			mb.add(MeshBuilder.cyl(0.05, 0.012, 0.3, 5), Transform3D(Basis(Vector3.BACK, PI / 2.2), Vector3(-0.15, 0.6, 0)), STONE, 0.12, 0.01)
		"sword":
			mb.stick(Vector3(0, -0.05, 0), Vector3(0, 0.16, 0), 0.028, 0.028, WOOD_DARK)
			mb.add(MeshBuilder.box(Vector3(0.26, 0.05, 0.06)), Transform3D(Basis(), Vector3(0, 0.18, 0)), WOOD)
			mb.add(MeshBuilder.box(Vector3(0.09, 0.62, 0.025)), Transform3D(Basis(), Vector3(0, 0.5, 0)), STONE, 0.14, 0.008)
			mb.add(MeshBuilder.prism(Vector3(0.09, 0.12, 0.025)), Transform3D(Basis(), Vector3(0, 0.87, 0)), STONE, 0.1)
	return MeshBuilder.store(key, mb.commit())


static func held_item(id: String) -> Node3D:
	var root := Node3D.new()
	var d := Items.def(id)
	if d.is_empty():
		return root
	match d.kind:
		"tool", "weapon":
			root.add_child(MeshBuilder.mesh_instance(tool_mesh(id)))
		"resource", "food":
			var mi := MeshBuilder.mesh_instance(item_drop_mesh(id))
			mi.scale = Vector3.ONE * 0.6
			mi.position = Vector3(0, 0.08, 0)
			root.add_child(mi)
		"placeable":
			var mi := MeshBuilder.mesh_instance(MeshBuilder.new().add(MeshBuilder.box(Vector3(0.16, 0.16, 0.16)), Transform3D(), WOOD).commit())
			mi.position = Vector3(0, 0.1, 0)
			root.add_child(mi)
	return root


## Small mesh used for items lying on the ground.
static func item_drop_mesh(id: String) -> ArrayMesh:
	var key := "drop_" + id
	if MeshBuilder.cached(key):
		return MeshBuilder.cached(key)
	var mb := MeshBuilder.new(5)
	match id:
		"wood":
			mb.add(MeshBuilder.cyl(0.12, 0.12, 0.6, 6), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, 0.12, 0)), TRUNK)
			mb.add(MeshBuilder.cyl(0.09, 0.09, 0.62, 6), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, 0.12, 0)), WOOD, 0.02)
		"stone":
			mb.add(MeshBuilder.sphere(0.2, 6, 4), Transform3D(Basis().scaled(Vector3(1, 0.75, 1)), Vector3(0, 0.15, 0)), STONE, 0.12, 0.08)
		"raw_beef", "cooked_beef":
			var c := Color(0.78, 0.3, 0.32) if id == "raw_beef" else Color(0.45, 0.25, 0.12)
			mb.add(MeshBuilder.sphere(0.16, 6, 3), Transform3D(Basis().scaled(Vector3(1.3, 0.6, 1)), Vector3(0, 0.1, 0)), c, 0.1, 0.03)
			mb.stick(Vector3(0.18, 0.1, 0), Vector3(0.32, 0.1, 0), 0.035, 0.035, Color(0.95, 0.93, 0.85))
		"raw_chicken", "cooked_chicken":
			var c := Color(0.95, 0.75, 0.7) if id == "raw_chicken" else Color(0.75, 0.48, 0.2)
			mb.add(MeshBuilder.sphere(0.13, 6, 3), Transform3D(Basis().scaled(Vector3(1, 0.8, 1.2)), Vector3(0, 0.12, 0)), c, 0.1, 0.03)
			mb.stick(Vector3(0, 0.12, 0.12), Vector3(0, 0.18, 0.3), 0.03, 0.025, Color(0.95, 0.93, 0.85))
		"iron", "copper", "gold":
			mb.add(MeshBuilder.sphere(0.17, 6, 4), Transform3D(Basis().scaled(Vector3(1.2, 0.8, 1)), Vector3(0, 0.13, 0)), ORE_COLORS[id], 0.12, 0.07)
			mb.add(MeshBuilder.sphere(0.1, 5, 3), Transform3D(Basis(), Vector3(0.14, 0.1, 0.05)), Color(0.34, 0.32, 0.31), 0.1, 0.04)
		"diamond", "emerald", "ruby":
			var gc: Color = ORE_COLORS[id]
			mb.add(MeshBuilder.cyl(0.12, 0.12, 0.2, 6), Transform3D(Basis(), Vector3(0, 0.2, 0)), gc, 0.05)
			mb.add(MeshBuilder.cyl(0.12, 0.0, 0.16, 6), Transform3D(Basis(), Vector3(0, 0.38, 0)), gc.lightened(0.25), 0.05)
			mb.add(MeshBuilder.cyl(0.0, 0.12, 0.12, 6), Transform3D(Basis(), Vector3(0, 0.04, 0)), gc.darkened(0.2), 0.05)
		_:
			return tool_mesh(id) if Items.def(id).kind in ["tool", "weapon"] else _crate_mesh()
	return MeshBuilder.store(key, mb.commit())


static func _crate_mesh() -> ArrayMesh:
	if MeshBuilder.cached("crate"):
		return MeshBuilder.cached("crate")
	var mb := MeshBuilder.new()
	mb.add(MeshBuilder.box(Vector3(0.4, 0.4, 0.4)), Transform3D(Basis(), Vector3(0, 0.2, 0)), WOOD)
	return MeshBuilder.store("crate", mb.commit())


# ---------------------------------------------------------------- nature

const PINE_TRUNK := Color(0.36, 0.23, 0.15)
const PINE_GREENS := [Color(0.13, 0.33, 0.15), Color(0.16, 0.4, 0.17), Color(0.11, 0.28, 0.16)]


## Pine: a tapering trunk with many soft, drooping tiers of needles. Snowy pines get a
## white cap on every tier.
static func tree_mesh(variant: int, snowy: bool = false) -> ArrayMesh:
	var key := "tree_%d_%s" % [variant, str(snowy)]
	if MeshBuilder.cached(key):
		return MeshBuilder.cached(key)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + variant
	var mb := MeshBuilder.new(variant)
	var height := rng.randf_range(5.0, 7.5)
	var lean := Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.1, 0.1))
	mb.stick(Vector3(0, -0.3, 0), Vector3(0, height * 0.8, 0) + lean, 0.24, 0.08, PINE_TRUNK, 10, 0.02)
	var layers := rng.randi_range(6, 8)
	var base := 1.2
	var green: Color = PINE_GREENS[variant % PINE_GREENS.size()]
	for k in layers:
		var t := float(k) / (layers - 1)
		var r := lerpf(1.8, 0.4, pow(t, 0.9)) * rng.randf_range(0.93, 1.07)
		var h := lerpf(1.6, 1.0, t)
		var y := lerpf(base, height - h * 0.8, t)
		var col := green.lightened(t * 0.14)
		var basis := Basis(Vector3.UP, rng.randf() * TAU)
		var at := Vector3(0, y, 0) + lean * (y / height)
		# drooping skirt of needles (wide, slightly concave cone) + darker underside
		mb.add(MeshBuilder.cyl(r, r * 0.12, h * 0.55, 14), Transform3D(basis, at + Vector3(0, h * 0.27, 0)), col, 0.02, r * 0.12)
		mb.add(MeshBuilder.cyl(r * 0.5, 0.0, h * 0.7, 12), Transform3D(basis, at + Vector3(0, h * 0.75, 0)), col.lightened(0.04), 0.02, 0.04)
		mb.add(MeshBuilder.cyl(r * 0.97, r * 0.55, 0.12, 14), Transform3D(basis, at + Vector3(0, 0.02, 0)), col.darkened(0.4), 0.02, r * 0.1)
		if snowy:
			var snow_r := r * 0.82
			mb.add(MeshBuilder.cyl(snow_r, r * 0.1, h * 0.36, 14), Transform3D(basis, at + Vector3(0, h * 0.42, 0)), Color(0.93, 0.95, 1.0), 0.02, snow_r * 0.14)
	if snowy:
		mb.add(MeshBuilder.cyl(0.22, 0.0, 0.5, 10), Transform3D(Basis(), Vector3(0, height + 0.2, 0) + lean), Color(0.95, 0.97, 1.0), 0.02)
	return MeshBuilder.store(key, mb.commit())


const ROCK_GREYS := [Color(0.62, 0.63, 0.67), Color(0.55, 0.56, 0.6), Color(0.7, 0.7, 0.73), Color(0.5, 0.51, 0.55)]


## Grey faceted boulder cluster.
static func rock_mesh(variant: int) -> ArrayMesh:
	var key := "rock_%d" % variant
	if MeshBuilder.cached(key):
		return MeshBuilder.cached(key)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2000 + variant
	var mb := MeshBuilder.new(variant + 40)
	var col: Color = ROCK_GREYS[variant % ROCK_GREYS.size()]
	mb.add(MeshBuilder.sphere(0.85, 9, 5), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1.0, 0.8, 0.85)), Vector3(0, 0.35, 0)), col, 0.06, 0.3)
	for k in rng.randi_range(2, 3):
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.3, 0.5)
		var p := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.65, 0.9)
		mb.add(MeshBuilder.sphere(r, 7, 4), Transform3D(Basis(Vector3.UP, a).scaled(Vector3(1, 0.75, 1)), p + Vector3(0, r * 0.45, 0)), col.darkened(rng.randf_range(0.0, 0.12)), 0.06, r * 0.3)
	return MeshBuilder.store(key, mb.commit())


# ---------------------------------------------------------------- caves and ores

const ORE_COLORS := {
	"iron": Color(0.78, 0.6, 0.48),
	"copper": Color(0.86, 0.47, 0.22),
	"gold": Color(1.0, 0.8, 0.18),
	"diamond": Color(0.62, 0.95, 1.0),
	"emerald": Color(0.12, 0.85, 0.38),
	"ruby": Color(0.95, 0.1, 0.22),
}
const CAVE_ROCK := Color(0.42, 0.38, 0.35)
const CAVE_INSIDE := Color(0.2, 0.18, 0.17)
static var _gem_mats := {}
static var _cave_meshes := {}


## Glowing crystal material (vertex colour + emission) so gems shine in dark caves.
static func gem_material(type: String) -> StandardMaterial3D:
	if not _gem_mats.has(type):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.15
		m.metallic_specular = 0.9
		m.emission_enabled = true
		m.emission = ORE_COLORS.get(type, Color.WHITE)
		m.emission_energy_multiplier = 0.9
		_gem_mats[type] = m
	return _gem_mats[type]


## Ore vein: a dark rock with chunks of metal, or a rock crowned with crystals (gems).
## Returns a Node3D with one or two mesh instances.
static func ore_node(type: String, variant: int) -> Node3D:
	var root := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3000 + variant * 13 + type.hash() % 1000
	var base := MeshBuilder.new(variant + 120)
	var rock := Color(0.34, 0.32, 0.31)
	base.add(MeshBuilder.sphere(0.7, 8, 5), Transform3D(Basis().scaled(Vector3(1.0, 0.75, 0.9)), Vector3(0, 0.3, 0)), rock, 0.06, 0.22)
	var col: Color = ORE_COLORS[type]
	if type in Items.GEMS:
		root.add_child(MeshBuilder.mesh_instance(base.commit()))
		var cb := MeshBuilder.new(variant + 130)
		for k in rng.randi_range(4, 6):
			var a := rng.randf() * TAU
			var tilt := rng.randf_range(0.15, 0.6)
			var dir := (Vector3(cos(a) * sin(tilt), cos(tilt), sin(a) * sin(tilt))).normalized()
			var len := rng.randf_range(0.45, 0.9)
			var w := rng.randf_range(0.08, 0.14)
			var start := Vector3(cos(a) * 0.25, 0.5, sin(a) * 0.25)
			var xf := MeshBuilder.between(start, start + dir * len)
			cb.add(MeshBuilder.cyl(w, w, len * 0.8, 6), xf.translated_local(Vector3(0, -len * 0.1, 0)), col, 0.08)
			cb.add(MeshBuilder.cyl(w, 0.0, len * 0.3, 6), xf.translated_local(Vector3(0, len * 0.45, 0)), col.lightened(0.25), 0.05)
		var gems := MeshBuilder.mesh_instance(cb.commit(), false)
		gems.material_override = gem_material(type)
		root.add_child(gems)
		var glow := OmniLight3D.new()
		glow.light_color = col
		glow.light_energy = 0.7
		glow.omni_range = 3.5
		glow.position = Vector3(0, 0.9, 0)
		root.add_child(glow)
	else:
		for k in rng.randi_range(6, 9):
			var a := rng.randf() * TAU
			var up := rng.randf_range(0.1, 0.9)
			var p := Vector3(cos(a) * 0.62 * (1.0 - up * 0.4), 0.3 + up * 0.45, sin(a) * 0.55 * (1.0 - up * 0.4))
			var sz := rng.randf_range(0.12, 0.2)
			base.add(MeshBuilder.sphere(sz, 5, 3), Transform3D(Basis(Vector3(rng.randf(), rng.randf(), rng.randf()).normalized(), rng.randf() * TAU), p), col, 0.12, sz * 0.4)
			if type == "copper" and k % 3 == 0:
				base.add(MeshBuilder.sphere(sz * 0.6, 5, 3), Transform3D(Basis(), p + Vector3(0, sz * 0.6, 0)), Color(0.3, 0.65, 0.55), 0.1)
		root.add_child(MeshBuilder.mesh_instance(base.commit()))
	return root


static func _dome_point(theta: float, phi: float, r: float, h: float, s: int) -> Vector3:
	# periodic bumps so the dome looks like rough rock (and the seam at theta = TAU matches)
	var w := 1.0 + sin(theta * 3.0 + s) * 0.06 + sin(theta * 7.0 + phi * 3.0 + s * 2) * 0.04 + sin(phi * 5.0 + s) * 0.03
	return Vector3(sin(theta) * cos(phi) * r * w, sin(phi) * h * (1.0 + sin(theta * 4.0 + s) * 0.05), cos(theta) * cos(phi) * r * w)


## One dome shell. inward = faces point inside (the cave interior).
static func _cave_shell(r: float, h: float, s: int, inward: bool, base_col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 56
	var rings := 16
	var door := WorldGen.CAVE_DOOR
	# ring -1 = a vertical skirt that reaches below the ground
	for ring in range(-1, rings):
		var p0 := ring * (PI / 2.0) / rings
		var p1 := (ring + 1) * (PI / 2.0) / rings
		for k in segs:
			var t0 := k * TAU / segs
			var t1 := (k + 1) * TAU / segs
			var mid := wrapf((t0 + t1) * 0.5 - PI, -PI, PI)
			var a := _dome_point(t0, maxf(p0, 0.0), r, h, s)
			var b := _dome_point(t1, maxf(p0, 0.0), r, h, s)
			var c := _dome_point(t1, p1, r, h, s)
			var d := _dome_point(t0, p1, r, h, s)
			if ring < 0:
				a.y = -3.5
				b.y = -3.5
			# entrance: an opening facing -Z
			if absf(mid) < door and minf(a.y, d.y) < WorldGen.CAVE_DOOR_HEIGHT * h / WorldGen.CAVE_HEIGHT:
				continue
			var ys := (a.y + c.y) * 0.5
			var col := base_col.lerp(base_col.darkened(0.25), 0.5 + 0.5 * sin(t0 * 5.0 + p0 * 7.0 + s))
			if not inward and ys > h * 0.75:
				col = col.lerp(Color(0.3, 0.45, 0.2), smoothstep(h * 0.75, h * 0.95, ys) * 0.7) # mossy top
			var tris := [a, b, c, a, c, d] if inward else [a, c, b, a, d, c]
			for v in tris:
				st.set_color(col)
				st.add_vertex(v)
	st.generate_normals()
	var m := st.commit()
	m.surface_set_material(0, MeshBuilder.material())
	return m


## A rock dome with an entrance (faces local -Z) and a dark inside.
static func cave(seed_v: int) -> StaticBody3D:
	var root := StaticBody3D.new()
	root.set_meta("kind", "cave")
	var s := seed_v % 997
	var r := WorldGen.CAVE_RADIUS
	var h := WorldGen.CAVE_HEIGHT
	var key := s % 6
	if not _cave_meshes.has(key):
		var outer := _cave_shell(r, h, key, false, CAVE_ROCK)
		var inner := _cave_shell(r - 0.45, h - 0.45, key, true, CAVE_INSIDE)
		# boulders framing the entrance and hiding the seam with the ground
		var mb := MeshBuilder.new(key + 500)
		var rng := RandomNumberGenerator.new()
		rng.seed = 900 + key
		for k in 16:
			var t := k * TAU / 16.0 + rng.randf_range(-0.1, 0.1)
			if absf(wrapf(t - PI, -PI, PI)) < WorldGen.CAVE_DOOR + 0.05:
				continue
			var rad := rng.randf_range(0.7, 1.3)
			mb.add(MeshBuilder.sphere(rad, 7, 4), Transform3D(Basis().scaled(Vector3(1.2, 0.7, 1.0)), Vector3(sin(t) * (r + 0.2), rad * 0.2, cos(t) * (r + 0.2))), CAVE_ROCK.darkened(rng.randf_range(0.0, 0.2)), 0.06, rad * 0.3)
		# rocks framing the entrance: up both sides and along its top edge
		var top_phi := asin(clampf(WorldGen.CAVE_DOOR_HEIGHT / h, 0.0, 1.0))
		for side in [-1, 1]:
			var t: float = PI + side * (WorldGen.CAVE_DOOR + 0.04)
			for k in 4:
				var ph := top_phi * k / 3.0
				var at := _dome_point(t, ph, r - 0.2, h - 0.2, key)
				var rr := 0.75 - k * 0.07
				mb.add(MeshBuilder.sphere(rr, 7, 4), Transform3D(Basis(Vector3.UP, t), at), CAVE_ROCK.darkened(0.05 * k), 0.06, rr * 0.3)
		for k in 6:
			var t: float = PI - WorldGen.CAVE_DOOR + (2.0 * WorldGen.CAVE_DOOR) * k / 5.0
			var at := _dome_point(t, top_phi, r - 0.2, h - 0.2, key)
			mb.add(MeshBuilder.sphere(0.6, 7, 4), Transform3D(Basis(Vector3.UP, t), at + Vector3(0, 0.25, 0)), CAVE_ROCK.darkened(0.08), 0.06, 0.2)
		var rocks := mb.commit()
		# collision shapes are built once per variant and shared by every cave
		var shapes: Array = []
		for m in [outer, inner]:
			var shape: ConcavePolygonShape3D = m.create_trimesh_shape()
			shape.backface_collision = true
			shapes.append(shape)
		shapes.append(rocks.create_trimesh_shape())
		_cave_meshes[key] = [outer, inner, rocks, shapes]
	var meshes: Array = _cave_meshes[key]
	var outer_mi := MeshBuilder.mesh_instance(meshes[0])
	root.add_child(outer_mi)
	root.add_child(MeshBuilder.mesh_instance(meshes[1]))
	root.add_child(MeshBuilder.mesh_instance(meshes[2]))
	# walls: the outer shell stops you outside, the inner one inside, plus the door rocks
	for shape in meshes[3]:
		var cs := CollisionShape3D.new()
		cs.shape = shape
		root.add_child(cs)
	# a dim warm glow so the ores can be found
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.75, 0.5)
	light.light_energy = 0.5
	light.omni_range = r
	light.position = Vector3(0, h * 0.6, 0)
	root.add_child(light)
	return root


static func small_rock_mesh(variant: int) -> ArrayMesh:
	var key := "small_rock_%d" % variant
	if MeshBuilder.cached(key):
		return MeshBuilder.cached(key)
	var col: Color = [Color(0.66, 0.66, 0.7), Color(0.56, 0.56, 0.6), Color(0.61, 0.6, 0.62)][variant % 3]
	var mb := MeshBuilder.new(variant + 90)
	mb.add(MeshBuilder.sphere(0.24, 7, 4), Transform3D(Basis().scaled(Vector3(1.15, 0.7, 1)), Vector3(0, 0.09, 0)), col, 0.06, 0.07)
	return MeshBuilder.store(key, mb.commit())


## A fallen branch with a small twig, lying on the ground.
static func stick_mesh(variant: int) -> ArrayMesh:
	var key := "stick_%d" % variant
	if MeshBuilder.cached(key):
		return MeshBuilder.cached(key)
	var mb := MeshBuilder.new(variant + 120)
	var bend := 0.08 * (variant - 1)
	var mid := Vector3(0.05, 0.08, bend)
	mb.stick(Vector3(-0.45, 0.05, 0), mid, 0.05, 0.045, TRUNK, 6)
	mb.stick(mid, Vector3(0.5, 0.06, -bend), 0.045, 0.025, TRUNK, 6)
	mb.stick(mid, Vector3(0.24, 0.16, 0.22 if variant != 1 else -0.22), 0.028, 0.015, TRUNK, 5)
	return MeshBuilder.store(key, mb.commit())


static func cloud_mesh(variant: int) -> ArrayMesh:
	var key := "cloud_%d" % variant
	if MeshBuilder.cached(key):
		return MeshBuilder.cached(key)
	var rng := RandomNumberGenerator.new()
	rng.seed = 500 + variant
	var mb := MeshBuilder.new(variant + 300)
	for k in rng.randi_range(3, 5):
		var r := rng.randf_range(2.5, 4.5)
		mb.add(MeshBuilder.sphere(r, 12, 6), Transform3D(Basis().scaled(Vector3(1.4, 0.55, 1)), Vector3(k * 3.6 - 6, rng.randf() * 0.8, rng.randf_range(-1.5, 1.5))), Color(0.97, 0.98, 1.0), 0.0, r * 0.12)
	return MeshBuilder.store(key, mb.commit())


static func _add_box_col(body: Node3D, size: Vector3, pos: Vector3, rot: Basis = Basis()) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.transform = Transform3D(rot, pos)
	body.add_child(cs)


# ---------------------------------------------------------------- buildings

static func house() -> StaticBody3D:
	var root := StaticBody3D.new()
	var mb := MeshBuilder.new(11)
	var w := 4.0 # outer size
	var d := 4.0
	var log_r := 0.17
	var rows := 7
	var wall_h := rows * log_r * 2.0
	var door_w := 1.1
	var door_h := 1.9
	for row in rows:
		var y := log_r + row * log_r * 2.0
		var col := WOOD if row % 2 == 0 else WOOD.darkened(0.08)
		# back (+z) and side walls
		mb.add(MeshBuilder.cyl(log_r, log_r, w + 0.5, 6), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, y, d / 2)), col)
		var side_y := y + log_r # sides offset half a log (notched corners)
		if row < rows - 1:
			var has_window := row >= 2 and row <= 4
			for sx in [-w / 2, w / 2]:
				if has_window:
					mb.add(MeshBuilder.cyl(log_r, log_r, 1.3, 6), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(sx, side_y, -d / 2 + 0.65)), col)
					mb.add(MeshBuilder.cyl(log_r, log_r, 1.3, 6), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(sx, side_y, d / 2 - 0.65)), col)
				else:
					mb.add(MeshBuilder.cyl(log_r, log_r, d + 0.5, 6), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(sx, side_y, 0)), col)
		# front (-z) with door gap
		if y + log_r <= door_h:
			var seg := (w + 0.5 - door_w) / 2.0
			for sx in [-1, 1]:
				mb.add(MeshBuilder.cyl(log_r, log_r, seg, 6), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(sx * (door_w / 2 + seg / 2), y, -d / 2)), col)
		else:
			mb.add(MeshBuilder.cyl(log_r, log_r, w + 0.5, 6), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, y, -d / 2)), col)
	# stone foundation that reaches down into the ground (hides gaps on slopes)
	mb.add(MeshBuilder.box(Vector3(w + 0.7, 1.4, d + 0.7)), Transform3D(Basis(), Vector3(0, -0.62, 0)), STONE_DARK, 0.1, 0.05)
	mb.add(MeshBuilder.box(Vector3(w + 0.2, 0.06, d + 0.2)), Transform3D(Basis(), Vector3(0, 0.08, 0)), WOOD_DARK, 0.05)
	# windows (dark glass + frame)
	for sx in [-w / 2, w / 2]:
		mb.add(MeshBuilder.box(Vector3(0.12, 0.9, 1.3)), Transform3D(Basis(), Vector3(sx, 1.4, 0)), Color(0.2, 0.25, 0.3), 0.02)
		mb.add(MeshBuilder.box(Vector3(0.16, 0.08, 1.4)), Transform3D(Basis(), Vector3(sx, 1.4, 0)), WOOD_DARK)
		mb.add(MeshBuilder.box(Vector3(0.16, 0.95, 0.08)), Transform3D(Basis(), Vector3(sx, 1.4, 0)), WOOD_DARK)
	# door
	mb.add(MeshBuilder.box(Vector3(door_w - 0.1, door_h - 0.05, 0.08)), Transform3D(Basis(Vector3.UP, 1.2), Vector3(-door_w / 2 + 0.05 + 0.18, door_h / 2, -d / 2 - 0.45)), WOOD_DARK)
	# gables
	var roof_h := 1.7
	for sz in [-d / 2, d / 2]:
		mb.add(MeshBuilder.prism(Vector3(w + 0.3, roof_h, 0.3)), Transform3D(Basis(), Vector3(0, wall_h + roof_h / 2, sz)), WOOD.darkened(0.05))
	# roof planes with shingle rows
	var slope := atan2(roof_h, w / 2 + 0.4)
	var plane_len := sqrt(pow(w / 2 + 0.6, 2) + roof_h * roof_h)
	for sx in [-1, 1]:
		var basis := Basis(Vector3.BACK, -sx * slope)
		var center := Vector3(sx * (w / 4 + 0.15), wall_h + roof_h / 2 + 0.1, 0)
		mb.add(MeshBuilder.box(Vector3(plane_len, 0.14, d + 0.9)), Transform3D(basis, center), ROOF)
		for k in 5:
			var off := Vector3((float(k) / 4.0 - 0.5) * plane_len * 0.9, 0.09, 0)
			mb.add(MeshBuilder.box(Vector3(0.08, 0.05, d + 0.9)), Transform3D(basis, center + basis * off), ROOF.darkened(0.25), 0.04)
	mb.add(MeshBuilder.cyl(0.12, 0.12, d + 0.95, 6), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, wall_h + roof_h + 0.12, 0)), ROOF.darkened(0.2))
	root.add_child(MeshBuilder.mesh_instance(mb.commit()))
	# collision: back, sides, front pieces around door, roof
	_add_box_col(root, Vector3(w + 0.4, wall_h, 0.36), Vector3(0, wall_h / 2, d / 2))
	_add_box_col(root, Vector3(0.36, wall_h, d + 0.4), Vector3(-w / 2, wall_h / 2, 0))
	_add_box_col(root, Vector3(0.36, wall_h, d + 0.4), Vector3(w / 2, wall_h / 2, 0))
	var seg_w := (w + 0.4 - door_w) / 2.0
	_add_box_col(root, Vector3(seg_w, wall_h, 0.36), Vector3(-(door_w / 2 + seg_w / 2), wall_h / 2, -d / 2))
	_add_box_col(root, Vector3(seg_w, wall_h, 0.36), Vector3(door_w / 2 + seg_w / 2, wall_h / 2, -d / 2))
	_add_box_col(root, Vector3(door_w, wall_h - door_h, 0.36), Vector3(0, door_h + (wall_h - door_h) / 2, -d / 2))
	_add_box_col(root, Vector3(w + 0.6, 0.4, d + 0.6), Vector3(0, wall_h + 0.5, 0))
	return root


static func workbench() -> StaticBody3D:
	var root := StaticBody3D.new()
	var mb := MeshBuilder.new(21)
	mb.add(MeshBuilder.box(Vector3(1.8, 0.14, 0.9)), Transform3D(Basis(), Vector3(0, 0.9, 0)), WOOD)
	for p in [Vector3(-0.78, 0.42, -0.36), Vector3(0.78, 0.42, -0.36), Vector3(-0.78, 0.42, 0.36), Vector3(0.78, 0.42, 0.36)]:
		mb.add(MeshBuilder.box(Vector3(0.12, 0.84, 0.12)), Transform3D(Basis(), p), WOOD_DARK)
	mb.add(MeshBuilder.box(Vector3(1.6, 0.08, 0.7)), Transform3D(Basis(), Vector3(0, 0.3, 0)), WOOD_DARK)
	# stone anvil
	mb.add(MeshBuilder.box(Vector3(0.5, 0.24, 0.4)), Transform3D(Basis(), Vector3(0.4, 1.09, 0)), STONE, 0.1, 0.04)
	mb.add(MeshBuilder.box(Vector3(0.7, 0.12, 0.34)), Transform3D(Basis(), Vector3(0.45, 1.25, 0)), STONE_DARK, 0.1, 0.03)
	# hammer + a pile of stones
	mb.stick(Vector3(-0.5, 0.99, 0.1), Vector3(-0.1, 0.99, -0.15), 0.025, 0.025, WOOD_DARK)
	mb.add(MeshBuilder.box(Vector3(0.1, 0.1, 0.2)), Transform3D(Basis(Vector3.UP, 0.56), Vector3(-0.12, 1.0, -0.15)), STONE_DARK)
	for k in 4:
		mb.add(MeshBuilder.sphere(0.13, 5, 3), Transform3D(Basis(), Vector3(-0.6 + k * 0.12, 0.42, 0.05 * k)), STONE, 0.12, 0.08)
	root.add_child(MeshBuilder.mesh_instance(mb.commit()))
	_add_box_col(root, Vector3(1.8, 1.1, 0.9), Vector3(0, 0.55, 0))
	return root


static func flame_material() -> StandardMaterial3D:
	if _flame_mat == null:
		_flame_mat = StandardMaterial3D.new()
		_flame_mat.vertex_color_use_as_albedo = true
		_flame_mat.vertex_color_is_srgb = true
		_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flame_mat.emission_enabled = true
		_flame_mat.emission = Color(1.0, 0.45, 0.1)
		_flame_mat.emission_energy_multiplier = 0.6
	return _flame_mat


static func campfire() -> StaticBody3D:
	var root := StaticBody3D.new()
	var mb := MeshBuilder.new(31)
	for k in 5:
		var a := k * TAU / 5.0
		var out := Vector3(cos(a), 0, sin(a))
		mb.stick(out * 0.55 + Vector3(0, 0.08, 0), Vector3(0, 0.35, 0) - out * 0.05, 0.08, 0.07, Color(0.22, 0.16, 0.14), 6)
	for k in 9:
		var a := k * TAU / 9.0
		mb.add(MeshBuilder.sphere(0.14, 5, 3), Transform3D(Basis(), Vector3(cos(a), 0.05, sin(a)) * 0.75), STONE_DARK, 0.15, 0.08)
	root.add_child(MeshBuilder.mesh_instance(mb.commit()))
	# flames
	var flames := Node3D.new()
	flames.name = "Flames"
	var fb := MeshBuilder.new(32)
	var cols := [Color(1, 0.85, 0.1), Color(1, 0.55, 0.05), Color(1, 0.3, 0.05)]
	for k in 7:
		var a := k * TAU / 7.0
		var r := 0.12 if k % 2 == 0 else 0.22
		var h := 0.9 - r * 1.5
		fb.add(MeshBuilder.cyl(0.13, 0.0, h, 4), Transform3D(Basis(Vector3(cos(a), 0, sin(a)).cross(Vector3.UP).normalized(), 0.2), Vector3(cos(a) * r, 0.3 + h / 2, sin(a) * r)), cols[k % 3], 0.05)
	fb.add(MeshBuilder.cyl(0.18, 0.0, 1.0, 4), Transform3D(Basis(), Vector3(0, 0.75, 0)), cols[0], 0.05)
	var fm := fb.commit()
	fm.surface_set_material(0, flame_material())
	var fmi := MeshBuilder.mesh_instance(fm, false)
	flames.add_child(fmi)
	root.add_child(flames)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = Color(1, 0.6, 0.25)
	light.light_energy = 2.0
	light.omni_range = 7.0
	light.position = Vector3(0, 0.9, 0)
	root.add_child(light)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.8
	sh.height = 0.5
	cs.shape = sh
	cs.position = Vector3(0, 0.25, 0)
	root.add_child(cs)
	return root


static func building(type: String) -> StaticBody3D:
	match type:
		"house":
			return house()
		"workbench":
			return workbench()
		"campfire":
			return campfire()
	return StaticBody3D.new()


static func ghost_material(ok: bool) -> StandardMaterial3D:
	if not _ghost_mats.has(ok):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.3, 1, 0.4, 0.35) if ok else Color(1, 0.25, 0.2, 0.35)
		_ghost_mats[ok] = m
	return _ghost_mats[ok]


# ---------------------------------------------------------------- animals

## Returns {root, legs:Array[Node3D], head:Node3D}
static func cow() -> Dictionary:
	var root := Node3D.new()
	var white := Color(0.96, 0.95, 0.92)
	var black := Color(0.13, 0.12, 0.12)
	var mb := MeshBuilder.new(51)
	mb.add(MeshBuilder.box(Vector3(0.8, 0.7, 1.45)), Transform3D(Basis(), Vector3(0, 1.05, 0)), white, 0.05)
	mb.add(MeshBuilder.box(Vector3(0.82, 0.4, 0.5)), Transform3D(Basis(), Vector3(0, 1.15, 0.2)), black, 0.05)
	mb.add(MeshBuilder.box(Vector3(0.6, 0.3, 0.4)), Transform3D(Basis(), Vector3(0.12, 1.25, -0.45)), black, 0.05)
	mb.add(MeshBuilder.box(Vector3(0.4, 0.15, 0.3)), Transform3D(Basis(), Vector3(0, 0.66, 0.25)), Color(0.95, 0.7, 0.7))
	mb.stick(Vector3(0, 1.3, 0.72), Vector3(0, 0.75, 0.82), 0.03, 0.03, white)
	mb.add(MeshBuilder.box(Vector3(0.08, 0.15, 0.08)), Transform3D(Basis(), Vector3(0, 0.7, 0.83)), black)
	root.add_child(MeshBuilder.mesh_instance(mb.commit()))
	var head := Node3D.new()
	head.position = Vector3(0, 1.3, -0.72)
	var hb := MeshBuilder.new(52)
	hb.add(MeshBuilder.box(Vector3(0.48, 0.45, 0.5)), Transform3D(Basis(), Vector3(0, 0, -0.2)), white, 0.05)
	hb.add(MeshBuilder.box(Vector3(0.5, 0.22, 0.2)), Transform3D(Basis(), Vector3(0, -0.12, -0.5)), Color(0.93, 0.68, 0.68))
	hb.add(MeshBuilder.box(Vector3(0.06, 0.06, 0.02)), Transform3D(Basis(), Vector3(0.15, 0.08, -0.46)), black)
	hb.add(MeshBuilder.box(Vector3(0.06, 0.06, 0.02)), Transform3D(Basis(), Vector3(-0.15, 0.08, -0.46)), black)
	for sx in [-1, 1]:
		hb.stick(Vector3(sx * 0.2, 0.2, -0.15), Vector3(sx * 0.34, 0.34, -0.15), 0.04, 0.02, CREAM)
		hb.add(MeshBuilder.box(Vector3(0.18, 0.08, 0.1)), Transform3D(Basis(), Vector3(sx * 0.32, 0.12, -0.05)), black)
	head.add_child(MeshBuilder.mesh_instance(hb.commit()))
	root.add_child(head)
	var legs: Array = []
	var leg_mesh := MeshBuilder.new(53).add(MeshBuilder.box(Vector3(0.16, 0.75, 0.16)), Transform3D(Basis(), Vector3(0, -0.375, 0)), white).add(MeshBuilder.box(Vector3(0.17, 0.12, 0.17)), Transform3D(Basis(), Vector3(0, -0.7, 0)), black).commit()
	for p in [Vector3(-0.28, 0.75, -0.5), Vector3(0.28, 0.75, -0.5), Vector3(-0.28, 0.75, 0.5), Vector3(0.28, 0.75, 0.5)]:
		var leg := Node3D.new()
		leg.position = p
		leg.add_child(MeshBuilder.mesh_instance(leg_mesh))
		root.add_child(leg)
		legs.append(leg)
	return {"root": root, "legs": legs, "head": head}


static func chicken() -> Dictionary:
	var root := Node3D.new()
	var white := Color(0.98, 0.97, 0.94)
	var mb := MeshBuilder.new(61)
	mb.add(MeshBuilder.box(Vector3(0.32, 0.3, 0.42)), Transform3D(Basis(), Vector3(0, 0.42, 0)), white, 0.05)
	mb.add(MeshBuilder.box(Vector3(0.26, 0.22, 0.1)), Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0, 0.55, 0.22)), white.darkened(0.05))
	for sx in [-1, 1]:
		mb.add(MeshBuilder.box(Vector3(0.05, 0.2, 0.3)), Transform3D(Basis(), Vector3(sx * 0.18, 0.44, 0.02)), white.darkened(0.08))
	root.add_child(MeshBuilder.mesh_instance(mb.commit()))
	var head := Node3D.new()
	head.position = Vector3(0, 0.6, -0.18)
	var hb := MeshBuilder.new(62)
	hb.add(MeshBuilder.box(Vector3(0.18, 0.24, 0.18)), Transform3D(Basis(), Vector3(0, 0.08, -0.04)), white, 0.05)
	hb.add(MeshBuilder.box(Vector3(0.08, 0.06, 0.1)), Transform3D(Basis(), Vector3(0, 0.08, -0.18)), Color(1, 0.72, 0.1))
	hb.add(MeshBuilder.box(Vector3(0.06, 0.08, 0.05)), Transform3D(Basis(), Vector3(0, 0.0, -0.15)), Color(0.85, 0.1, 0.1))
	hb.add(MeshBuilder.box(Vector3(0.05, 0.08, 0.14)), Transform3D(Basis(), Vector3(0, 0.24, -0.04)), Color(0.85, 0.1, 0.1))
	hb.add(MeshBuilder.box(Vector3(0.19, 0.03, 0.03)), Transform3D(Basis(), Vector3(0, 0.13, -0.09)), Color(0.05, 0.05, 0.05))
	head.add_child(MeshBuilder.mesh_instance(hb.commit()))
	root.add_child(head)
	var legs: Array = []
	var leg_mesh := MeshBuilder.new(63).stick(Vector3.ZERO, Vector3(0, -0.27, 0), 0.02, 0.02, Color(1, 0.65, 0.1)).add(MeshBuilder.box(Vector3(0.1, 0.02, 0.12)), Transform3D(Basis(), Vector3(0, -0.27, -0.03)), Color(1, 0.65, 0.1)).commit()
	for p in [Vector3(-0.08, 0.28, 0.02), Vector3(0.08, 0.28, 0.02)]:
		var leg := Node3D.new()
		leg.position = p
		leg.add_child(MeshBuilder.mesh_instance(leg_mesh))
		root.add_child(leg)
		legs.append(leg)
	return {"root": root, "legs": legs, "head": head}


static var _eye_mat: StandardMaterial3D


## Night enemy: a small dark, thorny bush with glowing eyes on two twig legs.
static func shadow_bush() -> Dictionary:
	var root := Node3D.new()
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	var mb := MeshBuilder.new(666)
	var leaf := [Color(0.07, 0.1, 0.07), Color(0.1, 0.12, 0.09), Color(0.05, 0.06, 0.09)]
	var blobs := [[Vector3(0, 0.55, 0), 0.42], [Vector3(0.28, 0.5, 0.1), 0.3], [Vector3(-0.27, 0.52, 0.05), 0.32], [Vector3(0.05, 0.8, 0.08), 0.28], [Vector3(0, 0.45, 0.25), 0.3]]
	for k in blobs.size():
		mb.add(MeshBuilder.sphere(blobs[k][1], 6, 4), Transform3D(Basis(), blobs[k][0]), leaf[k % 3], 0.18, blobs[k][1] * 0.45)
	# thorns
	for k in 11:
		var a := k * TAU / 11.0
		var up := 0.35 + (k % 3) * 0.25
		var dir := Vector3(cos(a), up, sin(a)).normalized()
		var base := Vector3(0, 0.58, 0) + dir * 0.32
		mb.stick(base, base + dir * 0.22, 0.035, 0.0, Color(0.04, 0.04, 0.03), 4, 0.05)
	body.add_child(MeshBuilder.mesh_instance(mb.commit()))
	# glowing eyes + jagged mouth
	if _eye_mat == null:
		_eye_mat = StandardMaterial3D.new()
		_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_eye_mat.albedo_color = Color(1.0, 0.35, 0.08)
		_eye_mat.emission_enabled = true
		_eye_mat.emission = Color(1.0, 0.3, 0.05)
		_eye_mat.emission_energy_multiplier = 3.0
	var eb := MeshBuilder.new(667)
	for sx in [-1, 1]:
		eb.add(MeshBuilder.sphere(0.06, 6, 3, 0.08), Transform3D(Basis(Vector3.FORWARD, sx * 0.35), Vector3(sx * 0.13, 0.66, -0.38)), Color.WHITE, 0.0)
	for k in 4:
		eb.add(MeshBuilder.prism(Vector3(0.06, 0.06, 0.02)), Transform3D(Basis(Vector3.FORWARD, PI), Vector3(-0.09 + k * 0.06, 0.5, -0.41)), Color.WHITE, 0.0)
	var eyes := MeshBuilder.mesh_instance(eb.commit(), false)
	eyes.material_override = _eye_mat
	body.add_child(eyes)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1, 0.35, 0.1)
	glow.light_energy = 0.6
	glow.omni_range = 2.0
	glow.position = Vector3(0, 0.65, -0.6)
	body.add_child(glow)
	var legs: Array = []
	var leg_mesh := MeshBuilder.new(668).stick(Vector3.ZERO, Vector3(0, -0.28, -0.05), 0.04, 0.03, Color(0.06, 0.05, 0.04)).stick(Vector3(0, -0.28, -0.05), Vector3(0, -0.3, -0.16), 0.03, 0.02, Color(0.06, 0.05, 0.04)).commit()
	for p in [Vector3(-0.14, 0.3, 0), Vector3(0.14, 0.3, 0)]:
		var leg := Node3D.new()
		leg.position = p
		leg.add_child(MeshBuilder.mesh_instance(leg_mesh))
		root.add_child(leg)
		legs.append(leg)
	return {"root": root, "legs": legs, "head": body}
