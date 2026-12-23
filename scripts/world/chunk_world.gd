class_name ChunkWorld
extends Node3D
## Streams the endless world around a focus point (the player): chunks within RADIUS are
## built (ground, collision, trees, stones, sticks), the nearest ones also get grass, and
## chunks that fall behind are freed. Building is spread over frames with a time budget
## so walking never stutters.

const CaveScout := preload("res://scripts/world/cave_scout.gd")
const RADIUS := 7 # chunks (32 m each); depth fog hides the edge
const GRASS_RADIUS := 2
const FRAME_BUDGET_MS := 5.0

var gen: WorldGen
## Called with (id: int, body: StaticBody3D) when a tree/stone is created, and with
## (id: int) when it is freed, so the game can track and animate them.
var node_added := Callable()
var node_removed := Callable()

var _chunks := {} # Vector2i -> {root, heights, grass, ids}
var _center := Vector2i(1 << 30, 0)
var _queue: Array = [] # Vector2i, nearest first
var _cave_jobs := {} # Vector2i -> {task, cave, out}: caves a thread is working on
var _bare_caves: Array = [] # [cave, its body]: still without mushrooms and entrance
var _scout: CaveScout


func setup(p_gen: WorldGen, added: Callable = Callable(), removed: Callable = Callable()) -> void:
	gen = p_gen
	_scout = CaveScout.new(gen, RADIUS + 5)
	node_added = added
	node_removed = removed
	# build the ore and big tree models once up front instead of mid-walk
	for k in Models.BIG_TREE_KINDS:
		Models.big_tree_mesh(k)
	for type in Items.ORES:
		for k in 5:
			Models._ore_meshes(type, k)


## Synchronously builds everything within `radius` chunks (call before the player spawns).
## Caves that start there but aren't below pos can still take a moment.
func load_now(pos: Vector3, radius: int = 1) -> void:
	var c := WorldGen.chunk_of(pos.x, pos.z)
	for dx in range(-radius, radius + 1):
		for dz in range(-radius, radius + 1):
			var cc := c + Vector2i(dx, dz)
			if not _chunks.has(cc):
				_load(cc)
			if maxi(absi(dx), absi(dz)) <= GRASS_RADIUS:
				_add_grass(cc)
				_add_flowers(cc)
	_load_caves(c)


## A cave is built with the chunk of its entrance: makes sure that those below chunk c
## are there, without leaving them to the thread.
func _load_caves(c: Vector2i) -> void:
	for cave in gen.caves_below(c):
		var cc := WorldGen.chunk_of(cave.entrance.x, cave.entrance.z)
		if not _chunks.has(cc):
			_load(cc)
		_finish_cave(cc)
	while not _bare_caves.is_empty():
		_finish_details()


## Starts building the cave that begins in a chunk (if any).
func _start_cave(cc: Vector2i) -> void:
	var cave := gen.chunk_cave(cc)
	if cave.is_empty() or _cave_jobs.has(cc):
		return
	var out: Array = []
	var task := WorkerThreadPool.add_task(func() -> void: out.append(WorldBuilder.CaveModel.prepare(cave)))
	_cave_jobs[cc] = {"task": task, "cave": cave, "out": out}


## Waits for a cave's thread and puts the cave into its chunk (if that is still there).
func _finish_cave(cc: Vector2i) -> void:
	if not _cave_jobs.has(cc):
		return
	var job: Dictionary = _cave_jobs[cc]
	_cave_jobs.erase(cc)
	WorkerThreadPool.wait_for_task_completion(job.task)
	if _chunks.has(cc):
		var body: StaticBody3D = WorldBuilder.CaveModel.build(job.cave, job.out[0])
		_chunks[cc].root.add_child(body)
		_bare_caves.append([job.cave, body])


func _finish_details() -> void:
	var next: Array = _bare_caves.pop_front()
	if is_instance_valid(next[1]):
		WorldBuilder.CaveModel.add_details(gen, next[0], next[1])


func _exit_tree() -> void:
	if _scout:
		_scout.finish()
	for job in _cave_jobs.values():
		WorkerThreadPool.wait_for_task_completion(job.task)
	_cave_jobs.clear()


