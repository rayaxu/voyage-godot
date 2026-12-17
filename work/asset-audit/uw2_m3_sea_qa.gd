extends SceneTree

const State := preload("res://uw2_core/world_state.gd")
const NewGame := preload("res://uw2_core/new_game.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Clock := preload("res://uw2_core/world_clock.gd")
const Fleet := preload("res://uw2_core/fleet_service.gd")
const AI := preload("res://uw2_core/fleet_ai.gd")
const Voyage := preload("res://uw2_core/sea/sea_voyage.gd")
const Commands := preload("res://uw2_core/sea/sea_commands.gd")
const Shore := preload("res://uw2_core/sea/shore_discovery.gd")
const Negotiation := preload("res://uw2_core/sea/fleet_negotiation.gd")
const Battle := preload("res://naval_battle.gd")

const DAY := State.TICKS_PER_DAY
const OPEN_SEA := [1500, 850]
const LISBON := [118, 358]
const WIND := {"direction": 0, "strength": 4}

var passed := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_navigation()
	_check_world_clock()
	_check_rations_and_shortages()
	_check_weather()
	_check_health()
	_check_observation()
	_check_transfers()
	_check_coast()
	_check_villages()
	_check_treasure()
	_check_negotiation()
	_check_battle()
	print("PASSED ASSERTIONS: %d" % passed)
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failures += 1
		printerr("FAIL %s" % label)


func _sea(seed_value := 0, cell: Array = OPEN_SEA, captain := "joao") -> State:
	var state := NewGame.create(captain, seed_value)
	state.port_id = -1
	state.position = cell.duplicate()
	return state


func _clone(state: State) -> State:
	var detached := State.new()
	var data: Dictionary = JSON.parse_string(JSON.stringify(state.to_dict(), "", true, true))
	check(detached.from_dict(data), "M1 reads M3 JSON snapshot")
	return detached


func _stock(state: State, food: int, water: int) -> void:
	var ship := state.vessel(state.flagship_id)
	ship.supplies.food = food
	ship.supplies.water = water
	ship.hold = maxi(ship.hold, State.occupied_hold(ship) + 10)


func _peer(state: State, fleet_id: String, cell: Array) -> Dictionary:
	var fleet: Dictionary = state.ai_fleets[fleet_id]
	fleet.position = cell.duplicate()
	return fleet


func _events(result: Dictionary, kind: String, condition := "") -> Array:
	return result.get("events", []).filter(func(event: Dictionary) -> bool:
		return event.type == kind and (condition.is_empty() or event.get("condition") == condition)
	)


func _seen(report: Dictionary, id: Variant, kind: String) -> Dictionary:
	for entry: Dictionary in report.get("contacts", []):
		if entry.kind == kind and entry.id == id:
			return entry
	return {}


func _check_navigation() -> void:
	var state := NewGame.create("joao", 17)
	var original := state.to_dict()
	check(Voyage.status(state).sail_level == Voyage.ANCHORED and state.to_dict() == original, "read-only navigation status works on untouched M1 state")
	check(Voyage.depart(state, 90.0).ok and state.position == LISBON and state.port_id == -1, "departure uses the native berth")
	check(Voyage.nearby(state).ports[0].id == 0, "Lisbon is in docking range")
	check(Voyage.dock(state, 129).code == "port_out_of_range" and state.port_id == -1, "cannot dock at a distant harbor")
	check(Voyage.dock(state, 0).ok and state.port_id == 0 and Voyage.sail_level(state) == Voyage.ANCHORED, "explicit docking restores the M1 port state")
	check(Voyage.depart(NewGame.create("ali")).code == "minimum_crew", "departure delegates crew validation to M1")

	state = _sea()
	var downwind := Voyage.speed_at_direction(state, 0, WIND)
	var upwind := Voyage.speed_at_direction(state, 4, WIND)
	check(downwind > upwind and upwind > 0.0, "following wind is faster than beating into the wind")
	var diagonal := Voyage.speed_at_direction(state, 1, WIND)
	check(is_equal_approx(Voyage.speed_at_heading(state, 22.5, WIND), (downwind + diagonal) / 2.0), "360-degree speeds interpolate between native octants")
	check(is_equal_approx(Voyage.speed_at_heading(state, -22.5, WIND), Voyage.speed_at_heading(state, 337.5, WIND)), "fractional headings wrap across north")
	check(Voyage.set_course_8(state, 3).ok and Voyage.heading(state) == 135.0, "eight-direction helm uses clockwise north as zero")
	check(Voyage.set_course(state, -90.0).ok and Voyage.heading(state) == 270.0, "continuous heading is normalized")
	check(not Voyage.set_course(state, INF).ok and not Voyage.set_course_8(state, 8).ok, "invalid headings are rejected")
	check(Voyage.set_sails(state, Voyage.HALF_SAIL).ok and is_equal_approx(Voyage.speed_at_direction(state, 0, WIND), downwind * 0.5), "half sail halves speed")
	check(Voyage.set_sails(state, Voyage.ANCHORED).ok and Voyage.speed_at_direction(state, 0, WIND) == 0.0, "anchor holds the fleet")
	Voyage.set_sails(state, Voyage.FULL_SAIL)
	Fleet.set_crew_watch(state, state.flagship_id, 10, 50, 40)
	check(Voyage.speed_at_direction(state, 0, WIND) < downwind, "insufficient sailing watch reduces propulsion")
	Fleet.set_crew_watch(state, state.flagship_id, 0, 50, 50)
	check(Voyage.speed_at_direction(state, 0, WIND) == 0.0, "no navigation watch means no propulsion")
	Fleet.set_crew_watch(state, state.flagship_id, 50, 25, 25)
	var escort := Fleet.make_ship("slow-escort", "hansa_cog", {"crew": 5})
	escort.propulsion_wear = 50
	state.ships.append(escort)
	var slow := Voyage.speed_at_direction(state, 0, WIND)
	check(slow > 0.0 and slow < downwind, "slowest assigned escort limits fleet speed")
	escort.crew = 0
	check(Voyage.speed_at_direction(state, 0, WIND) == 0.0, "an uncrewed escort stops formation movement")

	var seam := _sea(2, [2159, 1000])
	Voyage.set_course_8(seam, 2)
	var crossing := Voyage.advance_ticks(seam, 24)
	check(crossing.distance_tiles > 1.0 and seam.position[0] < 20 and seam.position[1] == 1000, "eastbound movement wraps the international seam")
	check(Voyage.is_water(Vector2i(Voyage.point(seam.position))), "seam crossing retains a legal two-by-two ship footprint")
	var coast := _sea(3, LISBON)
	Voyage.set_course_8(coast, 2)
	var blocked := Voyage.advance_ticks(coast, 36)
	check(blocked.hit_coast and Voyage.is_water(Vector2i(Voyage.point(coast.position))), "continuous movement stops or slides on the chart coast")


func _check_world_clock() -> void:
	var state := _sea(4)
	var control := _clone(state)
	var fleets_before := state.ai_fleets.duplicate(true)
	_peer(state, "md-11", [1501, 850])
	_peer(control, "md-11", [1501, 850])
	var result := Commands.anchor_rest(state, DAY)
	Clock.advance_ticks(control, DAY)
	check(result.ticks == DAY and result.days_crossed == 1 and state.tick == control.tick, "anchored ticks share the M1 calendar")
	check(state.ai_fleets.size() == 70 and state.ai_fleets == control.ai_fleets and state.ai_fleets != fleets_before, "one world clock day moves the 70 AI slots once")
	check(_events(result, "fleet_nearby").any(func(event: Dictionary) -> bool: return event.id == "md-11"), "advancement detects an AI encounter")
	check(result.distance_tiles == 0.0 and state.position == OPEN_SEA, "anchored waiting leaves the map position fixed")
	var pier := _sea(0, [64, 212])
	var arrival := Voyage.advance_ticks(pier, 1)
	check(_events(arrival, "port_nearby").size() == 1 and 100 in pier.discoveries.known_ports and pier.fame.adventure == 50,
		"approaching an unknown supply pier records the sighting and fame")
	check(Voyage.advance_ticks(pier, 1).events.is_empty() and pier.fame.adventure == 50, "stationary ticks do not repeat a contact event or discovery award")
	check(Voyage.dock(pier, 100).get("kind") == "supply" and pier.port_id == 100, "supply ports use the same berthing engine")

	var batch := _sea(31, [1600, 900])
	Voyage.set_course(batch, 28.0)
	var chunks := _clone(batch)
	Voyage.advance_ticks(batch, 60)
	for _tick in 60:
		Voyage.advance_ticks(chunks)
	check(batch.to_dict() == chunks.to_dict(), "one-step and batched sailing finish in the same world state")
	check(Voyage.status(batch).crew.flagship.fatigue > 0.0, "sailing accumulates fatigue")
	Commands.anchor_rest(batch, DAY)
	check(Voyage.status(batch).crew.flagship.fatigue == 0.0, "anchored rest recovers fatigue")
	check(_clone(batch).to_dict() == batch.to_dict(), "course, fractional position, clock, and weather round-trip")
	batch.elapsed_days = State.MAX_DAYS
	batch.tick = DAY - 1
	var before := batch.to_dict()
	check(Commands.anchor_rest(batch, 1).code == "clock_blocked" and batch.to_dict() == before, "calendar limits reject time and anchor changes atomically")


func _check_rations_and_shortages() -> void:
	var state := _sea()
	_stock(state, 210, 210)
	var ration := Commands.set_rations(state, 0.5, 75)
	check(ration.ok and ration.endurance.food.daily == 11 and ration.endurance.water.daily == 16, "food and water rations accept ratios and percentages")
	check(ration.endurance.food.days == 19 and ration.endurance.water.days == 13 and ration.endurance.days == 13, "endurance recalculates immediately using the limiting provision")
	var before := state.to_dict()
	check(Commands.set_rations(state, 0.09, 100).code == "invalid_ration" and state.to_dict() == before, "rations below ten percent are rejected atomically")
	check(Commands.set_rations(state, 10, 1.0).ok, "both ration endpoints are supported")
	Commands.set_rations(state, 0.5, 75)
	Commands.anchor_rest(state, DAY)
	check(Voyage.total_supply(state, "food") == 199 and Voyage.total_supply(state, "water") == 194, "actual daily use matches the endurance budget")
	check(Voyage.crew_condition(state, "flagship").morale < 100, "reduced rations lower morale")
	var pooled := _sea()
	_stock(pooled, 4, 5)
	pooled.ships.append(Fleet.make_ship("stores", "caravela_latina", {"crew": 10, "supplies": {"food": 30, "water": 30}}))
	var shared := Commands.anchor_rest(pooled, DAY)
	# $307EC / $308A6: use the first positive store. Partial rations
	# finish that issue, only an empty hold searches another vessel.
	check(Voyage.total_supply(pooled, "food") == 19 and Voyage.total_supply(pooled, "water") == 19
		and _events(shared, "shortage").is_empty(), "JP 4/5 partial serving leaves the escort with 19/19")
	var borrowed := Commands.anchor_rest(pooled, DAY)
	check(Voyage.total_supply(pooled,"food")==0 and Voyage.total_supply(pooled,"water")==0
		and not _events(borrowed,"shortage").is_empty(), "empty flagship takes remaining stores before escort eats")

	for fixture: Array in [[0, 1000, 6, 15], [1000, 0, 6, 17], [0, 0, 3, 16]]:
		var shortage := _sea()
		_stock(shortage, fixture[0], fixture[1])
		var grace := Commands.anchor_rest(shortage, (int(fixture[2]) - 1) * DAY)
		check(grace.ok and Voyage.total_crew(shortage) == 20, "shortage curve leaves the native grace period")
		var losses := Commands.anchor_rest(shortage, DAY)
		check(Voyage.total_crew(shortage) == fixture[3] and _events(losses, "shortage").size() == 1, "shortage curve matches the first casualty count")
		var sunk := Commands.anchor_rest(shortage, 12 * DAY)
		check(sunk.code == "voyage_lost" and Voyage.total_crew(shortage) == 0 and sunk.ticks < 12 * DAY, "prolonged shortage stops the voyage at total crew loss")

	var revolt := _sea()
	_stock(revolt, 1000, 0)
	var warning_day := -1
	var uprising_day := -1
	for day in range(1, 9):
		var watch := Commands.anchor_rest(revolt, DAY)
		if not _events(watch, "mutiny_warning").is_empty(): warning_day = day
		if not _events(watch, "mutiny").is_empty():
			uprising_day = day
			break
	check(warning_day > 0, "low morale warns of mutiny")
	check(uprising_day > warning_day and Voyage.crew_condition(revolt, "flagship").mutiny == "active", "ignored warning becomes a mutiny on a later day")
	Voyage.set_sails(revolt, Voyage.FULL_SAIL)
	check(Voyage.speed_at_direction(revolt, 0, WIND) == 0.0, "mutinous crew refuses to sail")
	check(Commands.settle_mutiny(revolt).code == "provisions_required", "mutiny talks check the offered provisions")
	_stock(revolt, 1000, 300)
	revolt.cash = 1000
	var peace := Commands.settle_mutiny(revolt, 500)
	check(peace.ok and peace.ships[0].mutiny == "none" and revolt.cash == 500, "provisions and bonus restore duty")
	check(Voyage.speed_at_direction(revolt, 0, WIND) > 0.0, "the settled ship resumes sailing")


func _check_weather() -> void:
	var state := _sea(5, [1320, 456])
	state.ships[0].cargo = {"31": 50}
	var warning := Commands.anchor_rest(state, 8)
	check(_events(warning, "weather_warning", "storm").size() == 1 and Voyage.wind_at(state).warning == "storm", "native storm sector and seeded luck produce advance warning")
	if Voyage.wind_at(state).warning != "storm":
		return
	var lighter := _clone(state)
	var oil := _clone(state)
	var damaged_escort := _clone(state)
	damaged_escort.ships.append(Fleet.make_ship("damaged", "hansa_cog", {"crew": 5, "hull": 2}))
	Fleet.assign_officer(damaged_escort, "md_crew_069", "captain", "damaged")
	var hull := int(state.ships[0].hull)
	check(Commands.jettison_cargo(lighter, 0, 31, 50).ok and lighter.ships[0].cargo.is_empty(), "all of a cargo lot can be jettisoned before a storm")
	var damage := Commands.anchor_rest(state, 8)
	Commands.anchor_rest(lighter, 8)
	check(_events(damage, "weather_started", "storm").size() == 1 and Voyage.wind_at(state).strength == 7, "storm begins with force-seven wind")
	check(state.ships[0].hull < hull and state.ships[0].propulsion_wear > 0 and state.ships[0].rudder_wear > 0, "storm wears hull, propulsion, and rudder")
	check(lighter.ships[0].hull > state.ships[0].hull, "jettisoning reduces storm damage with identical weather draws")
	var sinking := Commands.anchor_rest(damaged_escort, 8)
	check(_events(sinking, "ship_sunk").size() == 1 and damaged_escort.ships.size() == 1
		and damaged_escort.officers["md_crew_069"].role == "reserve", "storm sinking removes the escort and clears its officer post")
	check(_clone(damaged_escort).to_dict() == damaged_escort.to_dict(), "storm loss preserves a valid M1 save")
	oil.inventory.append(42)
	check(Commands.use_sea_item(oil, "香油").code == "storm_calmed" and 42 not in oil.inventory, "oil clears storm warning and is consumed")
	Commands.anchor_rest(oil, 8)
	check(Voyage.wind_at(oil).condition == "clear" and oil.ships[0].hull == hull, "oil prevention stops the warned storm")
	state.inventory.append(Commands.TALISMAN)
	check(Commands.use_sea_item(state, "护身符").code == "storm_calmed" and Voyage.wind_at(state).condition == "clear", "talisman calms an active storm")

	var doldrums := _sea(93, [1392, 528])
	var calm_warning := Commands.anchor_rest(doldrums, 8)
	check(_events(calm_warning, "weather_warning", "calm").size() == 1, "calm belt forecasts loss of wind")
	Commands.anchor_rest(doldrums, 8)
	Voyage.set_sails(doldrums, Voyage.FULL_SAIL)
	check(Voyage.wind_at(doldrums).condition == "calm" and Voyage.wind_at(doldrums).strength == 0, "calm belt sets effective wind to zero")
	check(Voyage.speed_at_direction(doldrums, 0) == 0.0, "sail-powered flagship is becalmed")
	var galley := _sea()
	galley.ships[0] = Fleet.make_ship("flagship", "light_galley", {"crew": 30})
	check(Voyage.speed_at_direction(galley, 0, {"direction": 0, "strength": 0}) > 0.0, "oars retain propulsion in calm weather")
	var fog := _sea(191, [1320, 96])
	fog.inventory.append(24)
	Commands.anchor_rest(fog, 8)
	var forecast := Commands.survey(fog).forecast as Dictionary
	check(forecast.condition == "fog" and forecast.warning and forecast.ticks_until == 8, "survey includes the time and type of a pending weather warning")
	Commands.anchor_rest(fog, 8)
	check(Voyage.wind_at(fog).condition == "fog" and Commands.lookout(fog).range_tiles == 2, "fog limits lookout range even with a spyglass")


func _check_health() -> void:
	var rats := _sea(5)
	_stock(rats, 400, 400)
	Voyage.voyage_data(rats, true).days_at_sea = 30
	var cat := _clone(rats)
	cat.inventory.append(Voyage.CAT_ID)
	var rats_result := Commands.anchor_rest(rats, DAY)
	var cat_result := Commands.anchor_rest(cat, DAY)
	check(_events(rats_result, "rats_started").size() == 1 and _events(rats_result, "rats_damage").size() == 1, "rat outbreak consumes food after thirty days")
	check(_events(cat_result, "rats_started").is_empty() and not Voyage.status(cat).health.rats
		and Voyage.total_supply(cat, "food") == Voyage.total_supply(rats, "food") + 10, "cat prevents rat infestation and stock loss")
	check(Commands.use_sea_item(cat, "猫").ok and Voyage.CAT_ID in cat.inventory, "cat remains aboard after use")
	check(Commands.use_sea_item(rats, "老鼠药").code == "item_not_held", "consumables require a held item")
	rats.inventory.append(Commands.RAT_POISON)
	check(Commands.use_sea_item(rats, "老鼠药").code == "rats_cleared" and not Voyage.status(rats).health.rats, "rat poison ends an active infestation")

	var scurvy := _sea(1)
	_stock(scurvy, 400, 400)
	scurvy.inventory = [Voyage.CAT_ID, Commands.LIME_JUICE, Commands.LIME_JUICE]
	Voyage.voyage_data(scurvy, true).days_at_sea = 60
	var sick := Commands.anchor_rest(scurvy, DAY)
	check(_events(sick, "scurvy_started").size() == 1 and Voyage.total_crew(scurvy) < 20, "scurvy takes crew after long voyages")
	check(Commands.use_sea_item(scurvy, "青柠汁").code == "scurvy_cured" and scurvy.inventory.count(Commands.LIME_JUICE) == 1, "lime juice cures scurvy using exactly one item")
	check(_events(Commands.anchor_rest(scurvy, DAY), "scurvy_damage").is_empty(), "cured crew has no scurvy losses the following day")

	var plague := _sea(31)
	_stock(plague, 400, 400)
	plague.inventory.append(Voyage.CAT_ID)
	Voyage.voyage_data(plague, true).days_at_sea = 45
	var infected := Commands.anchor_rest(plague, DAY)
	check(_events(infected, "plague_started").size() == 1 and _events(infected, "plague_damage").size() == 1, "plague can spread aboard and cause casualties")
	check(Commands.use_sea_item(plague, "船医").code == "no_ship_doctor", "medical treatment needs an assigned officer")
	check(Commands.set_ship_doctor(plague, "md_crew_069").ok and plague.officers["md_crew_069"].role == "vice", "medical duty retains the officer's M1 post")
	check(Commands.use_sea_item(plague, "船医").code == "plague_treated" and Voyage.status(plague).health.plague_days == 0, "ship's doctor ends a plague outbreak")


func _check_observation() -> void:
	var state := _sea(1, LISBON)
	_peer(state, "md-11", [110, 358])
	var lookout := Commands.lookout(state)
	var port := _seen(lookout, 0, "port")
	check(lookout.ok and lookout.range_tiles == 5 and not port.is_empty(), "sailing watch sees Lisbon and determines lookout distance")
	check(not port.is_empty() and port.get("bearing_degrees") == 90.0 and float(port.get("distance_nm", 0.0)) > 0.0, "lookout reports degrees and nautical miles")
	check(_seen(lookout, "md-11", "fleet").is_empty(), "fleet beyond unaided view is absent")
	state.inventory.append(24)
	lookout = Commands.lookout(state)
	check(lookout.range_tiles == 10 and not _seen(lookout, "md-11", "fleet").is_empty(), "spyglass doubles reach and reveals foreign fleet")
	var scout := Commands.inspect_fleet(state, "md-11")
	check(scout.ok and scout.nation == 1 and not scout.commander_name.is_empty() and scout.ship_count == scout.ships.size(), "inspect reports fleet nationality and commander")
	check(scout.hull > 0 and scout.hull <= scout.hull_max and scout.intent in ["trade", "patrol"], "inspect returns durability and destination intent")
	check(Commands.inspect_fleet(state, "md-00").code == "out_of_range", "reserved fleets cannot be inspected")
	check(not _seen(Commands.lookout(_sea(0, [64, 212])), 100, "supply").is_empty(), "lookout distinguishes supply piers")
	check(not _seen(Commands.lookout(_sea(0, [168, 272])), 130, "village").is_empty(), "lookout distinguishes villages")
	var before := state.to_dict()
	var bare := Commands.survey(state)
	check(bare.code == "no_instrument" and bare.coordinates == null and bare.has("wind") and bare.has("forecast"), "unaided survey still yields wind and forecast")
	check(state.to_dict() == before, "lookout and survey queries do not consume time or random draws")
	state.inventory.append(20)
	var quadrant := Commands.survey(state)
	check(quadrant.ok and quadrant.instrument.id == 20 and not quadrant.trained and quadrant.instrument.precision_degrees == 10, "untrained navigator measures coarser coordinates with a quadrant")
	state.discoveries.skills |= Commands.SURVEY_SKILL
	state.inventory.append(21)
	var sextant := Commands.survey(state)
	check(sextant.trained and sextant.instrument.id == 21 and sextant.instrument.precision_degrees == 2, "trained surveyor selects the more precise sextant")
	check(sextant.coordinates.latitude > 0 and sextant.coordinates.longitude < 0 and sextant.coordinates.longitude_hemisphere == "W", "survey derives signed geographic coordinates from the chart")


func _check_transfers() -> void:
	var state := _sea()
	var flagship: Dictionary = state.ships[0]
	flagship.cargo = {"31": 12, "16": 2}
	flagship.supplies.merge({"materials": 70, "ammo": 60}, true)
	var escort := Fleet.make_ship("escort", "caravela_latina", {"crew": 10, "hold": 40})
	state.ships.append(escort)
	var totals := Voyage.endurance(state)
	var stores := {"water": 23, "food": 30, "ammo": 17, "materials": 20}
	var transfer := Commands.transfer_between_ships(state, 0, 1, {"cargo": {31: 5}, "supplies": stores, "crew": 4})
	check(transfer.ok and flagship.cargo["31"] == 7 and escort.cargo["31"] == 5, "cargo transfer conserves the manifest amount")
	check(flagship.crew == 16 and escort.crew == 14 and Voyage.total_crew(state) == 30, "sailors transfer without changing fleet complement")
	check(escort.supplies == stores and flagship.supplies == {"water": 77, "food": 70, "ammo": 43, "materials": 50}, "all four kinds of stores conserve exact M1 points")
	check(Voyage.endurance(state).water.stock == totals.water.stock and Voyage.endurance(state).food.stock == totals.food.stock, "provision totals stay unchanged after transfer")
	var before := state.to_dict()
	check(not Commands.transfer_between_ships(state, 0, 1, {"cargo": {"31": 1}, "supplies": {"water": 78}, "crew": 1}).ok
		and state.to_dict() == before, "mixed invalid transfer rolls back every component")
	escort.cargo.merge({"0": 1, "1": 1, "2": 1, "3": 1})
	before = state.to_dict()
	check(Commands.transfer_between_ships(state, 0, 1, {"cargo": {"16": 1}}).code == "hold_capacity"
		and state.to_dict() == before, "a sixth manifest lot is refused without loss")
	var dumped := Commands.jettison_cargo(state, 0, 31, 3)
	check(dumped.ok and dumped.hold_used == State.occupied_hold(flagship) and flagship.cargo["31"] == 4, "jettison frees hold space and removes only the chosen goods")
	check(not Commands.jettison_cargo(state, 0, 31, 5).ok and flagship.cargo["31"] == 4, "jettison rejects quantities beyond the lot")
	check(_clone(state).to_dict() == state.to_dict(), "transfers preserve the M1 ship schema")


func _check_coast() -> void:
	var state := _sea(0, LISBON)
	check(Shore.enter_coast(_sea()).code == "coast_out_of_range", "open ocean provides no landing site")
	check(Shore.collect_water(state, 1).code == "landing_required", "freshwater collection requires a landing")
	var landing := Shore.enter_coast(state, [120, 358])
	check(landing.ok and landing.landing.spring and Voyage.sail_level(state) == Voyage.ANCHORED, "native coast landing moors the fleet and locates a spring")
	if not landing.ok:
		return
	check(Voyage.set_sails(state, Voyage.FULL_SAIL).code == "return_from_shore", "shore party must return before sails can be raised")
	var water := Shore.collect_water(state, 3, 0)
	check(water.ok and water.water_loaded == 30 and water.days_crossed == 1 and state.position == LISBON, "coast loads fresh water over a stationary day")
	check(Voyage.total_supply(state, "water") == 119, "onshore water use follows the half-consumption rule")
	var flagship: Dictionary = state.ships[0]
	flagship.hull -= 6
	flagship.supplies.materials = 20
	var repairs := Shore.repair(state, 0, "hull", 1)
	check(repairs.ok and repairs.points == 5 and flagship.supplies.materials == 10 and flagship.hull == flagship.hull_max - 1, "shore repair uses one barrel per five hull points")
	var food := Shore.search_food(state, 0)
	check(food.ok and food.food_found >= food.food_loaded and food.food_loaded > 0 and food.days_crossed == 1 and food.has("attacked"), "coastal foraging takes a day and reports its risk and yield")
	var tick := state.tick
	check(Shore.wait(state, 3).ticks == 3 and state.tick == tick + 3 and state.position == LISBON, "coastal wait runs the same weather and clock while camped")
	check(Shore.leave(state).ok and Voyage.landing(state).is_empty(), "shore party returns to the moored fleet")
	var desert := _sea(0, [366, 433])
	var dry := Shore.enter_coast(desert, [365, 434])
	check(dry.ok and dry.landing.kind == "desert" and not dry.landing.spring, "the native desert coast has no spring")
	var dry_search := Shore.collect_water(desert, 1)
	check(dry_search.code == "no_spring" and dry_search.water_loaded == 0 and dry_search.days_crossed == 1,
		"an unsuccessful water expedition still spends a day")


func _check_villages() -> void:
	var state := _sea(0, [168, 272])
	_stock(state, 200, 200)
	check(Shore.enter_village(_sea(0, [356, 418]), 131).code == "village_unavailable", "village entry honors captain-specific M1 availability")
	check(Shore.enter_village(state, 134).code == "village_out_of_range", "distant villages cannot be entered")
	var contact := Voyage.advance_ticks(state, 1)
	check(_events(contact, "village_nearby").size() == 1, "voyage detects the village landing point")
	var landing := Shore.enter_village(state, 130)
	check(landing.ok and "explore" in landing.actions and "raid" in landing.actions, "entering a village returns available commands")
	if not landing.ok:
		return
	var original_fame := int(state.fame.adventure)
	var result := Shore.explore(state)
	check(result.code == "found" and result.finding.id == 130 and result.finding.icon.ends_with("/130.png"), "exploration records the catalog finding and icon")
	check(state.discoveries.findings.has("130") and state.fame.adventure == original_fame + result.fame_gained and result.fame_gained > 0, "a finding is scored once in the M1 world")
	var before := state.to_dict()
	var repeat := Shore.explore(state)
	check(repeat.code == "already_found" and repeat.fame_gained == 0 and before == state.to_dict(), "repeat exploration cannot farm points or consume a day")
	var stores := Voyage.total_supply(state, "food")
	var meal := Shore.entertain(state)
	check(meal.ok and meal.hospitality == 5 and Voyage.total_supply(state, "food") == stores - 20, "hosting villagers costs two barrels and builds hospitality")
	state.ships[0].cargo = {"31": 2}
	var gift := Shore.entertain(state, 31, 1)
	check(gift.ok and gift.hospitality > meal.hospitality and state.ships[0].cargo["31"] == 1, "trade goods can be offered to increase hospitality")
	var stats: Dictionary = Voyage.admiral(state).stats
	var charm := int(stats["魅力"])
	var luck := int(stats["运气"])
	var raid := Shore.raid(state)
	check(raid.ok and raid.food_loaded > 0 and raid.hospitality < gift.hospitality and raid.days_crossed == 1, "raiding loots provisions and damages hospitality")
	check(stats["魅力"] == charm - 2 and stats["运气"] == luck - 2 and raid.charm_lost == 2 and raid.luck_lost == 2, "raiding applies charm and luck penalties")
	check(_clone(state).to_dict() == state.to_dict(), "village progress, landing, findings and expedition penalties survive save and load")
	var hostile_wildlife := _sea(0, [384, 503])
	Shore.enter_village(hostile_wildlife, 133)
	var reptiles := Shore.explore(hostile_wildlife)
	check(reptiles.code == "found" and reptiles.crew_lost > 0 and Voyage.total_crew(hostile_wildlife) < 20, "dangerous discovery can succeed with casualties")
	var remote := _sea(0, [1573, 886])
	_stock(remote, 600, 600)
	Shore.enter_village(remote, 227)
	check(Shore.explore(remote).code == "exploration_failed" and remote.discoveries.findings.is_empty(), "difficult discoveries require enough aptitude and village help")
	for _meal in 12:
		Shore.entertain(remote)
	check(Shore.explore(remote).code == "found", "improving village hospitality can open a difficult discovery")


func _check_treasure() -> void:
	var state := _sea(0, LISBON)
	check(Shore.chart(state, 80).code == "chart_not_held", "treasure location requires ownership of its own map")
	state.inventory = [80, 81]
	var map := Shore.chart(state, "面具的地图")
	check(map.ok and map.position == [888, 642] and map.item_id == 90, "held chart uses captain-specific native coordinates")
	check(Commands.use_sea_item(state, 80) == map, "at-sea item use can read a held treasure chart")
	Shore.enter_coast(state, [120, 358])
	var before := state.to_dict()
	check(Shore.dig(state, 80).code == "wrong_dig_site" and state.to_dict() == before, "digging at the wrong coordinates is atomic")
	Shore.leave(state)
	state.position = [886, 642]
	check(Shore.enter_coast(state, map.position).ok, "held map permits landing at the correct treasure spot")
	var treasure := Shore.dig(state, 80)
	check(treasure.ok and treasure.code == "treasure_excavated" and state.inventory == [90, 81], "digging swaps only the matching map for its treasure")
	check(state.discoveries.get("treasures", {}).has("90") and treasure.days_crossed == 1, "excavation is recorded and costs one day")
	state.inventory.append(80)
	check(Shore.dig(state, 80).code == "already_excavated" and state.inventory.count(90) == 1, "a duplicate map cannot award the same treasure twice")


func _check_negotiation() -> void:
	var state := _sea(4, LISBON)
	state.cash = 10_000
	var friend := _peer(state, "md-11", [117, 358])
	_peer(state, "md-21", [116, 358])
	_peer(state, "md-31", [118, 359])
	_peer(state, "md-61", [117, 359])
	var encounter := Negotiation.options(state, "md-11")
	check(encounter.ok and encounter.attitude == "friendly" and "greet" in encounter.actions and "trade_supply" in encounter.actions, "friendly fleets offer peaceful negotiation")
	check(Negotiation.options(state, "md-31").get("attitude") == "neutral", "neutral fleets have their own contact classification")
	check(Negotiation.options(state, "md-21").get("attitude") == "hostile" and Negotiation.greet(state, "md-21").code == "fleet_unwilling", "hostile fleets reject peaceful greeting")
	var pirates := Negotiation.options(state, "md-61")
	check(pirates.get("attitude") == "pirate" and "engage_battle" in pirates.get("actions", []) and "trade_supply" not in pirates.get("actions", []), "pirate contact offers the appropriate combat choices")
	check(Negotiation.options(state, "md-00").code == "out_of_range", "negotiation requires a valid nearby fleet")
	var greeting := Negotiation.greet(state, "md-11")
	check(greeting.ok and greeting.code == "greeted" and greeting.target_port == friend.target_port, "hail yields the commander's actual destination")
	check(greeting.markets.any(func(market: Dictionary) -> bool: return market.id == 0 and not market.prices.is_empty()), "greeting reveals neighboring port quotes from the M1 economy")
	var treasury := int(friend.treasury) * 100
	var deal := Negotiation.trade_supply(state, "md-11", {"water": 20, "food": 30})
	check(deal.ok and deal.received == {"water": 20, "food": 30} and state.cash == 10_000 - int(deal.paid), "peaceful supply trade loads the requested stores for quoted cash")
	check(Voyage.total_supply(state, "water") == 120 and Voyage.total_supply(state, "food") == 130
		and deal.fleet_reserves.food == encounter.supplies.food - 30 and treasury + deal.paid == int(friend.treasury) * 100 + int(friend.treasury_coins), "trade conserves fleet stores and coins")
	var before := state.to_dict()
	check(Negotiation.trade_supply(state, "md-11", {"water": 10, "food": 9900}).code == "fleet_supply_limit"
		and state.to_dict() == before, "failed sea trade leaves both fleets and cash unchanged")
	check(Negotiation.withdraw(state, "md-11").escaped and state.pending_encounter.is_empty() and not friend.encounterable, "peaceful withdrawal releases contact with M1 cooldown")
	check(not _seen(Commands.lookout(state), "md-11", "fleet").is_empty() and Commands.inspect_fleet(state, "md-11").ok
		and Negotiation.options(state, "md-11").code == "out_of_range", "cooldown blocks contact while the fleet remains visible to lookout and inspection")

	var intimidator := _sea(4, [142, 374], "catalina")
	var target := _peer(intimidator, "md-11", [141, 374])
	var weak := _clone(intimidator)
	intimidator.fame.piracy = 20_000
	Voyage.admiral(intimidator).stats["魅力"] = 100
	intimidator.ships.append(Fleet.make_ship("gun-escort", "md_ship_10", {"crew": 150, "guns": 50, "supplies": {"ammo": 500}}))
	var money := int(target.treasury) * 100
	var rival := int(intimidator.relations[State.NEUTRAL][1])
	var strong_demand := Negotiation.demand_tribute(intimidator, "md-11")
	var weak_demand := Negotiation.demand_tribute(weak, "md-11")
	check(strong_demand.surrendered and strong_demand.tribute > 0 and intimidator.cash == strong_demand.tribute, "a successful intimidation pays tribute from the opposing treasury")
	check(strong_demand.chance > weak_demand.chance, "firepower, charm and pirate fame improve intimidation odds")
	check(money - strong_demand.tribute == int(target.treasury) * 100 + int(target.treasury_coins)
		and intimidator.fame.piracy > 20_000 and intimidator.relations[1][6] == intimidator.relations[6][1]
		and intimidator.relations[6][1] < rival, "tribute updates gold, pirate fame, and symmetric diplomatic relations")
	check(not target.encounterable and intimidator.pending_encounter.is_empty(), "surrender consumes the fleet contact for the day")
	var escape := _sea(4, LISBON)
	_peer(escape, "md-61", [117, 359])
	var retreat := Negotiation.withdraw(escape, "md-61")
	check(retreat.ok and retreat.chance < 100 and retreat.escaped, "escaping hostile ships is a seamanship and speed roll")


func _check_battle() -> void:
	var state := _sea(9, [142, 374], "catalina")
	var peer := _peer(state, "md-11", [141, 374])
	var escort := Fleet.make_ship("escort", "caravela_latina", {"crew": 20, "guns": 2, "supplies": {"ammo": 47}})
	state.ships.append(escort)
	check(Fleet.assign_officer(state, "md_crew_072", "captain", "escort"), "escort has its own appointed captain")
	var order := Negotiation.engage_battle(state, "md-11")
	check(order.ok and order.code == "battle_ready" and state.pending_encounter.phase == "battle", "battle command commits the M1 encounter slot")
	if not order.ok:
		return
	var battle: Dictionary = order.battle
	check(battle.mode == "fleet" and battle.player_fleet.ships.size() == 2 and battle.opponent_fleet.ships.size() == peer.ships.size(), "handoff contains both whole fleets")
	check(battle.player.id == state.flagship_id and battle.player.ammo == 50 and battle.player.supplies.ammo == 500, "battle ammunition uses whole shots while preserving exact source supply points")
	check(battle.player_escorts[0].ammo == 4 and battle.player_escorts[0].commander_id == "md_crew_072"
		and battle.opponent_fleet.commander_id == peer.commander_id, "battle snapshot retains officers, escort capacities and enemy command")
	check(battle.position == state.position and battle.tick == state.tick and Catalog.json_value(battle), "battle handoff keeps serializable world position, time and weather")
	var hex := Battle.new(battle).snapshot()
	check(hex.fleet_mode and hex.player_fleet.size() == 2 and hex.enemy_fleet.size() == peer.ships.size()
		and hex.player.ammo == 50, "existing hex battle entry consumes the M3 handoff directly")
	check(Negotiation.engage_battle(state, "md-11").code == "encounter_active" and Voyage.advance_ticks(state).code == "encounter_active", "pending combat rejects duplicate starts and pauses world advancement")
	battle.player.hull = 0
	battle.opponent_fleet.commander.name = "changed"
	check(state.ships[0].hull > 0 and Negotiation.battle_snapshot(state).player.hull > 0
		and Negotiation.battle_snapshot(state).opponent_fleet.commander.name != "changed", "battle results cannot mutate the world or stored encounter through aliases")
	var cold := _clone(state)
	check(Negotiation.battle_snapshot(cold) == Negotiation.battle_snapshot(state), "battle handoff is recoverable after saving and loading")
	check(AI.release_encounter(cold, "md-11") and Negotiation.battle_snapshot(cold).is_empty(), "battle consumer can release the encounter through M1")
