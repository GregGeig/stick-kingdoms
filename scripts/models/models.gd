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

## Colours of tool heads and blades made from ore.
const MATERIAL_COLORS := {
	"copper": Color(0.86, 0.47, 0.26), "iron": Color(0.84, 0.87, 0.92), "gold": Color(1.0, 0.8, 0.2),
	"emerald": Color(0.15, 0.8, 0.4), "diamond": Color(0.55, 0.92, 1.0),
}


static func tool_mesh(id: String) -> ArrayMesh:
	var key := "tool_" + id
	if MeshBuilder.cached(key):
		return MeshBuilder.cached(key)
	var mb := MeshBuilder.new(3)
	var head: Color = MATERIAL_COLORS.get(Items.def(id).get("mat", ""), STONE)
	var kind := Items.base(id)
	match Items.shape_name(id):
		"longsword", "katana", "ottoman":
			kind = Items.shape_name(id)
	match kind:
		"longsword":
			mb.stick(Vector3(0, -0.16, 0), Vector3(0, 0.18, 0), 0.028, 0.03, WOOD_DARK)
			mb.add(MeshBuilder.sphere(0.05, 6, 4), Transform3D(Basis(), Vector3(0, -0.19, 0)), head, 0.08)
			mb.add(MeshBuilder.box(Vector3(0.4, 0.05, 0.06)), Transform3D(Basis(), Vector3(0, 0.2, 0)), head.darkened(0.25))
			mb.add(MeshBuilder.box(Vector3(0.1, 0.95, 0.028)), Transform3D(Basis(), Vector3(0, 0.69, 0)), head, 0.1, 0.004)
			mb.add(MeshBuilder.box(Vector3(0.03, 0.8, 0.036)), Transform3D(Basis(), Vector3(0, 0.62, 0)), head.darkened(0.3), 0.04)
			mb.add(MeshBuilder.prism(Vector3(0.1, 0.17, 0.028)), Transform3D(Basis(), Vector3(0, 1.25, 0)), head, 0.1)
		"katana":
			var wrap := Color(0.16, 0.14, 0.2)
			mb.stick(Vector3(0, -0.14, 0), Vector3(0, 0.18, 0), 0.027, 0.027, wrap, 6)
			for k in 4:
				mb.add(MeshBuilder.box(Vector3(0.03, 0.03, 0.06)), Transform3D(Basis(Vector3.BACK, PI / 4), Vector3(0, -0.08 + k * 0.07, 0)), Color(0.75, 0.7, 0.6))
			mb.add(MeshBuilder.cyl(0.085, 0.085, 0.022, 10), Transform3D(Basis(), Vector3(0, 0.19, 0)), Color(0.8, 0.62, 0.2))
			_curved_blade(mb, head, 0.95, 0.055, 0.05, -0.13)
		"ottoman":
			mb.stick(Vector3(0, 0.0, 0), Vector3(0, 0.18, 0), 0.028, 0.026, WOOD_DARK)
			mb.stick(Vector3(0, 0.0, 0), Vector3(0.07, -0.1, 0), 0.028, 0.036, WOOD_DARK)
			mb.add(MeshBuilder.box(Vector3(0.28, 0.035, 0.05)), Transform3D(Basis(), Vector3(0, 0.19, 0)), Color(0.92, 0.72, 0.22))
			mb.add(MeshBuilder.box(Vector3(0.045, 0.13, 0.055)), Transform3D(Basis(), Vector3(0, 0.2, 0)), Color(0.92, 0.72, 0.22))
			_curved_blade(mb, head, 0.85, 0.06, 0.115, -0.32)
		"axe":
			mb.stick(Vector3(0, -0.05, 0), Vector3(0, 0.62, 0), 0.03, 0.026, WOOD)
			# binding + chipped stone blade
			mb.add(MeshBuilder.cyl(0.04, 0.04, 0.08, 6), Transform3D(Basis(), Vector3(0, 0.52, 0)), TWINE)
			mb.add(MeshBuilder.prism(Vector3(0.22, 0.24, 0.07)), Transform3D(Basis(Vector3.BACK, -PI / 2), Vector3(0.12, 0.52, 0)), head, 0.12, 0.02)
		"pickaxe":
			mb.stick(Vector3(0, -0.05, 0), Vector3(0, 0.66, 0), 0.03, 0.026, WOOD)
			mb.add(MeshBuilder.cyl(0.04, 0.04, 0.08, 6), Transform3D(Basis(), Vector3(0, 0.6, 0)), TWINE)
			mb.add(MeshBuilder.cyl(0.05, 0.012, 0.3, 5), Transform3D(Basis(Vector3.BACK, -PI / 2.2), Vector3(0.15, 0.6, 0)), head, 0.12, 0.01)
			mb.add(MeshBuilder.cyl(0.05, 0.012, 0.3, 5), Transform3D(Basis(Vector3.BACK, PI / 2.2), Vector3(-0.15, 0.6, 0)), head, 0.12, 0.01)
		"sword":
			mb.stick(Vector3(0, -0.05, 0), Vector3(0, 0.16, 0), 0.028, 0.028, WOOD_DARK)
			mb.add(MeshBuilder.box(Vector3(0.26, 0.05, 0.06)), Transform3D(Basis(), Vector3(0, 0.18, 0)), WOOD)
			mb.add(MeshBuilder.box(Vector3(0.09, 0.62, 0.025)), Transform3D(Basis(), Vector3(0, 0.5, 0)), head, 0.14, 0.008)
			mb.add(MeshBuilder.prism(Vector3(0.09, 0.12, 0.025)), Transform3D(Basis(), Vector3(0, 0.87, 0)), head, 0.1)
	return MeshBuilder.store(key, mb.commit())


## Blade that bends backwards (bend < 0) from the guard up, w0 wide at the guard and w1 near the
## tip, with a lighter edge towards +X.
static func _curved_blade(mb: MeshBuilder, col: Color, length: float, w0: float, w1: float, bend: float) -> void:
	const N := 9
	var left: Array = []
	var right: Array = []
	for k in N + 1:
		var t := float(k) / N
		var w := lerpf(w0, w1, smoothstep(0.35, 0.8, t)) * (1.0 - smoothstep(0.8, 1.0, t))
		var x := bend * t * t
		var slope := atan(2.0 * bend * t / length)
		var across := Vector3(cos(slope), -sin(slope), 0) * w * 0.5
		var mid := Vector3(x, 0.2 + length * t, 0)
		left.append(mid - across)
		right.append(mid + across)
	var back := Vector3(0, 0, 0.014)
	for k in N:
		var c := col.darkened(0.04 * (k % 2))
		var edge := col.lightened(0.3)
		for side in [1.0, -1.0]:
			# flat side of the blade, thick at its back and sharp at the edge
			var a: Vector3 = left[k] + back * side
			var b: Vector3 = left[k + 1] + back * side
			var ma: Vector3 = left[k].lerp(right[k], 0.7) + back * side * 0.7
			var mb2: Vector3 = left[k + 1].lerp(right[k + 1], 0.7) + back * side * 0.7
			for q in [[a, b, mb2, ma, c], [ma, mb2, right[k + 1], right[k], edge]]:
				if side > 0.0:
					mb.tri(q[0], q[1], q[2], q[4])
					mb.tri(q[0], q[2], q[3], q[4])
				else:
					mb.tri(q[0], q[2], q[1], q[4])
					mb.tri(q[0], q[3], q[2], q[4])
		mb.tri(left[k] - back, left[k + 1] - back, left[k + 1] + back, c)
		mb.tri(left[k] - back, left[k + 1] + back, left[k] + back, c)


static func held_item(id: String) -> Node3D:
	var root := Node3D.new()
	var d := Items.def(id)
	if d.is_empty():
		return root
	match d.kind: # rings are never shown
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


const OAK_TRUNK := Color(0.4, 0.29, 0.2)
const OAK_GREENS := [Color(0.33, 0.55, 0.16), Color(0.27, 0.5, 0.18), Color(0.42, 0.58, 0.17)]
const BLOSSOM := [Color(0.97, 0.68, 0.8), Color(0.99, 0.82, 0.88)]
const BIG_TREE_KINDS := 7 # variants 0..4 are oaks, 5 and 6 blossom trees


## Broad tree of the flower meadows, about twice as tall as a pine: thick trunk with roots,
## bare branches and a round crown made of many clumps of leaves.
static func big_tree_mesh(variant: int) -> ArrayMesh:
	var key := "big_tree_%d" % variant
	if MeshBuilder.cached(key):
		return MeshBuilder.cached(key)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4200 + variant
	var mb := MeshBuilder.new(variant + 50)
	var blossom := variant >= 5
	var bark := OAK_TRUNK.darkened(0.25) if blossom else OAK_TRUNK
	var leaf: Color = BLOSSOM[variant - 5] if blossom else OAK_GREENS[variant % OAK_GREENS.size()]
	var height := rng.randf_range(10.5, 13.5) * (0.85 if blossom else 1.0)
	var fork := Vector3(rng.randf_range(-0.4, 0.4), height * 0.45, rng.randf_range(-0.4, 0.4))
	mb.stick(Vector3(0, -0.4, 0), fork * 0.5, 0.75, 0.52, bark, 10)
	mb.stick(fork * 0.5, fork, 0.53, 0.42, bark, 10)
	for k in 5: # roots
		var d := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 5.0 + rng.randf() * 0.5)
		mb.stick(Vector3(0, 0.75, 0) + d * 0.35, d * rng.randf_range(1.2, 1.6) + Vector3(0, -0.25, 0), 0.26, 0.1, bark, 6)
	var clump := func(at: Vector3, r: float, light: float) -> void:
		var col := leaf.lightened(light) if light > 0.0 else leaf.darkened(-light)
		mb.add(MeshBuilder.sphere(r, 10, 7), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1.0, 0.78, 1.0)), at), col, 0.06, r * 0.22)
	var limbs := rng.randi_range(5, 6)
	for k in limbs:
		var d := Vector3.FORWARD.rotated(Vector3.UP, (k + rng.randf_range(-0.2, 0.2)) * TAU / limbs)
		var from := fork * rng.randf_range(0.8, 1.0)
		var tip := fork + d * rng.randf_range(2.3, 3.2) + Vector3(0, height * rng.randf_range(0.1, 0.22), 0)
		mb.stick(from, tip, 0.27, 0.13, bark, 6)
		clump.call(tip + Vector3(0, 0.4, 0), rng.randf_range(1.6, 2.1), -0.08)
		clump.call(tip * Vector3(0.6, 1, 0.6) + Vector3(0, height * 0.17, 0), rng.randf_range(1.6, 2.0), 0.04)
	mb.stick(fork, Vector3(fork.x, height * 0.8, fork.z), 0.36, 0.15, bark, 7)
	clump.call(Vector3(fork.x, height * 0.7, fork.z), 2.5, -0.02)
	clump.call(Vector3(fork.x, height * 0.88, fork.z), 1.9, 0.1)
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
static var _ore_cache := {}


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
	var meshes := _ore_meshes(type, variant)
	root.add_child(MeshBuilder.mesh_instance(meshes[0]))
	if type in Items.GEMS:
		var gems := MeshBuilder.mesh_instance(meshes[1], false)
		gems.material_override = gem_material(type)
		root.add_child(gems)
		var glow := OmniLight3D.new()
		glow.light_color = ORE_COLORS[type]
		glow.light_energy = 0.7
		glow.omni_range = 3.5
		glow.position = Vector3(0, 0.9, 0)
		root.add_child(glow)
	return root


