extends Control

const Profiles = preload("res://captain_profiles.gd")
const Portraits := preload("res://character_portraits.gd")
const FINDING_ICONS := preload("res://art/village_findings.png")
const Opening = preload("res://joao_opening.gd")
const Sea = preload("res://lisbon_sea.gd")
const HudBridge = preload("res://hud_bridge.gd")
const PortUIScene = preload("res://port_ui/scenes/port_ui.tscn")
const PortUIBridge = preload("res://port_ui_bridge.gd")
const PortDockScene = preload("res://port_dock.gd")
const Interior = preload("res://interior_ui/scripts/interior_view.gd")
const InteriorTheme = preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Stage = preload("res://rpg_stage/rpg_stage.gd")
const Choreography = preload("res://rpg_stage/opening_choreography.gd")
const MDReplay := preload("res://rpg_stage/md_replay.gd")
const MarketPanel = preload("res://interior_ui/scripts/market_panel.gd")
const GamblePanel := preload("res://interior_ui/scripts/tavern_gamble_panel.gd")
const SeaPanel := preload("res://interior_ui/scripts/sea_commands_panel.gd")
const SeaVoyage := preload("res://uw2_core/sea/sea_voyage.gd")
const RuntimeBridge := preload("res://uw2_core/runtime_bridge.gd")
const NegotiatedBattle := preload("res://negotiated_battle_view.gd")
const CrewPanel = preload("res://interior_ui/scripts/crew_allocation_panel.gd")
const OfficerPanel = preload("res://interior_ui/scripts/officer_assignment_panel.gd")
const ShipyardPanel = preload("res://interior_ui/scripts/shipyard_menu_panel.gd")
const EquipmentPanel = preload("res://interior_ui/scripts/equipment_drawer.gd")
const PortLayout = preload("res://port_ui/scripts/responsive_layout.gd")
const PortTheme = preload("res://port_ui/scripts/port_ui_theme.gd")
const StoryPlayer = preload("res://story_player.gd")
const Street = preload("res://lisbon_street.gd")
const Slots = preload("res://opening_slots.gd")
const CatalogScene = preload("res://catalog.tscn")
const SCALE4X = preload("res://opening_scale4x.gdshader")
const CRT = preload("res://opening_crt.gdshader")
const Music := preload("res://voyage_music.gd")
const PREFERENCES_PATH := "user://preferences.cfg"
const COMMAND_TILE_GAP := 8
const CAPTAIN_NAME_LIMIT := 24
const CAPTAIN_NAME_META := &"voyage_captain_name"
const CAPTIONS := {
	"summons": "法雷尔宅邸外", "street": "里斯本街区", "manor": "法雷尔宅邸",
	"home": "法雷尔宅邸", "inn_intro": "红鲸亭", "inn": "红鲸亭",
	"shop": "里斯本道具店", "market": "里斯本交易所", "guild": "里斯本公会",
	"yard": "里斯本造船厂", "church": "里斯本教堂", "pier": "里斯本出港所",
}
const PLATES := {
	"summons": "street", "street": "street", "manor": "residence", "home": "residence",
	"inn_intro": "tavern", "inn": "tavern", "shop": "outfitter", "market": "market", "guild": "guild",
	"yard": "yard", "church": "church", "pier": "pier",
}
const PROPRIETOR_GREETINGS := {
	"market": "船长，今日的货价都在账簿上。您要进货，还是卖货？",
	"tavern": "客官，请坐。来杯葡萄酒，还是寻几位跑过远洋的水手？",
	"shipyard": "船长，您是来挑新船，还是给旧船补一补帆缆？",
	"pier": "船长，出港前请报上船名。淡水和干粮都能在这儿补齐。",
	"bank": "请报上尊名，我好翻开账簿。今日是存金，还是支取？",
	"guild": "船长，请进。您要打听港口的消息，还是来领公会的差事？",
	"outfitter": "客官，请看柜上。罗盘、刀剑和远航用具一应俱全。",
	"church": "愿主护佑您的航程。若要祈祷，请在祭坛前稍候。",
	"fortune": "把手放在桌上，且让烛火照一照您的航路。",
	"inn": "客官，楼上还有一间空房。您打算歇到几时？",
	"palace": "请在此稍候，我这便入内通禀。",
	"home": "贵客请进，我这就请主人出来。",
}

class CRTMask extends ColorRect:
	@onready var _back_buffer := BackBufferCopy.new()

	func _ready() -> void:
		_back_buffer.copy_mode = BackBufferCopy.COPY_MODE_RECT
		_back_buffer.show_behind_parent = true
		add_child(_back_buffer)
		set_notify_transform(true)
		resized.connect(_sync_back_buffer)
		visibility_changed.connect(_sync_back_buffer)
		get_viewport().size_changed.connect(_sync_back_buffer)
		_sync_back_buffer()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready():
			_sync_back_buffer()

	func _sync_back_buffer() -> void:
		if not is_inside_tree() or not is_visible_in_tree():
			return
		# GL Compatibility 4.5.2 reads the copy rect in render target pixels.
		var to_target := get_viewport_transform() * get_global_transform()
		_back_buffer.rect = (to_target * Rect2(Vector2.ZERO, size)).grow(2.0)


class VoyageMarketLedger extends MarketPanel:
	var model: Opening
	var sale_preview: Dictionary

	func _rebuild_page() -> void:
		super._rebuild_page()
		# Rates can move between shiploads and the purse has a credit cap.
		_sale_units = int(sale_preview.get("total_boxes", 0))
		_sell_all.disabled = _sale_units == 0
		if model.market_trade_blocked:
			_sell_all.text = "掌柜本趟谢绝买卖"
		else:
			_sell_all.text = "当前船舱无待售货物" if _sale_units == 0 else \
				"一键全部卖出（共 %d 箱 · 预计入账 %s）" % [_sale_units, _gold(int(sale_preview.total_gold))]

	func _maximum_quantity() -> int:
		if _page == Page.OVERVIEW:
			return 0
		var good: Dictionary = _goods.get(_selected[_page], {})
		return int(good.get("buy_limit" if _page == Page.BUY else "sell_limit", 0))

	func _set_quantity(value: int, sync_entry := true) -> void:
		super._set_quantity(value, sync_entry)
		var amount := _amounts[_page]
		if amount <= 0:
			return
		var buying := _page == Page.BUY
		var quote := model.trade_quote(_selected[_page], buying, amount)
		if int(quote.units) == amount:
			_confirm.text = "%s %d 箱（%s）" % [
				"确认买入" if buying else "确认卖出", amount, _gold(absi(int(quote.cash_after) - model.balance))]


var game: Opening
var sea: Sea
var hud: SailingHUD
var hud_bridge: HudBridge
var port_ui: PortUI
var _facility_dock: Control
var _interior: Interior
var _live_stage: Stage
var _live_room_key: Array = []
var _story_beats: Array[String] = []
var _story_beat_target := -1
var _story_revision := 0
var _story_pending_revision := -1
var _story_finish_action := Callable()
var _facility_arrived := false
var _facility_npc_id := ""
var _pending_town_scene := ""
var _completed_replays: Dictionary = {}
var _town_dialogue: PanelContainer
var _town_portrait: TextureRect
var _town_speaker: Label
var _town_text: Label
var _town_next: Button
var _market_panel: VoyageMarketLedger
var _runtime_bridge := RuntimeBridge.new()
var _tavern_gamble_panel: GamblePanel
var _sea_commands_panel: SeaPanel
var _negotiated_battle: NegotiatedBattle
var _negotiated_settlement: RuntimeBridge.World
var _negotiated_receipt: Dictionary = {}
var _shipyard_panel: ShipyardPanel
var _facility_greeting: Dictionary = {}
var _facility_greeting_key: Array = []
var _port_popup: Control
var _popup_background: Control
var _popup_focus: Control
var _popup_back := Callable()
var _street_equipment: EquipmentPanel
var _command_triggers: HBoxContainer
var _speed_button: Button
var _command_menu_button: Button
var _command_overlay: Control
var _command_grid: GridContainer
var _outer_margin: MarginContainer
var _background: ColorRect
var _menu_desk: TextureRect
var _opening_theme: Theme
## 换页时盖一层墨色快速淡出，遮住硬切；不吃输入。
var _fade: ColorRect
var _fade_location := ""
var street_cell := Street.MANOR
var _street_facing := "up"
var slots := Slots.new()
var music := Music.new()
var _inn_sleep_layer: CanvasLayer
var page := "title"
var crt := true
var fast_speed := false
var show_dpad := false
var notice := ""
var _column: VBoxContainer
var _header: HBoxContainer
var _body: Control
var _status: Label
var _hd_material := ShaderMaterial.new()
var _mode: Button
var _sea_dialogue: Control
var _village_panel: PanelContainer
var _sailing_status: Label
var _sea_chart_button: Button
var _sea_watch_button: Button
var _sea_shore_button: Button
var _epilogue: Control
var _ending_seek := 0.0
var _sea_save_tick := 0.0
var _last_sea_checkpoint: Dictionary = {}
var _last_sea_clock := -1
var _last_departure: Dictionary = {}


func _ready() -> void:
	set_speed_multiplier(1.0)
	get_tree().quit_on_go_back = false
	if "--check" in OS.get_cmdline_user_args():
		add_child(CatalogScene.instantiate())
		return
	add_child(music)
	var prefs := ConfigFile.new()
	if FileAccess.file_exists("user://display.cfg") and prefs.load("user://display.cfg") == OK:
		crt = prefs.get_value("display", "crt", crt) == true
		music.set_muted(prefs.get_value("audio","muted",false)==true)
	var controls := ConfigFile.new()
	if controls.load(PREFERENCES_PATH) == OK:
		show_dpad = controls.get_value("controls", "show_dpad", false) == true
	_background = ColorRect.new()
	_background.color = InteriorTheme.COL_PAPER_LT
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)
	_menu_desk = _menu_texture(InteriorTheme.get_tex("bg_walnut_desk"))
	_menu_desk.name = "OpeningWalnutDesk"
	_menu_desk.stretch_mode = TextureRect.STRETCH_TILE
	_menu_desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_menu_desk)
	_opening_theme = InteriorTheme.build_theme()
	_opening_theme.set_color("font_disabled_color", "Button", InteriorTheme.COL_SEPIA)
	_set_button_state_colors(_opening_theme)
	_outer_margin = MarginContainer.new()
	_outer_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_outer_margin)
	get_viewport().size_changed.connect(_apply_outer_safe_area)
	_column = VBoxContainer.new()
	_column.theme = _opening_theme
	_column.add_theme_constant_override("separation", 8)
	_outer_margin.add_child(_column)
	_make_fade()
	_render()


func _apply_outer_safe_area() -> void:
	var layout := PortLayout.compute(get_viewport_rect().size)
	var padding := 0 if _is_opening_menu() and layout.is_touch_profile else 16
	_outer_margin.add_theme_constant_override("margin_left", maxi(padding, ceili(layout.safe_left)))
	_outer_margin.add_theme_constant_override("margin_right", maxi(padding, ceili(layout.safe_right)))
	_outer_margin.add_theme_constant_override("margin_top", maxi(padding, ceili(layout.safe_top)))
	_outer_margin.add_theme_constant_override("margin_bottom", maxi(padding, ceili(layout.safe_bottom)))
	_apply_command_layout(layout)
	_refresh_sailing_layout()


func _make_fade() -> void:
	_fade = ColorRect.new()
	_fade.color = InteriorTheme.COL_INK
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.modulate.a = 0.0
	add_child(_fade)
	# 先入树再套锚点，否则按 0 尺寸算偏移，会变成一条看不见的零宽矩形。
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## 换页（进出设施、回城内）时闪一层墨色，0.18 秒淡出，替代硬切。
func _flash_transition() -> void:
	if _fade == null:
		return
	_fade.modulate.a = 0.85
	var tween := create_tween()
	tween.tween_property(_fade, "modulate:a", 0.0, 0.18)


func _retire_page(control: Control) -> void:
	# Viewport input dispatch may still be iterating these Controls this frame.
	control.process_mode = Node.PROCESS_MODE_DISABLED
	control.hide()
	control.name = "RetiredPage%d" % control.get_instance_id()
	control.queue_free()


func _clear(container: Control) -> void:
	for child: Control in container.get_children():
		if not child.is_queued_for_deletion():
			_retire_page(child)


func _label(parent: Control, value: String, size_px: int, tint := InteriorTheme.COL_INK) -> Label:
	var label := Label.new()
	if is_instance_valid(_interior) and _interior.is_ancestor_of(parent):
		size_px = mini(size_px, 15)
	label.text = value
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label


