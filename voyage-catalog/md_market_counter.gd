extends RefCounted
## The counter quotes individual holds or prepares one transaction for the fleet.
var host
var good: int
var bid: int
var price: int
var vessel: int
var digits: Button
var cursor := 0
var maximum := 0
var number := 0
var is_quantity := false
var selling := false
var before_sale := -1
var _redraw_delay := 5
const Purse := preload("res://md_purse.gd")
const Tiles := preload("res://md_counter_tiles.gd")
var purse: Purse
var quantity_field: SpinBox
var from_ledger := false


func _init(view):
	host = view


const Paper = preload("res://interior_ui/scripts/md_parchment.gd")
const Faces = preload("res://character_portraits.gd")


func _sheet(title: String, panel: String, size: Vector2) -> VBoxContainer:
	var simple: bool = host.md_ui.enabled and not from_ledger and panel in ["MDMarketGoods","MDMarketNumber"]
	var body: VBoxContainer = host._open_ledger("" if simple else title, panel, size)
	if simple: body.add_theme_constant_override("separation",6)
	if host.md_ui.enabled:
		body.get_parent().add_theme_stylebox_override("panel", Paper.paper())
	purse = Purse.new()
	body.add_child(purse)
	if panel in ["MDMarketGoods", "MDMarketSaleGoods", "MDMarketSaleShips", "MDMarketShips", "MDMarketNumber"]:
		var prices := Tiles.icon("price")
		prices.mouse_filter = Control.MOUSE_FILTER_PASS
		prices.tooltip_text = "本港平均物价指数"
		purse.add_child(prices)
		var game = host.game
		var level: Label = host._label(purse, "%d%%" % game.market_rates.average_percent(game.current_port_id()), 15, Paper.INK)
		level.name = "PortPriceIndex"
		level.accessibility_name = "本港平均物价指数 " + level.text
		purse.move_child(purse.estimate,-1)
	purse.present(host.game, before_sale, 3 if selling else _redraw_delay, not selling)
	before_sale = -1
	return body


func _actor(who: String) -> Dictionary:
	var game = host.game
	if who == "会计":
		var clerk: String = game.crew_officer("flagship", "accountant")
		for officer: Dictionary in game.fleet_officers():
			if officer.id == clerk:
				return {"name": str(officer.name), "image": Faces.for_officer(officer)}
	if who == "交易所老板":
		# A counter can have just displayed a crew member or a story speaker.
		# A quote must always come from the merchant at the current port.
		return {"name": "交易所主人", "image": Faces.for_person("交易所主人", game.captain_id, host._portrait_region())}
	return {"name": who, "image": Faces.for_person(who, game.captain_id, host._portrait_region())}


func _dialog(who: String, line: String, proceed: Callable, back := Callable()) -> void:
	if from_ledger or not host.md_ui.enabled or not is_instance_valid(host._interior):
		var old := _sheet(who, "MDMarketDialogue", Vector2(456, 0))
		host._ledger_text(old, line, 18)
		host._popup_back = back if back.is_valid() else proceed
		host._menu_button(old, "继续" if not back.is_valid() else "照价购买　　取消键 · 还价", proceed).grab_focus()
		return
	var guest := _actor(who)
	var orders := [["照价买" if back.is_valid() else "继续", proceed]]
	if back.is_valid():
		line += "　若嫌贵，您还个价。"
		orders.append(["还价", back])
	host.md_ui.counter_line("MDMarketDialogue", guest.name, line, guest.image if Faces.is_portrait(guest.image) else null,
		orders, back if back.is_valid() else proceed)
	purse = host.md_ui.counter_funds(before_sale, 3 if selling else 5, not selling)
	before_sale = -1


func begin_bid(id: int) -> void:
	from_ledger = true
	good = id
	price = host.game.market_price(id, true)
	if price > 0: _rebid()


func _rebid() -> void:
	_number("%s每箱标价 %d 金币。您愿意出多少？" % [host.game.MARKET_DATA.data.names[good],price],price,_offer,goods)


# Keep a plain button caption for focus, speech and searching. Render
# separate columns so the button's ink never tints the two-colour digits.
func _price_columns(button: Button, article: String, values: Array, bulletin: String) -> void:
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for state in ["", "_focus", "_hover", "_pressed", "_hover_pressed", "_disabled"]:
		button.add_theme_color_override("font"+state+"_color", Color.TRANSPARENT)
	button.draw.connect(_paint_columns.bind(button, article, values, bulletin.get_slice("　",0)))


