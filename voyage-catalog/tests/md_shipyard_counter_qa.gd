extends "res://tests/md_palace_and_yard_qa.gd"

func _run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport=SubViewport.new()
	_viewport.size=Vector2i(960,540)
	_viewport.gui_embed_subwindows=true
	_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view=OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory="user://oath"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.md_ui.switch(true)
	await _settle()
	var yard:=_fixture("port_135"+"_room")
	yard.seville_slot=2
	yard.economy.open_overseas()
	yard.market_rates.open_overseas()
	yard.discoveries.overseas_enabled=true
	yard.merchant_board.bind_market(yard.economy,yard.market_rates)
	yard.merchant_board.start(0)
	yard._departed=true
	yard.balance=18888
	yard._water_tenths=100
	yard._food_tenths=100
	yard.yard_lesson_seen=true
	await _mount(yard)
	await _finish_entry()
	var stage=_view._live_stage
	var target:=Vector2(_view._interior._counter_cell(stage))
	print("DOOR ",stage.actor_cell("captain")," -> ",target)
	_button(JOY_BUTTON_DPAD_UP,true)
	var until:=Time.get_ticks_msec()+4500
	while stage.actor_cell("captain")!=target and Time.get_ticks_msec()<until:
		await process_frame
	_button(JOY_BUTTON_DPAD_UP,false)
	await _finish_entry()
	for i in 2:
		if _view.md_ui.menu_open:break
		await _press_pad(JOY_BUTTON_B)
		await _finish_entry()
	await _shot("yard")
	if not _check(_view.md_ui.menu_open,"open shipyard from floor"):
		await _finish()
		return
	await _pick("继续")
	await _shot("services")
	_check(_view._interior._fac_npc_portrait.texture == preload("res://character_portraits.gd").for_facility(
		"shipyard","port_135"), "Ningbo craftsperson stays visible during refit")
	await _pick("改造")
	var md=_view.md_ui
	var ship=yard.fleet_yard_roster()[0]
	print("FLAG ", ship)
	await _pick("武装")
	await _pick(yard.ship_name)
	await _shot("weapons")
	await _press_pad(JOY_BUTTON_B)
	_check(md.menu_open and not _view._interior.md_detail and _view._shipyard_panel._category_id.is_empty(),"weapons stay on counter")
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _shot("artillery")
	await _pick("核对")
	await _settle()
	await _shot("check")
	await _press_pad(JOY_BUTTON_A)
	_check(yard.balance==18888 and yard.fleet_yard_roster()[0].guns==0,"decline keeps money and guns")
	await _pick("核对")
	await _press_pad(JOY_BUTTON_B)
	await _shot("fitted")
	_check(yard.balance==18888-720 and yard.fleet_yard_roster()[0].guns==2,"pay once for two cannons")
	await _pick("继续")
	await _press_pad(JOY_BUTTON_A)
	await _pick("舱室分配")
	await _pick(yard.ship_name)
	await _press_pad(JOY_BUTTON_DPAD_LEFT)
	await _shot("layout")
	await _pick("核对")
	await _press_pad(JOY_BUTTON_B)
	_check(yard.fleet_yard_roster()[0].crew_max==int(ship.crew_max)-1 and not _view._interior.md_detail,"one less berth")
	await _pick("继续")
	await _press_pad(JOY_BUTTON_A)
	await _pick("帆装")
	await _pick(yard.ship_name)
	await _shot("sails")
	await _press_pad(JOY_BUTTON_B)
	await _press_pad(JOY_BUTTON_B)
	_check(yard._yard_fittings.get("flagship",{}).has("rig"),"sail rig applies")
	await _pick("继续")
	await _press_pad(JOY_BUTTON_A)
	await _pick("更改船名")
	await _pick(yard.ship_name)
	var field=_viewport.gui_get_focus_owner()
	if _check(field is LineEdit,"ship name focus"):
		for letter in "清远":
			for pressed in [true,false]:
				var key := InputEventKey.new()
				key.keycode = KEY_UNKNOWN
				key.unicode = letter.unicode_at(0)
				key.pressed = pressed
				_viewport.push_input(key,true)
			await _settle()
		_check(field.text=="清远", "name input replaces selection")
		await _settle()
		await _shot("rename")
		await _press_pad(JOY_BUTTON_B)
		await _shot("renaming")
		await _press_pad(JOY_BUTTON_B)
		_check(yard.ship_name=="清远","rename applied")
		await _pick("继续")
		await _press_pad(JOY_BUTTON_A)
	await _press_pad(JOY_BUTTON_A)
	await _shot("end")
	_check(md.menu_open and not _view._interior.md_detail and _view._shipyard_panel._category_id.is_empty(),"pad back to yard root")
	await _finish()
