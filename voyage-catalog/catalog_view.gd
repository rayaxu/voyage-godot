extends Control
const Characters=preload("res://hd/portraits.gd")
const CrewKeys=preload("res://hd/named.json")
const Plates=preload("res://hd/artbook.gd")
const ExpeditionPlates = preload("res://expedition_plates.gd")
const Regional = preload("res://regional_ships.gd")

const CatalogData = preload("res://catalog_data.gd")
const CatalogReader = preload("res://catalog_reader.gd")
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
const FleetStudy=preload("res://hd/ship_almanac.gd")
var _almanac_button: Button
var _almanac_key: String
var _almanac: CanvasLayer
var _controller: Node
var _former_mode:=Node.PROCESS_MODE_INHERIT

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
	if theme == null and not has_theme_stylebox("panel", "LedgerPanel"):
		theme = preload("res://interior_ui/scripts/interior_ui_theme.gd").build_theme()
	var inset := PanelContainer.new()
	inset.theme_type_variation = &"LedgerPanel"
	add_child(inset)
	inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 16)
	inset.add_child(layout)
	var heading := Label.new()
	var keys=preload("res://voyage_layout.gd")
	var hints=[]
	for id in ["depart","act","previous","following","up","down","left","right"]:hints.append(keys.hint(self,id,true))
	heading.text = "航海资料库　　%s / %s 或 %s / %s 换类　%s %s 选条目　%s %s 翻阅详情"%hints
	heading.clip_text=true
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
	_items.add_theme_stylebox_override("panel",get_theme_stylebox("panel","InsetPanel"))
	for state in ["font_color","font_hovered_color"]:
		_items.add_theme_color_override(state, Color("#372014"))
	for state in ["font_selected_color","font_hovered_selected_color"]:
		_items.add_theme_color_override(state, Color("#841f12"))
	var ochre := StyleBoxFlat.new()
	ochre.bg_color = Color("#e7c468")
	for state in ["selected","selected_focus"]:
		_items.add_theme_stylebox_override(state,ochre)
	var wash := StyleBoxFlat.new()
	wash.bg_color=Color("#d69a3a55")
	_items.add_theme_stylebox_override("hovered",wash)
	for state in ["cursor","cursor_unfocused"]:
		_items.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	var detail_panel := VBoxContainer.new()
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(detail_panel)
	var leaf := HBoxContainer.new()
	leaf.size_flags_vertical = Control.SIZE_EXPAND_FILL
	leaf.add_theme_constant_override("separation", 14)
	detail_panel.add_child(leaf)
	_mount = PanelContainer.new()
	_mount.name = "Cameo"
	_mount.theme_type_variation = &"InsetPanel"
	_mount.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_mount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mount.visible = false
	leaf.add_child(_mount)
	_portrait = TextureRect.new()
	_portrait.name = "Sailor"
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_portrait.stretch_mode = TextureRect.STRETCH_SCALE
	_portrait.custom_minimum_size = Vector2(145,174)
	_mount.add_child(_portrait)
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.selection_enabled = true
	_detail.add_theme_color_override("default_color", Color("#362319"))
	_detail.add_theme_constant_override("line_separation", 4)
	leaf.add_child(_detail)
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
	_almanac_button = Button.new()
	_almanac_button.name = "OpenShipAlmanac"
	_almanac_button.text = "查阅航船图鉴"
	_almanac_button.tooltip_text = "确定或双击船名　查看八向转舵、划桨和母型对照"
	_almanac_button.pressed.connect(_open_almanac)
	actions.add_child(_almanac_button)
	_items.item_activated.connect(_activate_record)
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
	if _category=="ships" and _almanac_button.visible:
		_open_almanac()
	elif chosen==_port_button or chosen==_shipyard_button:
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
			_items.add_item("%s　%d" % [record.name, record.md_base_price])
			_items.set_item_tooltip(_items.item_count - 1, "%s　原版基价 %d 金币" % [record.name, record.md_base_price])
		elif category == "ships" and Shipyard.MODELS.has(record.id):
			_items.add_item("%s　%d" % [record.name, Shipyard.MODELS[record.id].price])
			_items.set_item_tooltip(_items.item_count - 1, "%s　订造价 %d 金币" % [record.name, Shipyard.MODELS[record.id].price])
		else:
			_items.add_item(record.name)
	if _records.is_empty():
		_detail.text="本类暂无记录。"
		_port_button.hide()
		_shipyard_button.hide()
		_almanac_button.hide()
		return
	_items.select(0)
	_items.ensure_current_is_visible()
	_show_item(0)


