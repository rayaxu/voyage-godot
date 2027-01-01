extends RefCounted
const Regional = preload("res://regional_ships.gd")

const NATIVE := preload("res://data/native_weather.json")
const DIRECTIONS := ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
const CAPTAINS = preload("res://data/native_shore.json")
const LEGACY_CLASSES := {"coastal_caravel": 5, "caravel": 5, "cutter": 7,
	"rebellion": 10, "bacchus": 10, "galleon": 10, "carrack": 9}
const OARED := [18, 19, 20, 21, 22, 23, 24]
const COASTAL := [1, 3, 4, 18, 19, 20, 23, 24]

# Global preference. Keep the JP day-start marker in saves for either mode.
static var storm_balance := true

var seed := randi()
var period := -1
var departure_weather_day := -1
var last_weather_tick := -1
var direction := 0
var strength := 0
var current := -1 # Packed direction / force. Old saves initialise on first tick.
enum { NO_CALM, CALM_FORECAST, BECALMED }
enum { NO_FOG, FOG_FORECAST, FOG_ACTIVE }
var fog := NO_FOG
var calm := NO_CALM
var storm := false
var storm_pending := false
var signal_ready := false # Echo protects alternate waves within one storm.
# $26C9E sets bit 7 on the first impact. $30FE8 clears it at midnight.
var hazard_day := -1
var oil_days := 0
var hull_wear := 0
var rudder_wear := 0
var propulsion_wear := 0


static func sector(position: Vector2) -> int:
	var x := floori(fposmod(position.x, 2160.0) / 72.0)
	var y := clampi(floori(position.y / 72.0), 0, 14)
	return 30 * y + x


# JP $3B35C initializes the table before copying the scenario month.
# A fresh May 1522 campaign starts with $C5320 for all six captains.
# $13A6A calls $2EA50 at the end of March/September, before advancing
# the month. The first warm change after a new start is April 1523.
# Year 0 is the month-only lookup used by isolated seasonal tests.
static func seasonal_wind(position: Vector2, month: int, year:=0) -> int:
	var index := sector(position)
	return int(NATIVE.data.warm[index] if year!=1522 and month in range(4, 10) else NATIVE.data.cool[index])


static func captain_profile(id: String) -> Vector2i:
	var attributes: Array = CAPTAINS.data[id].attributes
	return Vector2i(int(attributes[1]), int(attributes[7]))


@warning_ignore("integer_division")
# JP $2852A checks the day-start clock ($FF0016), not the departure
# time ($FFA95B). $30FCC resets it at sea, or copies the inn wake hour.
# Keep the existing save key so an in-progress passage retains its phase.
func begin_day(day: int, wake_tick: int) -> void:
	departure_weather_day = day if wake_tick != 0 else -1


func begin_passage(day: int, tick: int) -> void:
	if day != departure_weather_day or tick == 0:
		departure_weather_day = -1
	last_weather_tick = -1


func weather_due(absolute_tick: int, position := Vector2.INF, month := 0, year := 0) -> bool:
	if last_weather_tick == absolute_tick:
		return false
	if period != absolute_tick / 8:
		return true
	if absolute_tick / 48 != departure_weather_day:
		return false
	# Keep the native clock outside storm waters. A moving storm must
	# retain its cadence even if the ship crosses a sector boundary.
	if storm_balance and (storm or storm_pending or (position.is_finite() and storm_risk(position, month, year))):
		return false
	return true


func advance(position: Vector2, month: int, absolute_tick: int, luck: int, figurehead: int, year:=0) -> String:
	var next := absolute_tick / 8
	var due := weather_due(absolute_tick, position, month, year)
	if current < 0 or due: current = int(NATIVE.data.currents[sector(position)])
	if not due:
		return ""
	last_weather_tick = absolute_tick
	var initialized := period >= 0
	period = next
	var local := seasonal_wind(position, month, year)
	if storm_pending or fog == FOG_FORECAST or calm == CALM_FORECAST:
		hazard_day = next / 6
		storm_pending = false
	if storm:
		strength = 7
		return "hit"
	if fog != NO_FOG:
		if fog == FOG_FORECAST:
			fog = FOG_ACTIVE
			return "fog"
		if hazard_day == next / 6: return ""
		if _roll(30) == 0 or (local & 128) == 0:
			fog = NO_FOG
			var warning := _roll_hazard(position, month, luck, figurehead, year)
			return warning if not warning.is_empty() else "fog_end"
		return ""
	if calm != NO_CALM:
		strength = 0
		if calm == CALM_FORECAST:
			calm = BECALMED
			return "calm"
		if hazard_day == next / 6: return ""
		if _roll(20) == 0 and (local & 7) > 0:
			calm = NO_CALM
			var warning := _roll_hazard(position, month, luck, figurehead, year)
			return warning if not warning.is_empty() else "calm_end"
		return ""
	resume_normal_wind(position, month, year)
	return _roll_hazard(position, month, luck, figurehead, year) if initialized else ""


