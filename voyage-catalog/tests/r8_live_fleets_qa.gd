extends SceneTree

const Opening := preload("res://joao_opening.gd")
const Sea := preload("res://lisbon_sea.gd")
const Bridge := preload("res://uw2_core/runtime_bridge.gd")
const AI := preload("res://uw2_core/fleet_ai.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Route := preload("res://fleet_route.gd")
const World := preload("res://uw2_core/world_state.gd")
const Voyage := preload("res://uw2_core/sea/sea_voyage.gd")
const DAYS := 10
const SUBTICKS := 4
const REGIONS := {"md-48": 26, "md-59": 26, "md-15": 6, "md-16": 12}

var passed := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game := _depart_lisbon()
	var sea := _chart(game)
	_check_world(game, sea)
	await process_frame
	_check_wrap(sea)
	_check_save(game, sea)
	sea.free()
	_check_contact()
	await process_frame
	print("PASSED ASSERTIONS: %d" % passed)
	print("FAILURES: %d" % failures)
	quit(int(failures > 0))


func _check_world(game: Opening, sea: Sea) -> void:
	var day_zero := game._bank_elapsed_days
	var sea_day_zero := game._sea_days
	var seed_value := game.sailing_weather.seed
	sea._anchor_seconds = 0.0
	game.seville_tick = 0
	sea.set_regular_fleet_day(sea_day_zero, true)
	var nav := game.fleet_contacts.navigation_at(day_zero, 0, seed_value)
	var origins := nav.ai_fleets.duplicate(true)
	var previous := {}
	var moved := {}
	var moved_days := {}
	var changed_heading := {}
	var docked := {}
	var regional_samples := {}
	var water_samples := 0
	var maximum_step := 0.0
	var obeyed_coasts := true
	var aligned_headings := true
	var valid_docking := true
	var frames_per_day := Opening.DAY_TICKS * SUBTICKS
	for sample in range(DAYS * frames_per_day + 1):
		@warning_ignore("integer_division")
		var day := sample / frames_per_day
		@warning_ignore("integer_division")
		var tick := sample / SUBTICKS % Opening.DAY_TICKS
		game._bank_elapsed_days = day_zero + day
		game._sea_days = sea_day_zero + day
		game.seville_tick = tick
		sea._anchor_seconds = (float(sample % SUBTICKS) / SUBTICKS) * Sea.HALF_HOUR_SECONDS
		sea.set_regular_fleet_day(game._sea_days, true)
		if sample % frames_per_day == 0:
			for fleet: Dictionary in nav.ai_fleets.values():
				if fleet.position != origins[fleet.id].position:
					moved_days[fleet.id] = true
				if fleet.mode == "docked":
					docked[fleet.id] = true
					valid_docking = valid_docking and not fleet.encounterable and fleet.dock_days in range(1, 15)
		var current := {}
		for fleet: Dictionary in game.fleet_contacts.nearby(Vector2.ZERO, game._sea_days, 2500.0, true):
			var at: Vector2 = fleet.position
			var heading: Vector2 = fleet.heading
			current[fleet.id] = fleet
			water_samples += 1
			obeyed_coasts = obeyed_coasts and sea.terrain_is_water(Vector2i(at.floor()))
			aligned_headings = aligned_headings and is_equal_approx(heading.length(), 1.0)
			if REGIONS.has(fleet.id):
				var berth := Voyage.point(Catalog.HARBORS.data[REGIONS[fleet.id]].berth)
				if Voyage.delta(at, berth).length() < 10.0:
					regional_samples[fleet.id] = regional_samples.get(fleet.id, 0) + 1
			if previous.has(fleet.id):
				var displacement := Voyage.delta(previous[fleet.id].position, at)
				var distance := displacement.length()
				maximum_step = maxf(maximum_step, distance)
				if distance > 0.0001:
					moved[fleet.id] = moved.get(fleet.id, 0) + 1
					aligned_headings = aligned_headings and displacement.dot(previous[fleet.id].heading) >= -0.0001
					if not heading.is_equal_approx(previous[fleet.id].heading):
						changed_heading[fleet.id] = true
		previous = current
	var reserved := origins.values().filter(func(fleet: Dictionary) -> bool: return fleet.mode == "reserved")
	var active := origins.size() - reserved.size()
	check(origins.size() == 70 and active == 63 and reserved.size() == 7, "70 slots retain their 63 active fleets and 7 reserved slots")
	check(reserved.all(func(fleet: Dictionary) -> bool: return nav.ai_fleets[fleet.id] == fleet), "reserved slots stay inactive")
	check(moved.size() == active and moved.values().min() > SUBTICKS, "all active fleets sail between fractional half-hour samples")
	check(moved_days.size() == active, "all active fleets advance to different cells over ten days")
	check(obeyed_coasts, "every sampled hull stays on water")
	check(aligned_headings and changed_heading.size() * 10 >= active * 9,
		"headings follow each sailing leg and update when fleets turn")
	check(maximum_step < 1.0, "fractional steps remain continuous, including midnight")
	var service := World.new()
	service.ai_fleets = nav.ai_fleets.duplicate(true)
	service.rng = nav.rng.duplicate()
	service.elapsed_days = nav.elapsed_days
	var restarted := {}
	for _day in 14:
		service.elapsed_days += 1
		AI.advance_day(service)
		for id: String in docked:
			if service.ai_fleets[id].mode == "at_sea":
				restarted[id] = true
	check(valid_docking and not docked.is_empty() and restarted.size() == docked.size(), "fleets dock, wait, and set out again")
	for id: String in REGIONS:
		check(int(regional_samples.get(id, 0)) > SUBTICKS, "%s sails within 10 cells of its Iberian port" % id)
	print("WORLD SLOTS: %d total, %d active, %d reserved" % [origins.size(), active, reserved.size()])
	print("LIVE MOTION: %d/%d fleet tracks move within the half-hour, %d/%d change cells over %d days" %
		[moved.size(), active, moved_days.size(), active, DAYS])
	print("OCEAN AND HEADING: %d quarter-tick positions checked, %d fleets turned, largest step %.3f cells" %
		[water_samples, changed_heading.size(), maximum_step])
	print("DOCKING: %d fleets arrived by day %d, %d of those departed again by day %d" %
		[docked.size(), DAYS, restarted.size(), DAYS + 14])
	print("IBERIAN TRAFFIC: %s" % JSON.stringify(regional_samples))


func _check_wrap(sea: Sea) -> void:
	# This connected pair of nodes straddles longitude zero.
	var node := Route.anchor_node(Vector2i(8, 175))
	var fleet := {"position": [2158, 180], "route": [node], "route_step": 0}
	var west := AI.sailing_pose(fleet, 0.10)
	var east := AI.sailing_pose(fleet, 0.20)
	check(Route.node_cell(node) == Vector2i(8, 175) and west.position.x > 2159.0 and east.position.x < 1.0,
		"the live path crosses the longitude seam by the short route")
	check(sea.terrain_is_water(Vector2i(west.position.floor())) and sea.terrain_is_water(Vector2i(east.position.floor()))
		and west.heading.x > 0 and west.heading == east.heading, "the seam crossing stays in water and keeps its heading")
	check(sea._ship_sprite(east.heading, 1) == Rect2(16, 16, 16, 16), "the sail sprite faces northeast on this leg")


func _check_save(game: Opening, sea: Sea) -> void:
	sea._anchor_seconds = Sea.HALF_HOUR_SECONDS * 0.5
	sea.sync_fleet_navigation()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(game.fleet_contacts.save_state()))
	var resumed := Opening.FleetContacts.new(Opening.FleetCatalog.voyages())
	if not check(resumed.restore_state(saved), "restore the JSON fleet save"):
		return
	_check_appointed_commander(saved)
	var warm := game.fleet_contacts.nearby(Vector2.ZERO, game._sea_days, 2500.0)
	check(not warm.is_empty() and resumed.nearby(Vector2.ZERO, game._sea_days, 2500.0) == warm,
		"cold load preserves the visible positions and headings at a fractional tick")
	var malformed := saved.duplicate(true)
	malformed.navigation.fleets["md-15"].route_step = 123456
	check(not resumed.restore_state(malformed) and resumed.nearby(Vector2.ZERO, game._sea_days, 2500.0) == warm,
		"a rejected fleet route leaves the previous live state intact")
	var earlier := saved.duplicate(true)
	earlier.erase("navigation")
	var legacy := Opening.FleetContacts.new(Opening.FleetCatalog.voyages())
	check(legacy.restore_state(earlier), "read a save from before world fleet navigation")
	legacy.set_live_clock(game._bank_elapsed_days, game.seville_tick, game.sailing_weather.seed, 0.5)
	check(not legacy.fleet_pose("md-59", game._sea_days).is_empty(), "an older save can start a live route")
	for contacts: Opening.FleetContacts in [resumed, game.fleet_contacts]:
		contacts.set_live_clock(game._bank_elapsed_days + 9, 17, game.sailing_weather.seed, 0.5)
	check(resumed.save_state().navigation == game.fleet_contacts.save_state().navigation,
		"cold and uninterrupted routes take the same orders and docking rolls")


