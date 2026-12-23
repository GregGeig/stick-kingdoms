class_name Items
extends RefCounted
## Static item + recipe definitions shared by client and server.

const HOTBAR_SIZE := 5
const BACKPACK_SIZE := 16
const TOTAL_SLOTS := HOTBAR_SIZE + BACKPACK_SIZE

## How close you must stand to a tool station to open it with E. Tools can only be
## crafted from its menu; the server allows a little more distance for lag.
const STATION_USE_RANGE := 3.2
const REACH := 4.0

# kind: resource | tool | weapon | food | placeable
const DEFS := {
	"wood": {"kind": "resource", "stack": 64, "icon": Color(0.55, 0.36, 0.2)},
	"stone": {"kind": "resource", "stack": 64, "icon": Color(0.55, 0.55, 0.58)},
	# found in caves
	"iron": {"kind": "resource", "stack": 64, "icon": Color(0.78, 0.62, 0.52)},
	"copper": {"kind": "resource", "stack": 64, "icon": Color(0.85, 0.48, 0.25)},
	"gold": {"kind": "resource", "stack": 64, "icon": Color(1.0, 0.8, 0.2)},
	"diamond": {"kind": "resource", "stack": 64, "icon": Color(0.6, 0.95, 1.0)},
	"emerald": {"kind": "resource", "stack": 64, "icon": Color(0.15, 0.85, 0.4)},
	"ruby": {"kind": "resource", "stack": 64, "icon": Color(0.95, 0.12, 0.25)},
	"axe": {"kind": "tool", "stack": 1, "durability": 20, "harvests": "tree"},
	"pickaxe": {"kind": "tool", "stack": 1, "durability": 20, "harvests": "stone"},
	"sword": {"kind": "weapon", "stack": 1, "durability": 50},
	"raw_beef": {"kind": "food", "stack": 16, "food": 5, "cooks_to": "cooked_beef"},
	"cooked_beef": {"kind": "food", "stack": 16, "food": 40},
	"raw_chicken": {"kind": "food", "stack": 16, "food": 4, "cooks_to": "cooked_chicken"},
	"cooked_chicken": {"kind": "food", "stack": 16, "food": 25},
	# raised: stands on the highest ground under it, with supports down to the ground below.
	# slope: the most the ground under it may rise and fall (metres).
	"house": {"kind": "placeable", "stack": 4, "radius": 3.6, "foot": Vector2(2.4, 2.4), "raised": true, "slope": 2.6},
	# A castle is placed as a see-through building site. Players bring build_cost to it
	# (E) and it turns solid once everything has arrived. Trees and stones under it vanish.
	"castle": {"kind": "placeable", "stack": 1, "radius": 9.6, "foot": Vector2(8.7, 8.7), "raised": true, "slope": 4.0, "clears": true,
		"build_cost": {"stone": 300, "wood": 150, "iron": 20, "gold": 3, "diamond": 5}},
	"workbench": {"kind": "placeable", "stack": 4, "radius": 1.6, "foot": Vector2(0.95, 0.5)},
	"campfire": {"kind": "placeable", "stack": 4, "radius": 1.1, "foot": Vector2(0.9, 0.9)},
	# indoor: may also stand on the floors of a house or a finished castle
	"chest": {"kind": "placeable", "stack": 4, "radius": 0.6, "foot": Vector2(0.45, 0.3), "indoor": true},
}

# Order = order shown in the crafting list.
const RECIPES := [
	{"id": "house", "cost": {"stone": 2, "wood": 4}, "station": false},
	{"id": "castle", "cost": {}, "station": false},
	{"id": "workbench", "cost": {"stone": 6, "wood": 1}, "station": false},
	{"id": "campfire", "cost": {"wood": 3}, "station": false},
	# needs: only craftable once the kingdom has a finished building of this type
	{"id": "chest", "cost": {"wood": 10, "iron": 3}, "station": false, "needs": "castle"},
	{"id": "sword", "cost": {"stone": 2, "wood": 1}, "station": true},
	{"id": "pickaxe", "cost": {"stone": 1, "wood": 2}, "station": true},
	{"id": "axe", "cost": {"wood": 2, "stone": 1}, "station": true},
]

const ANIMALS := {
	"cow": {"hp": 5, "drop": "raw_beef", "speed": 1.4},
	"chicken": {"hp": 3, "drop": "raw_chicken", "speed": 1.8},
	# night enemy: a small dark bush that hops after players
	"shadow": {"hp": 6, "drop": "wood", "speed": 3.0, "damage": 9, "hostile": true},
}
const ANIMAL_TYPES := ["cow", "chicken", "shadow"]

const MAX_HP := 100.0

# Day/night: one full cycle in seconds; t in [0,1). Night is NIGHT_START..NIGHT_END.
const DAY_LENGTH := 600.0
const NIGHT_START := 0.62
const NIGHT_END := 0.97


static func is_night(t: float) -> bool:
	return t >= NIGHT_START and t < NIGHT_END