static func storm_risk(position: Vector2, month: int, year: int) -> bool:
	return (seasonal_wind(position, month, year) & 128) != 0 and NATIVE.data.storm_sectors.has(float(sector(position)))


# $26DCA also attempts a new event when an active hazard ends.
func _roll_hazard(position: Vector2, month: int, luck: int, figurehead: int, year:=0) -> String:
	var local := seasonal_wind(position, month, year)
	var region := sector(position)
	var storm_region := NATIVE.data.storm_sectors.has(float(region))
	var calm_region := NATIVE.data.calm_sectors.has(float(region))
	var fog_region := NATIVE.data.fog_sectors.has(float(region))
	if (local & 128) == 0 or not (storm_region or calm_region or fog_region):
		return ""
	if _roll(preload("res://voyage_rules.gd").integer("规则/weather/range",155)) <= luck + 50 or _roll(11) <= figurehead:
		return ""
	if storm_region and preload("res://voyage_rules.gd").integer("规则/weather/wind",3) + _roll(7) >= strength and oil_days == 0:
		storm = true
		signal_ready = false
		storm_pending = true
		return "warning"
	if calm_region and _roll(6) >= strength:
		calm = CALM_FORECAST
		return "calm_warning"
	if fog_region and _roll(10) == 0 and _roll(6) >= strength:
		fog = FOG_FORECAST
		return "fog_warning"
	return ""

func enter_port() -> void:
	# Arrival clears the hazard but not the day-start clock.
	period = -1
	last_weather_tick = -1
	current = -1
	hazard_day = -1
	signal_ready = false
	storm_pending = false
	storm = false
	calm = NO_CALM
	fog = NO_FOG


func resume_normal_wind(position: Vector2, month: int, year:=0) -> void:
	current = int(NATIVE.data.currents[sector(position)])
	var local := seasonal_wind(position, month, year)
	strength = mini(7, (local & 7) + _roll(2))
	var shift := _roll(3) - 1
	direction = posmod(((local >> 3) & 7) + shift * (_roll(5) >> 2), 8)


func use_oil() -> void:
	signal_ready = false
	storm = false
	storm_pending = false
	oil_days = 10 + _roll(6)


func storm_animation_roll() -> void:
	# $26768 and $266F6 draw lightning flashes before checking for camp.
	if _roll(3) == 0:
		var flashes := 1 + _roll(2)
		for flash in flashes: _roll(3)


@warning_ignore("integer_division")
func finish_storm_phase(position: Vector2, month: int, luck: int, figurehead: int, year:=0) -> String:
	if hazard_day == period / 6: return ""
	if _roll(8) == 0 or (seasonal_wind(position, month, year) & 128) == 0:
		storm = false
		signal_ready = false
		return _roll_hazard(position, month, luck, figurehead, year)
	return ""


static func heading(vector: Vector2) -> int:
	return posmod(roundi(Vector2.UP.angle_to(vector) / (PI / 4.0)), 8)


# JP $7D68 uses whole supplies and freight, crew, then gun weight in tenths.
@warning_ignore("integer_division")
static func sailing_load(used: int, crew: int, guns: int, gun: int) -> int:
	return used + crew + guns * int(NATIVE.data.gun_weights[gun]) / 10


@warning_ignore("integer_division")
static func load_percent(mass: int, total_capacity: int) -> int:
	return mass * 100 / maxi(1, total_capacity)


# JP $520F4 takes the minimum BEFORE applying the fleet-wide current and
# the no-wind rule. A mixed fleet in a calm still has rowing propulsion.
static func fleet_knots(wind_direction: int, force: int, course: int, profiles: Array[Dictionary], flow: int) -> int:
	var slowest := 40
	var rowing := false
	for profile in profiles:
		rowing = rowing or profile.oared
		slowest = mini(slowest, _vessel_knots(wind_direction, force, course, profile))
	if profiles.is_empty() or (force == 0 and not rowing): return 0
	slowest = maxi(2, slowest)
	if flow < 0: return slowest
	var angle := absi((flow >> 3) - course)
	if angle in [3,4,5]: return maxi(1, slowest - (flow & 7))
	if angle in [0,1,7]: return mini(40, slowest + (flow & 7))
	return slowest


