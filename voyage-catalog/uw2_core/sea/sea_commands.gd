class_name UW2SeaCommands
extends RefCounted

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const AI := preload("res://uw2_core/fleet_ai.gd")
const Voyage := preload("res://uw2_core/sea/sea_voyage.gd")
const Shore := preload("res://uw2_core/sea/shore_discovery.gd")

const SURVEY_SKILL := 0x10
const ExpeditionOutfitter := preload("res://outfitter.gd")
const INSTRUMENTS := [22, 21, 20]
const RAT_POISON := 41
const STORM_OILS := [42, 45]
const LIME_JUICE := 43
const TALISMAN := 47 # M1's 免罪符 outfitter entry.
const ITEM_ALIASES := {"香油": 42, "holy oil": 42, "storm oil": 42, "护身符": TALISMAN, "talisman": TALISMAN,
	"老鼠药": RAT_POISON, "rat poison": RAT_POISON, "lime juice": LIME_JUICE, "cat": Voyage.CAT_ID}


static func lookout(state: State) -> Dictionary:
	if state.port_id != -1:
		return _error("at_sea_required")
	var origin := Voyage.position(state)
	var reach := Voyage.lookout_range(state)
	var visible: Array[Dictionary] = []
	for sites: Array in [Catalog.PORTS.data, Catalog.VILLAGES.data]:
		for site: Dictionary in sites:
			var target := Vector2(site.x, site.y)
			if not _in_sight(origin, target, reach) or not Voyage.site_available(state, site):
				continue
			var id := int(site.id)
			var kind := "village" if id >= Voyage.FIRST_VILLAGE else ("supply" if site.supply else "port")
			var village_entry: Dictionary = state.discoveries.get("villages", {}).get(str(id), {})
			var known: bool = village_entry.get("sighted", false) if kind == "village" else id in state.discoveries.get("known_ports", [])
			var contact := {"id": id, "kind": kind, "name": site.name, "position": [int(site.x), int(site.y)], "known": known}
			visible.append(contact.merged(Voyage.location_report(origin, target)))
	var flag := _player_flag(state)
	for fleet: Dictionary in state.ai_fleets.values():
		if fleet.mode == "at_sea" and fleet.nation != flag and _in_sight(origin, Voyage.point(fleet.position), reach):
			visible.append(_fleet_observation(state, fleet, origin))
	visible.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		return str(first.id) < str(second.id) if first.distance_nm == second.distance_nm else first.distance_nm < second.distance_nm
	)
	return {"ok": true, "code": "lookout", "range_tiles": reach, "contacts": visible}


static func _in_sight(origin: Vector2, target: Vector2, reach: int) -> bool:
	var spacing := Voyage.delta(origin.floor(), target.floor()).abs()
	return maxf(spacing.x, spacing.y) <= reach


static func survey(state: State) -> Dictionary:
	if state.port_id != -1:
		return _error("at_sea_required")
	var instrument := -1
	for id: int in INSTRUMENTS:
		if id in state.inventory:
			instrument = id
			break
	var observer := _surveyor(state)
	var trained := _has_survey_skill(state, observer)
	var wind := Voyage.wind_at(state)
	var forecast_condition: String = wind.warning if not wind.warning.is_empty() else wind.condition
	if forecast_condition == "clear":
		forecast_condition = wind.risk
	var insight := Voyage.ability(observer, "知识") + Voyage.ability(observer, "直觉")
	var confidence := mini(95, 25 + floori(insight / 4.0) + (20 if trained else 0))
	var result := {"ok": true, "code": "surveyed", "surveyor_id": observer.get("id", ""), "trained": trained,
		"wind": wind, "instrument": null, "coordinates": null,
		"forecast": {"condition": forecast_condition, "confidence": confidence,
			"warning": not wind.warning.is_empty(), "ticks_until": null if wind.warning.is_empty() else Voyage.WEATHER_TICKS - state.tick % Voyage.WEATHER_TICKS}}
	if instrument < 0:
		for item: Dictionary in state.flags.get("legacy_inventory", []):
			if item.get("name") == ExpeditionOutfitter.Expedition.STAR_BOARDS:
				instrument = int(ExpeditionOutfitter.identify(item.name).id)
				break
	if instrument < 0:
		result.code = "no_instrument"
		return result
	var record := ExpeditionOutfitter.item(instrument)
	var precision := int(record.detail) * (1 if trained else 2)
	var coordinates := Voyage.coordinates(Voyage.position(state))
	result.instrument = {"id": instrument, "name": record.name, "precision_degrees": precision}
	result.coordinates = {"latitude": int(coordinates.y / precision) * precision, "longitude": int(coordinates.x / precision) * precision,
		"latitude_hemisphere": "N" if coordinates.y >= 0.0 else "S", "longitude_hemisphere": "E" if coordinates.x >= 0.0 else "W"}
	return result


