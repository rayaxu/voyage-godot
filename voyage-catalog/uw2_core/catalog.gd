extends RefCounted
const Regional = preload("res://regional_ships.gd")
const Court := preload("res://court.gd")
const ExpandedHarbors := preload("res://md_harbors.gd")

const PORTS := preload("res://data/adventure_ports.json")
const HARBORS := preload("res://data/md_harbors.json")
const ECONOMY := preload("res://data/md_economy.json")
const MARKETS := preload("res://data/md_markets.json")
const MARKET_RULES := preload("res://data/md_market_rules.json")
const MARKET_REQUIREMENTS := preload("res://data/md_market_requirements.json")
const SHIPYARD := preload("res://data/native_shipyard.json")
const ENCOUNTER_SHIPS := preload("res://data/md_encounter_ship_types.json")
const FLEET_ROUTES := preload("res://data/md_fleet_routes.json")
const OUTFITTER := preload("res://data/native_outfitter.json")
const WEATHER := preload("res://data/native_weather.json")
const CANDIDATES := preload("res://data/recruit_candidates.json")
const COMMANDERS := preload("res://data/recruit_fleet_commanders.json")
const STORY_OFFICERS := preload("res://data/md_story_officers.json")
const OFFICER_NAMES := preload("res://data/expansion.json")
const HOSTS := preload("res://data/md_tavern_hosts.json")
const VILLAGES := preload("res://data/adventure_villages.json")
const DISCOVERIES := preload("res://data/md_starting_discoveries.json")
const CAPTAIN_ATTRIBUTES := preload("res://data/native_shore.json")
const Seville := preload("res://seville_facilities.gd")

const CAPTAINS := ["joao", "catalina", "otto", "ernst", "pietro", "ali"]
const GOODS_COUNT := 46
static var cargo_names: Array = preload("res://overseas_registry.gd").markets.data.names
const PORT_COUNT := 100
const HARBOR_COUNT := 130
const FLEET_SLOTS := 70
const OFFICER_RECORDS := 120
const WIDTH := 2160
const HEIGHT := 1080

static var _doors: Dictionary = {}
static var _models: Dictionary = _index_models()


static func _index_models() -> Dictionary:
	var models := {}
	for row: Dictionary in SHIPYARD.data.models:
		models[row.id] = true
	return models


static func has_ship_model(id: String) -> bool:
	return _models.has(id) or Regional.entries.has(id)


static func palace_slot(port_id: int) -> int:
	var issuer := Court.issuer_at(port_id)
	if issuer < 0:
		return -1
	return 5


static func facility_port_valid(port_id: int, slot: int) -> bool:
	return port_id >= 0 and (port_id < HARBOR_COUNT or (port_id < ExpandedHarbors.HARBORS.data.size()
		and (slot == palace_slot(port_id) or (port_id == 136 and slot in [6, 8]))))


static func facility_harbor(port_id: int) -> Dictionary:
	return HARBORS.data[port_id] if port_id < HARBOR_COUNT else ExpandedHarbors.HARBORS.data[port_id]


static func door_approach(port_id: int, slot: int) -> Array:
	if slot < 0 or slot >= 12 or not facility_port_valid(port_id, slot):
		return []
	if port_id >= PORT_COUNT and slot != palace_slot(port_id) and port_id != 136:
		return []
	if port_id == 1:
		var step: Vector2i = Seville.STEPS[slot]
		return [step.x, step.y]
	if not _doors.has(port_id):
		var town := str(facility_harbor(port_id).get("town", ""))
		if town.is_empty():
			return []
		var table := load("res://data/%s_doors.json" % town) as JSON
		_doors[port_id] = table.data if table != null else {}
	return plain(_doors[port_id].get(str(slot), []))


static func integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and value >= minimum and value <= maximum and int(value) == value


static func integer_row(value: Variant, count: int, minimum: int, maximum: int) -> bool:
	if not value is Array or value.size() != count:
		return false
	for entry: Variant in value:
		if not integer(entry, minimum, maximum):
			return false
	return true


static func sea_cell(value: Variant) -> bool:
	return value is Array and value.size() == 2 and integer(value[0], 0, WIDTH - 1) and integer(value[1], 0, HEIGHT - 1)


static func json_value(value: Variant, depth := 0) -> bool:
	if depth > 40:
		return false
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return true
		TYPE_FLOAT:
			return is_finite(value)
		TYPE_ARRAY:
			for entry: Variant in value:
				if not json_value(entry, depth + 1):
					return false
		TYPE_DICTIONARY:
			for key: Variant in value:
				if not key is String or not json_value(value[key], depth + 1):
					return false
		_:
			return false
	return true


## Copy a JSON tree and give exact whole JSON numbers their integer representation.
static func plain(value: Variant) -> Variant:
	if value is Dictionary:
		var result := {}
		for key: String in value:
			result[key] = plain(value[key])
		return result
	if value is Array:
		var result := []
		for entry: Variant in value:
			result.append(plain(entry))
		return result
	if value is float and integer(value, -9007199254740991, 9007199254740991):
		return int(value)
	return value
