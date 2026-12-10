class_name MarketLedgerPanel
extends VBoxContainer

signal buy_requested(good_id: int, qty: int)
signal sell_requested(good_id: int, qty: int)
signal sell_all_requested()
signal invest_requested()

const InteriorSkin := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const TRADE_WIDTHS := [0, 76, 72, 90]
const OVERVIEW_WIDTHS := [0, 60, 60]

enum Page { BUY, SELL, OVERVIEW }

var _goods: Dictionary[int, Dictionary] = {}
var _cargo_free := 0
var _balance := -1
var _can_invest := true
var _cargo_units := 0
var _sale_units := 0
var _sale_total := 0
var _page := Page.BUY
var _selected: Array[int] = [-1, -1]
var _amounts: Array[int] = [0, 0]

var _tabs: Array[Button] = []
var _row_buttons: Dictionary[int, Button] = {}
var _list_header: MarginContainer
var _scroll: ScrollContainer
var _list: VBoxContainer
var _sell_all: Button
var _desk: PanelContainer
var _good_label: Label
var _price: Label
var _limit_label: Label
var _quantity: LineEdit
var _steppers: Array[Button] = []
var _maximum: Button
var _confirm: Button
var _invest: Button


func _ready() -> void:
	if theme == null and not has_theme_stylebox("panel", "LedgerPanel"):
		theme = InteriorSkin.build_theme()
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 5)
	_build()
	_rebuild_page()


## A port snapshot with cargo_free, optional balance and can_invest, and goods in display order.
## Each good: id, name, buy, sell, owned, special, rate (100 = usual price).
## A good may override cargo_free and supply a buy_limit for additional port rules.
## Prices of zero mark an unavailable trade. The host settles requests and supplies fresh data.
func populate(data: Dictionary) -> void:
	_goods.clear()
	_cargo_free = maxi(0, int(data.get("cargo_free", 0)))
	_balance = maxi(0, int(data.balance)) if data.has("balance") else -1
	_can_invest = bool(data.get("can_invest", true))
	for good: Dictionary in data.get("goods", []):
		var id := int(good.get("id", -1))
		if id >= 0:
			_goods[id] = good.duplicate(true)
	_cargo_units = 0
	_sale_units = 0
	_sale_total = 0
	for good in _goods.values():
		var owned := _owned(good)
		var price := _unit_price(good, Page.SELL)
		_cargo_units += owned
		if price > 0:
			_sale_units += owned
			_sale_total += owned * price
	for page in [Page.BUY, Page.SELL]:
		if not _listed(_goods.get(_selected[page], {}), page):
			_selected[page] = -1
			_amounts[page] = 0
	if is_node_ready():
		_rebuild_page()


