class_name Stickman
extends Node3D
## Procedural stick-figure character (twigs + twine knot, fingers and feet) with simple
## procedural animation. Faces -Z.

const HIP_Y := 0.95
const SHOULDER_Y := 1.4
const LEG_LEN := 0.92
const ARM_LEN := 0.62
const SEAT_Y := 0.6 # hip height on a chair

var speed_factor := 0.0 # 0 idle .. 1 running
var sitting := false # on a chair: hips on the seat, legs forward
var _phase := 0.0
var _attack_t := -1.0
var _held_id := ""

var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var torso: Node3D
var hand_r: Node3D
var held: Node3D


func _init() -> void:
	_build()


static func _limb_mesh(len: float, with_hand: bool, seed_v: int) -> ArrayMesh:
	var key := "limb_%s_%d" % [str(with_hand), int(len * 100)]
	if MeshBuilder.cached(key):
		return MeshBuilder.cached(key)
	var mb := MeshBuilder.new(seed_v)
	var end := Vector3(0, -len, 0)
	mb.stick(Vector3(0, 0.02, 0), end, 0.042, 0.033, Models.BARK, 6)
	# little bark nodules
	mb.add(MeshBuilder.sphere(0.045, 5, 3), Transform3D(Basis(), Vector3(0.01, -len * 0.45, 0)), Models.BARK_DARK, 0.1)
	if with_hand:
		# palm + 3 fingers + thumb (twigs)
		mb.add(MeshBuilder.sphere(0.05, 5, 3), Transform3D(Basis(), end), Models.BARK_DARK, 0.1)
		for k in 3:
			var off := (k - 1) * 0.028
			mb.stick(end, end + Vector3(off * 1.6, -0.11, -0.03), 0.014, 0.009, Models.BARK, 4)
		mb.stick(end, end + Vector3(0.0, -0.05, -0.09), 0.015, 0.01, Models.BARK, 4)
	else:
		# foot: twig pointing forward with toes
		mb.add(MeshBuilder.sphere(0.048, 5, 3), Transform3D(Basis(), end), Models.BARK_DARK, 0.1)
		mb.stick(end + Vector3(0, -0.01, 0.04), end + Vector3(0, -0.02, -0.2), 0.035, 0.028, Models.BARK, 5)
		for k in 3:
			var off := (k - 1) * 0.03
			mb.stick(end + Vector3(off * 0.5, -0.02, -0.19), end + Vector3(off * 1.4, -0.03, -0.27), 0.012, 0.008, Models.BARK, 4)
	return MeshBuilder.store(key, mb.commit())


static func _torso_mesh() -> ArrayMesh:
	if MeshBuilder.cached("torso"):
		return MeshBuilder.cached("torso")
	var mb := MeshBuilder.new(9)
	mb.stick(Vector3(0, -0.05, 0), Vector3(0.01, 0.85, 0), 0.05, 0.042, Models.BARK, 6)
	mb.add(MeshBuilder.cyl(0.05, 0.035, 0.05, 6), Transform3D(Basis(), Vector3(0.01, 0.87, 0)), Color(0.85, 0.8, 0.65)) # cut top
	# twine knot at shoulders
	var knot := TorusMesh.new()
	knot.inner_radius = 0.045
	knot.outer_radius = 0.1
	knot.rings = 8
	knot.ring_segments = 5
	mb.add(knot, Transform3D(Basis(Vector3.FORWARD, 0.4), Vector3(0, SHOULDER_Y - HIP_Y, 0)), Models.TWINE, 0.15, 0.015)
	mb.add(knot, Transform3D(Basis(Vector3.FORWARD, -0.5) * Basis(Vector3.UP, 1.2), Vector3(0, SHOULDER_Y - HIP_Y - 0.02, 0)), Models.TWINE.darkened(0.1), 0.15, 0.015)
	# eyes so you can tell where it looks
	for sx in [-1, 1]:
		mb.add(MeshBuilder.sphere(0.018, 5, 3), Transform3D(Basis(), Vector3(sx * 0.022, 0.72, -0.042)), Color(0.05, 0.05, 0.05), 0.0)
	return MeshBuilder.store("torso", mb.commit())


