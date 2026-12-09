extends "joao_pursuit_playthrough.gd"

const DRAW_CARDS := [5, 3, 0, 1, 1, 4, 0, 2, 4, 1, 0, 3, 2, 3, 5, 5, 0, 4, 4, 0]
const DRAW_SCORE := 55


func _run() -> void:
	save_directory = OS.get_environment("VOYAGE_TEST_SLOT_DIR")
	if save_directory.is_empty():
		printerr("An isolated VOYAGE_TEST_SLOT_DIR is required")
		quit(1)
		return
	_open()
	match OS.get_environment("VOYAGE_THIRD_TEST_SEGMENT"):
		"legacy-auto":
			_click("继续自动存档")
			_check_checkpoint()
		"legacy-manual":
			_click("读取即时存档")
			for page in range(2, 9):
				_check_pursuit(8, "second_reunion", page)
				_click("继续")
			_check_checkpoint()
		"same-day-return":
			_same_day_return()
		"sail-to-third":
			_sail_to_third()
		"resume-third":
			_resume_third()
		"resume-at-sea":
			_resume_at_sea()
		"duel-first-card":
			_duel_first_card()
		"duel-loss", "duel-win":
			_duel_result(OS.get_environment("VOYAGE_THIRD_TEST_SEGMENT").trim_prefix("duel-"))
		"duel-draw":
			_duel_draw()
		"restore-maneuver":
			_restore_maneuver()
		"restore-rematch":
			_restore_rematch()
		"recover-loss":
			_recover_loss()
		"accept-prize":
			_resolve_prize(true)
		"restore-aftermath":
			_restore_aftermath()
		"decline-prize":
			_resolve_prize(false)
		"restore-rename":
			_click("继续自动存档")
			_check_prize("曙光号")
		_:
			_check(false, "Unknown VOYAGE_THIRD_TEST_SEGMENT")
	print("Third pursuit segment, ", OS.get_environment("VOYAGE_THIRD_TEST_SEGMENT"), ": ", errors, " errors")
	_close()
	quit(1 if errors else 0)


func _check_pursuit(stage: int, scene: String, page: int) -> void:
	if view.game == null:
		_check(false, "No game loaded")
		return
	var pursuit = view.game.pursuit
	_check(pursuit.stage == stage and pursuit.scene == scene and pursuit.page == page,
		"Expected stage %d scene '%s' page %d, found %s" % [stage, scene, page, pursuit.save_state()])


func _check_checkpoint() -> void:
	_check_pursuit(9, "", 0)
	if view.game == null:
		return
	var game = view.game
	_check(game.location == "pier" and game.crown.stage == 6 and game.adventure_fame == 8220,
		"Expected the genuine 0.8.0 Lisbon checkpoint")


func _same_day_return() -> void:
	_click("继续自动存档")
	_check_checkpoint()
	if errors:
		return
	var days: int = view.game.to_save().sea_days
	depart()
	_check_pursuit(10, "", 0)
	_click("停靠里斯本")
	_check_pursuit(10, "", 0)
	_check(view.game.location == "pier" and view.game.to_save().sea_days == days,
		"Immediate return should be an ordinary Lisbon arrival")


func _sail_to_third() -> void:
	_click("继续自动存档")
	_check_checkpoint()
	if errors:
		return
	var days: int = view.game.to_save().sea_days
	provision()
	depart()
	_check_pursuit(10, "", 0)
	# The westward detour puts the port-office entry at the ROM replay's noon.
	if not travel([[59.6, 358], [72, 358], [72, 402]]):
		return
	_check(view.game.to_save().sea_days > days, "Cross at least one midnight at sea")
	_click("停靠马德拉")
	_check_pursuit(10, "", 0)
	_click("去酒馆")
	_check_pursuit(10, "", 0)
	_click("回到马德拉街头")
	_click("去出港所")
	_check(view.game.seville_tick == 24, "Expected noon as in ROM replay, found tick %d" % view.game.seville_tick)
	for page in 2:
		_check_pursuit(10, "third_pier", page)
		_click("继续")
	_check_pursuit(10, "third_pier", 2)
	_click("即时存档")