func _build() -> void:
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 5)
	add_child(tabs)
	for caption: String in ["买进特产", "卖出船货", "行情总览"]:
		var page := _tabs.size()
		var tab := _button(caption, 38)
		tab.name = ["BuyTab", "SellTab", "OverviewTab"][page]
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(_select_page.bind(page))
		_tabs.append(tab)
		tabs.add_child(tab)

	_sell_all = _button("", 44, true)
	_sell_all.name = "SellAllCargo"
	_sell_all.pressed.connect(func():
		if _page == Page.SELL and _sale_units > 0:
			sell_all_requested.emit()
	)
	add_child(_sell_all)

	_list_header = MarginContainer.new()
	_list_header.add_theme_constant_override("margin_left", 12)
	add_child(_list_header)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size.y = 76
	_scroll.follow_focus = true
	_scroll.get_v_scroll_bar().custom_minimum_size.x = 8
	add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 3)
	_scroll.add_child(_list)
	_scroll.get_v_scroll_bar().visibility_changed.connect(_align_header)

	_desk = PanelContainer.new()
	_desk.add_theme_stylebox_override("panel", InteriorSkin.make_9slice("panel_parchment_inset", 8, 8, 8, 8, 8, 4, 8, 4))
	add_child(_desk)
	var console := VBoxContainer.new()
	console.add_theme_constant_override("separation", 4)
	_desk.add_child(console)
	var summary := HBoxContainer.new()
	summary.add_theme_constant_override("separation", 8)
	console.add_child(summary)
	_good_label = _label("", 16, InteriorSkin.COL_INK)
	_good_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_good_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	summary.add_child(_good_label)
	_price = _label("", 13, InteriorSkin.COL_SEPIA)
	summary.add_child(_price)
	_limit_label = _label("", 12, InteriorSkin.COL_SEPIA)
	console.add_child(_limit_label)

	var quantity_row := HBoxContainer.new()
	quantity_row.add_theme_constant_override("separation", 5)
	console.add_child(quantity_row)
	for delta: int in [-10, -1, 1, 10]:
		var caption := "%+d" % delta
		var stepper := _button(caption, 36)
		stepper.custom_minimum_size.x = 44
		stepper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stepper.pressed.connect(_step.bind(delta))
		_steppers.append(stepper)
		quantity_row.add_child(stepper)
	_quantity = LineEdit.new()
	_quantity.name = "TradeQuantity"
	_quantity.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quantity.custom_minimum_size = Vector2(64, 36)
	_quantity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quantity.size_flags_stretch_ratio = 1.2
	_quantity.add_theme_font_size_override("font_size", 17)
	_quantity.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_quantity.select_all_on_focus = true
	_quantity.tooltip_text = "交易数量"
	_quantity.text_changed.connect(func(text: String):
		if _page != Page.OVERVIEW and _quantity.editable and text.is_valid_int():
			_set_quantity(text.to_int(), false)
	)
	_quantity.text_submitted.connect(func(_text: String):
		_read_quantity()
		_quantity.release_focus()
	)
	_quantity.focus_exited.connect(_read_quantity)
	quantity_row.add_child(_quantity)
	quantity_row.move_child(_quantity, 2)
	_maximum = _button("满仓", 36)
	_maximum.name = "MaxQuantity"
	_maximum.custom_minimum_size.x = 64
	_maximum.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_maximum.pressed.connect(func(): _set_quantity(_maximum_quantity()))
	quantity_row.add_child(_maximum)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	console.add_child(actions)
	_confirm = _button("", 42, true)
	_confirm.name = "ConfirmTrade"
	_confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm.pressed.connect(_submit_trade)
	actions.add_child(_confirm)
	_invest = _button("商业投资", 42)
	_invest.custom_minimum_size.x = 92
	_invest.pressed.connect(func():
		if _page == Page.BUY and _can_invest:
			invest_requested.emit()
	)
	actions.add_child(_invest)


func _select_page(page: Page) -> void:
	if page == _page:
		return
	_read_quantity()
	_page = page
	_rebuild_page()
	_scroll.set_deferred("scroll_vertical", 0)


func _rebuild_page() -> void:
	_tabs[Page.SELL].text = "卖出船货 (%d箱)" % _cargo_units
	for tab in _tabs.size():
		_tabs[tab].theme_type_variation = "ActiveParchmentButton" if tab == _page else ""
	_sell_all.visible = _page == Page.SELL
	_sell_all.disabled = _sale_units == 0
	_sell_all.text = "当前船舱无待售货物" if _sale_units == 0 else \
		"一键全部卖出（共 %d 箱 · 预计入账 %s）" % [_sale_units, _gold(_sale_total)]
	_desk.visible = _page != Page.OVERVIEW
	_wipe(_list)
	_wipe(_list_header)
	_row_buttons.clear()
	_list_header.visible = _page != Page.OVERVIEW
	if _page == Page.OVERVIEW:
		_build_overview()
		return
	var captions: Array[String] = ["船货", "持有箱数", "卖价 / 箱", "小计"]
	if _page == Page.BUY:
		captions.assign(["货物", "买价 / 箱", "较常价", "已持有"])
	_list_header.add_child(_table_line(captions, TRADE_WIDTHS, true))
	_align_header()
	for good in _goods.values():
		if _listed(good, _page):
			_add_trade_row(good)
	if _row_buttons.is_empty():
		_list.add_child(_label("本港暂无可买货物" if _page == Page.BUY else "船舱暂无船货", 14, InteriorSkin.COL_SEPIA))
	_highlight_row()
	_set_quantity(_amounts[_page])


