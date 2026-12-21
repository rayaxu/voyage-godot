class_name SeaCommandsPanel
extends Control

signal command_requested(cmd_id: String, payload: Dictionary)
signal closed()

const InteriorSkin := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const PortSkin := preload("res://port_ui/scripts/port_ui_theme.gd")
const Portraits := preload("res://character_portraits.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const World := preload("res://uw2_core/world_state.gd")
const Charts := preload("res://treasure_charts.gd")
const HUD_ART := "res://hud/assets/ui/"
const PAGES := {
	"lookout": ["瞭望周边", "icon_spyglass"],
	"survey": ["星盘测量", "icon_astrolabe"],
	"port_travel": ["入港/靠泊", "icon_pier"],
	"signal": ["信号", "icon_talk"],
	"attack": ["攻击", "icon_sail"],
	"fleets": ["舰队侦察/交涉", "icon_fleet"],
	"rations": ["水粮配给", "icon_food"],
	"formation": ["编队调配", "icon_fleet"],
	"items": ["海上道具", "icon_itemshop"],
	"crew": ["船员分工", "icon_crew"],
	"officers": ["航海士任命", "icon_logbook"],
	"rest": ["抛锚休整", "icon_anchor"],
	"close": ["返回海图", "icon_chart"],
}
const DIRECTIONS := ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
const WEATHER := {"clear": "晴朗", "calm": "无风", "fog": "浓雾", "storm": "风暴"}
const CONTACT_KINDS := {"port": "港口", "supply": "补给港", "village": "村落", "fleet": "舰队"}
const ATTITUDES := {"friendly": "友好", "neutral": "中立", "hostile": "敌对", "pirate": "海盗"}
const INTENTS := {"patrol": "巡逻", "trade": "通商", "piracy": "劫掠"}
const SUPPLIES := {"water": "淡水", "food": "粮食", "materials": "资材", "ammo": "炮弹"}
const POSTS := {
	"captain": "船长", "vice": "副官", "accountant": "会计", "surveyor": "测量士", "reserve": "待命",
}
const FLEET_ACTIONS := {
	"greet": ["打听行情", "negotiate_greet"], "trade_supply": ["请求补给", "negotiate_supply"],
	"demand_tribute": ["威慑索贡", "negotiate_tribute"], "engage_battle": ["发起海战", "negotiate_battle"],
	"withdraw": ["脱离接触", "negotiate_withdraw"],
}

var roster_actions: Dictionary[String, Callable] = {}
var _snapshot: Dictionary = {}
var _page := "lookout"
var _selected_fleet := ""
var _tiles: Dictionary[String, Button] = {}
var _sheet: PanelContainer
var _background: Control
var _background_mode: ProcessMode
var _background_focus: FocusBehaviorRecursive
var _return_focus: Control
var _heading: Label
var _voyage_line: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _receipt: Label


## lookout, survey and endurance use the sea services' result dictionaries.
## ships are live fleet rows with index (original fleet index), id, name, crew,
## watch, cargo and supplies. cargo_names maps good IDs to display names.
## items use the runtime inventory rows {id, name, quantity, summary}.
## fleets add negotiation options to lookout contacts; officers use native
## roster rows. status, flagship_id and message are optional.
## Sea actions use the runtime command IDs. Crew and officer changes use
## set_crew_watch and assign_officer for the host to dispatch.
func populate(snapshot: Dictionary) -> void:
	_snapshot = snapshot.duplicate(true)
	if is_node_ready():
		_render_page()


## Mount beside the sea control, then open over it to suspend helm input.
func open_over(background: Control, initial_page := "") -> void:
	_restore_background()
	if is_instance_valid(background) and background != self and not background.is_ancestor_of(self):
		_background = background
		_background_mode = background.process_mode
		_background_focus = background.focus_behavior_recursive
		_return_focus = get_viewport().gui_get_focus_owner()
		background.process_mode = Node.PROCESS_MODE_DISABLED
		background.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	show()
	if PAGES.has(initial_page) and initial_page != "close":
		_select_page(initial_page)
	var mission := _body.get_node_or_null("MissionFleetContact") as Button
	if is_instance_valid(mission) and _page == initial_page:
		mission.grab_focus()
	elif classic:
		var target:=_body.find_child("FleetTarget",true,false) as Button
		if is_instance_valid(target):target.grab_focus()
		else:_md_close.grab_focus()
	else:
		_tiles[_page].grab_focus()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if theme == null:
		theme = InteriorSkin.build_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_build()
	_render_page()
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			_restore_background()
	)


func _exit_tree() -> void:
	_restore_background()


func _restore_background() -> void:
	if is_instance_valid(_background):
		_background.process_mode = _background_mode
		_background.focus_behavior_recursive = _background_focus
	_background = null
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus()
	_return_focus = null


func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_select_page("close")


# PC uses the campaign's MD cross menu. Only the selected command floats over the sea.
var classic := false
const CompanyCrests=preload("res://merchant_crests.gd")
const Paper=preload("res://interior_ui/scripts/md_parchment.gd")
const OCHRE=Color("#8b2812")
var _md_close: Button

