class_name MarketLedgerPanel
extends VBoxContainer

signal buy_requested(good_id: int, qty: int)
signal sell_requested(good_id: int, qty: int)
signal sell_all_requested()
signal invest_requested()
signal haggle_requested(is_buy: bool, good_id: int)

const InteriorSkin := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Opening := preload("res://joao_opening.gd")
const Purse := preload("res://md_purse.gd")
const TRADE_WIDTHS := [0, 76, 72, 90]
const SALE_WIDTHS := [0, 66, 72, 54, 80]
const OVERVIEW_WIDTHS := [0, 58, 58, 50]
const CARD_GAP := 8
const CARD_MINIMUM := Vector2(92, 76)
const CARD_MAX_WIDTH := 120.0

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
var _haggle_quotes: Dictionary[Vector2i, Dictionary] = {}
var _haggle_locked := false
var _haggle_lock_message := ""
var _haggle_visit_id := -1
var _can_haggle := true
var _game: Opening
var _buy_ship := ""
var _cash_after := -1
var _hovering_sell_all := false
var _left_key_fill := false

var _left_host: Control
var _right_host: Control
var _outer_catalog_scroll: ScrollContainer
var _outer_catalog_scroll_mode: ScrollContainer.ScrollMode
var _card_width_host: Control
var _split := false
var _catalog: VBoxContainer
var _checkout: VBoxContainer
var _tabs: Array[Button] = []
var _row_buttons: Dictionary[int, Button] = {}
var _list_header: MarginContainer
var _scroll: ScrollContainer
var _list: VBoxContainer
var _goods_grid: GridContainer
var _sell_all: Button
var _purse: Purse
var _desk: PanelContainer
var _console: VBoxContainer
var _quantity_row: HBoxContainer
var _quantity_limit_row: HBoxContainer
var _actions: HBoxContainer
var _overview_summary: Label
var _good_label: Label
var _price: Label
var _ship_card: PanelContainer
var _ship_choices: VBoxContainer
var _limit_label: Label
var _quantity: LineEdit
var _steppers: Array[Button] = []
var _maximum: Button
var _haggle: Button
var _haggle_status: Label
var _haggle_feedback: Tween
var _confirm: Button
var _invest: Button


func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	if _left_key_fill and event.is_action_released("ui_left", true):
		_left_key_fill = false
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_left", true, true) and maximize_at_left(false):
		_left_key_fill = true
		get_viewport().set_input_as_handled()


func maximize_at_left(move_caret := true) -> bool:
	if _page == Page.OVERVIEW or not is_instance_valid(_quantity) or not _quantity.has_focus():
		return false
	if not _quantity.editable:
		return false
	if _quantity.has_selection():
		var start := _quantity.get_selection_from_column()
		var end := _quantity.get_selection_to_column()
		if start > 0 or end < _quantity.text.length():
			if not move_caret:
				return false
			_quantity.deselect()
			_quantity.caret_column = start
			return true
	elif _quantity.caret_column > 0:
		if not move_caret:
			return false
		_quantity.caret_column -= 1
		return true
	_set_checkout_quantity(_checkout_limit())
	_quantity.deselect()
	_quantity.caret_column = 0
	return true


func _ready() -> void:
	if theme == null and not has_theme_stylebox("panel", "LedgerPanel"):
		theme = InteriorSkin.build_theme()
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 5)
	_build()
	if is_instance_valid(_left_host) and is_instance_valid(_right_host):
		_apply_mount.call_deferred()
	else:
		_apply_mount()


## Keep one trade state and signal source while placing the catalog and checkout in separate hosts.
func mount_split_wings(left_host: Control, right_host: Control) -> void:
	if not is_instance_valid(left_host) or not is_instance_valid(right_host) or left_host == right_host:
		return
	if left_host == self or right_host == self or is_ancestor_of(left_host) or is_ancestor_of(right_host):
		return
	if _left_host == left_host and _right_host == right_host:
		return
	_left_host = left_host
	_right_host = right_host
	if get_parent() == null:
		left_host.add_child(self)
	elif _catalog:
		_apply_mount()


func unmount_split_wings() -> void:
	_left_host = null
	_right_host = null
	if _catalog:
		_apply_mount()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for section in [_catalog, _checkout]:
			if is_instance_valid(section) and section.get_parent() != self:
				section.queue_free()


