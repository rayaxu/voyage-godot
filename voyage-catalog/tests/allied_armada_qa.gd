extends "res://tests/merchant_raids_qa.gd"

var failures := 0


func _check(what: bool, label: String) -> bool:
	if not what:
		failures += 1
		push_error(label)
	return what


func _fixture(destination: int, day: int, friendly: bool, escorts := 0) -> Dictionary:
	var game = voyage(true)
	var board = game.merchant_board
	var living = board.World.Living
	game.diplomacy._change_relation(0, 1, 9 - game.diplomacy.relation(0, 1))
	board.World.Wars.sync(game, game._bank_elapsed_days, {"0:1": 0})
	var war: Dictionary = board.state.world.wars["0:1"]
	var lane := {"source": 57, "to": destination}
	var owner := "0:1/%d/" % int(war.since)
	living._launch(board, game, "expedition", owner + "1", 1, war.zone, lane, 20, 9)
	if friendly:
		living._launch(board, game, "expedition", owner + "0", 0, war.zone, lane, 19, 9)
	for index in escorts:
		game._append_yard_vessel("aid_qa_%d" % index, "caravela_latina",
			{"name": "本队 %d" % index, "hull": 40, "crew": 30, "guns": 10, "movement": 2, "hold": 80})
		game._set_escort_crew(game.fleet_prizes[index], 8)
	game._advance_bank_calendar(day)
	var enemy_id := "living/expedition/" + owner + "1/0"
	var friendly_id := "living/expedition/" + owner + "0/0"
	var target: Dictionary = traffic.movements(game).filter(func(row): return row.id == "merchant/" + enemy_id)[0]
	return {"game": game, "enemy_id": enemy_id, "friendly_id": friendly_id, "target": target}


func _expedition_aid() -> void:
	var fixture := _fixture(58, 2, true)
	var game = fixture.game
	var target: Dictionary = fixture.target
	var standing: int = game.diplomacy.standing(1)
	if not _check(game.contact_fleet(target.id, target.position), "public encounter opens open-water expedition"):
		return
	var battle: Dictionary = game.fleet_battle.snapshot()
	if not _check(battle.player_fleet.size() == 20 and battle.enemy_fleet.size() == 20 and battle.battlefield.theatre == "open_sea", "open sea fields 20 against 20"):
		return
	_check(battle.battlefield.allied_count == 19 and battle.player_fleet[19].reserve and battle.battlefield.orders[3] == "advance", "temporary allied wing enters as delegated reinforcements")
	_check(game.diplomacy.standing(1) == standing - 6, "enemy flag standing assessed once")
	_check(game.fleet_prizes.is_empty(), "allied ships stay out of the permanent fleet")
	var waiting: Dictionary = encode(game)
	var clone := Game.new()
	if not _check(clone.restore(waiting), "reserve ships survive campaign JSON restore"):
		return
	var forged: Dictionary = waiting.duplicate(true)
	forged.fleet_battle.player_escorts[0].id = "allied:unrelated/0"
	_check(not Game.new().restore(forged), "restore rejects forged allied origin")
	forged = waiting.duplicate(true)
	forged.fleet_battle.player_escorts[0].cargo = {"0":1}
	_check(not Game.new().restore(forged), "restore rejects cargo on temporary fighters")
	forged = waiting.duplicate(true)
	forged.fleet_battle.battlefield.allied_count -= 1
	_check(not Game.new().restore(forged), "restore rejects forged camp count")
	forged = waiting.duplicate(true)
	forged.merchant_board.world.living.fleets[fixture.friendly_id].cleared = true
	_check(not Game.new().restore(forged), "restore rejects support that is withdrawn before battle")
	_check(clone.act("end_round") and clone.act("end_round"), "both fleet rounds advance")
	_check(not clone.fleet_battle.snapshot().player_fleet[19].reserve and clone.diplomacy.standing(1) == standing - 6, "reinforcements enter on schedule and diplomacy is not charged again")
	var won: Dictionary = encode(clone)
	won.fleet_battle.enemy.hull = 0
	won.fleet_battle.result = "win"
	won.fleet_battle.resolution = "surrender"
	won.fleet_battle.player_escorts[0].hull = 0
	var ledger: Dictionary = won.merchant_board.world.living.fleets[fixture.friendly_id]
	var source_strength := int(ledger.ships)
	var flagship_hull := int(won.fleet_battle.player.hull)
	game = Game.new()
	if not _check(game.restore(won) and game.act("fleet_finish"), "settlement with allied casualty succeeds"):
		return
	_check(game.fleet_prizes.is_empty() and game.campaign_flagship_profile().hull == flagship_hull, "allied damage never transfers to owned ships")
	_check(game.merchant_board.World.Living.book(game.merchant_board).fleets[fixture.friendly_id].ships == source_strength - 1, "expedition records its own casualty")
	_check(not game.act("fleet_finish") and Game.new().restore(encode(game)), "aftermath only settles once and saves")