func _build_md() -> void:
	_sheet=PanelContainer.new()
	_sheet.name="MDSeaOrders"
	_sheet.add_theme_stylebox_override("panel",Paper.paper())
	add_child(_sheet)
	var stack:=_column(_sheet,5)
	var top:=_row(stack)
	var art:=_icon(load("res://art/md_interface/fight.res"),Vector2(32,32))
	art.name="Medallion"
	top.add_child(art)
	_heading=_label("",20,OCHRE)
	_heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	top.add_child(_heading)
	_md_close=_button("返回")
	_md_close.custom_minimum_size=Vector2(60,28)
	_md_close.pressed.connect(_select_page.bind("close"))
	top.add_child(_md_close)
	_voyage_line=_label("",14,InteriorSkin.COL_SEPIA)
	stack.add_child(_voyage_line)
	stack.add_child(HSeparator.new())
	_scroll=ScrollContainer.new()
	_scroll.follow_focus=true
	_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	stack.add_child(_scroll)
	_body=_column(_scroll,4)
	_body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_receipt=_label("",15,OCHRE)
	_receipt.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_receipt.max_lines_visible=2
	_receipt.custom_minimum_size.y=38
	stack.add_child(_receipt)
	resized.connect(_fit_md)
	_fit_md()

func _fit_md() -> void:
	var small:bool=_page in ["attack","signal","fleets"]
	var width:=minf(size.x-20,342 if small else 485)
	var height:=minf(size.y-86,350 if small else 424)
	_sheet.position=Vector2(size.x-width-10,roundf((size.y-height)*0.5))
	_sheet.size=Vector2(width,height)

func _md_update() -> void:
	var key: String={"attack":"fight","fleets":"fleet","signal":"talk","formation":"cargo","rest":"anchor","port_travel":"anchor","survey":"helm"}.get(_page,"sail")
	var art:=_sheet.find_child("Medallion",true,false) as TextureRect
	art.texture=load("res://art/md_interface/"+key+".res")
	_fit_md()

func _md_pick(targets: Array, index: int) -> void:
	_selected_fleet=str(targets[posmod(index,targets.size())].id)
	_render_page()
	var next:=_body.find_child("FleetTarget",true,false) as Button
	if is_instance_valid(next):next.grab_focus()

func _md_fleets(targets: Array,direct: String) -> void:
	var index:=maxi(0,targets.find_custom(func(row):return str(row.id)==_selected_fleet))
	var row:Dictionary=targets[index]
	_selected_fleet=str(row.id)
	var payload:={"fleet_id":_selected_fleet}
	var picker:=_row(_body,2)
	if targets.size()>1:
		var prev:=_button("◀")
		prev.custom_minimum_size.x=32
		prev.pressed.connect(_md_pick.bind(targets,index-1))
		picker.add_child(prev)
	var choice:=_button(str(row.get("name",row.id)))
	choice.name="FleetTarget"
	var firm:=CompanyCrests.at_sea(row)
	if CompanyCrests.texture(firm)!=null:
		choice.icon=CompanyCrests.texture(firm)
		choice.alignment=HORIZONTAL_ALIGNMENT_LEFT
		choice.add_theme_constant_override("h_separation",6)
		choice.add_theme_constant_override("icon_max_width",22)
		choice.tooltip_text=CompanyCrests.tip(firm)
	choice.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	choice.clip_text=true
	choice.pressed.connect(_md_pick.bind(targets,index+1))
	picker.add_child(choice)
	if targets.size()>1:
		var next:=_button("▶")
		next.custom_minimum_size.x=32
		next.pressed.connect(_md_pick.bind(targets,index+1))
		picker.add_child(next)
	var identity:=_row(_body)
	var captain:Dictionary=row.get("captain",{"id":row.get("commander_id",""),"name":row.get("commander_name","")})
	if str(captain.id).begins_with("md_crew_"):captain.md_record=str(captain.id).get_slice("_",2).to_int()
	var portrait:=Portraits.for_officer(captain)
	if portrait!=null:identity.add_child(_icon(portrait,Vector2(40,48)))
	var who:=_column(identity,1)
	who.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	who.add_child(_label(row.get("nation_name","国籍不明"),15,InteriorSkin.COL_SEPIA))
	who.add_child(_label(row.get("commander_name","指挥官不明"),17))
	if row.get("merchant",false):
		_body.add_child(_label("往%s　距离 %.1f 格"%[row.target_port_name,row.distance],16))
		_body.add_child(_label(row.freight,16))
		_body.add_child(HSeparator.new())
		var text:=_label(row.warning,16,OCHRE)
		text.custom_minimum_size.y=42
		text.name="MerchantConsequences"
		text.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
		text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(text)
		if row.get("rescue",false):
			if "rescue" in row.actions:_command(_body,"RescueFleet","派艇救援","merchant_rescue",payload,true)
			else:_body.add_child(_label("请靠近至 2.5 格内接应。",15))
		elif "engage_battle" in row.actions:
			_command(_body,"AttackFleet","确认接战" if row.get("living",false) else "确认攻击商船","merchant_attack",payload,true)
		elif not row.warning.contains("已交战"):_body.add_child(_label("须靠近至 2.5 格内才能接战。",15))
		return
	_body.add_child(_label("%s　%s　%d 艘"%[_direction(row.get("direction")),_distance(row),row.get("ship_count",0)],16))
	if not str(row.get("target_port_name","")).is_empty():_body.add_child(_label("往"+str(row.target_port_name),16))
	if not direct.is_empty():
		_command(_body,"SignalFleet" if direct=="greet" else "AttackFleet","发送信号" if direct=="greet" else "攻击舰队",FLEET_ACTIONS[direct][1],payload,true)
		return
	_command(_body,"InspectFleet","侦察舰队","inspect_fleet",payload)
	for action: String in row.get("actions",[]):
		if not FLEET_ACTIONS.has(action):continue
		var label: Array=FLEET_ACTIONS[action]
		_command(_body,action,label[0],label[1],payload)