## [rock, crystals or null], built once per type and variant: a cave has dozens of ores.
static func _ore_meshes(type: String, variant: int) -> Array:
	var key := "%s_%d" % [type, variant]
	if _ore_cache.has(key):
		return _ore_cache[key]
	var crystals: ArrayMesh = null
	var rng := RandomNumberGenerator.new()
	rng.seed = 3000 + variant * 13 + type.hash() % 1000
	var base := MeshBuilder.new(variant + 120)
	var rock := Color(0.34, 0.32, 0.31)
	base.add(MeshBuilder.sphere(0.7, 8, 5), Transform3D(Basis().scaled(Vector3(1.0, 0.75, 0.9)), Vector3(0, 0.3, 0)), rock, 0.06, 0.22)
	var col: Color = ORE_COLORS[type]
	if type in Items.GEMS:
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
		crystals = cb.commit()
	else:
		for k in rng.randi_range(6, 9):
			var a := rng.randf() * TAU
			var up := rng.randf_range(0.1, 0.9)
			var p := Vector3(cos(a) * 0.62 * (1.0 - up * 0.4), 0.3 + up * 0.45, sin(a) * 0.55 * (1.0 - up * 0.4))
			var sz := rng.randf_range(0.12, 0.2)
			base.add(MeshBuilder.sphere(sz, 5, 3), Transform3D(Basis(Vector3(rng.randf(), rng.randf(), rng.randf()).normalized(), rng.randf() * TAU), p), col, 0.12, sz * 0.4)
			if type == "copper" and k % 3 == 0:
				base.add(MeshBuilder.sphere(sz * 0.6, 5, 3), Transform3D(Basis(), p + Vector3(0, sz * 0.6, 0)), Color(0.3, 0.65, 0.55), 0.1)
	_ore_cache[key] = [base.commit(), crystals]
	return _ore_cache[key]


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
	var door_h := 2.1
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
	# plank deck the house stands on (supports below it come from add_supports)
	mb.add(MeshBuilder.box(Vector3(w + 0.8, 0.22, d + 0.8)), Transform3D(Basis(), Vector3(0, -0.04, 0)), WOOD_DARK, 0.04)
	for k in 9:
		mb.add(MeshBuilder.box(Vector3(0.05, 0.02, d + 0.7)), Transform3D(Basis(), Vector3(-w / 2 - 0.2 + k * (w + 0.4) / 8.0, 0.075, 0)), WOOD_DARK.darkened(0.25), 0.0)
	# windows (dark glass + frame)
	for sx in [-w / 2, w / 2]:
		mb.add(MeshBuilder.box(Vector3(0.12, 0.9, 1.3)), Transform3D(Basis(), Vector3(sx, 1.4, 0)), Color(0.2, 0.25, 0.3), 0.02)
		mb.add(MeshBuilder.box(Vector3(0.16, 0.08, 1.4)), Transform3D(Basis(), Vector3(sx, 1.4, 0)), WOOD_DARK)
		mb.add(MeshBuilder.box(Vector3(0.16, 0.95, 0.08)), Transform3D(Basis(), Vector3(sx, 1.4, 0)), WOOD_DARK)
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
	for c in _house_layout().solids:
		_add_box_col(root, c[0], c[1])
	# the wall logs leave a gap up to 2.04 m
	_add_door(root, 0, Vector3(-door_w / 2, 0.08, -d / 2), Vector3(door_w, 1.95, 0.1), 1)
	return root


## Collision boxes of a house and where chests may stand in it (see castle_layout).
static func _house_layout() -> Dictionary:
	if _layouts.has("house"):
		return _layouts.house
	var w := 4.0
	var wall_h := 2.38
	var door_w := 1.1
	var door_h := 2.1
	var seg := (w + 0.4 - door_w) / 2.0
	var l := {"floors": [], "keep": [], "solids": [
		[Vector3(w + 0.4, wall_h, 0.36), Vector3(0, wall_h / 2, w / 2)],
		[Vector3(0.36, wall_h, w + 0.4), Vector3(-w / 2, wall_h / 2, 0)],
		[Vector3(0.36, wall_h, w + 0.4), Vector3(w / 2, wall_h / 2, 0)],
		[Vector3(seg, wall_h, 0.36), Vector3(-(door_w / 2 + seg / 2), wall_h / 2, -w / 2)],
		[Vector3(seg, wall_h, 0.36), Vector3(door_w / 2 + seg / 2, wall_h / 2, -w / 2)],
		[Vector3(door_w, wall_h - door_h, 0.36), Vector3(0, door_h + (wall_h - door_h) / 2, -w / 2)],
		[Vector3(w + 0.6, 0.4, w + 0.6), Vector3(0, wall_h + 0.5, 0)],
		[Vector3(w + 0.8, 0.22, w + 0.8), Vector3(0, -0.04, 0)],
	]}
	l.floors.append([Vector3(3.64, 0.22, 3.64), Vector3(0, -0.04, 0)])
	l.keep.append([Vector3(1.3, 2.0, 1.4), Vector3(0, 1.1, -1.5)])
	_layouts["house"] = l
	return l


static var _layouts := {} # building type -> layout


## Height of the floor a chest can stand on at this point of a building (point and rotation
## in the building's coordinates), or NAN if there is no floor or something is in the way. Shared by the
## server and the client's placing preview.
static func indoor_floor(type: String, p: Vector3, rot: float) -> float:
	var l := _house_layout() if type == "house" else castle_layout()
	# half the space a turned chest takes up
	var foot: Vector2 = Items.def("chest").foot
	var hx := absf(cos(rot)) * foot.x + absf(sin(rot)) * foot.y
	var hz := absf(sin(rot)) * foot.x + absf(cos(rot)) * foot.y
	for f in l.floors:
		var top: float = f[1].y + f[0].y / 2
		if absf(p.y - top) > 0.4 or absf(p.x - f[1].x) > f[0].x / 2 - 0.3 or absf(p.z - f[1].z) > f[0].z / 2 - 0.3:
			continue
		var chest := AABB(Vector3(p.x - hx, top + 0.1, p.z - hz), Vector3(hx * 2, 0.6, hz * 2))
		for c in l.solids + l.keep:
			if chest.intersects(AABB(c[1] - c[0] / 2, c[0])):
				return NAN
		return top
	return NAN


## A door leaf that swings on its hinge (a body of its own). side 1: the leaf goes from the
## hinge towards +x, -1: towards -x.
## open_rot is the angle for opening inwards (+z). strong: covered with iron plates.
static func _add_door(root: Node3D, idx: int, hinge: Vector3, size: Vector3, side: int, strong := false) -> void:
	var leaf := StaticBody3D.new()
	leaf.position = hinge
	leaf.set_meta("door", idx)
	leaf.set_meta("open_rot", -side * PI * 0.48)
	var key := "door_%s_%s" % [size, strong]
	var mesh: ArrayMesh = MeshBuilder.cached(key)
	if mesh == null:
		var mb := MeshBuilder.new(17)
		var planks := maxi(3, int(size.x / 0.3))
		for k in planks:
			var pw := size.x / planks
			mb.add(MeshBuilder.box(Vector3(pw - 0.02, size.y, size.z * 0.7)), Transform3D(Basis(), Vector3((k + 0.5) * pw - size.x / 2, 0, 0)), WOOD_DARK.lightened(0.08 * (k % 2)), 0.04)
		for y in [-0.32, 0.32]:
			mb.add(MeshBuilder.box(Vector3(size.x - 0.04, 0.12, size.z)), Transform3D(Basis(), Vector3(0, y * size.y, 0)), Color(0.25, 0.25, 0.27), 0.02)
		if strong:
			for y in [-0.36, 0.0, 0.36]:
				mb.add(MeshBuilder.box(Vector3(size.x - 0.08, size.y * 0.25, size.z + 0.03)), Transform3D(Basis(), Vector3(0, y * size.y * 0.86, 0)), IRON.lightened(0.12), 0.03)
				for x in [-0.4, 0.0, 0.4]:
					mb.add(MeshBuilder.sphere(0.06, 6, 4), Transform3D(Basis().scaled(Vector3(1, 1, (size.z + 0.1) / 0.12)), Vector3(x * size.x, y * size.y * 0.86, 0)), IRON.lightened(0.35), 0.02)
		mesh = MeshBuilder.store(key, mb.commit())
	var mi := MeshBuilder.mesh_instance(mesh)
	mi.position = Vector3(side * size.x / 2, size.y / 2, 0)
	leaf.add_child(mi)
	# handle on both sides, near the free edge
	var knob := MeshBuilder.mesh_instance(_knob_mesh(), false)
	knob.position = Vector3(side * (size.x - 0.14), minf(size.y / 2, 1.1), 0)
	leaf.add_child(knob)
	_add_box_col(leaf, size, mi.position)
	root.add_child(leaf)


