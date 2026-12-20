extends SceneTree

const Game := preload("res://joao_opening.gd")
const Counter := preload("res://md_market_counter.gd")

class Host extends Control:
	var game := Game.new()
	var panel: VBoxContainer
	var panel_name := ""
	var _popup_back: Callable
	var saves := 0
	var md_ui := MD.new()

	class MD extends RefCounted:
		var enabled := false
		func fleet_rows(body: VBoxContainer, _count: int) -> VBoxContainer:
			return body
		func _market_choices() -> void:
			pass

	func _open_ledger(title: String, node_name: String, _size: Vector2) -> VBoxContainer:
		_close_port_popup()
		panel_name = node_name
		panel = VBoxContainer.new()
		add_child(panel)
		_ledger_text(panel, title, 18)
		return panel

	func _back_from_port_popup() -> void:
		if _popup_back.is_valid():
			_popup_back.call()
		else:
			_close_port_popup()

	func _close_port_popup() -> void:
		if is_instance_valid(panel):
			remove_child(panel)
			panel.queue_free()
			panel = null
		panel_name = ""

	func _label(parent: Control, value: String, size: int, tint: Color) -> Label:
		var label := Label.new()
		label.text = value
		label.add_theme_font_size_override("font_size",size)
		label.add_theme_color_override("font_color",tint)
		parent.add_child(label)
		return label

	func _ledger_text(parent: Control, value: String, size: int) -> void:
		_label(parent,value,size,Color.BLACK)

	func _menu_button(parent: Control, value: String, callback: Callable, _height := 40) -> Button:
		var button := Button.new()
		button.text = value
		button.pressed.connect(callback)
		parent.add_child(button)
		return button

	func _refresh_market() -> void:
		pass

	func _save_receipt(_text: String) -> void:
		saves += 1

	func choose(prefix: String) -> bool:
		for item: Button in panel.find_children("*", "Button", true, false):
			if item.text.begins_with(prefix) and not item.disabled:
				item.pressed.emit()
				return true
		return false

	func shows(phrase: String) -> bool:
		return panel.find_children("*", "Label", true, false).any(func(label): return label.text.contains(phrase))

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var host := Host.new()
	root.add_child(host)
	var game := host.game
	game.location = "market"
	game.seville_tick = 18
	game._commissioned = true
	game._ship = true
	game._sailors = 20
	game.balance = 40000
	game._append_yard_vessel("spare", "caravela_latina", {"name":"护航舰","hull":27,"crew":30,"guns":10,"movement":3,"hold":80})
	game._set_escort_crew(game.fleet_prizes[0], 8)
	var good := int(game.market_buy_rows()[0].id)
	var buy_price := game.market_price(good, true)
	var lead_room := game.room_for_goods(0, good)
	_check(lead_room > 0 and game.room_for_goods(1, good) > 0, "both vessels have room")
	var counter := Counter.new(host)
	counter.good = good
	counter.bid = buy_price
	counter.price = buy_price
	counter._ships()
	_check(host.choose("全舰队自动分舱"), "buy distribution available")
	_check(counter.maximum > lead_room, "fleet purchase offers combined capacity")
	counter.number = lead_room + 2
	counter._buy()
	_check(int(game.cargo.get(str(good), 0)) == lead_room and int(game.fleet_prizes[0].cargo.get(str(good), 0)) == 2, "buy divides cargo atomically across ships")
	_check(game.balance == 40000 - (lead_room + 2) * buy_price, "both holds honor agreed price")
	counter.sale_ships()
	_check(host.choose("全舰队按品类卖出"), "cross-ship sale available")
	counter._quantity(good)
	counter.number = lead_room + 1
	counter._sell()
	_check(host.panel_name == "MDMarketSaleConfirm" and host.shows("护航舰") and game.merchant_stock(good) == lead_room + 2, "sale quotes each hold before mutation")
	_check(host.choose("确认卖出"), "commit cross-ship sale")
	_check(game.cargo.is_empty() and game.fleet_prizes[0].cargo.get(str(good), 0) == 1, "cross-ship sale debits individual holds once")
	game.balance = Game.BANK_CASH_CAP - 1
	game.merchant_board.state.jobs.append({"good": good, "bought": 1, "sold": 0, "to": 1})
	counter.sale_ships()
	_check(host.choose("预览整队售货"), "bulk preview opens")
	_check(host.shows("实收 1 金币") and host.shows("无法收取") and host.shows("商会货单"), "bulk preview warns about cap and contract")
	_check(game.merchant_stock(good) == 1 and game.balance == Game.BANK_CASH_CAP - 1, "preview is read-only")
	game.balance -= 1
	_check(host.choose("确认卖出") and game.merchant_stock(good) == 1, "changed preview rejects stale confirmation")
	counter._bulk_preview()
	_check(host.choose("确认卖出") and game.merchant_stock(good) == 0 and game.balance == Game.BANK_CASH_CAP, "fresh bulk confirmation respects cash cap")
	_check(game.merchant_board.state.jobs[0].bought == 0 and host.saves == 3, "contract quantities and autosave settle exactly once")
	host._close_port_popup()
	host.queue_free()
	await process_frame
	print("MD fleet market flow failures ", failures)
	quit(int(failures > 0))

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