func _check_contact() -> void:
	var game := _depart_lisbon()
	var sea := _chart(game)
	var bridge := Bridge.new()
	var peer := "md-59"
	game.pass_sea_ticks(Opening.DAY_TICKS * 2)
	sea.set_regular_fleet_day(game._sea_days, true)
	var tick := game.seville_tick
	var before_frame := game.fleet_contacts.fleet_pose(peer, game._sea_days)
	@warning_ignore("integer_division")
	game.sailing_weather.period = (game._bank_elapsed_days * Opening.DAY_TICKS + tick) / 8
	sea._step_helm(Vector2.ZERO, Sea.HALF_HOUR_SECONDS * 0.5)
	var pose := game.fleet_contacts.fleet_pose(peer, game._sea_days)
	check(game.seville_tick == tick and before_frame.get("position") != pose.get("position"),
		"an anchored frame advances the chart fleet within one half-hour")
	if not check(not pose.is_empty(), "the Dutch fleet is at sea"):
		sea.free()
		return
	var point: Vector2 = pose.position
	check(point.distance_to(Voyage.point(Catalog.HARBORS.data[26].berth)) < 5.0,
		"the contact exercise intercepts the Dutch fleet off Ceuta")
	var course := _approach(sea, point)
	if not check(course != Vector2.ZERO, "the moving ship has a navigable approach"):
		sea.free()
		return
	var just_outside := point - course * (AI.CONTACT_RANGE + 0.08)
	sea.apply_ship_state({"position": just_outside, "heading": course, "targeted": false,
		"remainder": Sea.HALF_HOUR_SECONDS * 0.5})
	var greeting := bridge.execute_sea_command(game, "greet", {"fleet_id": peer}, sea)
	check(greeting.get("code") == "out_of_range", "contact excludes a visible ship just outside the fractional radius")
	sea._advance(course, 0.16)
	var sighting := _find(sea.watch_contacts(), peer)
	var nearest := game.fleet_contacts.nearest(sea.ship_position(), game._sea_days)
	check(sighting.get("position") == point and nearest.get("id") == peer and sea._fleet_button.visible,
		"sailing into range makes the same target visible to lookout and the contact button")
	var seen := _find(bridge.world_fleets_near(game, sea.ship_position()), peer)
	var commands := _find(bridge.sea_commands_snapshot(game, sea).lookout.contacts, peer)
	var inspected := bridge.execute_sea_command(game, "inspect_fleet", {"fleet_id": peer}, sea)
	var pair := [point.x, point.y]
	var live := bridge.sync_from_legacy(game, sea)
	check(live.ai_fleets[peer].position == pair and seen.get("position") == pair and commands.get("position") == pair
		and inspected.get("position") == pair, "bridge snapshot, map query, lookout, and inspection report the exact moving position")
	check(World.new().from_dict(live.to_dict()), "a live bridge snapshot serializes valid route anchors")
	greeting = bridge.execute_sea_command(game, "greet", {"fleet_id": peer}, sea)
	check(greeting.get("code") == "greeted" and greeting.get("target_port") == inspected.get("target_port"),
		"peaceful negotiation opens with the sighted fleet and its current destination")
	# An accepted fractional hail must not be converted to a failed lookout.
	var remote := Voyage.position(live)+Vector2(20,0)
	live.ai_fleets[peer].position=[remote.x,remote.y]
	live.set_meta(AI.CONTACT_ORIGIN,remote-Vector2(2.48,0))
	var message:=preload("res://uw2_core/sea/fleet_negotiation.gd").greet(live,peer)
	check(message.get("code")=="greeted" and message.get("target_port")==inspected.get("target_port"),"approved hail survives differing contact and lookout origins")
	var selected: Array[String] = []
	sea.regular_fleet_contact.connect(func(id: String) -> void: selected.append(id))
	sea.request_regular_fleet()
	check(selected == [peer], "the chart's contact button targets the same fleet")
	var loaded := Opening.new()
	check(loaded.restore(JSON.parse_string(JSON.stringify(game.to_save())))
		and loaded.contact_fleet(peer, sea.ship_position()), "a full legacy voyage load can engage at the saved live position")
	var battle := bridge.execute_sea_command(game, "negotiate_battle", {"fleet_id": peer}, sea)
	var opponent: Dictionary = battle.get("battle", {}).get("opponent_fleet", {})
	var opponent_position: Variant = opponent.get("position")
	var same_position: bool = (opponent_position is Array and opponent_position.size() == 2
		and (opponent_position[0] is int or opponent_position[0] is float)
		and (opponent_position[1] is int or opponent_position[1] is float)
		and Voyage.point(opponent_position) == point)
	if check(battle.get("code") == "battle_ready" and opponent.get("id") == peer and same_position
			and battle.has("battle_engine"), "negotiation starts the tactical battle against that exact live fleet"):
		var engine: Variant = battle.battle_engine
		var settlement := bridge.sync_from_legacy(game, sea)
		check(engine.surrender().ok and engine.apply_result(settlement).ok and bridge.sync_back_to_legacy(game, settlement)
			and game.fleet_defeated, "the tactical battle settles against the same fleet route")
	print("CONTACT: %s at (%.3f, %.3f), contact distance %.3f cells" %
		[peer, point.x, point.y, float(nearest.get("distance", -1.0))])
	sea.free()


