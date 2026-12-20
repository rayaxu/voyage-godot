extends SceneTree
## Run through the GPU with --rendering-method gl_compatibility --audio-driver Dummy.

const OpeningScene := preload("res://opening.tscn")
const OpeningView := preload("res://opening_view.gd")
const Game := preload("res://joao_opening.gd")
const Sea := preload("res://lisbon_sea.gd")
const Battle := preload("res://naval_battle.gd")
const BattleView := preload("res://naval_battle_view.gd")
var capture_dir := ProjectSettings.globalize_path("user://qa/sea-battle")
const PC := Vector2i(960, 540)
const WIDESCREEN := Vector2i(1158, 540)
const MD_BLUE := Color("#0044ac")

var _viewport: SubViewport
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	if DisplayServer.get_name() == "headless":
		_check(false, "GPU mode is required for the two captures")
		_finish()
		return
	create_timer(45.0).timeout.connect(func():
		_check(false, "QA timed out")
		_finish()
	)
	print("GPU: ", RenderingServer.get_video_adapter_name())
	_check(DirAccess.make_dir_recursive_absolute(capture_dir) == OK, "capture directory is available")
	_viewport = SubViewport.new()
	_viewport.size = PC
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	var game := Game.new()
	game.location = "pier"
	game._ship = true
	game._enrico = true
	game._sailors = 20
	game.configure_campaign_flagship("coastal_caravel")
	game._set_ship_supply(0, "food", 100)
	game._set_ship_supply(0, "water", 100)
	game.sailing_weather.seed = 1
	_check(game.act("sail") and game.act("confirm_sail") and game.is_at_sea(), "first Lisbon departure")
	game.seville_tick = 28
	var opening := OpeningScene.instantiate() as OpeningView
	opening.game = game
	opening.page = "play"
	_viewport.add_child(opening)
	opening.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The opener loads display preferences during _ready. Sample the native colors.
	opening.crt = false
	opening._update_display()
	if await _test_sea(opening):
		await _test_battle(opening)
	opening.free()
	await _settle()
	_finish()


func _test_sea(opening: OpeningView) -> bool:
	await _settle()
	var sea: Sea = opening.sea
	if not _check(is_instance_valid(sea), "live Lisbon scene mounts the sea chart"):
		return false
	sea.set_physics_process(false)
	var visible := sea._visible_chart()
	var chart := sea._map_rect()
	var hull := sea._ship_draw_rect(sea._project(sea.ship_position(), chart), chart.size / visible.size)
	_check(visible.size.y == 24.0 and visible.size.y <= 26.0 and is_equal_approx(visible.size.aspect(), chart.size.aspect()),
		"PC chart uses 24 rows and square world cells (%s)" % visible.size)
	_check(sea.ship_position() == Sea.ANCHORAGE and sea._is_water(sea.ship_position())
		and chart.has_point(sea._project(Sea.PORT, chart)) and not visible.has_point(Sea.SEVILLE),
		"Lisbon's coast and harbor frame the first sailing cell")
	_check(hull.get_center().is_equal_approx(chart.get_center()) and hull.size.y >= 39.0,
		"16×16 flagship envelope is centered and at least 39 px tall (%s)" % hull.size)
	var sea_image := await _readback("Lisbon chart")
	if sea_image != null:
		_check(_matches_flagship(sea_image, sea, hull), "flagship is sharp at the original sprite's opaque pixel centers")
		_save_capture(sea_image, "r10-sea-md-scale-pc.png")

	_viewport.size = WIDESCREEN
	await _settle()
	sea = opening.sea
	sea.set_physics_process(false)
	var wide := sea._visible_chart()
	var wide_chart := sea._map_rect()
	_check(wide.size.y == 24.0 and wide.size.x > visible.size.x
		and is_equal_approx(wide.size.aspect(), wide_chart.size.aspect()), "19.3:9 adds longitude at the same scale")
	var fixed := Sea.ANCHORAGE
	var before := sea._project(fixed, wide_chart)
	var start := sea.ship_position()
	sea._advance(Vector2.LEFT, 0.25, true)
	var after := sea._project(fixed, sea._map_rect())
	var traveled := start.x - sea.ship_position().x
	var expected := wide_chart.size.x / wide.size.x * traveled
	_check(traveled > 0.0 and traveled < 1.0 and absf(after.x - before.x - expected) < 0.02,
		"the camera follows a fractional-cell helm move")
	sea.depart_from("lisbon")
	_viewport.size = PC
	await _settle()
	return true


