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
	var shop:=_fixture("shop")
	shop._set_bank_account(273160,false)
	await _mount(shop)
	await _finish_entry()
	_view.md_ui._shop_stock(true)
	await _settle()
	_verify_cash(_view._port_popup,shop,"shop")
	await _shot("shop")
	await _press_pad(JOY_BUTTON_B)
	await _settle()
	_verify_cash(_view._port_popup,shop,"shop_quote")
	await _shot("shop_quote")
	await _press_pad(JOY_BUTTON_A)
	_view._close_port_popup()
	var inn:=_fixture("port_94_room")
	inn.seville_slot=1
	inn._set_bank_account(12750,false)
	await _mount(inn)
	await _finish_entry()
	_view.md_ui._hire_start()
	await _settle()
	_verify_cash(_view._port_popup,inn,"hire")
	await _press_pad(JOY_BUTTON_B)
	_verify_cash(_view._port_popup,inn,"hire number")
	var gold:=inn.balance
	var rate:=inn.hire_price()
	await _press_pad(JOY_BUTTON_DPAD_UP)
	_check(_view.md_ui._hire_count==1,"one sailor")
	_key(KEY_UP)
	await _settle()
	_check(_view.md_ui._hire_count==2,"keyboard adds exactly one sailor")
	_key(KEY_DOWN)
	await _settle()
	_check(_view.md_ui._hire_count==1,"keyboard removes one sailor")
	await _shot("hire")
	await _press_pad(JOY_BUTTON_B)
	var bill:=_verify_cash(_view._port_popup,inn,"hire quote")
	_check(bill!=null and bill.estimate.text=="余 %d"%(gold-rate),"accurate hire quote")
	await _shot("hire_quote")
	await _press_pad(JOY_BUTTON_B)
	await _settle()
	_check(inn.balance==gold-rate and inn.bank_account==12750,"cost of one sailor")
	await _shot("hired")
	var yard:=_fixture("port_94_room")
	yard.seville_slot=2
	yard.yard_lesson_seen=true
	yard._fleet_hull=20
	yard._set_bank_account(91485,false)
	await _mount(yard)
	await _finish_entry()
	gold=yard.balance
	var q=yard.fleet_yard_quote("flagship","repair",0,0,"")
	_check(not q.is_empty(),"yard quotes repairs")
	_view.md_ui._repair_estimate("flagship")
	await _settle()
	_verify_cash(_view._interior.get_node_or_null("ReceiptFunds"),yard,"repair")
	await _shot("repair")
	await _press_pad(JOY_BUTTON_DPAD_DOWN)
	_check(_viewport.gui_get_focus_owner().text == "修理","vertical key leaves repair selection unchanged")
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	_check(_viewport.gui_get_focus_owner().text == "取消","right selects decline")
	await _press_pad(JOY_BUTTON_B)
	_check(yard.balance==gold and yard._flagship_hull()==20,"cancel repair")
	_check(not _view._interior.has_node("ReceiptFunds"),"no price stuck")
	_view.md_ui._repair_estimate("flagship")
	await _settle()
	await _press_pad(JOY_BUTTON_B)
	_check(yard.balance==gold-q.price and yard._flagship_hull()==yard._flagship_hull_max(),"repair paid once")
	_view.md_ui._figure_price("flagship",0)
	await _settle()
	_verify_cash(_view._interior.get_node_or_null("ReceiptFunds"),yard,"carving")
	await _shot("figure")
	_view.md_ui._yard_detail("build")
	await _settle()
	var ledger = _view._shipyard_panel
	var cash_strip := _verify_cash(ledger.totals,yard,"build")
	var start_y := cash_strip.get_global_rect().position.y
	await _shot("yard")
	_check(ledger._due.is_visible_in_tree() and ledger._due.text.begins_with("费用 "),"build price visible")
	var scroll := _view._interior.right_wing_body().get_parent() as ScrollContainer
	scroll.scroll_vertical = 9999
	await _settle()
	_check(scroll.scroll_vertical>0 and is_equal_approx(cash_strip.get_global_rect().position.y,start_y),"funds stay pinned above scroll")
	_check(not _view._interior.has_node("ReceiptFunds"),"no stale price on page change")
	await _shot("yard_scroll")
	var exchange:=Game.new()
	exchange.start_east("ming",true)
	exchange.east.finish(exchange,0)
	_check(exchange.act("door_2") and exchange.east.finish(exchange,0) and exchange.act("to_street"),"delivery")
	exchange.location="port_136_room"
	exchange.seville_tick=18
	exchange.seville_slot=0
	exchange._set_bank_account(13545,false)
	await _mount(exchange)
	await _finish_entry()
	_view._open_market_investment()
	await _settle()
	_verify_cash(_view._port_popup,exchange,"east_investment")
	await _shot("investment")
	await _finish()

func _verify_cash(scope:Control,game:Game,place:String)->Control:
	if not _check(is_instance_valid(scope),place+" open"):return null
	var money:Control=scope.find_child("MDPurse",true,false)
	if not _check(is_instance_valid(money),place+" money"):return null
	_check(money.value==game.balance and money.bank.text==str(game.bank_account),place+" cash and savings")
	_check(money.is_visible_in_tree() and _viewport.get_visible_rect().grow(1).encloses(money.get_global_rect()),place+" in frame")
	return money