func _apply_mount() -> void:
	if is_instance_valid(_card_width_host):
		_card_width_host.resized.disconnect(_resize_trade_cards)
	_card_width_host = null
	if is_instance_valid(_outer_catalog_scroll):
		_outer_catalog_scroll.vertical_scroll_mode = _outer_catalog_scroll_mode
	_outer_catalog_scroll = null
	_split = is_instance_valid(_left_host) and is_instance_valid(_right_host)
	var catalog_host := _left_host if _split else self
	var checkout_host := _right_host if _split else self
	if _split and catalog_host.get_parent() is ScrollContainer:
		_outer_catalog_scroll = catalog_host.get_parent()
		_outer_catalog_scroll_mode = _outer_catalog_scroll.vertical_scroll_mode
		_outer_catalog_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	if _split:
		_card_width_host = _outer_catalog_scroll if _outer_catalog_scroll != null else catalog_host
		_card_width_host.resized.connect(_resize_trade_cards)
	if _catalog.get_parent() != catalog_host:
		_catalog.reparent(catalog_host, false)
	if _checkout.get_parent() != checkout_host:
		_checkout.reparent(checkout_host, false)
	var section_theme := theme
	if _split and section_theme == null and (not catalog_host.has_theme_stylebox("panel", "LedgerPanel")
			or not checkout_host.has_theme_stylebox("panel", "LedgerPanel")):
		section_theme = InteriorSkin.build_theme()
	_catalog.theme = section_theme
	_checkout.theme = section_theme
	_sell_all.reparent(_checkout if _split else _catalog, false)
	_sell_all.get_parent().move_child(_sell_all, 0 if _split else 1)
	var quantity_host := _quantity_limit_row if _split else _quantity_row
	for control: Control in [_quantity, _maximum]:
		if control.get_parent() != quantity_host:
			control.reparent(quantity_host, false)
	quantity_host.move_child(_quantity, 0 if _split else 2)
	_quantity_limit_row.visible = _split
	_invest.reparent(_checkout if _split else _actions, false)
	var wrap := TextServer.AUTOWRAP_WORD_SMART if _split else TextServer.AUTOWRAP_OFF
	_sell_all.autowrap_mode = wrap
	_sell_all.custom_minimum_size.y = 56 if _split else 44
	_confirm.autowrap_mode = wrap
	_confirm.custom_minimum_size.y = 54 if _split else 42
	_haggle.custom_minimum_size = Vector2(72, 54) if _split else Vector2(56, 42)
	_maximum.custom_minimum_size.y = 46 if _split else 38
	_invest.custom_minimum_size.y = 44 if _split else 42
	_console.add_theme_constant_override("separation", 3 if _split else 6)
	_checkout.add_theme_constant_override("separation", 5 if _split else 8)
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE if _split else ScrollContainer.SCROLL_MODE_AUTO
	for tab: Button in _tabs:
		tab.clip_text = _split
		tab.custom_minimum_size.x = 54.0 if _split else 0.0
	_quantity_row.add_theme_constant_override("separation", 4 if _split else 5)
	_quantity.custom_minimum_size = Vector2(56, 46) if _split else Vector2(64, 36)
	_quantity.size_flags_stretch_ratio = 0.64 if _split else 1.2
	_quantity.add_theme_constant_override("minimum_character_width", 2 if _split else 4)
	for stepper in _steppers:
		stepper.custom_minimum_size = Vector2(48, 48) if _split else Vector2(44, 36)
		stepper.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER if _split else Control.SIZE_EXPAND_FILL
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			stepper.remove_theme_stylebox_override(state)
			if _split:
				var compact := stepper.get_theme_stylebox(state).duplicate() as StyleBox
				compact.content_margin_left = 4
				compact.content_margin_right = 4
				stepper.add_theme_stylebox_override(state, compact)
	visible = not _split
	_refresh_page()


## A port snapshot with cargo_free, optional balance, can_invest and visit_id, and goods in display order.
## Each good: id, name, buy, sell, owned, special, rate (100 = usual price).
## A good may override cargo_free and supply buy_limit or sell_limit for additional port rules.
## Prices of zero mark an unavailable trade. The host settles requests and supplies fresh data.
func populate(data: Dictionary) -> void:
	# The live ledger subclass supplies its model before populating the panel.
	_game = get(&"model") as Opening
	if data.has("visit_id") and _haggle_visit_id != int(data.visit_id):
		_haggle_visit_id = int(data.visit_id)
		_haggle_quotes.clear()
		_haggle_locked = false
		_haggle_lock_message = ""
		_buy_ship = ""
	_goods.clear()
	_cargo_free = maxi(0, int(data.get("cargo_free", 0)))
	_balance = maxi(0, int(data.balance)) if data.has("balance") else -1
	_can_invest = bool(data.get("can_invest", true))
	_can_haggle = bool(data.get("can_haggle", true))
	for good: Dictionary in data.get("goods", []):
		var id := int(good.get("id", -1))
		if id >= 0:
			_goods[id] = good.duplicate(true)
	_cargo_units = 0
	_sale_units = 0
	_sale_total = 0
	for good in _goods.values():
		var price := _unit_price(good, Page.SELL)
		_cargo_units += _owned(good)
		if price > 0:
			var sellable := _sell_limit(good)
			_sale_units += sellable
			_sale_total += sellable * price
	for page in [Page.BUY, Page.SELL]:
		if not _listed(_goods.get(_selected[page], {}), page):
			_selected[page] = -1
			_amounts[page] = 0
	if _selected[Page.BUY] < 0:
		_buy_ship = ""
	if _catalog:
		if _game != null:
			_purse.present(_game)
		_refresh_page()


