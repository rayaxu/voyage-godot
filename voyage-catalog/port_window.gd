extends AcceptDialog

const PortPlan = preload("res://port_plan.gd")
const PortMarket = preload("res://port_market.gd")

var _catalog: RefCounted
var _market: PortMarket
var _port: Dictionary
var _plan: PortPlan
var _title: Label
var _wallet: Label
var _travel: Button
var _wait: Button
var _building_name: Label
var _description: RichTextLabel
var _tabs: TabContainer
var _outgoing: VBoxContainer
var _incoming: VBoxContainer
var _rows: Array[Dictionary] = []
var _tavern_scroll: ScrollContainer
var _tavern_list: VBoxContainer


func _ready() -> void:
	title = "港区布局预览"
	get_ok_button().text = "返回资料库"
	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(824, 382)
	content.add_theme_constant_override("separation", 12)
	add_child(content)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	content.add_child(header)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 23)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	_wallet = Label.new()
	header.add_child(_wallet)
	_travel = Button.new()
	_travel.pressed.connect(_dock)
	header.add_child(_travel)
	_wait = Button.new()
	_wait.text = "等到下周 · %d 金币" % PortMarket.WAIT_FEE
	_wait.pressed.connect(_next_week)
	header.add_child(_wait)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(body)
	_plan = PortPlan.new()
	_plan.custom_minimum_size = Vector2(512, 315)
	_plan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_plan)
	_plan.building_selected.connect(_show_building)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 278
	side.add_theme_constant_override("separation", 10)
	body.add_child(side)
	_building_name = Label.new()
	_building_name.add_theme_font_size_override("font_size", 19)
	side.add_child(_building_name)
	_description = RichTextLabel.new()
	_description.custom_minimum_size.y = 54
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_description)
	var tavern_button := Button.new()
	tavern_button.text = "酒馆招募"
	tavern_button.pressed.connect(_open_tavern)
	side.add_child(tavern_button)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_tabs)
	_outgoing = _market_tab("本港出售")
	_incoming = _market_tab("本港收购")
	_tavern_scroll = ScrollContainer.new()
	_tavern_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tavern_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(_tavern_scroll)
	_tavern_list = VBoxContainer.new()
	_tavern_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tavern_list.add_theme_constant_override("separation", 8)
	_tavern_scroll.add_child(_tavern_list)
	_tavern_scroll.hide()


func open_port(port: Dictionary, catalog: RefCounted, market: PortMarket) -> void:
	_port = port
	_catalog = catalog
	_market = market
	_title.text = "%s　%s" % [port.name, port.layout.water]
	_plan.display(port.layout)
	_refresh_wallet()
	for index in port.layout.buildings.size():
		if port.layout.buildings[index].kind == "pier":
			_plan._select(index)
			break
	popup_centered(Vector2i(880, 464))


func _market_tab(label: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = label
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 7)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return list


func _show_building(index: int) -> void:
	var building: Dictionary = _port.layout.buildings[index]
	_building_name.text = building.name
	_description.text = building.description
	for list in [_outgoing, _incoming]:
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()
	_rows.clear()
	_tabs.visible = building.kind == "market"
	_tavern_scroll.visible = building.kind == "inn"
	_refresh_tavern()
	if not _tabs.visible:
		return
	for offer in _port.market:
		_add_offer(_outgoing, offer, true)
	for offer in _port.imports:
		_add_offer(_incoming, offer, false)
	_refresh_offers()


func _add_offer(list: VBoxContainer, offer: Dictionary, buying: bool) -> void:
	var good: Dictionary = _catalog.record("goods", offer.good)
	var heading := Label.new()
	heading.text = good.name
	if buying and good.get("limited", false):
		heading.text += "　每周限 %d 件" % int(offer.stock)
	list.add_child(heading)
	var row := HBoxContainer.new()
	list.add_child(row)
	var stock := Label.new()
	stock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(stock)
	var button := Button.new()
	button.tooltip_text = good.description
	button.pressed.connect(_trade.bind(offer, buying))
	row.add_child(button)
	list.add_child(HSeparator.new())
	_rows.append({"offer": offer, "stock": stock, "button": button, "buying": buying})


