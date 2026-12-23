extends RefCounted
## Grows the tunnel system behind a cave's entrance and answers where its floor and ceiling
## are. A system is a set of round rooms and of tunnels between them. Seen from above they
## never cross (except where they join), so floor and ceiling are functions of (x, z).

const REACH := 47.0 # a system stays inside a circle of this radius ...
const REACH_CENTER := 36.0 # ... whose middle is this far behind the entrance
const MAX_DEPTH := 36.0 # below the entrance
const SLOPE := 0.45 # steepest tunnel
const ROOF := 2.0 # least rock between a ceiling and the ground above
const GAP := 1.5 # least rock between two tunnels
const BUCKET := 8.0
const ENTRANCE_WIDTH := 2.3
const ENTRANCE_HEIGHT := 3.8
const MAX_ORES := 45
const MAX_TUNNELS := 364.0 # metres, all together


## A part of the system: a room (a == b) or a tunnel. ra, rb: radius of the rooms at its ends.
static func _part(a: Vector3, b: Vector3, r: float, h: float, ra := 0.0, rb := 0.0) -> Dictionary:
	return {"a": a, "b": b, "r": r, "h": h, "ra": ra, "rb": rb, "len": Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))}


## Metres from a part's middle line to p, seen from above.
static func _line_distance(part: Dictionary, p: Vector2) -> float:
	var a := Vector2(part.a.x, part.a.z)
	if part.len < 0.01:
		return p.distance_to(a)
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, Vector2(part.b.x, part.b.z)))


## Height of a part's floor beside p. Tunnels only slope between the rooms at their ends.
static func _part_floor(part: Dictionary, p: Vector2) -> float:
	if part.len < 0.01:
		return part.a.y
	var a := Vector2(part.a.x, part.a.z)
	var along := (p - a).dot(Vector2(part.b.x, part.b.z) - a) / float(part.len)
	return lerpf(part.a.y, part.b.y, clampf((along - part.ra) / maxf(part.len - part.ra - part.rb, 0.1), 0.0, 1.0))


## Adds rooms, links, parts, ores and lights to a cave. False if there is no room for one.
static func grow(gen: WorldGen, cave: Dictionary, rng: RandomNumberGenerator, first_id: int) -> bool:
	for attempt in 3:
		if _grow_rooms(gen, cave, rng):
			_index(cave)
			_add_ores(cave, rng, first_id)
			_add_lights(gen, cave, rng)
			return true
	return false


static func _grow_rooms(gen: WorldGen, cave: Dictionary, rng: RandomNumberGenerator) -> bool:
	var dir := Vector2(cave.dir)
	var e: Vector3 = cave.entrance
	var first := e + Vector3(dir.x, 0, dir.y) * 6.0
	# room: p (middle of the floor), r, h, head (direction it was reached in), n (tunnels)
	var rooms: Array = [{"p": first, "r": 2.5, "h": 3.8, "head": dir.angle(), "n": 1}]
	var links: Array = []
	var parts: Array = [_part(e, first, ENTRANCE_WIDTH, ENTRANCE_HEIGHT), _part(first, first, 2.5, 3.8)]
	var center := Vector2(e.x, e.z) + dir * REACH_CENTER
	var wanted := rng.randi_range(12, 17)
	var dug := 0.0
	for k in 260:
		if rooms.size() >= wanted or dug > MAX_TUNNELS - 25.0:
			break
		# mostly go on from the newest room, sometimes branch off somewhere else
		var from := rooms.size() - 1 if rng.randf() < 0.55 else rng.randi_range(0, rooms.size() - 1)
		var parent: Dictionary = rooms[from]
		if parent.n >= 4:
			continue
		var turn: float = 1.3 if parent.r < 3.0 else 2.2
		var head: float = parent.head + rng.randf_range(-turn, turn)
		var r := rng.randf_range(2.3, 2.7) # a bend or junction
		var h := rng.randf_range(3.4, 4.2)
		var kind := rng.randf()
		if kind < 0.3:
			r = rng.randf_range(5.0, 7.5) # hall
			h = rng.randf_range(5.0, 7.5)
		elif kind < 0.65:
			r = rng.randf_range(3.3, 4.6) # small room
			h = rng.randf_range(3.8, 5.0)
		var run := rng.randf_range(8.0, 15.0)
		var dy := -run * rng.randf_range(0.1, SLOPE)
		if rng.randf() < 0.2 or parent.p.y + dy < e.y - MAX_DEPTH:
			dy = run * rng.randf_range(0.0, 0.25)
		var length: float = parent.r + run + r
		var p: Vector3 = parent.p + Vector3(cos(head) * length, dy, sin(head) * length)
		var flat := Vector2(p.x, p.z)
		if flat.distance_to(center) > REACH - r or WorldGen.cave_local(cave, p.x, p.z).y < r + 5.0:
			continue
		var room := _part(p, p, r, h)
		var tunnel := _part(parent.p, p, rng.randf_range(2.0, 2.6), rng.randf_range(3.2, 4.0), parent.r, r)
		var blocked := false
		for part in parts:
			if _line_distance(part, flat) < part.r + r + GAP:
				blocked = true
				break
		if blocked or not _tunnel_fits(gen, cave, tunnel, parts, [parent.p]) or not _room_fits(gen, room):
			continue
		parts.append(tunnel)
		parts.append(room)
		links.append(Vector2i(from, rooms.size()))
		parent.n += 1
		dug += parent.p.distance_to(p)
		rooms.append({"p": p, "r": r, "h": h, "head": head, "n": 1})
	if rooms.size() < 8:
		return false
	# a few more tunnels between rooms that are close, so there are loops
	var loops := 0
	for i in range(1, rooms.size()):
		for j in range(i + 1, rooms.size()):
			var a: Dictionary = rooms[i]
			var b: Dictionary = rooms[j]
			var run: float = Vector2(a.p.x, a.p.z).distance_to(Vector2(b.p.x, b.p.z)) - a.r - b.r
			if loops >= 3 or dug + a.p.distance_to(b.p) > MAX_TUNNELS or run < 4.0 or run > 20.0 or links.has(Vector2i(i, j)) or absf(a.p.y - b.p.y) > run * SLOPE:
				continue
			var tunnel := _part(a.p, b.p, 2.1, 3.3, a.r, b.r)
			if _tunnel_fits(gen, cave, tunnel, parts, [a.p, b.p]):
				parts.append(tunnel)
				links.append(Vector2i(i, j))
				loops += 1
				dug += a.p.distance_to(b.p)
	cave["rooms"] = rooms
	cave["links"] = links
	cave["parts"] = parts
	return true


