extends RefCounted

const NATIVE := preload("res://data/native_weather.json")
const VoyageMusic := preload("res://voyage_music.gd")
const DIRECTIONS := ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
const CAPTAINS = preload("res://data/native_shore.json")
const LEGACY_CLASSES := {"coastal_caravel": 5, "caravel": 5, "cutter": 7,
	"rebellion": 10, "bacchus": 10, "galleon": 10, "carrack": 9}
const OARED := [18, 19, 20, 21, 22, 23, 24]
const COASTAL := [1, 3, 4, 18, 19, 20, 23, 24]

var seed := randi()
var period := -1
var direction := 0
var strength := 0
enum { NO_CALM, CALM_FORECAST, BECALMED }
enum { NO_FOG, FOG_FORECAST, FOG_ACTIVE }
var fog := NO_FOG
var calm := NO_CALM
var storm := false
var oil_days := 0
var hull_wear := 0
var rudder_wear := 0
var propulsion_wear := 0


static func sector(position: Vector2) -> int:
	var x := floori(fposmod(position.x, 2160.0) / 72.0)
	var y := clampi(floori(position.y / 72.0), 0, 14)
	return 30 * y + x


static func seasonal_wind(position: Vector2, month: int) -> int:
	var index := sector(position)
	return int(NATIVE.data.warm[index] if month in range(4, 10) else NATIVE.data.cool[index])


static func captain_profile(id: String) -> Vector2i:
	var attributes: Array = CAPTAINS.data[id].attributes
	return Vector2i(int(attributes[1]), int(attributes[7]))


@warning_ignore("integer_division")
func advance(position: Vector2, month: int, absolute_tick: int, luck: int, figurehead: int) -> String:
	var next := absolute_tick / 8
	if next == period:
		return ""
	var initialized := period >= 0
	period = next
	var local := seasonal_wind(position, month)
	if storm:
		strength = 7
		return "hit"
	if fog != NO_FOG:
		if fog == FOG_FORECAST:
			fog = FOG_ACTIVE
			return "fog"
		if _roll(30) == 0 or (local & 128) == 0:
			fog = NO_FOG
			return "fog_end"
		return ""
	if calm != NO_CALM:
		strength = 0
		if calm == CALM_FORECAST:
			calm = BECALMED
			return "calm"
		if _roll(20) == 0 and (local & 7) > 0:
			calm = NO_CALM
			return "calm_end"
		return ""
	resume_normal_wind(position, month)
	var region := sector(position)
	var storm_region := NATIVE.data.storm_sectors.has(float(region))
	var calm_region := NATIVE.data.calm_sectors.has(float(region))
	var fog_region := NATIVE.data.fog_sectors.has(float(region))
	if not initialized or (local & 128) == 0 or not (storm_region or calm_region or fog_region):
		return ""
	if _roll(155) <= luck + 50 or _roll(11) <= figurehead:
		return ""
	if storm_region and 3 + _roll(7) >= strength and oil_days == 0:
		storm = true
		VoyageMusic.sfx("storm")
		return "warning"
	if calm_region and _roll(6) >= strength:
		calm = CALM_FORECAST
		return "calm_warning"
	if fog_region and _roll(10) == 0 and _roll(6) >= strength:
		fog = FOG_FORECAST
		return "fog_warning"
	return ""

func enter_port() -> void:
	# Arrival clears the hazard. Sample normal local wind on returning to sea.
	period = -1
	storm = false
	calm = NO_CALM
	fog = NO_FOG


func resume_normal_wind(position: Vector2, month: int) -> void:
	var local := seasonal_wind(position, month)
	strength = mini(7, (local & 7) + _roll(2))
	var shift := _roll(3) - 1
	direction = posmod(((local >> 3) & 7) + shift * (_roll(5) >> 2), 8)


func use_oil() -> void:
	storm = false
	oil_days = 10 + _roll(6)


func storm_animation_roll() -> void:
	_roll(3)


func finish_storm_phase(position: Vector2, month: int) -> void:
	if _roll(8) == 0 or (seasonal_wind(position, month) & 128) == 0:
		storm = false


