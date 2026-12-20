extends "res://tests/gamepad_qa.gd"

func _check_log_page() -> void:
	var sheet = _view.find_child("LastLogPage",true,false)
	_check(is_instance_valid(sheet) and sheet.is_visible_in_tree() and sheet.get_theme_stylebox("panel") is StyleBoxTexture,"text backed by parchment")
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	var screen:=_viewport.get_texture().get_image()
	var paper:=screen.get_pixel(100,260)
	_check(paper.r>0.7 and paper.g>0.6 and paper.b<paper.g,"rendered log has light paper behind dark text")

func _walk_to_quay() -> bool:
	for frame in 200:
		if _view._facility_arrived: break
		await process_frame
	await _settle()
	var stage = _view._live_stage
	if not is_instance_valid(stage): return false
	var path: Array = stage._room.entry_walk_path
	var start := Vector2i(stage.actor_cell("captain").round())
	print("PATH ",path," FROM ",start)
	var at := path.find_custom(func(pt):return Vector2i(pt[0],pt[1])==start)
	if at < 0: return false
	var keys := {Vector2i.LEFT:JOY_BUTTON_DPAD_LEFT,Vector2i.UP:JOY_BUTTON_DPAD_UP,
		Vector2i.RIGHT:JOY_BUTTON_DPAD_RIGHT,Vector2i.DOWN:JOY_BUTTON_DPAD_DOWN}
	for i in range(at+1,path.size()):
		if _view.md_ui.menu_open: break
		var target := Vector2i(path[i][0],path[i][1])
		var delta := target - Vector2i(stage.actor_cell("captain").round())
		if not keys.has(delta): return false
		_button(keys[delta],true)
		var until := Time.get_ticks_msec()+4000
		while Time.get_ticks_msec()<until:
			if stage.actor_cell("captain")==Vector2(target) or _view.md_ui.menu_open: break
			await process_frame
		_button(keys[delta],false)
		await _settle()
		print("REACHED ",stage.actor_cell("captain")," TO ",target)
	if not _view.md_ui.menu_open:
		_button(JOY_BUTTON_DPAD_UP,true)
		for frame in 12:
			await process_frame
			if _view.md_ui.menu_open: break
		_button(JOY_BUTTON_DPAD_UP,false)
		await _settle()
	if not _view.md_ui.menu_open: await _press_pad(JOY_BUTTON_B)
	if not _view.md_ui.menu_open: return false
	var focus := _viewport.gui_get_focus_owner() as Button
	if focus and focus.text == "继续": await _press_pad(JOY_BUTTON_B)
	focus = _viewport.gui_get_focus_owner() as Button
	if not focus or focus.text != "出航": return false
	await _press_pad(JOY_BUTTON_B)
	return _view.md_ui.counter.is_visible_in_tree() and _view._interior._fac_dialogue.is_visible_in_tree()