static func _knob_mesh() -> ArrayMesh:
	if MeshBuilder.cached("knob"):
		return MeshBuilder.cached("knob")
	var mb := MeshBuilder.new(18)
	mb.add(MeshBuilder.sphere(0.1, 6, 4), Transform3D(Basis().scaled(Vector3(0.5, 0.5, 1.2)), Vector3.ZERO), Color(0.85, 0.65, 0.2), 0.02)
	return MeshBuilder.store("knob", mb.commit())


## Turns the leaves of door idx of a building (state as in Items.door_state). A moving leaf
## has no collision, so it can't push or trap anybody.
static func set_door(building_node: Node3D, idx: int, state: int, animate: bool) -> void:
	for c in building_node.get_children():
		if int(c.get_meta("door", -1)) != idx:
			continue
		var to: float = c.get_meta("open_rot") * state
		var prop := "rotation:" + String(c.get_meta("axis", "y"))
		if animate:
			if c.has_meta("tween"):
				c.get_meta("tween").kill()
			c.collision_layer = 0
			var tw: Tween = c.create_tween()
			c.set_meta("tween", tw)
			tw.tween_property(c, prop, to, 0.45 if prop == "rotation:y" else 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
			tw.tween_callback(func(): c.collision_layer = 1)
		else:
			c.set_indexed(prop, to)


## A wooden chest with iron bands, front towards -z.
static func _chest_parts(mb: MeshBuilder, at: Vector3) -> void:
	var iron := Color(0.35, 0.35, 0.38)
	mb.add(MeshBuilder.box(Vector3(0.9, 0.42, 0.56)), Transform3D(Basis(), at + Vector3(0, 0.21, 0)), WOOD, 0.05)
	mb.add(MeshBuilder.cyl(0.28, 0.28, 0.9, 10), Transform3D(Basis(Vector3.BACK, PI / 2).scaled_local(Vector3(0.8, 1, 1)), at + Vector3(0, 0.44, 0)), WOOD.darkened(0.12), 0.05)
	for x in [-0.34, 0.34]:
		mb.add(MeshBuilder.box(Vector3(0.09, 0.44, 0.6)), Transform3D(Basis(), at + Vector3(x, 0.22, 0)), iron, 0.03)
		mb.add(MeshBuilder.cyl(0.3, 0.3, 0.09, 10), Transform3D(Basis(Vector3.BACK, PI / 2).scaled_local(Vector3(0.8, 1, 1)), at + Vector3(x, 0.44, 0)), iron, 0.03)
	mb.add(MeshBuilder.box(Vector3(0.94, 0.05, 0.6)), Transform3D(Basis(), at + Vector3(0, 0.43, 0)), iron, 0.03)
	mb.add(MeshBuilder.box(Vector3(0.16, 0.2, 0.06)), Transform3D(Basis(), at + Vector3(0, 0.38, -0.31)), Color(0.85, 0.65, 0.2), 0.03)


static func chest() -> StaticBody3D:
	var root := StaticBody3D.new()
	var mesh: ArrayMesh = MeshBuilder.cached("chest")
	if mesh == null:
		var mb := MeshBuilder.new(23)
		_chest_parts(mb, Vector3.ZERO)
		mesh = MeshBuilder.store("chest", mb.commit())
	root.add_child(MeshBuilder.mesh_instance(mesh))
	_add_box_col(root, Vector3(0.9, 0.7, 0.58), Vector3(0, 0.35, 0))
	return root


const CASTLE_STONE := Color(0.66, 0.64, 0.6)
const CASTLE_STONE_DARK := Color(0.5, 0.49, 0.47)
const CASTLE_ROOF := Color(0.6, 0.17, 0.14)
const CASTLE_HALF := 8.0 # walls run along +-8 m
const CASTLE_GATE_W := 3.2
static var _castle_mesh: ArrayMesh


const CASTLE_WALL_H := 5.0
const CASTLE_WALK_Y := 4.5 # the second floor: a walkway along the walls
const CASTLE_GATE_H := 3.7
const CASTLE_TOWER_R := 1.6 # corner towers, with cannons after the upgrade
const KEEP_TOP := 9.0 # roof of the big tower, with the chair and the chest


## The castle's boxes, used for the mesh, the collision and for placing chests:
##   solids: [size, centre, colour (null = drawn in castle())]
##   ramps:  stairs as [low end, high end, width, down to the ground?]
##   floors: [size, centre] where a chest may stand
##   keep:   [size, centre] places that have to stay free (doors, landings)
## The big tower (keep) is x -3.5..3.5, z 0..6. Its stairs wind up along the walls: right,
## back (landing with an exit to the walkway), left, front, out onto the roof.
static func castle_layout() -> Dictionary:
	if _layouts.has("castle"):
		return _layouts.castle
	var hw := CASTLE_HALF
	var wh := CASTLE_WALL_H
	var gw := CASTLE_GATE_W
	var gh := CASTLE_GATE_H
	var wy := CASTLE_WALK_Y
	var top := KEEP_TOP
	var stone := CASTLE_STONE
	var seg := (hw * 2 - gw) / 2.0
	var solids := [
		# outer walls, the front one split around the gate
		[Vector3(hw * 2, wh, 1), Vector3(0, wh / 2, hw), stone],
		[Vector3(1, wh, hw * 2), Vector3(-hw, wh / 2, 0), stone],
		[Vector3(1, wh, hw * 2), Vector3(hw, wh / 2, 0), stone],
		[Vector3(seg, wh, 1), Vector3(-(gw / 2 + seg / 2), wh / 2, -hw), stone],
		[Vector3(seg, wh, 1), Vector3(gw / 2 + seg / 2, wh / 2, -hw), stone],
		[Vector3(gw, wh - gh, 1), Vector3(0, (gh + wh) / 2, -hw), stone],
		# walkway along the walls
		[Vector3(15, 0.3, 1.5), Vector3(0, wy - 0.15, -6.75), WOOD],
		[Vector3(15, 0.3, 1.5), Vector3(0, wy - 0.15, 6.75), WOOD],
		[Vector3(1.5, 0.3, 12), Vector3(-6.75, wy - 0.15, 0), WOOD],
		[Vector3(1.5, 0.3, 12), Vector3(6.75, wy - 0.15, 0), WOOD],
		# its railings, open where the stairs and the tower meet it
		[Vector3(12, 0.12, 0.1), Vector3(0, wy + 0.85, -6.05), WOOD_DARK],
		[Vector3(0.1, 0.12, 12), Vector3(-6.05, wy + 0.85, 0), WOOD_DARK],
		[Vector3(0.1, 0.12, 12), Vector3(6.05, wy + 0.85, 0), WOOD_DARK],
		[Vector3(2.5, 0.12, 0.1), Vector3(4.75, wy + 0.85, 6.05), WOOD_DARK],
		[Vector3(1.1, 0.12, 0.1), Vector3(-4.05, wy + 0.85, 6.05), WOOD_DARK],
		[Vector3(12, 0.9, 0.1), Vector3(0, wy + 0.45, -6.05), null],
		[Vector3(0.1, 0.9, 12), Vector3(-6.05, wy + 0.45, 0), null],
		[Vector3(0.1, 0.9, 12), Vector3(6.05, wy + 0.45, 0), null],
		[Vector3(2.5, 0.9, 0.1), Vector3(4.75, wy + 0.45, 6.05), null],
		[Vector3(1.1, 0.9, 0.1), Vector3(-4.05, wy + 0.45, 6.05), null],
		# big tower: side walls, front with the door, back with the exit to the walkway
		[Vector3(0.5, top, 6), Vector3(-3.25, top / 2, 3), stone],
		[Vector3(0.5, top, 6), Vector3(3.25, top / 2, 3), stone],
		[Vector3(2.3, top, 0.5), Vector3(-1.85, top / 2, 0.25), stone],
		[Vector3(2.3, top, 0.5), Vector3(1.85, top / 2, 0.25), stone],
		[Vector3(1.4, top - 2.5, 0.5), Vector3(0, (top + 2.5) / 2, 0.25), stone],
		[Vector3(6, wy, 0.5), Vector3(0, wy / 2, 5.75), stone],
		[Vector3(6, top - 6.7, 0.5), Vector3(0, (top + 6.7) / 2, 5.75), stone],
		[Vector3(4.9, 2.2, 0.5), Vector3(0.55, 5.6, 5.75), stone],
		[Vector3(0.1, 2.2, 0.5), Vector3(-2.95, 5.6, 5.75), stone],
		# landings
		[Vector3(1.2, 0.3, 1.2), Vector3(2.4, 1.75, 4.9), CASTLE_STONE_DARK],
		[Vector3(1.2, 0.3, 1.2), Vector3(-2.4, 4.35, 4.9), CASTLE_STONE_DARK],
		[Vector3(1.2, 0.3, 1.2), Vector3(-2.4, 6.25, 1.1), CASTLE_STONE_DARK],
		# roof, open above the last flight of stairs
		[Vector3(6, 0.3, 3.8), Vector3(0, top - 0.15, 3.6), WOOD],
		[Vector3(1.2, 0.3, 1.2), Vector3(-2.4, top - 0.15, 1.1), WOOD],
		[Vector3(1.2, 0.3, 1.2), Vector3(2.4, top - 0.15, 1.1), WOOD],
		[Vector3(3.7, 0.9, 0.1), Vector3(-0.05, top + 0.45, 1.75), WOOD_DARK],
		[Vector3(0.1, 0.9, 1.2), Vector3(-1.85, top + 0.45, 1.1), WOOD_DARK],
		# parapet: low wall to see, higher one to not fall off
		[Vector3(7, 0.5, 0.4), Vector3(0, top + 0.25, 0.2), stone],
		[Vector3(7, 0.5, 0.4), Vector3(0, top + 0.25, 5.8), stone],
		[Vector3(0.4, 0.5, 5.2), Vector3(-3.3, top + 0.25, 3), stone],
		[Vector3(0.4, 0.5, 5.2), Vector3(3.3, top + 0.25, 3), stone],
		[Vector3(7, 1.0, 0.4), Vector3(0, top + 0.5, 0.2), null],
		[Vector3(7, 1.0, 0.4), Vector3(0, top + 0.5, 5.8), null],
		[Vector3(0.4, 1.0, 5.2), Vector3(-3.3, top + 0.5, 3), null],
		[Vector3(0.4, 1.0, 5.2), Vector3(3.3, top + 0.5, 3), null],
		# chair and chest on the roof
		[Vector3(0.8, 0.5, 0.65), Vector3(0, top + 0.25, 4.4), WOOD_DARK],
		[Vector3(0.8, 1.5, 0.12), Vector3(0, top + 0.75, 4.78), WOOD_DARK],
		[Vector3(0.9, 0.7, 0.58), Vector3(2.4, top + 0.35, 4.6), null],
	]
	# posts under the walkway and its railing
	for s in [-1, 1]:
		for z in [-4.5, -1.5, 1.5, 4.5]:
			solids.append([Vector3(0.2, wy - 0.3, 0.2), Vector3(s * 6.15, (wy - 0.3) / 2, z), WOOD_DARK])
			solids.append([Vector3(0.1, 0.9, 0.1), Vector3(s * 6.05, wy + 0.45, z), WOOD_DARK])
		for x in [2.4, 5.0]:
			solids.append([Vector3(0.2, wy - 0.3, 0.2), Vector3(s * x, (wy - 0.3) / 2, -6.15), WOOD_DARK])
			solids.append([Vector3(0.1, 0.9, 0.1), Vector3(s * x, wy + 0.45, -6.05), WOOD_DARK])
		# posts of the roof above the chair
		for z in [2.9, 5.2]:
			solids.append([Vector3(0.18, 2.7, 0.18), Vector3(s * 1.5, top + 1.35, z), WOOD_DARK])
	# battlements between the corner towers
	for side in 4:
		var b := Basis(Vector3.UP, side * PI / 2)
		for k in 9:
			var size := Vector3(0.7, 0.75, 1.0)
			solids.append([size, b * Vector3(-5.6 + k * 1.4, wh + 0.375, hw), stone])
	var ramps := [
		[Vector3(-5.3, 0, -0.2), Vector3(-5.3, wy, 6.0), 1.4, true], # courtyard to walkway
		[Vector3(2.4, 0, 1.7), Vector3(2.4, 1.9, 4.3), 1.2, true],
		[Vector3(1.8, 1.9, 4.9), Vector3(-1.8, wy, 4.9), 1.2, false],
		[Vector3(-2.4, wy, 4.3), Vector3(-2.4, 6.4, 1.7), 1.2, false],
		[Vector3(-1.8, 6.4, 1.1), Vector3(1.8, top, 1.1), 1.2, false],
	]
	var floors := [
		[Vector3(15, 1, 15), Vector3(0, -0.5, 0)],
		solids[6], solids[7], solids[8], solids[9],
		[Vector3(6, 0.3, 3.8), Vector3(0, top - 0.15, 3.6)],
	]
	var keep := [
		[Vector3(4.4, 3, 3.2), Vector3(0, 1.5, -6.5)], # gate and extra door
		[Vector3(1.4, 2, 1.8), Vector3(3.2, 1, -6.6)], # winch
		[Vector3(1.6, 2.5, 3.0), Vector3(0, 1.25, 0.6)], # tower door
		[Vector3(1.4, 2.0, 1.3), Vector3(2.4, 1.0, 1.1)], # foot of the tower stairs
		[Vector3(1.5, 2.0, 1.2), Vector3(-5.3, 1.0, -0.8)], # foot of the outer stairs
		[Vector3(1.5, 2.0, 1.4), Vector3(-5.3, wy + 1, 6.7)], # top of the outer stairs
		[Vector3(1.2, 2.0, 1.4), Vector3(-2.4, wy + 1, 6.7)], # exit to the walkway
		[Vector3(2.6, 2.5, 2.6), Items.CATAPULT + Vector3(0, 1.25, 0)], # catapult
		[Vector3(1.2, 2.0, 0.8), Vector3(2.4, top + 1, 2.1)], # top of the tower stairs
		[Vector3(1.0, 2.0, 1.2), Vector3(0, top + 1, 3.6)], # in front of the chair
	]
	for r in ramps:
		var half: Vector3 = Vector3(r[2] / 2, 0, r[2] / 2)
		var box := AABB(r[0], Vector3.ZERO).expand(r[1])
		# only grow it across the direction of the stairs
		var across := Vector3(half.x, 0, 0) if absf(r[1].x - r[0].x) < 0.01 else Vector3(0, 0, half.z)
		keep.append([box.size + across * 2, box.get_center()])
	var l := {"solids": solids, "ramps": ramps, "floors": floors, "keep": keep}
	_layouts["castle"] = l
	return l


## Stairs: steps to see and a smooth ramp to walk on.
static func _stair_steps(mb: MeshBuilder, r: Array, col: Color) -> void:
	var a: Vector3 = r[0]
	var b: Vector3 = r[1]
	var n := int(ceil((b.y - a.y) / 0.24))
	var flat := Vector3(b.x - a.x, 0, b.z - a.z)
	var run := flat.length() / n
	var rise := (b.y - a.y) / n
	for k in n:
		var top := a.y + (k + 1) * rise
		var h: float = top if r[3] else rise + 0.25
		var c := a + flat * ((k + 0.5) / n)
		var size := Vector3(r[2], h, run) if absf(flat.x) < 0.01 else Vector3(run, h, r[2])
		mb.add(MeshBuilder.box(size), Transform3D(Basis(), Vector3(c.x, top - h / 2, c.z)), col, 0.05)


static func _ramp_col(body: Node3D, r: Array) -> void:
	var a: Vector3 = r[0]
	var b: Vector3 = r[1]
	var back := (a - b).normalized()
	var right := Vector3.UP.cross(back).normalized()
	var basis := Basis(right, back.cross(right), back)
	_add_box_col(body, Vector3(r[2], 0.2, a.distance_to(b)), (a + b) / 2 - basis.y * 0.1, basis)
	if not r[3]:
		return
	# solid below, so nobody walks into the stairs from the side
	for k in range(1, 8):
		var p := a.lerp(b, (k + 0.5) / 8.0)
		var h := lerpf(a.y, b.y, k / 8.0) - 0.05
		var length := a.distance_to(Vector3(b.x, a.y, b.z)) / 8.0
		_add_box_col(body, Vector3(r[2], h, length), Vector3(p.x, h / 2, p.z))


## A stone castle: walls with a walkway (second floor), four corner towers, a gate
## that opens, and a big tower with stairs up to a chair and a chest on its roof. b: the
## building, for its upgrades.
static func castle(b: Dictionary = {}) -> StaticBody3D:
	var root := StaticBody3D.new()
	var l := castle_layout()
	var hw := CASTLE_HALF
	var gate_w := CASTLE_GATE_W
	var gate_h := CASTLE_GATE_H
	var tower_r := CASTLE_TOWER_R
	var top := KEEP_TOP
	if _castle_mesh == null:
		var mb := MeshBuilder.new(41)
		# courtyard
		mb.add(MeshBuilder.box(Vector3(hw * 2, 0.1, hw * 2)), Transform3D(Basis(), Vector3(0, -0.02, 0)), Color(0.62, 0.58, 0.5), 0.05)
		for c in l.solids:
			if c[2] != null:
				mb.add(MeshBuilder.box(c[0]), Transform3D(Basis(), c[1]), c[2], 0.04)
		for r in l.ramps:
			_stair_steps(mb, r, CASTLE_STONE_DARK.lightened(0.08))
		# stone courses so the walls don't look flat (the front ones leave the gate open)
		for side in 4:
			var turn := Basis(Vector3.UP, side * PI / 2)
			for y in [1.2, 2.4, 3.6]:
				if side == 2:
					var len := hw - 0.2 - gate_w / 2
					for sx in [-1, 1]:
						mb.add(MeshBuilder.box(Vector3(len, 0.07, 1.06)), Transform3D(Basis(), Vector3(sx * (gate_w / 2 + len / 2), y, -hw)), CASTLE_STONE_DARK, 0.0)
				else:
					mb.add(MeshBuilder.box(Vector3(hw * 2 - 0.4, 0.07, 1.06)), Transform3D(turn, turn * Vector3(0, y, hw)), CASTLE_STONE_DARK, 0.0)
		# gate frame and the lower edge of a raised portcullis
		mb.add(MeshBuilder.box(Vector3(gate_w + 0.5, 0.35, 1.2)), Transform3D(Basis(), Vector3(0, gate_h + 0.17, -hw)), CASTLE_STONE_DARK, 0.03)
		for sx in [-1, 1]:
			mb.add(MeshBuilder.box(Vector3(0.3, gate_h, 1.2)), Transform3D(Basis(), Vector3(sx * (gate_w / 2 + 0.15), gate_h / 2, -hw)), CASTLE_STONE_DARK, 0.03)
		for k in 6:
			mb.add(MeshBuilder.box(Vector3(0.08, 0.5, 0.08)), Transform3D(Basis(), Vector3(-gate_w / 2 + 0.3 + k * (gate_w - 0.6) / 5.0, gate_h - 0.2, -hw - 0.1)), Color(0.25, 0.25, 0.27), 0.0)
		# corner towers: solid up to the platform, then posts and a red roof
		for t in Items.CANNONS:
			var c := Vector3(t.x, 0, t.z)
			mb.add(MeshBuilder.cyl(tower_r + 0.08, tower_r, t.y, 14), Transform3D(Basis(), c + Vector3(0, t.y / 2, 0)), CASTLE_STONE, 0.04)
			mb.add(MeshBuilder.cyl(tower_r + 0.25, tower_r + 0.25, 0.3, 14), Transform3D(Basis(), c + Vector3(0, 7.75, 0)), CASTLE_STONE_DARK, 0.03)
			mb.add(MeshBuilder.cyl(tower_r + 0.5, 0.0, 3.0, 14), Transform3D(Basis(), c + Vector3(0, 9.4, 0)), CASTLE_ROOF, 0.04)
			for k in 4:
				var p := Vector3(cos(k * PI / 2), 0, sin(k * PI / 2)) * (tower_r - 0.15)
				mb.add(MeshBuilder.box(Vector3(0.2, 2.7, 0.2)), Transform3D(Basis(), c + p + Vector3(0, t.y + 1.3, 0)), WOOD_DARK, 0.03)
			# low battlements and arrow slits on the outer side
			var out := atan2(signf(t.z), signf(t.x))
			for k in 5:
				var a := out + (k - 2) * 0.62
				mb.add(MeshBuilder.box(Vector3(0.3, 0.5, 0.55)), Transform3D(Basis(Vector3.UP, -a), c + Vector3(cos(a), 0, sin(a)) * (tower_r - 0.15) + Vector3(0, t.y + 0.25, 0)), CASTLE_STONE, 0.05)
			for y in [1.7, 3.5]:
				mb.add(MeshBuilder.box(Vector3(0.16, 0.8, 0.16)), Transform3D(Basis(Vector3.UP, -out), c + Vector3(cos(out), 0, sin(out)) * (tower_r - 0.02) + Vector3(0, y, 0)), Color(0.12, 0.12, 0.14), 0.0)
		# battlements of the big tower
		for k in 7:
			var x := -3.2 + k * 6.4 / 6.0
			for z in [0.2, 5.8]:
				mb.add(MeshBuilder.box(Vector3(0.6, 0.6, 0.42)), Transform3D(Basis(), Vector3(x, top + 0.75, z)), CASTLE_STONE, 0.05)
		for k in 4:
			for x in [-3.3, 3.3]:
				mb.add(MeshBuilder.box(Vector3(0.42, 0.6, 0.6)), Transform3D(Basis(), Vector3(x, top + 0.75, 1.3 + k * 1.13)), CASTLE_STONE, 0.05)
		# roof over the chair
		mb.add(MeshBuilder.cyl(2.5, 0.0, 2.8, 12), Transform3D(Basis(), Vector3(0, top + 4.1, 4.05)), CASTLE_ROOF, 0.04)
		# windows
		for wx in [-1.8, 1.8]:
			for wy in [4.0, 6.8]:
				mb.add(MeshBuilder.box(Vector3(0.6, 1.0, 0.1)), Transform3D(Basis(), Vector3(wx, wy, -0.02)), Color(0.12, 0.12, 0.14), 0.0)
		# chair: cushion, armrests, gold knobs. And the chest next to it.
		var ch := Vector3(0, top, 4.4)
		mb.add(MeshBuilder.box(Vector3(0.66, 0.06, 0.55)), Transform3D(Basis(), ch + Vector3(0, 0.52, -0.02)), CASTLE_ROOF, 0.03)
		mb.add(MeshBuilder.box(Vector3(0.6, 0.8, 0.05)), Transform3D(Basis(), ch + Vector3(0, 1.0, 0.31)), CASTLE_ROOF, 0.03)
		for sx in [-1, 1]:
			mb.add(MeshBuilder.box(Vector3(0.1, 0.08, 0.6)), Transform3D(Basis(), ch + Vector3(sx * 0.4, 0.78, 0)), WOOD, 0.03)
			mb.add(MeshBuilder.box(Vector3(0.1, 0.3, 0.1)), Transform3D(Basis(), ch + Vector3(sx * 0.4, 0.62, -0.25)), WOOD, 0.03)
			mb.add(MeshBuilder.sphere(0.09, 6, 4), Transform3D(Basis(), ch + Vector3(sx * 0.36, 1.56, 0.38)), Color(0.9, 0.7, 0.2), 0.03)
		_chest_parts(mb, Vector3(2.4, top, 4.6))
		# flags
		for f in [Vector3(0, top + 5.3, 4.05), Vector3(-hw, 10.7, -hw), Vector3(hw, 10.7, -hw)]:
			mb.stick(f, f + Vector3(0, 1.6, 0), 0.04, 0.04, WOOD_DARK)
			mb.add(MeshBuilder.box(Vector3(1.0, 0.6, 0.04)), Transform3D(Basis(), f + Vector3(0.52, 1.25, 0)), Color(0.2, 0.35, 0.8), 0.03)
		_castle_mesh = mb.commit()
	root.add_child(MeshBuilder.mesh_instance(_castle_mesh))
	for c in l.solids:
		_add_box_col(root, c[0], c[1])
	for r in l.ramps:
		_ramp_col(root, r)
	for t in Items.CANNONS:
		_add_cyl_col(root, tower_r, t.y, Vector3(t.x, t.y / 2, t.z))
	# doors: two gate leaves and the door of the big tower
	var strong := Items.has_upgrade(b, "strong_door")
	for side in [-1, 1]:
		_add_door(root, 0, Vector3(-side * gate_w / 2, 0.05, -hw + 0.3), Vector3(gate_w / 2 - 0.01, gate_h - 0.1, 0.14), side, strong)
	_add_door(root, 1, Vector3(-0.7, 0.05, 0.25), Vector3(1.4, 2.42, 0.12), 1, strong)
	if Items.has_upgrade(b, "cannons"):
		for i in Items.CANNONS.size():
			var t: Vector3 = Items.CANNONS[i]
			_add_cyl_col(root, 0.55, 1.2, t + Vector3(0, 0.6, 0))
			var cannon := MeshBuilder.mesh_instance(_cannon_mesh())
			cannon.name = "Cannon%d" % i
			cannon.position = t
			cannon.rotation.y = atan2(-t.x, -t.z) # looks away from the castle
			root.add_child(cannon)
	if Items.has_upgrade(b, "catapult"):
		_add_cyl_col(root, 1.0, 1.7, Items.CATAPULT + Vector3(0, 0.85, 0))
		root.add_child(_catapult())
	if Items.has_upgrade(b, "extra_door"):
		_add_extra_door(root)
	if Items.has_upgrade(b, "moat"):
		_add_moat_parts(root)
	return root


const IRON := Color(0.3, 0.31, 0.35)


## A second, iron gate behind the first one, with walls that close the passage between them.
static func _add_extra_door(root: Node3D) -> void:
	var mb := MeshBuilder.new(45)
	var gate_w := CASTLE_GATE_W
	var gate_h := CASTLE_GATE_H
	var under := CASTLE_WALK_Y - 0.3
	for c in [
		[Vector3(0.35, under, 1.95), Vector3(-gate_w / 2 - 0.175, under / 2, -6.6)],
		[Vector3(0.35, under, 1.95), Vector3(gate_w / 2 + 0.175, under / 2, -6.6)],
		[Vector3(gate_w, under - gate_h, 0.4), Vector3(0, (under + gate_h) / 2, -5.83)],
	]:
		mb.add(MeshBuilder.box(c[0]), Transform3D(Basis(), c[1]), CASTLE_STONE_DARK, 0.04)
		_add_box_col(root, c[0], c[1])
	root.add_child(MeshBuilder.mesh_instance(mb.commit()))
	for side in [-1, 1]:
		_add_door(root, 2, Vector3(-side * gate_w / 2, 0.05, -5.8), Vector3(gate_w / 2 - 0.01, gate_h - 0.1, 0.14), side, true)


## Water, drawbridge with winch and lever, and the feet of the towers down in the moat. The
## moat itself is dug into the terrain by WorldGen.add_moat.
static func _add_moat_parts(root: Node3D) -> void:
	var w := Items.MOAT_OUT + 0.9
	var inner := 8.6
	for k in 4:
		var plane := PlaneMesh.new()
		plane.size = Vector2(w * 2, w - inner) if k < 2 else Vector2(w - inner, inner * 2)
		var mid := (w + inner) / 2 * (1 if k % 2 == 0 else -1)
		var water := MeshBuilder.mesh_instance(plane, false)
		water.material_override = water_material()
		water.position = Vector3(0, Items.MOAT_WATER, mid) if k < 2 else Vector3(mid, Items.MOAT_WATER, 0)
		root.add_child(water)
	var mb := MeshBuilder.new(46)
	for t in Items.CANNONS:
		var r := CASTLE_TOWER_R + 0.08
		mb.add(MeshBuilder.cyl(r, r, 3.2, 14), Transform3D(Basis(), Vector3(t.x, -1.6, t.z)), CASTLE_STONE_DARK, 0.04)
		_add_cyl_col(root, r, 3.2, Vector3(t.x, -1.62, t.z))
	# winch in the courtyard
	for x in [2.75, 3.65]:
		mb.add(MeshBuilder.box(Vector3(0.12, 1.1, 0.4)), Transform3D(Basis(), Vector3(x, 0.55, -6.9)), WOOD_DARK)
	mb.add(MeshBuilder.cyl(0.2, 0.2, 0.8, 8), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(3.2, 0.95, -6.9)), WOOD)
	mb.stick(Vector3(3.75, 0.95, -6.9), Vector3(3.75, 1.35, -6.7), 0.03, 0.03, IRON)
	_add_box_col(root, Vector3(1.05, 1.2, 0.4), Vector3(3.2, 0.6, -6.9))
	# lever on the other bank
	mb.add(MeshBuilder.box(Vector3(0.25, 1.6, 0.25)), Transform3D(Basis(), Vector3(2.3, 0.0, -14.9)), WOOD_DARK)
	mb.stick(Vector3(2.3, 0.6, -15.0), Vector3(2.3, 1.05, -15.3), 0.04, 0.04, IRON)
	_add_box_col(root, Vector3(0.25, 1.6, 0.25), Vector3(2.3, 0.0, -14.9))
	root.add_child(MeshBuilder.mesh_instance(mb.commit()))
	# the bridge folds up against the gate
	var length := Items.MOAT_BRIDGE_END - 8.72
	var leaf := StaticBody3D.new()
	leaf.position = Vector3(0, -0.1, -8.72)
	leaf.set_meta("door", 3)
	leaf.set_meta("axis", "x")
	leaf.set_meta("open_rot", PI * 0.49)
	var bb := MeshBuilder.new(47)
	var planks := 14
	for k in planks:
		var pl := length / planks
		bb.add(MeshBuilder.box(Vector3(3.2, 0.14, pl - 0.03)), Transform3D(Basis(), Vector3(0, 0.03, -(k + 0.5) * pl)), WOOD.darkened(0.08 * (k % 2)), 0.05)
	for x in [-1.3, 1.3]:
		bb.add(MeshBuilder.box(Vector3(0.2, 0.12, length)), Transform3D(Basis(), Vector3(x, -0.08, -length / 2)), WOOD_DARK, 0.04)
	leaf.add_child(MeshBuilder.mesh_instance(bb.commit()))
	_add_box_col(leaf, Vector3(3.2, 0.2, length), Vector3(0, 0, -length / 2))
	root.add_child(leaf)