func _build() -> void:
	if classic:
		_build_md()
		return
	var shade := ColorRect.new()
	shade.color = Color(InteriorSkin.COL_INK, 0.40)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 34)
	margin.add_theme_constant_override("margin_right", 34)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_sheet = PanelContainer.new()
	_sheet.name = "SeaCommandDesk"
	_sheet.theme_type_variation = "WoodFramePanel"
	margin.add_child(_sheet)

	var lining := PanelContainer.new()
	lining.add_theme_stylebox_override("panel",
		InteriorSkin.make_9slice("panel_parchment_chart", 12, 12, 12, 12, 6, 4, 6, 4))
	_sheet.add_child(lining)
	var stack := _column(lining)
	var header := _row(stack)
	var plaque := PanelContainer.new()
	plaque.theme_type_variation = "HangingPlaque"
	header.add_child(plaque)
	var title := _row(plaque)
	title.add_child(_icon(PortSkin.get_tex("icon_sail"), Vector2(24, 24)))
	var caption := _label("海上指令", 24, InteriorSkin.COL_GOLD_HI)
	caption.custom_minimum_size = Vector2(100, 35)
	title.add_child(caption)
	var log := PanelContainer.new()
	log.theme_type_variation = "InsetPanel"
	log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(log)
	_voyage_line = _label("", 15, InteriorSkin.COL_SEPIA)
	_voyage_line.name = "SeaVoyageDay"
	_voyage_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	log.add_child(_voyage_line)

	var wings := _row(stack)
	wings.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var rail := PanelContainer.new()
	rail.theme_type_variation = "InsetPanel"
	wings.add_child(rail)
	var grid := GridContainer.new()
	grid.name = "SeaCommandGrid"
	grid.columns = 3
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	rail.add_child(grid)
	for id: String in PAGES:
		var page: Array = PAGES[id]
		var tile := _button(page[0], false)
		tile.name = "Command_" + id
		tile.text = ""
		tile.accessibility_name = page[0]
		tile.tooltip_text = page[0]
		tile.custom_minimum_size = Vector2(104, 70)
		tile.pressed.connect(_select_page.bind(id))
		grid.add_child(tile)
		var face := _column(tile, 3)
		face.alignment = BoxContainer.ALIGNMENT_CENTER
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		face.add_child(_icon(_page_icon(page[1]), Vector2(29, 29)))
		var label := _label(page[0], 14)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		face.add_child(label)
		_tiles[id] = tile

	var desk := PanelContainer.new()
	desk.theme_type_variation = "LedgerPanel"
	desk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wings.add_child(desk)
	var content := _column(desk)
	_heading = _label("", 22, InteriorSkin.COL_CRIMSON)
	_heading.name = "CommandDetailTitle"
	content.add_child(_heading)
	content.add_child(HSeparator.new())
	_scroll = ScrollContainer.new()
	_scroll.name = "SeaCommandDetails"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	_scroll.follow_focus = true
	content.add_child(_scroll)
	_body = _column(_scroll)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_receipt = _label("", 14, InteriorSkin.COL_SEPIA)
	_receipt.name = "SeaCommandReceipt"
	content.add_child(_receipt)


func turn_page(step: int) -> bool:
	# A shoulder press only browses the current panel. Never dispatch
	# an order, open a separate assignment drawer or close the chart.
	var pages := PAGES.keys().filter(func(id): return id != "close" and not roster_actions.has(id))
	if _page not in pages: return false
	_select_page(pages[posmod(pages.find(_page)+step,pages.size())])
	if classic:
		var target := _body.find_child("FleetTarget",true,false) as Button
		if is_instance_valid(target) and not target.disabled: target.grab_focus()
		else: _md_close.grab_focus()
	else:
		_tiles[_page].grab_focus()
	return true


func _select_page(id: String) -> void:
	if id == "close":
		if is_visible_in_tree():
			hide()
			closed.emit()
	elif roster_actions.has(id):
		roster_actions[id].call()
	elif _page != id:
		_page = id
		_scroll.set_deferred("scroll_vertical", 0)
		_render_page()


func _render_page() -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	for id in _tiles:
		_tiles[id].theme_type_variation = "ActiveParchmentButton" if id == _page else ""
	var status: Dictionary = _snapshot.get("status", {})
	var ships: Array = _snapshot.get("ships", [])
	var ship: Dictionary = ships.front() if not ships.is_empty() else {}
	var summary := str(_snapshot.get("ship_name", ship.get("name", "舰队")))
	if status.has("days_at_sea"):
		summary += "   ·   航海 %d 天" % maxi(1, int(status.days_at_sea))
	if status.has("speed_knots") and not classic:
		summary += "   ·   %.1f 节" % status.speed_knots
	_voyage_line.text = summary
	_heading.text = PAGES[_page][0]
	if classic:_md_update()
	_receipt.text = str(_snapshot.get("message", ""))
	_receipt.visible = not _receipt.text.is_empty()
	_receipt.tooltip_text = _receipt.text
	match _page:
		"lookout": _show_lookout()
		"survey": _show_survey()
		"rations": _show_rations()
		"formation": _show_formation()
		"items": _show_items()
		"fleets": _show_fleets()
		"signal": _show_fleets("greet")
		"attack": _show_fleets("engage_battle")
		"port_travel": _show_port_travel()
		"crew": _show_crew()
		"officers": _show_officers()
		"rest": _show_rest()


