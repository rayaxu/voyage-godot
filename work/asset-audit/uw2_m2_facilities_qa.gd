extends SceneTree

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const NewGame := preload("res://uw2_core/new_game.gd")
const Clock := preload("res://uw2_core/world_clock.gd")
const Fleet := preload("res://uw2_core/fleet_service.gd")
const Economy := preload("res://uw2_core/economy_service.gd")
const Router := preload("res://uw2_core/facilities/facility_router.gd")
const Market := preload("res://uw2_core/facilities/market_session.gd")
const Tavern := preload("res://uw2_core/facilities/tavern_session.gd")
const Shipyard := preload("res://uw2_core/facilities/shipyard_session.gd")
const GuildPalace := preload("res://uw2_core/facilities/guild_palace_session.gd")
const Services := preload("res://uw2_core/facilities/services_session.gd")

var passed := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_doors()
	_check_market()
	_check_tavern()
	_check_shipyard()
	_check_bank()
	_check_wharf()
	_check_item_shop()
	_check_worship()
	_check_inn_and_fortune()
	_check_residence()
	_check_palace()
	_check_royal_orders()
	_check_guild()
	print("PASSED ASSERTIONS: %d" % passed)
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failures += 1
		printerr("FAIL %s" % label)


func _world(port: int, tick := 16, captain := "joao", seed_value := 0) -> State:
	var state := NewGame.create(captain, seed_value)
	state.cash = 1_000_000
	_arrive(state, port, tick)
	return state


func _arrive(state: State, port: int, tick := 16) -> void:
	state.port_id = port
	state.tick = tick
	state.position = Catalog.plain(Catalog.HARBORS.data[port].berth)


func _enter(state: State, slot: int, cost := 1) -> Dictionary:
	var entry := Router.try_enter(state, state.port_id, slot, cost)
	check(entry.ok, "port %d slot %d enter (%s)" % [state.port_id, slot, entry.code])
	return entry


func _round_trip(state: State, label: String) -> State:
	var restored := State.new()
	var data: Dictionary = JSON.parse_string(JSON.stringify(state.to_dict()))
	check(restored.from_dict(data) and restored.to_dict() == state.to_dict(), label)
	return restored


func _check_doors() -> void:
	var slots := [Market, Tavern, Shipyard, Services, Services, GuildPalace, GuildPalace, Services, Services, Services, Services, Services]
	var hours := [[[8, 40]], [[0, 8], [16, 48]], [[8, 40]], [[0, 48]], [[0, 48]], [[8, 40]],
		[[8, 40]], [[0, 48]], [[8, 40]], [[4, 6], [16, 40]], [[8, 48]], [[32, 48]]]
	for slot in slots.size():
		var state := _world(1, 0, "catalina" if slot == 7 else "joao")
		state.rank = 1
		for tick in 48:
			state.tick = tick
			var day := state.elapsed_days
			var sequence := state.visit_sequence
			var cost := tick % 3 + 1
			var is_open: bool = hours[slot].any(func(window: Array) -> bool: return tick >= window[0] and tick < window[1])
			var entry := Router.try_enter(state, 1, slot, cost)
			var frozen: bool = state.tick == tick and state.elapsed_days == day and entry.ticks == 0 and not entry.message.is_empty()
			var label := "MD port 1 slot %d tick %d" % [slot, tick]
			if entry.ok:
				var session_ok: bool = entry.session.get_script() == slots[slot] and entry.session.slot == slot
				var visit_ok: bool = entry.visit.entry_tick == tick and entry.visit.entry_cost == cost and entry.visit.visit_id == sequence + 1
				var exit := Router.leave(state)
				var crosses := tick + cost >= 48
				check(is_open and frozen and session_ok and visit_ok and exit.ok and exit.ticks == cost
					and state.tick == (0 if crosses else tick + cost) and state.elapsed_days == day + int(crosses)
					and exit.return_cell == Catalog.door_approach(1, slot), label)
			else:
				check(not is_open and frozen and entry.code == "closed" and entry.location == "street" and state.visit_sequence == sequence, label)
	var lisbon := _world(0, 32)
	var before := lisbon.to_dict()
	check(Router.try_enter(lisbon, 0, 11).code == "missing_door" and lisbon.to_dict() == before, "Lisbon lacks a fortune door")
	check(Router.try_enter(lisbon, 1, 0).code == "invalid_facility", "different port rejected")
	check(Router.try_enter(lisbon, 0, -1).code == "invalid_facility", "invalid slot rejected")
	check(Router.try_enter(lisbon, 0, 0, 4).code == "invalid_cost" and lisbon.to_dict() == before, "invalid forced cost leaves state intact")
	lisbon.flags.facility_locks = {"0/0": "仓库盘点，交易所暂停。"}
	var locked := Router.try_enter(lisbon, 0, 0)
	check(locked.code == "story_locked" and locked.message == "仓库盘点，交易所暂停。" and locked.location == "street", "explicit campaign lock and dialogue")
	lisbon.flags.facility_locks.clear()
	lisbon.flags.departed = true
	lisbon.flags.mother_invited = true
	lisbon.tick = 43
	check(Router.try_enter(lisbon, 0, 7).code == "story_locked", "Lisbon invitation rejects at 21:30")
	lisbon.tick = 44
	_enter(lisbon, 7, 3)
	check(Router.try_enter(lisbon, 0, 9).code == "visit_active", "nested entry preserves first visit")
	check(Router.leave(lisbon).ok and lisbon.tick == 47 and Router.leave(lisbon).ticks == 0, "ordinary exit commits once")
	_arrive(lisbon, 1)
	check(Router.try_enter(lisbon, 1, 7).code == "story_locked", "Seville residence rejects Joao")
	_arrive(lisbon, 2)
	check(Router.try_enter(lisbon, 2, 7).code == "exterior_only", "exterior residence has no counter")
	_arrive(lisbon, 100)
	check(Router.try_enter(lisbon, 100, 8).code == "missing_door", "supply port lacks bank")
	check(_enter(lisbon, 3).visit.return_cell.is_empty(), "supply port has its own counter")
	Router.leave(lisbon)
	_arrive(lisbon, 1)
	lisbon.rank = 1
	lisbon.relations[1][0] = 0
	lisbon.relations[0][1] = 0
	lisbon.nations[1].standing = 70
	before = lisbon.to_dict()
	check(Router.try_enter(lisbon, 1, 5).code == "enemy_guard" and lisbon.to_dict() == before, "hostile palace gate is zero cost")
	check(Router.try_enter(lisbon, 1, 8).code == "enemy_guard" and lisbon.to_dict() == before, "hostile bank guard is zero cost")
	var weights := {}
	for fixture_seed in [0, 1, 10, 20, 40]:
		var state := _world(0, 16, "joao", fixture_seed)
		var visit := _enter(state, 0, -1)
		weights[visit.visit.entry_cost] = true
	check(weights.size() == 3, "seeded visits draw all three native costs")