static func _surveyor(state: State) -> Dictionary:
	var best := Voyage.admiral(state)
	var best_score := _survey_score(state, best)
	for person: Dictionary in state.officers.values():
		if person.role not in State.PLAYER_ROLES or (person.vessel_id != "" and state.vessel(person.vessel_id).get("hull", 0) <= 0):
			continue
		var score := _survey_score(state, person)
		if score > best_score or (score == best_score and str(person.id) < str(best.get("id", ""))):
			best = person
			best_score = score
	return best


static func _survey_score(state: State, person: Dictionary) -> int:
	return Voyage.ability(person, "知识") + Voyage.ability(person, "直觉") \
		+ (1000 if _has_survey_skill(state, person) else 0) + (250 if person.get("role") == "surveyor" else 0)


static func _has_survey_skill(state: State, person: Dictionary) -> bool:
	var skills := int(person.get("skills", 0))
	if person.get("role") == "admiral":
		skills |= int(state.discoveries.get("skills", 0))
	return (skills & SURVEY_SKILL) != 0


## Ratios accept 0.10–1.00 or percentages 10–100.
static func set_rations(state: State, food_ratio: float, water_ratio: float) -> Dictionary:
	var issue := Voyage.action_issue(state)
	if not issue.is_empty():
		return _error(issue)
	var food := _ration_percent(food_ratio)
	var water := _ration_percent(water_ratio)
	if food < 10.0 or water < 10.0:
		return _error("invalid_ration")
	Voyage.voyage_data(state, true).merge({"food_percent": food, "water_percent": water}, true)
	return {"ok": true, "code": "rations_set", "endurance": Voyage.endurance(state)}


static func _ration_percent(value: float) -> float:
	if not is_finite(value):
		return -1.0
	if value >= 0.1 and value <= 1.0:
		return value * 100.0
	return value if value >= 10.0 and value <= 100.0 else -1.0


## Ship indices are zero-based. Cargo uses good IDs and supplies use M1 points.
## Payload accepts cargo, supplies, and crew in any combination.
static func transfer_between_ships(state: State, from_idx: int, to_idx: int, payload: Dictionary) -> Dictionary:
	var issue := Voyage.action_issue(state)
	if not issue.is_empty():
		return _error(issue)
	if from_idx == to_idx or not _usable_ship(state, from_idx) or not _usable_ship(state, to_idx):
		return _error("invalid_ship")
	for key: Variant in payload:
		if key not in ["cargo", "supplies", "crew"]:
			return _error("invalid_payload")
	var cargo: Variant = payload.get("cargo", {})
	var supplies: Variant = payload.get("supplies", {})
	var sailors: Variant = payload.get("crew", 0)
	if not cargo is Dictionary or not supplies is Dictionary or not Catalog.integer(sailors, 0, 1000):
		return _error("invalid_payload")
	var source: Dictionary = state.ships[from_idx]
	var destination: Dictionary = state.ships[to_idx]
	var from := source.duplicate(true)
	var to := destination.duplicate(true)
	var manifest := {}
	for key: Variant in cargo:
		var good := str(key)
		if not (key is int or key is String) or not good.is_valid_int() or str(int(good)) != good or not Catalog.integer(int(good), 0, Catalog.cargo_names.size() - 1):
			return _error("invalid_cargo")
		if manifest.has(good) or not Catalog.integer(cargo[key], 1, 2000):
			return _error("invalid_cargo")
		var amount := int(cargo[key])
		if amount > int(from.cargo.get(good, 0)):
			return _error("insufficient_cargo")
		from.cargo[good] -= amount
		if from.cargo[good] == 0:
			from.cargo.erase(good)
		to.cargo[good] = int(to.cargo.get(good, 0)) + amount
		manifest[good] = amount
	var transferred := {}
	for kind: Variant in supplies:
		if kind not in State.SUPPLY_KINDS or not Catalog.integer(supplies[kind], 1, 2000 * State.SUPPLY_SCALE + State.SUPPLY_SCALE - 1):
			return _error("invalid_supply")
		var amount := int(supplies[kind])
		if amount > int(from.supplies[kind]):
			return _error("insufficient_supply")
		from.supplies[kind] -= amount
		to.supplies[kind] += amount
		transferred[kind] = amount
	if manifest.is_empty() and transferred.is_empty() and sailors == 0:
		return _error("empty_transfer")
	if sailors > from.crew or int(to.crew) + int(sailors) > int(to.crew_max):
		return _error("crew_capacity")
	if to.cargo.size() > State.MANIFEST_SLOTS or State.occupied_hold(to) > to.hold:
		return _error("hold_capacity")
	from.crew -= int(sailors)
	to.crew += int(sailors)
	source.merge(from, true)
	destination.merge(to, true)
	return {"ok": true, "code": "transferred", "from_ship_id": from.id, "to_ship_id": to.id,
		"cargo": manifest, "supplies": transferred, "crew": int(sailors), "endurance": Voyage.endurance(state)}


