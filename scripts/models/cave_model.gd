extends RefCounted
## Meshes and collision of a cave: walls and floor of its tunnels and rooms (on the terrain
## grid), stalactites, glowing mushrooms and the rocks around the entrance.

const Caves := preload("res://scripts/world/cave_gen.gd")
const FLOOR := Color(0.33, 0.29, 0.26)
const DEEP := Color(0.13, 0.15, 0.21)
const GLOW := [Color(0.35, 0.9, 1.0), Color(0.5, 1.0, 0.55), Color(1.0, 0.72, 0.4)]
static var _glow_mats := {}


## Collects flat shaded triangles.
class Tris:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()

	func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
		var n := (a - c).cross(a - b)
		if n.length_squared() < 0.0000001:
			return
		n = n.normalized()
		verts.append_array([a, b, c])
		normals.append_array([n, n, n])
		colors.append_array([col, col, col])

	func cone(base: Vector3, tip: Vector3, r: float, col: Color, turn: float) -> void:
		for k in 5:
			var a := base + Vector3(cos(turn + k * TAU / 5) * r, 0, sin(turn + k * TAU / 5) * r)
			var b := base + Vector3(cos(turn + (k + 1) * TAU / 5) * r, 0, sin(turn + (k + 1) * TAU / 5) * r)
			if tip.y > base.y:
				tri(a, tip, b, col.darkened(0.06 * k))
			else:
				tri(a, b, tip, col.darkened(0.06 * k))

	func instance(mat: Material) -> MeshInstance3D:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, mat)
		return MeshBuilder.mesh_instance(mesh, false)


## The slow part of a cave: [Tris to look at, faces to collide with]. Only data, so a thread can do it.
static func prepare(cave: Dictionary) -> Array:
	var walls := _walls(cave)
	var faces := walls.verts.duplicate()
	_add_stones(cave, walls)
	return [walls, faces]


## Tunnels and rooms. add_details() adds the rest, so it can wait for the next frame.
static func build(cave: Dictionary, prepared: Array) -> StaticBody3D:
	var root := StaticBody3D.new()
	root.set_meta("kind", "cave")
	var walls: Tris = prepared[0]
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(prepared[1])
	shape.backface_collision = true
	_add_shape(root, shape)
	root.add_child(walls.instance(MeshBuilder.material()))
	return root


## Mushrooms and the entrance.
static func add_details(gen: WorldGen, cave: Dictionary, root: Node3D) -> void:
	_add_mushrooms(cave, root)
	# the entrance is modelled around its own origin
	var front := _front(gen, cave)
	var at := Transform3D(Basis(Vector3.UP, cave.rot), cave.entrance)
	var mi := MeshBuilder.mesh_instance(front)
	mi.transform = at
	root.add_child(mi)
	var front_shape: ConcavePolygonShape3D = front.create_trimesh_shape()
	front_shape.backface_collision = true
	_add_shape(root, front_shape).transform = at


static func _add_shape(root: Node3D, shape: Shape3D) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	root.add_child(cs)
	return cs