func restore_haggle_context(context: Dictionary) -> void:
	_haggle_quotes.clear()
	_haggle_locked = bool(context.get("trade_blocked", false))
	_haggle_lock_message = ""
	for key: String in context.get("haggles", {}):
		var side := Page.BUY if key.get_slice("/", 1) == "buy" else Page.SELL
		var good_id := key.get_slice("/", 0).to_int()
		_haggle_quotes[Vector2i(side, good_id)] = {"modifier": int(context.haggles[key].adjustment)}
	if _haggle and _page != Page.OVERVIEW:
		_refresh_haggle()


## Update the selected good and trade direction. The lock applies to the visit.
## The host refreshes authoritative prices and limits through populate().
func set_haggle_state(modifier_pct: int, locked: bool, message: String) -> void:
	_haggle_locked = locked
	_haggle_lock_message = message if locked else ""
	if not locked and _page != Page.OVERVIEW and _selected[_page] >= 0:
		_haggle_quotes[Vector2i(_page, _selected[_page])] = {"modifier": modifier_pct, "message": message}
	if _haggle and _page != Page.OVERVIEW:
		_refresh_haggle()


func _build() -> void:
	_catalog = VBoxContainer.new()
	_catalog.name = "MarketCatalog"
	_catalog.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_catalog.add_theme_constant_override("separation", 5)
	add_child(_catalog)
	_checkout = VBoxContainer.new()
	_checkout.name = "MarketCheckout"
	_checkout.add_theme_constant_override("separation", 8)
	add_child(_checkout)
	_purse = Purse.new()
	_checkout.add_child(_purse)
	_purse.estimate.reparent(_checkout, false)
	_purse.estimate.tooltip_text = "预计成交后携带金额"
	if _game != null:
		_purse.present(_game)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 5)
	_catalog.add_child(tabs)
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
		if (_split or _page == Page.SELL) and _sale_units > 0:
			sell_all_requested.emit()
	)
	_sell_all.mouse_entered.connect(_set_sell_all_hover.bind(true))
	_sell_all.mouse_exited.connect(_set_sell_all_hover.bind(false))
	_sell_all.focus_entered.connect(_refresh_purse_preview)
	_sell_all.focus_exited.connect(_refresh_purse_preview)
	_catalog.add_child(_sell_all)

	_list_header = MarginContainer.new()
	_list_header.add_theme_constant_override("margin_left", 12)
	_catalog.add_child(_list_header)
	_scroll = ScrollContainer.new()
	_scroll.name = "MarketGoodsScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size.y = 76
	_scroll.follow_focus = true
	_catalog.add_child(_scroll)
	_scroll.resized.connect(_resize_trade_cards)
	# Refresh the child minimum cached by Godot before it sizes the scrollbars.
	_scroll.pre_sort_children.connect(_scroll.get_minimum_size)
	var vbar := _scroll.get_v_scroll_bar()
	vbar.add_theme_stylebox_override("scroll", InteriorSkin.make_9slice("scroll_track_walnut", 3, 4, 3, 4, 4, 0, 4, 0))
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 3)
	_scroll.add_child(_list)
	_scroll.get_v_scroll_bar().visibility_changed.connect(_align_header)

	_desk = PanelContainer.new()
	_desk.add_theme_stylebox_override("panel", InteriorSkin.make_9slice("panel_parchment_inset", 8, 8, 8, 8, 8, 4, 8, 4))
	_checkout.add_child(_desk)
	_overview_summary = _label("", 14, InteriorSkin.COL_SEPIA)
	_checkout.add_child(_overview_summary)
	_console = VBoxContainer.new()
	_console.add_theme_constant_override("separation", 6)
	_desk.add_child(_console)
	var summary := HBoxContainer.new()
	summary.add_theme_constant_override("separation", 8)
	_console.add_child(summary)
	_good_label = _label("", 16, InteriorSkin.COL_INK)
	_good_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_good_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	summary.add_child(_good_label)
	_price = _label("", 13, InteriorSkin.COL_SEPIA)
	summary.add_child(_price)
	_ship_card = PanelContainer.new()
	_ship_card.name = "MarketShipSelector"
	_ship_card.add_theme_stylebox_override("panel", InteriorSkin.make_9slice("panel_parchment_inset", 8, 8, 8, 8, 5, 5, 5, 5))
	_console.add_child(_ship_card)
	var ships := VBoxContainer.new()
	_ship_card.add_child(ships)
	ships.add_child(_label("选择装货船只", 13, InteriorSkin.COL_SEPIA))
	_ship_choices = VBoxContainer.new()
	ships.add_child(_ship_choices)
	_limit_label = _label("", 12, InteriorSkin.COL_SEPIA)
	_limit_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_console.add_child(_limit_label)

	_quantity_limit_row = HBoxContainer.new()
	_quantity_limit_row.add_theme_constant_override("separation", 6)
	_console.add_child(_quantity_limit_row)
	_quantity_row = HBoxContainer.new()
	_console.add_child(_quantity_row)
	for delta: int in [-10, -1, 1, 10]:
		var caption := "%+d" % delta
		var stepper := _button(caption, 36)
		stepper.custom_minimum_size.x = 44
		stepper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stepper.pressed.connect(_step.bind(delta))
		_steppers.append(stepper)
		_quantity_row.add_child(stepper)
	_quantity = LineEdit.new()
	_quantity.name = "TradeQuantity"
	_quantity.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quantity.custom_minimum_size = Vector2(64, 36)
	_quantity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quantity.size_flags_stretch_ratio = 1.2
	_quantity.add_theme_font_size_override("font_size", 17)
	_quantity.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_quantity.select_all_on_focus = true
	_quantity.tooltip_text = "交易数量 · 光标在最左边或已全选时，按左填入上限"
	_quantity.text_changed.connect(func(text: String):
		if _page != Page.OVERVIEW and _quantity.editable and text.is_valid_int():
			_set_checkout_quantity(text.to_int(), false)
	)
	_quantity.text_submitted.connect(func(_text: String):
		_read_quantity()
		_quantity.release_focus()
	)
	_quantity.focus_exited.connect(_read_quantity)
	_quantity_row.add_child(_quantity)
	_quantity_row.move_child(_quantity, 2)
	_maximum = _button("满仓", 38)
	_maximum.name = "MaxQuantity"
	_maximum.custom_minimum_size.x = 64
	_maximum.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_maximum.pressed.connect(func(): _set_checkout_quantity(_checkout_limit()))
	_quantity_row.add_child(_maximum)

	_haggle_status = _label("", 12, InteriorSkin.COL_SEPIA)
	_haggle_status.name = "HaggleStatus"
	_haggle_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_console.add_child(_haggle_status)
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 6)
	_console.add_child(_actions)
	_haggle = _button("杀价", 42)
	_haggle.name = "HaggleTrade"
	_haggle.pressed.connect(_request_haggle)
	_actions.add_child(_haggle)
	_confirm = _button("", 42, true)
	_confirm.name = "ConfirmTrade"
	_confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm.pressed.connect(_submit_trade)
	_actions.add_child(_confirm)
	_invest = _button("商业投资", 42)
	_invest.name = "CommerceInvestment"
	_invest.custom_minimum_size.x = 92
	_invest.pressed.connect(func():
		if (_split or _page == Page.BUY) and _can_invest:
			invest_requested.emit()
	)
	_actions.add_child(_invest)


