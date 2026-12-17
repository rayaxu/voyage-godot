extends SceneTree

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const NewGame := preload("res://uw2_core/new_game.gd")
const Fleet := preload("res://uw2_core/fleet_service.gd")
const Router := preload("res://uw2_core/facilities/facility_router.gd")
const Negotiation := preload("res://uw2_core/sea/fleet_negotiation.gd")
const Battle := preload("res://uw2_core/combat/hex_battle_engine.gd")
const Duel := preload("res://uw2_core/combat/deck_duel_engine.gd")
const Bus := preload("res://uw2_core/story/event_bus.gd")
const CampaignState := preload("res://uw2_core/story/campaign_state.gd")
const CampaignData := preload("res://uw2_core/story/campaign_catalog.gd")
const Runner := preload("res://uw2_core/story/campaign_runner.gd")
const Directive := preload("res://uw2_core/story/scene_directive.gd")
const Story := preload("res://data/story_zh.json")
const Stages := preload("res://data/story_stages.json")
const Choreography := preload("res://data/md_choreography.json")
const Routes := preload("res://uw2_core/story/campaign_routes.json")
const Text := preload("res://story_zh.gd")
const Yard := preload("res://fleet_shipyard.gd")

const FLAG_CELL := Vector2i(6, 6)
const OPENINGS := {
	"joao": [0, "estate_exterior", "joao_lisbon_estate_exterior", 1, "red_whale_first", "joao_red_whale_first_visit"],
	"otto": [29, "palace_approach", "otto_london_palace_approach", 1, "london_tavern", "otto_london_tavern"],
	"catalina": [1, "seville_street", "catalina_seville_opening_street", 2, "seville_shipyard", "catalina_seville_shipyard"],
	"ali": [2, "istanbul_street", "ali_istanbul_opening_street", 2, "repairs", "ali_istanbul_shipyard"],
	"pietro": [8, "genoa_street", "pietro_genoa_opening_street", 3, "genoa_pier", "pietro_genoa_pier"],
	"ernst": [33, "amsterdam_street", "ernst_amsterdam_opening_street", 7, "mercator_contract", "ernst_amsterdam_mercator"],
}
const FIGHTER := {"swordsmanship": 65, "fencing": 50, "courage": 80, "navigation": 10, "stamina": 200}
const MATCHUPS := {"thrust": {"counter": 4, "block": 1, "dodge": 2},
	"swing": {"counter": 2, "block": 4, "dodge": 1}, "heavy": {"counter": 1, "block": 2, "dodge": 4}}

class QALogger extends Logger:
	var errors := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_ERROR or error_type == Logger.ERROR_TYPE_SCRIPT:
			errors += 1

var passed := 0
var failures := 0
var _save_path := "user://uw2-m4-m5-qa-%d.json" % OS.get_process_id()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var logger := QALogger.new()
	OS.add_logger(logger)
	_section("M4 hex battle and settlement", [_hex_movement, _gunnery, _escort_orders, _boarding_and_prizes,
		_fleet_encounter, _naval_duels])
	_section("M4 deck duel", [_deck_duel, _standalone_duel])
	_section("M5 event bus", [_event_bus, _gates])
	_section("M5 campaign", [_six_openings, _branch_and_cold_save, _story_combat, _route_tables])
	if logger.errors > 0:
		failures += logger.errors
		printerr("FAIL Godot logged %d engine or script errors" % logger.errors)
	OS.remove_logger(logger)
	print("PASSED ASSERTIONS: %d" % passed)
	print("FAILURES: %d" % failures)
	quit(0 if failures == 0 else 1)


func _section(label: String, cases: Array[Callable]) -> void:
	var start_passed := passed
	var start_failed := failures
	for test: Callable in cases:
		test.call()
	print("%s: %d passed, %d failed" % [label, passed - start_passed, failures - start_failed])


func check(condition: bool, label: String) -> bool:
	if condition:
		passed += 1
	else:
		failures += 1
		printerr("FAIL %s" % label)
	return condition


func _world(ammo := 33) -> State:
	var state := NewGame.create("joao", 21)
	state.ships[0] = Fleet.make_ship(state.flagship_id, "nao", {"crew": 75, "guns": 12,
		"gun_kind": "culverin", "supplies": {"ammo": ammo}})
	return state


func _foe(id: String, cell: Vector2i, profile: Dictionary = {}) -> Dictionary:
	return {"id": id, "cell": cell, "model_id": "nao", "hull": 90, "crew": 45, "guns": 0,
		"heading": 5}.merged(profile, true)


func _fight(state: State, foes: Array, options: Dictionary = {}, bus: Bus = null) -> Battle:
	var formation: Dictionary = {state.flagship_id: {"cell": FLAG_CELL, "heading": 0}}
	formation.merge(options.get("formation", {}), true)
	var setup := {"size": Vector2i(14, 14), "wind_direction": 0, "wind_force": 8, "seed": 37,
		"round_limit": 8, "enemy_duels": false}.merged(options, true)
	setup.formation = formation
	return Battle.start(state, {"ships": foes, "flagship_id": foes[0].id, "nation": 1, "gold": 731}, setup, bus)


func _hex_movement() -> void:
	var state := _world()
	var id := state.flagship_id
	var foes := [_foe("far", Vector2i(12, 11))]
	var down := _fight(state, foes)
	var up := _fight(state, foes, {"formation": {id: {"cell": FLAG_CELL, "heading": 3}}})
	if not check(down != null and up != null, "wind fixtures start"):
		return
	var origin := state.to_dict()
	var moves := [down.move(id, 0), up.move(id, 3)]
	var down_ship := down.ship(id)
	var up_ship := up.ship(id)
	var propulsion := int(down_ship.base_propulsion)
	var cost_down := 5 + int(propulsion / 100.0)
	var cost_up := 5 + int(propulsion * 4 / 100.0)
	check(cost_down < cost_up and moves[0].get("cost") == cost_down and moves[1].get("cost") == cost_up,
		"downwind and upwind charge the respective propulsion table costs")
	check(down_ship.cell == Vector2i(6, 5) and up_ship.cell == Vector2i(6, 7), "wind movement advances exactly one hex")
	check(down_ship.movement_left - up_ship.movement_left == cost_up - cost_down, "movement budget deducts the exact wind costs")
	check(down.movement_cost(id, 3, 0) == -1 and down.move(id, -1).code == "invalid_move", "invalid heading and abrupt reversal are rejected")
	var turn := down.turn(id, 1)
	check(turn.get("ok", false) and turn.get("cost") == 5 and down.ship(id).cell == down_ship.cell
		and down.ship(id).movement_left == down_ship.movement_left - 5, "turn in place also consumes wind-dependent movement")
	for point in [Vector2i(6, 6), Vector2i(7, 6)]:
		var neighbors := {}
		for direction in 6:
			var next := Battle.neighbor(point, direction)
			neighbors[next] = true
			check(Battle.hex_distance(point, next) == 1 and Battle.neighbor(next, direction + 3) == point,
				"hex direction %d is reversible from %s" % [direction, point])
		check(neighbors.size() == 6, "odd and even columns each have six distinct neighbors")
	var blocked := _fight(state, foes, {"land": [Vector2i(6, 4)]})
	if not check(blocked != null, "land fixture starts"):
		return
	var snapshot := blocked.snapshot()
	check(blocked.move_path(id, [0, 0]).code == "impassable_move" and blocked.snapshot() == snapshot,
		"invalid second step rolls back the entire path and its movement cost")
	var reachable := blocked.reachable(id)
	check(reachable.any(func(pose: Dictionary) -> bool: return pose.path == [0])
		and not reachable.any(func(pose: Dictionary) -> bool: return pose.cell == Vector2i(6, 4)),
		"reachability includes legal movement and excludes land")
	var edge := _fight(state, foes, {"formation": {id: {"cell": Vector2i(6, 0), "heading": 0}}})
	check(edge != null and edge.move(id, 0).code == "impassable_move", "map bounds reject a step off the board")
	check(_fight(state, [_foe("collision", FLAG_CELL)]) == null and _fight(state, foes, {"land": [FLAG_CELL]}) == null,
		"formation rejects ships sharing a tile or occupying land")
	check(Battle.start(state, {"ships": [3]}) == null and Battle.start(state, {"ships": [_foe("bad", Vector2i(0, 0), {"captain": []})]}) == null
		and Battle.start(state, {"ships": foes}, {"land": 1}) == null
		and Battle.start(state, {"ships": foes}, {"formation": []}) == null, "malformed encounter inputs are rejected without scripting errors")
	check(state.to_dict() == origin, "movement and invalid setup leave the world untouched")