## Damage to cows and chickens (they have hp * HUNT_SWORD): other tools need twice as many
## hits as a sword, bare hands (or any other item) three times as many.
const HUNT_SWORD := 6
const HUNT_TOOL := 3
const HUNT_HAND := 2


static func hunt_damage(held: String) -> int:
	if held == "sword":
		return HUNT_SWORD
	return HUNT_TOOL if held != "" and def(held).kind == "tool" else HUNT_HAND


const HITS_WITH_TOOL := 4
const HITS_BY_HAND := 10

## Harvestable world objects. tool = the "harvests" value of the tool that works best,
## hits = hits with that tool, hand = can it be broken without the tool (10 hits), n = how many
## items it drops. pickup = lies on the ground and goes straight into the inventory.
const NODES := {
	"tree": {"drop": "wood", "n": 3, "tool": "tree", "hits": 4, "hand": true},
	"stone": {"drop": "stone", "n": 3, "tool": "stone", "hits": 4, "hand": true},
	"stick": {"drop": "wood", "pickup": true},
	"small_rock": {"drop": "stone", "pickup": true},
	"iron": {"drop": "iron", "tool": "stone", "hits": 6, "hand": false},
	"copper": {"drop": "copper", "tool": "stone", "hits": 6, "hand": false},
	"gold": {"drop": "gold", "tool": "stone", "hits": 7, "hand": false},
	"diamond": {"drop": "diamond", "tool": "stone", "hits": 9, "hand": false},
	"emerald": {"drop": "emerald", "tool": "stone", "hits": 9, "hand": false},
	"ruby": {"drop": "ruby", "tool": "stone", "hits": 9, "hand": false},
}
## How often each ore appears in caves (relative weights): iron and copper are common,
## gold is rare, the three gems are the rarest.
const ORE_WEIGHTS := {"iron": 38, "copper": 38, "gold": 12, "diamond": 4, "emerald": 4, "ruby": 4}
const ORES := ["iron", "copper", "gold", "diamond", "emerald", "ruby"]
const GEMS := ["diamond", "emerald", "ruby"]


static func pick_ore(roll: float) -> String:
	var total := 0
	for o in ORE_WEIGHTS:
		total += ORE_WEIGHTS[o]
	var acc := 0.0
	for o in ORES:
		acc += float(ORE_WEIGHTS[o]) / total
		if roll < acc:
			return o
	return ORES[0]


const CHEST_SLOTS := 20

## Things in a building a player can use with E. pos: where it is, in the building's own
## coordinates. reach: how close the player's chest has to be to it.
const USES := {
	"house": [{"kind": "door", "idx": 0, "pos": Vector3(0, 0.9, -2.0), "reach": 2.2}],
	"castle": [
		{"kind": "door", "idx": 0, "pos": Vector3(0, 1.0, -7.8), "reach": 3.4},
		{"kind": "door", "idx": 1, "pos": Vector3(0, 1.0, 0.25), "reach": 2.4},
		{"kind": "door", "idx": 2, "pos": Vector3(0, 1.0, -5.8), "reach": 2.4, "needs": "extra_door"},
		# the drawbridge is moved with a winch inside the gate or a lever on the other bank
		{"kind": "bridge", "idx": 3, "pos": Vector3(3.2, 1.0, -6.7), "reach": 1.8, "needs": "moat"},
		{"kind": "bridge", "idx": 3, "pos": Vector3(2.3, 0.4, -14.9), "reach": 2.4, "needs": "moat"},
		{"kind": "chest", "idx": 0, "pos": Vector3(2.4, 9.4, 4.6), "reach": 2.2},
		{"kind": "chair", "idx": 0, "pos": Vector3(0, 9.4, 4.4), "reach": 2.0},
	],
	"chest": [{"kind": "chest", "idx": 0, "pos": Vector3(0, 0.4, 0), "reach": 2.2}],
}

## Upgrades for a finished castle, bought from its chair. The cost is taken out of the chest
## next to it.
const UPGRADES := [
	{"id": "cannons", "cost": {"iron": 50, "wood": 100}},
	{"id": "moat", "cost": {"iron": 20, "wood": 200}},
	{"id": "strong_door", "cost": {"iron": 10}},
	{"id": "extra_door", "cost": {"iron": 60}},
]

## Cannons (upgrade) stand on the corner towers and shoot at shadow bushes on their own. A
## ball hurts every bush within CANNON_SPLASH of where it lands.
const CANNONS := [Vector3(-8, 5, -8), Vector3(8, 5, -8), Vector3(-8, 5, 8), Vector3(8, 5, 8)]
const CANNON_RANGE := 24.0
const CANNON_COOLDOWN := 2.5
const CANNON_DAMAGE := 3
const CANNON_SPLASH := 2.0

## The moat (upgrade) is a square ring around the castle, measured from its centre. Heights
## are relative to the castle's floor.
const MOAT_IN := 7.2 # dug a little under the castle's base, so no earth sticks out of the water
const MOAT_OUT := 13.0
const MOAT_BRIDGE_END := 14.2
const MOAT_WATER := -1.0
const MOAT_BANK := -0.5
const MOAT_BED := -2.4