func _matches_flagship(image: Image, sea: Sea, hull: Rect2) -> bool:
	var sheet := Sea.SHIP_SPRITES.get_image()
	var sprite := sea._ship_sprite(sea.ship_heading(), int(sea._sail_phase))
	var matched := 0
	var total := 0
	for y in 16:
		for x in 16:
			var pixel := Vector2i(x, y)
			var color := sheet.get_pixelv(Vector2i(sprite.position) + pixel)
			if color.a < 1.0:
				continue
			var local := hull.position + (Vector2(pixel) + Vector2.ONE * 0.5) * hull.size / 16.0
			var projected := Vector2i(sea.get_global_transform_with_canvas() * local)
			total += 1
			if _close_color(image.get_pixelv(projected), color, 0.07):
				matched += 1
	return total > 0 and float(matched) / total >= 0.94


func _profile() -> Dictionary:
	return {
		"mode": "fleet", "duel_variant": "generic", "duel_seed": 903,
		"sunset_enabled": true, "start_clock": 31,
		"player": {"cell": [6, 3], "type": "coastal_caravel", "name": "赫尔墨斯二号",
			"commander": "约翰·法雷尔", "hull": 32, "hull_max": 36, "crew": 20, "guns": 8, "ammo": 24},
		"player_escorts": [{"cell": [4, 3], "type": "nao", "name": "圣加布里埃尔号", "commander": "罗科",
			"hull": 54, "hull_max": 60, "crew": 32, "guns": 12, "ammo": 10}],
		"enemy": {"cell": [7, 8], "type": "md_ship_10", "name": "葡萄牙旗舰",
			"commander": "拉斐尔·塞拉诺", "hull": 60, "hull_max": 66, "crew": 80, "guns": 16, "ammo": 30},
		"enemy_escorts": [
			{"cell": [3, 8], "type": "brigantine", "name": "海燕号", "commander": "菲利佩"},
			{"cell": [6, 9], "type": "barcha", "name": "南风号", "commander": "迪奥戈"},
			{"cell": [8, 10], "type": "caravela_latina", "name": "晨星号", "commander": "曼努埃尔"},
			{"cell": [4, 11], "type": "md_ship_06", "name": "信使号", "commander": "安东尼奥"},
		],
	}


func _mount_battle(opening: OpeningView, battle: Battle) -> BattleView:
	opening.game.sailing_weather.direction = 3
	opening.game.sailing_weather.strength = 5
	opening.game.fleet_battle = battle
	opening._render()
	await _settle()
	return opening.find_child("FleetBattle", true, false) as BattleView