func _add_trade_row(good: Dictionary) -> void:
	var id := int(good.id)
	var button := _button("", 36)
	button.name = "Good_%d" % id
	button.tooltip_text = str(good.name)
	button.pressed.connect(_select_good.bind(id))
	_list.add_child(button)
	_row_buttons[id] = button
	var price := _unit_price(good, _page)
	var owned := _owned(good)
	var rate := int(good.get("rate", 100)) - 100
	var values: Array[String] = [str(good.name)]
	if _page == Page.BUY:
		values.append_array([_gold(price), "%+d%%" % rate if rate != 0 else "0%", "%d 箱" % owned])
	else:
		values.append_array(["%d 箱" % owned, _gold(price) if price > 0 else "—",
			_gold(owned * price) if price > 0 else "—"])
	var line := _table_line(values, TRADE_WIDTHS, false, _page == Page.BUY and bool(good.get("special", false)))
	if _page == Page.BUY and rate != 0:
		(line.get_child(2) as Label).add_theme_color_override("font_color", InteriorSkin.COL_CRIMSON if rate > 0 else InteriorSkin.COL_GREEN)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 12
	line.offset_right = -12
	button.add_child(line)


func _build_overview() -> void:
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 9)
	_list.add_child(columns)
	var rows := _goods.values()
	var page_size := ceili(rows.size() / 2.0)
	for index in 2:
		var well := PanelContainer.new()
		well.theme_type_variation = "InsetPanel"
		well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		columns.add_child(well)
		var side := VBoxContainer.new()
		side.add_theme_constant_override("separation", 2)
		well.add_child(side)
		side.add_child(_table_line(["货物", "买价", "卖价"], OVERVIEW_WIDTHS, true))
		side.add_child(HSeparator.new())
		for row in range(index * page_size, mini((index + 1) * page_size, rows.size())):
			var good: Dictionary = rows[row]
			var buy := _unit_price(good, Page.BUY)
			var sell := _unit_price(good, Page.SELL)
			side.add_child(_table_line([str(good.name), _gold(buy) if buy > 0 else "—",
				_gold(sell) if sell > 0 else "—"], OVERVIEW_WIDTHS))
	if rows.is_empty():
		_list.add_child(_label("本港暂无行情", 14, InteriorSkin.COL_SEPIA))