func turn_page(step: int) -> bool:
	if _tabs.is_empty() or not _tabs[0].is_visible_in_tree(): return false
	_select_page(posmod(_page + step, _tabs.size()) as Page)
	_tabs[_page].grab_focus()
	return true


func _select_page(page: Page) -> void:
	if page == _page:
		return
	_read_quantity()
	_page = page
	_refresh_page()
	_scroll.set_deferred("scroll_vertical", 0)


func _refresh_page() -> void:
	_rebuild_page()
	_refresh_purse_preview()
	if _split:
		# Apply the line break after the live model may have supplied a fleet-wide quote.
		_sell_all.text = _sell_all.text.replace("（共", "\n（共")


func _rebuild_page() -> void:
	_tabs[Page.BUY].text = "买进" if _split else "买进特产"
	_tabs[Page.SELL].text = ("卖出(%d)" if _split else "卖出船货 (%d箱)") % _cargo_units
	_tabs[Page.OVERVIEW].text = "行情" if _split else "行情总览"
	for tab in _tabs.size():
		_tabs[tab].theme_type_variation = "ActiveParchmentButton" if tab == _page else ""
	_sell_all.visible = _split or _page == Page.SELL
	_sell_all.disabled = _sale_units == 0
	_sell_all.text = "当前船舱无待售货物" if _sale_units == 0 else \
		"一键全部卖出（共 %d 箱 · 预计入账 %s）" % [_sale_units, _gold(_sale_total)]
	_desk.visible = _page != Page.OVERVIEW
	_overview_summary.visible = _split and _page == Page.OVERVIEW
	_overview_summary.text = "船上持有 %d 箱\n货舱余量 %d 箱" % [_cargo_units, _cargo_free]
	_invest.visible = _split or _page == Page.BUY
	_invest.disabled = not _can_invest
	_wipe(_list)
	_wipe(_list_header)
	_row_buttons.clear()
	_goods_grid = null
	_list_header.visible = not _split and _page != Page.OVERVIEW
	if _page == Page.OVERVIEW:
		_build_overview()
		return
	if _split:
		_build_goods_grid()
	else:
		var captions: Array[String] = ["船货", "持有箱数", "卖价 / 箱", "行情", "小计"]
		if _page == Page.BUY:
			captions.assign(["货物", "买价 / 箱", "行情", "已持有"])
		_list_header.add_child(_table_line(captions, TRADE_WIDTHS if _page == Page.BUY else SALE_WIDTHS, true))
		_align_header()
	var ids := _game.market_buy_slot_ids() if _page == Page.BUY and _game != null else _goods.keys()
	for id: int in ids:
		var good: Dictionary = _goods.get(id, {})
		if _listed(good, _page):
			_add_trade_row(good)
	if _row_buttons.is_empty():
		if _goods_grid:
			_goods_grid.get_parent().hide()
		_list.add_child(_label("本港暂无可买货物" if _page == Page.BUY else "船舱暂无船货", 14, InteriorSkin.COL_SEPIA))
	elif _split and _row_buttons.size() == 1:
		var empty_cell := Control.new()
		empty_cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		empty_cell.custom_minimum_size.x = CARD_MINIMUM.x
		empty_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_goods_grid.add_child(empty_cell)
	_highlight_row()
	_refresh_buy_ships()
	_set_checkout_quantity(_amounts[_page])


