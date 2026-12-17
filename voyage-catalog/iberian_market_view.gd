extends VBoxContainer

signal completed(receipt: String)
const Opening = preload("res://joao_opening.gd")
const InteriorSkin := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Layout := preload("res://port_ui/scripts/responsive_layout.gd")

var game: Opening
var goods: Array
var chooser := OptionButton.new()
var ship_chooser := OptionButton.new()
var stock := Label.new()
var quantity := SpinBox.new()
var buy := Button.new()
var sell := Button.new()
var cargo_meter := ProgressBar.new()
var _hold := Label.new()
var _terms := Label.new()
var _fill := Button.new()


func _ready() -> void:
	if theme == null and not has_theme_stylebox("panel", "LedgerPanel"):
		theme = InteriorSkin.build_theme()
	var touch := Layout.compute(get_viewport_rect().size).is_touch_profile
	var control_height := 42 if touch else 32
	add_theme_constant_override("separation", 4)
	_reload_goods()

	var selectors := HBoxContainer.new()
	add_child(selectors)
	chooser.custom_minimum_size.y = control_height
	chooser.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chooser.fit_to_longest_item = false
	selectors.add_child(chooser)
	ship_chooser.add_item("整支船队")
	for idx in range(game.fleet_prizes.size() + 1):
		ship_chooser.add_item("旗舰 · " + game.ship_name if idx == 0 else str(game.fleet_prizes[idx - 1].name))
	ship_chooser.visible = not game.fleet_prizes.is_empty()
	ship_chooser.fit_to_longest_item = false
	ship_chooser.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ship_chooser.clip_text = true
	ship_chooser.item_selected.connect(func(_index: int): _refresh())
	selectors.add_child(ship_chooser)

	var cargo_row := HBoxContainer.new()
	add_child(cargo_row)
	cargo_meter.name = "CargoMeter"
	cargo_meter.show_percentage = false
	cargo_meter.custom_minimum_size = Vector2(70, 10)
	cargo_meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cargo_meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cargo_row.add_child(cargo_meter)
	cargo_row.add_child(_hold)
	stock.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(stock)
	_terms.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_terms.add_theme_color_override("font_color", InteriorSkin.COL_SEPIA)
	add_child(_terms)

	var row := HBoxContainer.new()
	add_child(row)
	var caption := Label.new()
	caption.text = "数量"
	row.add_child(caption)
	quantity.min_value = 1
	quantity.max_value = maxi(1, game.merchant_capacity())
	quantity.value = 1
	quantity.update_on_text_changed = true
	quantity.custom_minimum_size = Vector2(82, control_height)
	quantity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(quantity)
	for count in [1, 5, 10]:
		var quick := Button.new()
		quick.text = "×%d" % count
		quick.custom_minimum_size.y = control_height
		quick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		quick.pressed.connect(func(): quantity.value = count)
		row.add_child(quick)
	_fill.text = "满仓"
	_fill.tooltip_text = "选择当前资金与船舱所允许的最大买入数量"
	_fill.custom_minimum_size.y = control_height
	_fill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fill.pressed.connect(func():
		quantity.value = game.trade_limit(int(goods[chooser.selected].id), true, ship_chooser.selected - 1)
	)
	row.add_child(_fill)
	var buttons := HBoxContainer.new()
	add_child(buttons)
	buy.theme_type_variation = "CrimsonButton"
	for button: Button in [buy, sell]:
		button.custom_minimum_size.y = control_height
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(button)
	chooser.item_selected.connect(func(_index: int): _refresh())
	quantity.value_changed.connect(func(_value: float): _refresh())
	buy.pressed.connect(_trade.bind(true))
	sell.pressed.connect(_trade.bind(false))
	_refresh()