func _table_line(values: Array[String], widths: Array, heading := false, special := false) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 6)
	for index in values.size():
		var cell := _label(values[index], 12 if heading else 14, InteriorSkin.COL_SEPIA if heading else InteriorSkin.COL_INK)
		cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cell.custom_minimum_size.x = widths[index]
		if index > 0:
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			line.add_child(cell)
		elif special:
			var name_cell := HBoxContainer.new()
			name_cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
			name_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(name_cell)
			var font := get_theme_default_font()
			cell.custom_minimum_size.x = minf(142.0, ceilf(font.get_string_size(cell.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x))
			name_cell.add_child(cell)
			var tag := _label("特产", 11, InteriorSkin.COL_CRIMSON)
			var badge := PanelContainer.new()
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var badge_style := StyleBoxFlat.new()
			badge_style.bg_color = InteriorSkin.COL_PAPER_MD
			badge_style.border_color = InteriorSkin.COL_BRASS
			badge_style.set_border_width_all(1)
			badge_style.set_content_margin(SIDE_LEFT, 4)
			badge_style.set_content_margin(SIDE_RIGHT, 4)
			badge.add_theme_stylebox_override("panel", badge_style)
			name_cell.add_child(badge)
			badge.add_child(tag)
		else:
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(cell)
	return line


func _align_header() -> void:
	var bar := _scroll.get_v_scroll_bar()
	_list_header.add_theme_constant_override("margin_right", 12 + (ceili(bar.get_combined_minimum_size().x) if bar.visible else 0))


func _select_good(id: int) -> void:
	if _page == Page.OVERVIEW or not _row_buttons.has(id):
		return
	var changed := _selected[_page] != id
	_selected[_page] = id
	_highlight_row()
	_set_quantity(1 if changed else _amounts[_page])


func _highlight_row() -> void:
	for id in _row_buttons:
		_row_buttons[id].theme_type_variation = "ActiveParchmentButton" if id == _selected[_page] else ""


func _read_quantity() -> void:
	if _page != Page.OVERVIEW and _quantity.editable:
		_set_quantity(_quantity.text.to_int() if _quantity.text.is_valid_int() else _amounts[_page])


func _step(delta: int) -> void:
	_read_quantity()
	_set_quantity(_amounts[_page] + delta)


func _set_quantity(value: int, sync_entry := true) -> void:
	var limit := _maximum_quantity()
	var amount := clampi(value, 1, limit) if limit > 0 else 0
	_amounts[_page] = amount
	var good: Dictionary = _goods.get(_selected[_page], {})
	var price := _unit_price(good, _page)
	var buying := _page == Page.BUY
	_good_label.text = str(good.get("name", "请选择货物"))
	_price.text = "%s / 箱" % _gold(price) if price > 0 else ""
	_limit_label.text = "货舱余量 %d 箱  ·  最多可买 %d 箱" % [_free_space(good), limit] if buying else \
		"船上持有 %d 箱  ·  最多可卖 %d 箱" % [_owned(good), limit]
	if sync_entry:
		_quantity.text = str(amount)
	_quantity.editable = limit > 0
	for stepper in _steppers:
		stepper.disabled = limit == 0
	_maximum.text = "满仓" if buying else "卖完该品"
	_maximum.disabled = limit == 0
	_confirm.disabled = amount == 0
	var action := "确认买入" if buying else "确认卖出"
	_confirm.text = "%s %d 箱（%s）" % [action, amount, _gold(price * amount)] if amount > 0 else action
	_invest.visible = buying
	_invest.disabled = not _can_invest


func _submit_trade() -> void:
	_read_quantity()
	if _page == Page.OVERVIEW or _amounts[_page] == 0:
		return
	if _page == Page.BUY:
		buy_requested.emit(_selected[_page], _amounts[_page])
	else:
		sell_requested.emit(_selected[_page], _amounts[_page])


func _maximum_quantity() -> int:
	var good: Dictionary = _goods.get(_selected[_page], {})
	var price := _unit_price(good, _page)
	if price == 0:
		return 0
	if _page == Page.SELL:
		return _owned(good)
	var space := _free_space(good)
	var limit := clampi(int(good.get("buy_limit", space)), 0, space)
	if _balance < 0:
		return limit
	@warning_ignore("integer_division")
	return mini(limit, _balance / price)


func _free_space(good: Dictionary) -> int:
	return clampi(int(good.get("cargo_free", _cargo_free)), 0, _cargo_free)


func _listed(good: Dictionary, page: Page) -> bool:
	return _unit_price(good, page) > 0 if page == Page.BUY else _owned(good) > 0


func _unit_price(good: Dictionary, page: Page) -> int:
	return maxi(0, int(good.get("buy" if page == Page.BUY else "sell", 0)))


func _owned(good: Dictionary) -> int:
	return maxi(0, int(good.get("owned", 0)))


func _wipe(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _button(caption: String, height: int, primary := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = height
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_focus_color", InteriorSkin.COL_PAPER_HI if primary else InteriorSkin.COL_INK)
	if primary:
		button.theme_type_variation = "CrimsonButton"
	return button


func _label(caption: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _gold(value: int) -> String:
	var digits := str(value)
	for index in range(digits.length() - 3, 0, -3):
		digits = digits.insert(index, ",")
	return digits + " G"
