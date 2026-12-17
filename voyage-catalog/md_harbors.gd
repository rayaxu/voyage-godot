extends RefCounted

const SANTA_BARBARA := 122
const SANTA_TOWN := "port_122"

static var HARBORS := preload("res://overseas_registry.gd").harbors

# Story saves can reference any town with a street scene, including the
# settlement at Santa Barbara. A supply pier alone is not a story town.
static func valid_story_port(id: Variant) -> bool:
	if not (id is int or id is float) or id != floor(id): return false
	if id == -1 or id == SANTA_BARBARA: return true
	return id >= 0 and id < HARBORS.data.size() and HARBORS.data[int(id)].has("town")

static func exterior_only(id: int, slot: int) -> bool:
	if id < 0 or id >= HARBORS.data.size(): return false
	for closed in HARBORS.data[id].get("exterior_doors", []):
		if int(closed) == slot: return true
	return false

static func mansion_open(id: int) -> bool:
	return id >= 0 and id < HARBORS.data.size() and HARBORS.data[id].get("mansion_open", false)

static func regional_piers() -> Dictionary:
	var result := {}
	for entry: Dictionary in HARBORS.data:
		var id := int(entry.id)
		if id in [0, 1, 27]: continue
		result[id] = [Vector2(entry.berth[0], entry.berth[1]), int(entry.food)]
	return result

static func berth(id: int) -> Vector2:
	for entry: Dictionary in HARBORS.data:
		if id == int(entry.id):
			return Vector2(entry.berth[0], entry.berth[1])
	return Vector2(118, 358)

static func town_ids() -> Dictionary:
	var result := {SANTA_TOWN:SANTA_BARBARA}
	for entry: Dictionary in HARBORS.data:
		if entry.has("town"): result[entry.town] = int(entry.id)
	return result

static func foreign_towns() -> Array:
	return town_ids().keys()

static func food_prices() -> Dictionary:
	var result := {}
	for entry: Dictionary in HARBORS.data:
		if entry.has("town"): result[entry.town] = int(entry.food)
	return result

static func door_tables() -> Dictionary:
	var tables := {}
	for town: String in foreign_towns():
		if town != "seville":
			tables[town] = load("res://data/%s_doors.json" % town)
	return tables