static var _water_mat: StandardMaterial3D


static func water_material() -> StandardMaterial3D:
	if _water_mat == null:
		_water_mat = StandardMaterial3D.new()
		_water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_water_mat.albedo_color = Color(0.12, 0.36, 0.55, 0.72)
		_water_mat.roughness = 0.12
		_water_mat.metallic_specular = 0.6
		_water_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _water_mat


static func _add_cyl_col(body: Node3D, r: float, h: float, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	cs.position = pos
	body.add_child(cs)


## An iron cannon on a wooden carriage, aiming at -z.
static func _cannon_mesh() -> ArrayMesh:
	if MeshBuilder.cached("cannon"):
		return MeshBuilder.cached("cannon")
	var mb := MeshBuilder.new(43)
	var fwd := Basis(Vector3.RIGHT, -PI / 2)
	mb.add(MeshBuilder.cyl(0.3, 0.2, 1.7, 10), Transform3D(fwd, Vector3(0, 0.85, -0.25)), IRON, 0.04)
	mb.add(MeshBuilder.cyl(0.26, 0.26, 0.14, 10), Transform3D(fwd, Vector3(0, 0.85, -1.08)), IRON.lightened(0.1), 0.03)
	mb.add(MeshBuilder.cyl(0.15, 0.15, 0.02, 10), Transform3D(fwd, Vector3(0, 0.85, -1.16)), Color(0.05, 0.05, 0.06), 0.0)
	mb.add(MeshBuilder.sphere(0.3, 8, 5), Transform3D(Basis(), Vector3(0, 0.85, 0.6)), IRON, 0.04)
	mb.add(MeshBuilder.sphere(0.1, 6, 4), Transform3D(Basis(), Vector3(0, 0.85, 0.93)), IRON, 0.04)
	for sx in [-1, 1]:
		mb.add(MeshBuilder.box(Vector3(0.12, 0.4, 1.3)), Transform3D(Basis(), Vector3(sx * 0.34, 0.55, 0.1)), WOOD_DARK, 0.05)
		for z in [-0.3, 0.5]:
			mb.add(MeshBuilder.cyl(0.24, 0.24, 0.1, 10), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(sx * 0.46, 0.24, z)), WOOD, 0.05)
	return MeshBuilder.store("cannon", mb.commit())