func _check_market() -> void:
	var state := _world(0)
	var entered := _enter(state, 0)
	var market: Market = entered.session
	var view := market.snapshot()
	check(view.ok and view.prices.size() == 46 and view.buy.size() > 0 and view.sell.is_empty(), "market lists buy, sell and all price indices")
	view.price_indices[0] = -1
	check(market.snapshot().price_indices[0] >= 50, "market snapshot is detached")
	var quote := market.quote_trade(16, true, 10, state.flagship_id)
	check(quote.ok and quote.paid == 450 and state.vessel(state.flagship_id).cargo.is_empty(), "salt quote leaves cargo intact")
	check(market.buy(16, 10, state.flagship_id).paid == 450 and market.snapshot().sell[0].owned == 10, "sale snapshot includes cargo")
	check(market.sell(16, 2).ok and state.vessel(state.flagship_id).cargo["16"] == 8, "partial sale applies actual stock")
	var before := state.to_dict()
	check(not market.buy(16, 9000).ok and state.to_dict() == before, "oversized purchase is atomic")
	check(Fleet.assign_officer(state, "md_crew_070", "accountant"), "accountant assigned at flagship")
	state.officers["md_crew_070"].stats["知识"] = 99
	state.rng.haggle = 0
	var discount := market.haggle(44, true, 10)
	check(discount.ok and discount.adjustment == -10 and discount.price < discount.before and discount.officer_id == "md_crew_070", "buy haggle uses charisma and accountant")
	check(market.haggle(44, true).code == "already_negotiated", "one concession per side and good")
	quote = market.quote_trade(44, true, 1)
	check(quote.ok and quote.paid == discount.price and market.buy(44, 1).paid == quote.paid, "discount applies to real sale price")
	state.rng.haggle = 0
	var markup := market.haggle(44, false, 10)
	check(markup.ok and markup.price > markup.before and markup.attempts == 2 and markup.chance < discount.chance, "sell haggle raises bid and attempts affect odds")
	var preview := market.quote_sell_all()
	var gross := market.sell_all_cargo()
	check(preview.ok and gross.ok and preview.units == 9 and preview.paid == gross.paid and state.vessel(state.flagship_id).cargo.is_empty(), "sell all commits precisely the quote")
	check(market.sell_all_cargo().code == "empty_hold", "sell all cannot pay twice")
	check(market.invest(1).code == "protected_port", "capital refuses commercial investment")
	state.rng.haggle = 13
	var failed := market.haggle(16, true, 20)
	check(not failed.ok and failed.trade_blocked and failed.attempts == 3, "overreach locks further trades")
	before = state.to_dict()
	check(market.buy(16, 1).code == "trade_blocked" and market.sell(44, 1).code == "trade_blocked"
		and market.sell_all_cargo().code == "trade_blocked" and state.to_dict() == before, "lock covers every trade entry")
	var restored := _round_trip(state, "market haggle serializes")
	var resumed: Market = Router.resume(restored).session
	check(resumed.snapshot().trade_blocked and resumed.haggle(11, true).code == "trade_blocked", "restored visit remains blocked")
	check(state.from_dict(state.to_dict()) and market.snapshot().code == "inactive_visit", "old handle rejected after replacing visit")
	check(Router.leave(state).ok and Router.leave(state).code == "no_active_visit", "market leaves once")
	market = _enter(state, 0).session
	check(market.buy(16, 1).ok and market.snapshot().haggle_attempts == 0, "reentry starts a fresh merchant negotiation")
	Router.leave(state)
	_arrive(state, 7)
	market = _enter(state, 0).session
	var shares: Array = market.snapshot().shares
	var invested := market.invest(50_000)
	check(invested.ok and invested.cost == 50_000 and invested.shares[0] > shares[0], "commercial investment updates support")
	check(market.invest(1).code == "limit" and market.snapshot().investment_pending == 50_000, "commercial monthly ceiling")
	check(state.tick == 16, "all counter transactions keep entry tick")


