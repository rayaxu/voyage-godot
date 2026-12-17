extends SceneTree

# godot --headless --path . --script res://tests/canal_campaign_qa.gd

const Game := preload("res://joao_opening.gd")
const Sea := preload("res://lisbon_sea.gd")
const OpeningSlots := preload("res://opening_slots.gd")
const View := preload("res://opening_view.gd")
var failures := 0
var slot_dir := "user://canal_qa_%d" % OS.get_process_id()


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1


func visit(game: Game, port: int) -> void:
	game._departed = true
	game.location = "regional_pier"
	game.regional_id = port
	game.seville_slot = -1
	game.seville_tick = 18


func run() -> void:
	check(DirAccess.make_dir_recursive_absolute(slot_dir) == OK, "isolated slot directory")
	var game := Game.new()
	game.location = "square"
	game.seville_tick = 18
	game._forced_entry_cost_ticks = 1
	game._commissioned = true
	game._ship = true
	game._enrico = true
	game._tavern_gift = true
	game._visited_mother = true
	game._sailors = 20
	game._water_tenths = 100
	game._food_tenths = 100
	game.balance = 6010000
	check(game.act("guild"), "guild access")
	var legacy := game.to_save()
	legacy.erase("canals")
	check(Game.new().restore(legacy), "old save without canals")
	check(game.company_action("register"), "register company")
	var zones := {"suez":game.merchant_board.region(75), "panama":game.merchant_board.region(46)}
	for id: String in zones:
		var project: Dictionary = Game.CanalProjects.PROJECTS[id]
		var zone: int = zones[id]
		var rival: String = game.merchant_board.entrants(zone)[0]
		game.merchant_board._add(zone, "self",49)
		game.merchant_board._add(zone,rival,51)
		visit(game, int(project.other_port))
		check(game.canal_pier_project() == id, "%s information port" % id)
		check(not game.canal_projects.start(id,game), "%s wrong port" % id)
		visit(game, int(project.port))
		check(game.canal_pier_project() == id, "%s contract port" % id)
		check(not game.canal_projects.start(id,game), "%s 49%% refused" % id)
		game.merchant_board._add(zone, "self", 2)
		var old_cash := game.balance
		game.balance = 2999999
		check(not game.canal_projects.start(id,game), "%s insufficient cash" % id)
		game.balance = old_cash
		check(game.canal_projects.start(id,game), "%s exact 50%% payment" % id)
		check(not game.canal_projects.start(id,game), "%s no duplicate payment" % id)
		check(game.balance == old_cash - 3000000, "%s cash deduction" % id)
		# Model/UI opening against the real desktop view.
		if id == "panama":
			var view := View.new()
			view.slots.directory = slot_dir
			get_root().add_child(view)
			view.game = game
			view._navigate("play")
			view._open_canal_project()
			check(view.find_child("CanalProject",true,false) != null, "desktop progress panel")
			view.queue_free()
	var reopened := Game.new()
	check(reopened.restore(JSON.parse_string(JSON.stringify(game.to_save()))), "construction round trip")
	check(reopened.canal_mask() == 0 and reopened.canal_projects.deadlines.size() == 2, "construction persists")
	var origin := game._bank_elapsed_days
	game._advance_bank_calendar(89)
	check(game._bank_elapsed_days == origin + 89 and game.canal_mask() == 0, "construction time calendar")
	game._advance_bank_calendar(1)
	check(game.canal_mask() == 2, "only Panama commissions first")
	game._advance_bank_calendar(30)
	check(game.canal_mask() == 3, "both commissioned")

	check(game.assign_crew_officer("flagship","vice","md_crew_069"), "assign qualified navigator")
	game.location = "sea"
	game.sailing_weather.strength = 4
	game.regional_id = -1
	game._departed = true
	var sea := Sea.new()
	get_root().add_child(sea)
	sea.voyage_model = game
	sea.md_interface = true
	var pairs := [[18,74],[47,46]]
	for pair: Array in pairs:
		for direction in 2:
			var start := Game.Harbors.berth(pair[direction])
			var target := Game.Harbors.berth(pair[1-direction])
			sea._ship = start
			sea.sail_level = 2
			sea._sail_to_port(pair[1-direction])
			check(sea._sailing_to_point and sea._canal_order and sea._chart_course == null,
				"real automatic route %s direction %d" % [pair,direction])
			var path := sea._route.duplicate()
			var ship := sea._ship
			for i in range(path.size() - 1, -1, -1):
				var point: Vector2 = path[i]
				check(sea._terrain.water_step(ship,point) == point,"route swept waypoint")
				ship = point
			for i in 5000:
				if sea._ship == target or not sea._sailing_to_point:
					break
				sea._follow_destination(0.2)
				if i % 20 == 0:
					game.sailing_weather.direction = (game.sailing_weather.direction + 2) % 8
			check(sea._ship == target,"route sailed %s direction %d at %s" % [pair,direction,sea._ship])
			sea._cancel_destination()

	# Move the actual Sea node through each excavation by direct helm controls.
	for project: Dictionary in Game.CanalProjects.PROJECTS.values():
		var points: Array = project.line.duplicate()
		for direction in 2:
			sea._ship = Vector2(points[0])
			for i in range(1,points.size()):
				var helm := Vector2(points[i] - points[i - 1]).normalized()
				var target := Vector2(points[i])
				game.sailing_weather.direction = (Game.SailingWeather.heading(helm) + 4) % 8
				for tick in 120:
					if sea._ship.floor() == target:
						break
					sea._pulse_helm(helm)
				check(sea._ship.floor() == target, "manual turn at %s, ship %s" % [target, sea._ship])
				sea._bump_dock_latched = false
			points.reverse()

	var store := OpeningSlots.new()
	store.directory = slot_dir
	var midchannel := {"manual":Vector2(378,423), "auto":Vector2(1824,601)}
	for slot: String in midchannel:
		var ship_position: Vector2 = midchannel[slot]
		sea._ship = ship_position
		check(store.write(slot,game.to_save(),sea.ship_state()), "write canal ship position")
		var record := store.candidates(slot)[0]
		var saved_game := Game.new()
		check(saved_game.restore(record.game),"load canal game")
		var preview := Sea.new()
		preview.voyage_model = saved_game
		var saved_ship := preview.decode_ship_state(record.sea)
		check(saved_ship.get("position",Vector2.ZERO) == ship_position,"ship restored midchannel")
		preview.free()
	sea.queue_free()
	for file in DirAccess.get_files_at(slot_dir):
		DirAccess.remove_absolute(slot_dir.path_join(file))
	DirAccess.remove_absolute(slot_dir)
	print("CANAL CAMPAIGN QA failures=", failures)
	quit(failures)