## Floor and ceiling on a 1 m grid. Grid points just outside are moved onto the wall, where
## floor and ceiling meet, so the surface is closed everywhere but at the entrance.
static func _walls(cave: Dictionary) -> Tris:
	var out := Tris.new()
	var fields := {} # Vector2i -> field of a grid point
	var points := {} # Vector2i -> [floor, ceiling, inside]
	var n := int(Caves.BUCKET)
	for bucket in cave.buckets:
		for i in n:
			for j in n:
				var g := Vector2i(bucket.x * n + i, bucket.y * n + j)
				fields[g] = Caves.field(cave, g.x, g.y)
	var none := Vector3(0, 0, INF)
	var point := func(g: Vector2i) -> Array:
		if points.has(g):
			return points[g]
		var f: Vector3 = fields.get(g, none)
		var res: Array
		if f.z < 1.0:
			res = [Vector3(g.x, f.x, g.y), Vector3(g.x, f.x + f.y, g.y), true]
		else:
			var w := Caves.to_wall(cave, Vector2(g))
			var y := Caves.field(cave, w.x, w.y).x
			res = [Vector3(w.x, y, w.y), Vector3(w.x, y, w.y), false]
		points[g] = res
		return res
	var entry_y: float = cave.entrance.y
	for g in fields:
		var inside: bool = fields[g].z < 1.0
		for o in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			inside = inside or fields.get(g + o, none).z < 1.0
		if not inside or WorldGen.cave_local(cave, g.x + 0.5, g.y + 0.5).y < 0.0:
			continue
		var a: Array = point.call(g)
		var b: Array = point.call(g + Vector2i(1, 0))
		var c: Array = point.call(g + Vector2i(0, 1))
		var d: Array = point.call(g + Vector2i(1, 1))
		var deep := clampf((entry_y - a[0].y) / 35.0, 0.0, 1.0)
		var shade := MeshBuilder.hash3(Vector3(g.x, 0, g.y), 7)
		var ground := FLOOR.lerp(DEEP.lightened(0.12), deep * 0.7).darkened(shade * 0.12)
		var rock := Models.CAVE_INSIDE.lerp(DEEP, deep).lightened(0.06).darkened(shade * 0.25)
		for t in [[a, b, d], [a, d, c]]:
			if t[0][2] or t[1][2] or t[2][2]:
				out.tri(t[0][0], t[1][0], t[2][0], ground)
				out.tri(t[0][1], t[2][1], t[1][1], rock)
	return out


## Stalactites, and stalagmites near the walls (only for the eye, nobody gets stuck on them).
static func _add_stones(cave: Dictionary, out: Tris) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cave.seed)
	for room in cave.rooms:
		for k in int(room.r * room.r * 0.35):
			var p := Vector2(room.p.x, room.p.z) + Vector2.from_angle(rng.randf() * TAU) * float(room.r) * sqrt(rng.randf())
			var f := Caves.field(cave, p.x, p.y)
			var size := rng.randf_range(0.5, 1.0)
			var col := Models.CAVE_ROCK.darkened(rng.randf_range(0.2, 0.45))
			if f.z < 0.85 and f.y > 3.2:
				var top := Vector3(p.x, f.x + f.y + 0.25, p.y)
				out.cone(top, top - Vector3(0, 0.3 + size * f.y * 0.28, 0), 0.12 + size * 0.2, col, rng.randf() * TAU)
			if f.z > 0.8 and f.z < 0.97:
				var foot := Vector3(p.x, f.x - 0.1, p.y)
				out.cone(foot, foot + Vector3(0, 0.3 + size * 0.7, 0), 0.12 + size * 0.15, col, rng.randf() * TAU)


static func _add_mushrooms(cave: Dictionary, root: Node3D) -> void:
	var groups := {}
	for l in cave.lights:
		if not groups.has(l.color):
			groups[l.color] = Tris.new()
		var out: Tris = groups[l.color]
		var rng := RandomNumberGenerator.new()
		rng.seed = int(l.seed)
		for k in rng.randi_range(4, 7):
			var off := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.05, 0.55)
			var h := rng.randf_range(0.15, 0.5)
			var foot: Vector3 = l.pos + Vector3(off.x, -0.05, off.y)
			out.cone(foot, foot + Vector3(0, h + 0.1, 0), 0.05, Color(0.75, 0.75, 0.7), 0.0)
			out.cone(foot + Vector3(0, h, 0), foot + Vector3(0, h * 1.45 + 0.05, 0), h * 0.45, GLOW[l.color], rng.randf())
			out.cone(foot + Vector3(0, h, 0), foot + Vector3(0, h - 0.03, 0), h * 0.45, GLOW[l.color].darkened(0.3), 0.0)
		var light := OmniLight3D.new()
		light.light_color = GLOW[l.color]
		light.light_energy = 1.1
		light.omni_range = maxf(l.range, 2.0)
		light.omni_attenuation = 0.8
		light.position = l.pos + Vector3(0, 0.9, 0)
		light.distance_fade_enabled = true
		light.distance_fade_begin = 40.0
		light.distance_fade_length = 12.0
		root.add_child(light)
	for color in groups:
		if not _glow_mats.has(color):
			var m := StandardMaterial3D.new()
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			m.emission_enabled = true
			m.emission = GLOW[color]
			m.emission_energy_multiplier = 0.6
			_glow_mats[color] = m
		root.add_child(groups[color].instance(_glow_mats[color]))


