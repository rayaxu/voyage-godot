extends SceneTree

const OpeningScene := preload("res://opening.tscn")
const OpeningView := preload("res://opening_view.gd")
const Game := preload("res://joao_opening.gd")
const Battle := preload("res://naval_battle.gd")
const BattleView := preload("res://naval_battle_view.gd")
const Hex := preload("res://uw2_core/combat/hex_battle_engine.gd")
const Replay := preload("res://tests/replay_input.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Replay.isolate_helm()
	root.size = Vector2i(960, 540)
	var opening := OpeningScene.instantiate() as OpeningView
	var game := Game.new()
	game.location = "pier"
	game._ship = true
	game._enrico = true
	game._sailors = 28
	game.configure_campaign_flagship("coastal_caravel")
	game._set_ship_supply(0, "food", 100)
	game._set_ship_supply(0, "water", 100)
	_check(game.act("sail") and game.act("confirm_sail"), "fixture sails from Lisbon")
	opening.game = game
	opening.page = "play"
	root.add_child(opening)
	opening.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _layout()
	await _ordinary_battle(opening)

	game.fleet_battle = null
	opening._render()
	await _layout()
	var world := opening._runtime_bridge.sync_from_legacy(game, opening.sea)
	for md in [true, false]:
		opening.md_ui.switch(md)
		await _layout()
		for x in [14, 15]:
			await _negotiated_battle(opening, world, Vector2i(x, 14))

	opening.free()
	print("Naval battle cursor checks: %d, failures: %d" % [_checks, _failures])
	quit(int(_failures > 0))


func _ordinary_battle(opening: OpeningView) -> void:
	var player := {"cell": [6, 5], "name": "玩家旗舰", "movement": 3, "crew": 90, "guns": 12, "ammo": 9}
	var battle := Battle.new({"mode": "fleet", "player": player, "enemy": {"cell": [19, 19]}})
	var view := await _mount(opening, battle)
	var start := battle.snapshot()
	_check(view.is_cursor_active() and view._map.has_focus(), "keyboard focus starts on the battle chart")
	_check(view.find_child("move_north", true, false) == null, "directional movement menu is absent")
	await _key(KEY_UP)
	_check(view._cursor_cell == Vector2i(6, 4) and battle.snapshot() == start, "one keypress moves the cursor only")
	await _key(KEY_ESCAPE)
	_check(view.is_cursor_active() and view._cursor_cell==view._focus_cell() and battle.snapshot()==start, "cancel removes one leg without moving the ship")
	await _key(KEY_ESCAPE)
	_check(not view.is_cursor_active() and battle.snapshot() == start, "cancel at origin returns to orders without movement")
	await _key(KEY_ENTER)
	await _key(KEY_UP)
	await _key(KEY_ENTER)
	view = opening.find_child("FleetBattle", true, false) as BattleView
	_check(battle.snapshot().player.cell == Vector2i(6, 4) and battle.snapshot().choose_heading,
		"confirm sails exactly one selected cell with a three-cell movement allowance")
	await _key(KEY_UP)
	await _key(KEY_ENTER)
	_check(not battle.snapshot().choose_heading and battle.snapshot().turn == 2, "heading selection also uses the chart")

	battle = Battle.new({"mode": "fleet", "player": player, "enemy": {"cell": [19, 19]},
		"enemy_escorts": [{"cell": [7, 5], "name": "敌方僚舰", "crew": 28}]})
	view = await _mount(opening, battle)
	await _key(KEY_RIGHT)
	_check(view._cursor_cell == Vector2i(7, 5) and view._cursor_orders[view._cursor_cell].id == "board_1",
		"adjacent enemy escort gets the boarding action even when cannon is available")
	var crew: int = battle.snapshot().enemy_fleet[1].crew
	await _key(KEY_ENTER)
	_check(battle.snapshot().enemy_fleet[1].crew < crew, "confirm boards the selected escort")

	opening.md_ui.switch(true)
	battle = Battle.new({"mode": "fleet", "player": player, "enemy": {"cell": [6, 4], "crew": 28}})
	view = await _mount(opening, battle)
	await _pad(JOY_BUTTON_DPAD_UP)
	_check(view._cursor_cell == Vector2i(6, 4), "D-pad moves the ordinary battle cursor")
	crew = battle.snapshot().enemy.crew
	await _pad(JOY_BUTTON_A)
	_check(not view.is_cursor_active() and battle.snapshot().enemy.crew == crew, "A cancels without boarding")
	await _pad(JOY_BUTTON_B)
	await _pad(JOY_BUTTON_DPAD_UP)
	await _pad(JOY_BUTTON_B)
	_check(battle.snapshot().enemy.crew < crew, "B confirms boarding in the default MD layout")


func _negotiated_battle(opening: OpeningView, world, from: Vector2i) -> void:
	var target := Hex.neighbor(from, 2)
	var enemy := {"id": "test_enemy", "model_id": "md_ship_02", "ammo": 0, "crew": 28, "cell": [target.x, target.y]}
	var engine := Hex.start(world, {"ships": [enemy]}, {"formation": {
		world.flagship_id: {"cell": [from.x, from.y], "heading": 0}}, "seed": 368, "enemy_duels": false})
	if not _check(engine != null, "negotiated encounter starts"):
		return
	opening._start_negotiated_battle(engine, 1)
	await _layout()
	var view := opening._negotiated_battle
	_check(view._focus_cell() == from and view._state.enemy.cell == target, "both hulls keep their engine coordinates")
	for direction in 6:
		var point := Hex.neighbor(from, direction)
		var projected := view._project_cell(point, Vector2.ZERO, 1.0) - view._project_cell(from, Vector2.ZERO, 1.0)
		if opening.md_ui.enabled:
			var offsets := [Vector2(0,-16), Vector2(16,-8), Vector2(16,8),
				Vector2(0,16), Vector2(-16,8), Vector2(-16,-8)]
			_check(projected * 16 == offsets[direction], "MD odd-column offsets, both parities")
		else:
			_check(is_equal_approx(projected.length(), 1.0), "engine neighbor shares a projected hex edge")
		var a := view._hex_outline(Vector2.ZERO, 1.0)
		var b := view._hex_outline(projected, 1.0)
		var shared := 0
		for x in a:
			for y in b:
				if x.distance_to(y) < 0.002: shared += 1
		_check(shared == 2, "neighbor shares two corners, no gaps")
	var north := Hex.neighbor(from, 0)
	if _check(view._cursor_orders.has(north), "negotiated board exposes forward movement"):
		await _key(KEY_UP)
		await _key(KEY_ESCAPE)
		_check(engine.snapshot().ships[world.flagship_id].cell == from, "cancel preserves negotiated ship position")
		await _key(KEY_ENTER)
	var before := engine.snapshot()
	view._layout_view()
	var point := view._map.get_global_transform_with_canvas() * view._project_cell(target, view._view_origin, view._view_scale)
	var hover := InputEventMouseMotion.new()
	hover.position = point
	hover.global_position = point
	root.push_input(hover, true)
	await _layout()
	_check(view._cursor_cell == target and view._cursor_status.text.contains("接舷"), "hover over engine neighbor exposes boarding")
	if from.x & 1:
		await _pad(JOY_BUTTON_A)
		await _pad(JOY_BUTTON_B)
		await _pad(JOY_BUTTON_DPAD_RIGHT)
		await _pad(JOY_BUTTON_DPAD_DOWN)
		_check(view._cursor_cell == target, "D-pad reaches an offset neighbor on the negotiated board")
		await _pad(JOY_BUTTON_B)
	else:
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			click.position = point
			click.global_position = point
			root.push_input(click, true)
		await _layout()
	var after := engine.snapshot()
	_check(after.ships[world.flagship_id].acted and after.ships.test_enemy.crew < before.ships.test_enemy.crew,
		"confirming an adjacent projected enemy boards its ship")
	opening._close_negotiated_battle()
	opening._render()
	await _layout()


func _mount(opening: OpeningView, battle: Battle) -> BattleView:
	opening.game.fleet_battle = battle
	opening._render()
	await _layout()
	return opening.find_child("FleetBattle", true, false) as BattleView


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await _layout()


func _pad(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 42
		event.button_index = button
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await _layout()
	var until := Time.get_ticks_msec() + 1000
	while Time.get_ticks_msec() < until:
		var focused := root.gui_get_focus_owner()
		if focused == null or not focused.has_meta("md_hands") or not focused.get_meta("md_hands").cancelling: break
		await process_frame



func _layout() -> void:
	while root.has_meta(&"naval_playback"): await process_frame
	for frame in 3:
		await process_frame


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
	return condition
