extends SceneTree

const Bridge := preload("res://uw2_core/runtime_bridge.gd")
const Opening := preload("res://joao_opening.gd")
const SeaMap := preload("res://lisbon_sea.gd")
const World := preload("res://uw2_core/world_state.gd")
const Clock := preload("res://uw2_core/world_clock.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const AI := preload("res://uw2_core/fleet_ai.gd")
const Tavern := preload("res://uw2_core/facilities/tavern_session.gd")
const Voyage := preload("res://uw2_core/sea/sea_voyage.gd")
const Campaign := preload("res://uw2_core/story/campaign_runner.gd")
const LegacyBattle := preload("res://naval_battle.gd")

const BUY_GOOD := 11
const SELL_GOOD := 12
const FLAGSHIP_GOOD := "12"
const PEER := "md-11"
const LISBON_HELM := Vector2(117.25, 358.5)

var passed := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_sync()
	_check_gambling()
	_check_market()
	_check_observation()
	_check_sea_commands()
	_check_negotiation()
	print("PASSED ASSERTIONS: %d" % passed)
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func check(condition: bool, label: String) -> bool:
	if condition:
		passed += 1
	else:
		failures += 1
		printerr("FAIL %s" % label)
	return condition


func _game(seed_value := 161) -> Opening:
	var game := Opening.new()
	game.location = "square"
	game.seville_tick = 24
	game._forced_entry_cost_ticks = 1
	game._commissioned = true
	game._ship = true
	game._enrico = true
	game._tavern_gift = true
	game._visited_mother = true
	game._sailors = 20
	game.balance = 5000
	game.configure_campaign_flagship("coastal_caravel")
	game._fleet_hull = 24
	game._fleet_guns = 2
	game._fleet_ammo = 4
	game._water_tenths = 207
	game._food_tenths = 204
	game._materials_tenths = 30
	game.cargo = {FLAGSHIP_GOOD: 8}
	game.sailing_weather.seed = seed_value
	return game


func _sail(game: Opening) -> SeaMap:
	game.location = "sea"
	game._departed = true
	game._sea_days = 1
	game._departure_day = 1
	game.sailing_weather.period = game.seville_tick / 8
	game.sailing_weather.direction = 3
	game.sailing_weather.strength = 5
	var sea := SeaMap.new()
	sea.voyage_model = game
	sea.discoveries = game.discoveries
	sea.sail_level = Voyage.HALF_SAIL
	_set_helm(sea, LISBON_HELM)
	return sea


func _set_helm(sea: SeaMap, at: Vector2) -> void:
	sea.apply_ship_state({"position": at, "heading": Vector2.RIGHT, "targeted": false, "remainder": 0.0})


func _escort(game: Opening) -> bool:
	var received := game.receive_prize({"id": "escort", "type": "caravela_latina", "name": "远星号", "cell": [1, 1],
		"hull": 22, "hull_max": 24, "crew": 5, "crew_max": 40, "guns": 2, "ammo": 3, "movement": 3,
		"cargo": {"14": 2}, "water_tenths": 52, "food_tenths": 63, "materials_tenths": 10})
	if received:
		game._set_escort_crew(game.fleet_prizes[0], 5)
	return received


func _check_sync() -> void:
	var game := _game()
	var bridge := Bridge.new()
	game._set_bank_account(-1000, true)
	game.inventory.assign(["望远镜", "青柠汁", "青柠汁", "圣香油", "ottoman_tax"])
	var marker: Dictionary = Catalog.VILLAGES.data[0]
	game.discoveries.scan(Vector2(marker.x, marker.y))
	var before := game.to_save()
	var state := bridge.sync_from_legacy(game)
	check(state.captain_id == game.captain_id and state.nation_id == game.country_id and state.port_id == 0,
		"sync imports current captain, nationality and port")
	check(state.elapsed_days == 0 and state.tick == 24 and Clock.calendar_date(state) == game.calendar_date(0),
		"sync imports calendar and half-hour tick")
	check(state.cash == 5000 and state.bank_balance == -1000 and state.bank_counter_encoding,
		"sync preserves the legacy negative bank till encoding")
	var flagship := state.vessel(state.flagship_id)
	check(flagship.name == game.ship_name and flagship.hull == 24 and flagship.crew == 20 and flagship.cargo == game.cargo,
		"sync imports actual flagship, damage, crew and freight")
	check(flagship.supplies == {"water": 207, "food": 204, "materials": 30, "ammo": 40},
		"sync keeps exact fractional stores and converts whole rounds to domain units")
	check(state.officers["md_crew_069"].role == "reserve" and state.officers["md_crew_070"].stats["知识"] == 93,
		"sync imports the active legacy roster with officer abilities")
	check(state.inventory == [24, 43, 43, 42] and state.flags.legacy_inventory[0].name == "ottoman_tax",
		"sync preserves duplicate native items and unrecognized legacy item names")
	check(game.discoveries.has_sighted(int(marker.id)) and state.discoveries.villages[str(int(marker.id))].sighted,
		"sync imports already sighted villages")
	check(state.ai_fleets.size() == 70 and World.new().from_dict(state.to_dict()), "bridge exports a valid 70-slot domain world")
	check(game.to_save() == before, "reading the world does not change the legacy save")
	check(bridge.sync_back_to_legacy(game, state) and game.to_save() == before, "unmodified round trip preserves the entire legacy save")
	var invalid := bridge.sync_from_legacy(game)
	invalid.cash += 23
	invalid.officers.erase(invalid.admiral_id())
	check(not bridge.sync_back_to_legacy(game, invalid) and game.to_save() == before,
		"invalid detached roster is rejected before cash or other legacy fields are published")


func _check_gambling() -> void:
	var game := _game()
	var bridge := Bridge.new()
	check(bridge.create_gamble_session(game) == null, "table requires a tavern visit")
	if not check(game.act("inn") and game.location == "inn", "entered the live Lisbon tavern"):
		return
	var table_state := bridge.create_gamble_session(game)
	if not check(table_state != null and table_state.facility_visit.visit_id == game._active_visit.visit_id, "bindable tavern world uses the live visit ID"):
		return
	var table := Tavern.new(table_state)
	var previous := table_state.cash
	var started := table.start_gamble("dice", 100)
	bridge.apply_gamble_delta(game, table_state.cash - previous, started.message)
	check(started.ok and started.phase == "player" and game.balance == 4900 and bridge.create_gamble_session(game) == table_state,
		"the same visit resumes the actual dice round")
	previous = table_state.cash
	var won := table.gamble_action("roll_dice")
	if check(won.get("net") == 100 and won.get("outcome") == "win", "domain dice round pays the recorded win"):
		var notice := bridge.apply_gamble_delta(game, table_state.cash - previous, won.message)
		check(game.balance == 5100 and notice == game.last_action_notice and notice == won.message,
			"per-action stake and payout yield the exact winning net and receipt")
	previous = table_state.cash
	started = table.start_gamble("dice", 80)
	check(started.ok, "a second round sees the settled wallet")
	bridge.apply_gamble_delta(game, table_state.cash - previous, started.message)
	previous = table_state.cash
	var lost := table.gamble_action("roll_dice")
	if check(lost.get("net") == -80 and lost.get("outcome") == "loss", "domain dice round reports the lost stake"):
		bridge.apply_gamble_delta(game, table_state.cash - previous, lost.message)
		check(game.balance == 5020, "loss debits the exact stake once")
	bridge.apply_gamble_delta(game, -999_999, "输掉赌注。")
	check(game.balance == 0 and game.last_action_notice.contains("用尽"), "cash never falls below zero")
	bridge.apply_gamble_delta(game, 900_000_000, "赢得赌局。")
	check(game.balance == World.CASH_CAP and game.last_action_notice.contains("上限"), "cash never exceeds six hundred million")
	check(bridge.sync_from_legacy(game).cash == World.CASH_CAP, "next domain snapshot reads the settled cash")
	check(game.act("back") and bridge.create_gamble_session(game) == null, "leaving the tavern invalidates its table")


@warning_ignore("integer_division")
func _check_market() -> void:
	var game := _game()
	var bridge := Bridge.new()
	check(game.assign_crew_officer("flagship", "accountant", "md_crew_070"), "legacy assigns an accountant for trade negotiations")
	check(not bridge.attempt_market_haggle(game, true, BUY_GOOD).ok, "street cannot negotiate a merchant quote")
	if not check(game.act("market") and game.trading_port() == "lisbon", "entered the live Lisbon market"):
		return
	var visit := int(game._active_visit.visit_id)
	var buy_base := game.market_price(BUY_GOOD, true)
	var sell_base := game.market_price(SELL_GOOD, false)
	var old_cash := game.balance
	var buy := bridge.attempt_market_haggle(game, true, BUY_GOOD)
	check(buy.ok and buy.modifier_pct < 0 and not buy.locked and buy.visit_id == visit, "buyer receives domain concession for the live visit")
	check(buy.get("officer_id") == "md_crew_070", "legacy accountant's knowledge participates in domain negotiation")
	check(bridge.haggle_price(buy_base, true, visit) == buy_base * (100 + int(buy.modifier_pct)) / 100
		and bridge.haggle_price(buy_base, true, visit) == buy.get("price"), "buy quote uses the same rounding as the market engine")
	check(bridge.haggle_price(100, true, visit, 21) == 100, "negotiated terms apply to their own goods")
	var repeated := bridge.attempt_market_haggle(game, true, BUY_GOOD)
	check(not repeated.ok and repeated.get("code") == "already_negotiated" and not repeated.locked,
		"same buy cannot consume another negotiation attempt")
	var sell := bridge.attempt_market_haggle(game, false, SELL_GOOD)
	check(sell.ok and sell.modifier_pct > 0 and sell.get("attempts") == 2, "selling earns a premium with shared merchant patience")
	check(bridge.haggle_price(sell_base, false, visit) == sell_base * (100 + int(sell.modifier_pct)) / 100
		and bridge.haggle_price(sell_base, false, visit) == sell.get("price"), "sell quote uses the same rounding as the market engine")
	var declined := bridge.attempt_market_haggle(game, true, 21)
	check(not declined.ok and declined.locked and declined.get("code") == "declined", "an unsuccessful offer locks the whole visit")
	check(bridge.attempt_market_haggle(game, false, 14).get("code") == "trade_blocked", "visit lock applies to all other goods")
	check(game.balance == old_cash and game.cargo == {FLAGSHIP_GOOD: 8}, "negotiation itself takes no payment or freight")
	check(game.act("back") and game.act("market"), "returned for a new market visit")
	var next_visit := int(game._active_visit.visit_id)
	check(next_visit != visit and bridge.haggle_price(100, true, visit) == 100
		and bridge.haggle_price(100, true, next_visit) == 100, "prior terms expire at the door and the new visit starts at its base price")
	var next := bridge.attempt_market_haggle(game, true, BUY_GOOD)
	check(next.get("attempts") == 1 and next.get("code") != "trade_blocked", "new visit starts with fresh shopkeeper patience")
	var clock := bridge.sync_from_legacy(game)
	var exit_tick := game.seville_tick + int(game._active_visit.entry_cost)
	check(Clock.commit_facility_visit(clock).ok and bridge.sync_back_to_legacy(game, clock) and game.seville_tick == exit_tick,
		"domain clock exit writes the legacy tick and marks its entry cost paid")
	check(game.act("back") and game.seville_tick == exit_tick, "legacy exit cannot charge the committed entry cost twice")


func _find(rows: Array, id: Variant) -> Dictionary:
	for row: Dictionary in rows:
		if row.id == id:
			return row
	return {}


func _check_observation() -> void:
	var game := _game()
	var bridge := Bridge.new()
	var sea := _sail(game)
	game.inventory.assign(["望远镜", "六分仪", "青柠汁", "青柠汁", "圣香油", "刺剑"])
	var before := game.to_save()
	var snapshot := bridge.sea_commands_snapshot(game, sea)
	var lisbon := _find(snapshot.lookout.get("contacts", []), 0)
	var lisbon_offset := Vector2(120, 358) - LISBON_HELM
	var lisbon_bearing := rad_to_deg(atan2(lisbon_offset.x, -lisbon_offset.y))
	# The chart's longitude and latitude scales give this great-circle distance in nautical miles.
	check(snapshot.ok and lisbon.get("name") == "里斯本"
		and is_equal_approx(float(lisbon.get("bearing_degrees", -1.0)), lisbon_bearing)
		and is_equal_approx(float(lisbon.get("distance_tiles", -1.0)), lisbon_offset.length())
		and is_equal_approx(float(lisbon.get("distance_nm", -1.0)), 21.62021475),
		"lookout locates real Lisbon at the measured bearing and distance")
	check(snapshot.survey.instrument.id == 21 and snapshot.survey.coordinates.latitude > 0
		and snapshot.survey.coordinates.longitude < 0, "sextant returns live signed latitude and longitude")
	check(snapshot.survey.wind.direction == 3 and snapshot.survey.wind.strength == 5
		and snapshot.survey.forecast.has("confidence"), "survey imports live wind and computes a forecast")
	check(snapshot.ships[0].supplies.water == 207 and snapshot.ships[0].hold_used == game.hold_used(),
		"snapshot matches live hold usage and exact supplies")
	check(snapshot.flagship_id == "flagship" and snapshot.cargo_names[FLAGSHIP_GOOD] == "鱼肉"
		and _find(snapshot.officers, "md_crew_070").get("name") == "恩里科·马廖尼", "snapshot supplies the panel with actual cargo and officer names")
	check(_find(snapshot.items, 43).get("count") == 2 and _find(snapshot.items, 42).get("name") == "圣香油"
		and _find(snapshot.items, 3).is_empty(), "sea item list shows usable carried tools with stack counts")
	check(sea.ship_position() == LISBON_HELM and Voyage.position(bridge.sync_from_legacy(game)) == LISBON_HELM
		and snapshot.status.heading == 90.0 and snapshot.status.sail_level == Voyage.HALF_SAIL,
		"bridge retains sub-tile position and reads the bound helm")
	# Three tiles east of village 149 is clear water at the same latitude, 20.210526 degrees south.
	var marker := Voyage.village(149)
	var village_helm := Vector2(marker.x + 3.0, marker.y)
	_set_helm(sea, village_helm)
	snapshot = bridge.sea_commands_snapshot(game)
	var village := _find(snapshot.lookout.get("contacts", []), int(marker.id))
	check(sea.ship_position() == village_helm and village.get("kind") == "village"
		and village.get("name") == marker.name and village.get("direction") == 6
		and is_equal_approx(float(village.get("bearing_degrees", -1.0)), 270.0)
		and is_equal_approx(float(village.get("distance_tiles", -1.0)), 3.0)
		and is_equal_approx(float(village.get("distance_nm", -1.0)), 28.15287641),
		"lookout distinguishes a real village and its westward bearing and distance")
	check(game.to_save() == before, "lookout, survey and item list do not consume time or change the save")
	sea.free()


func _check_sea_commands() -> void:
	var game := _game()
	var bridge := Bridge.new()
	check(_escort(game), "legacy receives an escort using its normal prize path")
	var sea := _sail(game)
	game.inventory.assign(["青柠汁", "青柠汁", "圣香油"])
	game.sea_health.scurvy = true
	game.sailing_weather.storm = true
	game.sailing_weather.strength = 7
	game.pending_forecast = "warning"
	var before_days := int(bridge.sea_commands_snapshot(game, sea).endurance.days)
	var ration := bridge.execute_sea_command(game, "set_rations", {"food": 0.5, "water": 50})
	var snapshot := bridge.sea_commands_snapshot(game)
	check(ration.ok and snapshot.endurance.food.percent == 50.0 and snapshot.endurance.water.percent == 50.0
		and snapshot.endurance.days > before_days, "ratios change live available sailing days across bridge reads")
	var transfer := bridge.execute_sea_command(game, "transfer_between_ships", {"from_idx": 0, "to_idx": 1,
		"payload": {"cargo": {FLAGSHIP_GOOD: 3}, "supplies": {"water": 16, "food": 11, "materials": 10, "ammo": 20}, "crew": 3}})
	check(transfer.ok and game.cargo[FLAGSHIP_GOOD] == 5 and game.ship_manifest(1).get(FLAGSHIP_GOOD) == 3,
		"transfer moves actual freight between the two holds")
	check(game.sailors == 17 and game.fleet_prizes[0].staff == 8 and game.fleet_prizes[0].crew == 8,
		"transfer updates both legacy crew fields for the escort")
	check(game.ship_supply(0, "water") == 191 and game.ship_supply(1, "water") == 68
		and game.ship_supply(0, "food") == 193 and game.ship_supply(1, "food") == 74, "transfer preserves fractional water and food exactly")
	check(game.ship_supply(0, "ammo") == 20 and game.ship_supply(1, "ammo") == 50
		and game.ship_supply(0, "materials") == 20 and game.ship_supply(1, "materials") == 20, "transfer preserves rounds and materials")
	var before := game.to_save()
	var refused := bridge.execute_sea_command(game, "transfer", {"from_idx": 0, "to_idx": 1,
		"cargo": {FLAGSHIP_GOOD: 1}, "supplies": {"ammo": 1}})
	check(not refused.ok and game.to_save() == before, "unrepresentable partial rounds reject the whole transaction")
	refused = bridge.execute_sea_command(game, "transfer", {"from_idx": 0, "to_idx": 1, "cargo": {FLAGSHIP_GOOD: 1}, "crew": 100})
	check(not refused.ok and game.to_save() == before, "over-capacity crew transfer leaves stock and crew unchanged")
	var discarded := bridge.execute_sea_command(game, "jettison_cargo", {"ship_idx": 1, "good_id": 12, "qty": 3})
	check(discarded.ok and not game.ship_manifest(1).has(FLAGSHIP_GOOD) and game.cargo[FLAGSHIP_GOOD] == 5,
		"jettison clears just the selected hold and removes the empty freight row")
	var lime := bridge.execute_sea_command(game, "use_sea_item", {"item": "青柠汁"})
	check(lime.get("code") == "scurvy_cured" and not game.sea_health.scurvy and game.inventory.count("青柠汁") == 1
		and game.sea_item_notice == lime.get("message"), "lime cures live scurvy and consumes exactly one item")
	var oil := bridge.execute_sea_command(game, "use_sea_item", {"item": "香油"})
	check(oil.get("code") == "storm_calmed" and not game.sailing_weather.storm and game.pending_forecast.is_empty()
		and game.sailing_weather.oil_days in range(10, 16) and "圣香油" not in game.inventory,
		"oil clears both live storm and warning, consumes the oil and preserves protection")
	var watch := bridge.execute_sea_command(game, "set_crew_watch", {"ship_id": "flagship", "navigation": 35, "lookout": 45, "battle": 20})
	check(watch.ok and game.crew_watch("flagship") == [35, 45, 20], "watch panel applies actual legacy watch shares")
	var appointment := bridge.execute_sea_command(game, "assign_officer", {"ship_id": "escort", "officer_id": "md_crew_069", "role": "captain"})
	check(appointment.ok and game.crew_officer("escort", "captain") == "md_crew_069", "officer panel appoints the actual legacy escort captain")
	game.seville_tick = 47
	game._bank_elapsed_days = 14
	game._set_bank_account(1000, false)
	_set_helm(sea, Vector2(64, 212))
	var food_before := game.fleet_supply("food")
	var water_before := game.fleet_supply("water")
	var fame_before := game.adventure_fame
	var rest := bridge.execute_sea_command(game, "anchor_rest", {"ticks": 1})
	check(rest.get("code") == "rested" and rest.get("days_crossed") == 1 and game.seville_tick == 0 and game._bank_elapsed_days == 15
		and game.calendar_text() == "1522年6月1日", "anchoring crosses midnight and writes the exact legacy date and tick")
	check(game.bank_account == 1030 and game._sea_days == 2 and sea.sail_level == Voyage.ANCHORED,
		"anchoring settles monthly bank interest once and lowers the live sails")
	check(game.fleet_supply("food") == food_before - 14 and game.fleet_supply("water") == water_before - 14,
		"legacy stocks consume the selected half rations at day end")
	check(game.discoveries.has_sighted(100) and game.adventure_fame == fame_before + 50,
		"anchoring near uncharted Hekla writes its discovery and reputation into legacy fields")
	var saved := game.to_save()
	var reopened := Opening.new()
	check(reopened.restore(JSON.parse_string(JSON.stringify(saved))), "legacy version-2 save accepts the complete bridged voyage")
	check(reopened.to_save() == saved, "save reload retains time, provisions, discoveries, cash, ships and health")
	var stale := bridge.sync_from_legacy(game)
	stale.cash += 77
	game.balance += 1
	check(not bridge.sync_back_to_legacy(game, stale) and game.balance == int(saved.balance) + 1,
		"stale domain state cannot overwrite more recent legacy cash")
	var invalid := bridge.sync_from_legacy(game)
	invalid.cash += 100
	invalid.ships[0].supplies.ammo += 1
	before = game.to_save()
	check(not bridge.sync_back_to_legacy(game, invalid) and game.to_save() == before, "invalid direct write back leaves every legacy field intact")
	stale = bridge.sync_from_legacy(game)
	_set_helm(sea, Vector2(64.25, 212))
	var current := bridge.sync_from_legacy(game)
	check(not bridge.sync_back_to_legacy(game, stale) and Voyage.position(current) == sea.ship_position(),
		"stale world with an older position cannot overwrite a more recent helm reading")
	sea.free()


func _check_negotiation() -> void:
	var game := _game(4)
	var bridge := Bridge.new()
	var sea := _sail(game)
	game.inventory.assign(["望远镜"])
	var state := bridge.sync_from_legacy(game, sea)
	var target: Dictionary = state.ai_fleets[PEER]
	var position := Voyage.point(target.position)
	_set_helm(sea, position + Vector2(1.0, 0.0))
	var nearby := bridge.world_fleets_near(game, sea.ship_position())
	var contact := _find(nearby, PEER)
	check(not contact.is_empty() and contact.get("distance") == 1.0 and contact.get("direction") == 6,
		"map query finds the actual AI fleet and its distance and bearing")
	check(_find(bridge.world_fleets_near(game, sea.ship_position(), 0.5), PEER).is_empty(), "map query respects the exact radius")
	var snapshot := bridge.sea_commands_snapshot(game)
	var sighting := _find(snapshot.lookout.get("contacts", []), PEER)
	check(snapshot.world_fleet_count == 70 and sighting.get("commander_id") == target.commander_id and sighting.get("hull", 0) > 0,
		"lookout identifies the live commander and hull totals from the 70-slot world")
	check(snapshot.fleets.any(func(row: Dictionary) -> bool: return row.fleet_id == PEER and "greet" in row.actions),
		"the nearby Spanish fleet is available for peaceful negotiation")
	var inspected := bridge.execute_sea_command(game, "inspect_fleet", {"fleet_id": PEER})
	check(inspected.ok and inspected.get("target_port") == target.target_port and inspected.get("intent") == "patrol",
		"scouting returns the actual target port and sailing intent")
	var before := game.to_save()
	var greet := bridge.execute_sea_command(game, "greet", {"fleet_id": PEER})
	check(greet.ok and greet.get("target_port") == target.target_port and not greet.get("markets", []).is_empty()
		and game.to_save() == before, "greeting supplies destination and market intelligence without a debit")
	var deal := bridge.execute_sea_command(game, "trade_supply", {"fleet_id": PEER, "supplies": {"water": 20, "food": 10}})
	check(deal.ok and game.balance == int(before.balance) - int(deal.get("paid", 0))
		and game._water_tenths == 227 and game._food_tenths == 214, "peaceful procurement writes the payment and supplies to the legacy ship")
	var cash := game.balance
	var fame := game.piracy_fame
	var relation := game.diplomacy.relation(0, 1)
	var tribute := bridge.execute_sea_command(game, "negotiate_tribute", {"fleet_id": PEER})
	check(tribute.get("code") == "tribute_paid" and int(tribute.get("tribute", 0)) > 0
		and game.balance == cash + int(tribute.get("tribute", 0)), "a real intimidation roll transfers tribute into the legacy wallet")
	check(game.piracy_fame == fame + int(tribute.get("piracy_fame_gained", 0)) and game.diplomacy.relation(0, 1) < relation
		and game.diplomacy.relation(0, 1) == game.diplomacy.relation(1, 0), "tribute changes reputation and reciprocal diplomacy")
	check(_find(bridge.world_fleets_near(game, sea.ship_position()), PEER).is_empty(), "successful tribute removes this contact from the encounter radius for the day")
	var expected := bridge.sync_from_legacy(game)
	expected.elapsed_days += 1
	AI.advance_day(expected)
	game._advance_bank_calendar(1)
	var advanced := bridge.sync_from_legacy(game)
	check(advanced.ai_fleets == expected.ai_fleets and advanced.ai_fleets[PEER].position != target.position,
		"one legacy day advances all AI slots exactly once through the domain service")
	check(bridge.sync_from_legacy(game).ai_fleets == advanced.ai_fleets, "another query on the same day does not advance the AI again")
	var peer: Dictionary = advanced.ai_fleets[PEER]
	_set_helm(sea, Voyage.point(peer.position))
	var battle := bridge.execute_sea_command(game, "negotiate_battle", {"fleet_id": PEER})
	if check(battle.get("code") == "battle_ready" and bridge.sync_from_legacy(game).pending_encounter.get("fleet_id") == PEER,
		"battle negotiation reserves the real encounter across bridge reads"):
		var board := LegacyBattle.new(battle.battle).snapshot()
		check(board.fleet_mode and board.player.crew == game.sailors and board.enemy_fleet.size() == peer.ships.size(),
			"combat handoff is playable with the actual crews on both sides")
		check(bridge.execute_sea_command(game, "anchor_rest", {"ticks": 1}).get("code") == "encounter_active",
			"a reserved battle prevents the sea clock from advancing")
		var engine: Variant = battle.get("battle_engine")
		if check(engine != null and engine.snapshot().ships.flagship.crew == game.sailors,
				"the M4 tactical engine starts directly from the negotiated encounter"):
			var report: Dictionary = engine.surrender()
			var settlement := bridge.sync_from_legacy(game)
			check(report.ok and engine.apply_result(settlement).ok and bridge.sync_back_to_legacy(game, settlement),
				"a resolved M4 encounter settles atomically through the bridge")
			var after := bridge.sync_from_legacy(game)
			check(after.pending_encounter.is_empty() and game.fleet_defeated and game._flagship_hull() == 0,
				"battle loss clears the contact and publishes the defeat to the legacy game")
			check(Campaign.check_ending(after).get("kind") == "defeat" and Opening.new().restore(game.to_save()),
				"battle defeat is available to the M5 ending check and the legacy save reader")
	sea.free()