## The mouth of the cave: smooth rock that comes out of the first metres of the tunnel, curls
## around the edge of the opening and disappears in the mountainside, where it takes on the
## colour of the ground. It closes the hole in the terrain between the cut and the mountain.
static func _front(gen: WorldGen, cave: Dictionary) -> ArrayMesh:
	const N := 36
	var tops: Array = []
	for h in cave.tops:
		tops.append(h - cave.entrance.y)
	var top_at := func(u: float) -> float:
		var f := clampf(u + 3.0, 0.0, 5.999)
		return lerpf(tops[int(f)], tops[int(f) + 1], f - int(f))
	var s := float(int(cave.seed) % 100)
	var at := Transform3D(Basis(Vector3.UP, cave.rot), cave.entrance)
	var noises := WorldBuilder._colour_noises(gen)
	var slope := (at.basis * Vector3(0, 0.75, -0.65)).normalized()
	var rows: Array = [] # per step around the arch: [point, colour] from the inside outwards
	for n in N + 1:
		var a := n * PI / N
		var arch := Vector3(cos(a) * 1.9, pow(maxf(sin(a), 0.0), 0.75) * 3.3, 0.0)
		# uneven, but not at the ground
		var up := smoothstep(0.0, 0.5, sin(a))
		var bump := (sin(a * 5.0 + s) * 0.6 + sin(a * 9.0 + s * 2.0) * 0.4) * up
		var row: Array = []
		var inside := Models.CAVE_INSIDE.lightened(0.08)
		row.append([Vector3(arch.x * 1.32, arch.y * 1.22, 5.4), inside])
		for z in [4.6, 3.4, 2.2, 1.1, 0.2]:
			var k: float = 1.0 + 0.035 * sin(a * 4.0 + z * 1.7 + s) * up
			row.append([Vector3(arch.x * k, arch.y * k, z), Models.CAVE_ROCK.lerp(inside, smoothstep(0.0, 3.0, z))])
		var lip := Vector3(arch.x * 1.03, arch.y * 1.02, -0.45 + bump * 0.2)
		# its edge lies on the ground above the hole, which is almost a rectangle
		var u := signf(cos(a)) * pow(absf(cos(a)), 0.5) * 3.3
		var out := Vector3(u, pow(maxf(sin(a), 0.0), 0.5) * (top_at.call(u) + 0.2) - 0.1, 0.8)
		var bend := Vector3(arch.x * 1.45, arch.y * 1.3, -0.75 + bump * 0.35)
		for k in 9:
			var t := k / 8.0
			var p := lip.lerp(bend, t).lerp(bend.lerp(out, t), t)
			var w := at * p
			var ground := WorldBuilder._ground_color(gen, w, slope, noises[0], noises[1])
			var rock := Models.CAVE_ROCK.lightened(0.05 + 0.04 * sin(a * 6.0 + t * 4.0 + s))
			row.append([p, rock.lerp(ground, smoothstep(0.15, 0.85, t))])
		# and ends below it
		row.append([Vector3(u * 1.05, out.y - 0.6, 2.0), row[-1][1]])
		rows.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for n in N:
		for q in rows[0].size() - 1:
			for v in [rows[n][q], rows[n][q + 1], rows[n + 1][q + 1], rows[n][q], rows[n + 1][q + 1], rows[n + 1][q]]:
				st.set_color(v[1])
				st.add_vertex(v[0])
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, MeshBuilder.material())
	return mesh
