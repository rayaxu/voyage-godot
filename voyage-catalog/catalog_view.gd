extends Control
const ExpeditionPlates = preload("res://expedition_plates.gd")
const Regional = preload("res://regional_ships.gd")

const CatalogData = preload("res://catalog_data.gd")
const PortMarket = preload("res://port_market.gd")
const PortWindow = preload("res://port_window.gd")
const Shipyard = preload("res://shipyard.gd")
const ShipArt = preload("res://ship_art.gd")
const ShipyardWindow = preload("res://shipyard_window.gd")
const Registry=preload("res://overseas_registry.gd")
const Outfitter=preload("res://outfitter.gd")
const Villages=preload("res://data/adventure_villages.json")
const DATA_PATH := "res://data/expansion.json"

var _catalog := CatalogData.new()
var _categories: OptionButton
var _items: ItemList
var _detail: RichTextLabel
var _records: Array = []
var _selected_record: Dictionary
var _port_button: Button
var _port_window: AcceptDialog
var _shipyard_button: Button
var _shipyard_window: AcceptDialog
var _market := PortMarket.new()
var _category := ""

## Category -> cover plate in art/catalog/. Painted covers replace nothing;
## where a category has no plate the detail pane simply skips the image.
const COVERS := {
	"ships": "ships", "goods": "trade", "ports": "charts",
	"discoveries": "charts", "villages": "charts",
	"crew": "guild", "equipment": "trade",
}


func _ready() -> void:
	var error := _catalog.load_file(DATA_PATH)
	if "--check" in OS.get_cmdline_user_args():
		if not error.is_empty():
			push_error(error)
			get_tree().quit(1)
			return
		for category in CatalogData.CATEGORIES:
			print("%s %d" % [category, _catalog.records(category).size()])
		get_tree().quit()
		return
	var inset := MarginContainer.new()
	add_child(inset)
	inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + side, 24)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 16)
	inset.add_child(layout)
	var heading := Label.new()
	heading.text = "航海资料库　　L1 / R1 换类　↑ ↓ 选条目　← → 翻阅详情"
	heading.add_theme_font_size_override("font_size", 18)
	layout.add_child(heading)
	if not error.is_empty():
		heading.text = error
		push_error(error)
		return
	_categories = OptionButton.new()
	_items = ItemList.new()
	_detail = RichTextLabel.new()
	layout.add_child(_categories)
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(split)
	_items.custom_minimum_size.x = 220
	split.add_child(_items)
	var detail_panel := VBoxContainer.new()
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(detail_panel)
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.selection_enabled = true
	detail_panel.add_child(_detail)
	_port_button = Button.new()
	_port_button.text = "查看港区布局"
	_port_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_port_button.pressed.connect(_open_port)
	var actions := HBoxContainer.new()
	detail_panel.add_child(actions)
	actions.add_child(_port_button)
	_shipyard_button = Button.new()
	_shipyard_button.text = "进入船厂"
	_shipyard_button.pressed.connect(_open_shipyard)
	actions.add_child(_shipyard_button)
	_port_window = PortWindow.new()
	add_child(_port_window)
	_shipyard_window = ShipyardWindow.new()
	add_child(_shipyard_window)
	for category in CatalogData.CATEGORIES:
		_categories.add_item(CatalogData.CATEGORIES[category])
	_categories.item_selected.connect(_show_category)
	_items.item_selected.connect(_show_item)
	_show_category(0)
	_items.grab_focus()


func pad_category(step:int)->void:
	if not is_instance_valid(_categories) or _categories.item_count==0:return
	var index:=posmod(_categories.selected+step,_categories.item_count)
	_categories.select(index)
	_show_category(index)
	_items.grab_focus()


func pad_browse(axis:Vector2)->void:
	if not is_instance_valid(_items) or _records.is_empty():return
	var focus:=get_viewport().gui_get_focus_owner()
	if axis.x!=0 and focus in [_port_button,_shipyard_button] and _port_button.visible and _shipyard_button.visible:
		(_port_button if axis.x<0 else _shipyard_button).grab_focus()
		return
	if axis.y!=0:
		var next:=posmod(_items.get_selected_items()[0]+int(axis.y),_records.size())
		_items.select(next)
		_items.ensure_current_is_visible()
		_show_item(next)
		_items.grab_focus()
	elif axis.x!=0:
		var bar:=_detail.get_v_scroll_bar()
		bar.value+=axis.x*maxf(48,bar.page*0.8)


