extends CharacterBody3D
## Local third-person stick player: movement, camera, attacking/mining, placing, picking up.

const ServerLogic := preload("res://scripts/server/server.gd")
const WALK := 4.5
const SPRINT := 7.5
const JUMP := 5.2
const GRAVITY := 16.0

var game
var model: Stickman
var yaw := 0.0
var pitch := -0.25
var spring: SpringArm3D
var camera: Camera3D

var _send_acc := 0.0
var _attack_cd := 0.0
var _ghost: Node3D
var _ghost_type := ""
var _ghost_rot := 0.0
var _ghost_ok := false
var _ghost_key := Vector3.INF
var _ghost_y := 0.0
var _moving := 0.0
var sitting := false


func _ready() -> void:
	collision_layer = 1
	collision_mask = 1
	floor_snap_length = 0.3 # stay on the stairs when running down
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	model = Stickman.new()
	add_child(model)
	var pivot := Node3D.new()
	pivot.name = "CamPivot"
	pivot.position = Vector3(0, 1.6, 0)
	add_child(pivot)
	spring = SpringArm3D.new()
	spring.spring_length = 4.6
	spring.margin = 0.3
	spring.position = Vector3(0.55, 0, 0)
	spring.add_excluded_object(get_rid())
	pivot.add_child(spring)
	camera = Camera3D.new()
	camera.fov = 70
	camera.current = true
	spring.add_child(camera)
	yaw = rotation.y
	rotation = Vector3.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if game.ui_open():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := Settings.mouse_sensitivity * 0.01
		yaw -= event.relative.x * sens
		pitch -= event.relative.y * sens * (-1.0 if Settings.invert_y else 1.0)
		pitch = clampf(pitch, -1.25, 0.7)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
			return
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				game.select_slot(posmod(Net.selected - 1, Items.HOTBAR_SIZE))
			MOUSE_BUTTON_WHEEL_DOWN:
				game.select_slot(posmod(Net.selected + 1, Items.HOTBAR_SIZE))
	for k in Items.HOTBAR_SIZE:
		if event.is_action_pressed("slot_%d" % (k + 1)):
			game.select_slot(k)
	if event.is_action_pressed("interact"):
		_interact()
	if event.is_action_pressed("use"):
		_use()
	if event.is_action_pressed("rotate_build"):
		_ghost_rot += PI / 4.0


## Sits down on a chair at this place, facing its front.
func sit(pos: Vector3, rot: float) -> void:
	sitting = true
	model.sitting = true
	model.speed_factor = 0.0
	velocity = Vector3.ZERO
	global_position = pos
	model.rotation.y = rot


func stand_up() -> void:
	if not sitting:
		return
	sitting = false
	model.sitting = false
	# next to the chair, not inside it
	global_position += Basis(Vector3.UP, model.rotation.y) * Vector3(0, 0.05, -0.85)


## Moat: walk slowly on the ground, hold jump to swim up and to climb out over the bank.
## Returns how much slower the water makes the player.
func _swim(locked: bool) -> float:
	var water: float = game.gen.water_y(global_position.x, global_position.z)
	if is_nan(water) or global_position.y > water + 1.2:
		return 1.0
	var deep := water - global_position.y
	var climb := false
	for k in get_slide_collision_count():
		var hit := get_slide_collision(k)
		if hit.get_collider() and hit.get_collider().get_meta("kind", "") == "ground" and hit.get_normal().y < 0.75:
			climb = true
	if Input.is_action_pressed("jump") and not locked and (climb or deep > 1.0):
		velocity.y = 3.5
	elif deep > 0.4:
		velocity.y = maxf(velocity.y, -1.5)
	return 0.6 if deep > 0.4 else 1.0