const CATAPULT_REST := 0.32 # angle of its arm when loaded
const CATAPULT_THROWN := -1.75


## Wooden catapult that throws towards -z. "Arm" turns around x, "Arm/Load" is the boulder.
static func _catapult() -> Node3D:
	if not MeshBuilder.cached("catapult"):
		var mb := MeshBuilder.new(47)
		mb.add(MeshBuilder.cyl(1.0, 1.0, 0.16, 14), Transform3D(Basis(), Vector3(0, 0.12, 0)), WOOD_DARK, 0.04)
		for sx in [-1, 1]:
			mb.add(MeshBuilder.box(Vector3(0.18, 0.22, 2.2)), Transform3D(Basis(), Vector3(sx * 0.5, 0.31, 0)), WOOD, 0.05)
			mb.stick(Vector3(sx * 0.5, 0.35, -0.75), Vector3(sx * 0.5, 1.5, -0.1), 0.09, 0.08, WOOD_DARK, 6)
			mb.stick(Vector3(sx * 0.5, 0.35, 0.65), Vector3(sx * 0.5, 1.5, 0.0), 0.09, 0.08, WOOD_DARK, 6)
			mb.add(MeshBuilder.cyl(0.14, 0.14, 0.1, 8), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(sx * 0.62, 1.4, -0.05)), IRON, 0.03)
		for z in [-0.95, 0.95]:
			mb.add(MeshBuilder.box(Vector3(1.2, 0.18, 0.18)), Transform3D(Basis(), Vector3(0, 0.45, z)), WOOD_DARK, 0.05)
		mb.add(MeshBuilder.cyl(0.07, 0.07, 1.3, 8), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, 1.4, -0.05)), IRON, 0.03)
		MeshBuilder.store("catapult", mb.commit())
		var ab := MeshBuilder.new(48)
		ab.stick(Vector3(0, 0, -0.75), Vector3(0, 0, 1.7), 0.11, 0.07, WOOD, 6)
		ab.add(MeshBuilder.box(Vector3(0.6, 0.55, 0.5)), Transform3D(Basis(), Vector3(0, -0.2, -0.8)), CASTLE_STONE_DARK, 0.06)
		ab.add(MeshBuilder.cyl(0.2, 0.36, 0.2, 10), Transform3D(Basis(), Vector3(0, 0.05, 1.75)), WOOD_DARK, 0.04)
		for z in [0.1, 0.9]:
			ab.add(MeshBuilder.box(Vector3(0.26, 0.24, 0.1)), Transform3D(Basis(), Vector3(0, 0, z)), IRON, 0.03)
		MeshBuilder.store("catapult_arm", ab.commit())
	var root := Node3D.new()
	root.name = "Catapult"
	root.position = Items.CATAPULT
	root.add_child(MeshBuilder.mesh_instance(MeshBuilder.cached("catapult")))
	var arm := Node3D.new()
	arm.name = "Arm"
	arm.position = Vector3(0, 1.4, -0.05)
	arm.rotation.x = CATAPULT_REST
	arm.add_child(MeshBuilder.mesh_instance(MeshBuilder.cached("catapult_arm")))
	var load_stone := MeshBuilder.mesh_instance(boulder_mesh())
	load_stone.name = "Load"
	load_stone.position = Vector3(0, 0.36, 1.75)
	arm.add_child(load_stone)
	root.add_child(arm)
	return root


