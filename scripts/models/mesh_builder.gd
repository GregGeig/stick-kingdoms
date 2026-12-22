class_name MeshBuilder
extends RefCounted
## Merges primitive meshes into one flat-shaded, vertex-coloured ArrayMesh.
## Gives the whole game its low-poly faceted look with a single material.

static var _material: StandardMaterial3D
static var _cache := {}

var st := SurfaceTool.new()
var _tri_counter := 0
var rng_seed := 1


func _init(p_seed: int = 1) -> void:
	rng_seed = p_seed
	st.begin(Mesh.PRIMITIVE_TRIANGLES)


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.95
		_material.metallic_specular = 0.2
	return _material


static func hash3(v: Vector3, s: int) -> float:
	var h := sin(v.x * 12.9898 + v.y * 78.233 + v.z * 37.719 + float(s) * 0.731) * 43758.5453
	return h - floor(h) # 0..1


static func cached(key: String) -> ArrayMesh:
	return _cache.get(key)


static func store(key: String, m: ArrayMesh) -> ArrayMesh:
	_cache[key] = m
	return m


## Add a primitive mesh. jitter = per-triangle colour variation, wobble = vertex displacement.
func add(mesh: Mesh, xf: Transform3D, col: Color, jitter: float = 0.06, wobble: float = 0.0) -> MeshBuilder:
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		idx.resize(verts.size())
		for k in verts.size():
			idx[k] = k
	var tri_col := col
	for k in idx.size():
		if k % 3 == 0:
			_tri_counter += 1
			var r := hash3(Vector3(_tri_counter, k, 0), rng_seed) - 0.5
			tri_col = col.lightened(r * jitter * 2.0) if r > 0 else col.darkened(-r * jitter * 2.0)
		var v: Vector3 = verts[idx[k]]
		if wobble > 0.0:
			v += Vector3(hash3(v, rng_seed) - 0.5, hash3(v, rng_seed + 7) - 0.5, hash3(v, rng_seed + 13) - 0.5) * wobble
		st.set_color(tri_col)
		st.add_vertex(xf * v)
	return self


## Adds a raw triangle (counter-clockwise seen from the front, Godot convention: clockwise).
func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)


func is_empty() -> bool:
	return _tri_counter == 0


func commit() -> ArrayMesh:
	st.generate_normals()
	var m := st.commit()
	m.surface_set_material(0, material())
	return m


# ---------- primitive helpers ----------

static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func cyl(r_bottom: float, r_top: float, h: float, segs: int = 6) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r_bottom
	c.top_radius = r_top
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c


static func sphere(r: float, segs: int = 6, rings: int = 4, h: float = -1.0) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0 if h < 0 else h
	s.radial_segments = segs
	s.rings = rings
	return s


static func prism(size: Vector3) -> PrismMesh:
	var p := PrismMesh.new()
	p.size = size
	return p


## Transform for a stick going from a to b (cylinder axis = +Y).
static func between(a: Vector3, b: Vector3) -> Transform3D:
	var dir := b - a
	var len := dir.length()
	var up := dir / len
	var basis := Basis()
	if absf(up.dot(Vector3.UP)) > 0.999:
		basis = Basis.IDENTITY if up.y > 0 else Basis(Vector3.RIGHT, PI)
	else:
		var axis := Vector3.UP.cross(up).normalized()
		basis = Basis(axis, Vector3.UP.angle_to(up))
	return Transform3D(basis, (a + b) * 0.5)


func stick(a: Vector3, b: Vector3, r0: float, r1: float, col: Color, segs: int = 5, jitter: float = 0.08) -> MeshBuilder:
	var h := a.distance_to(b)
	return add(cyl(r0, r1, h, segs), between(a, b), col, jitter)


static func mesh_instance(m: Mesh, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