func _physics_process(delta: float) -> void:
	var locked: bool = game.ui_open()
	spring.get_parent().rotation = Vector3(pitch, yaw, 0)
	if sitting:
		_moving = -1.0
		if not locked and (Input.is_action_just_pressed("jump") or Input.get_vector("move_left", "move_right", "move_forward", "move_back") != Vector2.ZERO):
			stand_up()
		model.set_held(Net.held_item_id())
		_update_ghost()
		_send_state(delta)
		return
	var input := Vector2.ZERO
	if not locked:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (Basis(Vector3.UP, yaw) * Vector3(input.x, 0, input.y))
	var spd := SPRINT if Input.is_action_pressed("sprint") and not locked else WALK
	if Net.hunger <= 0.0:
		spd *= 0.55
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("jump") and not locked:
		velocity.y = JUMP
	spd *= _swim(locked)
	velocity.x = move_toward(velocity.x, dir.x * spd, 40.0 * delta)
	velocity.z = move_toward(velocity.z, dir.z * spd, 40.0 * delta)
	move_and_slide()
	# fell through the ground (e.g. into a chunk that wasn't built yet): put back on top
	var floor_y: float = game.gen.floor_at(global_position)
	if global_position.y < floor_y - 6.0:
		global_position.y = floor_y + 1.0
		velocity = Vector3.ZERO
	var hspeed := Vector2(velocity.x, velocity.z).length()
	_moving = clampf(hspeed / SPRINT, 0.0, 1.0)
	model.speed_factor = lerpf(model.speed_factor, _moving if is_on_floor() else 0.2, 0.2)
	if hspeed > 0.3:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-velocity.x, -velocity.z), 12.0 * delta)
	elif model.is_attacking() or _ghost != null:
		model.rotation.y = lerp_angle(model.rotation.y, yaw, 12.0 * delta)
	model.set_held(Net.held_item_id())
	# attack / place (hold to keep swinging)
	_attack_cd -= delta
	if not locked and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_pressed("attack") and _attack_cd <= 0.0:
		_primary()
	_update_ghost()
	_send_state(delta)


func _send_state(delta: float) -> void:
	_send_acc += delta
	if _send_acc >= 1.0 / 15.0:
		_send_acc = 0.0
		Net.c_state.rpc_id(1, global_position, model.rotation.y, _moving)


func _primary() -> void:
	var held := Net.held_item_id()
	if held != "" and Items.def(held).kind == "placeable":
		_attack_cd = 0.5
		if _ghost and _ghost_ok:
			Net.c_place.rpc_id(1, Net.selected, _ghost.global_position, _ghost.rotation.y)
			Audio.play("place")
		elif _ghost:
			Audio.play("click")
			game.hud.toast("TOAST_CANT_PLACE")
		return
	_attack_cd = Items.attack_pause(held)
	model.rotation.y = yaw
	model.play_attack()
	var hit := aim()
	var kind := ""
	var id := -1
	if not hit.is_empty():
		var col: Object = hit.collider
		var reach: float = Items.shape(held).get("reach", 0.0) if col.get_meta("kind", "") == "animal" else 0.0
		if col.has_meta("kind") and global_position.distance_to(hit.position) <= Items.REACH + 0.5 + reach:
			kind = col.get_meta("kind")
			id = col.get_meta("id", -1)
	if kind == "" or kind == "cave":
		# in narrow tunnels the camera is close to the wall and the crosshair hits that
		var ore: Dictionary = game.ore_ahead(global_position, yaw)
		if not ore.is_empty():
			kind = ore.type
			id = ore.id
	if kind in ["tree", "big_tree"]:
		Audio.play("chop")
	elif Items.is_pickup(kind):
		Audio.play("pickup")
	elif Items.NODES.has(kind):
		Audio.play("mine")
	elif kind == "animal":
		Audio.play("hit")
	else:
		kind = ""
	Net.c_attack.rpc_id(1, kind, id)


## Ray from the camera through the crosshair.
func aim(max_dist: float = 12.0, areas: bool = true) -> Dictionary:
	var from := camera.global_position
	var to := from + -camera.global_transform.basis.z * (spring.spring_length + max_dist)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	q.collide_with_areas = areas
	q.collision_mask = 1 | 2
	return get_world_3d().direct_space_state.intersect_ray(q)


func _interact() -> void:
	if sitting:
		stand_up()
		return
	var drop: int = game.nearest_drop(global_position, 2.8)
	if drop >= 0:
		Net.c_pickup.rpc_id(1, drop)
		Audio.play("pickup")
		return
	var small: Dictionary = game.nearest_pickup(global_position, 2.2)
	if not small.is_empty():
		Net.c_attack.rpc_id(1, String(small.type), int(small.id))
		Audio.play("pickup")
		return
	var fire: Dictionary = game.nearest_building(global_position, "campfire", 3.8)
	var cooking := Items.def(Net.held_item_id()).has("cooks_to") and not fire.is_empty()
	var use: Dictionary = game.nearest_use(global_position)
	if not cooking and not use.is_empty():
		match use.kind:
			"door", "bridge":
				Net.c_door.rpc_id(1, int(use.building.id), use.idx)
			"chest":
				Net.c_chest_open.rpc_id(1, int(use.building.id))
			"chair":
				game.sit_down(use.building)
			"anvil":
				game.open_anvil()
		return
	if not cooking and game.station_in_reach():
		game.open_station()
		return
	var site: Dictionary = game.nearest_site(global_position)
	if not cooking and not site.is_empty():
		Net.c_contribute.rpc_id(1, int(site.id))
		Audio.play("place")
		return
	if not fire.is_empty():
		Net.c_cook.rpc_id(1, int(fire.id))
		if Items.def(Net.held_item_id()).has("cooks_to"):
			Audio.play("sizzle")


