extends SceneTree

const Game := preload("res://joao_opening.gd")
const State := preload("res://uw2_core/world_state.gd")
const NewGame := preload("res://uw2_core/new_game.gd")
const Bridge := preload("res://uw2_core/runtime_bridge.gd")
const Router := preload("res://uw2_core/facilities/facility_router.gd")
const Palace := preload("res://uw2_core/facilities/guild_palace_session.gd")
const Economy := preload("res://uw2_core/economy_service.gd")
const Commands := preload("res://uw2_core/sea/sea_commands.gd")
const Negotiation := preload("res://uw2_core/sea/fleet_negotiation.gd")
const Settlement := preload("res://uw2_core/combat/battle_settlement.gd")
const Court := preload("res://court.gd")

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, detail: String) -> bool:
	if not ok:
		failures += 1
		push_error(detail)
	return ok


func run() -> void:
	var game := Game.new()
	game.start_east("urano")
	game.generate_new_treasure_layout(821)
	game._departed = true
	game.east.step = 6
	game.east.choices = "0".repeat(6)
	game.location = "sea"
	game.seville_tick = 20
	game.merchant_realm.state.departure = 27
	var bridge := Bridge.new()
	var state := bridge.sync_from_legacy(game)
	check(state.nation_id == Court.STATELESS and state.fleet_flag() == Court.STATELESS and state.stateless()
		and state.flags.fleet_home_port == -1 and state.flags.japan_warrant, "exile bridge distinguishes the stateless flag and warrant")
	check(state.relations.size() == 9 and state.nations.size() == 9 and state.ports["0"].shares.size() == 9,
		"no new political array entries")
	var saved := State.new()
	if check(saved.from_dict(JSON.parse_string(JSON.stringify(state.to_dict()))), "independent exile snapshot restores"):
		check(saved.stateless() and saved.flags.japan_warrant and saved.officers[saved.admiral_id()].nation == Court.STATELESS,
			"the same snapshot preserves nationality, warrant and admiral affiliation")
	var political := state.relations.duplicate(true)
	for nation: int in Court.COUNTRY_IDS:
		check(Commands.fleet_attitude(state, {"nation":nation}) == "neutral", "neutral contact %d" % nation)
	check(Commands.fleet_attitude(state, {"nation":State.NEUTRAL}) == "pirate", "hostile pirate fleet retains its identity")
	check(Negotiation._anger_fleet(state, Court.JAPAN, 8) == 50, "stateless tribute does not rate another country")
	var battle := {"reason":"enemy_withdrew"}
	Settlement._award_reputation(state, Court.JAPAN, {"captain":{"combat_level":10}}, Vector3i.ZERO, battle)
	check(battle.diplomacy.flag == Court.STATELESS and battle.diplomacy.relation == 50 and battle.piracy_fame == 300
		and state.relations == political, "battle grants ordinary fame without simulating a national conflict")
	check(bridge.sync_back_to_legacy(game, state), "stateless sea and battle state can be committed")
	var legacy_saved := Game.new()
	check(legacy_saved.restore(JSON.parse_string(JSON.stringify(game.to_save()))) and legacy_saved.stateless(),
		"legacy save/reload keeps the same exile")
	test_royal_and_investment(bridge.sync_from_legacy(game))
	test_standing()
	test_bridge_naturalization()
	print("STATELESS CORE QA failures=", failures)
	quit(int(failures > 0))


