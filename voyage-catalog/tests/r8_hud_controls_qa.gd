extends SceneTree

const OpeningScene := preload("res://opening.tscn")
const OpeningView := preload("res://opening_view.gd")
const Game := preload("res://joao_opening.gd")
const Layout := preload("res://port_ui/scripts/responsive_layout.gd")
const Interior := preload("res://interior_ui/scripts/interior_view.gd")
const Market := preload("res://interior_ui/scripts/market_panel.gd")
const PC := Vector2i(960, 540)
const S23_ULTRA := Vector2i(1158, 540)

var _viewport: SubViewport
var _view: OpeningView
var _safe: Rect2
var _touch: bool
var _profile: String
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(45.0, true, false, true).timeout.connect(func():
		_check(false, "QA timed out")
		_finish()
	)
	for dimensions: Vector2i in [PC, S23_ULTRA]:
		await _run_profile(dimensions)
	_finish()


func _run_profile(dimensions: Vector2i) -> void:
	_touch = dimensions == S23_ULTRA
	_profile = "S23 Ultra 19.3:9" if _touch else "PC 16:9"
	var metrics := Layout.compute(Vector2(dimensions))
	_safe = Rect2(Vector2.ZERO, Vector2(dimensions)).grow_individual(
		-metrics.safe_left, -metrics.safe_top, -metrics.safe_right, -metrics.safe_bottom)
	_viewport = SubViewport.new()
	_viewport.size = dimensions
	_viewport.gui_embed_subwindows = true
	root.add_child(_viewport)
	_view = OpeningScene.instantiate() as OpeningView
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory = "user://r8-hud-controls-qa/" + str(dimensions.x)
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	var game := _town_game()
	_view.game = game
	_view.page = "play"
	_view._render()
	await _settle()
	await _test_town()
	await _test_facilities(game)
	await _test_sea(game)
	if not _touch:
		await _test_story()
	_view.set_speed_multiplier(2.0)
	_view.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_check(Engine.time_scale == 1.0 and not _view.fast_speed, "window close restores 1×")
	_view.set_speed_multiplier(2.0)
	_viewport.queue_free()
	await _settle()
	_check(Engine.time_scale == 1.0, "leaving the scene tree restores 1×")


func _town_game() -> Game:
	var game := Game.new()
	game.location = "square"
	game.seville_tick = 29
	game._commissioned = true
	game._ship = true
	game._enrico = true
	game._tavern_gift = true
	game._visited_mother = true
	game._sailors = 20
	game.balance = 12480
	game.configure_campaign_flagship("coastal_caravel")
	game._food_tenths = 240
	game._water_tenths = 180
	return game