func _show_lookout() -> void:
	var report: Dictionary = _snapshot.get("lookout", {})
	var contacts: Array = report.get("contacts", [])
	var tools := _row(_body)
	var count := _label("瞭望记录  ·  %d 处目标" % contacts.size(), 16, InteriorSkin.COL_SEPIA)
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(count)
	_command(tools, "LookoutRefresh", "重新瞭望", "lookout")
	_contact_row(_body, ["类型", "目标", "方位", "距离"], true)
	for contact: Dictionary in contacts:
		_contact_row(_body, [
			str(CONTACT_KINDS.get(contact.get("kind"), "目标")), str(contact.get("name", "未知目标")),
			_direction(contact.get("direction")), _distance(contact),
		],false,CompanyCrests.at_sea(contact))
	if contacts.is_empty():
		_body.add_child(_label("视野内暂无港口、村落或舰队。", 16, InteriorSkin.COL_SEPIA))


func _contact_row(parent: VBoxContainer, cells: Array[String], heading := false, firm:="") -> void:
	var well: Container
	if heading:
		well = MarginContainer.new()
		well.add_theme_constant_override("margin_left", 8)
		well.add_theme_constant_override("margin_right", 8)
		parent.add_child(well)
	else:
		well = _inset(parent)
	var row := _row(well)
	row.custom_minimum_size.y = 20 if heading else 32
	var widths := [76, 0, 70, 116]
	for index in cells.size():
		var label := _label(cells[index], 13 if heading else 16, InteriorSkin.COL_SEPIA if heading else InteriorSkin.COL_INK)
		label.custom_minimum_size.x = widths[index]
		if index == 1:
			if CompanyCrests.texture(firm)!=null:row.add_child(CompanyCrests.icon(firm))
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elif index == 3:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.tooltip_text = cells[index]
		row.add_child(label)


func _show_survey() -> void:
	var survey: Dictionary = _snapshot.get("survey", {})
	var weather: Dictionary = survey.get("forecast", {})
	var wind: Dictionary = survey.get("wind", {})
	var position: Variant = survey.get("coordinates")
	var instrument: Variant = survey.get("instrument")
	var readings := _row(_body)
	var facts := _column(readings)
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fact(facts, "测量仪器", str(instrument.get("name", "—")) if instrument is Dictionary else "未备测量仪器")
	_fact(facts, "纬度", _coordinate(position, "latitude", "北纬", "南纬"))
	_fact(facts, "经度", _coordinate(position, "longitude", "东经", "西经"))
	var wind_text := "—"
	if not wind.is_empty():
		wind_text = "%s风  ·  %d 级" % [_direction(wind.get("direction_name", wind.get("direction"))), int(wind.get("strength", 0))]
	_fact(facts, "风向风力", wind_text)
	var compass_well := _inset(readings)
	var compass := _icon(load(HUD_ART + "compass_rose_bg.png"), Vector2(146, 146))
	compass_well.add_child(compass)
	if not wind.is_empty():
		var needle := _icon(load(HUD_ART + "compass_wind_needle.png"), Vector2.ZERO)
		compass.add_child(needle)
		needle.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		needle.pivot_offset = Vector2(73, 73)
		needle.rotation_degrees = float(wind.get("direction", 0)) * 45.0
	var forecast := str(WEATHER.get(weather.get("condition"), "—"))
	if weather.has("confidence"):
		forecast += "  ·  可信度 %d%%" % int(weather.confidence)
	if weather.get("ticks_until") != null:
		forecast += "  ·  预计 %.1f 小时后" % (float(weather.ticks_until) / 2.0)
	_fact(_body, "天气预报", forecast, bool(weather.get("warning", false)))
	_command(_body, "SurveyRefresh", "重新测量", "survey")


func _show_rations() -> void:
	var endurance: Dictionary = _snapshot.get("endurance", {})
	var water: Dictionary = endurance.get("water", {})
	var food: Dictionary = endurance.get("food", {})
	var water_slider := _slider(_body, "RationWater", "淡水配给", 10, int(water.get("percent", 100)))
	var food_slider := _slider(_body, "RationFood", "粮食配给", 10, int(food.get("percent", 100)))
	var presets := _row(_body)
	for percent in [50, 75, 100]:
		var quick := _button("%d%%" % percent)
		quick.name = "Ration%d" % percent
		quick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		quick.pressed.connect(func():
			water_slider.value = percent
			food_slider.value = percent
		)
		presets.add_child(quick)
	var estimate := _column(_inset(_body), 4)
	var days := _label("", 22, InteriorSkin.COL_CRIMSON)
	days.name = "RationEndurance"
	estimate.add_child(days)
	var stocks := _label("", 15, InteriorSkin.COL_SEPIA)
	estimate.add_child(stocks)
	var update := func(_value: float):
		var water_days := _ration_days(water, water_slider.value)
		var food_days := _ration_days(food, food_slider.value)
		var limiting := mini(water_days, food_days)
		days.text = "预计续航 %d 天" % limiting if limiting >= 0 else "预计续航 —"
		stocks.text = "淡水 %s  ·  粮食 %s" % [_days_text(water_days), _days_text(food_days)]
	water_slider.value_changed.connect(update)
	food_slider.value_changed.connect(update)
	update.call(0.0)
	var apply := _button("应用配给", true)
	apply.name = "ApplyRations"
	apply.pressed.connect(func(): command_requested.emit("set_rations", {
		"water_ratio": int(water_slider.value), "food_ratio": int(food_slider.value),
	}))
	_body.add_child(apply)


func _ration_days(provision: Dictionary, percent: float) -> int:
	if provision.has("days") and is_equal_approx(float(provision.get("percent", 100)), percent):
		return int(provision.days)
	if not provision.has("stock"):
		return -1
	var daily := 0
	for ship: Dictionary in _snapshot.get("ships", []):
		var crew := int(ship.get("crew", 0))
		if crew > 0 and int(ship.get("hull", 1)) > 0:
			daily += floori(crew * percent / 100.0) + 1
	return floori(float(provision.stock) / daily) if daily > 0 else -1