func _gunnery() -> void:
	var state := _world(23)
	var id := state.flagship_id
	for sample in [[Vector2i(8, 6), 2, true], [Vector2i(11, 6), 5, true], [Vector2i(12, 6), 6, false],
			[Vector2i(6, 5), 1, false], [Vector2i(6, 3), 3, false]]:
		var battle := _fight(state, [_foe("target", sample[0])])
		if not check(battle != null, "gunnery fixture at %s starts" % sample[0]):
			continue
		var before := battle.snapshot()
		var shot := battle.cannon(id, "target")
		check(Battle.hex_distance(FLAG_CELL, sample[0]) == sample[1], "range measured in hexes at %s" % sample[0])
		if sample[2]:
			check(shot.get("ok", false) and shot.get("distance") == sample[1] and shot.get("gun_kind") == "culverin",
				"broadside at range %d is legal" % sample[1])
			check(shot.get("ammo_used") == State.SUPPLY_SCALE and battle.ship(id).supplies.ammo == 13,
				"one salvo spends ten supply points and preserves fractional ammunition")
			check(shot.get("hull_damage", 0) > 0 and battle.ship("target").hull == before.ships.target.hull - shot.hull_damage
				and battle.ship("target").crew == before.ships.target.crew - shot.casualties,
				"reported hull damage and casualties match the target snapshot")
			var fired := battle.snapshot()
			check(battle.cannon(id, "target").code == "invalid_target" and battle.snapshot() == fired,
				"one ship cannot fire twice during its turn")
		else:
			check(shot.code == "cannon_unavailable" and battle.snapshot() == before,
				"range or firing arc rejection at %s spends no ammo and does no damage" % sample[0])
	var foe := _foe("dry", Vector2i(8, 6))
	var dry := _fight(_world(9), [foe])
	check(dry != null and dry.cannon(id, "dry").code == "cannon_unavailable" and dry.ship(id).supplies.ammo == 9,
		"less than one salvo cannot be fired")
	var no_watch := _world()
	Fleet.set_crew_watch(no_watch, id, 25, 75, 0)
	var unmanned := _fight(no_watch, [foe])
	check(unmanned != null and unmanned.cannon(id, "dry").code == "cannon_unavailable", "no battle watch cannot crew the guns")
	check(state.ships[0].supplies.ammo == 23, "gunnery spends only battle-local ammunition before settlement")


func _escort_orders() -> void:
	for order in ["attack", "guard_flagship", "attack_flagship", "retreat", "manual"]:
		var state := _world()
		var id := state.flagship_id
		state.ships.append(Fleet.make_ship("escort", "nao", {"crew": 60, "guns": 15, "gun_kind": "culverin",
			"supplies": {"ammo": 60}}))
		var escort_cell := Vector2i(1, 9) if order == "retreat" else Vector2i(6, 8)
		var formation: Dictionary = {id: {"cell": Vector2i(1, 7), "heading": 0},
			"escort": {"cell": escort_cell, "heading": 5 if order == "retreat" else 0}}
		var enemies := [_foe("threat", Vector2i(2, 7), {"watch": [0, 100, 0]}),
			_foe("near_escort", Vector2i(9, 8), {"watch": [0, 100, 0]})]
		var battle := _fight(state, enemies, {"formation": formation})
		if not check(battle != null, "escort fixture %s starts" % order):
			continue
		check(battle.escort_order(id, order).code == "invalid_escort_order"
			and battle.escort_order("escort", "invalid").code == "invalid_escort_order", "only escorts can receive valid AI orders")
		check(battle.escort_order("escort", order).ok and battle.ship("escort").order == order, "escort accepts %s" % order)
		var before := battle.snapshot()
		var turn := battle.end_turn()
		check(turn.ok and turn.round == 2 and not turn.duel_pending and not battle.ship("escort").acted,
			"AI resolves %s and refreshes the next player turn" % order)
		var escort := battle.ship("escort")
		match order:
			"attack":
				check(battle.ship("near_escort").hull < before.ships.near_escort.hull
					and battle.ship("threat").hull == before.ships.threat.hull, "attack chooses the nearest enemy")
			"guard_flagship", "attack_flagship":
				check(battle.ship("threat").hull < before.ships.threat.hull
					and battle.ship("near_escort").hull == before.ships.near_escort.hull, "%s chooses the flagship threat" % order)
			"retreat":
				check(escort.cell == Vector2i(0, 9) and escort.status == "escaped"
					and escort.supplies.ammo == before.ships.escort.supplies.ammo, "retreat sails to the map edge without firing")
			"manual":
				check(escort.cell == escort_cell and escort.supplies.ammo == before.ships.escort.supplies.ammo
					and battle.ship("threat").hull == before.ships.threat.hull, "manual leaves the escort under player control")


func _boarding_and_prizes() -> void:
	var state := _world()
	var id := state.flagship_id
	var reserve: Dictionary = state.officers["md_crew_072"]
	reserve.merge({"role": "reserve", "vessel_id": "", "port": -1}, true)
	var original := state.to_dict()
	var bus := Bus.new()
	var events: Array[Dictionary] = []
	bus.register_event(Bus.BATTLE_FINISHED, &"qa", 0, &"settlement", func(event: Bus.Event) -> void:
		events.append({"id": event.event_id, "payload": event.payload, "committed": state.flags.get("last_battle", {})})
	)
	var enemies := [_foe("flag", Vector2i(6, 5), {"morale": 8, "cargo": {"0": 4}}),
		_foe("sell", Vector2i(10, 7), {"cargo": {"0": 3, "8": 5}}), _foe("leave", Vector2i(11, 9))]
	# JP $1F49E reduces crew. Low morale alone does not disable a flagship.
	var control := _fight(state, enemies.duplicate(true), {}, bus)
	if not check(control != null, "low morale control starts"):
		return
	check(control.board(id, "flag").ok and control.ship("flag").crew > 0 and control.result().is_empty(),
		"surviving crew keep fighting after boarding at morale 8")
	enemies[0].crew = 1
	var battle := _fight(state, enemies, {}, bus)
	if not check(battle != null, "boarding and surrender fixture starts"):
		return
	var start := battle.snapshot()
	check(battle.apply_result(state).code == "battle_pending" and battle.choose_prize("flag", "recruit").code == "invalid_prize",
		"pending combat cannot settle or dispose of prizes")
	check(battle.board(id, "sell").code == "boarding_unavailable" and battle.snapshot() == start, "boarding requires adjacent hexes")
	var boarded := battle.board(id, "flag")
	check(boarded.get("ok", false) and boarded.get("casualties", 0) > 0 and boarded.get("counter_casualties", 0) > 0,
		"adjacent boarding applies both attack and counterattack casualties")
	check(battle.ship(id).crew == start.ships[id].crew - boarded.get("counter_casualties", 0)
		and battle.ship("flag").crew == start.ships.flag.crew - boarded.get("casualties", 0), "melee results match both ships")
	var outcome := battle.result()
	check(outcome.get("reason") == "enemy_surrendered" and outcome.get("outcome") == "win"
		and outcome.get("captured_ids") == ["flag", "sell", "leave"], "disabling flagship crew surrenders all remaining enemy ships")
	check(state.to_dict() == original and events.is_empty(), "battle actions publish no settlement and leave the M1 world untouched")
	if outcome.is_empty():
		return
	check(battle.choose_prize("flag", "recruit", reserve.id, " QA Prize ").ok
		and battle.choose_prize("sell", "recruit", "missing-officer").ok, "prize decisions can be staged before settlement")
	check(battle.choose_prize("leave", "sell", "", "name").code == "invalid_prize_details", "only a recruited prize may be named")
	check(battle.apply_result(state).code == "prize_captain_unavailable" and state.to_dict() == original
		and events.is_empty(), "a late prize failure rolls back recruitment, damage, cargo, cash, sequence and publication")
	check(battle.choose_prize("sell", "sell").ok and battle.choose_prize("leave", "abandon").ok, "failed settlement can correct prize orders")
	state.ships[0].supplies.ammo -= 1
	var changed := state.to_dict()
	check(battle.apply_result(state).code == "stale_battle" and state.to_dict() == changed, "stale fleet snapshots cannot overwrite newer ammunition")
	state.ships[0].supplies.ammo += 1
	var nested: Array[Dictionary] = []
	bus.register_event(&"Probe", &"qa", 0, &"settlement", func(_event: Bus.Event) -> void:
		nested.append(battle.apply_result(state))
	)
	bus.emit_event(&"Probe", "settlement")
	bus.unregister_event(&"Probe", &"qa", &"settlement")
	check(nested.size() == 1 and nested[0].code == "reentrant_dispatch" and state.to_dict() == original
		and events.is_empty(), "settlement inside an event cannot commit and lose its notifications")
	var result := battle.apply_result(state)
	if not check(result.ok, "corrected prizes settle: %s" % result.code):
		return
	var new_id := "vessel-%d" % original.next_ship_id
	var recruit := state.vessel(new_id)
	var sell_ship := battle.ship("sell")
	var sale := Yard.resale_value(sell_ship.merged({"type": sell_ship.model_id}))
	check(result.prizes == [{"origin_id": "flag", "action": "recruit", "vessel_id": new_id},
		{"origin_id": "sell", "action": "sell", "price": sale}, {"origin_id": "leave", "action": "abandon"}],
		"the report records all three prize dispositions by origin ID")
	check(not recruit.is_empty() and recruit.name == "QA Prize" and recruit.hull == battle.ship("flag").hull
		and recruit.crew == int(battle.ship("flag").crew / 10.0) and state.next_ship_id == original.next_ship_id + 1,
		"recruitment transfers a damaged hull, prize crew and a new stable world ID")
	check(state.officers[reserve.id].vessel_id == new_id and state.officers[reserve.id].role == "captain", "the reserve officer takes command of the prize")
	check(result.cargo == {"0": 7, "8": 5} and result.cargo_left.is_empty() and state.ships[0].cargo == result.cargo,
		"loot from multiple ships goes through the world cargo manifest")
	check(result.gold == 731 + sale and state.cash == original.cash + result.gold and state.ships[0].crew == battle.ship(id).crew,
		"prize revenue and actual battle casualties commit together")
	check(result.piracy_fame > 0 and state.fame.piracy == original.fame.piracy + result.piracy_fame
		and state.relations[0][1] == state.relations[1][0] and state.relations[0][1] < original.relations[0][1],
		"battle reputation and symmetric relations commit with the prizes")
	check(events.size() == 1 and events[0].id == result.battle_id and events[0].payload == result
		and events[0].committed == result and state.flags.battle_sequence == 1, "BattleFinished observes the already committed report exactly once")
	var settled := state.to_dict()
	check(battle.apply_result(state).code == "already_applied" and events.size() == 1 and state.to_dict() == settled
		and battle.choose_prize("flag", "sell").code == "invalid_prize", "retries cannot write or publish the settlement twice")
	var cold := _cold_world(state, "settled prizes")
	check(cold != null and cold.flags.last_battle == result and cold.vessel(new_id) == recruit, "prize assignment and combat report survive cold load")

	var fleet_world := _world()
	var fleet := _fight(fleet_world, [_foe("first", Vector2i(6, 5), {"crew": 1}),
		_foe("last", Vector2i(7, 6), {"crew": 1, "watch": [0, 100, 0]})], {"objective": "fleet"})
	if not check(fleet != null, "fleet objective fixture starts"):
		return
	check(fleet.board(id, "first").ok and fleet.result().is_empty() and fleet.ship("first").status == "disabled",
		"fleet objective continues after only the enemy flagship is disabled")
	check(fleet.end_turn().ok and fleet.board(id, "last").ok and fleet.result().get("reason") == "fleet_defeated"
		and fleet.result().get("captured_ids") == ["first", "last"], "defeating the last ship captures both disabled hulls")
	check(fleet.apply_result(fleet_world).ok and fleet_world.flags.last_battle.prizes.size() == 2, "all captures settle under the fleet objective")
	var sink_world := _world(23)
	var sink := _fight(sink_world, [_foe("sink", Vector2i(8, 6), {"hull": 1})])
	check(sink != null and sink.cannon(id, "sink").ok and sink.result().get("reason") == "flagship_sunk"
		and sink.result().captured_ids.is_empty(), "a sunken flagship cannot be taken as a prize")
	check(sink != null and sink.apply_result(sink_world).ok and sink_world.vessel(id).supplies.ammo == 13,
		"settlement persists exact post-salvo ammo in the M1 flagship")
	var loss_world := _world()
	loss_world.ships.append(Fleet.make_ship("escaped", "nao", {"crew": 20}))
	var loss := _fight(loss_world, [_foe("winner", Vector2i(6, 5))],
		{"formation": {"escaped": {"cell": Vector2i(0, 5), "heading": 5}}})
	if check(loss != null and loss.retreat("escaped").ok and loss.surrender().ok, "edge retreat saves an escort before flagship surrender"):
		var report := loss.apply_result(loss_world)
		check(report.ok and report.lost_ship_ids == [id] and loss_world.flagship_id == "escaped"
			and loss_world.officers[loss_world.admiral_id()].vessel_id == "escaped"
			and Runner.check_ending(loss_world).get("reason") == "surrender", "loss removes captured hulls and promotes the surviving flagship atomically")