func _add_trade_row(good: Dictionary) -> void:
	var id := int(good.id)
	var button := _button("", int(CARD_MINIMUM.y) if _split else 36)
	button.name = "Good_%d" % id
	button.tooltip_text = str(good.name)
	button.pressed.connect(_select_good.bind(id))
	_row_buttons[id] = button
	var price := _unit_price(good, _page)
	var owned := _owned(good)
	var rate := int(good.get("rate", 100))
	if _split:
		button.custom_minimum_size.x = CARD_MINIMUM.x
		button.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
		_goods_grid.add_child(button)
		_add_trade_card_details(button, good, price, owned, rate)
		return
	_list.add_child(button)
	var values: Array[String] = [str(good.name)]
	if _page == Page.BUY:
		values.append_array([_gold(price), "%d%%" % rate, "%d 箱" % owned])
	else:
		values.append_array(["%d 箱" % owned, _gold(price) if price > 0 else "—",
			"%d%%" % rate, _gold(_sell_limit(good) * price) if price > 0 else "—"])
	var widths := TRADE_WIDTHS if _page == Page.BUY else SALE_WIDTHS
	var line := _table_line(values, widths, false, _page == Page.BUY and bool(good.get("special", false)))
	if rate != 100:
		var rate_label := line.get_child(2 if _page == Page.BUY else 3) as Label
		rate_label.add_theme_color_override("font_color", InteriorSkin.COL_CRIMSON if rate > 100 else InteriorSkin.COL_GREEN)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 12
	line.offset_right = -12
	button.add_child(line)


func _build_goods_grid() -> void:
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_left", 5)
	inset.add_theme_constant_override("margin_right", 5)
	_list.add_child(inset)
	_goods_grid = GridContainer.new()
	_goods_grid.name = "MarketGoodsGrid"
	_goods_grid.columns = 2
	_goods_grid.add_theme_constant_override("h_separation", CARD_GAP)
	_goods_grid.add_theme_constant_override("v_separation", CARD_GAP)
	inset.add_child(_goods_grid)
	_resize_trade_cards.call_deferred()


func _resize_trade_cards() -> void:
	if not is_instance_valid(_goods_grid) or not is_instance_valid(_card_width_host):
		return
	var scrollbar := _scroll.get_v_scroll_bar().get_combined_minimum_size().x
	var available := _card_width_host.size.x - scrollbar - 10.0 - CARD_GAP
	var max_width := CARD_MAX_WIDTH
	if _scroll.size.y > 0.0:
		var three_rows := floorf((_scroll.size.y - 2.0 * CARD_GAP) / 3.0)
		max_width = clampf(floorf(three_rows * 4.0 / 3.0), 102.0, CARD_MAX_WIDTH)
	var width := clampf(floorf(available / _goods_grid.columns), CARD_MINIMUM.x, max_width)
	var height := roundf(width * 0.75)
	for button in _row_buttons.values():
		button.custom_minimum_size = Vector2(width, height)