func _run()->void:
	if DisplayServer.get_name() != "headless": Engine.max_fps = 60
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport=SubViewport.new()
	_viewport.size=Vector2i(960,540)
	_viewport.gui_embed_subwindows=true
	_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view=OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory="user://storm-pad"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.md_ui.switch(true)
	await _settle()
	var snapshot: Dictionary = {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--nagasaki="):
			snapshot=JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--nagasaki=")))
	if snapshot.is_empty():
		var g:=Game.new()
		g.start_east("urano",true)
		g.east.finish(g,0)
		g.location="nagasaki"
		g.inventory.append(Game.Outfitter.STORM_OIL)
		g._departed=true
		snapshot=g.to_save()
	for use_oil in [true,false]:
		var game:=Game.new()
		if not _check(game.restore(snapshot.duplicate(true)), "restore at Nagasaki"):
			await _finish()
			return
		# Controlled weather input and hull, on a separate copy of the route.
		# No storm is injected. The normal forecast and damage logic must run.
		# Use the inn to set the day-start clock just as in the JP trace.
		if not _check(game.act("door_4") and game.act("inn_stay",8) and game.seville_tick==16, "wake at 08:00"):
			await _finish()
			return
		game.sailing_weather.oil_days=0
		game.sailing_weather.seed=777
		game._fleet_hull=50
		game.sailing_lesson_seen=true
		if not _check(game.act("door_3"), "port office"):
			await _finish()
			return
		await _mount(game)
		if not _check(await _walk_to_quay(),"walk to clerk and ask to sail"):
			print("QUAY ",_view._live_stage.actor_cell("captain")," ",_viewport.gui_get_focus_owner())
			await _shot("walk_failed")
			await _finish()
			return
		await _settle()
		print("OFFICE ",game.departure_notice)
		_check(game._departure_confirmation and game.departure_notice.contains("暴风雨"),"clerk gives warning")
		await _shot("quay_storm")
		var visible_warning:=false
		for label in _view._interior._fac_dialogue.find_children("*","Label",true,false):
			if label.is_visible_in_tree() and "暴风雨" in label.text: visible_warning=true
		_check(visible_warning, "storm warning in visible dialogue")
		for cycle in 12:
			var current:=_viewport.gui_get_focus_owner() as Button
			if current and current.text=="确认出港": break
			await _press_pad(JOY_BUTTON_RIGHT_SHOULDER)
		_button(JOY_BUTTON_B,true)
		_button(JOY_BUTTON_B,false)
		for frame in 36:
			if is_instance_valid(_view.sea): break
			await process_frame
		if not _check(is_instance_valid(_view.sea),"ship afloat"):
			await _finish()
			return
		_view.sea._application_suspended=true
		var forecast:=false
		var hits:=0
		var previous:=game._flagship_hull()
		var last_wave := -1
		for tick in 96:
			if game.voyage_lost: break
			_view.sea._observe_sailing_weather()
			var hull:=game._flagship_hull()
			if hull!=previous:
				if last_wave>=0: _check(tick-last_wave==8, "four hours between waves")
				last_wave=tick
				hits+=1
				print("WAVE ",tick," ",previous," -> ",hull)
				_check(forecast,"no damage before warning")
			previous=hull
			if game.voyage_lost: break
			if is_instance_valid(_view._port_popup):
				await _settle()
				var panel:=_view._port_popup.name
				if panel==&"StormWarning":
					forecast=true
					_check(game.pending_forecast=="warning" and _view.music.current=="sea_ali","captain theme through warning")
					_check(game.sailing_weather.storm_pending and not _view.sea._terrain.storm_active,"first wave pending, day colours")
					_check(hull==50 and _view.sea.dialogue_paused,"warning held")
					await _press_pad(JOY_BUTTON_DPAD_LEFT)
					_check(_view.sea.dialogue_paused and is_instance_valid(_view._port_popup),"direction cannot dismiss")
					if use_oil:
						await _press_pad(JOY_BUTTON_DPAD_UP)
						await _shot("storm_oil")
						_check(_viewport.gui_get_focus_owner().name==&"CalmStorm","oil reachable")
						await _press_pad(JOY_BUTTON_B)
						_check(_view.music.current=="sea_ali" and not _view.sea._terrain.storm_active,"oil prevents wind and brown seas")
						_check(not game.sailing_weather.storm and game.sailing_weather.oil_days>0 and game._flagship_hull()==50,"saved by oil")
						break
					await _shot("storm_warning")
				elif panel==&"StormHit":
					_check(_view.music.current=="sea_storm" and _view.sea._terrain.storm_active,"first wave wind and brown seas")
					await _shot("storm_first_hit")
				await _press_pad(JOY_BUTTON_A)
				if panel==&"StormWarning":
					_check(_view.music.current=="sea_storm" and not _view.sea._terrain.storm_active,"wind acknowledged before first damage")
			game.pass_sea_ticks(1)
		print("STORM END ",use_oil," ",hits," ",game.voyage_lost)
		_check(forecast,"weather reached")
		if not use_oil:
			if not _check(game.voyage_lost and hits>0,"wreck observed"): break
			await _settle()
			await _shot("shipwreck")
			await _check_log_page()
			_check(_view.find_child("VoyageRecovery",true,false)==null,"loss page before loading")
			await _press_pad(JOY_BUTTON_B)
			await _shot("load_after_wreck")
			await _check_log_page()
			_check(is_instance_valid(_view.find_child("VoyageRecovery",true,false)),"recovery offered")
			await _press_pad(JOY_BUTTON_B)
			_check(not _view.game.voyage_lost and _view.game.current_port_id()==99 and _view.game._flagship_hull()==50,"load pre-departure snapshot at Nagasaki")
	await _finish()
