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
	for port in [136,94,99,98]:
		await _bank_visit(port)
	for port in [132,130,135,98,99,131,132]:
		await _tavern_visit(port)
	await _finish()


func _at_counter(port: int, slot: int) -> Game:
	var g:=Game.new()
	g.start_east("urano" if port in [98,99] else "ming")
	g._departed=true
	g.balance=25000
	g.location=str(Game.TOWN_IDS.find_key(port))
	g.seville_tick=20
	if not _check(g.act("door_"+str(slot)) and g.seville_slot==slot, str(port)+" enter "+str(slot)):return null
	await _mount(g)
	await _finish_entry()
	var stage=_view._live_stage
	var target:=Vector2(_view._interior._counter_cell(stage))
	_button(JOY_BUTTON_DPAD_UP,true)
	var until:=Time.get_ticks_msec()+3600
	while stage.actor_cell("captain")!=target and Time.get_ticks_msec()<until and not _view.md_ui.menu_open:
		await process_frame
	_button(JOY_BUTTON_DPAD_UP,false)
	await _finish_entry()
	if not _view.md_ui.menu_open:await _press_pad(JOY_BUTTON_B)
	await _settle()
	await _shot(str(port)+"_desk"+str(slot))
	if not _check(_view.md_ui.menu_open, "open menu "+str(port)):return null
	return g


func _bank_visit(port: int) -> void:
	var g=await _at_counter(port,8)
	if g==null:return
	_check(g.at_bank(),"bank open")
	await _pick("存款")
	await _press_pad(JOY_BUTTON_DPAD_LEFT)
	await _press_pad(JOY_BUTTON_B)
	await _shot(str(port)+"_deposit")
	await _press_pad(JOY_BUTTON_A)
	await _press_pad(JOY_BUTTON_A)
	_check(g.balance==25000 and g.bank_account==0 and not is_instance_valid(_view._port_popup),"cancel before paying")
	for row in [["存款",0,25000],["取款",25000,0],["借款",26000,-1000],["还款",25000,0]]:
		await _pick(row[0])
		await _press_pad(JOY_BUTTON_DPAD_LEFT)
		await _press_pad(JOY_BUTTON_B)
		await _press_pad(JOY_BUTTON_B)
		_check(g.balance==row[1] and g.bank_account==row[2],str([port,row[0],g.balance,g.bank_account]))
		var copy:=Game.new()
		_check(copy.restore(JSON.parse_string(JSON.stringify(g.to_save()))) and copy.balance==row[1]
			and copy.bank_account==row[2],"round trip "+row[0])
		await _shot(str(port)+"_"+str(row[2]))
	await _press_pad(JOY_BUTTON_A)


func _tavern_visit(port: int) -> void:
	var g=await _at_counter(port,1)
	if g==null:return
	await _pick("请水手喝酒 · 3 金/瓶")
	_check(g._tavern_service=="drinks" and g.balance==25000,"price before purchase")
	await _pick("请喝 1 瓶 · 3 金币")
	await _settle()
	var funds=_view._interior.get_node_or_null("ReceiptFunds")
	_check(g.balance==24997 and "支付 3 金币" in _view._interior._fac_npc_quote.text,"visible receipt and debit")
	_check(is_instance_valid(funds) and funds.is_visible_in_tree() and funds.global_position.y>0,"cash in view")
	await _shot(str(port)+"_drinks")
	await _press_pad(JOY_BUTTON_A)
	_check(g._tavern_service.is_empty() and _view.md_ui.menu_open,"cancel drink selection")
	await _press_pad(JOY_BUTTON_A)
	_check(not _view.md_ui.menu_open,"resume walking")
	var until:=Time.get_ticks_msec()+3800
	_button(JOY_BUTTON_DPAD_DOWN,true)
	while g.location.ends_with("_room") and Time.get_ticks_msec()<until:await process_frame
	_button(JOY_BUTTON_DPAD_DOWN,false)
	await _settle()
	_check(g.location==Game.TOWN_IDS.find_key(port) and g.balance==24997,"walk out "+str(port))
