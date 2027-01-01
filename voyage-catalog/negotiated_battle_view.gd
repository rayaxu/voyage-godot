extends "res://naval_battle_view.gd"

signal settlement_requested
signal controls_rebuilt

const HexBattle := preload("res://uw2_core/combat/hex_battle_engine.gd")
const World := preload("res://uw2_core/world_state.gd")
const COURSES := ["北", "东北", "东南", "南", "西南", "西北"]
const RECEIPTS := {"moved": "已移动战舰。", "turned": "已转舵。", "ordered": "已下令。",
	"boarded": "船员已登上敌舰。", "fired": "火炮已向敌舰开火。",
	"duel_refused": "敌方水手挡住了去路。", "retreated": "舰队已撤离。", "turn_ended": "已结束本回合。",
	"escort_ordered": "已向僚舰下令。"}

var _engine: HexBattle
var _captain_id: String
var _active_id := "flagship"
var _board_size: Vector2i
var _commands: Dictionary[String, Callable] = {}


func _overview_dimensions() -> Vector2i:
	return _board_size


func open_battle(engine: HexBattle, captain_id: String) -> void:
	_engine = engine
	_active_id = engine.snapshot().player_ids[0]
	_captain_id = captain_id
	selected.connect(_act)
	_refresh_battle("双方舰队已进入战场。")


func _refresh_battle(log: String) -> void:
	var state := _engine.snapshot()
	if state.outcome == "win" and _state.get("result", "") != "win" and is_inside_tree():
		var score = get_tree().get_first_node_in_group("voyage_music")
		if score != null:
			score.battle_result("win", not _engine.result().captured_ids.is_empty())
	_board_size = state.size
	var players := _view_fleet(state.player_ids, state.ships)
	var enemies := _view_fleet(state.enemy_ids, state.ships)
	var actions: Array[Dictionary] = []
	_commands.clear()
	if not state.duel.is_empty():
		state.duel.opponent_name = "generic"
		if state.mission_id == "amazon":
			var captain: Dictionary = state.ships[state.enemy_ids[0]].captain
			state.duel.opponent_name = "amazon"
			state.duel.hostile_name = captain.name
			state.duel.portrait_id = captain.id
		state.duel.joao_score = state.duel.player_balance
		state.duel.antonio_score = state.duel.enemy_balance
		if not state.duel.last_exchange.is_empty():
			state.duel.last_exchange.score_change = state.duel.last_exchange.balance_change
		for index in state.duel.cards.size():
			_commands["card_%d" % index] = _engine.select_duel_card.bind(index)
	elif state.outcome.is_empty():
		_build_commands(actions, state)
	_show_battle_state({"player": players[0], "enemy": enemies[0], "player_fleet": players,
		"enemy_fleet": enemies, "active_ship": state.player_ids.find(_active_id), "fleet_mode": true,
		"turn": state.round, "battle_clock": -1, "log": _summary_log(state, log), "result": state.outcome, "resolution": state.reason,
		"actions": actions, "duel": state.duel,
		"courses": (players + enemies).map(func(s): return int(s.heading)),
		"boarding_blocked": _boarding_blocked(state.ships[_active_id])}, true, _captain_id)
	controls_rebuilt.emit()


func _boarding_blocked(ship: Dictionary) -> String:
	if ship.acted:
		return "本舰本轮已经攻击"
	if HexBattle._fighting_crew(ship) == 0:
		return "没有可投入接舷的船员"
	return "本舰当前无法接舷"