## Enough rock above a tunnel and between it and the others? joined: rooms it starts/ends at.
static func _tunnel_fits(gen: WorldGen, cave: Dictionary, t: Dictionary, parts: Array, joined: Array) -> bool:
	var a := Vector2(t.a.x, t.a.z)
	var dir: Vector2 = (Vector2(t.b.x, t.b.z) - a) / float(t.len)
	var side := dir.orthogonal() * float(t.r)
	var steps := ceili(t.len / 1.5)
	for k in steps + 1:
		var along: float = t.len * k / steps
		var p := a + dir * along
		var top: float = _part_floor(t, p) + t.h + ROOF
		if gen.height_at(p.x, p.y) < top or gen.height_at(p.x + side.x, p.y + side.y) < top - 1.0 or gen.height_at(p.x - side.x, p.y - side.y) < top - 1.0:
			return false
		if WorldGen.cave_local(cave, p.x, p.y).y < 5.0:
			return false
		if along < t.ra + 2.6 or joined.size() > 1 and along > t.len - t.rb - 2.6:
			continue
		for part in parts:
			if part.len < 0.01 and part.a in joined:
				continue
			if _line_distance(part, p) < part.r + t.r + GAP:
				return false
	return true


static func _room_fits(gen: WorldGen, room: Dictionary) -> bool:
	var top: float = room.a.y + room.h + ROOF
	if gen.height_at(room.a.x, room.a.z) < top:
		return false
	for k in 10:
		var d := Vector2.from_angle(k * TAU / 10.0) * float(room.r)
		if gen.height_at(room.a.x + d.x * 0.5, room.a.z + d.y * 0.5) < top or gen.height_at(room.a.x + d.x, room.a.z + d.y) < top - room.h * 0.4:
			return false
	return true


## Lists the parts by 8 m squares, and the chunks the cave reaches into.
static func _index(cave: Dictionary) -> void:
	var buckets := {}
	var chunks := {}
	var biggest: Dictionary = cave.rooms[0]
	for room in cave.rooms:
		if room.r > biggest.r:
			biggest = room
	for part in cave.parts:
		var m: float = part.r + 2.5
		var lo := Vector2(minf(part.a.x, part.b.x) - m, minf(part.a.z, part.b.z) - m)
		var hi := Vector2(maxf(part.a.x, part.b.x) + m, maxf(part.a.z, part.b.z) + m)
		for i in range(floori(lo.x / BUCKET), floori(hi.x / BUCKET) + 1):
			for j in range(floori(lo.y / BUCKET), floori(hi.y / BUCKET) + 1):
				var mid := Vector2((i + 0.5) * BUCKET, (j + 0.5) * BUCKET)
				if _line_distance(part, mid) > m + BUCKET * 0.71:
					continue
				var key := Vector2i(i, j)
				if not buckets.has(key):
					buckets[key] = []
				buckets[key].append(part)
				chunks[WorldGen.chunk_of(mid.x, mid.y)] = true
	cave["buckets"] = buckets
	cave["chunks"] = chunks
	cave["pos"] = biggest.p


