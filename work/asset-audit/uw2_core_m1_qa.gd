extends SceneTree

const State := preload("res://uw2_core/world_state.gd")
const NewGame := preload("res://uw2_core/new_game.gd")
const Clock := preload("res://uw2_core/world_clock.gd")
const Economy := preload("res://uw2_core/economy_service.gd")
const Fleet := preload("res://uw2_core/fleet_service.gd")
const AI := preload("res://uw2_core/fleet_ai.gd")
const Gamble := preload("res://uw2_core/tavern_gamble.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const ROUTES := preload("res://data/md_fleet_routes.json")

var passed := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_openings()
	_check_clock()
	_check_month_and_bank()
	_check_trade()
	_check_fleet()
	_check_recruitment()
	_check_ai()
	_check_tavern()
	_check_cold_read()
	print("PASSED ASSERTIONS: %d" % passed)
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failures += 1
		printerr("FAIL %s" % label)


func _place_in_port(state: State, port_id: int) -> void:
	state.port_id = port_id
	state.position = Catalog.plain(Catalog.HARBORS.data[port_id].berth)


func _check_openings() -> void:
	var starts := {
		"joao": [0, 0, 20, 69, 0, 0, "赫尔墨斯二号"],
		"catalina": [1, 0, 120, 72, 0, 0, "反叛号"],
		"otto": [29, 300, 20, 75, 0, 1, "辛普尔顿号"],
		"ernst": [33, 5000, 20, 77, 0, 0, "墨卡托号"],
		"pietro": [8, 0, 20, 76, -1000, 0, "猎鹰号"],
		"ali": [2, 4000, 0, 78, 0, 0, "萨瓦尼号"],
	}
	check(NewGame.create("bad-captain") == null, "unknown captain rejected")
	check(ROUTES.data.nodes.size() == 727 and ROUTES.data.rows.size() == 727 and ROUTES.data.directions.size() == 116, "packed route graph")
	check(Catalog.HARBORS.data.size() == 130 and Catalog.OUTFITTER.data.items.size() == 100, "harbor and inventory catalogs")
	for key: String in starts:
		var state := NewGame.create(key, 73)
		var expected: Array = starts[key]
		check(state != null and state is RefCounted, key + " creates a RefCounted world")
		if state == null:
			continue
		check(state.captain_id == key and state.port_id == expected[0] and Clock.calendar_date(state) == Vector3i(1522, 5, 17), key + " starting port and date")
		check(Clock.clock_text(state) == "08:00" and state.cash == expected[1] and state.bank_balance == expected[4] and state.rank == expected[5], key + " opening time, cash, bank and rank")
		var flagship := state.vessel(state.flagship_id)
		check(flagship.name == expected[6] and flagship.crew == expected[2] and state.ships.size() == 1, key + " first flagship and complement")
		var vice: Dictionary = state.officers["md_crew_%03d" % int(expected[3])]
		check(vice.role == "vice" and vice.loyalty == 100 and vice.vessel_id == flagship.id, key + " starting companion")
		check(state.ports.size() == 100 and state.ports["0"].commerce == 780 and state.ports["0"].industry == 770, key + " 100 economies and Lisbon baseline")
		check(state.nations.size() == 6 and state.relations[0][1] == 85 and state.nations[0].owned_ports == 18, key + " six nations and diplomacy")
		check(state.officers.size() == 120 and state.officers["md_crew_079"].stats["统率力"] == 80 and state.officers["md_crew_074"].name == "埃德蒙德·吉尔伯特", key + " merged officer catalog")
		check(state.hosts.size() == 30 and state.hosts["md_host_00"].name != state.hosts["md_host_01"].name and state.hosts["md_host_00"].port == state.hosts["md_host_01"].port, key + " thirty hosts with independent IDs")
		check(state.discoveries.known_ports == Catalog.plain(Catalog.DISCOVERIES.data[key].ports) and state.discoveries.villages.size() == 98, key + " discoveries and villages")
		check(state.ai_fleets.size() == 70 and _initial_ai_matches(state), key + " 70 fleet slots with correct 63 active starts")
		var copy := State.new()
		check(copy.from_dict(state.to_dict()) and copy.to_dict() == state.to_dict(), key + " complete opening round trip")
	var models_ok := Catalog.SHIPYARD.data.models.size() == 25 and Catalog.ENCOUNTER_SHIPS.data.profiles.size() == 16
	for model: Dictionary in Catalog.SHIPYARD.data.models:
		models_ok = models_ok and Fleet.ship_model(model.id).minimum_crew == int(model.minimum_crew)
	check(models_ok, "25 native hulls and 16 encounter profiles")
	var catalina := NewGame.create("catalina")
	check(catalina.ships[0].cargo == {"31": 10} and catalina.ships[0].guns == 50 and catalina.ships[0].supplies.ammo == 500, "Catalina's captured stores and battery")
	var otto := NewGame.create("otto")
	check(otto.inventory == [1, 16, 32], "Otto's commission equipment and permit")
	var salt := Economy.market_definition(0, 16)
	check(salt.opening_buy == 45 and salt.opening_sell == 19 and salt.minimum_commerce == 100 and salt.specialty, "static market reference and development threshold")


func _initial_ai_matches(state: State) -> bool:
	var assigned := {}
	for row: Dictionary in Catalog.COMMANDERS.data:
		var id := "md-%02d" % int(row.fleet)
		var fleet: Dictionary = state.ai_fleets[id]
		if fleet.position != Catalog.plain(row.position) or fleet.mode != "at_sea" or not fleet.encounterable or fleet.home_port != int(row.home):
			return false
		if fleet.treasury != int(row.treasury) or fleet.commander_id != "md_crew_%03d" % int(row.record):
			return false
		var models: Array = Catalog.ENCOUNTER_SHIPS.data.fleets[str(int(row.fleet))]
		if fleet.ships.size() != models.size():
			return false
		for index in models.size():
			if fleet.ships[index].model_id != models[index]:
				return false
		assigned[id] = true
	for id: String in state.ai_fleets:
		if not assigned.has(id) and (state.ai_fleets[id].mode != "reserved" or state.ai_fleets[id].encounterable):
			return false
	return assigned.size() == 63 and state.ai_fleets["md-05"].target_port == 5


func _check_clock() -> void:
	var state := NewGame.create("joao", 12)
	state.tick = 7
	var before := state.to_dict()
	var refused := Clock.begin_facility_visit(state, 0, 8)
	check(not refused.ok and refused.code == "closed" and refused.ticks == 0 and state.to_dict() == before, "03:30 bank refusal leaves clock and RNG untouched")
	check(Clock.begin_facility_visit(state, 0, 11).code == "missing_door", "Lisbon has no fortune-teller door")
	check(Clock.begin_facility_visit(state, 0, 4, 0).code == "invalid_cost", "forced zero cannot enter")
	state.tick = 8
	for cost in range(1, 4):
		var entry_tick := state.tick
		var entered := Clock.begin_facility_visit(state, 0, 8, cost)
		check(entered.ok and entered.ticks == 0 and state.tick == entry_tick and state.facility_visit.entry_tick == entry_tick, "%d-tick visit freezes at entry" % cost)
		check(entered.visit.return_cell == [22, 19] and not Clock.advance_ticks(state, 1).ok, "return anchor and frozen clock")
		var exited := Clock.commit_facility_visit(state, entered.visit.visit_id)
		check(exited.ok and exited.ticks == cost and state.tick == entry_tick + cost, "%d-tick visit charges once" % cost)
		check(not Clock.commit_facility_visit(state, entered.visit.visit_id).ok and state.tick == entry_tick + cost, "duplicate exit no charge")
	var old_id := state.visit_sequence
	Clock.begin_facility_visit(state, 0, 4)
	check(Clock.commit_facility_visit(state, old_id).code == "stale_visit" and state.has_active_visit(), "stale exit cannot close the new visit")
	Clock.commit_facility_visit(state)
	state.tick = 47
	Clock.begin_facility_visit(state, 0, 4, 3)
	var late_exit := Clock.commit_facility_visit(state)
	check(late_exit.day_end.ok and state.tick == 0 and state.elapsed_days == 1, "visit overflow resets to 00:00 after a single day closure")
	state.tick = 46
	Clock.begin_facility_visit(state, 0, 4, 3)
	var slept := Clock.sleep_at_inn(state)
	check(slept.ok and slept.visit.exit_mode == "sleep" and slept.ticks == 0 and state.tick == 16 and state.elapsed_days == 2, "inn removes the visit charge and wakes at 08:00")
	Clock.begin_facility_visit(state, 0, 4, 2)
	check(Clock.sleep_at_inn(state, 22).ok and state.tick == 44 and state.elapsed_days == 3, "inn wakes at selected whole hour")
	check(not Clock.sleep_at_inn(state).ok and state.elapsed_days == 3, "duplicate sleep has no effect")
	state.tick = 47
	check(Clock.advance_ticks(state, 3).days_crossed == 1 and state.tick == 2, "ordinary elapsed sea ticks preserve the remainder")
	check(Clock.days_in_month(1524, 2) == 28 and Clock.days_in_month(1600, 2) == 28 and Clock.days_in_month(1700, 2) == 29, "MD unusual century leap rule")
	check(Clock.date_after(14) == Vector3i(1522, 5, 31) and Clock.date_after(15) == Vector3i(1522, 6, 1), "May calendar rollover")
	_place_in_port(state, 1)
	state.tick = 31
	check(Clock.begin_facility_visit(state, 1, 11).code == "closed", "Seville fortune-teller closed at 15:30")
	state.tick = 32
	check(Clock.begin_facility_visit(state, 1, 11, 1).ok, "Seville fortune-teller opens at 16:00")
	Clock.commit_facility_visit(state)
	for tick in [3, 4, 5, 6, 15, 16, 39, 40]:
		state.tick = tick
		var visit := Clock.begin_facility_visit(state, 1, 9, 1)
		check(visit.ok == (tick in [4, 5, 16, 39]), "item shop half-open hours at tick %d" % tick)
		if visit.ok:
			Clock.commit_facility_visit(state)


func _check_month_and_bank() -> void:
	var state := NewGame.create("joao", 25)
	state.cash = 100_000
	check(not Economy.bank_transaction(state, "deposit", 1000).ok, "bank command requires the accepted visit")
	Clock.begin_facility_visit(state, 0, 8, 1)
	check(Economy.bank_transaction(state, "deposit", 1000).ok and state.bank_balance == 1000 and state.cash == 99_000, "actual deposit")
	check(Economy.bank_transaction(state, "withdraw", 1000).ok and state.bank_balance == 0 and state.cash == 100_000, "actual withdrawal")
	check(Economy.bank_transaction(state, "borrow", 1000).ok and state.bank_balance == -1000 and state.cash == 101_000, "rank-zero initial loan")
	check(not Economy.bank_transaction(state, "borrow", 1).ok and not Economy.bank_transaction(state, "deposit", 1000).ok, "bank debt and credit restrictions")
	check(Economy.bank_transaction(state, "repay", 100).ok and state.bank_balance == -900 and state.bank_counter_encoding and Economy.bank_limit(state, "borrow") == 0, "signed exact hundred at counter keeps the lower quotient")
	check(Economy.bank_transaction(state, "repay", 900).ok and state.bank_balance == 0 and state.cash == 100_000, "actual repayment")
	check(Economy.bank_transaction(state, "deposit", 1000).ok, "positive interest fixture")
	Clock.commit_facility_visit(state)
	Clock.begin_facility_visit(state, 0, 1, 1)
	check(Clock.schedule_investigation(state, "md_host_00", {"kind": "officer", "id": "md_crew_085"}, 15), "tavern investigation scheduled")
	check(not Clock.schedule_investigation(state, "md_host_00", {"kind": "duplicate"}, 1), "duplicate investigation rejected")
	Clock.commit_facility_visit(state)
	check(Clock.advance_days(state, 14).ok and Clock.calendar_date(state) == Vector3i(1522, 5, 31), "wait to end of May")
	check(state.hosts["md_host_00"].investigation.days_left == 1 and state.hosts["md_host_01"].investigation.status == "unassigned", "independent host countdown")
	check(Clock.start_guild_deadline(state, "letter") and state.guild_jobs.letter.days_left == 30, "MD thirty-day guild term")
	var guild_start := Clock.guild_day(state)
	_place_in_port(state, 3)
	Clock.begin_facility_visit(state, 3, 2, 1)
	var industry := Economy.invest(state, 3, "industry", 900)
	check(industry.ok and state.ports["3"].industry == 540 and state.ports["3"].industry_pending == 900, "industry investment pending")
	Clock.commit_facility_visit(state)
	_place_in_port(state, 7)
	Clock.begin_facility_visit(state, 7, 0, 1)
	var investment := Economy.invest(state, 7, "commerce", 26_250)
	check(investment.ok and investment.shares[0] == 75 and investment.pending_owner == 0, "exactly 75 percent support")
	check(state.ports["7"].owner == 6 and state.ports["7"].commerce == 350, "ownership and commerce await month close")
	var prior_power: int = state.nations[0].power
	state.ports["7"].price_indices[0] = 144
	Clock.commit_facility_visit(state)
	state.tick = 46
	Clock.begin_facility_visit(state, 7, 4, 3)

	var debt := State.new()
	check(debt.from_dict(state.to_dict()), "clone pending visit for signed interest")
	debt.bank_balance = -1000
	var sleep := Clock.sleep_at_inn(state)
	var debt_sleep := Clock.sleep_at_inn(debt)
	check(sleep.ok and Clock.calendar_date(state) == Vector3i(1522, 6, 1) and state.tick == 16 and state.bank_balance == 1030, "monthly interest +1000 to +1030")
	check(debt_sleep.ok and debt.bank_balance == -1100, "monthly interest -1000 to -1100")
	check(state.ports["3"].industry == 543 and state.ports["3"].industry_pending == 0, "month converts 900 industrial investment to 3 points")
	check(state.ports["7"].commerce == 437 and state.ports["7"].commerce_pending == 0, "month floors 26250 / 300 to 87")
	check(state.ports["7"].owner == 0 and state.nations[0].power > prior_power and state.nations[0].standing == 105, "month transfers port and recalculates power and standing")
	check(state.fame.trade == 727 and state.ports["7"].price_indices[0] in range(139, 144), "alliance fame and price reversion")
	check(state.guild_jobs.letter.days_left == 30 and Clock.guild_day(state) == guild_start, "May 31 and June 1 share the MD guild ordinal")
	check(state.hosts["md_host_00"].investigation.status == "ready" and sleep.day_end.ready_investigations == ["md_host_00"], "one ready event after the final investigation day")
	check(Clock.run_month_end(state).is_empty() and state.bank_balance == 1030, "month can close only once")
	_place_in_port(state, 0)
	Clock.begin_facility_visit(state, 0, 1, 1)
	check(Clock.claim_investigation(state, "md_host_00").id == "md_crew_085" and Clock.claim_investigation(state, "md_host_00").is_empty(), "ready investigation claimed once")
	Clock.commit_facility_visit(state)
	Clock.advance_days(state, 31)
	check(state.guild_jobs.letter.phase == "expired" and state.guild_jobs.letter.days_left == 0, "guild deadline expires by the MD clock")

	var capped := NewGame.create("otto")
	capped.bank_balance = State.BANK_CAP - 10
	Clock.advance_days(capped, 15)
	check(capped.bank_balance == State.BANK_CAP, "interest respects the positive bank cap")
	var capped_debt := NewGame.create("otto")
	capped_debt.bank_balance = -State.BANK_CAP
	Clock.advance_days(capped_debt, 15)
	check(capped_debt.bank_balance == -State.BANK_CAP, "interest respects the negative bank cap")
	var normalized_debt := NewGame.create("joao")
	normalized_debt.bank_balance = -819
	normalized_debt.bank_counter_encoding = true
	Clock.advance_days(normalized_debt, 15)
	Clock.begin_facility_visit(normalized_debt, 0, 8, 1)
	check(normalized_debt.bank_balance == -900 and not normalized_debt.bank_counter_encoding and Economy.bank_limit(normalized_debt, "borrow") == 100, "month close normalizes the signed quotient")


func _check_trade() -> void:
	var state := NewGame.create("joao", 4)
	state.cash = 50_000
	Clock.begin_facility_visit(state, 0, 0, 2)
	check(Economy.unit_price(state, 0, 16, true) == 45 and Economy.unit_price(state, 0, 16, false) == 19, "Lisbon salt live buy and specialty sell price")
	state.inventory.append(35)
	check(Economy.unit_price(state, 0, 16, true) == 38, "trade permit waives buy tax")
	state.inventory.clear()
	var unauthorized := Economy.buy(state, 1, 16, 1)
	check(not unauthorized.ok and unauthorized.code == "market_required", "cannot trade at a different port")
	var purchase := Economy.buy(state, 0, 16, 10)
	check(purchase.ok and purchase.paid == 450 and state.ships[0].cargo == {"16": 10} and state.cash == 49_550, "native purchase and exact cash debit")
	var before := state.to_dict()
	var too_many := Economy.buy(state, 0, 44, 1000)
	check(not too_many.ok and too_many.units > 0 and state.to_dict() == before, "partial capacity quote leaves cash, cargo and rates unchanged")
	check(Fleet.assign_officer(state, "md_crew_070", "accountant"), "assign accountant for haggling")
	var deal := Economy.haggle(state, 0, 44, true)
	check(deal.ok and deal.officer_id == "md_crew_070" and deal.adjustment == -10 and deal.price == 130, "negotiated discount uses the accountant")
	check(Economy.haggle(state, 0, 44, true).code == "already_negotiated", "no free reroll in the same visit")
	var rate_before: int = state.ports["0"].price_indices[9]
	var cash_before := state.cash
	var weapon_trade := Economy.buy(state, 0, 44, 30)
	check(weapon_trade.ok and weapon_trade.paid == 3900 and state.cash == cash_before - 3900 and state.ports["0"].price_indices[9] > rate_before, "negotiated bulk trade moves live price indices")
	var sale := Economy.sell(state, 0, 44, 5)
	check(sale.ok and sale.paid == sale.gross and state.ships[0].cargo["44"] == 25, "individual sale")
	var escort := Fleet.make_ship("qa-escort", "barcha", {"crew": 5})
	state.ships.append(escort)
	check(Economy.buy(state, 0, 11, 3, escort.id).ok and escort.cargo["11"] == 3, "selected-vessel load")
	before = state.to_dict()
	var preview := Economy.quote_sell_all(state, 0)
	check(preview.ok and preview.units == 38 and preview.items.size() == 3 and state.to_dict() == before, "bulk preview is a side-effect-free order across holds")
	var sold := Economy.sell_all_cargo(state, 0)
	check(sold.ok and sold.paid == preview.paid and state.ships[0].cargo.is_empty() and escort.cargo.is_empty(), "bulk sale commits quoted lots as one action")
	check(state.cash == preview.cash_after and state.ports["0"].price_indices == preview.rates_after, "bulk cash and prices match preview")
	check(Economy.sell_all_cargo(state, 0).code == "empty_hold", "empty bulk sale cannot repeat payment")
	Clock.commit_facility_visit(state)
	check(Economy.unit_price(state, 0, 44, true) > 130, "discount ends when leaving the counter")

	var markup := NewGame.create("joao", 4)
	markup.cash = 15_000
	Clock.begin_facility_visit(markup, 0, 0, 1)
	check(Economy.buy(markup, 0, 44, 5).ok, "markup stock")
	var price := Economy.unit_price(markup, 0, 44, false)
	var higher := Economy.haggle(markup, 0, 44, false)
	check(higher.ok and higher.price > price and higher.adjustment == 10, "sale markup")
	var resumed := State.new()
	check(resumed.from_dict(markup.to_dict()) and Economy.unit_price(resumed, 0, 44, false) == higher.price and Economy.haggle(resumed, 0, 44, false).code == "already_negotiated", "market visit persists negotiated prices and spent attempt")
	markup.cash = State.CASH_CAP - 1
	var capped_sale := Economy.sell_all_cargo(markup, 0)
	check(capped_sale.ok and capped_sale.gross > 1 and capped_sale.paid == 1 and markup.ships[0].cargo.is_empty(), "cash cap credits the allowed amount and unloads all sold lots")
	var rejected := NewGame.create("joao", 0)
	Clock.begin_facility_visit(rejected, 0, 0, 1)
	check(Economy.haggle(rejected, 0, 44, true).code == "declined" and Economy.unit_price(rejected, 0, 44, true) == 145, "merchant refusal preserves asking price")

	var full := NewGame.create("joao")
	full.cash = 10_000
	Clock.begin_facility_visit(full, 0, 0, 1)
	for id in [11, 12, 14, 15, 16]:
		check(Economy.buy(full, 0, id, 1).ok, "fills manifest slot %d" % id)
	check(not Economy.buy(full, 0, 11, 1).ok and full.ships[0].cargo["11"] == 1, "native five-lot selector refuses top-up at capacity")


func _check_fleet() -> void:
	var state := NewGame.create("joao", 126)
	state.cash = 60_000
	check(Fleet.departure_readiness(state).ok, "starter has crew and navigation watch")
	Clock.begin_facility_visit(state, 0, 2, 1)
	check("barcha" in Fleet.construction_models(state, 0), "shipyard model availability")
	var contract := Fleet.order_ship(state, 0, "barcha", "teak", "海鸥")
	check(contract.ok and contract.order.price == 960 and contract.order.days_left == 25 and state.cash == 59_040, "native construction price and industrial duration")
	check(Fleet.order_ship(state, 0, "barcha").code == "order_pending" and not Fleet.collect_ship(state, 0).ok, "one pending order per port, early pickup denied")
	Clock.commit_facility_visit(state)
	Clock.advance_days(state, 24)
	check(state.ship_orders["0"].days_left == 1, "workshop countdown one day before delivery")
	var day := Clock.run_day_end(state)
	check(day.finished_orders == [0] and state.ship_orders["0"].days_left == 0, "delivery surfaces once at daily boundary")
	state.tick = 8
	Clock.begin_facility_visit(state, 0, 2, 1)
	var collected := Fleet.collect_ship(state, 0)
	check(collected.ok and collected.ship.name == "海鸥" and collected.ship.crew == 0 and state.ships.size() == 2, "collect completed ship with empty complement")
	check(not Fleet.collect_ship(state, 0).ok and not state.ship_orders.has("0"), "single pickup")
	check(Fleet.used_offer(state, 0, 0).id == "brigantine", "verified Lisbon opening stock")
	var used := Fleet.buy_used_ship(state, 0, 0)
	check(used.ok and used.ship.hull < Fleet.ship_model(used.ship.model_id).duration and Fleet.used_offer(state, 0, 0).is_empty(), "second-hand vessel with native condition and single lot consumption")
	check(not Fleet.buy_used_ship(state, 0, 0).ok, "used lot cannot be repurchased")
	var flagship := state.vessel(state.flagship_id)
	var layout := Fleet.refit(state, 0, flagship.id, "layout", 25, 8)
	check(layout.ok and flagship.hold == 87 and flagship.crew_max == 25 and flagship.gunports == 8 and flagship.crew == 20, "conserved layout with revised cargo volume")
	check(not Fleet.refit(state, 0, flagship.id, "layout", 10, 8).ok and flagship.crew == 20, "refit cannot silently remove existing sailors")
	check(Fleet.refit(state, 0, flagship.id, "arm", 8, 0, "demi_cannon").price == 640 and flagship.guns == 8, "native gun price and installed battery")
	check(Fleet.refit(state, 0, flagship.id, "figurehead", 1).price == 2000 and flagship.figurehead == 1, "priced figurehead installation")
	check(Fleet.refit(state, 0, flagship.id, "rig", 0, 0, "square").ok and flagship.rig == "square", "sail rig refit")
	flagship.hull -= 3
	flagship.rudder_wear = 4
	check(Fleet.refit(state, 0, flagship.id, "repair").price == 80 and flagship.hull == flagship.hull_max and flagship.rudder_wear == 0, "repair includes rudder wear")
	var escort_id: String = collected.ship.id
	check(Fleet.departure_readiness(state).code == "minimum_crew" and Fleet.transfer_sailors(state, flagship.id, escort_id, 5), "minimum crew checked and transfer conserves sailors")
	check(not Fleet.set_crew_watch(state, flagship.id, 50, 50, 1), "crew allocation rejects non-conserving ratios")
	check(Fleet.set_crew_watch(state, flagship.id, 0, 50, 50) and Fleet.departure_readiness(state).code == "no_navigation_watch", "departure needs assigned navigation sailors")
	check(Fleet.set_crew_watch(state, flagship.id, 60, 20, 20), "valid watch allocation")
	var allocation := Fleet.crew_allocation(state, flagship.id)
	check(allocation.navigation == 9 and allocation.lookout == 3 and allocation.battle == 3, "allocation conserves whole sailors")
	check(Fleet.set_crew_watch(state, escort_id, 50, 50, 0) and Fleet.crew_allocation(state, escort_id) == {"navigation": 2, "lookout": 3, "battle": 0}, "rounding keeps the zero-percent watch empty")
	check(Fleet.sell_ship(state, 0, used.ship.id).ok and state.ships.size() == 2, "sell second-hand escort")
	check(Fleet.sell_ship(state, 0, flagship.id).code == "loaded_ship", "loaded sale requires explicit confirmation")
	check(Fleet.sell_ship(state, 0, flagship.id, true).code == "successor_required", "flagship sale requires an explicit successor")
	check(Fleet.sell_ship(state, 0, flagship.id, true, escort_id).ok and state.flagship_id == escort_id and state.officers[state.admiral_id()].vessel_id == escort_id, "sale transfers flagship and its admiral to successor")
	check(Fleet.departure_readiness(state).ok, "successor has working watch and minimum crew")


func _check_recruitment() -> void:
	var state := NewGame.create("joao", 27)
	var officer_id := "md_crew_085"
	state.cash = 1000
	check(Fleet.recruit_officer(state, officer_id).outcome == "unavailable", "outside-facility recruitment refusal")
	Clock.begin_facility_visit(state, 0, 4, 1)
	var declined := Fleet.recruit_officer(state, officer_id)
	check(not declined.ok and declined.outcome == "experience" and declined.speaker == "米格尔·雷亚尔" and not declined.message.is_empty(), "recruitment refusal has speaker and dialogue")
	var admiral: Dictionary = state.officers[state.admiral_id()]
	admiral.stats["航海等级"] = 20
	admiral.stats["战斗等级"] = 10
	state.cash = 0
	check(Fleet.recruit_officer(state, officer_id).outcome == "funds", "salary affordability checked before recruitment")
	state.cash = 1000
	var offer := Fleet.quote_recruit(state, officer_id)
	var hired := Fleet.recruit_officer(state, officer_id)
	check(offer.ok and offer.outcome == "offered" and hired.ok and hired.outcome == "joined" and hired.wage == 40 and state.cash == 1000, "realtime quote and success dialogue, wage due at month-end")
	check(Fleet.recruit_officer(state, officer_id).outcome == "already_joined", "recruitment is single-owner")
	check(Fleet.recruit_officer(state, "md_crew_096").ok, "second officer joins from the inn")
	Clock.commit_facility_visit(state)
	var escort := Fleet.make_ship("qa-posts", "barcha")
	state.ships.append(escort)
	check(Fleet.assign_officer(state, officer_id, "captain", escort.id), "appoint escort captain")
	check(Fleet.assign_officer(state, "md_crew_070", "accountant"), "appoint accountant")
	check(Fleet.assign_officer(state, "md_crew_096", "surveyor"), "appoint surveyor")
	check(Fleet.assign_officer(state, "md_crew_069", "vice") and not Fleet.assign_officer(state, officer_id, "captain", state.flagship_id), "appoint vice, keep captain post on escort")
	var information := Fleet.officer_snapshot(state)
	check(information.roster.size() == 5 and information.people.size() == 120 and information.ships[0].posts.surveyor == "md_crew_096", "officer intelligence exports all identities, positions and postings")
	check(Fleet.assign_officer(state, officer_id, "vice") and state.officers["md_crew_069"].role == "reserve", "one assignment per officer and displaced officer returns to reserve")
	check(Fleet.assign_officer(state, officer_id, "reserve") and state.officers[officer_id].vessel_id.is_empty(), "explicit reserve assignment")
	information.people[0].stats.clear()
	check(not state.officers[state.admiral_id()].stats.is_empty(), "officer export is detached")
	Clock.advance_days(state, 15)
	check(state.last_payroll.due == 60 and state.last_payroll.paid == 60 and state.cash == 940, "monthly salary totals and debit")

	var tavern := NewGame.create("joao")
	var visitor: Dictionary
	for person: Dictionary in tavern.officers.values():
		if person.role == "candidate" and person.facility == 1 and not Catalog.door_approach(person.port, 1).is_empty():
			visitor = person
			break
	tavern.cash = 1000
	tavern.officers[tavern.admiral_id()].stats["航海等级"] = 100
	tavern.officers[tavern.admiral_id()].stats["战斗等级"] = 100
	_place_in_port(tavern, visitor.port)
	Clock.begin_facility_visit(tavern, tavern.port_id, 1, 1)
	check(Fleet.quote_recruit(tavern, visitor.id).outcome == "affection", "tavern officer requires familiarity")
	var treated := Fleet.treat_officer(tavern, visitor.id)
	check(treated.ok and treated.paid > 0 and treated.loyalty > 0, "treat feedback includes cost and new loyalty")
	for round_index in 25:
		if visitor.loyalty > 30:
			break
		Fleet.treat_officer(tavern, visitor.id)
	check(Fleet.recruit_officer(tavern, visitor.id).ok, "tavern offer becomes valid after drinks")


func _check_ai() -> void:
	var state := NewGame.create("joao", 51)
	var origins := {}
	var moved := {}
	var docked := {}
	var departed_again := {}
	var valid := true
	for id: String in state.ai_fleets:
		origins[id] = state.ai_fleets[id].position.duplicate()
	for day in 30:
		Clock.advance_days(state, 1)
		for id: String in state.ai_fleets:
			var fleet: Dictionary = state.ai_fleets[id]
			if fleet.mode == "reserved":
				valid = valid and fleet.position == origins[id] and not fleet.encounterable
				continue
			if fleet.position != origins[id]:
				moved[id] = true
			if fleet.mode == "docked":
				docked[id] = true
				valid = valid and not fleet.encounterable and fleet.dock_days > 0 and fleet.position == Catalog.plain(Catalog.HARBORS.data[fleet.port_id].berth)
			elif docked.has(id):
				departed_again[id] = true
			valid = valid and Catalog.sea_cell(fleet.position) and fleet.route_step <= fleet.route.size()
	check(state.elapsed_days == 30 and valid, "30 consecutive days preserve bounds, cursors, berths and reserved slots")
	check(moved.size() == 63 and not docked.is_empty() and not departed_again.is_empty(), "all active fleets move and docking cycles actually run")
	var batch := NewGame.create("joao", 51)
	Clock.advance_days(batch, 30)
	check(batch.to_dict() == state.to_dict(), "batch and daily AI movement are deterministic")
	check(AI.nearby(state).is_empty(), "contacts require the player at sea")
	var sea := NewGame.create("otto", 51)
	sea.port_id = -1
	sea.position = sea.ai_fleets["md-01"].position.duplicate()
	var contacts := AI.nearby(sea, 0.0)
	check(not contacts.is_empty() and contacts[0].id == "md-01" and contacts[0].distance == 0.0, "nearby fleet enumerates the actual position")
	check(AI.interact(sea, "md-01", "hail").ok and not AI.interact(sea, "md-10", "engage").ok, "valid hail and reserved slot rejection")
	check(AI.interact(sea, "md-01", "engage").ok and not AI.interact(sea, "md-01", "engage").ok, "one pending encounter")
	check(AI.release_encounter(sea, "md-01") and not sea.ai_fleets["md-01"].encounterable, "release enforces encounter cooldown")
	Clock.advance_days(sea, 1)
	check(sea.ai_fleets["md-01"].encounterable, "cooldown expires on next day at sea")


func _check_tavern() -> void:
	var cases := [
		[0, "stand", "win", 200, 1100],
		[2, "stand", "loss", 0, 900],
		[0, "hit", "bust", 0, 900],
		[11, "stand", "push", 100, 1000],
	]
	for scenario: Array in cases:
		var state := _tavern_world(scenario[0])
		var start := Gamble.start(state, "blackjack", 100)
		check(start.ok and start.dealer.size() == 1 and state.cash == 900, "blackjack reserves stake and hides dealer hole card")
		check(Clock.commit_facility_visit(state).code == "gamble_in_progress", "pending round keeps its visit")
		var result := Gamble.hit(state) if scenario[1] == "hit" else Gamble.stand(state)
		check(result.phase == "settled" and result.outcome == scenario[2] and result.payout == scenario[3] and state.cash == scenario[4], "blackjack exact " + str(scenario[2]))
		check(not Gamble.stand(state).ok and state.cash == scenario[4] and Clock.commit_facility_visit(state).ok, "blackjack result paid only once")
	var natural := _tavern_world(30)
	var bonus := Gamble.start(natural, "blackjack", 101)
	check(bonus.outcome == "natural" and bonus.payout == 252 and natural.cash == 1151, "natural blackjack 3:2 with integer coins")
	check(Gamble.blackjack_total([0, 13, 8]) == 21 and Gamble.blackjack_total([0, 13, 9]) == 12, "soft ace scoring")

	var poker := _tavern_world(7)
	check(not Gamble.start(poker, "poker", 1001).ok and poker.cash == 1000 and poker.gamble.is_empty(), "unaffordable stake rejected atomically")
	var packet := Gamble.start(poker, "poker", 25)
	check(packet.player.size() == 5 and packet.dealer.is_empty(), "poker hides dealer hand during draw")
	var before := poker.to_dict()
	check(not Gamble.draw_poker(poker, [1, 1]).ok and poker.to_dict() == before, "duplicate discard rejected atomically")
	var hand := Gamble.draw_poker(poker, [0, 4])
	check(hand.phase == "settled" and hand.dealer.size() == 5 and poker.cash == 975 + int(hand.payout), "poker draw and payout")
	check(Gamble.poker_score([0, 1, 2, 3, 4]) == [8, 5] and Gamble.poker_score([12, 25, 38, 51, 1]) == [7, 13, 2], "wheel straight flush and quads tie rank")
	var dice := _tavern_world(14)
	check(Gamble.start(dice, "dice", 50).ok and not Gamble.start(dice, "blackjack", 50).ok, "one active tavern round")
	var thrown := Gamble.roll_dice(dice)
	var first := int(thrown.player[0]) + int(thrown.player[1])
	var second := int(thrown.dealer[0]) + int(thrown.dealer[1])
	var gross := 50 if first == second else (100 if first > second else 0)
	check(thrown.payout == gross and dice.cash == 950 + gross and Catalog.integer_row(thrown.player, 2, 1, 6), "two-dice payout matches both totals")
	Gamble.start(dice, "dice", 20)
	check(Gamble.forfeit(dice).outcome == "forfeit" and not Gamble.roll_dice(dice).ok and dice.cash == 930 + gross, "forfeit loses the existing stake once")


func _tavern_world(seed_val: int) -> State:
	var state := NewGame.create("joao", seed_val)
	state.cash = 1000
	Clock.begin_facility_visit(state, 0, 1, 1)
	return state


func _check_cold_read() -> void:
	var state := NewGame.create("catalina", 21)
	state.cash = 81_000
	state.flags["nested"] = {"values": [1, "航海", true, null, 0.5]}
	Clock.begin_facility_visit(state, 1, 2, 2)
	check(Fleet.order_ship(state, 1, "barcha").ok, "cold snapshot records a construction order")
	Clock.commit_facility_visit(state)
	Clock.start_guild_deadline(state, "parcel")
	Clock.advance_days(state, 3)
	_place_in_port(state, 0)
	state.tick = 18
	Clock.begin_facility_visit(state, 0, 1, 3)
	Clock.schedule_investigation(state, "md_host_01", {"kind": "rumor", "route": [2, 4]}, 3)
	var round_data := Gamble.start(state, "poker", 75)
	check(round_data.ok and round_data.phase == "player", "cold snapshot has a live deck and stake")
	var original := state.to_dict()
	var raw: Variant = JSON.parse_string(JSON.stringify(original, "", true, true))
	var cold := State.new()
	var restored: bool = raw is Dictionary and cold.from_dict(raw)
	check(restored and cold.to_dict() == original, "deep JSON cold read restores every field")
	if not restored:
		return
	original.flags.nested.values[0] = 999
	cold.flags.nested.values[1] = "独立副本"
	check(state.flags.nested.values == [1, "航海", true, null, 0.5], "saved data and restored data share no mutable references")
	cold.flags.nested.values[1] = "航海"
	var broken := cold.to_dict()
	broken.ships[0].watch[0] = 0
	var before := cold.to_dict()
	check(not cold.from_dict(broken) and cold.to_dict() == before, "invalid restore cannot partially overwrite live state")
	var repeated_card := cold.to_dict()
	repeated_card.gamble.deck[0] = repeated_card.gamble.player[0]
	check(not cold.from_dict(repeated_card) and cold.to_dict() == before, "invalid duplicate-card snapshot is rejected atomically")
	var first := Gamble.draw_poker(state, [0, 2])
	var resumed := Gamble.draw_poker(cold, [0, 2])
	check(first == resumed and state.to_dict() == cold.to_dict(), "cold read continues the same cards and pays identically")
	var state_exit := Clock.commit_facility_visit(state, state.visit_sequence)
	var cold_exit := Clock.commit_facility_visit(cold, cold.visit_sequence)
	check(state_exit == cold_exit and state.tick == 21 and not Clock.commit_facility_visit(cold).ok, "restored visit charges three ticks exactly once")
	Clock.advance_days(state, 29)
	Clock.advance_days(cold, 29)
	check(state.to_dict() == cold.to_dict(), "future day and month RNG streams stay identical after restore")
