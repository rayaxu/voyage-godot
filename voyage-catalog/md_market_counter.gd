extends RefCounted
## One negotiated price, one vessel, one delivery. No writes until confirmation.
var host
var good: int
var bid: int
var price: int
var vessel: int
var digits: Button
var cursor := 0
var maximum := 0
var number := 0
var from_ledger := false


func _init(view):
	host = view


const Paper = preload("res://interior_ui/scripts/md_parchment.gd")
const Faces = preload("res://character_portraits.gd")


func _sheet(title: String, panel: String, size: Vector2) -> VBoxContainer:
	var body: VBoxContainer = host._open_ledger(title, panel, size)
	if host.md_ui.enabled:
		body.get_parent().add_theme_stylebox_override("panel", Paper.paper())
	return body


func _actor(who: String) -> Dictionary:
	var game = host.game
	if who == "会计":
		var clerk: String = game.crew_officer("flagship", "accountant")
		for officer: Dictionary in game.fleet_officers():
			if officer.id == clerk:
				return {"name": str(officer.name), "image": Faces.for_officer(officer)}
	if who == "交易所老板" and is_instance_valid(host._interior):
		var merchant: Texture2D = host._interior._fac_npc_portrait.texture
		if Faces.is_portrait(merchant): return {"name": "交易所主人", "image": merchant}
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
	if back.is_valid(): orders.append(["还价", back])
	host.md_ui.counter_line("MDMarketDialogue", guest.name, line, guest.image if Faces.is_portrait(guest.image) else null,
		orders, back if back.is_valid() else proceed)


func begin_bid(id: int) -> void:
	from_ledger = true
	good = id
	price = host.game.market_price(id, true)
	if price > 0: _rebid()


func _rebid() -> void:
	_number("%s每箱标价 %d 金币。您愿意出多少？" % [host.game.MARKET_DATA.data.names[good],price],price,_offer,goods)


func goods() -> void:
	if from_ledger:
		host._close_port_popup()
		return
	var game = host.game
	var body: VBoxContainer = _sheet("交易所 · 商品买入", "MDMarketGoods", Vector2(512, 0))
	host._ledger_text(body, "%s　　资金 %d 金币" % [game.market_terms_text(), game.balance], 16)
	var grid := GridContainer.new()
	grid.columns = 2
	body.add_child(grid)
	var columns := [[], []]
	for id: int in game.market_buy_slot_ids():
		var value: int = game.market_price(id, true)
		var title := "%s　%s" % [game.MARKET_DATA.data.names[id], str(value) if value > 0 else "—"]
		var bulletin: String = game.market_rates.bulletin_text(game.current_port_id(),id)
		if not bulletin.is_empty(): title += "　"+bulletin.get_slice("　",0)
		var btn: Button = host._menu_button(grid, title, _select.bind(id), 37)
		btn.tooltip_text = bulletin
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.disabled = value <= 0 or game.market_trade_blocked
		if not btn.disabled: columns[btn.get_index() % 2].append(btn)
	for col: Array in columns:
		for i in col.size():
			var item: Button = col[i]
			item.focus_neighbor_top = item.get_path_to(col[i - 1])
			item.focus_neighbor_bottom = item.get_path_to(col[(i + 1) % col.size()])
	host._menu_button(body, "返回柜台", host._close_port_popup).grab_focus()
	for btn: Button in grid.get_children():
		if not btn.disabled:
			btn.grab_focus()
			break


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


func _number(prompt: String, limit: int, accept: Callable, back: Callable) -> void:
	var body: VBoxContainer = _sheet("交易所老板", "MDMarketNumber", Vector2(456, 0))
	host._ledger_text(body, "%s（0–%d）" % [prompt, limit], 18)
	host._popup_back = back
	maximum = limit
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
		return
	digits = host._menu_button(body, "", accept)
	digits.grab_focus()
	adjust(Vector2.ZERO)
	host._ledger_text(body, "左右选择数位　上下调整　确定提交", 15)