# $523AC converts the sailing score into sixtieths of a cell per tick.
@warning_ignore("integer_division")
static func movement_units(score: int) -> int:
	return score * 3 / 2


# $D612–$D62C first rounds the half-step up, then truncates the quotient.
@warning_ignore("integer_division")
static func compass_knots(movement: int, landed: bool) -> int:
	return 0 if landed else ((movement + 1) / 2) * 2 / 3


static func knots(wind_direction: int, force: int, course: int, profile: Dictionary) -> int:
	return fleet_knots(wind_direction, force, course, [profile], 0)


@warning_ignore("integer_division")
static func _vessel_knots(wind_direction: int, force: int, course: int, profile: Dictionary) -> int:
	var oared: bool = profile.oared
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
	return base


static func fittings(ship_id: String, model: Dictionary) -> Dictionary:
	if Regional.entries.has(ship_id):return Regional.fittings(ship_id)
	var index := int(model.get("native_index", LEGACY_CLASSES.get(ship_id, 5)))
	var row: Dictionary = NATIVE.data.fittings[index].duplicate()
	row.oared = index in OARED
	row.seaworthy = index not in COASTAL
	return row


@warning_ignore("integer_division")
func damage(navigation_level: int, navigation_skill: int, seaworthy: bool) -> int:
	var variation := _roll(2)
	var points := mini(preload("res://voyage_rules.gd").integer("规则/weather/cap",10), 1 + (100 - navigation_skill) / (3 + navigation_level / 5)) + variation
	return points if seaworthy else preload("res://voyage_rules.gd").integer("规则/weather/mult",5) * points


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
	var saved:={"departure_weather_day": departure_weather_day, "last_weather_tick": last_weather_tick,
		"storm_pending": storm_pending, "hazard_day": hazard_day, "current": current, "seed": seed, "period": period, "direction": direction, "strength": strength, "storm": storm, "calm":calm, "fog":fog, "oil_days": oil_days,
		"hull_wear": hull_wear, "rudder_wear": rudder_wear, "propulsion_wear": propulsion_wear}
	if signal_ready and storm and not storm_pending:saved.signal_ready=true
	return saved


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
	var pending: Variant = data.get("storm_pending", false)
	var signal_flag:Variant=data.get("signal_ready",false)
	if not signal_flag is bool or (signal_flag and (not data.storm or pending!=false)):return false
	var day: Variant = data.get("hazard_day", -1)
	if not pending is bool or (pending and not data.storm): return false
	if not (day is int or day is float) or not is_finite(day) or day != floor(day) or day < -1 or day > 0x7fffffffff: return false
	var packed: Variant = data.get("current", -1)
	if not (packed is int or packed is float) or not is_finite(packed) or packed != floor(packed) or packed < -1 or packed > 63:
		return false
	const LIMITS := {"seed": [0, 0xffffffff], "period": [-1, 0x7fffffffff], "direction": [0, 7],
		"strength": [0, 7], "hull_wear": [0, 10000], "rudder_wear": [0, 100], "propulsion_wear": [0, 100]}
	for field in LIMITS:
		var value: Variant = data.get(field)
		if not (value is int or value is float) or not is_finite(value) or value != floor(value) or value < LIMITS[field][0] or value > LIMITS[field][1]:
			return false
	for key in ["departure_weather_day", "last_weather_tick"]:
		var stamp: Variant = data.get(key, -1)
		if not (stamp is int or stamp is float) or not is_finite(stamp) or stamp != floor(stamp) or stamp < -1 or stamp > 0x7fffffffffff:
			return false
	departure_weather_day = int(data.get("departure_weather_day", -1))
	last_weather_tick = int(data.get("last_weather_tick", -1))
	for field in LIMITS:
		set(field, int(data[field]))
	signal_ready = signal_flag
	storm_pending = pending
	hazard_day = int(day)
	current = int(packed)
	fog = int(saved_fog)
	calm = int(saved_calm)
	storm = data.storm
	oil_days = int(protection)
	return true