func _button(parent: Control, value: String, callback: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = value
	var popup := is_instance_valid(_port_popup) and _port_popup.is_ancestor_of(parent)
	if popup or (is_instance_valid(_interior) and _interior.is_ancestor_of(parent)):
		button.custom_minimum_size.y = 42 if popup else (40 if _interior._is_touch else 32)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		button.theme = _opening_theme
		button.custom_minimum_size.y = 43
		button.add_theme_font_size_override("font_size", 16)
	if primary:
		button.theme_type_variation = "CrimsonButton"
	if callback.is_valid():
		button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _add_quantity_action(row: HBoxContainer, amount: SpinBox, width: int, label: String,
		callback: Callable, primary := false) -> Button:
	row.add_child(amount)
	var button := _button(row, label, callback, primary)
	var height := maxf(36.0, button.custom_minimum_size.y)
	amount.custom_minimum_size = Vector2(width, height)
	amount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	button.custom_minimum_size = Vector2(120, height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return button


func _render() -> void:
	var menu := _is_opening_menu()
	if not _is_facility():
		_facility_greeting_key.clear()
		_facility_greeting.clear()
	# 地点变了才闪一下，同页内刷新（买卖、翻页）不打断视线。
	var location := game.location if game != null else ""
	if not is_instance_valid(_inn_sleep_layer) and not _fade_location.is_empty() and location != _fade_location:
		_flash_transition()
	_fade_location = location
	_close_tavern_gamble()
	_close_sea_commands()
	_close_negotiated_battle()
	_close_port_popup()
	if is_instance_valid(_epilogue):_ending_seek=_epilogue.seconds
	_epilogue=null
	music.set_context(page,game)
	if is_instance_valid(_inn_sleep_layer):
		music.stream_paused = true
	if _refresh_room_dialogue():
		return
	sea = null
	_village_panel = null
	_sea_dialogue = null
	_sailing_status = null
	_sea_chart_button = null
	_sea_watch_button = null
	_sea_shore_button = null
	_sea_save_tick = 0.0
	_last_sea_checkpoint = {}
	_last_sea_clock = -1
	_remove_interior()
	_market_panel = null
	_shipyard_panel = null
	_town_dialogue = null
	_facility_dock = null
	_command_triggers = null
	_speed_button = null
	_command_menu_button = null
	if is_instance_valid(port_ui) and _column.is_ancestor_of(port_ui):
		port_ui = null
	_clear(_column)
	_apply_outer_safe_area()
	if menu:
		_render_opening_menu()
	else:
		_render_game_page()
	if is_instance_valid(_live_stage) and (not is_instance_valid(_interior) or not _interior.is_ancestor_of(_live_stage)):
		_live_stage.queue_free()
		_live_stage = null
		_live_room_key.clear()
	_mount_notice()
	if _interior != null and not notice.is_empty():
		_message(notice)
	_update_display()


func _mount_notice() -> void:
	var parent: Control = _column
	if page == "play":
		parent = Control.new()
		parent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body.add_child(parent)
	_status = _label(parent, notice, 16, InteriorTheme.COL_PAPER_HI)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.visible = not notice.is_empty()
	if page == "play":
		_status.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		_status.anchor_left = 0.25
		_status.anchor_right = 0.75
		_status.offset_top = -54
		_status.offset_bottom = -8
		_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_status.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_status.add_theme_color_override("font_outline_color", InteriorTheme.COL_INK)
		_status.add_theme_constant_override("outline_size", 4)


func _is_opening_menu() -> bool:
	return page == "title" or page == "select"


func _render_opening_menu() -> void:
	var ribbon := PanelContainer.new()
	ribbon.name = "OpeningRibbon"
	_column.add_child(ribbon)
	_header = HBoxContainer.new()
	_header.add_theme_constant_override("separation", 8)
	ribbon.add_child(_header)
	var heading := _label(_header, "航海敕令" if page == "title" else _section(), 20, InteriorTheme.COL_INK)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var audio_button := _menu_button(_header, "音乐　关" if music.muted else "音乐　开", func():
		music.set_muted(not music.muted)
		_save_preferences()
		_render()
	)
	audio_button.tooltip_text = "切换背景音乐"
	_mode = _menu_button(_header, "", _toggle_display)
	if page == "select":
		_menu_button(_header, "返回标题", _return_to_title)
	_body = MarginContainer.new()
	_body.name = "OpeningContent"
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.add_child(_body)
	if page == "title":
		_title_page()
	else:
		_select_page()


func _render_game_page() -> void:
	_header = null
	_mode = null
	if page == "catalog":
		var ribbon := PanelContainer.new()
		ribbon.name = "VoyageRibbon"
		_column.add_child(ribbon)
		_header = HBoxContainer.new()
		_header.add_theme_constant_override("separation", 6)
		ribbon.add_child(_header)
		var heading := _label(_header, "大航海时代 II　／　" + _section(), 18)
		heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_mode = _menu_button(_header, "", _toggle_display, 38)
		_menu_button(_header, "回标题", _return_to_title, 38)
	_body = PanelContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.theme_type_variation = "WoodFramePanel"
	_column.add_child(_body)
	match page:
		"play":
			_play_page()
			_mount_command_triggers()
		"catalog":
			_body.add_child(CatalogScene.instantiate())


func _section() -> String:
	match page:
		"select": return "选择主角"
		"catalog": return "航海资料库"
		_: return _captain_display_name() if game != null else ""


func _split() -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	_body.add_child(row)
	var frame := Control.new()
	frame.custom_minimum_size.x = 312
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_stretch_ratio = 1.1
	row.add_child(frame)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(scroll)
	var card := PanelContainer.new()
	card.theme_type_variation = "LedgerPanel"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(card)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 9)
	card.add_child(side)
	return [frame, side]


func _art(frame: Control, key: String, caption := "", folder := "lisbon") -> void:
	var picture := TextureRect.new()
	picture.texture = load("res://art/%s/%s.png" % [folder, key])
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	# 铺满整个画面框（等比裁切），不再留出上下/左右的纯黑边。
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.offset_bottom = -30 if not caption.is_empty() else 0
	frame.add_child(picture)
	_add_mask(picture)
	if not caption.is_empty():
		var label := _label(frame, caption, 15, InteriorTheme.COL_PAPER_HI)
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _refresh_market() -> void:
	var port := game.current_port_id()
	var state := game.economy.port_state(port)
	var commerce := int(state.get("commerce", 0))
	var exempt := game.has_tax_permit(int(state.get("owner", 0)))
	var special := int(Opening.MarketRates.RULES.data.ports[port].special)
	var buy_rows := {}
	var sell_rows := {}
	for row: Dictionary in game.market_buy_rows():
		buy_rows[int(row.id)] = row
	for row: Dictionary in game.market_sell_rows():
		sell_rows[int(row.id)] = row
	var names: Array = game.MARKET_DATA.data.names
	var goods: Array[Dictionary] = []
	for id in names.size():
		var buy: Dictionary = buy_rows.get(id, {})
		var sell: Dictionary = sell_rows.get(id, {})
		var buy_base := game.market_rates.price(port, id, true, commerce, exempt)
		var sell_base := game.market_rates.price(port, id, false, commerce, exempt)
		var buy_price := int(buy.get("price", game._adjust_market_price(buy_base, true, id)))
		var sell_price := int(sell.get("price", game._adjust_market_price(sell_base, false, id)))
		var owned := int(sell.get("boxes", game.merchant_stock(id)))
		if buy_price == 0 and sell_price == 0 and owned == 0:
			continue
		var good := {"id": id, "name": names[id], "buy": buy_price, "sell": sell_price,
			"owned": owned, "buy_limit": int(buy.get("limit", 0)), "sell_limit": int(sell.get("limit", 0)),
			"cargo_free": game.merchant_space(id),
			"special": id == special, "rate": game.market_rates.percent(port, id)}
		if id == special:
			goods.push_front(good)
		else:
			goods.append(good)
	var can_invest := (not game.investment_sector().is_empty()
		and game.economy.investment_limit(port, "commerce", game.balance) > 0)
	_market_panel.sale_preview = game.sell_all_cargo_preview()
	var visit_id := int(game._active_visit.visit_id) if game._visit_is_current() else 0
	_market_panel.populate({"goods": goods, "cargo_free": game.merchant_space(),
		"balance": game.balance, "can_invest": can_invest, "visit_id": visit_id,
		"can_haggle": visit_id != 0 and not game.trading_port().is_empty()})


func _mount_market(interior: Interior) -> void:
	_market_panel = VoyageMarketLedger.new()
	_market_panel.name = "MarketLedgerPanel"
	_market_panel.model = game
	_market_panel.buy_requested.connect(_settle_market_trade.bind(true))
	_market_panel.sell_requested.connect(_settle_market_trade.bind(false))
	_market_panel.sell_all_requested.connect(_act.bind("sell_all_cargo"))
	_market_panel.invest_requested.connect(_open_market_investment)
	_market_panel.haggle_requested.connect(_attempt_market_haggle)
	var context := {}
	if game._visit_is_current() and not game.trading_port().is_empty():
		var world := _runtime_bridge.sync_from_legacy(game)
		context = world.facility_visit.context
		game.market_haggle_price = _runtime_bridge.haggle_price
		game.market_trade_blocked = bool(context.get("trade_blocked", false))
	_refresh_market()
	_market_panel.restore_haggle_context(context)
	_market_panel.mount_split_wings(interior.left_wing_body(), interior.right_wing_body())
	var actions := game.actions().filter(func(action: Dictionary) -> bool:
		return action.id not in ["sell_all_cargo", "back", "to_street"]
	)
	if not actions.is_empty():
		var grid := interior.create_action_tile_grid(interior.right_wing_body(), 2)
		interior.add_action_tile(grid, "其他柜台业务", func():
			var body := _open_port_popup("交易所 · 柜台业务")
			_add_port_actions(body, actions)
			_button(body, "返回账簿", _close_port_popup)
		)


func _attempt_market_haggle(buying: bool, good_id: int) -> void:
	var reply := _runtime_bridge.attempt_market_haggle(game, buying, good_id)
	game.market_trade_blocked = reply.locked
	_refresh_market()
	_market_panel.set_haggle_state(reply.modifier_pct, reply.locked, reply.message)


func _settle_market_trade(good_id: int, quantity: int, buying: bool) -> void:
	if game.settle_trade(good_id, buying, quantity).is_empty():
		_refresh_market()
		_message("行情或船货已变化，请重新选择数量。", "warning")
		return
	_refresh_market()
	_save_receipt("")


func _open_market_investment() -> void:
	var body := _open_port_popup("交易所 · 商业投资")
	_investment_counter(body)
	_button(body, "返回账簿", _close_port_popup)


func _add_mask(parent: Control, nearest_only := false) -> void:
	var mask := CRTMask.new()
	mask.name = "CRTMask"
	var shader_material := ShaderMaterial.new()
	shader_material.shader = CRT
	mask.material = shader_material
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mask.visible = crt
	parent.add_child(mask)
	mask.add_to_group("voyage_crt_masks")
	if nearest_only:
		return
	_register_display_art(parent)
	for child in parent.find_children("*","Control",true,false):
		if child is TextureRect or child.has_meta("md_art_surface"):
			_register_display_art(child)


func _register_display_art(layer: Control) -> void:
	layer.add_to_group("voyage_display_art")
	layer.material = null if crt else _hd_material


func _menu_texture(texture: Texture2D, minimum := Vector2.ZERO) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.custom_minimum_size = minimum
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _menu_button(parent: Control, value: String, callback: Callable, height := 40, primary := false) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = height
	button.add_theme_font_size_override("font_size", 16)
	if primary:
		button.theme_type_variation = "CrimsonButton"
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _set_button_state_colors(button_theme: Theme) -> void:
	for state in ["font_focus_color", "font_hover_color", "font_pressed_color"]:
		button_theme.set_color(state, "Button", InteriorTheme.COL_INK)
	button_theme.set_color("font_focus_color", "CrimsonButton", InteriorTheme.COL_PAPER_HI)


func _title_page() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_body.add_child(row)
	var artwork := AspectRatioContainer.new()
	artwork.ratio = 256.0 / 224.0
	artwork.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	artwork.size_flags_stretch_ratio = 1.26
	row.add_child(artwork)
	var frame := PanelContainer.new()
	frame.name = "TitleArtFrame"
	frame.theme_type_variation = "WoodFramePanel"
	artwork.add_child(frame)
	var picture := _menu_texture(preload("res://art/captains/title_voyage.png"))
	picture.name = "TitleVoyageArt"
	frame.add_child(picture)
	_add_mask(picture)

	var ledger := PanelContainer.new()
	ledger.name = "TitleLedger"
	ledger.theme_type_variation = "LedgerPanel"
	ledger.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(ledger)
	var side := VBoxContainer.new()
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.custom_minimum_size.x = 280
	side.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	side.add_theme_constant_override("separation", 10)
	ledger.add_child(side)
	side.add_child(_menu_texture(InteriorTheme.get_tex("wax_seal_crimson"), Vector2(44, 44)))
	var title := _label(side, "大航海时代 II", 36, InteriorTheme.COL_INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	side.add_child(_menu_texture(InteriorTheme.get_tex("divider_brass_ornate"), Vector2(160, 9)))
	_menu_button(side, "新游戏", _navigate.bind("select"), 48, true)
	_menu_button(side, "继续自动存档", _load_slot.bind("auto"), 44).disabled = slots.candidates("auto").is_empty()
	_menu_button(side, "读取即时存档", _load_slot.bind("manual"), 44).disabled = slots.candidates("manual").is_empty()
	_menu_button(side, "航海资料库", _navigate.bind("catalog"), 44)


func _select_page() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "CaptainScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(scroll)
	var grid := GridContainer.new()
	grid.name = "CaptainFiles"
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	for id: String in Profiles.ROWS:
		grid.add_child(_captain_file(id))


func _captain_file(id: String) -> PanelContainer:
	var profile: Array = Profiles.ROWS[id]
	var card := PanelContainer.new()
	card.name = id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	card.add_child(content)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	content.add_child(header)
	var frame := PanelContainer.new()
	frame.theme_type_variation = "WoodFramePanel"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(frame)
	var portrait := _menu_texture(Profiles.portrait(id), Vector2(64, 80))
	portrait.name = "CaptainPortrait"
	frame.add_child(portrait)
	_add_mask(portrait, true)

	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.alignment = BoxContainer.ALIGNMENT_CENTER
	identity.add_theme_constant_override("separation", 2)
	header.add_child(identity)
	_label(identity, profile[1], 19, InteriorTheme.COL_INK).name = "CaptainName"
	_label(identity, "%s　%d 岁" % [profile[2], profile[3]], 14, InteriorTheme.COL_CRIMSON).name = "CaptainOrigin"
	var inset := PanelContainer.new()
	inset.theme_type_variation = "InsetPanel"
	inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	identity.add_child(inset)
	var scene_art := _menu_texture(load("res://art/captains/%s_scene.png" % id), Vector2(132, 38))
	scene_art.name = "CaptainScene"
	inset.add_child(scene_art)
	_add_mask(scene_art)

	var bio := _label(content, profile[4], 14, InteriorTheme.COL_SEPIA)
	bio.name = "CaptainBio"
	bio.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bio.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu_button(content, "选择" + profile[0], _choose_captain.bind(id))
	card.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			card.accept_event()
			_choose_captain(id)
	)
	return card


func _choose_captain(id: String, proposed_name := "") -> void:
	var profile: Array = Profiles.ROWS[id]
	var body := _open_ledger("船长档案", "CaptainConfirmDialog", Vector2(540, 0))
	var dossier := HBoxContainer.new()
	dossier.add_theme_constant_override("separation", 16)
	body.add_child(dossier)
	var frame := PanelContainer.new()
	frame.theme_type_variation = "WoodFramePanel"
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	dossier.add_child(frame)
	var portrait := _menu_texture(Profiles.portrait(id), Vector2(96, 120))
	portrait.name = "CaptainPortrait"
	frame.add_child(portrait)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dossier.add_child(details)
	_ledger_text(details, profile[1], 22).name = "CaptainName"
	_ledger_text(details, "%s　%d 岁" % [profile[2], profile[3]], 16, InteriorTheme.COL_CRIMSON).name = "CaptainOrigin"
	_ledger_text(details, profile[4], 16).name = "CaptainBio"
	_label(body, "船长姓名", 15, InteriorTheme.COL_SEPIA)
	var name_entry := LineEdit.new()
	name_entry.name = "CaptainNameInput"
	name_entry.custom_minimum_size.y = 42
	name_entry.max_length = CAPTAIN_NAME_LIMIT
	name_entry.placeholder_text = profile[1]
	name_entry.text = profile[1] if proposed_name.is_empty() else proposed_name
	body.add_child(name_entry)
	var actions := HBoxContainer.new()
	body.add_child(actions)
	var cancel := _menu_button(actions, "返回重选", _close_port_popup, 44)
	cancel.name = "CancelCaptain"
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var start := _menu_button(actions, "开始航程", func(): _confirm_captain(id, name_entry.text), 44, true)
	start.name = "ConfirmCaptain"
	start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_entry.text_submitted.connect(func(value: String): _confirm_captain(id, value))
	start.grab_focus()


func _confirm_captain(id: String, proposed_name: String) -> void:
	var chosen_name := proposed_name.strip_edges()
	if chosen_name.is_empty():
		chosen_name = Profiles.ROWS[id][1]
	if slots.candidates("auto").is_empty():
		_start_game(id, chosen_name)
		return
	var body := _open_ledger("开始新航程", "ReplaceSaveDialog", Vector2(500, 0))
	_ledger_text(body, "新航程将更新当前的自动存档。", 16)
	var return_to_profile := _choose_captain.bind(id, chosen_name)
	_popup_back = return_to_profile
	_menu_button(body, "返回档案", return_to_profile, 44).name = "CancelReplaceSave"
	var replace := _menu_button(body, "开始新航程", _start_game.bind(id, chosen_name), 44, true)
	replace.name = "ConfirmReplaceSave"
	replace.grab_focus()


func _start_game(id := "joao", chosen_name := "") -> void:
	set_speed_multiplier(1.0)
	_ending_seek=0.0
	_last_departure = {}
	game = Opening.new()
	street_cell = Street.MANOR
	_street_facing = "up"
	_completed_replays.clear()
	_pending_town_scene = str({"catalina": "catalina_seville_opening_street", "ali": "ali_istanbul_opening_street",
		"pietro": "pietro_genoa_opening_street", "ernst": "ernst_amsterdam_opening_street"}.get(id, ""))
	if id == "ernst":
		game.start_ernst()
		street_cell = Vector2i(10,24)
	if id == "catalina":
		game.start_catalina()
		street_cell = Vector2i(28,25)
	if id == "pietro":
		game.start_pietro()
		street_cell = Vector2i(9,23)
	if id=="ali":
		game.start_ali()
		street_cell=Vector2i(23,11)
	if id == "otto":
		game.start_otto()
		street_cell = Vector2i(13, 8)
	_apply_captain_name(game, chosen_name)
	game.generate_new_treasure_layout(randi())
	_navigate("play")
	_autosave()


func _apply_captain_name(campaign_game: Opening, chosen_name: String) -> void:
	var profile: Array = Profiles.ROWS[campaign_game.captain_id]
	if (chosen_name.is_empty() or chosen_name == profile[1] or chosen_name.length() > CAPTAIN_NAME_LIMIT
			or chosen_name.contains("\n") or chosen_name.contains("\r")):
		return
	campaign_game.set_meta(CAPTAIN_NAME_META, chosen_name)
	var name_parts := chosen_name.split("·", false, 1)
	var dialogue_names: Array = {"joao": campaign_game.player_names, "ali": campaign_game.ali.player_names,
		"catalina": campaign_game.campaign.player_names, "ernst": campaign_game.ernst.player_names,
		"otto": campaign_game.otto.player_names, "pietro": campaign_game.pietro.player_names}[campaign_game.captain_id]
	if not name_parts.is_empty():
		dialogue_names[0] = name_parts[0].strip_edges()
	if name_parts.size() > 1:
		dialogue_names[1] = name_parts[1].strip_edges()


func _captain_display_name() -> String:
	return str(game.get_meta(CAPTAIN_NAME_META, game.captain_name))


## 对白总检：把 data/story_zh.json 的 4,451 条按消息编号逐条上屏，
## 用来肉眼过一遍译文在真实对话框里的表现（立绘、名牌、换行）。
var story_preview_active := false
var story_preview_captain := "otto"
var story_preview_index := 0


func open_story_preview(captain := "otto") -> void:
	story_preview_active = true
	story_preview_captain = captain
	story_preview_index = 0
	page = "play"
	_render()


func _story_preview_page() -> void:
	var records: Array = StoryPlayer.playthrough(story_preview_captain)
	if records.is_empty():
		story_preview_active = false
		_render()
		return
	story_preview_index = clampi(story_preview_index, 0, records.size() - 1)
	var entry: Dictionary = records[story_preview_index]
	var panes := _split()
	# 左栏放说话人的大立绘（没有立绘就写明），右栏是文案与翻页按钮。
	if entry["portrait"] != null:
		var big := TextureRect.new()
		big.texture = entry["portrait"]
		big.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		big.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		panes[0].add_child(big)
	else:
		var none := _label(panes[0], "（这一句没有立绘）", 15, InteriorTheme.COL_PAPER_HI)
		none.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var stage_title := str((entry["stage"] as Dictionary).get("title", "（无段名）"))
	_label(panes[1], "对白总检 · %s" % story_preview_captain, 22, InteriorTheme.COL_CRIMSON)
	_label(panes[1], "msg %s（%d / %d）" % [entry["id"], story_preview_index + 1, records.size()], 16, InteriorTheme.COL_SEPIA)
	_label(panes[1], str(entry["speaker"]), 20, InteriorTheme.COL_CRIMSON)
	var stage_label := _label(panes[1], stage_title, 15, InteriorTheme.COL_SEPIA)
	stage_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var words := _label(panes[1], str(entry["text"]) if not bool(entry["name_only"]) else "（仅名牌）", 20)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panes[1].add_child(row)
	var prev := _button(row, "上一句", _story_preview_step.bind(-1))
	prev.disabled = story_preview_index == 0
	_button(row, "下一句", _story_preview_step.bind(1))
	_button(row, "跳过 10", _story_preview_step.bind(10))
	_button(row, "换剧本", _story_preview_cycle)
	_button(row, "退出", _story_preview_exit)


func _story_preview_step(delta: int) -> void:
	var records: Array = StoryPlayer.playthrough(story_preview_captain)
	story_preview_index = clampi(story_preview_index + delta, 0, maxi(0, records.size() - 1))
	_render()


func _story_preview_cycle() -> void:
	var names: Array = StoryPlayer.CAPTAINS
	var at := names.find(story_preview_captain)
	story_preview_captain = str(names[(at + 1) % names.size()])
	story_preview_index = 0
	_render()


func _story_preview_exit() -> void:
	story_preview_active = false
	_render()


func _play_page() -> void:
	if story_preview_active:
		_story_preview_page()
		return
	if game.voyage_lost:
		var panes := _split()
		_art(panes[0], "pier", "出港所")
		var defeat := "旗舰战败" if game.fleet_defeated else "船队失去航行能力"
		_label(panes[1], "约翰的航海日记在此中断" if game.pursuit.stage == 15 else defeat, 26, InteriorTheme.COL_CRIMSON)
		if not _last_departure.is_empty():
			_button(panes[1], "读取出港前存档", _recover_departure, true)
		_button(panes[1], "读取即时存档", _load_slot.bind("manual")).disabled = slots.candidates("manual").is_empty()
		return
	if game.has_reached_ending():
		var panes := _split()
		_epilogue=preload("res://epilogue_view.gd").new()
		_epilogue.name="Epilogue"
		_epilogue.captain=game.captain_id
		_epilogue.seconds=_ending_seek
		_epilogue.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		panes[0].add_child(_epilogue)
		_add_mask(_epilogue.picture)
		_epilogue.finished.connect(_return_to_title)
		_label(panes[1], _captain_display_name() + "航海记　完", 30, InteriorTheme.COL_CRIMSON)
		var standing:=game.adventure_fame
		var category:="冒险"
		if game.captain_id in ["otto","catalina"]:
			standing=game.piracy_fame
			category="海盗"
		elif game.captain_id=="ali":
			standing=game.economy.trade_fame
			category="贸易"
		_label(panes[1], "%s声望　%d" % [category,standing], 20)
		_button(panes[1],"跳至下一幕",func():
			_epilogue.skip_scene()
			if is_instance_valid(_epilogue) and music.playing:music.seek(_epilogue.seconds)
		)
		_button(panes[1], "返回标题", _return_to_title)
		return
	if game.otto.duel != null:
		var combat := preload("res://joao_duel_view.gd").new()
		combat.name="MatthewDuel"
		_body.add_child(combat)
		combat.show_duel(game.otto.duel,game.captain_id)
		combat.selected.connect(func(index:int):_act("otto_card_%d"%index))
		_add_mask(combat)
		return
	if game.campaign.duel != null:
		var combat := preload("res://joao_duel_view.gd").new()
		combat.name="RudolfDuel"
		_body.add_child(combat)
		combat.show_duel(game.campaign.duel,game.captain_id)
		combat.selected.connect(func(index: int):_act("campaign_card_%d"%index))
		_add_mask(combat)
		return
	if game.finale.is_duel():
		var combat := preload("res://joao_duel_view.gd").new()
		combat.name = "RudolfDuel"
		_body.add_child(combat)
		combat.show_duel(game.finale.duel)
		combat.selected.connect(func(index: int): _act("card_%d" % index))
		_add_mask(combat)
		return
	if game.crown.in_duel():
		var combat := preload("res://joao_duel_view.gd").new()
		combat.name = "CrownDuel"
		_body.add_child(combat)
		combat.show_duel(game.crown.duel)
		combat.selected.connect(func(index: int): _act("card_%d" % index))
		_add_mask(combat)
		return
	if not game.is_at_sea():
		if _show_opening_town_cutscene():
			return
		_start_facility_story()
		var scene := _room_dialogue_scene()
		if not scene.is_empty():
			_show_port_dialogue(scene)
			return
	if game.is_at_sea():
		_sync_voyage_rations()
		sea = Sea.new()
		sea.restored_aksum = game.massawa_restored()
		if game.massawa.stage == Opening.Massawa.BATTLE:
			sea.defense_wave = game.massawa.battles_completed
		if game.finale.stage == Opening.Finale.SEEK_ALLIES:
			sea.mission_fleet_id = 15
			sea.mission_fleet_position = Opening.Harbors.berth(game.finale.south_port)
		elif game.finale.stage == Opening.Finale.SEEK_MARTINEZ:
			sea.mission_fleet_id = 60
			sea.mission_fleet_position = Vector2(1922, 656) # JP MD $0E189D.
		if game.captain_id == "catalina" and game.campaign.target.x >= 0:
			sea.mission_fleet_id = 1000
			sea.mission_fleet_label = game.campaign.mission_name()
			sea.mission_fleet_position = game.campaign.target
		if game.captain_id == "otto" and game.otto.target.x >= 0:
			sea.mission_fleet_id = 1001
			sea.mission_fleet_label = game.otto.mission_name()
			sea.mission_fleet_position = game.otto.target
		sea.forecast_ready.connect(_begin_weather_report)
		sea.fleet_contact.connect(_begin_defense_encounter)
		sea.regular_fleets = game.fleet_contacts
		sea.voyage_model = game
		sea.regular_fleet_contact.connect(_begin_regular_encounter)
		sea.discoveries = game.discoveries
		sea.village_landing.connect(_visit_village)
		sea.returned_to_lisbon.connect(_dock)
		sea.arrived.connect(_arrive)
		sea.port_dock_prompt_requested.connect(_prompt_port_dock)
		_body.add_child(sea)
		_sailing_status = Label.new()
		_sailing_status.name = "SailingStatus"
		_sailing_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sailing_status.position = Vector2(12, 36)
		_sailing_status.add_theme_constant_override("outline_size", 4)
		_sailing_status.add_theme_color_override("font_color", InteriorTheme.COL_PAPER_HI)
		_sailing_status.add_theme_color_override("font_outline_color", InteriorTheme.COL_INK)
		sea.add_child(_sailing_status)
		sea._hint.add_theme_color_override("font_color", InteriorTheme.COL_PAPER_HI)
		sea.distance_sailed.connect(_on_sailing)
		sea.time_at_anchor.connect(_at_anchor)
		var chart_theme := PortTheme.build_theme()
		chart_theme.set_font_size("font_size", "Button", 14)
		_set_button_state_colors(chart_theme)
		for control: Button in [sea._dock_button, sea._fleet_button, sea._village_button]:
			control.theme = chart_theme
		var chart_button := Button.new()
		_sea_chart_button = chart_button
		chart_button.theme = chart_theme
		chart_button.text = "航海图"
		sea.add_child(chart_button)
		chart_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		chart_button.offset_left = -100
		chart_button.offset_right = -10
		chart_button.offset_top = 10
		chart_button.offset_bottom = 44
		chart_button.pressed.connect(_open_voyage_chart)
		var watch_button := Button.new()
		_sea_watch_button = watch_button
		watch_button.theme = chart_theme
		watch_button.text = "观测"
		sea.add_child(watch_button)
		watch_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		watch_button.offset_left = -183
		watch_button.offset_right = -106
		watch_button.offset_top = 10
		watch_button.offset_bottom = 44
		watch_button.pressed.connect(_open_sea_commands.bind("lookout"))
		if not game.sea_event_active and game.discoveries.village_id < 0:
			var shore_button := Button.new()
			_sea_shore_button = shore_button
			shore_button.theme = chart_theme
			shore_button.text = "上岸与藏宝图"
			sea.add_child(shore_button)
			shore_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
			shore_button.offset_left = 10
			shore_button.offset_right = 150
			shore_button.offset_top = -58
			shore_button.offset_bottom = -10
			shore_button.pressed.connect(_open_shore)
		_mount_touch_hud()
		_refresh_sailing_layout()
		_refresh_sailing_status()
		_add_mask(sea)
		if not game.ali.scene.is_empty():
			sea.dialogue_paused=true
			_hide_sailing_view()
			_show_sea_story("pier", "lisbon")
			return
		if game.otto.battle != null or not game.otto.scene.is_empty():
			sea.dialogue_paused = true
			_hide_sailing_view()
			if game.otto.battle != null:
				var fight := preload("res://naval_battle_view.gd").new()
				_body.add_child(fight)
				fight.show_battle(game.otto.battle, true,game.captain_id)
				fight.selected.connect(func(id): _act("otto_settle" if id == "fleet_finish" else id))
				_add_mask(fight)
			else:
				_show_sea_story("massawa_sortie")
			return
		if game.campaign.battle != null or not game.campaign.scene.is_empty():
			sea.dialogue_paused = true
			_hide_sailing_view()
			if game.campaign.battle != null:
				var fight := preload("res://naval_battle_view.gd").new()
				_body.add_child(fight)
				fight.show_battle(game.campaign.battle,true,game.captain_id)
				fight.selected.connect(func(id): _act("campaign_settle" if id == "fleet_finish" else id))
				_add_mask(fight)
			else:
				_show_sea_story("catalina_formation")
			return
		if game.fleet_battle != null:
			sea.dialogue_paused = true
			_hide_sailing_view()
			var battle := preload("res://naval_battle_view.gd").new()
			battle.name = "FleetBattle"
			_body.add_child(battle)
			battle.show_battle(game.fleet_battle, true,game.captain_id)
			battle.selected.connect(_act)
			_add_mask(battle)
			return
		if game.finale.is_sea_scene():
			sea.dialogue_paused = true
			_hide_sailing_view()
			if game.finale.is_battle():
				var battle := preload("res://naval_battle_view.gd").new()
				battle.name = "MartinezBattle"
				_body.add_child(battle)
				battle.show_battle(game.naval)
				battle.selected.connect(_act)
				_add_mask(battle)
				return
			_show_sea_story("massawa_sortie")
		elif game.massawa.is_sea_scene():
			sea.dialogue_paused = true
			_hide_sailing_view()
			var plate := "massawa_sortie"
			if game.massawa.is_battle():
				var moved := Opening.Massawa.BATTLE_EDGE_MOVES - game.massawa.edge_steps_remaining
				var prefix := "massawa" if game.massawa.battles_completed == 0 else "massawa_second"
				plate = prefix + ("_battle" if moved == 0 else "_maneuver_%d" % moved)
			_show_sea_story(plate)
		elif game.pursuit.is_sea_scene():
			sea.dialogue_paused = true
			_hide_sailing_view()
			if game.pursuit.in_duel():
				var battle := preload("res://joao_duel_view.gd").new()
				battle.name = "CatalinaDuel"
				_body.add_child(battle)
				battle.show_duel(game.pursuit.duel)
				battle.selected.connect(func(index: int): _act("card_%d" % index))
				_add_mask(battle)
			else:
				_show_sea_story("catalina_formation" if game.pursuit.stage == 16 else "madeira_encounter")
		else:
			_sync_sea_event()
			if not sea.dialogue_paused and game.discoveries.village_id >= 0:
				_show_village()
		return
	if _is_facility():
		_show_facility()
		return
	if game.location in ["street", "square"] or game.location in Opening.FOREIGN_TOWNS:
		if _show_port_town():
			return
	var panes := _split()
	_art(panes[0], PLATES.get(game.location, "lisbon"), CAPTIONS.get(game.location, "里斯本街景"))
	var side: VBoxContainer = panes[1]
	_label(side, game.title_text(), 26, InteriorTheme.COL_CRIMSON)
	var text := game.narrative_text()
	if not text.is_empty():
		_label(side, text, 20).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_port_actions(side, game.actions())


func _show_opening_town_cutscene() -> bool:
	var summons := game.location == "summons" and game.captain_id == "joao"
	var scene_id := _pending_town_scene
	if game.otto.scene == "commission" and game.otto.page == 0 \
			and not _completed_replays.has("otto_london_palace_approach"):
		scene_id = "otto_london_palace_approach"
	var steps := PortUIBridge.joao_summons_cutscene_steps() if summons else PortUIBridge.town_cutscene_steps(scene_id)
	if steps.is_empty():
		return false
	var town := Control.new()
	_body.add_child(town)
	if not _mount_port_ui(town):
		_retire_page(town)
		return false
	var ui := port_ui
	_town_dialogue = PanelContainer.new()
	_town_dialogue.name = "TownCutsceneDialogue"
	_town_dialogue.theme_type_variation = "ScrollDialoguePanel"
	_town_dialogue.custom_minimum_size.y = Interior.STORY_DIALOGUE_HEIGHT
	town.add_child(_town_dialogue)
	_town_dialogue.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	if summons:
		# Leave Rocco's lookout on the right of the scroll in the recorded view.
		_town_dialogue.anchor_right = 0.62
	_town_dialogue.offset_left = 24
	_town_dialogue.offset_right = -24
	_town_dialogue.offset_bottom = -12
	_town_dialogue.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_town_dialogue.add_child(row)
	var portrait_frame := PanelContainer.new()
	portrait_frame.add_theme_stylebox_override("panel",
		InteriorTheme.make_9slice("frame_wood_brass_9slice", 10, 10, 10, 10, 4, 5, 4, 5))
	portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(portrait_frame)
	_town_portrait = TextureRect.new()
	_town_portrait.name = "TownCutscenePortrait"
	_town_portrait.custom_minimum_size = Vector2(Portraits.SIZE)
	_town_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_town_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_town_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_town_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_frame.add_child(_town_portrait)
	_add_mask(_town_portrait, true)
	var scroll_text := VBoxContainer.new()
	scroll_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_text.alignment = BoxContainer.ALIGNMENT_CENTER
	scroll_text.add_theme_constant_override("separation", 2)
	row.add_child(scroll_text)
	_town_speaker = _label(scroll_text, "", 14, InteriorTheme.COL_CRIMSON)
	_town_text = _label(scroll_text, "", 15)
	_town_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_town_next = _button(row, "继续", func():
		if ui == port_ui and _town_dialogue.visible and not ui.is_cutscene_motion_busy():
			ui.resume_cutscene_beat()
			if ui.is_cutscene_motion_busy() or not ui.is_cutscene_active():
				_town_dialogue.hide()
	, true)
	_town_next.custom_minimum_size = Vector2(112, 44)
	_town_next.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_town_dialogue.hide()
	ui.cutscene_beat_reached.connect(_show_town_beat.bind(ui))
	ui.cutscene_finished.connect(_finish_town_replay.bind(ui, scene_id, summons), CONNECT_DEFERRED)
	ui.play_town_cutscene(steps)
	return true


func _show_town_beat(beat: String, ui: PortUI) -> void:
	if ui != port_ui or ui.is_cutscene_motion_busy():
		return
	if beat == "arrive_tavern":
		ui.resume_cutscene_beat()
		return
	var line: Array = TOWN_REPLAY_LINES.get(beat, ["", ""])
	if beat in ["0x0806A6", "0x080644", "summons_call"]:
		var local := game.narrative_text().split("\n")
		var parts := _dialogue_parts(local[-1] if beat == "0x080644" else local[0])
		line = [parts[0], parts[1]]
		if beat == "summons_call" and local.size() > 1:
			line[1] += "\n" + local[1]
	_town_speaker.text = str(line[0])
	_town_speaker.visible = not _town_speaker.text.is_empty()
	_town_portrait.texture = Portraits.for_person(_town_speaker.text, game.captain_id)
	(_town_portrait.get_parent() as Control).visible = Portraits.is_portrait(_town_portrait.texture)
	_town_text.text = InteriorTheme.clean_dialogue_text(str(line[1]))
	_town_dialogue.show()
	_town_next.grab_focus()


func _finish_town_replay(ui: PortUI, scene_id: String, summons: bool) -> void:
	if ui != port_ui:
		return
	_town_dialogue.hide()
	street_cell = ui.player_cell()
	_street_facing = ui.player_dir
	if summons:
		_act("next")
		return
	_pending_town_scene = ""
	_completed_replays[scene_id] = true
	_render()


# The numbered SNDT lines use StoryPlayer. The compiled town text calls have
# their own addresses and use localized lines from the opening context.
const TOWN_REPLAY_LINES := {
	"0x08067C": ["洛克", "约翰少爷！公爵还在等您呢。"],
	"0x080574": ["王宫侍从", "奥托阁下，请随我来。"],
	"0x080638": ["佛朗哥", "卡特琳娜，先去造船厂看看吧。"],
	"0x080612": ["卡特琳娜", "好，我们走。"],
	"0x080364": ["老人", "阿里，你打算出海吗？"],
	"0x0802E4": ["阿里", "没错，我要想办法筹到一艘船。"],
	"0x080288": ["老人", "去酒馆问问吧。"],
	"0x080252": ["阿里", "多谢，我这就去。"],
	"0x080430": ["债主", "皮耶特罗，你总算回来了。"],
	"0x08040A": ["皮耶特罗", "找我有什么事？"],
	"0x0803E4": ["债主", "到码头去。我们得谈谈你父亲留下的债。"],
	"0x080396": ["皮耶特罗", "好，我去一趟出港所。"],
	"0x080510": ["恩斯特", "到阿姆斯特丹了。"],
	"0x080480": ["恩斯特", "先去拜访墨卡托先生吧。"],
}


func _show_port_town() -> bool:
	var town := Control.new()
	_body.add_child(town)
	if _mount_port_ui(town):
		return true
	_retire_page(town)
	return false


func _town_facade_for_action(action_id: String) -> String:
	for building: Dictionary in port_ui.buildings:
		if building.get("action_id") == action_id:
			return str(building.id)
	return ""


func _proprietor_greeting(slot: int, facility: String, host: String) -> Dictionary:
	var visit_id := int(game._active_visit.visit_id) if game._visit_is_current() else -1
	var key := [game.get_instance_id(), game.current_port_id(), slot, visit_id]
	if key != _facility_greeting_key:
		var greeting := game.visit_greeting()
		var speaker := str(greeting.get("speaker", host)).strip_edges()
		if speaker.is_empty():
			speaker = host
		var quote := InteriorTheme.clean_dialogue_text(str(greeting.get("text", "")))
		if quote.trim_prefix(speaker + "　").strip_edges().is_empty():
			quote = PROPRIETOR_GREETINGS.get(facility, PROPRIETOR_GREETINGS.home)
		_facility_greeting_key = key
		_facility_greeting = {"speaker": speaker, "text": quote}
	return _facility_greeting


func _show_facility() -> void:
	var title := game.title_text()
	if game.location in FACILITY_PAGES and game.location not in ["manor", "home", "palace", "regional_pier"]:
		title = "里斯本 · " + title
	var interior := _mount_interior(Interior.Mode.FACILITY, title)
	var slot := _facility_slot()
	var sail_prompt := slot == 3 and _sail_info_available()
	var facility: String = FACILITY_KEYS[slot] if slot >= 0 and slot < FACILITY_KEYS.size() else "home"
	var region := _portrait_region()
	var host := "占卜师" if slot == 11 else Portraits.facility_host_name(facility, region)
	var greeting := _proprietor_greeting(slot, facility, host)
	var npc := str(greeting.speaker)
	var icon: String = FACILITY_ICONS.get(slot, "icon_pier")
	var portrait := Portraits.for_person(npc, game.captain_id, region)
	var subtitle := ""
	if slot == 0:
		if not game.facility_open(0):
			subtitle = "交易所休市"
		elif game.trading_port().is_empty():
			subtitle = "领船后可买卖货物"
		else:
			subtitle = game.market_terms_text()
	elif slot == 9 and game.Outfitter.is_night(game._facility_tick(9)):
		var has_secret := PortUIBridge.shop_items(game).any(func(item: Dictionary): return item.secret)
		subtitle = Opening.Seville.clock_text(game._facility_tick(9)) + (" · 秘宝夜柜" if has_secret else " · 夜间营业")
	interior.set_facility_header(icon, title, subtitle, npc, str(greeting.text), portrait)
	_add_mask(interior._fac_npc_portrait, true)
	_mount_room_stage(interior, title)
	if slot == 3 and is_instance_valid(_live_stage) and not _live_stage.is_motion_busy():
		# A is the information shortcut while the captain is deciding to sail.
		_live_stage.set_free_walk_enabled(not sail_prompt)
	_sync_facility_dock()
	if not _facility_npc_id.is_empty() and is_instance_valid(_live_stage):
		interior.mark_facility_interaction()
		_focus_facility_npc(_facility_npc_id)
	if slot == 0:
		_mount_market(interior)
		return
	var left := interior.left_wing_body()
	if slot == 2:
		_mount_shipyard(interior)
		_add_port_actions(left, game.actions().filter(func(action: Dictionary) -> bool: return action.id == "wait_open"), true)
		return
	var right := interior.right_wing_body()
	var actions := game.actions().filter(func(action: Dictionary) -> bool:
		var id := str(action.id)
		return (id not in ["back", "to_street", "inn_stay", "worship_donate", "tavern_gift", "night_visit"]
			and not (slot == 6 and id.begins_with("guild_job_"))
			and not (slot == 9 and (id.begins_with("outfit_buy_") or id.begins_with("outfit_sell_"))))
	)
	if actions.is_empty() and not game.at_bank():
		actions = game.actions().filter(func(action: Dictionary) -> bool: return action.id in ["back", "to_street"])
	var services := _add_port_actions(left, actions, true)
	if services == null:
		services = interior.create_action_tile_grid(left, 2)
	if slot == 3:
		if sail_prompt:
			interior.add_action_tile(services, "舰队情报 [A]", _open_sail_ship_info, false, "icon_fleet").name = "SailFleetInfoTile"
		else:
			var mooring := interior.add_action_tile(services, "系留", _open_mooring_panel, false, "icon_anchor")
			mooring.name = "MooringTile"
			var sail_index := actions.find_custom(func(action: Dictionary) -> bool: return action.id == "sail")
			services.move_child(mooring, sail_index + 1)
	if slot == 6 and game._open_facility_slot() == slot:
		interior.add_action_tile(services, "委托斡旋", _open_guild_jobs, true, "icon_guild").name = "GuildJobsTile"
		interior.add_action_tile(services, "国家情报", _open_nation_info, false, "icon_logbook").name = "GuildNationInfoTile"
		interior.add_action_tile(services, "港口位置", _open_port_lookup.bind(true), false, "icon_chart").name = "GuildPortLocationTile"
	if slot == 9 and game._at_outfitter():
		var buy := interior.add_action_tile(services, "购入", _open_shop_items.bind(true), true, "icon_itemshop")
		buy.name = "ShopBuyTile"
		services.move_child(buy, 0)
		var sell := interior.add_action_tile(services, "卖出", _open_shop_items.bind(false), false, "icon_gold")
		sell.name = "ShopSellTile"
		services.move_child(sell, 1)
	if game.at_workshop() and game.chart.client == game.current_port_id():
		interior.add_action_tile(services, "查看测绘海图", _open_voyage_chart, false, "icon_chart")
	if not game.officer_offers().is_empty():
		interior.add_action_tile(services, "会见航海士", _show_officer_roster.bind(true), false, "icon_talk")
	if slot == 1 and game._visit_is_current() and game._open_facility_slot() == slot and game._port_interaction_available():
		interior.add_action_tile(services, "牌局赌博", _open_tavern_gamble, false, "icon_gold").name = "TavernGambleTile"
	if not game.recruitment_port().is_empty():
		_add_recruitment(right)
	if "inn_stay" in _action_ids():
		_lodging_counter(right)
	if "worship_donate" in _action_ids():
		_add_donation_counter(right)
	if not game.investment_sector().is_empty():
		_investment_counter(right)
	if game.at_bank():
		var bank := preload("res://iberian_bank_view.gd").new()
		bank.name = "BankCounter"
		bank.game = game
		right.add_child(bank)
		bank.completed.connect(_save_receipt)
		var operations: Array = bank.OPERATIONS.values()
		for index in operations.size():
			interior.add_action_tile(services, str(operations[index]), func():
				bank.operation.select(index)
				bank.operation.item_selected.emit(index)
			, index == 0, "icon_bank")
	if services.get_child_count() == 0:
		services.queue_free()
	var context := game.narrative_text()
	if not context.is_empty() and context != str(greeting.text):
		_label(left, InteriorTheme.clean_dialogue_text(context), 15, InteriorTheme.COL_SEPIA).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if game.at_supply_pier():
		var supplies := preload("res://provision_counter.gd").new()
		supplies.name = "SupplyCounter"
		supplies.game = game
		right.add_child(supplies)
		supplies.completed.connect(func(receipt: String):
			var amount := supplies.quantity.value
			var mode := supplies.operation.selected
			var selected_ship:=supplies.vessel.selected
			_render()
			var counter = _interior.find_child("SupplyCounter", true, false)
			counter.vessel.select(selected_ship)
			counter.vessel.item_selected.emit(selected_ship)
			counter.quantity.value = amount
			counter.operation.select(mode)
			counter.operation.item_selected.emit(mode)
			_save_receipt(receipt)
		)
	if game.at_supply_pier() and not game.prize_ship_name.is_empty():
		var officer := str({"enrico":"恩里科", "rocco":"洛克"}.get(game.prize_captain, "未任命"))
		_label(right, "俘获船 · 拉·雷亚尔型　船长 · " + officer, 17, InteriorTheme.COL_CRIMSON)
		var ship_name := LineEdit.new()
		ship_name.text = game.prize_ship_name
		ship_name.max_length = 24
		right.add_child(ship_name)
		var grid := interior.create_action_tile_grid(right, 2)
		interior.add_action_tile(grid, "更改船名", func():
			if game.rename_prize(ship_name.text) and _autosave(): _message("已登记船名：" + game.prize_ship_name)
		)
	if not game.departure_notice.is_empty():
		var warning := _label(right, game.departure_notice, 17, InteriorTheme.COL_CRIMSON)
		warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if right.get_child_count() == 0:
		var grid := interior.create_action_tile_grid(right, 2)
		interior.add_action_tile(grid, "船队概览", _show_facility_fleet, false, "icon_fleet")


func _open_tavern_gamble() -> void:
	if is_instance_valid(_tavern_gamble_panel):
		return
	var table := _runtime_bridge.create_gamble_session(game)
	if table == null:
		_message("现在无法入座牌桌。", "warning")
		return
	var panel := GamblePanel.new()
	_tavern_gamble_panel = panel
	panel.bind_state(table, _portrait_region())
	panel.balance_delta_requested.connect(_settle_gamble_delta)
	panel.closed.connect(_close_tavern_gamble)
	add_child(panel)
	panel.open_over(_column)


func _settle_gamble_delta(delta: int, summary: String) -> void:
	var receipt := _runtime_bridge.apply_gamble_delta(game, delta, summary)
	_save_receipt(receipt)


func _close_tavern_gamble() -> void:
	if is_instance_valid(_tavern_gamble_panel):
		_retire_page(_tavern_gamble_panel)
		_tavern_gamble_panel = null


func _mount_shipyard(interior: Interior) -> void:
	var panel := ShipyardPanel.new()
	panel.name = "ShipyardMenuPanel"
	_shipyard_panel = panel
	panel.populate(game.shipyard_menu_snapshot())
	panel.mount_split_wings(interior.left_wing_body(), interior.right_wing_body())
	panel.action_requested.connect(func(action: String, payload: Dictionary):
		if panel == _shipyard_panel:
			_act(action, "", 8, 0, payload)
	)


func _show_facility_fleet() -> void:
	var body := _open_ledger("船队概览", "FleetOverviewPanel")
	var rows := _ledger_rows(body)
	_add_fleet_stamp(rows)
	_add_fleet_specs(rows)
	_ledger_back(body)


func _add_port_actions(side: VBoxContainer, actions: Array, use_tiles := false) -> GridContainer:
	var used_ship_name: LineEdit
	var grid: GridContainer
	if use_tiles and not actions.is_empty():
		grid = _interior.create_action_tile_grid(side, 2)
	for i in actions.size():
		var action: Dictionary = actions[i]
		var id := str(action.id)
		var callback := _act.bind(id)
		if id.begins_with("fleet_yard_used_"):
			if used_ship_name == null:
				used_ship_name = LineEdit.new()
				used_ship_name.name = "UsedShipName"
				used_ship_name.placeholder_text = "现船船名（留空沿用船型名）"
				used_ship_name.max_length = 24
				side.add_child(used_ship_name)
				if grid != null:
					side.move_child(used_ship_name, grid.get_index())
			callback = func(): _act(id, used_ship_name.text)
		if id == "worship_donate":
			_add_donation_counter(side)
			continue
		if id == "inn_stay":
			_lodging_counter(side)
			continue
		if action.id == "court_aid_ship" and game.diplomacy.royal_ship(game.fleet_flag()) >= 0 and game.fleet_prizes.size() < Opening.NavalBattle.FLEET_LIMIT - 1:
			var name_entry := LineEdit.new()
			name_entry.placeholder_text = "赠船船名（留空沿用船型名）"
			name_entry.max_length = 24
			side.add_child(name_entry)
			if grid != null:
				side.move_child(name_entry, grid.get_index())
			callback = func(): _act(id, name_entry.text)
		var label := str(action.label)
		var primary := i == 0
		var item_id := -1
		if id.begins_with("outfit_buy_"):
			callback = _inspect_shop_item.bind(id)
			item_id = id.trim_prefix("outfit_buy_").to_int()
			if game.Outfitter.is_night(game._facility_tick(9)) and item_id not in game.Outfitter.stock(game.current_port_id(), 16):
				primary = true
				label = "秘宝 · " + label
		elif id.begins_with("outfit_sell_"):
			item_id = id.trim_prefix("outfit_sell_").to_int()
		elif id == "get_rapier":
			item_id = int(Opening.Outfitter.identify("刺剑").id)
		if id.begins_with("host_gift_"):
			callback = _confirm_host_gift.bind(id, label)
		if id in ["fortune_life", "fortune_career", "fortune_love", "fortune_partner"]:
			callback = _confirm_fortune.bind(id, label)
		var button := _interior.add_action_tile(grid, label, callback, primary) if grid != null else _button(side, label, callback, primary)
		if id.begins_with("report_"):
			button.icon = _finding_picture(id.trim_prefix("report_").to_int())
			button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if item_id >= 0:
			button.name = "ShopItem_" + id
			button.icon = Opening.Outfitter.icon_texture(item_id)
			button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return grid


func _add_fleet_stamp(side: VBoxContainer) -> void:
	var panel := PanelContainer.new()
	panel.name = "FleetStamp"
	panel.theme_type_variation = "InsetPanel"
	side.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	panel.add_child(rows)
	var names := game.crew_names
	if not names.is_empty():
		names[0] = _captain_display_name()
	var companions := "、".join(names)
	var crew_line := "同行　" + companions if not companions.is_empty() else "同行　暂无"
	if not game.ship_name.is_empty():
		crew_line += "　·　旗舰 %s　·　%d 艘" % [game.ship_name, 1 + game.fleet_prizes.size()]
	_label(rows, crew_line, 13, InteriorTheme.COL_CRIMSON).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var details := PackedStringArray()
	if game._ship:
		details.append(game.fleet_roster_text().replace("\n", "　·　"))
	if game.adventure_fame > 0: details.append("冒险声望 %d" % game.adventure_fame)
	if game.piracy_fame > 0: details.append("海盗声望 %d" % game.piracy_fame)
	if not game.equipped_weapon.is_empty(): details.append("武器 " + game.equipped_weapon)
	if not game.equipped_armor.is_empty(): details.append("护甲 " + game.equipped_armor)
	if not game.prize_ship_name.is_empty(): details.append("俘获船 " + game.prize_ship_name)
	if not game.inventory.is_empty(): details.append("持有 " + "、".join(game.inventory))
	var guild_status := game.guild_job_status()
	if not guild_status.is_empty(): details.append("公会委托 " + guild_status)
	if not details.is_empty():
		_label(rows, "　·　".join(details), 12).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _add_fleet_specs(rows: VBoxContainer, sail_info := false) -> void:
	var roster := game.fleet_yard_roster()
	if roster.is_empty():
		_ledger_text(rows, "尚未拥有船只。")
	for index in roster.size():
		var ship := roster[index]
		var model := game._flagship_class() if index == 0 else Opening.FleetYard.Shipyard.native_shipyard_model(ship.type)
		_ledger_text(rows, "%s　%s · %s" % [ship.name, "旗舰" if index == 0 else "护航船",
			model.get("name", ship.type)], 18, InteriorTheme.COL_CRIMSON)
		_ledger_text(rows, "船员 %d / %d 人　耐久 %d / %d　火炮 %d / %d" % [ship.crew,
			ship.crew_max, ship.hull, ship.hull_max, ship.guns, ship.gunports])
		if not sail_info:
			_ledger_text(rows, "货舱 %d / %d　炮弹 %d　舵力 %d　推进 %d" % [ship.occupied,
				ship.hold, ship.ammo, ship.rudder, ship.propulsion])
			continue
		var watch := game.crew_watch(ship.id)
		var sailing := roundi(int(ship.crew) * float(watch[0]) / 100.0)
		var lookout := roundi(int(ship.crew) * float(watch[0] + watch[1]) / 100.0) - sailing
		_ledger_text(rows, "值守　航行 %d 人　瞭望 %d 人　战斗 %d 人" % [sailing, lookout, int(ship.crew) - sailing - lookout])
		for kind in ["water", "food"]:
			var percent := float(game.sea_ration_percent[kind])
			var daily := SeaVoyage._ration_cost(int(ship.crew), percent, false)
			var days := floori(float(game.ship_supply(index, kind)) / daily) if daily > 0 else 0
			_ledger_text(rows, "%s　配给 %d%%　库存 %s 桶　可用 %d 天" % [Opening.SUPPLY_NAMES[kind],
				percent, game.stock_text(kind, index), days])


func _open_mooring_panel(message := "") -> void:
	var body := _open_ledger("系留", "MooringPanel", Vector2(540, 0))
	var port := game.current_port_id()
	var dock := game.moored_ships_at(port)
	var fleet := game.fleet_yard_roster()
	var fleet_limit := Opening.NavalBattle.FLEET_LIMIT
	_ledger_text(body, "本港泊位已系留 %d / %d 艘　　在役舰队 %d / %d 艘" % [
		dock.size(), Opening.MOORING_LIMIT, fleet.size(), fleet_limit], 16).name = "MooringCapacity"
	var rows := _ledger_rows(body)
	_ledger_text(rows, "在役船只", 16, InteriorTheme.COL_CRIMSON)
	if not fleet.is_empty():
		_ledger_text(rows, "%s　·　旗舰不可系留" % fleet[0].name).name = "MooringFlagship"
	for index in range(1, fleet.size()):
		var reason := game.moor_ship_issue(index - 1)
		_add_mooring_row(rows, fleet[index], index - 1, true, reason)
	rows.add_child(HSeparator.new())
	_ledger_text(rows, "本港系留船只", 16, InteriorTheme.COL_CRIMSON)
	if dock.is_empty():
		_ledger_text(rows, "本港暂无系留船只。")
	var retrieval_issue := "在役舰队已满。" if fleet.size() >= fleet_limit else ""
	for index in dock.size():
		_add_mooring_row(rows, dock[index], index, false, retrieval_issue)
	var other_ports := game.moored_ships.keys()
	other_ports.erase(port)
	other_ports.sort()
	if not other_ports.is_empty():
		rows.add_child(HSeparator.new())
		_ledger_text(rows, "其他港口系留船只", 16, InteriorTheme.COL_CRIMSON)
		for other: int in other_ports:
			var names := PackedStringArray()
			for ship: Dictionary in game.moored_ships_at(other):
				names.append(str(ship.name))
			_ledger_text(rows, "%s　·　%s" % [game._snapshot_port_name(other), "、".join(names)])
	if not message.is_empty():
		_ledger_text(body, message, 14, InteriorTheme.COL_SEPIA)
	_ledger_back(body)


func _add_mooring_row(rows: VBoxContainer, ship: Dictionary, index: int, storing: bool, reason: String) -> void:
	var row := HBoxContainer.new()
	rows.add_child(row)
	var name_and_status := str(ship.name) if reason.is_empty() else "%s　·　%s" % [ship.name, reason]
	_ledger_text(row, name_and_status)
	var action := _menu_button(row, "系留入坞" if storing else "取船出坞",
		_change_mooring.bind(index, storing, str(ship.name)), 44)
	action.name = ("MoorShip%d" if storing else "UnmoorShip%d") % index
	action.disabled = not reason.is_empty()


func _change_mooring(index: int, storing: bool, ship_name: String) -> void:
	var changed := game.moor_ship(index) if storing else game.unmoor_ship(index)
	if not changed:
		_open_mooring_panel("当前无法办理该船的系留或取船。")
		return
	var message := "%s已系留入坞。" % ship_name if storing else "%s已取船出坞。" % ship_name
	_save_receipt(message, true)
	_open_mooring_panel(message)


func _sail_info_available() -> bool:
	return game._departure_confirmation and "confirm_sail" in _action_ids()


func _open_sail_ship_info() -> void:
	var body := _open_ledger("舰队情报", "SailShipInfoPanel")
	_add_fleet_specs(_ledger_rows(body), true)
	_ledger_back(body)


func _open_guild_jobs() -> void:
	var body := _open_ledger("委托斡旋", "GuildJobsPanel")
	var rows := _ledger_rows(body)
	var status := game.guild_job_status()
	if not status.is_empty():
		_ledger_text(rows, status, 16)
	for action: Dictionary in game.actions():
		if str(action.id).begins_with("guild_job_"):
			_button(rows, str(action.label), _act.bind(str(action.id)))
	if rows.get_child_count() == 0:
		_ledger_text(rows, "目前没有可接的委托。")
	_ledger_back(body)


func _open_shop_items(buying: bool) -> void:
	var body := _open_ledger("购入" if buying else "卖出", "ShopBuyPanel" if buying else "ShopSellPanel")
	var rows := _ledger_rows(body)
	var prefix := "outfit_buy_" if buying else "outfit_sell_"
	var items := game.actions().filter(func(action: Dictionary) -> bool: return str(action.id).begins_with(prefix))
	if items.is_empty():
		_ledger_text(rows, "柜台暂时没有货品。" if buying else "行囊中没有可卖出的道具。", 16)
	else:
		_add_port_actions(rows, items, true)
	_ledger_back(body)


func _prompt_port_dock(port_id: int, port_name: String) -> void:
	if not is_instance_valid(sea) or _has_gameplay_modal():
		return
	sea.dialogue_paused = true
	# The paused helm still needs to receive releases while the prompt is open.
	var body := _open_port_popup("要停靠 %s 吗？" % port_name, Vector2(288, 0), "PortDockConfirm", false)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	body.add_child(row)
	var cancel := _menu_button(row, "继续航行", _close_port_popup, 44)
	cancel.name = "CancelPortDock"
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var confirm := func():
		_close_port_popup()
		if is_instance_valid(sea):
			sea.confirm_dock_port(port_id)
	var dock := _menu_button(row, "停靠", confirm, 44, true)
	dock.name = "ConfirmPortDock"
	dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dock.grab_focus()


func _open_port_popup(title: String, minimum := Vector2(432, 0), node_name := "PortPopup",
		pause_background := true) -> VBoxContainer:
	_close_port_popup()
	_popup_background = _interior if is_instance_valid(_interior) else _column
	_popup_focus = get_viewport().gui_get_focus_owner()
	if is_instance_valid(port_ui):
		port_ui._cancel_pointer()
	if is_instance_valid(sea):
		sea._release_helm()
	if pause_background:
		_popup_background.process_mode = Node.PROCESS_MODE_DISABLED
	_popup_background.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	var shade := ColorRect.new()
	shade.name = node_name
	shade.color = Color(InteriorTheme.COL_INK, 0.65)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_port_popup = shade
	if is_instance_valid(sea):
		_refresh_sailing_layout()
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := PanelContainer.new()
	frame.theme = InteriorTheme.build_theme()
	_set_button_state_colors(frame.theme)
	frame.theme_type_variation = "LedgerPanel"
	if title.is_empty():
		frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	frame.custom_minimum_size = minimum
	center.add_child(frame)
	var body := VBoxContainer.new()
	frame.add_child(body)
	if not title.is_empty():
		_label(body, title, 20, InteriorTheme.COL_INK)
		body.add_child(HSeparator.new())
	return body


func _close_port_popup() -> void:
	if not is_instance_valid(_port_popup):
		return
	var resume_helm := _port_popup.name == &"PortDockConfirm"
	_retire_page(_port_popup)
	_port_popup = null
	_street_equipment = null
	_command_overlay = null
	_command_grid = null
	if is_instance_valid(_popup_background):
		_popup_background.process_mode = Node.PROCESS_MODE_INHERIT
		_popup_background.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if is_instance_valid(_popup_focus) and _popup_focus.is_visible_in_tree():
		_popup_focus.grab_focus()
	_popup_background = null
	_popup_focus = null
	_popup_back = Callable()
	if is_instance_valid(sea):
		if resume_helm:
			sea.dialogue_paused = false
		_refresh_sailing_layout()


func _open_ledger(title: String, node_name: String, maximum := Vector2(600, 0)) -> VBoxContainer:
	var layout := PortLayout.compute(get_viewport_rect().size)
	var available := get_viewport_rect().size - Vector2(layout.safe_left + layout.safe_right,
		layout.safe_top + layout.safe_bottom)
	var body := _open_port_popup(title, maximum.min(available - Vector2(16, 16)), node_name)
	var center := body.get_parent().get_parent() as CenterContainer
	center.offset_left = layout.safe_left
	center.offset_right = -layout.safe_right
	center.offset_top = layout.safe_top
	center.offset_bottom = -layout.safe_bottom
	return body


func _ledger_rows(body: VBoxContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	scroll.follow_focus = true
	scroll.custom_minimum_size.y = clampf(get_viewport_rect().size.y - 196.0, 120, 310)
	body.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)
	return rows


func _ledger_text(parent: Control, value: String, size_px := 15, color := InteriorTheme.COL_INK) -> Label:
	var label := _label(parent, value, size_px, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _ledger_back(body: VBoxContainer, back := Callable()) -> void:
	_popup_back = back
	_menu_button(body, "返回", back if back.is_valid() else _close_port_popup, 44).grab_focus()


func _mount_command_triggers() -> void:
	if story_preview_active or (is_instance_valid(port_ui) and port_ui.is_cutscene_active()):
		return
	var group := HBoxContainer.new()
	group.name = "CommandTriggers"
	group.theme = PortTheme.build_theme()
	_set_button_state_colors(group.theme)
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	group.add_theme_constant_override("separation", 4)
	_command_triggers = group

	_speed_button = _menu_button(group, "", toggle_speed, 34)
	_speed_button.name = "SpeedToggleButton"
	_speed_button.focus_mode = Control.FOCUS_NONE
	_speed_button.tooltip_text = "切换航程倍速"
	_command_menu_button = _menu_button(group, "菜单", _open_command_overlay, 34)
	_command_menu_button.name = "CommandMenuButton"
	_command_menu_button.focus_mode = Control.FOCUS_NONE
	_command_menu_button.tooltip_text = "菜单 [Esc / Tab / B] · 系统 [F1 / Start]"
	_command_menu_button.icon = PortTheme.get_tex("wax_seal_crimson")
	_command_menu_button.expand_icon = true
	_command_menu_button.add_theme_constant_override("icon_max_width", 14)
	for button in [_speed_button, _command_menu_button]:
		button.add_theme_font_size_override("font_size", 13)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	if is_instance_valid(port_ui):
		port_ui.mount_command_triggers(group)
	elif is_instance_valid(sea):
		sea.add_child(group)
		sea.resized.connect(_place_sailing_command_triggers, CONNECT_DEFERRED)
		if is_instance_valid(hud):
			hud.navigation_instruments.item_rect_changed.connect(_place_sailing_command_triggers, CONNECT_DEFERRED)
			hud.safe_margin.item_rect_changed.connect(_place_sailing_command_triggers, CONNECT_DEFERRED)
	elif is_instance_valid(_interior):
		_interior._top_ribbon.add_child(group)
	else:
		var corner := MarginContainer.new()
		corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		corner.add_theme_constant_override("margin_top", 6)
		corner.add_theme_constant_override("margin_right", 6)
		_body.add_child(corner)
		group.size_flags_horizontal = Control.SIZE_SHRINK_END
		group.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		corner.add_child(group)
	_apply_command_layout(PortLayout.compute(get_viewport_rect().size))
	_refresh_command_labels()


func _place_sailing_command_triggers() -> void:
	if (not is_instance_valid(sea) or not is_instance_valid(_command_triggers)
			or _command_triggers.get_parent() != sea):
		return
	var touch := PortLayout.compute(get_viewport_rect().size).is_touch_profile
	var instruments: Control = _sea_watch_button
	if touch and is_instance_valid(hud):
		instruments = hud.navigation_instruments
	var corner := instruments.get_global_rect().position - sea.get_global_rect().position
	var minimum := _command_triggers.get_combined_minimum_size()
	_command_triggers.size = minimum
	_command_triggers.position = corner - Vector2(minimum.x + 6, 0)


func _apply_command_layout(layout: PortLayout.LayoutMetrics) -> void:
	if is_instance_valid(_command_triggers):
		_speed_button.custom_minimum_size = Vector2(48, 40) if layout.is_touch_profile else Vector2(44, 34)
		_command_menu_button.custom_minimum_size = Vector2(58, 42) if layout.is_touch_profile else Vector2(56, 34)
		_place_sailing_command_triggers.call_deferred()
	if not is_instance_valid(_command_overlay):
		return
	var frame := _command_grid.get_parent().get_parent() as PanelContainer
	var center := frame.get_parent() as CenterContainer
	center.offset_left = layout.safe_left
	center.offset_right = -layout.safe_right
	center.offset_top = layout.safe_top
	center.offset_bottom = -layout.safe_bottom
	var available := get_viewport_rect().size - Vector2(layout.safe_left + layout.safe_right,
		layout.safe_top + layout.safe_bottom)
	var dpad := _command_grid.get_node_or_null("CommandDpadTile") as Button
	if dpad != null:
		dpad.visible = layout.is_touch_profile or _command_overlay.get_meta(&"system_menu", false)
	_command_grid.columns = 3 if available.x >= 350 else 2
	var visible_tiles := _command_grid.get_children().filter(func(tile: Button) -> bool: return tile.visible)
	var rows := ceili(float(visible_tiles.size()) / _command_grid.columns)
	var max_width := (available.x - 54 - COMMAND_TILE_GAP * (_command_grid.columns - 1)) / _command_grid.columns
	var max_height := (available.y - 92 - COMMAND_TILE_GAP * (rows - 1)) / rows
	var width := maxf(64, minf(112 if layout.is_touch_profile else 104, minf(max_width, max_height * 4.0 / 3.0)))
	for tile: Button in _command_grid.get_children():
		tile.custom_minimum_size = Vector2(width, width * 0.75)


func _commands_available() -> bool:
	return (page == "play" and game != null and is_instance_valid(_command_triggers)
		and _command_triggers.is_visible_in_tree() and not _has_gameplay_modal())


func _open_command_overlay(system_menu := false, from_menu := false) -> bool:
	if not _commands_available():
		return false
	if is_instance_valid(_live_stage) and not _live_stage.is_motion_busy():
		_live_stage._cancel_free_input()
	var layout := PortLayout.compute(get_viewport_rect().size)
	var body := _open_port_popup("", Vector2.ZERO, "CommandOverlay")
	_command_overlay = _port_popup
	_command_overlay.set_meta(&"system_menu", system_menu)
	var frame := body.get_parent() as PanelContainer
	frame.remove_theme_stylebox_override("panel")
	var header := HBoxContainer.new()
	body.add_child(header)
	var heading := _label(header, "系统" if system_menu else "菜单", 20, InteriorTheme.COL_CRIMSON)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if from_menu:
		_popup_back = _return_to_command_menu
	var close := _menu_button(header, "返回", _back_from_port_popup, 44)
	close.name = "CloseCommandOverlay"
	close.custom_minimum_size.x = 56
	close.add_theme_font_size_override("font_size", 13)

	_command_grid = GridContainer.new()
	_command_grid.name = "CommandTileGrid"
	_command_grid.add_theme_constant_override("h_separation", COMMAND_TILE_GAP)
	_command_grid.add_theme_constant_override("v_separation", COMMAND_TILE_GAP)
	body.add_child(_command_grid)
	if not system_menu:
		if not game.is_at_sea():
			_add_command_tile("CommandTownInfoTile", "港口情报", _open_town_info, "icon_pier")
		else:
			_add_command_tile("CommandSeaTile", "海务指令", _open_sea_commands.bind("lookout"), "icon_chart")
		_add_command_tile("CommandFleetTile", "船队概览", _show_facility_fleet, "icon_fleet")
		_add_command_tile("CommandSystemTile", "系统", _open_command_overlay.bind(true, true))
		_add_command_tile("CommandCrewTile", "船员分工", _open_crew_allocation, "icon_crew")
		_add_command_tile("CommandBookTile", "航海志", _open_voyage_book, "icon_logbook")
		_add_command_tile("CommandOfficersTile", "航海士", _show_officer_roster, "icon_talk")
		_add_command_tile("CommandEquipmentTile", "装备", _open_equipment, "icon_itemshop")
		_add_command_tile("CommandCargoTile", "积货", _open_cargo_menu, "icon_market")
	_add_command_tile("CommandSaveTile", "即时存档", _save_manual)
	if system_menu:
		_add_command_tile("CommandLoadTile", "读取存档", _open_load_menu)
		_add_command_tile("CommandChartTile", "航海图", _open_voyage_chart, "icon_chart")
		_add_command_tile("CommandPortLookupTile", "港名检索", _open_port_lookup.bind(false), "icon_pier")
	_add_command_tile("CommandSpeedTile", "", toggle_speed, "", true)
	_add_command_tile("CommandDisplayTile", "", _toggle_display, "", true)
	if system_menu or is_instance_valid(port_ui):
		_add_command_tile("CommandDpadTile", "", func(): _set_dpad_preference(not show_dpad), "", true)
	_add_command_tile("CommandMusicTile", "", _toggle_command_music, "", true)
	if not system_menu and is_instance_valid(port_ui):
		for action in game.actions():
			if action.id == "wait_rendezvous":
				_add_command_tile("CommandWaitTile", action.label, _act.bind(action.id))
	_add_command_tile("CommandTitleTile", "返回标题", _return_to_title)
	_apply_command_layout(layout)
	_refresh_command_labels()
	close.grab_focus()
	return true


func _return_to_command_menu(system_menu := false) -> void:
	_close_port_popup()
	_open_command_overlay(system_menu)


func _open_load_menu() -> void:
	var body := _open_ledger("读取存档", "LoadSavePanel", Vector2(430, 0))
	var manual := _menu_button(body, "读取即时存档", _load_from_gameplay.bind("manual"), 44, true)
	manual.name = "LoadManualSave"
	manual.disabled = slots.candidates("manual").is_empty()
	var automatic := _menu_button(body, "继续自动存档", _load_from_gameplay.bind("auto"), 44)
	automatic.name = "LoadAutomaticSave"
	automatic.disabled = slots.candidates("auto").is_empty()
	_ledger_back(body, _return_to_command_menu.bind(true))
	if not manual.disabled:
		manual.grab_focus()
	elif not automatic.disabled:
		automatic.grab_focus()


func _load_from_gameplay(slot: String) -> void:
	_close_port_popup()
	_load_slot(slot)


func _add_command_tile(node_name: String, caption: String, action: Callable,
		icon_name := "", keep_open := false) -> void:
	var tile := Button.new()
	tile.name = node_name
	tile.text = caption
	tile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tile.add_theme_font_size_override("font_size", 14)
	if not icon_name.is_empty():
		tile.icon = PortTheme.get_tex(icon_name)
		tile.expand_icon = true
		tile.add_theme_constant_override("icon_max_width", 16)
	tile.pressed.connect(func():
		if not keep_open:
			_close_port_popup()
		action.call()
	)
	_command_grid.add_child(tile)


func set_speed_multiplier(mult: float) -> void:
	fast_speed = is_equal_approx(mult, 2.0)
	Engine.time_scale = 2.0 if fast_speed else 1.0
	_refresh_command_labels()


func toggle_speed() -> void:
	set_speed_multiplier(1.0 if fast_speed else 2.0)


func _display_mode_name() -> String:
	return "CRT 扫描线" if crt else "4× 像素"


func _toggle_command_music() -> void:
	music.set_muted(not music.muted)
	_save_preferences()
	_refresh_command_labels()


func _refresh_command_labels() -> void:
	var speed := "2×" if fast_speed else "1×"
	if is_instance_valid(_speed_button):
		_speed_button.text = speed
		_speed_button.theme_type_variation = &"CrimsonButton" if fast_speed else &""
		_speed_button.add_theme_color_override("font_color",
			InteriorTheme.COL_GOLD_HI if fast_speed else InteriorTheme.COL_INK)
		_speed_button.add_theme_color_override("font_hover_color",
			InteriorTheme.COL_PAPER_HI if fast_speed else InteriorTheme.COL_INK)
	if not is_instance_valid(_command_grid):
		return
	var captions := {
		"CommandSpeedTile": "倍速 " + speed,
		"CommandDisplayTile": "画面模式\n" + _display_mode_name(),
		"CommandDpadTile": "虚拟十字键\n" + ("开" if show_dpad else "关"),
		"CommandMusicTile": "音乐 " + ("关" if music.muted else "开"),
	}
	for id in captions:
		var tile := _command_grid.get_node_or_null(NodePath(id)) as Button
		if tile != null:
			tile.text = captions[id]
			if id == "CommandSpeedTile":
				tile.theme_type_variation = &"ActiveParchmentButton" if fast_speed else &""


func _has_gameplay_modal() -> bool:
	if (is_instance_valid(_port_popup) or is_instance_valid(_tavern_gamble_panel)
			or is_instance_valid(_sea_commands_panel) or is_instance_valid(_negotiated_battle)
			or is_instance_valid(_inn_sleep_layer) or is_instance_valid(_village_panel)):
		return true
	if is_instance_valid(port_ui) and not port_ui.active_modal.is_empty():
		return true
	if is_instance_valid(sea) and sea.dialogue_paused:
		return true
	for child in get_children():
		if child is Window and child.visible:
			return true
	return false


func _cancel_gameplay_modal(forfeit_gamble := false) -> bool:
	# The command overlay and port popups share a single topmost modal surface.
	if is_instance_valid(_port_popup):
		_back_from_port_popup()
	elif is_instance_valid(_tavern_gamble_panel):
		if forfeit_gamble:
			_tavern_gamble_panel._leaving = true
		_tavern_gamble_panel._leave()
	elif is_instance_valid(_sea_commands_panel):
		_close_sea_commands()
	elif is_instance_valid(port_ui) and not port_ui.is_cutscene_active() and not port_ui.active_modal.is_empty():
		port_ui.close_drawer()
	else:
		return false
	return true


func _back_from_port_popup() -> void:
	if _popup_back.is_valid():
		_popup_back.call()
	else:
		_close_port_popup()


func _cancel_facility() -> bool:
	if (not _is_facility() or _has_gameplay_modal() or not game._story_quiet()
			or (is_instance_valid(_interior) and _interior.view_mode == Interior.Mode.STORY)
			or (is_instance_valid(_live_stage) and _live_stage.is_motion_busy())):
		return false
	if is_instance_valid(_shipyard_panel) and not _shipyard_panel._category_id.is_empty():
		_shipyard_panel._open_category("")
		return true
	if is_instance_valid(_market_panel) and _market_panel._page != MarketPanel.Page.OVERVIEW:
		_market_panel._select_page(MarketPanel.Page.OVERVIEW)
		return true
	var actions := _action_ids()
	for id in ["cancel_sail", "cancel_partner", "host_leave", "to_street", "back", "enter_harbor_town"]:
		if id in actions:
			_act(id)
			return true
	return false


func _input(event: InputEvent) -> void:
	if page not in ["play", "select"]:
		return
	var handled := false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		handled = _cancel_gameplay_modal(true) or (page == "play" and _cancel_facility())
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
		if key == KEY_ESCAPE:
			handled = _cancel_gameplay_modal() or _open_command_overlay()
		elif page == "play" and _commands_available():
			match key:
				KEY_TAB, KEY_B:
					handled = _open_command_overlay()
				KEY_F1, KEY_PAUSE:
					handled = _open_command_overlay(true)
				KEY_A:
					if _sail_info_available():
						_open_sail_ship_info()
						handled = true
					elif game.location_kind() in ["street", "square", "foreign_street"]:
						_open_town_info()
						handled = true
				KEY_C:
					if is_instance_valid(sea) and sea.is_visible_in_tree():
						_open_sea_commands("lookout")
						handled = true
	elif event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START and event.pressed:
		handled = _open_command_overlay(true)
	if handled:
		get_viewport().set_input_as_handled()


func _open_town_info() -> void:
	var port := game.current_port_id()
	var state := game.economy.port_state(port)
	var owner := int(state.get("owner", Opening.Economy.NEUTRAL))
	var nation: String = Opening.Court.COUNTRY_NAMES[owner] if owner < Opening.Economy.NEUTRAL else "中立"
	var body := _open_ledger("港口情报", "TownInfoPanel")
	_ledger_text(body, "%s　·　%s" % [game._snapshot_port_name(), nation], 19, InteriorTheme.COL_CRIMSON).name = "TownIdentity"
	if not state.is_empty():
		_ledger_text(body, "商业 %d　工业 %d　物价指数 %d%%" % [state.commerce, state.industry,
			game.market_rates.average_percent(port)], 16).name = "TownEconomy"
	var rows := _ledger_rows(body)
	_ledger_text(rows, "当地设施　·　现时 %s" % Opening.Seville.clock_text(game.seville_tick), 16, InteriorTheme.COL_SEPIA)
	var facilities := game.facility_steps().keys()
	facilities.sort()
	if game.location == "regional_pier":
		facilities = [3]
	for slot: int in facilities:
		if Opening.Harbors.exterior_only(port, slot):
			continue
		var open := game.location == "regional_pier" or game._facility_open_at(slot, game.seville_tick)
		_ledger_text(rows, "%s　%s　·　%s" % [game.facility_name(slot), _facility_hours(slot),
			"营业中" if open else "关闭"]).name = "TownFacility%d" % slot
	_ledger_back(body)


func _facility_hours(slot: int) -> String:
	if slot == 7:
		return "依预约"
	var windows := PackedStringArray()
	var start := -1
	for tick in range(Opening.DAY_TICKS + 1):
		if Opening.Seville.is_open(slot, tick):
			if start == -1:
				start = tick
		elif start != -1:
			windows.append("%s–%s" % [Opening.Seville.clock_text(start), Opening.Seville.clock_text(tick)])
			start = -1
	return "全天" if windows == PackedStringArray(["00:00–24:00"]) else " / ".join(windows)


func _open_voyage_book() -> void:
	var body := _open_ledger("航海志", "VoyageBookPanel", Vector2(430, 0))
	_menu_button(body, "发现物", _open_discovery_list, 44).name = "BookDiscoveriesButton"
	_menu_button(body, "道具与装备", _open_equipment.bind(true), 44).name = "BookEquipmentButton"
	_menu_button(body, "航海日志", _open_voyage_log, 44).name = "BookVoyageLogButton"
	_ledger_back(body, _return_to_command_menu)


func _open_discovery_list() -> void:
	var body := _open_ledger("发现物", "DiscoveriesPanel")
	var rows := _ledger_rows(body)
	var ledger := game.discoveries.export_state()
	for id: int in ledger.findings:
		var site: Dictionary = game.discoveries.VILLAGES.data[id - game.discoveries.FIRST_VILLAGE_ID]
		var row := HBoxContainer.new()
		rows.add_child(row)
		row.add_child(_menu_texture(_finding_picture(id), Vector2(40, 40)))
		_ledger_text(row, "%s　·　%s" % [site.finding, "已报告" if id in ledger.reports else "尚未报告"], 16)
	if rows.get_child_count() == 0:
		_ledger_text(rows, "尚无发现物。")
	_ledger_back(body, _open_voyage_book)


func _open_voyage_log() -> void:
	var body := _open_ledger("航海日志", "VoyageLogPanel")
	var rows := _ledger_rows(body)
	_ledger_text(rows, "%s　%s" % [_captain_display_name(), game.calendar_text()], 18, InteriorTheme.COL_CRIMSON)
	var phase := "准备出航"
	if game._departed:
		phase = "海上航行 · 第 %d 天" % _voyage_day() if game.is_at_sea() else "停靠%s" % game._snapshot_port_name()
	_ledger_text(rows, "航程进度　%s" % phase, 16).name = "VoyageStoryProgress"
	var story := game.narrative_text().strip_edges()
	if not story.is_empty():
		_ledger_text(rows, InteriorTheme.clean_dialogue_text(story))
	var job := game.guild_job_status()
	_ledger_text(rows, "公会委托　%s" % (job if not job.is_empty() else "暂无"), 16).name = "VoyageGuildJob"
	_ledger_text(rows, "冒险声望 %d　贸易声望 %d　海盗声望 %d　爵位 %d" % [game.adventure_fame,
		game.economy.trade_fame, game.piracy_fame, game._court_rank()], 16).name = "VoyageFameAndRank"
	_ledger_back(body, _open_voyage_book)


func _open_cargo_menu() -> void:
	var body := _open_ledger("积货", "CargoMenuPanel", Vector2(430, 0))
	var info := _menu_button(body, "积货信息", _open_cargo_ledger.bind(false), 44)
	info.name = "CargoInfoButton"
	_menu_button(body, "积货编成", _open_cargo_formation, 44).name = "CargoFormationButton"
	_menu_button(body, "积货一览", _open_cargo_ledger.bind(true), 44).name = "CargoListButton"
	_ledger_back(body, _return_to_command_menu)
	info.grab_focus()


func _open_cargo_formation(source_index := 0, target_index := 1, selected_item := "", message := "") -> void:
	if game.is_at_sea():
		_close_port_popup()
		_open_sea_commands("formation")
		return
	var body := _open_ledger("积货编成", "CargoFormationPanel", Vector2(540, 0))
	var fleet := game.fleet_yard_roster()
	if fleet.size() < 2:
		_ledger_text(body, "舰队仅有一艘旗舰，无法跨船调配" if fleet.size() == 1 else "舰队尚无船只可供调配。")
		_ledger_back(body, _open_cargo_menu)
		return
	var rows := _ledger_rows(body)
	var ships := HBoxContainer.new()
	ships.add_theme_constant_override("separation", 10)
	rows.add_child(ships)
	var source := _cargo_formation_picker(ships, "调出船只", "CargoTransferSource")
	var target := _cargo_formation_picker(ships, "调入船只", "CargoTransferDestination")
	for ship: Dictionary in fleet:
		source.add_item(str(ship.name))
		target.add_item(str(ship.name))
	source.select(source_index)
	target.select(target_index)
	var manifest := _cargo_formation_picker(rows, "货物或补给", "CargoTransferItem")
	var availability := _ledger_text(rows, "", 14)
	var quantity_label := _ledger_text(rows, "调配数量", 14)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	rows.add_child(actions)
	var quantity := SpinBox.new()
	quantity.name = "CargoTransferQuantity"
	quantity.custom_minimum_size.y = 44
	quantity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quantity.update_on_text_changed = true
	quantity.get_line_edit().accessibility_name = quantity_label.text
	quantity.get_line_edit().virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	actions.add_child(quantity)
	var confirm := _menu_button(actions, "确认转移", func():
		var item := str(manifest.get_selected_metadata())
		var scale := Opening.SUPPLY_SCALE if Opening.SUPPLY_NAMES.has(item) else 1
		var from_ship := source.selected
		var to_ship := target.selected
		var moved := game.transfer_town_cargo(from_ship, to_ship, item, roundi(quantity.value * scale))
		if moved:
			_save_receipt("", is_instance_valid(_interior))
		_open_cargo_formation(from_ship, to_ship, item,
			"已完成舰队调配。" if moved else "当前无法调配该数量。")
	, 44, true)
	confirm.name = "CargoTransferConfirm"
	var update := func(_selection: int):
		var item := str(manifest.get_selected_metadata()) if manifest.selected >= 0 else ""
		var scale := Opening.SUPPLY_SCALE if Opening.SUPPLY_NAMES.has(item) else 1
		var limit := float(game.town_transfer_limit(source.selected, target.selected, item)) / scale
		var step := 0.1 if item in ["water", "food"] else 1.0
		quantity.step = step
		quantity.min_value = step
		quantity.max_value = maxf(step, limit)
		quantity.set_value_no_signal(minf(1.0, quantity.max_value))
		quantity.suffix = "桶" if scale > 1 else "箱"
		quantity.set_editable(limit > 0)
		confirm.disabled = limit <= 0
		if source.selected == target.selected:
			availability.text = "请选择两艘不同的船。"
		elif manifest.item_count == 0:
			availability.text = "调出船没有可用货物或补给。"
		else:
			var available := str(int(limit)) if limit == int(limit) else str(limit)
			availability.text = "调入船空舱 %d　·　可调配 %s %s" % [
				game.ship_hold_space(target.selected), available, quantity.suffix]
	var load_manifest := func(keep: String):
		manifest.clear()
		var hold := game.ship_manifest(source.selected)
		for good: String in hold:
			if good.is_valid_int() and good.to_int() in range(Opening.MARKET_DATA.data.names.size()) and int(hold[good]) > 0:
				manifest.add_item("%s　×%d" % [_cargo_good_name(good), hold[good]])
				manifest.set_item_metadata(manifest.item_count - 1, good)
		for kind: String in Opening.SUPPLY_NAMES:
			if game.ship_supply(source.selected, kind) > 0:
				manifest.add_item("%s　%s 桶" % [Opening.SUPPLY_NAMES[kind], game.stock_text(kind, source.selected)])
				manifest.set_item_metadata(manifest.item_count - 1, kind)
		manifest.disabled = manifest.item_count == 0
		for index in manifest.item_count:
			if manifest.get_item_metadata(index) == keep:
				manifest.select(index)
				break
		update.call(0)
	source.item_selected.connect(func(_index: int): load_manifest.call(""))
	target.item_selected.connect(update)
	manifest.item_selected.connect(update)
	load_manifest.call(selected_item)
	if not message.is_empty():
		_ledger_text(body, message, 14, InteriorTheme.COL_SEPIA)
	_ledger_back(body, _open_cargo_menu)
	source.grab_focus()


func _cargo_formation_picker(parent: Control, title: String, node_name: String) -> OptionButton:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	_ledger_text(column, title, 14)
	var picker := OptionButton.new()
	picker.name = node_name
	picker.accessibility_name = title
	picker.fit_to_longest_item = false
	picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	picker.custom_minimum_size.y = 44
	picker.add_theme_color_override("font_focus_color", InteriorTheme.COL_INK)
	column.add_child(picker)
	return picker


func _cargo_good_name(good: String) -> String:
	if good.is_valid_int() and good.to_int() in range(Opening.MARKET_DATA.data.names.size()):
		return Opening.MARKET_DATA.data.names[good.to_int()]
	return good


func _open_cargo_ledger(manifest_first: bool) -> void:
	var body := _open_ledger("积货一览" if manifest_first else "积货信息", "CargoListPanel" if manifest_first else "CargoInfoPanel")
	var rows := _ledger_rows(body)
	var roster := game.fleet_yard_roster()
	if roster.is_empty():
		_ledger_text(rows, "尚无船只可装载货物。")
	for index in roster.size():
		var ship := roster[index]
		_ledger_text(rows, str(ship.name), 18, InteriorTheme.COL_CRIMSON)
		var report := PackedStringArray()
		var manifest := game.ship_manifest(index)
		for good in manifest:
			report.append("%s ×%d" % [_cargo_good_name(str(good)), manifest[good]])
		var cargo := "货物　" + ("、".join(report) if not report.is_empty() else "空舱")
		if manifest_first:
			_ledger_text(rows, cargo)
		_ledger_text(rows, "货舱　已用 %d / %d　空余 %d" % [ship.occupied, ship.hold, game.ship_hold_space(index)])
		var stores := PackedStringArray()
		for kind: String in Opening.SUPPLY_NAMES:
			stores.append("%s %s" % [Opening.SUPPLY_NAMES[kind], game.stock_text(kind, index)])
		_ledger_text(rows, "补给　" + "　".join(stores))
		if not manifest_first:
			_ledger_text(rows, cargo)
	_ledger_back(body, _open_cargo_menu)


func _open_nation_info() -> void:
	var body := _open_ledger("国家情报", "NationInfoPanel")
	var nations := Opening.Court.COUNTRY_NAMES
	var flag := game.fleet_flag()
	var colors: String = "海盗旗" if flag == Opening.Diplomacy.PIRATE_FLAG else nations[flag]
	_ledger_text(body, "所属国 %s　舰队旗帜 %s　爵位 %d" % [nations[game.country_id], colors, game._court_rank()],
		16, InteriorTheme.COL_CRIMSON)
	var rows := _ledger_rows(body)
	for nation in nations.size():
		_ledger_text(rows, "%s　个人态度 %d　国间关系 %d　同盟港 %d" % [nations[nation],
			game.diplomacy.standing(nation), game.diplomacy.relation(flag, nation),
			game.economy.allied_port_count(nation)], 16).name = "Nation%d" % nation
	_ledger_back(body)


func _open_port_lookup(at_guild: bool) -> void:
	var body := _open_ledger("港口位置" if at_guild else "港名检索", "PortLocationPanel" if at_guild else "PortLookupPanel")
	var search := LineEdit.new()
	search.name = "PortNameSearch"
	search.custom_minimum_size.y = 42
	search.placeholder_text = "输入港名或地区"
	search.clear_button_enabled = true
	body.add_child(search)
	var rows := _ledger_rows(body)
	rows.name = "KnownPortRows"
	var ports: Array[Dictionary] = []
	var starting_ports: Array = game.discoveries.STARTS.data[game.captain_id].ports
	for site: Dictionary in game.discoveries.PORTS.data:
		var id := int(site.id)
		if not game.discoveries.site_locked(site) and (site.known or id in starting_ports or game.discoveries.has_sighted(id)
				or (not game.is_at_sea() and id == game.current_port_id())):
			var coordinates := SeaVoyage.coordinates(Vector2(site.x, site.y))
			var name := "阿克苏姆" if id == Opening.TOWN_IDS.massawa and game.massawa_restored() else str(site.name)
			ports.append({"name": name, "region": _port_region(site), "coordinates": coordinates})
	var filter := func(value: String):
		_clear(rows)
		var query := value.strip_edges().to_lower()
		var matches := 0
		for port: Dictionary in ports:
			if not query.is_empty() and query not in (port.name + port.region).to_lower():
				continue
			var point: Vector2 = port.coordinates
			_ledger_text(rows, "%s　·　%s　·　%s %.1f°　%s %.1f°" % [port.name, port.region,
				"北纬" if point.y >= 0 else "南纬", absf(point.y), "东经" if point.x >= 0 else "西经", absf(point.x)], 16)
			matches += 1
		if matches == 0:
			_ledger_text(rows, "没有符合条件的已知港口。")
		(rows.get_parent() as ScrollContainer).set_deferred("scroll_vertical", 0)
	search.text_changed.connect(filter)
	filter.call("")
	_ledger_back(body, Callable() if at_guild else _return_to_command_menu.bind(true))


func _port_region(site: Dictionary) -> String:
	var regions := Opening.Economy.PORT_REGIONS
	var port := int(site.id)
	if port >= regions.size():
		# Supply ports lack an economy region. Use the nearest regional harbor.
		var distance := INF
		for index in regions.size():
			var neighbor: Dictionary = game.discoveries.PORTS.data[index]
			var offset := SeaVoyage.delta(Vector2(site.x, site.y), Vector2(neighbor.x, neighbor.y))
			if offset.length_squared() < distance:
				port = index
				distance = offset.length_squared()
	return Opening.COURT_REGIONS[regions[port]]


func _open_equipment(from_book := false) -> void:
	var body := _open_port_popup("", Vector2.ZERO)
	var back := _open_voyage_book if from_book else _close_port_popup
	if from_book:
		_popup_back = back
	_street_equipment = EquipmentPanel.new()
	_street_equipment.name = "EquipmentDrawer"
	_street_equipment.populate(game.equipment_summary())
	_street_equipment.closed.connect(back)
	_street_equipment.action_requested.connect(_equipment_action)
	body.add_child(_street_equipment)
	_street_equipment.focus_close()


func _equipment_action(id: String) -> void:
	if game.equipment_options().any(func(action: Dictionary) -> bool: return action.id == id):
		_act(id)


func _open_crew_allocation() -> void:
	var roster := game.fleet_yard_roster()
	var ships: Array[Dictionary] = []
	for vessel: Dictionary in roster:
		var total := int(vessel.crew)
		var watch := game.crew_watch(vessel.id)
		var sailing := roundi(total * float(watch[0]) / 100.0)
		var assigned := roundi(total * float(watch[0] + watch[1]) / 100.0)
		var ship_type := str(vessel.type)
		if ship_type.is_empty():
			# Untyped campaign flagships include the original Hermes II.
			var galleon := game.captain_id == "catalina" or (game.captain_id == "otto" and game.otto.stage >= Opening.Otto.LAUNCH)
			ship_type = "md_ship_10" if galleon else "caravela_latina"
		var hull := Opening.FleetYard.Shipyard.native_shipyard_model(ship_type)
		var minimum := clampi(int(hull.get("minimum_crew", 0)), 0, int(vessel.crew_max))
		ships.append({"name": vessel.name, "total": total, "minimum": minimum,
			"sailing": sailing, "lookout": assigned - sailing, "combat": total - assigned})
	var body := _open_ledger("船员分工", "CrewCommandsPanel", Vector2(680, 416))
	var panel := CrewPanel.new()
	panel.name = "CrewAllocationPanel"
	panel.populate({"ships": ships})
	panel.allocation_confirmed.connect(_apply_crew_allocation.bind(roster))
	panel.closed.connect(_close_port_popup)
	body.add_child(panel)
	var links := HBoxContainer.new()
	body.add_child(links)
	var appointments := _menu_button(links, "任命航海士", _show_officer_roster, 44)
	appointments.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rations := _menu_button(links, "水粮配给", _open_ration_settings, 44)
	rations.name = "CrewRationsButton"
	rations.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rations.disabled = roster.is_empty()
	appointments.grab_focus()


func _open_ration_settings() -> void:
	var body := _open_ledger("水粮配给", "CrewRationsPanel", Vector2(460, 0))
	var controls := {}
	for kind in ["water", "food"]:
		var row := HBoxContainer.new()
		body.add_child(row)
		_ledger_text(row, Opening.SUPPLY_NAMES[kind] + "配给", 16)
		var percent := SpinBox.new()
		percent.name = "CrewRation_" + kind
		percent.custom_minimum_size = Vector2(126, 44)
		percent.suffix = "%"
		percent.min_value = 10
		percent.max_value = 100
		percent.value = float(game.sea_ration_percent[kind])
		row.add_child(percent)
		controls[kind] = percent
	_menu_button(body, "应用配给", func():
		game.sea_ration_percent = {"water": float(controls.water.value), "food": float(controls.food.value)}
		if game.is_at_sea():
			_sync_voyage_rations()
		_save_receipt("已登记水粮配给。")
		_open_crew_allocation()
	, 44, true).name = "ApplyCrewRations"
	_ledger_back(body, _open_crew_allocation)


func _sync_voyage_rations() -> void:
	var voyage := SeaVoyage.voyage_data(_runtime_bridge._session(game).world, true)
	for kind in ["water", "food"]:
		voyage[kind + "_percent"] = float(game.sea_ration_percent[kind])


func _apply_crew_allocation(index: int, sailing: int, lookout: int, combat: int, roster: Array[Dictionary]) -> void:
	if index < 0 or index >= roster.size():
		return
	var vessel := roster[index]
	var total := sailing + lookout + combat
	if total != int(vessel.crew):
		return
	var navigation := roundi(sailing * 100.0 / total) if total > 0 else 0
	var through_lookout := roundi((sailing + lookout) * 100.0 / total) if total > 0 else 0
	var applied: bool
	if game.is_at_sea():
		var result := _runtime_bridge.execute_sea_command(game, "set_crew_watch", {"ship_id": vessel.id,
			"navigation": navigation, "lookout": through_lookout - navigation, "battle": 100 - through_lookout}, sea)
		applied = result.ok
	else:
		applied = game.set_crew_watch(vessel.id, navigation, through_lookout - navigation)
	if applied:
		_close_port_popup()
		_save_receipt("已登记%s的船员分工。" % vessel.name)


func _foreign_room_art(slot: int) -> String:
	if game.foreign_port() == "lisbon" and slot == 7: return "residence"
	if game.location == "massawa_room" and slot == 7 and game.massawa.stage >= Opening.Massawa.SIEGE_RUMOR:
		return "room_12"
	return "room_%02d" % slot

func _has_room_story() -> bool:
	if not game._story_quiet():
		return true
	if game.captain_id != "joao" or game._departed:
		return false
	return game.location in ["summons", "inn_intro", "manor"] \
		or (game.location == "yard" and not game._ship) \
		or (game.location == "church" and not game._enrico)


func _start_facility_story() -> void:
	if game.captain_id != "joao" or not game._commissioned or game._departed or not game._story_quiet():
		return
	# The story stage plays the arrival itself, including the walk in from the door.
	match game.location:
		"inn": game.act("tavern_gift")
		"home": game.act("night_visit")


func _room_dialogue_scene() -> Dictionary:
	if not _has_room_story():
		return _facility_opening_replay() if _is_facility() else {}
	var scene := Choreography.recorded_room(_opening_replays())
	if scene.is_empty():
		scene = Choreography.get_scene(_opening_scene_id())
	return {"id": ""} if scene.is_empty() else scene


func _refresh_room_dialogue() -> bool:
	if page != "play" or story_preview_active or not is_instance_valid(_interior) \
			or _interior.view_mode != Interior.Mode.STORY or not is_instance_valid(_live_stage) \
			or _interior._live_stage != _live_stage or game.is_at_sea() or game.voyage_lost \
			or game.has_reached_ending() or game.otto.duel != null or game.campaign.duel != null \
			or game.finale.is_duel() or game.crown.in_duel():
		return false
	var scene := _room_dialogue_scene()
	if scene.is_empty() or _room_key(Interior.Mode.STORY, scene) != _live_room_key:
		return false
	_show_port_dialogue(scene, true)
	return true


func _show_port_dialogue(scene: Dictionary, reuse := false) -> void:
	var title := game.title_text()
	var interior := _interior if reuse else _mount_interior(Interior.Mode.STORY, title)
	var turns := _story_turns(scene)
	var index := 0
	if reuse:
		_update_interior_status(title)
		interior.set_story_notice(notice)
		if _story_beat_target >= 0:
			var beat := _story_beats[_story_beat_target]
			index = maxi(0, turns.find_custom(func(row: Dictionary) -> bool: return row.get("beat", "") == beat))
	else:
		_mount_room_stage(interior, title, scene, str(turns[0].get("beat", "")))
		_add_mask(interior._story_portrait, true)
	_show_story_turn(interior, turns, index, str(scene.get("introduction", "")))


func _opening_replays() -> Array:
	match game.captain_id:
		"joao":
			if game.location == "inn_intro":
				return ["joao_red_whale_first_visit"]
			if game.location == "manor":
				return ["joao_ferreiro_vestibule", "joao_ferreiro_audience", "joao_ferreiro_departure"]
			if game.location == "inn" and game.farewell_page >= 0:
				return ["joao_red_whale_message"]
		"otto":
			if game.current_port_id() == 29 and game.otto.scene == "commission":
				return ["otto_london_palace_entry", "otto_london_audience", "otto_london_palace_return"]
		"catalina":
			if game.current_port_id() == 1:
				if game.campaign.scene == "yard":
					return ["catalina_seville_shipyard"]
				if game.campaign.scene == "orders":
					return ["catalina_seville_residence_entry", "catalina_seville_audience"]
		"ali":
			if game.current_port_id() == 2:
				if game.ali.scene == "repairs":
					return ["ali_istanbul_shipyard"]
				if game.ali.scene == "before_yard_tavern":
					return ["ali_istanbul_tavern"]
		"pietro":
			if game.current_port_id() == 8:
				if game.pietro.scene == "debt" and _facility_slot() == 3:
					return ["pietro_genoa_pier"]
				if game.pietro.scene == "camilo":
					return ["pietro_genoa_tavern"]
		"ernst":
			if game.current_port_id() == 33 and game.ernst.scene == "contract":
				return ["ernst_amsterdam_mercator", "ernst_amsterdam_manor_departure"]
	return []


func _facility_opening_replay() -> Dictionary:
	var scene_id := ""
	if game.captain_id == "otto" and game.otto.stage == Opening.Otto.AUDIENCE and game.current_port_id() == 29 and _facility_slot() == 1:
		scene_id = "otto_london_tavern"
	elif game.captain_id == "ali" and game.ali.stage == Opening.Ali.REPAIRS and game.current_port_id() == 2 and _facility_slot() == 3:
		scene_id = "ali_istanbul_pier"
	if scene_id.is_empty() or _completed_replays.has(scene_id):
		return {}
	var scene := Choreography.recorded_room([scene_id])
	if not scene.is_empty():
		scene["introduction"] = scene_id
	return scene


func _opening_scene_id() -> String:
	match game.captain_id:
		"joao":
			if game.location == "inn_intro":
				return "joao_tavern"
			if game.location == "manor":
				return "joao_manor"
		"otto":
			if game.current_port_id() == 29:
				if game.otto.scene == "commission":
					return "otto_palace"
				if game.otto.scene in ["simpleton", "matthew", "matthew_joins"]:
					return "otto_shipyard"
		"catalina":
			if game.current_port_id() == 1:
				if game.campaign.scene == "yard":
					return "catalina_shipyard"
				if game.campaign.scene == "seizure":
					return "catalina_pier"
		"ali":
			if game.current_port_id() == 2:
				if _facility_slot() == 0:
					return "ali_market"
				if _facility_slot() == 7:
					return "ali_manor"
		"pietro":
			if game.current_port_id() == 8 and game.pietro.scene == "camilo":
				return "pietro_manor"
		"ernst":
			if game.current_port_id() == 33 and game.ernst.scene == "contract":
				return "ernst_manor"
	return ""


func _room_key(mode: int, scene: Dictionary) -> Array:
	var key := [game.get_instance_id(), game.location, game.current_port_id(), _facility_slot(),
		game._active_visit.get("visit_id", -1), mode]
	if mode == Interior.Mode.STORY:
		key.append_array([game.ali.scene, game.otto.scene, game.campaign.scene, game.pietro.scene,
			game.ernst.scene, game.finale.scene, game.nagasaki.scene, game.massawa.scene,
			game.pursuit.scene, game.crown.scene, game.tavern_page >= 0, game.farewell_page >= 0,
			game.mother_page >= 0])
	key.append(scene.get("id", ""))
	return key


func _mount_room_stage(interior: Interior, title: String, scene := {}, first_beat := "") -> void:
	var slot := _facility_slot()
	var port := PortUIBridge.port_id(game)
	if game.location == "regional_pier":
		port = _portrait_region()
	var setup := Choreography.facility_setup(slot, port)
	var room := str(scene.get("room_id", setup.get("room_id", "")))
	if room.is_empty():
		_set_interior_art(interior, _room_art(not game.crown.scene.is_empty()), title)
		return
	var key := _room_key(interior.view_mode, scene)
	var facility := interior.view_mode == Interior.Mode.FACILITY
	if not is_instance_valid(_live_stage) or key != _live_room_key:
		var same_visit := is_instance_valid(_live_stage) and key.slice(0, 5) == _live_room_key.slice(0, 5)
		if is_instance_valid(_live_stage):
			_live_stage.queue_free()
		_live_room_key = key
		_live_stage = Stage.new()
		_live_stage.name = "RPGStage"
		_story_beats.clear()
		_story_beat_target = -1
		_story_finish_action = Callable()
		_facility_arrived = false
		_facility_npc_id = ""
		if facility:
			_start_facility_entry(_live_stage, room, port, slot, setup.npc_spots, same_visit)
		else:
			_start_story_walk(_live_stage, room, setup, scene, first_beat)
		if _live_stage._backdrop.texture == null:
			_live_stage.free()
			_live_stage = null
			_live_room_key.clear()
			_set_interior_art(interior, _room_art(not game.crown.scene.is_empty()), title)
			return
	interior.set_live_stage(_live_stage, title)
	if facility:
		interior.set_wings_visible(_facility_arrived)
		interior.set_dialogue_visible(_facility_arrived)
	_add_mask(interior.active_art())


func _start_facility_entry(stage: Stage, room: String, port: String, slot: int, spots: Array, same_visit: bool) -> void:
	stage.play_facility_entry(room, game.captain_id, spots, slot == 6)
	if room == "tavern" and port != "lisbon":
		stage.remove_actor("carlota")
		stage.remove_actor("lucia")
	if room == "manor" and port != "lisbon":
		stage.remove_actor("rocco")
	stage.entry_arrived.connect(_facility_entry_arrived.bind(stage))
	stage.npc_interacted.connect(_facility_npc_interacted.bind(stage))
	stage.door_exited.connect(_facility_door_exited.bind(stage))
	_facility_arrived = not stage.is_motion_busy()
	if not _facility_arrived:
		stage.set_free_walk_enabled(false)
		if same_visit:
			stage.skip_active_walk()


func _facility_entry_arrived(stage: Stage) -> void:
	if stage == _live_stage and is_instance_valid(_interior):
		_facility_arrived = true
		stage.set_free_walk_enabled(not _sail_info_available())
		_interior.set_wings_visible(true)
		_interior.set_dialogue_visible(true)


func _facility_door_exited(stage: Stage) -> void:
	if stage == _live_stage and is_instance_valid(_interior) and _interior.view_mode == Interior.Mode.FACILITY:
		_port_dock_command("context")


func _facility_npc_interacted(id: String, _npc: Dictionary, stage: Stage) -> void:
	if stage != _live_stage or not is_instance_valid(_interior) or _interior.view_mode != Interior.Mode.FACILITY:
		return
	_facility_npc_id = id
	_focus_facility_npc(id)


func _focus_facility_npc(id: String) -> void:
	var speaker := str(_facility_greeting.get("speaker", ""))
	var quote := str(_facility_greeting.get("text", ""))
	if _facility_slot() == 1:
		match id:
			"lucia", "server":
				speaker = "露琪亚" if id == "lucia" else str(game.local_host().get("name", "女招待"))
				quote = "要坐一会儿，聊聊海上的见闻吗？"
			"patron":
				speaker = "水手"
				quote = "船上缺人手的话，可以在这儿招募水手。" if not game.recruitment_port().is_empty() else "有出海的消息，记得来酒馆看看。"
			"carlota":
				speaker = "卡洛塔"
	var portrait := Portraits.for_person(speaker, game.captain_id, _portrait_region())
	_interior.set_facility_speaker(speaker, quote, portrait)


func _start_story_walk(stage: Stage, room: String, setup: Dictionary, scene: Dictionary, first_beat: String) -> void:
	stage.mode = Stage.Mode.STORY
	stage.skip_on_screen = true
	if not stage.load_room(room):
		return
	var steps: Array = scene.get("steps", [])
	if steps.is_empty():
		var definition := Choreography.room_definition(room)
		for npc: Dictionary in setup.npc_spots:
			steps.append(Choreography.npc_place_step(npc))
		if game.ali.scene == "repairs":
			steps.append({"op": "place", "actor": "salim", "sprite": "salim", "cell": [5, 8], "face": "right"})
		steps.append_array([
			{"op": "place", "actor": game.captain_id, "sprite": game.captain_id,
				"cell": definition.door_cell, "face": "up"},
			{"op": "walk", "actor": game.captain_id,
				"path": definition.get("interaction_walk_path", definition.entry_walk_path)},
			{"op": "face", "actor": game.captain_id, "face": definition.interact_face},
		])
	for step: Dictionary in steps:
		if step.op == "beat":
			_story_beats.append(str(step.id))
	stage.beat_reached.connect(_advance_story_beat.bind(stage))
	stage.motion_started.connect(_story_motion_started.bind(stage))
	stage.motion_finished.connect(_story_motion_finished.bind(stage))
	if scene.get("recorded", false):
		_skip_static_dialogue_handoffs(steps)
		for index in range(1, steps.size()):
			if steps[index].get("id") == first_beat and steps[index - 1].op == "replay":
				steps = steps.slice(index - 1)
				break
	stage.play_steps(steps)


func _skip_static_dialogue_handoffs(steps: Array) -> void:
	for index in range(1, steps.size() - 1):
		var replay: Dictionary = steps[index]
		if replay.op != "replay" or steps[index - 1].op != "beat" or steps[index + 1].op != "beat":
			continue
		# Some pauses in the capture span a second or more with the cast holding its pose.
		if replay.last > replay.first and replay.clip._poses_hold(replay.first, replay.last):
			replay.first = replay.last


func _advance_story_beat(beat: String, stage: Stage) -> void:
	if stage != _live_stage or not is_instance_valid(_interior):
		return
	if beat == MDReplay.END_BEAT and _story_finish_action.is_valid():
		var finish := _story_finish_action
		_story_finish_action = Callable()
		_run_story_button.call_deferred(_interior, _story_revision, finish)
		return
	var index := _story_beats.find(beat)
	if index < _story_beat_target:
		stage.resume_beat()
	elif index == _story_beat_target and not stage.is_motion_busy():
		_interior.set_dialogue_visible(true)


func _story_motion_started(stage: Stage) -> void:
	if stage == _live_stage and is_instance_valid(_interior):
		_interior.set_dialogue_visible(false)


func _story_motion_finished(stage: Stage) -> void:
	if stage == _live_stage and is_instance_valid(_interior) and _story_beat_target < 0:
		_interior.set_dialogue_visible(true)


func _show_sea_story(key: String, folder := "story") -> void:
	var interior := _mount_interior(Interior.Mode.STORY, "海上 · " + game.ship_name)
	_set_interior_art(interior, "res://art/%s/%s.png" % [folder, key], game.ship_name)
	_show_dialogue_text(interior)


func _hide_sailing_view() -> void:
	sea.hide()
	if is_instance_valid(hud):
		hud.hide()


func _room_art(crown_story := false) -> String:
	var folder := "lisbon"
	var key: String = PLATES.get(game.location, "pier")
	if game.location == "palace" or (game.location.ends_with("_room")
			and game.seville_slot == 5 and game.current_port_id() == 29):
		return "res://art/story/lisbon_trial.png"
	if crown_story and game.location == "home":
		key = "lisbon_family" if game.crown.stage == 2 else "lisbon_reward"
		folder = "story"
	elif crown_story and game.location == "bordeaux_room" and game.seville_slot == 2:
		folder = "story"
		key = "yard_encounter"
	elif game.location == "bank":
		key = "bank" if game.facility_open(Opening.BANK_SLOT) else "street"
	elif game.location == "massawa" or game.location.ends_with("_room"):
		folder = game.foreign_port()
		var slot := 3 if game.location == "massawa" else game.seville_slot
		key = "room_03" if crown_story and folder == "bordeaux" else _foreign_room_art(slot)
	return "res://art/%s/%s.png" % [folder, key]


func _set_interior_art(interior: Interior, path: String, title: String) -> void:
	var art_path := path if ResourceLoader.exists(path, "Texture2D") else "res://art/lisbon/pier.png"
	interior.set_room_artwork(load(art_path) as Texture2D, title)
	_add_mask(interior.active_art())


func _mount_interior(mode: int, title: String, interior: Interior = null) -> Interior:
	if interior == null:
		interior = Interior.new()
	interior.name = "InteriorView"
	interior.integrated = true
	interior.view_mode = mode
	_interior = interior
	add_child(interior)
	interior.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(interior, _fade.get_index())
	_column.hide()
	_update_interior_crest(interior)
	_update_interior_status(title)
	return interior


func _update_interior_crest(interior: Interior) -> void:
	var owner := game.country_id
	if not game.is_at_sea():
		owner = int(game.economy.port_state(game.current_port_id()).get("owner", owner))
	var crests := ["crest_portugal", "crest_spain", "crest_ottoman", "crest_england", "crest_italy", "crest_netherlands"]
	interior.set_flag_crest(crests[owner] if owner >= 0 and owner < crests.size() else "")


func _remove_interior() -> void:
	if is_instance_valid(_interior):
		_interior.clear_live_stage()
		_retire_page(_interior)
	_interior = null
	_column.show()


func _update_interior_status(title: String) -> void:
	var cargo := "未领船"
	if game._ship:
		var capacity := game.merchant_capacity()
		cargo = "舱 %d/%d" % [capacity - game.merchant_space(), capacity]
	var time := "%s %s" % [game.calendar_text(), Opening.Seville.clock_text(game.seville_tick)]
	if _interior.view_mode == Interior.Mode.STORY:
		time += " · " + _captain_display_name()
	_interior.set_header_status(title, time,
		game.balance, cargo, ceili(game.fleet_supply("food") / 10.0), ceili(game.fleet_supply("water") / 10.0), game._fleet_crew_count())


func _dialogue_parts(text: String) -> PackedStringArray:
	var end := text.find("　")
	if end > 0 and end < 24:
		var head := text.left(end)
		if not _has_dialogue_punctuation(head):
			return PackedStringArray([head, text.substr(end + 1)])
	return PackedStringArray(["", text])


func _has_dialogue_punctuation(head: String) -> bool:
	for mark in "，。！？：、…「」“” ":
		if head.contains(mark):
			return true
	return false


func _story_turns(scene: Dictionary) -> Array[Dictionary]:
	if scene.get("recorded", false):
		var rows := _recorded_story_turns(scene)
		if not rows.is_empty():
			return rows
	if scene.has("dialogue") and not scene.dialogue.is_empty():
		var dialogue := Opening.JoaoDialogue
		var span := dialogue._page_span("opening", game.location, 0)
		if game.location == "manor":
			# The last red-carpet beat includes the captain and Rocco's departure exchange.
			span = [span[0], scene.dialogue["joao.manor.departure"][1]]
		var aliases: Dictionary = dialogue.MAP.data.modules.opening.speaker_aliases
		var rows := StoryPlayer.span_records("joao", span, game.player_names[0], game.player_names[1], {}, aliases)
		if not rows.is_empty():
			for row: Dictionary in rows:
				var message := str(row.id).to_int()
				for beat: String in scene.dialogue:
					var range_ids: Array = scene.dialogue[beat]
					if message >= int(range_ids[0]) and message <= int(range_ids[1]):
						row["beat"] = beat
						break
			return rows
	var turns: Array[Dictionary] = []
	for line in game.narrative_text().split("\n"):
		var parts := _dialogue_parts(line)
		if turns.is_empty() or not parts[0].is_empty():
			turns.append({"speaker": parts[0], "text": parts[1]})
		else:
			turns[-1].text += "\n" + parts[1]
	return turns


func _recorded_story_turns(scene: Dictionary) -> Array[Dictionary]:
	var captain := game.captain_id
	var names: Array = StoryPlayer.DEFAULT_NAMES[captain]
	var aliases := {}
	var span: Array = []
	if captain == "joao":
		names = game.player_names
		aliases = Opening.JoaoDialogue.MAP.data.modules.opening.speaker_aliases
		if game.farewell_page >= 0:
			span = Opening.JoaoDialogue._page_span("opening", "farewell", game.farewell_page)
	elif not scene.has("introduction"):
		var model: Variant = {"otto": game.otto, "catalina": game.campaign, "ali": game.ali,
			"pietro": game.pietro, "ernst": game.ernst}[captain]
		names = model.player_names
		span = StoryPlayer.page_span(model.STORY_MAP.data.scenes, model.scene, model.page)
	var turns: Array[Dictionary] = []
	if span.is_empty():
		for step: Dictionary in scene.steps:
			if step.op == "beat" and str(step.id).is_valid_int():
				var id := int(step.id)
				turns.append_array(StoryPlayer.span_records(captain, [id, id], names[0], names[1], {}, aliases))
	else:
		turns = StoryPlayer.span_records(captain, span, names[0], names[1], {}, aliases)
	for row: Dictionary in turns:
		row["beat"] = row.id
	return turns


func _show_dialogue_text(interior: Interior) -> void:
	_show_story_turn(interior, _story_turns({}), 0)
	_add_mask(interior._story_portrait, true)


func _show_story_turn(interior: Interior, turns: Array[Dictionary], index: int, introduction := "") -> void:
	if interior != _interior:
		return
	_story_revision += 1
	var revision := _story_revision
	var row := turns[index]
	var beat := str(row.get("beat", ""))
	if _live_room_key.size() > 6 and _live_room_key[-1] == "ernst_manor":
		beat = "ernst.amsterdam.staten" if game.ernst.page >= 19 else "ernst.amsterdam.mercator"
	var speaker := str(row.speaker)
	var text := str(row.text)
	var prize := game.finale.prize_summary()
	if index == 0 and not prize.is_empty():
		text = prize + "\n" + text
	var portrait: Texture2D = row.get("portrait")
	if portrait == null:
		portrait = Portraits.for_person(speaker, game.captain_id, _portrait_region())
	interior.update_story_dialogue_in_place(speaker, text, portrait)
	var side := interior.story_actions()
	var focus := get_viewport().gui_get_focus_owner()
	var refocus := is_instance_valid(focus) and side.is_ancestor_of(focus)
	for old_action in side.get_children():
		side.remove_child(old_action)
		old_action.queue_free()
	if index < turns.size() - 1:
		_button(side, "继续", _invoke_story_button.bind(interior, revision,
			_show_story_turn.bind(interior, turns, index + 1, introduction)), true)
	else:
		_add_story_actions(interior, revision, introduction)
	if refocus:
		interior._focus_story_actions.call_deferred()
	if not is_instance_valid(_live_stage) or not interior.is_ancestor_of(_live_stage):
		interior.set_dialogue_visible(true)
		return
	_story_beat_target = _story_beats.find(beat)
	if not _live_stage.is_motion_busy():
		if _story_beat_target < 0 or _live_stage.current_beat == beat:
			interior.set_dialogue_visible(true)
		elif not _live_stage.current_beat.is_empty():
			_advance_story_beat(_live_stage.current_beat, _live_stage)


func _add_story_actions(interior: Interior, revision: int, introduction: String) -> void:
	var side := interior.story_actions()
	var introducing := not introduction.is_empty()
	var actions := [{"id": "continue_replay", "label": "继续"}] if introducing else game.actions()
	var grid: GridContainer
	for action_index in actions.size():
		var action: Dictionary = actions[action_index]
		var id := str(action.id)
		var callback := _finish_facility_introduction.bind(introduction) if introducing else _act.bind(id)
		var name_entry: LineEdit
		if game.campaign.scene == "seizure" and game.campaign.page == game.campaign.FLAGSHIP_NAMING_PAGE:
			_label(side, "旗舰船名", 14, InteriorTheme.COL_CRIMSON)
			name_entry = LineEdit.new()
			name_entry.text = game.campaign.chosen_ship
			callback = func():
				if not name_entry.text.strip_edges().is_empty():
					game.campaign.chosen_ship = name_entry.text.strip_edges()
					_act(id)
		elif id == "take_prize" or (id.begins_with("finale_prize_") and id != "finale_prize_skip"):
			_label(side, "船名", 14, InteriorTheme.COL_CRIMSON)
			name_entry = LineEdit.new()
			if id == "take_prize":
				name_entry.text = "拉·雷亚尔号"
			else:
				name_entry.placeholder_text = "留空沿用船型名"
			callback = func(): _act(id, name_entry.text)
		if name_entry != null:
			name_entry.max_length = 24
			side.add_child(name_entry)
		var run := _invoke_story_button.bind(interior, revision, _finish_story_turn.bind(callback))
		var button: Button
		if actions.size() > 1:
			if grid == null:
				grid = interior.create_action_tile_grid(side, 2)
			button = interior.add_action_tile(grid, action.label, run, action_index == 0)
		else:
			button = _button(side, action.label, run, true)
			button.custom_minimum_size = Vector2(114, 44)
		if name_entry != null:
			name_entry.text_submitted.connect(func(_value: String): button.pressed.emit())


func _invoke_story_button(interior: Interior, revision: int, callback: Callable) -> void:
	if interior != _interior or revision != _story_revision or revision == _story_pending_revision \
			or not interior._story_dialogue.is_visible_in_tree():
		return
	if is_instance_valid(_live_stage) and interior.is_ancestor_of(_live_stage) and _live_stage.is_motion_busy():
		return
	_story_pending_revision = revision
	_run_story_button.call_deferred(interior, revision, callback)


func _run_story_button(interior: Interior, revision: int, callback: Callable) -> void:
	if interior == _interior and revision == _story_revision:
		_story_pending_revision = -1
		callback.call()


func _finish_story_turn(callback: Callable) -> void:
	if is_instance_valid(_live_stage) and _interior.is_ancestor_of(_live_stage) and _story_beats.size() >= 2 \
			and _story_beats[-1] == MDReplay.END_BEAT and _live_stage.current_beat == _story_beats[-2]:
		_story_finish_action = callback
		_live_stage.resume_beat()
	else:
		callback.call()


func _finish_facility_introduction(scene_id: String) -> void:
	_completed_replays[scene_id] = true
	_render()


func _add_recruitment(side: VBoxContainer) -> void:
	var price := game.hire_price()
	_label(side, "普通水手　每人 %d 金币" % price, 17)
	var vessel := OptionButton.new()
	vessel.name = "SailorDestination"
	vessel.add_item("旗舰 · %s　%d / %d" % [game.ship_name, game.sailors, game.sailor_capacity(0)])
	for index in game.fleet_prizes.size():
		var ship: Dictionary = game.fleet_prizes[index]
		vessel.add_item("%d 号船 · %s　%d / %d" % [index + 2, ship.name, ship.staff, game.sailor_capacity(index + 1)])
	vessel.disabled = game.fleet_prizes.is_empty()
	vessel.fit_to_longest_item = false
	vessel.clip_text = true
	vessel.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	side.add_child(vessel)
	var quantity := SpinBox.new()
	quantity.name = "SailorQuantity"
	quantity.min_value = 1
	quantity.max_value = maxi(1, game.hire_limit())
	quantity.value = 1
	quantity.update_on_text_changed = true
	var recruit := func():
		var count := int(quantity.value)
		if game.hire_sailors(count, vessel.selected):
			_render()
			_save_receipt("已雇用 %d 名水手。" % count)
	var hire := _add_counter_tile(side, quantity, "雇用水手 · %d 金币" % price, recruit, "icon_crew")
	hire.name = "RecruitSailors"
	hire.disabled = game.hire_limit() < 1
	vessel.item_selected.connect(func(index: int):
		var limit := game.hire_limit(index)
		quantity.max_value = maxi(1, limit)
		hire.disabled = limit < 1
	)
	quantity.value_changed.connect(func(value: float): hire.text = "雇用水手 · %d 金币" % (int(value) * price))


func _add_counter_tile(side: VBoxContainer, amount: SpinBox, label: String, callback: Callable, icon: String) -> Button:
	if is_instance_valid(_interior) and _interior.is_ancestor_of(side):
		var grid := _interior.create_action_tile_grid(side, 2)
		amount.custom_minimum_size = Vector2(90, 40)
		amount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		amount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(amount)
		return _interior.add_action_tile(grid, label, callback, true, icon)
	var row := HBoxContainer.new()
	side.add_child(row)
	return _add_quantity_action(row, amount, 90, label, callback, true)


func _add_donation_counter(side: VBoxContainer) -> void:
	var amount := SpinBox.new()
	amount.name = "ChurchDonation"
	amount.max_value = game.balance
	amount.suffix = "金币"
	amount.update_on_text_changed = true
	_add_counter_tile(side, amount, "捐款", func(): _act("worship_donate", "", 8, int(amount.value)), "icon_church")


func _show_officer_roster(recruiting := false) -> void:
	var metrics := PortLayout.compute(get_viewport_rect().size)
	var inset := Vector2(maxf(metrics.safe_left, metrics.safe_right) + 12.0,
		maxf(metrics.safe_top, metrics.safe_bottom) + 8.0)
	var popup_size := (get_viewport_rect().size - inset * 2.0).min(Vector2(1024, 512))
	var body := _open_port_popup("", popup_size)
	var panel := OfficerPanel.new()
	panel.name = "OfficerAssignmentPanel"
	panel.open_roster(_officer_roster_snapshot(), recruiting)
	body.add_child(panel)
	panel.action_requested.connect(_handle_officer_action.bind(panel))
	if not recruiting:
		_menu_button(body, "航海士薪金", _open_officer_payroll, 44).name = "OfficerWagesButton"
	(panel.find_child("CloseOfficerRoster", true, false) as Button).grab_focus()


func _officer_roster_snapshot() -> Dictionary:
	var snapshot := game.officer_roster_snapshot()
	snapshot.members[0].name = _captain_display_name()
	return snapshot


func _open_officer_payroll() -> void:
	var body := _open_ledger("航海士薪金", "OfficerWagesPanel", Vector2(500, 0))
	_ledger_text(body, "每月支出　%d 金币" % game.recruit_roster.monthly_wages(), 17, InteriorTheme.COL_CRIMSON)
	var rows := _ledger_rows(body)
	for officer: Dictionary in _officer_roster_snapshot().members:
		_ledger_text(rows, "%s　月薪 %d 金币" % [officer.name, officer.salary])
	_ledger_back(body, _show_officer_roster)


func _handle_officer_action(action: String, payload: Dictionary, panel: OfficerPanel) -> void:
	if not is_instance_valid(_port_popup) or not _port_popup.is_ancestor_of(panel):
		return
	match action:
		"close":
			_close_port_popup()
		"crew_allocation":
			_open_crew_allocation()
		_:
			var applied: bool
			if game.is_at_sea() and action in ["assign_crew_officer", "relieve_officer"]:
				var result := _runtime_bridge.execute_sea_command(game, "assign_officer", {
					"officer_id": payload.officer_id, "ship_id": payload.get("vessel_id", "flagship"),
					"role": "reserve" if action == "relieve_officer" else payload.post}, sea)
				applied = result.ok
			else:
				applied = game.apply_officer_action(action, payload)
			if applied:
				_save_receipt("")
			else:
				game.consume_notice()
			panel.populate(_officer_roster_snapshot())


func _pause_for_sea_window(window: Window) -> void:
	var helm := sea
	helm.dialogue_paused = true
	window.tree_exiting.connect(func():
		if is_instance_valid(helm):
			helm.dialogue_paused = false
	)


func _open_sea_commands(initial_page: String) -> void:
	if game == null or not game.is_at_sea() or not is_instance_valid(sea) or sea.dialogue_paused:
		return
	var panel := SeaPanel.new()
	panel.name = "SeaCommandsPanel"
	panel.populate(_sea_command_snapshot())
	panel.roster_actions = {"crew": _open_sea_roster.bind(false), "officers": _open_sea_roster.bind(true)}
	panel.command_requested.connect(_run_sea_command)
	panel.closed.connect(_close_sea_commands)
	_sea_commands_panel = panel
	sea.dialogue_paused = true
	add_child(panel)
	panel.open_over(_column, initial_page)
	_refresh_sailing_layout()


func _sea_command_snapshot() -> Dictionary:
	var snapshot := _runtime_bridge.sea_commands_snapshot(game, sea)
	snapshot.status.days_at_sea = _voyage_day()
	var destinations: Array[Dictionary] = []
	var port := sea._nearby_port()
	if port >= 0:
		var site: Dictionary = game.discoveries.PORTS.data[port]
		destinations.append({"id": port, "name": site.name, "kind": "port"})
	if sea.nearby_village >= 0:
		var village: Dictionary = game.discoveries.VILLAGES.data[sea.nearby_village - game.discoveries.FIRST_VILLAGE_ID]
		destinations.append({"id": sea.nearby_village, "name": village.name, "kind": "village"})
	snapshot.destinations = destinations
	if sea.can_engage():
		snapshot.mission_contact = {"name": sea.fleet_name(), "action": "signal" if sea.mission_fleet_id == 15 else "attack"}
	return snapshot


func _close_sea_commands() -> void:
	if not is_instance_valid(_sea_commands_panel):
		return
	_retire_page(_sea_commands_panel)
	_sea_commands_panel = null
	if is_instance_valid(sea):
		sea.dialogue_paused = false
		_refresh_sailing_layout()


func _open_sea_roster(officers: bool) -> void:
	_close_sea_commands()
	if officers:
		_show_officer_roster()
	else:
		_open_crew_allocation()


func _run_sea_command(command: String, payload: Dictionary) -> void:
	if not is_instance_valid(_sea_commands_panel) or not is_instance_valid(sea):
		return
	if command == "port_travel":
		var port := int(payload.get("id", -1))
		if payload.get("kind") == "port" and port >= 0 and port == sea._nearby_port():
			_close_sea_commands()
			_prompt_port_dock(port, str(game.discoveries.PORTS.data[port].name))
		elif payload.get("kind") == "village" and port >= 0 and port == sea.nearby_village:
			_close_sea_commands()
			sea._visit_nearby_village()
		return
	if command == "mission_contact":
		if sea.can_engage():
			_close_sea_commands()
			sea.request_dock()
		return
	var before := game._sea_days * Opening.DAY_TICKS + game.seville_tick
	var result := _runtime_bridge.execute_sea_command(game, command, payload, sea)
	if result.has("battle_engine"):
		_close_sea_commands()
		_start_negotiated_battle(result.battle_engine, int(result.battle.opponent_fleet.nation))
		return
	if result.get("code") == "rations_set":
		game.sea_ration_percent = {"food": result.endurance.food.percent, "water": result.endurance.water.percent}
	if result.ok and command not in ["lookout", "survey", "inspect_fleet", "negotiate_greet"]:
		var elapsed := game._sea_days * Opening.DAY_TICKS + game.seville_tick - before
		if elapsed > 0:
			_advance_sea_fleets(elapsed)
		if game.voyage_lost or game.sea_event_active or not game.pending_forecast.is_empty() or not game._port_interaction_available():
			_close_sea_commands()
			var position := sea.ship_state()
			_render()
			if is_instance_valid(sea):
				sea.restore_ship(position)
			_autosave()
			return
		_refresh_sailing_status()
		_autosave()
	var snapshot := _sea_command_snapshot()
	snapshot.message = result.message
	if result.get("code") == "chart_read" and result.has("position"):
		snapshot.chart = {"name": Opening.Outfitter.item(result.item_id).name, "position": result.position}
	elif result.get("code") == "time_read":
		snapshot.message = Opening.Seville.clock_text(result.tick)
	_sea_commands_panel.populate(snapshot)


func _start_negotiated_battle(engine: NegotiatedBattle.HexBattle, enemy_nation: int) -> void:
	sea.dialogue_paused = true
	_hide_sailing_view()
	_column.process_mode = Node.PROCESS_MODE_DISABLED
	_column.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_negotiated_battle = NegotiatedBattle.new()
	_negotiated_battle.name = "NegotiatedFleetBattle"
	_negotiated_battle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_negotiated_battle)
	_negotiated_battle.open_battle(engine, game.captain_id)
	_negotiated_battle.settlement_requested.connect(_settle_negotiated_battle.bind(enemy_nation))
	_add_mask(_negotiated_battle)
	_update_display()
	music.set_context(page, game, true)


func _settle_negotiated_battle(enemy_nation: int) -> void:
	if _negotiated_settlement == null:
		var world := _runtime_bridge.sync_from_legacy(game, sea)
		# A reloaded voyage still owns the captured vessels stored in port.
		world.next_ship_id = game.next_captured_vessel_sequence(world.next_ship_id)
		var report := _negotiated_battle.apply_result(world)
		if not report.ok:
			_negotiated_battle.settlement_failed("当前无法结算这场海战。")
			return
		_negotiated_settlement = world
		_negotiated_receipt = report
	if not _runtime_bridge.sync_back_to_legacy(game, _negotiated_settlement):
		_negotiated_battle.settlement_failed("航程状态暂时无法同步，请重新确认海战结算。")
		return
	var receipt: String
	match _negotiated_receipt.outcome:
		"win":
			game.court.record_naval_victory(enemy_nation)
			if game.captain_id == "catalina":
				game.campaign.ordinary_win()
			var prizes := _negotiated_receipt.prizes.filter(func(prize: Dictionary) -> bool: return prize.action == "recruit") as Array
			receipt = "海战获胜，实收 %d 金币，接收 %d 艘缴获船。" % [_negotiated_receipt.gold, prizes.size()]
		"loss": receipt = "旗舰战败，海战损失已登记。"
		"retreat": receipt = "舰队已撤离，海战损失已登记。"
		_: receipt = "双方休战，海战损失已登记。"
	game.consume_notice()
	_close_negotiated_battle()
	music.set_context(page, game)
	if game.voyage_lost:
		_render()
	else:
		_refresh_sailing_status()
	_save_receipt(receipt)


func _close_negotiated_battle() -> void:
	if not is_instance_valid(_negotiated_battle):
		return
	_retire_page(_negotiated_battle)
	_negotiated_battle = null
	_negotiated_settlement = null
	_negotiated_receipt.clear()
	_column.process_mode = Node.PROCESS_MODE_INHERIT
	_column.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if is_instance_valid(sea):
		sea.dialogue_paused = false
		sea.show()
		_refresh_sailing_layout()


func _open_voyage_chart() -> void:
	if game.is_at_sea() and (not is_instance_valid(sea) or sea.dialogue_paused): return
	var chart_window := preload("res://cartography_window.gd").new()
	chart_window.name = "VoyageChartWindow"
	add_child(chart_window)
	if game.is_at_sea():
		_pause_for_sea_window(chart_window)
	chart_window.open_chart(game.chart)


## Mounts the port UI over the Lisbon street page. Falls back to the side-view
## street walker (return false) when this port has no MD town dataset, so old
## ports and foreign towns keep working untouched.
const FACILITY_PAGES := ["market", "shop", "guild", "bank", "inn", "yard", "church",
	"palace", "pier", "home", "manor", "regional_pier"]
const FACILITY_ICONS := {
	0: "icon_market", 1: "icon_tavern", 2: "icon_shipyard", 3: "icon_pier",
	4: "icon_tavern", 5: "icon_palace", 6: "icon_guild", 7: "icon_chart",
	8: "icon_bank", 9: "icon_itemshop", 10: "icon_church", 11: "icon_guild",
}
const FACILITY_KEYS := ["market", "tavern", "shipyard", "pier", "inn", "palace", "guild",
	"home", "bank", "outfitter", "church", "fortune"]


func _facility_slot() -> int:
	if game.location == "regional_pier": return 3
	return Opening._room_slot(game.location, game.seville_slot)


func _portrait_region() -> String:
	if game.location == "regional_pier":
		var port: Variant = Opening.TOWN_IDS.find_key(game.current_port_id())
		return str(port) if port != null else ""
	return game.foreign_port()


func _is_facility() -> bool:
	return game != null and (game.location in FACILITY_PAGES or game.location.ends_with("_room"))


func _sync_facility_dock() -> void:
	var embedded := is_instance_valid(_interior) and _interior.view_mode == Interior.Mode.FACILITY
	if not _is_facility() or (not embedded and (page == "play" or not _body)):
		if is_instance_valid(_facility_dock):
			_retire_page(_facility_dock)
		_facility_dock = null
		return
	if is_instance_valid(_facility_dock):
		return
	var dock := PortDockScene.new()
	dock.embedded = true
	_facility_dock = dock
	var host: Control = _interior.facility_dock_host() if embedded else _body
	host.add_child(dock)
	dock.visible = embedded
	dock.command.connect(_port_dock_command)


func _port_dock_command(id: String) -> void:
	var ids := _action_ids()
	if "host_leave" in ids:
		_act("host_leave")
		ids = _action_ids()
	elif "cancel_partner" in ids:
		_act("cancel_partner")
		ids = _action_ids()
	if game.location == "regional_pier":
		if id == "sail" and "sail" in ids:
			_act("sail")
		elif "enter_harbor_town" in ids:
			_act("enter_harbor_town")
			if id == "quicknav" and is_instance_valid(port_ui):
				port_ui.open_quick_directory()
		return
	if id == "sail" and "sail" in ids:
		_act("sail")
		return
	_act("back")
	if id == "quicknav" and is_instance_valid(port_ui):
		port_ui.open_quick_directory()
		return
	var town_actions := _action_ids()
	if id in ["fleet", "sail"]:
		var pier := "pier" if "pier" in town_actions else "door_3"
		if pier in town_actions: _act(pier)
	elif id == "logbook":
		var inn := "inn" if "inn" in town_actions else "door_1"
		if inn in town_actions: _act(inn)


func _action_ids() -> Array[String]:
	var ids: Array[String] = []
	for entry: Dictionary in game.actions():
		ids.append(str(entry.get("id", "")))
	return ids


func _mount_port_ui(parent: Control) -> bool:
	var pid := PortUIBridge.port_id(game)
	if not PortUIBridge.has_md_town(pid):
		return false
	if is_instance_valid(port_ui):
		_retire_page(port_ui)
		port_ui = null
	var ui := PortUIScene.instantiate() as PortUI
	if ui == null:
		return false
	ui.port_id = pid
	ui.player_dir = _street_facing
	ui.show_dpad = show_dpad
	parent.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var live_state := PortUIBridge.live_state(game, street_cell)
	live_state.captain_name = _captain_display_name()
	ui.bind_live_state(live_state)
	_add_mask(ui._town_map_rect, true)
	ui.facility_opened.connect(func(fid: String) -> void:
		var action := _town_facility_action(fid)
		if not action.is_empty():
			_act(action)
	)
	ui.street_action_requested.connect(_act)
	ui.closed_door_requested.connect(_act)
	ui.dpad_visibility_changed.connect(_set_dpad_preference)
	ui.purchase_handler = func(item: Dictionary) -> void:
		if not game._at_outfitter():
			_act(_town_facility_action("shop"))
		var action := str(item.get("action", ""))
		if not action.is_empty():
			_act(action)
	ui.depart_requested.connect(func(_state: Dictionary) -> void:
		_act(_town_facility_action("pier"))
	)
	port_ui = ui
	return true


func _town_facility_action(facility: String) -> String:
	if game.location == "street":
		return "go_home" if PortUIBridge.facade_id(facility) == "home" else ""
	return PortUIBridge.facility_action(facility, game.location in Opening.FOREIGN_TOWNS)


## Mounts the portolan touch HUD over the sea chart and wires it to the voyage.
## The touch profile shows SailingHUD in place of the desktop chart commands.
func _mount_touch_hud() -> void:
	if is_instance_valid(hud_bridge):
		hud_bridge.queue_free()
		hud_bridge = null
	if is_instance_valid(hud):
		hud.queue_free()
		hud = null
	var packed := load("res://hud/scenes/SailingHUD.tscn") as PackedScene
	if packed == null:
		return
	hud = packed.instantiate() as SailingHUD
	if hud == null:
		return
	hud.host_area = sea
	_body.add_child(hud)
	hud_bridge = HudBridge.new()
	add_child(hud_bridge)
	if not hud_bridge.bind(hud, sea, game):
		hud.queue_free()
		hud = null
		return
	hud_bridge.chart_requested.connect(_open_voyage_chart)
	hud_bridge.sea_commands_requested.connect(_open_sea_commands)
	hud_bridge.dock_requested.connect(func() -> void:
		if is_instance_valid(sea):
			sea.request_dock()
	)

func _refresh_sailing_layout() -> void:
	if not is_instance_valid(sea):
		return
	var show_hud := is_instance_valid(hud) and PortLayout.compute(get_viewport_rect().size).is_touch_profile \
		and sea.is_visible_in_tree() and not is_instance_valid(_sea_dialogue) \
		and not is_instance_valid(_sea_commands_panel) and not is_instance_valid(_port_popup)
	if is_instance_valid(hud):
		hud.visible = show_hud
	if is_instance_valid(_sea_chart_button):
		_sea_chart_button.visible = not show_hud
	if is_instance_valid(_sea_watch_button):
		_sea_watch_button.offset_top = 110 if show_hud else 10
		_sea_watch_button.offset_bottom = 152 if show_hud else 44
	if is_instance_valid(_sea_shore_button):
		_sea_shore_button.offset_top = -110 if show_hud else -58
		_sea_shore_button.offset_bottom = -62 if show_hud else -10
	sea._hint.position.y = 64 if show_hud else 8
	_sailing_status.visible = not show_hud
	sea._dock_button.visible = not show_hud
	sea._dock_button.offset_top = -110 if show_hud else -58
	sea._dock_button.offset_bottom = -62 if show_hud else -10
	sea._fleet_button.offset_top = sea._dock_button.offset_top
	sea._fleet_button.offset_bottom = sea._dock_button.offset_bottom
	sea._village_button.offset_top = -156 if show_hud else -104
	sea._village_button.offset_bottom = -114 if show_hud else -62


func _on_sailing(distance: float) -> void:
	var state := sea.ship_state()
	game.chart.observe(Vector2(state.x, state.y))
	var found := game.discoveries.scan(Vector2(state.x, state.y))
	if not sea.clocked_motion:
		var before := game._sea_days*48 + game.seville_tick
		game.sail_distance(distance)
		_advance_sea_fleets(game._sea_days*48 + game.seville_tick - before)
	if game.captain_id == "otto" and game.otto.target.x >= 0 and sea.mission_fleet_position != game.otto.target:
		sea.mission_fleet_id = 1001
		sea.mission_fleet_label = game.otto.mission_name()
		sea.mission_fleet_position = game.otto.target
		sea._update_dock()
		sea.queue_redraw()
	_report_sea_sightings(found)
	_after_sea_time(sea.clocked_motion)

func _report_sea_sightings(found: Array[Dictionary]) -> void:
	if found.is_empty(): return
	var names := PackedStringArray()
	var gain := 0
	for site: Dictionary in found:
		names.append(site.name)
		gain += int(site.fame)
	sea.show_discovery("发现%s　冒险声望 +%d" % ["、".join(names), gain])
	_autosave()

func _at_anchor(ticks: int) -> void:
	if not is_instance_valid(sea) or sea.dialogue_paused:return
	var before := game._sea_days*48 + game.seville_tick
	game.pass_sea_ticks(ticks)
	_advance_sea_fleets(game._sea_days*48 + game.seville_tick - before)
	if not game.sailing_weather.storm and not game.voyage_lost:
		var reach := game.sea_lookout_reach()
		var intuition := game.sea_lookout_intuition()
		var roll := posmod(hash(Vector3i(game._bank_elapsed_days, game.seville_tick, game.sailing_weather.seed)), 200)
		_report_sea_sightings(game.discoveries.scan(sea._ship, reach, intuition, roll))
	_after_sea_time()

func _advance_sea_fleets(ticks:int) -> void:
	if ticks > 0:
		var end := game._sea_days * 48 + game.seville_tick
		var wind := (game.sailing_weather.direction << 3) | game.sailing_weather.strength
		game.fleet_contacts.sail_ticks(end-ticks,ticks,Vector2i(sea._ship.floor()),wind)
		sea._update_fleet_button()
		sea.queue_redraw()
	if game.captain_id != "catalina" or game.campaign.stage != game.Catalina.PEROT_FIGHT:return
	game.campaign.pursue(sea._ship,ticks)
	sea.mission_fleet_position = game.campaign.target
	sea._update_dock()
	sea.queue_redraw()

func _after_sea_time(observe_weather := true) -> void:
	if observe_weather:
		game.update_sailing_weather(sea._ship)
	if game.voyage_lost:
		_render()
		_autosave()
	else:
		_refresh_sailing_status()
		if (not game.campaign.scene.is_empty() or not game.ali.scene.is_empty()) and not sea.dialogue_paused:
			var position := sea.ship_state()
			_render()
			sea.restore_ship(position)
			_autosave()
			return
		if (game.sea_event_active or not game.pending_forecast.is_empty()) and not sea.dialogue_paused:
			_sync_sea_event()
			_autosave()


func _open_shore() -> void:
	if not is_instance_valid(sea) or sea.dialogue_paused: return
	var helm := sea
	helm.dialogue_paused = true
	var shore := preload("res://shore_exploration.gd").new()
	shore.name = "ShoreCamp"
	helm.add_child(shore)
	var position := helm.ship_state()
	shore.open(game,Vector2(position.x,position.y))
	shore.searched.connect(_autosave)
	shore.closed.connect(func():
		helm.dialogue_paused = false
		helm.remove_child(shore)
		shore.queue_free()
	)
	shore.waited.connect(func(ticks: int):
		var before := game._sea_days*48 + game.seville_tick
		game.pass_sea_ticks(ticks)
		_advance_sea_fleets(game._sea_days*48 + game.seville_tick - before)
		if game.sea_event_active or game.voyage_lost or not game.campaign.scene.is_empty() or not game.ali.scene.is_empty() or not game.otto.scene.is_empty():
			game.leave_camp()
			shore.closed.emit()
			_after_sea_time(false)
		else:
			_refresh_sailing_status()
	)

func _visit_village(site_id: int) -> void:
	if game.sea_event_active or not game.discoveries.enter_village(site_id): return
	_show_village()
	_autosave()


@warning_ignore("integer_division")
func _finding_picture(site: int) -> Texture2D:
	# prefer the redrawn 128x128 plate, then the per-id original icon, then the
	# packed atlas, so an older checkout still renders
	var painted := "res://art/discovery_art/%d.png" % site
	if ResourceLoader.exists(painted):
		return load(painted) as Texture2D
	var path := "res://art/discoveries/%d.png" % site
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	var row := site - game.discoveries.FIRST_VILLAGE_ID
	var picture := AtlasTexture.new()
	picture.atlas = FINDING_ICONS
	picture.region = Rect2i(row%10*32,row/10*32,32,32)
	return picture


func _show_village(message := "") -> void:
	if is_instance_valid(_village_panel):
		sea.remove_child(_village_panel)
		_village_panel.queue_free()
	sea.dialogue_paused = true
	_village_panel = PanelContainer.new()
	sea.add_child(_village_panel)
	_village_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var choices := VBoxContainer.new()
	_village_panel.add_child(choices)
	_label(choices, "村落", 24, InteriorTheme.COL_CRIMSON)
	if game.raid_food>0:
		if not message.is_empty():_label(choices,message,18)
		_label(choices,"待装粮食　%d 桶"%game.raid_food,18)
		var ships := OptionButton.new()
		for index in game.cargo_ships():
			var ship_name: String = game.ship_name if index==0 else game.fleet_prizes[index-1].name
			ships.add_item("%s　空舱 %d 桶"%[ship_name,game.ship_hold_space(index)],index)
		choices.add_child(ships)
		var barrels := SpinBox.new()
		barrels.name="RaidFoodAmount"
		choices.add_child(barrels)
		var load_food := _button(choices,"装入粮食",func():
			if game.load_raid_food(ships.get_selected_id(),int(barrels.value)):
				_show_village("粮食已装船。")
				_refresh_sailing_status()
				_autosave()
		)
		var update_amount := func(_row: int):
			barrels.max_value=mini(game.raid_food,game.ship_hold_space(ships.get_selected_id()))
			barrels.value=barrels.max_value
			load_food.disabled=barrels.max_value<1
		ships.item_selected.connect(update_amount)
		update_amount.call(0)
		_button(choices,"放弃剩余粮食",func():
			game.raid_food=0
			_show_village()
			_autosave()
		)
		return
	var site: int = game.discoveries.village_id
	if game.discoveries.has_finding(site):
		var row := HBoxContainer.new()
		choices.add_child(row)
		var image := TextureRect.new()
		image.name = "FindingPicture"
		image.texture = _finding_picture(site)
		image.custom_minimum_size = Vector2(64,64)
		image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.add_child(image)
		var record: Dictionary = game.discoveries.VILLAGES.data[site-game.discoveries.FIRST_VILLAGE_ID]
		_label(row, record.finding, 22)
		var name_ja := str(record.get("name_ja", ""))
		if not name_ja.is_empty():
			_label(row, name_ja, 16)
	if not message.is_empty(): _label(choices, message, 18)
	_button(choices, "探索", _explore_village)
	_button(choices, "款待村民 · 2 桶粮食", _entertain_village).disabled = not game.cargo_ships().any(func(index):return game.ship_supply(index,"food")>=20)
	_button(choices,"掠夺粮食",_confirm_village_raid)
	_button(choices,"等待",_wait_in_village)
	_button(choices, "返回船上", _leave_village)


func _explore_village() -> void:
	var result := game.explore_village()
	var message := ""
	match result.status:
		"found":
			message = "发现了%s。" % result.finding
			if result.crew_lost > 0: message += " 失去 %d 名水手。" % result.crew_lost
		"already_found": message = "已记录：%s。" % result.finding
		"need_hospitality": message = "村民还不愿透露消息。"
		_: message = "船上没有可以出发的水手。"
	_refresh_sailing_status()
	_show_village(message)
	_autosave()


func _entertain_village() -> void:
	if not game.entertain_village():return
	_refresh_sailing_status()
	_show_village("村民接受了款待。")
	_autosave()


func _confirm_village_raid() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title="掠夺粮食"
	dialog.dialog_text="要从村民手里抢夺粮食吗？"
	dialog.ok_button_text="掠夺"
	dialog.cancel_button_text="取消"
	dialog.confirmed.connect(func():
		var result := game.raid_village()
		if result.is_empty():return
		var note := "夺得了 %d 桶粮食。"%result.food
		if result.lost>0:note += " 村民反击，损失了 %d 名水手。"%result.lost
		_show_village(note)
		_refresh_sailing_status()
		_autosave()
	)
	dialog.visibility_changed.connect(func():if not dialog.visible:dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()


func _wait_in_village() -> void:
	_clear(_village_panel)
	var choices:=VBoxContainer.new()
	_village_panel.add_child(choices)
	var clock:=_label(choices,game.Seville.clock_text(game.seville_tick),22)
	_button(choices,"停止等待",func():_show_village();_autosave())
	var timer:=Timer.new()
	choices.add_child(timer)
	timer.wait_time=Sea.HALF_HOUR_SECONDS
	timer.timeout.connect(func():
		if not get_window().has_focus():return
		var before:int=game._sea_days*48+game.seville_tick
		game.pass_sea_ticks(1)
		_advance_sea_fleets(game._sea_days*48+game.seville_tick-before)
		if game.sea_event_active or game.voyage_lost or not game.campaign.scene.is_empty() or not game.ali.scene.is_empty() or not game.otto.scene.is_empty():
			_leave_village()
			_after_sea_time(false)
			return
		clock.text=game.Seville.clock_text(game.seville_tick)
		_refresh_sailing_status()
	)
	timer.start()


func _leave_village() -> void:
	game.discoveries.leave_village()
	sea.remove_child(_village_panel)
	_village_panel.queue_free()
	_village_panel = null
	sea.dialogue_paused = false
	_autosave()


func _begin_weather_report() -> void:
	_sync_sea_event()
	_autosave()


func _sync_sea_event() -> void:
	var reporter: Dictionary = {}
	if not game.pending_forecast.is_empty():
		reporter = game.weather_reporter()
		if reporter.is_empty(): game.pending_forecast = ""
	sea.dialogue_paused = game.sea_event_active or not reporter.is_empty()
	if not sea.dialogue_paused:
		if is_instance_valid(_sea_dialogue):
			_remove_interior()
			_sea_dialogue = null
			_refresh_sailing_layout()
		return
	if not is_instance_valid(_sea_dialogue):
		var event_view := preload("res://sea_dialogue.gd").new()
		_sea_dialogue = _mount_interior(Interior.Mode.STORY, "海上 · " + game.ship_name, event_view)
		_set_interior_art(event_view, "res://art/story/massawa_sortie.png", game.ship_name)
		_add_mask(event_view.portrait, true)
		event_view.continued.connect(_continue_sea_event)
		if is_instance_valid(hud):
			hud.hide()
		_update_display()
	if not game.sea_event_active:
		_sea_dialogue.show_page(reporter.name, "", game.weather_report_text(game.pending_forecast, reporter), reporter)
		return
	_sea_dialogue.show_page(game.sea_event_speaker(), game.sea_event_portrait(), game.sea_event_text())

func _continue_sea_event() -> void:
	if not game.sea_event_active and not game.pending_forecast.is_empty():
		game.pending_forecast = ""
		_sync_sea_event()
		_autosave()
	elif game.act("sea_event_next"):
		_sync_sea_event()
		_autosave()


func _refresh_sailing_status() -> void:
	sea.set_regular_fleet_day(game._sea_days, game.can_contact_fleets())
	if is_instance_valid(hud):
		hud.btn_dock.tooltip_text = sea._dock_button.text
		hud.btn_dock.text = ("交涉" if sea.mission_fleet_id == 15 else "接战") if sea.can_engage() else "靠港"
	var text := "航海 %d 天　水 %s　粮 %s　水手 %d" % [
		_voyage_day(), game.stock_text("water",Opening.ALL_SHIPS), game.stock_text("food",Opening.ALL_SHIPS), game.sailors]
	text += "　%s　冒险声望 %d" % [game.calendar_text(), game.adventure_fame]
	if game.piracy_fame > 0: text += "　海盗声望 %d" % game.piracy_fame
	if game.sailing_weather.period >= 0:
		var condition := game.sailing_weather
		var course := Opening.SailingWeather.heading(sea._heading)
		text += "\n风向 吹向%s　风力 %d　航速 %d 节" % [Opening.SailingWeather.DIRECTIONS[condition.direction], condition.strength, game.sailing_knots(course)]
		if condition.storm: text += "　暴风雨"
	if not game.weather_notice.is_empty(): text += "\n" + game.weather_notice
	if game.sea_health.rats: text += "　鼠患"
	if game.sea_health.scurvy: text += "　坏血病"
	if not game.sea_item_notice.is_empty(): text += "\n" + game.sea_item_notice
	if game.finale.stage == Opening.Finale.SEEK_ALLIES:
		text += "\n在港外与西班牙舰队交涉。"
	elif game.finale.stage == Opening.Finale.SEEK_MARTINEZ:
		text += "\n马丁内斯的舰队在亚马孙河上游。"
	if game.massawa.stage == Opening.Massawa.BATTLE and not game.massawa.is_sea_scene():
		text += "\n向马萨瓦东南、亚丁外海航行，接近奥斯曼舰队可接战。"
	if not game.supply_notice.is_empty():
		text += "\n" + game.supply_notice
	if _sailing_status.text != text:
		_sailing_status.text = text


func _voyage_day() -> int:
	return maxi(1, game._sea_days - game._departure_day + 1)


func _begin_defense_encounter() -> void:
	if not is_instance_valid(sea) or not sea.can_engage() or not game.is_at_sea(): return
	if game.sea_event_active or game.discoveries.village_id >= 0: return
	music.play_sfx("sea_alert")
	if game.captain_id == "catalina" and sea.mission_fleet_id == 1000:
		var pos := sea.ship_state()
		if game.campaign.engage(game,Vector2(pos.x,pos.y)):
			_render()
			sea.restore_ship(pos)
			_autosave()
		return
	if game.captain_id == "otto" and sea.mission_fleet_id == 1001:
		var pos := sea.ship_state()
		if game.otto.engage(game, Vector2(pos.x, pos.y)):
			_render()
			sea.restore_ship(pos)
			_autosave()
		return
	var met := game.finale.encounter(sea.mission_fleet_id) if sea.mission_fleet_id >= 0 else game.massawa.encounter()
	if not met: return
	var position := sea.ship_state()
	_render()
	sea.restore_ship(position)
	_autosave()


func _begin_regular_encounter(id: String) -> void:
	if not is_instance_valid(sea):
		return
	var position := sea.ship_state()
	if not game.contact_fleet(id, Vector2(position.x, position.y)):
		return
	_render()
	sea.restore_ship(position)
	_autosave()


func _confirm_host_gift(action: String, label: String) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.name = "HostGift"
	dialog.title = "赠送礼物"
	dialog.dialog_text = label + "？"
	dialog.ok_button_text = "送出"
	dialog.cancel_button_text = "算了"
	dialog.confirmed.connect(_act.bind(action), CONNECT_ONE_SHOT)
	dialog.visibility_changed.connect(func(): if not dialog.visible: dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered_clamped(Vector2i(380,160),0.9)

func _confirm_fortune(action: String, title: String) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.name = "FortuneFee"
	dialog.title = title
	dialog.dialog_text = "占卜一次要收 50 金币。要看看你的运势吗？"
	dialog.ok_button_text = "请占卜"
	dialog.cancel_button_text = "算了"
	dialog.confirmed.connect(_act.bind(action), CONNECT_ONE_SHOT)
	dialog.visibility_changed.connect(func(): if not dialog.visible: dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered_clamped(Vector2i(380,160),0.9)

func _inspect_shop_item(action: String) -> void:
	var item := Opening.Outfitter.item(action.get_slice("_",2).to_int())
	if item.name in game.inventory:
		_act(action)
		return
	var dialog := ConfirmationDialog.new()
	dialog.name = "ShopItemDetails"
	dialog.title = item.name
	dialog.dialog_text = "%s\n\n售价　%d 金币%s" % [item.summary,item.price,Opening.Outfitter.description(item)]
	dialog.dialog_autowrap = true
	dialog.ok_button_text = "确认买入"
	dialog.cancel_button_text = "返回柜台"
	dialog.confirmed.connect(_act.bind(action),CONNECT_ONE_SHOT)
	dialog.visibility_changed.connect(func(): if not dialog.visible: dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered_clamped(Vector2i(420,210),0.9)


func _act(id: String, prize_name := "", inn_hour: int = 8, donation: int = 0, yard_payload := {}) -> void:
	if is_instance_valid(_inn_sleep_layer):
		return
	if id in ["inn_stay", "inn_sleep"]:
		_start_inn_sleep(inn_hour)
	elif not yard_payload.is_empty():
		_act_shipyard(id, yard_payload)
	else:
		_apply_action(id, prize_name, inn_hour, donation)


func _act_shipyard(id: String, payload: Dictionary) -> void:
	if not is_instance_valid(_shipyard_panel):
		return
	if game.apply_shipyard_menu_action(id, payload):
		_save_receipt("")
	else:
		var receipt := game.consume_notice()
		if not receipt.is_empty():
			_message(receipt, "warning")
	_shipyard_panel.populate(game.shipyard_menu_snapshot())
	_update_interior_status(_interior._lbl_room_title.text)


func _apply_action(id: String, prize_name: String, inn_hour: int, donation: int) -> void:
	var ship_position := sea.ship_state() if is_instance_valid(sea) else {}
	var before := game.location
	var before_slot := _facility_slot()
	var before_pier := game.regional_id
	street_cell = _current_street_cell()
	if is_instance_valid(port_ui):
		_street_facing = port_ui.player_dir
	var departure := _campaign_save_state() if id in ["sail", "confirm_sail"] else {}
	if not game.act(id, inn_hour, donation, prize_name):
		if is_instance_valid(port_ui) and not _town_facade_for_action(id).is_empty():
			port_ui.show_door_notice("这扇门暂时无法进入。")
		return
	if not game.door_denied_notice.is_empty():
		var denial := game.door_denied_notice
		game.door_denied_notice = ""
		game.consume_notice()
		if is_instance_valid(port_ui):
			port_ui.bind_live_state({"gold": game.balance})
			port_ui.show_door_notice(denial)
		else:
			_render()
			_message(denial, "warning")
		_autosave()
		return
	if id == "unequip" or id == "unequip_weapon" or id == "unequip_armor" or id.begins_with("equip_"):
		if is_instance_valid(_street_equipment):
			_street_equipment.populate(game.equipment_summary())
			_street_equipment.focus_close()
		_save_receipt("")
		return
	if id == "sell_all_cargo" and is_instance_valid(_market_panel):
		_refresh_market()
		_save_receipt("")
		return
	if id == "take_prize" and not prize_name.strip_edges().is_empty():
		game.rename_prize(prize_name)
	if not departure.is_empty() and game.is_at_sea():
		departure.erase("departure_confirmation")
		_last_departure = departure
	if game.location != before and (game.location in ["street", "square"] or game.location in Opening.FOREIGN_TOWNS):
		var return_cell := game.facility_return_cell
		if return_cell != Opening.NO_DOOR_CELL:
			street_cell = return_cell
		elif before_slot >= 0 or id == "enter_harbor_town":
			street_cell = game.facility_steps().get(3 if id == "enter_harbor_town" else before_slot, street_cell)
		_street_facing = "up"
	notice = ""
	_render()
	if before == "sea" and is_instance_valid(sea) and not ship_position.is_empty():
		sea.restore_ship(ship_position)
	elif before.trim_suffix("_room") in Opening.FOREIGN_TOWNS and game.is_at_sea():
		sea.depart_from(before.trim_suffix("_room"))
	elif before == "regional_pier" and game.is_at_sea():
		sea.depart_from("pier_%d" % before_pier)
	_save_receipt("")


func _arrive(port: String) -> void:
	if port.begins_with("pier_"):
		var town: Variant = Opening.TOWN_IDS.find_key(port.trim_prefix("pier_").to_int())
		if town != null: port = str(town)
	if (port.begins_with("pier_") and game.dock_regional(port.trim_prefix("pier_").to_int())) or game.dock_foreign(port):
		street_cell = game.facility_steps()[3]
		notice = "已靠泊" + game.title_text()
		_render()
		_autosave()


func _dock() -> void:
	if game.dock_lisbon():
		if game.location == "lisbon": street_cell = game.facility_steps()[3]
		notice = "已靠泊里斯本"
		_render()
		_autosave()


func _navigate(target: String) -> void:
	page = target
	notice = ""
	_render()


func _return_to_title() -> void:
	if is_instance_valid(_inn_sleep_layer):
		return
	if page == "play" and not _autosave():
		return
	set_speed_multiplier(1.0)
	game = null
	_navigate("title")


func _message(value: String, kind := "info") -> void:
	notice = value
	if is_instance_valid(_status):
		_status.text = value
		_status.visible = not value.is_empty()
	if is_instance_valid(_interior) and _interior.view_mode == Interior.Mode.FACILITY:
		_interior.set_notice(value, kind)
		_update_interior_status(_interior._lbl_room_title.text)
	elif is_instance_valid(_interior):
		_interior.set_story_notice(value)


func _save(slot: String) -> bool:
	if game == null or page != "play":
		return false
	var saved := _campaign_save_state()
	if is_instance_valid(_epilogue):saved["epilogue_seconds"]=fmod(_epilogue.seconds,108.0)
	if game.is_at_sea() and not _last_departure.is_empty():
		saved["departure_snapshot"] = _last_departure
	var position_cell := _current_street_cell()
	var cell_key := game.location + "_cell" if game.location in Opening.FOREIGN_TOWNS else "street_cell"
	saved[cell_key] = [position_cell.x, position_cell.y]
	return slots.write(slot, saved, sea.ship_state() if is_instance_valid(sea) else {})


func _campaign_save_state() -> Dictionary:
	var saved := game.to_save()
	if game.has_meta(CAPTAIN_NAME_META):
		saved.captain_display_name = _captain_display_name()
	if float(game.sea_ration_percent.water) != 100.0 or float(game.sea_ration_percent.food) != 100.0:
		saved.ration_percent = game.sea_ration_percent.duplicate()
	return saved


func _restore_campaign_settings(campaign_game: Opening, saved: Dictionary) -> void:
	var chosen_name: Variant = saved.get("captain_display_name", "")
	if chosen_name is String:
		_apply_captain_name(campaign_game, chosen_name.strip_edges())
	var rations: Variant = saved.get("ration_percent", {})
	if rations is Dictionary:
		for kind in ["water", "food"]:
			var value: Variant = rations.get(kind)
			if (value is float or value is int) and value >= 10 and value <= 100:
				campaign_game.sea_ration_percent[kind] = float(value)


func _current_street_cell() -> Vector2i:
	if is_instance_valid(port_ui) and _column.is_ancestor_of(port_ui):
		return port_ui.player_cell()
	return street_cell


func _save_receipt(receipt: String, refresh := false) -> void:
	var model_notice := game.consume_notice()
	if not model_notice.is_empty():
		receipt = model_notice
	var saved := _autosave()
	if refresh:
		_render()
	if not saved:
		receipt = (receipt + "\n自动存档失败，请在离开游戏前重新保存。").strip_edges()
	if not receipt.is_empty():
		_message(receipt, "success" if saved else "warning")


func _autosave() -> bool:
	if not _save("auto"):
		_message("自动存档失败，请检查可用存储空间。")
		return false
	if is_instance_valid(sea):
		_last_sea_checkpoint = sea.ship_state()
		_last_sea_clock = game._sea_days*48+game.seville_tick
	return true


func _save_manual() -> void:
	_message("即时存档已保存" if _save("manual") else "即时存档失败，请检查可用存储空间。")


func _load_slot(slot: String) -> void:
	for candidate in slots.candidates(slot):
		var next := Opening.new()
		if not next.restore(candidate.game):
			continue
		var ship_state := {}
		if next.is_at_sea() and not next.voyage_lost and not next.has_reached_ending():
			var chart := Sea.new()
			ship_state = chart.decode_ship_state(candidate.sea)
			chart.free()
			if ship_state.is_empty():
				continue
			if next.camp_cell != Opening.NO_CAMP and not next.shore_landing_allowed(Vector2i(ship_state.position.floor()), next.camp_cell):
				continue
		street_cell = next.facility_steps()[3] if next.location in Opening.FOREIGN_TOWNS else Street.MANOR
		var cell_key := next.location + "_cell" if next.location in Opening.FOREIGN_TOWNS else "street_cell"
		var point: Variant = candidate.game.get(cell_key)
		if point is Array and point.size() == 2 and point[0] is float and point[1] is float:
			street_cell = Vector2i(int(point[0]), int(point[1]))
		_last_departure = {}
		var snapshot: Variant = candidate.game.get("departure_snapshot")
		if next.is_at_sea() and snapshot is Dictionary and _valid_departure(snapshot):
			_last_departure = snapshot
		_restore_campaign_settings(next, candidate.game)
		game = next
		set_speed_multiplier(1.0)
		_pending_town_scene = ""
		_completed_replays.clear()
		var resume_time: Variant=candidate.game.get("epilogue_seconds",0.0)
		# Rendering normally carries the live credits clock forward. A loaded slot owns its own clock.
		_epilogue = null
		_ending_seek=clampf(float(resume_time),0,107.9) if (resume_time is float or resume_time is int) and is_finite(resume_time) else 0.0
		_navigate("play")
		if is_instance_valid(_epilogue) and music.playing:music.seek(_ending_seek)
		if not ship_state.is_empty():
			sea.apply_ship_state(ship_state)
		if next.camp_cell != Opening.NO_CAMP and not next.voyage_lost:
			_open_shore()
		slots.confirm_loaded(slot, int(candidate.bank))
		_message("已读取即时存档" if slot == "manual" else "已继续上次航程")
		return
	_message("存档无法读取，请尝试另一个存档。")


func _valid_departure(snapshot: Dictionary) -> bool:
	var saved_game := Opening.new()
	return saved_game.restore(snapshot) and (saved_game.at_supply_pier() or saved_game.location in Opening.FOREIGN_TOWNS)


func _recover_departure() -> void:
	var recovered := Opening.new()
	if not recovered.restore(_last_departure):
		_message("无法读取出港前存档。")
		return
	_restore_campaign_settings(recovered, _last_departure)
	game = recovered
	street_cell = game.facility_steps()[3] if not game.foreign_port().is_empty() else Street.ENTRANCES.pier
	_last_departure = {}
	_navigate("play")
	if _autosave():
		_message("已回到本次出港前。")


func _toggle_display() -> void:
	crt = not crt
	_update_display()
	_save_preferences()

func _save_preferences() -> void:
	var prefs := ConfigFile.new()
	prefs.set_value("audio","muted",music.muted)
	prefs.set_value("display", "crt", crt)
	prefs.save("user://display.cfg")


func _set_dpad_preference(value: bool) -> void:
	show_dpad = value
	if is_instance_valid(port_ui):
		port_ui.show_dpad = show_dpad
	var prefs := ConfigFile.new()
	prefs.load(PREFERENCES_PATH)
	prefs.set_value("controls", "show_dpad", show_dpad)
	prefs.save(PREFERENCES_PATH)
	_refresh_command_labels()


func _update_display() -> void:
	if is_instance_valid(_mode):
		_mode.text = "画面　" + _display_mode_name()
	_refresh_command_labels()
	if DisplayServer.get_name()!="headless" and _hd_material.shader==null:
		_hd_material.shader = SCALE4X
	for layer in get_tree().get_nodes_in_group("voyage_display_art"):
		if is_ancestor_of(layer): layer.material = null if crt else _hd_material
	for mask in get_tree().get_nodes_in_group("voyage_crt_masks"):
		if is_ancestor_of(mask): mask.visible = crt


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		set_speed_multiplier(1.0)
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST] and page == "play" and is_instance_valid(game):
		_autosave()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_inside_tree():
		if is_instance_valid(_tavern_gamble_panel):
			_tavern_gamble_panel._leave()
		elif is_instance_valid(_sea_commands_panel):
			_close_sea_commands()
		elif is_instance_valid(_port_popup):
			_back_from_port_popup()
		elif page == "title":
			get_tree().quit()
		else:
			_return_to_title()


func _exit_tree() -> void:
	fast_speed = false
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	if not is_instance_valid(sea):
		return
	_sea_save_tick += delta
	if _sea_save_tick >= 15.0:
		_sea_save_tick = 0.0
		if sea.ship_state() != _last_sea_checkpoint or _last_sea_clock != game._sea_days*48+game.seville_tick:
			_autosave()

func _lodging_counter(side: VBoxContainer) -> void:
	var hour := SpinBox.new()
	hour.name = "InnWakeHour"
	hour.max_value = 23
	hour.value = 8
	hour.suffix = "时"
	hour.update_on_text_changed = true
	# The integrated host owns the curtain. Mount the tile before wiring its action.
	var stay := _add_counter_tile(side, hour, "住宿至次日", Callable(), "icon_inn")
	stay.pressed.connect(func(): _act("inn_stay", "", int(hour.value)))


func _start_inn_sleep(wake_hour: int) -> void:
	if wake_hour < 0 or wake_hour > 23 or "inn_stay" not in _action_ids():
		return
	_inn_sleep_layer = CanvasLayer.new()
	_inn_sleep_layer.name = "InnSleepTransition"
	_inn_sleep_layer.layer = 100
	add_child(_inn_sleep_layer)
	var curtain := Music.SleepCurtain.new()
	curtain.color = Color.BLACK
	curtain.modulate.a = 0.0
	_inn_sleep_layer.add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var morning := _label(curtain, "一夜好眠…… 次日 %02d:00" % wake_hour, 20, InteriorTheme.COL_GOLD_HI)
	morning.name = "WakeNotice"
	morning.add_theme_font_override("font", InteriorTheme.get_font())
	morning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	morning.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	morning.modulate.a = 0.0
	morning.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var headless := DisplayServer.get_name() == "headless"
	var fade_time := 0.0 if headless else Music.SLEEP_FADE_SECONDS
	await create_tween().tween_property(curtain, "modulate:a", 1.0, fade_time).finished
	music.stream_paused = true
	var duration := music.play_inn_sleep_jingle()
	_apply_action("inn_stay", "", wake_hour, 0)
	var wake := create_tween().set_parallel()
	wake.tween_property(morning, "modulate:a", 1.0, fade_time).set_delay(0.0 if headless else Music.SLEEP_BLACK_LEAD_SECONDS)
	wake.tween_interval(0.0 if headless else duration)
	await wake.finished
	await create_tween().tween_property(curtain, "modulate:a", 0.0, fade_time).finished
	_inn_sleep_layer.queue_free()
	_inn_sleep_layer = null
	music.stream_paused = music.muted


func _investment_counter(side: VBoxContainer) -> void:
	var sector:=game.investment_sector()
	var port_id:=game.current_port_id()
	var state:=game.economy.port_state(port_id)
	if state.is_empty():return
	var countries:=["葡萄牙","西班牙","奥斯曼","英格兰","意大利","荷兰","中立"]
	_label(side,"%s　商业 %d　工业 %d" % [countries[int(state.owner)],state.commerce,state.industry],17,InteriorTheme.COL_CRIMSON)
	var limit:=game.economy.investment_limit(port_id,sector,game.balance)
	if limit <= 0:
		return
	var amount:=SpinBox.new()
	amount.name="InvestmentAmount"
	amount.min_value=1
	amount.max_value=maxi(1,limit)
	amount.value=clampi(1000,1,maxi(1,limit))
	amount.update_on_text_changed=true
	_add_counter_tile(side, amount, "投资商业" if sector == "commerce" else "投资工业", func():
		var result:=game.invest(int(amount.value))
		if result.get("ok",false):
			var receipt := "已投资 %d 金币。%s，贸易声望 +%d。" % [result.cost,countries[int(result.owner)],result.trade_fame_gain]
			if is_instance_valid(_market_panel):
				_close_port_popup()
				_update_interior_crest(_interior)
				_refresh_market()
				_save_receipt(receipt)
			else:
				_save_receipt(receipt, true)
	, "icon_market" if sector == "commerce" else "icon_shipyard")