static func upgrade(id: String) -> Dictionary:
	for u in UPGRADES:
		if u.id == id:
			return u
	return {}


static func has_upgrade(b: Dictionary, id: String) -> bool:
	return bool(b.get("upgrades", {}).get(id, false))


## Distance of a point from a castle's centre, measured in squares like its walls.
static func square_distance(b: Dictionary, x: float, z: float) -> float:
	var local := Basis(Vector3.UP, -float(b.rot)) * Vector3(x - b.x, 0, z - b.z)
	return maxf(absf(local.x), absf(local.z))


## True in the water of a moat (or on the bridge above it).
static func in_moat(buildings: Array, x: float, z: float) -> bool:
	for b in buildings:
		if has_upgrade(b, "moat"):
			var d := square_distance(b, x, z)
			if d > 8.5 and d < MOAT_OUT + 0.5:
				return true
	return false


## What can be used in this building right now (nothing while it is a building site).
static func uses(b: Dictionary) -> Array:
	if not building_done(b):
		return []
	return USES.get(String(b.type), []).filter(func(u): return not u.has("needs") or has_upgrade(b, u.needs))


## A point given in a building's own coordinates, in the world.
static func to_world(b: Dictionary, local: Vector3) -> Vector3:
	return Vector3(b.x, b.y, b.z) + Basis(Vector3.UP, float(b.rot)) * local


static func use_distance(b: Dictionary, use: Dictionary, player_pos: Vector3) -> float:
	return to_world(b, use.pos).distance_to(player_pos + Vector3(0, 0.9, 0))


## 0 closed, 1 open inwards, -1 open outwards. Drawbridge: 0 down, 1 up.
static func door_state(b: Dictionary, idx: int) -> int:
	var doors: Array = b.get("doors", [])
	return int(doors[idx]) if idx < doors.size() else 0


static func set_door_state(b: Dictionary, idx: int, state: int) -> void:
	var doors: Array = b.get("doors", [])
	while doors.size() <= idx:
		doors.append(0)
	doors[idx] = state
	b["doors"] = doors


static func has_finished(buildings: Array, type: String) -> bool:
	for b in buildings:
		if b.type == type and building_done(b):
			return true
	return false


## How far a player may be from a building site's centre to bring materials to it.
const SITE_RANGE := 12.5


## True for a finished building; a castle site is unfinished until all of build_cost arrived.
static func building_done(b: Dictionary) -> bool:
	var cost: Dictionary = def(String(b.type)).get("build_cost", {})
	var got: Dictionary = b.get("got", {})
	for item in cost:
		if int(got.get(item, 0)) < int(cost[item]):
			return false
	return true


static func def(id: String) -> Dictionary:
	return DEFS.get(id, {})


static func max_stack(id: String) -> int:
	return int(def(id).get("stack", 1))


static func recipe(id: String) -> Dictionary:
	for r in RECIPES:
		if r.id == id:
			return r
	return {}


static func make_stack(id: String, n: int = 1) -> Dictionary:
	var s := {"id": id, "n": n}
	var d := def(id)
	if d.has("durability"):
		s["d"] = int(d.durability)
	return s


static func is_pickup(node_type: String) -> bool:
	return NODES.get(node_type, {}).has("pickup")


static func name_key(id: String) -> String:
	return "ITEM_" + id.to_upper()


static func new_inventory() -> Array:
	var inv: Array = []
	inv.resize(TOTAL_SLOTS)
	for i in TOTAL_SLOTS:
		inv[i] = {}
	return inv


static func count(inv: Array, id: String) -> int:
	var c := 0
	for s in inv:
		if not s.is_empty() and s.id == id:
			c += int(s.n)
	return c


## Adds items; returns the number that did NOT fit.
static func add(inv: Array, id: String, n: int) -> int:
	var ms := max_stack(id)
	if ms > 1:
		for s in inv:
			if n <= 0:
				break
			if not s.is_empty() and s.id == id and s.n < ms:
				var put: int = mini(ms - s.n, n)
				s.n += put
				n -= put
	for i in inv.size():
		if n <= 0:
			break
		if inv[i].is_empty():
			var put: int = mini(ms, n)
			inv[i] = make_stack(id, put)
			n -= put
	return n


static func remove(inv: Array, id: String, n: int) -> bool:
	if count(inv, id) < n:
		return false
	for i in range(inv.size() - 1, -1, -1):
		if n <= 0:
			break
		var s: Dictionary = inv[i]
		if not s.is_empty() and s.id == id:
			var take: int = mini(s.n, n)
			s.n -= take
			n -= take
			if s.n <= 0:
				inv[i] = {}
	return true


static func can_afford(inv: Array, cost: Dictionary) -> bool:
	for k in cost:
		if count(inv, k) < int(cost[k]):
			return false
	return true