func _resume_third() -> void:
	_click("读取即时存档")
	for page in range(2, 6):
		_check_pursuit(10, "third_pier", page)
		_click("继续")
	_check_pursuit(11, "", 0)
	_check(view.game.location == "madeira_room" and view.game.seville_slot == 3,
		"Expected Madeira port office after the dialogue ends")
	if errors:
		return
	depart()
	_check(view.game.is_at_sea(), "Depart Madeira before the challenge")
	for page in 2:
		_check_pursuit(11, "third_departure", page)
		_click("继续")
	_check_pursuit(11, "third_departure", 2)
	_click("即时存档")


func _resume_at_sea() -> void:
	_click("读取即时存档")
	_check(view.game != null and view.game.is_at_sea(), "Restore the departure dialogue at sea")
	for page in range(2, 5):
		_check_pursuit(11, "third_departure", page)
		if page == 4:
			seed(20261201)
		_click("继续")
	_check_pursuit(12, "", 0)
	_check_duel()
	_click("即时存档")


func _check_duel() -> Array[Node]:
	if view.game == null or not view.game.pursuit.in_duel():
		_check(false, "Expected Catalina's duel")
		return []
	var panel = view.find_child("CatalinaDuel", true, false)
	if panel == null:
		_check(false, "Catalina's duel controls missing")
		return []
	var cards: Array[Node] = panel.find_children("Card*", "Button", true, false)
	_check(cards.size() == 6, "Expected six duel cards, found %d" % cards.size())
	return cards


func _duel_first_card() -> void:
	_click("读取即时存档")
	var cards := _check_duel()
	if errors:
		return
	var before: Dictionary = view.game.pursuit.duel.snapshot()
	_check(before.phase == "defense" and before.round == 1 and before.joao_weapon == "波刃剑",
		"Catalina attacks first, with João retaining the sword from the old save")
	cards[0].pressed.emit()
	var after: Dictionary = view.game.pursuit.duel.snapshot()
	_check(after.phase == "attack" and not after.last_exchange.is_empty(), "The first player card must resolve")
	_click("即时存档")
	var snapshot := FileAccess.open(save_directory.path_join("duel-snapshot.json"), FileAccess.WRITE)
	_check(snapshot != null, "Write sidecar with expected duel hand and scores")
	if snapshot != null:
		snapshot.store_string(JSON.stringify(after))


func _duel_result(expected: String) -> void:
	_click("读取即时存档")
	if _check_duel().is_empty():
		return
	var snapshot_path := save_directory.path_join("duel-snapshot.json")
	if FileAccess.file_exists(snapshot_path):
		var actual := JSON.stringify(view.game.pursuit.duel.snapshot())
		_check(actual == FileAccess.get_file_as_string(snapshot_path), "Cold restore changed duel cards or score")
	var balance: int = view.game.balance
	var position: Dictionary = view.sea.ship_state()
	for move in 20:
		if not view.game.pursuit.in_duel():
			break
		var cards := _check_duel()
		if errors:
			return
		cards[_duel_card(expected == "win")].pressed.emit()
	_check(not view.game.pursuit.in_duel(), "Complete Catalina's duel")
	var result_scene := "catalina_" + expected
	_check_pursuit(13, result_scene, 0)
	_check(view.game.balance == balance + (100 if expected == "win" else 0), "Check the gold award")
	_check(view.game.piracy_fame == (1500 if expected == "win" else 1000), "Check MD piracy fame award")
	_check(view.sea.ship_state() == position, "Ship position changed during the duel")
	if errors:
		return
	var pages := 4 if expected == "win" else 2
	for page in pages:
		_check_pursuit(13, result_scene, page)
		_click("继续")
	if expected == "win":
		_check_pursuit(13, result_scene, 4)
	else:
		_check_pursuit(15, "", 0)
		_check(view.game.voyage_lost, "A loss ends the voyage")
	_click("即时存档")


func _recover_loss() -> void:
	_click("读取即时存档")
	_check_pursuit(15, "", 0)
	if errors:
		return
	_check(view.game.voyage_lost, "Defeat state must survive a cold restart")
	_click("读取出港前存档")
	_check_pursuit(11, "", 0)
	_check(view.game.location == "madeira_room" and view.game.seville_slot == 3 and not view.game.voyage_lost,
		"Recovery should return to the Madeira port office before the fight")


