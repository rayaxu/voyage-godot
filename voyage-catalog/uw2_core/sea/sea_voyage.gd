class_name UW2SeaVoyage
extends RefCounted
const DeckDuties := preload("res://deck_duties.gd")
const Regional = preload("res://regional_ships.gd")

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Clock := preload("res://uw2_core/world_clock.gd")
const Fleet := preload("res://uw2_core/fleet_service.gd")
const AI := preload("res://uw2_core/fleet_ai.gd")
const SeaMap := preload("res://data/world_sea_tiles.png")

const ANCHORED := 0
const HALF_SAIL := 1
const FULL_SAIL := 2
const SAIL_FACTORS := [0.0, 0.5, 1.0]
const DIRECTIONS := ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
const LAND_OFFSETS := [Vector2i(0, -1), Vector2i(1, -1), Vector2i(2, 0), Vector2i(2, 1),
	Vector2i(1, 2), Vector2i(0, 2), Vector2i(-1, 1), Vector2i(-1, 0)]
const DOCK_RANGE := 1.4
const LAND_RANGE := 2
const WEATHER_TICKS := 8
const FIRST_VILLAGE := 130
const CAT_ID := 25
const SPYGLASS_IDS := [24, 27]
const PROVISIONS := ["food", "water"]
const FRESH_CREW := {"morale": 100, "fatigue": 0.0, "shortage": 0, "mutiny": "none"}
const SeaRations = preload("res://sea_rations.gd")
const COASTAL_MODELS := [1, 3, 4, 18, 19, 20, 23, 24]
const RNG_SALTS := {"weather": 0x9f87d429, "health": 0x532fc761, "shore": 0xc726a339, "negotiation": 0x6fb840d1}

static var _pixels := PackedByteArray()
static var _model_indices := _index_models()


static func _index_models() -> Dictionary:
	var indices := {}
	for index in Catalog.SHIPYARD.data.models.size():
		indices[Catalog.SHIPYARD.data.models[index].id] = index
	return indices