func _build_commands(actions: Array[Dictionary], state: Dictionary) -> void:
	var ships: Dictionary = state.ships
	if ships[_active_id].status != "afloat":
		_active_id = state.player_ids[0]
	var ship: Dictionary = ships[_active_id]
	_add_order(actions, "end_turn", "结束回合", _engine.end_turn)
	for index in state.player_ids.size():
		var id: String = state.player_ids[index]
		if id != _active_id and ships[id].status == "afloat":
			_add_order(actions, "ship_%d" % index, "指挥 " + str(ships[id].name), _select_ship.bind(id))
	if ship.acted:
		return
	if _active_id != state.player_ids[0]:
		_add_order(actions, "order_attack", "僚舰进攻", _engine.escort_order.bind(_active_id, "attack"))
		_add_order(actions, "order_guard", "僚舰护卫", _engine.escort_order.bind(_active_id, "guard_flagship"))
	else:
		_add_order(actions, "surrender", "降旗投降", _engine.surrender)
	if _engine._edge_distance(ship.cell) == 0:
		_add_order(actions, "retreat", "撤出战场", _engine.retreat.bind(_active_id))
	for index in state.enemy_ids.size():
		var target_id: String = state.enemy_ids[index]
		var target: Dictionary = ships[target_id]
		if target.status != "afloat":
			continue
		if _engine._can_fire(ship, target, ship):
			_add_order(actions, "fire_%d" % index, "炮击 " + str(target.name), _engine.cannon.bind(_active_id, target_id))
		if HexBattle.hex_distance(ship.cell, target.cell) == 1:
			if HexBattle._fighting_crew(ship) > 0:
				_add_order(actions, "board_%d" % index, "接舷 " + str(target.name), _engine.board.bind(_active_id, target_id))
			if _active_id == state.player_ids[0] and index == 0:
				_add_order(actions, "challenge_duel", "邀战单挑", _engine.challenge_duel.bind(_active_id, target_id))
	for course in range(6):
		var cost := _engine.movement_cost(_active_id, course)
		if course != ship.heading and cost >= 0 and cost <= ship.movement_left:
			_add_order(actions, "turn_%d" % course, "转向" + COURSES[course], _engine.turn.bind(_active_id, course))
	_add_moves(actions, ship, state)


func _add_moves(actions: Array[Dictionary], ship: Dictionary, state: Dictionary) -> void:
	var seen := {ship.cell: true}
	for reach: Dictionary in _engine.reachable(_active_id):
		if seen.has(reach.cell):
			continue
		seen[reach.cell] = true
		var path: Array = reach.path
		_add_order(actions, "move_%d" % seen.size(), "驶入海格", _engine.move_path.bind(_active_id, path))
		actions.back().cell = reach.cell
		actions.back().path = path
		var preview := {}
		if HexBattle._fighting_crew(ship) > 0:
			for id: String in state.enemy_ids:
				var other: Dictionary = state.ships[id]
				if other.status != "afloat": continue
				if HexBattle.hex_distance(reach.cell, other.cell) == 1:
					preview[other.cell] = "board"
				elif _engine._can_fire(ship, other, reach):
					preview[other.cell] = "fire"
		actions.back().preview = preview


func _add_order(actions: Array[Dictionary], id: String, caption: String, command: Callable) -> void:
	_commands[id] = command
	actions.append({"id": id, "label": caption})


func _select_ship(ship_id: String) -> Dictionary:
	_active_id = ship_id
	return {"ok": true, "code": "ordered"}


func _act(id: String) -> void:
	if id == "fleet_finish":
		settlement_requested.emit()
		return
	if presenting(): return
	if is_instance_valid(_map) and is_inside_tree(): _engine.watch_turn()
	var command: Callable = _commands.get(id, Callable())
	var result: Dictionary = command.call() if command.is_valid() else {"ok": false, "code": "invalid_order"}
	if play_turn(_engine.turn_log): await turn_finished
	_refresh_battle(str(RECEIPTS.get(result.code, "指令已执行。" if result.ok else "当前无法执行这项指令。")))


func settlement_failed(message: String) -> void:
	_refresh_battle(message)


## The negotiated engine requires a broadside at range two or greater.
## Explain missing orders using that engine's firing arc and ammunition unit.
func _firing_note(foe:Dictionary) -> String:
	var vessel:=_active_ship()
	if vessel.acted:return "本舰本轮已攻击"
	if foe.get("status","")!="afloat":return "敌舰已失去战力"
	var gap:=HexBattle.hex_distance(vessel.cell,foe.cell)
	if gap==1:return _boarding_blocked(vessel)
	var gun:Dictionary=HexBattle.Battery.CANNONS.get(vessel.gun_kind,{})
	if gun.is_empty() or not vessel.guns:return "本舰未装炮"
	if HexBattle._fighting_crew(vessel)<=0:return "战斗班无人"
	if vessel.supplies.ammo<HexBattle.AMMO_PER_SALVO:return "弹药已尽"
	if gap>int(gun.range):return "超出%d格炮程"%int(gun.range)
	if not HexBattle.in_firing_arc(vessel.cell,foe.cell,vessel.heading,gun.range):
		return "请侧舷对敌"
	return "本舰暂无攻击机会"


