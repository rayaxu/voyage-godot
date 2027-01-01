extends RefCounted
const Regional = preload("res://regional_ships.gd")

const Shipyard := preload("res://shipyard.gd")
const LEGACY_CLASSES := {
	"cutter": {"name": "双桅轻船", "hull": 70, "crew": 35, "guns": 16, "movement": 3},
	"caravel": {"name": "卡拉维尔帆船", "hull": 90, "crew": 60, "guns": 28, "movement": 3},
	"carrack": {"name": "卡拉克帆船", "hull": 110, "crew": 110, "guns": 44, "movement": 2},
	"galleon": {"name": "盖伦帆船", "hull": 120, "crew": 180, "guns": 70, "movement": 2},
}
const STARTER_CLASSES := {
	"coastal_caravel": {"name": "卡拉维尔帆船", "hull": 27, "crew": 30, "guns": 10, "battery": 0, "movement": 3, "hold": 80},
	"rebellion": {"name": "盖伦帆船", "hull": 72, "crew": 180, "guns": 70, "battery": 50, "movement": 3, "hold": 550},
	"bacchus": {"name": "盖伦帆船", "hull": 100, "crew": 180, "guns": 70, "battery": 70, "movement": 3, "hold": 550},
}
const REPAIR_PRICE := 20


# JP $49A6A–$49AB2 charges the sum of the three deficits. The current
# hull limit already excludes permanent storm wear.
static func repair_price(hull_deficit: int, rudder: int, propulsion: int) -> int:
	return (maxi(0, hull_deficit) + maxi(0, rudder) + maxi(0, propulsion)) * REPAIR_PRICE

const STAFF_BATCH := 10
const CANNONS := {
	"cannon": {"name": "加农炮", "price": 360, "range": 3, "power": 20},
	"demi_cannon": {"name": "半加农炮", "price": 80, "range": 2, "power": 14},
	"cannon_pedro": {"name": "佩德罗炮", "price": 40, "range": 2, "power": 10},
	"culverin": {"name": "长炮", "price": 250, "range": 5, "power": 10},
	"demi_culverin": {"name": "半长炮", "price": 40, "range": 5, "power": 4},
	"saker": {"name": "隼炮", "price": 5, "range": 2, "power": 4},
}
const FIGUREHEADS := ["海兽", "提督", "独角兽", "狮子", "大鹰", "伟人", "波塞冬", "龙"]
const DeckDuties := preload("res://deck_duties.gd")
const POSTS := {"sailmaster":"操帆手", "helmsman":"操舵手", "watchman":"瞭望手", "cook":"主厨", "carpenter":"船匠", "artillerist":"炮击手", "assault":"冲锋队长", "doctor":"船医", "vice": "副长", "navigator": "首席航海士", "accountant": "会计长", "captain": "船长"}
const DEFAULT_WATCH := [50, 25, 25]


static func figurehead_price(id: int) -> int:
	return 500 * (id + 1) * (id + 1) if id >= 0 and id < FIGUREHEADS.size() else -1


static func refit_quote(model_id: String, berths: int, gunports: int) -> Dictionary:
	var hull := Shipyard.native_shipyard_model(model_id)
	if hull.is_empty() or berths < int(hull.minimum_crew) or berths > int(hull.crew) or gunports < 0 or gunports > int(hull.guns):
		return {}
	var hold := Regional.hold(model_id,hull.volume,berths,gunports)
	if hold < 0:
		return {}
	return {"crew": berths, "gunports": gunports, "hold": hold, "price": int(hull.base_price_unit)}


static func restore_fittings(raw: Variant) -> Variant:
	if not raw is Dictionary or raw.size() > 10:
		return null
	var result := {}
	for id: Variant in raw:
		var record: Variant = raw[id]
		if not id is String or id.is_empty() or not record is Dictionary:
			return null
		var restored := {}
		for field: Variant in record:
			var value: Variant = record[field]
			match field:
				"hull_max":
					if id != "flagship" or not _whole(value, 1, 10000): return null
					restored[field] = int(value)
				"gun_kind":
					if not value is String or not CANNONS.has(value): return null
					restored[field] = value
				"figure":
					if not _whole(value, 0, FIGUREHEADS.size() - 1): return null
					restored[field] = int(value)
				"rudder_wear", "propulsion_wear":
					if not _whole(value, 0, 100): return null
					restored[field] = int(value)
				"name":
					if not value is String or value.strip_edges().is_empty() or value.length() > 24: return null
					restored[field] = value
				"layout":
					if not value is Dictionary or value.size() != 3 or not _whole(value.get("crew"), 1, 999) or not _whole(value.get("gunports"), 0, 999) or not _whole(value.get("hold"), 0, 2000):
						return null
					restored[field] = {"crew": int(value.crew), "gunports": int(value.gunports), "hold": int(value.hold)}
				"watch":
					if not value is Array or value.size() != 3 or not _whole(value[0], 0, 100) or not _whole(value[1], 0, 100) or not _whole(value[2], 0, 100) or int(value[0]) + int(value[1]) + int(value[2]) != 100: return null
					restored[field] = [int(value[0]), int(value[1]), int(value[2])]
				"officers":
					if not value is Dictionary: return null
					for post: Variant in value:
						if post in DeckDuties.SLOTS and id != "flagship": return null
						if not POSTS.has(post) or not value[post] is String or (value[post].is_empty() and post != "vice"): return null
					restored[field] = value.duplicate()
				_:
					return null
		result[id] = restored
	return result


static func _whole(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floor(value) and value >= minimum and value <= maximum


static func flagship(ship_class: String, captain_id: String) -> Dictionary:
	var model := Shipyard.campaign_model(ship_class)
	if not model.is_empty():
		return model
	if LEGACY_CLASSES.has(ship_class):
		return LEGACY_CLASSES[ship_class]
	if STARTER_CLASSES.has(ship_class):
		return STARTER_CLASSES[ship_class]
	if captain_id == "catalina":
		return {"name": "盖伦帆船", "hull": 100, "crew": 180, "guns": 70, "movement": 3, "hold": 550}
	return {"name": "卡拉维尔帆船", "hull": 100, "crew": 30, "guns": 20, "movement": 3, "hold": 80}


static func resale_value(ship: Dictionary) -> int:
	var spec := Shipyard.native_shipyard_model(ship.get("type", ""))
	if not spec.is_empty():
		return int(spec.base_price_unit) * 5
	var base := int(ship.hull_max) * 45 + int(ship.get("crew_max", ship.crew)) * 18 + int(ship.guns) * 75
	return maxi(1, floori(float(base) * 0.5 * float(ship.hull) / float(ship.hull_max)))