static func _dictionary(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


## The M1 save accepts JSON extensions in flags. Read-only queries also work on an M1 save.
static func voyage_data(state: State, create := false) -> Dictionary:
	var sea := _dictionary(state.flags.get("sea"))
	if create:
		state.flags.sea = sea
	return sea


static func _section(parent: Dictionary, key: String) -> Dictionary:
	var section := _dictionary(parent.get(key))
	parent[key] = section
	return section


static func roll(state: State, stream: String, limit: int) -> int:
	var streams := _section(voyage_data(state, true), "rng")
	var seed_value := int(streams.get(stream, int(state.rng.get("visit", 0)) ^ int(RNG_SALTS[stream])))
	seed_value = (seed_value * 0x41c64e6d + 0x3039) & 0xffffffff
	streams[stream] = seed_value
	return ((seed_value >> 16) & 0x7fff) % limit


static func point(cell: Array) -> Vector2:
	return Vector2(float(cell[0]), float(cell[1]))


static func position(state: State) -> Vector2:
	var cell := point(state.position)
	var sea := voyage_data(state)
	var offset: Variant = sea.get("offset")
	if sea.get("cell") == state.position and offset is Array and offset.size() == 2:
		return cell + point(offset)
	return cell


static func delta(first: Vector2, second: Vector2) -> Vector2:
	return Vector2(wrapf(second.x - first.x, -Catalog.WIDTH * 0.5, Catalog.WIDTH * 0.5), second.y - first.y)


static func direction_at(degrees: float) -> int:
	return posmod(roundi(degrees / 45.0), 8)


## Native chart origin and degrees per map cell. North and east are positive.
static func coordinates(at: Vector2) -> Vector2:
	return Vector2(wrapf(at.x - 179.0, -1080.0, 1080.0) / 6.0, (640.0 - at.y) * 8.0 / 57.0)


static func location_report(origin: Vector2, target: Vector2) -> Dictionary:
	var difference := delta(origin, target)
	var angle := fposmod(rad_to_deg(atan2(difference.x, -difference.y)), 360.0) if difference != Vector2.ZERO else 0.0
	var first := coordinates(origin)
	var second := coordinates(target)
	var half_latitude := sin(deg_to_rad(second.y - first.y) * 0.5)
	var half_longitude := sin(deg_to_rad(difference.x / 6.0) * 0.5)
	var haversine := half_latitude * half_latitude + cos(deg_to_rad(first.y)) * cos(deg_to_rad(second.y)) * half_longitude * half_longitude
	return {"bearing_degrees": angle, "direction": direction_at(angle), "distance_tiles": difference.length(),
		"distance_nm": rad_to_deg(2.0 * asin(sqrt(clampf(haversine, 0.0, 1.0)))) * 60.0}


static func _tile_offset(cell: Vector2i) -> int:
	if _pixels.is_empty():
		_pixels = SeaMap.get_data()
	return (cell.y * Catalog.WIDTH + posmod(cell.x, Catalog.WIDTH)) * 3


static func is_water(cell: Vector2i) -> bool:
	if cell.y < 0 or cell.y >= Catalog.HEIGHT - 1:
		return false
	var first := _tile_offset(cell)
	return _pixels[first] < 128 and _pixels[_tile_offset(cell + Vector2i.RIGHT)] < 128 \
		and _pixels[_tile_offset(cell + Vector2i.DOWN)] < 128 and _pixels[_tile_offset(cell + Vector2i.ONE)] < 128


static func shore_kind(cell: Vector2i) -> String:
	if cell.y < 0 or cell.y >= Catalog.HEIGHT:
		return ""
	var index := _tile_offset(cell)
	var tile := int(_pixels[index + 1])
	if tile == 0x86:
		return "desert"
	if tile in range(0x80, 0x86) or tile in range(0xbc, 0xc8):
		return "coast"
	return ""


static func village(village_id: int) -> Dictionary:
	var index := village_id - FIRST_VILLAGE
	if index < 0 or index >= Catalog.VILLAGES.data.size():
		return {}
	return Catalog.plain(Catalog.VILLAGES.data[index])


static func site_available(state: State, site: Dictionary) -> bool:
	var id := int(site.id)
	if id >= FIRST_VILLAGE:
		var entry := _dictionary(_dictionary(state.discoveries.get("villages")).get(str(id)))
		return entry.get("available", not bool(site.locked)) == true
	if id == 97 and state.discoveries.get("changan_locked", false):
		return false
	return not site.locked or (id in [98, 99] and state.discoveries.get("japan_unlocked", false))


static func landing(state: State) -> Dictionary:
	var camp := _dictionary(state.discoveries.get("landing"))
	if state.port_id == -1 and camp.get("origin") == state.position:
		return camp.duplicate(true)
	return {}


static func nearby_coasts(state: State) -> Array[Dictionary]:
	var shores: Array[Dictionary] = []
	var origin := Vector2i(point(state.position))
	if state.port_id != -1 or not is_water(origin):
		return shores
	for offset: Vector2i in LAND_OFFSETS:
		var cell := origin + offset
		cell.x = posmod(cell.x, Catalog.WIDTH)
		var kind := shore_kind(cell)
		if not kind.is_empty():
			shores.append({"position": [cell.x, cell.y], "kind": kind})
	return shores


static func nearby(state: State) -> Dictionary:
	var ports: Array[Dictionary] = []
	var villages: Array[Dictionary] = []
	if state.port_id == -1:
		var origin := position(state)
		for site: Dictionary in Catalog.PORTS.data:
			var berth: Array = Catalog.HARBORS.data[int(site.id)].berth
			if delta(origin, point(berth)).length_squared() <= DOCK_RANGE * DOCK_RANGE and site_available(state, site):
				ports.append({"id": int(site.id), "name": site.name, "kind": "supply" if site.supply else "port",
					"position": Catalog.plain(berth)})
		if is_water(Vector2i(point(state.position))):
			for site: Dictionary in Catalog.VILLAGES.data:
				var spacing := delta(point(state.position), Vector2(site.x, site.y)).abs()
				if maxf(spacing.x, spacing.y) <= LAND_RANGE and site_available(state, site):
					villages.append({"id": int(site.id), "position": [int(site.x), int(site.y)], "name": site.name})
	var fleets: Array[Dictionary] = []
	if landing(state).is_empty():
		fleets = AI.nearby(state)
	return {"ports": ports, "villages": villages, "fleets": fleets, "coasts": nearby_coasts(state)}


static func record_port(state: State, port_id: int) -> int:
	var known: Array = state.discoveries.get("known_ports", [])
	if port_id in known:
		return 0
	known.append(port_id)
	state.discoveries.known_ports = known
	return grant_adventure_fame(state, int(Catalog.PORTS.data[port_id].fame))


static func grant_adventure_fame(state: State, points: int) -> int:
	var gained := mini(points, State.FAME_CAP - int(state.fame.adventure))
	state.fame.adventure += gained
	return gained


static func admiral(state: State) -> Dictionary:
	return state.officers.get(state.admiral_id(), {})


static func skipper(state: State, ship: Dictionary) -> Dictionary:
	if ship.id != state.flagship_id:
		for officer: Dictionary in state.officers.values():
			if officer.role == "captain" and officer.vessel_id == ship.id:
				return officer
	return admiral(state)


static func ability(officer: Dictionary, name: String, fallback := 50) -> int:
	return clampi(int(officer.get("stats", {}).get(name, fallback)), 0, 100)


static func total_crew(state: State) -> int:
	var crew := 0
	for ship: Dictionary in state.ships:
		if ship.hull > 0:
			crew += int(ship.crew)
	return crew


static func total_supply(state: State, kind: String) -> int:
	var total := 0
	for ship: Dictionary in state.ships:
		if ship.hull > 0:
			total += int(ship.supplies.get(kind, 0))
	return total


## Supply quantities are M1 points, with ten points per cargo-space unit.
static func supply_room(ship: Dictionary, kind: String) -> int:
	var free := int(ship.hold) - State.occupied_hold(ship)
	return maxi(0, (free + 1) * State.SUPPLY_SCALE - 1 - int(ship.supplies[kind]) % State.SUPPLY_SCALE)


static func load_supply(ships: Array, kind: String, amount: int, ship_idx := -1, unit := 1) -> int:
	var remaining := amount
	for index in ships.size():
		var ship: Dictionary = ships[index]
		if ship.hull <= 0 or (ship_idx >= 0 and ship_idx != index):
			continue
		var loaded := mini(remaining, supply_room(ship, kind))
		loaded -= loaded % unit
		ship.supplies[kind] += loaded
		remaining -= loaded
		if remaining == 0:
			break
	return amount - remaining


static func take_supply(state: State, kind: String, amount: int) -> int:
	var remaining := amount
	for ship: Dictionary in state.ships:
		if ship.hull > 0:
			remaining -= _take_from_ship(ship, kind, remaining)
		if remaining == 0:
			break
	return amount - remaining


static func _take_from_ship(ship: Dictionary, kind: String, amount: int) -> int:
	var taken := mini(amount, int(ship.supplies[kind]))
	ship.supplies[kind] -= taken
	return taken


static func item_id(item: Variant) -> int:
	if Catalog.integer(item, 0, Catalog.OUTFITTER.data.items.size() - 1):
		return int(item)
	if item is String:
		for index in Catalog.OUTFITTER.data.items.size():
			if Catalog.OUTFITTER.data.items[index][0] == item:
				return index
	return -1


static func crew_condition(state: State, ship_id: String) -> Dictionary:
	return FRESH_CREW.merged(_dictionary(_dictionary(voyage_data(state).get("crew")).get(ship_id)), true)


static func _crew_state(state: State, ship_id: String) -> Dictionary:
	var roster := _section(voyage_data(state, true), "crew")
	var condition := _section(roster, ship_id)
	condition.merge(FRESH_CREW)
	return condition


static func doctor(state: State) -> Dictionary:
	var person: Dictionary = state.officers.get(voyage_data(state).get("doctor_id", ""), {})
	if person.get("role") in State.PLAYER_ROLES and (person.vessel_id == "" or state.vessel(person.vessel_id).get("hull", 0) > 0):
		return person
	return {}


static func lookout_range(state: State) -> int:
	var lookouts := 0
	for ship: Dictionary in state.ships:
		if ship.hull > 0:
			lookouts = maxi(lookouts, int(Fleet.crew_allocation(state, ship.id).lookout))
	if wind_at(state).condition == "fog":
		return 2
	return maxi(2, mini(12, lookouts) * (2 if state.inventory.any(func(item: int) -> bool: return item in SPYGLASS_IDS) else 1)) + int(DeckDuties.in_session(state,["watchman"]).get("watchman",0))


static func heading(state: State) -> float:
	return float(voyage_data(state).get("heading", 0.0))


static func sail_level(state: State) -> int:
	return int(voyage_data(state).get("sail_level", ANCHORED if state.port_id >= 0 else FULL_SAIL))


static func action_issue(state: State) -> String:
	if state.port_id != -1 or state.has_active_visit():
		return "at_sea_required"
	if not state.pending_encounter.is_empty():
		return "encounter_active"
	if _voyage_lost(state):
		return "voyage_lost"
	return ""


static func _voyage_lost(state: State) -> bool:
	return state.vessel(state.flagship_id).get("hull", 0) <= 0 or total_crew(state) == 0


static func set_course(state: State, degrees: float) -> Dictionary:
	var issue := action_issue(state)
	if not issue.is_empty():
		return {"ok": false, "code": issue}
	if not is_finite(degrees):
		return {"ok": false, "code": "invalid_heading"}
	var course := fposmod(degrees, 360.0)
	voyage_data(state, true).heading = course
	return {"ok": true, "code": "course_set", "heading": course, "direction": direction_at(course)}


static func set_course_8(state: State, direction: int) -> Dictionary:
	if direction < 0 or direction >= DIRECTIONS.size():
		return {"ok": false, "code": "invalid_heading"}
	return set_course(state, direction * 45.0)


static func set_sails(state: State, level: int) -> Dictionary:
	var issue := action_issue(state)
	if not issue.is_empty():
		return {"ok": false, "code": issue}
	if level < ANCHORED or level > FULL_SAIL:
		return {"ok": false, "code": "invalid_sail_level"}
	if level != ANCHORED and not landing(state).is_empty():
		return {"ok": false, "code": "return_from_shore"}
	voyage_data(state, true).sail_level = level
	return {"ok": true, "code": "sails_set", "sail_level": level}


static func depart(state: State, degrees := 0.0, sails := FULL_SAIL) -> Dictionary:
	if state.port_id < 0 or state.port_id >= Catalog.HARBOR_COUNT or state.has_active_visit() or not state.pending_encounter.is_empty():
		return {"ok": false, "code": "departure_blocked"}
	if not is_finite(degrees) or sails < ANCHORED or sails > FULL_SAIL:
		return {"ok": false, "code": "invalid_course"}
	var readiness := Fleet.departure_readiness(state)
	if not readiness.ok:
		return readiness
	var port := state.port_id
	state.position = Catalog.plain(Catalog.HARBORS.data[port].berth)
	state.port_id = -1
	state.flags.departed = true
	state.discoveries.erase("landing")
	var sea := voyage_data(state, true)
	sea.departure_port=port
	sea.merge({"heading": fposmod(degrees, 360.0), "sail_level": sails, "offset": [0, 0], "cell": state.position.duplicate(),
		"days_at_sea": 0, "weather": {}, "health": {}}, true)
	sea.erase("nearby_ids")
	return {"ok": true, "code": "departed", "port_id": port, "position": state.position.duplicate()}


static func dock(state: State, port_id: int) -> Dictionary:
	var issue := action_issue(state)
	if not issue.is_empty():
		return {"ok": false, "code": issue}
	if not landing(state).is_empty():
		return {"ok": false, "code": "return_from_shore"}
	for port: Dictionary in nearby(state).ports:
		if port.id != port_id:
			continue
		state.port_id = port_id
		state.position = port.position.duplicate()
		var sea := voyage_data(state, true)
		if int(sea.get("departure_port",-1)) not in [-1,port_id]:sea.return_port=sea.departure_port
		sea.erase("departure_port")
		sea.merge({"sail_level": ANCHORED, "offset": [0, 0], "cell": state.position.duplicate(),
			"days_at_sea": 0, "weather": {}, "health": {}}, true)
		sea.erase("nearby_ids")
		port.merge({"ok": true, "code": "docked", "fame_gained": record_port(state, port_id)}, true)
		return port
	return {"ok": false, "code": "port_out_of_range"}


static func _local_wind(at: Vector2, month: int) -> Dictionary:
	var sector := clampi(floori(at.y / 72.0), 0, 14) * 30 + floori(fposmod(at.x, Catalog.WIDTH) / 72.0)
	var native: Dictionary = Catalog.WEATHER.data
	var sample := int(native.warm[sector] if month in range(4, 10) else native.cool[sector])
	var risk := "clear"
	if sample & 128:
		for condition: String in ["storm", "calm", "fog"]:
			if float(sector) in native[condition + "_sectors"]:
				risk = condition
				break
	return {"sector": sector, "month": month, "direction": (sample >> 3) & 7, "strength": sample & 7, "risk": risk}


static func wind_at(state: State) -> Dictionary:
	var weather := _dictionary(voyage_data(state).get("weather"))
	var wind := _local_wind(position(state), Clock.calendar_date(state).y)
	if weather.get("sector") == wind.sector and weather.get("month") == wind.month:
		wind.direction = int(weather.get("direction", wind.direction))
		wind.strength = int(weather.get("strength", wind.strength))
	wind.condition = str(weather.get("condition", "clear"))
	wind.warning = str(weather.get("warning", ""))
	wind.direction_name = DIRECTIONS[int(wind.direction)]
	if wind.condition == "storm":
		wind.strength = 7
	elif wind.condition == "calm":
		wind.strength = 0
	return wind


## Heading is clockwise from north. An optional wind sample supports route calculations.
static func speed_at_heading(state: State, degrees: float, wind: Dictionary = {}) -> float:
	if not is_finite(degrees) or state.ships.is_empty() or sail_level(state) == ANCHORED or not landing(state).is_empty():
		return 0.0
	var sample := wind_at(state) if wind.is_empty() else wind
	if not Catalog.integer(sample.get("direction"), 0, 7) or not Catalog.integer(sample.get("strength"), 0, 7):
		return 0.0
	var octant := fposmod(degrees, 360.0) / 45.0
	var lower := floori(octant)
	var speed := INF
	for ship: Dictionary in state.ships:
		var condition := crew_condition(state, ship.id)
		if ship.hull <= 0 or ship.crew <= 0 or condition.mutiny == "active":
			return 0.0
		var index := int(_model_indices.get(ship.model_id,-1))
		var fitting: Dictionary = Regional.fittings(ship.model_id) if index<0 else Catalog.WEATHER.data.fittings[index]
		var captain := skipper(state, ship)
		var watch := minf(1.0, float(ship.crew) * int(ship.watch[0]) / (100.0 * int(ship.minimum_crew)))
		var load_fraction := float(State.occupied_hold(ship) + int(ship.crew) + int(ship.guns)) / float(fitting.berth_capacity)
		if index<0:load_fraction=minf(1.0,load_fraction)
		var rig_class := int(Fleet.RIGS.get(ship.rig, -1))
		var profile := {"rig": int(fitting.wind_class) if rig_class < 0 else rig_class,
			"force": maxi(3, sample.strength) if index >= 18 or fitting.get("oared",false) else int(sample.strength), "watch": watch,
			"propulsion": maxi(0, int(fitting.propulsion) - int(ship.propulsion_wear)),
			"rudder": maxi(0, int(fitting.rudder) - int(ship.rudder_wear)),
			"load_factor": clampf(1.8 - load_fraction, 0.0, 1.5), "level": ability(captain, "航海等级", 1),
			"skill": ability(captain, "航海术"), "fatigue_factor": 1.0 - float(condition.fatigue) / 250.0}
		var first := _ship_speed(profile, posmod(int(sample.direction) - lower, 8))
		var second := _ship_speed(profile, posmod(int(sample.direction) - lower - 1, 8))
		var ship_speed := lerpf(first, second, octant - lower)
		speed = minf(speed, ship_speed)
	# The native propulsion table is in half knots. Keep fractional knots for half sail.
	var lead: String=state.vessel(state.flagship_id).get("model_id","")
	var angle:=posmod(int(sample.direction)-roundi(octant),8)
	var returning:=false
	if lead=="variant_jp_3":
		var sea:=voyage_data(state)
		var last:=int(sea.get("return_port",-1))
		returning=last!=int(sea.get("departure_port",-1)) and Regional.returning(last,position(state),posmod(roundi(octant),8))
		if returning:
			for hull in state.ships:
				if not hull.cargo.is_empty():
					returning=false
					break
	speed*=Regional.speed_multiplier(lead,angle,returning)
	speed*=1.0+DeckDuties.speed(DeckDuties.in_session(state,["sailmaster","helmsman"]),angle)/100.0
	return minf(40.0,speed) * float(SAIL_FACTORS[sail_level(state)]) * 0.5


static func speed_at_direction(state: State, direction: int, wind: Dictionary = {}) -> float:
	return speed_at_heading(state, direction * 45.0, wind) if direction in range(8) else 0.0


static func _ship_speed(profile: Dictionary, relative_wind: int) -> float:
	if profile.force == 0 or profile.propulsion == 0 or profile.watch == 0.0:
		return 0.0
	var efficiency := int(Catalog.WEATHER.data.sail_efficiency[relative_wind][profile.rig])
	var speed := float(profile.force * efficiency * profile.propulsion) / 150.0
	speed *= float(profile.watch) * float(profile.load_factor)
	speed = minf(30.0, speed * (1.0 + float(profile.level) / 10.0))
	speed = minf(40.0, speed * float(profile.skill) / 75.0)
	if relative_wind in [3, 4, 5]:
		speed *= float(profile.rudder) / 100.0
	return speed * float(profile.fatigue_factor)


static func _ration_cost(crew: int, percent: float, camped: bool) -> int:
	return floori(crew * percent / (200.0 if camped else 100.0) + 1e-9) + 1 if crew > 0 else 0


static func endurance(state: State) -> Dictionary:
	var sea := voyage_data(state)
	var camped := not landing(state).is_empty()
	var frugal:bool=state.vessel(state.flagship_id).get("model_id","")=="variant_ot_2"
	var cook:=int(DeckDuties.in_session(state,["cook"]).get("cook",0))
	var result := {}
	for kind: String in PROVISIONS:
		var percent := float(sea.get(kind + "_percent", 100))
		var daily := 0
		for ship: Dictionary in state.ships:
			if ship.hull > 0:
				daily += SeaRations.with_cook(SeaRations.provision_cost(_ration_cost(ship.crew, percent, camped),frugal),cook)
		var supply := total_supply(state, kind)
		result[kind] = {"stock": supply, "daily": daily, "days": floori(float(supply) / daily) if daily > 0 else 0,
			"ratio": percent / 100.0, "percent": percent}
	result.days = mini(result.food.days, result.water.days)
	return result


static func status(state: State) -> Dictionary:
	var sea := voyage_data(state)
	var crew := {}
	for ship: Dictionary in state.ships:
		crew[ship.id] = crew_condition(state, ship.id)
	var at := position(state)
	var health := _dictionary(sea.get("health"))
	return {"position": [at.x, at.y], "heading": heading(state), "direction": direction_at(heading(state)),
		"sail_level": sail_level(state), "speed_knots": speed_at_heading(state, heading(state)), "crew": crew,
		"days_at_sea": int(sea.get("days_at_sea", 0)), "wind": wind_at(state), "endurance": endurance(state),
		"health": {"rats": bool(health.get("rats", false)) and CAT_ID not in state.inventory,
			"scurvy": bool(health.get("scurvy", false)), "plague_days": int(health.get("plague_days", 0))},
		"landing": landing(state), "lost": _voyage_lost(state)}


static func advance_issue(state: State, ticks: int) -> String:
	var issue := action_issue(state)
	if not issue.is_empty():
		return issue
	var capacity := (State.MAX_DAYS - state.elapsed_days) * State.TICKS_PER_DAY + State.TICKS_PER_DAY - 1 - state.tick
	return "clock_blocked" if ticks < 0 or ticks > capacity else ""


## Tick intervals are half hours. The clock owns day-end, including one AI fleet update.
static func advance_ticks(state: State, ticks := 1) -> Dictionary:
	var issue := advance_issue(state, ticks)
	if not issue.is_empty():
		return {"ok": false, "code": issue, "ticks": 0, "days_crossed": 0}
	var sea := voyage_data(state, ticks > 0)
	var start_day := state.elapsed_days
	var events: Array[Dictionary] = []
	var passed := 0
	var traveled := 0.0
	var hit_coast := false
	var contacts := nearby(state)
	if ticks > 0:
		_record_contacts(state, sea, contacts, events)
		_step_weather(state, sea, events)
	for _tick in ticks:
		if _voyage_lost(state):
			break
		var motion := _move(state, sea)
		traveled += float(motion.distance)
		hit_coast = hit_coast or bool(motion.blocked)
		_update_fatigue(state, float(motion.distance))
		var clock := Clock.advance_ticks(state, 1)
		passed += 1
		if clock.days_crossed > 0:
			for fleet: Dictionary in state.ai_fleets.values():
				if fleet.mode == "docked":
					fleet.erase("sea_supplies")
			_sea_day(state, sea, events)
		if motion.distance > 0.0 or clock.days_crossed > 0:
			contacts = nearby(state)
			_record_contacts(state, sea, contacts, events)
		if not _voyage_lost(state):
			_step_weather(state, sea, events)
	var lost := _voyage_lost(state)
	if lost:
		events.append({"type": "voyage_lost"})
	return {"ok": true, "code": "voyage_lost" if lost else "advanced",
		"ticks": passed, "days_crossed": state.elapsed_days - start_day, "distance_tiles": traveled, "hit_coast": hit_coast,
		"nearby": contacts, "events": events, "status": status(state)}


static func _record_contacts(state: State, sea: Dictionary, contacts: Dictionary, events: Array[Dictionary]) -> void:
	var previous: Array = sea.get("nearby_ids", [])
	var current: Array[String] = []
	for kind: String in ["ports", "villages", "fleets"]:
		for contact: Dictionary in contacts[kind]:
			var key := "%s/%s" % [kind, contact.id]
			current.append(key)
			if key in previous:
				continue
			var event := {"type": kind.trim_suffix("s") + "_nearby", "id": contact.id}
			if kind == "ports":
				event.fame_gained = record_port(state, contact.id)
			elif kind == "villages":
				var entry := _section(_section(state.discoveries, "villages"), str(contact.id))
				entry.sighted = true
			events.append(event)
	sea.nearby_ids = current


static func _move(state: State, sea: Dictionary) -> Dictionary:
	var course := heading(state)
	# The native map advances in sixtieths of a cell per propulsion unit.
	var length := speed_at_heading(state, course) / 30.0
	if length <= 0.0:
		return {"distance": 0.0, "blocked": false}
	var angle := deg_to_rad(course)
	var origin := position(state)
	var at := origin
	var steps := ceili(length / 0.18)
	var step := Vector2(sin(angle), -cos(angle)) * (length / steps)
	var blocked := false
	for _step in steps:
		var next := at + step
		if is_water(Vector2i(next.floor())):
			at = next
			continue
		blocked = true
		# A blocked diagonal still carries its open component along the coast.
		var along_x := Vector2(at.x + step.x, at.y)
		var along_y := Vector2(at.x, at.y + step.y)
		if absf(step.x) >= absf(step.y) and is_water(Vector2i(along_x.floor())):
			at = along_x
		elif is_water(Vector2i(along_y.floor())):
			at = along_y
		elif is_water(Vector2i(along_x.floor())):
			at = along_x
	at.x = fposmod(at.x, Catalog.WIDTH)
	var cell := at.floor()
	state.position = [posmod(int(cell.x), Catalog.WIDTH), int(cell.y)]
	sea.cell = state.position.duplicate()
	sea.offset = [at.x - cell.x, at.y - cell.y]
	return {"distance": delta(origin, at).length(), "blocked": blocked}


static func _update_fatigue(state: State, distance: float) -> void:
	var resting := sail_level(state) == ANCHORED or not landing(state).is_empty()
	var rate := -24.0 if resting else (18.0 if sail_level(state) == FULL_SAIL else 10.0)
	if not resting and distance == 0.0:
		rate *= 0.5
	for ship: Dictionary in state.ships:
		if ship.hull > 0 and ship.crew > 0:
			var crew := _crew_state(state, ship.id)
			crew.fatigue = clampf(float(crew.fatigue) + rate / State.TICKS_PER_DAY, 0.0, 100.0)


@warning_ignore("integer_division")
static func _step_weather(state: State, sea: Dictionary, events: Array[Dictionary]) -> void:
	var local := _local_wind(position(state), Clock.calendar_date(state).y)
	var period := (state.elapsed_days * State.TICKS_PER_DAY + state.tick) / WEATHER_TICKS
	var weather := _section(sea, "weather")
	var new_period: bool = weather.get("period", -1) != period
	if not new_period and weather.get("sector") == local.sector and weather.get("month") == local.month:
		return
	var initialized := weather.has("period")
	weather.merge({"period": period, "sector": local.sector, "month": local.month,
		"strength": mini(7, int(local.strength) + roll(state, "weather", 2)),
		"direction": posmod(int(local.direction) + (roll(state, "weather", 3) - 1) * (roll(state, "weather", 5) >> 2), 8)}, true)
	if not new_period:
		var old_warning: String = weather.get("warning", "")
		if not old_warning.is_empty() and local.risk != old_warning:
			weather.warning = ""
			events.append({"type": "weather_warning_cleared", "condition": old_warning})
		return
	if not initialized:
		return
	var condition := str(weather.get("condition", "clear"))
	var warning := str(weather.get("warning", ""))
	weather.warning = ""
	if condition != "clear":
		var end_chance: int = {"storm": 8, "calm": 20, "fog": 30}.get(condition, 1)
		if local.risk != condition or roll(state, "weather", end_chance) == 0:
			weather.condition = "clear"
			weather.erase("signal_ready")
			events.append({"type": "weather_cleared", "condition": condition})
		elif condition == "storm":
			_storm_damage(state, events)
		return
	if not warning.is_empty() and local.risk == warning:
		weather.condition = warning
		events.append({"type": "weather_started", "condition": warning})
		if warning == "storm":
			_storm_damage(state, events)
		return
	if local.risk == "clear" or (local.risk == "storm" and state.elapsed_days < int(sea.get("storm_protected_until", 0))):
		return
	var luck := ability(admiral(state), "运气")
	for officer: Dictionary in state.officers.values():
		if officer.role in ["vice", "surveyor"]:
			luck = maxi(luck, ability(officer, "运气"))
	var protection := 0
	for ship: Dictionary in state.ships:
		protection += int(ship.figurehead) + 1
	if roll(state, "weather", 155) <= luck + 50 or roll(state, "weather", 11) <= protection / state.ships.size():
		return
	var possible := roll(state, "weather", 7) + 3 >= int(weather.strength) if local.risk == "storm" else roll(state, "weather", 6) >= int(weather.strength)
	if possible and (local.risk != "fog" or roll(state, "weather", 10) == 0):
		weather.warning = local.risk
		events.append({"type": "weather_warning", "condition": local.risk, "ticks_until": WEATHER_TICKS})


@warning_ignore("integer_division")
static func _storm_damage(state: State, events: Array[Dictionary]) -> void:
	if not landing(state).is_empty():
		return
	var weather:Dictionary=voyage_data(state,true).get_or_add("weather",{})
	var led:bool=state.vessel(state.flagship_id).get("model_id","")=="variant_en_2"
	var shelter:bool=led and weather.get("signal_ready",false)
	if led and not shelter:weather.signal_ready=true
	else:weather.erase("signal_ready")
	if shelter:events.append({"type":"storm_avoided","ship_id":state.flagship_id})
	var sunk: Array[String] = []
	for ship: Dictionary in state.ships:
		if ship.hull <= 0:
			continue
		var index := int(_model_indices.get(ship.model_id,-1))
		var captain := skipper(state, ship)
		var skill := ability(captain, "航海术")
		var level := ability(captain, "航海等级", 1)
		var damage := mini(10, 1 + (100 - skill) / (3 + level / 5)) + roll(state, "weather", 2)
		if shelter:continue
		if index in COASTAL_MODELS or (index<0 and not Regional.fittings(ship.model_id).seaworthy):
			damage *= 5
		# Lightening the hold reduces hull damage and the associated wear.
		damage = roundi(damage * (1.0 + float(State.occupied_hold(ship)) / maxi(1, ship.hold)))
		var previous: int = ship.hull
		var stock:Dictionary=Regional.fittings(ship.model_id) if index<0 else Catalog.WEATHER.data.fittings[index]
		var floor_hull := int(stock.stock_hull) / 4
		ship.hull_max = maxi(mini(floor_hull, ship.hull_max), int(ship.hull_max) - 1)
		ship.hull = clampi(previous - damage, 0, ship.hull_max)
		ship.propulsion_wear = mini(100, int(ship.propulsion_wear) + damage / 2)
		ship.rudder_wear = mini(100, int(ship.rudder_wear) + damage / 2)
		events.append({"type": "storm_damage", "ship_id": ship.id, "hull_lost": previous - int(ship.hull)})
		if ship.hull == 0:
			events.append({"type": "ship_sunk", "ship_id": ship.id, "crew_lost": ship.crew})
			ship.crew = 0
			if ship.id != state.flagship_id:
				sunk.append(ship.id)
	for ship_id in sunk:
		for officer: Dictionary in state.officers.values():
			if officer.vessel_id == ship_id:
				Fleet.assign_officer(state, officer.id, "reserve")
		state.ships.erase(state.vessel(ship_id))
		_dictionary(voyage_data(state).get("crew")).erase(ship_id)


static func _sea_day(state: State, sea: Dictionary, events: Array[Dictionary]) -> void:
	sea.days_at_sea = int(sea.get("days_at_sea", 0)) + 1
	var camped := not landing(state).is_empty()
	var staffed: Array[Dictionary] = []
	for ship: Dictionary in state.ships:
		if ship.hull > 0 and ship.crew > 0:
			staffed.append(ship)
	var portions: Array[Dictionary] = []
	for ship in staffed:
		portions.append({"crew": ship.crew, "leader": ability(skipper(state, ship), "统率力"),
			"morale": _crew_state(state, ship.id).morale, "food": ship.supplies.food, "water": ship.supplies.water})
	SeaRations.issue(portions, {"food": sea.get("food_percent", 100), "water": sea.get("water_percent", 100)}, camped, state.vessel(state.flagship_id).get("model_id","")=="variant_ot_2",int(DeckDuties.in_session(state,["cook"]).get("cook",0)))
	for index in staffed.size():
		var ship := staffed[index]
		var crew := _crew_state(state, ship.id)
		var result := portions[index]
		var deaths := int(ship.crew) - int(result.crew)
		ship.crew = result.crew
		ship.supplies.food = result.food
		ship.supplies.water = result.water
		crew.morale = result.morale
		var missing := int(result.has("food_missing")) + int(result.has("water_missing"))
		crew.shortage = mini(11, int(crew.shortage) + missing) if missing else 0
		if missing or deaths > 0:
			events.append({"type": "shortage", "ship_id": ship.id, "food_missing": result.get("food_missing", 0),
				"water_missing": result.get("water_missing", 0), "crew_lost": deaths})
		_update_mutiny(ship, crew, events)
	_health_day(state, sea, events)


static func _update_mutiny(ship: Dictionary, crew: Dictionary, events: Array[Dictionary]) -> void:
	if ship.crew <= 0:
		crew.mutiny = "none"
		return
	var before: String = crew.mutiny
	if crew.morale >= 35 and crew.fatigue <= 65.0:
		crew.mutiny = "none"
	elif before == "warning" and crew.morale <= 15:
		crew.mutiny = "active"
	elif before == "none" and (crew.morale < 25 or (crew.morale < 40 and crew.fatigue >= 85.0)):
		crew.mutiny = "warning"
	if before != crew.mutiny:
		var event: String = {"none": "mutiny_settled", "warning": "mutiny_warning", "active": "mutiny"}[crew.mutiny]
		events.append({"type": event, "ship_id": ship.id})


@warning_ignore("integer_division")
static func _health_day(state: State, sea: Dictionary, events: Array[Dictionary]) -> void:
	var health := _section(sea, "health")
	var days := int(sea.days_at_sea)
	var captain := admiral(state)
	var luck := ability(captain, "运气")
	if CAT_ID in state.inventory:
		health.rats = false
	elif not health.get("rats", false) and days > 30 and roll(state, "health", 2 + ability(captain, "航海等级", 1) / 5) == 0:
		health.rats = roll(state, "health", 105) > luck
		if health.rats:
			events.append({"type": "rats_started"})
	if not health.get("scurvy", false) and days > 60 and state.elapsed_days >= int(health.get("scurvy_protected_until", 0)):
		health.scurvy = roll(state, "health", 105) > luck
		if health.scurvy:
			events.append({"type": "scurvy_started"})
	var medic := doctor(state)
	var plague_days := int(health.get("plague_days", 0))
	if plague_days == 0 and days > 45 and state.elapsed_days >= int(health.get("plague_protected_until", 0)):
		var risk := 2 + (5 if health.get("rats", false) else 0) + (6 if total_supply(state, "water") == 0 else 0)
		if medic.is_empty() and roll(state, "health", 100) < risk:
			plague_days = 3 + roll(state, "health", 5)
			events.append({"type": "plague_started", "days": plague_days})
	for ship: Dictionary in state.ships:
		if ship.hull <= 0:
			continue
		if health.get("rats", false):
			var lost_food := _take_from_ship(ship, "food", State.SUPPLY_SCALE)
			if lost_food > 0:
				events.append({"type": "rats_damage", "ship_id": ship.id, "food_lost": lost_food})
		if health.get("scurvy", false) and ship.crew > 0:
			var lost := mini(ship.crew, (100 - ability(skipper(state, ship), "知识")) / 5 + roll(state, "health", 2))
			ship.crew -= lost
			events.append({"type": "scurvy_damage", "ship_id": ship.id, "crew_lost": lost})
		if plague_days > 0 and ship.crew > 0:
			var loss_rate := 0.02 if not medic.is_empty() else 0.08
			var lost := ceili(ship.crew * loss_rate)
			ship.crew -= lost
			events.append({"type": "plague_damage", "ship_id": ship.id, "crew_lost": lost})
		if ship.crew == 0:
			_crew_state(state, ship.id).mutiny = "none"
	health.plague_days = maxi(0, plague_days - 1)
	if plague_days == 1:
		events.append({"type": "plague_ended"})
