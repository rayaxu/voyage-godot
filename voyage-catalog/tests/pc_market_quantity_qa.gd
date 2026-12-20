extends "res://tests/r10_menus_rooms_qa.gd"

const Market := preload("res://interior_ui/scripts/market_panel.gd")
const DEVICE := 7


func _run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(960, 540)
	_viewport.gui_embed_subwindows = true
	root.add_child(_viewport)
	_view = OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory = "user://pc-market-quantity-qa/%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if not _check(DirAccess.make_dir_recursive_absolute(_view.slots.directory) == OK, "isolated saves"):
		_finish()
		return
	await _settle()
	_view.md_ui.switch(false)
	var game := _fixture("market")
	game._set_bank_account(72640, true)
	game._append_yard_vessel("checkout", "caravela_latina",
		{"name":"护航舰", "hull":27, "crew":30, "guns":10, "movement":3, "hold":80})
	game._set_escort_crew(game.fleet_prizes[0], 8)
	var good := int(game.market_buy_rows()[0].id)
	_check(game.trade(good, true, 5, 0) and game.trade(good, true, 8, 1), "both holds contain the selected good")
	await _mount(game)
	var panel := _view._market_panel
	if not _check(is_instance_valid(panel) and not _view.md_ui.enabled, "actual non-MD trade counter"):
		_finish()
		return
	var entry := panel._quantity
	var cash := game.balance
	_check(panel._purse.value == cash and panel._purse.bank.text.contains("72640"), "purse and separate savings are visible")
	_check(panel._purse.get_combined_minimum_size().x <= panel._checkout.size.x, "purse fits inside the checkout wing")
	panel._select_good(good)
	panel._select_buy_ship(str(game.fleet_prizes[0].id))
	await _settle()
	var limit := game.trade_limit(good, true, 1)
	entry.grab_focus()
	entry.select_all()
	_key(KEY_LEFT)
	var quote := game.trade_quote(good, true, limit, 1)
	_check(limit > 0 and entry.text.to_int() == limit and entry.caret_column == 0
		and entry.has_focus(), "keyboard Left replaces the whole selected BUY amount with selected ship limit")
	_check(int(quote.cash_after) == _estimate(panel) and game.balance == cash, "buy preview quotes selected ship before charging")
	entry.caret_column = 1
	_key(KEY_LEFT)
	_check(entry.caret_column == 0 and entry.text.to_int() == limit, "keyboard Left continues native caret navigation")
	panel._set_checkout_quantity(0)
	panel._confirm.pressed.emit()
	_check(entry.text == "0" and panel._confirm.disabled and _estimate(panel) == -1
		and game.balance == cash, "zero quantity never moves funds")
	panel._set_checkout_quantity(2)
	var purchase := game.trade_quote(good, true, 2, 1)
	_check(_estimate(panel) == int(purchase.cash_after), "quantity change updates expected purchase balance")
	panel._confirm.pressed.emit()
	await _settle()
	_check(game.balance == int(purchase.cash_after) and game.ship_manifest(0).get(str(good),0) == 5
		and game.ship_manifest(1).get(str(good),0) == 10 and panel._purse.value == game.balance,
		"purchase settles in escort hold and refreshes purse")
	_check(game.bank_account == 72640, "purchase leaves bank savings intact")
	cash = game.balance
	game.balance = 0
	_view._refresh_market()
	entry.grab_focus()
	entry.select_all()
	_key(KEY_LEFT)
	_check(entry.text == "0" and panel._confirm.disabled and not entry.editable and _estimate(panel) == -1
		and game.balance == 0 and game.bank_account == 72640, "bank savings never raise the zero cash purchase limit")
	game.balance = cash
	_view._refresh_market()

	panel._select_page(Market.Page.SELL)
	panel._select_good(good)
	panel._goods[good].sell_limit = 7
	await _settle()
	entry.grab_focus()
	entry.select_all()
	_pad_left()
	cash = game.balance
	quote = game.trade_quote(good, false, 7)
	_check(entry.has_focus() and entry.text == "7" and entry.caret_column == 0
		and _estimate(panel) == int(quote.cash_after) and game.balance == cash,
		"D-pad Left selects the sale allowance without selling")
	_view._refresh_market()
	panel._set_checkout_quantity(1)
	entry.grab_focus()
	entry.deselect()
	entry.caret_column = 0
	_key(KEY_LEFT)
	quote = game.trade_quote(good, false, game.merchant_stock(good))
	_check(quote.lots.size() == 2 and entry.text.to_int() == int(quote.units)
		and _estimate(panel) == int(quote.cash_after), "SELL at the left edge quotes both holds with per-lot prices")

	game.balance = Game.BANK_CASH_CAP - 2
	_view._refresh_market()
	panel._sell_all.grab_focus()
	var fleet := game.sell_all_cargo_preview()
	_check(fleet.total_gold == 2 and _estimate(panel) == Game.BANK_CASH_CAP
		and game.balance == Game.BANK_CASH_CAP - 2, "bulk sale focus previews capped credit without selling")
	entry.grab_focus()
	entry.select_all()
	_pad_left()
	_check(_estimate(panel) == Game.BANK_CASH_CAP, "sale balance preview respects cash cap")
	panel._confirm.pressed.emit()
	await _settle()
	_check(game.balance == Game.BANK_CASH_CAP and game.merchant_stock(good) == 0
		and panel._purse.value == Game.BANK_CASH_CAP and game.bank_account == 72640
		and _estimate(panel) == -1, "sale unloads both holds, refreshes cash and clears completed preview")
	_finish()


func _pad_left() -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = DEVICE
		event.button_index = JOY_BUTTON_DPAD_LEFT
		event.pressed = pressed
		_viewport.push_input(event, true)


func _estimate(panel: Market) -> int:
	return panel._purse.estimate.text.get_slice(" ", 1).to_int() if panel._purse.estimate.visible else -1