func _depart_lisbon() -> Opening:
	var game := Opening.new()
	game.sailing_weather.seed = 1
	for action in ["next", "next", "go_home", "accept", "yard", "take_ship", "back", "church", "recruit",
			"back", "pier", "sail", "confirm_sail"]:
		check(game.act(action), "opening action " + action)
	game.sailing_weather.seed = 1
	game.seville_tick = Opening.FIRST_DEPARTURE_TICK
	return game


func _chart(game: Opening) -> Sea:
	var sea := Sea.new()
	sea.regular_fleets = game.fleet_contacts
	sea.voyage_model = game
	sea.size = Vector2(1158, 600)
	root.add_child(sea)
	sea.set_physics_process(false)
	return sea


func _approach(sea: Sea, point: Vector2) -> Vector2:
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var outside := point - direction * (AI.CONTACT_RANGE + 0.08)
		var inside := point - direction * (AI.CONTACT_RANGE - 0.08)
		if sea.terrain_is_water(Vector2i(outside.floor())) and sea._clear_water_segment(outside, inside):
			return direction
	return Vector2.ZERO


func _find(rows: Array, id: String) -> Dictionary:
	for row: Dictionary in rows:
		if str(row.get("id")) == id:
			return row
	return {}


func check(condition: bool, label: String) -> bool:
	if condition:
		passed += 1
	else:
		failures += 1
		printerr("FAIL %s" % label)
	return condition


func _check_appointed_commander(saved: Dictionary) -> void:
	# A defeated fleet can re-use its record after the commander joins another.
	var data := saved.duplicate(true)
	var active: Dictionary = data.navigation.fleets["md-19"]
	var inactive: Dictionary = data.navigation.fleets["md-28"]
	var officer := "md_crew_079"
	var appointment := {"commander": officer, "day": 0, "generation": 1,
			"level": 1, "navigation": 60, "strength": 60}
	active.commander_id = officer
	AI.deactivate(inactive)
	inactive.commander_id = officer
	data.resolved = ["md-28"]
	data.reformed = {"md-19": appointment, "md-28": appointment.duplicate()}
	var probe := Opening.FleetContacts.new(Opening.FleetCatalog.voyages())
	check(probe.restore_state(data), "inactive commander history does not override the active appointment")
	data.resolved = []
	check(not probe.restore_state(data), "two active appointments for one commander are still invalid")