func _test_town() -> void:
	var town := _view.port_ui
	_check(is_instance_valid(town), "live Lisbon mounts PortUI")
	if not is_instance_valid(town):
		return
	_check(_view.find_child("VoyageRibbon", true, false) == null
		and _view.find_child("TownShortcuts", true, false) == null
		and is_equal_approx(_view._body.size.y, _view._column.size.y),
		"live town has no ribbon or shortcuts and uses the full content height")
	var card := town.find_child("CaptainCard", true, false) as PanelContainer
	var plaque := town.find_child("PortPlaque", true, false) as PanelContainer
	var clock := town.find_child("TownClockBadge", true, false) as PanelContainer
	_check(card != null and card.size.x <= 224 and card.size.y <= 46
		and town._captain_portrait.size.is_equal_approx(Vector2(32, 32))
		and town._lbl_gold.text == "12,480G", "captain card is compact (%s)" % str(card.size))
	_check(clock != null and clock.size.y <= 42 and clock.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and clock.is_ancestor_of(town._lbl_clock_time) and town._lbl_clock_time.text == "14:30"
		and not town._clock_btn.is_visible_in_tree() and not town._sundial_tex.is_visible_in_tree()
		and not town._lbl_clock_status.is_visible_in_tree(), "24-hour badge reads 14:30 (%s)" % str(clock.size))
	for tick: int in [0, 5, 47, 29]:
		town.bind_live_state({"clock_tick": tick})
		var expected := {0: "00:00", 5: "02:30", 47: "23:30", 29: "14:30"}
		_check(town._lbl_clock_time.text == expected[tick], "live tick %d updates the clock" % tick)
	var districts_clear := plaque != null and town._lbl_port_name.text == "里斯本"
	var stats := town._lbl_port_stats.text
	var street_rows := 0
	for y in range(6, 25):
		for x in range(town.map_w):
			var cell := Vector2i(x, y)
			if town._is_player_street_cell(cell):
				street_rows += 1
				town.player_pos = town._cell_center(cell)
				town._update_proximity()
				districts_clear = districts_clear and not town._lbl_port_zone.is_visible_in_tree() \
					and town._lbl_port_zone.text.is_empty() and town._lbl_port_stats.text == stats
				break
	_check(districts_clear and street_rows == 19, "the Lisbon plaque stays static from street row 6 through 24")
	_check(not town._cmd_box.is_visible_in_tree() and not town._pc_walk_bar.is_visible_in_tree()
		and town._quick_directory_button.is_visible_in_tree() == _touch
		and (not _touch or town._quick_directory_button.size.x <= 70),
		"live streets leave both lower corners clear apart from the touch quick-travel pill")
	var group := _view._command_triggers
	_check(group != null and _safe.encloses(group.get_global_rect())
		and group.get_global_rect().end.x <= clock.get_global_rect().position.x,
		"town command buttons fit beside the clock inside the safe area")

	var speed := _view._speed_button
	_check(speed != null and speed.text == "1×" and Engine.time_scale == 1.0, "new view starts at 1×")
	_tap(speed)
	_check(_view.fast_speed and speed.text == "2×" and Engine.time_scale == 2.0
		and speed.theme_type_variation == &"CrimsonButton" and town.walk_path.is_empty(),
		"corner speed button enables crimson 2× without moving the captain")
	_tap(speed)
	_check(not _view.fast_speed and speed.text == "1×" and Engine.time_scale == 1.0, "corner speed button restores 1×")
	_tap(_view._command_menu_button)
	await _settle()
	_check_menu(_touch, false)
	_tap(_tile("CommandSpeedTile"))
	_check(Engine.time_scale == 2.0 and speed.text == "2×"
		and _tile("CommandSpeedTile").text == "倍速 2×", "menu speed tile and corner agree")
	_tap(_tile("CommandSpeedTile"))
	var initial_display := _view.display_style
	var modes := ["crt", "4x", "native", "scan"]
	for i in modes.size():
		_tap(_tile("CommandDisplayTile"))
		var expected: String = modes[(modes.find(initial_display) + i + 1) % modes.size()]
		_check(_view.display_style == expected and _view.crt == (expected == "crt")
			and _tile("CommandDisplayTile").text.contains(_view._display_mode_name()),
			"display tile applies and shows " + expected)
	_tap(_tile("CommandMusicTile"))
	_check(not _view.music.muted and _tile("CommandMusicTile").text == "音乐 开", "music tile updates the mixer and label")
	_tap(_tile("CommandMusicTile"))
	if _touch:
		var initial_dpad := town._dpad_widget.visible
		_tap(_tile("CommandDpadTile"))
		_check(town._dpad_widget.visible != initial_dpad, "touch menu changes the live D-pad")
		_tap(_tile("CommandDpadTile"))
	_check(_right_click() and _view._command_overlay == null and _view.port_ui == town,
		"right-click closes just the command overlay")

	_key(KEY_ESCAPE)
	await _settle()
	_check(_view._command_overlay != null, "ESC opens the menu")
	_tap(_tile("CommandEquipmentTile"))
	await _settle()
	_check(_view._command_overlay == null and _view._port_popup != null and _view._street_equipment != null,
		"equipment tile opens the real equipment drawer")
	_key(KEY_TAB)
	_check(_view._command_overlay == null, "Tab leaves equipment in front")
	_check(_right_click() and _view._port_popup == null and _view._street_equipment == null, "right-click closes equipment")
	_key(KEY_TAB)
	await _settle()
	_check(_view._command_overlay != null, "Tab opens the menu with no popup present")
	_tap(_tile("CommandOfficersTile"))
	await _settle()
	_check(_view.find_child("OfficerAssignmentPanel", true, false) != null, "officer tile opens the real roster")
	_check(_right_click() and _view._port_popup == null, "right-click closes the roster popup")
	_key(KEY_ESCAPE)
	await _settle()
	_tap(_tile("CommandCrewTile"))
	await _settle()
	_check(_view.find_child("CrewAllocationPanel", true, false) != null, "crew tile opens the real allocation panel")
	_check(_right_click() and _view._port_popup == null, "right-click closes crew allocation")

	if _touch:
		_tap(town._quick_directory_button)
	else:
		_key(KEY_M)
	await _settle()
	_check(town.active_modal == "_quicknav", "quick travel opens the live drawer")
	_key(KEY_TAB)
	_check(_view._command_overlay == null and town.active_modal == "_quicknav", "Tab keeps the town drawer in front")
	_view._show_facility_fleet()
	_check(_right_click() and _view._port_popup == null and town.active_modal == "_quicknav",
		"right-click dismisses the top popup before the underlying drawer")
	_check(_right_click() and town.active_modal.is_empty() and _view.port_ui == town, "right-click closes the PortUI drawer")
	_key(KEY_ESCAPE)
	await _settle()
	_tap(_tile("CommandSaveTile"))
	await _settle()
	_check(_view._command_overlay == null and _view.notice == "即时存档已保存"
		and is_equal_approx(_view._body.size.y, _view._column.size.y),
		"manual save reports success without shrinking the town viewport")


