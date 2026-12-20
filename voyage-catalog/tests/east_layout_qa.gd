extends "res://tests/gamepad_qa.gd"
## Synthetic pad input, real prologue, manual reload and actual storm modal.
## A forced wave tests the modal independently of weather RNG.
const OIL=Game.Outfitter.STORM_OIL

func _run()->void:
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport=SubViewport.new()
	_viewport.size=Vector2i(960,540)
	_viewport.gui_embed_subwindows=true
	_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view=OpeningScene.instantiate()
	_viewport.add_child(_view)
	_view.slots.directory="user://east_layout_%d"%OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.music.set_muted(true)
	await _settle()
	_view.md_ui.switch(true)
	_view._start_game("urano")
	await _settle()
	var s=_view._east_page
	var g=_view.game
	for message in ["已靠泊福州","已读取即时存档","即时存档已保存","已继续上次航程"]:
		_view._message(message)
		assert(not _view._status.visible)
	_view._message("自动存档失败，请检查可用存储空间。")
	assert(_view._status.visible)
	_view._message("")
	assert(not OIL in g.inventory)
	for i in 9:await _press_pad(JOY_BUTTON_B)
	assert("圣香油" in s.text.text)
	for dims in [Vector2i(960,720),Vector2i(1280,540),Vector2i(960,540)]:
		_viewport.size=dims
		await _settle()
		for mode in [true,false]:
			_view.crt=mode
			_view._update_display()
			await _settle()
			var bounds:Rect2=s.get_global_rect()
			var paper:Rect2=s.sheet.get_global_rect()
			print("LAYOUT ",dims," CRT ",mode," bounds ",bounds," paper ",paper)
			assert(absf(paper.end.y-bounds.end.y)<2.5 and bounds.encloses(paper))
			for child in [s.who,s.text,s.face,s.buttons]:
				assert(paper.encloses(child.get_global_rect()))
			assert(s.backdrop.get_node("CRTMask").visible==mode)
			assert(s.face.get_node("CRTMask").visible==mode)
			assert((s.material==null)==mode)
			assert(s.text.material==null and s.sheet.material==null)
			await _shot("intro_"+str(dims.x)+"_"+str(dims.y)+"_"+str(mode))
	for i in range(9,s.scene.lines.size()):await _press_pad(JOY_BUTTON_B)
	assert(g.east.step==1 and g.inventory.count(OIL)==1)
	assert(not g.east.finish(g,0) and g.inventory.count(OIL)==1)
	assert(_view._save("manual"))
	_view._load_slot("manual")
	await _settle()
	g=_view.game
	assert(g.east.step==1 and g.inventory.count(OIL)==1)
	if not g.at_supply_pier():
		if g.location=="regional_pier":assert(g.act("enter_harbor_town"))
		assert(g.act("door_3"))
	if g._denied_facility_slot>=0:assert(g.act("wait_open"))
	assert(g.at_supply_pier())
	var q=g.full_supply_quote()
	# The larger starting hull can hold more than the opening purse buys.
	if not q.loads.is_empty() and q.cost<=g.balance:assert(g.fill_stores(q))
	assert(g._ready_to_depart())
	assert(g.act("sail"))
	_view._act("confirm_sail")
	assert(is_instance_valid(_view.sea))
	_view.sea.set_physics_process(false)
	await _settle()
	_view._message("测试回执","success")
	_view._process(4.0)
	assert(not _view._status.visible and _view.notice.is_empty())
	_view._message("测试回执","success")
	_view._message("测试警告","warning")
	_view._process(4.0)
	assert(_view._status.visible and _view.notice=="测试警告")
	_view._message("")
	await _press_pad(JOY_BUTTON_B)
	await _press_pad(JOY_BUTTON_DPAD_UP)
	assert(_viewport.gui_get_focus_owner().name=="sail")
	await _press_pad(JOY_BUTTON_B)
	await _shot("sail_menu")
	for i in 16:
		if _viewport.gui_get_focus_owner().text=="入港":break
		await _press_pad(JOY_BUTTON_RIGHT_SHOULDER)
	assert(_viewport.gui_get_focus_owner().text=="入港")
	await _press_pad(JOY_BUTTON_B)
	await _shot("quay_confirm")
	assert(_view._port_popup.name=="PortDockConfirm" and not is_instance_valid(_view._sea_commands_panel))
	await _press_pad(JOY_BUTTON_A)
	assert(not _view.sea.dialogue_paused and g.is_at_sea())
	# Explicitly exercise the two-target case without moving the ship.
	_view.sea.nearby_village=130
	_view._open_dock_orders()
	await _settle()
	assert(is_instance_valid(_view._sea_commands_panel))
	for target in ["TravelDestination131","TravelDestination130"]:
		assert(_view._sea_commands_panel.find_child(target,true,false)!=null)
	_view._close_sea_commands()
	_view.sea.nearby_village=-1
	await _settle()
	for trial in 3:
		g.sailing_weather.storm=true
		g.sailing_weather.storm_pending=false
		g.storm_impact_notice=true
		_view._after_sea_time(false)
		await _settle()
		var popup=_view._port_popup
		assert(is_instance_valid(popup) and popup.name=="StormHit")
		var option=popup.find_child("CalmStorm",true,false)
		assert((option!=null)==(trial!=2))
		assert(_viewport.gui_get_focus_owner().text=="继续")
		if trial==1:
			await _press_pad(JOY_BUTTON_DPAD_UP)
			assert(_viewport.gui_get_focus_owner()==option)
		await _press_pad(JOY_BUTTON_B)
		assert(not is_instance_valid(_view._port_popup))
		assert(g.sailing_weather.storm==(trial!=1))
		assert(g.inventory.count(OIL)==int(trial==0))
		if trial==1:
			assert(g.sailing_weather.oil_days>0)
			_view._load_slot("auto")
			_view.sea.set_physics_process(false)
			await _settle()
			assert(_view.game!=g)
			g=_view.game
			assert(not OIL in g.inventory and not g.sailing_weather.storm and g.sailing_weather.oil_days>0)
	print("EAST_LAYOUT_OK 3 resolutions x 2 modes, pad default/up, one bottle, manual and auto reload")
	_view.music.set_muted(false)
	_view.music.stop()
	_view.music.stream=null
	_viewport.queue_free()
	if DisplayServer.get_name()!="headless":OS.delay_msec(160)
	for i in 10:await process_frame
	quit()