## Vector3(floor height, height of the ceiling above it, q) at (x, z). q is 0 in the middle
## of a tunnel and 1 at its wall, INF where there is nothing near.
static func field(cave: Dictionary, x: float, z: float) -> Vector3:
	var near: Array = cave.buckets.get(Vector2i(floori(x / BUCKET), floori(z / BUCKET)), [])
	var s: float = WorldGen.cave_local(cave, x, z).y
	if near.is_empty() or s < -0.01:
		return Vector3(0, 0, INF)
	var p := Vector2(x, z)
	var q := INF
	var gap := 0.0
	var sum := 0.0
	var weights := 0.0
	for part in near:
		var d: float = _line_distance(part, p) / part.r
		if d > 2.5:
			continue
		q = minf(q, d)
		var inside := maxf(1.0 - d * d, 0.0)
		gap = maxf(gap, part.h * sqrt(inside))
		var w := inside * inside * (4.0 if part.len < 0.01 else 1.0) + 0.00001 * pow(2.51 - d, 6.0)
		sum += w * _part_floor(part, p)
		weights += w
	if q == INF:
		return Vector3(0, 0, INF)
	# uneven rock, but level where the entrance joins on
	var rough := smoothstep(2.0, 6.0, s)
	var bump := (sin(x * 0.9 + z * 0.4) + sin(z * 1.1 - x * 0.5)) * 0.08 * rough
	gap *= 1.0 + (sin(x * 1.3 - z * 0.7) + sin(z * 1.7 + x * 0.6)) * 0.06 * rough
	return Vector3(sum / weights + bump, gap, q)


## The closest point on the wall for a point p just outside.
static func to_wall(cave: Dictionary, p: Vector2) -> Vector2:
	var best := INF
	var out := p
	for part in cave.buckets.get(Vector2i(floori(p.x / BUCKET), floori(p.y / BUCKET)), []):
		var a := Vector2(part.a.x, part.a.z)
		var c := a if part.len < 0.01 else Geometry2D.get_closest_point_to_segment(p, a, Vector2(part.b.x, part.b.z))
		var d := p.distance_to(c)
		if d - part.r < best and d > 0.01:
			best = d - part.r
			out = c + (p - c) / d * float(part.r)
	return out


## Metres from (x, z) to the wall of the closest part whose ceiling is above min_top.
static func distance(cave: Dictionary, x: float, z: float, min_top: float = -INF) -> float:
	var best := INF
	for part in cave.parts:
		if maxf(part.a.y, part.b.y) + part.h > min_top:
			best = minf(best, _line_distance(part, Vector2(x, z)) - part.r)
	return best


## Can something walk straight from a to b inside the cave?
static func clear_line(cave: Dictionary, a: Vector3, b: Vector3) -> bool:
	var steps := ceili(Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)))
	for k in range(1, steps):
		var p := a.lerp(b, float(k) / steps)
		if field(cave, p.x, p.z).z > 0.8:
			return false
	return true


## The room closest to a point, if possible one that can be reached in a straight line.
static func _room_near(cave: Dictionary, p: Vector3) -> int:
	var best := 0
	var bd := INF
	for i in cave.rooms.size():
		var d: float = cave.rooms[i].p.distance_to(p)
		if d < bd or d < bd + 25.0:
			if not clear_line(cave, p, cave.rooms[i].p):
				d += 25.0
			if d < bd:
				bd = d
				best = i
	return best


## Where to walk next on the way from a to b through the tunnels.
static func way(cave: Dictionary, a: Vector3, b: Vector3) -> Vector3:
	if clear_line(cave, a, b):
		return b
	var from := _room_near(cave, a)
	var to := _room_near(cave, b)
	# breadth first search, backwards from the goal
	var next := {to: to}
	var queue: Array = [to]
	while not queue.is_empty() and not next.has(from):
		var i: int = queue.pop_front()
		for l in cave.links:
			if l.x == i or l.y == i:
				var o: int = l.y if l.x == i else l.x
				if not next.has(o):
					next[o] = i
					queue.append(o)
	if not next.has(from):
		return a
	var goal := from
	# cut the corner if the room after the next one can be seen already
	while goal != to and clear_line(cave, a, cave.rooms[next[goal]].p):
		goal = next[goal]
	return cave.rooms[goal].p


## Rooms where golems can appear: all of them, except right behind the entrance.
static func golem_rooms(cave: Dictionary) -> Array:
	var out: Array = []
	for i in range(1, cave.rooms.size()):
		if cave.rooms[i].p.distance_to(cave.entrance) > 10.0:
			out.append(i)
	return out


