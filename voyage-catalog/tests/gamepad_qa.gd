extends "res://tests/r10_menus_rooms_qa.gd"

const DEVICE := 7


func _button(code: JoyButton, pressed: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = DEVICE
	ev.button_index = code
	ev.pressed = pressed
	_viewport.push_input(ev, true)


func _press_pad(code: JoyButton) -> void:
	_button(code, true)
	_button(code, false)
	await _settle()
	# The MD cancel shortcut pulses the negative hand twice (18 ticks).
	# Wait for that visible feedback, never for the desired game state.
	var until := Time.get_ticks_msec() + 1000
	while Time.get_ticks_msec() < until:
		var hands = preload("res://md_gestures.gd").focused(_view)
		if hands == null or not hands.cancelling: break
		await process_frame


func _axis(id: JoyAxis, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = DEVICE
	ev.axis = id
	ev.axis_value = value
	_viewport.push_input(ev, true)


func _shot(id: String) -> void:
	if OS.get_cmdline_user_args().is_empty() or DisplayServer.get_name() == "headless": return
	await _settle()
	await RenderingServer.frame_post_draw
	_viewport.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(id+".png"))


func _run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(960, 540)
	_viewport.gui_embed_subwindows = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view = OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	# Windows reuses process IDs. A stale autosave inserts an extra confirmation.
	_view.slots.directory = "user://test-pad/%d-%d" % [OS.get_process_id(), Time.get_unix_time_from_system() * 1000000]
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	await _settle()
	var pad = _view.get_node("VoyageGamepad")
	pad.circle_accept = false
	_view.md_ui.switch(true)
	await _settle()
	await _press_pad(JOY_BUTTON_START)
	_check(_view.md_ui.title_step == _view.md_ui.TitleStep.PROMPT, "Start skips the intro")
	await _press_pad(JOY_BUTTON_START)
	_check(_view.md_ui.title_step == _view.md_ui.TitleStep.MENU, "Start reaches title menu")
	await _shot("title")
	print("Hardware controllers reported: ", Input.get_connected_joypads().size())
	_axis(JOY_AXIS_RIGHT_X, 1.0)
	await _settle()
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	_check(pad.pointer.visible and pad.cursor.x > 480, "right stick moves pointer before any button")
	var new_game := _button_text(_view._body, "新游戏")
	if not _check(is_instance_valid(new_game), "New Game is available"):
		await _finish()
		return
	pad.cursor = new_game.get_global_rect().get_center()
	await _press_pad(JOY_BUTTON_A)
	_check(_view.page == "select" and not pad.pointer_down, "pointer A clicks New Game and releases")
	await _press_pad(JOY_BUTTON_B)
	await _press_pad(JOY_BUTTON_B)
	await _press_pad(JOY_BUTTON_A)
	_check(_view.page == "select", "A opens the eight captain cards")
	await _shot("select")
	var first := _viewport.gui_get_focus_owner()
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	_check(first != null and _viewport.gui_get_focus_owner() != first, "D-pad changes captain")
	await _press_pad(JOY_BUTTON_A)
	await _shot("profile")
	_check(_view._port_popup != null, "A opens the highlighted profile")
	await _press_pad(JOY_BUTTON_B)
	_check(_view.page == "select" and _view._port_popup == null, "B returns from the profile")
	await _press_pad(JOY_BUTTON_B)
	_check(_view.page == "title", "B returns to title")
	await _press_pad(JOY_BUTTON_A)
	await _press_pad(JOY_BUTTON_A)
	await _press_pad(JOY_BUTTON_A)
	await _press_pad(JOY_BUTTON_B) # Keep the captain's name.
	await _press_pad(JOY_BUTTON_A) # Confirm the voyage.
	await _shot("intro")
	_check(_view.page == "play" and _view.game != null, "A starts a voyage from the dossier")
	await _mount(_fixture())
	await _shot("street")
	var town := _view.port_ui
	_check(not town._md_top.visible and not town._md_bottom.visible and _view.md_ui.date.visible, "MD street HUD")
	_view.md_ui.switch(false)
	_check(town._md_top.visible and town._md_bottom.visible and _view.port_ui == town, "restore HUD without rebuilding town")
	_view.md_ui.switch(true)
	await _settle()
	_button(JOY_BUTTON_DPAD_LEFT, true)
	_check(town._read_movement_input().x < 0, "D-pad west in town")
	_button(JOY_BUTTON_DPAD_LEFT, false)
	_axis(JOY_AXIS_LEFT_X, 0.2)
	_check(town._read_movement_input() == Vector2.ZERO, "small stick drift ignored")
	_axis(JOY_AXIS_LEFT_X, 0.9)
	_check(town._read_movement_input().x > 0, "left stick east in town")
	_axis(JOY_AXIS_LEFT_X, 0.0)
	await _press_pad(JOY_BUTTON_Y)
	_check(_popup("TownInfoPanel") != null, "Y opens port information")
	await _press_pad(JOY_BUTTON_B)
	_check(_view._port_popup == null, "B closes information")
	await _press_pad(JOY_BUTTON_X)
	_check(_popup("CommandOverlay") != null, "X opens the command menu")
	await _shot("commands")
	var old := _viewport.gui_get_focus_owner()
	await _press_pad(JOY_BUTTON_RIGHT_SHOULDER)
	_check(_viewport.gui_get_focus_owner() != old, "shoulder cycles focus")
	await _press_pad(JOY_BUTTON_B)
	town.open_quick_directory()
	await _settle()
	await _press_pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _shot("drawer")
	var focus := _viewport.gui_get_focus_owner()
	_check(focus != null and town._drawer_panel.is_ancestor_of(focus), "focus stays in street drawer")
	await _press_pad(JOY_BUTTON_B)
	_check(town.active_modal.is_empty(), "B closes street drawer")
	await _press_pad(JOY_BUTTON_START)
	_check(_popup("CommandOverlay") != null and _view._port_popup.get_meta("system_menu", false), "Start opens system")
	await _press_pad(JOY_BUTTON_B)
	await _mount(_fixture("port_12"))
	_view._act("door_4")
	await _finish_entry()
	if not _view.md_ui.menu_open: await _press_pad(JOY_BUTTON_A)
	await _shot("palma")
	var support := _button_text(_view.md_ui.counter, "港口情报")
	if _check(is_instance_valid(support) and support.is_visible_in_tree(), "Palma inn offers the support ledger"):
		_axis(JOY_AXIS_RIGHT_Y, 0.8)
		await _settle()
		_axis(JOY_AXIS_RIGHT_Y, 0.0)
		pad.cursor = support.get_global_rect().get_center()
		await _press_pad(JOY_BUTTON_A)
		_check(_popup("PortSupportPanel") != null, "cursor A opens the Palma support ledger")
		await _press_pad(JOY_BUTTON_B)
		await _press_pad(JOY_BUTTON_B)
	var market := _fixture("market")
	if not _check(not market.market_buy_rows().is_empty(), "Lisbon offers goods for sale"):
		await _finish()
		return
	var good := int(market.market_buy_rows()[0].id)
	_check(market.settle_trade(good, true, 1, 0).units == 1, "one crate available for the sell menu")
	await _mount(market)
	await _finish_entry()
	await _settle()
	# The controller enters at the door. Walk north to the Lisbon counter.
	_button(JOY_BUTTON_DPAD_UP, true)
	var until := Time.get_ticks_msec() + 6000
	while _view._live_stage.actor_cell(Stage.PLAYER) != Vector2(11, 7) and Time.get_ticks_msec() < until:
		await process_frame
	_check(_view._live_stage.actor_cell(Stage.PLAYER) == Vector2(11, 7), "walked to the Lisbon merchant")
	_button(JOY_BUTTON_DPAD_UP, false)
	await _finish_entry()
	await _press_pad(JOY_BUTTON_A) # Speak to the merchant.
	await _press_pad(JOY_BUTTON_A) # Dismiss the welcome.
	_check(_view.md_ui.menu_open and _button_text(_view.md_ui.counter, "商品买入") != null, "trade counter presents the MD service list")
	await _press_pad(JOY_BUTTON_A) # Tax notice.
	await _press_pad(JOY_BUTTON_A)
	_check(_popup("MDMarketGoods") != null, "A opens the actual buy ledger")
	await _shot("buy")
	var rate := "%d%%" % market.market_rates.percent(market.current_port_id(), good)
	var buy_row := _view._port_popup.find_child("BuyGood_%d" % good, true, false) as Button
	_check(is_instance_valid(buy_row) and rate in buy_row.text, "MD buy list shows the effective percentage")
	var order = _view.md_ui.market_order
	order.good = good
	order.price = market.market_price(good, true)
	order._amount(0)
	await _settle()
	await _press_pad(JOY_BUTTON_DPAD_LEFT)
	_check(order.maximum > 0 and order.number == order.maximum and order.cursor == 0,
		"D-pad left from the first purchase digit fills the purchase limit")
	if str(order.maximum).length() > 1:
		await _press_pad(JOY_BUTTON_DPAD_RIGHT)
		await _press_pad(JOY_BUTTON_DPAD_DOWN)
		var lower: int = order.number
		await _press_pad(JOY_BUTTON_DPAD_LEFT)
		_check(order.number == lower and order.cursor == 0, "D-pad left between digits preserves the entered quantity")
		await _press_pad(JOY_BUTTON_DPAD_LEFT)
		_check(order.number == order.maximum, "a second left at the boundary restores the purchase limit")
	_view._close_port_popup()
	_view.md_ui._market_choices()
	await _settle()
	var ledger := _view._market_panel
	_view.md_ui.switch(false)
	await _settle()
	_check(ledger == _view._market_panel and _view._interior._fac_left_slot.is_visible_in_tree(),
		"unplug restores original trade controls in place")
	_view.md_ui.switch(true)
	await _settle()
	await _press_pad(JOY_BUTTON_A)
	await _press_pad(JOY_BUTTON_A)
	_check(_view.md_ui.menu_open and not _view._interior._fac_left_slot.is_visible_in_tree(), "MD counter returns on reconnect")
	await _press_pad(JOY_BUTTON_DPAD_DOWN)
	await _press_pad(JOY_BUTTON_A)
	_check(_popup("MDMarketSaleShips") != null, "D-pad and A open the sell ledger")
	_view.md_ui.market_order._cargo(0)
	var sale_row := _view._port_popup.find_child("SellGood_%d" % good, true, false) as Button
	_check(is_instance_valid(sale_row) and rate in sale_row.text, "MD sell list shows the effective percentage")
	await _press_pad(JOY_BUTTON_B)
	await _press_pad(JOY_BUTTON_B)
	_check(_view.md_ui.menu_open, "B restores the service list")
	var shop := _fixture("shop")
	await _mount(shop)
	await _finish_entry()
	_view.md_ui._shop_stock(true)
	await _settle()
	var shop_popup := _popup("OutfitStock")
	var rows := shop_popup.find_children("ItemPrice", "Label", true, false) if shop_popup != null else []
	_check(not rows.is_empty(), "MD buy menu shows prices on the item rows")
	for amount: Label in rows:
		var stock_button := amount.get_parent() as Button
		var item := Game.Outfitter.identify(stock_button.text)
		_check(not item.is_empty() and amount.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT
			and amount.text == "%d 金币" % item.price, "MD shop shows the quoted price for " + stock_button.text)
	await _press_pad(JOY_BUTTON_B)
	await _mount(_fixture("pier"))
	_view._act("sail")
	await _settle()
	_view._act("confirm_sail")
	await _settle()
	var sea := _view.sea
	if not _check(is_instance_valid(sea), "sailing map mounted"):
		_finish()
		return
	sea.set_physics_process(false)
	await _shot("sea")
	var before := sea.ship_position()
	_button(JOY_BUTTON_DPAD_DOWN, true)
	for frame in 16: sea._physics_process(1.0 / 60.0)
	_button(JOY_BUTTON_DPAD_DOWN, false)
	_check(sea.ship_position().y > before.y, "D-pad steers the flagship")
	var released := sea.ship_position()
	for frame in 56: sea._physics_process(1.0 / 60.0)
	_check(sea.ship_position().y > released.y + 2.0, "neutral continues sailing without new input")
	var underway := sea.ship_state()
	await _press_pad(JOY_BUTTON_X)
	await _shot("wheel")
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _press_pad(JOY_BUTTON_A)
	await _shot("anchor")
	await _press_pad(JOY_BUTTON_B)
	var last := sea.ship_position()
	# The scroll countdown is suspended while the menu is open.
	var remaining := sea.HALF_HOUR_SECONDS-sea._anchor_seconds
	var frames := ceili((sea._scroll_clock.remaining if sea._scroll_clock!=null else remaining*60.0)-1e-7)
	for frame in maxi(0,frames-1): sea._physics_process(1.0/60.0)
	_check(sea.ship_position()==last,"no fractional movement before the next sailing tick")
	sea._physics_process(1.0/60.0)
	_check(sea.ship_position().y > last.y, "close command menu resumes sailing")
	await _press_pad(JOY_BUTTON_B)
	_check(_popup("CommandOverlay") != null and _view._command_grid == null, "MD B opens the records wheel")
	await _press_pad(JOY_BUTTON_B)
	_view.md_ui.switch(false)
	await _press_pad(JOY_BUTTON_B)
	last = sea.ship_position()
	sea._physics_process(1.0 / 60.0)
	_check(sea.ship_position() == last and sea.sail_level == 0, "B drops anchor with the PC interface")
	_view.md_ui.switch(true)
	_check(sea.restore_ship(underway) and sea._ordered_course == Vector2.DOWN, "restore cruising order")
	_axis(JOY_AXIS_LEFT_Y, 1.0)
	_axis(JOY_AXIS_LEFT_X, 0.083)
	_check(sea._gamepad_course == Vector2.DOWN, "DualSense horizontal offset does not turn a vertical course")
	_axis(JOY_AXIS_LEFT_X, -0.5)
	_check(sea._gamepad_course.x < 0 and sea._gamepad_course.y > 0, "analog helm supports diagonals")
	pad._connection_changed(DEVICE, false)
	_check(sea._gamepad_course == Vector2.ZERO and sea._ordered_course == Vector2.ZERO, "disconnect stops steering")
	await _press_pad(JOY_BUTTON_Y)
	_check(is_instance_valid(_view._sea_commands_panel), "Y opens lookout")
	await _press_pad(JOY_BUTTON_B)
	_check(not sea.dialogue_paused, "B resumes the chart")
	_axis(JOY_AXIS_RIGHT_X, 1.0)
	await _settle()
	_check(pad.pointer.visible, "right stick enters cursor mode")
	await _press_pad(JOY_BUTTON_B)
	_check(not pad.pointer.visible, "B leaves cursor mode")
	_view.md_ui.switch(false)
	_check(_view._sailing_status.visible and _view._sea_chart_button.visible, "disconnect restores PC instruments")
	_viewport.size = Vector2i(1158,540)
	await _settle()
	_view.md_ui.switch(true)
	await _settle()
	_check(not _view._sailing_status.visible and not _view._sea_watch_button.visible
		and not _view.hud.visible and not sea._dock_button.visible, "MD hides wide touch controls")
	await _shot("wide")
	_button(JOY_BUTTON_DPAD_DOWN,true)
	sea._physics_process(1.0/60.0)
	_button(JOY_BUTTON_DPAD_DOWN,false)
	var saved := sea.ship_position()
	await _press_pad(JOY_BUTTON_START)
	await _press_pad(JOY_BUTTON_A)
	_check(_view._port_popup.name == "MDLogDecision", "MD save asks first")
	await _press_pad(JOY_BUTTON_B)
	_check(_view.slots.candidates("manual").is_empty(), "decline leaves the instant save untouched")
	await _press_pad(JOY_BUTTON_A)
	await _press_pad(JOY_BUTTON_A)
	_check(not _view.slots.candidates("manual").is_empty(), "system menu writes the instant save")
	await _press_pad(JOY_BUTTON_START)
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _press_pad(JOY_BUTTON_A)
	_check(_popup("LoadSavePanel") != null,"system menu reaches load options")
	await _press_pad(JOY_BUTTON_A)
	var resumed := _view.sea
	_check(is_instance_valid(resumed) and resumed != sea and resumed._ordered_course == Vector2.DOWN
		and resumed.ship_position().distance_to(saved) < 1.5, "load from the gamepad restores sailing order")
	resumed.set_physics_process(false)
	resumed.stop_sailing()
	resumed._scroll_clock=null
	resumed._ship=Vector2(118,358)
	resumed._anchor_seconds=2.0/60
	var before_dock:=_view.game.seville_tick
	_button(JOY_BUTTON_DPAD_RIGHT,true)
	for frame in 13:resumed._physics_process(1.0/60.0)
	_check(_view._port_popup==null,"no quay prompt during initial scroll")
	resumed._physics_process(1.0/60.0)
	_check(_popup("PortDockConfirm")!=null and resumed.dialogue_paused,"held east opens Lisbon docking confirmation at frame 14")
	_button(JOY_BUTTON_DPAD_RIGHT,false)
	for frame in 346:resumed._physics_process(1.0/60.0)
	_check(_view.game.seville_tick==before_dock and resumed.ship_position()==Vector2(118,358),"quay confirmation holds the voyage clock")
	await _press_pad(JOY_BUTTON_B)
	_check(_view._port_popup==null and not resumed.dialogue_paused,"cancel the quay prompt without landing")

	# A westbound stick is still depressed when the rescue prompt opens.
	_axis(JOY_AXIS_LEFT_X,-1.0)
	await _settle()
	resumed.dialogue_paused=true
	var rescue=preload("res://east_stage.gd").new()
	rescue.setup(preload("res://east_fieldwork.gd").story("drift"))
	_view._east_page=rescue
	_view._body.add_child(rescue)
	await _settle()
	for i in 4:await _press_pad(JOY_BUTTON_A)
	_check(rescue.deciding,"rescue choice visible during a turn")
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	_check(_viewport.gui_get_focus_owner()==rescue.buttons.get_child(1),"held west does not undo D-pad right on release")
	_axis(JOY_AXIS_LEFT_X,0.0)
	_axis(JOY_AXIS_LEFT_X,-1.0)
	_check(_viewport.gui_get_focus_owner()==rescue.buttons.get_child(0),"a centred stick can move focus again")
	_axis(JOY_AXIS_LEFT_X,0.0)
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _press_pad(JOY_BUTTON_A)
	_check(rescue.chosen==1,"the selected rescue is confirmed")
	_finish()


func _finish() -> void:
	Engine.time_scale = 1.0
	_view.music.stop()
	_viewport.queue_free()
	await process_frame
	await process_frame
	print("Gamepad: %d/%d passed" % [_checks - _failures, _checks])
	print("FAILURES: ", _failures)
	quit(1 if _failures else 0)
