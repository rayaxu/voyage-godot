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
	await _press_pad(JOY_BUTTON_DPAD_LEFT)
	_check(order.number==27 and market.balance==1000,"27 at 36")
	_check_quote(market,good)
	await _shot("buy_limit")
	await _trace(order,"buy27",1000,28,6,true)
	_check(market.merchant_stock(good)==27,"bought")
	order._cargo(0)
	await _settle()
	await _press_pad(JOY_BUTTON_B)
	await _press_pad(JOY_BUTTON_DPAD_LEFT)
	_check(order.number==27 and market.balance==28,"27 at 20")
	_check_quote(market,good)
	await _shot("sell_limit")
	await _trace(order,"sell27",28,568,3,false)
	_check(market.merchant_stock(good)==0,"sold")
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
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _press_pad(JOY_BUTTON_B)
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _press_pad(JOY_BUTTON_DPAD_UP)
	var sheet=_view.md_ui.provision
	_check(sheet.amount==1 and sheet.selected==1,"one food")
	await _trace(sheet,"food1",1000,980,10,false)
	_check(pier._food_tenths==110 and pier._water_tenths==100,"one barrel")
	await _finish()

func _check_quote(g, item:int)->void:
	var port:int=g.current_port_id()
	var indicator = _view._port_popup.find_child("PortPriceIndex",true,false)
	_check(is_instance_valid(indicator) and indicator.text=="%d%%"%g.market_rates.average_percent(port),"local price retained")
	var rate:="%s（%d%%）"%[g.MARKET_DATA.data.names[item],g.market_rates.percent(port,item)]
	var labels:=_view._port_popup.find_children("*","Label",true,false)
	_check(labels.any(func(l):return l.is_visible_in_tree() and l.text.contains(rate)),"article index in quotation")


func _trace(order, tag:String, before:int, after:int, first:int, blank:bool)->void:
	var gpu:=DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().is_empty()
	var line:=PackedStringArray()
	await process_frame
	_button(JOY_BUTTON_B,true)
	_button(JOY_BUTTON_B,false)
	for frame in 13:
		if frame>0: await process_frame
		if gpu: await RenderingServer.frame_post_draw
		if not _check(is_instance_valid(order.purse) and _view.game.balance==after,tag+" payment "+str(frame)):return
		var purse:Control=order.purse
		var digits:String=purse.coins.text if purse.coins.self_modulate.a>0.0 else "_"
		var expect:="_" if blank and frame==first-1 else str(before if frame<first else after)
		line.append(digits)
		_check(digits==expect,tag+" frame "+str(frame)+" "+digits)
		if tag in ["water60","food50","food1"]:
			var water:=tag=="water60"
			var tick:=7 if water else 10
			var stock:=int(70 if water else (60 if tag=="food50" else 11))
			var free:=70-stock
			var used:Label=_view._port_popup.find_child("HoldUsed",true,false)
			var free_field:Label=_view._port_popup.find_child("SupplyFree",true,false)
			_check(order.buttons[order.selected].text==str(10 if frame<tick-3 else stock),tag+" visible stock frame "+str(frame))
			_check(free_field.text==str(60 if frame<tick-2 else free),tag+" free space frame "+str(frame))
			_check((used.self_modulate.a==0.0 if frame==tick-1 else used.text==("20/80" if frame<tick else "%d/80"%(80-free)) and used.self_modulate.a==1.0),tag+" load frame "+str(frame))
		if gpu:
			var path:=OS.get_cmdline_user_args()[0].path_join("%s_%02d.png"%[tag,frame])
			var result:=_viewport.get_texture().get_image().save_png(path)
			_check(result==OK,"saved")
			print("GEOMETRY ",tag," ",frame," ",purse.coins.get_global_rect()," ",purse.get_child(0).get_global_rect())
	print("TRACE ",tag," ",",".join(line))