func _test_battle(opening: OpeningView) -> void:
	var profile := _profile()
	var battle := Battle.new(profile)
	var view := await _mount_battle(opening, battle)
	if not _check(is_instance_valid(view), "live encounter mounts the tactical battle"):
		return
	var initial := battle.save_state()
	var actions: Array[String] = []
	view.selected.connect(func(id: String): actions.append(id))
	var tabs := {"MoveTab": "移动", "AttackTab": "攻击", "InformationTab": "情报", "TacticsTab": "作战"}
	for tab_name: String in tabs:
		var tab := view.find_child(tab_name, true, false) as Button
		_check(tab != null and tab.is_visible_in_tree() and tab.text == tabs[tab_name],
			"tactical category %s is visible" % tabs[tab_name])
	_check(_label_text(view, "BattleClock") == "15:30"
		and _label_text(view, "WindReading") == "吹向东南　风力 5"
		and is_instance_valid(view.find_child("WindNeedle", true, false)), "parchment clock and compass read battle time and wind")
	_check(_label_text(view, "SelectedShip") == "01  赫尔墨斯二号"
		and _label_text(view, "ShipCondition") == "耐久 32/36　船员 20"
		and _label_text(view, "ShipArmament") == "火炮 8　弹药 24", "selected hull, crew, guns and ammunition appear on the panel")

	var moves := battle.actions().filter(func(order: Dictionary) -> bool: return order.has("cell"))
	var direction := view.find_child(str(moves[0].id), true, false) as Button
	_check(direction == null and view.is_cursor_active(), "the battle opens with the chart cursor and no directional move buttons")
	var destination := _chart_point(view, moves[0].cell)
	var root_image := await _readback("tactical command root")
	if root_image != null:
		var blue_sample := Rect2i(Vector2i(view._map.get_global_rect().position) + Vector2i(14, 14), Vector2i(90, 65))
		_check(_count_color(root_image, blue_sample, MD_BLUE, 0.01) > 3500
			and _count_color(root_image, blue_sample, Color("#075bc3"), 0.05) > 150,
			"GPU board has MD blue water and crisp wave texture")
		_check(_count_color(root_image, _around(destination, 3), BattleView.CHART_BRASS, 0.035) > 4,
			"the opening chart marks legal movement destinations")
		_check(_fleet_badges(root_image, view, battle.snapshot().player_fleet)
			and _fleet_badges(root_image, view, battle.snapshot().enemy_fleet), "all visible hulls carry numbered badges")
	_click(_chart_point(view, battle.snapshot().player.cell))
	_check(actions.is_empty() and battle.save_state() == initial, "selecting the active hull does not spend a move")
	if _press(view, "AttackTab"):
		await _settle()
		_check(view._aiming and view._attacks.is_empty() and not view._command_dock.visible
			and view.find_child("challenge_flagship", true, false) == null and "射程" in view._cursor_status.text,
			"Attack indicates an empty range on the map and withholds an ineligible duel")
		_check(view.cancel_cursor() and view._command_tabs.get_node("AttackTab").has_focus(), "cancel restores attack focus")
	if _press(view, "MoveTab"):
		await _settle()
		_check(view._moves_visible() and view._map.has_focus(), "Move returns focus to the chart cursor")
		var move_image := await _readback("Move category")
		if move_image != null:
			var gold := true
			for move: Dictionary in moves:
				gold = gold and _count_color(move_image, _around(_chart_point(view, move.cell), 3), BattleView.CHART_BRASS, 0.035) > 4
			_check(gold, "all legal destinations have gold marks in Move mode")
			_save_capture(move_image, "r10-naval-battle-md-pc.png")

	await _test_inspection(view, battle)
	_check(actions.is_empty() and battle.save_state() == initial, "inspection switches sides and closes without emitting an order")
	if _press(view, "MoveTab"):
		await _settle()
		_click(_chart_point(view, moves[0].cell))
		await _settle()
		_check(actions == [moves[0].id] and battle.snapshot().player.cell == moves[0].cell
			and battle.snapshot().choose_heading, "live board click dispatches the original move and opens heading selection")
		view = opening.find_child("FleetBattle", true, false) as BattleView
		if _check(is_instance_valid(view) and view.is_cursor_active(), "the chart cursor preserves the heading step"):
			var north := Battle.Tactics.step(battle.snapshot().player.cell, 0)
			_click(_chart_point(view, north))
			await _settle()
			view = opening.find_child("FleetBattle", true, false) as BattleView
			_check(battle.snapshot().turn == 2 and _label_text(view, "BattleClock") == "16:00", "a completed maneuver advances the clock by half an hour")

	await _test_attack_and_tactics(opening, profile)


