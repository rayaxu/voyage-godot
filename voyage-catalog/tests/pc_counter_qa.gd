extends "res://tests/gamepad_qa.gd"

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
	var lot:=market.settle_trade(good,true,27,0)
	_check(lot.units>0,"stock")
	await _mount(market)
	await _finish_entry()
	var order=_view.md_ui.MarketCounter.new(_view)
	_view.md_ui.market_order=order
	order.goods()
	await _settle()
	await _shot("goods")
	for ship in [market.ALL_SHIPS,0]:
		order._cargo(ship)
		await _settle()
		var row=_view._port_popup.find_child("SellGood_%d"%good,true,false)
		row.grab_focus()
		await _press_pad(JOY_BUTTON_B)
		var cash=market.balance
		await _press_pad(JOY_BUTTON_DPAD_LEFT)
		print("SELL LEFT ",ship," ",order.number," / ",order.maximum)
		_check(order.number==order.maximum and order.maximum==lot.units,"sell left maximum")
		_check(cash==market.balance,"preview only")
		_key(KEY_DOWN)
		await _settle()
		_check(order.number!=lot.units,"keyboard changes draft quantity")
		_key(KEY_LEFT)
		await _settle()
		_check(order.number==lot.units and cash==market.balance,"keyboard left restores maximum without charge")
		var quote:=market.trade_quote(good,false,order.maximum,ship)
		_check(order.purse.estimate.text=="余 %d"%quote.cash_after,"quote includes cash cap")
		if ship==0:
			await _shot("sale_max")
			await _press_pad(JOY_BUTTON_B)
			for frame in 10: await process_frame
			_check(market.balance==quote.cash_after and market.merchant_stock(good)==0,"sale committed once")
			_check(order.purse.value==market.balance and order.purse.coins.text==str(market.balance%10000),"last crate cash")
			print("MD quote ", good, " ", cash," -> ",market.balance)
			await _shot("sold")
		else:
			await _press_pad(JOY_BUTTON_A)
	_view._close_port_popup()
	var pier:=_fixture("pier")
	pier.balance = 1000
	pier._water_tenths = 100
	pier._food_tenths = 100
	pier.trade_lesson_seen=true
	pier.sailing_lesson_seen=true
	await _mount(pier)
	await _finish_entry()
	_view.md_ui._supplies()
	await _settle()
	await _shot("fleet_provisions")
	await _press_pad(JOY_BUTTON_DPAD_DOWN)
	await _press_pad(JOY_BUTTON_B)
	if not _view.md_ui.provision:
		_check(false,"ship supply entry")
		await _finish()
		return
	var sheet=_view.md_ui.provision
	_check(_viewport.gui_get_focus_owner()==sheet.buttons[0],"water selected")
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	_check(_viewport.gui_get_focus_owner()==sheet.buttons[1],"right selects food")
	await _shot("food")
	await _press_pad(JOY_BUTTON_DPAD_LEFT)
	_check(_viewport.gui_get_focus_owner()==sheet.buttons[0],"food left is water")
	await _press_pad(JOY_BUTTON_B)
	await _press_pad(JOY_BUTTON_DPAD_LEFT)
	_check(sheet.amount==pier.supply_limit("water",0),"water left is maximum")
	_key(KEY_DOWN)
	await _settle()
	_check(sheet.amount!=sheet.maximum,"water keyboard edit")
	_key(KEY_LEFT)
	await _settle()
	_check(sheet.amount==sheet.maximum,"water keyboard maximum")
	await _press_pad(JOY_BUTTON_A)
	_check(pier.balance==1000 and pier._water_tenths==100,"cancel water")
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _press_pad(JOY_BUTTON_B)
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _press_pad(JOY_BUTTON_DPAD_UP)
	_check(sheet.amount==1 and pier.balance==1000 and sheet.purse.estimate.text=="余 980","preview food one")
	await _shot("food_one_quote")
	await _press_pad(JOY_BUTTON_B)
	for i in 15: await process_frame
	_check(pier._food_tenths==110 and pier.balance==980 and sheet.purse.coins.text=="980","food one settles once")
	await _shot("food_one")
	_check(_viewport.gui_get_focus_owner()==sheet.buttons[1],"same column after payment")
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	_check(_viewport.gui_get_focus_owner()==sheet.buttons[3],"four continuous choices")
	await _press_pad(JOY_BUTTON_DPAD_DOWN)
	await _press_pad(JOY_BUTTON_B)
	_check(sheet.unloading and _viewport.gui_get_focus_owner()==sheet.buttons[3],"unload toggle")
	_view._close_port_popup()
	_view.md_ui.details()
	await _settle()
	print("DETAILS ",_view._interior.md_detail, " menu ",_view.md_ui.menu_open)
	await _settle()
	var panel=_view._interior.find_child("SupplyCounter",true,false)
	if not is_instance_valid(panel) or not panel.is_visible_in_tree():
		_check(false,"visible supply")
		await _finish()
		return
	for pair in [[panel.food_button,JOY_BUTTON_DPAD_LEFT,panel.water_button],[panel.water_button,JOY_BUTTON_DPAD_RIGHT,panel.food_button],[panel.materials_button,JOY_BUTTON_DPAD_RIGHT,panel.ammo_button],[panel.ammo_button,JOY_BUTTON_DPAD_LEFT,panel.materials_button],[panel.food_button,JOY_BUTTON_DPAD_DOWN,panel.ammo_button],[panel.materials_button,JOY_BUTTON_DPAD_UP,panel.water_button]]:
		pair[0].grab_focus()
		await _press_pad(pair[1])
		var target=_viewport.gui_get_focus_owner()
		print("NAV ",pair[0].text.left(2)," -> ",target.text if target is Button else str(target)," wanted ",pair[2].text.left(2)," disabled=",pair[2].disabled)
		_check(target==pair[2],"supply focus")
	await _finish()