func _test_facilities(game: Game) -> void:
	_view._act("pier")
	await _settle()
	_check(game.location == "pier" and _view._interior != null, "town leads to the real pier facility")
	if _view._interior == null:
		return
	# Wait for the first-departure tutorial to release the command counter.
	await _finish_entry()
	for page in 72:
		if not game.offers_trade_lesson():break
		var next:Button
		for b:Button in _view._interior.find_children("*","Button",true,false):
			if b.is_visible_in_tree() and b.text in ["暂不任命","继续"]:
				next=b
				break
		if next==null:break
		_tap(next)
		await _finish_entry()
	_check(game.trade_lesson_seen,"first-departure lesson complete before using the pier menu")
	_check(_view._interior.right_wing_body().find_child("FleetStamp", true, false) == null
		and _view._interior.top_buttons.is_empty(), "pier wing has no fleet stamp and the menu owns global controls")
	_check(_safe.encloses(_view._command_triggers.get_global_rect()), "interior command buttons respect the safe area")
	_tap(_view._command_menu_button)
	await _settle()
	_check_menu(false, false)
	_tap(_tile("CommandFleetTile"))
	await _settle()
	_check(_view._port_popup != null and _view._port_popup.find_child("FleetStamp", true, false) != null,
		"the fleet tile still opens the explicit fleet overview")
	_check(_right_click() and _view._port_popup == null and game.location == "pier",
		"right-click closes the fleet popup before leaving the room")
	await _finish_entry()
	_check(_right_click() and game.location == "square" and is_instance_valid(_view.port_ui),
		"right-click exits a non-story pier to the street")
	await _settle()
	if _touch:
		return

	_view._act("yard")
	await _settle()
	await _finish_entry()
	var yard := _view._shipyard_panel
	if _check(is_instance_valid(yard), "the shipyard opens its two-level menu"):
		yard._open_category("build")
		await _settle()
		_check(not yard._category_id.is_empty() and _right_click()
			and yard._category_id.is_empty() and game.location == "yard",
			"one right-click backs out of the shipyard submenu")
		_check(_right_click() and game.location == "square", "a second right-click leaves the shipyard")
	await _settle()
	_view._act("market")
	await _settle()
	await _finish_entry()
	var market := _view._market_panel
	if _check(is_instance_valid(market), "market opens its trade ledger"):
		market._select_page(Market.Page.SELL)
		_check(_right_click() and market._page == Market.Page.OVERVIEW and game.location == "market",
			"right-click backs out of trade to the market overview")
		_check(_right_click() and game.location == "square", "a second right-click leaves the market")
	await _settle()
	await _test_tavern(game)