func _check_tavern() -> void:
	var state := _world(0)
	var tavern: Tavern = _enter(state, 1).session
	var before := tavern.hiring_quote()
	var cash := state.cash
	var treated := tavern.treat_room(20)
	check(treated.ok and treated.paid == 60 and state.cash == cash - 60 and treated.heat > before.heat and treated.applicants > before.applicants, "round of drinks charges local price and increases applicants")
	check(treated.rumor.kind in ["port", "market", "job"] and not treated.rumor.message.is_empty(), "round generates a structured rumor")
	check(not tavern.treat_room(51).ok and state.tick == 16, "cup limit and frozen clock")
	var escort := Fleet.make_ship("qa-tavern-escort", "barcha", {"crew": 2})
	state.ships.append(escort)
	var hire := tavern.hire_crew({"flagship": 3, escort.id: 4})
	check(hire.ok and hire.paid == int(before.wage) * 7 and state.vessel("flagship").crew == 23 and escort.crew == 6, "one hiring allocates sailors per ship")
	check(tavern.hire_sailors(escort.id, 1).code == "hired_today", "sailor hiring daily limit")

	check(tavern.barmaids().size() == 2, "Lisbon has two independent named barmaids")
	var host := "md_host_01"
	state.inventory = [64, 64]
	var greeting := tavern.greet_barmaid(host)
	check(greeting.ok and greeting.paid == 10 and greeting.speaker == "露西亚" and greeting.portrait_key == host, "barmaid admission and portrait")
	check(tavern.greet_barmaid(host).paid == 0, "admission charged once per visit")
	check(tavern.commission_investigation(host, "port", 1).code == "affection", "low affection refuses investigation")
	var gift := tavern.give_gift(host, 64)
	check(gift.ok and gift.gain == 20 and state.inventory == [64] and state.hosts["md_host_00"].affection == 0, "gift consumes one item for only the selected host")
	check(tavern.give_gift(host, 64).affection == 40, "matching preference reaches investigation threshold")
	var inquiry := tavern.commission_investigation(host, "port", 1)
	check(inquiry.ok and inquiry.due_day > state.elapsed_days and tavern.claim_investigation(host).code == "report_unavailable", "investigation waits across dates")
	var restored := _round_trip(state, "tavern admission and investigation serialize together")
	var warm: Tavern = Router.resume(restored).session
	check(warm.greet_barmaid(host).paid == 0 and warm.claim_investigation(host).code == "report_unavailable", "restored conversation preserves admission and deadline")
	Router.leave(state)
	Clock.advance_days(state, inquiry.days_left - 1)
	check(state.hosts[host].investigation.days_left == 1, "report stays pending day before deadline")
	var rollover := Clock.run_day_end(state)
	check(rollover.ready_investigations == [host] and state.hosts[host].investigation.status == "ready", "daily settlement makes report ready")
	state.tick = 16
	tavern = _enter(state, 1).session
	check(tavern.hiring_quote().hired_today == false, "new day opens recruitment")
	check(tavern.greet_barmaid(host).paid == 10, "new visit charges one admission")
	var report := tavern.claim_investigation(host)
	check(report.ok and report.report.port_id == 1 and report.report.name == "塞维利亚", "collect port report")
	check(tavern.claim_investigation(host).code == "report_unavailable", "report cannot be claimed again")
	var personal := tavern.commission_investigation(host, "person", "md_crew_079")
	check(personal.ok and personal.target.officer_id == "md_crew_079", "person investigation accepted")
	Router.leave(state)
	Clock.advance_days(state, personal.days_left)
	tavern = _enter(state, 1).session
	tavern.greet_barmaid(host)
	var person_report := tavern.claim_investigation(host)
	check(person_report.ok and person_report.report.officer_id == "md_crew_079" and not person_report.report.name.is_empty(), "person investigation returns named result")

	state = _world(0)
	state.officers[state.admiral_id()].stats["航海等级"] = 100
	state.officers[state.admiral_id()].stats["战斗等级"] = 100
	var officer_id := ""
	for officer: Dictionary in state.officers.values():
		if officer.role == "candidate" and officer.facility == 1 and not Catalog.door_approach(officer.port, 1).is_empty():
			officer_id = officer.id
			_arrive(state, officer.port, int(officer.get("opens_tick", 16)))
			if state.tick in range(8, 16):
				state.tick = 16
			break
	tavern = _enter(state, 1).session
	var refusal := tavern.invite_officer(officer_id)
	check(not refusal.ok and refusal.code == "affection" and not refusal.speaker.is_empty() and refusal.portrait_key == officer_id, "named and illustrated officer refusal")
	for round in 25:
		if int(state.officers[officer_id].loyalty) > 30:
			break
		var drink := tavern.treat_officer(officer_id)
		check(drink.ok and drink.loyalty > 0 and drink.portrait_key == officer_id, "officer drink improves loyalty")
	var accepted := tavern.invite_officer(officer_id)
	check(accepted.ok and accepted.code == "joined" and accepted.speaker == refusal.speaker and accepted.portrait_key == refusal.portrait_key, "named and illustrated officer acceptance")

	for action: String in ["hit", "stand"]:
		state = _world(0, 16, "joao", 0)
		state.cash = 1000
		tavern = _enter(state, 1).session
		check(tavern.start_gamble("blackjack", 501).code == "invalid_bet", "tavern stake limit")
		var start := tavern.start_gamble("blackjack", 100)
		check(start.ok and start.dealer.size() == 1 and state.cash == 900, "blackjack debit and hidden dealer card")
		check(Router.leave(state).code == "gamble_in_progress" and state.tick == 16, "active blackjack keeps its visit")
		var settled := tavern.gamble_action(action)
		check(settled.phase == "settled" and settled.outcome == ("bust" if action == "hit" else "win") and state.cash == 900 + int(settled.payout), "blackjack " + action + " settlement")
		check(not tavern.gamble_action("stand").ok and Router.leave(state).ok, "blackjack settles only once")
	state = _world(0, 16, "joao", 7)
	tavern = _enter(state, 1).session
	check(tavern.start_gamble("poker", 25).dealer.is_empty(), "poker deal hides dealer")
	check(not tavern.gamble_action("draw_poker", [1, 1]).ok, "poker refuses repeated discard indices")
	var cards := tavern.gamble_action("draw_poker", [0, 4])
	check(cards.phase == "settled" and cards.dealer.size() == 5 and state.cash == 999975 + int(cards.payout), "poker draws and pays")


