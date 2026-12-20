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
	for id in ["ming","urano"]:
		await _read_order(id)
	await _finish()

func _read_order(id:String) -> void:
	var g:=Game.new()
	g.start_east(id)
	g._advance_bank_calendar(7 if id=="ming" else 17)
	g.economy.trade_fame=1200
	g.balance=92000
	g._active_visit={}
	g.seville_tick=20
	g.seville_slot=6
	g.location=str(Game.TOWN_IDS.find_key(Game.Court.CAPITALS.find_key(g.country_id)))+"_room"
	g._announce_court_invitation(6)
	g.seville_slot=5
	await _mount(g)
	await _finish_entry()
	var stage=_view._live_stage
	var target:=Vector2(_view._interior._counter_cell(stage))
	print("DOOR ",stage.actor_cell("captain")," -> ",target," ",g._court_status()," ",_view._action_ids())
	await _shot(id+"_gate")
	_button(JOY_BUTTON_DPAD_UP,true)
	var until:=Time.get_ticks_msec()+2800
	while stage.actor_cell("captain")!=target and Time.get_ticks_msec()<until and not _view.md_ui.menu_open:
		await process_frame
	_button(JOY_BUTTON_DPAD_UP,false)
	await _finish_entry()
	if not _view.md_ui.menu_open:await _press_pad(JOY_BUTTON_B)
	await _settle()
	var menu=_view.md_ui
	print("DESK ",stage.actor_cell("captain"), " ",menu.menu_open," ",_viewport.gui_get_focus_owner())
	await _shot(id+"_counter")
	if not _check(menu.menu_open,"audience from floor"):return
	await _pick("谒见")
	await _shot(id+"_orders")
	await _pick("接受"+Game.Letters.authority(g.country_id)+"委托")
	await _settle()
	var name:="堺折扇" if id=="urano" else "云锦"
	_check(name in _view.notice and _view.notice==_view._interior._fac_npc_quote.text,"cargo receipt")
	await _shot(id+"_receipt")
	await _pick("谒见")
	await _pick("查阅差帖")
	_check(name in _view.notice and "已有 0 箱" in _view._interior._fac_npc_quote.text,"order progress")
	await _shot(id+"_register")
	await _pick("谒见")
	await _pick("询问免税证与私掠证")
	_check("70000" in _view.notice and "1000" in _view.notice,"preview both permit requirements")
	await _shot(id+"_papers")
	g._set_piracy_fame(1300)
	await _pick("谒见")
	await _pick("查阅差帖")
	await _pick("谒见")
	await _shot(id+"_permits")
	await _pick("免税证　70000 金币")
	_check(g.balance==22000 and g.has_tax_permit(g.country_id),"permit debits quoted price")
	await _pick("谒见")
	await _pick("申请私掠证")
	_check(g.has_privateer_permit(g.country_id) and g.balance==22000,"privateer licence issued")
	await _shot(id+"_granted")
	var saved:=Game.new()
	_check(saved.restore(JSON.parse_string(JSON.stringify(g.to_save()))) and saved.has_tax_permit(g.country_id)
		and saved.has_privateer_permit(g.country_id),"both permits restored")

	_view._open_voyage_log()
	await _settle()
	var row=_view.find_child("VoyageCourtOrder",true,false)
	_check(is_instance_valid(row) and name in row.text,"journal order")
	if is_instance_valid(row):
		var parent=row.get_parent()
		while parent and not (parent is ScrollContainer):parent=parent.get_parent()
		if parent:parent.ensure_control_visible(row)
	await _shot(id+"_log")
	for n in 3:
		if not is_instance_valid(_view._port_popup):break
		await _press_pad(JOY_BUTTON_A)