static func _paint_columns(button: Button, article: String, values: Array, news: String) -> void:
	var face := button.get_theme_font("font")
	var numerals := preload("res://fonts/md_compact.tres")
	var label := article + ((" " + news) if not news.is_empty() else "")
	var colour := Paper.ACTIVE if button.has_focus() or button.is_hovered() else Paper.INK
	if button.disabled: colour = Color("#928455")
	var y := floorf(button.size.y * 0.5)
	var right := button.size.x - 6
	var font_size := 16
	var width := 0
	for item: String in values: width += maxi(4, item.length())
	var available := right - 18 - 8 * values.size()
	while font_size > 10 and width * font_size + label.length() * 15 > available:
		font_size -= 2
	for i in range(values.size()-1,-1,-1):
		var item: String = values[i]
		var font := numerals if item != "—" else face
		var tint := (Color.WHITE if not button.disabled else Color("#bcaf96")) if item != "—" else colour
		var start := right - font.get_string_size(item,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
		button.draw_string(font,Vector2(start,y+roundf(font_size*0.375)),item,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,tint)
		right -= maxi(4, item.length()) * font_size + 8
	var size := clampi(int((right-16)/label.length()), 11, 16)
	if size < 16: face = preload("res://fonts/md_type.gd").TEXT
	button.draw_string(face,Vector2(16,y+roundf(size*0.38)),label,HORIZONTAL_ALIGNMENT_LEFT,right-16,size,colour)


func _return_to_counter() -> void:
	host._close_port_popup()
	var panel: Control = host.md_ui.counter
	if host.md_ui.enabled and is_instance_valid(panel) and panel.is_visible_in_tree():
		# JP B from the goods list: 08, then 09 as the list reappears.
		host.music.menu_opened(panel, 5)


func goods() -> void:
	if from_ledger:
		host._close_port_popup()
		return
	var game = host.game
	var receipt := before_sale >= 0
	selling = false
	var body: VBoxContainer = _sheet("交易所 · 商品买入", "MDMarketGoods", Vector2(580, 0))
	if not host.md_ui.enabled:
		host._ledger_text(body, game.market_terms_text(),16)
		host._ledger_text(body, "货物　　买价 / 箱　　行情", 15)
	var grid := GridContainer.new()
	grid.columns = 2
	if host.md_ui.enabled:
		grid.add_theme_constant_override("h_separation", 18)
		grid.add_theme_constant_override("v_separation", 0)
		var headings := HBoxContainer.new()
		headings.name = "GoodsHeadings"
		headings.add_theme_constant_override("separation",18)
		body.add_child(headings)
		for column in 2:
			var header := HBoxContainer.new()
			header.mouse_filter = Control.MOUSE_FILTER_IGNORE
			header.add_theme_constant_override("separation", 0)
			header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			headings.add_child(header)
			var article: Label = host._label(header,"　货物",15,Paper.INK)
			article.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for caption in ["买价 / 箱","行情"]:
				var field: Label = host._label(header,caption,15,Paper.INK)
				field.custom_minimum_size.x = 72
				field.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(grid)
	var columns := [[], []]
	for id: int in game.market_buy_slot_ids():
		var value: int = game.market_price(id, true)
		var rate: int = game.market_rates.percent(game.current_port_id(), id)
		var title := "%s　%s　%d%%" % [game.MARKET_DATA.data.names[id], str(value) if value > 0 else "—", rate]
		var bulletin: String = game.market_rates.bulletin_text(game.current_port_id(),id)
		if not bulletin.is_empty(): title += "　"+bulletin.get_slice("　",0)
		var btn: Button = host._menu_button(grid, title, _select.bind(id), 32)
		if host.md_ui.enabled: Paper.choice(btn)
		btn.name = "BuyGood_%d" % id
		if host.md_ui.enabled: _price_columns(btn, game.MARKET_DATA.data.names[id], [str(value) if value > 0 else "—", "%d%%" % rate], bulletin)
		btn.tooltip_text = bulletin
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.disabled = value <= 0 or game.market_trade_blocked
		if not btn.disabled: columns[btn.get_index() % 2].append(btn)
	for col: Array in columns:
		for i in col.size():
			var item: Button = col[i]
			item.focus_neighbor_top = item.get_path_to(col[i - 1])
			item.focus_neighbor_bottom = item.get_path_to(col[(i + 1) % col.size()])
	if host.md_ui.enabled:
		body.move_child(purse,-1)
		purse.custom_minimum_size.y = 38
		host._label(body,"§ 交易所主人 §",16,Paper.INK).name = "QuoteSpeaker"
		host._ledger_text(body,game.market_terms_text(),16).name = "QuoteTerms"
	host._popup_back = _return_to_counter
	var cancel: Button = host._menu_button(body, "返回柜台", host._back_from_port_popup,32)
	cancel.grab_focus()
	if host.md_ui.enabled:
		Paper.choice(cancel)
		if receipt:
			var refresh := PriceRefresh.new()
			body.add_child(refresh)
			Purse.finish_on_pad(host,refresh.finish)
			refresh.begin(body,grid,purse,_redraw_delay)
	for btn: Button in grid.get_children():
		if not btn.disabled:
			btn.grab_focus()
			break


# JP writes the balance before the goods tiles. Cancel the cosmetic
# redraw on new input so a player never navigates an invisible option.
class PriceRefresh extends Node:
	var controls: Array[Control] = []
	var wallet: Purse
	var active := false

	func _input(event: InputEvent) -> void:
		if not active: return
		if event.is_pressed() or (event is InputEventJoypadMotion and absf(event.axis_value)>0.32):
			finish()

	func finish() -> void:
		if not active:return
		active = false
		if is_instance_valid(wallet):wallet.reveal()
		for node in controls:
			if is_instance_valid(node): node.modulate.a = 1.0
		queue_free()

	func begin(body:VBoxContainer,grid:GridContainer,money:Purse,delay:int) -> void:
		active = true
		wallet = money
		var at := {}
		for child in body.get_children():
			if child == money or child == grid or child == self: continue
			at[child] = {"QuoteSpeaker":4,"QuoteTerms":7,"GoodsHeadings":9}.get(str(child.name),20)
		for child in grid.get_children(): at[child] = 9 + child.get_index()
		for child in money.get_children():
			if child.name in [&"PortPriceIndex",&"Tile_price"]: at[child] = 2
		for child in at:
			controls.append(child)
			child.modulate.a = 0.0
		for tick in range(-delay+1,21):
			await get_tree().process_frame
			if not active or not is_inside_tree() or not body.is_visible_in_tree(): return
			for child in controls:
				if at[child] == tick: child.modulate.a = 1.0
		finish()


func _select(id: int) -> void:
	good = id
	bid = host.game.market_price(id, true)
	price = bid
	var accountant: String = host.game.crew_officer("flagship", "accountant")
	if accountant.is_empty():
		_quote()
	else:
		_dialog("会计", _aside(accountant), _quote)


# A clerk can see the hold and the purse. Do not draw from the campaign RNG
# to vary a line, or merely browsing the counter would change future weather.
func _aside(clerk: String) -> String:
	var game = host.game
	var room: int = game.merchant_space(good)
	var cargo: String = game.MARKET_DATA.data.names[good]
	if room == 0:
		return "哥，放哪里？连我的铺位都快塞满了。" if clerk == "asumi" else "船上腾不出地方，得先卸些货。"
	if game.balance < price:
		return "哥，钱袋给你。你看，连一箱都不够。" if clerk == "asumi" else "照这个价，手头的钱还差 %d 金币才够一箱。" % (price - game.balance)
	var turn: int = (game._bank_elapsed_days + good) % 3
	var boxes := mini(room, floori(float(game.balance) / price))
	if clerk == "asumi":
		match cargo:
			"博多纹织": return "哥，翻过来看。母亲说，看花样看正面，挑毛病得看背面。"
			"琉球转口苏木": return "哥，借你的小刀使使。我削一片，看看里面的颜色。"
			"白银":
				return ["哥，这笔我来秤。你替我盯着秤星。","借个算盘吧。哥，你念一锭，我记一锭。","哥，先别封箱。我这本账上还缺个押字呢。"][turn]
			"生丝", "丝织品":
				return ["这捆摸着发潮。哥，换一捆。","你看，丝头全缠住了。哥，这样的价可得往下压。","哥，拿到门口去。屋里这么暗，哪看得出成色？"][turn]
			"砂糖", "蔗糖锥": return "哥，回去给我留一小块。记在我的账上就是了。"
		return ["哥，照他的价，我们至多能买 %d 箱。" % boxes,"哥，先别忙着点头。问问他，送上船还收不收钱？","哥，我们可只剩 %d 箱的空舱了。" % room][turn]
	if clerk == "yuxi":
		match cargo:
			"生丝", "云锦":
				return ["东家，拆一包看看。头一层好，底下可难说。","掌柜的，借把尺来。我们当面量。","东家，箱底垫张油纸吧。海上潮气重。"][turn]
			"白银": return "掌柜的，借您那杆戥子一用。零头我们也过一过。"
			"木版书": return "且慢，容我翻翻卷末。上回就有两册缺了尾页。"
			"谷物": return "东家，伸手往袋底摸摸。若是热的，路上就要霉。"
			"青花瓷": return "碎了的也算我们的？掌柜的，开箱点清了再封。"
			"胡椒", "肉豆蔻", "肉桂": return "把袋口松一松。好香料，隔着两张柜台都闻得见。"
		return ["东家，按牌价算，至多能买 %d 箱。" % boxes,"慢着。我们自己搬，倒能省一笔脚钱。","东家，我才从舱里上来。还能搁 %d 箱。" % room][turn]
	return "船长，照这价钱，咱们这趟至多能买 %d 箱。" % boxes


func _quote() -> void:
	_dialog("交易所老板", "%s，一箱 %d 金币。给您开单子？" % [
		host.game.MARKET_DATA.data.names[good], price], _ships, _number.bind("您愿意出多少金币？", price, _offer, goods))


func _number(prompt: String, limit: int, accept: Callable, back: Callable, fill_on_left := false) -> void:
	selling = accept == _sell
	var body: VBoxContainer = _sheet("交易所老板", "MDMarketNumber", Vector2(520, 0))
	host._popup_back = back
	maximum = limit
	is_quantity = fill_on_left
	if is_quantity and vessel != host.game.ALL_SHIPS:
		_hold_status(body)
	if host.md_ui.enabled and not from_ledger:
		body.move_child(purse,-1)
		purse.custom_minimum_size.y=38
		host._label(body,"§ 交易所主人 §",16,Paper.INK)
	host._ledger_text(body, "%s（0–%d）" % [prompt, limit], 16)
	quantity_field = null
	number = 0
	cursor = 0
	if from_ledger:
		var field := SpinBox.new()
		field.name = "TradeNumber"
		field.max_value = limit
		field.update_on_text_changed = true
		field.custom_minimum_size.y = 52
		field.get_line_edit().virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
		body.add_child(field)
		host._menu_button(body, "确定", func():
			field.apply()
			number = int(field.value)
			accept.call()
		)
		host._menu_button(body, "返回", back)
		field.get_line_edit().grab_focus()
		field.get_line_edit().select_all()
		if is_quantity:
			quantity_field = field
			field.value_changed.connect(func(value: float): _preview(int(value)))
			field.get_line_edit().gui_input.connect(func(event: InputEvent):
				if event is InputEventKey and event.is_action_pressed("ui_left", true, true) and _fill_quantity_field():
					field.get_line_edit().accept_event()
			)
		return
	digits = host._menu_button(body, "", accept)
	if host.md_ui.enabled: Paper.choice(digits,true)
	digits.gui_input.connect(_digit_key)
	digits.grab_focus()
	adjust(Vector2.ZERO)
	digits.tooltip_text = "左右选择数位，上下调整。" + ("最左位再按左可取最大量。" if is_quantity else "")


func _digit_key(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	var axis := Vector2(
		int(event.is_action_pressed("ui_right", true)) - int(event.is_action_pressed("ui_left", true)),
		int(event.is_action_pressed("ui_down", true)) - int(event.is_action_pressed("ui_up", true))
	)
	if axis != Vector2.ZERO and adjust(axis):
		digits.accept_event()


func _fill_quantity_field() -> bool:
	if not is_instance_valid(quantity_field) or not quantity_field.is_visible_in_tree():
		return false
	var entry := quantity_field.get_line_edit()
	if not entry.has_focus(): return false
	if entry.has_selection():
		if entry.get_selection_from_column() != 0 or entry.get_selection_to_column() != entry.text.length(): return false
		entry.deselect()
	elif entry.caret_column > 0:
		return false
	if int(quantity_field.value) != maximum: host.music.menu_chime("ui_cursor")
	quantity_field.value = maximum
	entry.caret_column = 0
	return true


func adjust(axis: Vector2) -> bool:
	if axis == Vector2.LEFT and _fill_quantity_field():
		return true
	if not is_instance_valid(digits) or not digits.is_visible_in_tree() or not digits.has_focus(): return false
	var before := Vector2i(cursor, number)
	var width := str(maximum).length()
	if is_quantity and cursor == 0 and axis.x < 0:
		number = maximum
	else:
		cursor = posmod(cursor + int(axis.x), width)
	var place := int(pow(10, width - cursor - 1))
	var digit := floori(float(number) / place) % 10
	var rest := number - digit * place
	var bound := mini(9, floori(float(maximum - rest) / place))
	number = rest + posmod(digit - int(axis.y), bound + 1) * place
	var s := str(number).pad_zeros(width)
	if is_quantity: _preview(number)
	digits.text = s.left(cursor) + "【" + s[cursor] + "】" + s.substr(cursor + 1)
	if axis != Vector2.ZERO and before != Vector2i(cursor, number): host.music.menu_chime("ui_cursor")
	return true


func _hold_status(body: VBoxContainer) -> void:
	var game = host.game
	if host.md_ui.enabled and not from_ledger:
		var name: String = game.ship_name if vessel == 0 else game.fleet_prizes[vessel-1].name
		var heading := HBoxContainer.new()
		body.add_child(heading)
		host._ledger_text(heading,name,16)
		host._label(heading,"%s　%d"%[game.MARKET_DATA.data.names[good],price],16,Paper.INK)
		var stats := HBoxContainer.new()
		stats.alignment=BoxContainer.ALIGNMENT_CENTER
		stats.add_theme_constant_override("separation",12)
		body.add_child(stats)
		for key in ["water","food","cargo"]:
			stats.add_child(Tiles.icon(key,1.5))
			var stock: String = game.stock_text(key,vessel) if key!="cargo" else "%d/%d"%[game.fleet_yard_roster()[vessel].occupied,game.fleet_yard_roster()[vessel].hold]
			var label: Label = host._label(stats, stock,16,Paper.INK)
			label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
			if stock.replace("/","").is_valid_int(): preload("res://fonts/md_digits.gd").readout(label,14)
		host._label(stats,"余舱 %d"%game.ship_hold_space(vessel),16,Paper.INK)
		return
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	body.add_child(row)
	for key in ["water", "food", "cargo"]:
		row.add_child(Tiles.icon(key))
		var stock: String = "余舱 %d" % game.ship_hold_space(vessel) if key == "cargo" else game.stock_text(key, vessel)
		var label := Label.new()
		label.text = stock
		label.add_theme_color_override("font_color", Color("#291a17"))
		row.add_child(label)


func _preview(amount: int) -> void:
	if not is_instance_valid(purse): return
	if amount == 0:
		purse.preview(-1)
	elif selling:
		var quote: Dictionary = host.game.trade_quote(good, false, amount, vessel)
		purse.preview(int(quote.get("cash_after", -1)))
	else:
		purse.preview(host.game.balance - price * amount)


func _offer() -> void:
	if number == 0:
		goods()
		return
	bid = number
	var terms: Dictionary = host.game.purchase_terms(good, bid)
	if terms.is_empty():
		goods()
		return
	if terms.price == 0:
		var message := "这个价钱太低了，请重新出价。"
		if terms.counter > 0: message = "每箱至少要 %d 金币。请重新出价。" % terms.counter
		_dialog("交易所老板", message, _rebid)
		return
	price = terms.price
	if terms.counter == 0:
		_ships()
		return
	var counter: String = [
		"您这价钱，我连本都收不回来。少说也得 %d 金币。",
		"赊给老主顾也得收 %d 金币呀。",
		"您可真敢开口！这么着，给我 %d 金币。"
	][_offer_style()]
	_dialog("交易所老板", counter % terms.counter, _bargain)


func _bargain() -> void:
	var speaker: String = host.game.captain_name if (int(host.game.ADMIRAL_SKILLS[host.game.captain_id]) & 1) else "会计"
	var line: String = [
		"我自带人手搬货。您再让些，一箱算 %d 金币，如何？",
		"现钱就在这儿。一箱 %d 金币，您点头，我就付账。",
		"掌柜的，咱们还要做下回生意呢。%d 金币，成不成？"
	][_offer_style()]
	_dialog(speaker, line % price, _agree)


func _agree() -> void:
	var reply: String = [
		"好，伙计们省了脚力。就依您，一箱 %d 金币。",
		"成，省得我挂账。一箱 %d 金币，您要多少？",
		"这话我可记下了。下趟还来我这儿啊！一箱 %d 金币。"
	][_offer_style()]
	_dialog("交易所老板", reply % price, _ships)


func _offer_style() -> int:
	return (host.game.current_port_id() + good + host.game._bank_elapsed_days) % 3


func _ships() -> void:
	var game = host.game
	var body: VBoxContainer = _sheet("%s　每箱 %d 金币" % [game.MARKET_DATA.data.names[good], price],
		"MDMarketShips", Vector2(456, 0))
	host._ledger_text(body, "您要装到哪艘船上？", 18)
	host._popup_back = goods
	var first: Button
	var ships: Array = game.cargo_ships()
	if ships.size() > 1:
		var space: int = game.merchant_space(good)
		var auto: Button = host._menu_button(body, "全舰队自动分舱　空舱 %d" % space, _amount.bind(game.ALL_SHIPS), 34)
		auto.disabled = space <= 0 or game.balance < price
	var list: VBoxContainer = host.md_ui.fleet_rows(body,ships.size())
	for i: int in ships:
		var room: int = game.room_for_goods(i, good)
		var ship: String = game.ship_name if i == 0 else game.fleet_prizes[i - 1].name
		var btn: Button = host._menu_button(list, "%s　空舱 %d" % [ship, room], _amount.bind(i), 34)
		btn.disabled = room <= 0 or game.balance < price
		if first == null and not btn.disabled: first = btn
	var cancel: Button = host._menu_button(body, "返回货单", goods)
	(first if first else cancel).grab_focus()


func _amount(index: int) -> void:
	vessel = index
	var game = host.game
	var limit := mini(game.merchant_space(good, index), floori(float(game.balance) / price))
	var prompt := "%s每箱 %d 金币，买几箱？" % [_article_rate(good), price]
	if index == game.ALL_SHIPS:
		prompt += "\n按舰队顺序自动分舱。"
	_number(prompt, limit, _buy, _ships, true)


func _buy() -> void:
	if number == 0:
		_ships()
		return
	var previous: int = host.game.balance
	var receipt: Dictionary = host.game.settle_purchase_bid(good, number, vessel, bid, price)
	if receipt.is_empty():
		_dialog("交易所老板", "这笔买卖无法结算，请重新选货。", goods)
		return
	host._refresh_market()
	host._save_receipt("")
	before_sale = previous
	# JP reference: 1 crate clears at +4, 27 at +5. Use the older
	# multi-crate timing for other amounts for which no capture exists.
	_redraw_delay = 4 if number == 1 else 5
	goods()


func sale_ships() -> void:
	var game = host.game
	var body: VBoxContainer = _sheet("交易所 · 积货卖出", "MDMarketSaleShips", Vector2(456,0))
	host._ledger_text(body, "您要卖哪些货物？", 18)
	host._popup_back = _return_to_counter
	var first: Button
	var ships: Array = game.cargo_ships()
	var can_sell: bool = game.sell_all_cargo_preview().total_boxes > 0
	if game.cargo_ships(game.ALL_SHIPS, true).size() > 1:
		var combined: Button = host._menu_button(body, "全舰队按品类卖出", _cargo.bind(game.ALL_SHIPS))
		combined.disabled = not can_sell
	var bulk: Button = host._menu_button(body, "预览整队售货", _bulk_preview)
	bulk.disabled = not can_sell
	var list: VBoxContainer = host.md_ui.fleet_rows(body,ships.size())
	for index: int in ships:
		var name: String = game.ship_name if index == 0 else game.fleet_prizes[index-1].name
		var button: Button = host._menu_button(list,name,_cargo.bind(index))
		button.disabled = game.market_trade_blocked or game.ship_manifest(index).is_empty()
		if not first and not button.disabled: first = button
	var cancel: Button = host._menu_button(body,"返回柜台",host._back_from_port_popup)
	(first if first else (bulk if can_sell else cancel)).grab_focus()


func _cargo(index: int) -> void:
	vessel = index
	var game = host.game
	var body: VBoxContainer = _sheet("积货　　数量　　卖价　　行情","MDMarketSaleGoods",Vector2(456,0))
	host._popup_back = sale_ships
	var cargo: Dictionary = {}
	if index == game.ALL_SHIPS:
		for item: Dictionary in game.market_sell_rows():
			cargo[str(item.id)] = item.boxes
	else:
		cargo = game.ship_manifest(index)
	var list: VBoxContainer = host._ledger_rows(body, 280) if cargo.size() > 6 else body
	var first: Button
	for key in cargo:
		var id := int(key)
		var value: int = game.market_price(id,false)
		var rate: int = game.market_rates.percent(game.current_port_id(), id)
		var title := "%s　%d　%s　%d%%" % [game.MARKET_DATA.data.names[id], cargo[key], str(value) if value > 0 else "—", rate]
		var bulletin: String = game.market_rates.bulletin_text(game.current_port_id(),id)
		if not bulletin.is_empty(): title += "　"+bulletin.get_slice("　",0)
		var button: Button = host._menu_button(list,title,_quantity.bind(id))
		if host.md_ui.enabled: Paper.choice(button)
		button.name = "SellGood_%d" % id
		if host.md_ui.enabled: _price_columns(button, game.MARKET_DATA.data.names[id], [str(cargo[key]), str(value) if value > 0 else "—", "%d%%" % rate], bulletin)
		button.tooltip_text = bulletin
		button.disabled = value <= 0 or game.market_trade_blocked
		if not first and not button.disabled: first = button
	var cancel: Button = host._menu_button(body,"重选船只",sale_ships)
	(first if first else cancel).grab_focus()


func _article_rate(id: int) -> String:
	var game = host.game
	return "%s（%d%%）" % [game.MARKET_DATA.data.names[id],game.market_rates.percent(game.current_port_id(),id)]


func _quantity(id: int) -> void:
	good = id
	price = host.game.market_price(id,false)
	var limit: int = host.game.trade_limit(id,false,vessel)
	var prompt := "%s每箱 %d 金币，卖几箱？" % [_article_rate(id), price]
	if vessel == host.game.ALL_SHIPS:
		prompt += "\n成交价随各船卸货批次变化。"
	_number(prompt, limit, _sell, _cargo.bind(vessel), true)


func _sell() -> void:
	if number == 0:
		_cargo(vessel)
		return
	var game = host.game
	var quote: Dictionary = game.trade_quote(good, false, number, vessel)
	if quote.units != number or (vessel != game.ALL_SHIPS and quote.total != price * number):
		_dialog("交易所老板", "货物或行情有变，请重新选货。", sale_ships)
		return
	var risks := _sale_risks([{"id": good, "boxes": number}])
	if vessel == game.ALL_SHIPS or quote.cash_after - game.balance < quote.total or not risks.is_empty():
		_sale_preview(quote, risks)
		return
	_commit_sale(quote, risks)


func _sales_summary(paid: int, gross: int, risks: PackedStringArray) -> String:
	var line := "货款实收 %d 金币。" % paid
	if gross > paid:
		line += " 钱袋将达上限，有 %d 金币无法收取。" % (gross - paid)
	if not risks.is_empty():
		line += "\n" + "\n".join(risks)
	return line


func _sale_risks(items: Array) -> PackedStringArray:
	var game = host.game
	var risks := PackedStringArray()
	for order: Dictionary in game.merchant_board.state.jobs:
		if order.has("carrier") or order.bought <= order.sold or order.to == game.current_port_id():
			continue
		for item: Dictionary in items:
			var affected := mini(int(order.bought) - int(order.sold), int(item.boxes))
			if item.id == order.good and affected > 0:
				risks.append("此处卖货会减少商会货单的%s %d 箱。" %
					[game.MARKET_DATA.data.names[int(item.id)], affected])
	return risks


func _sale_preview(quote: Dictionary, risks: PackedStringArray) -> void:
	var game = host.game
	var body := _sheet("确认卖出 · " + str(game.MARKET_DATA.data.names[good]), "MDMarketSaleConfirm", Vector2(480, 0))
	host._popup_back = _cargo.bind(vessel)
	purse.preview(quote.cash_after)
	var rows: VBoxContainer = host._ledger_rows(body, 200) if quote.lots.size() > 4 else body
	for lot: Dictionary in quote.lots:
		var index: int = lot.ship
		var name: String = game.ship_name if index == 0 else game.fleet_prizes[index - 1].name
		host._ledger_text(rows, "%s　%d 箱 × %d 金币" % [name, lot.units, lot.price], 16)
	host._ledger_text(body, _sales_summary(quote.cash_after - game.balance, quote.total, risks), 16)
	if host.md_ui.enabled:
		host._ledger_text(body,"按这个价卖出 %d 箱吗？" % quote.units, 16)
		host.md_ui.binary(body, "确认卖出 %d 箱" % quote.units, _commit_sale.bind(quote, risks), "返回货单", host._popup_back, true)
		return
	host._menu_button(body, "确认卖出 %d 箱" % quote.units, _commit_sale.bind(quote, risks))
	host._menu_button(body, "返回货单", host._popup_back).grab_focus()


func _commit_sale(quote: Dictionary, risks: PackedStringArray) -> void:
	var game = host.game
	var previous: int = game.balance
	if game.trade_quote(good, false, number, vessel) != quote or _sale_risks([{"id": good, "boxes": number}]) != risks:
		_dialog("交易所老板", "货物或行情有变，请重新选货。", sale_ships)
		return
	var receipt: Dictionary = game.settle_trade(good, false, number, vessel)
	if receipt.is_empty():
		_dialog("交易所老板", "这笔买卖无法结算，请重新选货。", sale_ships)
		return
	host._refresh_market()
	host._save_receipt("")
	before_sale = previous
	if vessel == game.ALL_SHIPS:
		if game.market_sell_rows().is_empty():
			_finish_sale()
		else:
			_cargo(vessel)
	elif game.ship_manifest(vessel).is_empty():
		var clerk: String = game.crew_officer("flagship", "accountant")
		var report := "最后一箱也卸下去了，船长。"
		var received: int = game.balance - previous
		if clerk == "asumi":
			report = "哥，最后这笔，实收 %d 金币。你点点？" % received
		elif clerk == "yuxi":
			report = "这批货收了 %d 金币。东家，收条我留着了。" % received
		_dialog("会计" if not clerk.is_empty() else "水手", report, _finish_sale)
	else:
		_cargo(vessel)


func _bulk_preview() -> void:
	var game = host.game
	var preview: Dictionary = game.sell_all_cargo_preview()
	if preview.total_boxes == 0:
		sale_ships()
		return
	var body := _sheet("确认整队售货", "MDMarketBulkConfirm", Vector2(512, 0))
	host._popup_back = sale_ships
	var rows: VBoxContainer = host._ledger_rows(body, 200) if preview.items.size() > 4 else body
	purse.preview(game.balance + int(preview.total_gold))
	var gross := 0
	for item: Dictionary in preview.items:
		gross += int(item.gross_gold)
		host._ledger_text(rows, "%s　%d 箱　实收 %d 金币" % [item.name, item.boxes, item.total_gold], 16)
	var risks := _sale_risks(preview.items)
	host._ledger_text(body, _sales_summary(preview.total_gold, gross, risks), 16)
	if host.md_ui.enabled:
		host._ledger_text(body,"整队共 %d 箱，都卖出吗？" % preview.total_boxes, 16)
		host.md_ui.binary(body, "确认卖出 %d 箱" % preview.total_boxes, _commit_bulk.bind(preview, risks), "返回货单", sale_ships, true)
		return
	host._menu_button(body, "确认卖出 %d 箱" % preview.total_boxes, _commit_bulk.bind(preview, risks))
	host._menu_button(body, "返回货单", sale_ships).grab_focus()


func _commit_bulk(preview: Dictionary, risks: PackedStringArray) -> void:
	var game = host.game
	var previous: int = game.balance
	var current: Dictionary = game.sell_all_cargo_preview()
	if current != preview or _sale_risks(current.items) != risks or not game._sell_all_cargo():
		_dialog("交易所老板", "货物或行情有变，请重新核对整队货单。", _bulk_preview)
		return
	host._refresh_market()
	host._save_receipt("")
	before_sale = previous
	_finish_sale()


func _finish_sale() -> void:
	host._close_port_popup()
	host.md_ui._market_choices()
	if before_sale >= 0 and host.md_ui.enabled:
		host.md_ui.receipt_funds(before_sale, 3, false)
		before_sale = -1