func _check_shipyard() -> void:
	var state := _world(0)
	var shipyard: Shipyard = _enter(state, 2).session
	var menu := shipyard.menu()
	var menu_ids: Array = menu.menus.map(func(entry: Dictionary) -> String: return entry.id)
	check(menu_ids == ["new_build", "used_ships", "sell_ship", "refit", "repair", "invest"] and menu.refits.size() == 5, "all six shipyard menus with refit submenus")
	var catalog := shipyard.construction_catalog()
	check(catalog.models.size() == 25 and "barcha" in catalog.available, "25 ship models with local build restrictions")
	var teak := shipyard.quote_construction("barcha", "teak")
	var cedar := shipyard.quote_construction("barcha", "cedar")
	check(teak.quote.price == 960 and teak.quote.days == 25 and cedar.quote.hull > teak.quote.hull and cedar.quote.price > teak.quote.price, "native material cost and hull quotes")
	check(shipyard.sell_ship("flagship").code == "last_flagship", "cannot sell last flagship")
	check(shipyard.refit_options("flagship").cannons.size() == 6, "refit offers price-bearing native cannons")
	var refit := shipyard.refit("flagship", "layout", 25, 8)
	check(refit.ok and refit.ship.hold == 87 and refit.ship.gunports == 8, "refit redistributes berth, gunport and hold capacity")
	check(not shipyard.refit("flagship", "layout", 5, 8).ok, "refit preserves existing crew")
	check(shipyard.refit("flagship", "arm", 8, 0, "demi_cannon").price == 640, "arm refit installs requested cannon count")
	check(shipyard.refit("flagship", "figurehead", 1).price == 2000, "figurehead refit")
	check(shipyard.refit("flagship", "rig", 0, 0, "square").ship.rig == "square", "rig refit")
	check(shipyard.refit("flagship", "rename", 0, 0, "新舵号").ship.name == "新舵号", "name refit")
	var ship := state.vessel("flagship")
	ship.hull -= 5
	ship.rudder_wear = 4
	check(shipyard.quote_repair("flagship").quote.price == 100 and shipyard.repair("flagship").ship.hull == ship.hull_max and ship.rudder_wear == 0, "repair restores durability and wear")
	var used := shipyard.used_ships()
	var purchased := shipyard.buy_used_ship(used.lots[0].lot, "旧船")
	check(used.lots.size() == 5 and purchased.ok and purchased.ship.name == "旧船" and shipyard.used_ships().lots.size() == 4, "used stock quote and one purchase")
	check(shipyard.buy_used_ship(used.lots[0].lot).code == "unavailable", "sold lot unavailable")
	check(shipyard.sell_ship("flagship").code == "loaded_ship" and shipyard.sell_ship("flagship", true).code == "successor_required", "loaded sale and flagship successor guards")
	check(shipyard.sell_ship(purchased.ship.id).ok and state.ships.size() == 1, "used vessel resold")
	var order := shipyard.order_ship("barcha", "cedar", "远帆")
	check(order.ok and order.order.price == cedar.quote.price and order.order.ship.material == "cedar", "new ship order records material and price")
	check(shipyard.order_ship("barcha").code == "order_pending" and shipyard.collect_ship().code == "no_ready_ship", "duplicate order and early collection refused")
	check(shipyard.invest(500).code == "protected_port", "capital refuses industry investment")
	Router.leave(state)
	Clock.advance_days(state, order.order.days_left - 1)
	check(state.ship_orders["0"].days_left == 1, "order remains one day before delivery")
	var finish := Clock.run_day_end(state)
	check(finish.finished_orders == [0], "day-end flags the finished order")
	state.tick = 16
	shipyard = _enter(state, 2).session
	var collected := shipyard.collect_ship()
	check(collected.ok and collected.ship.name == "远帆" and collected.ship.crew == 0 and state.ships.size() == 2, "ship collected with saved name and empty crew")
	check(shipyard.collect_ship().code == "no_ready_ship", "ship cannot be collected twice")
	check(shipyard.sell_ship("flagship", true, collected.ship.id).ok and state.flagship_id == collected.ship.id and state.officers[state.admiral_id()].vessel_id == collected.ship.id, "selling flagship transfers command")
	Router.leave(state)
	_arrive(state, 7)
	shipyard = _enter(state, 2).session
	var invested := shipyard.invest(50_000)
	check(invested.ok and shipyard.invest(1).code == "limit" and shipyard.menu().investment_pending == 50_000, "industrial investment and monthly cap")
	_round_trip(state, "ship purchases, sales and investment serialize")


func _check_bank() -> void:
	var state := _world(0)
	state.cash = 2_000_000
	var bank: Services = _enter(state, 8).session
	check(bank.bank_snapshot().limits.deposit == 1_000_000 and bank.bank_snapshot().limits.borrow == 1000, "bank deposit cap and rank-zero borrowing limit")
	check(bank.bank_transaction("deposit", 1_000_000).ok and state.bank_balance == State.BANK_CAP, "deposit stops at one million")
	check(bank.bank_transaction("deposit", 1).code == "limit" and bank.bank_transaction("borrow", 1).code == "limit", "bank cap and positive-balance borrowing denial")
	state.cash = State.CASH_CAP - 100
	check(bank.bank_transaction("withdraw", 101).code == "limit" and bank.bank_transaction("withdraw", 100).ok and state.cash == State.CASH_CAP, "withdraw cannot exceed six hundred million cash")
	check(bank.bank_transaction("withdraw", 1).code == "limit", "no withdrawal at cash cap")
	state.cash = 5000
	check(bank.bank_transaction("withdraw", 999900).ok and state.bank_balance == 0, "withdraw clears account")
	check(bank.bank_transaction("borrow", 1000).ok and state.bank_balance == -1000 and state.bank_counter_encoding, "native negative counter encoding")
	check(bank.bank_transaction("repay", 500).ok and state.bank_balance == -500, "repay outstanding principal")
	check(bank.bank_transaction("repay", 501).code == "limit", "repayment cannot overpay")
	state.bank_balance = -State.BANK_CAP
	check(bank.bank_transaction("borrow", 1).code == "limit", "negative million bound")
	Router.leave(state)

	state = _world(0, 16)
	state.elapsed_days = 14
	bank = _enter(state, 8).session
	check(bank.bank_transaction("deposit", 1000).ok, "deposit before month close")
	Router.leave(state)
	state.tick = 47
	_enter(state, 3, 3)
	var end := Router.leave(state)
	check(end.day_end.month_end.interest == 30 and state.tick == 0 and state.bank_balance == 1030 and Clock.calendar_date(state) == Vector3i(1522, 6, 1), "ordinary exit closes date and month exactly once")
	check(not Router.leave(state).ok and state.bank_balance == 1030, "repeated exit cannot post interest again")


