extends SceneTree

const Battle := preload("res://naval_battle.gd")
const View := preload("res://naval_battle_view.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var profile := _profile()
	var battle := Battle.new(profile)
	var state := battle.snapshot()
	_check(state.player_fleet.size() == 4 and state.enemy_fleet.size() == 20, "20 hostile ships deploy in expanded battles")
	_check(state.enemy_fleet.filter(func(ship): return ship.reserve).size() == 5, "five enemies are held in reserve")
	_check(state.player_fleet.filter(func(ship): return ship.reserve).size() == 1, "one friendly ship is held in reserve")
	_check(not _has_action(battle, "ship_3") and not _has_action(battle, "fire_19"), "reserve ships cannot be controlled or attacked")
	_check(_has_action(battle, "wing_1_screen") and battle.act("wing_1_screen"), "first squadron can be delegated to screen")
	_check(not _has_action(battle, "ship_1") and _has_action(battle, "ship_2"), "other squadron retains individual control")
	_check(battle.act("hold") and not battle.act("hold") and battle.snapshot().turn == 1, "a ship has one action per round")
	_check(battle.act("ship_2") and battle.act("hold") and battle.act("wing_2_advance") and battle.act("wing_2_direct"), "orders can be changed mid-round")
	_check(battle.act("ship_2") and not battle.act("hold"), "changing orders cannot grant an extra action")
	var restored := _round_trip(battle)
	_check(restored != null and restored.snapshot() == battle.snapshot(), "orders, deployment and spent actions survive old JSON representation")
	if restored == null:
		quit(1)
		return
	_check(battle.act("end_round") and restored.act("end_round"), "round can end explicitly")
	_check(restored.snapshot() == battle.snapshot(), "delegated movement and enemy turn replay deterministically")
	_check(battle.snapshot().enemy_fleet[19].reserve, "reinforcements stay out until scheduled round")
	_check(battle.act("end_round"), "second round ends")
	state = battle.snapshot()
	_check(state.turn == 3 and not state.enemy_fleet[19].reserve and not state.player_fleet[3].reserve, "both fleets receive reinforcements in round three")
	_check(state.log.contains("增援") and _has_action(battle, "hold"), "arrival is reported and direct orders reset")

	var test_view := View.new()
	test_view.size = Vector2(960, 540)
	root.add_child(test_view)
	test_view.show_battle(battle, true, "joao")
	await process_frame
	_check(test_view.find_child("BattlefieldTitle", true, false) != null, "battle view exposes battlefield title")
	_check(test_view.find_child("end_round", true, false) is Button, "battle view exposes end-round command")
	test_view.queue_free()

	var reef_save := battle.save_state()
	reef_save.active_ship = 0
	reef_save.player.cell = [14, 10]
	var reef_battle := Battle.new()
	_check(reef_battle.restore_state(reef_save), "reef movement fixture restores")
	_check(not _has_action(reef_battle, "move_east"), "reef blocks movement on the chart")
	reef_save.player.cell = [15, 10]
	_check(not Battle.new().restore_state(reef_save), "save rejects a ship on a reef")
	var forced := battle.save_state()
	forced.enemy.hull = 0
	var continuing := Battle.new()
	_check(continuing.restore_state(forced) and continuing.snapshot().result == "", "sinking hostile flagship leaves surviving ships in the fight")
	for ship: Dictionary in forced.enemy_escorts:
		ship.hull = 0
	forced.result = "win"
	forced.resolution = "fleet_defeated"
	var won := Battle.new()
	_check(won.restore_state(forced), "finished full-fleet defeat restores")
	var settlement := won.claim_settlement()
	_check(settlement.enemy_hulls.size() == 20 and settlement.enemy_crews.size() == 20 and won.claim_settlement().is_empty(), "settlement covers all hulls and can be claimed once")

	profile.erase("battlefield")
	var ordinary := Battle.new(profile)
	_check(ordinary.snapshot().enemy_fleet.size() == Battle.FLEET_LIMIT and not ordinary.snapshot().has("battlefield"), "ordinary battles respect the original fleet limit")
	_check(ordinary.act("hold") and ordinary.snapshot().turn == 2 and _round_trip(ordinary) != null, "ordinary turns and JSON saves retain original behavior")
	_simulate()
	print("Expanded naval battle checks: %d, failures: %d" % [_checks, _failures])
	quit(int(_failures > 0))


func _profile() -> Dictionary:
	var crews := []
	var enemies := []
	for index in 3:
		crews.append(_ship("ally_%d" % index, 110, 76, 32, 28))
	for index in 19:
		enemies.append(_ship("enemy_%d" % index, 38, 18, 8, 8))
	return {"mode": "fleet", "duel_seed": 492, "player": _ship("flagship", 186, 135, 60, 40),
		"enemy": _ship("enemy_flagship", 74, 40, 28, 18), "player_escorts": crews, "enemy_escorts": enemies,
		"battlefield": {"theatre": "reef_passage", "arrival_turn": 3, "reserve_player": 1, "reserve_enemy": 5}}


func _ship(id: String, hull: int, crew: int, guns: int, ammo: int) -> Dictionary:
	return {"id": id, "name": id, "type": "md_ship_9", "hull": hull, "crew": crew,
		"guns": guns, "ammo": ammo, "movement": 2}


func _round_trip(model: Battle) -> Battle:
	var restored := Battle.new()
	return restored if restored.restore_state(JSON.parse_string(JSON.stringify(model.save_state()))) else null


func _has_action(model: Battle, id: String) -> bool:
	return model.actions().any(func(action): return action.id == id)


func _simulate() -> void:
	var profile := _profile()
	profile.duel_seed = 878
	for ship: Dictionary in [profile.player] + profile.player_escorts:
		ship.tactics = {"combat": 35, "gunner": 1, "leadership": 85, "sword": 80}
	var battle := Battle.new(profile)
	battle.act("wing_1_advance")
	battle.act("wing_2_advance")
	var combat_round := 0
	for round_index in 40:
		var state := battle.snapshot()
		if not state.result.is_empty():
			break
		var target_cell: Vector2i = state.player.cell
		var target_distance := 100
		for ship: Dictionary in state.enemy_fleet:
			if ship.hull > 0 and ship.crew > 0 and not ship.reserve:
				var gap := Battle.Tactics.distance(ship.cell, state.player.cell)
				if gap < target_distance:
					target_cell = ship.cell
					target_distance = gap
		var best := ""
		var distance := 100
		for action in battle.actions():
			if action.id.begins_with("board_"):
				best = action.id
				break
			if action.id.begins_with("fire_"):
				best = action.id
				distance = 0
			if action.has("cell"):
				var gap := Battle.Tactics.distance(action.cell, target_cell)
				if gap < distance:
					distance = gap
					best = action.id
		if not best.is_empty():
			battle.act(best)
			if _has_action(battle, "head_move_east"):
				battle.act("head_move_east")
		if _has_action(battle, "end_round"):
			battle.act("end_round")
		if battle.snapshot().player.hull < 186 and combat_round == 0:
			combat_round = round_index + 1
		var reloaded := _round_trip(battle)
		if reloaded == null:
			_check(false, "simulated battle remains savable at round %d" % (round_index + 1))
			return
	_check(combat_round > 0 and combat_round <= 8 and battle.snapshot().result in ["win", "loss"], "large reef encounter reaches combat and resolves in forty rounds")
	print("20-ship simulation first hull loss round %d, resolved %s at round %d; remaining: %d ships, player %s hull %s crew" %
		[combat_round, battle.snapshot().result, battle.snapshot().turn, battle.snapshot().enemy_fleet.filter(func(ship): return ship.hull>0 and ship.crew>0).size(), battle.snapshot().player.hull, battle.snapshot().player.crew])


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(description)