func _fleet_encounter() -> void:
	_settle_reserved_fleet(1300)
	_settle_reserved_fleet(123)


func _settle_reserved_fleet(seizable: int) -> void:
	var state := _world()
	var id := state.flagship_id
	var peer: Dictionary = state.ai_fleets["md-11"]
	state.port_id = -1
	state.position = [142, 374]
	peer.merge({"mode": "at_sea", "position": [141, 374], "port_id": -1, "dock_days": 0,
		"cooldown_until": 0, "encounterable": true, "treasury": 12, "treasury_coins": 47}, true)
	peer.ships[0].crew = 1
	var foe: String = peer.ships[0].id
	peer.flagship_id = foe
	if seizable < 1300:
		state.cash = State.CASH_CAP - seizable
	var cash := state.cash
	check(Battle.start(state) == null, "starting without an opponent or an engaged fleet is rejected")
	var contact := Negotiation.engage_battle(state, peer.id)
	if not check(contact.ok and state.pending_encounter.get("phase") == "battle", "M3 reserves the real fleet encounter"):
		return
	var reserved := state.to_dict()
	var options := {"seed": 37, "enemy_duels": false, "formation": {id: {"cell": FLAG_CELL, "heading": 0},
		foe: {"cell": Vector2i(6, 5), "heading": 3}}}
	var battle := Battle.start(state, {}, options)
	if not check(battle != null and battle.ship(foe).crew == 1 and battle.snapshot().enemy_ids.size() == peer.ships.size(),
			"empty profile loads the reserved M1 opponent and all escorts"):
		return
	check(battle.board(id, foe).ok and battle.result().get("fleet_id") == peer.id and state.to_dict() == reserved,
		"defeating the reserved flagship defers all encounter and treasury changes")
	var report := battle.apply_result(state)
	if not check(report.ok, "reserved encounter commits: %s" % report.code):
		return
	var after: Dictionary = state.ai_fleets[peer.id]
	check(report.gold == seizable and state.cash == cash + seizable and int(after.treasury) * 100 + int(after.treasury_coins) == maxi(0, 1247 - seizable),
		"JP fleet award (12+1) x 100 respects cash cap and keeps treasury non-negative for %d coins" % seizable)
	check(state.pending_encounter.is_empty() and after.mode == "inactive" and after.ships.is_empty()
		and not after.has("flagship_id") and not after.encounterable and after.cooldown_until == state.elapsed_days + 1,
		"all captured ships are removed from the NPC fleet and its encounter reservation is released")


func _boost_admiral(state: State) -> void:
	var admiral: Dictionary = state.officers[state.admiral_id()]
	admiral.stats.merge({"战斗等级": 80, "剑术": 100, "勇气": 100, "体力": 100, "运气": 100}, true)
	state.inventory.append(11)
	state.flags.equipped_weapon = 11