func _check_wharf() -> void:
	var state := _world(0)
	var flagship := state.vessel("flagship")
	flagship.crew = 1
	flagship.supplies.water = 0
	flagship.supplies.food = 0
	var wharf: Services = _enter(state, 3, 3).session
	check(wharf.departure_readiness().code == "no_navigation_watch", "one sailor on 50 percent navigation floors to zero")
	check(wharf.set_crew_watch("flagship", 100, 0, 0).allocation.navigation == 1 and wharf.departure_readiness().code == "insufficient_provisions", "one assigned pilot meets native minimum, water and food still required")
	var prices: Dictionary = wharf.wharf_snapshot().prices
	check(prices.water == 0 and prices.food > 0 and prices.materials > prices.food and prices.ammo > prices.food, "native local provision price groups")
	var before := state.cash
	check(wharf.buy_supply("water", 1).ok and flagship.supplies.water == 10 and state.cash == before, "water added in tenths without charge")
	check(wharf.buy_supply("food", 1).paid == prices.food and wharf.departure_readiness().ok, "one barrel of food and water permits departure")
	check(wharf.buy_supply("materials", 2).ok and wharf.buy_supply("ammo", 2).ok, "materials and ammo use shared hold")
	check(wharf.sell_supply("ammo", 1).paid == floori(float(prices.ammo) / 2.0) and flagship.supplies.ammo == 10, "ammunition resale debits stock and pays")
	var image := state.to_dict()
	check(wharf.buy_supply("food", 1000).code == "supply_limit" and state.to_dict() == image, "oversized provision purchase is atomic")
	var filled := wharf.fill_supplies("flagship")
	check(filled.ok and State.occupied_hold(flagship) == flagship.hold and absi(int(flagship.supplies.water) - int(flagship.supplies.food)) <= 10, "one-click balance and fill")
	check(not wharf.fill_supplies("flagship").ok, "full hold cannot be overfilled")
	var escort := Fleet.make_ship("qa-wharf-escort", "barcha")
	state.ships.append(escort)
	check(wharf.departure_readiness().code == "no_navigation_watch", "every active ship needs a pilot")
	check(wharf.dock_ship(escort.id).ok and wharf.departure_readiness().ok and wharf.wharf_snapshot().docked.size() == 1, "dock switches one ship out of active fleet")
	var saved := _round_trip(state, "docked fleet and active counter serialize")
	var saved_wharf: Services = Router.resume(saved).session
	check(saved_wharf.undock_ship(escort.id).ok and saved.ships.size() == 2, "saved docked ship can rejoin")
	check(wharf.undock_ship(escort.id).ok and wharf.change_flagship(escort.id).ok, "wharf can reassign flagship")
	check(wharf.reorder_fleet([escort.id, "flagship"]).ok and not wharf.reorder_fleet([escort.id, escort.id]).ok, "formation requires unique complete vessel list")
	check(wharf.transfer_sailors("flagship", escort.id, 1).ok and not wharf.departure_readiness().ok, "transfer affects departure readiness")
	check(wharf.transfer_sailors(escort.id, "flagship", 1).ok and wharf.change_flagship("flagship").ok and wharf.dock_ship(escort.id).ok, "restore original active fleet")
	check(wharf.confirm_departure().code == "confirmation_required" and wharf.request_departure().ok, "departure requires confirmation")
	check(wharf.set_crew_watch("flagship", 0, 100, 0).ok and not wharf.confirm_departure().ok, "lost navigation watch revokes confirmation")
	wharf.set_crew_watch("flagship", 100, 0, 0)
	check(not wharf.confirm_departure().ok and wharf.request_departure().ok, "corrected watch must be confirmed anew")
	var water: int = flagship.supplies.water
	var food: int = flagship.supplies.food
	state.flags.sea = {"days_at_sea": 3, "heading": 35, "rng": {"weather": 7}, "nearby_ids": ["md-05"]}
	var sailed := wharf.confirm_departure()
	check(sailed.ok and sailed.ticks == 3 and state.port_id == -1 and state.tick == 19 and state.flags.departed, "confirmed departure commits visit and enters sea")
	check(flagship.supplies.water == water - 2 and flagship.supplies.food == food - 2 and not Router.leave(state).ok, "first ration and clock each debit once")
	check(state.flags.sea.days_at_sea == 0 and state.flags.sea.sail_level == 0 and state.flags.sea.rng.weather == 7
		and not state.flags.sea.has("nearby_ids"), "departure opens a fresh anchored voyage and preserves its RNG stream")
	_round_trip(state, "departed state serializes after visit commit")

	state = _world(0)
	flagship = state.vessel("flagship")
	flagship.supplies = {"water": 39, "food": 21, "materials": 0, "ammo": 0}
	escort = Fleet.make_ship("qa-pooled", "barcha", {"crew": 10, "supplies": {"water": 20, "food": 39}})
	state.ships.append(escort)
	wharf = _enter(state, 3).session
	check(wharf.departure_readiness().required == 60 and not wharf.departure_readiness().ok, "59 tenths total water with 30 crew is insufficient")
	escort.supplies.water = 21
	check(wharf.departure_readiness().ok and wharf.departure_readiness().water == 60, "60 tenths distributed across vessels satisfies threshold")
	check(wharf.request_departure().ok, "prepare a confirmed pooled departure")
	var funds_before := state.cash
	check(wharf.discard_supply("food", 1, escort.id).ok and state.cash == funds_before
		and not wharf.departure_readiness().ok, "native discard can drop pooled food below departure limit without payment")
	check(wharf.buy_supply("food", 1, escort.id).ok and wharf.confirm_departure().code == "confirmation_required",
		"fresh supplies cannot resurrect cancelled departure")