func adjust(axis: Vector2) -> bool:
	if not is_instance_valid(digits) or not digits.is_visible_in_tree() or not digits.has_focus(): return false
	var width := str(maximum).length()
	cursor = posmod(cursor + int(axis.x), width)
	var place := int(pow(10, width - cursor - 1))
	var digit := floori(float(number) / place) % 10
	var rest := number - digit * place
	var bound := mini(9, floori(float(maximum - rest) / place))
	number = rest + posmod(digit - int(axis.y), bound + 1) * place
	var s := str(number).pad_zeros(width)
	digits.text = s.left(cursor) + "【" + s[cursor] + "】" + s.substr(cursor + 1)
	return true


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
	var limit := mini(host.game.room_for_goods(index, good), floori(float(host.game.balance) / price))
	_number("%s每箱 %d 金币，买几箱？" % [host.game.MARKET_DATA.data.names[good], price], limit, _buy, _ships)


func _buy() -> void:
	if number == 0:
		_ships()
		return
	var receipt: Dictionary = host.game.settle_purchase_bid(good, number, vessel, bid, price)
	if receipt.is_empty():
		_dialog("交易所老板", "这笔买卖无法结算，请重新选货。", goods)
		return
	host._refresh_market()
	host._save_receipt("")
	goods()


func sale_ships() -> void:
	var game = host.game
	var body: VBoxContainer = _sheet("交易所 · 积货卖出", "MDMarketSaleShips", Vector2(456,0))
	host._ledger_text(body,"您要卖哪艘船上的货物？",18)
	var first: Button
	var ships: Array = game.cargo_ships()
	var list: VBoxContainer = host.md_ui.fleet_rows(body,ships.size())
	for index: int in ships:
		var name: String = game.ship_name if index == 0 else game.fleet_prizes[index-1].name
		var button: Button = host._menu_button(list,name,_cargo.bind(index))
		button.disabled = game.ship_manifest(index).is_empty()
		if not first and not button.disabled: first = button
	var cancel: Button = host._menu_button(body,"返回柜台",host._close_port_popup)
	(first if first else cancel).grab_focus()


func _cargo(index: int) -> void:
	vessel = index
	var game = host.game
	var body: VBoxContainer = _sheet("积货　　数量　　行情","MDMarketSaleGoods",Vector2(456,0))
	host._popup_back = sale_ships
	var cargo: Dictionary = game.ship_manifest(index)
	var first: Button
	for key in cargo:
		var id := int(key)
		var value: int = game.market_price(id,false)
		var title := "%s　%d　%d" % [game.MARKET_DATA.data.names[id],cargo[key],value]
		var bulletin: String = game.market_rates.bulletin_text(game.current_port_id(),id)
		if not bulletin.is_empty(): title += "　"+bulletin.get_slice("　",0)
		var button: Button = host._menu_button(body,title,_quantity.bind(id))
		button.tooltip_text = bulletin
		button.disabled = value <= 0 or game.market_trade_blocked
		if not first and not button.disabled: first = button
	var cancel: Button = host._menu_button(body,"重选船只",sale_ships)
	(first if first else cancel).grab_focus()


func _quantity(id: int) -> void:
	good = id
	price = host.game.market_price(id,false)
	var limit: int = host.game.trade_limit(id,false,vessel)
	_number("%s每箱 %d 金币，卖几箱？" % [host.game.MARKET_DATA.data.names[id],price],limit,_sell,_cargo.bind(vessel))


func _sell() -> void:
	if number == 0:
		_cargo(vessel)
		return
	var game = host.game
	var purse: int = game.balance
	var quote: Dictionary = game.trade_quote(good,false,number,vessel)
	if quote.units != number or quote.total != price * number or game.settle_trade(good,false,number,vessel).is_empty():
		_dialog("交易所老板","货物或行情有变，请重新选货。",sale_ships)
		return
	host._refresh_market()
	host._save_receipt("")
	if game.ship_manifest(vessel).is_empty():
		var clerk: String = game.crew_officer("flagship","accountant")
		var report := "最后一箱也卸下去了，船长。"
		var received: int = game.balance - purse
		if clerk == "asumi":
			report = "哥，最后这笔，实收 %d 金币。你点点？" % received
		elif clerk == "yuxi":
			report = "这批货收了 %d 金币。东家，收条我留着了。" % received
		_dialog("会计" if not clerk.is_empty() else "水手",report,_finish_sale)
	else:
		_cargo(vessel)


func _finish_sale() -> void:
	host._close_port_popup()
	host.md_ui._market_choices()