func _reason_to_close() -> String:
	var closest:Dictionary={}
	var best:=1000
	var ship:=_active_ship()
	for foe:Dictionary in _state.enemy_fleet:
		if foe.get("status","")!="afloat":continue
		var distance:=HexBattle.hex_distance(ship.cell,foe.cell)
		if distance<best:
			closest=foe
			best=distance
	if closest.is_empty():return "没有可攻击的敌舰"
	var note:=_firing_note(closest)
	if note=="本舰本轮已攻击":return note
	if note in ["本舰未装炮","弹药已尽"]:return note+"　接舷须相邻"
	if note=="战斗班无人":return "战斗班无人　无法接舷或开炮"
	return "最近敌舰%d格　%s"%[best,note]


func _summary_log(state: Dictionary, log: String) -> String:
	if state.mission_id != "amazon" or state.outcome != "win": return log
	if state.reason == "enemy_withdrew": return "敌方撤离，未获战利金。"
	return "海战获胜，战利金 %d 枚" % _engine.prize_gold()


func _add_settlement(parent: Control, offer: bool, tint: Color) -> void:
	var result := _engine.result()
	if not offer or result.mission_id != "amazon" or result.outcome != "win" or result.captured_ids.is_empty():
		super._add_settlement(parent, offer, tint)
		return
	var fleet := _engine.snapshot()
	var capacity := mini(result.captured_ids.size(), mini(World.FLEET_LIMIT - fleet.player_ids.size(), fleet.player_ids.size()))
	_accepting_actions = true
	var summary := "俘获 %d 艘，可收编 %d 艘" % [result.captured_ids.size(), capacity]
	var heading := _add_label(parent, "BattleOutcome", summary, 17, tint)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var finish := _command_button("fleet_finish", "放弃收编" if capacity > 0 else "确认战果", true)
	parent.add_child(finish)
	finish.call_deferred("grab_focus")
	if capacity <= 0: return
	_command_dock = _add_command_dock(parent)
	_command_dock.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_command_dock.custom_minimum_size.y = 98
	var menu := _add_order_grid(_command_dock, 2)
	var chosen: Array[String] = []
	for id: String in result.captured_ids:
		var ship: Dictionary = fleet.ships[id]
		var option := _tactile_button("take_" + id, "%s · %d" % [ship.name, ship.hull])
		option.toggle_mode = true
		menu.add_child(option)
		option.toggled.connect(func(on: bool) -> void:
			if on and chosen.size() >= capacity:
				option.set_pressed_no_signal(false)
				return
			if not _engine.choose_prize(id, "recruit" if on else "abandon").ok:
				option.set_pressed_no_signal(not on)
				return
			if on: chosen.append(id)
			else: chosen.erase(id)
			finish.text = "放弃收编" if chosen.is_empty() else "确认收编 %d 艘" % chosen.size()
		)


func final_enemy_hulls() -> Array:
	var final:=_engine.snapshot()
	return final.enemy_ids.map(func(id):return int(final.ships[id].hull))

func apply_result(state: World) -> Dictionary:
	if _engine.result().get("mission_id") == "amazon":
		return _engine.apply_result(state)
	var slots := World.FLEET_LIMIT - state.ships.size()
	var result := _engine.result()
	for ship_id: String in result.get("captured_ids", []):
		if slots <= 0:
			break
		if _engine.choose_prize(ship_id, "recruit").ok:
			slots -= 1
	return _engine.apply_result(state)


@warning_ignore("integer_division")
static func _view_fleet(ids: Array, ships: Dictionary) -> Array[Dictionary]:
	var fleet: Array[Dictionary] = []
	for id: String in ids:
		var ship: Dictionary = ships[id]
		fleet.append(ship.merged({"type": ship.model_id,
			"ammo": int(ship.supplies.ammo) / World.SUPPLY_SCALE}, true))
	return fleet


func _on_chart(cell: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, _board_size).has_point(cell)