## Call every frame with the player's position.
func update_focus(pos: Vector3) -> void:
	var c := WorldGen.chunk_of(pos.x, pos.z)
	if c != _center:
		_center = c
		_unload_far()
		_rebuild_queue()
		# never let the player stand on a missing chunk (e.g. after a respawn teleport)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				if not _chunks.has(c + Vector2i(dx, dz)):
					_load(c + Vector2i(dx, dz))
		_load_caves(c)
	_scout.ready(_center)
	_scout.poll()
	# one step of one cave per frame
	if not _bare_caves.is_empty():
		_finish_details()
		return
	for cc in _cave_jobs.keys():
		if WorkerThreadPool.is_task_completed(_cave_jobs[cc].task):
			_finish_cave(cc)
			return
	var start := Time.get_ticks_usec()
	var budget := FRAME_BUDGET_MS * 1000.0
	# grass first for the chunks right around the player
	for dx in range(-GRASS_RADIUS, GRASS_RADIUS + 1):
		for dz in range(-GRASS_RADIUS, GRASS_RADIUS + 1):
			var cc := _center + Vector2i(dx, dz)
			if _chunks.has(cc) and _chunks[cc].grass == null:
				_add_grass(cc)
				if Time.get_ticks_usec() - start > budget:
					return
			elif _chunks.has(cc) and not _chunks[cc].flowers:
				_add_flowers(cc)
				if Time.get_ticks_usec() - start > budget:
					return
	while not _queue.is_empty() and Time.get_ticks_usec() - start < budget:
		var next: Vector2i = _queue.pop_front()
		if not _chunks.has(next):
			_load(next)


## Builds the chunks within r metres again after the terrain changed there.
func rebuild(pos: Vector3, r: float) -> void:
	var lo := WorldGen.chunk_of(pos.x - r, pos.z - r)
	var hi := WorldGen.chunk_of(pos.x + r, pos.z + r)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var cc := Vector2i(cx, cz)
			if not _chunks.has(cc):
				continue
			var rec: Dictionary = _chunks[cc]
			for id in rec.ids:
				if node_removed.is_valid():
					node_removed.call(id)
			remove_child(rec.root)
			rec.root.queue_free()
			_chunks.erase(cc)
			_load(cc)


func is_loaded(pos: Vector3) -> bool:
	return _chunks.has(WorldGen.chunk_of(pos.x, pos.z))


func loaded_count() -> int:
	return _chunks.size()


func _rebuild_queue() -> void:
	_queue.clear()
	for dx in range(-RADIUS, RADIUS + 1):
		for dz in range(-RADIUS, RADIUS + 1):
			if dx * dx + dz * dz > RADIUS * RADIUS:
				continue
			var cc := _center + Vector2i(dx, dz)
			if not _chunks.has(cc):
				_queue.append(cc)
	var center := _center
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - center).length_squared() < (b - center).length_squared())


func _unload_far() -> void:
	var limit := (RADIUS + 1) * (RADIUS + 1)
	for cc in _chunks.keys():
		var d: Vector2i = cc - _center
		var rec: Dictionary = _chunks[cc]
		if d.length_squared() > limit:
			for id in rec.ids:
				if node_removed.is_valid():
					node_removed.call(id)
			rec.root.queue_free()
			_chunks.erase(cc)
		elif rec.grass != null and maxi(absi(d.x), absi(d.y)) > GRASS_RADIUS + 2:
			# far from the player: drop the grass again (it would be faded out anyway)
			if is_instance_valid(rec.grass):
				rec.grass.queue_free()
			rec.grass = null
			rec.flowers = false


func _load(cc: Vector2i) -> void:
	var root := Node3D.new()
	root.name = "Chunk_%d_%d" % [cc.x, cc.y]
	var ch := WorldBuilder.ChunkHeights.new(gen, cc)
	root.add_child(WorldBuilder.build_chunk_terrain(gen, ch))
	var ids: Array = []
	for n in gen.chunk_nodes(cc):
		var body := WorldBuilder.make_resource_node(n)
		root.add_child(body)
		ids.append(int(n.id))
		if node_added.is_valid():
			node_added.call(int(n.id), body)
	add_child(root)
	_chunks[cc] = {"root": root, "heights": ch, "grass": null, "flowers": false, "ids": ids}
	_start_cave(cc)


func _add_grass(cc: Vector2i) -> void:
	var rec: Dictionary = _chunks.get(cc, {})
	if rec.is_empty() or rec.grass != null:
		return
	var g: Node3D = WorldBuilder.build_chunk_grass(gen, cc, rec.heights)
	if g == null:
		g = Node3D.new() # marker: this chunk has no grass
	rec.root.add_child(g)
	rec.grass = g


## After the grass, in a step of its own: both together take too long for one frame.
func _add_flowers(cc: Vector2i) -> void:
	var rec: Dictionary = _chunks.get(cc, {})
	if rec.is_empty() or rec.flowers:
		return
	rec.flowers = true
	if rec.grass is MultiMeshInstance3D:
		WorldBuilder.add_flowers(gen, cc, rec.heights, rec.grass)