func _naval_duels() -> void:
	var state := _world()
	_boost_admiral(state)
	var id := state.flagship_id
	var bus := Bus.new()
	var events: Array[Dictionary] = []
	var record := func(event: Bus.Event) -> void: events.append({"topic": event.topic, "payload": event.payload})
	for topic in [Bus.DUEL_FINISHED, Bus.BATTLE_FINISHED]:
		bus.register_event(topic, &"qa", 0, &"record", record)
	var weak := {"id": "rival", "swordsmanship": 0, "courage": 0, "stamina": 1, "luck": 0}
	var enemies := [_foe("rival", Vector2i(6, 5), {"captain": weak, "crew": 12}), _foe("escort", Vector2i(7, 6))]
	var battle := _fight(state, enemies, {"mission_id": "qa_mission"}, bus)
	if not check(battle != null, "flagship duel fixture starts"):
		return
	check(battle.challenge_duel(id, "escort").code == "duel_unavailable", "only opposing flagships can agree to a duel")
	var challenge := battle.challenge_duel(id, "rival")
	if not check(challenge.ok and challenge.duel == battle.active_duel() and challenge.duel.snapshot().phase == "attack",
			"adjacent flagship challenge starts the deck engine on player attack"):
		return
	check(battle.resolve_duel().code == "duel_pending" and battle.end_turn().code == "turn_unavailable"
		and battle.move(id, 0).code == "invalid_move", "pending duel blocks fleet commands and premature resolution")
	check(challenge.duel.apply_result(state).code == "unsettled_duel", "the naval duel cannot be settled independently")
	var played := {}
	for step in Duel.MAX_EXCHANGES:
		played = battle.select_duel_card(step % Duel.HAND_SIZE)
		if not str(played.get("outcome", "")).is_empty():
			break
	check(played.get("battle", {}).get("outcome") == "win" and battle.active_duel() == null
		and battle.result().get("reason") == "admiral_duel" and battle.result().get("captured_ids") == ["rival", "escort"],
		"decisive deck duel ends naval combat and surrenders the opposing fleet")
	check(events.is_empty(), "duel and battle finish notices wait for world settlement")
	var committed := battle.apply_result(state)
	check(committed.ok and events.size() == 2 and events[0].topic == Bus.DUEL_FINISHED and events[1].topic == Bus.BATTLE_FINISHED
		and events[0].payload.mission_id == "qa_mission" and events[0].payload.continuation_id == committed.battle_id,
		"duel then battle publish after the same atomic commit (%s, %d events)" % [committed.code, events.size()])

	var defense_world := _world()
	_boost_admiral(defense_world)
	var peer := _foe("attacker", Vector2i(6, 5), {"captain": {"id": "rival", "combat_level": 50,
		"swordsmanship": 100, "luck": 100, "courage": 0, "stamina": 1}, "crew": 12})
	events.clear()
	var defense_bus := Bus.new()
	for topic in [Bus.DUEL_FINISHED, Bus.BATTLE_FINISHED]:
		defense_bus.register_event(topic, &"qa", 0, &"record", record)
	var defense := _fight(defense_world, [peer], {"enemy_duels": true}, defense_bus)
	if not check(defense != null and defense.end_turn().get("duel_pending", false)
			and defense.active_duel().snapshot().phase == "defense", "enemy admiral pauses its AI turn to initiate a duel"):
		return
	var escaped := defense.attempt_duel_flee()
	check(escaped.get("outcome") == "fled" and escaped.get("battle", {}).get("battle_outcome") == ""
		and defense.active_duel() == null and defense.snapshot().round == 2,
		"escaping an enemy challenge resumes the AI queue and starts the next round")
	if defense.active_duel() != null or not defense.result().is_empty():
		return
	var duel_id: String = escaped.get("battle", {}).get("duel_id", "")
	var retry := defense.challenge_duel(defense_world.flagship_id, "attacker")
	if not check(retry.ok and retry.duel_id != duel_id, "a second duel gets a distinct ID within the same battle"):
		return
	for step in Duel.MAX_EXCHANGES:
		played = defense.select_duel_card(step % Duel.HAND_SIZE)
		if not str(played.get("outcome", "")).is_empty():
			break
	if defense.result().is_empty():
		defense.surrender()
	check(defense.apply_result(defense_world).ok and events.size() == 3
		and events[0].topic == Bus.DUEL_FINISHED and events[0].payload.duel_id == duel_id
		and events[1].topic == Bus.DUEL_FINISHED and events[1].payload.duel_id == retry.duel_id
		and events[2].topic == Bus.BATTLE_FINISHED, "settlement delivers every resolved duel once, in resolution order")


func _deck_duel() -> void:
	var observed := [{}, {}]
	for phase in 2:
		for seed_value in 32:
			for slot in Duel.HAND_SIZE:
				var duel := Duel.from_fighters(FIGHTER, FIGHTER, seed_value, {"player_defends_first": phase == 1})
				var exchange: Dictionary = duel.select_card(slot).exchange
				var attack: Dictionary = exchange.player_card if phase == 0 else exchange.opponent_card
				var defend: Dictionary = exchange.opponent_card if phase == 0 else exchange.player_card
				observed[phase]["%s/%s" % [attack.id, defend.id]] = exchange
		for attack: String in MATCHUPS:
			for defend: String in MATCHUPS[attack]:
				var key := "%s/%s" % [attack, defend]
				var row: Dictionary = observed[phase].get(key, {})
				var effect: int = MATCHUPS[attack][defend]
				check(row.get("matchup") == effect and row.get("attacker") == ("player" if phase == 0 else "enemy")
					and ((row.damage == 0) if effect == 4 else (row.damage > 0)),
					"deck matchup %s in phase %d has the expected counter and damage" % [key, phase])
	check(Duel.matchup(-1, 1) == -1 and Duel.matchup(0, 3) == -1, "card matchup rejects both out-of-range axes")

	var gear := Duel.from_fighters(FIGHTER.merged({"weapon_id": 11, "armor_id": 19}, true), FIGHTER)
	var fighter: Dictionary = gear.snapshot().player
	check(fighter.weapon_id == 11 and fighter.weapon == 30 and fighter.family == 3 and fighter.armor_id == 19 and fighter.armor == 40,
		"weapon type, rating and armor rating come from the outfitter item records")
	var wrong: Dictionary = Duel.from_fighters({"weapon_id": 19, "armor_id": 11}, FIGHTER).snapshot().player
	check(wrong.weapon_id == -1 and wrong.weapon == 0 and wrong.armor_id == -1 and wrong.armor == 0,
		"swapping equipment slots grants neither bonus")
	var improvements := [false, false]
	for phase in 2:
		for seed_value in 64:
			var rules: Dictionary = {"player_defends_first": phase == 1}
			var bare := Duel.from_fighters(FIGHTER, FIGHTER, seed_value, rules)
			var equipped := Duel.from_fighters(FIGHTER.merged({"weapon_id": 11, "armor_id": 19}, true), FIGHTER, seed_value, rules)
			var plain_hit: Dictionary = bare.select_card(0).exchange
			var gear_hit: Dictionary = equipped.select_card(0).exchange
			var same_cards: bool = plain_hit.player_card == gear_hit.player_card and plain_hit.opponent_card == gear_hit.opponent_card
			var improves: bool = gear_hit.damage > plain_hit.damage if phase == 0 else gear_hit.damage < plain_hit.damage
			if same_cards and improves:
				improvements[phase] = true
				break
	check(improvements[0], "equipping a weapon increases damage with identical cards and seed")
	check(improvements[1], "equipping armor reduces incoming damage with identical cards and seed")

	var alternating := Duel.from_fighters(FIGHTER, FIGHTER, 12)
	var untouched := alternating.snapshot()
	check(alternating.result().is_empty() and alternating.select_card(-1).code == "invalid_card"
		and alternating.select_card(Duel.HAND_SIZE).code == "invalid_card" and alternating.snapshot() == untouched,
		"invalid slot selection does not spend a card or advance the duel")
	for index in 6:
		var before := alternating.snapshot()
		if not check(before.outcome.is_empty() and before.phase == ("attack" if index % 2 == 0 else "defense")
				and before.cards.size() == Duel.HAND_SIZE, "hand and phase alternate at exchange %d" % index):
			break
		var played := alternating.select_card(2)
		var after := alternating.snapshot()
		var defender := 1 if index % 2 == 0 else 0
		check(played.exchange.player_card == before.cards[2] and after.exchange_count == index + 1
			and after.stamina[defender] == maxi(0, before.stamina[defender] - played.exchange.damage)
			and after.stamina[1 - defender] == before.stamina[1 - defender]
			and after.player_balance + after.enemy_balance == Duel.MAX_BALANCE,
			"playing one card affects only the defender and preserves total balance")
	_finish_duel(alternating)
	check(alternating.snapshot().cards.is_empty() and alternating.select_card(0).code == "invalid_card", "a finished duel cannot grow another hand")
	var balanced := {"stamina": 200, "fencing": 0, "courage": 100, "armor_id": 19}
	var draw_seed := -1
	for seed_value in 64:
		var draw := _finish_duel(Duel.from_fighters(balanced, balanced, seed_value))
		if draw.get("outcome") == "draw" and draw.get("exchange_count") == Duel.MAX_EXCHANGES and draw.get("player_balance") != 100:
			draw_seed = seed_value
			break
	check(draw_seed >= 0, "a balanced duel reaches the hard exchange limit and draws")
	if draw_seed >= 0:
		var limit := _finish_duel(Duel.from_fighters(balanced, balanced, draw_seed, {"draw_at_limit": false}))
		check(limit.get("exchange_count") == Duel.MAX_EXCHANGES
			and limit.get("outcome") == ("win" if limit.get("player_balance", 0) > 100 else "loss"),
			"the same duel resolves on the balance when draws are disabled")

	var winner := {"swordsmanship": 100, "fencing": 100, "courage": 100, "stamina": 100, "weapon_id": 11}
	var loser := {"swordsmanship": 0, "fencing": 0, "courage": 0, "stamina": 1}
	var win := _finish_duel(Duel.from_fighters(winner, loser, 7))
	var loss := _finish_duel(Duel.from_fighters(loser, winner, 7, {"player_defends_first": true}))
	check(win.get("outcome") == "win" and win.get("stamina", [0, 1])[1] == 0 and win.get("combat_xp", 0) > 0, "enemy stamina exhaustion wins decisively")
	check(loss.get("outcome") == "loss" and loss.get("stamina", [1])[0] == 0, "player stamina exhaustion loses decisively")
	var runner := {"luck": 100, "navigation": 100, "courage": 100}
	var escape := Duel.from_fighters(runner, loser, 0, {"initial_balance": 199})
	var flee := escape.attempt_flee()
	check(flee.get("outcome") == "fled" and flee.get("roll", 100) < flee.get("chance", 0)
		and escape.result().get("combat_xp") == 0 and escape.snapshot().exchange_count == 0, "a successful escape ends the duel without XP or an exchange")
	var caught := Duel.from_fighters({"luck": 0, "courage": 0}, winner, 0, {"initial_balance": 50})
	var weakest: int = caught.snapshot().cards.map(func(card: Dictionary) -> int: return card.value).min()
	var pursuit := caught.attempt_flee()
	check(pursuit.code == "flee_blocked" and pursuit.get("roll", 0) >= pursuit.get("chance", 100)
		and pursuit.get("exchange", {}).get("attacker") == "enemy" and caught.snapshot().exchange_count == 1
		and pursuit.exchange.player_card.value == weakest,
		"a failed escape takes one defensive exchange")
	var locked := Duel.from_fighters(runner, loser, 0, {"allow_flee": false})
	var before := locked.snapshot()
	check(locked.attempt_flee().code == "flee_unavailable" and locked.snapshot() == before, "no-flee rules take no action and do not roll")


