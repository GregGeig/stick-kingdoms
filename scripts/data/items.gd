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
	"axe": {"kind": "tool", "stack": 1, "durability": 20, "harvests": "tree"},
	"pickaxe": {"kind": "tool", "stack": 1, "durability": 20, "harvests": "stone"},
	"sword": {"kind": "weapon", "stack": 1, "durability": 50},
	"raw_beef": {"kind": "food", "stack": 16, "food": 5, "cooks_to": "cooked_beef"},
	"cooked_beef": {"kind": "food", "stack": 16, "food": 40},
	"raw_chicken": {"kind": "food", "stack": 16, "food": 4, "cooks_to": "cooked_chicken"},
	"cooked_chicken": {"kind": "food", "stack": 16, "food": 25},
	"house": {"kind": "placeable", "stack": 4, "radius": 3.6, "foot": Vector2(2.3, 2.3)},
	"workbench": {"kind": "placeable", "stack": 4, "radius": 1.6, "foot": Vector2(0.95, 0.5)},
	"campfire": {"kind": "placeable", "stack": 4, "radius": 1.1, "foot": Vector2(0.9, 0.9)},
}

# Order = order shown in the crafting list.
const RECIPES := [
	{"id": "house", "cost": {"stone": 2, "wood": 4}, "station": false},
	{"id": "workbench", "cost": {"stone": 6, "wood": 1}, "station": false},
	{"id": "campfire", "cost": {"wood": 3}, "station": false},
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

const HITS_WITH_TOOL := 4
const HITS_BY_HAND := 10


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


static func name_key(id: String) -> String:
	return "ITEM_" + id.to_upper()


static func new_inventory() -> Array:
	var inv: Array = []
	inv.resize(TOTAL_SLOTS)
	for i in TOTAL_SLOTS:
		inv[i] = {}
	inv[0] = make_stack("axe")
	inv[1] = make_stack("pickaxe")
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
