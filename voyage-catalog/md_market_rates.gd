extends VBoxContainer
## The exchange quotes the owner's asking price first, then the price
## offered for incoming cargo. Always use the same quote as checkout.
const Paper := preload("res://interior_ui/scripts/md_parchment.gd")
const Digits := preload("res://fonts/md_digits.gd")
const Groups := ["香辛料","嗜好品","食品","纤维","织物","宝石","贵金属","矿石","奢侈品","其他"]
const Extra := preload("res://data/overseas.json")
const ROWS := 7
# These overseas goods share index buckets with other goods for pricing.
# File them by what they are, without altering the economic simulation.
const SECTIONS := {"hakata_brocade":4,"joseon_cotton":4,"cebu_palm_wine":2,
	"brocade":4,"suzhou_silk":4,"embroidery":4,"kersey":4,"sea_salt":2,"abaca":3}
var host
var section := -1
var page := 0
var last_section := 0
var pages: Array[Array] = []
var catalog: Array[Array] = []

func mount(view) -> void:
	host = view
	name = "MarketBulletin"
	var body: VBoxContainer = host.md_ui.counter_sheet("", "MDMarketRates", 484)
	body.add_child(self)
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	for i in Groups.size(): catalog.append([])
	var game = host.game
	var buckets: Array = game.MarketRates.RULES.data.groups
	for good in game.MARKET_DATA.data.names.size():
		var bucket := int(buckets[good])
		if good >= 46:
			if not game.merchant_board.active(): break
			var product: Dictionary = Extra.data.goods[good-46]
			bucket = int(SECTIONS.get(product.key, bucket))
		catalog[bucket].append(good)
	for ids in catalog:
		var slices: Array = []
		var native := ids.filter(func(id):return id < 46)
		slices.append(native)
		for offset in range(native.size(),ids.size(),ROWS):
			slices.append(ids.slice(offset,offset+ROWS))
		pages.append(slices)
	_categories()

func _clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()

func _action(parent:Control, text:String, run:Callable, height:=32) -> Button:
	var b: Button = host._menu_button(parent, text, run, height)
	Paper.choice(b)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	return b

func _caption(text:String) -> void:
	var title: Label = host._label(self,"§ 交易所主人 §",16,Paper.INK)
	title.custom_minimum_size.y = 26
	title.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	host._ledger_text(self,text,16)

func _categories() -> void:
	_clear()
	section = -1
	host._popup_back = host._close_port_popup
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 6)
	add_child(grid)
	for i in Groups.size():
		var b := _action(grid,Groups[i],_open.bind(i),34)
		b.name = "MarketGroup%d" % i
	for i in Groups.size():
		var b := grid.get_child(i) as Button
		b.focus_neighbor_left = b.get_path_to(grid.get_child(i ^ 1))
		b.focus_neighbor_right = b.focus_neighbor_left
		b.focus_neighbor_top = b.get_path_to(grid.get_child(posmod(i-2,10)))
	var port:int = host.game.current_port_id()
	_caption("%s眼下的物价是 %d%%。\n您要打听哪一行的价钱？" % [host.game._snapshot_port_name(port),host.game.market_rates.average_percent(port)])
	_action(self,"返回柜台",host._close_port_popup)
	grid.get_child(last_section).grab_focus()

func _column(row:HBoxContainer, text:String, width:int, numeric:=false) -> Label:
	var label: Label = host._label(row,text,16,Paper.INK)
	label.custom_minimum_size.x = width
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if width else HORIZONTAL_ALIGNMENT_LEFT
	if not width: label.size_flags_horizontal = SIZE_EXPAND_FILL
	if numeric and text!="—": Digits.readout(label,16 if text.length()<=5 else 12)
	return label

func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	add_child(row)
	row.add_theme_constant_override("separation",10)
	row.custom_minimum_size.y = 26
	return row

func _open(id:int, sheet:=0) -> void:
	_clear()
	section = id
	last_section = id
	page = sheet
	host._popup_back = _categories
	var game = host.game
	var port:int = game.current_port_id()
	var header := _row()
	var local: Array = pages[id][page]
	var label:String = Groups[id] if page==0 else Groups[id]+" · 特产"
	_column(header,label,0)
	_column(header,"本店卖价",88)
	_column(header,"本店收价",88)
	_column(header,"物价",72)
	var current:int = game.market_rates.base_percent(port,catalog[id][0])
	for good:int in local:
		var line := _row()
		line.name = "Quote%d"%good
		var ask:int = game.market_price(good,true)
		var bid:int = game.market_price(good,false)
		var rate:int = game.market_rates.percent(port,good)
		var note:String = game.market_rates.bulletin_text(port,good)
		var title:String = game.MARKET_DATA.data.names[good]
		if not note.is_empty():
			title += " " + ("↑" if rate>game.market_rates.base_percent(port,good) else "↓")
			line.tooltip_text = note
			line.mouse_filter = MOUSE_FILTER_STOP
		_column(line,title,0)
		_column(line,str(ask) if ask>0 else "—",88,true).name="Ask"
		_column(line,str(bid) if bid>0 else "—",88,true).name="Bid"
		_column(line,"%d%%"%rate,72,true).name="Rate"
	if local.size()<ROWS:
		var space := Control.new()
		space.custom_minimum_size.y = (ROWS-local.size())*32-6
		add_child(space)
	_caption("%s的行市是 %d%%。横线处，本店没有这笔买卖。" % [Groups[id],current] if page==0 else "这是各地运来的货色。价钱随行就市。")
	var nav := HBoxContainer.new()
	add_child(nav)
	_action(nav,"上一页",turn.bind(-1))
	var back := _action(nav,"回分类" if pages[id].size()==1 else "回分类 %d/%d"%[page+1,pages[id].size()],_categories)
	_action(nav,"下一页",turn.bind(1))
	back.grab_focus()

func turn(step:int) -> bool:
	if section < 0:
		var active := get_viewport().gui_get_focus_owner()
		var index := active.get_index() if active!=null and active.get_parent() is GridContainer else last_section
		_open(posmod(index+step,Groups.size()))
		return true
	var next := page + step
	if next >= pages[section].size():
		_open(posmod(section+1,Groups.size()))
	elif next < 0:
		var previous := posmod(section-1,Groups.size())
		_open(previous,pages[previous].size()-1)
	else:
		_open(section,next)
	return true