static func boulder_mesh() -> ArrayMesh:
	if MeshBuilder.cached("boulder"):
		return MeshBuilder.cached("boulder")
	return MeshBuilder.store("boulder", MeshBuilder.new(49).add(MeshBuilder.sphere(0.34, 7, 5), Transform3D(), Color(0.5, 0.48, 0.47), 0.1, 0.06).commit())


static func cannonball_mesh() -> ArrayMesh:
	if MeshBuilder.cached("cannonball"):
		return MeshBuilder.cached("cannonball")
	return MeshBuilder.store("cannonball", MeshBuilder.new(44).add(MeshBuilder.sphere(0.16, 8, 6), Transform3D(), IRON.darkened(0.3), 0.03).commit())


## Supports under a raised building (Items "raised"): it stands on the highest ground under
## it, so where the ground falls away a house gets wooden posts with braces and a castle a
## stone base, plus steps from the door/gate down to the ground. Built from the terrain at
## the building's spot, so call it after positioning. collide = add collision (not for ghosts).
static func add_supports(body: Node3D, gen: WorldGen, type: String, pos: Vector3, rot: float, collide: bool, moat := false) -> void:
	var old := body.get_node_or_null("Supports")
	if old:
		body.remove_child(old)
		old.free()
	var holder := Node3D.new()
	holder.name = "Supports"
	body.add_child(holder)
	var basis := Basis(Vector3.UP, rot)
	var gap := func(lx: float, lz: float) -> float:
		var wp := pos + basis * Vector3(lx, 0, lz)
		return pos.y - gen.ground_y(wp.x, wp.z)
	var mb := MeshBuilder.new(61)
	var cols: Array = [] # [size, position, basis]
	var door_z: float
	var step_w: float
	var top_y: float
	var col := WOOD_DARK
	if type == "house":
		door_z = -2.4
		step_w = 1.3
		top_y = 0.07
		var pts := [-2.25, 0.0, 2.25]
		var g := {}
		for x in pts:
			for z in pts:
				var h: float = gap.call(x, z)
				g[Vector2(x, z)] = h
				if h > 0.12:
					var len := h + 0.35
					mb.add(MeshBuilder.box(Vector3(0.26, len, 0.26)), Transform3D(Basis(), Vector3(x, -0.15 - len / 2, z)), WOOD.darkened(0.15), 0.05)
					cols.append([Vector3(0.26, len, 0.26), Vector3(x, -0.15 - len / 2, z), Basis()])
		# diagonal braces between neighbouring outer posts that stand tall
		for z in [-2.25, 2.25]:
			for k in 2:
				var a := Vector2(pts[k], z)
				var b := Vector2(pts[k + 1], z)
				if g[a] > 0.9 and g[b] > 0.9:
					var lo := -minf(g[a], g[b]) + 0.2
					mb.stick(Vector3(a.x, -0.2, z), Vector3(b.x, lo, z), 0.06, 0.06, WOOD_DARK, 5, 0.03)
		for x in [-2.25, 2.25]:
			for k in 2:
				var a := Vector2(x, pts[k])
				var b := Vector2(x, pts[k + 1])
				if g[a] > 0.9 and g[b] > 0.9:
					var lo := -minf(g[a], g[b]) + 0.2
					mb.stick(Vector3(x, -0.2, a.y), Vector3(x, lo, b.y), 0.06, 0.06, WOOD_DARK, 5, 0.03)
	elif type == "castle":
		# with a moat the steps start at the far end of the drawbridge
		door_z = -Items.MOAT_BRIDGE_END if moat else -(CASTLE_HALF + 0.7)
		step_w = CASTLE_GATE_W + 0.4
		top_y = 0.0
		col = CASTLE_STONE_DARK
		var deepest := 0.0
		for x in [-8.7, -4.35, 0.0, 4.35, 8.7]:
			for z in [-8.7, -4.35, 0.0, 4.35, 8.7]:
				deepest = maxf(deepest, gap.call(x, z))
		var depth := maxf(deepest + 0.8, 3.2 if moat else 0.0)
		mb.add(MeshBuilder.box(Vector3(17.4, depth, 17.4)), Transform3D(Basis(), Vector3(0, -depth / 2, 0)), CASTLE_STONE_DARK, 0.03)
		for y in range(1, int(depth)):
			mb.add(MeshBuilder.box(Vector3(17.5, 0.08, 17.5)), Transform3D(Basis(), Vector3(0, -float(y), 0)), CASTLE_STONE_DARK.darkened(0.15), 0.0)
		cols.append([Vector3(17.4, depth, 17.4), Vector3(0, -depth / 2, 0), Basis()])
	else:
		return
	# steps from the door down to the ground in front of it
	var drop: float = top_y + gap.call(0.0, door_z - 0.5)
	if drop > 0.3:
		var n := int(ceil(drop / 0.25))
		var rise := drop / n
		var run := 0.38
		for k in n:
			var y := top_y - (k + 1) * rise
			var depth := drop - (k + 1) * rise + 0.4
			mb.add(MeshBuilder.box(Vector3(step_w, rise + depth, run)), Transform3D(Basis(), Vector3(0, y + rise / 2 - depth / 2, door_z - (k + 0.5) * run)), col, 0.04)
		# an invisible ramp to walk on
		var length := n * run
		var a := Vector3(0, top_y, door_z)
		var b := Vector3(0, top_y - drop, door_z - length)
		var dir := (b - a).normalized()
		var rb := Basis(Vector3.RIGHT, -atan2(-dir.y, -dir.z))
		cols.append([Vector3(step_w, 0.2, a.distance_to(b) + 0.3), (a + b) / 2 + rb * Vector3(0, -0.1, 0), rb])
	if mb.is_empty():
		return
	holder.add_child(MeshBuilder.mesh_instance(mb.commit()))
	if collide:
		for c in cols:
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = c[0]
			cs.shape = sh
			cs.transform = Transform3D(c[2], c[1])
			cs.name = "SupportCol"
			body.add_child(cs)