func _check_item_shop() -> void:
	var state := _world(1, 3)
	check(Router.try_enter(state, 1, 9).code == "closed", "item shop rejects at 01:30")
	state.tick = 4
	var shop: Services = _enter(state, 9, 3).session
	var inventory := shop.item_shop_snapshot()
	check(inventory.night_market and inventory.has_secret and inventory.stock.size() == 4 and inventory.stock[3].id == 13 and inventory.stock[3].secret, "02:00 exposes exactly the secret fourth slot")
	var cash := state.cash
	var bought := shop.buy_item(13)
	check(bought.ok and state.cash == cash - int(bought.paid) and 13 in state.inventory, "night treasure purchased at frozen entry tick")
	check(shop.equip_item(13).ok and state.flags.equipped_weapon == 13, "equip newly purchased weapon")
	check(shop.sell_item(13).code == "equipped_item" and shop.unequip_item(13).ok, "equipped sale requires unequipping")
	check(shop.sell_item(13).ok and 13 not in state.inventory, "unequipped item may be sold")
	check(Router.leave(state).ticks == 3 and state.tick == 7, "night visit debits on exit")
	state.tick = 5
	shop = _enter(state, 9).session
	check(shop.item_shop_snapshot().has_secret, "02:30 still enables treasure")
	Router.leave(state)
	check(state.tick == 6 and Router.try_enter(state, 1, 9).code == "closed", "03:00 night window ends")
	state.tick = 16
	shop = _enter(state, 9).session
	check(shop.item_shop_snapshot().stock.size() == 3 and not shop.item_shop_snapshot().has_secret and shop.buy_item(13).code == "out_of_stock", "day stock excludes fourth slot")
	Router.leave(state)
	_arrive(state, 0, 4)
	shop = _enter(state, 9).session
	check(shop.item_shop_snapshot().night_market and not shop.item_shop_snapshot().has_secret, "empty fourth entry is never manufactured")


func _check_worship() -> void:
	var state := _world(0)
	var stats: Dictionary = state.officers[state.admiral_id()].stats
	stats["运气"] = 80
	state.rng.tavern = 3
	var worship: Services = _enter(state, 10).session
	check(worship.pray().first_today and stats["运气"] == 81, "free prayer can improve hidden luck")
	var seed_value: int = state.rng.tavern
	check(not worship.pray().first_today and state.rng.tavern == seed_value and stats["运气"] == 81, "repeat prayer in same visit has no effect")
	Router.leave(state)
	worship = _enter(state, 10).session
	check(not worship.pray().first_today and state.rng.tavern == seed_value, "reentering cannot farm same-day prayer")
	state.cash = 5000
	check(worship.donate_at_worship(1000).paid == 1000 and state.cash == 4000 and stats["运气"] == 87, "meaningful donation improves hidden luck")
	check(not worship.donate_at_worship(4001).ok and state.cash == 4000, "donation funds guard")
	Router.leave(state)
	Clock.advance_days(state, 1)
	worship = _enter(state, 10).session
	check(worship.pray().first_today, "prayer becomes available next day")
	var ali := _world(2, 8, "ali")
	worship = _enter(ali, 10).session
	check(worship.pray().ok, "Ottoman worship at mosque")
	Router.leave(ali)
	_arrive(ali, 0)
	worship = _enter(ali, 10).session
	check(worship.pray().code == "worship_ineligible", "church checks religious eligibility separately from opening hours")


func _check_inn_and_fortune() -> void:
	var state := _world(1, 46)
	state.elapsed_days = 14
	state.bank_balance = -1000
	var inn: Services = _enter(state, 4, 3).session
	check(not inn.sleep_at_inn(24).ok and state.elapsed_days == 14 and state.tick == 46, "invalid inn wake hour leaves visit untouched")
	var sleep := inn.sleep_at_inn(22)
	check(sleep.ok and sleep.ticks == 0 and sleep.wake_hour == 22 and state.tick == 44 and state.elapsed_days == 15, "inn sleeps across date to specified hour without door cost")
	check(sleep.day_end.month_end.interest == -100 and state.bank_balance == -1100, "inn runs monthly loan interest")
	check(sleep.transition == {"kind": "fade_black", "sfx": "inn_sleep"} and sleep.return_cell == Catalog.door_approach(1, 4), "inn provides fade, sound and return position data")
	check(Router.leave(state).ticks == 0 and inn.sleep_at_inn().code == "inactive_visit", "sleep consumes visit once")
	inn = _enter(state, 4).session
	check(inn.sleep_at_inn().wake_hour == 8 and state.tick == 16, "default wake time is 08:00")
	state.tick = 31
	var refused := Router.try_enter(state, 1, 11)
	check(refused.code == "closed" and refused.ticks == 0 and state.tick == 31, "fortune teller rejects specifically at 15:30")
	state.tick = 32
	var fortune: Services = _enter(state, 11).session
	var cash := state.cash
	check(fortune.fortune("luck").ok and fortune.fortune("loyalty", "md_crew_069").level == 4, "life and companion loyalty readings")
	check(fortune.fortune("sea", 1).ok and fortune.fortune("fleet", "md-05").commander != "", "sea and fleet readings")
	check(state.cash == cash - 4 * Services.DIVINATION_FEE and not fortune.fortune("loyalty", "missing").ok
		and state.cash == cash - 4 * Services.DIVINATION_FEE and state.tick == 32, "fortune fees apply only to valid requests")


