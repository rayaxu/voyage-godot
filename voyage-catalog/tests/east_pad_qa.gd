extends "res://tests/gamepad_qa.gd"

func _run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport=SubViewport.new()
	_viewport.size=Vector2i(960,540)
	_viewport.gui_embed_subwindows=true
	_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view=OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.slots.directory="user://test-east-pad/%d"%OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.music.set_muted(true)
	await _settle()
	_view.md_ui.switch(true)
	for id in ["ming","urano"]:
		_view._navigate("select")
		await _settle()
		var grid:=_view.find_child("CaptainFiles",true,false)
		assert(grid.get_child_count()==8)
		await _press_pad(JOY_BUTTON_DPAD_DOWN)
		for i in (2 if id=="ming" else 3):
			await _press_pad(JOY_BUTTON_DPAD_RIGHT)
		assert(_viewport.gui_get_focus_owner().get_parent().name==id,"focus "+id)
		await _press_pad(JOY_BUTTON_A)
		assert(is_instance_valid(_view._port_popup))
		_view._close_port_popup()
		_view._start_game(id)
		await _settle()
		assert(_view._east_page.index==0)
		var total:int=_view._east_page.scene.lines.size()
		for i in total:
			await _press_pad(JOY_BUTTON_A)
			if i<total-1:assert(_view._east_page.index==i+1,"pad A progresses one speech")
		assert(_view.game.east.step==1)
		assert(is_instance_valid(_view.port_ui))
		_view._open_voyage_log()
		await _settle()
		assert(_has_text(_view._port_popup,"福州"))
		_view._close_port_popup()
		assert(_view._save("manual"))
		_view._load_slot("manual")
		await _settle()
		assert(_view.game.captain_id==id and _view.game.east.step==1)
		print("PAD_RESUME_OK ",id)
	_view.queue_free()
	await process_frame
	print("EAST_PAD_OK")
	quit()