func _add_trade_card_details(button: Button, good: Dictionary, price: int, owned: int, rate: int) -> void:
	var frame := Panel.new()
	frame.name = "SelectionFrame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rim := StyleBoxFlat.new()
	rim.draw_center = false
	rim.border_color = InteriorSkin.COL_CRIMSON_B
	rim.set_border_width_all(2)
	frame.add_theme_stylebox_override("panel", rim)
	button.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 3
	frame.offset_top = 3
	frame.offset_right = -3
	frame.offset_bottom = -3

	var details := VBoxContainer.new()
	details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details.add_theme_constant_override("separation", 1)
	button.add_child(details)
	details.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	details.offset_left = 8
	details.offset_top = 7
	details.offset_right = -8
	details.offset_bottom = -7

	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", 4)
	details.add_child(heading)
	var good_name := _label(str(good.name), 15, InteriorSkin.COL_INK)
	good_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	good_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_child(good_name)
	if bool(good.get("special", false)):
		heading.add_child(_special_stamp())

	var quote := HBoxContainer.new()
	quote.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quote.alignment = BoxContainer.ALIGNMENT_CENTER
	quote.size_flags_vertical = Control.SIZE_EXPAND_FILL
	quote.add_theme_constant_override("separation", 6)
	details.add_child(quote)
	var price_text := _gold(price) if price > 0 else "—"
	quote.add_child(_label(price_text, 20, InteriorSkin.COL_INK))
	var value := "%d%%" % rate
	var change_color := InteriorSkin.COL_SEPIA
	if rate > 100:
		change_color = InteriorSkin.COL_CRIMSON
	elif rate < 100:
		change_color = InteriorSkin.COL_GREEN
	quote.add_child(_label(value, 12, change_color))
	var context := "持有 %d 箱" % owned
	if _page == Page.SELL:
		context = "小计 %s" % _gold(price * _sell_limit(good)) if price > 0 else "本港不收购"
	var footer := _label(context, 12, InteriorSkin.COL_SEPIA)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	details.add_child(footer)
	button.accessibility_name = "%s · %s · %s · %s" % [good.name, price_text, value, context]
	button.tooltip_text = button.accessibility_name


func _special_stamp() -> PanelContainer:
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var stamp := StyleBoxFlat.new()
	stamp.bg_color = InteriorSkin.COL_PAPER_MD
	stamp.border_color = InteriorSkin.COL_CRIMSON_B
	stamp.set_border_width_all(1)
	stamp.set_content_margin(SIDE_LEFT, 3)
	stamp.set_content_margin(SIDE_RIGHT, 3)
	badge.add_theme_stylebox_override("panel", stamp)
	badge.add_child(_label("特产", 11, InteriorSkin.COL_CRIMSON))
	return badge


func _build_overview() -> void:
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 9)
	_list.add_child(columns)
	var rows := _goods.values()
	var column_count := 1 if _split else 2
	var page_size := ceili(float(rows.size()) / column_count)
	for index in column_count:
		var well := PanelContainer.new()
		well.theme_type_variation = "InsetPanel"
		well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		columns.add_child(well)
		var side := VBoxContainer.new()
		side.add_theme_constant_override("separation", 2)
		well.add_child(side)
		side.add_child(_table_line(["货物", "买价", "卖价", "行情"], OVERVIEW_WIDTHS, true))
		side.add_child(HSeparator.new())
		for row in range(index * page_size, mini((index + 1) * page_size, rows.size())):
			var good: Dictionary = rows[row]
			var buy := _unit_price(good, Page.BUY)
			var sell := _unit_price(good, Page.SELL)
			side.add_child(_table_line([str(good.name), _gold(buy) if buy > 0 else "—",
				_gold(sell) if sell > 0 else "—", "%d%%" % int(good.get("rate", 100))], OVERVIEW_WIDTHS))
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
			name_cell.add_child(_special_stamp())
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
	if _page == Page.BUY and changed:
		_buy_ship = ""
	_highlight_row()
	_refresh_buy_ships()
	_set_checkout_quantity(1 if changed else _amounts[_page])


func _refresh_buy_ships() -> void:
	_ship_card.visible = _game != null and _page == Page.BUY and _selected[Page.BUY] >= 0
	_wipe(_ship_choices)
	if not _ship_card.visible:
		return
	var good_id := _selected[Page.BUY]
	for index in _game.cargo_ships(Opening.ALL_SHIPS, true):
		var flagship := index == 0
		var vessel: Dictionary = {} if flagship else _game.fleet_prizes[index - 1]
		var id := "flagship" if flagship else str(vessel.id)
		var title := "旗舰 · " + _game.ship_name if flagship else str(vessel.name)
		var space := _game.ship_hold_space(index)
		var reason := ""
		if not flagship and int(vessel.staff) <= 0:
			reason = "未配员"
		elif _game.room_for_goods(index, good_id) <= 0:
			reason = "没有可用货位"
		var hold := "货舱余量 %d 箱" % space
		if not reason.is_empty():
			hold += " · " + reason
		var button := _button(title + "\n" + hold, 48)
		button.name = "MarketShip_%d" % index
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.tooltip_text = button.text
		button.theme_type_variation = "ActiveParchmentButton" if _buy_ship == id else ""
		button.disabled = not reason.is_empty()
		button.pressed.connect(_select_buy_ship.bind(id))
		_ship_choices.add_child(button)