func _use() -> void:
	var held := Net.held_item_id()
	if held != "" and Items.def(held).kind == "food":
		Net.c_eat.rpc_id(1, Net.selected)
		Audio.play("eat")


func _update_ghost() -> void:
	var held := Net.held_item_id()
	var want := held if held != "" and Items.def(held).kind == "placeable" else ""
	if want != _ghost_type:
		if _ghost:
			_ghost.queue_free()
			_ghost = null
		_ghost_type = want
		_ghost_key = Vector3.INF
		if want != "":
			_ghost = _make_ghost(want)
			game.add_child(_ghost)
	if _ghost == null:
		return
	var hit := aim(10.0, false)
	var p: Vector3
	var indoor: bool = Items.def(_ghost_type).get("indoor", false)
	var on: String = "" if hit.is_empty() else String(hit.collider.get_meta("kind", ""))
	if (on == "ground" or Items.is_pickup(on) or indoor and on == "building" and hit.normal.y > 0.9) and global_position.distance_to(hit.position) < 10.0:
		p = hit.position
	else:
		p = global_position + Basis(Vector3.UP, yaw) * Vector3(0, 0, -4.5)
	var rot := yaw + _ghost_rot
	# terrain sampling under big footprints is not free: redo it only when the ghost moved
	var key := Vector3(snappedf(p.x, 0.1), snappedf(rot, 0.02), snappedf(p.z, 0.1))
	if indoor:
		# chests also stand on the floors of houses and castles
		var fy: float = ServerLogic.indoor_y(game._buildings, p, rot)
		if is_nan(fy):
			fy = p.y if not ServerLogic.building_at(game._buildings, p).is_empty() else game.gen.building_y(_ghost_type, p.x, p.z, rot)
		_ghost_y = fy
	elif key != _ghost_key:
		_ghost_key = key
		_ghost_y = game.gen.building_y(_ghost_type, p.x, p.z, rot)
		if Items.def(_ghost_type).get("raised", false):
			Models.add_supports(_ghost, game.gen, _ghost_type, Vector3(p.x, _ghost_y, p.z), rot, false)
			_ghost.set_meta("init", false)
	p.y = _ghost_y
	if indoor and not game.placement_ok(_ghost_type, p, rot):
		# too close to a wall or railing: slide to a free spot next to it
		for k in 24:
			var q := p + Vector3(0.15 * (1 + k / 8), 0, 0).rotated(Vector3.UP, k * TAU / 8.0)
			if not ServerLogic.building_at(game._buildings, q).is_empty() and game.placement_ok(_ghost_type, q, rot):
				p = q
				break
	_ghost.global_position = p
	_ghost.rotation.y = rot
	var ok: bool = is_nan(game.gen.cave_floor(global_position)) and game.placement_ok(_ghost_type, p, rot) and global_position.distance_to(p) > Items.def(_ghost_type).radius * 0.6
	if ok != _ghost_ok or _ghost.get_meta("init", false) == false:
		_ghost_ok = ok
		_ghost.set_meta("init", true)
		_paint_ghost(_ghost, Models.ghost_material(ok))


func _make_ghost(type: String) -> Node3D:
	var b := Models.building(type)
	var root := Node3D.new()
	for c in b.get_children():
		if c is CollisionShape3D:
			continue
		b.remove_child(c)
		root.add_child(c)
		for part in c.find_children("*", "CollisionShape3D", true, false):
			part.free() # doors have their own
		if c is OmniLight3D:
			c.visible = false
	b.free()
	return root


func _paint_ghost(n: Node, mat: Material) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			c.material_override = mat
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_paint_ghost(c, mat)


func ghost_rotation() -> float:
	return yaw + _ghost_rot
