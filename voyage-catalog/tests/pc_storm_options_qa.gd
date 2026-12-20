extends "res://tests/gamepad_qa.gd"
const Options := preload("res://pc_options.gd")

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
	Options.show_options(_view)
	await _settle()
	var balance: CheckButton = _view._port_popup.find_child("StormBalance", true, false)
	_check(balance.button_pressed and Options.Weather.storm_balance, "balance is default")
	balance.grab_focus()
	await _shot("storm-on")
	await _press_pad(JOY_BUTTON_B)
	_check(not Options.Weather.storm_balance and not balance.button_pressed,"circle switches to native")
	await _shot("storm-off")
	await _press_pad(JOY_BUTTON_B)
	_check(Options.Weather.storm_balance and balance.button_pressed,"circle restores balance")
	_view._close_port_popup()
	await _settle()
	var market:=_fixture("market")
	market.balance = 99999999
	market._set_bank_account(999999999,true)
	await _mount(market)
	await _finish_entry()
	var order=_view.md_ui.MarketCounter.new(_view)
	_view.md_ui.market_order=order
	order.goods()
	await _settle()
	await _shot("prices")
	await _press_pad(JOY_BUTTON_B)
	for step in 4:
		if _view._port_popup.name == &"MDMarketNumber": break
		await _press_pad(JOY_BUTTON_B)
	await _press_pad(JOY_BUTTON_DPAD_LEFT)
	await _shot("rich")
	var purse: Control = _view._port_popup.find_child("MDPurse",true,false)
	_check(is_instance_valid(purse) and _view._port_popup.get_global_rect().encloses(purse.get_global_rect()),"purse fits")
	_check(purse.bank.text=="999999999","nine digit savings")
	_finish()