## See-through look of an unfinished building site: no collision, pale blue.
static func make_site(n: Node) -> void:
	for c in n.get_children():
		if c is CollisionShape3D:
			n.remove_child(c)
			c.free()
			continue
		if c is MeshInstance3D:
			c.material_override = site_material()
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		make_site(c)


static var _site_mat: StandardMaterial3D


static func site_material() -> StandardMaterial3D:
	if _site_mat == null:
		_site_mat = StandardMaterial3D.new()
		_site_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_site_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_site_mat.albedo_color = Color(0.55, 0.8, 1.0, 0.28)
		_site_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _site_mat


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


## Iron anvil on a wooden block, with a hammer.
static func anvil() -> StaticBody3D:
	var root := StaticBody3D.new()
	var iron := Color(0.3, 0.31, 0.35)
	var mb := MeshBuilder.new(23)
	mb.add(MeshBuilder.cyl(0.4, 0.36, 0.5, 9), Transform3D(Basis(), Vector3(0, 0.25, 0)), WOOD_DARK, 0.08, 0.02)
	mb.add(MeshBuilder.cyl(0.385, 0.385, 0.05, 9), Transform3D(Basis(), Vector3(0, 0.4, 0)), iron)
	mb.add(MeshBuilder.box(Vector3(0.56, 0.1, 0.36)), Transform3D(Basis(), Vector3(0, 0.55, 0)), iron, 0.05, 0.01)
	mb.add(MeshBuilder.box(Vector3(0.28, 0.16, 0.2)), Transform3D(Basis(), Vector3(0, 0.67, 0)), iron.darkened(0.15), 0.05)
	mb.add(MeshBuilder.box(Vector3(0.66, 0.16, 0.3)), Transform3D(Basis(), Vector3(0.05, 0.82, 0)), iron.lightened(0.08), 0.05, 0.01)
	mb.add(MeshBuilder.cyl(0.12, 0.02, 0.4, 7), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(-0.47, 0.83, 0)), iron.lightened(0.05), 0.05)
	mb.stick(Vector3(-0.1, 0.93, 0.1), Vector3(0.3, 0.93, -0.06), 0.022, 0.022, WOOD)
	mb.add(MeshBuilder.box(Vector3(0.09, 0.09, 0.19)), Transform3D(Basis(Vector3.UP, 0.38), Vector3(-0.1, 0.95, 0.1)), STONE_DARK)
	root.add_child(MeshBuilder.mesh_instance(mb.commit()))
	_add_box_col(root, Vector3(0.9, 0.95, 0.7), Vector3(-0.05, 0.47, 0))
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


static func building(type: String, b: Dictionary = {}) -> StaticBody3D:
	match type:
		"house":
			return house()
		"workbench":
			return workbench()
		"anvil":
			return anvil()
		"campfire":
			return campfire()
		"castle":
			return castle(b)
		"chest":
			return chest()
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


## Brown bear: leaves you alone until you hit it.
static func bear() -> Dictionary:
	var root := Node3D.new()
	var body := Node3D.new() # everything but the legs, tips up when it strikes
	root.add_child(body)
	var fur := Color(0.36, 0.22, 0.13)
	var dark := Color(0.24, 0.14, 0.09)
	var snout := Color(0.62, 0.45, 0.3)
	var black := Color(0.05, 0.04, 0.04)
	var mb := MeshBuilder.new(71)
	mb.add(MeshBuilder.sphere(0.62, 10, 7), Transform3D(Basis().scaled(Vector3(0.95, 0.88, 1.45)), Vector3(0, 0.98, 0.1)), fur, 0.06, 0.05)
	mb.add(MeshBuilder.sphere(0.5, 9, 6), Transform3D(Basis().scaled(Vector3(1.0, 0.95, 1.0)), Vector3(0, 1.2, -0.42)), fur.lightened(0.04), 0.06, 0.05)
	mb.add(MeshBuilder.sphere(0.12, 6, 4), Transform3D(Basis(), Vector3(0, 1.15, 0.98)), dark)
	body.add_child(MeshBuilder.mesh_instance(mb.commit()))
	var head := Node3D.new()
	head.position = Vector3(0, 1.32, -0.85)
	var hb := MeshBuilder.new(72)
	hb.add(MeshBuilder.sphere(0.34, 9, 6), Transform3D(Basis(), Vector3(0, 0, -0.1)), fur, 0.05, 0.03)
	hb.add(MeshBuilder.sphere(0.18, 8, 5), Transform3D(Basis().scaled(Vector3(1.0, 0.8, 1.35)), Vector3(0, -0.09, -0.42)), snout, 0.04)
	hb.add(MeshBuilder.sphere(0.065, 6, 4), Transform3D(Basis(), Vector3(0, -0.02, -0.65)), black, 0.0)
	for sx in [-1, 1]:
		hb.add(MeshBuilder.sphere(0.12, 7, 4), Transform3D(Basis().scaled(Vector3(1, 1, 0.6)), Vector3(sx * 0.24, 0.28, -0.02)), dark, 0.03)
		hb.add(MeshBuilder.sphere(0.04, 6, 4), Transform3D(Basis(), Vector3(sx * 0.14, 0.07, -0.4)), black, 0.0)
	head.add_child(MeshBuilder.mesh_instance(hb.commit()))
	body.add_child(head)
	var legs: Array = []
	var lb := MeshBuilder.new(73)
	lb.add(MeshBuilder.cyl(0.15, 0.2, 0.75, 7), Transform3D(Basis(), Vector3(0, -0.34, 0)), dark, 0.05)
	lb.add(MeshBuilder.sphere(0.18, 7, 4), Transform3D(Basis().scaled(Vector3(1, 0.5, 1.3)), Vector3(0, -0.7, -0.05)), dark, 0.05)
	for k in 3:
		lb.add(MeshBuilder.cyl(0.025, 0.0, 0.1, 4), Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(-0.08 + k * 0.08, -0.72, -0.31)), CREAM, 0.0)
	var leg_mesh := lb.commit()
	for p in [Vector3(-0.34, 0.78, -0.5), Vector3(0.34, 0.78, -0.5), Vector3(-0.34, 0.78, 0.6), Vector3(0.34, 0.78, 0.6)]:
		var leg := Node3D.new()
		leg.position = p
		leg.add_child(MeshBuilder.mesh_instance(leg_mesh))
		root.add_child(leg)
		legs.append(leg)
	return {"root": root, "legs": legs, "head": head, "body": body}


static var _golem_eye_mat: StandardMaterial3D