static func jettison_cargo(state: State, ship_idx: int, good_id: int, qty: int) -> Dictionary:
	var issue := Voyage.action_issue(state)
	if not issue.is_empty():
		return _error(issue)
	if not _usable_ship(state, ship_idx):
		return _error("invalid_ship")
	var ship: Dictionary = state.ships[ship_idx]
	var key := str(good_id)
	if good_id < 0 or good_id >= Catalog.cargo_names.size() or qty <= 0 or qty > int(ship.cargo.get(key, 0)):
		return _error("invalid_cargo")
	ship.cargo[key] -= qty
	if ship.cargo[key] == 0:
		ship.cargo.erase(key)
	return {"ok": true, "code": "jettisoned", "ship_id": ship.id, "good_id": good_id, "quantity": qty,
		"hold_used": State.occupied_hold(ship), "hold_capacity": ship.hold}


static func anchor_rest(state: State, ticks: int) -> Dictionary:
	var issue := Voyage.advance_issue(state, ticks)
	if not issue.is_empty():
		return _error(issue)
	Voyage.set_sails(state, Voyage.ANCHORED)
	var result := Voyage.advance_ticks(state, ticks)
	if result.code == "advanced":
		result.code = "rested"
	return result


static func use_sea_item(state: State, item_name: Variant) -> Dictionary:
	var issue := Voyage.action_issue(state)
	if not issue.is_empty():
		return _error(issue)
	if item_name in ["船医", "doctor", "ship doctor"]:
		return _treat_plague(state)
	var id := Voyage.item_id(item_name)
	if id < 0 and item_name is String:
		id = int(ITEM_ALIASES.get(item_name, -1))
	if id < 0:
		return _error("unknown_item")
	if id not in state.inventory:
		return _error("item_not_held")
	if id in INSTRUMENTS:
		return survey(state)
	if id in Voyage.SPYGLASS_IDS:
		return lookout(state)
	if id in range(Shore.FIRST_MAP, Shore.FIRST_MAP + Shore.MAP_COUNT):
		return Shore.chart(state, id)
	if id == 23:
		return {"ok": true, "code": "time_read", "day": state.elapsed_days, "tick": state.tick}
	if id not in STORM_OILS and id not in [TALISMAN, RAT_POISON, Voyage.CAT_ID, LIME_JUICE]:
		return _error("item_unusable_at_sea")
	var sea := Voyage.voyage_data(state, true)
	var health: Dictionary = sea.get("health", {})
	var effect := "no_effect"
	if id in STORM_OILS or id == TALISMAN:
		var weather: Dictionary = sea.get("weather", {})
		var storm: bool = weather.get("condition") == "storm" or weather.get("warning") == "storm"
		if weather.get("condition") == "storm":
			weather.condition = "clear"
		if weather.get("warning") == "storm":
			weather.warning = ""
		var days := 10 + Voyage.roll(state, "weather", 6) if id in STORM_OILS else 3
		sea.storm_protected_until = maxi(int(sea.get("storm_protected_until", 0)), state.elapsed_days + days)
		effect = "storm_calmed" if storm else "storm_protected"
	elif id in [RAT_POISON, Voyage.CAT_ID]:
		if health.get("rats", false):
			effect = "rats_cleared"
		elif id == Voyage.CAT_ID:
			effect = "rat_immunity"
		health.rats = false
	elif id == LIME_JUICE and health.get("scurvy", false):
		health.scurvy = false
		health.scurvy_protected_until = state.elapsed_days + 7
		effect = "scurvy_cured"
	sea.health = health
	var consumed := id != Voyage.CAT_ID
	if consumed:
		state.inventory.erase(id)
	return {"ok": true, "code": effect, "item_id": id, "consumed": consumed, "status": Voyage.status(state)}


## Assign an embarked officer to the medical duty while retaining their M1 post.
static func set_ship_doctor(state: State, officer_id: String) -> Dictionary:
	if not state.pending_encounter.is_empty():
		return _error("encounter_active")
	var person: Dictionary = state.officers.get(officer_id, {})
	if not officer_id.is_empty() and (person.get("role") not in State.PLAYER_ROLES
		or (person.vessel_id != "" and state.vessel(person.vessel_id).get("hull", 0) <= 0)):
		return _error("officer_unavailable")
	Voyage.voyage_data(state, true).doctor_id = officer_id
	return {"ok": true, "code": "doctor_assigned", "officer_id": officer_id}