func pad_confirm()->void:
	if not is_instance_valid(_items):return
	var chosen:=get_viewport().gui_get_focus_owner()
	if chosen==_port_button or chosen==_shipyard_button:
		chosen.pressed.emit()
	elif _port_button.visible:
		_port_button.grab_focus()
	elif _shipyard_button.visible:
		_shipyard_button.grab_focus()
	else:
		_detail.grab_focus()
		var scroll:=_detail.get_v_scroll_bar()
		scroll.value=0 if scroll.value+scroll.page>=scroll.max_value-1 else scroll.value+scroll.page*0.8


# Supplement the curated entries with the runtime tables. Do not write back
# into the catalogue or a captain's discovery flags while browsing the title.
func _runtime_entries(category:String)->void:
	var known:Dictionary={}
	for r in _records:known[r.name]=true
	if category=="ports":
		for p in Registry.ports.data:
			if known.has(p.name):continue
			var line:="补给港" if p.get("supply",false) else "贸易港"
			var goods:=PackedStringArray()
			var market:Dictionary=Registry.markets.data.ports[int(p.id)]
			var prices:Array=market.get("buy",[])
			for i in prices.size():
				if int(prices[i])>0:goods.append(str(Registry.markets.data.names[i]))
			if not goods.is_empty():line+="　·　可购入\n"+"、".join(goods)
			_records.append({"id":"harbour_%d"%p.id,"name":p.name,"origin":"航海图 · 港口","description":line,"sources":[]})
	elif category=="goods":
		var db:Dictionary=Registry.markets.data
		for i in db.names.size():
			if known.has(db.names[i]):continue
			var ports:=PackedStringArray()
			for j in db.ports.size():
				var prices:Array=db.ports[j].get("buy",[])
				if i<prices.size() and prices[i]>0:ports.append(Registry.ports.data[j].name)
			_records.append({"id":"commodity_%d"%i,"name":db.names[i],"origin":"交易所 · 供货港","description":"、".join(ports) if not ports.is_empty() else "没有固定供货港","sources":[]})
	elif category=="equipment":
		for i in Outfitter.DATA.data.items.size()+4:
			if i in [27,28,45,48,49,70,79,99]:continue # unused ROM slots
			var item:=Outfitter.item(i)
			if item.is_empty() or str(item.name).strip_edges().is_empty() or known.has(item.name):continue
			known[item.name]=true
			var line:=str(item.summary)+Outfitter.description(item)
			if item.price>0:line+="\n标价　%d 金币"%item.price
			_records.append({"id":"outfit_%d"%i,"name":item.name,"origin":"道具图录","description":line,"sources":[],"item_id":i})
	elif category=="villages":
		for row in Villages.data:
			var place:=str(row.get("finding",""))
			if place.is_empty():place="村落 %d"%int(row.id)
			_records.append({"id":"village_%d"%row.id,"name":place,"origin":"村落 · 调查记录","description":"发现声望　%d"%int(row.fame),"sources":[]})


func _show_category(index: int) -> void:
	var category: String = CatalogData.CATEGORIES.keys()[index]
	_category = category
	_records = _catalog.records(category).duplicate()
	_runtime_entries(category)
	if category=="ships":
		for h in Regional.entries.values():
			if h.get("source","")=="新增设计" or h.has("company"):
				var yards := PackedStringArray()
				for yard in h.yards:yards.append(yard.name)
				_records.append({"id":h.id,"name":h.name,"origin":"扩展船型 · "+str(h.production),"sources":[],
					"description":"%s　工业 %d　柚木 %d 金\n货舱 %d　水手 %d　炮位 %d　推进 %d　转舵 %d\n%s"%["、".join(yards),h.industry,h.price,h.hold,h.crew,h.guns,h.propulsion,h.rudder,str(h.get("condition",""))+" "+str(h.get("ability",h.get("role","")))]})
	_items.clear()
	for record in _records:
		if category == "ships" and record.has("md_base_price"):
			_items.add_item("%s　%d（原版基价）" % [record.name, record.md_base_price])
		elif category == "ships" and Shipyard.MODELS.has(record.id):
			_items.add_item("%s　%d（订造价）" % [record.name, Shipyard.MODELS[record.id].price])
		else:
			_items.add_item(record.name)
	if _records.is_empty():
		_detail.text="本类暂无记录。"
		_port_button.hide()
		_shipyard_button.hide()
		return
	_items.select(0)
	_items.ensure_current_is_visible()
	_show_item(0)