func _build() -> void:
	torso = Node3D.new()
	torso.position = Vector3(0, HIP_Y, 0)
	torso.add_child(MeshBuilder.mesh_instance(_torso_mesh()))
	add_child(torso)
	var leg_mesh := _limb_mesh(LEG_LEN, false, 4)
	var arm_mesh := _limb_mesh(ARM_LEN, true, 5)
	leg_l = _pivot(Vector3(-0.03, HIP_Y, 0), leg_mesh)
	leg_r = _pivot(Vector3(0.03, HIP_Y, 0), leg_mesh)
	arm_l = _pivot(Vector3(-0.07, SHOULDER_Y, 0), arm_mesh)
	arm_r = _pivot(Vector3(0.07, SHOULDER_Y, 0), arm_mesh)
	hand_r = Node3D.new()
	hand_r.position = Vector3(0, -ARM_LEN - 0.02, 0)
	arm_r.add_child(hand_r)


func _pivot(pos: Vector3, mesh: ArrayMesh) -> Node3D:
	var p := Node3D.new()
	p.position = pos
	p.add_child(MeshBuilder.mesh_instance(mesh))
	add_child(p)
	return p


func set_held(id: String) -> void:
	if id == _held_id:
		return
	_held_id = id
	if held:
		held.queue_free()
		held = null
	if id != "":
		held = Models.held_item(id)
		var kind: String = Items.def(id).get("kind", "")
		if kind in ["tool", "weapon"]:
			# Tool meshes: handle along +Y, head/blade towards +X. In the fist the handle
			# points forward (-Z) and the blade/pick faces down (-Y), the direction of the
			# overhead swing, so it strikes the tree or stone with the edge. The fingers
			# close around the lower end of the handle.
			var grip := Basis(Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0))
			# tilted ~20 degrees up so it is carried head-high instead of pointing straight out
			held.transform = Transform3D(Basis(Vector3.RIGHT, 0.35)) * Transform3D(grip, Vector3(0, -0.07, 0) + grip * Vector3(0, -0.06, 0))
		else:
			held.transform = Transform3D(Basis(), Vector3(0, -0.12, -0.04))
		hand_r.add_child(held)


func play_attack() -> void:
	_attack_t = 0.0


func is_attacking() -> bool:
	return _attack_t >= 0.0


func _process(delta: float) -> void:
	_phase += delta * lerpf(2.0, 11.0, speed_factor)
	var swing := sin(_phase) * 0.75 * speed_factor
	var idle := sin(_phase * 0.5) * 0.04 * (1.0 - speed_factor)
	leg_l.rotation = Vector3(swing, 0, -0.14)
	leg_r.rotation = Vector3(-swing, 0, 0.14)
	arm_l.rotation = Vector3(-swing * 0.8, 0, -0.35 - idle)
	torso.position.y = HIP_Y + absf(cos(_phase)) * 0.04 * speed_factor
	var arm_x := swing * 0.8
	if _attack_t >= 0.0:
		_attack_t += delta / 0.38
		var t := _attack_t
		if t < 0.35:
			arm_x = lerpf(0.0, 2.7, ease(t / 0.35, 0.5))
		elif t < 0.6:
			arm_x = lerpf(2.7, 0.2, ease((t - 0.35) / 0.25, 2.0))
		elif t < 1.0:
			arm_x = lerpf(0.2, 0.0, (t - 0.6) / 0.4)
		else:
			_attack_t = -1.0
	elif _held_id != "":
		arm_x = 0.45 + swing * 0.3
	arm_r.rotation = Vector3(arm_x, 0, 0.35 + idle)
	var drop := 0.0
	if sitting:
		drop = HIP_Y - SEAT_Y
		torso.position.y = SEAT_Y
		leg_l.rotation = Vector3(1.25, 0, -0.1)
		leg_r.rotation = Vector3(1.25, 0, 0.1)
	leg_l.position.y = HIP_Y - drop
	leg_r.position.y = HIP_Y - drop
	arm_l.position.y = SHOULDER_Y - drop
	arm_r.position.y = SHOULDER_Y - drop