func _select_buy_ship(id: String) -> void:
	var changed := _buy_ship != id
	_buy_ship = id
	_refresh_buy_ships()
	_set_checkout_quantity(1 if changed else _amounts[Page.BUY])


func _buy_ship_index() -> int:
	if _buy_ship == "flagship":
		return 0
	if _game != null and not _buy_ship.is_empty():
		for index in _game.fleet_prizes.size():
			if str(_game.fleet_prizes[index].id) == _buy_ship:
				return index + 1
	return -1


func _highlight_row() -> void:
	for id in _row_buttons:
		var button := _row_buttons[id]
		var selected := id == _selected[_page]
		button.theme_type_variation = "ActiveParchmentButton" if selected else ""
		if _split:
			button.get_node("SelectionFrame").visible = selected


func _read_quantity() -> void:
	if _page != Page.OVERVIEW and _quantity.editable:
		_set_checkout_quantity(_quantity.text.to_int() if _quantity.text.is_valid_int() else _amounts[_page])


func _step(delta: int) -> void:
	_read_quantity()
	_set_checkout_quantity(_amounts[_page] + delta)


func _set_checkout_quantity(value: int, sync_entry := true) -> void:
	var ship := _buy_ship_index()
	if _page == Page.BUY and _game != null and ship >= 0:
		_game.with_market_checkout_ship(ship, _set_quantity.bind(value, sync_entry))
	else:
		_set_quantity(value, sync_entry)


func _set_quantity(value: int, sync_entry := true) -> void:
	var limit := _checkout_limit()
	var amount := clampi(value, 0, limit)
	_amounts[_page] = amount
	var good: Dictionary = _goods.get(_selected[_page], {})
	var price := _unit_price(good, _page)
	var buying := _page == Page.BUY
	var has_ship := not buying or _game == null or _buy_ship_index() >= 0
	_good_label.text = str(good.get("name", "请选择货物"))
	_price.text = "%s / 箱" % _gold(price) if price > 0 else ""
	_limit_label.text = "货舱余量 %d 箱  ·  最多可买 %d 箱" % [_free_space(good), limit] if buying else \
		"船上持有 %d 箱  ·  最多可卖 %d 箱" % [_owned(good), limit]
	_limit_label.visible = has_ship
	_quantity_limit_row.visible = has_ship and _split
	_quantity_row.visible = has_ship
	_confirm.visible = has_ship
	if sync_entry:
		_quantity.text = str(amount)
	_quantity.editable = limit > 0
	for stepper in _steppers:
		stepper.disabled = limit == 0
	_maximum.text = "满仓" if buying else "卖完该品"
	_maximum.disabled = limit == 0
	_confirm.disabled = amount == 0
	var action := "确认买入" if buying else "确认卖出"
	var total := price * amount
	_cash_after = -1
	if amount > 0 and _game != null:
		var vessel := _buy_ship_index() if buying else Opening.ALL_SHIPS
		var quote := _game.trade_quote(_selected[_page], buying, amount, vessel)
		_cash_after = int(quote.cash_after)
		total = absi(_cash_after - _game.balance)
	elif amount > 0 and _balance >= 0:
		_cash_after = _balance - total if buying else _balance + Opening.receivable_cash(_balance, total)
	_confirm.text = "%s %d 箱（%s）" % [action, amount, _gold(total)] if amount > 0 else action
	_refresh_purse_preview()
	_refresh_haggle()


func _set_sell_all_hover(hovered: bool) -> void:
	_hovering_sell_all = hovered
	_refresh_purse_preview()


func _refresh_purse_preview() -> void:
	_purse.visible = _game != null
	var after := _cash_after if _page != Page.OVERVIEW else -1
	if _sell_all.visible and not _sell_all.disabled and (_hovering_sell_all or _sell_all.has_focus()):
		if _game != null:
			after = _game.balance + int(_game.sell_all_cargo_preview().total_gold)
		elif _balance >= 0:
			after = _balance + Opening.receivable_cash(_balance, _sale_total)
	_purse.preview(after)


