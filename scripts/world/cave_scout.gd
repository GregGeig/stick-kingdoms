extends RefCounted
## Finds the caves around players in a thread, before the game needs them. Finding them is slow
## enough to make the game stutter, and to make the server miss hits. The thread has a WorldGen
## of its own; what it found is handed over in poll().

var _gen: WorldGen
var _own: WorldGen
var _radius: int
var _task := -1
var _found := {}
var _center: Vector2i # what the thread is working on
var _wanted: Array = [] # Vector2i
var _done := {} # Vector2i -> true


func _init(gen: WorldGen, radius: int) -> void:
	_gen = gen
	_own = WorldGen.new(gen.seed_value)
	_radius = radius


## True if everything around chunk c is known. If not, it will be looked at soon.
func ready(c: Vector2i) -> bool:
	if _done.has(c):
		return true
	if not _wanted.has(c) and (_task < 0 or _center != c):
		_wanted.append(c)
	return false


## Call this every frame.
func poll() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		finish()
		_gen.adopt(_found)
		if _done.size() > 2000: # the caches of WorldGen are limited too
			_done.clear()
		_done[_center] = true
	if not _wanted.is_empty():
		_center = _wanted.pop_front()
		_task = WorkerThreadPool.add_task(_work)


func _work() -> void:
	_found = _own.scout(_center, _radius)


## Waits for the thread. Call this before the scout is thrown away.
func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
