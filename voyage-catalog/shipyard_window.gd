extends AcceptDialog

const PortMarket = preload("res://port_market.gd")
const Shipyard = preload("res://shipyard.gd")
const ShipArt = preload("res://ship_art.gd")

var _market: PortMarket
var _catalog: RefCounted
var _port: Dictionary
var _models: Array
var _headline: Label
var _travel: Button
var _wait: Button
var _invest: Button
var _contract_text: Label
var _collect: Button
var _list: ItemList
var _plate: TextureRect
var _details: RichTextLabel
var _order: Button


func _ready() -> void:
	get_ok_button().text = "返回资料库"
	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(700, 330)
	content.add_theme_constant_override("separation", 10)
	add_child(content)

	_headline = Label.new()
	content.add_child(_headline)
	var actions := HBoxContainer.new()
	content.add_child(actions)
	_travel = Button.new()
	_travel.pressed.connect(_dock)
	actions.add_child(_travel)
	_invest = Button.new()
	_invest.text = "投资工业 +%d · %d 金币" % [Shipyard.INVESTMENT_STEP, Shipyard.INVESTMENT_PRICE]
	_invest.pressed.connect(_invest_in_port)
	actions.add_child(_invest)
	_wait = Button.new()
	_wait.pressed.connect(_wait_for_ship)
	actions.add_child(_wait)

	var work_order := HBoxContainer.new()
	content.add_child(work_order)
	_contract_text = Label.new()
	_contract_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	work_order.add_child(_contract_text)
	_collect = Button.new()
	_collect.text = "领取新船"
	_collect.pressed.connect(_collect_ship)
	work_order.add_child(_collect)

	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(body)
	_list = ItemList.new()
	_list.custom_minimum_size.x = 200
	_list.item_selected.connect(_show_model)
	body.add_child(_list)
	var panel := VBoxContainer.new()
	body.add_child(panel)
	_plate = TextureRect.new()
	_plate.custom_minimum_size = Vector2(256, 192)
	_plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_plate.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_plate.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	panel.add_child(_plate)
	_details = RichTextLabel.new()
	_details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_details)
	_order = Button.new()
	_order.text = "下单建造"
	_order.pressed.connect(_order_ship)
	panel.add_child(_order)


func open_yard(port: Dictionary, catalog: RefCounted, market: PortMarket) -> void:
	_port = port
	_catalog = catalog
	_market = market
	_models = Shipyard.PORTS[port.id].models
	title = "%s船厂" % port.name
	_list.clear()
	for ship_id in _models:
		_list.add_item(_catalog.record("ships", ship_id).name)
	_list.select(0)
	_refresh()
	popup_centered(Vector2i(750, 410))


func _refresh() -> void:
	_headline.text = "第 %d 日　%d 金币　工业 %d/%d　货舱 %d/%d" % [
		_market.day, _market.balance, _market.industrial_value(_port.id), Shipyard.INDUSTRY_CAP,
		_market.cargo_count(), _market.cargo_capacity(),
	]
	var docked: bool = _market.berth_id == _port.id
	var trip := _market.voyage(_port)
	_travel.visible = not docked
	_travel.disabled = _market.balance < trip.y
	_travel.text = "在此靠港" if _market.berth_id.is_empty() else "航往此港 · %d 日/%d 金币" % [trip.x, trip.y]
	_invest.disabled = not _market.can_invest(_port.id)
	var pending := _market.port_contract(_port.id)
	var building_ship := not pending.is_empty() and _market.day < int(pending.ready_day)
	_wait.text = "等到交船日" if building_ship else "等到下周 · %d 金币" % PortMarket.WAIT_FEE
	_wait.disabled = not docked or (not building_ship and _market.balance < PortMarket.WAIT_FEE)
	_collect.visible = not pending.is_empty()
	_collect.disabled = not _market.can_collect_ship(_port.id)
	_contract_text.text = "本港当前无订单"
	if not pending.is_empty():
		var name: String = _catalog.record("ships", pending.id).name
		_contract_text.text = "%s　预计第 %d 日交船" % [name, int(pending.ready_day)]
	_show_model(_list.get_selected_items()[0])


func _show_model(index: int) -> void:
	var ship_id: String = _models[index]
	var model: Dictionary = Shipyard.MODELS[ship_id]
	var record: Dictionary = _catalog.record("ships", ship_id)
	_plate.texture = ShipArt.plate(ship_id)
	var lines := PackedStringArray([
		record.name, record.description, "",
		"工业 %d　造价 %d 金币　工期 %d 日　货舱 %d" % [
			model.industry, model.price, model.days, model.capacity,
		],
		"已交付 %d 艘" % _market.fleet().get(ship_id, 0),
	])
	for good_id in model.get("sales", {}):
		var required := int(model.sales[good_id])
		var name: String = _catalog.record("goods", good_id).name
		lines.append("累计出售%s %d/%d 件" % [name, mini(required, _market.sales_total(good_id)), required])
	var issue := _market.order_issue(_port.id, ship_id)
	if not issue.is_empty():
		lines.append(issue)
	_order.disabled = not issue.is_empty()
	_details.text = "\n".join(lines)


func _dock() -> void:
	if _market.dock(_port):
		_refresh()


func _invest_in_port() -> void:
	if _market.invest_industry(_port.id):
		_refresh()


func _wait_for_ship() -> void:
	if _market.wait_for_construction(_port.id) or _market.wait_for_market(_port.id):
		_refresh()


func _order_ship() -> void:
	var ship_id: String = _models[_list.get_selected_items()[0]]
	if _market.order_ship(_port.id, ship_id):
		_refresh()


func _collect_ship() -> void:
	if _market.collect_ship(_port.id):
		_refresh()