func _refresh_haggle() -> void:
	var buying := _page == Page.BUY
	_haggle.visible = buying
	if not buying:
		_haggle.disabled = true
		_haggle_status.text = "按当前行情收购"
		_haggle_status.tooltip_text = ""
		_haggle_status.add_theme_color_override("font_color", InteriorSkin.COL_SEPIA)
		return
	var good_id := _selected[_page]
	var has_quote := _unit_price(_goods.get(good_id, {}), _page) > 0
	var terms: Dictionary = _haggle_quotes.get(Vector2i(_page, good_id), {})
	var modifier := int(terms.get("modifier", 0))
	var status := str(terms.get("message", ""))
	var detail := status
	var ink := InteriorSkin.COL_SEPIA
	if _haggle_locked:
		status = _haggle_lock_message if not _haggle_lock_message.is_empty() else "掌柜生气，本趟谢绝议价"
		ink = InteriorSkin.COL_CRIMSON
	elif modifier != 0:
		if not status.contains("%+d%%" % modifier):
			status = "议价成功：%s %+d%%" % ["买价" if buying else "卖价", modifier]
		ink = InteriorSkin.COL_GREEN if (modifier < 0) == buying else InteriorSkin.COL_CRIMSON
	elif status.is_empty():
		status = "尚未议价" if has_quote else "选定有报价的货物后可议价"
	_haggle.text = "杀价"
	_haggle.disabled = not _can_haggle or _haggle_locked or not has_quote or modifier != 0
	var tooltip := status + "\n" + detail if not _haggle_locked and not detail.is_empty() and detail != status else status
	_haggle.tooltip_text = tooltip
	_haggle_status.text = status
	_haggle_status.tooltip_text = tooltip
	_haggle_status.add_theme_color_override("font_color", ink)


func quoted_price(good_id: int, buying: bool) -> int:
	return _unit_price(_goods.get(good_id, {}), Page.BUY if buying else Page.SELL)


func highlight_haggle_result(accepted: bool) -> void:
	if _haggle_feedback and _haggle_feedback.is_valid():
		_haggle_feedback.kill()
	_haggle_status.modulate = Color.WHITE
	_haggle_feedback = _haggle_status.create_tween()
	var tint := Color(0.55, 1.0, 0.68) if accepted else Color(1.0, 0.55, 0.48)
	_haggle_feedback.tween_property(_haggle_status, "modulate", tint, 0.15)
	_haggle_feedback.tween_property(_haggle_status, "modulate", Color.WHITE, 0.45)


func _request_haggle() -> void:
	if _page == Page.BUY and not _haggle.disabled:
		haggle_requested.emit(true, _selected[_page])


func _submit_trade() -> void:
	_read_quantity()
	if _page == Page.OVERVIEW or _confirm.disabled or _amounts[_page] == 0:
		return
	if _page == Page.BUY:
		var good_id := _selected[Page.BUY]
		var amount := _amounts[Page.BUY]
		if _game == null:
			buy_requested.emit(good_id, amount)
		else:
			var ship := _buy_ship_index()
			if ship >= 0:
				_game.with_market_checkout_ship(ship, func(): buy_requested.emit(good_id, amount))
	else:
		sell_requested.emit(_selected[_page], _amounts[_page])


func _checkout_limit() -> int:
	if _page == Page.OVERVIEW or _haggle_locked:
		return 0
	var limit := _maximum_quantity()
	if _game == null or limit <= 0:
		return limit
	var buying := _page == Page.BUY
	var ship := _buy_ship_index() if buying else Opening.ALL_SHIPS
	return 0 if buying and ship < 0 else mini(limit, _game.trade_limit(_selected[_page], buying, ship))


func _maximum_quantity() -> int:
	var good: Dictionary = _goods.get(_selected[_page], {})
	var price := _unit_price(good, _page)
	if price == 0:
		return 0
	if _page == Page.SELL:
		return _sell_limit(good)
	var space := _free_space(good)
	var limit := clampi(int(good.get("buy_limit", space)), 0, space)
	if _balance < 0:
		return limit
	@warning_ignore("integer_division")
	return mini(limit, _balance / price)


func _free_space(good: Dictionary) -> int:
	if _game != null:
		var ship := _buy_ship_index()
		if ship >= 0 and good.has("id"):
			return _game.room_for_goods(ship, int(good.id))
	return clampi(int(good.get("cargo_free", _cargo_free)), 0, _cargo_free)


func _listed(good: Dictionary, page: Page) -> bool:
	return _unit_price(good, page) > 0 if page == Page.BUY else _owned(good) > 0


func _unit_price(good: Dictionary, page: Page) -> int:
	return maxi(0, int(good.get("buy" if page == Page.BUY else "sell", 0)))


func _owned(good: Dictionary) -> int:
	return maxi(0, int(good.get("owned", 0)))


func _sell_limit(good: Dictionary) -> int:
	var owned := _owned(good)
	return clampi(int(good.get("sell_limit", owned)), 0, owned)


func _wipe(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _button(caption: String, height: int, primary := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = height
	button.add_theme_font_size_override("font_size", 14)
	var ink := InteriorSkin.COL_PAPER_HI if primary else InteriorSkin.COL_INK
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, ink)
	button.add_theme_color_override("font_disabled_color", InteriorSkin.COL_INK)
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