func _finish_duel(duel: Duel) -> Dictionary:
	for index in Duel.MAX_EXCHANGES:
		if not duel.result().is_empty():
			break
		duel.select_card(index % Duel.HAND_SIZE)
	return duel.result()


func _standalone_duel() -> void:
	var state := _world()
	_boost_admiral(state)
	var opponent := "md_crew_060"
	state.officers[opponent].stats.merge({"战斗等级": 5, "体力": 1, "剑术": 0, "勇气": 0}, true)
	state.flags.equipped_armor = 19
	check(Duel.fighter(state, state.admiral_id()).armor_id == -1, "equipment outside the world inventory grants no armor")
	state.inventory.append(19)
	check(Duel.fighter(state, state.admiral_id()).armor_id == 19 and Duel.fighter(state, state.admiral_id()).weapon_id == 11,
		"duel resolves both items from the admiral's inventory")
	check(Duel.start(state, state.admiral_id()) == null and Duel.start(state, "absent") == null, "a duel needs a distinct world officer")
	state.flags.duel_sequence = "corrupt"
	check(Duel.start(state, opponent) == null, "invalid sequence values cannot open a duel")
	state.flags.erase("duel_sequence")
	var bus := Bus.new()
	var announcements: Array[Dictionary] = []
	bus.register_event(Bus.DUEL_FINISHED, &"qa", 0, &"read", func(event: Bus.Event) -> void:
		announcements.append({"payload": event.payload, "sequence": state.flags.get("duel_sequence", 0)})
	)
	var duel := Duel.start(state, opponent, 7, {"continuation_id": "qa_duel"}, bus)
	var stale := Duel.start(state, opponent, 7)
	if not check(duel != null and stale != null, "standalone duel fixtures start"):
		return
	var original := state.to_dict()
	check(duel.apply_result(state).code == "unsettled_duel" and state.to_dict() == original,
		"unresolved duel cannot commit XP")
	check(_finish_duel(duel).get("outcome") == "win" and _finish_duel(stale).get("outcome") == "win",
		"standalone duel completes on the actual world fighter stats")
	var nested: Array[Dictionary] = []
	bus.register_event(&"Probe", &"qa", 0, &"settle", func(_event: Bus.Event) -> void: nested.append(duel.apply_result(state)))
	bus.emit_event(&"Probe", "duel")
	bus.unregister_event(&"Probe", &"qa", &"settle")
	check(nested.size() == 1 and nested[0].code == "reentrant_dispatch" and state.to_dict() == original,
		"re-entrant duel settlement cannot commit without publishing")
	var report := duel.apply_result(state)
	if not check(report.ok, "world duel settlement succeeds: %s" % report.code):
		return
	check(report.continuation_id == "qa_duel" and state.flags.duel_sequence == 1
		and state.flags.last_duel == duel.result() and announcements == [{"payload": duel.result(), "sequence": 1}],
		"world duel commits its result and sequence before a single notification")
	check(state.officers[state.admiral_id()].get("combat_xp", 0) == report.combat_xp, "duel rewards the admiral's combat experience")
	var after := state.to_dict()
	check(duel.apply_result(state).code == "stale_duel" and stale.apply_result(state).code == "stale_duel"
		and state.to_dict() == after and announcements.size() == 1, "same duel and competing stale duel cannot award XP twice")


func _event_bus() -> void:
	var bus := Bus.new()
	var topic := Bus.PORT_ENTERED
	var called: Array[String] = []
	var original := {"nested": {"port": 29}}
	for row in [[&"z_pack", 10, &"alpha"], [&"a_pack", 10, &"beta"], [&"md", -10, &"base"],
			[&"b_pack", 20, &"alpha"], [&"a_pack", 10, &"alpha"]]:
		var key := "%s/%s" % [row[0], row[2]]
		check(bus.register_event(topic, row[0], row[1], row[2], func(event: Bus.Event) -> void:
			called.append(key)
			check(event.topic == topic and event.event_id in ["visit/1", "visit/2"] and event.payload == original,
				"%s receives its own intact committed snapshot" % key)
			var detached := event.payload
			detached.nested.port = -99
		), "register event %s" % key)
	var callback := func(_event: Bus.Event) -> void: called.append("late")
	check(not bus.register_event(topic, &"a_pack", 99, &"alpha", callback)
		and not bus.register_event(topic, &"", 0, &"bad", callback)
		and not bus.register_event(topic, &"qa", 0, &"bad", Callable()), "duplicate and invalid registrations are rejected")
	check(not bus.emit_event(topic, "", original) and not bus.emit_event(topic, "invalid", {"cell": Vector2i.ZERO}),
		"empty IDs and non-JSON payloads cannot dispatch")
	check(bus.emit_event(topic, "visit/1", original) and called ==
		["md/base", "b_pack/alpha", "a_pack/alpha", "a_pack/beta", "z_pack/alpha"], "base, priority and pack/handler tie-break order are deterministic")
	check(original.nested.port == 29 and not bus.emit_event(topic, "visit/1", original) and called.size() == 5,
		"duplicate committed events invoke each existing subscriber only once")
	check(bus.register_event(topic, &"late_pack", 0, &"alpha", callback) and bus.emit_event(topic, "visit/1", original)
		and called.size() == 6 and called[-1] == "late", "a retry reaches a late subscriber without redelivering old subscribers")
	check(bus.unregister_event(topic, &"a_pack", &"alpha") and bus.register_event(topic, &"a_pack", 0, &"alpha", callback)
		and not bus.emit_event(topic, "visit/1", original), "unregistering and rebinding an ID does not replay a prior delivery")
	check(bus.emit_event(topic, "visit/2", original) and called.size() == 12, "a new committed ID reaches each registered handler again")
	check(bus.register_event(Bus.ROOM_ENTERED, &"qa", 0, &"room", callback)
		and bus.emit_event(Bus.ROOM_ENTERED, "visit/1") and called.size() == 13, "event IDs can be reused across topics")
	var nested := {}
	bus.register_event(&"Probe", &"qa", 0, &"reentrant", func(_event: Bus.Event) -> void:
		nested.dispatching = bus.is_dispatching()
		nested.emit = bus.emit_event(Bus.ROOM_ENTERED, "reentry")
		nested.gate = bus.query_gate(Bus.CAMPAIGN_GATE).reason
		nested.register = bus.register_event(&"Probe", &"qa", 0, &"new", callback)
		nested.remove = bus.unregister_event(&"Probe", &"qa", &"reentrant")
	)
	check(bus.emit_event(&"Probe", "outer") and nested == {"dispatching": true, "emit": false,
		"gate": "reentrant_dispatch", "register": false, "remove": false}, "listener cannot emit, query or modify the active bus re-entrantly")
	check(not bus.is_dispatching() and bus.unregister_event(&"Probe", &"qa", &"reentrant")
		and bus.emit_event(Bus.ROOM_ENTERED, "reentry"), "dispatch resets afterward and the rejected nested ID can be delivered")