func _test_tavern(game: Game) -> void:
	_view._act("inn")
	await _settle()
	await _finish_entry()
	_view._open_tavern_gamble()
	await _settle()
	var table := _view._tavern_gamble_panel
	if not _check(is_instance_valid(table), "tavern opens the card table"):
		return
	table._mode_buttons[table.Gamble.POKER].pressed.emit()
	var balance := game.balance
	table._chips[100].pressed.emit()
	table._deal.pressed.emit()
	var round_started: bool = table._round.get("phase") == "player" and game.balance == balance - 100
	_check(round_started and _right_click() and _view._tavern_gamble_panel == null
		and table._state.gamble.outcome == "forfeit" and game.balance == balance - 100
		and game.location == "inn", "right-click closes gambling with one settled forfeit")
	_check(_right_click() and game.location == "square", "the next right-click leaves the tavern")
	await _settle()


func _sail_list()->void:
	_tap(_view._command_menu_button)
	await _settle()
	var ring:=_view._command_overlay
	var items:=["sail","helm","anchor","fight","talk"]
	var ok:bool=is_instance_valid(ring) and ring.get_meta("classic",false)
	for key in items:
		var btn:=ring.find_child(key,true,false) as Button if is_instance_valid(ring) else null
		ok=ok and is_instance_valid(btn) and _safe.encloses(btn.get_global_rect()) and btn.size.x>=44
	if not _check(ok,"live PC sea cross has five accessible commands"):return
	_tap(ring.find_child("sail",true,false))
	await _settle()
	var grid:=_view._command_grid
	_check(grid!=null and grid.columns==2 and _safe.encloses(grid.get_global_rect()),"MD sailing list fits")
	for title in ["瞭望","测量","航海图","船队概览","舰队情报","水粮配给","系统"]:
		_check(_named_order(title)!=null,title+" available through the sailing list")

func _named_order(title:String)->Button:
	if is_instance_valid(_view._command_grid):
		for b in _view._command_grid.get_children():
			if b.text==title and b.is_visible_in_tree():return b
	return null

func _test_sea(game: Game) -> void:
	game.location = "sea"
	game._departed = true
	game._sea_days = 1
	game._departure_day = 1
	game.sailing_weather.period = 3
	game.sailing_weather.strength = 5
	_view._render()
	await _settle()
	_check(_view.sea != null and _view.hud.visible == _touch, "sea presents the appropriate command layout")
	var instruments: Control = _view.hud.navigation_instruments if _touch else _view._sea_watch_button
	var group := _view._command_triggers.get_global_rect()
	_check(_safe.encloses(group) and group.end.x <= instruments.get_global_rect().position.x,
		"sea command buttons stay clear of chart instruments (%s)" % str(group))
	await _sail_list()
	_tap(_named_order("舰队情报"))
	await _settle()
	_check(is_instance_valid(_view._port_popup) and _view._port_popup.name==&"SailShipInfoPanel" and not _view.sea.can_process(),"fleet details disable the helm")
	var cell:=_view.sea.ship_position()
	var tick:=game.seville_tick
	var day:=game._bank_elapsed_days
	for i in 65:await process_frame
	_check(cell==_view.sea.ship_position() and tick==game.seville_tick and day==game._bank_elapsed_days,"clock and position frozen while reading")
	_check(_right_click() and _view.sea.can_process() and not _view.sea.dialogue_paused,"leave the logbook and resume")
	await _settle()
	await _sail_list()
	_tap(_named_order("瞭望"))
	await _settle()
	_check(_view._sea_commands_panel != null and _view.sea.dialogue_paused, "sea tile opens the live sea orders")
	_check(_right_click() and _view._sea_commands_panel == null and not _view.sea.dialogue_paused,
		"right-click closes sea orders and releases the helm")
	_view.set_speed_multiplier(2.0)
	await _sail_list()
	_tap(_named_order("系统"))
	await _settle()
	_tap(_named_order("返回标题"))
	await _settle()
	var hands := _view._port_popup.find_child("MDGesture", true, false) if is_instance_valid(_view._port_popup) else null
	if _check(is_instance_valid(hands) and hands.yes.text == "中断航程", "return asks before interrupting"):
		_tap(hands.yes)
		await _settle()
	_check(_view.page == "title" and Engine.time_scale == 1.0 and not _view.fast_speed,
		"returning to title from the menu restores 1×")