static func heading(vector: Vector2) -> int:
	return posmod(roundi(Vector2.UP.angle_to(vector) / (PI / 4.0)), 8)


@warning_ignore("integer_division")
static func knots(wind_direction: int, force: int, course: int, profile: Dictionary) -> int:
	var oared: bool = profile.oared
	if force == 0 and not oared:
		return 0
	var angle := posmod(wind_direction - course, 8)
	var coefficient := int(NATIVE.data.sail_efficiency[angle][int(profile.wind_class)])
	var wind := maxi(3, force) if oared else force
	var base := wind * coefficient * int(profile.propulsion) / 150
	var crew_percent := mini(100, int(profile.crew) * int(profile.navigation_watch) / int(profile.minimum_watch))
	base = base * crew_percent / 100
	base = base * mini(150, 180 - int(profile.load_percent)) / 100
	base = mini(30, base + base * int(profile.navigation_level) / 10)
	base = mini(40, base * int(profile.navigation_skill) / 75)
	if angle in [3, 4, 5]:
		base = base * int(profile.rudder) / 100
	return maxi(2, base)


static func fittings(ship_id: String, model: Dictionary) -> Dictionary:
	var index := int(model.get("native_index", LEGACY_CLASSES.get(ship_id, 5)))
	var row: Dictionary = NATIVE.data.fittings[index].duplicate()
	row.oared = index in OARED
	row.seaworthy = index not in COASTAL
	return row


@warning_ignore("integer_division")
func damage(navigation_level: int, navigation_skill: int, seaworthy: bool) -> int:
	var variation := _roll(2)
	var points := mini(10, 1 + (100 - navigation_skill) / (3 + navigation_level / 5)) + variation
	return points if seaworthy else 5 * points


func repair() -> void:
	rudder_wear = 0
	propulsion_wear = 0


func refit() -> void:
	repair()
	hull_wear = 0


func _roll(limit: int) -> int:
	seed = (seed * 0x41c64e6d + 0x3039) & 0xffffffff
	return ((seed >> 16) & 0x7fff) % limit


func save_state() -> Dictionary:
	return {"seed": seed, "period": period, "direction": direction, "strength": strength, "storm": storm, "calm":calm, "fog":fog, "oil_days": oil_days,
		"hull_wear": hull_wear, "rudder_wear": rudder_wear, "propulsion_wear": propulsion_wear}


func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("storm") is bool:
		return false
	var saved_calm: Variant = data.get("calm", NO_CALM)
	if not (saved_calm is int or saved_calm is float) or not is_finite(saved_calm) or saved_calm != floor(saved_calm) or saved_calm < NO_CALM or saved_calm > BECALMED:
		return false
	if saved_calm != NO_CALM and data.storm: return false
	var saved_fog: Variant = data.get("fog",NO_FOG)
	if not (saved_fog is int or saved_fog is float) or not is_finite(saved_fog) or saved_fog != floor(saved_fog) or saved_fog < NO_FOG or saved_fog > FOG_ACTIVE:
		return false
	if saved_fog != NO_FOG and (data.storm or saved_calm != NO_CALM): return false
	var protection: Variant = data.get("oil_days",0)
	if not (protection is int or protection is float) or not is_finite(protection) or protection != floor(protection) or protection < 0 or protection > 15:
		return false
	const LIMITS := {"seed": [0, 0xffffffff], "period": [-1, 0x7fffffffff], "direction": [0, 7],
		"strength": [0, 7], "hull_wear": [0, 10000], "rudder_wear": [0, 100], "propulsion_wear": [0, 100]}
	for field in LIMITS:
		var value: Variant = data.get(field)
		if not (value is int or value is float) or not is_finite(value) or value != floor(value) or value < LIMITS[field][0] or value > LIMITS[field][1]:
			return false
	for field in LIMITS:
		set(field, int(data[field]))
	fog = int(saved_fog)
	calm = int(saved_calm)
	storm = data.storm
	oil_days = int(protection)
	return true