var _paint_row:= -1
var _ink:=false
var _ink_finds:=true
var _ink_style:=-1
var _crew_card:AtlasTexture
var _portrait: TextureRect
var _mount: PanelContainer
func _process(_dt:float)->void:
	if not is_visible_in_tree() or is_instance_valid(_almanac):return
	if _ink==Plates.Art.on and _ink_finds==Plates.Art.paint_finds and (_category!="crew" or _ink_style==Plates.Art.face_index()):return
	if _paint_row<0 or _paint_row>=_records.size():return
	var bar=_detail.get_v_scroll_bar()
	var offset=bar.value
	var anchor=bar.max_value-bar.page>1 and offset>bar.max_value-bar.page-2.
	_show_item(_paint_row)
	_restore_scroll.call_deferred(_paint_row,_category,offset,anchor)
func _restore_scroll(row:int,kind:String,offset:float,foot:bool):
	if _paint_row!=row or _category!=kind or not is_instance_valid(_detail):return
	var bar=_detail.get_v_scroll_bar()
	bar.value=bar.max_value if foot else offset

func _show_item(index: int) -> void:
	_paint_row=index
	_ink=Plates.Art.on
	_ink_style=Plates.Art.face_index()
	_ink_finds=Plates.Art.paint_finds
	_crew_card=null
	var record: Dictionary = _records[index]
	_selected_record = record
	_port_button.visible = record.has("layout")
	_shipyard_button.visible = record.has("trade_region") and Shipyard.PORTS.has(record.id)
	_detail.clear()
	_detail.get_v_scroll_bar().value=0
	_detail.push_color(Color("#822f1a"))
	_detail.push_font_size(26)
	_detail.add_text(record.name)
	_detail.pop()
	_detail.pop()
	var art_id:=str(record.get("id",""))
	if _category=="ships" and record.has("md_base_price") and art_id.begins_with("md_ship_"):
		var i:=art_id.trim_prefix("md_ship_").to_int()
		if i>=0 and i<ShipArt.MODELS.size():art_id=ShipArt.MODELS[i]
	_almanac_key=ShipArt.Models.resolve(art_id) if _category=="ships" else ""
	_almanac_button.visible=FleetStudy.LEDGER.data.has(_almanac_key)
	var plate := ShipArt.register_plate(art_id) if _category=="ships" else null
	if plate != null:
		_detail.add_text("\n")
		var fit := Vector2i(256, 192)
		if plate.has_meta("hd_model"):
			var aspect := minf(256.0 / plate.get_width(), 192.0 / plate.get_height())
			fit = Vector2i((plate.get_size()*aspect).round())
		_detail.add_image(plate,fit.x,fit.y)
		_detail.add_text("\n")
	var cover_key := str(COVERS.get(_category, ""))
	var cover_path := "res://art/catalog/%s.png" % cover_key
	# Read the actual roster ID. Never derive an identity from a translated name.
	if _category=="crew" and _ink and Plates.Art.illustrated_faces and Plates.Art.round_faces:
		var key:String=CrewKeys.data.ids.get(art_id,"")
		if Plates.Art.ROUND.data.faces.has(key):
			_crew_card=Characters.sample(key)
	_portrait.texture=_crew_card
	_mount.visible=_crew_card!=null
	if record.has("item_id"):
		_detail.add_text("\n")
		var image:=Outfitter.icon_texture(record.item_id)
		if image:
			var key=preload("res://hd/portraits.gd").identity(image)
			_detail.add_image(Plates.printed(key,image),64,64)
	elif _crew_card==null and not cover_key.is_empty() and ResourceLoader.exists(cover_path) and plate==null and _category not in ["villages","discoveries"] and not record.sources.is_empty():
		_detail.add_text("\n")
		_detail.add_image(Plates.printed("catalog/"+cover_key,load(cover_path)), 192, 120)
		_detail.add_text("\n")
	var expedition_site:int=ExpeditionPlates.RECORDS.get(str(record.get("id","")),-1)
	if expedition_site>=0 and _category in ["discoveries","villages"]:
		_detail.add_text("\n")
		var plate_hd=Plates.sight(expedition_site) if Plates.Art.on else null
		if plate_hd:_detail.add_image(plate_hd,160,160)
		else:_detail.add_image(ExpeditionPlates.icon(expedition_site),96,96)
		_detail.add_text("\n")
	# original discoveries carry their own art, keyed by MD id
	if _category == "discoveries" and str(record.get("id", "")).begins_with("md_disc_"):
		var disc_id := str(record.id).trim_prefix("md_disc_")
		var art_path := "res://art/discovery_art/%s.png" % disc_id
		var icon_path := "res://art/discoveries/%s.png" % disc_id
		if ResourceLoader.exists(art_path):
			_detail.add_text("\n")
			_detail.add_image(Plates.printed("discoveries/"+disc_id,load(art_path)), 160, 160)
			_detail.add_text("\n")
		elif ResourceLoader.exists(icon_path):
			_detail.add_text("\n")
			_detail.add_image(Plates.printed("discoveries/"+disc_id,load(icon_path)), 96, 96)
			_detail.add_text("\n")
	_detail.add_text("\n%s\n\n%s" % [CatalogReader.heading(_category, record), CatalogReader.description(_category, record)])
	if record.has("name_ja"):
		_detail.add_text("\n日文名　" + record.name_ja)
	if record.has("md_base_price"):
		_detail.add_text("\n原版船体基价　%d 金币" % record.md_base_price)
	elif Shipyard.MODELS.has(record.id):
		_detail.add_text("\n船厂订造价　%d 金币" % Shipyard.MODELS[record.id].price)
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
	if not record.sources.is_empty():_detail.add_text("\n\n名录来源" if _category == "crew" else "\n\n资料来源")
	for source in record.sources:
		_detail.add_text("\n" + _catalog.source_url(source))