func _test_inspection(view: BattleView, battle: Battle) -> void:
	if not _press(view, "InformationTab"):
		return
	await _settle()
	var sheet := view.find_child("BattleInfoSheet", true, false) as Control
	if not _check(sheet != null and sheet.is_visible_in_tree() and not view._moves_visible(), "information opens a modal fleet sheet"):
		return
	var state := battle.snapshot()
	_check(_fleet_rows(sheet, state.player_fleet), "own fleet lists every hull, max hull, crew, guns, ammo and commander")
	if _press(sheet, "EnemyFleetTab"):
		await _settle()
		_check(_fleet_rows(sheet, state.enemy_fleet), "enemy fleet shows the same detail for every ship")
	_click(view.get_global_rect().position + Vector2(20, 20), MOUSE_BUTTON_RIGHT)
	await _settle()
	_check(view.find_child("BattleInfoSheet", true, false) == null, "right-click closes inspection")
	if _press(view, "InformationTab"):
		await _settle()
		_press(view, "CloseBattleInfo")
		await _settle()
		_check(view.find_child("BattleInfoSheet", true, false) == null, "返回 closes inspection")


func _fleet_rows(sheet: Control, ships: Array) -> bool:
	for index in ships.size():
		var ship: Dictionary = ships[index]
		var values := ["%02d  %s" % [index + 1, ship.name], "%d/%d" % [ship.hull, ship.hull_max],
			str(ship.crew), str(ship.guns), str(ship.ammo), str(ship.commander)]
		for column in values.size():
			if _label_text(sheet, "Vessel%d_%d" % [index + 1, column]) != values[column]:
				return false
	return true


func _fleet_badges(image: Image, view: BattleView, ships: Array) -> bool:
	for index in ships.size():
		var ship: Dictionary = ships[index]
		var badge := view._badge_rect(_chart_point(view, ship.cell), view._view_scale, index + 1)
		var interior := Rect2i(badge.grow(-2))
		if _count_color(image, interior, Color("#fff4c9"), 0.12) < 2:
			return false
	return true


func _test_attack_and_tactics(opening: OpeningView, profile: Dictionary) -> void:
	profile.enemy.cell = [7, 3]
	profile.player_escorts.clear()
	for index in 9:
		profile.player_escorts.append({"cell": [index + 1, 1], "name": "护航舰 %d" % (index + 2),
			"type": "nao", "commander": "菲利佩"})
	var battle := Battle.new(profile)
	var copy := Battle.new()
	_check(copy.restore_state(battle.save_state())
		and copy.snapshot().player_fleet[9].commander == "菲利佩", "ship commanders survive a battle save and restore")
	var view := await _mount_battle(opening, battle)
	if not _check(is_instance_valid(view), "adjacent flagship battle mounts"):
		return
	var fleet_image := await _readback("ten-ship formation")
	if fleet_image != null:
		_check(_fleet_badges(fleet_image, view, battle.snapshot().player_fleet), "all ten own hulls are visible and numbered, including 10")
	if _press(view, "InformationTab"):
		await _settle()
		var rows := view.find_child("FleetInspectionRows", true, false) as ScrollContainer
		var last := view.find_child("Vessel10_5", true, false) as Label
		if _check(rows != null and last != null and rows.get_v_scroll_bar().visible, "ten-ship inspection can scroll"):
			rows.ensure_control_visible(last)
			await _settle()
			_check(rows.get_global_rect().encloses(last.get_global_rect()) and last.text == "菲利佩",
				"the last ship's commander scrolls fully into the inspection sheet")
		_press(view, "CloseBattleInfo")
		await _settle()
	if _press(view, "TacticsTab"):
		await _settle()
		var retreat := view.find_child("retreat", true, false) as Button
		_check(view.find_child("hold", true, false) is Button and retreat != null and retreat.disabled
			and retreat.text == "全速撤退", "Tactics offers hold and shows the edge requirement for retreat")
	if _press(view, "AttackTab"):
		await _settle()
		_check(view.is_cursor_active() and view._aiming and view._cursor_cell == battle.snapshot().enemy.cell
			and view.find_child("fire_0",true,false) == null and view.find_child("board_0",true,false) == null,
			"Attack targets an actual hull without a target list")
		_check("接舷" in view._cursor_status.text and view.cycle_ship() and "炮击" in view._cursor_status.text
			and view.cycle_ship() and "单挑" in view._cursor_status.text, "an adjacent flagship offers boarding, cannon and an eligible duel at one cell")
		if view.confirm_cursor():
			await _settle()
			var deck := opening.find_child("Card6", true, false)
			_check(not battle.snapshot().duel.is_empty() and deck is Button, "the live Duel command opens deck cards")

	profile.player.cell = [0, 0]
	profile.enemy.cell = [7, 8]
	battle = Battle.new(profile)
	view = await _mount_battle(opening, battle)
	if _press(view, "MoveTab"):
		await _settle()
		var moves := battle.actions().filter(func(order: Dictionary) -> bool: return order.has("cell"))
		_click(_chart_point(view, moves[0].cell))
		await _settle()
		_check(battle.snapshot().player.cell == moves[0].cell, "the edge-of-board chart selects a legal move")
	battle = Battle.new(profile)
	view = await _mount_battle(opening, battle)
	if _press(view, "TacticsTab"):
		await _settle()
		if _press(view, "hold"):
			await _settle()
			_check(battle.snapshot().turn == 2 and battle.snapshot().player.cell == Vector2i.ZERO,
				"hold spends a turn without moving the flagship")
	battle = Battle.new(profile)
	view = await _mount_battle(opening, battle)
	if _press(view, "TacticsTab"):
		await _settle()
		if _press(view, "retreat"):
			await _settle()
			_check(battle.snapshot().result == "retreat" and opening.find_child("fleet_finish", true, false) is Button,
				"edge retreat preserves the battle settlement action")
			_check(_label_text(opening, "BattleOutcome") == "我方舰队已撤离",
				"retreat settlement reports which fleet withdrew")