func _refresh() -> void:
	var ship := ship_chooser.selected - 1
	var capacity := game.merchant_capacity() if ship < 0 else game.hold_capacity()
	if ship > 0:
		capacity = game._escort_capacity(game.fleet_prizes[ship - 1])
	var occupied := capacity - game.merchant_space() if ship < 0 else capacity - game.ship_hold_space(ship)
	cargo_meter.max_value = maxi(1, capacity)
	cargo_meter.value = occupied
	_hold.text = "货舱 %d/%d" % [occupied, capacity]
	_terms.text = game.market_terms_text()
	if chooser.selected < 0 or chooser.selected >= goods.size():
		buy.disabled=true
		sell.disabled=true
		_fill.disabled = true
		stock.text = "本港暂无可交易商品。"
		buy.text = "买入"
		sell.text = "卖出"
		return
	var good: Dictionary = goods[chooser.selected]
	var id := int(good.id)
	good.buy=game.market_price(id,true)
	good.sell=game.market_price(id,false)
	var owned:=game.merchant_stock(id) if ship<0 else int(game.ship_manifest(ship).get(str(id),0))
	quantity.max_value = maxi(1, maxi(capacity, owned))
	var count := int(quantity.value)
	var free := game.merchant_space(id, ship)
	var buying:=game.trade_quote(id,true,count,ship)
	var selling:=game.trade_quote(id,false,count,ship)
	stock.text = "行情 %d%%　买入 %s　卖出 %d　·　库存 %d　可装 %d" % [
		game.market_rates.percent(game.current_port_id(), id), str(int(good.buy)) if good.buy > 0 else "—",
		int(good.sell), owned, free]
	var bulletin: String = game.market_rates.bulletin_text(game.current_port_id(),id)
	if not bulletin.is_empty(): stock.text += "\n"+bulletin
	_fill.disabled = game.trade_limit(id, true, ship) == 0
	buy.disabled=buying.units!=count
	sell.disabled=selling.units!=count
	buy.text="本港不出售" if good.buy<=0 else ("买入 · %d 金币"%buying.total if not buy.disabled else "无法买入该数量")
	sell.text="卖出 · %d 金币"%selling.total if not sell.disabled else "无法卖出该数量"
	if not sell.disabled and selling.cash_after < game.balance + int(selling.total):
		var proceeds := int(selling.cash_after) - game.balance
		sell.text = "卖出 · 实收 %d 金币" % proceeds
		stock.text += "\n货款 %d 金币，其中 %d 金币超出现款上限。" % [selling.total, int(selling.total) - proceeds]


func _trade(buying: bool) -> void:
	if chooser.selected < 0 or chooser.selected >= goods.size():
		return
	var good: Dictionary = goods[chooser.selected]
	var count := int(quantity.value)
	var settled := game.settle_trade(int(good.id), buying, count, ship_chooser.selected-1)
	_reload_goods()
	_refresh()
	if settled.is_empty():
		return
	var receipt := "已%s%s × %d，%s %d 金币" % [
		"买入" if buying else "卖出", good.name, count, "支付" if buying else "实收", settled.paid]
	if settled.lots.size() > 1:
		var details := PackedStringArray()
		for lot: Dictionary in settled.lots:
			var ship_label := ship_chooser.get_item_text(int(lot.ship) + 1)
			details.append("%s %d 箱，每箱 %d 金币" % [ship_label, lot.units, lot.price])
		receipt += "\n" + "\n".join(details)
	if not buying and settled.paid < settled.total:
		receipt += "\n现款已达上限，未收取 %d 金币。" % (int(settled.total) - int(settled.paid))
	completed.emit(receipt)


func _reload_goods() -> void:
	var previous_id := chooser.get_selected_id()
	var previous_index := chooser.selected
	goods = game.market_goods()
	chooser.clear()
	var special := int(Opening.MarketRates.RULES.data.ports[game.current_port_id()].special)
	for good: Dictionary in goods:
		var marker := " · 特产" if int(good.id) == special else ""
		chooser.add_item(str(good.name) + marker, int(good.id))
	if goods.is_empty(): return
	var index := chooser.get_item_index(previous_id) if previous_id >= 0 else -1
	chooser.select(index if index >= 0 else clampi(previous_index, 0, goods.size() - 1))
