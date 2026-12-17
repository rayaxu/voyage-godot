extends SceneTree

# godot --headless --path . --script res://tests/ming_treasure_yard_qa.gd
const Game := preload("res://joao_opening.gd")
const Project := preload("res://ming_treasure_yard.gd")
const YardPanel := preload("res://interior_ui/scripts/shipyard_menu_panel.gd")
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func visit(game: Game, port: int, facility: int) -> void:
	game.location = str(Game.TOWN_IDS.find_key(port)) + "_room"
	game.seville_slot = facility
	game.seville_tick = 20
	game._active_visit = {}


func load_game(game: Game, label: String) -> Game:
	var loaded := Game.new()
	check(loaded.restore(JSON.parse_string(JSON.stringify(game.to_save()))), label)
	return loaded


func story_pair(game: Game, option: int) -> void:
	game.east.step = Project.SAMPLE_SENT_STEP
	game.east.choices = "0".repeat(game.east.step)
	game.location = "street"
	game.seville_slot = -1
	check(game.east.finish(game, option), "mark the Calicut chart")
	check(not Project.handover_ready(game), "Lisbon alone keeps yard locked")
	game.location = "port_29"
	check(game.east.finish(game, 0), "observe the Armada in London")
	check(Project.handover_ready(game), "handoff unlock")


func test_existing_order() -> void:
	var old := Game.new()
	old.start_east("ming")
	old._departed = true
	visit(old,94,2)
	check(old._fleet_yard.order("94", Project.HULL, 0, 1), "legacy trial order at the proxy shipyard")
	old._advance_bank_calendar(1)
	var data := old.to_save()
	data.erase("ming_treasure_delivered")
	var loaded := Game.new()
	check(loaded.restore(JSON.parse_string(JSON.stringify(data))), "legacy paid order reloads")
	check(loaded.apply_shipyard_menu_action("fleet_yard_collect", {}), "already-paid legacy ship remains collectible")
	var old_held := loaded.to_save()
	old_held.erase("ming_treasure_delivered")
	var still_owned := Game.new()
	check(still_owned.restore(JSON.parse_string(JSON.stringify(old_held))), "older owned ship reloads")
	check(still_owned.ming_treasure_delivered and still_owned._held_hulls().has(Project.HULL),
		"existing Zheng He hull consumes the one-time grant")


