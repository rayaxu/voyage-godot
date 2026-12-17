extends SceneTree

const Game := preload("res://joao_opening.gd")
const View := preload("res://opening_view.gd")


func _initialize() -> void:
	_run.call_deferred()


func _fixture() -> Game:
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
	game.balance = 15000
	assert(game.act("guild"))
	assert(game.receive_prize({"id": "escort", "type": "caravela_latina", "name": "远星号", "cell": [1, 1],
		"hull": 22, "hull_max": 24, "crew": 5, "crew_max": 40, "guns": 2, "ammo": 3, "movement": 3,
		"cargo": {}, "water_tenths": 100, "food_tenths": 100}))
	game._set_escort_crew(game.fleet_prizes[0], 5)
	var id: String = game.recruit_roster._catalog.keys()[0]
	game.recruit_roster.hire(game.recruit_roster._details(id))
	return game


func _run() -> void:
	var game := _fixture()
	var manager := game.trade_convoys
	var id: String = game.fleet_prizes[0].id
	var officer: String = game.recruit_roster.officers()[0].id
	assert(game.assign_crew_officer(id, "captain", officer))
	game.crew_morale[id] = 72
	var ship := game.fleet_prizes[0].duplicate(true)
	var balance := game.balance
	var legacy: Dictionary = JSON.parse_string(JSON.stringify(game.to_save()))
	assert(not legacy.has("trade_convoys"))
	assert(Game.new().restore(legacy))
	var routes := manager.routes(game)
	assert(not routes.is_empty())
	var target := -1
	for route: Dictionary in routes:
		if not manager.preview(game, id, route.port, 1000).is_empty():
			target = route.port
			break
	assert(target >= 0, "Expected a viable launch from Lisbon")
	var baseline := JSON.stringify(game.to_save())
	assert(not manager.dispatch(game, id, officer, target, 2).is_empty())
	assert(JSON.stringify(game.to_save()) == baseline)
	var view := View.new()
	view.game = game
	root.add_child(view)
	await process_frame
	view._open_trade_convoys()
	assert(view.find_child("TradeConvoyLedger", true, false) != null)
	view.queue_free()
	await process_frame
	assert(manager.dispatch(game, id, officer, target, 1000).is_empty())
	assert(game.fleet_prizes.is_empty() and game.balance == balance - 1000)
	assert(not game.assign_crew_officer("flagship", "accountant", officer))
	assert(game._available_vessel_id(id) != id)
	assert(not game.fleet_officers().any(func(row: Dictionary) -> bool: return row.id == officer))

	game._advance_bank_calendar(2)
	var movement: Dictionary = manager.movements()[0]
	assert(movement.source == 0 and movement.to == target and movement.progress > 0 and movement.progress < 1)
	assert(not manager.snapshot()[0].ship.cargo.is_empty() and manager.snapshot()[0].cost > 0)
	var save_text := JSON.stringify(game.to_save())
	var saved: Dictionary = JSON.parse_string(save_text)
	assert(save_text.to_utf8_buffer().size() < 256 * 1024)
	var loaded := Game.new()
	assert(loaded.restore(saved), "Convoy restore during an active trade")
	assert(loaded.trade_convoys.movements() == manager.movements())
	var pre_invalid := JSON.stringify(loaded.to_save())
	var duplicate := saved.duplicate(true)
	duplicate.fleet_prizes.append(duplicate.trade_convoys.fleets[0].ship.duplicate(true))
	assert(not loaded.restore(duplicate))
	assert(JSON.stringify(loaded.to_save()) == pre_invalid)
	var broken := saved.duplicate(true)
	broken.trade_convoys.fleets[0].elapsed = 999
	assert(not loaded.restore(broken))
	game._advance_bank_calendar(65)
	for day: int in 65:
		loaded._advance_bank_calendar(1)
	assert(JSON.stringify(game.to_save()) == JSON.stringify(loaded.to_save()))
	var ledgers := manager.snapshot()
	assert(ledgers[0].voyages > 0)
	assert(ledgers[0].payout > 0)
	print("TRADE_CONVOY_ROUTES ", routes.size(), " first profitable ", target, " ledger ", ledgers[0].event)
	var profit: int = ledgers[0].payout
	var balance_before := game.balance
	assert(manager.claim(game, id).is_empty())
	assert(game.balance == balance_before + profit and not manager.claim(game, id).is_empty())
	assert(manager.recall(game, id).is_empty())
	game._advance_bank_calendar(36)
	assert(manager.snapshot()[0].state == "recalled")
	assert(Game.new().restore(JSON.parse_string(JSON.stringify(game.to_save()))))
	var cash: int = manager.snapshot()[0].cash + manager.snapshot()[0].payout
	balance_before = game.balance
	assert(manager.recover(game, id).is_empty())
	assert(game.balance == balance_before + cash and game.fleet_prizes.size() == 1)
	assert(JSON.stringify(game.fleet_prizes[0]) == JSON.stringify(ship))
	assert(game.crew_officer(id, "captain") == officer and game.crew_morale[id] == 72)
	assert(not manager.recover(game, id).is_empty())
	assert(not game.to_save().has("trade_convoys"))
	print("TRADE_CONVOY_QA_OK")
	quit()
