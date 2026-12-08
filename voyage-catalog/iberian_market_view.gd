extends VBoxContainer

signal completed(receipt: String)
const Opening = preload("res://joao_opening.gd")

var game: Opening
var goods: Array
var chooser := OptionButton.new()
var ship_chooser := OptionButton.new()
var stock := Label.new()
var quantity := SpinBox.new()
var buy := Button.new()
var sell := Button.new()


func _ready() -> void:
	_reload_goods()
	chooser.custom_minimum_size.y = 44
	add_child(chooser)
	stock.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(stock)
	var row := HBoxContainer.new()
	add_child(row)
	ship_chooser.add_item("整支船队")
	for idx in range(game.fleet_prizes.size()+1):
		ship_chooser.add_item("旗舰 · "+game.ship_name if idx==0 else str(game.fleet_prizes[idx-1].name))
	ship_chooser.visible=game.fleet_prizes.size()>0
	ship_chooser.item_selected.connect(func(_index: int): _refresh())
	row.add_child(ship_chooser)
	var caption := Label.new()
	caption.text = "数量"
	row.add_child(caption)
	quantity.min_value = 1
	quantity.max_value = game.merchant_capacity()
	quantity.value = 1
	quantity.update_on_text_changed = true
	quantity.custom_minimum_size = Vector2(100, 44)
	row.add_child(quantity)
	var buttons := HBoxContainer.new()
	add_child(buttons)
	for button: Button in [buy, sell]:
		button.custom_minimum_size.y = 44
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(button)
	chooser.item_selected.connect(func(_index: int): _refresh())
	quantity.value_changed.connect(func(_value: float): _refresh())
	buy.pressed.connect(_trade.bind(true))
	sell.pressed.connect(_trade.bind(false))
	_refresh()


func _refresh() -> void:
	if chooser.selected<0 or chooser.selected>=goods.size():
		buy.disabled=true
		sell.disabled=true
		stock.text = game.market_terms_text()
		buy.text = "买入"
		sell.text = "卖出"
		return
	var good: Dictionary = goods[chooser.selected]
	var id := int(good.id)
	good.buy=game.market_price(id,true)
	good.sell=game.market_price(id,false)
	var ship:=ship_chooser.selected-1
	var owned:=game.merchant_stock(id) if ship<0 else int(game.ship_manifest(ship).get(str(id),0))
	quantity.max_value = maxi(game.merchant_capacity(), owned)
	var count := int(quantity.value)
	var free := game.merchant_space(id, ship)
	var buying:=game.trade_quote(id,true,count,ship)
	var selling:=game.trade_quote(id,false,count,ship)
	stock.text = "资金　%d 金币　　可装此货　%d\n%s　持有 %d　行情 %d%%　买价 %s　卖价 %d" % [
		game.balance,free,good.name,owned,game.market_rates.percent(game.current_port_id(),id),
		str(int(good.buy)) if good.buy>0 else "—",int(good.sell)]
	stock.text += "\n" + game.market_terms_text()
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
	for good: Dictionary in goods:
		chooser.add_item(str(good.name), int(good.id))
	if goods.is_empty(): return
	var index := chooser.get_item_index(previous_id) if previous_id >= 0 else -1
	chooser.select(index if index >= 0 else clampi(previous_index, 0, goods.size() - 1))