func _show_formation() -> void:
	var ships := _live_ships()
	if ships.is_empty():
		_body.add_child(_label("舰队暂无可调配的船只。", 16))
		return
	var ends := _row(_body)
	var source := _ship_picker(ends, "TransferSource", "调出船只", ships)
	var target := _ship_picker(ends, "TransferDestination", "调入船只", ships)
	target.select(1 if ships.size() > 1 else 0)
	var manifest := _picker(_body, "TransferGoods", "物资或货物")
	var amount := _column(_body)
	var input := SpinBox.new()
	input.name = "TransferQuantity"
	input.custom_minimum_size = Vector2(120, 44)
	input.min_value = 1
	input.update_on_text_changed = true
	input.get_line_edit().virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	amount.add_child(_label("调配数量", 14, InteriorSkin.COL_SEPIA))
	amount.add_child(input)
	var actions := _row(_body)
	var transfer := _button("确认转移", true)
	transfer.name = "TransferCargo"
	actions.add_child(transfer)
	if roster_actions.has("sailors"):
		var sailors := _button("调配水手")
		sailors.name = "TransferSailors"
		actions.add_child(sailors)
		sailors.pressed.connect(func():
			roster_actions.sailors.call(int(_picked(source).index), int(_picked(target).index))
		)
	var discard := _button("抛货")
	discard.name = "JettisonCargo"
	actions.add_child(discard)
	var update := func(_index: int):
		var stock := _picked(manifest)
		var available := int(stock.get("quantity", 0))
		input.set_editable(available > 0)
		input.max_value = maxi(1, available)
		input.get_line_edit().tooltip_text = "当前可用 %d %s" % [available, stock.get("unit", "")]
		transfer.disabled = available == 0 or source.selected == target.selected
		discard.disabled = available == 0 or stock.get("kind") != "cargo"
	var load_source := func(_index: int):
		manifest.clear()
		var ship := _picked(source)
		var names: Dictionary = _snapshot.get("cargo_names", {})
		for good: Variant in ship.get("cargo", {}):
			var qty := int(ship.cargo[good])
			if qty > 0:
				var good_id := int(good)
				var usual := str(Catalog.cargo_names[good_id]) if good_id in range(Catalog.cargo_names.size()) else "货物 %s" % good
				var good_name := str(names.get(good_id, names.get(str(good_id), usual)))
				_add_option(manifest, "%s  ·  %d 箱" % [good_name, qty],
					{"kind": "cargo", "key": str(good), "quantity": qty, "unit": "箱"})
		for kind: String in SUPPLIES:
			var scale := World.SUPPLY_SCALE if kind in ["materials", "ammo"] else 1
			@warning_ignore("integer_division")
			var qty := int(ship.get("supplies", {}).get(kind, 0)) / scale
			if qty > 0:
				var unit := "桶" if scale > 1 else "份"
				_add_option(manifest, "%s  ·  %d %s" % [SUPPLIES[kind], qty, unit],
					{"kind": "supplies", "key": kind, "quantity": qty, "unit": unit, "scale": scale})
		manifest.disabled = manifest.item_count == 0
		if not manifest.disabled:
			manifest.select(0)
		input.set_value_no_signal(1)
		update.call(0)
	source.item_selected.connect(load_source)
	target.item_selected.connect(update)
	manifest.item_selected.connect(update)
	load_source.call(0)
	transfer.pressed.connect(func():
		if not transfer.disabled:
			var stock := _picked(manifest)
			command_requested.emit("transfer", {
				"from_idx": int(_picked(source).index), "to_idx": int(_picked(target).index),
				stock.kind: {stock.key: int(input.value) * int(stock.get("scale", 1))},
			})
	)
	discard.pressed.connect(func():
		if not discard.disabled:
			command_requested.emit("jettison", {
				"ship_idx": int(_picked(source).index), "good_id": int(_picked(manifest).key),
				"quantity": int(input.value),
			})
	)


func _show_items() -> void:
	var chart: Dictionary = _snapshot.get("chart", {})
	if not chart.is_empty():
		var page := _column(_inset(_body))
		page.add_child(_label(chart.name, 17))
		page.add_child(Charts.picture(Vector2i(chart.position[0], chart.position[1])))
	var items: Array = _snapshot.get("items", [])
	for item: Dictionary in items:
		var row := _row(_inset(_body))
		var details := _column(row, 2)
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var quantity := maxi(0, int(item.get("quantity", item.get("count", 1))))
		var item_name := str(item.get("name", "道具"))
		details.add_child(_label("%s  ×%d" % [item_name, quantity], 17))
		var description := str(item.get("summary", item.get("description", "")))
		if not description.is_empty():
			var info := _label(description, 13, InteriorSkin.COL_SEPIA)
			info.tooltip_text = description
			details.add_child(info)
		var use := _command(row, "UseItem_" + str(item.id), "使用", "use_sea_item", {"item": item.id})
		use.accessibility_name = "使用" + item_name
		use.disabled = quantity == 0 or not bool(item.get("usable", true))
	if items.is_empty():
		_body.add_child(_label("暂无可使用的海上道具。", 16))


func _show_port_travel() -> void:
	var destinations: Array = _snapshot.get("destinations", [])
	if destinations.is_empty():
		_body.add_child(_label("附近没有可停靠的港口或村落。", 16))
	for destination: Dictionary in destinations:
		var village: bool = destination.kind == "village"
		_command(_body, "TravelDestination%d" % destination.id,
			("登陆 %s" if village else "停靠 %s") % destination.name, "port_travel", destination, true)