func _chart_point(view: BattleView, cell: Vector2i) -> Vector2:
	view._layout_view()
	return view._map.get_global_rect().position + view._project_cell(cell, view._view_origin, view._view_scale)


func _settle() -> void:
	while _viewport.has_meta(&"naval_playback"): await process_frame
	for frame in 4:
		await process_frame


func _readback(title: String) -> Image:
	await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	return image if _check(image != null and image.get_size() == PC, "%s returns a 960×540 GPU image" % title) else null


func _save_capture(image: Image, filename: String) -> void:
	var path := capture_dir.path_join(filename)
	_check(image.save_png(path) == OK, "saved " + path)


func _label_text(parent: Node, label_name: String) -> String:
	var label := parent.find_child(label_name, true, false) as Label if is_instance_valid(parent) else null
	return label.text if label != null else ""


func _press(parent: Node, button_name: String) -> bool:
	var button := parent.find_child(button_name, true, false) as Button if is_instance_valid(parent) else null
	if not _check(button != null and button.is_visible_in_tree() and not button.disabled, button_name + " is clickable"):
		return false
	_click(button.get_global_rect().get_center())
	return true


func _click(point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	_viewport.push_input(motion, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		event.position = point
		event.global_position = point
		_viewport.push_input(event, true)


func _around(point: Vector2, radius: int) -> Rect2i:
	return Rect2i(Vector2i(point.round()) - Vector2i.ONE * radius, Vector2i.ONE * (2 * radius + 1))


func _count_color(image: Image, region: Rect2i, wanted: Color, tolerance: float) -> int:
	var area := region.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var count := 0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if _close_color(image.get_pixel(x, y), wanted, tolerance):
				count += 1
	return count


func _close_color(actual: Color, wanted: Color, tolerance: float) -> bool:
	var difference := actual - wanted
	return Vector3(difference.r, difference.g, difference.b).length() <= tolerance


func _check(ok: bool, details: String) -> bool:
	_checks += 1
	if not ok:
		_failures += 1
	print("PASS  " if ok else "FAIL  ", details)
	return ok


func _finish() -> void:
	print("CHECKS: ", _checks)
	print("FAILURES: ", _failures)
	quit(int(_failures > 0))