func _gates() -> void:
	var bus := Bus.new()
	var gate := Bus.CAMPAIGN_GATE
	var order: Array[String] = []
	var snapshot := {"world": {"port": 29}}
	bus.register_gate(gate, &"z_pack", 4, &"final", func(data: Dictionary) -> Bus.GateDecision:
		order.append("last")
		check(data.world.port == 29, "each gate reads a detached snapshot")
		return Bus.GateDecision.new(true, "", {"bgm_key": "later", "extension": true})
	)
	bus.register_gate(gate, &"a_pack", 5, &"deny", func(_data: Dictionary) -> Bus.GateDecision:
		order.append("deny")
		return Bus.GateDecision.new(false, "closed", {"fee": 250})
	)
	bus.register_gate(gate, Bus.BASE_PACK, -50, &"base", func(data: Dictionary) -> Bus.GateDecision:
		order.append("base")
		data.world.port = -1
		check(not bus.emit_event(Bus.ROOM_ENTERED, "nested") and bus.query_gate(gate).reason == "reentrant_dispatch",
			"gate callback cannot re-enter the bus")
		return Bus.GateDecision.new(true, "", {"bgm_key": "base"})
	)
	bus.register_gate(gate, &"invalid", 9, &"bad", func(_data: Dictionary) -> Dictionary: return {"allowed": false})
	var baseline := Bus.GateDecision.new(true, "", {"fee": 10, "mode": "port"})
	var answer := bus.query_gate(gate, snapshot, baseline)
	check(order == ["base", "deny", "last"] and snapshot.world.port == 29, "base gate runs first and extensions run by priority")
	check(not answer.allowed and answer.reason == "closed", "the first denial stays effective after subsequent allows")
	check(answer.modifiers == {"bgm_key": "base", "fee": 250, "mode": "port", "extension": true}
		and baseline.modifiers == {"fee": 10, "mode": "port"}, "first subscriber wins each modifier and the caller's defaults stay detached")
	check(bus.query_gate(gate, {"invalid": Vector2i.ZERO}).reason == "invalid_query", "invalid snapshot is rejected before gate callbacks")
	check(bus.unregister_gate(gate, Bus.BASE_PACK, &"base") and bus.unregister_gate(gate, &"a_pack", &"deny")
		and bus.query_gate(gate, snapshot).allowed and not bus.is_dispatching(), "gate dispatch resets and unregister affects only later queries")


func _cold_world(world: State, label: String) -> State:
	var snapshot := world.to_dict()
	var encoded := JSON.stringify(snapshot, "", true, true)
	var output := FileAccess.open(_save_path, FileAccess.WRITE)
	if not check(output != null, "%s writes a save in user://" % label):
		return null
	output.store_string(encoded)
	output.close()
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(_save_path))
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(_save_path)) == OK, "%s removes its own QA save" % label)
	var cold := State.new()
	var restored: bool = raw is Dictionary and cold.from_dict(raw)
	var difference := _different_field(snapshot, cold.to_dict(), "world") if restored else "invalid save"
	if not check(restored and difference.is_empty(), "%s cold load restores every persisted M1 field (%s)" % [label, difference]):
		return null
	return cold


func _different_field(expected: Variant, actual: Variant, path: String, recording := false) -> String:
	if expected == actual:
		return ""
	if recording and path.ends_with("/seconds") and expected is float and actual is float \
		and roundi(expected * 1_000_000) == roundi(actual * 1_000_000):
		return ""
	if expected is Dictionary and actual is Dictionary and expected.size() == actual.size():
		for key: String in expected:
			if not actual.has(key):
				return "%s/%s" % [path, key]
			var child := _different_field(expected[key], actual[key], "%s/%s" % [path, key], recording)
			if not child.is_empty():
				return child
		return ""
	elif expected is Array and actual is Array and expected.size() == actual.size():
		for index in expected.size():
			var child := _different_field(expected[index], actual[index], "%s/%d" % [path, index], recording)
			if not child.is_empty():
				return child
		return ""
	return "%s (types %d and %d, %s)" % [path, typeof(expected), typeof(actual),
		"%0.17f vs %0.17f" % [expected, actual] if expected is float and actual is float else "different values"]


func _six_openings() -> void:
	for captain: String in OPENINGS:
		var expected: Array = OPENINGS[captain]
		var world := CampaignState.create(captain, 53)
		if not check(world != null and world.port_id == expected[0]
				and world.to_dict() == NewGame.create(captain, 53).to_dict(), "%s starts from its unmodified M1 opening" % captain):
			continue
		world.flags.player_name = "验收名"
		world.flags.player_surname = "验收姓"
		var bus := Bus.new()
		var commits: Array[String] = []
		bus.register_event(Bus.SCENE_COMMITTED, &"qa", 0, &"record", func(event: Bus.Event) -> void:
			commits.append(event.payload.scene_id)
		)
		var runner := Runner.new(world, bus)
		var opening_id := "%s/%s" % [captain, expected[1]]
		var room_id := "%s/%s" % [captain, expected[4]]
		var scene := runner.on_game_start()
		if not check(scene != null and scene.scene_id == opening_id and scene.port_id == world.port_id
				and scene.slot == -1 and scene.stage_kind == "town", "%s game start automatically returns its town scene (%s)" % [captain, runner.last_error]):
			continue
		_verify_recording(scene, captain, expected[2])
		check(runner.on_game_start() == scene and runner.story_flags().sequence == 1,
			"%s repeated open notifications retain the same active directive" % captain)
		if not _replay_scene(world, runner, opening_id):
			continue
		check(runner.current_scene() == null and runner.on_game_start() == null and commits == [opening_id],
			"%s opening commits once and is not replayed on resume" % captain)
		check(runner.on_room_enter((world.port_id + 1) % Catalog.PORT_COUNT, int(expected[3])) == null
			and runner.on_room_enter(world.port_id, Runner.SLOT_COUNT) == null, "%s rejects mismatched port or slot" % captain)
		var entry := Router.try_enter(world, world.port_id, expected[3], 2)
		if not check(entry.ok, "%s real facility entry succeeds: %s" % [captain, entry.code]):
			continue
		var visit_id: int = entry.visit.visit_id
		scene = runner.on_room_enter(world.port_id, entry.visit.slot)
		if not check(scene != null and scene.scene_id == room_id and scene.stage_kind == "room"
				and scene.slot == expected[3] and scene.visit_id == visit_id, "%s successful room entry returns its visit-bound directive" % captain):
			continue
		_verify_recording(scene, captain, expected[5])
		if not _replay_scene(world, runner, room_id):
			continue
		if captain == "ernst":
			var departure := runner.current_scene()
			check(departure != null and departure.scene_id == "ernst/mercator_departure" and departure.visit_id == visit_id
				and departure.token == scene.token + 1, "Ernst exactly-once scene commit chains within the original visit")
			if departure != null:
				_verify_recording(departure, captain, "ernst_amsterdam_manor_departure")
				_replay_scene(world, runner, departure.scene_id)
		check(runner.current_scene() == null and runner.on_room_enter(world.port_id, entry.visit.slot) == null
			and commits.count(room_id) == 1 and world.story_flags.completed[expected[4]].visit_id == visit_id,
			"%s visit completion persists without replaying the scene" % captain)
		var tick := world.tick
		var exit := Router.leave(world)
		check(exit.ok and exit.ticks == 2 and world.tick == (tick + 2) % State.TICKS_PER_DAY
			and not world.has_active_visit(), "%s scene beats preserve the original facility exit and cost" % captain)


func _verify_recording(scene: Directive, captain: String, requested_id: String) -> void:
	var raw: Dictionary = {}
	for entry: Dictionary in Choreography.data.scenes:
		if entry.scene_id == requested_id:
			raw = entry
			break
	if not check(not raw.is_empty() and scene.choreography_scene_id == requested_id, "%s uses the requested choreography record" % scene.scene_id):
		return
	check(scene.stage_kind == raw.stage_kind and scene.stage_slot == int(raw.stage_slot)
		and scene.room_id == ("" if raw.room_id == null else str(raw.room_id))
		and scene.port_id == int(raw.port_id) and scene.cast == Catalog.plain(raw.cast) and scene.map == Catalog.plain(raw.map),
		"%s preserves stage, room, cast and map from the choreography" % scene.scene_id)
	var messages := {}
	for row: Dictionary in Story.data.captains[captain].lines:
		messages[row.id] = row
	var motion: Array = []
	var index := 0
	for step: Dictionary in raw.steps:
		if step.op != "beat":
			motion.append(step)
			continue
		if not check(index < scene.beats.size(), "%s includes recording beat %d" % [scene.scene_id, index]):
			return
		var beat: Directive.DialogueBeat = scene.beats[index]
		var label := "%s beat %d" % [scene.scene_id, index]
		var expected := {"steps": motion, "step_id": step.step_id, "requires": step.requires, "at": step.at,
			"rom_frames": step.rom_frames, "confirm_frames": step.confirm_frames}
		check(beat.beat_id == "%d/%d" % [scene.token, index]
			and _different_field(Catalog.plain(expected), beat.motion_gate, label, true).is_empty(),
			"%s has the serialized motion sequence and timing" % label)
		if step.dialogue_id == null:
			check(beat.text.is_empty() and beat.source == step.source and beat.rom_address == step.rom_address,
				"%s preserves a motion-only ROM cue" % label)
		else:
			var message_id := "%04d" % int(step.dialogue_id)
			var row: Dictionary = messages.get(message_id, {})
			if not check(not row.is_empty(), "%s has a translated message in the raw story JSON" % label):
				return
			check(beat.source == "story_zh" and beat.rom_id == message_id and beat.rom_address == ("0x%06X" % int(row.rom))
				and beat.script_address == step.rom_address and beat.text == Text.render(row.text, "验收名", "验收姓").replace(" / ", "\n")
				and beat.speaker == Text.render(row.speaker, "验收名", "验收姓")
				and beat.nameplate == Text.render(row.plate, "验收名", "验收姓"),
				"%s joins the raw translation with the recorded script address and player name" % label)
			check(beat.text_stage == Catalog.plain(Text.stage_at(captain, message_id)), "%s retains its source chapter metadata" % label)
		index += 1
		motion.clear()
	var tail := 0 if motion.is_empty() else 1
	check(scene.beats.size() == index + tail, "%s includes all and only the recorded beats and trailing motion" % scene.scene_id)
	if tail and index < scene.beats.size():
		check(scene.beats[index].source == "motion"
			and _different_field(Catalog.plain(motion), scene.beats[index].motion_gate.steps, scene.scene_id, true).is_empty(),
			"%s preserves motion after the final dialogue" % scene.scene_id)


