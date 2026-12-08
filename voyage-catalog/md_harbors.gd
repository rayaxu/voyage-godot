extends RefCounted

const HARBORS = preload("res://data/md_harbors.json")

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
	var result := {}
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
