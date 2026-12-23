class_name ChunkWorld
extends Node3D
## Streams the endless world around a focus point (the player): chunks within RADIUS are
## built (ground, collision, trees, stones, sticks), the nearest ones also get grass, and
## chunks that fall behind are freed. Building is spread over frames with a time budget
## so walking never stutters.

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


func setup(p_gen: WorldGen, added: Callable = Callable(), removed: Callable = Callable()) -> void:
	gen = p_gen
	node_added = added
	node_removed = removed
	# build the cave shapes once up front instead of mid-walk
	for k in 6:
		Models.cave(k).free()


## Synchronously builds everything within `radius` chunks (call before the player spawns).
func load_now(pos: Vector3, radius: int = 1) -> void:
	var c := WorldGen.chunk_of(pos.x, pos.z)
	for dx in range(-radius, radius + 1):
		for dz in range(-radius, radius + 1):
			var cc := c + Vector2i(dx, dz)
			if not _chunks.has(cc):
				_load(cc)
			if maxi(absi(dx), absi(dz)) <= GRASS_RADIUS:
				_add_grass(cc)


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


func _load(cc: Vector2i) -> void:
	var root := Node3D.new()
	root.name = "Chunk_%d_%d" % [cc.x, cc.y]
	var ch := WorldBuilder.ChunkHeights.new(gen, cc)
	root.add_child(WorldBuilder.build_chunk_terrain(gen, ch))
	WorldBuilder.build_chunk_cave(gen, cc, root)
	var ids: Array = []
	for n in gen.chunk_nodes(cc):
		var body := WorldBuilder.make_resource_node(n)
		root.add_child(body)
		ids.append(int(n.id))
		if node_added.is_valid():
			node_added.call(int(n.id), body)
	add_child(root)
	_chunks[cc] = {"root": root, "heights": ch, "grass": null, "ids": ids}


func _add_grass(cc: Vector2i) -> void:
	var rec: Dictionary = _chunks.get(cc, {})
	if rec.is_empty() or rec.grass != null:
		return
	var g: Node3D = WorldBuilder.build_chunk_grass(gen, cc, rec.heights)
	if g == null:
		g = Node3D.new() # marker: this chunk has no grass
	rec.root.add_child(g)
	rec.grass = g