func _replay_scene(world: State, runner: Runner, label: String) -> bool:
	var scene := runner.current_scene()
	var original := scene.to_dict()
	var ports := world.ports
	var visit := world.facility_visit
	var frozen_tick := world.tick
	var cold_world: State
	var cold_runner: Runner
	var restore_at := int(scene.beats.size() / 2.0)
	for index in scene.beats.size():
		var beat: Directive.DialogueBeat = scene.beats[index]
		if index == restore_at:
			cold_world = _cold_world(world, label)
			if cold_world == null:
				return false
			cold_runner = Runner.new(cold_world)
			if not check(cold_runner.current_scene() != null and cold_runner.current_scene().to_dict() == original
					and cold_runner.beat_index == index and cold_runner.motion_pending() == runner.motion_pending()
					and cold_runner.current_beat().to_dict() == beat.to_dict(), "%s restores the exact directive, cursor and motion gate" % label):
				return false
			if visit != null:
				var resumed := Router.resume(cold_world)
				check(resumed.ok and cold_world.facility_visit != visit and resumed.visit == cold_world.facility_visit.to_dict()
					and resumed.visit == visit.to_dict(), "%s resumes the same facility visit without entering again" % label)
		if runner.motion_pending():
			if index == 0 or index == restore_at:
				check(runner.advance_beat("", beat.beat_id).code == "motion_pending" and not runner.complete_motion("stale"),
					"%s guards uncompleted or stale motion at beat %d" % [label, index])
			if not check(runner.complete_motion(beat.beat_id) and (cold_runner == null or cold_runner.complete_motion(beat.beat_id)),
					"%s acknowledges motion once at beat %d" % [label, index]):
				return false
			check(not runner.complete_motion(beat.beat_id), "%s motion cannot be acknowledged twice at beat %d" % [label, index])
		check(runner.advance_beat("", "stale").code == "stale_beat", "%s rejects stale beat commands at %d" % [label, index])
		var next := runner.advance_beat("", beat.beat_id)
		var finished := index == scene.beats.size() - 1
		if not check(next.ok and next.code == ("scene_finished" if finished else "advanced"),
				"%s advances recorded beat %d: %s" % [label, index, next.code]):
			return false
		if not finished:
			check(runner.current_scene() == scene and runner.beat_index == index + 1 and runner.current_beat() == scene.beats[index + 1],
				"%s reuses its directive and increments the cursor at beat %d" % [label, index])
		check(is_same(world.ports, ports) and is_same(world.facility_visit, visit) and world.tick == frozen_tick,
			"%s preserves untouched world objects and the clock at beat %d" % [label, index])
		if cold_runner != null:
			var cold_next := cold_runner.advance_beat("", beat.beat_id)
			check(cold_next.ok and cold_next.code == next.code and cold_runner.beat_index == runner.beat_index
				and cold_world.to_dict() == world.to_dict(), "%s resumes identically after disk load at beat %d" % [label, index])
	return true


func _finish_scene(runner: Runner) -> bool:
	var scene := runner.current_scene()
	if scene == null:
		return false
	for index in range(runner.beat_index, scene.beats.size()):
		var beat: Directive.DialogueBeat = scene.beats[index]
		if runner.motion_pending() and not runner.complete_motion(beat.beat_id):
			return false
		if not runner.advance_beat("", beat.beat_id).ok:
			return false
	return true


func _branch_and_cold_save() -> void:
	var world := CampaignState.create("ali", 91)
	var bus := Bus.new()
	var runner := Runner.new(world, bus)
	var denied_gate := func(_snapshot: Dictionary) -> Bus.GateDecision: return Bus.GateDecision.new(false, "qa_closed")
	bus.register_gate(Bus.CAMPAIGN_GATE, &"qa", 0, &"closed", denied_gate)
	check(runner.on_game_start() == null and runner.last_error == "qa_closed" and runner.story_flags().sequence == 0,
		"a pack gate can veto a real trigger before any scene token is issued")
	bus.unregister_gate(Bus.CAMPAIGN_GATE, &"qa", &"closed")
	bus.register_gate(Bus.CAMPAIGN_GATE, &"qa", 0, &"music", func(_snapshot: Dictionary) -> Bus.GateDecision:
		return Bus.GateDecision.new(true, "", {"bgm_key": "town_86"})
	)
	var opening := runner.on_game_start()
	if not check(opening != null and opening.bgm_key == "town_86" and runner.motion_pending(),
			"ringing the same lifecycle trigger after gate approval succeeds with its presentation modifier"):
		return
	runner.complete_motion(runner.current_beat().beat_id)
	var motion_save := _cold_world(world, "acknowledged motion")
	if not check(motion_save != null and Runner.new(motion_save).current_scene() != null
			and not Runner.new(motion_save).motion_pending(), "disk round trip preserves a completed motion gate before dialogue advance"):
		return
	var legacy := world.to_dict()
	legacy.flags.story_flags.active.directive = opening.to_dict()
	var legacy_world := State.new()
	var rebound := Runner.new()
	check(legacy_world.from_dict(legacy) and rebound.bind_world(legacy_world)
		and rebound.current_scene().to_dict() == opening.to_dict() and not rebound.motion_pending()
		and JSON.stringify(legacy_world.flags.story_flags.active.directive).contains('"seconds_us"'),
		"earlier saves with seconds resume at the same beat and migrate timings to integers")
	if not check(_finish_scene(runner), "Ali completes the real opening dialogue and motion"):
		return
	world.tick = 0
	check(Router.try_enter(world, 2, 2, 1).code == "closed" and runner.current_scene() == null and not world.has_active_visit(),
		"a closed shipyard creates no visit or story scene")
	world.tick = 16
	if not check(Router.try_enter(world, 2, 2, 1).ok, "Ali reaches the shipyard through the real entrance"):
		return
	var received: Array[Bus.Event] = []
	bus.register_event(Bus.ROOM_ENTERED, &"qa", 0, &"observe", func(event: Bus.Event) -> void: received.append(event))
	var nested: Array[Dictionary] = []
	bus.register_event(Bus.ROOM_ENTERED, &"qa", 1, &"probe", func(event: Bus.Event) -> void:
		nested.append({"scene": runner.accept_event(event), "bound": runner.bind_world(world), "beat": runner.advance_beat().code})
	)
	bus.emit_event(Bus.ROOM_ENTERED, "host/door/%d" % world.visit_sequence, {"port": 2, "slot": 2, "visit_id": world.visit_sequence})
	bus.unregister_event(Bus.ROOM_ENTERED, &"qa", &"probe")
	check(nested == [{"scene": null, "bound": false, "beat": "reentrant_dispatch"}],
		"runner commands remain blocked inside room event delivery")
	var repairs := runner.accept_event(received[0]) if not received.is_empty() else null
	if not check(repairs != null and repairs.scene_id == "ali/repairs" and received.size() == 1,
			"forwarding a committed door event triggers the scene without redelivering the event"):
		if repairs == null:
			return
	if not check(_finish_scene(runner) and Router.leave(world).ok and Router.try_enter(world, 2, 4, 1).ok,
			"repair scene completion opens the inn branch on the next actual visit"):
		return
	var lodging := runner.on_room_enter(2, 4, {"day": 999, "tick": 99, "visit_id": -1})
	if not check(lodging != null and lodging.scene_id == "ali/lodging", "inn entry returns the choice scene"):
		return
	var notified := received[-1].payload
	check(notified.get("day") == world.elapsed_days and notified.get("tick") == world.tick and notified.get("visit_id") == world.visit_sequence,
		"room event metadata comes from the committed world, even with stale caller details")
	for index in lodging.beats.size() - 1:
		if not check(runner.advance_beat().ok, "mapped inn scene advances to choice %d" % index):
			return
	var beat := runner.current_beat()
	var before := world.to_dict()
	check(beat.source == "story_zh" and not beat.text.is_empty() and beat.choices.size() == 2,
		"mapped dialogue couples both persisted choice IDs to translated text")
	check(runner.advance_beat().code == "choice_required" and runner.advance_beat("unknown").code == "invalid_choice"
		and world.to_dict() == before, "missing or unknown choice cannot consume the beat or affect the world")
	var cold := _cold_world(world, "pending choice")
	if cold == null:
		return
	var resumed := Runner.new(cold)
	if not check(resumed.current_scene() != null and resumed.current_beat().to_dict() == beat.to_dict(),
			"cold runner restores the original decision and both choices"):
		return
	var live_choice := runner.advance_beat("accept", beat.beat_id)
	var cold_choice := resumed.advance_beat("accept", beat.beat_id)
	check(live_choice.ok and cold_choice.ok and live_choice.scene != null and live_choice.scene.scene_id == "ali/lodging_accept"
		and live_choice.scene.to_dict() == cold_choice.scene.to_dict() and world.cash == before.cash + 500
		and world.to_dict() == cold.to_dict(), "the same choice credits gold once and chains to an identical branch after cold read")
	check(runner.advance_beat("accept", beat.beat_id).code == "stale_beat" and world.cash == before.cash + 500,
		"a duplicate choice cannot credit its reward again")
	_invalid_saves(runner, before)
	_repeat_room_visit(world, runner)