func _show_fleets(direct_action := "") -> void:
	var mission: Dictionary = _snapshot.get("mission_contact", {})
	var mission_available: bool = mission.get("action") == _page
	if mission_available:
		_command(_body, "MissionFleetContact", ("向%s发信号" if _page == "signal" else "攻击%s") % mission.name,
			"mission_contact", {}, true)
	var lookout: Dictionary = _snapshot.get("lookout", {})
	var fleets: Dictionary[String, Dictionary] = {}
	for sighting: Dictionary in lookout.get("contacts", []):
		if sighting.get("kind") == "fleet":
			fleets[str(sighting.id)] = sighting
	for option: Dictionary in _snapshot.get("fleets", []):
		var id := str(option.get("fleet_id", option.get("id", "")))
		var contact: Dictionary = option.get("contact", {})
		var detail := option.merged(contact, true)
		fleets[id] = fleets.get(id, {"id": id}).merged(detail, true)
	var targets := fleets.values()
	if not direct_action.is_empty():
		targets = targets.filter(func(fleet: Dictionary) -> bool: return direct_action in fleet.get("actions", []) or (direct_action=="greet" and "rescue" in fleet.get("actions",[])))
	if targets.is_empty():
		if not mission_available:
			var message := "瞭望范围内暂无可侦察的舰队。"
			if _page == "signal":
				message = "附近没有可联络的舰队。"
			elif _page == "attack":
				message = "附近没有可接战的舰队。"
			_body.add_child(_label(message, 16))
		return
	if classic:
		_md_fleets(targets,direct_action)
		return
	var selector_row := _row(_body)
	var picker := _picker(selector_row, "FleetTarget", "附近舰队")
	var selected := 0
	for fleet: Dictionary in targets:
		if str(fleet.id) == _selected_fleet:
			selected = picker.item_count
		_add_option(picker, str(fleet.get("name", fleet.id)), fleet)
		var id:=CompanyCrests.at_sea(fleet)
		if CompanyCrests.texture(id)!=null:
			picker.set_item_icon(picker.item_count-1,CompanyCrests.texture(id))
			picker.get_popup().set_item_tooltip(picker.item_count-1,CompanyCrests.tip(id))
	picker.select(selected)
	var contact := _picked(picker)
	_selected_fleet = str(contact.id)
	picker.item_selected.connect(func(_index: int):
		_selected_fleet = str(_picked(picker).id)
		_render_page()
	)
	var payload := {"fleet_id": _selected_fleet}
	var scout := _command(selector_row, "InspectFleet", "侦察舰队", "inspect_fleet", payload)
	scout.size_flags_vertical = Control.SIZE_SHRINK_END
	scout.visible = not contact.get("merchant",false)
	var profile := _column(_inset(_body), 5)
	var identity := _row(profile)
	if contact.has("commander_id"):
		var commander := {"id": contact.commander_id, "name": contact.get("commander_name", "")}
		if str(commander.id).begins_with("md_crew_"):
			commander.md_record = str(commander.id).get_slice("_", 2).to_int()
		var portrait := Portraits.for_officer(commander)
		if portrait != null:
			identity.add_child(_icon(portrait, Vector2(Portraits.SIZE)))
	var person := _column(identity, 1)
	person.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var company:=CompanyCrests.at_sea(contact)
	var company_line:=_row(person,4)
	if CompanyCrests.texture(company)!=null:company_line.add_child(CompanyCrests.icon(company))
	company_line.add_child(_label(str(contact.get("name", "舰队")), 19))
	person.add_child(_label("%s  ·  %s" % [contact.get("nation_name", "国籍不明"), contact.get("commander_name", "指挥官不明")],
		15, InteriorSkin.COL_SEPIA))
	if contact.get("merchant",false):
		_fact(profile,"航向","%s · 距离 %.1f 格"%[contact.target_port_name,contact.distance])
		_fact(profile,"货单",contact.freight)
		_fact(profile,"后果",contact.warning)
		if contact.get("rescue",false):
			if "rescue" in contact.actions:_command(_body,"RescueFleet","派艇救援","merchant_rescue",payload,true)
			else:_body.add_child(_label("请靠近至 2.5 格内接应。",15))
		elif "engage_battle" in contact.actions:
			_command(_body,"AttackFleet","确认接战" if contact.get("living",false) else "确认攻击商船","merchant_attack",payload,true)
		else: _body.add_child(_label("须在 2.5 格内接战，每航次仅一次。",14,InteriorSkin.COL_SEPIA))
		return
	_fact(profile, "方位距离", "%s  ·  %s" % [_direction(contact.get("direction")), _distance(contact)])
	var attitude := str(ATTITUDES.get(contact.get("attitude"), "待侦察"))
	var intent := str(INTENTS.get(contact.get("intent"), "行动不明"))
	_fact(profile, "舰队动向", "%d 艘  ·  %s  ·  %s" % [int(contact.get("ship_count", 0)), attitude, intent])
	if not str(contact.get("target_port_name", "")).is_empty():
		_fact(profile, "航向港口", str(contact.target_port_name))
	if not direct_action.is_empty():
		var caption := "发送信号" if direct_action == "greet" else "攻击舰队"
		_command(_body, "SignalFleet" if direct_action == "greet" else "AttackFleet", caption,
			FLEET_ACTIONS[direct_action][1], payload, true)
		return
	var actions: Array = contact.get("actions", [])
	var diplomacy := _row(_body)
	diplomacy.name = "FleetNegotiation"
	for action: String in FLEET_ACTIONS:
		var entry: Array = FLEET_ACTIONS[action]
		var button := _command(diplomacy, action, entry[0], entry[1], payload, action == "engage_battle")
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.disabled = action not in actions
	if actions.is_empty():
		_body.add_child(_label("接近舰队后方可交涉。", 14, InteriorSkin.COL_SEPIA))