func _show_item(index: int) -> void:
	var record: Dictionary = _records[index]
	_selected_record = record
	_port_button.visible = record.has("layout")
	_shipyard_button.visible = record.has("trade_region") and Shipyard.PORTS.has(record.id)
	_detail.clear()
	_detail.get_v_scroll_bar().value=0
	_detail.push_font_size(26)
	_detail.add_text(record.name)
	_detail.pop()
	var art_id:=str(record.get("id",""))
	if _category=="ships" and record.has("md_base_price") and art_id.begins_with("md_ship_"):
		var i:=art_id.trim_prefix("md_ship_").to_int()
		if i>=0 and i<ShipArt.MODELS.size():art_id=ShipArt.MODELS[i]
	var plate := ShipArt.plate(art_id) if _category=="ships" else null
	if plate != null:
		_detail.add_text("\n")
		_detail.add_image(plate, 256, 192)
		_detail.add_text("\n")
	var cover_key := str(COVERS.get(_category, ""))
	var cover_path := "res://art/catalog/%s.png" % cover_key
	if record.has("item_id"):
		_detail.add_text("\n")
		_detail.add_image(Outfitter.icon_texture(record.item_id),64,64)
	elif not cover_key.is_empty() and ResourceLoader.exists(cover_path) and plate==null and not record.sources.is_empty():
		_detail.add_text("\n")
		_detail.add_image(load(cover_path), 320, 200)
		_detail.add_text("\n")
	var expedition_site:int=ExpeditionPlates.RECORDS.get(str(record.get("id","")),-1)
	if expedition_site>=0 and _category in ["discoveries","villages"]:
		_detail.add_text("\n")
		_detail.add_image(ExpeditionPlates.icon(expedition_site),96,96)
		_detail.add_text("\n")
	# original discoveries carry their own art, keyed by MD id
	if _category == "discoveries" and str(record.get("id", "")).begins_with("md_disc_"):
		var disc_id := str(record.id).trim_prefix("md_disc_")
		var art_path := "res://art/discovery_art/%s.png" % disc_id
		var icon_path := "res://art/discoveries/%s.png" % disc_id
		if ResourceLoader.exists(art_path):
			_detail.add_text("\n")
			_detail.add_image(load(art_path), 160, 160)
			_detail.add_text("\n")
		elif ResourceLoader.exists(icon_path):
			_detail.add_text("\n")
			_detail.add_image(load(icon_path), 96, 96)
			_detail.add_text("\n")
	_detail.add_text("\n%s\n\n%s" % [record.origin, record.description])
	if record.has("name_ja"):
		_detail.add_text("\n日文名　" + record.name_ja)
	if record.has("md_base_price"):
		_detail.add_text("\n原版船体基价　%d 金币\n当前收录于图鉴" % record.md_base_price)
	elif Shipyard.MODELS.has(record.id):
		_detail.add_text("\nGodot 船厂订造价　%d 金币" % Shipyard.MODELS[record.id].price)
	var links: Dictionary = record.get("links", {})
	for category in links:
		var names := PackedStringArray()
		for id in links[category]:
			names.append(_catalog.record(category, id).name)
		_detail.add_text("\n\n%s　%s" % [CatalogData.CATEGORIES[category], "、".join(names)])
	if record.has("market"):
		var products := PackedStringArray()
		for offer in record.market:
			products.append(_catalog.record("goods", offer.good).name)
		_detail.add_text("\n\n港口特产　%s" % "、".join(products))
	if not record.sources.is_empty():_detail.add_text("\n\n资料来源")
	for source in record.sources:
		_detail.add_text("\n" + _catalog.source_url(source))


func _open_port() -> void:
	_port_window.open_port(_selected_record, _catalog, _market)


func _open_shipyard() -> void:
	_shipyard_window.open_yard(_selected_record, _catalog, _market)
