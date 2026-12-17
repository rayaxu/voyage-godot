extends "res://naval_battle_view.gd"

signal settlement_requested
signal controls_rebuilt

const HexBattle := preload("res://uw2_core/combat/hex_battle_engine.gd")
const World := preload("res://uw2_core/world_state.gd")
const COURSES := ["左", "左下", "右下", "右", "右上", "左上"]
const RECEIPTS := {"moved": "已移动战舰。", "turned": "已转舵。", "ordered": "已下令。",
	"duel_refused": "敌方水手挡住了去路。", "retreated": "舰队已撤离。", "turn_ended": "已结束本回合。",
	"escort_ordered": "已向僚舰下令。"}

var _engine: HexBattle
var _captain_id: String
var _active_id := "flagship"
var _board_size: Vector2i
var _commands: Dictionary[String, Callable] = {}


func open_battle(engine: HexBattle, captain_id: String) -> void:
	_engine = engine
	_active_id = engine.snapshot().player_ids[0]
	_captain_id = captain_id
	selected.connect(_act)
	_refresh_battle("双方舰队已进入战场。")


func _refresh_battle(log: String) -> void:
	var state := _engine.snapshot()
	_cursor_command = ""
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
		"actions": actions, "duel": state.duel}, true, _captain_id)
	controls_rebuilt.emit()


# The same legal destinations as touch. B closes the chart; shoulders
# move focus off the Move tab to the individual turn and move orders.
var _cursor_command := ""


func _set_command_page(page: CommandPage) -> void:
	_cursor_command = ""
	super._set_command_page(page)


func _using_move_tab() -> bool:
	return _command_page == CommandPage.MOVE and _moves_visible() and is_instance_valid(_command_tabs) \
		and not is_instance_valid(_inspection) and get_viewport().gui_get_focus_owner() == _command_tabs.get_node("MoveTab")


func steer_cursor(axis: Vector2) -> bool:
	if not _using_move_tab() or axis == Vector2.ZERO: return false
	var here := _focus_cell()
	var options := {"": here}
	for order: Dictionary in _state.actions:
		if order.has("cell"): options[order.id] = order.cell
	if options.size() == 1: return false
	var origin := _project_cell(options[_cursor_command], Vector2.ZERO, 1.0)
	var best := INF
	var choice := _cursor_command
	for key: String in options:
		var delta := _project_cell(options[key], Vector2.ZERO, 1.0) - origin
		if delta.dot(axis) < 0.45 or delta.length_squared() > 1.1: continue
		var score := -delta.dot(axis) + absf(origin.x + delta.x - _project_cell(here, Vector2.ZERO, 1.0).x) * 0.01
		if score < best:
			choice = key
			best = score
	_cursor_command = choice
	_map.queue_redraw()
	return true


func confirm_cursor() -> bool:
	if _cursor_command.is_empty() or not _using_move_tab(): return false
	_select(_cursor_command)
	return true


func _draw_chart() -> void:
	super._draw_chart()
	if not _using_move_tab() or _cursor_command.is_empty(): return
	for order: Dictionary in _state.actions:
		if order.id == _cursor_command:
			var point := _project_cell(order.cell, _view_origin, _view_scale)
			var hex := _hex_outline(point, _view_scale * 0.88)
			_map.draw_colored_polygon(hex, Color(1, 0.66, 0.1, 0.55))
			hex.append(hex[0])
			_map.draw_polyline(hex, Color.WHITE, 3.0)
			return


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
		fleet.append(ship.merged({"cell": _chart_cell(ship.cell), "type": ship.model_id,
			"ammo": int(ship.supplies.ammo) / World.SUPPLY_SCALE}, true))
	return fleet


## The tactical model uses odd-column offsets. The chart draws axial hexes.
static func _chart_cell(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.y - (cell.x >> 1), cell.x)


func _on_chart(cell: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, _board_size).has_point(Vector2i(cell.y, cell.x + (cell.y >> 1)))