func _show_crew() -> void:
	var ships := _live_ships()
	if ships.is_empty():
		_body.add_child(_label("舰队暂无可分配的船员。", 16))
		return
	var ship := _ship_picker(_body, "WatchShip", "选择船只", ships)
	var counts := _label("", 16, InteriorSkin.COL_SEPIA)
	_body.add_child(counts)
	var navigation := _slider(_body, "WatchNavigation", "航行", 0, 50)
	var lookout := _slider(_body, "WatchLookout", "瞭望", 0, 25)
	var battle := _label("", 16)
	battle.name = "WatchBattle"
	_body.add_child(battle)
	var refresh := func():
		var sailors := int(_picked(ship).get("crew", 0))
		counts.text = "在船水手 %d 人" % sailors
		battle.text = "战斗分工 %d%%" % (100 - int(navigation.value) - int(lookout.value))
	navigation.value_changed.connect(func(_value: float):
		lookout.value = minf(lookout.value, 100 - navigation.value)
		refresh.call()
	)
	lookout.value_changed.connect(func(_value: float):
		navigation.value = minf(navigation.value, 100 - lookout.value)
		refresh.call()
	)
	var load_watch := func(_index: int):
		var watch: Array = _picked(ship).get("watch", [50, 25, 25])
		navigation.set_value_no_signal(clampi(int(watch[0]), 0, 100))
		lookout.set_value_no_signal(clampi(int(watch[1]), 0, 100 - int(navigation.value)))
		navigation.value_changed.emit(navigation.value)
		lookout.value_changed.emit(lookout.value)
	ship.item_selected.connect(load_watch)
	load_watch.call(0)
	var apply := _button("确认分工", true)
	apply.name = "ApplyCrewWatch"
	apply.pressed.connect(func(): command_requested.emit("set_crew_watch", {
		"ship_id": str(_picked(ship).id), "navigation": int(navigation.value),
		"lookout": int(lookout.value), "battle": 100 - int(navigation.value) - int(lookout.value),
	}))
	_body.add_child(apply)


func _show_officers() -> void:
	var roster: Variant = _snapshot.get("officers", [])
	var people: Array = roster.values() if roster is Dictionary else roster
	var available := people.filter(func(person: Dictionary) -> bool:
		return person.get("role", "reserve") in POSTS
	)
	var ships := _live_ships()
	if available.is_empty() or ships.is_empty():
		_body.add_child(_label("暂无可任命的航海士。", 16))
		return
	var selectors := _row(_body)
	var officer := _picker(selectors, "OfficerSelect", "航海士")
	for person: Dictionary in available:
		_add_option(officer, str(person.get("name", person.id)), person)
	var ship := _ship_picker(selectors, "OfficerShip", "任命船只", ships)
	var roles := _picker(_body, "OfficerRole", "职务")
	var card := _row(_inset(_body))
	var portrait := _icon(null, Vector2(Portraits.SIZE))
	card.add_child(portrait)
	var post := _label("", 17)
	post.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(post)
	var update_officer := func(_index: int):
		var person := _picked(officer)
		portrait.texture = Portraits.for_officer(person)
		var role := str(POSTS.get(person.get("role", "reserve"), "待命"))
		post.text = "%s  ·  现任%s" % [person.get("name", ""), role]
	var update_roles := func(_index: int):
		roles.clear()
		var flagship := str(_snapshot.get("flagship_id", ships[0].id))
		for role: String in POSTS:
			if role != "captain" or _picked(ship).id != flagship:
				_add_option(roles, POSTS[role], {"role": role})
		roles.select(0)
	officer.item_selected.connect(update_officer)
	ship.item_selected.connect(update_roles)
	update_officer.call(0)
	update_roles.call(0)
	var apply := _button("确认任命", true)
	apply.name = "ApplyOfficerPost"
	apply.pressed.connect(func(): command_requested.emit("assign_officer", {
		"officer_id": str(_picked(officer).id), "ship_id": str(_picked(ship).id),
		"role": str(_picked(roles).role),
	}))
	_body.add_child(apply)


func _show_rest() -> void:
	var endurance: Dictionary = _snapshot.get("endurance", {})
	if endurance.has("days"):
		_fact(_body, "当前补给", "可维持 %d 天" % int(endurance.days))
	var periods := _picker(_body, "RestDuration", "休整时长")
	for hours in [1, 3, 6, 12]:
		_add_option(periods, "%d 小时" % hours, {"ticks": hours * 2})
	var anchor := _button("确认抛锚", true)
	anchor.name = "ApplyAnchorRest"
	anchor.pressed.connect(func(): command_requested.emit("anchor_rest", {"ticks": _picked(periods).ticks}))
	_body.add_child(anchor)


func _live_ships() -> Array[Dictionary]:
	var ships: Array[Dictionary] = []
	var source: Array = _snapshot.get("ships", [])
	for index in source.size():
		var ship: Dictionary = source[index]
		if int(ship.get("hull", 1)) > 0:
			ships.append(ship.merged({"index": index}))
	return ships