func _check_residence() -> void:
	var state := _world(27)
	state.discoveries.findings["130"] = true
	var house: Services = _enter(state, 7).session
	check(house.residence_snapshot().collector and house.residence_snapshot().findings.size() == 1, "collector lists unreported findings")
	check(house.report_finding(130).code == "collector_contract_required", "collector requires a local contract")
	check(house.sign_collector().ok and not house.sign_collector().ok, "sign collector contract once")
	var sale := house.report_finding(130)
	check(sale.ok and sale.paid == 2500 and sale.fame == 80 and state.discoveries.reported["130"], "collector pays MD reward and fame")
	check(not house.report_finding(130).ok and house.residence_snapshot().findings.is_empty(), "reported finding cannot be sold twice")
	Router.leave(state)

	state = _world(33, 16, "ernst")
	house = _enter(state, 7).session
	check(house.residence_snapshot().chart.trained and house.residence_snapshot().chart.contract_port == 33, "Ernst starts with Mercator contract")
	check(house.report_chart().code == "no_chart_report", "empty survey cannot be resubmitted")
	Router.leave(state)
	_arrive(state, 32)
	house = _enter(state, 7).session
	check(house.sign_cartographer().ok and state.flags.cartography_contract_port == 32, "sign a new cartographer")
	Router.leave(state)
	state.port_id = -1
	state.position = [500, 500]
	check(Services.observe_chart(state, [501, 500]).code == "invalid_survey", "survey records the committed sea position")
	var chart := Services.observe_chart(state, state.position)
	check(chart.new_cells == 9 and Services.observe_chart(state, state.position).new_cells == 0, "sea surveys mark each sector once")
	_arrive(state, 32)
	house = _enter(state, 7).session
	var delivery := house.report_chart()
	check(delivery.cells == 9 and delivery.paid == 720 and delivery.fame == 45 and state.fame.adventure == 45, "cartographer pays and clears submitted cells")
	check(house.report_chart().code == "no_chart_report", "chart reward cannot be replayed")
	_round_trip(state, "collector and survey state supports JSON")


func _check_palace() -> void:
	var state := _world(0)
	check(Router.try_enter(state, 0, 5).code == "audience_credentials", "commoner needs domestic invitation or rank")
	state.fame.trade = 750
	var palace: GuildPalace = _enter(state, 5).session
	check(palace.accept_commission().code == "audience_required", "commission requires audience first")
	var audience := palace.request_audience()
	check(audience.ok and audience.home_court and audience.title == "国王" and state.flags.royal_invitation == 0, "domestic court grants an audience to qualifying captain")
	var order := palace.accept_commission()
	check(order.ok and order.commission.kind == "alliance", "royal commission issued")
	check(palace.report_commission().code == "commission_incomplete", "court verifies actual commission progress")
	for port in [7, 12]:
		state.ports[str(port)].owner = 0
	Economy.recompute_nations(state)
	check(palace.report_commission().rank == 1 and state.rank == 1 and state.flags.royal_commission.is_empty(), "completed royal objective promotes rank")
	check(palace.report_commission().code == "no_commission", "promotion cannot repeat")
	var permit := palace.request_permit("tax")
	check(permit.ok and permit.item_id == 35 and permit.cost == 60_000 and permit.expiry == 152210 and 35 in state.inventory, "tax permit costs and expiration")
	check(palace.request_permit("tax").code == "already_owned", "no duplicate tax permit")
	state.fame.piracy = 1500
	check(palace.request_permit("privateer").item_id == 29 and 29 in state.inventory, "domestic privateer permit requires dominant piracy fame")
	Router.leave(state)
	var market: Market = _enter(state, 0).session
	check(market.snapshot().tax_exempt and market.quote_trade(16, true, 1).paid == 38, "royal permit affects actual tariffs")
	Router.leave(state)
	_arrive(state, 1)
	palace = _enter(state, 5).session
	check(palace.request_audience().home_court == false and palace.request_permit("privateer").code == "permit_ineligible", "foreign audience with rank, no foreign privateer permit")
	check(palace.donate(5000).gain == 5 and state.relations[0][1] == 87 and state.relations[1][0] == 87, "donation updates standing and bilateral relations")
	check(palace.change_nationality(true).code == "no_nationality_request", "nationality confirmation needs a request")
	check(palace.request_nationality().ok and palace.change_nationality(false).ok and state.nation_id == 0, "declined nationality keeps prior flag")
	check(palace.request_nationality().ok and palace.change_nationality(true).nation == 1 and state.nation_id == 1
		and state.officers[state.admiral_id()].nation == 1 and state.nations[0].standing == 70, "confirmed nationality updates world, captain and standing")
	_round_trip(state, "court state serializes")


func _check_royal_orders() -> void:
	var state := _world(0)
	state.fame.piracy = 2000
	var palace: GuildPalace = _enter(state, 5).session
	palace.request_audience()
	check(palace.accept_commission().commission.kind == "naval", "piracy fame produces a naval commission")
	check(not GuildPalace.record_naval_victory(state, "md-05").ok and not palace.report_commission().ok, "wrong fleet cannot satisfy royal naval mission")
	check(GuildPalace.record_naval_victory(state, "md-21").ok and palace.report_commission().rank == 1, "recorded naval victory earns royal promotion")
	state = _world(29, 16, "otto")
	state.elapsed_days = 2
	state.fame.trade = 2500
	palace = _enter(state, 5).session
	palace.request_audience()
	var envoy := palace.accept_commission()
	check(envoy.ok and envoy.commission.kind == "treaty" and envoy.commission.adversary == 1, "ranked merchant receives foreign treaty commission")
	Router.leave(state)
	_arrive(state, 1)
	palace = _enter(state, 5).session
	palace.request_audience()
	check(palace.deliver_envoy().ok and state.relations[3][1] == 55 and state.relations[1][3] == 55, "envoy delivery updates bilateral relations")
	check(palace.deliver_envoy().code == "no_envoy", "foreign court cannot accept same treaty twice")
	Router.leave(state)
	_arrive(state, 29)
	palace = _enter(state, 5).session
	palace.request_audience()
	check(palace.report_commission().rank == 2, "domestic court concludes diplomatic commission")


func _job_of_kind(state: State, kind: String) -> Dictionary:
	for day in 40:
		var entry := _enter(state, 6)
		var guild: GuildPalace = entry.session
		var board := guild.available_jobs()
		for offer: Dictionary in board.offers:
			if offer.kind == kind:
				return guild.accept_job(offer.id)
		Router.leave(state)
		Clock.advance_days(state, 1)
		state.tick = 16
	return {}


