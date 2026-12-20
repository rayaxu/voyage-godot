extends "res://tests/gamepad_qa.gd"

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
	_view.slots.directory = "user://ration-watch"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.md_ui.switch(true)
	await _settle()
	var game := _fixture("pier")
	game.sailing_weather.seed = 1
	game.sailing_lesson_seen = true
	_check(game.supply_alert.is_empty(), "no sea warning inside port")
	if not _check(game.act("sail") and game.act("confirm_sail") and game.is_at_sea(), "sailing fixture"):
		await _finish()
		return
	await _mount(game)
	var date: Label = _view.md_ui.date
	_check(date.is_visible_in_tree() and not _view._sailing_status.visible, "only MD date visible")
	var day := game._daily_ration("water")
	for pair in [[day, day, ""], [day-1, day, "淡水不足一日"], [day, 1, "粮食不足一日"],
			[1, 2, "水粮不足一日"], [0, 1, "淡水已尽"], [4, 0, "粮食已尽"], [0, 0, "水粮已尽"]]:
		game._set_ship_supply(0,"water",pair[0])
		game._set_ship_supply(0,"food",pair[1])
		await _settle()
		var stamp := game.calendar_text()
		if pair[2] != "": stamp += "\n" + pair[2]
		_check(date.text == stamp, "chart stamp "+str(pair))
		_check(not _view._has_gameplay_modal() and date.mouse_filter == Control.MOUSE_FILTER_IGNORE, "non-modal "+str(pair))
		_check(game.ship_supply(0,"water") == pair[0] and game.ship_supply(0,"food") == pair[1], "no mutation")
	game._set_ship_supply(0,"water",1)
	game._set_ship_supply(0,"food",day)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(game.to_save()))
	var resumed := Game.new()
	if not _check(resumed.restore(saved), "sea save restores"):
		await _finish()
		return
	await _mount(resumed)
	date = _view.md_ui.date
	_check(date.is_visible_in_tree() and date.text.ends_with("淡水不足一日"), "derive again from save")
	resumed._issue_rations()
	await _settle()
	_check(date.text.ends_with("水粮已尽") and resumed._shortage_progress == 0, "partial serving counted, then depleted")
	resumed._issue_rations()
	await _settle()
	_check(resumed._shortage_progress == 2, "shortage starts next day")
	resumed.crew_morale.flagship = 7
	resumed.sea_health.rats = true
	resumed.sea_health.scurvy = true
	await _settle()
	_check(date.text.ends_with("鼠患　坏血病　士气低落\n水粮已尽") and date.get_line_count() == 3, "combined hazards")
	_check(date.get_global_rect().end.x <= _viewport.size.x and date.get_global_rect().position.y >= 0 and date.size.y >= date.get_minimum_size().y, "date fits")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_viewport.get_texture().get_image().save_png("user://supply.png")
	resumed.crew_morale.flagship = 20
	resumed.sea_health.rats = false
	resumed.sea_health.scurvy = false
	resumed._set_ship_supply(0,"water",11)
	resumed._set_ship_supply(0,"food",11)
	resumed.sea_ration_percent = {"water":50.0,"food":50.0}
	await _settle()
	_check(date.text == resumed.calendar_text() and date.offset_bottom == 44, "recovery, ration at half rate")
	var model := Game.FleetYard.Shipyard.native_shipyard_model("md_ship_10")
	resumed._append_yard_vessel("qa-other","md_ship_10",model.merged({"name":"晨星号"},true))
	resumed._set_ship_supply(1,"water",8)
	resumed._set_ship_supply(1,"food",8)
	resumed._set_escort_crew(resumed.fleet_prizes[0],5)
	resumed._set_ship_supply(0,"water",6)
	resumed._set_ship_supply(0,"food",5)
	await _settle()
	_check(date.text.ends_with("粮食不足一日"), "manned escort contributes supplies and demand")
	resumed._set_escort_crew(resumed.fleet_prizes[0],0)
	await _settle()
	_check(date.text.ends_with("水粮不足一日"), "ignore unmanned escort")
	await _watch_castoff()
	await _finish()


func _watch_castoff() -> void:
	var g := _fixture("pier")
	g.trade_lesson_seen = true
	g.sailing_lesson_seen = true
	g._departed = true
	g.crew_morale.flagship = 0
	g._sailors = 30
	g._food_tenths = 240
	g._water_tenths = 240
	_check(g.act("sail"), "ask the clerk")
	var state := g.to_save().duplicate(true)
	var loss := g.departure_crew_loss()
	var notice := g.departure_notice
	_check(loss > 0 and notice.contains("士气") and notice.contains(str(loss)), "predict casualties on embarkation")
	_check(notice == g.departure_notice and g.to_save()==state, "no side effects from clerk quote")
	var twin := Game.new()
	if not _check(twin.restore(JSON.parse_string(JSON.stringify(state))), "restore before final confirmation"): return
	_check(twin.departure_notice == notice and twin.departure_crew_loss() == loss, "same warning on restore")
	var expected := g._sailors - loss
	_check(twin.act("confirm_sail") and twin._sailors==expected, "actual first serving")
	_check(g.act("confirm_sail") and g._sailors==twin._sailors and g._food_tenths==twin._food_tenths and g._water_tenths==twin._water_tenths, "stocks and crew equal")
	await _mount(twin)
	_check(_view.md_ui.date.text.contains("士气低落") and twin.supply_alert.is_empty(), "morale alone after resupply")
	var crew := _fixture("pier")
	crew.crew_morale.flagship = 8
	var model:=Game.FleetYard.Shipyard.native_shipyard_model("md_ship_10")
	crew._append_yard_vessel("qa-escort", "md_ship_10", model.merged({"name":"晨星号"},true))
	await _mount(crew)
	await _finish_entry()
	_view._show_facility_fleet()
	await _settle()
	var book:=_view._port_popup.find_child("FleetBook",true,false)
	await _press_pad(JOY_BUTTON_B)
	_check(not book.compact and book.morale.is_visible_in_tree() and book.morale.text == "士气　8 / 100", "flagship detail morale")
	_check(book.morale.get_global_rect().end.y <= _viewport.size.y and book.morale.get_global_rect().position.y >= 0, "morale fits")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_viewport.get_texture().get_image().save_png("user://morale.png")
	await _press_pad(JOY_BUTTON_RIGHT_SHOULDER)
	_check(book.index==1 and book.morale.text=="未配员","no fictional morale on an empty ship")
	await _press_pad(JOY_BUTTON_LEFT_SHOULDER)
	_check(book.index==0 and book.morale.text=="士气　8 / 100", "back to flagship")
	await _press_pad(JOY_BUTTON_A)