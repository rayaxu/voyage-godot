extends "res://tests/pc_purse_frames_qa.gd"

func _run()->void:
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport=SubViewport.new()
	_viewport.size=Vector2i(960,540)
	_viewport.gui_embed_subwindows=true
	_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view=OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory="user://counter-review"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.md_ui.switch(true)
	await _settle()
	var market:=_fixture("market")
	market.balance = 1000
	market._water_tenths = 100
	market._food_tenths = 100
	var good:=int(market.market_buy_rows()[0].id)
	await _mount(market)
	await _finish_entry()
	var order=_view.md_ui.MarketCounter.new(_view)
	_view.md_ui.market_order=order
	order.goods()
	await _settle()
	_check(_viewport.gui_get_focus_owner().name=="BuyGood_%d"%good,"first buy offer")
	await _press_pad(JOY_BUTTON_B)
	for step in 4:
		if _view._port_popup.name == &"MDMarketNumber": break
		await _press_pad(JOY_BUTTON_B)
	_check(_view._port_popup.name==&"MDMarketNumber","buyer reached quantity")
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _press_pad(JOY_BUTTON_DPAD_UP)
	_check(order.number==1 and order.price==36,"1 crate for 36")
	await _shot("buy1_quote")
	await _trace(order,"buy1",1000,964,5,true)
	_check(market.merchant_stock(good)==1,"bought one")
	for n in 14: await process_frame
	await _shot("buy1_done")
	for kind in ["water","food"]:
		_view._close_port_popup()
		var pier:=_fixture("pier")
		pier.balance=1000
		pier._water_tenths=100
		pier._food_tenths=100
		pier.sailing_lesson_seen=true
		pier.trade_lesson_seen=true
		await _mount(pier)
		await _finish_entry()
		_view.md_ui._supplies()
		await _settle()
		await _press_pad(JOY_BUTTON_DPAD_DOWN)
		await _press_pad(JOY_BUTTON_B)
		var sheet=_view.md_ui.provision
		var water:bool=kind=="water"
		if not water: await _press_pad(JOY_BUTTON_DPAD_RIGHT)
		_check(_viewport.gui_get_focus_owner()==sheet.buttons[int(not water)],"column selected")
		await _press_pad(JOY_BUTTON_B)
		await _press_pad(JOY_BUTTON_DPAD_LEFT)
		_check(sheet.amount==(60 if water else 50) and pier.balance==1000,"all available")
		await _shot(kind+"_quote")
		await _trace(sheet,"water60" if water else "food50",1000,1000 if water else 0,5 if water else 10,false)
		_check(pier._water_tenths==(700 if water else 100) and pier._food_tenths==(100 if water else 600),"inventory")
		_check(pier.ship_hold_space(0)==(0 if water else 10),"free hold")
	await _finish()