func _open_port() -> void:
	_port_window.open_port(_selected_record, _catalog, _market)


func _open_shipyard() -> void:
	_shipyard_window.open_yard(_selected_record, _catalog, _market)

func _lobby() -> Node:
	var branch := get_parent()
	while branch!=null and not branch.has_method("_navigate"):
		branch=branch.get_parent()
	return branch

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or is_instance_valid(_almanac) or not is_instance_valid(_items):return
	if not event is InputEventKey or not event.pressed:return
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:return
	if _categories.get_popup().visible or _port_window.visible or _shipyard_window.visible:return
	var focus:=get_viewport().gui_get_focus_owner()
	if not is_instance_valid(focus) or not is_ancestor_of(focus):return
	var lobby:=_lobby()
	if lobby and is_instance_valid(lobby.get("_port_popup")):return
	match event.keycode:
		KEY_Q,KEY_E,KEY_PAGEUP,KEY_PAGEDOWN:
			if not event.echo:pad_category(-1 if event.keycode in [KEY_Q,KEY_PAGEUP] else 1)
		KEY_LEFT,KEY_RIGHT:
			if focus not in [_items,_detail]:return
			pad_browse(Vector2.LEFT if event.keycode==KEY_LEFT else Vector2.RIGHT)
		KEY_ENTER,KEY_KP_ENTER:
			if focus not in [_items,_detail] or not _almanac_button.visible:return
			if not event.echo:_open_almanac()
		KEY_ESCAPE:
			if not lobby:return
			if not event.echo:lobby._navigate("title")
		_:return
	get_viewport().set_input_as_handled()

func _activate_record(index:int)->void:
	if _category!="ships" or index<0 or index>=_records.size():return
	if index!=_paint_row:
		_items.select(index)
		_show_item(index)
	_open_almanac()

func _open_almanac()->void:
	if not _almanac_button.visible or is_instance_valid(_almanac):return
	var canvas:=CanvasLayer.new()
	canvas.name="CatalogStudy"
	canvas.layer=110
	var study:=FleetStudy.new()
	study.embedded=true
	study.selected=_almanac_key
	var lobby:=_lobby()
	if lobby:
		_controller=lobby.get_node_or_null("VoyageGamepad")
		if _controller:
			study.pad_mode=_controller.engaged
			study.circle_accept=_controller.circle_accept
			_former_mode=_controller.process_mode
			_controller._reset()
			_controller.process_mode=Node.PROCESS_MODE_DISABLED
	_almanac=canvas
	study.dismissed.connect(_close_almanac,CONNECT_DEFERRED|CONNECT_ONE_SHOT)
	canvas.tree_exited.connect(_resume_catalog,CONNECT_ONE_SHOT)
	# Last sibling of the lobby catches F7-F9 and settings keys before the
	# display shortcuts do. Queue it if the catalogue is replaced externally.
	if lobby:
		lobby.add_child(canvas,false,Node.INTERNAL_MODE_BACK)
		var keys=lobby.get_node_or_null("VoyageKeys")
		if keys:lobby.move_child(keys,-1)
	else:
		add_child(canvas)
	canvas.add_child(study)

func _close_almanac()->void:
	if is_instance_valid(_almanac):_almanac.queue_free()

func _resume_catalog()->void:
	_almanac=null
	if is_instance_valid(_controller):
		_controller.process_mode=_former_mode
		_controller=null
	if is_inside_tree() and not is_queued_for_deletion() and is_instance_valid(_items):
		_items.grab_focus.call_deferred()

func _exit_tree()->void:
	if is_instance_valid(_almanac):
		_almanac.queue_free()
	if is_instance_valid(_controller):_controller.process_mode=_former_mode