func _check_guild() -> void:
	var state := _world(29, 16, "otto")
	var accepted := _job_of_kind(state, "letter")
	check(accepted.get("ok", false), "guild generated an acceptable letter job")
	if not accepted.get("ok", false):
		return
	var letter: Dictionary = accepted.job
	var guild: GuildPalace = Router.resume(state).session
	check(letter.days_left == 30 and guild.available_jobs().offers.is_empty() and not guild.deliver_job(letter.id).ok, "letter accepted with one MD guild month and destination check")
	_round_trip(state, "accepted job serializes")
	Router.leave(state)
	_arrive(state, letter.destination_port)
	guild = _enter(state, 6).session
	check(guild.deliver_job(letter.id).ok and state.guild_jobs[letter.id].phase == "claim", "destination guild validates letter delivery")
	check(guild.claim_job(letter.id).code == "wrong_counter", "reward collected from issuing guild")
	Router.leave(state)
	_arrive(state, letter.origin_port)
	guild = _enter(state, 6).session
	var result := guild.claim_job(letter.id)
	check(result.ok and result.paid == 700 and result.fame.trade == 50 and state.fame.trade == 50, "letter reward and trade fame")
	check(not guild.claim_job(letter.id).ok and not guild.accept_job(letter.id).ok, "cannot repeat job or its reward")

	for kind: String in ["transport", "procure", "debt", "hunt", "treasure"]:
		state = _world(29, 16, "otto")
		accepted = _job_of_kind(state, kind)
		check(accepted.get("ok", false), "board accepts " + kind)
		if not accepted.get("ok", false):
			continue
		var job: Dictionary = accepted.job
		guild = Router.resume(state).session
		if job.stage == "referral":
			check(guild.start_job(job.id).code == "wrong_counter", kind + " must use referred counter")
			Router.leave(state)
			_arrive(state, job.origin_port)
			guild = _enter(state, job.origin_slot).guild
			var started := guild.start_job(job.id)
			check(started.ok and started.job.stage == "delivery", kind + " counter signs job terms")
			if not started.ok:
				continue
			job = started.job
		match kind:
			"transport", "procure":
				var ship := state.vessel(state.flagship_id)
				if kind == "procure":
					check(job.advance_paid == 1000, "procurement advance received")
					ship.cargo[str(job.good)] = job.quantity
				else:
					check(int(ship.cargo[str(job.good)]) == job.quantity, "freight is actually loaded")
					ship.cargo[str(job.good)] -= 1
				Router.leave(state)
				_arrive(state, job.destination_port)
				guild = _enter(state, job.delivery_slot).guild
				if kind == "transport":
					check(guild.deliver_job(job.id).remaining == 1, "freight counter accepts partial delivery")
					ship.cargo[str(job.good)] = 1
				check(guild.deliver_job(job.id).ok and ship.cargo.is_empty(), kind + " delivery consumes cargo once")
			"debt":
				Router.leave(state)
				_arrive(state, job.destination_port)
				guild = _enter(state, job.delivery_slot).guild
				check(guild.deliver_job(job.id).ok and state.guild_jobs[job.id].principal_paid == 50_000, "debt collection uses the actual tavern or inn contact")
				var borrower := _round_trip(state, "collected debt persists before returning principal")
				borrower.cash = 0
				borrower.fame.trade = 1000
				Router.leave(borrower)
				_arrive(borrower, job.origin_port)
				var lender: GuildPalace = _enter(borrower, job.origin_slot).guild
				check(lender.claim_job(job.id).code == "principal_default" and borrower.fame.trade == 500
					and borrower.guild_jobs[job.id].phase == "settled", "spent principal defaults the debt without payout")
			"hunt":
				check(not guild.deliver_job(job.id).ok and GuildPalace.record_naval_victory(state, "md-61").ok, "pirate bounty requires recorded victory")
				check(not GuildPalace.record_naval_victory(state, "md-61").ok, "pirate victory applies once")
			"treasure":
				check(guild.deliver_job(job.id).code == "treasure_required", "treasure request checks for the requested item")
				var clue := guild.treasure_clue(job.id)
				check(clue.ok and clue.chart_id == int(job.item_id) - 10 and clue.port_id != -1, "guild points to the chart's current seller")
				Router.leave(state)
				_arrive(state, clue.port_id)
				guild = _enter(state, clue.slot).guild
				var chart := guild.buy_treasure_chart(clue.officer_id, job.id)
				check(chart.ok and chart.paid == 1000 and chart.chart_id in state.inventory, "treasure chart comes from the named tavern or inn officer")
				check(not guild.buy_treasure_chart(clue.officer_id, job.id).ok, "treasure chart cannot be purchased twice")
				# Apply the inventory handoff produced by successful excavation.
				state.inventory[state.inventory.find(chart.chart_id)] = job.item_id
				Router.leave(state)
				_arrive(state, job.destination_port)
				guild = _enter(state, job.delivery_slot).guild
				check(guild.deliver_job(job.id).ok and job.item_id not in state.inventory, "treasure handover consumes matching item")
		Router.leave(state)
		_arrive(state, job.origin_port)
		guild = _enter(state, job.origin_slot).guild
		result = guild.claim_job(job.id)
		check(result.ok and result.paid == job.reward and state.guild_jobs[job.id].phase == "settled", kind + " pays once at origin")

	state = _world(29, 16, "otto")
	state.fame.trade = 1000
	accepted = _job_of_kind(state, "letter")
	var late_job: Dictionary = accepted.job
	Router.leave(state)
	while Clock.guild_day(state) <= int(late_job.deadline):
		Clock.advance_days(state, 1)
	check(state.guild_jobs[late_job.id].phase == "expired", "deadline expiry uses MD thirty-day guild calendar")
	guild = _enter(state, 6).session
	check(guild.settle_job(late_job.id).trade_lost == 200 and state.guild_jobs[late_job.id].stage == "expired", "overdue job applies trade fame penalty and closes")
	check(not guild.settle_job(late_job.id).ok and state.fame.trade == 800, "cannot double-settle expired job")
	Router.leave(state)

	state = _world(29, 16, "otto")
	state.fame.piracy = 1000
	accepted = _job_of_kind(state, "hunt")
	guild = Router.resume(state).session
	var cancelled := guild.settle_job(accepted.job.id, true)
	check(cancelled.ok and cancelled.piracy_lost == 100 and state.guild_jobs[accepted.job.id].stage == "cancelled", "voluntary breach applies distinct penalty")