func _test_story() -> void:
	var game := Game.new()
	game.location = "manor"
	_view.game = game
	_view.page = "play"
	_view._render()
	await _settle()
	var stage := _view._live_stage
	_check(_view._interior != null and _view._interior.view_mode == Interior.Mode.STORY,
		"manor fixture has mandatory story dialogue")
	if _check(is_instance_valid(stage) and stage.is_motion_busy(), "manor fixture is in scripted motion"):
		_right_click()
		_check(_view._live_stage == stage and stage.is_motion_busy() and game.location == "manor",
			"right-click does not skip scripted motion")
		await _finish_entry()
	var revision := _view._story_revision
	_right_click()
	_check(game.location == "manor" and _view._story_revision == revision,
		"right-click leaves a mandatory story choice intact")


func _check_menu(dpad_expected: bool, sea_expected: bool) -> void:
	var overlay := _view._command_overlay
	var grid := _view._command_grid
	if not _check(overlay != null and overlay.name == "CommandOverlay" and grid != null, "CommandOverlay opens"):
		return
	var required := ["Equipment", "Officers", "Crew", "Fleet", "Save", "Speed", "Display", "Music", "Title"]
	_check(required.all(func(id: String) -> bool: return _tile("Command" + id + "Tile") != null)
		and (_tile("CommandDpadTile") != null) == dpad_expected
		and (_tile("CommandSeaTile") != null) == sea_expected, "menu exposes the right commands for this location")
	var sheet := grid.get_parent().get_parent() as PanelContainer
	var tiles_fit := _safe.encloses(sheet.get_global_rect()) and grid.columns in [2, 3]
	for tile: Button in grid.get_children():
		if tile.is_visible_in_tree():
			tiles_fit = tiles_fit and tile.size.y >= 44 and absf(tile.size.x - tile.size.y * 4.0 / 3.0) <= 1
	var centered := sheet.get_global_rect().get_center().distance_to(_safe.get_center()) <= 2
	_check(tiles_fit and centered, "centered parchment has 4:3 tiles at least 44 px high (%s)" % str(sheet.size))


func _tile(node_name: String) -> Button:
	if not is_instance_valid(_view._command_grid):
		return null
	var button := _view._command_grid.get_node_or_null(NodePath(node_name)) as Button
	return button if button != null and button.is_visible_in_tree() else null


func _tap(button: Button) -> void:
	if button == null:
		_check(false, "expected a visible button")
		return
	var point := button.get_global_rect().get_center()
	for pressed in [true, false]:
		if _touch:
			var finger := InputEventScreenTouch.new()
			finger.position = point
			finger.pressed = pressed
			_viewport.push_input(finger, true)
		var mouse := InputEventMouseButton.new()
		mouse.device = InputEvent.DEVICE_ID_EMULATION if _touch else 0
		mouse.position = point
		mouse.global_position = point
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = pressed
		_viewport.push_input(mouse, true)


func _right_click() -> bool:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_RIGHT
	mouse.position = _safe.get_center()
	mouse.global_position = mouse.position
	mouse.pressed = true
	_viewport.push_input(mouse, true)
	var handled := _viewport.is_input_handled()
	mouse.pressed = false
	_viewport.push_input(mouse, true)
	return handled


func _key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		_viewport.push_input(event, true)


func _finish_entry() -> void:
	for index in 24:
		if not is_instance_valid(_view._live_stage) or not _view._live_stage.is_motion_busy():
			break
		_view._live_stage.skip_active_walk()
		await process_frame
	await _settle()


func _settle() -> void:
	for index in 3:
		await process_frame


func _check(ok: bool, label: String) -> bool:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s [%s] %s" % ["PASS" if ok else "FAIL", _profile, label])
	return ok


func _finish() -> void:
	Engine.time_scale = 1.0
	print("R8 HUD controls: %d/%d passed" % [_checks - _failures, _checks])
	quit(1 if _failures else 0)