func _coast_and_relationships() -> void:
	var fixture := _fixture(0, 8, false, 4)
	var game = fixture.game
	var target: Dictionary = fixture.target
	if not _check(game.contact_fleet(target.id, target.position), "public encounter opens reef passage"):
		return
	var field: Dictionary = game.fleet_battle.snapshot()
	_check(field.battlefield.theatre == "reef_passage" and field.player_fleet.size() == 20 and field.enemy_fleet.size() == 20,
		"coastal garrison supports equal battle in the reef passage")
	_check(field.player_fleet[5].id.begins_with("allied:port/0/") and game.fleet_prizes.size() == 4,
		"garrison based in local friendly port remains temporary")
	_check(Game.new().restore(encode(game)), "coastal relief and owned roster restore")
	fixture = _fixture(0, 8, false)
	game = fixture.game
	game.diplomacy.adjust_merchant_standing(0, -40)
	target = fixture.target
	_check(game.contact_fleet(target.id, target.position) and game.fleet_battle.snapshot().player_fleet.size() == 1,
		"domestic support denied without sufficient standing")
	fixture = _fixture(58, 2, true)
	game = fixture.game
	var board = game.merchant_board
	var living = board.World.Living
	var row: Dictionary = living.book(board).fleets[fixture.enemy_id]
	var position: Vector2 = fixture.target.position + Vector2(120, 0)
	var aid: Array = living._support(board, game.merchant_realm, game.diplomacy, game.country_id, row, position, 2.375, 1, traffic)
	_check(aid.is_empty(), "distant formations and ports cannot send relief")


func _company_aid() -> void:
	var fixture := _fixture(0, 4, false)
	var game = fixture.game
	var board = game.merchant_board
	var living = board.World.Living
	var row: Dictionary = living.book(board).fleets[fixture.enemy_id]
	var point: Vector2 = fixture.target.position
	var aid: Array = living._support(board, game.merchant_realm, game.diplomacy, game.country_id, row, point, 4.375, 1, traffic)
	_check(not aid.any(func(source): return source.trade), "unaffiliated company convoy withholds escort")
	board.state.partners["pt_1"] = 2
	if not _check(game.contact_fleet(fixture.target.id, point), "company convoy can join from its active voyage"):
		return
	var state: Dictionary = game.fleet_battle.snapshot()
	_check(state.player_fleet.any(func(ship): return ship.id.begins_with("allied:company/pt_1/")), "affiliated convoy lends real escort strength")
	_check(Game.new().restore(encode(game)), "partnership-based relief validates after save")
	var forged: Dictionary = encode(game)
	forged.merchant_board.partners.erase("pt_1")
	_check(not Game.new().restore(forged), "allied company eligibility is validated during restore")


func _calendar_entry() -> void:
	var game = voyage(true)
	var board = game.merchant_board
	game.diplomacy._change_relation(0, 1, 9 - game.diplomacy.relation(0, 1))
	board.World.Wars.sync(game, game._bank_elapsed_days, {"0:1": 0})
	game._advance_bank_calendar(30)
	var living = board.World.Living
	for fleet: Dictionary in living.book(board).fleets.values():
		if fleet.kind == "expedition" and fleet.nation == 1:
			_check(fleet.ships >= 15 and fleet.ships <= 20, "normal war calendar launches a 15–20 ship expedition")
			return
	_check(false, "enemy expedition launches during normal war advancement")


func _play_open_sea() -> void:
	var sample := _fixture(58, 2, true, 4)
	var game = sample.game
	game._fleet_class = "galleon"
	game._sailors = 175
	game.voyage_experience.combat = 65
	game._yard_fittings.flagship = {"gun_kind": "culverin"}
	game._fleet_guns = 60
	game._fleet_ammo = 60
	for ship: Dictionary in game.fleet_prizes:
		game._set_escort_crew(ship, 25)
	if not _check(game.contact_fleet(sample.target.id, sample.target.position), "prepared fleet meets an enemy 20-ship expedition"):
		return
	var battle = game.fleet_battle
	game.act("wing_1_advance")
	game.act("wing_2_advance")
	for _turn in 55:
		var state: Dictionary = battle.snapshot()
		if not state.result.is_empty():
			break
		if state.actions.any(func(action): return action.id == "decline_challenge"):
			game.act("decline_challenge")
		var order := ""
		var nearest := 999
		for action: Dictionary in battle.actions():
			if action.id in ["board_0", "fire_0"]:
				order = action.id
				break
			if not action.has("cell"):
				continue
			var gap := absi(Game.NavalBattle.Tactics.distance(action.cell, state.enemy.cell) - 5)
			if gap < nearest:
				nearest = gap
				order = action.id
		if not order.is_empty():
			if not _check(game.act(order),"fleet order "+order): return
			if order.begins_with("move"):
				# A short move such as move_southwest_1 still takes the
				# ordinary six-way heading. Distance isn't part of a heading.
				var heading := "head_move_" + order.get_slice("_",1)
				if not _check(game.act(heading),"heading "+heading): return
		if battle.actions().any(func(action): return action.id == "end_round"):
			game.act("end_round")
	var final: Dictionary = battle.snapshot()
	_check(final.result == "win" and game.act("fleet_finish"), "prepared coalition can win by targeting the enemy flagship")
	print("OPEN_SEA_20_V_20 ", final.result, " round ", final.turn)


func run() -> void:
	_calendar_entry()
	_play_open_sea()
	_expedition_aid()
	_coast_and_relationships()
	_company_aid()
	print("ALLIED_ARMADA_FAILURES ", failures)
	quit(int(failures > 0))