func _duel_draw() -> void:
	_click("读取即时存档")
	for index in DRAW_CARDS:
		var cards := _check_duel()
		if errors:
			return
		cards[index].pressed.emit()
	_check_pursuit(16, "", 0)
	_check(view.game.pursuit.tactical_score == DRAW_SCORE, "Ten rounds should carry 55 stamina into the maneuver")
	_click("即时存档")


func _restore_maneuver() -> void:
	_click("读取即时存档")
	_check_pursuit(16, "", 0)
	if errors:
		return
	_check(view.game.pursuit.tactical_score == DRAW_SCORE, "Cold load changed the maneuver stamina")
	_click("机动，与敌舰拉开距离")
	_check_pursuit(16, "catalina_rematch", 0)
	_click("即时存档")


func _restore_rematch() -> void:
	_click("读取即时存档")
	_check_pursuit(16, "catalina_rematch", 0)
	if errors:
		return
	_check(view.game.pursuit.tactical_score == DRAW_SCORE, "Cold load changed the rematch stamina")
	_click("继续")
	_check_duel()
	if errors:
		return
	var state: Dictionary = view.game.pursuit.duel.snapshot()
	_check(state.joao_score == DRAW_SCORE and state.antonio_score == 200 - DRAW_SCORE,
		"Both duelists keep their stamina for the rematch")
	_check(state.round == 1 and state.phase == "defense", "The new ten-round duel starts with Catalina attacking")


func _check_prize(expected: String) -> void:
	_check_pursuit(14, "", 0)
	if view.game != null:
		_check(view.game.prize_ship_name == expected, "Unexpected prize ship name")


func _resolve_prize(accept: bool) -> void:
	_click("读取即时存档")
	_check_pursuit(13, "catalina_win", 4)
	if errors:
		return
	var position: Dictionary = view.sea.ship_state()
	var balance: int = view.game.balance
	_click("编入舰队" if accept else "放弃俘获船")
	_check_pursuit(13, "catalina_aftermath", 0)
	_check(view.game.prize_ship_name == ("拉·雷亚尔号" if accept else ""), "The selected prize outcome applies once")
	_check(view.game.balance == balance, "Taking or declining the prize must not award gold again")
	_check(view.game.piracy_fame == 1500, "Victory fame survives cold restore and capture choice")
	_check(view.sea.ship_state() == position, "Ship position changed after the prize choice")
	_click("继续")
	_check_pursuit(13, "catalina_aftermath", 1)
	if accept:
		_click("即时存档")
	else:
		_click("继续")
		_check_prize("")
		_check(view.sea.ship_state() == position, "Ship position changed after the aftermath")


func _restore_aftermath() -> void:
	_click("读取即时存档")
	_check_pursuit(13, "catalina_aftermath", 1)
	if errors:
		return
	var position: Dictionary = view.sea.ship_state()
	_click("继续")
	_check_prize("拉·雷亚尔号")
	_check(view.sea.ship_state() == position, "Ship position changed after the aftermath")
	_click("停靠马德拉")
	_click("去出港所")
	var fields: Array = view.find_children("*", "LineEdit", true, false).filter(
		func(field: LineEdit): return field.text == view.game.prize_ship_name)
	_check(fields.size() == 1, "A captured ship should be renamable at a port office")
	if errors:
		return
	fields[0].text = "曙光号"
	_click("更改船名")
	_check_prize("曙光号")


func _duel_card(prefer_high_score: bool) -> int:
	var duel = view.game.pursuit.duel
	var state: Dictionary = duel.save_state()
	var best_index := 0
	var best_score := -1 if prefer_high_score else 201
	# Evaluate each legal card on an isolated model, then play the selected card through the UI.
	for index in 6:
		var replay = duel.get_script().new(0, {}, "catalina")
		if not replay.restore_state(state) or not replay.choose(index):
			_check(false, "Failed to replay a Catalina card")
			return 0
		var score: int = replay.snapshot().joao_score
		if (prefer_high_score and score > best_score) or (not prefer_high_score and score < best_score):
			best_index = index
			best_score = score
	return best_index
