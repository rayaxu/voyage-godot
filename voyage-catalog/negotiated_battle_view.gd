extends "res://naval_battle_view.gd"

signal settlement_requested

const HexBattle := preload("res://uw2_core/combat/hex_battle_engine.gd")
const World := preload("res://uw2_core/world_state.gd")
const COURSES := ["左", "左下", "右下", "右", "右上", "左上"]
const RECEIPTS := {"moved": "已移动战舰。", "turned": "已转舵。", "ordered": "已下令。",
	"duel_refused": "对方拒绝单挑。", "retreated": "舰队已撤离。", "turn_ended": "已结束本回合。",
	"escort_ordered": "已向僚舰下令。"}

var _engine: HexBattle
var _captain_id: String
var _active_id := "flagship"
var _board_size: Vector2i
var _commands: Dictionary[String, Callable] = {}


func open_battle(engine: HexBattle, captain_id: String) -> void:
	_engine = engine
	_captain_id = captain_id
	selected.connect(_act)
	_refresh_battle("双方舰队已进入战场。")


func _refresh_battle(log: String) -> void:
	var state := _engine.snapshot()
	_board_size = state.size
	var players := _view_fleet(state.player_ids, state.ships)
	var enemies := _view_fleet(state.enemy_ids, state.ships)
	var actions: Array[Dictionary] = []
	_commands.clear()
	if not state.duel.is_empty():
		state.duel.opponent_name = "generic"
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
		"turn": state.round, "battle_clock": -1, "log": log, "result": state.outcome,
		"actions": actions, "duel": state.duel}, true, _captain_id)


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
	_add_moves(actions, ship)


func _add_moves(actions: Array[Dictionary], ship: Dictionary) -> void:
	var seen := {ship.cell: true}
	for reach: Dictionary in _engine.reachable(_active_id):
		if seen.has(reach.cell):
			continue
		seen[reach.cell] = true
		var path: Array = reach.path
		var caption: String = "驶向" + COURSES[int(path[0])] if path.size() == 1 else ""
		_add_order(actions, "move_%d" % seen.size(), caption, _engine.move_path.bind(_active_id, path))
		actions.back().merge({"cell": _chart_cell(reach.cell), "chart_only": path.size() > 1})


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
	var command: Callable = _commands.get(id, Callable())
	var result: Dictionary = command.call() if command.is_valid() else {"ok": false, "code": "invalid_order"}
	_refresh_battle(str(RECEIPTS.get(result.code, "指令已执行。" if result.ok else "当前无法执行这项指令。")))


func settlement_failed(message: String) -> void:
	_refresh_battle(message)


func apply_result(state: World) -> Dictionary:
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
		fleet.append(ship.merged({"cell": _chart_cell(ship.cell), "type": ship.model_id,
			"ammo": int(ship.supplies.ammo) / World.SUPPLY_SCALE}, true))
	return fleet


## The tactical model uses odd-column offsets. The chart draws axial hexes.
static func _chart_cell(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.y - (cell.x >> 1), cell.x)


func _on_chart(cell: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, _board_size).has_point(Vector2i(cell.y, cell.x + (cell.y >> 1)))