func test_royal_and_investment(state: State) -> void:
	var politics := state.relations.duplicate(true)
	state.port_id = 98
	var sakai := Router.try_enter(state, 98, 5, 1)
	check(not sakai.ok and sakai.code == "japan_warrant", "Japanese court refuses during the warrant")
	var guild := Router.try_enter(state, 98, 6, 1)
	check(guild.ok and not guild.session.request_nationality().ok, "Japanese guild stays open but cannot issue papers")
	state.facility_visit = null
	state.port_id = 1
	state.cash = 250000
	var office := Router.try_enter(state, 1, 5, 1)
	if check(office.ok, "foreign palace admits an unranked exile"):
		var desk: Palace = office.session
		check(not desk.palace_status().home_court and not desk.palace_status().invited, "no royal entitlement")
		check(desk.request_audience().ok and not desk.accept_commission().ok, "audience offers no national commission")
		check(not desk.request_permit("privateer").ok, "royal affiliation is required for privateering")
		check(desk.donate(1000).ok and state.relations == politics, "donation affects personal standing only")
		check(desk.request_nationality().ok and desk.change_nationality(false).ok and state.stateless(),
			"cancelled naturalization writes no allegiance")
	state.facility_visit = null
	state.port_id = 136
	var asian_office := Router.try_enter(state, 136, 5, 1)
	if check(asian_office.ok, "Ming court has its own gate"):
		var desk: Palace = asian_office.session
		var copy := State.new()
		check(copy.from_dict(state.to_dict()), "Ming palace visit survives a world snapshot")
		check(desk.request_nationality().ok and desk.change_nationality(false).ok, "Ming offers naturalization")
	state.facility_visit = null
	state.port_id = 3
	if check(Router.try_enter(state, 3, 0, 1).ok, "ordinary facilities admit exiles"):
		var port: Dictionary = state.ports["3"]
		var shares: Array = port.shares.duplicate()
		var owner: int = port.owner
		var before: int = port.commerce
		check(Economy.invest(state, 3, "commerce", 10000).ok and port.shares == shares, "investment buys no national share")
		Economy.settle_month(state)
		check(port.commerce > before and port.shares == shares and port.owner == owner, "investment improves port development only")


func test_standing() -> void:
	for before: int in [29, 30, 90]:
		var state := NewGame.create("joao", 781)
		var politics := state.relations.duplicate(true)
		state.port_id = 1
		state.rank = 2
		state.inventory.assign([29, 35])
		state.nations[0].standing = before
		state.nations[1].standing = 95
		var office := Router.try_enter(state, 1, 5, 1)
		if not check(office.ok, "foreign court fixture"):
			continue
		var desk: Palace = office.session
		check(desk.request_nationality().ok and desk.change_nationality(true).ok, "nationality confirmation")
		check(state.nations[0].standing == (before - 30 if before >= 30 else before)
			and state.nations[1].standing == 105 and state.relations == politics, "old/new personal standings, no international change")
		check(state.nation_id == 1 and state.fleet_flag() == 1 and state.rank == 2 and state.inventory == [29, 35]
			and state.flags.fleet_home_port == 1 and state.officers[state.admiral_id()].nation == 1, "allegiance, flag and home change without forfeiture")


func test_bridge_naturalization() -> void:
	var game := Game.new()
	game.start_east("urano")
	game.generate_new_treasure_layout(821)
	game._departed = true
	game.east.step = 6
	game.east.choices = "000000"
	game.location = "seville"
	game.seville_tick = 20
	game.inventory.assign([Game.Outfitter.permit(Court.JAPAN, true).name])
	game.diplomacy._standing[Court.JAPAN] = 86
	game.diplomacy._standing[1] = 97
	if not check(game.act("door_5"), "live foreign palace visit for bridge"):
		return
	var bridge := Bridge.new()
	var state := bridge.sync_from_legacy(game)
	if not check(state.stateless() and state.at_facility(1, 5), "live visit projected with full exile state"):
		return
	var desk := Palace.new(state)
	if not check(desk.request_nationality().ok and desk.change_nationality(true).ok
			and bridge.sync_back_to_legacy(game, state), "core-confirmed naturalization commits once to live affair"):
		return
	var next := bridge.sync_from_legacy(game)
	check(game.country_id == 1 and not game.stateless() and game.japan_warrant()
		and next.nation_id == 1 and next.flags.fleet_home_port == 1 and next.flags.japan_warrant, "reprojected allegiance, home and continuing warrant")
	check(game.diplomacy.standing(1) == 107 and game.diplomacy.standing(Court.JAPAN) == 86
		and game.inventory == [Game.Outfitter.permit(Court.JAPAN, true).name],
		"bridge preserves permits and charges neither an extra relationship bonus nor a former-country penalty")
	var restored := Game.new()
	check(restored.restore(JSON.parse_string(JSON.stringify(game.to_save()))) and restored.country_id == 1
		and restored.japan_warrant(), "legacy save/reload keeps new allegiance and old warrant")