func _ship_picker(parent: Container, node_name: String, title: String, ships: Array[Dictionary]) -> OptionButton:
	var picker := _picker(parent, node_name, title)
	for ship in ships:
		_add_option(picker, str(ship.get("name", "未命名船只")), ship)
	return picker


func _picker(parent: Container, node_name: String, title: String) -> OptionButton:
	var group := _column(parent, 3)
	group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	group.add_child(_label(title, 14, InteriorSkin.COL_SEPIA))
	var picker := OptionButton.new()
	picker.name = node_name
	picker.custom_minimum_size.y = 44
	picker.clip_text = true
	picker.fit_to_longest_item = false
	picker.accessibility_name = title
	picker.add_theme_font_size_override("font_size", 16)
	_ink(picker, InteriorSkin.COL_INK)
	group.add_child(picker)
	return picker


func _add_option(picker: OptionButton, caption: String, data: Dictionary) -> void:
	picker.add_item(caption)
	picker.set_item_metadata(picker.item_count - 1, data)


func _picked(picker: OptionButton) -> Dictionary:
	return picker.get_selected_metadata() if picker.selected >= 0 else {}


func _slider(parent: Container, node_name: String, title: String, minimum: int, initial: int) -> HSlider:
	var row := _row(_inset(parent))
	var caption := _label(title, 16)
	caption.custom_minimum_size.x = 78
	row.add_child(caption)
	var slider := HSlider.new()
	slider.name = node_name
	slider.accessibility_name = title
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(100, 40)
	slider.min_value = minimum
	slider.max_value = 100
	slider.step = 1
	slider.value = initial
	var track := StyleBoxFlat.new()
	track.bg_color = InteriorSkin.COL_BRONZE
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	slider.add_theme_stylebox_override("slider", track)
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = InteriorSkin.COL_BRASS
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	for state in ["grabber", "grabber_highlight", "grabber_disabled"]:
		slider.add_theme_icon_override(state, InteriorSkin.get_tex("scroll_grabber_brass"))
	row.add_child(slider)
	var value := _label("%d%%" % int(slider.value), 16)
	value.custom_minimum_size.x = 56
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	slider.value_changed.connect(func(percent: float): value.text = "%d%%" % int(percent))
	return slider


func _fact(parent: Container, caption: String, data: String, warning := false) -> void:
	var row := _row(_inset(parent))
	var heading := _label(caption, 14, InteriorSkin.COL_SEPIA)
	heading.custom_minimum_size.x = 78
	row.add_child(heading)
	var value := _label(data, 16, InteriorSkin.COL_CRIMSON if warning else InteriorSkin.COL_INK)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.tooltip_text = data
	row.add_child(value)


func _distance(contact: Dictionary) -> String:
	if contact.get("merchant",false):return "%.1f 格"%contact.distance
	return "%.1f 海里" % float(contact.distance_nm) if contact.has("distance_nm") else "—"


func _direction(value: Variant) -> String:
	if value is int or value is float:
		var index := int(value)
		return DIRECTIONS[index] if index in range(DIRECTIONS.size()) else "—"
	return str(value) if value != null else "—"


func _coordinate(position: Variant, axis: String, positive: String, negative: String) -> String:
	if not position is Dictionary or not position.has(axis):
		return "—"
	var degrees := float(position[axis])
	var hemisphere := str(position.get(axis + "_hemisphere", ""))
	var sign := negative if degrees < 0 or hemisphere in ["S", "W"] else positive
	return "%s %s°" % [sign, str(absf(degrees))]


func _days_text(days: int) -> String:
	return "%d 天" % days if days >= 0 else "—"


func _command(parent: Container, node_name: String, caption: String, id: String, payload := {}, primary := false) -> Button:
	var button := _button(caption, primary)
	button.name = node_name
	button.pressed.connect(func():
		if not button.disabled:
			command_requested.emit(id, payload.duplicate(true))
	)
	parent.add_child(button)
	return button


func _button(caption: String, primary := false) -> Button:
	var button := Button.new()
	button.text = caption
	if classic:
		button.custom_minimum_size=Vector2(80,32)
		button.add_theme_font_size_override("font_size",18)
		for state in ["normal","focus","hover","pressed","disabled"]:
			button.add_theme_stylebox_override(state,StyleBoxEmpty.new() if state in ["normal","disabled"] else Paper.selection())
		_ink(button,Color("#ffefbf"))
		button.add_theme_color_override("font_color",OCHRE if primary else Color("#352314"))
		return button
	button.custom_minimum_size = Vector2(96, 44)
	button.add_theme_font_size_override("font_size", 16)
	button.theme_type_variation = "CrimsonButton" if primary else ""
	_ink(button, InteriorSkin.COL_PAPER_HI if primary else InteriorSkin.COL_INK)
	return button


func _ink(button: Button, ink: Color) -> void:
	for color in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(color, ink)
	button.add_theme_color_override("font_disabled_color", InteriorSkin.COL_INK)


func _inset(parent: Container) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "InsetPanel"
	parent.add_child(panel)
	return panel


func _row(parent: Container, gap := 8) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	parent.add_child(row)
	return row


func _column(parent: Control, gap := 8) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", gap)
	parent.add_child(column)
	return column


func _label(caption: String, font_size: int, ink := InteriorSkin.COL_INK) -> Label:
	var label := Label.new()
	label.text = caption
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", ink)
	return label


func _icon(texture: Texture2D, minimum: Vector2) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = minimum
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _page_icon(key: String) -> Texture2D:
	if key in ["icon_spyglass", "icon_astrolabe", "icon_anchor"]:
		return load(HUD_ART + key + ".png")
	return PortSkin.get_tex(key)