## Guard of the caves: a heap of mossy boulders with glowing eyes and heavy fists.
static func golem() -> Dictionary:
	var root := Node3D.new()
	var rock := Color(0.45, 0.44, 0.46)
	var dark := Color(0.33, 0.32, 0.35)
	var moss := Color(0.3, 0.42, 0.22)
	var boulder := func(mb: MeshBuilder, r: float, squash: Vector3, at: Vector3, col: Color) -> void:
		mb.add(MeshBuilder.sphere(r, 7, 5), Transform3D(Basis(Vector3.UP, at.x * 9.0 + at.y * 5.0).scaled(squash), at), col, 0.07, r * 0.22)
	var mb := MeshBuilder.new(81)
	boulder.call(mb, 0.62, Vector3(1.15, 0.9, 0.85), Vector3(0, 1.5, 0), rock)
	boulder.call(mb, 0.42, Vector3(1.05, 0.8, 0.85), Vector3(0, 0.95, 0), dark)
	for sx in [-1, 1]:
		boulder.call(mb, 0.32, Vector3(1.1, 0.9, 1.0), Vector3(sx * 0.68, 1.78, 0), dark)
		boulder.call(mb, 0.16, Vector3(1.3, 0.5, 1.2), Vector3(sx * 0.6, 2.05, 0.02), moss)
	boulder.call(mb, 0.24, Vector3(1.3, 0.5, 1.0), Vector3(0.1, 2.0, 0.2), moss)
	root.add_child(MeshBuilder.mesh_instance(mb.commit()))
	var head := Node3D.new()
	head.position = Vector3(0, 2.12, -0.18)
	var hb := MeshBuilder.new(82)
	boulder.call(hb, 0.29, Vector3(1.1, 0.9, 1.0), Vector3(0, 0.08, 0), rock.lightened(0.05))
	hb.add(MeshBuilder.box(Vector3(0.5, 0.1, 0.18)), Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(0, 0.2, -0.22)), dark, 0.06)
	head.add_child(MeshBuilder.mesh_instance(hb.commit()))
	if _golem_eye_mat == null:
		_golem_eye_mat = StandardMaterial3D.new()
		_golem_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_golem_eye_mat.albedo_color = Color(1.0, 0.78, 0.25)
		_golem_eye_mat.emission_enabled = true
		_golem_eye_mat.emission = Color(1.0, 0.7, 0.15)
		_golem_eye_mat.emission_energy_multiplier = 2.5
	var eb := MeshBuilder.new(83)
	for sx in [-1, 1]:
		eb.add(MeshBuilder.box(Vector3(0.1, 0.07, 0.05)), Transform3D(Basis(Vector3.FORWARD, sx * 0.2), Vector3(sx * 0.13, 0.09, -0.3)), Color.WHITE, 0.0)
	var eyes := MeshBuilder.mesh_instance(eb.commit(), false)
	eyes.material_override = _golem_eye_mat
	head.add_child(eyes)
	root.add_child(head)
	var arms: Array = []
	for sx in [-1, 1]:
		var ab := MeshBuilder.new(84 + sx)
		boulder.call(ab, 0.2, Vector3(1.0, 1.35, 1.0), Vector3(0, -0.3, 0), rock)
		boulder.call(ab, 0.2, Vector3(1.0, 1.2, 1.0), Vector3(0, -0.7, -0.05), dark)
		boulder.call(ab, 0.3, Vector3(1.0, 1.0, 1.0), Vector3(0, -1.08, -0.08), rock)
		var arm := Node3D.new()
		arm.position = Vector3(sx * 0.82, 1.75, 0)
		arm.add_child(MeshBuilder.mesh_instance(ab.commit()))
		root.add_child(arm)
		arms.append(arm)
	var legs: Array = []
	for sx in [-1, 1]:
		var lb := MeshBuilder.new(87 + sx)
		boulder.call(lb, 0.25, Vector3(1.0, 1.2, 1.0), Vector3(0, -0.22, 0), rock)
		boulder.call(lb, 0.28, Vector3(1.05, 0.7, 1.25), Vector3(0, -0.6, -0.06), dark)
		var leg := Node3D.new()
		leg.position = Vector3(sx * 0.32, 0.78, 0)
		leg.add_child(MeshBuilder.mesh_instance(lb.commit()))
		root.add_child(leg)
		legs.append(leg)
	return {"root": root, "legs": legs, "head": head, "arms": arms}


static var _eye_mat: StandardMaterial3D


## Night enemy: a small dark, thorny bush with glowing eyes on two twig legs.
const VINE_JOINTS := 11
const VINE_PIECE := 0.6 # metres per joint


static var _plant_meshes := {}


## Whip plant: a thorny bulb with a toothed mouth and two long vines made of joints, which
## pose_vines() bends. Returns {root, legs, head, vines: [[joint, ...], ...]}.
static func plant() -> Dictionary:
	if _plant_meshes.is_empty():
		_make_plant_meshes()
	var root := Node3D.new()
	root.add_child(MeshBuilder.mesh_instance(_plant_meshes.body))
	# head: two halves of a trap with teeth
	var head := Node3D.new()
	head.position = Vector3(0, 1.68, 0)
	root.add_child(head)
	for up in [1.0, -1.0]:
		var jaw := Node3D.new()
		jaw.name = "Upper" if up > 0.0 else "Lower"
		jaw.add_child(MeshBuilder.mesh_instance(_plant_meshes[String(jaw.name)]))
		head.add_child(jaw)
	# vines
	var vines: Array = []
	for side in [-1.0, 1.0]:
		var joints: Array = []
		var parent: Node3D = root
		for k in VINE_JOINTS:
			var joint := Node3D.new()
			joint.position = Vector3(side * 0.36, 0.75, -0.1) if k == 0 else Vector3(0, 0, -VINE_PIECE)
			if k == 0:
				joint.rotation_order = EULER_ORDER_YXZ
			joint.add_child(MeshBuilder.mesh_instance(_plant_meshes["vine%d,%d" % [k, side]]))
			parent.add_child(joint)
			joints.append(joint)
			parent = joint
		vines.append(joints)
	pose_vines(vines, 0.0, 0.0, 0.0)
	return {"root": root, "legs": [], "head": head, "vines": vines}


static func _make_plant_meshes() -> void:
	var green := Color(0.2, 0.4, 0.14)
	var dark := Color(0.13, 0.27, 0.12)
	var red := Color(0.72, 0.12, 0.2)
	var mb := MeshBuilder.new(701)
	# leaves on the ground, bulb and neck
	for k in 7:
		var d := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 7.0)
		var b := Basis(Vector3.UP, k * TAU / 7.0) * Basis(Vector3.RIGHT, 0.35)
		mb.add(MeshBuilder.sphere(0.5, 6, 4), Transform3D(b.scaled_local(Vector3(0.45, 0.1, 1.0)), d * 0.62 + Vector3(0, 0.16, 0)), green if k % 2 == 0 else dark, 0.12)
	mb.add(MeshBuilder.sphere(0.46, 9, 6), Transform3D(Basis().scaled(Vector3(1, 0.95, 1)), Vector3(0, 0.38, 0)), Color(0.42, 0.2, 0.36), 0.1, 0.06)
	mb.stick(Vector3(0, 0.6, 0), Vector3(0, 1.15, 0.16), 0.17, 0.12, green, 7)
	mb.stick(Vector3(0, 1.1, 0.16), Vector3(0, 1.6, 0.02), 0.13, 0.11, green, 7)
	for k in 10:
		var d := Vector3.FORWARD.rotated(Vector3.UP, k * 2.4)
		var at := Vector3(0, 0.3 + k * 0.05, 0) + d * 0.4
		mb.stick(at, at + d * 0.16 + Vector3(0, 0.05, 0), 0.035, 0.0, Color(0.85, 0.8, 0.6), 4)
	_plant_meshes.body = mb.commit()
	for up in [1.0, -1.0]:
		var jb := MeshBuilder.new(702)
		jb.add(MeshBuilder.sphere(0.42, 10, 6), Transform3D(Basis().scaled(Vector3(1.0, 0.42, 1.15)), Vector3(0, up * 0.13, -0.3)), green.lightened(0.06), 0.1, 0.03)
		jb.add(MeshBuilder.sphere(0.36, 10, 6), Transform3D(Basis().scaled(Vector3(1.0, 0.3, 1.15)), Vector3(0, up * 0.05, -0.33)), red, 0.08)
		for k in 9:
			var a := lerpf(-1.9, 1.9, k / 8.0)
			var at := Vector3(sin(a) * 0.4, up * 0.06, -0.3 - cos(a) * 0.45)
			jb.stick(at, at + Vector3(sin(a) * 0.05, -up * 0.2, -cos(a) * 0.05), 0.035, 0.0, Color(0.96, 0.93, 0.8), 4)
		_plant_meshes["Upper" if up > 0.0 else "Lower"] = jb.commit()
	for side in [-1.0, 1.0]:
		for k in VINE_JOINTS:
			var t0 := float(k) / VINE_JOINTS
			var t1 := float(k + 1) / VINE_JOINTS
			var vb := MeshBuilder.new(710 + k)
			vb.stick(Vector3.ZERO, Vector3(0, 0, -VINE_PIECE * 1.04), lerpf(0.1, 0.03, t0), lerpf(0.1, 0.03, t1), dark if k % 2 == 0 else green, 6)
			if k > 1:
				var th := Vector3(0.0, 0.0, -VINE_PIECE * 0.5)
				var out: Vector3 = Vector3.UP if k % 2 == 0 else Vector3.RIGHT * side
				vb.stick(th, th + out * 0.15, 0.028, 0.0, Color(0.85, 0.8, 0.6), 4)
			_plant_meshes["vine%d,%d" % [k, side]] = vb.commit()


## raised: 0 curled up beside the plant .. 1 swung up and back. lash: 0 .. 1 cracked forwards,
## the end of a vine follows later than its beginning, like a whip.
static func pose_vines(vines: Array, raised: float, lash: float, t: float) -> void:
	for v in vines.size():
		var side := -1.0 if v == 0 else 1.0
		for k in vines[v].size():
			var f := float(k) / (VINE_JOINTS - 1)
			var hit := clampf(lash * 1.7 - f * 0.7, 0.0, 1.0)
			var sway := sin(t * 1.6 + k * 0.6 + v * 2.0) * 0.06
			var curled := 0.95 if k == 0 else (-0.12 if k < 4 else 0.62)
			var back := 1.75 if k == 0 else 0.13
			var ahead := 0.02 if k == 0 else (-0.05 if k < 5 else 0.03)
			vines[v][k].rotation.x = lerpf(lerpf(curled, back, raised), ahead, hit) + sway * (1.0 - hit)
			if k == 0:
				vines[v][k].rotation.y = -side * lerpf(lerpf(0.9, 0.25, raised), -0.05, hit)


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