func _invalid_saves(runner: Runner, valid_save: Dictionary) -> void:
	var bound_scene := runner.current_scene()
	for field in ["pending", "cast", "choices", "context", "rom_id"]:
		var broken := valid_save.duplicate(true)
		var progress: Dictionary = broken.flags.story_flags
		var beat: Dictionary = progress.active.directive.beats[progress.active.index]
		match field:
			"pending": progress.pending = {"kind": "duel"}
			"cast": progress.active.directive.cast = [false]
			"choices": beat.choices = [false]
			"context": progress.active.context.erase("slot")
			"rom_id": beat.rom_id = []
		var damaged := State.new()
		check(damaged.from_dict(broken) and not runner.bind_world(damaged) and runner.last_error == "invalid_story_state"
			and runner.current_scene() == bound_scene, "malformed story %s fails binding without replacing the valid world" % field)


func _repeat_room_visit(world: CampaignState, runner: Runner) -> void:
	world.story_flags.completed["tavern"] = {"day": 0, "visit_id": 0, "choice": ""}
	world.story_flags.completed["first_sail"] = {"day": 0, "visit_id": 0, "choice": ""}
	world.cash = 12_000
	if not check(_finish_scene(runner) and Router.leave(world).ok and Router.try_enter(world, 2, 1, 1).ok,
			"later repayment fixture enters a fresh tavern visit"):
		return
	var repayment := runner.on_room_enter(2, 1)
	if not check(repayment != null and repayment.scene_id == "ali/repay_tavern", "repeatable route recognizes the eligible tavern visit"):
		return
	for index in repayment.beats.size() - 1:
		if not check(runner.advance_beat().ok, "repayment advances toward its choice at %d" % index):
			return
	check(runner.advance_beat("wait", runner.current_beat().beat_id).ok and _finish_scene(runner)
		and runner.on_room_enter(2, 1) == null, "a repeatable route does not start twice in the same visit")
	check(Router.leave(world).ok and Router.try_enter(world, 2, 1, 1).ok
		and runner.on_room_enter(2, 1) != null and runner.current_scene().scene_id == "ali/repay_tavern",
		"the same repeatable route can start again after a new room entry")


func _story_combat() -> void:
	# Seed completed milestones to reach later triggers while keeping real combat, facility and save APIs.
	var catalina := CampaignState.create("catalina", 7)
	var runner := Runner.new(catalina)
	runner.on_game_start()
	if not check(_finish_scene(runner), "Catalina opener completes before the sea fixture"):
		return
	catalina.story_flags.completed.warrant = {"day": 0, "visit_id": 0, "choice": ""}
	catalina.port_id = -1
	var intercept := runner.on_sea_day_tick()
	if not check(intercept != null and intercept.scene_id == "catalina/first_intercept" and _finish_scene(runner),
			"sea-day notification activates the first intercept"):
		return
	check(runner.pending_combat() == {"kind": "battle", "id": "catalina_intercept_one"},
		"the scene schedules the combat profile from campaign_routes.json")
	var cold := _cold_world(catalina, "pending story battle")
	if cold == null:
		return
	runner = Runner.new(cold)
	var id := cold.flagship_id
	var battle := runner.begin_pending_battle({"formation": {id: {"cell": Vector2i(0, 0), "heading": 0}}})
	if not check(battle != null and battle.snapshot().mission_id == "catalina_intercept_one"
			and battle.snapshot().enemy_ids.size() == Routes.data.battles.catalina_intercept_one.ships.size(),
			"cold pending battle builds the complete configured enemy fleet"):
		return
	check(battle.retreat().ok, "native edge retreat produces a real campaign battle result")
	var result := runner.settle_battle(battle)
	if not check(result.ok and result.scene != null and result.scene.scene_id == "catalina/chase_one",
			"committed battle automatically activates its outcome continuation"):
		return
	check(_finish_scene(runner) and runner.pending_combat().is_empty() and runner.on_battle_finished(cold.flags.last_battle) == null
		and runner.story_flags().seen_results.has(result.battle_id), "battle continuation clears pending combat and ignores replay")

	var otto := CampaignState.create("otto", 7)
	_boost_admiral(otto)
	var duel_runner := Runner.new(otto)
	duel_runner.on_game_start()
	if not check(_finish_scene(duel_runner), "Otto opener completes before the duel fixture"):
		return
	otto.story_flags.completed.first_pier = {"day": 0, "visit_id": 0, "choice": ""}
	otto.story_flags.completed.palace_entry = {"day": 0, "visit_id": 0, "choice": ""}
	otto.officers["md_crew_075"].stats.merge({"体力": 1, "剑术": 0, "勇气": 0}, true)
	var entry := Router.try_enter(otto, 29, 1, 1)
	if not check(entry.ok, "Otto enters the actual tavern before the duel"):
		return
	var story := duel_runner.on_room_enter(29, 1)
	if not check(story != null and story.scene_id == "otto/matthew" and _finish_scene(duel_runner),
			"tavern scene schedules the story duel"):
		return
	var duel := duel_runner.begin_pending_duel(7)
	if not check(duel != null and duel.snapshot().continuation_id == "otto_matthew"
			and _finish_duel(duel).get("outcome") == "win", "the story duel uses the queued officer and actual card exchanges"):
		return
	var settled := duel_runner.settle_duel(duel)
	if not check(settled.ok and settled.scene != null and settled.scene.scene_id == "otto/matthew_win",
			"duel settlement routes the actual winner to its translated continuation"):
		return
	check(_finish_scene(duel_runner) and duel_runner.pending_combat().is_empty() and duel_runner.current_scene() != null
		and duel_runner.current_scene().scene_id == "otto/matthew_joins" and _finish_scene(duel_runner)
		and otto.officers["md_crew_075"].role == "vice" and otto.officers["md_crew_075"].vessel_id == otto.flagship_id,
		"duel continuation completes recruitment and preserves the pre-provisioned officer assignment")


func _route_tables() -> void:
	var recordings := {}
	for recording: Dictionary in Choreography.data.scenes:
		recordings[recording.scene_id] = true
	var total := 0
	for captain: String in OPENINGS:
		var routes: Array = Routes.data.routes[captain]
		var ids := {}
		for route: Dictionary in routes:
			ids[route.id] = true
		check(ids.size() == routes.size() and routes.size() > 0, "%s has unique route IDs" % captain)
		total += routes.size()
		for route: Dictionary in routes:
			var references: Array = route.get("after", []) + route.get("before", []) + route.get("any_after", [])
			if route.has("next"):
				references.append(route.next)
			for choice: Dictionary in route.get("choices", []):
				if choice.has("next"):
					references.append(choice.next)
			var linked := references.all(func(id: String) -> bool: return ids.has(id))
			var recorded := not route.has("choreography") or recordings.has(route.choreography)
			check(linked and recorded and CampaignData.rule(captain, route.id) == route, "%s/%s resolves its route and choreography references" % [captain, route.id])
	check(total == 304, "six routes cover all 304 configured story scenes and transitions")
	var stats := Runner.source_counts()
	var stages := 0
	for captain: String in OPENINGS:
		stages += Stages.data.stages[captain].size()
	check(stats == {"messages": 4451, "stages": stages, "choreography_scenes": 25,
		"choreography_beats": 267, "campaign_maps": 6}, "campaign catalog indexes all existing text, chapter and choreography assets")
	for key: String in Routes.data.battles:
		var world := _world()
		var encounter := CampaignData.encounter(key)
		var battle := Battle.start(world, encounter, {"mission_id": key})
		check(battle != null and battle.snapshot().mission_id == key and battle.snapshot().enemy_ids.size() == encounter.ships.size(),
			"configured battle %s builds all of its ships through the combat API" % key)