static func _add_ores(cave: Dictionary, rng: RandomNumberGenerator, first_id: int) -> void:
	var ores: Array = []
	cave["ores"] = ores
	var deepest := 0
	for i in cave.rooms.size():
		if cave.rooms[i].p.y < cave.rooms[deepest].p.y:
			deepest = i
	for i in range(1, cave.rooms.size()):
		var room: Dictionary = cave.rooms[i]
		var count := 1 if rng.randf() < 0.35 else 0
		if room.r > 4.8:
			count = rng.randi_range(3, 5)
		elif room.r > 3.0:
			count = rng.randi_range(1, 3)
		if i == deepest:
			count += 1
		for k in count:
			for attempt in 8:
				var d := Vector2.from_angle(rng.randf() * TAU) * maxf(room.r - rng.randf_range(1.0, 1.8), 1.3)
				# the deepest room always has a gem
				var gem: bool = i == deepest and k == 0
				if _add_ore(cave, rng, first_id, Vector2(room.p.x, room.p.z) + d, gem):
					break
	# some along the tunnels
	for part in cave.parts.slice(2):
		if part.len > 0.01 and rng.randf() < 0.45:
			var a := Vector2(part.a.x, part.a.z)
			var dir: Vector2 = (Vector2(part.b.x, part.b.z) - a) / float(part.len)
			var side := dir.orthogonal() * float(part.r) * (0.72 if rng.randf() < 0.5 else -0.72)
			_add_ore(cave, rng, first_id, a + dir * rng.randf_range(part.ra + 1.5, part.len - part.rb - 1.5) + side, false)


## Adds an ore at p unless it would be in the way. Deeper down there is more gold and gems.
static func _add_ore(cave: Dictionary, rng: RandomNumberGenerator, first_id: int, p: Vector2, gem: bool) -> bool:
	if cave.ores.size() >= MAX_ORES:
		return false
	var f := field(cave, p.x, p.y)
	if f.z > 0.85:
		return false
	for part in cave.parts:
		if part.len > 0.01 and _line_distance(part, p) < 1.35:
			return false
	for o in cave.ores:
		if Vector2(o.pos.x, o.pos.z).distance_to(p) < 1.7:
			return false
	var deep := clampf((cave.entrance.y - f.x) / 30.0, 0.0, 1.0)
	var roll := rng.randf()
	var again := rng.randf()
	var luck := rng.randf()
	if luck < deep * 0.4:
		roll = maxf(roll, again)
	elif deep < 0.25 and luck > 0.5:
		roll = minf(roll, again)
	var type := Items.pick_ore(roll)
	if gem:
		type = Items.GEMS[rng.randi_range(0, Items.GEMS.size() - 1)]
	cave.ores.append({
		"id": first_id + cave.ores.size(),
		"type": type,
		"pos": Vector3(p.x, f.x, p.y),
		"snowy": false,
		"rot": rng.randf() * TAU,
		"scale": rng.randf_range(0.85, 1.15),
		"seed": rng.randi(),
	})
	return true


## Glowing mushrooms: one group per room (more in a hall) and one in every long tunnel.
static func _add_lights(gen: WorldGen, cave: Dictionary, rng: RandomNumberGenerator) -> void:
	var lights: Array = []
	cave["lights"] = lights
	var spots: Array = []
	for room in cave.rooms:
		for k in 3 if room.r > 4.8 else 1:
			spots.append([Vector2(room.p.x, room.p.z), room.r])
	for part in cave.parts.slice(2):
		if part.len - part.ra - part.rb > 9.0:
			var a := Vector2(part.a.x, part.a.z)
			spots.append([a.lerp(Vector2(part.b.x, part.b.z), (part.ra + (part.len - part.ra - part.rb) * 0.5) / part.len), part.r])
	for spot in spots:
		for attempt in 10:
			var p: Vector2 = spot[0] + Vector2.from_angle(rng.randf() * TAU) * float(spot[1]) * 0.82
			var f := field(cave, p.x, p.y)
			var ok := f.z < 0.9 and f.z > 0.6
			for o in cave.ores:
				ok = ok and Vector2(o.pos.x, o.pos.z).distance_to(p) > 1.2
			for l in lights:
				ok = ok and Vector2(l.pos.x, l.pos.z).distance_to(p) > 4.0
			if ok or attempt == 9 and f.z < 0.95:
				# the light must not shine through the ground above
				var reach := minf(5.5 + float(spot[1]) * 0.9, gen.height_at(p.x, p.y) - f.x - 1.0)
				lights.append({"pos": Vector3(p.x, f.x, p.y), "range": reach, "color": rng.randi_range(0, 2), "seed": rng.randi()})
				break