func _trade(offer: Dictionary, buying: bool) -> void:
	var completed := _market.buy(_port.id, offer) if buying else _market.sell(_port.id, offer)
	if completed:
		_refresh_wallet()
		_refresh_offers()


func _dock() -> void:
	if _market.dock(_port):
		_refresh_wallet()
		_refresh_offers()
		_refresh_tavern()


func _next_week() -> void:
	if _market.wait_for_market(_port.id):
		_refresh_wallet()
		_refresh_offers()
		_refresh_tavern()


func _refresh_wallet() -> void:
	_wallet.text = "第 %d 日　%d 金币　货舱 %d/%d" % [_market.day, _market.balance, _market.cargo_count(), _market.cargo_capacity()]
	var docked: bool = _market.berth_id == _port.id
	var trip := _market.voyage(_port)
	_travel.visible = not docked
	_travel.disabled = _market.balance < trip.y
	_travel.text = "从此港出发" if _market.berth_id.is_empty() else "航往此港 · %d 日/%d 金币" % [trip.x, trip.y]
	_wait.visible = docked
	_wait.disabled = _market.balance < PortMarket.WAIT_FEE


func _refresh_offers() -> void:
	for row in _rows:
		var offer: Dictionary = row.offer
		var owned := _market.owned(offer.good)
		if row.buying:
			var left := _market.remaining(_port.id, offer)
			row.stock.text = "库存 %d　持有 %d" % [left, owned]
			row.button.disabled = not _market.can_buy(_port.id, offer)
			row.button.text = "买入 · %d" % int(offer.price) if left > 0 else "已售罄"
		else:
			var left := _market.demand_left(_port.id, offer)
			var price := _market.sell_price(_port.id, offer)
			if offer.good == "silver":
				var premium_left := maxi(0, int(offer.full_price_units) - (int(offer.quota) - left))
				row.stock.text = "本周可收 %d　持有 %d\n高价余 %d，之后每份 %d" % [left, owned, premium_left, int(offer.floor_price)]
			else:
				row.stock.text = "收购余 %d　持有 %d" % [left, owned]
			row.button.disabled = not _market.can_sell(_port.id, offer)
			row.button.text = "卖出 · %d" % price if left > 0 else "暂歇收购"


func _open_tavern() -> void:
	_building_name.text = "酒馆招募"
	_description.text = "临时航海士每 %d 日换一批。签约费一次付清。" % PortMarket.TavernRoster.DAYS_PER_CYCLE
	_tabs.hide()
	_tavern_scroll.show()
	_refresh_tavern()


func _refresh_tavern() -> void:
	if not _tavern_scroll.visible:
		return
	for child in _tavern_list.get_children():
		_tavern_list.remove_child(child)
		child.queue_free()
	var crew := _market.hired_crew()
	var summary := Label.new()
	summary.text = "随船航海士 %d/%d" % [crew.size(), PortMarket.CREW_CAPACITY]
	var names := PackedStringArray()
	for recruit in crew:
		names.append(recruit.name)
	if not names.is_empty():
		summary.text += "\n" + "、".join(names)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tavern_list.add_child(summary)

	var offers := _market.tavern_offers(_port.id, _catalog)
	if _market.berth_id != _port.id or offers.is_empty():
		var status := Label.new()
		status.text = "靠港后可以签约。" if _market.berth_id != _port.id else "本期暂无可招募的航海士。"
		_tavern_list.add_child(status)
	for offer in offers:
		_tavern_list.add_child(HSeparator.new())
		var details := Label.new()
		details.text = "%s · %s\n%s %d" % [offer.name, offer.origin, offer.job, offer.skill]
		_tavern_list.add_child(details)
		var button := Button.new()
		button.text = "招募 · %d 金币" % int(offer.fee)
		button.disabled = not _market.can_hire_at(_port.id, offer.fee)
		button.pressed.connect(_hire.bind(offer.id))
		_tavern_list.add_child(button)


func _hire(id: String) -> void:
	if _market.hire(_port.id, id, _catalog):
		_refresh_wallet()
		_refresh_tavern()