func run() -> void:
	test_existing_order()
	var game := Game.new()
	game.start_east("ming")
	game.balance = 1100000
	game._departed = true
	visit(game, Project.YARD_PORT, 2)
	check(Project.card(game).status == "待取船图", "yard panel locked before London")
	check(not game.apply_shipyard_menu_action(Project.START, {}), "no order before handoff")
	story_pair(game, 0)
	visit(game, Project.YARD_PORT, 2)
	check(not game.apply_shipyard_menu_action(Project.START, {}), "industrial and supply limits enforced")
	var capital := game.economy.port_state(Project.YARD_PORT)
	check(game.economy.investment_limit(Project.YARD_PORT,"commerce",game.balance) == 0, "capital commerce stays protected")
	var target := int(Game.Regional.entries[Project.HULL].industry)
	for round in 4:
		var shortfall := target - int(game.economy.port_state(Project.YARD_PORT).industry)
		if shortfall <= 0: break
		var spend := mini(50000, Game.Economy.DEVELOPMENT_COST * shortfall)
		check(game.apply_shipyard_menu_action("shipyard_invest", {"amount":spend}), "real industry investment")
		game = load_game(game, "industry funding at protected capital survives reload")
		game._advance_bank_calendar(31)
	var developed := game.economy.port_state(Project.YARD_PORT)
	check(developed.industry >= target, "industry grows through settlement")
	check(developed.protected and developed.owner == capital.owner and developed.shares == capital.shares, "industry investment keeps capital owner and shares")
	check(not game.apply_shipyard_menu_action(Project.START, {}), "supply limits enforced after industry")
	for pair in [[130,46],[134,51]]:
		visit(game, pair[0], 0)
		check(game.trade(pair[1], true, 18), "buy real supply")
		visit(game, Project.YARD_PORT, 0)
		check(game.trade(pair[1], false, 18), "sell real supply")
	visit(game, Project.YARD_PORT, 2)
	check(Project.card(game).reason.is_empty(), "actual mixed supplies now meet requirements")
	var earlier := int(Project.quote(game).days)
	game.east.choices[Project.SAMPLE_SENT_STEP] = "1"
	check(int(Project.quote(game).days) - earlier == Project.PREPARED_DAYS, "early samples reduce construction")
	game.east.choices[Project.SAMPLE_SENT_STEP] = "0"
	var price := int(Project.quote(game).price)
	var before := game.balance
	game.balance = price - 1
	check(not game.apply_shipyard_menu_action(Project.START, {}), "short of cash")
	game.balance = before
	game.regional_mode = 2
	check(not game._local_plans(94,1000).has(Project.HULL), "trial catalogue cannot bypass story")
	check(not game.apply_shipyard_menu_action("fleet_yard_build_" + Project.HULL, {}), "normal order cannot bypass project")
	var panel := YardPanel.new()
	get_root().add_child(panel)
	panel.populate(game.shipyard_menu_snapshot())
	panel._open_category("ming_treasure")
	panel._select_item(Project.HULL)
	check(panel._action_id == Project.START and not panel._confirm.disabled, "real dockyard UI offers project")
	panel.queue_free()
	check(game.apply_shipyard_menu_action(Project.START, {}), "commission in existing yard")
	check(game.balance == before - price, "single payment")
	check(not game.apply_shipyard_menu_action(Project.START, {}), "duplicate order rejected")
	check(not game.apply_shipyard_menu_action(Project.COLLECT, {}), "early collection rejected")
	check(Project.card(game).days == earlier, "progress uses existing contract calendar")
	game = load_game(game, "construction survives reload")
	game._advance_bank_calendar(3)
	check(Project.card(game).days == earlier - 3, "construction proceeds over time")
	visit(game,94,2)
	check(not game.apply_shipyard_menu_action(Project.COLLECT, {}), "cannot collect at different port")
	visit(game,Project.YARD_PORT,2)
	check(game.apply_shipyard_menu_action(Project.WAIT,{}), "wait using existing time service")
	check(Project.card(game).days == 0, "completed")
	var stock := Game.FleetYard.Shipyard.campaign_build("md_ship_10","teak")
	for i in Game.NavalBattle.FLEET_LIMIT - 1:
		game._append_yard_vessel("capacity-%d" % i,"md_ship_10",stock)
	check(not game.apply_shipyard_menu_action(Project.COLLECT, {}), "full roster refuses handover")
	check(Project.card(game).status.begins_with("已完工") and not Project.card(game).reason.is_empty(), "finished order remains at dock")
	for i in Game.NavalBattle.FLEET_LIMIT - 1:
		check(game.apply_shipyard_menu_action("fleet_yard_sell_0",{}), "free a vessel slot by ordinary sale")
	check(game.apply_shipyard_menu_action(Project.COLLECT, {}), "collect completed order")
	check(game.ming_treasure_delivered and game.fleet_prizes.size() == 1 and game.fleet_prizes[0].type == Project.HULL, "one real boat added")
	check(not game.apply_shipyard_menu_action(Project.COLLECT, {}), "no duplicate delivery")
	if game.fleet_prizes.is_empty():
		quit(failures + 1)
		return
	var vessel: Dictionary = game.fleet_prizes[0].duplicate(true)
	visit(game, Project.YARD_PORT, 3)
	check(game.moor_ship(0), "normal mooring")
	game = load_game(game, "moored hull survives reload")
	check(game.moored_ships_at(Project.YARD_PORT).size() == 1 and game._held_hulls().has(Project.HULL), "unique ship remains accounted for on shore")
	check(game.unmoor_ship(0) and game.fleet_prizes[0].id == vessel.id, "same ship leaves mooring")
	game._set_escort_crew(game.fleet_prizes[0], 85)
	var officer: String = game.recruit_roster._catalog.keys()[0]
	game.recruit_roster.hire(game.recruit_roster._details(officer))
	check(game.assign_crew_officer(vessel.id, "captain", officer), "crew ship for a convoy")
	var route := -1
	for row: Dictionary in game.trade_convoys.routes(game):
		if not game.trade_convoys.preview(game, vessel.id, row.port, 1000, officer).is_empty():
			route = int(row.port)
			break
	check(route >= 0, "Ying Tian convoy route available")
	if route >= 0:
		var dispatch := game.trade_convoys.dispatch(game, vessel.id, officer, route, 1000)
		check(dispatch.is_empty(), "transfer same hull to convoy " + dispatch)
		check(game._held_hulls().has(Project.HULL) and game.fleet_prizes.is_empty(), "convoy owns unique hull")
		game = load_game(game, "convoy hull survives reload")
		check(game.ming_treasure_delivered and game.trade_convoys.snapshot()[0].ship.id == vessel.id, "convoy retains delivery and identity")
		var forged := game.to_save()
		var duplicate := vessel.duplicate(true)
		duplicate.id = "fraudulent-duplicate"
		forged.fleet_prizes.append(duplicate)
		check(not Game.new().restore(JSON.parse_string(JSON.stringify(forged))), "save rejects two hulls with different IDs")
		check(game.trade_convoys.recall(game, vessel.id).is_empty(), "recall convoy")
		for day in 180:
			if game.trade_convoys.snapshot()[0].state == "recalled": break
			game._advance_bank_calendar(1)
		check(game.trade_convoys.recover(game, vessel.id).is_empty(), "recover same ship from convoy")
		check(game.fleet_prizes.size() == 1 and game.fleet_prizes[0].id == vessel.id, "identical ship rejoins")
	visit(game, Project.YARD_PORT, 2)
	check(game.apply_shipyard_menu_action("shipyard_sell", {"vessel_id":"flagship","successor_id":vessel.id}), "existing flagship succession")
	check(game._fleet_class == Project.HULL and game.fleet_prizes.is_empty(), "one Zheng He flagship")
	game = load_game(game, "Zheng He flagship survives reload")
	visit(game, Project.YARD_PORT, 3)
	check(not game.moor_ship(-1), "flagship cannot be moored")
	check(not game.trade_convoys.candidate_ships(game).any(func(ship): return ship.id == "flagship"), "flagship excluded from convoy dispatch")
	visit(game, Project.YARD_PORT, 2)
	game._append_yard_vessel("new-flagship", "md_ship_10", stock)
	check(game.apply_shipyard_menu_action("shipyard_sell", {"vessel_id":"flagship","successor_id":"new-flagship"}), "sell commissioned ship under normal rules")
	game = load_game(game, "permanent delivery receipt survives sale and reload")
	check(not game._held_hulls().has(Project.HULL) and Project.card(game).status == "已领取", "no replacement order after sale")
	check(not game.apply_shipyard_menu_action(Project.START, {}), "cannot rebuild the story hull after sale")
	print("MING TREASURE QA failures=", failures)
	quit(failures)