static func _treat_plague(state: State) -> Dictionary:
	var medic := Voyage.doctor(state)
	if medic.is_empty():
		return _error("no_ship_doctor")
	var health: Dictionary = Voyage.voyage_data(state).get("health", {})
	if int(health.get("plague_days", 0)) == 0:
		return {"ok": true, "code": "no_effect", "officer_id": medic.id, "consumed": false}
	health.plague_days = 0
	health.plague_protected_until = state.elapsed_days + 7
	return {"ok": true, "code": "plague_treated", "officer_id": medic.id, "consumed": false, "status": Voyage.status(state)}


static func settle_mutiny(state: State, bonus := 0) -> Dictionary:
	var issue := Voyage.action_issue(state)
	if not issue.is_empty():
		return _error(issue)
	if bonus < 0 or bonus > state.cash:
		return _error("invalid_bonus")
	var endurance := Voyage.endurance(state)
	if bonus == 0 and (endurance.days < 1 or endurance.food.percent < 50.0 or endurance.water.percent < 50.0):
		return _error("provisions_required")
	var roster: Dictionary = Voyage.voyage_data(state).get("crew", {})
	var affected: Array[Dictionary] = []
	var bonus_morale := mini(30, floori(float(bonus) / maxi(1, Voyage.total_crew(state))))
	for ship: Dictionary in state.ships:
		var crew: Dictionary = roster.get(ship.id, {})
		if ship.crew <= 0 or crew.get("mutiny", "none") == "none" or crew.get("last_negotiation_day") == state.elapsed_days:
			continue
		crew.last_negotiation_day = state.elapsed_days
		crew.morale = mini(100, int(crew.morale) + 25 + bonus_morale)
		if crew.morale >= 35 and crew.fatigue <= 65.0:
			crew.mutiny = "none"
		affected.append({"ship_id": ship.id, "morale": crew.morale, "mutiny": crew.mutiny})
	if affected.is_empty():
		return _error("no_new_mutiny_talk")
	state.cash -= bonus
	return {"ok": true, "code": "mutiny_negotiated", "paid": bonus, "ships": affected}


static func inspect_fleet(state: State, fleet_id: String) -> Dictionary:
	if state.port_id != -1 or not Voyage.landing(state).is_empty():
		return _error("at_sea_required")
	var fleet: Dictionary = state.ai_fleets.get(fleet_id, {})
	var origin := Voyage.position(state)
	if fleet.get("mode") != "at_sea" or not _in_sight(origin, Voyage.point(fleet.position), Voyage.lookout_range(state)):
		return _error("out_of_range")
	return inspection_report(state,fleet,origin)


# Lookout and hailing use different range tests. Build the same report only
# after the corresponding command has established visibility or contact.
static func inspection_report(state: State, fleet: Dictionary, origin: Vector2) -> Dictionary:
	var hull := 0
	var hull_max := 0
	for ship: Dictionary in fleet.ships:
		hull += int(ship.hull)
		hull_max += int(ship.hull_max)
	var target := int(fleet.target_port)
	return _fleet_observation(state, fleet, origin).merged({"ok": true, "code": "inspected",
		"ships": fleet.ships.duplicate(true), "hull": hull, "hull_max": hull_max, "attitude": fleet_attitude(state, fleet),
		"intent": _fleet_intent(fleet), "target_port_name": Catalog.PORTS.data[target].name if target in range(Catalog.HARBOR_COUNT) else ""})


static func _fleet_observation(state: State, fleet: Dictionary, origin: Vector2) -> Dictionary:
	var commander: Dictionary = state.officers[fleet.commander_id]
	return {"id": fleet.id, "name": fleet.name, "kind": "fleet", "nation": fleet.nation,
		"nation_name": AI.FLAG_NAMES[fleet.nation], "position": fleet.position.duplicate(), "encounterable": fleet.encounterable,
		"commander_id": commander.id, "commander_name": commander.name, "ship_count": fleet.ships.size(),
		"target_port": fleet.target_port}.merged(Voyage.location_report(origin, Voyage.point(fleet.position)))


static func _fleet_intent(fleet: Dictionary) -> String:
	if fleet.nation == State.NEUTRAL:
		return "piracy"
	# Each national group opens with its patrol slots, followed by merchant slots.
	return "patrol" if int(fleet.slot) % 10 < 5 else "trade"


static func _player_flag(state: State) -> int:
	return State.NEUTRAL if state.flags.get("pirate_colors", false) else state.nation_id


static func fleet_attitude(state: State, fleet: Dictionary) -> String:
	if fleet.nation == State.NEUTRAL:
		return "pirate"
	var relation := int(state.relations[_player_flag(state)][fleet.nation])
	if relation >= 60:
		return "friendly"
	return "hostile" if relation <= 40 else "neutral"


static func _usable_ship(state: State, index: int) -> bool:
	return index >= 0 and index < state.ships.size() and state.ships[index].hull > 0


static func _error(code: String) -> Dictionary:
	return {"ok": false, "code": code}
