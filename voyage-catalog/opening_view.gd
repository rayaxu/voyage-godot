extends Control

const Profiles = preload("res://captain_profiles.gd")
const Portraits := preload("res://character_portraits.gd")
const FINDING_ICONS := preload("res://art/village_findings.png")
const Opening = preload("res://joao_opening.gd")
const Sea = preload("res://lisbon_sea.gd")
const SeaReport := preload("res://md_sea_report.gd")
const WindRose = preload("res://hud/scripts/wind_rose.gd")
const HudBridge = preload("res://hud_bridge.gd")
const PortUIScene = preload("res://port_ui/scenes/port_ui.tscn")
const PortUIBridge = preload("res://port_ui_bridge.gd")
const PortDockScene = preload("res://port_dock.gd")
const Interior = preload("res://interior_ui/scripts/interior_view.gd")
const CompanyCrests=preload("res://merchant_crests.gd")
const InteriorTheme = preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Stage = preload("res://rpg_stage/rpg_stage.gd")
const AliHomecoming = preload("res://rpg_stage/ali_homecoming.gd")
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
const MerchantRealmView = preload("res://merchant_realm_view.gd")
const EastVisits := preload("res://east_visits.gd")
const EastVisitStage := preload("res://east_stage.gd")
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
# Optional entropy source for the first automatic doorway of a new game.
var initial_facility_seed_source:=Callable()
var sea: Sea
var md_ui := preload("res://md_interface.gd").new(self)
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
var _town_followup := ""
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
var _east_visit_layer: CanvasLayer
var _east_visit_return := Callable()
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
var _on_quay := false
var _street_facing := "up"
var slots := Slots.new()
var music := Music.new()
var _inn_sleep_layer: CanvasLayer
var page := "title"
const PixelDisplay = preload("res://md_pixel_display.gd")
var display_style := "crt"
var _pixels := PixelDisplay.new()
# Older controller paths and pre-profile settings store a two-state switch.
var crt: bool:
	get: return display_style == "crt"
	set(value): display_style = "crt" if value else "4x"
var fast_speed := false
var show_dpad := false
var notice := ""
var _sea_receipt:=""
var _receipt_day:=-1
var _receipt_remaining:=0.0
var _column: VBoxContainer
var _header: HBoxContainer
var _body: Control
var _status: Label
var _hd_material := ShaderMaterial.new()
var _mode: Button
var _sea_dialogue: Control
var _village_panel: PanelContainer
var _sailing_status: Label
var _wind_rose: WindRose
var _sea_chart_button: Button
var _sea_watch_button: Button
var _sea_shore_button: Button
var _epilogue: Control
var _ending_actions: ScrollContainer
var _log_next: Button
var _ending_seek := 0.0
var _sea_save_tick := 0.0
var _last_sea_checkpoint: Dictionary = {}
var _last_sea_clock := -1
var _last_departure: Dictionary = {}


var hd_view = preload("res://hd/edition.gd").new()

const RuleBook = preload("res://voyage_rules.gd")

func _ready() -> void:
	RuleBook.begin()
	add_child(hd_view, false, Node.INTERNAL_MODE_BACK)
	preload("res://hd/decal_process.gd").prepare.call_deferred(self,preload("res://hd/flotilla.gd"))
	set_speed_multiplier(1.0)
	get_tree().quit_on_go_back = false
	if "--check" in OS.get_cmdline_user_args():
		add_child(CatalogScene.instantiate())
		return
	var controller := preload("res://voyage_gamepad.gd").new()
	controller.name = "VoyageGamepad"
	add_child(controller, false, Node.INTERNAL_MODE_BACK)
	add_child(music)
	var prefs := ConfigFile.new()
	if FileAccess.file_exists("user://display.cfg") and prefs.load("user://display.cfg") == OK:
		crt = prefs.get_value("display", "crt", crt) == true
		var saved: Variant = prefs.get_value("display", "style", display_style)
		if saved is String and saved in PixelDisplay.KINDS: display_style = saved
		music.set_muted(prefs.get_value("audio","muted",false)==true)
	_pixels.mount(self)
	_pixels.select(display_style)
	PcOptions.apply_saved(self)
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
	if not layout.is_touch_profile and (md_ui.enabled or (page == "title" and _pixels.visible)):
		# Four extra logical pixels let 720p fit three complete title texels.
		for side in ["left","right","top","bottom"]:
			_outer_margin.add_theme_constant_override("margin_"+side,0 if md_ui.enabled else 4)
		_refresh_sailing_layout()
		return
	var padding := 0 if md_ui.enabled or (_is_opening_menu() and layout.is_touch_profile) else 16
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
		size_px = mini(size_px, 16)
	# Render menu text on the original 16-pixel grid. Leave small
	# captions and large title cards at their requested size.
	if md_ui != null and md_ui.enabled and size_px in range(15, 23):
		size_px = 16
	label.text = value
	preload("res://fonts/md_type.gd").apply(label, size_px)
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
		preload("res://fonts/md_type.gd").apply(button)
	if primary:
		button.theme_type_variation = "CrimsonButton"
	if callback.is_valid():
		button.pressed.connect(callback)
	parent.add_child(button)
	if popup and md_ui.enabled:LedgerCues.plain(button,_port_popup,primary)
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
	_close_east_visit()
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
	_ending_actions = null
	_log_next = null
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
	md_ui.apply()
	_mount_notice()
	if _interior != null and not notice.is_empty():
		_message(notice)
	_update_display()


func _notice_visible(value:String)->bool:
	if value.is_empty():return false
	# The arrival and save acknowledgments otherwise cover the battle log or
	# the last line on the dialogue parchment. Keep all failure notices.
	if page=="play" and (is_instance_valid(_east_page) or is_instance_valid(_epilogue)):
		return not (value.begins_with("已靠泊") or value in ["即时存档已保存","已读取即时存档","已继续上次航程"])
	return true

func _mount_notice() -> void:
	var parent: Control = _column
	if page == "play":
		parent = Control.new()
		parent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body.add_child(parent)
	_status = _label(parent, notice, 16, InteriorTheme.COL_PAPER_HI)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.visible = _notice_visible(notice)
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
	if md_ui.enabled:
		_header = null
		_mode = null
		_body = MarginContainer.new()
		_body.name = "OpeningContent"
		_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_column.add_child(_body)
		md_ui.opening()
		return
	var ribbon := PanelContainer.new()
	ribbon.name = "OpeningRibbon"
	_column.add_child(ribbon)
	_header = HBoxContainer.new()
	_header.add_theme_constant_override("separation", 8)
	ribbon.add_child(_header)
	var heading := _label(_header, "航海敕令" if page == "title" else _section(), 20, InteriorTheme.COL_INK)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var audio_button := _menu_button(_header, "音乐　关" if music.muted else "音乐　开", func():
		PcOptions.set_music_muted(self,not music.muted)
		_save_preferences()
		_render()
	)
	audio_button.tooltip_text = "切换背景音乐"
	if page=="title":_menu_button(_header,"内容编辑",_open_content_editor)
	_menu_button(_header,"游戏设置",_pc_options)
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


var _east_page: Control
# A title summons or payment can arrive on the same door action that starts
# an interlude. Keep it for the next playable room, clear it on load/exit.
var _after_east_receipt:=""

func _east_play(after_battle:=false, briefed:=false) -> void:
	# A legacy save can have several missed interludes pending at a battle.
	# Complete them before opening the encounter, so the win is consumed once.
	var muster:=game.east.needs_muster(game)
	var personal:=not muster and game.east.bonds.pending(game)
	var encounter:="" if muster else game.east.encounter(game)
	var approach:=not personal and not after_battle and not encounter.is_empty()
	if approach and briefed:
		var battle=preload("res://east_conflict.gd").new()
		battle.setup(game,encounter)
		_east_page=battle
		music.set_context(page,game,true)
		battle.chart_ready.connect(_add_mask)
		battle.chart_ready.connect(md_ui.east_battle_ready)
		_body.add_child(battle)
		battle.finished.connect(func():
			# Failed attempts may be retried. Only the one completed encounter counts.
			game.notes.battle({"enemy_hulls":battle.final_enemy_hulls()})
			_body.remove_child(battle)
			battle.queue_free()
			music.set_context(page,game)
			_east_play(true)
		,CONNECT_ONE_SHOT)
		return
	if game.captain_id=="ming" and game.east.step==0:notice=""
	var panel:=preload("res://east_stage.gd").new()
	_east_page=panel
	var scene:Dictionary
	if muster:scene=game.east.current(game).muster.duplicate(true)
	elif personal:scene=game.east.bonds.scene_data(game)
	elif approach:scene=game.east.approach(game)
	else:scene=game.east.scene_data(game)
	scene.alias={"李光缙" if game.captain_id=="ming" else "浦野新八郎":_captain_display_name()}
	panel.hd_sea.flotilla.bind_game(game)
	panel.setup(scene)
	_body.add_child(panel)
	_register_display_art(panel)
	_add_mask(panel.backdrop,true)
	_add_mask(panel.face,true)
	panel.finished.connect(func(decision:int):
		if muster:
			if game.east.finish_muster(game):
				notice="粮船仍在等候。整备妥当后，在福州码头选「出航」再选「出港护粮」。"
				_render()
				_autosave()
			return
		if approach:
			_body.remove_child(panel)
			panel.queue_free()
			_east_play(false,true)
			return
		var ok:=game.east.bonds.finish(game,scene.bond_index,decision) if personal else game.east.finish(game,decision)
		if ok:
			notice=""
			if scene.get("voyage_key","") in ["ming_tavern","ming0"]:
				if game.east.step==0:
					notice="李寓西在泉州造船厂等你。"
				elif game.location.ends_with("_room") and game.seville_slot==2:
					game.act("to_street")
					street_cell=game.facility_steps()[2]
			_render()
			if not _after_east_receipt.is_empty() and not is_instance_valid(_east_page):
				if not is_instance_valid(_epilogue):_message(_after_east_receipt,"success")
				_after_east_receipt=""
			_autosave()
	,CONNECT_ONE_SHOT)

func _render_game_page() -> void:
	if page=="play" and game!=null and game._ship:game.notes.log_hulls(game)
	_east_page=null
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
			if not story_preview_active and (game.east.needs_muster(game) or game.east.ready(game)):
				_east_play()
			else:
				_play_page()
				_mount_command_triggers()
		"catalog":
			_body.add_child(CatalogScene.instantiate())


func _section() -> String:
	match page:
		"select": return "选择主角"
		"catalog": return "航海资料库"
		_: return _captain_display_name() if game != null else ""


func _skip_ending_scene() -> void:
	if not is_instance_valid(_epilogue): return
	_epilogue.skip_scene()
	if is_instance_valid(_epilogue) and music.playing: music.seek(_epilogue.seconds)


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
	game.notes.quote(game)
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
		context = _runtime_bridge.market_visit_context(game)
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
	# $3F028 takes only the sale quantity. The quote goes straight to cash.
	if not buying: return
	md_ui.market_order = preload("res://md_market_counter.gd").new(self)
	md_ui.market_order.begin_bid(good_id)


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
	mask.visible = crt and not hd_view.Art.on
	parent.add_child(mask)
	mask.add_to_group("voyage_crt_masks")
	if nearest_only:
		if parent is TextureRect: PixelDisplay.watch_face(parent)
		return
	_register_display_art(parent)
	for child in parent.find_children("*","Control",true,false):
		if child is TextureRect or child.has_meta("md_art_surface"):
			_register_display_art(child)


func _register_display_art(layer: Control) -> void:
	layer.add_to_group("voyage_display_art")
	layer.material = _hd_material if display_style == "4x" and not hd_view.Art.on else null


func _menu_texture(texture: Texture2D, minimum := Vector2.ZERO) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.custom_minimum_size = minimum
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


const LedgerCues=preload("res://ledger_cues.gd")
const JournalLead=preload("res://voyage_journal_goals.gd")

func _menu_button(parent: Control, value: String, callback: Callable, height := 40, primary := false) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = height
	preload("res://fonts/md_type.gd").apply(button)
	if md_ui.enabled:
		music.bind_choice(button, callback.get_method() in [&"_close_port_popup", &"_back_from_port_popup", &"_cancel_facility"])
		md_ui.Parchment.choice(button, true)
		if primary: button.add_theme_color_override("font_color", md_ui.Parchment.ACTIVE)
	if primary:
		button.theme_type_variation = "CrimsonButton"
	if callback.is_valid():
		button.pressed.connect(callback)
	parent.add_child(button)
	if md_ui.enabled:LedgerCues.plain(button,_port_popup,primary)
	return button


func _set_button_state_colors(button_theme: Theme) -> void:
	for state in ["font_focus_color", "font_hover_color", "font_pressed_color"]:
		button_theme.set_color(state, "Button", InteriorTheme.COL_INK)
	button_theme.set_color("font_focus_color", "CrimsonButton", InteriorTheme.COL_PAPER_HI)


## The title has a 10 px black margin. Fit the lit area on a physical pixel
## grid without losing either the mast tip or the last line of its reflection.
class TitlePixels extends TextureRect:
	const Grid := preload("res://md_pixel_display.gd")
	const Art := preload("res://art/captains/title_voyage.png")
	const Ink := Rect2(10, 10, 236, 199)

	func _init() -> void:
		expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture = Art

	func _ready() -> void:
		Grid.register(self, _refresh)
		var holder := get_parent().get_parent() as AspectRatioContainer
		if holder: holder.sort_children.connect(_align_frame)
		_refresh()

	func _align_frame() -> void:
		# Use the same logical origin that the Control will display before
		# computing the physical pitch and scanline origin.
		if not is_inside_tree() or not Grid.enabled(self): return
		var frame := get_parent() as Control
		if frame: frame.position = frame.position.round()

	func _refresh() -> void:
		var frame := get_parent().get_parent() as AspectRatioContainer
		if frame:
			frame.ratio = 1.18 if Grid.enabled(self) else 256.0 / 224.0
			frame.size_flags_stretch_ratio = 1.45 if Grid.enabled(self) else 1.26
		texture = null if Grid.enabled(self) else Art
		queue_redraw()

	func _fit() -> Rect2:
		var tx := get_viewport_transform() * get_global_transform()
		var axes := tx.get_scale()
		if axes.x <= 0.0 or axes.y <= 0.0: return Rect2()
		var room := size * axes
		var pitch := floorf(minf(room.x / Ink.size.x, room.y / Ink.size.y) + .0001)
		if pitch < 1.0: return Rect2()
		var extent := Ink.size * pitch / axes
		return Rect2(Grid.align((size - extent) * 0.5, self), extent)

	func _md_raster() -> Vector3:
		var box := _fit()
		if not box.has_area(): return Vector3(1, 0, 5)
		return Grid.raster(self, box.size.y / Ink.size.y, box.position, 5.0)

	func _draw() -> void:
		if texture != null: return
		var box := _fit()
		draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
		if box.has_area():
			draw_texture_rect_region(Art, box, Ink)
		else:
			var factor := minf(size.x / Art.get_width(), size.y / Art.get_height())
			var extent := Art.get_size() * factor
			draw_texture_rect(Art, Rect2((size - extent) * 0.5, extent), false)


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
	var picture := TitlePixels.new()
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
	_menu_button(side, "船长档案", _archives, 40)
	_menu_button(side, "航海资料库", _navigate.bind("catalog"), 44)


func _select_page() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "CaptainScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(scroll)
	var grid := GridContainer.new()
	grid.name = "CaptainFiles"
	grid.columns = 4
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
	_label(identity, profile[1], 14 if str(profile[1]).length()>7 else 16, InteriorTheme.COL_INK).name = "CaptainName"
	_label(identity, "%s　%d 岁" % [profile[2], profile[3]], 14, InteriorTheme.COL_CRIMSON).name = "CaptainOrigin"
	var inset := PanelContainer.new()
	inset.theme_type_variation = "InsetPanel"
	inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	identity.add_child(inset)
	var preview_path:String={"ming":"res://art/rooms/quanzhou_pier.png","urano":"res://art/rooms/sakai_shipyard.png"}.get(id,"res://art/captains/%s_scene.png"%id)
	var scene_art := _menu_texture(load(preview_path), Vector2(92, 30))
	scene_art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	scene_art.name = "CaptainScene"
	inset.add_child(scene_art)
	_add_mask(scene_art)

	var bio := _label(content, profile[4], 13, InteriorTheme.COL_SEPIA)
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
	dossier.name = "CaptainDossier"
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
	var name_caption := _label(body, "船长姓名", 15, InteriorTheme.COL_SEPIA)
	var name_entry := LineEdit.new()
	name_entry.name = "CaptainNameInput"
	name_entry.custom_minimum_size.y = 42
	name_entry.max_length = CAPTAIN_NAME_LIMIT
	name_entry.placeholder_text = profile[1]
	name_entry.text = profile[1] if proposed_name.is_empty() else proposed_name
	body.add_child(name_entry)
	var actions := HBoxContainer.new()
	body.add_child(actions)
	var cancel := _menu_button(actions, "返回重选", Callable() if md_ui.enabled else _close_port_popup, 44)
	cancel.name = "CancelCaptain"
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var confirm := func(): _confirm_captain(id, name_entry.text)
	var start := _menu_button(actions, "开始航程", Callable() if md_ui.enabled else confirm, 44, true)
	start.name = "ConfirmCaptain"
	start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if md_ui.enabled:
		md_ui.profile(body,name_entry,start,cancel)
		md_ui.captain_steps(id,body,name_caption,name_entry,start,cancel)
	else:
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
	_ledger_text(body, "新航程将更新本主角的自动档。其他主角的航程及已写入的手记会保留。", 16)
	var return_to_profile := _choose_captain.bind(id, chosen_name)
	_popup_back = return_to_profile
	if md_ui.enabled:
		_ledger_text(body, "确定要开始新航程吗？", 16)
		var hands := md_ui.binary(body, "开始新航程", _start_game.bind(id, chosen_name), "返回档案", return_to_profile, true)
		hands.get_child(0).name = "ConfirmReplaceSave"
		hands.get_child(1).name = "CancelReplaceSave"
		return
	_menu_button(body, "返回档案", return_to_profile, 44).name = "CancelReplaceSave"
	var replace := _menu_button(body, "开始新航程", _start_game.bind(id, chosen_name), 44, true)
	replace.name = "ConfirmReplaceSave"
	body.get_node("CancelReplaceSave").grab_focus()


func _start_game(id := "joao", chosen_name := "") -> void:
	set_speed_multiplier(1.0)
	_ending_seek=0.0
	_last_departure = {}
	game = Opening.new()
	game.facility_seed_source=initial_facility_seed_source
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
	var opening_seed:=randi()
	if id in Opening.East.IDS:
		game.merchant_board.roll_presidents(game.merchant_draw(opening_seed))
		game.start_east(id,true)
		street_cell = game.facility_steps()[1 if id=="ming" else 3]
	_apply_captain_name(game, chosen_name)
	game.generate_new_treasure_layout(opening_seed)
	if id not in Opening.East.IDS and RuleBook.integer("商会/registration/start",0)==1:
		game.register_merchants()
	game.notes.visit(game)
	_navigate("play")
	_autosave()


func _apply_captain_name(campaign_game: Opening, chosen_name: String) -> void:
	var profile: Array = Profiles.ROWS[campaign_game.captain_id]
	if (chosen_name.is_empty() or chosen_name == profile[1] or chosen_name.length() > CAPTAIN_NAME_LIMIT
			or chosen_name.contains("\n") or chosen_name.contains("\r")):
		return
	campaign_game.set_meta(CAPTAIN_NAME_META, chosen_name)
	if campaign_game.captain_id in Opening.East.IDS: return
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


func _voyage_loss_page() -> void:
	# JP shipwreck diary: dated parchment, sepia captain, then a page turn.
	# The input mode switch owns the outer panel's style.
	var sheet := PanelContainer.new()
	sheet.name = "LastLogPage"
	sheet.add_theme_stylebox_override("panel", md_ui.Parchment.paper())
	_body.add_child(sheet)
	var center := CenterContainer.new()
	sheet.add_child(center)
	var side := VBoxContainer.new()
	side.name = "VoyageLoss"
	side.custom_minimum_size.x = 550
	side.add_theme_constant_override("separation", 14)
	center.add_child(side)
	var portrait := _menu_texture(Profiles.portrait(game.captain_id), Vector2(96, 120))
	portrait.name = "LastPortrait"
	portrait.set_meta(&"hd_last_log", true)
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sepia := ShaderMaterial.new()
	sepia.shader = Shader.new()
	sepia.shader.code = """
shader_type canvas_item;
void fragment() {
	float luminance = dot(COLOR.rgb, vec3(0.299,0.587,0.114));
	float tone = floor(luminance * 7.0 + 0.5) / 7.0;
	COLOR.rgb = mix(vec3(0.16,0.055,0.0), vec3(1.0,0.94,0.65), tone);
}
"""
	portrait.material = sepia
	side.add_child(portrait)
	_label(side, game.calendar_text(), 25, md_ui.Parchment.INK)
	var captain := _captain_display_name()
	var reason := "船队已无力继续航行。"
	if game.fleet_defeated:
		reason = "%s的旗舰在海战中败下阵来。" % captain
	elif game.sailing_weather.storm and game._flagship_hull() == 0:
		reason = "%s的座船「%s」遭遇暴风雨，船身破裂，沉入了海底。" % [captain, game.ship_name]
	elif game.pursuit.stage == 15:
		reason = "%s的航海日记就此中断。" % captain
	var result := _label(side, reason + "\n　从此，再也没有人见过%s。" % captain, 22, md_ui.Parchment.INK)
	result.name = "LastEntry"
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.add_theme_constant_override("line_spacing", 4)
	var proceed := _button(side, "", _voyage_recovery_choices.bind(side))
	proceed.name = "ContinueFromLoss"
	proceed.tooltip_text = "继续"
	md_ui.Parchment.choice(proceed, true)
	for state in ["focus","hover","pressed","hover_pressed"]:
		proceed.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	proceed.draw.connect(func():
		var tip := Vector2(proceed.size.x * 0.5, 29)
		var ink := md_ui.Parchment.ACTIVE if proceed.is_hovered() else md_ui.Parchment.INK
		for i in 9:
			var half := 10 - i
			proceed.draw_rect(Rect2(tip.x-half, tip.y-9+i, half*2, 1), ink)
		proceed.draw_rect(Rect2(tip.x-10,tip.y+3,20,2),ink)
	)
	proceed.call_deferred("grab_focus")


func _voyage_recovery_choices(side: VBoxContainer) -> void:
	music.stop_defeat()
	_clear(side)
	var prompt := _label(side, "要读取存档吗？", 26, InteriorTheme.COL_CRIMSON)
	prompt.name = "VoyageRecovery"
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var departure: Button
	if not _last_departure.is_empty():
		departure = _button(side, "读取出港前存档", _recover_departure, true)
	var manual := _button(side, "读取即时存档", _load_slot.bind("manual"))
	manual.disabled = slots.candidates("manual").is_empty()
	var leave := _button(side, "返回标题", _return_to_title)
	for button in [departure, manual, leave]:
		if is_instance_valid(button): md_ui.Parchment.choice(button)
	var focus := departure if is_instance_valid(departure) else (leave if manual.disabled else manual)
	focus.grab_focus()


func _play_page() -> void:
	if story_preview_active:
		_story_preview_page()
		return
	if game.voyage_lost:
		_voyage_loss_page()
		return
	if game.finale.scene == "epilogue":
		var logbook := preload("res://joao_log_view.gd").new()
		logbook.page = game.finale.page
		logbook.day_count = game._bank_elapsed_days
		logbook.player_name = _captain_display_name()
		logbook.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_body.add_child(logbook)
		logbook.next_page.connect(_act.bind("finale_next"))
		var skip := _button(logbook,"下一幕",logbook.advance)
		skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		skip.offset_left = -122
		skip.offset_top = -52
		_log_next = skip
		if not md_ui.enabled: skip.call_deferred("grab_focus")
		return
	if game.has_reached_ending():
		var panes := _split()
		_ending_actions = panes[1].get_parent().get_parent()
		_epilogue=preload("res://epilogue_view.gd").new()
		_epilogue.name="Epilogue"
		_epilogue.captain=game.captain_id
		if game.captain_id=="ming" and game.east.complete("ming"):
			_epilogue.commissioner=game.east.choices[12]=="0"
		_epilogue.closing=game.east.bonds.closing(game.captain_id)
		_epilogue.seconds=_ending_seek
		_epilogue.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		panes[0].add_child(_epilogue)
		_add_mask(_epilogue.picture)
		_epilogue.finished.connect(_return_to_title)
		_label(panes[1], _captain_display_name() + "航海记　完", 25, InteriorTheme.COL_CRIMSON)
		if game.captain_id in Opening.East.IDS:
			var book:=_label(panes[1],"长风万里" if game.captain_id=="ming" else "一羽向西",20)
			book.add_theme_color_override("font_color",InteriorTheme.COL_SEPIA)
			for row in game.east.memories(game):
				var memory:=_label(panes[1],row,15)
				memory.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		var standing:=game.adventure_fame
		var category:="冒险"
		if game.captain_id in ["otto","catalina"]:
			standing=game.piracy_fame
			category="海盗"
		elif game.captain_id in ["ali","urano"]:
			standing=game.economy.trade_fame
			category="贸易"
		_label(panes[1], "%s声望　%d" % [category,standing], 20)
		_button(panes[1],"跳至下一幕",_skip_ending_scene)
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
		sea.harbor_aliases = game.harbor_aliases.duplicate()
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
		sea.storm_damage_ready.connect(_after_sea_time.bind(false))
		sea.fleet_contact.connect(_begin_defense_encounter)
		sea.regular_fleets = game.fleet_contacts
		sea.voyage_model = game
		sea.regular_fleet_contact.connect(_begin_regular_encounter)
		sea.merchant_reprisal.connect(_begin_regular_encounter.bind(true))
		sea.discoveries = game.discoveries
		sea.village_landing.connect(_visit_village)
		sea.returned_to_lisbon.connect(_dock)
		sea.arrived.connect(_arrive)
		sea.port_dock_prompt_requested.connect(_prompt_port_dock)
		_body.add_child(sea)
		_sailing_status = Label.new()
		_sailing_status.name = "SailingStatus"
		_sailing_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sailing_status.position = Vector2(10, 8)
		_sailing_status.add_theme_font_size_override("font_size", 14)
		_sailing_status.add_theme_color_override("font_color", InteriorTheme.COL_PAPER_HI)
		_sailing_status.add_theme_constant_override("line_spacing", 3)
		var panel := StyleBoxFlat.new()
		panel.bg_color = Color("#14292ce6")
		panel.border_color = InteriorTheme.COL_BRASS
		panel.set_border_width_all(1)
		panel.set_corner_radius_all(6)
		panel.content_margin_left = 72
		panel.content_margin_right = 12
		panel.content_margin_top = 7
		panel.content_margin_bottom = 7
		_sailing_status.add_theme_stylebox_override("normal", panel)
		_wind_rose = WindRose.new()
		_wind_rose.name = "WindRose"
		_wind_rose.position = Vector2(6, 6)
		_wind_rose.size = Vector2(60, 60)
		_sailing_status.add_child(_wind_rose)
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
		_refresh_input_hints()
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
				fight.selected.connect(_battle_command.bind(fight, "otto_settle"))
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
				fight.selected.connect(_battle_command.bind(fight, "campaign_settle"))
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
			battle.selected.connect(_battle_command.bind(battle, "fleet_finish"))
			_add_mask(battle)
			return
		if game.finale.is_sea_scene():
			sea.dialogue_paused = true
			_hide_sailing_view()
			if game.finale.is_battle() and game.finale.encounter_group >= 60:
				var world := _runtime_bridge.sync_from_legacy(game, sea)
				var live:Dictionary=world.ai_fleets.get("md-%02d"%game.finale.encounter_group,{})
				var opponent := game.finale.amazon_opponent(live if live.get("mode","reserved")!="reserved" else {})
				var engine := NegotiatedBattle.HexBattle.start(world, opponent, _story_deployment())
				if engine != null:
					_start_negotiated_battle(engine, opponent.nation)
					return
				push_error("Cannot initialize Amazon fleet battle")
			if game.finale.is_battle() and game.naval != null:
				var battle := preload("res://naval_battle_view.gd").new()
				battle.name = "MartinezBattle"
				_body.add_child(battle)
				battle.show_battle(game.naval)
				battle.selected.connect(_battle_command.bind(battle, "fleet_finish"))
				_add_mask(battle)
				return
			if game.finale.scene == "victory":
				var interior := _mount_interior(Interior.Mode.STORY, "亚马孙河口")
				interior.set_room_artwork(preload("res://joao_log_view.gd").ocean(), game.ship_name)
				_add_mask(interior.active_art())
				_show_dialogue_text(interior)
			else:
				_show_sea_story("massawa_sortie")
		elif game.massawa.is_sea_scene():
			sea.dialogue_paused = true
			_hide_sailing_view()
			if game.massawa.is_battle() and game.massawa.edge_steps_remaining == Opening.Massawa.BATTLE_EDGE_MOVES:
				var world := _runtime_bridge.sync_from_legacy(game, sea)
				var opponent := game.massawa.defense_from_fleets(world.ai_fleets)
				var engine := NegotiatedBattle.HexBattle.start(world, opponent, _story_deployment())
				if engine != null:
					_start_negotiated_battle(engine, opponent.nation)
					return
				push_error("Cannot initialize Massawa fleet battle")
			# Legacy saves partway through the former maneuver sequence.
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
	if (_on_quay and game.can_name_harbor()) or game.location in ["street", "square"] or game.location in Opening.FOREIGN_TOWNS:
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
			if not _town_followup.is_empty():
				_town_text.text = _town_followup
				_town_followup = ""
				return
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
	_town_followup = ""
	if beat == "0x080644":
		var pages := str(line[1]).split("。", false, 1)
		if pages.size() == 2:
			line = [line[0], pages[0] + "。"]
			_town_followup = pages[1]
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
	# The JP street recording ends inside the destination. Use the normal
	# facility action so the actor, story, visit and save advance together.
	# Catalina is already in the shipyard when her street replay begins.
	var first_door:=int({"ernst_amsterdam_opening_street":7,
		"pietro_genoa_opening_street":3,"ali_istanbul_opening_street":1}.get(scene_id,-1))
	if first_door>=0 and not game.location.ends_with("_room") and game.facility_steps().has(first_door):
		street_cell=game.facility_steps()[first_door]
		_act("door_%d"%first_door)
		return
	_render()


# The numbered SNDT lines use StoryPlayer. The compiled town text calls have
# their own addresses and use localized lines from the opening context.
const TOWN_REPLAY_LINES := {
	"0x08067C": ["洛克", "唉，少爷也真是的，每次都这样……嘀嘀咕咕……"],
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
		if slot==1 and game.merchant_board.active() and not game.merchant_board.state.jobs.is_empty():
			var order:Dictionary=game.merchant_board.state.jobs[0]
			quote+="　%s的%s还剩 %d 箱要交。"%[game.merchant_board.Map.data[order.to].name,game.merchant_board.Markets.data.names[order.good],order.qty-order.sold]
		elif slot==1 and game.merchant_board.active():
			var reports:=game.merchant_realm.local_news(game)
			if not reports.is_empty():quote+="　"+reports[0]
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
	if slot == 5 and game._court_issuer() >= Opening.Court.MING:
		npc = host
		greeting.speaker = host
		if game.diplomacy.requested_asylum >= 0 or not game._court_can_enter(game._court_issuer()):
			greeting.text = game._court_status()
		elif region == "sakai":
			greeting.text = "京都来的公家大人在堂上。若是递状领凭，请往奉行处。"
		else:
			greeting.text = "守备公公在殿前候着。请出示帖子。"
	if slot==10 and game.eastern_temple():
		npc="方丈"
		greeting.speaker = npc
		greeting.text="施主远道而来，可要为船上的人上一炷平安香？"
		icon="icon_logbook"
	if slot==10 and game.current_port_id() in Opening.MOSQUE_PORTS:
		npc="清真寺司事"
		greeting.speaker=npc
		if str(greeting.text)==PROPRIETOR_GREETINGS.church or str(greeting.text).contains("祭坛"):
			greeting.text="远客，一路风尘，先到廊下歇歇脚吧。"
	if game.current_port_id()==Opening.Harbors.SANTA_BARBARA:
		if slot==2:
			npc="滩边船工"
			greeting.text="潮水退下去就能看见船底。要补板或校舵，把船领到浅滩左侧。"
		elif slot==4:
			npc="聚落居民"
			greeting.text="把船停在指定水道。想问取水或近岸潮流，可以坐下慢慢说。"
		elif slot==3:
			npc="守泊人"
			greeting.text="从这儿取水和补给。沿小径还能去聚落和船坞。"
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
		# Keep the captain still while the departure confirmation is active.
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
		if game.current_port_id()==Opening.Harbors.SANTA_BARBARA:
			_add_port_actions(left,game.actions().filter(func(action:Dictionary)->bool:return action.id in ["fleet_yard_repair","wait_open"]),true)
		else:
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
	# A greyed-out palace option remains visible while a summons is open.
	if actions.any(func(a): return a.id == "court_diplomacy") and game._court_issuer() != game.fleet_flag() \
			and not game._court_can_request_asylum(game._court_issuer()):
		actions.append({"id":"asylum_unavailable", "label":"请求入籍" if game.stateless() else "亡命 · 改投他国"})
	var services := _add_port_actions(left, actions, true)
	if services == null:
		services = interior.create_action_tile_grid(left, 2)
	if slot == 3:
		if sail_prompt:
			interior.add_action_tile(services, "舰队情报 [%s]"%KeyLayout.hint(self,"info",true), _open_sail_ship_info, false, "icon_fleet").name = "SailFleetInfoTile"
		else:
			if game.isthmus.offered(game):
				interior.add_action_tile(services, "还船取契" if game.isthmus.hired() else "陆路换海", _open_isthmus, false, "icon_chart").name = "IsthmusTile"
			if not game.canal_pier_project().is_empty():
				interior.add_action_tile(services, "运河工程", _open_canal_project, false, "icon_chart").name = "CanalProjectTile"
			var mooring := interior.add_action_tile(services, "系留", _open_mooring_panel, false, "icon_anchor")
			mooring.name = "MooringTile"
			var sail_index := actions.find_custom(func(action: Dictionary) -> bool: return action.id == "sail")
			services.move_child(mooring, sail_index + 1)
			if game.trade_convoys.can_manage(game):
				interior.add_action_tile(services, "贸易分舰队", _open_trade_convoys, false, "icon_fleet").name = "PierTradeConvoyTile"
	# Mixing top-level commands into bottle, crew and hostess pages used
	# to offer two unrelated ways out. Only list news, officers and
	# gambling at the first level of the tavern.
	var in_tavern_task: bool = slot == 1 and actions.any(func(row): return row.id in ["tavern_services","host_leave"])
	if slot == 1 and not in_tavern_task and game._at_tavern_counter() and game.merchant_board.active():
		interior.add_action_tile(services, "商会消息", _open_company, false, "icon_logbook").name = "MerchantNewsTile"
	if slot == 6 and game._open_facility_slot() == slot:
		if game.trade_convoys.can_manage(game):
			interior.add_action_tile(services, "贸易分舰队", _open_trade_convoys, false, "icon_fleet").name = "GuildTradeConvoyTile"
		interior.add_action_tile(services, "商会商报", _open_company, false, "icon_guild").name = "MerchantBoardTile"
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
	if not in_tavern_task and not game.officer_offers().is_empty():
		interior.add_action_tile(services, "会见航海士", _show_officer_roster.bind(true), false, "icon_talk")
	if slot == 1 and not in_tavern_task and game._visit_is_current() and game._open_facility_slot() == slot and game._port_interaction_available():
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
			var focus_kind: Variant = supplies._buttons.find_key(get_viewport().gui_get_focus_owner())
			_render()
			var counter = _interior.find_child("SupplyCounter", true, false)
			counter.vessel.select(selected_ship)
			counter.vessel.item_selected.emit(selected_ship)
			counter.quantity.value = amount
			counter.operation.select(mode)
			counter.operation.item_selected.emit(mode)
			_save_receipt(receipt)
			if md_ui.enabled and _interior.md_detail:
				counter.focus_supply(str(focus_kind) if focus_kind != null else "water")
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
	panel.totals = interior.ledger_header()
	panel.populate(game.shipyard_menu_snapshot())
	panel.mount_split_wings(interior.left_wing_body(), interior.right_wing_body())
	if game._at_fleet_shipyard() and game.merchant_board.active():
		_button(interior.left_wing_body(), "自治港区 · 异地船务", _open_realm_yard).name = "MerchantRealmYardTile"
	panel.action_requested.connect(func(action: String, payload: Dictionary):
		if panel == _shipyard_panel:
			_act(action, "", 8, 0, payload)
	)


func _try_set_flagship(index: int, vessel_id: String) -> Dictionary:
	# The page may have been left open while the fleet changed. Resolve both
	# the position and the stable escort ID before touching either hull.
	if index <= 0 or index > game.fleet_prizes.size() or game.fleet_prizes[index-1].id != vessel_id:
		return {"ok":false, "message":"舰队已变动，请重新查看。"}
	var issue := game.flagship_change_issue(vessel_id)
	if not issue.is_empty():
		return {"ok":false, "message":issue}
	var previous := game.ship_name
	if not game.set_flagship(vessel_id):
		return {"ok":false, "message":"此时无法更换旗舰。"}
	var message := "%s已接任旗舰，%s转为僚舰。" % [game.ship_name,previous]
	if previous == game.ship_name or message.length() > 28:
		message = "第 %d 艘船已接任旗舰，原旗舰调至第 %d 位。" % [index+1,index+1]
	if game.sailors <= 0: message += "出航前请调配水手。"
	if is_instance_valid(sea): sea.queue_redraw()
	if not _autosave(): message = "旗舰已更换。自动存档失败，请手动保存。"
	return {"ok":true, "message":message}


func _set_flagship_in_list(index: int, vessel_id: String) -> void:
	var result := _try_set_flagship(index, vessel_id)
	_show_facility_fleet(result.message)


func _show_facility_fleet(receipt := "") -> void:
	if md_ui.enabled:
		_open_sail_ship_info()
		return
	var body := _open_ledger("船队概览", "FleetOverviewPanel")
	body.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	if not receipt.is_empty():
		_ledger_text(body,receipt,16,InteriorTheme.COL_CRIMSON).name = "FlagshipReceipt"
	var rows := _ledger_rows(body,310 if receipt.is_empty() else 250)
	# Read-only sheets use up/down to scroll. With escorts the list follows
	# the focused button, so the pad can select even the last of ten ships.
	rows.get_parent().name = "OverviewScroll" if game.fleet_prizes.is_empty() else "VesselScroll"
	_add_fleet_stamp(rows)
	_add_fleet_specs(rows)
	_ledger_back(body)
	var choices := rows.find_children("SetFlagship*","Button",true,false)
	if not choices.is_empty():
		choices.append(body.get_child(-1))
		for i in choices.size():
			var item: Button = choices[i]
			item.focus_neighbor_top = item.get_path_to(choices[i-1])
			item.focus_neighbor_bottom = item.get_path_to(choices[(i+1)%choices.size()])


func _add_port_actions(side: VBoxContainer, actions: Array, use_tiles := false) -> GridContainer:
	var used_ship_name: LineEdit
	var grid: GridContainer
	if use_tiles and not actions.is_empty():
		grid = _interior.create_action_tile_grid(side, 2)
	for i in actions.size():
		var action: Dictionary = actions[i]
		var id := str(action.id)
		var callback := _act.bind(id)
		if id == "inn_port_info":
			callback = _open_port_support
		elif id == "guild_job_start":
			callback = _inspect_guild_job.bind(id)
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
		button.set_meta("port_action",id)
		if id == "asylum_unavailable":
			button.disabled = true
			button.name = "PendingRoyalOrder"
			button.tooltip_text = "请先回国应召或复命。"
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


func _add_fleet_specs(rows: VBoxContainer) -> void:
	var roster := game.fleet_yard_roster()
	if roster.is_empty():
		_ledger_text(rows, "尚未拥有船只。")
	for index in roster.size():
		var ship := roster[index]
		var model := game._flagship_class() if index == 0 else Opening.FleetYard.Shipyard.native_shipyard_model(ship.type)
		var line := HBoxContainer.new()
		rows.add_child(line)
		var heading := _label(line, "%s　%s · %s" % [ship.name, "旗舰" if index == 0 else "护航船",
			model.get("name", ship.type)], 18, InteriorTheme.COL_CRIMSON)
		heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		heading.tooltip_text = heading.text
		if index > 0:
			var action := _menu_button(line,"设为旗舰",_set_flagship_in_list.bind(index,ship.id),34)
			action.name = "SetFlagship%d" % index
			action.tooltip_text = "保留两船的水手和货物，原旗舰转为僚舰。"
		var blueprint:Dictionary=Opening.Regional.entries.get(ship.type,{})
		if not blueprint.get("ability","").is_empty():
			var ability:=str(blueprint.ability)
			if index>0:ability+="（须任旗舰）"
			if index==0 and ship.type=="variant_jp_3":
				var home:=int(game.merchant_realm.state.get("return_port",-1))
				if home>=0:ability+=" · "+game._snapshot_port_name(home)
			_ledger_text(rows,ability)
		_ledger_text(rows, "船员 %d / %d 人　耐久 %d / %d　火炮 %d / %d" % [ship.crew,
			ship.crew_max, ship.hull, ship.hull_max, ship.guns, ship.gunports])
		_ledger_text(rows, "货舱 %d / %d　炮弹 %d　舵力 %d　推进 %d" % [ship.occupied,
			ship.hold, ship.ammo, ship.rudder, ship.propulsion])


func _open_mooring_panel(message := "") -> void:
	var body := _open_ledger("船只系留", "MooringPanel", Vector2(566, 0))
	var port := game.current_port_id()
	var dock := game.moored_ships_at(port)
	var fleet := game.fleet_yard_roster()
	var fleet_limit := Opening.NavalBattle.FLEET_LIMIT
	_ledger_text(body, "本港泊位　%d / %d　　在役船只　%d / %d" % [
		dock.size(), Opening.MOORING_LIMIT, fleet.size(), fleet_limit], 16).name = "MooringCapacity"
	var rows := _sheet_items(body,304 if message.is_empty() else 257)
	_book_heading(rows,"在役船只")
	if not fleet.is_empty():
		_ledger_text(rows, "%s　·　旗舰不可系留" % fleet[0].name).name = "MooringFlagship"
	for index in range(1, fleet.size()):
		var reason := game.moor_ship_issue(index - 1)
		_add_mooring_row(rows, fleet[index], index - 1, true, reason)
	if not dock.is_empty():_book_heading(rows,"本港系留")
	var retrieval_issue := "在役舰队已满。" if fleet.size() >= fleet_limit else ""
	for index in dock.size():
		_add_mooring_row(rows, dock[index], index, false, retrieval_issue)
	var other_ports := game.moored_ships.keys()
	other_ports.erase(port)
	other_ports.sort()
	if not other_ports.is_empty():
		_book_heading(rows,"他港系留")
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
		_change_mooring.bind(index, storing, str(ship.name)), 34)
	action.custom_minimum_size.x=114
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


# The two new captains already own a ship before their first sailing.
# Only the original opening lessons need the introductory counter.
func _standard_pier() -> bool:
	return game.at_supply_pier() and (game._departed or game.captain_id in Opening.East.IDS)


func _sail_info_available() -> bool:
	return game._departure_confirmation and "confirm_sail" in _action_ids()


func _open_sail_ship_info() -> void:
	var body := _open_ledger("", "SailShipInfoPanel", Vector2(686,0))
	if game.fleet_yard_roster().is_empty():
		_ledger_text(body,"尚未拥有船只。")
		_ledger_back(body)
		return
	preload("res://fleet_info_book.gd").new().mount(self,body)


func _fleet_page(direction:int)->bool:
	if not is_instance_valid(_port_popup) or _port_popup.name!=&"SailShipInfoPanel":return false
	var book:=_port_popup.find_child("FleetBook",true,false)
	if not is_instance_valid(book):return false
	book.step(direction)
	return true


func _open_port_support() -> void:
	if "inn_port_info" not in _action_ids():
		return
	var body := _open_ledger("港口支持率", "PortSupportPanel", Vector2(370, 0))
	var rows := _sheet_items(body,194)
	_ledger_text(rows, game.inn_port_information(), 17).name = "PortSupportDetails"
	_ledger_back(body)


func _guild_sheet(title:String, panel:String) -> VBoxContainer:
	var body := _open_ledger("", panel, Vector2(594,0))
	body.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	body.add_theme_constant_override("separation",7)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",9)
	body.add_child(header)
	var crest := TextureRect.new()
	crest.texture = preload("res://port_ui/assets/ui/icon_guild.png")
	crest.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	crest.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.custom_minimum_size = Vector2(24,24)
	header.add_child(crest)
	_label(header,title,19,InteriorTheme.COL_CRIMSON).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_label(header,game._snapshot_port_name(game.current_port_id())+"　"+game.calendar_text(),13,Color("#735334"))
	body.add_child(HSeparator.new())
	return body


func _guild_focus(body: VBoxContainer) -> void:
	var border := StyleBoxFlat.new()
	border.draw_center=false
	border.border_color=Color("#b85419")
	border.set_border_width_all(3)
	for button in body.find_children("*","Button",true,false):
		button.set_meta("own_focus_style",true)
		button.add_theme_stylebox_override("focus",border)


func _guild_rows(body:VBoxContainer, bottom:int) -> VBoxContainer:
	var rows := _ledger_rows(body)
	var scroll := rows.get_parent() as ScrollContainer
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	var resize := func():
		if not is_instance_valid(rows) or not is_instance_valid(scroll):return
		var limit := maxf(72.0,get_viewport_rect().size.y-bottom)
		scroll.custom_minimum_size.y=clampf(rows.get_combined_minimum_size().y+4.0,44.0,limit)
	rows.minimum_size_changed.connect(resize)
	resize.call_deferred()
	return rows


func _inspect_guild_job(id: String) -> void:
	if id not in _action_ids():
		return
	var listing := id.begins_with("guild_job_list_")
	var details := game.guild_job_details(id)
	if details.is_empty():
		return
	var body:=_guild_sheet(Opening.GuildJobs.LABELS[details.kind],"GuildJobDetails")
	var rows:=_guild_rows(body,232)
	_book_heading(rows,"公会引荐" if details.referral else "委托详情","期限 %d 个月　%s%d 金币"%[Opening.GuildJobs.TERM_MONTHS,"预计报酬 " if details.referral else "报酬 ",details.reward])
	for key:String in details.fields:
		_book_line(rows,key,details.fields[key],BOOK_SEPIA if key=="信中所言" else InteriorTheme.COL_INK)
	if details.can_start and md_ui.enabled:
		_popup_back = _open_guild_jobs.bind(id) if listing else _close_port_popup
		var prompt := "请我引见这位客人吗？" if details.referral else "这桩差事，您接吗？"
		body.add_child(HSeparator.new())
		_ledger_text(body, prompt, 16)
		var hands := md_ui.binary(body, "接受介绍" if details.referral else "接受委托", _act.bind(id), "返回", _popup_back, true)
		hands.get_child(0).name = "GuildJobAccept"
		return
	if details.can_start:
		_button(body, "接受介绍" if details.referral else "接受委托", _act.bind(id), true).name = "GuildJobAccept"
	else:
		_ledger_text(rows, "请先腾出货舱。", 15, InteriorTheme.COL_CRIMSON)
	_ledger_back(body, _open_guild_jobs.bind(id) if listing else Callable())
	_guild_focus(body)


func _open_realm_yard() -> void:
	MerchantRealmView.show_yard(self)


func _open_realm_commissions() -> void:
	MerchantRealmView.show_commissions(self)


func _company_act(action:String,id:="") -> void:
	if game.company_action(action,id):
		var receipt := game.last_receipt
		_save_receipt("",false)
		_open_company("plans" if action in ["commission","handover"] else "people" if action=="hire" else "orders",receipt)
	else:
		_message("未能办理，请核对所在港口、应交物资、金钱和船队名额。","warning")


func _deliver_gazette() -> void:
	if is_instance_valid(_east_page) or game.has_reached_ending():return
	var board:=game.merchant_board
	if not board.active() or board.region(game.current_port_id())<0 or game.is_at_sea():return
	if page!="play" or story_preview_active or not game._port_interaction_available() or _has_gameplay_modal():return
	if is_instance_valid(port_ui) and port_ui.is_cutscene_active():return
	board.World.open_issue(board,game,game._bank_elapsed_days)
	if board.state.world.unread:_gazette(0,true)

func _gazette(index:int,arrival:bool,from_log:=false) -> void:
	var board:=game.merchant_board
	var w:Dictionary=board.state.world
	board.World.open_issue(board,game,game._bank_elapsed_days)
	if index not in range(w.issues.size()):return
	var issue:Dictionary=w.issues[index]
	var month:=int(issue.month)
	if index==0:w.unread=false
	var body:=_open_ledger("港 口 商 报","PortGazette",Vector2(686,0))
	body.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	var title:=body.get_child(0) as Label
	body.remove_child(title)
	var mast:=HBoxContainer.new()
	body.add_child(mast)
	body.move_child(mast,0)
	var icon:=TextureRect.new()
	icon.texture=load("res://art/md_interface/book.res")
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size=Vector2(32,32)
	mast.add_child(icon)
	title.add_theme_font_size_override("font_size",23)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	mast.add_child(title)
	_label(mast,"%d 年 %d 月　·　%s"%[floori(month/12.0),month%12+1,"本期" if index==0 else "往期"],16,InteriorTheme.COL_SEPIA)
	var rows:=_ledger_rows(body,338)
	rows.get_parent().name="GazetteScroll"
	var edge:=_label(mast,"",15,InteriorTheme.COL_CRIMSON)
	edge.name="GazettePage"
	edge.mouse_filter=Control.MOUSE_FILTER_STOP
	edge.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	var paper:=rows.get_parent() as ScrollContainer
	var track:=paper.get_v_scroll_bar()
	var update:=func(_value:=0.0):
		var last:=track.max_value-track.page
		edge.visible=last>0.5
		edge.text="↑ 上栏" if track.value>=last-0.5 else "下栏 ↓" if track.value<0.5 else "↑ 翻阅 ↓"
	track.changed.connect(update)
	track.value_changed.connect(update)
	edge.gui_input.connect(func(e:InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
			var up:bool=edge.text=="↑ 上栏" or (edge.text=="↑ 翻阅 ↓" and e.position.x<edge.size.x*.5)
			paper.scroll_vertical+=(-1 if up else 1)*maxi(74,int(track.page)-30)
			edge.accept_event()
	)
	rows.add_theme_constant_override("separation",5)
	var scroll:=rows.get_parent() as ScrollContainer
	var cap:=scroll.custom_minimum_size.y
	rows.resized.connect(func():scroll.custom_minimum_size.y=clampf(rows.get_combined_minimum_size().y+5,170,cap))
	var current:=index==0
	var articles:=_gazette_articles(board,issue,current)
	for i in articles.size():
		var story:Dictionary=articles[i]
		if i>0:rows.add_child(HSeparator.new())
		if i==0:
			var headline:=_company_text(rows,story.title,21,InteriorTheme.COL_CRIMSON)
			headline.name="GazetteHeadline"
			if story.title=="商会实力榜":_book_tip(headline,"按出刊时已知商会和海域统计。\n"+COMPANY_HINTS["实力"])
			if story.text!="":_company_text(rows,story.text,16)
		else:
			var line:=HBoxContainer.new()
			line.add_theme_constant_override("separation",14)
			rows.add_child(line)
			var rubric:=_label(line,story.title,16,InteriorTheme.COL_CRIMSON)
			if story.title=="商会实力榜":_book_tip(rubric,"按出刊时已知商会和海域统计。\n"+COMPANY_HINTS["实力"])
			rubric.custom_minimum_size.x=81
			rubric.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
			var items:=VBoxContainer.new()
			items.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			items.add_theme_constant_override("separation",6)
			line.add_child(items)
			for item in str(story.text).split("\n",false):_company_text(items,item,15)
	var actions:=HBoxContainer.new()
	body.add_child(actions)
	for step in [1,-1]:
		var turn:=_menu_button(actions,"上期" if step==1 else "下期",_gazette.bind(index+step,arrival,from_log),38)
		turn.name="GazetteOlder" if step==1 else "GazetteNewer"
		turn.disabled=(index+step) not in range(w.issues.size())
		turn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_popup_back=_close_port_popup if arrival else _open_company.bind("news")
	if from_log:_popup_back=_open_voyage_log.bind(4)
	var close:=_menu_button(actions,"返回日志" if from_log else ("收起商报" if arrival else "返回商会"),_popup_back,38)
	close.name="GazetteClose"
	close.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	close.grab_focus()

# Old editions used a dated log. Clean it for publication without rewriting the save.
static func _gazette_sentence(raw:String) -> String:
	var line:=raw
	var split_at:=line.find("日　")
	if split_at>=0 and split_at<=6:line=line.substr(split_at+2)
	if line.contains("本季自行交货"):line=line.get_slice("，",0)+"。"
	if line.contains("完成 ") and line.contains(" 单"):line=line.get_slice("，",0)+"。"
	if line.contains("商会") and line.contains("舰队，聘"):
		for action in ["购置第","组建第"]:
			if not line.contains(action):continue
			var prefix:=line.get_slice(action,0)
			var captain:=line.get_slice("舰队，聘",1).get_slice("领航",0)
			if not captain.is_empty():return prefix+"增派舰队，由"+captain+"领航。"
	return line.replace("共同经营商会","共同经营")

func _gazette_articles(board,issue:Dictionary,current:bool) -> Array:
	var known:Dictionary=board.intelligence(game)
	var articles:=[]
	var politics:=PackedStringArray()
	var departures:=PackedStringArray()
	var commerce:=PackedStringArray()
	var trade:=PackedStringArray()
	var main:=PackedStringArray()
	var fronts:Dictionary=issue.get("fronts",{})
	var order:=fronts.keys()
	order.sort()
	for id in order:
		var article:Dictionary=fronts[id]
		if articles.is_empty():articles.append(article)
		else:politics.append(article.title+"。"+article.text)
	if current:
		var opponents:Array=board.state.world.wars.keys()
		opponents.sort()
		for id in opponents:
			var war:Dictionary=board.state.world.wars[id]
			if not fronts.has(id):politics.append(board.World.Wars.headline(board,game,war))
		var contract:=game.merchant_realm.bulletin(game)
		if contract!="":politics.append(contract)
		var ring:String=board.World.coalition_line(board)
		if ring!="" and board.public_dispatch(known,ring):main.append(ring)
		var contest:String=board.World.front(board,"rivalry")
		if contest!="" and board.public_dispatch(known,contest):main.append(contest)
	for raw in board.local_dispatches(known,issue.news):
		var line:=_gazette_sentence(raw)
		if line in main:continue
		if line.contains("包围网") or line.contains("商战"):main.append(line)
		elif line.contains("远征舰队已从") and line.contains("启航，驶向"):
			var route:=line.replace("远征舰队已从","　").replace("启航，驶向"," → ").trim_suffix("。")
			if route not in departures:departures.append(route)
		elif line.contains("商会") and (line.contains("增派舰队") or line.contains("购置第") or line.contains("组建第")):trade.append(line)
		elif line.contains("运河通航") or line.begins_with("《") or line.contains("旧钟") or line.contains("旧船契") or line.contains("拓展") or line.contains("商站") or line.contains("撤出") or line.contains("脚跟"):trade.append(line)
		elif line.contains("首席"):commerce.append(line)
		elif line.begins_with("行情 · ") or line.begins_with("商会来信 · ") or line.begins_with("远洋回信 · "):trade.append(line)
		else:politics.append(line)
	if not main.is_empty():
		var lead:=main[0]
		var title:="商会角力"
		if articles.is_empty():
			if lead.contains("牵制"):
				title=lead.get_slice("牵制",1).trim_suffix("。")+"遭遇联合抵制"
			elif lead.contains("打响商战"):
				title=lead.get_slice("打响商战",0).get_slice("在",1)+"商战升温"
			elif lead.contains("解散"):title="商会联盟解散"
		articles.append({"title":title,"text":"\n".join(main)})
	var standings:String=board.league_article(issue,known)
	if standings not in ["","本期暂无商会上榜。"]:articles.insert(mini(1,articles.size()),{"title":"商会实力榜","text":standings})
	if not politics.is_empty():articles.append({"title":"各国动向","text":"\n".join(politics)})
	if not trade.is_empty():articles.append({"title":"商路变迁","text":"\n".join(trade)})
	if not commerce.is_empty():articles.append({"title":"首席更替","text":"\n".join(commerce)})
	var markets:=PackedStringArray()
	for raw in board.local_dispatches(known,issue.markets):markets.append(_gazette_sentence(raw))
	if not markets.is_empty():
		if articles.is_empty():
			var lead:=markets[0]
			var focus:=lead.get_slice("　",0)
			var title:=focus+"的首席之争" if lead.contains("　") else "远洋商情"
			articles.append({"title":title,"text":lead})
			markets.remove_at(0)
		if not markets.is_empty():articles.append({"title":"各地商情","text":"\n".join(markets)})
	if not departures.is_empty():articles.append({"title":"远征舰队","text":"\n".join(departures)})
	if current and not issue.digest.is_empty():
		var prior:=PackedStringArray()
		for raw in board.local_dispatches(known,issue.digest):prior.append(_gazette_sentence(raw))
		if not prior.is_empty():articles.append({"title":"前情回顾","text":"\n".join(prior)})
	if current and board.state.world.has("warning") and "self" in board.state.world.warning.members:
		var plan:Dictionary=board.state.world.warning
		var threat:String=board.World.warning_line(board)
		if not board.public_dispatch(known,threat):
			var area:String=board.World.region(board,plan.zone) if known.zones.has(plan.zone) else "外海"
			articles.push_front({"title":"商战预警","text":"%s有商会准备向本会发起商战，距开战还有 %d 天。"%[area,int(plan.due-board.state.day)]})
	if articles.is_empty():articles.append({"title":"本期简讯","text":"本期尚未收到已知海域的商讯。"})
	return articles

# All columns share the same ratios within each table. Labels may wrap without
# moving the next row's figures or hiding the rest of a long name.
func _book_columns(rows:Control,values:Array,ratios:Array,head:=false,firm:="",numbers:Array=[]) -> HBoxContainer:
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",9)
	rows.add_child(row)
	for i in values.size():
		var cell:=HBoxContainer.new()
		cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		cell.size_flags_stretch_ratio=ratios[i]
		cell.add_theme_constant_override("separation",6)
		row.add_child(cell)
		if i==0 and not firm.is_empty() and firm!="self":cell.add_child(CompanyCrests.icon(firm))
		var tint:=BOOK_SEPIA if head else InteriorTheme.COL_INK
		if i==0 and firm=="self":tint=InteriorTheme.COL_CRIMSON
		var text:=_ledger_text(cell,str(values[i]),16,tint)
		text.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		if i in numbers:text.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	return row


func _book_firm(rows:Control,firm:String,caption:String,aside:String) -> Label:
	var row:=HBoxContainer.new()
	rows.add_child(row)
	row.add_theme_constant_override("separation",8)
	row.add_child(CompanyCrests.icon(firm))
	var title:=_ledger_text(row,caption,16,InteriorTheme.COL_CRIMSON)
	title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var end:=_label(row,aside,16,BOOK_SEPIA)
	end.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	return title


const COMPANY_HINTS:={
	"份额":"每月一日按销售金额结算，旧账逐月减重。\n即使没有竞争对手，停卖也会流失份额。",
	"改选":"每 90 天改选。仅第一名参选。\n本会至少 %d%%，领先 %d 个百分点。\n其他商会至少 %d%%，领先 %d 个百分点。\n无人达标则原首席留任，原本空缺则继续空缺。",
	"货款":"自营和分舰队销售记入本会。\n合作货单按交货箱数记入委托方，运费不计。",
	"实力":"最强的一区每占 1% 得 10 分，其余各区每占 1% 得 5 分。\n只计已开图地区，月初结算。同分并列。",
	"区数":"在已开图的地区中，有销售份额的经营区数量。",
	"转会":"两条途径任选其一。合作交货加 10 友好，各区通算。\n独营须本区第一，本会至少 35%，对方至多 15%，领先 20 个百分点。\n本区近 90 天的独营货单，同一对港口往返只算一条。收到邀请后到酒馆面谈。",
	"图纸":"在经营区公会接单，依次前往各站公会交接。不限期，可兼办多家。\n母港区首席可凭合作或聘到资深航海士直接领图，图纸长期有效。",
	"货单":"自费买货，运费另付。合作交齐加 10 友好，销售额归对方。\n独营的销售额归本会，每 12 天换一批货单。",
	"商会排名":"仅统计已结识的商会和已开图海域。\n入港遇到当地有份额的商会、目击商船或签下货单即可结识。",
	"地区份额":"本月销售在下月一日结算。停卖后市场份额会逐月下降。",
	"商报":"查阅最近十二期，往期排名保留当时的统计结果。"
}

func _book_tip(node:Control,tip:String)->void:
	if tip.is_empty():return
	node.tooltip_text=tip
	if not node is BaseButton:node.mouse_filter=Control.MOUSE_FILTER_PASS

func _company_columns(line:Control,tips:Dictionary)->void:
	for idx in tips:
		var cell:=line.get_child(idx) as Control
		_book_tip(cell,tips[idx])
		_book_tip(cell.get_child(-1),tips[idx])

func _back_to_company(id:String,tab:String)->void:
	_open_company(tab)
	_restore_firm_focus.call_deferred(id,tab)

func _restore_firm_focus(id:String,tab:String)->void:
	if not is_instance_valid(_port_popup):return
	var node:=_port_popup.find_child("LocalSeat" if tab=="standings" else "CompanyRank_"+id,true,false) as Control
	if node!=null:
		node.grab_focus()
		var scroll:=_port_popup.find_child("JournalScroll",true,false) as ScrollContainer
		if scroll!=null:scroll.ensure_control_visible.call_deferred(node)

func _track_company(id:String,tab:String,cancel:bool,local_zone:=-1)->void:
	var board:=game.merchant_board
	if cancel:board.Rival.cancel(board,id)
	else:board.Rival.follow(board,board.intelligence(game),id,local_zone)
	_firm_detail(id,tab,local_zone)
	_focus_challenge.call_deferred()

func _focus_challenge()->void:
	if not is_instance_valid(_port_popup):return
	var button:=_port_popup.find_child("TrackRival",true,false) as Button
	if button:button.grab_focus()

func _competition_card(rows:Control,id:String,tab:String,known:Dictionary,local_zone:int)->void:
	var board:=game.merchant_board
	var pursuit:Dictionary=board.Rival.view(board,known,"pursuit")
	var victor:Dictionary=board.Rival.view(board,known,"victory")
	if not victor.is_empty() and id in [victor.id,"self"]:
		_book_line(rows,"夺席记录","%s　·　胜过%s商会　　用时 %d 天"%[board.World.region(board,victor.zone),board.label(victor.id),int(victor.day)-int(victor.since)],InteriorTheme.COL_CRIMSON)
	var active:=not pursuit.is_empty()
	var focus:Dictionary=pursuit
	if not active:
		focus=board.Rival.local_seat(board,known,local_zone) if local_zone>=0 else board.Rival.target_for(board,known,id)
	if focus.is_empty() or (focus.id!=id and id!="self"):return
	var area:String=board.World.region(board,int(focus.zone))
	var target:String=board.label(focus.id)+"商会"
	var market:Dictionary=board.Rival.race(board,int(focus.zone))
	var status:="达标" if market.winning else "未达标"
	var note:="取得首席须占至少 %d%%，领先第二名至少 %d 个百分点。按季评选，只计实际销售。"%[market.share,market.lead]
	note+="\n跟踪地区后，对手更替不改变目标。可随时取消，不影响主线。"
	if id=="self" and not active:return
	var progress:="本会 %.1f%%　对手最高 %.1f%%　%s　距评选 %d 天"%[market.own,market.other,status,market.days]
	var forecast:=board.Rival.guidance(board,game,int(focus.zone))
	note+="\n"+forecast+"\n估算只看本区卖价总额，假定同行不再售货。份额每月更新，实际结果以评选日为准。"
	if id=="self":
		_book_tip(_book_line(rows,"挑战中",target+"　·　"+area+"首席"),note)
	else:
		var action:="争夺首席" if focus.get("district",false) else "挑战首席"
		if focus.get("vacant",false):
			action="竞逐空席"
			note="本区尚无首席。所列为当地主要对手，评选仍与全区所有商会比较。\n"+note
		var text:=("取消跟踪　·　" if active else action+"　·　")+area
		var launch:=_menu_button(rows,text,_track_company.bind(id,tab,active,local_zone),31)
		launch.name="TrackRival"
		_book_tip(launch,note)
	_book_tip(_book_line(rows,"夺席进度",progress,InteriorTheme.COL_CRIMSON if market.winning else InteriorTheme.COL_INK),note)
	if active:_book_tip(_book_line(rows,"下月估算",forecast),note)

func _rival_heading(rows:Control,known:Dictionary,z:int,local_tab:=false)->void:
	var b:=game.merchant_board
	var mark:Dictionary=b.Rival.view(b,known,"pursuit")
	var active:=not mark.is_empty()
	if not active and b.state.get("challenge",{}).has("pursuit"):return
	if active and local_tab and mark.zone!=z:return
	if not active and not local_tab:mark=b.Rival.view(b,known)
	if mark.is_empty():mark=b.Rival.local_seat(b,known,z)
	if mark.is_empty():return
	var area:String=b.World.region(b,int(mark.zone))
	var nameplate:String=b.label(mark.id)+"商会"
	var title:String
	var tip:String
	var district:bool=mark.get("district",false)
	if active:
		var race:Dictionary=b.Rival.race(b,int(mark.zone))
		title="挑战中　·　%s首席　　对手 %s　　本会 %.1f%%　距评选 %d 天"%[area,nameplate,race.own,race.days]
		tip="查看夺席进度或取消跟踪。"
	elif district:
		var vacancy:bool=mark.vacant
		title=("本区竞席" if vacancy else "本区首席")+"　·　%s　　%s　　%d 支舰队"%[area,nameplate,b.owned_slots(mark.id).size()]
		tip="本区首席空缺。这里列出已结识的大商会中本区份额最高的一家，夺席要领先全区其他商会。" if vacancy else "现任首席可能是上季留任。点击查看商会详情，争夺本区首席。"
	else:
		title="商海劲敌　·　%s　　%s首席　　%d 支舰队"%[nameplate,area,b.owned_slots(mark.id).size()]
		tip="上季凭销售取得首席，且舰队规模、出勤和地区份额达标。点击查看或跟踪，不影响主线。"
	var tab:="standings" if local_tab else "nations"
	var btn:=_menu_button(rows,title,_firm_detail.bind(mark.id,tab,z if local_tab or district else -1),33)
	btn.name="LocalSeat" if local_tab else "RivalCard"
	_book_tip(btn,tip)

func _firm_detail(id:String,tab:String,local_zone:=-1)->void:
	var b:=game.merchant_board
	if not b.acquainted(id) or id.is_empty() or b.absorbed(id):return
	var known:=b.intelligence(game)
	var mine:=id=="self"
	var slots:=b.owned_slots(id)
	var friendly:=game.trade_convoys.snapshot()
	var count:=1+friendly.size() if mine else slots.size()
	var title:=b.label(id)+("" if mine else "商会")
	var body:=_open_ledger(title+" · 详情","CompanyDetail",Vector2(732,0))
	body.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	var table:=b.strength_table(known)
	var scores:={}
	for who in table:scores[who]=table[who].score
	var position:="未上榜"
	for entry in b.league_order(scores):
		if entry.id==id and entry.place>0:position="第 %d 名"%entry.place
	var rows:=_book_rows(body,361,game.calendar_text())
	rows.add_theme_constant_override("separation",5)
	var heading:="本会" if mine else str(b.firms[id].nation)
	_book_heading(rows,heading+"　"+position,"实力 %d　　经营区 %d　　舰队 %d 支"%[scores[id],table[id].areas,count])
	_book_tip(rows.get_child(-1).get_child(-1),COMPANY_HINTS["实力"])
	if not mine:
		_merchant_history(rows,id,known)
		_firm_treaties(rows,id,tab,local_zone)
		var conflict:Dictionary=b.state.world.rivalry
		var plan:Dictionary=b.state.world.get("warning",{})
		for incident in [conflict,plan]:
			if id not in incident.get("members",[]):continue
			var rival:String=incident.members[1] if incident.members[0]==id else incident.members[0]
			var opponent:=b.label(rival) if known.firms.has(rival) else "未识商会"
			var arena:String=b.Data.data.regions[int(incident.zone)].name if known.zones.has(int(incident.zone)) else "未探明海域"
			_book_line(rows,"商战",arena+"　对手 "+opponent+("　%d 天后开战"%[int(incident.due-b.state.day)] if incident.has("due") else "　交战中"),InteriorTheme.COL_CRIMSON)
		if b.World.Growth.rebuilding(b,id)>0:_book_line(rows,"战损","舰队整编中")
	_competition_card(rows,id,tab,known,local_zone)
	_book_heading(rows,"旗下舰队")
	if mine:
		_book_line(rows,"本队","提督领航　·　"+game._snapshot_port_name(game.current_port_id()))
		for fleet in friendly:
			var vessel:String=fleet.ship.name
			if fleet.has("charter"):
				var row:=_book_line(rows,b.label(fleet.charter)+"驻队",b.president(fleet.charter).name+"　"+vessel+"　"+game._snapshot_port_name(fleet.home))
				row.size_flags_vertical=Control.SIZE_SHRINK_CENTER
				var old_paper:=_menu_button(row.get_parent(),"商会旧档",_charter_history.bind(fleet.charter,tab,local_zone),32)
				old_paper.name="CharterRead_"+str(fleet.charter)
				old_paper.custom_minimum_size.x=118
			else:_book_line(rows,"分舰队",vessel+"　"+("已召回" if fleet.state=="recalled" else "在外经营"))
	else:
		var widths:=[0.78,1.84,1.14,1.02,1.95]
		_book_columns(rows,["编队","船长","动向","商 / 护","驻港与航路"],widths,true)
		for n in slots.size():
			var fleet:Dictionary=b.state.fleets.get(slots[n],{})
			var skipper:String=fleet.get("captain","branch_"+id+"_"+str(n+1) if n>0 else "")
			var officer:Dictionary=b.registry.get(skipper,{})
			var days:=int(fleet.get("ready",0)-b.state.day)
			var sailing:bool=days>0 and fleet.has("zone")
			var status:="整修 %d 天"%days if days>0 else "候航"
			var berth:=int(b.state.docks[slots[n]])
			var home_name:String=b.Map.data[berth].name if b.on_chart(known,berth) else "未探明港"
			var route:="驻"+home_name
			var destination:=""
			var hulls:="—"
			if sailing:
				var seen:bool=known.zones.has(int(fleet.zone))
				status="返港中" if fleet.paid else "运货中"
				if seen and fleet.has("trade"):
					if fleet.paid:status="载货返港" if fleet.freight.units>0 else "空船返港"
					elif fleet.freight.units==0:status="前往进货"
				route="未探明海域"
				if seen:
					var target:=int(fleet.source if fleet.paid else fleet.to)
					var start:=int(fleet.to if fleet.paid else fleet.source)
					var origin:String=b.Map.data[start].name if b.on_chart(known,start) else "未探明港"
					var arrival:String=b.Map.data[target].name if b.on_chart(known,target) else "未探明港"
					destination=origin+" → "+arrival
					route=destination if destination.length()<=10 else "往"+arrival
					var profile:=b.Raids.strength(game,fleet)
					hulls="%d / %d"%[int(profile.traders),int(profile.guards)]
			var line:=_book_columns(rows,["第%d队"%(n+1),officer.get("name","待命"),status,hulls,route],widths)
			var dock_note:=("本港　" if slots[n]==id else "常驻　")+home_name
			if not destination.is_empty():dock_note+="\n"+destination
			if b.state.recall.has(slots[n]):dock_note+="\n交清旧货后调驻"
			_company_columns(line,{4:dock_note,3:"商船与护航船的艘数。"})
			if sailing and fleet.has("trade") and known.zones.has(int(fleet.zone)):
				var cargo:Dictionary=fleet.freight
				var eta:int=int(fleet.ready if fleet.paid else fleet.due)-int(b.state.day)
				var manifest:="空舱" if cargo.units==0 else "%s %d 箱"%[b.Markets.data.names[cargo.good],cargo.units]
				_company_columns(line,{2:"%s　预计 %d 天后到港"%[manifest,eta]})
			if not officer.is_empty():
				var cell:=line.get_child(1)
				var face:=preload("res://character_portraits.gd").for_officer(officer)
				if face:
					var art:=MerchantPortrait.mount(_menu_texture(face,Vector2(30,36)),true)
					cell.add_child(art)
					cell.move_child(art,0)
				_book_tip(cell.get_child(-1),"航海 %d　战斗 %d　　完成 %d 航次"%[b.World.Growth.navigation(b,officer),officer.combat,fleet.get("trips",0)])
	_book_heading(rows,"经营区","已知海域")
	var named:=false
	var columns:=["地区与外埠","份额","经营情况"]
	var ratios:=[2.65,0.95,1.4]
	var numeric:=[1]
	if mine:
		columns.insert(2,"本月已售")
		ratios.insert(2,1.48)
		numeric.append(2)
	var last:=columns.size()-1
	for z in b.Data.data.regions.size():
		if not known.zones.has(z):continue
		var region:=b.ranking(z)
		var value:=int(region.scores.get(id,0))
		# An unreported sale must not reveal a rival's presence before settlement.
		var fresh:=int(b.state.sales.get(str(z),{}).get("self",0)) if mine else 0
		var office:=b.World.office_at(b.state.world,id,z)
		if value==0 and fresh==0 and office.is_empty():continue
		if not named:
			var fields:=_book_columns(rows,columns,ratios,true,"",numeric)
			if mine:
				LedgerCues.currency_header(fields.get_child(2))
				_company_columns(fields,{2:COMPANY_HINTS["货款"]})
			fields.get_child(last).get_child(0).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			named=true
		var seat:="地区首席" if b.state.chairs.get(str(z),"")==id else ""
		var area:String=b.Data.data.regions[z].name
		if not office.is_empty():
			var port:=int(office.port)
			area+=" · "+(str(b.Map.data[port].name) if b.on_chart(known,port) else "未探明港")
			if seat.is_empty():seat="外埠" if office.established else "试营"
		var cells:=[area,"%.1f%%"%(100.0*value/region.total),seat if not seat.is_empty() else "—"]
		if mine:cells.insert(2,str(fresh))
		var line:=_book_columns(rows,cells,ratios,false,"",numeric)
		line.get_child(last).get_child(0).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		if not office.is_empty():
			var origin:=int(office.origin)
			var source:String=b.Data.data.regions[origin].name if known.zones.has(origin) else "未探明海域"
			var detail:="从%s开埠，常驻 %d 队。"%[source,b.Stations.count_at(b,id,int(office.port))]
			_company_columns(line,{0:detail,last:detail})
	if not named:_ledger_text(rows,"已知海域暂无经营记录。",16,BOOK_SEPIA)
	_ledger_back(body,_back_to_company.bind(id,tab))

func _show_league(rows:VBoxContainer,z:int,known:Dictionary)->void:
	var b:=game.merchant_board
	var table:=b.strength_table(known)
	var figures:={}
	for id in table:figures[id]=table[id].score
	_book_heading(rows,"商会实力榜","已结识 %d / %d"%[known.firms.size()-2,b.firms.size()-b.state.world.get("absorbed",{}).size()])
	_book_tip(rows.get_child(-1).get_child(0),COMPANY_HINTS["商会排名"])
	_rival_heading(rows,known,z)
	var ratios:=[0.54,1.23,1.96,0.59,0.62,0.62,0.59,0.97]
	var header:=_book_columns(rows,["名次","商会","会长","性格","实力","舰队","区数","最高份额"],ratios,true,"",[4,5,6,7])
	var head_pad:=MarginContainer.new()
	head_pad.add_theme_constant_override("margin_left",16)
	rows.add_child(head_pad)
	header.reparent(head_pad,false)
	header.get_child(0).get_child(0).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	header.get_child(7).get_child(0).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_company_columns(header,{0:COMPANY_HINTS["实力"],1:COMPANY_HINTS["商会排名"],3:"将指针停在性格上，可查看这位会长的做法。",4:COMPANY_HINTS["实力"],5:"独立航行的舰队数量，含整修中的舰队。",6:COMPANY_HINTS["区数"],7:"仅比较已探明的地区。指向数值可查看所在地和本区份额。"})
	rows.add_child(HSeparator.new())
	var local:=b.ranking(z)
	var peaks:={}
	for zone in known.zones:
		var district:=b.ranking(int(zone))
		for who in table:
			var amount:=int(district.scores.get(who,0))
			if amount<=0 or peaks.has(who):continue
			if is_equal_approx(100.0*amount/district.total,float(table[who].peak)):
				peaks[who]=b.World.region(b,int(zone))
	for entry in b.league_order(figures):
		var id:String=entry.id
		var mine:=id=="self"
		var portion:float=100.0*int(local.scores.get(id,0))/local.total
		var peak_help:="本区份额 %.1f%%"%portion+"\n"+COMPANY_HINTS["份额"]
		if peaks.has(id):peak_help="最高份额　%s\n"%peaks[id]+peak_help
		var leader:String="提督" if mine else b.president(id).name
		var kind:String="自主" if mine else b.policy(id)
		var count:=1+game.trade_convoys.snapshot().size() if mine else b.owned_slots(id).size()
		var cells:=[str(entry.place) if entry.place>0 else "—",b.label(id),leader,kind,str(entry.score),str(count),str(table[id].areas),"%.1f%%"%table[id].peak if peaks.has(id) else "—"]
		var pick:=_menu_button(rows,"",_firm_detail.bind(id,"nations"),32)
		pick.name="CompanyRank_"+id
		pick.accessibility_name="　".join(cells)+"　"+peak_help
		var line:=_book_columns(pick,cells,ratios,false,"",[4,5,6,7])
		line.get_child(0).get_child(0).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		line.get_child(7).get_child(0).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.mouse_filter=Control.MOUSE_FILTER_PASS
		line.offset_left=16
		for cell in line.get_children():cell.mouse_filter=Control.MOUSE_FILTER_PASS
		if mine:
			for label in line.find_children("*","Label",true,false):label.add_theme_color_override("font_color",InteriorTheme.COL_CRIMSON)
		else:
			var name_cell:=line.get_child(1)
			var emblem:=CompanyCrests.icon(id)
			name_cell.add_child(emblem)
			name_cell.move_child(emblem,0)
			_book_tip(emblem,b.firms[id].nation)
		LedgerCues.table(pick,line)
		_company_columns(line,{3:"由你决定商会的经营方向。" if mine else b.DISPOSITIONS[kind],4:COMPANY_HINTS["实力"],6:COMPANY_HINTS["区数"],7:peak_help})
		pick.custom_minimum_size.y=maxf(32,line.get_combined_minimum_size().y+4)
	if known.firms.size()==2:_ledger_text(rows,"还没有结识其他商会。",16,BOOK_SEPIA)

func _company_ranking(rows:VBoxContainer,z:int) -> void:
	var board:=game.merchant_board
	var state:=board.state
	var rank:=board.ranking(z)
	var known:=board.intelligence(game)
	var chair:String=state.chairs.get(str(z),"")
	var caption:="首席　"+("空缺" if chair=="" else (board.label(chair) if known.firms.has(chair) else "尚未结识"))
	var until_vote:=board.PERIOD-int(state.day)%board.PERIOD
	_book_heading(rows,caption,"距改选 %d 天"%until_vote)
	var minimum:=RuleBook.integer("商会/chair/share",30)
	var lead:=RuleBook.integer("商会/chair/lead",10)
	var election:String=COMPANY_HINTS["改选"]%[minimum,lead,board.chair_minimum(false),board.chair_gap(false)]
	var privileges:="在目标商会的母区担任首席并与其合作，可取得限定船图纸。\n已有自治港区时，还可在本区办理特许代运或转厂。"
	privileges+="\n其他商会任首席时，本区交货扣除货本与本程费用后，盈利另加 %d%%。"%board.chair_relief()
	if board.active():
		var rival:int=0
		for id in rank.ids:
			if id!="self":rival=maxi(rival,int(rank.scores[id]))
		var total:int=maxi(1,int(rank.total))
		var own:int=int(rank.scores.get("self",0))
		if known.zones.has(z) and rank.ids.all(func(id):return id=="self" or known.firms.has(id) or int(rank.scores[id])==0):
			if rank.chair=="self":election+="\n按本月份额已达标，待改选。"
			else:election+="\n本会 %.2f%%，最强对手 %.2f%%。"%[own*100.0/total,rival*100.0/total]
	_book_tip(rows.get_child(-1).get_child(0),privileges)
	_book_tip(rows.get_child(-1).get_child(-1),election)
	_rival_heading(rows,known,z,true)
	var world:Dictionary=state.world
	if z in world.coalition.get("zones",[]):
		var summary:String=board.World.coalition_line(board)
		_company_text(rows,summary if board.public_dispatch(known,summary) else "本区有商会联合竞标。",16,InteriorTheme.COL_CRIMSON)
	for war in world.wars.values():
		if war.zone==z:_ledger_text(rows,board.World.Wars.headline(board,game,war),16,InteriorTheme.COL_CRIMSON)
	if world.rivalry.get("zone",-1)==z:
		var conflict:String=board.World.front(board,"rivalry")
		_company_text(rows,conflict if board.public_dispatch(known,conflict) else "本区商会正在争抢航路。",16,InteriorTheme.COL_CRIMSON)
	if world.get("warning",{}).get("zone",-1)==z:
		var message:=board.World.warning_line(board)
		if not board.public_dispatch(known,message):
			message="有商会准备向本会发起商战。" if "self" in world.warning.members else "本区商战一触即发。"
		_company_text(rows,"还有 %d 天　%s"%[int(world.warning.due-state.day),message],16,InteriorTheme.COL_CRIMSON)
	var ratios:=[2.4,1.25,1.25]
	var headings:=_book_columns(rows,["商会","当前份额","上月份额"],ratios,true,"",[1,2])
	_company_columns(headings,{0:COMPANY_HINTS["商会排名"],1:COMPANY_HINTS["份额"],2:COMPANY_HINTS["份额"]})
	rows.add_child(HSeparator.new())
	var previous:Dictionary=state.last.get(str(z),{})
	var past_total:=board.market_sum(previous)+board.local_market(z)+int(state.get("previous_vacated",{}).get(str(z),0))
	var prior:bool=state.get("months",[]).size()>=2
	var hidden:=0
	var old_hidden:=0
	var ids:Array=rank.ids.duplicate()
	ids.erase("self")
	ids.push_front("self")
	for id in previous:
		if not ids.has(id):ids.append(id)
	for id in ids:
		var n:=int(rank.scores.get(id,0))
		var old:=int(previous.get(id,0))
		if not known.firms.has(id):
			hidden+=n
			old_hidden+=old
			continue
		var office:=board.World.office_at(world,id,z)
		var tag:=" · 驻点" if office.get("established",false) else " · 试营"
		var firm:=board.label(id)+(tag if not office.is_empty() else "")
		if not rank.scores.has(id):firm+=" · 已撤"
		var cells:=[firm,"%.1f%%"%(100.0*n/rank.total),"%.1f%%"%(100.0*old/past_total) if prior else "—"]
		var line:=_book_columns(rows,cells,ratios,false,id,[1,2])
		_company_columns(line,{1:COMPANY_HINTS["份额"],2:COMPANY_HINTS["份额"]})
		if id=="self":
			var own_sales:=int(state.get("sales",{}).get(str(z),{}).get("self",0))
			_company_columns(line,{0:"本会本月已售 %d 金。\n"%own_sales+COMPANY_HINTS["货款"]})
	if hidden>0 or old_hidden>0:
		_book_columns(rows,["未结识商会合计","%.1f%%"%(100.0*hidden/rank.total),"%.1f%%"%(100.0*old_hidden/past_total) if prior else "—"],ratios,false,"",[1,2])
	var blank:float=100.0*(rank.total-board.market_sum(rank.scores))/rank.total
	var before:float=100.0*(past_total-board.market_sum(previous))/past_total
	var unclaimed:=_book_columns(rows,["未占市场","%.1f%%"%blank,"%.1f%%"%before if prior else "—"],ratios,false,"",[1,2])
	_company_columns(unclaimed,{0:"本地散商与各家撤出后留下的空缺，不归任何商会。"})

func _company_people(rows:VBoxContainer,z:int,firms:Array,tavern:bool) -> void:
	var board:=game.merchant_board
	var state:=board.state
	if firms.is_empty():
		_ledger_text(rows,"尚未结识在本区经营的商会。",16)
		return
	var ratios:=[1.53,0.9,0.48,0.48,1.02,1.86]
	var header:=_book_columns(rows,["姓名","职务","航海","战斗","专长","面谈条件"],ratios,true)
	_company_columns(header,{5:COMPANY_HINTS["转会"]})
	for id in firms:
		rows.add_child(HSeparator.new())
		if board.absorbed(id):
			_book_firm(rows,id,board.label(id)+"驻队","领队　"+board.president(id).name)
		else:
			var total:=board.ranking(z)
			var percent:="友好 %d　独营 %d 线　　本会 %.1f%%　对方 %.1f%%"%[board.Agreement.goodwill(board,id),board._route_count(z,id),100.0*total.scores.self/total.total,100.0*int(total.scores.get(id,0))/total.total]
			var banner:=_book_firm(rows,id,board.label(id)+"商会",percent+("　份额达标" if board.hiring_lead(z,id) else "　份额未足"))
			_book_tip(banner.get_parent().get_child(-1),COMPANY_HINTS["转会"])
			_book_tip(banner,RELATIONS_TIP)
		for p in board.people.values():
			if p.company!=id:continue
			var status:="友好 %d 或独营 %d 线"%[int(p.backup_referrals)*board.Agreement.STEP,maxi(2,p.proof)]
			if state.hires.has(p.id):status="已入伙"
			if state.invitations.has(p.id):
				status="可在酒馆面谈" if board.hireable(p.id,z) else "航行中，%d 天后回港"%board.away(p.id)
			var detail:=_book_columns(rows,[p.name,p.role,int(p.navigation),int(p.combat),"、".join(p.specialties),status],ratios)
			_company_columns(detail,{5:COMPANY_HINTS["转会"]})
			if state.invitations.has(p.id):detail.get_child(5).get_child(-1).add_theme_color_override("font_color",InteriorTheme.COL_CRIMSON)
			if tavern and board.hireable(p.id,z):
				var action:=detail.get_child(5)
				action.get_child(-1).hide()
				var hire:=_menu_button(action,"聘请 %d · 月薪 %d"%[2*p.wage,p.wage],_company_act.bind("hire",p.id),29)
				hire.name="RecruitVendor_"+p.id
				hire.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				hire.add_theme_color_override("font_color",InteriorTheme.COL_CRIMSON)
				_book_tip(hire,"%s　聘金 %d 金，月薪 %d 金。"%[p.name,2*p.wage,p.wage])


func _company_offer(rows:Control,j:Dictionary={}) -> void:
	var board:=game.merchant_board
	var heading:=j.is_empty()
	var line:=HBoxContainer.new()
	line.add_theme_constant_override("separation",8)
	rows.add_child(line)
	var fields:=["商会","交货港","本港购入","期限","净运费"]
	if not heading:
		fields=[board.label(j.firm) if board.acquainted(j.firm) else "未结识",board.Map.data[j.to].name,"%s × %d"%[board.Markets.data.names[j.good],j.qty],
			"%d 天"%(j.deadline-board.state.day),str(board.reward(j,game._fleet_class))]
	var ratios:=[1.14,1.33,1.38,0.72,0.94]
	for i in fields.size():
		var cell:=HBoxContainer.new()
		line.add_child(cell)
		cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		cell.size_flags_stretch_ratio=ratios[i]
		cell.add_theme_constant_override("separation",6)
		if i==0 and not heading and board.acquainted(j.firm):cell.add_child(CompanyCrests.icon(j.firm))
		var text:=_ledger_text(cell,str(fields[i]),16,BOOK_SEPIA if heading else InteriorTheme.COL_INK)
		if heading:_book_tip(text,COMPANY_HINTS["货单"])
		text.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		if i>=3:text.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		if heading and i==4:LedgerCues.currency_header(cell)
	var actions:=HBoxContainer.new()
	actions.name="ContractActions"
	actions.custom_minimum_size.x=152
	line.add_child(actions)
	if heading:
		var label:=_label(actions,"承运方式",16,BOOK_SEPIA)
		label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		return
	for kind in ["partner","solo"]:
		var caption:="合作" if kind=="partner" else "独营"
		var accept:=_menu_button(actions,caption,_company_act.bind(kind,j.id),31)
		accept.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		accept.accessibility_name="%s　%s　%s　%s"%[fields[0],fields[1],fields[2],caption]
		accept.tooltip_text="自己垫款进货，卖出得货款和运费。\n这批销售额记对方商号，交齐加 10 友好，可获引荐、商谈合并。" if kind=="partner" else "自己垫款进货，卖出得货款和运费。\n这批销售额记本会，交齐记一条独营航线。"
		accept.add_theme_color_override("font_color",InteriorTheme.COL_CRIMSON if kind=="solo" else BOOK_SEPIA)


func _company_orders(rows:VBoxContainer) -> void:
	var board:=game.merchant_board
	var state:=board.state
	MerchantRealmView.charter_line(self,rows)
	if not state.jobs.is_empty():_book_heading(rows,"已签货单")
	for j in state.jobs:
		var source:int=j.carrier.port if j.has("carrier") else j.origin
		var route:="%s → %s"%[board.Map.data[source].name,board.Map.data[j.to].name]
		var freight:="%s %d 箱"%[board.Markets.data.names[j.good],j.qty-j.sold if j.has("carrier") else j.qty]
		if j.has("carrier"):
			_company_text(rows,"%s商会　%s　%s"%[board.label(j.firm),route,freight],16,InteriorTheme.COL_INK,j.firm)
		else:
			_book_firm(rows,j.firm,"%s商会 · %s　%s"%[board.label(j.firm),"合作" if j.partner else "独营",route],"余 %d 天"%(j.deadline-state.day))
			_book_line(rows,"交货", "%s　已购 %d　已交 %d　净运费 %d 金"%[freight,j.bought,j.sold,board.reward(j,game._fleet_class)])
		MerchantRealmView.freight_line(self,rows,j)
		if not j.has("carrier"):_menu_button(rows,"退回货单",_company_act.bind("cancel",j.id),34)
	var offers:=board.offers(game)
	if offers.is_empty():
		if state.jobs.is_empty():_ledger_text(rows,"本港暂无新单。距下一批还有 %d 天。"%[board.BATCH-int(state.day)%board.BATCH])
		return
	if not state.jobs.is_empty():_book_heading(rows,"本港新单")
	_company_offer(rows)
	rows.add_child(HSeparator.new())
	for j in offers:_company_offer(rows,j)
	rows.add_child(HSeparator.new())


func _open_company(tab:="orders",receipt:="") -> void:
	var board:=game.merchant_board
	var z:=board.region(game.current_port_id())
	if z<0:return
	var tavern:=game._at_tavern_counter()
	if tavern and tab=="orders":tab="people"
	var body:=_open_ledger(board.Data.data.regions[z].name+" · 商会","CompanyPanel",Vector2(732,0))
	body.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	var state:=board.state
	if not board.active():
		_ledger_text(body,"尚未登记商会。")
		_book_tip(_button(body,"登记商会 · 不收费用",_company_act.bind("register"),true),"登记后各地商会开始经营，可争夺地区份额、承接货单、聘请他会航海士。\n在船厂可查各地船型。货单每 12 天更新，每 90 天推选地区首席。\n公会委托仍可接取。")
		_ledger_back(body)
		return
	var top:=HBoxContainer.new()
	top.name = "ReadingTabs"
	top.set_meta("page", 0)
	body.add_child(top)
	for page_id in ["orders","standings","people","plans","news","nations"]:
		if tavern and page_id=="orders":continue
		var btn:=_menu_button(top,{"orders":"货单","standings":"地区份额","people":"转会","plans":"图纸","news":"商报","nations":"商会排名"}[page_id],_open_company.bind(page_id),33,tab==page_id)
		_book_tip(btn,COMPANY_HINTS.get(btn.text,""))
		btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if tab == page_id:
			top.set_meta("page", btn.get_index())
	var links:=HBoxContainer.new()
	body.add_child(links)
	var commissions:=_menu_button(links,"联合委托 · 海上争端",_open_realm_commissions,32)
	commissions.name="MerchantRealmCommissionsTile"
	var events:=_menu_button(links,"海上传闻与行情",MerchantRealmView.show_voyage_events.bind(self),32)
	events.name="MerchantVoyageEventsTile"
	if state.has("showdown"):
		var pact:=_menu_button(links,"战书 · "+board.label(state.showdown.id),_pact_preview.bind(state.showdown.id,"nations",-1),32,true)
		pact.name="SignedPact"
	for link in [commissions,events]:
		link.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		link.add_theme_color_override("font_color",BOOK_SEPIA)
	_add_east_visit(body,_open_company.bind(tab))
	var rows:=_book_rows(body,281 if body.has_node("EastVisitButton") else 307,game._snapshot_port_name(game.current_port_id())+"　"+game.calendar_text())
	rows.add_theme_constant_override("separation",3 if tab=="orders" else 6)
	if not receipt.is_empty():
		_ledger_text(rows,receipt,16,InteriorTheme.COL_CRIMSON).name="CompanyReceipt"
	if tab in ["plans","people"]:
		var introduction:String=board.Voyage.Rare.introduction(board)
		if not introduction.is_empty():
			_ledger_text(rows,introduction,15).name="ShipyardIntroduction"
	var known:=board.intelligence(game)
	var firms:=board.entrants(z).filter(func(id):return known.firms.has(id))
	match tab:
		"nations":_show_league(rows,z,known)
		"plans":board.Commissions.draw(self,rows,game,z,tavern)
		"orders":_company_orders(rows)
		"standings":_company_ranking(rows,z)
		"people":_company_people(rows,z,board.Surrender.district(board,z)+firms,tavern)
		"news":
			_menu_button(rows,"翻阅《港口商报》",_gazette.bind(0,false),34).name="GazetteArchive"
			_local_sailings(rows,z,known)
	_ledger_back(body)


# Keep the captain's own orders and any threat in plain sight. Passing
# merchants are only shown when the chart knows both ends of the route.
func _local_sailings(rows:VBoxContainer,z:int,known:Dictionary)->void:
	var board:=game.merchant_board
	var recent:=board.local_dispatches(known,board.state.news)
	var alerts:=PackedStringArray()
	var headline:=game.merchant_realm.bulletin(game)
	if not headline.is_empty():alerts.append(headline)
	var vessels:Array[Dictionary]=[]
	for item:Dictionary in board.sailing_reports(z):
		if not known.firms.has(item.id) or not board.public_dispatch(known,item.text):continue
		if not item.has("ship"):
			alerts.append(item.text)
			continue
		var f:Dictionary=item.ship
		if board.state.day>=f.ready or not board.on_chart(known,f.source) or not board.on_chart(known,f.to):continue
		vessels.append(item)
	if not alerts.is_empty():
		_book_heading(rows,"本区警讯")
		for alert in alerts:_company_text(rows,alert,16)
	if not vessels.is_empty():
		_book_heading(rows,"本区航讯")
		var widths:=[1.08,1.59,2.09,0.90,0.62]
		_book_columns(rows,["船队","领队","航向","动向","预计"],widths,true,"",[4])
		for item:Dictionary in vessels:
			var f:Dictionary=item.ship
			var returning:bool=f.paid if f.has("trade") else board.state.day>=f.due
			var start:int=f.to if returning else f.source
			var end:int=f.source if returning else f.to
			var eta:=maxi(0,(f.ready if returning else f.due)-board.state.day)
			var empty:bool=f.has("trade") and f.freight.units==0
			var trip:=game._snapshot_port_name(start)+" → "+game._snapshot_port_name(end)
			var state_text:=("空船返港" if empty else "返港") if returning else ("进货" if empty else "交货")
			var line:=_book_columns(rows,[board.fleet_label(f).replace("商会","").replace("第"," "),board.registry[f.captain].name,
					trip,state_text,str(eta)+" 日" if eta else "今日"],widths,false,item.id,[4])
			_company_columns(line,{2:item.text,3:item.text,4:item.text})
	if not recent.is_empty():
		_book_heading(rows,"商会近事")
		for entry in recent:_company_text(rows,_gazette_sentence(entry))
	elif vessels.is_empty() and alerts.is_empty():_ledger_text(rows,"暂无本区航讯。")


func _open_trade_convoys(receipt := "", draft := {}) -> void:
	if not game.trade_convoys.can_manage(game):
		return
	var body := _open_ledger("贸易分舰队", "TradeConvoyPanel", Vector2(728,0))
	var panel := preload("res://trade_convoy_view.gd").new()
	panel.name = "TradeConvoyLedger"
	panel.mount(self, game, body, receipt, draft)


func _trade_convoy_receipt(receipt: String, draft:Dictionary={}) -> void:
	if not _autosave():
		receipt += "\n自动存档失败，请在离开游戏前重新保存。"
	_open_trade_convoys(receipt,draft)


# The whole entry is one focus target. Child labels never intercept a click.
func _guild_columns(parent:Control, fields:Array, heading:bool) -> void:
	var line:=HBoxContainer.new()
	parent.add_child(line)
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not heading:
		line.offset_left=18
		line.offset_right=-10
		LedgerCues.table(parent,line)
		line.offset_top=4
		line.offset_bottom=-4
	else:
		var margin:=_guild_gutter()
		margin.custom_minimum_size.x+=8
		line.add_child(margin)
	var widths:=[100,0,81,112]
	for i in fields.size():
		if heading and i==3:
			var award:=HBoxContainer.new()
			award.custom_minimum_size.x=widths[i]
			line.add_child(award)
			_label(award,str(fields[i]),16,BOOK_SEPIA)
			LedgerCues.currency_header(award)
			continue
		var cell:=_label(line,str(fields[i]),16,BOOK_SEPIA if heading else InteriorTheme.COL_INK)
		cell.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		cell.custom_minimum_size.x=widths[i]
		if i==1:
			cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			cell.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		elif i>=2:cell.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	if heading:line.add_child(_guild_gutter())
	else:
		var fit:=func():
			if is_instance_valid(line):
				parent.custom_minimum_size.y=maxf(36,line.get_combined_minimum_size().y+10)
		line.minimum_size_changed.connect(fit)
		fit.call_deferred()


func _guild_gutter() -> Control:
	var gap:=Control.new()
	gap.custom_minimum_size.x=6
	gap.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return gap


func _open_guild_jobs(selected:="") -> void:
	var body := _guild_sheet("委托斡旋","GuildJobsPanel")
	var rows := _guild_rows(body,184)
	rows.add_theme_constant_override("separation",5)
	var status:=game.guild_job_status()
	if not status.is_empty():
		_book_heading(rows,"在办差事")
		_ledger_text(rows,status,16)
	var first:Button
	var offers:=0
	var notices:Dictionary={}
	for action:Dictionary in game.actions():
		var id:=str(action.id)
		if not id.begins_with("guild_job_"):continue
		var button:Button
		if id.begins_with("guild_job_list_"):
			var info:=game.guild_job_details(id)
			if info.is_empty():continue
			# Identical pirate notices share the same terms and the same target.
			if info.kind=="hunt" and notices.has(info.text):
				var prior:Button=notices[info.text]
				var count:=int(prior.get_meta("notices",1))+1
				prior.set_meta("notices",count)
				var caption:="海上（相同告示 %d 份）"%count
				prior.get_child(0).get_child(1).text=caption
				prior.accessibility_name="讨伐海盗　"+caption+"　"+info.text
				continue
			if offers==0:
				_guild_columns(rows,["差事","先往何处","期限","报酬"],true)
				rows.add_child(HSeparator.new())
			offers+=1
			var cells:=[Opening.GuildJobs.LABELS[info.kind],info.first,"%d 个月"%Opening.GuildJobs.TERM_MONTHS,str(info.reward)]
			if info.referral:
				cells[1]+="（洽谈）"
			button=_menu_button(rows,"",_inspect_guild_job.bind(id),36)
			button.tooltip_text=info.text+("\n到店谈妥才计时，报酬以当时为准。" if info.referral else "")
			button.accessibility_name="　".join(cells)+" 金币"
			_guild_columns(button,cells,false)
			notices[info.text]=button
		else:
			button=_button(rows,str(action.label),_inspect_guild_job.bind(id) if id=="guild_job_start" else _act.bind(id))
		button.name=id
		if not first or id==selected:first=button
	if rows.get_child_count()==0:_ledger_text(rows,"目前没有可接的委托。")
	_ledger_back(body)
	_guild_focus(body)
	if first:first.grab_focus()


func _open_shop_items(buying: bool) -> void:
	var body := _open_ledger("购入" if buying else "卖出", "ShopBuyPanel" if buying else "ShopSellPanel",Vector2(744 if buying else 600,0))
	md_ui.funds(body)
	var rows:VBoxContainer
	var preview
	if buying:
		preview=md_ui.ShopPreview.new()
		preview.mount(self,body,265)
		rows=preview.rows
	else:
		rows=_ledger_rows(body)
	var prefix := "outfit_buy_" if buying else "outfit_sell_"
	var items := game.actions().filter(func(action: Dictionary) -> bool: return str(action.id).begins_with(prefix))
	if items.is_empty():
		if buying:preview.hide()
		_ledger_text(rows, "柜台暂时没有货品。" if buying else "行囊中没有可卖出的道具。", 16)
	else:
		if buying:
			for action in items:
				var id := str(action.id)
				var item_id := id.trim_prefix(prefix).to_int()
				var item := Opening.Outfitter.item(item_id)
				var caption := "买入" + str(item.name)
				var secret := Opening.Outfitter.is_night(game._facility_tick(9)) and item_id not in Opening.Outfitter.stock(game.current_port_id(), 16)
				if secret:
					caption = "秘宝 · " + caption
				var button := md_ui.shop_item_row(rows, item, _inspect_shop_item.bind(id), caption)
				preview.track(button,item)
				button.name = "ShopItem_" + id
				button.icon = Opening.Outfitter.icon_texture(item_id)
				button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				button.add_theme_constant_override("icon_max_width", 30)
				if secret:
					button.theme_type_variation = "ActiveParchmentButton"
		else:
			_add_port_actions(rows, items, true)
	_ledger_back(body)
	if buying and not items.is_empty():rows.get_child(0).grab_focus()


func _landfall_pages(port_id: int, port_name: String, reports: Array[String], index := 0) -> void:
	if index < reports.size():
		var report := _open_ledger("航海报告", "NavigationPromotion", Vector2(414, 0))
		_port_popup.set_meta("arrival_port_id",port_id)
		_ledger_text(report, reports[index], 18)
		_popup_back = _landfall_pages.bind(port_id,port_name,reports,index + 1)
		_menu_button(report, "继续", _popup_back).grab_focus()
		return
	var site: Dictionary = game.discoveries.PORTS.data[port_id]
	if site.get("supply",false):
		_close_port_popup()
		if is_instance_valid(sea): sea.confirm_dock_port(port_id)
		return
	var region: String = {44:"中美洲地区", 56:"南美洲地区", 0:"伊比利亚地区", 1:"伊比利亚地区", 26:"北非地区", 57:"西非地区", 58:"西非地区", 62:"西非地区", 63:"西非地区"}.get(port_id, _port_region(site))
	var card := _open_ledger(region, "ArrivalNotice", Vector2(300, 0))
	var state := game.economy.port_state(port_id)
	if game.Court.CAPITALS.has(port_id):
		_ledger_text(card, game.Court.COUNTRY_NAMES[game.Court.CAPITALS[port_id]] + "首都", 18)
	elif not state.is_empty():
		var owner := int(state.owner)
		_ledger_text(card, "中立港" if owner == game.Economy.NEUTRAL else game.Court.COUNTRY_NAMES[owner] + "同盟港", 18)
	_port_popup.set_meta("arrival_port_id",port_id)
	_ledger_text(card, port_name, 22)
	var inspection:String=game.east.inspection_hint(game.captain_id,port_id)
	if not inspection.is_empty():_ledger_text(card,inspection,16)
	var land := func():
		_close_port_popup()
		if is_instance_valid(sea): sea.confirm_dock_port(port_id)
	_popup_back = land
	_menu_button(card, "入港", land, 44).grab_focus()


func _offer_wait_at_door() -> bool:
	if not md_ui.enabled or not is_instance_valid(port_ui):return false
	var slot:=game._denied_facility_slot
	if slot<0 or not game.actions().any(func(a):return a.id=="wait_open"):return false
	var delay:=game._ticks_until_open(slot)
	if delay<=0:return false
	var opens:=game.seville_tick+delay
	var day:="明日" if opens>=Opening.DAY_TICKS else "今日"
	var question:="%s还没开门。\n等到%s%s再进去吗？" % [
		game.facility_name(slot),day,Opening.Seville.clock_text(opens%Opening.DAY_TICKS)]
	# The street raised a closed-door hint before signalling the host.
	# Retire it so a single B press cancels the visible question.
	port_ui._close_speech()
	var body:=_open_port_popup(question,Vector2(420,0),"WaitForDoor")
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	body.add_child(row)
	var back:=_menu_button(row,"先去别处",_close_port_popup,44)
	back.name="ReturnToStreet"
	back.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var enter:=func():
		_close_port_popup()
		if game._denied_facility_slot==slot:_act("wait_open")
	var wait:=_menu_button(row,"等到开门",enter,44,true)
	wait.name="WaitUntilOpen"
	wait.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	md_ui.port_question(body,question,back,wait)
	back.grab_focus()
	return true

func _prompt_port_dock(port_id: int, port_name: String) -> void:
	if not is_instance_valid(sea) or _has_gameplay_modal():
		return
	if game.realm_port_blocked(port_id):
		_message("%s正在执行战时封锁，可在公会申请停战。" % port_name,"warning")
		return
	sea.dialogue_paused = true
	# The paused helm still needs to receive releases while the prompt is open.
	var inspection:String=game.east.inspection_hint(game.captain_id,port_id)
	var heading:="要停靠 %s 吗？"%port_name
	if not inspection.is_empty():heading+="\n"+inspection
	var body := _open_port_popup(heading, Vector2(288 if inspection.is_empty() else 462, 0), "PortDockConfirm", false)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	body.add_child(row)
	var cancel := _menu_button(row, "继续航行", _close_port_popup, 44)
	cancel.name = "CancelPortDock"
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var confirm := func():
		_close_port_popup()
		if not is_instance_valid(sea): return
		if md_ui.enabled:
			_landfall_pages(port_id,port_name,game.passage_reports())
		else:
			sea.confirm_dock_port(port_id)
	var dock := _menu_button(row, "停靠", confirm, 44, true)
	dock.name = "ConfirmPortDock"
	dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if md_ui.enabled: md_ui.dock_prompt(body,port_name,cancel,dock,inspection)
	dock.grab_focus()


func _open_port_popup(title: String, minimum := Vector2(432, 0), node_name := "PortPopup",
		pause_background := true) -> VBoxContainer:
	_close_port_popup()
	_popup_background = _interior if is_instance_valid(_interior) else _column
	_popup_focus = get_viewport().gui_get_focus_owner()
	if is_instance_valid(port_ui):
		port_ui._cancel_pointer()
	if is_instance_valid(sea):
		sea._release_helm(true)
	if pause_background:
		_popup_background.process_mode = Node.PROCESS_MODE_DISABLED
	_popup_background.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	var shade := ColorRect.new()
	shade.name = node_name
	shade.color = Color(InteriorTheme.COL_INK, 0.20 if md_ui.enabled else 0.42)
	# A room, its menu and its dialogue occupy separate frames. Cover the entire
	# composition for a full sheet. Keep contextual prompts and trade quotes live.
	if md_ui.enabled and is_instance_valid(_interior) and (LedgerCues.is_book(node_name) or
			node_name in ["PCOptionsPanel","VoyageChartWindow","ShowdownPreview","UnionProposal","UnionConfirm","CourtWarConfirm",
					"CharterFreightPreview"]):
		shade.color = Color.BLACK
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_port_popup = shade
	# Don't draw yesterday's quote or the dormant list through a new sheet.
	# Leave both slots in the layout, keeping the room and actors motionless.
	if md_ui.enabled and is_instance_valid(_interior) and (
			node_name.begins_with("MDMarket") or node_name.begins_with("MDProvision") or
			node_name in ["PresidentFarewell","MDFigurehead","MDHullOffer","SailShipInfoPanel","OutfitStock","OutfitQuote","ShopBuyPanel","ShopSellPanel"]):
		for layer in [md_ui.counter, _interior._fac_dialogue]:
			if not is_instance_valid(layer): continue
			var original: Color = layer.modulate
			layer.modulate.a = 0
			shade.visibility_changed.connect(func():
				if is_instance_valid(layer): layer.modulate = original
			, CONNECT_ONE_SHOT)
	if is_instance_valid(sea):
		_refresh_sailing_layout()
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := PanelContainer.new()
	frame.theme = InteriorTheme.build_theme()
	var hint:=StyleBoxFlat.new()
	hint.bg_color=Color("#fff0cd")
	hint.border_color=Color("#8b5324")
	hint.set_border_width_all(1)
	hint.set_corner_radius_all(3)
	hint.content_margin_left=10
	hint.content_margin_right=10
	hint.content_margin_top=6
	hint.content_margin_bottom=6
	frame.theme.set_stylebox("panel","TooltipPanel",hint)
	frame.theme.set_color("font_color","TooltipLabel",InteriorTheme.COL_INK)
	frame.theme.set_font_size("font_size","TooltipLabel",16)
	_set_button_state_colors(frame.theme)
	frame.theme_type_variation = "LedgerPanel"
	if md_ui.enabled: frame.add_theme_stylebox_override("panel",md_ui._paper())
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
	if _port_popup.name==&"SightingReport":
		var pad:=get_node_or_null("VoyageGamepad")
		if pad!=null:pad.release_report_input()
	var resume_helm := _port_popup.name in [&"PortDockConfirm",&"VoyageChartWindow",&"SightingReport",&"StormWarning",&"StormHit",&"PresidentFarewell"]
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
	if md_ui.enabled and (StringName(node_name) in LedgerCues.COUNTER_FORMS or node_name in ["VoyageFolio","VoyageBookPanel",
			"TradeConvoyPanel","TownInfoPanel","NationInfoPanel","SailorTransferPanel",
			"CargoInfoPanel","CargoListPanel","PortSupportPanel","ExpeditionLog","DiscoveriesPanel","CrewRationsPanel",
			"ArchiveProfiles","CaptainArchive","ConfirmArchive","CargoFormationPanel","LoadSavePanel","MooringPanel","OfficerWagesPanel"]):
		body.get_parent().add_theme_stylebox_override("panel",md_ui.Parchment.paper())
		body.get_child(0).add_theme_color_override("font_color",InteriorTheme.COL_CRIMSON)
	var center := body.get_parent().get_parent() as CenterContainer
	center.offset_left = layout.safe_left
	center.offset_right = -layout.safe_right
	center.offset_top = layout.safe_top
	center.offset_bottom = -layout.safe_bottom
	return body


# These logs mix choices with long passages of read-only text. Move
# horizontally to read past the last option without activating it.
func _journal_rows(body:VBoxContainer, max_height:int, content:VBoxContainer=null)->VBoxContainer:
	var rows:=_ledger_rows(body,max_height,content)
	var scroll:=rows.get_parent() as ScrollContainer
	scroll.name="JournalScroll"
	var title:=body.get_child(0) as Label
	var line:=HBoxContainer.new()
	body.add_child(line)
	body.move_child(line,0)
	title.reparent(line,false)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var hint:=_label(line,"",15,InteriorTheme.COL_CRIMSON)
	hint.mouse_filter=Control.MOUSE_FILTER_STOP
	hint.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	hint.gui_input.connect(func(e:InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
			var left:bool=e.position.x<hint.size.x*.5
			var step:=-1 if hint.text=="← 上页" or (hint.text=="← 翻页 →" and left) else 1
			_turn_journal(step,true)
			hint.accept_event()
	)
	hint.name="PageHint"
	var bar:=scroll.get_v_scroll_bar()
	var refresh:=func(_position:=0.0):
		if not is_instance_valid(hint):return
		var end:=bar.max_value-bar.page
		hint.visible=end>0.5
		hint.text="← 上页" if bar.value>=end-0.5 else "下页 →" if bar.value<0.5 else "← 翻页 →"
	bar.changed.connect(refresh)
	bar.value_changed.connect(refresh)
	return rows


func _turn_paper_page(step: int) -> bool:
	if not is_instance_valid(_port_popup): return false
	if _port_popup.name == &"MDHullOffer":
		var offers := _port_popup.find_child("HullRegister",true,false)
		if is_instance_valid(offers): return offers.turn(step)
	if _port_popup.name == &"PortGazette":
		var turn := _port_popup.find_child("GazetteOlder" if step<0 else "GazetteNewer",true,false) as Button
		if is_instance_valid(turn) and not turn.disabled: turn.pressed.emit()
		return true
	if is_instance_valid(_street_equipment) and _street_equipment.is_visible_in_tree():
		return _street_equipment.scroll_page(step)
	return false


func _turn_journal(step:int,force_page:=false)->bool:
	if not is_instance_valid(_port_popup):return false
	var scroll:=_port_popup.find_child("JournalScroll",true,false) as ScrollContainer
	if not is_instance_valid(scroll):return false
	var bar:=scroll.get_v_scroll_bar()
	if bar.page>=bar.max_value:return false
	var focused:=get_viewport().gui_get_focus_owner()
	if _port_popup.name==&"VoyageFolio" and scroll.get_child(0).name==&"FolioPorts":
		if force_page or (is_instance_valid(focused) and scroll.is_ancestor_of(focused)):
			if LedgerCues.page_choices(scroll.get_child(0),step,focused):return true
	if _port_popup.name==&"TradeConvoyPanel":
		var index:=scroll.get_child(0)
		if index.has_method("page_fleets") and index.page_fleets(step,focused):return true
	# The top row still uses left/right for tab selection.
	if not force_page and is_instance_valid(focused) and (focused.get_parent() is HBoxContainer or focused.get_parent().name==&"ReadingTabs"):
		var group:=focused.get_parent()
		if _port_popup.name==&"CompanyPanel" or group.name==&"ReadingTabs":return false
		for other in group.get_children():
			if other!=focused and other is BaseButton and not other.disabled and other.is_visible_in_tree() and other.focus_mode!=Control.FOCUS_NONE:
				return false
	# ScrollContainer moves its child at layout time. Predict motion before
	# that frame, so a hidden offer cannot retain the confirm action.
	var dest:=clampi(scroll.scroll_vertical+step*maxi(60,int(bar.page)-42),0,int(bar.max_value-bar.page))
	dest=LedgerCues.turn(scroll,dest,step)
	if is_instance_valid(focused) and scroll.is_ancestor_of(focused):
		var next:=focused.get_global_rect()
		next.position.y-=dest-scroll.scroll_vertical
		if not scroll.get_global_rect().encloses(next):
			var back:=scroll.get_parent().get_child(-1) as Button
			if is_instance_valid(back):back.grab_focus()
	scroll.scroll_vertical=dest
	return true


func _ledger_rows(body: VBoxContainer, max_height := 310, content: VBoxContainer = null) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	scroll.follow_focus = true
	scroll.custom_minimum_size.y = clampf(get_viewport_rect().size.y - 196.0, 120, max_height)
	body.add_child(scroll)
	var rows := content if content != null else VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)
	return rows


func _company_text(parent:Control,value:String,px:=15,tint:=InteriorTheme.COL_INK,firm:="") -> Control:
	var marks:=CompanyCrests.positions(value,firm)
	if marks.is_empty():return _ledger_text(parent,value,px,tint)
	return CompanyCrests.inline_text(parent,value,marks,game.fleet_flag(),parent.get_theme_font("font","Label"),px,tint)


func _ledger_text(parent: Control, value: String, size_px := 15, color := InteriorTheme.COL_INK) -> Label:
	var label := _label(parent, value, size_px, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _ledger_back(body: VBoxContainer, back := Callable()) -> void:
	_popup_back = back
	_menu_button(body, "返回", back if back.is_valid() else _close_port_popup, 44).grab_focus()


const KeyLayout=preload("res://voyage_layout.gd")

func _refresh_input_hints()->void:
	if is_instance_valid(_command_menu_button):
		_command_menu_button.tooltip_text="菜单 [%s / %s / %s] · 系统 [%s / %s]"%[KeyLayout.hint(self,"back"),KeyLayout.hint(self,"menu"),KeyLayout.hint(self,"orders"),KeyLayout.hint(self,"system"),KeyLayout.hint(self,"start",true)]
	if is_instance_valid(_sea_chart_button):
		_sea_chart_button.tooltip_text="操舵 [%s %s %s %s] · 点港口靠泊 · %s / %s 上岸"%[KeyLayout.hint(self,"up"),KeyLayout.hint(self,"down"),KeyLayout.hint(self,"left"),KeyLayout.hint(self,"right"),KeyLayout.hint(self,"space"),KeyLayout.hint(self,"ok")]

func _mount_command_triggers() -> void:
	if game.has_reached_ending() or story_preview_active or (is_instance_valid(port_ui) and port_ui.is_cutscene_active()):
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
	_refresh_input_hints()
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
	if not is_instance_valid(_command_overlay) or md_ui.enabled or _command_overlay.get_meta("classic",false):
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
		and (md_ui.enabled or _command_triggers.is_visible_in_tree()) and not _has_gameplay_modal())


func _open_command_overlay(system_menu := false, from_menu := false) -> bool:
	if not _commands_available():
		return false
	if is_instance_valid(_live_stage) and not _live_stage.is_motion_busy():
		_live_stage._cancel_free_input()
	var layout := PortLayout.compute(get_viewport_rect().size)
	if md_ui.enabled or (is_instance_valid(sea) and not OS.has_feature("mobile")):
		if not from_menu: music.menu_chime("ui_cursor")
		return md_ui.commands(system_menu)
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
			_add_command_tile("CommandTownInfoTile", "港口情报 [%s]"%KeyLayout.hint(self,"info",true), _open_town_info, "icon_pier")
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
		_add_command_tile("CommandLoadTile", "存读航程", _open_load_menu)
		_add_command_tile("CommandPcTile","游戏设置",_pc_options)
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


const PcOptions=preload("res://pc_options.gd")

func _open_content_editor() -> void:
	if get_node_or_null("ContentEditor")!=null:return
	if page!="title" and (page!="play" or game==null or is_instance_valid(_epilogue) or game.voyage_lost):return
	var book=preload("res://content_editor.gd").new()
	book.name="ContentEditor"
	book.host=self
	add_child(book)

func _pc_options()->void:
	PcOptions.show_options(self)

func _archives()->void:
	preload("res://captain_archive.gd").select(self)


func _open_load_menu() -> void:
	var body := _open_ledger("存读航程　·　本船长", "LoadSavePanel", Vector2(430, 0))
	var manual := _menu_button(body, "读取即时存档", _load_from_gameplay.bind("manual"), 44, true)
	manual.name = "LoadManualSave"
	manual.disabled = not _has_captain_record("manual")
	var automatic := _menu_button(body, "继续自动存档", _load_from_gameplay.bind("auto"), 44)
	automatic.name = "LoadAutomaticSave"
	automatic.disabled = not _has_captain_record("auto")
	var journals := _menu_button(body,"本船长手记　·　存入或读取",preload("res://captain_archive.gd").browse.bind(self,game.captain_id),42)
	_menu_button(body,"全部船长档案",_archives,42)
	_ledger_back(body, _return_to_command_menu.bind(true))
	if not manual.disabled:
		manual.grab_focus()
	elif not automatic.disabled:
		automatic.grab_focus()
	else:
		journals.grab_focus()


func _captain_matches(saved: Dictionary, id: String) -> bool:
	var author: Variant = saved.get("captain_id", "joao")
	return author is String and author == id


func _has_captain_record(key: String) -> bool:
	var id: String = game.captain_id
	for slot in [id + "-" + key, key]:
		for record in slots.candidates(slot):
			if _captain_matches(record.game, id): return true
	return false


func _load_from_gameplay(slot: String) -> void:
	_close_port_popup()
	_load_captain_record(slot)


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
	return PixelDisplay.NAMES[PixelDisplay.KINDS.find(display_style)]


func _toggle_command_music() -> void:
	PcOptions.set_music_muted(self,not music.muted)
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
	if (is_instance_valid(_east_visit_layer) or is_instance_valid(_port_popup) or is_instance_valid(_tavern_gamble_panel)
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
	if is_instance_valid(_port_popup) and _port_popup.name == &"SightingReport":
		_acknowledge_sighting()
		return
	if is_instance_valid(_port_popup) and (md_ui.enabled or _port_popup == _command_overlay):
		music.menu_chime("ui_cancel")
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
	if event is InputEventKey and event.keycode==KEY_F4 and event.pressed and not event.echo and not (event.alt_pressed or event.ctrl_pressed or event.meta_pressed) and page in ["title","play"] and not is_instance_valid(_port_popup) and not get_viewport().has_meta(&"naval_playback") and not is_instance_valid(_east_page) and not is_instance_valid(_east_visit_layer) and not is_instance_valid(_inn_sleep_layer):
		get_viewport().set_input_as_handled()
		_open_content_editor()
		return
	if get_viewport().has_meta(&"naval_playback"): return
	if is_instance_valid(_east_page) and _east_page.is_inside_tree():return
	if is_instance_valid(_port_popup) and _port_popup.name==&"SightingReport" and event is InputEventKey:
		if event.pressed and not event.echo and event.keycode in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE,KEY_ESCAPE,KEY_B]:
			_acknowledge_sighting()
		get_viewport().set_input_as_handled()
		return
	if page not in ["play", "select"]:
		if page=="title" and is_instance_valid(_port_popup):
			if event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT and event.pressed):
				_back_from_port_popup()
				get_viewport().set_input_as_handled()
		return
	if is_instance_valid(_east_visit_layer):
		if event.is_action_pressed("ui_cancel"):
			var return_to := _east_visit_return
			_close_east_visit()
			if return_to.is_valid():return_to.call()
			get_viewport().set_input_as_handled()
		return
	var handled := false
	if event is InputEventKey and event.pressed and is_instance_valid(_port_popup):
		if _port_popup.name==&"CommandOverlay" and _port_popup.has_meta("record_cross") and not (event.alt_pressed or event.ctrl_pressed or event.meta_pressed or event.shift_pressed):
			var code:Key=event.keycode if event.keycode!=KEY_NONE else event.physical_keycode
			if code==KEY_C:
				var focus:=get_viewport().gui_get_focus_owner()
				if focus is Button and not focus.disabled and focus.is_visible_in_tree() and focus.get_parent().name==&"DirectionCross" and _port_popup.is_ancestor_of(focus):
					get_viewport().set_input_as_handled()
					if not event.echo: focus.pressed.emit()
					return
			elif code==KEY_B or (code==KEY_V and _port_popup.get_meta("record_cross") and is_instance_valid(sea)):
				get_viewport().set_input_as_handled()
				if not event.echo:_cancel_gameplay_modal()
				return
		if _port_popup.name==&"VoyageChartWindow" and event.keycode in [KEY_PAGEDOWN,KEY_PAGEUP,KEY_HOME]:
			var atlas=_port_popup.find_child("ChartAtlas",true,false)
			if atlas!=null:
				if event.keycode==KEY_HOME:atlas.home()
				else:atlas.move(1 if event.keycode==KEY_PAGEDOWN else -1)
				get_viewport().set_input_as_handled()
				return
		var delta:=int(event.keycode in [KEY_RIGHT,KEY_PAGEDOWN])-int(event.keycode in [KEY_LEFT,KEY_PAGEUP])
		if delta and event.keycode in [KEY_PAGEUP,KEY_PAGEDOWN] and _turn_paper_page(delta):
			get_viewport().set_input_as_handled()
			return
		if _port_popup.name==&"MDMarketRates" and event.keycode in [KEY_PAGEUP,KEY_PAGEDOWN]:
			_port_popup.find_child("MarketBulletin",true,false).turn(delta)
			get_viewport().set_input_as_handled()
			return
		if delta and _turn_journal(delta,event.keycode in [KEY_PAGEUP,KEY_PAGEDOWN]):
			get_viewport().set_input_as_handled()
			return
	if is_instance_valid(_port_popup) and _port_popup.name==&"SailShipInfoPanel" and event is InputEventKey:
		if event.pressed and not event.is_echo() and not (event.alt_pressed or event.ctrl_pressed or event.meta_pressed) \
				and (event.keycode==KEY_F or (event.keycode==KEY_NONE and event.physical_keycode==KEY_F)):
			var flag_button:=_port_popup.find_child("SetFlagship",true,false) as Button
			if is_instance_valid(flag_button) and flag_button.is_visible_in_tree() and not flag_button.disabled:
				flag_button.pressed.emit()
				get_viewport().set_input_as_handled()
				return
		var page_step:=int(event.is_action_pressed("ui_right",true))-int(event.is_action_pressed("ui_left",true))
		if page_step!=0 and _fleet_page(page_step):
			get_viewport().set_input_as_handled()
			return
	if is_instance_valid(_port_popup) and _port_popup.name in [&"PortGazette",&"FleetOverviewPanel"]:
		var step:=int(event.is_action_pressed("ui_down",true))-int(event.is_action_pressed("ui_up",true))
		if step!=0:
			var scroll:=_port_popup.find_child("GazetteScroll" if _port_popup.name==&"PortGazette" else "OverviewScroll",true,false) as ScrollContainer
			if is_instance_valid(scroll):
				scroll.scroll_vertical+=step*100
				get_viewport().set_input_as_handled()
				return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		# The classic counter can be visible even when the host's facility
		# view is in story mode. Let the same Back action as the pad dismiss
		# that layer before asking for a generic exit to the street.
		handled = _cancel_gameplay_modal(true)
		if not handled and page=="play":
			if md_ui.enabled and md_ui.menu_open:
				handled=md_ui.back_at_counter()
			if not handled:handled=_cancel_facility()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
		if key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE] and md_ui.enabled and not _has_gameplay_modal() and is_instance_valid(_log_next):
			_log_next.pressed.emit()
			handled=true
		elif key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE] and md_ui.enabled and not _has_gameplay_modal() and is_instance_valid(_epilogue):
			_skip_ending_scene()
			handled=true
		elif key == KEY_ESCAPE:
			# A counter owns Back before the town menu. Opening a command
			# overlay on top leaves keyboard users cycling between two menus.
			handled = _cancel_gameplay_modal()
			if not handled and page == "play" and md_ui.enabled and md_ui.menu_open:
				handled = md_ui.back_at_counter()
			if not handled:
				handled = _open_command_overlay()
		elif page == "play" and _commands_available():
			match key:
				KEY_TAB, KEY_B:
					handled = _open_command_overlay()
				KEY_F5, KEY_F6:
					if not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed or event.shift_pressed):
						handled = true
						get_viewport().set_input_as_handled()
						if key == KEY_F5:
							_save_manual()
						else:
							_load_captain_quick_save()
						return
				KEY_F1, KEY_PAUSE:
					handled = _open_command_overlay(true)
				KEY_I:
					if _sail_info_available() or (is_instance_valid(sea) and sea.is_visible_in_tree() and game.is_at_sea()):
						_open_sail_ship_info()
						handled = true
					elif game.location_kind() in ["street", "square", "foreign_street"]:
						_open_town_info()
						handled = true
				KEY_V:
					if not (event.alt_pressed or event.ctrl_pressed or event.meta_pressed or event.shift_pressed) and is_instance_valid(sea) and sea.is_visible_in_tree():
						music.menu_chime("ui_cursor")
						handled = md_ui.commands(false,"",true)
				KEY_C:
					if is_instance_valid(sea) and sea.is_visible_in_tree():
						_open_sea_commands("lookout")
						handled = true
	elif event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START and event.pressed:
		handled = _open_command_overlay(true)
	if handled:
		get_viewport().set_input_as_handled()


func _sheet_items(body:VBoxContainer,cap:=306)->VBoxContainer:
	var items:=_journal_rows(body,cap)
	items.add_theme_constant_override("separation",6)
	LedgerCues.fit_rows(items,42)
	var align:=LedgerCues.align_tail.bind(items)
	items.resized.connect(align,CONNECT_DEFERRED)
	items.get_parent().resized.connect(align,CONNECT_DEFERRED)
	return items


func _open_town_info() -> void:
	var port := game.current_port_id()
	var state := game.economy.port_state(port)
	var owner := int(state.get("owner", Opening.Economy.NEUTRAL))
	var nation: String = Opening.Court.country_name(owner) if Opening.Court._nation_valid(owner) else "中立"
	var body := _open_ledger("港口情报", "TownInfoPanel")
	_ledger_text(body, "%s　·　%s" % [game._snapshot_port_name(), nation], 19, InteriorTheme.COL_CRIMSON).name = "TownIdentity"
	if not state.is_empty():
		_ledger_text(body, "商业 %d　工业 %d　物价指数 %d%%" % [state.commerce, state.industry,
			game.market_rates.average_percent(port)], 16).name = "TownEconomy"
	var rows := _sheet_items(body,290)
	var widths:=[1.05,2.7,1.05]
	_book_columns(rows,["设施","开放时间","现时 "+Opening.Seville.clock_text(game.seville_tick)],widths,true,"",[2])
	var facilities := game.facility_steps().keys()
	facilities.sort()
	if game.location == "regional_pier":
		facilities = [3]
	for slot: int in facilities:
		if Opening.Harbors.exterior_only(port, slot):
			continue
		var open := game.location == "regional_pier" or game._facility_open_at(slot, game.seville_tick)
		var line:=_book_columns(rows,[game.facility_name(slot),_facility_hours(slot),"开放" if open else "关闭"],widths,false,"",[2])
		line.name="TownFacility%d"%slot
		if not open:line.get_child(2).get_child(-1).add_theme_color_override("font_color",InteriorTheme.COL_CRIMSON)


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
	_menu_button(body, "村落见闻", _open_expedition_log, 44).name = "BookExpeditionsButton"
	_menu_button(body,"航海图志",preload("res://voyage_folio.gd").open.bind(self),44).name="FolioButton"
	_ledger_back(body, _return_to_command_menu)


func _open_expedition_log() -> void:
	var body := _open_ledger("村落见闻", "ExpeditionLog", Vector2(520, 0))
	var rows := _sheet_items(body)
	var widths:=[1.17,1.15,1.03]
	var diary:=game.discoveries
	for site:Dictionary in diary.village_records():
		var id:=int(site.id)
		if diary.site_locked(site) or not (diary.has_sighted(id) or diary.finding_known(id)):continue
		if rows.get_child_count()==0:_book_columns(rows,["村落","方位","见闻"],widths,true,"",[2])
		var found:=diary.finding_known(id)
		var status:="已望见"
		if found:status="已报告" if diary.report_known(id) else "待报告"
		var entry:=_book_columns(rows,[site.name,game.SeaObservation.bearing(Vector2(site.x,site.y),1),status],widths,false,"",[2])
		var cell:Label=entry.get_child(2).get_child(-1)
		if found:
			cell.add_theme_color_override("font_color",BOOK_SEPIA if diary.report_known(id) else InteriorTheme.COL_CRIMSON)
			_book_tip(cell,site.finding)
	if rows.get_child_count()==0:_ledger_text(rows,"尚未望见村落。",16,BOOK_SEPIA)


	_ledger_back(body, _open_voyage_book)


func _open_discovery_list() -> void:
	var body := _open_ledger("发现物", "DiscoveriesPanel")
	var rows := _sheet_items(body)
	var ledger := game.discoveries.export_state()
	for id: int in ledger.findings:
		var site: Dictionary = game.discoveries.village_data(id)
		var row := HBoxContainer.new()
		rows.add_child(row)
		var picture := _finding_picture(id)
		if picture != null:
			row.add_child(_menu_texture(picture, Vector2(40, 40)))
		_ledger_text(row, "%s　·　%s" % [site.finding, "已报告" if id in ledger.reports else "尚未报告"], 16)
	if rows.get_child_count() == 0:
		_ledger_text(rows, "尚无发现物。")
	_ledger_back(body, _open_voyage_book)


func _add_east_visit(body: Control, return_to: Callable) -> void:
	if story_preview_active:return
	var visit := EastVisits.entry(game)
	if visit.is_empty():return
	var button := _menu_button(body,"交会 · "+str(visit.title),_open_east_visit.bind(str(visit.id),return_to),32)
	button.name="EastVisitButton"
	button.tooltip_text=visit.hint


func _open_east_visit(id: String, return_to: Callable) -> void:
	if page!="play" or story_preview_active or is_instance_valid(_east_visit_layer):return
	var visit := EastVisits.entry(game)
	if visit.get("id","")!=id:return
	_close_port_popup()
	_east_visit_return=return_to
	_east_visit_layer=CanvasLayer.new()
	_east_visit_layer.name="EastVisitLayer"
	_east_visit_layer.layer=50
	add_child(_east_visit_layer)
	var panel := EastVisitStage.new()
	panel.hd_sea.flotilla.bind_game(game)
	panel.setup(visit)
	panel.finished.connect(_finish_east_visit.bind(id),CONNECT_ONE_SHOT)
	_east_visit_layer.add_child(panel)
	_add_mask(panel.face,true)


func _finish_east_visit(decision: int, id: String) -> void:
	if not is_instance_valid(_east_visit_layer):return
	var result := EastVisits.complete(game,id,decision)
	var return_to := _east_visit_return
	_close_east_visit()
	if return_to.is_valid():return_to.call()
	if not result.is_empty():_save_receipt(result,false)


func _close_east_visit() -> void:
	if not is_instance_valid(_east_visit_layer):return
	_east_visit_layer.hide()
	_east_visit_layer.queue_free()
	_east_visit_layer=null
	_east_visit_return=Callable()


# Shared typesetting for the ship's log and the guild. A line's value wraps
# independently of its caption, including long port and character names.
const BOOK_SEPIA := Color("#754523")


func _book_heading(parent:Control, title:String, aside:="", tip:="") -> void:
	var row:=HBoxContainer.new()
	parent.add_child(row)
	row.add_theme_constant_override("separation",10)
	_label(row,title,16,InteriorTheme.COL_CRIMSON)
	var rule:=HSeparator.new()
	rule.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(rule)
	if not aside.is_empty():_book_tip(_label(row,aside,15,BOOK_SEPIA),tip)


func _book_line(parent:Control, key:String, value:String, tint:=InteriorTheme.COL_INK) -> Label:
	var row:=HBoxContainer.new()
	parent.add_child(row)
	row.add_theme_constant_override("separation",12)
	var caption:=_label(row,key,16,BOOK_SEPIA)
	caption.custom_minimum_size.x=72
	caption.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	return _ledger_text(row,value,16,tint)


func _book_rows(body:VBoxContainer,height:int,context:String,minimum:=172.0,content:VBoxContainer=null) -> VBoxContainer:
	body.add_theme_constant_override("separation",6)
	var rows:=_journal_rows(body,height,content)
	rows.add_theme_constant_override("separation",7)
	var mast:=body.get_child(0)
	mast.get_child(0).add_theme_color_override("font_color",InteriorTheme.COL_CRIMSON)
	var place:=_label(mast,context,16,BOOK_SEPIA)
	place.name="VoyageStoryProgress"
	mast.move_child(place,1)
	var badge:=TextureRect.new()
	badge.texture=preload("res://port_ui/assets/ui/icon_logbook.png") if _port_popup.name==&"VoyageLogPanel" else preload("res://port_ui/assets/ui/icon_guild.png")
	if _port_popup.name==&"VoyageFolio":badge.texture=preload("res://port_ui/assets/ui/icon_chart.png")
	if _port_popup.name==&"TradeConvoyPanel":badge.texture=preload("res://port_ui/assets/ui/icon_ship.png")
	badge.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	badge.custom_minimum_size=Vector2(24,24)
	mast.add_child(badge)
	mast.move_child(badge,0)
	mast.add_theme_constant_override("separation",9)
	var scroll:=rows.get_parent() as ScrollContainer
	var maximum:=scroll.custom_minimum_size.y
	var resize:=func():
		if is_instance_valid(rows) and is_instance_valid(scroll):
			var fit:=rows.get_combined_minimum_size().y+6
			if fit>maximum:fit=LedgerCues.whole_rows(rows,maximum)
			scroll.custom_minimum_size.y=clampf(fit,minf(minimum,maximum),maximum)
	rows.minimum_size_changed.connect(resize)
	if _port_popup.name in [&"CompanyDetail",&"CompanyPanel",&"VoyageLogPanel",&"VoyageFolio",&"TradeConvoyPanel"]:
		var align:=LedgerCues.align_tail.bind(rows)
		rows.resized.connect(align,CONNECT_DEFERRED)
		scroll.resized.connect(align,CONNECT_DEFERRED)
	resize.call_deferred()
	return rows


func _journal_story(rows:VBoxContainer,full:bool) -> void:
	if game.captain_id in Opening.East.IDS:
		var entry:=game.east.journal_entry(game)
		if not entry.is_empty():
			_book_heading(rows,entry.title)
			_book_line(rows,"目的地",entry.place).name="ChapterDestination"
			_book_line(rows,"下一步",entry.objective).name="ChapterAction"
			if not full:return
			if not entry.why.is_empty():_book_line(rows,"前情",entry.why,BOOK_SEPIA)
			if not entry.visit.is_empty() or not entry.notes.is_empty():
				_book_heading(rows,"沿途见闻","可选")
				if not entry.visit.is_empty():
					_book_tip(_book_line(rows,"访友",entry.visit),"到港后从「交会」进入。")
				for key:String in entry.notes:_book_line(rows,key,entry.notes[key])
			return
	if game.captain_id not in Opening.East.IDS:
		var lead:=JournalLead.current(game)
		if not lead.is_empty():
			_book_heading(rows,"主线")
			_book_line(rows,"记事" if game.has_reached_ending() else "下一步",lead).name="ChapterAction"
			if full and (not game._story_quiet() or (game.captain_id=="joao" and game.location in Opening.INTRO)):
				var context:=InteriorTheme.clean_dialogue_text(game.narrative_text().strip_edges())
				if not context.is_empty():_book_line(rows,"前情",context,BOOK_SEPIA)
			return
	var raw:=game.narrative_text().strip_edges()
	if game.captain_id not in Opening.East.IDS and game._story_quiet() and (raw.begins_with(game.calendar_text()+"　") or raw.ends_with("正在航行。") or (not raw.is_empty() and raw==game._guild_room_dialogue())):
		raw=""
	var story:=InteriorTheme.clean_dialogue_text(raw)
	if story.is_empty() and not full:return
	_book_heading(rows,"主线")
	if story.is_empty():
		_ledger_text(rows,"尚无新的主线消息。",16,BOOK_SEPIA)
	elif story.contains("\n") and (full or story.length()<=60):
		for line in story.split("\n",false):
			var speaker:=line.get_slice("　",0)
			if speaker.length()<=4 and line.contains("　"):_book_line(rows,speaker,line.substr(speaker.length()+1))
			else:_ledger_text(rows,line,16)
	elif full or story.length()<=60:
		_book_line(rows,"近况",story)
	else:
		# Do not spill an entire conversation into the overview.
		var preview:=story.get_slice("\n",0)
		_book_tip(_book_line(rows,"近况",preview.left(44)+("…" if preview.length()>44 else "")),"在「主线」查看下文。")


func _journal_papers(rows:VBoxContainer,full:bool) -> void:
	# Keep time-sensitive route instructions visible at sea. Longer records
	# stay available on the encounters page.
	if game.captain_id!="urano":return
	var deed:=game.isthmus.note(game)
	var writ:=game.east.writ_log(game.captain_id)
	if not deed.is_empty():
		if not full and game.isthmus.hired():
			deed="到巴拿马出港所还船，凭契过山取回原船。寄船明细见「交会」。"
		_book_line(rows,"寄船契" if game.isthmus.hired() else "可选航路",deed.trim_prefix("寄船契　").trim_prefix("可选航路：")).name="IsthmusDeed"
	if not writ.is_empty():
		if full:
			_book_heading(rows,"浦野家追牒")
			_ledger_text(rows,writ.trim_prefix("浦野家追牒　"),16).name="LocalWrit"
		else:_book_line(rows,"追牒",writ.get_slice("\n",0).trim_prefix("浦野家追牒　")+"　详见「交会」").name="LocalWrit"


func _journal_meetings(rows:VBoxContainer) -> void:
	var board:=game.merchant_board
	if board.active():_add_east_visit(rows,_open_voyage_log.bind(2))
	if game.captain_id in Opening.East.IDS:
		_journal_papers(rows,true)
		var memories:=game.east.memories(game,false)
		var notes:=game.east.bonds.notes(game.captain_id)
		if not memories.is_empty() or not notes.is_empty():
			_book_heading(rows,"航途手记")
			for note in memories:_ledger_text(rows,note,16)
			for note in notes:_ledger_text(rows,note,16)
	if board.active():
		var visits:=EastVisits.history(game)
		if not visits.is_empty():_book_heading(rows,"故人往来")
		for visit in visits:_book_line(rows,visit.title,visit.result)
	if rows.get_child_count()==0:_ledger_text(rows,"尚无交会手记。",16,BOOK_SEPIA)


func _journal_contracts(rows:VBoxContainer,full:bool) -> void:
	var board:=game.merchant_board
	var realm:=game.merchant_realm
	var dispute:Dictionary=realm.state.contract
	var job:=game.guild_job_status()
	var court:=Opening.Letters.journal(game)
	var jobs:Array=board.state.jobs.duplicate()
	jobs.sort_custom(func(a,b):return a.deadline<b.deadline)
	var target:Dictionary=board.Rival.view(board,board.intelligence(game),"pursuit") if board.state.get("challenge",{}).has("pursuit") else {}
	var record:Dictionary={}
	if full and target.is_empty() and board.state.get("challenge",{}).has("victory"):
		record=board.Rival.view(board,board.intelligence(game),"victory")
		if not record.is_empty():
			var elapsed:=int(record.day)-int(record.since)
			var result:="夺得%s首席　·　胜过%s商会　　用时 %d 天"%[board.World.region(board,record.zone),board.label(record.id),elapsed]
			_book_line(rows,"上次夺席",result,InteriorTheme.COL_CRIMSON).name="VoyageSeatWon"
	if not target.is_empty():
		var race:=board.Rival.race(board,int(target.zone))
		var line:="%s首席　·　%s商会　余 %d 天"%[board.World.region(board,target.zone),board.label(target.id),race.days]
		var focus:=_book_line(rows,"夺席目标",line,InteriorTheme.COL_CRIMSON)
		focus.name="VoyageRival"
		var forecast:=board.Rival.guidance(board,game,target.zone)
		_book_tip(focus,forecast+"\n商会排名中可查看详情或取消跟踪。")
		if full:
			_book_line(rows,"当前份额","本会 %.1f%%　对手最高 %.1f%%　需占 %d%% 并领先 %d 个百分点"%[race.own,race.other,race.share,race.lead])
			_book_tip(_book_line(rows,"下月估算",forecast),"假定各家不再售货，按已入账的销售和旧账衰减推算。")
	var any_work:bool=not jobs.is_empty() or not board.state.expeditions.is_empty() or not dispute.is_empty() or not job.is_empty() or not court.is_empty()
	if any_work:
		if not full or not job.is_empty() or not dispute.is_empty() or not court.is_empty():
			_book_heading(rows,"在办委托")
	else:
		if not full:return
		if not target.is_empty() or not record.is_empty():return
		_book_line(rows,"委托","暂无在办差事。",BOOK_SEPIA).name="VoyageGuildJob"
		return
	if not job.is_empty():_book_line(rows,"公会委托",job).name="VoyageGuildJob"
	if not court.is_empty():_ledger_text(rows,court,16).name="VoyageCourtOrder"
	if not dispute.is_empty():
		var front:=realm.terms(dispute.id)
		_book_line(rows,"联合委托","%s　余 %d 天"%[front.name,int(dispute.deadline)-game._bank_elapsed_days])
		if full:
			_ledger_text(rows,MerchantRealmView.commission_parties(game,front),16)
			if dispute.has("station"):_book_line(rows,"接应港",Opening.MerchantRealm.port_name(dispute.station))
			MerchantRealmView.current_assignment(self,rows,dispute)
	if not full:
		if not jobs.is_empty():
			var j:Dictionary=jobs[0]
			var lead:="共 %d 单　最早到期　"%jobs.size() if jobs.size()>1 else ""
			var due:="余 %d 天"%(j.deadline-board.state.day)
			if j.has("carrier"):due="封锁中，交期顺延" if game.realm_port_blocked(j.to) else "代运还需 %d 天"%(j.carrier.due-board.state.day)
			_book_line(rows,"商会货单",lead+"%s → %s　%s %d 箱　%s"%[board.Map.data[j.origin].name,board.Map.data[j.to].name,board.Markets.data.names[j.good],j.qty-j.sold,due]).name="VoyageMerchantJob"
		if not board.state.expeditions.is_empty():_book_line(rows,"船图差事","在办 %d 件"%board.state.expeditions.size())
		return
	if not jobs.is_empty():_book_heading(rows,"商会货单","按到期先后" if jobs.size()>1 else "")
	for order in jobs:
		var term:="代运中" if order.has("carrier") else "余 %d 天"%(order.deadline-board.state.day)
		_book_firm(rows,order.firm,"%s商会　%s → %s"%[board.label(order.firm),board.Map.data[order.origin].name,board.Map.data[order.to].name],term).name="VoyageMerchantJob"
		var goods:="%s %d 箱"%[board.Markets.data.names[order.good],order.qty]
		if order.bought>0:goods+="　已购 %d 箱"%order.bought
		if order.sold>0:goods+="　已交 %d 箱，余 %d 箱"%[order.sold,order.qty-order.sold]
		_book_line(rows,"货物",goods)
		if order.has("carrier"):MerchantRealmView.freight_line(self,rows,order)
	if not board.state.expeditions.is_empty():_book_heading(rows,"船图差事")
	for firm in board.state.expeditions:
		var stage:int=board.state.expeditions[firm]
		_company_text(rows,"%s　%s"%[board.label(firm),board.Commissions.text(board.Commissions.RUNS[firm][stage])],16,InteriorTheme.COL_INK,firm)


# Give news its own page. Put player orders and correspondence on the
# overview as well, without duplicating a complete newspaper in the log.
func _journal_news(rows:VBoxContainer,full:bool) -> void:
	var board:=game.merchant_board
	var letter:=MerchantRealmView.letter_hint(game)
	if board.active() and (full or not letter.is_empty()):
		var caption:="海上传闻与行情" if letter.is_empty() else letter
		var reports:=_menu_button(rows,caption,MerchantRealmView.show_voyage_events.bind(self,"",true),31)
		reports.name="VoyageEventsTile"
		reports.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		reports.add_theme_color_override("font_color",BOOK_SEPIA)
	if not full:
		MerchantRealmView.voyage_status(self,rows)
		return
	var issues:Array=board.state.world.get("issues",[])
	if issues.is_empty():
		var recent:=board.local_dispatches(board.intelligence(game),board.state.news)
		if not recent.is_empty():
			_book_heading(rows,"港口近讯")
			for item in recent.slice(0,3):_company_text(rows,_gazette_sentence(str(item)),16)
		else:_ledger_text(rows,"本月商报尚未送到。",16,BOOK_SEPIA)
		return
	var latest:Dictionary=issues[0]
	var month:=int(latest.month)
	var open:=_menu_button(rows,"翻阅《港口商报》　%d 年 %d 月号"%[month/12,month%12+1],_gazette.bind(0,false,true),32)
	open.name="LogGazette"
	_book_tip(open,"共存 %d 期，可翻阅往期商报。"%issues.size())
	var summary:=PackedStringArray()
	# Preserve the entire warning and its countdown. Give each subsequent
	# topic one headline. Keep the complete dispatches and rankings in print.
	for article in _gazette_articles(board,latest,true):
		var title:=str(article.title)
		var lead:=str(article.text).get_slice("\n",0)
		if title in ["前情回顾","商会实力榜","远征舰队"]:continue
		if title.contains("战况") and title.contains("　"):
			lead=title.get_slice("　",1)
			title=title.get_slice("　",0)
		elif title=="各国动向":
			lead=lead.get_slice("。",0)+"。"
		if lead.is_empty() or lead in summary:continue
		summary.append(lead)
		if summary.size()==1:_book_heading(rows,"本期要闻")
		var line:=HBoxContainer.new()
		rows.add_child(line)
		line.add_theme_constant_override("separation",12)
		var rubric:=_label(line,title,16,InteriorTheme.COL_CRIMSON if title=="商战预警" else BOOK_SEPIA)
		rubric.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
		rubric.custom_minimum_size.x=86
		rubric.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		rubric.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
		_company_text(line,lead,16)
		if summary.size()>=4:break


func _journal_fleets(rows:VBoxContainer)->void:
	var detached:=game.trade_convoys.snapshot()
	if detached.is_empty():return
	var total:=0
	var recalled:=0
	var home:=""
	var away:=false
	for fleet in detached:
		total+=int(fleet.payout)
		if fleet.state=="recalled":
			recalled+=1
			if home.is_empty():home=game._snapshot_port_name(fleet.home)
			elif home!=game._snapshot_port_name(fleet.home):away=true
	var brief:="%d 支"%detached.size()
	if recalled>0:brief+="　%d 支在%s待归队"%[recalled,"母港" if away else home]
	if total>0:brief+="　可领 %d 金"%total
	var entry:=_menu_button(rows,"",_locate_detachments,31)
	entry.name="VoyageConvoys"
	entry.accessibility_name="分舰队　"+brief
	var line:=_book_columns(entry,["分舰队",brief],[0.8,5.8])
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left=16
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for child in line.find_children("*","Control",true,false):child.mouse_filter=Control.MOUSE_FILTER_IGNORE
	line.get_child(0).get_child(-1).add_theme_color_override("font_color",BOOK_SEPIA)
	if md_ui.enabled:LedgerCues.table(entry,line)
	_book_tip(entry,"在海图上查看位置。到公会或码头管理船队、领取收益。归队须到各队母港办理。")


func _locate_detachments()->void:
	_open_voyage_chart(-1,_return_to_detachments)
	if is_instance_valid(_port_popup) and _port_popup.name==&"VoyageChartWindow":
		var chart:=_port_popup.find_child("ChartAtlas",true,false)
		if is_instance_valid(chart):chart.switch(4,-1)


func _return_to_detachments()->void:
	_open_voyage_log(0)
	var row:=_port_popup.find_child("VoyageConvoys",true,false) as Button
	if is_instance_valid(row):
		row.grab_focus()
		row.get_parent().get_parent().call_deferred("ensure_control_visible",row)


func _journal_reputation(rows:VBoxContainer)->void:
	var rank:=game._court_rank()
	var values:=PackedStringArray()
	if game.adventure_fame>0:values.append("冒险 %d"%game.adventure_fame)
	if game.economy.trade_fame>0:values.append("贸易 %d"%game.economy.trade_fame)
	if game.piracy_fame>0:values.append("海盗 %d"%game.piracy_fame)
	if rank>0:values.append("%s %d"%[Opening.Letters.title(game.country_id),rank])
	if not values.is_empty():
		_book_line(rows,"名声","　　 ".join(values),BOOK_SEPIA).name="VoyageFameAndRank"


var _last_log_section:=0

func _open_voyage_log(section:=0) -> void:
	_last_log_section=section
	var body:=_open_ledger("航海日志","VoyageLogPanel",Vector2(662,0))
	if md_ui.enabled:body.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	var tabs:=HBoxContainer.new()
	body.add_child(tabs)
	tabs.name="ReadingTabs"
	tabs.set_meta("page",section)
	var chapters:=["总览","主线","交会","委托","商报"]
	for i in chapters.size():
		var tab:=_menu_button(tabs,chapters[i],_open_voyage_log.bind(i),33,i==section)
		tab.name="JournalTab%d"%i
		tab.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var phase:="航海第 %d 天"%_voyage_day() if game.is_at_sea() else "停靠"+game._snapshot_port_name()
	var rows:=_book_rows(body,295,"%s　%s　%s"%[_captain_display_name(),phase,game.calendar_text()],75)


	match section:
		0:
			_journal_story(rows,false)
			_journal_papers(rows,false)
			if game.merchant_board.active():_add_east_visit(rows,_open_voyage_log)
			_journal_contracts(rows,false)
			_journal_fleets(rows)
			_journal_news(rows,false)
			_journal_reputation(rows)
			if rows.get_child_count()==0:_ledger_text(rows,"暂无待办事项。",16,BOOK_SEPIA)


		1:_journal_story(rows,true)
		2:_journal_meetings(rows)
		3:_journal_contracts(rows,true)
		4:_journal_news(rows,true)
	_ledger_back(body, _open_voyage_book)
	# Tab walks actions in reading order. Shoulder buttons turn sections.
	var back:=body.get_child(-1) as Button
	var actions:=rows.find_children("*","BaseButton",true,false)
	var previous:Control=back
	for action in actions:
		if action.disabled or not action.visible or action.focus_mode==Control.FOCUS_NONE:continue
		previous.focus_next=previous.get_path_to(action)
		action.focus_previous=action.get_path_to(previous)
		previous=action
	previous.focus_next=previous.get_path_to(tabs.get_child(0))
	tabs.get_child(0).focus_previous=tabs.get_child(0).get_path_to(previous)
	tabs.get_child(-1).focus_next=tabs.get_child(-1).get_path_to(back)
	back.focus_previous=back.get_path_to(tabs.get_child(-1))
	if section>0:tabs.get_child(section).grab_focus()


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
	LedgerCues.fit_rows(rows,80)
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
	if md_ui.enabled:LedgerCues.number(quantity)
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
	confirm.custom_minimum_size.x=116
	_menu_button(actions, "调配水手", func():
		var item := str(manifest.get_selected_metadata()) if manifest.selected >= 0 else ""
		var back := _open_cargo_formation.bind(source.selected, target.selected, item)
		_open_sailor_transfer(back, source.selected, target.selected)
	, 44).name = "CargoTransferSailors"
	actions.get_child(-1).custom_minimum_size.x=116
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
	if md_ui.enabled:LedgerCues.ruled(picker)
	return picker


func _cargo_good_name(good: String) -> String:
	if good.is_valid_int() and good.to_int() in range(Opening.MARKET_DATA.data.names.size()):
		return Opening.MARKET_DATA.data.names[good.to_int()]
	return good


func _open_cargo_ledger(manifest_first: bool) -> void:
	var body := _open_ledger("积货一览" if manifest_first else "积货信息", "CargoListPanel" if manifest_first else "CargoInfoPanel")
	var rows := _sheet_items(body,328)
	var roster := game.fleet_yard_roster()
	if roster.is_empty():
		_ledger_text(rows, "尚无船只可装载货物。")
	for index in roster.size():
		var ship := roster[index]
		var entry:=VBoxContainer.new()
		entry.add_theme_constant_override("separation",6)
		rows.add_child(entry)
		_book_heading(entry,str(ship.name),"货舱 %d / %d　空余 %d"%[ship.occupied,ship.hold,game.ship_hold_space(index)])
		var report := PackedStringArray()
		var manifest := game.ship_manifest(index)
		for good in manifest:
			report.append("%s ×%d" % [_cargo_good_name(str(good)), manifest[good]])
		var cargo := "、".join(report) if not report.is_empty() else "空舱"
		if manifest_first:
			_book_line(entry,"货物",cargo)
		var stores := PackedStringArray()
		for kind: String in Opening.SUPPLY_NAMES:
			stores.append("%s %s" % [Opening.SUPPLY_NAMES[kind], game.stock_text(kind, index)])
		_book_line(entry,"补给","　".join(stores))
		if not manifest_first:
			_book_line(entry,"货物",cargo)
	_ledger_back(body, _open_cargo_menu)


func _open_nation_info() -> void:
	var body := _open_ledger("国家情报", "NationInfoPanel", Vector2(628,0))
	var nations := Opening.Court.COUNTRY_NAMES
	var flag := game.fleet_flag()
	var commerce:bool=game.merchant_board.active()
	var country:=game.country_id
	var allegiance:="所属国　"+Opening.Court.country_name(country)
	if flag!=country:
		allegiance+="　　舰队旗帜　"+Opening.Court.country_name(flag)
	elif game.stateless():
		allegiance="无国籍　　未悬国旗"
	if game._court_rank()>0:allegiance+="　　%s %d"%[Opening.Letters.title(country),game._court_rank()]
	var rows:=_sheet_items(body,330)
	_ledger_text(rows,allegiance,16,InteriorTheme.COL_CRIMSON).name="DiplomaticStatus"
	if commerce:
		var writ:="私掠证有效，可截击交战国与敌对国商船。" if game.has_privateer_permit(flag) else "当前旗帜无有效私掠证"
		_book_tip(_ledger_text(rows,writ,16),"两国友好度低于 10 时开战。恢复到 50 或一方占尽战区内可争港口时议和。")
	var columns:=["国家","对我态度","两国关系","同盟港"]
	var widths:=[1.25,1.05,1.05,0.95]
	if commerce:
		columns.insert(1,"立场")
		widths.insert(1,0.88)
	var size:=columns.size()
	var nums:=[size-3,size-2,size-1]
	var header:=_book_columns(rows,columns,widths,true,"",nums)
	_company_columns(header,{size-3:"该国对提督本人的态度。",size-2:"该国与我方所属国的友好度。",size-1:"该国目前拥有的同盟港数量。"})
	var base:=country if commerce else flag
	for nation in Opening.Court.COUNTRY_IDS:
		var relationship:=str(game.diplomacy.relation(base,nation)) if nation!=base and Opening.Court._nation_valid(base) else "—"
		var fields:=[nations[nation],game.diplomacy.standing(nation),relationship,game.economy.allied_port_count(nation)]
		if commerce:
			var kind:=Opening.Raids.category(game.diplomacy,country,nation,game.merchant_realm.hostile(nation) or Opening.MerchantBoard.World.Wars.fighting(game.merchant_board,country,nation))
			fields.insert(1,Opening.Raids.WRITS[kind].name)
		var line:=_book_columns(rows,fields,widths,false,"",nums)
		line.name="Nation%d"%nation
		if commerce and fields[1] in ["敌对","交战"]:
			line.get_child(1).get_child(-1).add_theme_color_override("font_color",InteriorTheme.COL_CRIMSON)
	if commerce and not game.merchant_board.state.world.wars.is_empty():
		_book_heading(rows,"交战海域","双方控制港口")
		for war in game.merchant_board.state.world.wars.values():
			var b:=game.merchant_board
			var tally:=Opening.MerchantBoard.World.Wars.distribution(b,war)
			var status:="%s %d　对　%s %d"%[nations[war.a],tally[0],nations[war.c],tally[1]]
			var entry:=_book_columns(rows,[b.Data.data.regions[war.zone].name,status],[1.0,1.7],false,"",[1])
			var report:=Opening.MerchantBoard.World.Wars.headline(b,game,war)
			_company_columns(entry,{0:report,1:report})
	_ledger_back(body)


func _open_port_lookup(at_guild: bool) -> void:
	var body := _open_ledger("港口位置" if at_guild else "港名检索", "PortLocationPanel" if at_guild else "PortLookupPanel")
	body.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	var search := LineEdit.new()
	search.name = "PortNameSearch"
	search.custom_minimum_size.y = 42
	search.placeholder_text = "输入港名或地区"
	search.clear_button_enabled = true
	body.add_child(search)
	if md_ui.enabled:LedgerCues.ruled(search)
	var rows := _ledger_rows(body)
	LedgerCues.fit_rows(rows,82,42)
	rows.name = "KnownPortRows"
	var ports: Array[Dictionary] = []
	var starting_ports: Array = game.discoveries.STARTS.data[game.captain_id].ports
	for site: Dictionary in game.discoveries.PORTS.data:
		var id := int(site.id)
		if not game.discoveries.site_locked(site) and (site.known or id in starting_ports or game.discoveries.port_seen(id)
				or (not game.is_at_sea() and id == game.current_port_id())):
			var coordinates := SeaVoyage.coordinates(Vector2(site.x, site.y))
			var name := "阿克苏姆" if id == Opening.TOWN_IDS.massawa and game.massawa_restored() else str(site.name)
			ports.append({"id":id,"name": name, "region": _port_region(site), "coordinates": coordinates})
	var filter := func(value: String):
		_clear(rows)
		var query := value.strip_edges().to_lower()
		var matches := 0
		for port: Dictionary in ports:
			if not query.is_empty() and query not in (port.name + port.region).to_lower():
				continue
			var point: Vector2 = port.coordinates
			var labels:=[port.name,port.region,("北纬" if point.y>=0 else "南纬")+" %.1f°"%absf(point.y),("东经" if point.x>=0 else "西经")+" %.1f°"%absf(point.x)]
			var entry:=_menu_button(rows,"",_open_voyage_chart.bind(port.id),34)
			entry.name="PortEntry_"+str(port.id)
			entry.accessibility_name="　".join(labels)
			var line:=_book_columns(entry,labels,[1.55,1.15,1.04,1.15],false,"",[2,3])
			line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			line.offset_left=20
			line.offset_right=-8
			line.mouse_filter=Control.MOUSE_FILTER_IGNORE
			for child in line.find_children("*","Control",true,false):child.mouse_filter=Control.MOUSE_FILTER_IGNORE
			LedgerCues.table(entry,line)
			var fit:=func():
				if is_instance_valid(entry):entry.custom_minimum_size.y=maxf(34,line.get_combined_minimum_size().y+4)
			line.minimum_size_changed.connect(fit)
			fit.call_deferred()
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
	if port>=130:return Opening.COURT_REGIONS[Opening.Economy.fiscal_region(port)]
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
	var body := _open_port_popup("", Vector2.ZERO,"EquipmentPanel")
	var back := _open_voyage_book if from_book else _close_port_popup
	if from_book:
		_popup_back = back
	_street_equipment = EquipmentPanel.new()
	_street_equipment.name = "EquipmentDrawer"
	_street_equipment.paper_sheet = md_ui.enabled
	_street_equipment.populate(game.equipment_summary())
	_street_equipment.closed.connect(back)
	_street_equipment.action_requested.connect(_equipment_action)
	body.add_child(_street_equipment)
	_street_equipment.focus_close()


func _equipment_action(id: String) -> void:
	if game.equipment_options().any(func(action: Dictionary) -> bool: return action.id == id):
		_act(id)


func _open_sailor_transfer(back: Callable, source := 0, target := 1) -> void:
	var body := _open_ledger("调配水手", "SailorTransferPanel", Vector2(560, 0))
	var sheet := preload("res://md_sailor_transfer.gd").new()
	body.add_child(sheet)
	sheet.setup(self, back, source, target)


func _transfer_from_sea_formation(source: int, target: int) -> void:
	_close_sea_commands()
	_open_sailor_transfer(_return_to_sea_formation, source, target)


func _return_to_sea_formation() -> void:
	_close_port_popup()
	_open_sea_commands("formation")


func _open_crew_allocation() -> void:
	var roster := game.fleet_yard_roster()
	if md_ui.enabled:
		var sheet := _open_ledger("船内配置", "CrewCommandsPanel", Vector2(638,0))
		preload("res://md_watch_book.gd").new().mount(self,sheet,roster)
		return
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
		percent.min_value = 0
		percent.max_value = 100
		percent.value = float(game.sea_ration_percent[kind])
		row.add_child(percent)
		if md_ui.enabled:LedgerCues.number(percent)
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
	_apply_watch_percent(vessel, navigation, through_lookout - navigation)


func _apply_watch_percent(vessel: Dictionary, navigation: int, lookout: int) -> void:
	var applied: bool
	if game.is_at_sea():
		var result := _runtime_bridge.execute_sea_command(game, "set_crew_watch", {"ship_id": vessel.id,
			"navigation": navigation, "lookout": lookout, "battle": 100 - navigation - lookout}, sea)
		applied = result.ok
	else:
		applied = game.set_crew_watch(vessel.id, navigation, lookout)
	if applied:
		_close_port_popup()
		_save_receipt("已登记%s的船员分工。" % vessel.name)


func _foreign_room_art(slot: int) -> String:
	if game.foreign_port() == "lisbon" and slot == 7: return "residence"
	if game.location == "massawa_room" and slot == 7 and game.massawa.stage >= Opening.Massawa.SIEGE_RUMOR:
		return "room_12"
	return "room_%02d" % slot

func _church_offer() -> bool:
	return game.captain_id == "joao" and game.location == "church" and game._enrico \
		and game._second_church_visit and game._church_gift == "pending" and game._sea_days == 0 \
		and game._story_quiet()


func _has_room_story() -> bool:
	if game.offers_trade_lesson() or not game._story_quiet():
		return true
	if game.captain_id != "joao" or game._departed:
		return false
	return game.location in ["summons", "inn_intro", "manor"] \
		or (game.location == "yard" and not game._ship) \
		or (game.location == "church" and not game._enrico) or _church_offer()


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
	if game.finale.scene == "ending":
		key.append(game.finale.page >= 3)
	elif game.finale.scene == "council":
		key.append(game.finale.script_message_id().to_int() >= 1093)
	elif game.finale.scene == "rescue":
		key.append(game.finale.script_message_id().to_int() >= 1060)
	key.append(scene.get("id", ""))
	return key


func _mount_room_stage(interior: Interior, title: String, scene := {}, first_beat := "") -> void:
	var slot := _facility_slot()
	var port := PortUIBridge.port_id(game)
	if game.location == "regional_pier":
		port = _portrait_region()
	var setup := Choreography.facility_setup(slot, port)
	var room := str(scene.get("room_id", setup.get("room_id", "")))
	if game.finale.scene == "sakai_enrico":
		room = "sakai_manor"
		setup = Choreography.facility_setup(room, port)
	if game.finale.scene == "ending" and game.finale.page >= 3:
		room = "manor"
		setup = Choreography.facility_setup(room, port)
	elif game.finale.scene in ["letter_manor", "sakai_manor", "ending"]:
		room = "manor_foyer"
		setup = Choreography.facility_setup(room, port)
	if room == "tavern" and game.lucia_missing():
		setup.npc_spots = setup.npc_spots.filter(func(npc: Dictionary): return npc.id != "lucia")
	if (game.current_port_id() == 76 or (game.current_port_id() == 74 and room in ["tavern","inn"]) or (game.current_port_id() == 2 and game.captain_id == "joao")) and room in ["tavern", "inn"]:
		# Massawa and Basra share the tavern and inn layouts. Istanbul adds SAT 55 in the tavern.
		room = "basra_" + room
		setup = Choreography.facility_setup(room, port)
		if game.current_port_id() == 2:
			if room == "basra_tavern":
				setup.npc_spots.append({"id":"server", "cell":[3,4], "face":"down",
					"sprite_top_left_px":[40,56], "sprite_id":"istanbul_server"})
			else:
				for npc: Dictionary in setup.npc_spots:
					if npc.id == "lodger": npc.sprite_id = "istanbul_lodger"
	if room == "tavern" and game.current_port_id() == 3:
		room = "barcelona_tavern"
		setup = Choreography.facility_setup(room, port)
	# JP $02CAAA. Eastern rooms with index 78 still use the generic stage.
	const PIER_ROOMS := {14:"seville_pier",28:"havana_pier",40:"madeira_pier",52:"ceuta_pier",66:"cod_pier",90:"quanzhou_pier",102:"nagasaki_pier"}
	# JP shipyards use pier + 9. The Malindi and São Jorge planes match pixel for pixel.
	const YARD_ROOMS := {28:"cartagena_shipyard",40:"jorge_shipyard",66:"sunda_shipyard",102:"sakai_shipyard"}
	if room == "shipyard" and YARD_ROOMS.has(PortUIBridge.pier_map(game.current_port_id())):
		room = YARD_ROOMS[PortUIBridge.pier_map(game.current_port_id())]
		setup = Choreography.facility_setup(room, port)
	if room in ["inn","tavern"] and PortUIBridge.pier_map(game.current_port_id()) == 28:
		room = "cayenne_" + room
		setup = Choreography.facility_setup(room, port)
	if room == "inn" and PortUIBridge.pier_map(game.current_port_id()) == 102:
		room = "sakai_inn"
		setup = Choreography.facility_setup(room, port)
	if room == "market" and PortUIBridge.pier_map(game.current_port_id()) == 102:
		room = "nagasaki_market"
		setup = Choreography.facility_setup(room, port)
	if room == "market" and game.current_port_id() == 59:
		room = "jorge_" + room
		setup = Choreography.facility_setup(room, port)
	var map_index := PortUIBridge.pier_map(game.current_port_id()) if room == "pier" else -1
	if PIER_ROOMS.has(map_index):
		room = PIER_ROOMS[map_index]
		setup = Choreography.facility_setup(room, port)
		if game.current_port_id() in [2,18]:
			for npc: Dictionary in setup.npc_spots:
				if npc.id == "port_officer": npc.sprite_id = "istanbul_officer"
	if room.is_empty():
		_set_interior_art(interior, _room_art(not game.crown.scene.is_empty()), title)
		return
	var key := _room_key(interior.view_mode, scene)
	var facility := interior.view_mode == Interior.Mode.FACILITY
	if not is_instance_valid(_live_stage) or key != _live_room_key:
		var same_visit := is_instance_valid(_live_stage) and key.slice(0, 5) == _live_room_key.slice(0, 5)
		if is_instance_valid(_live_stage):
			_live_stage.queue_free()
		var after_story: bool = same_visit and facility and _live_room_key[5] == Interior.Mode.STORY
		var after_carlota: bool = after_story and room == "tavern" and _live_stage.get_meta("carlota_farewell", false)
		var resume_walk: bool = after_story and (after_carlota or _live_stage.get_meta("letter_visit", false) or room in ["basra_tavern", "basra_inn", "barcelona_tavern", "nagasaki_market", "nagasaki_pier"] or (slot == 3 and game.current_port_id() == 74))
		_live_room_key = key
		_live_stage = Stage.new()
		if resume_walk: _live_stage.set_meta("resume_walk", true)
		if game.finale.scene in ["letter", "letter_hint", "letter_notice", "sakai_tavern", "south_arrival", "street_chase", "wrong_tavern"]:
			_live_stage.set_meta("letter_visit", true)
		if game.nagasaki.scene == "lisbon_tavern":
			_live_stage.set_meta("carlota_farewell", true)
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
	var enter_on_foot := md_ui.enabled and (slot == 0 or (slot == 2 and game._departed and game.captain_id == "joao") or (slot == 3 and _standard_pier() and not _sail_info_available()) or (slot == 9 and not game._may_claim_rapier())) and not same_visit
	if slot == 3 and stage.get_meta("resume_walk", false):
		enter_on_foot = true
	var on_foot: bool = md_ui.enabled and room == "barcelona_tavern" and (not same_visit or stage.get_meta("resume_walk", false))
	var resume_cell: Array = [11, 11] if on_foot and same_visit else []
	if md_ui.enabled and room in ["guild", "inn", "pier", "havana_pier"] and stage.get_meta("resume_walk", false):
		var definition := Choreography.room_definition(room)
		resume_cell = definition.get("interaction_walk_path", definition.entry_walk_path).back()
		on_foot = true
	if md_ui.enabled and room == "tavern" and stage.get_meta("resume_walk", false):
		on_foot = true
		resume_cell = [5, 6]
	# Both Japanese counters hand control back at the last dialogue tile.
	if md_ui.enabled and room in ["nagasaki_market", "nagasaki_pier", "sakai_inn", "cayenne_tavern", "cayenne_inn"]:
		on_foot = not same_visit or stage.get_meta("resume_walk", false)
		if on_foot and same_visit:
			resume_cell = Choreography.room_definition(room).entry_walk_path.back()
	stage.play_facility_entry(room, game.captain_id, spots, slot == 6 and not on_foot, enter_on_foot or on_foot, resume_cell, port)
	if on_foot:
		stage.set_meta("step_onto_door", true)
		stage.set_meta("resume_walk", true)
	if room == "tavern":
		if port != "lisbon": stage.remove_actor("carlota")
		if port != "lisbon" or game.lucia_missing(): stage.remove_actor("lucia")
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
	_interior.set_dialogue_visible(true)
	md_ui.counter_allowed = true
	_focus_facility_npc(id)
	if md_ui.enabled and _facility_slot() == 3 and _standard_pier():
		md_ui.harbor_greeting()
	elif md_ui.enabled and game.location == "pier" and game.trade_lesson_seen and not game._departed:
		md_ui.pier_greeting()
	elif md_ui.enabled and _facility_slot() == 9 and game._at_outfitter() and not game._may_claim_rapier():
		md_ui.shop_greeting()
	elif md_ui.enabled and _facility_slot() == 0 and is_instance_valid(_market_panel):
		md_ui.market_greeting()
	elif md_ui.enabled and _facility_slot() == 2 and game._departed and game.captain_id == "joao" and is_instance_valid(_shipyard_panel):
		md_ui.yard_greeting()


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
	_interior.set_facility_speaker(speaker, quote, portrait, id if _facility_slot() == 1 else "")


func _start_story_walk(stage: Stage, room: String, setup: Dictionary, scene: Dictionary, first_beat: String) -> void:
	stage.mode = Stage.Mode.STORY
	stage.skip_on_screen = true
	if not stage.load_room(room):
		return
	var steps: Array = scene.get("steps", [])
	if room=="tavern" and game.ali.scene=="ending":
		steps=AliHomecoming.opening(game.ali.page,setup)
	if steps.is_empty():
		var definition := Choreography.room_definition(room)
		if room == "sakai_manor":
			# Two consecutive interiors behind the same door in Sakai.
			var foyer := Choreography.room_definition("sakai_entry")
			steps.append({"op":"room", "room_id":"sakai_entry"})
			for attendant: Dictionary in foyer.npc_spots:
				steps.append(Choreography.npc_place_step(attendant))
			steps.append({"op":"place", "actor":"joao", "sprite":"joao", "cell":foyer.door_cell, "face":"up"})
			steps.append({"op":"walk", "actor":"joao", "path":foyer.entry_walk_path})
			steps.append({"op":"room", "room_id":room})
		var tavern_fight: bool = room == "cayenne_tavern" and game.finale.scene in ["rudolf_intro","rudolf_loss","rudolf_win","rescue"]
		var council: bool = room == "havana_pier" and game.finale.scene == "council"
		for npc: Dictionary in setup.npc_spots:
			if not tavern_fight and not (game.finale.scene == "ending" and npc.id == "rocco"):
				steps.append(Choreography.npc_place_step(npc))
		if game.ali.scene == "repairs":
			steps.append({"op": "place", "actor": "salim", "sprite": "salim", "cell": [5, 8], "face": "right"})
		var approach: Array = definition.get("interaction_walk_path", definition.entry_walk_path)
		if game.finale.scene == "ending":
			approach = [definition.door_cell]
		if council or tavern_fight:
			approach = definition.entry_walk_path.slice(0, 2) if council else [definition.door_cell]
		# JP Barcelona: Enrico stops the admiral one step inside the door.
		if room == "barcelona_tavern" and game.nagasaki.scene == "request":
			approach = approach.slice(0, 2)
		steps.append_array([
			{"op": "place", "actor": game.captain_id, "sprite": game.captain_id,
				"cell": definition.door_cell, "face": "up"},
			{"op": "walk", "actor": game.captain_id,
				"path": approach},
			{"op": "face", "actor": game.captain_id, "face": definition.interact_face},
		])
		if room == "sakai_manor":
			steps.append({"op":"walk", "actor":"enrico", "path":[[3,6.5],[3,5.5]]})
			steps.append({"op":"face", "actor":"enrico", "face":"down"})
			steps.append({"op":"place", "actor":"rocco", "sprite":"rocco", "cell":[2,6.5], "face":"right"})
		# Cayenne. Positions from JP SAT 53–59. The two bystanders leave during the duel.
		if council:
			steps.append({"op":"face","actor":"joao","face":"right"})
			steps.append({"op":"place","actor":"rocco","sprite":"rocco","cell":[3,9.5],"face":"right"})
			steps.append({"op":"place","actor":"lucia","sprite":"lucia","cell":[5,9.5],"face":"left"})
			if game.finale.script_message_id().to_int() >= 1093:
				steps.append({"op":"place","actor":"catalina","sprite":"catalina","cell":[4,10.5],"face":"up"})
		if tavern_fight:
			if game.finale.scene == "rudolf_intro":
				steps.append({"op":"place","actor":"lucia","sprite":"lucia","cell":[4,8.5],"face":"down"})
				steps.append({"op":"place","actor":"rudolf","sprite":"basra_lodger","cell":[4,7.5],"face":"down"})
				steps.append({"op":"place","actor":"pirate","sprite":"istanbul_lodger","cell":[4,9.5],"face":"up"})
				steps.append({"op":"place","actor":"guard","sprite":"istanbul_lodger","cell":[5,8.5],"face":"left"})
			else:
				steps.append({"op":"place","actor":"joao","sprite":"joao","cell":[3,7],"face":"left"})
				steps.append({"op":"place","actor":"rudolf","sprite":"basra_lodger","cell":[2,7.5],"face":"right"})
				steps.append({"op":"place","actor":"lucia","sprite":"lucia","cell":[6,10.5],"face":"up"})
				if game.finale.script_message_id().to_int() >= 1060:
					steps.append({"op":"place","actor":"catalina","sprite":"catalina","cell":[6,9.5],"face":"down"})
					steps.append({"op":"place","actor":"rocco","sprite":"rocco","cell":[3,8.5],"face":"right"})
				else:
					steps.append({"op":"place","actor":"rocco","sprite":"rocco","cell":[6,9.5],"face":"up"})
		if game.finale.scene in ["south_arrival", "street_chase", "wrong_tavern", "too_early", "wait_morning", "too_late"]:
			var target: Array = approach.back()
			steps.append({"op":"face","actor":"joao","face":"left"})
			steps.append({"op":"place","actor":"rocco","sprite":"rocco","cell":[target[0]-1,target[1]+0.5],"face":"right"})
		if room == "nagasaki_pier" and game.finale.scene == "sakai_hint":
			steps.append({"op":"place", "actor":"rocco", "sprite":"rocco", "cell":[6,8.5], "face":"right"})
		# JP dialogue 0955–0962, SAT 57 and 58 flank João half a cell back.
		if (room == "nagasaki_market" and game.nagasaki.scene == "nagasaki_tavern") or (room == "nagasaki_pier" and game.nagasaki.scene == "farewell"):
			var farewell := room == "nagasaki_pier"
			var x := 7 if farewell else 3
			var y := 8.5 if farewell else 7.5
			var departed := farewell and game.nagasaki.page >= 2
			steps.append({"op":"face","actor":"joao","face":"down" if farewell else "right"})
			steps.append({"op":"place","actor":"rocco","sprite":"rocco","cell":[x-1,y],"face":"down" if departed else "right"})
			if not departed:
				steps.append({"op":"place","actor":"enrico","sprite":"enrico","cell":[x+1,y],"face":"left"})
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
		folder = str(PortUIBridge.town_style(folder).get("atlas", folder))
	return "res://art/%s/%s.png" % [folder, key]


func _set_interior_art(interior: Interior, path: String, title: String) -> void:
	var art_path := path if ResourceLoader.exists(path, "Texture2D") else "res://art/lisbon/pier.png"
	interior.set_room_artwork(load(art_path) as Texture2D, title)
	var art_view=interior.active_art()
	for old_node in art_view.get_children():
		if old_node.name in ["HDStoryPainting","HDFormation"]:
			art_view.remove_child(old_node)
			old_node.queue_free()
	var sequence=preload("res://hd/tableau.gd")
	var sortie=preload("res://hd/formation.gd")
	var item=art_path.get_file().get_basename()
	if art_path.begins_with("res://art/story/") and sortie.CHARTS.has(item):
		var diagram=sortie.new()
		diagram.assign(interior.active_art(),item,game._fleet_class)
	elif (art_path.begins_with("res://art/story/") and sequence.BASE.has(item)) or art_path=="res://art/lisbon/pier.png":
		var tableau=sequence.new()
		tableau.attach(art_view,item,game)
	_add_mask(interior.active_art())


func _mount_interior(mode: int, title: String, interior: Interior = null) -> Interior:
	if interior == null:
		interior = Interior.new()
	interior.name = "InteriorView"
	interior.integrated = true
	interior.view_mode = mode
	if not interior.story_input.is_connected(music.menu_chime): interior.story_input.connect(music.menu_chime)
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


func _trade_lesson_pages(first: int, last: int) -> Array[Dictionary]:
	return StoryPlayer.span_records("joao", [first, last], game.player_names[0], game.player_names[1],
		{}, Opening.JoaoDialogue.MAP.data.modules.opening.speaker_aliases)


func _trade_lesson_answer(appoint: bool) -> void:
	var reply := _trade_lesson_pages(172, 175) if appoint else _trade_lesson_pages(176, 178)
	reply[-1]["appointment"] = appoint
	_show_story_turn(_interior, reply, 0)


func _finish_trade_lesson(appoint: bool) -> void:
	if not game.finish_trade_lesson(appoint):
		return
	_render()
	if md_ui.enabled:
		md_ui.counter_allowed = false
		md_ui.refresh()
	_autosave()


func _story_turns(scene: Dictionary) -> Array[Dictionary]:
	if game.offers_trade_lesson():
		var trade := _trade_lesson_pages(149, 171)
		var choice := trade[-1].duplicate()
		choice["choose_accountant"] = true
		trade.append(choice)
		return trade
	if _church_offer():
		var offer := StoryPlayer.span_records("joao", [102, 103], game.player_names[0], game.player_names[1])
		offer.append({"speaker": game.player_names[0], "text": "这笔旅费……"})
		return offer
	if game.captain_id == "joao" and game.location == "yard" and not game._ship and game._story_quiet():
		# The three answers from the shipwright are independent confirmations.
		var span := Opening.JoaoDialogue._page_span("opening", "yard_offer", 0)
		return StoryPlayer.span_records("joao", span, game.player_names[0], game.player_names[1])
	if game.captain_id == "joao" and game.location == "church" and not game._enrico and game._story_quiet():
		var pages: Array[Dictionary] = []
		var script_data: Dictionary = Opening.JoaoDialogue.MAP.data.modules.opening
		for part in script_data.scenes.church_first_visit:
			pages.append_array(StoryPlayer.span_records("joao", part, game.player_names[0],
				game.player_names[1], {}, script_data.speaker_aliases))
		# The JP crew and payroll change between John's promise (128)
		# and Rocco's response (129), before the final two replies.
		for page in pages:
			if int(page.id)==129: page["recruit_enrico"]=true
		if not pages.is_empty():pages[-1]["end_enrico_visit"]=true
		return pages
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
			# JP holds 0082 on screen with the new balance until the next press.
			# The model has already credited the money, including after a reload.
			if game.farewell_page == Opening.FAREWELL_PAYMENT_PAGE:
				span = [82, 83]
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
				# One recorded beat may contain several confirmation pages.
				# Keep its ID on every page so the actor only moves once.
				var spans := [[id, id]]
				if captain == "joao":
					if id == 65 and game.location == "inn_intro":
						spans = [[65, 65, 0, 1], [65, 65, 2, 2]]
					elif id == 50 and game.location == "manor":
						spans = [[50, 50, 0, 0], [50, 50, 3, 3]]
				for part in spans:
					turns.append_array(StoryPlayer.span_records(captain, part, names[0], names[1], {}, aliases))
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
	if is_instance_valid(_live_stage) and game.ali.scene=="ending":
		AliHomecoming.page_changed(_live_stage,game.ali.page)
	if is_instance_valid(_live_stage) and game.finale.scene == "ending" and game.finale.page >= 10:
		if not _live_stage.has_actor("rocco"):
			_live_stage.spawn_actor("rocco","rocco",Vector2(5,4),"up")
	if is_instance_valid(_live_stage) and game.nagasaki.scene == "farewell" and game.nagasaki.page == 2 and _live_stage.has_actor("enrico"):
		_live_stage.play_steps([
			{"op":"face","actor":"rocco","face":"down"},
			{"op":"walk","actor":"enrico","path":[[8,9.5],[6,9.5],[6,12.5]]},
			{"op":"face","actor":"enrico","face":"up"},
			{"op":"wait","sec":0.65},
			{"op":"remove","actor":"enrico"},
		])
	if is_instance_valid(_live_stage) and game.current_port_id() == 76 and game.massawa.scene == "safa":
		# Basra SAT 57–59. The party faces the counter until Safa enters.
		if not _live_stage.has_actor("rocco"):
			_live_stage.spawn_actor("rocco", "rocco", Vector2(4, 6.5), "right")
			_live_stage.spawn_actor("enrico", "enrico", Vector2(6, 6.5), "left")
		if game.massawa.script_message_id().to_int() >= 577:
			if not _live_stage.has_actor("safa"):
				_live_stage.spawn_actor("safa", "safa", Vector2(5, 7.5), "up")
			_live_stage.set_actor_facing("joao", "down")
	if is_instance_valid(_live_stage) and game.current_port_id() == 2:
		# MD SAT 57 appears behind the player during 0589 and 0593.
		var msg := game.massawa.script_message_id().to_int()
		if game.massawa.scene == "salim" and msg >= 589:
			if not _live_stage.has_actor("salim"):
				_live_stage.spawn_actor("salim", "salim", Vector2(5, 7.5), "up")
			_live_stage.set_actor_facing("joao", "down")
		elif game.massawa.scene == "al_report" and msg >= 593:
			if not _live_stage.has_actor("ali"):
				_live_stage.spawn_actor("ali", "ali", Vector2(8, 10.5), "up")
			_live_stage.set_actor_facing("joao", "down")
	var row := turns[index]
	if row.get("recruit_enrico",false) and not game._enrico:
		if not game.act("recruit"):
			_render()
			return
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
	if game.farewell_page == Opening.FAREWELL_PAYMENT_PAGE:
		interior.set_story_notice("收到 1000 金币　现有 %d 金币" % game.balance if beat == "0082" else "")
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
		if row.has("choose_accountant"):
			for appoint in [true, false]:
				_button(side, "请神父担任主计长" if appoint else "暂不任命",
					_invoke_story_button.bind(interior, revision, _trade_lesson_answer.bind(appoint)), appoint)
		elif row.has("appointment"):
			_button(side, "继续", _invoke_story_button.bind(interior, revision,
				_finish_trade_lesson.bind(row.appointment)), true)
		elif row.has("end_enrico_visit"):
			_button(side, "继续", _invoke_story_button.bind(interior, revision, _finish_enrico_visit), true)
		elif row.has("received_gift"):
			_button(side, "继续", _invoke_story_button.bind(interior, revision, _render), true)
		elif row.has("commit_gift"):
			var commit := _receive_church_gift.bind(interior, row) if row.commit_gift == "accept_gift" else _act.bind(row.commit_gift)
			_button(side, "继续", _invoke_story_button.bind(interior, revision, commit), true)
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


func _finish_enrico_visit() -> void:
	_render()
	if md_ui.enabled:
		md_ui.counter_allowed=false
		md_ui.refresh()
	_save_receipt("")


func _receive_church_gift(interior: Interior, row: Dictionary) -> void:
	if not _church_offer() or not game.act("accept_gift"):
		return
	# Keep Joao's reply visible under the receipt. On reload the transaction
	# is already complete, so this temporary confirmation cannot pay twice.
	game.consume_notice()
	var saved := _autosave()
	var receipt := row.duplicate()
	receipt.erase("commit_gift")
	receipt["received_gift"] = true
	var lines: Array[Dictionary] = [receipt]
	_show_story_turn(interior, lines, 0)
	interior.set_story_notice("收到 1000 金币　现有 %d 金币" % game.balance + ("" if saved else "　自动存档失败"))


func _answer_church_offer(id: String) -> void:
	if not _church_offer():
		return
	var reply: String = {"accept_gift":"church_accept", "donate_gift":"church_donate", "decline_gift":"church_decline"}[id]
	var span := Opening.JoaoDialogue._page_span("opening", reply, 0)
	var lines := StoryPlayer.span_records("joao", span, game.player_names[0], game.player_names[1])
	lines[-1]["commit_gift"] = id
	_show_story_turn(_interior, lines, 0)


func _add_story_actions(interior: Interior, revision: int, introduction: String) -> void:
	var side := interior.story_actions()
	var introducing := not introduction.is_empty()
	var actions := [{"id": "continue_replay", "label": "继续"}] if introducing else game.actions()
	if game.captain_id == "joao" and game.location == "yard" and not game._ship and game._story_quiet():
		actions = actions.filter(func(option): return option.id == "take_ship")
	elif game.captain_id == "joao" and game.location == "church" and not game._enrico and game._story_quiet():
		actions = actions.filter(func(option): return option.id == "recruit")
	if _church_offer():
		actions = actions.filter(func(option): return option.id in ["accept_gift", "donate_gift", "decline_gift"])
	# Keep the prize name and both decisions in the visible dialogue strip.
	if not introducing and actions.size() == 2 and actions[0].id == "take_prize" and actions[1].id == "leave_prize":
		var name_row := HBoxContainer.new()
		side.add_child(name_row)
		_label(name_row,"船名",14,InteriorTheme.COL_CRIMSON)
		var field := LineEdit.new()
		field.text = "拉·雷亚尔号" if game.prize_ship_name.is_empty() else "拉·雷亚尔%d号" % (game.fleet_prizes.size() + 1)
		field.max_length = 24
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_row.add_child(field)
		var choice_row := HBoxContainer.new()
		side.add_child(choice_row)
		var accept := func(): _act("take_prize", field.text)
		var keep := _button(choice_row,actions[0].label,_invoke_story_button.bind(interior,revision,_finish_story_turn.bind(accept)),true)
		var skip := _button(choice_row,actions[1].label,_invoke_story_button.bind(interior,revision,_finish_story_turn.bind(_act.bind("leave_prize"))))
		for choice in [keep,skip]:
			choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			choice.add_theme_font_size_override("font_size",15)
		keep.focus_neighbor_right = keep.get_path_to(skip)
		skip.focus_neighbor_left = skip.get_path_to(keep)
		keep.focus_neighbor_top = keep.get_path_to(field)
		skip.focus_neighbor_top = skip.get_path_to(field)
		field.focus_neighbor_bottom = field.get_path_to(keep)
		field.text_submitted.connect(func(_value: String): keep.pressed.emit())
		interior._focus_story_actions.call_deferred()
		return
	var grid: GridContainer
	for action_index in actions.size():
		var action: Dictionary = actions[action_index]
		var id := str(action.id)
		var callback := _finish_facility_introduction.bind(introduction) if introducing else _act.bind(id)
		if _church_offer():
			callback = _answer_church_offer.bind(id)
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
	_add_counter_tile(side, amount, "添香油钱" if game.eastern_temple() else "捐款", func(): _act("worship_donate", "", 8, int(amount.value)), "icon_logbook" if game.eastern_temple() else "icon_church")


func _show_officer_roster(recruiting := false, back := Callable()) -> void:
	var metrics := PortLayout.compute(get_viewport_rect().size)
	var inset := Vector2(maxf(metrics.safe_left, metrics.safe_right) + 12.0,
		maxf(metrics.safe_top, metrics.safe_bottom) + 8.0)
	var popup_size := (get_viewport_rect().size - inset * 2.0).min(Vector2(1024, 464))
	var body := _open_port_popup("", popup_size,"OfficerRosterPage")
	var panel := OfficerPanel.new()
	panel.name = "OfficerAssignmentPanel"
	if recruiting:game.notes.remember_crew(game,game.officer_offers())
	panel.open_roster(_officer_roster_snapshot(), recruiting)
	body.add_child(panel)
	_popup_back = back
	panel.action_requested.connect(_handle_officer_action.bind(panel, back))
	if not recruiting:
		panel.add_payroll(_open_officer_payroll.bind(back))
	(panel.find_child("CloseOfficerRoster", true, false) as Button).grab_focus()


func _officer_roster_snapshot() -> Dictionary:
	var snapshot := game.officer_roster_snapshot()
	snapshot.members[0].name = _captain_display_name()
	return snapshot


func _open_officer_payroll(back := Callable()) -> void:
	var body := _open_ledger("航海士薪金", "OfficerWagesPanel", Vector2(500, 0))
	body.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	var wages:=_book_line(body,"每月支出",str(game.monthly_wages()),InteriorTheme.COL_CRIMSON)
	LedgerCues.coin(wages.get_parent(),1)
	var rows := _ledger_rows(body)
	LedgerCues.fit_rows(rows,98)
	_book_columns(rows,["航海士","职务","月薪"],[2.8,1.2,1.0],true,"",[2])
	rows.add_child(HSeparator.new())
	for officer: Dictionary in _officer_roster_snapshot().members:
		_book_columns(rows,[officer.name,officer.role,str(officer.salary)],[2.8,1.2,1.0],false,"",[2])
	_ledger_back(body, _show_officer_roster.bind(false,back))


func _handle_officer_action(action: String, payload: Dictionary, panel: OfficerPanel, back := Callable()) -> void:
	if not is_instance_valid(_port_popup) or not _port_popup.is_ancestor_of(panel):
		return
	match action:
		"close":
			if back.is_valid(): back.call()
			else: _close_port_popup()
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


func _open_dock_orders()->void:
	if not is_instance_valid(sea) or sea.dialogue_paused:return
	var port:int=sea._nearby_port()
	# A single port already has a confirmation with the writ and blockade
	# checks. Keep the destination list when a village is also in reach.
	if port>=0 and sea.nearby_village<0:
		_prompt_port_dock(port,game._snapshot_port_name(port))
	else:
		_open_sea_commands("port_travel")


func _open_sea_commands(initial_page: String, selected_id:="") -> void:
	if game == null or not game.is_at_sea() or not is_instance_valid(sea) or sea.dialogue_paused:
		return
	var panel := SeaPanel.new()
	panel.classic=md_ui.enabled or not OS.has_feature("mobile")
	panel.name = "SeaCommandsPanel"
	panel._selected_fleet=selected_id
	panel.populate(_sea_command_snapshot())
	panel.roster_actions = {"crew": _open_sea_roster.bind(false), "officers": _open_sea_roster.bind(true),
		"sailors": _transfer_from_sea_formation}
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
	for target in sea.merchant_targets():
		snapshot.fleets.append(target)
		if snapshot.lookout.has("contacts"):snapshot.lookout.contacts.append(target)
	var destinations: Array[Dictionary] = []
	var port := sea._nearby_port()
	if port >= 0:
		destinations.append({"id": port, "name": game._snapshot_port_name(port), "kind": "port"})
	if sea.nearby_village >= 0:
		var village: Dictionary = game.discoveries.village_data(sea.nearby_village)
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
			_prompt_port_dock(port, game._snapshot_port_name(port))
		elif payload.get("kind") == "village" and port >= 0 and port == sea.nearby_village:
			_close_sea_commands()
			sea._visit_nearby_village()
		return
	if command=="merchant_rescue":
		var id:=str(payload.get("fleet_id",""))
		if not id.begins_with("merchant/living/rescue/"):return
		if game.merchant_board.World.Living.rescue(game,id,sea.ship_position(),sea._anchor_seconds/sea.HALF_HOUR_SECONDS):
			_close_sea_commands()
			_save_receipt(game.last_receipt)
		else:
			_close_sea_commands()
			_message("未能接应，请再靠近遇险船。")
		return
	if command=="merchant_attack":
		var id := str(payload.get("fleet_id",""))
		if not id.begins_with("merchant/"):return
		_close_sea_commands()
		_begin_regular_encounter(id,false,true)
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
	_negotiated_battle.controls_rebuilt.connect(md_ui.prepare_battle)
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
	var river_battle := game.finale.is_battle()
	if river_battle:
		if not game.finale.battle_ended(_negotiated_receipt.outcome, _negotiated_receipt.reason == "edge"):
			_negotiated_battle.settlement_failed("亚马孙河海战尚未结束。")
			return
	if game.massawa.is_battle():
		if not game.massawa.settle_defense(_negotiated_receipt):
			_negotiated_battle.settlement_failed("马萨瓦守卫战尚未结束。")
			return
		sea.defense_wave = game.massawa.battles_completed if game.massawa.stage == Opening.Massawa.BATTLE else -1
		sea._update_dock()
	game.notes.battle({"enemy_hulls":_negotiated_battle.final_enemy_hulls()})
	var receipt: String
	match _negotiated_receipt.outcome:
		"win":
			game.court.record_naval_victory(enemy_nation)
			if game.captain_id == "catalina":
				game.campaign.ordinary_win()
			var prizes := _negotiated_receipt.prizes.filter(func(prize: Dictionary) -> bool: return prize.action == "recruit") as Array
			receipt = "海战获胜，实收 %d 金币，接收 %d 艘缴获船。" % [_negotiated_receipt.gold, prizes.size()]
			if _negotiated_receipt.has("loot_item"):
				receipt+=" 缴获%s。"%Opening.Outfitter.DATA.data.items[_negotiated_receipt.loot_item][0]
		"loss": receipt = "旗舰战败，海战损失已登记。"
		"retreat": receipt = "舰队已撤离，海战损失已登记。"
		_: receipt = "双方休战，海战损失已登记。"
	game.consume_notice()
	_close_negotiated_battle()
	music.set_context(page, game)
	if river_battle:
		var position := sea.ship_state()
		_render()
		if is_instance_valid(sea): sea.restore_ship(position)
	elif game.voyage_lost or game.massawa.stage == Opening.Massawa.LOST:
		_render()
	else:
		_refresh_sailing_status()
	_save_receipt("" if river_battle and game.finale.scene == "victory" else receipt)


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


func _open_isthmus() -> void:
	var road:=game.isthmus
	if not road.offered(game):return
	var returning:=road.hired()
	var title:="巴拿马　归还白鹭号" if returning else "波托韦洛　过山船契"
	var body:=_open_ledger(title,"IsthmusPanel",Vector2(585,0))
	body.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	var rows:=_ledger_rows(body,174 if returning else mini(276,186+game.fleet_prizes.size()*25))
	if returning:
		_ledger_text(rows,road.note(game),17,InteriorTheme.COL_CRIMSON)
		_ledger_text(rows,"原路回去，四日脚程。脚钱已经付过了。")
		_ledger_text(rows,"余水 %s 桶　余粮 %s 桶　资材 %s 桶　弹药 %d 箱"%[game.stock_text("water"),game.stock_text("food"),game.stock_text("materials"),game._flagship_ammo()])
		_ledger_text(rows,"白鹭号连同船上 %d 名水手和剩余补给交还船行。航海士随行，原船照旧派任，离队者留缺。"%game._sailors)
	else:
		_ledger_text(rows,"翻山四日，抵巴拿马。连回程与租船，一共 %d 金币。"%road.FEE,17,InteriorTheme.COL_CRIMSON)
		_ledger_text(rows,"水手留守，货物、补给和船具原封寄存。阿澄和其余航海士随你走。")
		var ships:=game.fleet_yard_roster()
		for idx in ships.size():
			var count:=game._manifest_units(game.ship_manifest(idx))
			var goods:=PackedStringArray()
			for key in game.ship_manifest(idx):
				goods.append("%s ×%d"%[_cargo_good_name(str(key)),game.ship_manifest(idx)[key]])
			_ledger_text(rows,"　%s　水手 %d 人　货 %d 箱　%s"%[ships[idx].name,ships[idx].crew,count,"、".join(goods)])
		_ledger_text(rows,"巴拿马船行备下白鹭号，水手十六人，水粮各三十桶。租船只可修理，不可出售或改装。回巴拿马清舱还船，凭契取回原船。")
	var reason:=road.issue(game)
	if reason.is_empty():
		_menu_button(body,"交还租船，过山取回原船" if returning else "付 %d 金币，寄船过山"%road.FEE,_cross_isthmus.bind(returning),44,true).name="SignIsthmus"
	else:
		_ledger_text(rows,reason,16,InteriorTheme.COL_CRIMSON)
	_ledger_back(body)


func _cross_isthmus(returning:bool) -> void:
	if not game.isthmus.cross(game,returning):
		_open_isthmus()
		return
	_close_port_popup()
	_step_onto_quay()
	street_cell=game.facility_steps()[3]
	_save_receipt("回到波托韦洛，领回了%s。"%game.ship_name if returning else "到了巴拿马。白鹭号已泊在埠头，寄船契收在航海日志里。",true)



func _open_canal_project() -> void:
	var id := game.canal_pier_project()
	if id.is_empty():
		return
	var projects := game.canal_projects
	var project: Dictionary = Opening.CanalProjects.PROJECTS[id]
	var body := _open_ledger(project.name, "CanalProject", Vector2(540, 0))
	_ledger_text(body, "港务署计划开挖一条连通%s的航道。" % project.waters, 18)
	var due := int(projects.deadlines.get(id, -1))
	if due >= 0:
		var day := game._bank_elapsed_days
		var date := game.calendar_date(due)
		var calendar := "%d 年 %d 月 %d 日" % [date.x, date.y, date.z]
		if day >= due:
			_ledger_text(body, "已通航 · %s　两端均可进出。" % calendar)
		else:
			var remaining := due - day
			var progress := ProgressBar.new()
			progress.max_value = project.days
			progress.value = int(project.days) - remaining
			body.add_child(progress)
			_ledger_text(body, "施工中 · 预计 %s 通航，尚余 %d 日。" % [calendar, remaining])
	else:
		var rules := projects.requirements(id, game.merchant_board)
		var main_port := int(project.port)
		var is_office := game.current_port_id() == main_port
		_ledger_text(body, "承建资格 · %s商会占有率达到 %d%%　（当前 %.1f%%）" % [
			rules.region, Opening.CanalProjects.SHARE, rules.share])
		_ledger_text(body, "工程款 3,000,000 金币　工期 %d 日。\n当前携金 %d 金币。" % [project.days, game.balance])
		if not game.merchant_board.active():
			_ledger_text(body, "请先在公会登记自己的商会。")
		if not is_office:
			_ledger_text(body, "承建契约由%s出港所受理。" % game._snapshot_port_name(main_port))
		elif projects.can_start(id, game):
			_menu_button(body, "出资开工", _confirm_canal_project.bind(id), 44, true).grab_focus()
	_ledger_back(body)


func _confirm_canal_project(id: String) -> void:
	if game.canal_pier_project() != id or not game.canal_projects.can_start(id, game):
		return
	var body := _open_ledger("签署承建契约", "ConfirmCanalProject", Vector2(485, 0))
	var project: Dictionary = Opening.CanalProjects.PROJECTS[id]
	_ledger_text(body, "确认向%s支付 3,000,000 金币，工期为 %d 日？" % [project.name, project.days], 18)
	var pay := func():
		if game.canal_projects.start(id, game):
			_save_receipt("工程款已入账，港务署将即日开工。", true)
		_open_canal_project()
	if md_ui.enabled:
		_popup_back = _open_canal_project
		md_ui.binary(body, "确认付款", pay, "返回", _open_canal_project, true)
	else:
		_menu_button(body, "确认付款", pay, 44, true)
		_ledger_back(body, _open_canal_project)


func _open_voyage_chart(selected:=-1,when_closed:=Callable()) -> void:
	if game.is_at_sea() and (not is_instance_valid(sea) or sea.dialogue_paused): return
	preload("res://world_atlas.gd").open(self,selected,when_closed)
	if is_instance_valid(sea):sea.dialogue_paused=true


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


func _step_onto_quay() -> void:
	var quay := PortUIBridge.supply_quay(game)
	_on_quay = not quay.is_empty() and game._story_quiet()
	if _on_quay:
		street_cell = Vector2i(quay.approach[0], quay.approach[1])
		_street_facing = "down"


func _is_facility() -> bool:
	return game != null and not (_on_quay and game.can_name_harbor()) and (game.location in FACILITY_PAGES or game.location.ends_with("_room"))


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
		elif id == "context" and game.can_name_harbor() and game._story_quiet():
			_step_onto_quay()
			_render()
			_autosave()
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
	var quay := PortUIBridge.supply_quay(game)
	var layout := PortUIBridge.settlement_layout(game)
	if not quay.is_empty():
		pid = "quay_%d" % game.regional_id
		layout=quay
	elif layout.is_empty() and not PortUIBridge.has_md_town(pid):
		return false
	if is_instance_valid(port_ui):
		_retire_page(port_ui)
		port_ui = null
	var ui := PortUIScene.instantiate() as PortUI
	if ui == null:
		return false
	ui.port_id = pid
	ui.quay_layout = layout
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
	if _on_quay and game.can_name_harbor():
		if facility=="pier":return "enter_supply_office"
		if facility=="home" and game.regional_id==Opening.Harbors.SANTA_BARBARA:return "enter_harbor_town"
		return ""
	if game.location==Opening.Harbors.SANTA_TOWN and facility=="home":return "santa_return_shore"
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
	var show_hud := not md_ui.enabled and is_instance_valid(hud) and PortLayout.compute(get_viewport_rect().size).is_touch_profile \
		and sea.is_visible_in_tree() and not is_instance_valid(_sea_dialogue) \
		and not is_instance_valid(_sea_commands_panel) and not is_instance_valid(_port_popup)
	if is_instance_valid(hud):
		hud.visible = show_hud
	if is_instance_valid(_sea_chart_button):
		_sea_chart_button.visible = not show_hud and not md_ui.enabled
	if is_instance_valid(_sea_watch_button):
		_sea_watch_button.visible = not md_ui.enabled
		_sea_watch_button.offset_top = 110 if show_hud else 10
		_sea_watch_button.offset_bottom = 152 if show_hud else 44
	if is_instance_valid(_sea_shore_button):
		_sea_shore_button.visible = not md_ui.enabled
		_sea_shore_button.offset_top = -110 if show_hud else -58
		_sea_shore_button.offset_bottom = -62 if show_hud else -10
	sea._hint.position.y = 64 if show_hud else _sailing_status.position.y + _sailing_status.size.y + 4
	_sailing_status.visible = not show_hud and not md_ui.enabled
	sea._dock_button.visible = not show_hud and not md_ui.enabled
	sea._dock_button.offset_top = -110 if show_hud else -58
	sea._dock_button.offset_bottom = -62 if show_hud else -10
	sea._fleet_button.offset_top = sea._dock_button.offset_top
	sea._fleet_button.offset_bottom = sea._dock_button.offset_bottom
	sea._village_button.offset_top = -156 if show_hud else -104
	sea._village_button.offset_bottom = -114 if show_hud else -62
	var classic_orders:=is_instance_valid(_sea_commands_panel) and _sea_commands_panel.classic
	var covered:bool=classic_orders or (is_instance_valid(_port_popup) and _port_popup.get_meta("classic",false)==true)
	if is_instance_valid(_command_triggers):_command_triggers.visible=not covered and not md_ui.enabled
	if covered:
		for button in [_sea_chart_button,_sea_watch_button,_sea_shore_button,sea._dock_button,sea._fleet_button,sea._village_button]:
			if is_instance_valid(button):button.hide()
	elif sea._fleet_button!=null:
		sea._update_dock()


func _on_sailing(distance: float) -> void:
	var state := sea.ship_state()
	game.chart.observe(Vector2(state.x, state.y))
	game.notes.plot(Vector2(state.x,state.y))
	var found := game.discoveries.scan(Vector2(state.x, state.y))
	if not sea.clocked_motion:
		var before := game._sea_days*48 + game.seville_tick
		game.sail_distance(distance, Vector2i(sea._ship.floor()))
		_advance_sea_fleets(game._sea_days*48 + game.seville_tick - before)
	if game.captain_id == "otto" and game.otto.target.x >= 0 and sea.mission_fleet_position != game.otto.target:
		sea.mission_fleet_id = 1001
		sea.mission_fleet_label = game.otto.mission_name()
		sea.mission_fleet_position = game.otto.target
		sea._update_dock()
		sea.queue_redraw()
	# Position is committed, but a sailing pulse has not advanced its
	# clock yet. A modal here would skip the charge and autosave a
	# pre-watch timestamp with post-watch coordinates.
	if sea.watch_step and not found.is_empty():
		_queue_sightings(found)
	else:
		_report_sea_sightings(found)
	_after_sea_time(sea.clocked_motion)
	if distance>0 and game.captain_id in Opening.East.IDS and game.is_at_sea() and is_instance_valid(sea):
		_try_east_pursuit()


# Keep the live chart in place so the same ship resumes on the same frame.
func _try_east_pursuit()->void:
	if game.voyage_lost or not game.can_contact_fleets() or _has_gameplay_modal() or is_instance_valid(_east_page):return
	if game.sailing_weather.storm or game.sea_event_active or not game.pending_forecast.is_empty():return
	var field_id:=game.east.field.next_page(game,sea._ship)
	if not field_id.is_empty():
		_field_interlude(field_id)
		return
	if game.captain_id!="urano":return
	var kind:=Opening.East.Pursuit.patrol(game.east.step,game.east.pursuits,sea._ship)
	if kind.is_empty():return
	sea.dialogue_paused=true
	_autosave()
	_pursuit_scene(kind,false)


func _field_interlude(kind:String)->void:
	sea.dialogue_paused=true
	_autosave()
	var panel:=preload("res://east_stage.gd").new()
	var scene:=Opening.East.Fieldwork.story(kind)
	scene.alias={"浦野新八郎" if game.captain_id=="urano" else "李光缙":_captain_display_name()}
	panel.hd_sea.flotilla.bind_game(game)
	panel.setup(scene)
	_east_page=panel
	_body.add_child(panel)
	_register_display_art(panel)
	_add_mask(panel.backdrop,true)
	_add_mask(panel.face,true)
	panel.finished.connect(func(answer:int):
		_body.remove_child(panel)
		panel.queue_free()
		_east_page=null
		if not game.east.field.finish(game,kind,answer):push_error("Invalid fieldwork "+kind)
		sea.dialogue_paused=false
		_refresh_sailing_status()
		_autosave()
	,CONNECT_ONE_SHOT)


func _pursuit_scene(kind:String,returning:bool)->void:
	var panel:=preload("res://east_stage.gd").new()
	var scene:=Opening.East.Pursuit.scene(kind,returning,game.east.pursuits)
	scene.alias={"浦野新八郎":_captain_display_name()}
	panel.hd_sea.flotilla.bind_game(game)
	panel.setup(scene)
	_east_page=panel
	_body.add_child(panel)
	_register_display_art(panel)
	_add_mask(panel.backdrop,true)
	_add_mask(panel.face,true)
	panel.finished.connect(func(_choice:int):
		_body.remove_child(panel)
		panel.queue_free()
		if returning:
			_east_page=null
			if not game.east.settle_pursuit(game,kind):push_error("Duplicate pursuit "+kind)
			sea.dialogue_paused=false
			_refresh_sailing_status()
			_autosave()
			return
		var battle=preload("res://east_conflict.gd").new()
		battle.setup(game,kind)
		_east_page=battle
		music.set_context(page,game,true)
		battle.chart_ready.connect(_add_mask)
		battle.chart_ready.connect(md_ui.east_battle_ready)
		_body.add_child(battle)
		battle.finished.connect(func():
			game.notes.battle({"enemy_hulls":battle.final_enemy_hulls()})
			_body.remove_child(battle)
			battle.queue_free()
			music.set_context(page,game)
			_pursuit_scene(kind,true)
		,CONNECT_ONE_SHOT)
	,CONNECT_ONE_SHOT)

func _report_sea_sightings(found: Array[Dictionary]) -> void:
	if found.is_empty(): return
	var names := PackedStringArray()
	var gain := 0
	for site: Dictionary in found:
		names.append(site.name)
		gain += int(site.fame)
	if not _has_gameplay_modal():
		var pad:=get_node_or_null("VoyageGamepad")
		if pad!=null:pad.release_report_input()
		# A routine discovery does not dispatch the danger/illness alarm.
		var message := "提督，发现了%s！" % "、".join(names)
		if gain > 0: message += "冒险声望提高了 %d 点。" % gain
		if md_ui.enabled:
			SeaReport.show_at_sea(self, "SightingReport", message, _close_port_popup, false)
		else:
			var body := _open_ledger("瞭望员", "SightingReport", Vector2(400, 0))
			sea.dialogue_paused=true
			_ledger_text(body, message, 18)
			_menu_button(body, "继续", _acknowledge_sighting).grab_focus()
	else:
		_queue_sightings(found)
	_store_checkpoint(true)


# Both B and C acknowledge a JP lookout message with 07. Clicking the
# classic Continue arrow already plays 07 via SeaReport.advance.
func _acknowledge_sighting() -> void:
	if not is_instance_valid(_port_popup) or _port_popup.name != &"SightingReport":
		return
	music.menu_chime("ui_confirm")
	_close_port_popup()


func _queue_sightings(found: Array[Dictionary]) -> void:
	var pending: Array[Dictionary] = []
	if sea.has_meta("pending_sightings"): pending = sea.get_meta("pending_sightings")
	pending.append_array(found)
	sea.set_meta("pending_sightings", pending)


func _take_sightings() -> Array[Dictionary]:
	var pending: Array[Dictionary] = []
	if sea.has_meta("pending_sightings"):
		pending = sea.get_meta("pending_sightings")
		sea.remove_meta("pending_sightings")
	return pending


func _at_anchor(ticks: int) -> void:
	if not is_instance_valid(sea) or sea.dialogue_paused:return
	var before := game._sea_days*48 + game.seville_tick
	game.pass_sea_ticks(ticks, Vector2i(sea._ship.floor()))
	_advance_sea_fleets(game._sea_days*48 + game.seville_tick - before)
	var found := _take_sightings()
	if not game.sailing_weather.storm and not game.voyage_lost:
		var reach := game.sea_lookout_reach()
		var intuition := game.sea_lookout_intuition()
		var roll := posmod(hash(Vector3i(game._bank_elapsed_days, game.seville_tick, game.sailing_weather.seed)), 200)
		found.append_array(game.discoveries.scan(sea._ship, reach, intuition, roll))
	if not game.voyage_lost: _report_sea_sightings(found)
	if not game.sea_health.notice.is_empty() and not game.voyage_lost and not _has_gameplay_modal() and not game.sea_event_active:
		var warning := game.sea_health.notice
		game.sea_health.notice = ""
		if md_ui.enabled:
			var health_report := _open_ledger("航海报告", "SeaHealthReport", Vector2(420, 0))
			_ledger_text(health_report, warning, 18)
			_menu_button(health_report, "继续", _close_port_popup).grab_focus()
		else:
			_message(warning)
		_autosave()
	if not game.payroll_notice.is_empty() and not _has_gameplay_modal() and not game.sea_event_active:
		md_ui.refresh()
		var report := game.payroll_notice
		game.payroll_notice = ""
		if md_ui.enabled:
			var body := _open_ledger("薪金", "MonthlyPay", Vector2(420, 0))
			_ledger_text(body, report, 18)
			_menu_button(body,"继续",_close_port_popup).grab_focus()
		else:
			_message(report)
		_autosave()
	_after_sea_time()

func _advance_sea_fleets(ticks:int) -> void:
	if ticks > 0:
		var end := game._sea_days * 48 + game.seville_tick
		var wind := (game.sailing_weather.direction << 3) | game.sailing_weather.strength
		sea.advance_fleet_clock(game.fleet_contacts,end-ticks,ticks,wind)
		if sea.mission_fleet_id in [15,60] and not game.finale.is_sea_scene():
			game.finale.pursuit_ticks = mini(1000000, game.finale.pursuit_ticks + ticks)
			sea._update_dock()
		if sea.defense_wave >= 0 and not game.massawa.is_sea_scene():
			game.massawa.defense_ticks += ticks
			sea._update_dock()
		sea._update_fleet_button()
		sea.queue_redraw()
	if game.captain_id != "catalina" or game.campaign.stage != game.Catalina.PEROT_FIGHT:return
	game.campaign.pursue(sea._ship,ticks)
	sea.mission_fleet_position = game.campaign.target
	sea._update_dock()
	sea.queue_redraw()

func _after_sea_time(observe_weather := true) -> void:
	sea.sync_canals()
	if observe_weather:
		game.update_sailing_weather(sea._ship)
	if game.voyage_lost:
		_render()
		_autosave()
	else:
		if game.storm_impact_notice and not _has_gameplay_modal() and not game.sea_event_active:
			game.storm_impact_notice = false
			var message := "提督，浪打上甲板了！船身只剩 %d 点耐久。" % game._flagship_hull()
			if md_ui.enabled:
				SeaReport.show_at_sea(self, "StormHit", message, _close_port_popup, true)
			else:
				var body := _open_ledger("暴风雨", "StormHit", Vector2(420, 0))
				sea.dialogue_paused = true
				_ledger_text(body, message, 18)
				_add_storm_oil_button(body)
				_menu_button(body, "继续", _close_port_popup).grab_focus()
			_autosave()
		_refresh_sailing_status()
		if not sea.dialogue_paused and not _has_gameplay_modal() and game.can_contact_fleets() and sea.story_contact_due():
			_begin_defense_encounter()
			return
		if (not game.campaign.scene.is_empty() or not game.ali.scene.is_empty() or not game.otto.scene.is_empty()) and not sea.dialogue_paused:
			var position := sea.ship_state()
			_render()
			sea.restore_ship(position)
			_autosave()
			return
		if (game.sea_event_active or not game.pending_forecast.is_empty()) and not sea.dialogue_paused:
			_sync_sea_event()
			_autosave()


func _add_storm_oil_button(body: VBoxContainer) -> void:
	var bottles := game.inventory.count(Opening.Outfitter.STORM_OIL)
	if game.sailing_weather.storm and bottles > 0:
		_menu_button(body, "使用圣香油（余 %d 瓶）" % bottles, _use_oil_in_storm).name = "CalmStorm"


func _use_oil_in_storm() -> void:
	if not is_instance_valid(_port_popup) or _port_popup.name not in [&"StormHit", &"StormWarning"] or not is_instance_valid(sea):return
	if not game.sailing_weather.storm or not game.use_sea_consumable(Opening.Outfitter.STORM_OIL,sea._ship):return
	_close_port_popup()
	_refresh_sailing_status()
	_save_receipt(game.weather_notice)


func _open_shore() -> void:
	if not is_instance_valid(sea) or sea.dialogue_paused: return
	var helm := sea
	helm.dialogue_paused = true
	var shore := preload("res://shore_exploration.gd").new()
	shore.name = "ShoreCamp"
	helm.add_child(shore)
	var position := helm.ship_state()
	shore.open(game,Vector2(position.x,position.y),md_ui.enabled,self)
	shore.searched.connect(_autosave)
	shore.closed.connect(func():
		helm.dialogue_paused = false
		helm.hold_storm_chart = false
		helm.sync_weather_chart()
		helm.remove_child(shore)
		shore.queue_free()
	)
	shore.waited.connect(func(ticks: int):
		var before := game._sea_days*48 + game.seville_tick
		game.pass_sea_ticks(ticks, Vector2i(sea._ship.floor()))
		var storm_before := game.sailing_weather.storm
		game.update_sailing_weather(helm.ship_position())
		if storm_before and not game.sailing_weather.storm:
			shore.storm_over()
		elif storm_before and game.sailing_weather.storm and not game.sailing_weather.storm_pending and not game._storm_announced:
			game._storm_announced = true
			shore.storm_over(false)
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
	if game.notes.destination_site==site_id:game.notes.destination_site=-1
	_show_village()
	_autosave()


@warning_ignore("integer_division")
const ExpeditionPlates = preload("res://expedition_plates.gd")

func _finding_picture(site: int) -> Texture2D:
	# prefer the redrawn 128x128 plate, then the per-id original icon, then the
	# packed atlas, so an older checkout still renders
	var painted := "res://art/discovery_art/%d.png" % site
	if not md_ui.enabled and ResourceLoader.exists(painted):
		return load(painted) as Texture2D
	var path := "res://art/discoveries/%d.png" % site
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	if game.discoveries.Expedition.VILLAGE_ROWS.has(site):
		return ExpeditionPlates.icon(site)
	var row := site - game.discoveries.FIRST_VILLAGE_ID
	var picture := AtlasTexture.new()
	picture.atlas = FINDING_ICONS
	picture.region = Rect2i(row%10*32,row/10*32,32,32)
	return picture


const FINDING_KINDS := ["宝物","当地居民","珍兽","植物","遗迹","怪物","自然奇观","当地居民"]
# JP MD $097F48, 98 description pointers indexed by village ID - 130.
const FINDING_NOTES := {
	130:"史前的巨石遗迹。环形排列的石柱上横架着巨石。\n有人推测这里曾是古代的天文台。",
	131:"刻有古埃及文字的黑色石碑。\n碑文分别用圣书体、世俗体和希腊文写成。",
	132:"古埃及胡夫王的陵墓。底边长约二百三十米，高约一百五十米。\n四面恰好朝向东、西、南、北。",
	133:"体长可达六米的大型爬行动物，性情凶猛。\n全身披着坚硬的鳞甲，以强有力的大嘴捕猎。",
	134:"古代库施王国留下的金字塔。\n塔基虽小，斜面却很陡，塔尖显得格外锐利。",
	135:"青尼罗河源头附近的大瀑布，落差约四十米。",
	136:"居住在尼罗河沿岸，酷爱摔跤。\n比试前，选手们会用金合欢木灰涂遍全身。",
	137:"黑褐色的怪鸟，双翼像蝙蝠，展开足有两米多宽。\n长长的喙里竟生着一排利齿。",
	138:"相传这里是尼罗河的源头。\n奔涌入湖的水流形成了巨大的瀑布。",
	139:"石碑以拉丁语、葡萄牙语和阿拉伯语刻下碑文。\n迪奥戈·康发现刚果河时，立下了这座石柱。",
	140:"当地人奉天狼星为神明，\n还讲述了许多关于星辰的奇妙神话。",
	141:"生活在广阔草原上的居民，英勇而自豪。",
	142:"中等大小的动物，背上覆有坚硬的甲壳。\n遇到袭击时会蜷起身体保护自己。",
	143:"相传泰莱湖中仍有巨兽出没。\n身长四五米，躯干粗壮，颈长，以草木为食。",
	144:"当地人身高约一米三，在热带雨林中狩猎、采集野果为生。",
	145:"以狩猎为生，擅长使用弓箭。\n交谈时有些发音听起来像鸟鸣。",
	146:"迪亚士在好望角立下的石柱。\n它见证了航海者绕过非洲南端的壮举。",
	147:"居住在非洲南部的居民。\n身材不高，体态丰腴，很乐意与人交往。",
	148:"面孔酷似人的猿猴，脸颊鲜红，颏下留着长须。\n臀部呈紫色，尾巴很短。",
	149:"怪鸟，足有鸭子的两倍大，脑袋像戴着兜帽。\n既不会飞，也不会游泳，走起路来摇摇摆摆。",
	150:"尾巴强健，能在瞬间伸出长舌捕捉昆虫。\n有时身上的颜色会变得与周围环境相近。",
	151:"古埃及人用这种草造纸。\n把茎的纤维纵横交叠，压紧晾干，就能书写。",
	152:"沙漠里偶尔会涌出这种黑水。\n又稠又臭，一碰到火就蹿起火苗。",
	153:"印度河流域的古城遗址。\n城建在山丘上，街区整齐，丘顶立着佛塔。",
	154:"毒性极强的蛇。遇敌时高昂起头，\n颈部向两侧张开，宛如一把扇子。",
	155:"散居在东南亚各地，保留着古老的习俗。\n人们用油脂调和黏土，在脸和手上画出对称花纹。",
	156:"暹罗王国修建了许多佛寺，塑过无数佛像。\n这尊佛首便是其中之一。",
	157:"鸟喙硕大，顶上隆起一块。威吓时发出喷气般的响声。\n体长可达一米半，容易与人亲近。",
	158:"高棉人于十二世纪建造的寺院，名字意为都城之寺。\n东西八百二十米，南北一千零四十米，三重回廊环抱殿堂。",
	159:"传说中长着少女面容的鸟。\n歌声美妙，听过的人连自己的名字都会忘记。",
	160:"据说它冬天是虫，夏天却发芽成草。\n难道草结出的种子又会变成虫？真叫人费解。",
	161:"古老的农耕聚落遗址。\n坚实的田埂分隔着大片水田，附近还有架空的粮仓。",
	162:"传说这里的恶鬼会抓走淘气的孩子。\n每逢祭典，村里的男子便扮成恶鬼，吓唬孩童。",
	163:"武则天的陵墓，依山而建，山围约四十公里。\n相传她生前的珍宝也都随葬于此。",
	164:"为防御北方游牧部族而筑的城墙，历代君王不断增修。\n据说绵延两千四百公里。",
	165:"身上长满硬刺，遇敌便蜷成一团保护自己。",
	166:"深山中的大熊，皮毛黑白相间。\n模样亲切，最爱吃竹子。",
	167:"大型鸽子，双翅泛着深蓝色的光泽，常有数百万只结群。\n数量如此庞大，想来绝不会灭绝吧。",
	168:"北美洲一带的原住民，擅长用弓箭狩猎野牛。\n他们常用羽毛装饰衣裳。",
	169:"由翡翠碎片镶嵌而成的面具。\n空洞的双眼令人不寒而栗。",
	170:"穆伊斯卡人的圣湖。新王即位时，\n人们会把黄金和祖母绿等贡品投入湖中。",
	171:"高约两米的多肉植物，浑身长满尖刺。\n剖开可见粉红色的肉质，饱含水分。",
	172:"身长约两米的大蜥蜴，通体细鳞，背上竖着一列长刺。\n外貌凶悍，性情却很温顺。",
	173:"两片叶瓣的边缘生着尖刺，昆虫一触碰，叶瓣便迅速合拢。\n直到猎物消化完毕，叶子才重新张开。",
	174:"瀑布宽约一公里，落差约五十米。\n古人想象中的世界尽头，或许就是这般景象。",
	175:"睡莲科植物，圆叶直径可达两米以上，足以托起一个孩子。\n花朵硕大，芳香宜人。",
	176:"身长超过四米的巨蛇，常在水边出没。\n它缠住前来饮水的鹿和野猪，待猎物窒息后整只吞下。",
	177:"亚马孙河每年特定时节都会出现逆流。\n当地人说，巨浪如风暴般冲来，席卷两岸。",
	178:"一种浑身带刺、外形奇特的龟。\n头大而呈菱形，甲壳上布满高低不平的突起。",
	179:"筏上搭一间小屋，再张起方帆，就成了船。\n当地商人驾着它与邻近部族交易。",
	180:"小巧的球状多肉植物。当地人在祭祀时用它引发幻觉，\n相信这样就能与神灵交谈。",
	181:"体型硕大的毒蜘蛛，浑身覆着硬毛，\n以小兽和小鸟为食。",
	182:"相传亚马孙河上游有个全由女子组成的部族。\n她们精于弓术，每年都会从别的部族掳来男子。",
	183:"金黄色的小蛙，四肢细长，皮肤有毒。\n当地人说它守护着附近的黄金乡。",
	184:"体长约半米，长着硕大艳丽的喙。主要吃果实。\n叫声能传到一公里外，双喙相击时更是清脆响亮。",
	185:"怪兽形状的陶偶，头大得出奇，嘴里露出两颗长牙。",
	186:"身长六米的巨兽，毛厚而行动迟缓，能直立行走。\n它以树枝树叶为食，四肢的钩爪却极其锋利。",
	187:"全长两米多，蓬松的尾巴就占去一半。\n没有牙齿，靠长舌舔食蚂蚁，前爪十分有力。",
	188:"约二十年前，葡萄牙航海家莱昂·法雷尔发现的鸟。\n体型如鹅，不能飞，却很会游泳，常成群出没。",
	189:"双翼展开约三十厘米。\n用尖牙划破猎物的皮肤，再慢慢舔食流出的鲜血。",
	190:"相传神明就住在这片湖中。",
	191:"安第斯山中部的金字塔形神殿，高逾百米。\n循正面的阶梯可以一直登上顶殿。",
	192:"用象牙精雕而成的神像，只有上半身。\n由此看来，这一带的雕刻技艺相当高超。",
	193:"直径约两米的石球，圆得无可挑剔。\n可人们究竟拿它做什么呢？",
	194:"壁画上的身影像是战士，也可能是正在狩猎的神明。",
	195:"记载玛雅人世代相传的神话与传说的古抄本。",
	196:"雕工精细的水晶头骨。\n据说是为了安抚献祭者的亡灵而制成的。",
	197:"在特诺奇蒂特兰出土的石雕头像。",
	198:"圆盘形石碑，刻着太阳和四个时代的图案。\n阿兹特克人眼中的宇宙就这样留在了石头上。",
	199:"体长约八十厘米，黑底黄斑，鳞片细如颗粒。\n下颌生有毒腺，靠毒液捕猎。",
	200:"大群野牛遍布平原。当地人吃它的肉，也用牛皮做各种器物。\n如此庞大的兽群，想必不会消失吧。",
	201:"约三十厘米长的松鼠，住在草原地下迷宫般的洞穴里。\n不时探出头来直立张望，十分可爱。",
	202:"宏伟的佛教建筑，四边各长约一百二十米。\n台基共九层，处处布满精美的雕刻。",
	203:"栖息在森林中的大蛇，下颌有力。\n它用粗壮的身躯将猎物缠至窒息，再整个吞下。",
	204:"远海孤岛上的巨蜥，相貌凶猛。\n看似行动迟缓，长尾横扫过来的力道却不容小觑。",
	205:"居住在丛林深处的居民。\n听当地人说，部族间常有纷争。",
	206:"体长约七十厘米。遇敌便直立起来，张开颈间的薄膜威吓。\n接着就用两条后腿飞快地逃走了。",
	207:"当地流传着一个传说，大陆的中央耸立着一块红色巨岩。",
	208:"体长约八十厘米，栖息在荒野，喜食腐肉。\n夜间活动，白天躲在岩洞或朽木中。",
	209:"生活在桉树林里，几乎从不下树，专吃桉叶。\n幼兽还会吃母兽的排泄物。",
	210:"身体圆得像蛋，细长的喙旁生着硬毛。\n多在夜间活动，叫声像尖厉的哨音。",
	211:"头顶金黄，喉间深绿，尾羽华美。\n传说它没有脚，自出生起便不停地飞向太阳。",
	212:"从山体上直接开凿出来的巨大佛像。",
	213:"藤蔓状的食虫植物。\n叶子长得像带盖的小壶，能捕住昆虫，吸取养分。",
	214:"栖息在树上的细蛇，身长约一米。\n有时能从一棵树滑翔到另一棵树上。",
	215:"菲律宾群岛的居民，随身佩着长刀。\n听说当地的祭典别具一格。",
	216:"身高超过十二英尺的巨鸟。\n双翼退化，不能飞翔，强健的双腿却让它跑得飞快。",
	217:"格陵兰附近的海鸟，身高约六十厘米。\n身体肥硕，双翼短小，不能飞，是渔民喜爱的食物。",
	218:"黄绿色的光铺满夜空，宛如不断变幻的帷幕。\n景色美得不似人间，此时罗盘却全然失灵了。",
	219:"体长约十米的海兽，前半身像海豹，后半身像鱼。\n当地人说肉很鲜美，我们却不忍捕捉。",
	220:"住在极北之地，乘狗拉的雪橇出行。\n为了遮挡冰面反射的强光，人们会戴上木制眼镜。",
	221:"相传这里有一种巨象，浑身披着棕色长毛，\n还长着一对弯曲的长牙。",
	222:"身长约两米的猛兽，性情凶悍。\n两颗巨大的犬齿从上颌伸出，形似弯刀。",
	223:"太平洋小岛上的居民，待客热情。\n水手们说，造访时要看好随身的物件。",
	224:"深海中难得一见的美丽贝壳。\n当地的首领和祭司把它做成挂在颈间的坠饰。",
	225:"据说有种像老鼠的动物，能倒立着用鼻子走路。\n莫非讲故事的人喝多了椰子酒，眼花了？",
	226:"生活在陆地上的巨龟，背甲可长达一米半。\n皮肤皱如树皮，行动极其缓慢。",
	227:"石像高五至二十米，脸大耳长，身躯粗壮。\n岛上还有许多正在雕凿的石像，或许与祭祀有关。",
}


func _show_village(message := "", show_record := false) -> void:
	if is_instance_valid(_village_panel):
		sea.remove_child(_village_panel)
		_village_panel.queue_free()
	sea.dialogue_paused = true
	_village_panel = PanelContainer.new()
	sea.add_child(_village_panel)
	_village_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_village_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_village_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var choices := VBoxContainer.new()
	_village_panel.add_child(choices)
	var village := game.discoveries.village_data(game.discoveries.village_id)
	_label(choices, "发现物" if show_record and md_ui.enabled else str(village.get("name", "村落")), 24, InteriorTheme.COL_CRIMSON)
	if game.raid_food>0:
		if not message.is_empty():_label(choices,message,18)
		_label(choices,"待装粮食　%d 桶"%game.raid_food,18)
		if md_ui.enabled:
			var focus: Button
			for ship_index: int in game.cargo_ships():
				var capacity := mini(game.raid_food,game.ship_hold_space(ship_index))
				if capacity < 1: continue
				var vessel_name: String = game.ship_name if ship_index == 0 else game.fleet_prizes[ship_index-1].name
				var load_button := _button(choices,"%s　可装 %d 桶" % [vessel_name,capacity],md_ui.raid_amount.bind(ship_index))
				if not focus: focus = load_button
			var discard := _button(choices,"放弃剩余粮食",func():
				_village_choice("要放弃剩余的 %d 桶粮食吗？" % game.raid_food, _discard_raid_food)
			)
			(focus if focus else discard).grab_focus()
			return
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
	if md_ui.enabled and message.is_empty() and not show_record:
		_village_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		_village_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_village_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
		_village_panel.offset_right = -20
		_village_panel.offset_left = -20
		var sail := _button(choices,"出航",_village_choice.bind("要出航吗？",_leave_village))
		sail.grab_focus()
		_button(choices,"探索宝物",_explore_village)
		_button(choices,"款待",_village_choice.bind("要拿出两桶粮食款待村民吗？",_entertain_village))
		_button(choices,"掠夺粮食",_confirm_village_raid)
		var wait_button := _button(choices,"待机",_wait_in_village)
		sail.focus_neighbor_top = sail.get_path_to(wait_button)
		wait_button.focus_neighbor_bottom = wait_button.get_path_to(sail)
		return
	if game.discoveries.has_finding(site):
		var row := HBoxContainer.new()
		choices.add_child(row)
		var image := TextureRect.new()
		image.name = "FindingPicture"
		image.texture = _finding_picture(site)
		if md_ui.enabled:
			image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.custom_minimum_size = Vector2(64,64)
		image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.add_child(image)
		var record: Dictionary = game.discoveries.village_data(site)
		if md_ui.enabled:
			var legend := VBoxContainer.new()
			row.add_child(legend)
			_label(legend, record.finding, 22)
			_label(legend, ExpeditionPlates.TITLES.get(site,FINDING_KINDS[int(record.kind)]), 17)
		else:
			_label(row, record.finding, 22)
		var name_ja := str(record.get("name_ja", ""))
		if not md_ui.enabled and not name_ja.is_empty():
			_label(row, name_ja, 16)
	if not message.is_empty(): _label(choices, message, 18)
	var finding_note := _finding_note(site)
	if not finding_note.is_empty():
		var detail := _label(choices, finding_note, 16)
		detail.custom_minimum_size.x = minf(324.0, size.x * 0.62)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if md_ui.enabled:
		_button(choices,"继续",_show_village).grab_focus()
		return
	_button(choices, "探索", _explore_village)
	_button(choices, "款待村民 · 2 桶粮食", _entertain_village).disabled = not game.cargo_ships().any(func(index):return game.ship_supply(index,"food")>=20)
	_button(choices,"掠夺粮食",_confirm_village_raid)
	_button(choices,"等待",_wait_in_village)
	_button(choices, "返回船上", _leave_village)


func _finding_note(site: int) -> String:
	return str(FINDING_NOTES.get(site, game.discoveries.village_data(site).get("summary", "")))


func _village_choice(prompt: String, agree: Callable) -> void:
	_clear(_village_panel)
	var actions := VBoxContainer.new()
	_village_panel.add_child(actions)
	_label(actions,prompt,18)
	if md_ui.enabled:
		md_ui.binary(actions, "是", agree, "否", _show_village)
		return
	_button(actions,"是",agree).grab_focus()
	_button(actions,"否",_show_village)


func _village_reply(message: String, next: Callable) -> void:
	_clear(_village_panel)
	var actions := VBoxContainer.new()
	_village_panel.add_child(actions)
	_label(actions,message,18)
	_button(actions,"继续",next).grab_focus()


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
	if md_ui.enabled:
		if result.status == "found":
			var site: Dictionary = game.discoveries.village_data(game.discoveries.village_id)
			var kind: String = ExpeditionPlates.TITLES.get(int(site.id),FINDING_KINDS[int(site.kind)])
			var note := "发现了%s！" % kind
			if result.crew_lost > 0:
				if int(site.kind) == 5:
					note = "遭到怪物袭击，有 %d 名水手伤亡。" % result.crew_lost
				else:
					note += "\n有 %d 名水手决定留在当地。" % result.crew_lost
			_village_reply(note,_show_village.bind("",true))
		else:
			_village_reply(message,_show_village)
	else:
		_show_village(message)
	_autosave()


func _entertain_village() -> void:
	if not game.entertain_village():
		if md_ui.enabled: _village_reply("船上没有足够的粮食。",_show_village)
		return
	_refresh_sailing_status()
	if md_ui.enabled:
		var ledger=game.discoveries
		var message:="村民收下了两桶粮食。友好度 %d。" % ledger.hospitality
		if not ledger.finding_known(ledger.village_id) and game.sailors>0:
			var site=ledger.village_data(ledger.village_id)
			if ledger.can_find(game.captain_attribute(7),game.captain_attribute(3),ledger.hospitality,int(site.importance)):
				message+="村民愿意带路了。"
			else:
				message+="村民还不肯带路。"
		_village_reply(message, _show_village)
	else:
		_show_village("村民接受了款待。")
	_autosave()


func _controller_raid() -> void:
	var result := game.raid_village()
	if result.is_empty():
		_show_village()
		return
	var note := "夺得了 %d 桶粮食。" % result.food
	if result.lost > 0: note += " 村民反击，损失了 %d 名水手。" % result.lost
	_refresh_sailing_status()
	_show_village(note)
	_autosave()


func _discard_raid_food() -> void:
	game.raid_food = 0
	_show_village()
	_autosave()


func _raid_load(index: int, amount: int) -> void:
	if not game.load_raid_food(index,amount): return
	_refresh_sailing_status()
	_autosave()
	var note := "已装入 %d 桶粮食。" % amount
	if game.raid_food > 0: _show_village(note)
	else: _village_reply(note,_show_village)


func _confirm_village_raid() -> void:
	if md_ui.enabled:
		_village_choice("要从村民手里抢夺粮食吗？",_controller_raid)
		return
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
	var bulletin := _label(choices,"",16)
	bulletin.visible = false
	var timer:=Timer.new()
	var stop := _button(choices,"停止等待",Callable())
	stop.grab_focus()
	stop.pressed.connect(func():
		if timer.paused:
			timer.paused = false
			bulletin.hide()
			stop.text = "停止等待"
			return
		timer.stop()
		_show_village()
		_autosave()
	)
	choices.add_child(timer)
	timer.wait_time=Sea.HALF_HOUR_SECONDS
	timer.timeout.connect(func():
		if sea._application_suspended:return
		var before:int=game._sea_days*48+game.seville_tick
		game.pass_sea_ticks(1, Vector2i(sea._ship.floor()))
		var was_storm := game.sailing_weather.storm
		game.update_sailing_weather(sea.ship_position())
		var notice := ""
		if not was_storm and game.sailing_weather.storm:
			notice = "提督，天色不对，恐怕要起暴风雨了。"
		elif was_storm and not game.sailing_weather.storm:
			notice = "提督，总算熬过去了。"
		elif was_storm and not game._storm_announced and game.seville_tick % 8 == 0:
			game._storm_announced = true
			notice = "暴风雨来了！幸好我们已经上岸了。"
		if not notice.is_empty() and md_ui.enabled:
			timer.paused = true
			bulletin.text = notice
			bulletin.show()
			stop.text = "继续"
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
	if _has_gameplay_modal(): return
	_sync_sea_event()
	_autosave()


func _storm_warning() -> void:
	if _has_gameplay_modal(): return
	var report: String = game.weather_notice if game.weather_notice.contains("前兆") else "瞭望员　云势不对，这是暴风雨的前兆。"
	var acknowledge := func():
		game.pending_forecast = ""
		_close_port_popup()
		_refresh_sailing_status()
		_autosave()
	if md_ui.enabled:
		var line := report.substr(report.find("　") + 1)
		SeaReport.show_at_sea(self, "StormWarning", line, acknowledge, true)
	else:
		var body := _open_ledger("暴风雨前兆", "StormWarning", Vector2(420, 0))
		sea.dialogue_paused = true
		_ledger_text(body, report, 18)
		_add_storm_oil_button(body)
		_menu_button(body, "继续", acknowledge).grab_focus()
	_popup_back = acknowledge


func _sync_sea_event() -> void:
	if game.pending_forecast == "warning" and not game.sea_event_active:
		if is_instance_valid(_sea_dialogue):
			_remove_interior()
			_sea_dialogue = null
		_storm_warning()
		return
	var reporter: Dictionary = {}
	if not game.pending_forecast.is_empty() and game.pending_forecast != "warning":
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
	sea.sync_weather_chart()
	music.sea_weather_changed(game)
	sea.set_regular_fleet_day(game._sea_days, game.can_contact_fleets())
	if is_instance_valid(hud):
		hud.btn_dock.tooltip_text = sea._dock_button.text
		hud.btn_dock.text = ("交涉" if sea.mission_fleet_id == 15 else "接战") if sea.can_engage() else "靠港"
	var wind := game.sailing_weather
	var directions := Opening.SailingWeather.DIRECTIONS
	var heading := Opening.SailingWeather.heading(sea._heading)
	_wind_rose.set_wind(-PI / 2.0 + wind.direction * PI / 4.0, wind.period >= 0 and wind.strength > 0)
	var wind_text := "无风"
	if wind.period >= 0 and wind.strength > 0:
		wind_text = "吹向%s %d级" % [directions[wind.direction], wind.strength]
	var text := "航海 %d 天　%s" % [_voyage_day(), game.calendar_text()]
	text += "\n%s　航向%s　%d节" % [wind_text, directions[heading], sea.current_knots()]
	text += "\n水 %s　粮 %s　水手 %d" % [game.stock_text("water", Opening.ALL_SHIPS),
			game.stock_text("food", Opening.ALL_SHIPS), game._fleet_crew_count()]
	if wind.storm: text += "　暴风雨"
	if not game.weather_notice.is_empty(): text += "\n" + game.weather_notice
	if game.sea_health.rats: text += "　鼠患"
	if game.sea_health.scurvy: text += "　坏血病"
	if game.low_crew_morale(): text += "　士气低落"
	if not game.sea_item_notice.is_empty(): text += "\n" + game.sea_item_notice
	if game.finale.stage == Opening.Finale.SEEK_ALLIES:
		text += "\n在港外与西班牙舰队交涉。"
	elif game.finale.stage == Opening.Finale.SEEK_MARTINEZ:
		text += "\n马丁内斯的舰队在亚马孙河上游。"
	if game.massawa.stage == Opening.Massawa.BATTLE and not game.massawa.is_sea_scene():
		text += "\n向马萨瓦东南、亚丁外海航行，接近奥斯曼舰队可接战。"
	var supply := game.supply_notice
	if not supply.is_empty():
		text += "\n" + supply
	if _sailing_status.text != text:
		_sailing_status.text = text
		_sailing_status.reset_size()
		if _sailing_status.visible:
			sea._hint.position.y = _sailing_status.position.y + _sailing_status.size.y + 4


func _voyage_day() -> int:
	return maxi(1, game._sea_days - game._departure_day + 1)


func _story_deployment() -> Dictionary:
	var target:Vector2=sea.defense_target()
	# A resumed story may be mounted before the sea layer has its mission.
	if not target.is_finite():return {}
	var delta:=Vector2i(sea.ship_position().floor())-Vector2i(target.floor())
	return {"relative_cell":delta,"player_course":Opening.SailingWeather.heading(sea._heading)}


func _begin_defense_encounter() -> void:
	if not is_instance_valid(sea) or not sea.can_engage() or not game.is_at_sea(): return
	if game.sea_event_active or game.discoveries.village_id >= 0: return
	music.play_sfx("sea_alert")
	if game.captain_id == "catalina" and sea.mission_fleet_id == 1000:
		var pos := sea.ship_state()
		if game.campaign.engage(game,Vector2(pos.x,pos.y),Opening.SailingWeather.heading(sea._heading)):
			_render()
			sea.restore_ship(pos)
			_autosave()
		return
	if game.captain_id == "otto" and sea.mission_fleet_id == 1001:
		var pos := sea.ship_state()
		if game.otto.engage(game, Vector2(pos.x, pos.y),Opening.SailingWeather.heading(sea._heading)):
			_render()
			sea.restore_ship(pos)
			_autosave()
		return
	if sea.mission_fleet_id < 0 and game.massawa.stage == Opening.Massawa.BATTLE:
		game.massawa.defense_group = maxi(0, sea.defense_positions().find(sea.defense_target()))
	var met := game.finale.encounter(sea.closest_mission_id()) if sea.mission_fleet_id >= 0 else game.massawa.encounter()
	if not met: return
	var position := sea.ship_state()
	_render()
	sea.restore_ship(position)
	_autosave()


func _begin_regular_encounter(id: String, defense:=false, confirmed:=false) -> void:
	if id.begins_with("merchant/") and not defense and not confirmed:
		_open_sea_commands("attack",id)
		return
	if not is_instance_valid(sea):
		return
	var position := sea.ship_state()
	if not game.contact_fleet(id, Vector2(position.x, position.y), Opening.SailingWeather.heading(sea._heading),sea._anchor_seconds/sea.HALF_HOUR_SECONDS,defense):
		return
	_render()
	sea.restore_ship(position)
	_autosave()


func _counter_agreement(panel: String, title: String, prompt: String, caption: String, action: String) -> void:
	var body := md_ui.counter_sheet(title, panel, 458)
	_ledger_text(body, prompt, 17)
	md_ui.binary(body, caption, _agree_at_counter.bind(action), "算了", _close_port_popup)


func _agree_at_counter(action: String) -> void:
	_close_port_popup()
	_act(action)


func _confirm_host_gift(action: String, label: String) -> void:
	if md_ui.enabled:
		_counter_agreement("HostGift", "赠送礼物", label + "？", "送出", action)
		return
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
	if md_ui.enabled:
		_counter_agreement("FortuneFee", title, "占卜一次要收 50 金币。要看看你的运势吗？", "请占卜", action)
		return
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


func _escort_departure() -> void:
	var body:=_open_ledger("福州码头　·　闽江口护航","EscortOrders",Vector2(480,0))
	_ledger_text(body,"李寓西　粮船都在栈桥边候着。今日若带他们出港，便要跟那伙假巡船交手。船和人手都齐了么？",18)
	_ledger_text(body,"旗舰　%s　　水手 %d 人　　火炮 %d 门" % [game.ship_name,game.campaign_flagship_profile().crew,game.campaign_flagship_profile().guns],16)
	var stay:=_menu_button(body,"留港整备",_close_port_popup)
	var go:=_menu_button(body,"出港护粮（海战）",func():
		if not game.east.begin_escort(game):return
		notice=""
		_close_port_popup()
		_render()
	)
	go.name="EscortSortie"
	_menu_button(body,"照常出航，暂缓护粮",func():
		_close_port_popup()
		_apply_action("sail","",8,0)
	).name="OrdinaryDeparture"
	stay.grab_focus()


func _asylum_page() -> void:
	var issuer := game.diplomacy.requested_asylum
	if issuer < 0: return
	var stage := game.diplomacy.asylum_stage
	var title := "随行航海士" if stage==2 else Opening.Letters.authority(issuer)
	var body: VBoxContainer = md_ui.counter_sheet(title, "AsylumOath", 534)
	_ledger_text(body,game.asylum_line(issuer),19)
	var actions := HBoxContainer.new()
	body.add_child(actions)
	var first: Button
	for action in game.actions():
		var action_id := str(action.id)
		if not action_id.begins_with("court_asylum_"): continue
		var button := _menu_button(actions,action.label,_asylum_answer.bind(action_id))
		button.name = action_id
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not (md_ui.enabled and stage in [1,3]): md_ui.Parchment.choice(button)
		if first == null: first = button
	if md_ui.enabled and stage in [1,3] and actions.get_child_count() == 2:
		md_ui.Gestures.new().mount(self, first, actions.get_node("court_asylum_cancel"))
	if first: first.grab_focus()
	_popup_back = _asylum_answer.bind("court_asylum_enter" if stage == 4 else "court_asylum_cancel")


func _asylum_answer(action: String) -> void:
	_close_port_popup()
	_act(action)


func _act(id: String, prize_name := "", inn_hour: int = 8, donation: int = 0, yard_payload := {}) -> void:
	if is_instance_valid(_inn_sleep_layer):
		return
	if id=="court_petition":
		_appeal_list()
		return
	if id.begins_with("court_asylum") and id not in ["court_asylum_enter","court_asylum_cancel"]:
		if game.act(id): _asylum_page()
		return
	if id=="sail" and game.east.can_escort(game) and "sail" in _action_ids():
		_escort_departure()
		return
	if id == "enter_supply_office" and _on_quay and game.can_name_harbor():
		_on_quay = false
		_render()
		_autosave()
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
	var before := game.balance
	var accepted := game.apply_shipyard_menu_action(id, payload)
	var receipt := game.consume_notice()
	var at_counter := md_ui.enabled and _interior.md_detail and is_instance_valid(md_ui.counter)
	var choosing := id == "regional_mode" or id.begins_with("fleet_yard_material_")
	if accepted:
		_save_receipt("" if at_counter and not choosing else receipt)
	elif not receipt.is_empty():
		_message(receipt, "warning")
	_shipyard_panel.populate(game.shipyard_menu_snapshot())
	_update_interior_status(_interior._lbl_room_title.text)
	if at_counter and not choosing:
		if receipt.is_empty() and not accepted:
			receipt = "船况或报价有变，请重新挑选。"
		md_ui.yard_receipt(receipt, before)


func _battle_command(id: String, chart, settle: String) -> void:
	if chart.presenting(): return
	if id == "fleet_finish":
		_act(settle)
		return
	chart.watch_turn()
	_apply_action(id, "", 8, 0, chart)


func _apply_action(id: String, prize_name: String, inn_hour: int, donation: int, chart = null) -> void:
	var ship_position := sea.ship_state() if is_instance_valid(sea) else {}
	var before := game.location
	var cash_before := game.balance
	var before_slot := _facility_slot()
	var before_pier := game.regional_id
	street_cell = _current_street_cell()
	if is_instance_valid(port_ui):
		_street_facing = port_ui.player_dir
	var departure := _campaign_save_state() if id in ["sail", "confirm_sail"] else {}
	var former:=""
	if id=="fleet_finish" and game.merchant_board.Showdown.underway(game.merchant_board):
		former=str(game.merchant_board.Showdown.mark(game.merchant_board).id)
	var departure_port := game.current_port_id() if id == "confirm_sail" else -1
	var initial_voyage := not game._departed
	if not game.act(id, inn_hour, donation, prize_name):
		if is_instance_valid(chart): chart._battle.turn_log.take()
		if is_instance_valid(port_ui) and not _town_facade_for_action(id).is_empty():
			port_ui.show_door_notice("这扇门暂时无法进入。")
		return
	if is_instance_valid(chart) and chart.play_turn(chart._battle.turn_log):
		await chart.turn_finished
	# JP $47930 checks rank 9 after the court action. In this edition
	# the receipt takes the place of the late-night street conversation.
	music.after_court_action(id, game)
	# JOAO 0082. Ring only on the transition that credits the purse.
	if id == "farewell_next" and game.farewell_page == Opening.FAREWELL_PAYMENT_PAGE:
		music.menu_opened(self, 6, "coin")
	if id=="worship_pray":
		_save_receipt("")
		if is_instance_valid(_interior):
			_interior.set_facility_quote(notice)
		var response:=_open_ledger("方丈" if game.eastern_temple() else ("清真寺司事" if game.current_port_id() in Opening.MOSQUE_PORTS else "神父"),"PrayerReceipt",Vector2(460,0))
		_ledger_text(response,notice,18)
		_ledger_back(response)
		return
	# The farewell replay ends at the front door. Leave by the normal action
	# so entry cost and street position are handled once, like a manual exit.
	if (id == "farewell_next" and game.farewell_page < 0 and game.location == "inn") \
			or (id == "take_ship" and game.location == "yard" and game._ship):
		game.act("back")
	if not game.door_denied_notice.is_empty():
		var denial := game.door_denied_notice
		game.door_denied_notice = ""
		game.consume_notice()
		if is_instance_valid(port_ui):
			port_ui.bind_live_state({"gold": game.balance})
			if not _offer_wait_at_door():port_ui.show_door_notice(denial)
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
	if id=="santa_return_shore":_step_onto_quay()
	notice = ""
	_render()
	if departure_port >= 0 and is_instance_valid(sea):
		sea.begin_departure(initial_voyage, departure_port, game.captain_id)
	# Issuing rations can cost the last helmsman. In that case _render()
	# mounted the shipwreck log instead of a chart.
	if is_instance_valid(sea):
		if before == "sea" and not ship_position.is_empty():
			sea.restore_ship(ship_position)
		elif game.is_at_sea():
			if before.trim_suffix("_room") in Opening.FOREIGN_TOWNS:
				sea.depart_from(before.trim_suffix("_room"), game.dock_cell)
			elif before == "regional_pier":
				sea.depart_from("pier_%d" % before_pier, game.dock_cell)
			elif before == "pier" and not game.dock_cell.is_empty():
				sea.depart_from("lisbon", game.dock_cell)
	if id == "recruit" and game.location == "church" and md_ui.enabled:
		md_ui.counter_allowed = false
		md_ui.refresh()
	_save_receipt("")
	if not former.is_empty() and game.merchant_board.absorbed(former):
		_president_farewell(former)
		return
	# In MD counter mode the notice strip lives behind the transaction list.
	# Keep the actual reply in the dialogue window until the next action.
	if (id.begins_with("court_") or id=="worship_donate") and md_ui.enabled and not notice.is_empty() and is_instance_valid(_interior) and _interior.view_mode==Interior.Mode.FACILITY:
		_show_counter_reply(id, notice)
	if md_ui.enabled and before_slot == 1 and game._at_tavern_counter() and is_instance_valid(_interior):
		_tavern_reply(id, cash_before)
	if md_ui.enabled and game._at_collector() and is_instance_valid(_interior):
		if id == "sign_collector" or id.begins_with("report_"):
			var response := "已签订独家报告契约。请说说您旅途中的发现。" if id == "sign_collector" and notice.is_empty() else notice
			_interior.set_facility_speaker("收藏家", response, null)


# The full ledger (including its notice strip) is hidden behind the MD menu.
# Always acknowledge a round in the dialogue that players can actually see.
func _tavern_reply(id: String, cash_before: int) -> void:
	var waitress := id.begins_with("host_") and id != "host_leave"
	var reply := notice
	if id == "host_visit" and reply.is_empty() and cash_before > game.balance:
		reply = "多谢您请的酒。来，说说海上的见闻吧。"
	elif id == "tavern_drinks" or (id.begins_with("tavern_quantity_") and game._tavern_service == "drinks"):
		reply = "每瓶 %d 枚金币。您要请大伙儿喝几瓶？" % Opening.TAVERN_BOTTLE_PRICE
	elif not (waitress or id.begins_with("tavern_") or id.begins_with("dismiss_sailor")):
		return
	if not reply.is_empty():
		if waitress:
			var who := str(game.local_host().get("name","女招待"))
			_interior.set_facility_speaker(who, reply, Portraits.for_person(who, game.captain_id, _portrait_region()), "server")
		else:
			_interior.set_facility_quote(reply)
	if cash_before != game.balance:
		md_ui.receipt_funds(cash_before)
	elif game._tavern_service == "drinks":
		md_ui.receipt_funds(-1, 1, true, Opening.TAVERN_BOTTLE_PRICE * game._tavern_quantity)


func _eastern_audience(enter: bool, reply := "") -> void:
	var issuer := game._court_issuer()
	if issuer not in [Opening.Court.MING, Opening.Court.JAPAN]: return
	var ming := issuer == Opening.Court.MING
	var speaker := "南京守备太监" if ming else "朝廷公家"
	var line := "不必多礼。你从海上来，沿海各卫可还安稳？" if ming else "我从京里来，正想听听海上的事。请讲。"
	if not enter or not game._court_can_enter(issuer):
		speaker = "宫门侍卫" if ming else "奉行所与力"
		line = game._court_status() if not game._court_can_enter(issuer) else ("公公在殿前，请进。" if ming else "请往堂上谒见。")
	_interior.set_facility_speaker(speaker, reply if reply != "" else line,
		Portraits.for_person(speaker, game.captain_id, _portrait_region()))


func _show_counter_reply(action: String, text: String) -> void:
	# Retain the guard for admission. An audience reply uses the ruler
	# of the court being visited, regardless of the player's nationality.
	var role := text.get_slice("　", 0)
	var nation := game._court_issuer()
	if action.begins_with("court_") and nation in [Opening.Court.MING, Opening.Court.JAPAN]:
		_eastern_audience(true, text)
	elif action.begins_with("court_") and nation in [0, 1, 2, 3, 4, 5] and role in ["君主", "他国君主"]:
		var speaker: String = {0: "葡萄牙国王", 2: "苏莱曼大帝", 3: "亨利八世"}.get(nation, role)
		var portrait := Portraits.for_person(speaker, game.captain_id, _portrait_region())
		var local_role:=""
		if game.current_port_id() in [8,33]:local_role="court_%02d"%game.current_port_id()
		_interior.set_facility_speaker(speaker, text.trim_prefix(role + "　"), portrait, local_role)
	else:
		_interior.set_facility_quote(text)


func _arrive(port: String) -> void:
	if port.begins_with("pier_"):
		var town: Variant = Opening.TOWN_IDS.find_key(port.trim_prefix("pier_").to_int())
		if town != null: port = str(town)
	if (port.begins_with("pier_") and game.dock_regional(port.trim_prefix("pier_").to_int())) or game.dock_foreign(port):
		if is_instance_valid(sea): game.remember_berth(sea.ship_position())
		_step_onto_quay()
		if game.location != "regional_pier": street_cell = game.facility_steps().get(3,street_cell)
		notice = "已靠泊" + game.title_text()
		_render()
		_deliver_gazette()
		_autosave()


func _dock() -> void:
	if game.dock_lisbon(md_ui.enabled):
		if is_instance_valid(sea): game.remember_berth(sea.ship_position())
		if md_ui.enabled and game.location == "pier" and game._story_quiet() and not game.offers_trade_lesson():
			game.act("back")
		if game.location in ["lisbon", "square"]: street_cell = game.facility_steps()[3]
		notice = "已靠泊里斯本"
		_render()
		_deliver_gazette()
		_autosave()


func _navigate(target: String) -> void:
	if target in ["title","select"]:RuleBook.begin()
	_after_east_receipt=""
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
	_sea_receipt = value if kind=="success" and is_instance_valid(sea) else ""
	if not _sea_receipt.is_empty():
		_receipt_day=game._bank_elapsed_days
		_receipt_remaining=3.5
	if is_instance_valid(_status):
		_status.text = value
		_status.visible = _notice_visible(value)
	if is_instance_valid(_interior) and _interior.view_mode == Interior.Mode.FACILITY:
		_interior.set_notice(value, kind)
		_update_interior_status(_interior._lbl_room_title.text)
	elif is_instance_valid(_interior):
		_interior.set_story_notice(value)


func _save(slot: String, background := false) -> bool:
	if game == null or page != "play":
		return false
	var saved := _slot_snapshot()
	if background and slot == "auto" and is_instance_valid(sea):
		return slots.sea_checkpoint(saved,sea.ship_state())
	return preload("res://captain_archive.gd").write(slots,slot,saved,sea.ship_state() if is_instance_valid(sea) else {})

func _slot_snapshot() -> Dictionary:
	var saved := _campaign_save_state()
	if is_instance_valid(_epilogue):saved["epilogue_seconds"]=fmod(_epilogue.seconds,108.0)
	if game.is_at_sea() and not _last_departure.is_empty():
		saved["departure_snapshot"] = _last_departure
	var position_cell := _current_street_cell()
	var cell_key := game.location + "_cell" if game.location in Opening.FOREIGN_TOWNS else "street_cell"
	saved[cell_key] = [position_cell.x, position_cell.y]
	if _on_quay and game.can_name_harbor(): saved["on_quay"] = true
	return saved


func _campaign_save_state() -> Dictionary:
	var saved := game.to_save()
	if not RuleBook.active.is_empty():saved["rule_book_v1"]=RuleBook.active.duplicate()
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
			if (value is float or value is int) and value >= 0 and value <= 100:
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
		if saved and is_instance_valid(_east_page):
			_after_east_receipt=receipt
		else:
			_message(receipt, "success" if saved else "warning")


func _autosave() -> bool:
	return _store_checkpoint(false)

func _store_checkpoint(background:bool) -> bool:
	if not _save("auto",background):
		_message("自动存档失败，请检查可用存储空间。")
		return false
	if is_instance_valid(sea):
		_last_sea_checkpoint = sea.ship_state()
		_last_sea_clock = game._sea_days*48+game.seville_tick
	return true


func _save_manual() -> void:
	_message("即时存档已保存" if _save("manual") else "即时存档失败，请检查可用存储空间。")


enum LoadOutcome { EMPTY, INVALID, OTHER_EDITION, LOADED }


func _load_captain_quick_save() -> void:
	_load_captain_record("manual")


func _load_captain_record(key: String) -> void:
	# Require successful decoding (including the sea state) before choosing
	# a bank. An intact JSON envelope can still contain an unusable campaign.
	var id: String = game.captain_id
	var recent := _try_load_slot(id + "-" + key, -1, id)
	if recent in [LoadOutcome.LOADED, LoadOutcome.OTHER_EDITION]: return
	# Pre-archive saves share a pair of files across captains. Inspect only
	# the current captain's records and never rewrite a file during recovery.
	var legacy := _try_load_slot(key, -1, id, recent == LoadOutcome.INVALID)
	if legacy in [LoadOutcome.LOADED, LoadOutcome.OTHER_EDITION]: return
	if recent == LoadOutcome.EMPTY and legacy == LoadOutcome.EMPTY:
		_message("本船长还没有即时存档。" if key == "manual" else "本船长还没有自动存档。")
	else:
		_message("存档无法读取，请尝试另一个存档。")


func _load_slot(slot: String, bank:=-1, only_captain: String = "") -> void:
	var outcome := _try_load_slot(slot, bank, only_captain)
	if outcome in [LoadOutcome.EMPTY, LoadOutcome.INVALID]:
		_message("存档无法读取，请尝试另一个存档。")


func _try_load_slot(slot: String, bank: int, only_captain: String, backup := false) -> LoadOutcome:
	var status := LoadOutcome.EMPTY
	var previous_pack := RuleBook.active
	for candidate in slots.candidates(slot):
		if only_captain != "" and not _captain_matches(candidate.game, only_captain): continue
		if bank >= 0 and candidate.bank != bank: continue
		status = LoadOutcome.INVALID
		if not slots.protect_before_use(slot,candidate.bank):
			_message("无法备份旧档，原文件已保留，请检查存储空间。")
			return LoadOutcome.OTHER_EDITION
		if not RuleBook.apply_values(candidate.game.get("rule_book_v1",{})):continue
		var next := Opening.new()
		if not next.restore(candidate.game):
			# Try the explicit chapter migration before declining a foreign edition.
			RuleBook.apply_values(previous_pack)
			if Opening.East.incompatible_story(candidate.game.get("captain_id"), candidate.game.get("east")):
				_message("此存档属于另一版剧情，请用对应版本继续。")
				return LoadOutcome.OTHER_EDITION
			continue
		var ship_state := {}
		if next.is_at_sea() and not next.voyage_lost and not next.has_reached_ending():
			var chart := Sea.new()
			chart.voyage_model = next
			ship_state = chart.decode_ship_state(candidate.sea)
			chart.free()
			if ship_state.is_empty():
				RuleBook.apply_values(previous_pack)
				continue
			if next.camp_cell != Opening.NO_CAMP and not next.shore_landing_allowed(Vector2i(ship_state.position.floor()), next.camp_cell):
				RuleBook.apply_values(previous_pack)
				continue
		street_cell = next.facility_steps()[3] if next.location in Opening.FOREIGN_TOWNS else Street.MANOR
		var cell_key := next.location + "_cell" if next.location in Opening.FOREIGN_TOWNS else "street_cell"
		_on_quay = next.can_name_harbor() and candidate.game.get("on_quay", false) == true
		var point: Variant = candidate.game.get(cell_key)
		if point is Array and point.size() == 2 and point[0] is float and point[1] is float:
			street_cell = Vector2i(int(point[0]), int(point[1]))
		_last_departure = {}
		var snapshot: Variant = candidate.game.get("departure_snapshot")
		if next.is_at_sea() and snapshot is Dictionary and _valid_departure(snapshot):
			_last_departure = snapshot
		_restore_campaign_settings(next, candidate.game)
		game = next
		var stored_notes:=game.notes.save() if game.notes.active() else {}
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
		# Rendering a restored counter is not a new visit or an extra trade.
		var original=preload("res://pilot_notes.gd").new()
		if original.read(stored_notes):game.notes=original
		slots.confirm_loaded(slot, int(candidate.bank))
		if backup:
			_message("个人档无法读取，已从同一船长的备用%s档恢复。" % ("即时" if slot == "manual" else "自动"))
		else:
			_message("已读取即时存档" if slot == "manual" or slot.ends_with("-manual") else "已继续上次航程")
		return LoadOutcome.LOADED
	return status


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
	_select_display((PixelDisplay.KINDS.find(display_style) + 1) % PixelDisplay.KINDS.size())
	if page == "play" and md_ui.enabled: _message("画面　" + _display_mode_name())

func _select_display(index: int) -> void:
	if index < 0 or index >= PixelDisplay.KINDS.size(): return
	display_style = PixelDisplay.KINDS[index]
	_update_display()
	if page == "title" and not md_ui.enabled: _apply_outer_safe_area()
	_save_preferences()

func _save_preferences() -> void:
	var prefs := ConfigFile.new()
	prefs.set_value("audio","muted",music.muted)
	prefs.set_value("display", "crt", crt)
	prefs.set_value("display", "style", display_style)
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
	_pixels.select(display_style)
	if md_ui != null and is_instance_valid(md_ui.date): md_ui.refresh()
	if is_instance_valid(_mode):
		_mode.text = "画面　" + _display_mode_name()
	_refresh_command_labels()
	if DisplayServer.get_name()!="headless" and _hd_material.shader==null:
		_hd_material.shader = SCALE4X
	for layer in get_tree().get_nodes_in_group("voyage_display_art"):
		if is_ancestor_of(layer): layer.material = _hd_material if display_style == "4x" and not hd_view.Art.on else null
	for mask in get_tree().get_nodes_in_group("voyage_crt_masks"):
		if is_ancestor_of(mask): mask.visible = crt and not hd_view.Art.on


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
	slots.finish_sea_write()
	if not slots.poll_sea_write():
		push_error("退出时自动存档写入失败，旧的记录仍保留。")
	fast_speed = false
	Engine.time_scale = 1.0


var _commerce_banner:PanelContainer
var _commerce_remaining:=0.0
var _commerce_scan:=0.0
var _commerce_owner:=0

func _company_discoveries(delta:float)->void:
	var playing:bool=page=="play" and game!=null and game.merchant_board.active()
	if not playing or _commerce_owner!=game.merchant_board.get_instance_id():
		if is_instance_valid(_commerce_banner):
			_commerce_banner.hide()
			_commerce_banner.queue_free()
		_commerce_owner=game.merchant_board.get_instance_id() if playing else 0
		_commerce_remaining=0.0
		_commerce_scan=0.0
		if not playing:return
	var b:=game.merchant_board
	var blocked:=_has_gameplay_modal() or not game._story_quiet() or game.sea_event_active or game.voyage_lost
	if is_instance_valid(_commerce_banner):
		_commerce_banner.visible=not blocked and _commerce_remaining>0.0
	if blocked:return
	_commerce_scan-=delta
	if _commerce_scan<=0.0 and is_instance_valid(sea) and sea.regular_fleets_enabled and game.can_contact_fleets():
		_commerce_scan=0.18
		var eye:=sea.ship_position()
		var reach:=game.sea_lookout_reach()
		for pose in sea.merchant_contacts():b.meet_at_sea(pose,eye,reach)
	if _commerce_remaining>0.0:
		_commerce_remaining-=delta
		if _commerce_remaining>0.0:return
		if is_instance_valid(_commerce_banner):_commerce_banner.hide()
	if b.introductions.is_empty():return
	var names:=PackedStringArray()
	while not b.introductions.is_empty() and names.size()<3:
		names.append(b.label(b.introductions.pop_front()))
	if not is_instance_valid(_commerce_banner) or _commerce_banner.is_queued_for_deletion():
		_commerce_banner=PanelContainer.new()
		_commerce_banner.name="CompanyIntroduction"
		_commerce_banner.mouse_filter=Control.MOUSE_FILTER_IGNORE
		_commerce_banner.z_index=48
		add_child(_commerce_banner)
		_commerce_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_commerce_banner.grow_horizontal=Control.GROW_DIRECTION_BOTH
		_commerce_banner.position.y=22
		var lettering:=_label(_commerce_banner,"",17,InteriorTheme.COL_CRIMSON)
		lettering.mouse_filter=Control.MOUSE_FILTER_IGNORE
		lettering.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_commerce_banner.add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	_commerce_banner.get_child(0).text="  发现新商会　"+"、".join(names)+"  "
	_commerce_banner.set_offsets_preset(Control.PRESET_CENTER_TOP,Control.PRESET_MODE_MINSIZE,22)
	_commerce_banner.show()
	_commerce_remaining=3.4


func _process(delta: float) -> void:
	if not slots.poll_sea_write():
		_last_sea_checkpoint={}
		_last_sea_clock=-1
		_message("自动存档失败，请检查可用存储空间。")
	md_ui.refresh()
	_company_discoveries(delta)
	if not is_instance_valid(sea):
		return
	if sea.has_meta("pending_sightings") and not _has_gameplay_modal():
		_report_sea_sightings(_take_sightings())
	if not _sea_receipt.is_empty() and not (is_instance_valid(_port_popup) and _port_popup.name==&"PresidentFarewell"):
		_receipt_remaining-=delta/maxf(.01,Engine.time_scale)
		if notice!=_sea_receipt:_sea_receipt=""
		elif _receipt_remaining<=0 or _receipt_day!=game._bank_elapsed_days:_message("")
	_sea_save_tick += delta
	if _sea_save_tick >= 15.0:
		_sea_save_tick = 0.0
		if sea.ship_state() != _last_sea_checkpoint or _last_sea_clock != game._sea_days*48+game.seville_tick:
			_store_checkpoint(true)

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
	var countries:=Opening.Court.COUNTRY_NAMES.duplicate()
	countries[Opening.Economy.NEUTRAL] = "中立"
	var purse := md_ui.funds(side)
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
	purse.preview(game.balance - int(amount.value))
	amount.value_changed.connect(func(value:float): purse.preview(game.balance - int(value)))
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


func _pact_preview(id:String,tab:String,local_zone:int,notice:="")->void:
	var b:=game.merchant_board
	if not b.firms.has(id) or b.absorbed(id) or not b.acquainted(id):return
	var boss:=b.president(id)
	var order:=b.Showdown.mark(b)
	var signed:bool=order.get("id")==id
	var port:=game.current_port_id()
	var zone:=b.region(port)
	if zone<0:return
	var rank:=b.ranking(zone)
	var share:=100.0*int(rank.scores.get("self",0))/int(rank.total)
	var title:="决战书" if signed else "约战会长"
	var body:=_open_ledger(title,"ShowdownPreview",Vector2(655,0))
	body.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	var rows:=_book_rows(body,325,game._snapshot_port_name(port)+"　"+game.calendar_text())
	var head:=HBoxContainer.new()
	head.add_theme_constant_override("separation",16)
	rows.add_child(head)
	var face:=preload("res://character_portraits.gd").for_officer(boss)
	if face:
		var picture:=_menu_texture(face,Vector2(90,108))
		picture.name="PresidentPortrait"
		picture.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		head.add_child(MerchantPortrait.mount(picture))
	var right:=VBoxContainer.new()
	right.add_theme_constant_override("separation",5)
	right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	head.add_child(right)
	var ships:int=order.ships if signed else b.Showdown.strength(b,id)
	var name:String=b.Ships.entries[b.firms[id].ship].name
	_book_firm(right,id,b.label(id)+"商会",b.firms[id].nation+"　"+b.policy(id))
	_book_line(right,"会长",boss.name+"　　战斗等级 %d"%boss.combat)
	_book_line(right,"旗舰",name+"　　共 %d 艘"%ships)
	var force:=1+game.campaign_escort_profiles().size()
	_book_line(right,"本队","出战 %d 艘　　旗舰 %s"%[force,game.ship_name])
	var area:String=b.World.region(b,zone)
	var terms:="本会 %.1f%%　　约战须 %d%% 或本区首席"%[share,b.Showdown.minimum()]
	if b.state.chairs.get(str(zone),"")=="self":terms="本会 %.1f%%　　现任首席"%share
	elif b.Showdown.qualified(b,id,zone) and share<b.Showdown.minimum():terms="本会 %.1f%%　　已向该会夺席"
	if signed:terms="已签约　　尚余 %d 日"%[b.Showdown.TERM-(int(b.state.day)-int(order.day))]
	_book_heading(rows,area,terms)
	var appointment:="从%s出港即战，击败%s即可。"%[game._snapshot_port_name(port),name]
	if ships>10:appointment+="第 3 轮增援 %d 艘。"%(ships-9)
	_book_line(rows,"赴约",appointment)
	_book_line(rows,"胜约","对方解散，会长率驻队在本港经营。旧部可在本区酒馆聘请。")
	var wait_days:=RuleBook.integer("商会/showdown/rest",60)
	_book_line(rows,"开战",b.Agreement.warning(game,id),InteriorTheme.COL_CRIMSON)
	_book_line(rows,"战损","双方自负，不分战利品。"+("未取胜则休战 %d 日。"%wait_days if wait_days>0 else ""))
	var reason:String="" if signed else b.Showdown.problem(game,id)
	if notice!="":_ledger_text(rows,notice,16,InteriorTheme.COL_CRIMSON)
	elif not reason.is_empty():_ledger_text(rows,reason,16,InteriorTheme.COL_CRIMSON)
	else:_ledger_text(rows,"战书自递交之日起三十日内有效，出港前可在公会撤回。",16,BOOK_SEPIA)
	var bar:=HBoxContainer.new()
	body.add_child(bar)
	var callback:=_firm_detail.bind(id,tab,local_zone)
	_popup_back=callback
	var submit:=_menu_button(bar,"撤回战书" if signed else "递交战书",_post_pact.bind(id,tab,local_zone,signed),39)
	submit.name="PactWithdraw" if signed else "PactSign"
	MerchantPortrait.mark(submit,not signed)
	submit.disabled=not reason.is_empty() or not game._can_use_merchant_counter(6)
	submit.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var close:=_menu_button(bar,"返回",callback,39)
	close.name="PactReturn"
	close.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	close.grab_focus()

func _post_pact(id:String,tab:String,local_zone:int,withdraw:bool)->void:
	if game.company_action("cancel_boss" if withdraw else "challenge_boss",id):
		var notice:=game.last_receipt
		_save_receipt("",false)
		_pact_preview(id,tab,local_zone,notice)
	else:_pact_preview(id,tab,local_zone)


const RELATIONS_TIP:="合作交货、完成一次造船委托各加 10 点。主动袭击会损害交情。\n平时投资、出售货物不影响。已收到的邀请始终有效。"

func _firm_treaties(rows:Control,id:String,tab:String,zone:int)->void:
	var board:=game.merchant_board
	var signed:bool=board.Showdown.mark(board).get("id")==id
	var value:=board.Agreement.goodwill(board,id)
	var note:=_book_line(rows,"商会友好","%d / 100"%value)
	_book_tip(note,RELATIONS_TIP)
	var bar:=note.get_parent()
	bar.get_child(0).size_flags_vertical=Control.SIZE_SHRINK_CENTER
	note.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var join:=_menu_button(bar,"商谈合并",_accord.bind(id,tab,zone),36)
	join.name="UnionInspect"
	_book_tip(join,"查阅会长的条件、安置金和合并后的驻港。签约前会再次确认。")
	var battle:=_menu_button(bar,"查看战书" if signed else "约战会长",_pact_preview.bind(id,tab,zone),36,signed)
	battle.name="PactInspect"
	_book_tip(battle,"查阅对方阵容、私掠证效力和战后安排。出港开战前可以撤回。")
	for item in [join,battle]:
		item.custom_minimum_size.x=146
		MerchantPortrait.mark(item,item==battle)
	join.focus_neighbor_right=join.get_path_to(battle)
	battle.focus_neighbor_left=battle.get_path_to(join)

func _accord(id:String,tab:String,zone:int)->void:
	var b:=game.merchant_board
	var q:=b.Agreement.offer(game,id)
	if q.is_empty():return
	var chief:=b.president(id)
	var region:=b.region(q.port)
	var shown:=b.on_chart(b.intelligence(game),b.firms[id].home_id)
	var area:=b.World.region(b,q.home) if shown else "未探明"
	var proposal:=_open_ledger("商谈合并","UnionProposal",Vector2(660,0))
	proposal.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	var port:=game._snapshot_port_name(q.port)
	var rows:=_book_rows(proposal,330,port+"　"+game.calendar_text())
	var head:=HBoxContainer.new()
	head.add_theme_constant_override("separation",16)
	rows.add_child(head)
	var image:=preload("res://character_portraits.gd").for_officer(chief)
	if image:
		var portrait:=_menu_texture(image,Vector2(90,108))
		portrait.name="UnionPortrait"
		portrait.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		head.add_child(MerchantPortrait.mount(portrait))
	var right:=VBoxContainer.new()
	right.add_theme_constant_override("separation",5)
	right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	head.add_child(right)
	_book_firm(right,id,b.label(id)+"商会",b.firms[id].nation+"　"+b.policy(id))
	_book_line(right,"会长",chief.name+"　　舰队 %d 支"%q.fleets)
	_book_tip(_book_line(right,"商会友好","%d　　须 %d"%[q.friendly,b.Agreement.threshold()],InteriorTheme.COL_INK if q.friendly>=b.Agreement.threshold() else InteriorTheme.COL_CRIMSON),RELATIONS_TIP)
	var own:="%.1f%%"%[100.0*q.share/q.total] if shown else "—"
	_book_line(right,"母港区","%s　　本会 %s　　须 %d%%"%[area,own,b.Agreement.minimum()],InteriorTheme.COL_INK if region==q.home and q.share*100>=b.Agreement.minimum()*q.total else InteriorTheme.COL_CRIMSON)
	_book_heading(rows,"合并条件","会长要求本会实力至少为对方的 %d%%"%q.ratio)
	var test:="已达标" if q.mine>=q.required else "尚未达标"
	var strength:=_book_line(rows,"实力", "本会 %d　　%s"%[q.mine,test],InteriorTheme.COL_INK if q.mine>=q.required else InteriorTheme.COL_CRIMSON)
	_book_tip(strength,"会长按全部经营区核算实力。商报排名只计已开图地区。")
	if b.intelligence(game).zones.size()==b.Data.data.regions.size():
		strength.text="本会 %d　　对方 %d　　须 %d"%[q.mine,q.other,q.required]
	var cost:=_book_line(rows,"安置金","%d　　现款 %d"%[q.price,game.balance],InteriorTheme.COL_INK if game.balance>=q.price else InteriorTheme.COL_CRIMSON)
	LedgerCues.coin(cost.get_parent(),1)
	_book_tip(cost,"按舰队和首席数计算。友好比门槛每高 10 点减一成，最高减两成。")
	_book_line(rows,"合并后","会长率一支分舰队留驻签约港。旧部可在本区酒馆聘请。")
	var reason:String=q.issue if not q.issue.is_empty() else "会长愿意签约。原商会将撤旗，各地份额让出。"
	_ledger_text(rows,reason,16,BOOK_SEPIA if q.issue.is_empty() else InteriorTheme.COL_CRIMSON).name="UnionIssue"
	var bar:=HBoxContainer.new()
	proposal.add_child(bar)
	var submit:=_menu_button(bar,"拟定契约",_review_union.bind(q,tab,zone),39)
	submit.name="UnionReview"
	MerchantPortrait.mark(submit,false)
	submit.disabled=not q.issue.is_empty()
	submit.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_popup_back=_firm_detail.bind(id,tab,zone)
	var back:=_menu_button(bar,"返回",_popup_back,39)
	back.name="UnionReturn"
	back.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	back.grab_focus()

func _review_union(q:Dictionary,tab:String,zone:int)->void:
	var b:=game.merchant_board
	if b.Agreement.offer(game,q.id)!=q or not q.issue.is_empty():
		_accord(q.id,tab,zone)
		return
	var body:=_open_ledger("合并契约","UnionConfirm",Vector2(570,0))
	body.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	var chief:=b.president(q.id)
	var port:=game._snapshot_port_name(q.port)
	_book_heading(body,b.label(q.id)+"商会",game.calendar_text())
	_book_line(body,"驻队",chief.name+"　常驻"+port+"，不可召回。")
	var wallet:=_book_line(body,"现款","%d　→　%d"%[game.balance,game.balance-q.price])
	LedgerCues.coin(wallet.get_parent(),1)
	_ledger_text(body,"签约后对方永久退出经营。原有市场份额不随契约转让。",16,InteriorTheme.COL_CRIMSON)
	var bar:=HBoxContainer.new()
	body.add_child(bar)
	var sign:=_menu_button(bar,"付 %d 金币签约"%q.price,_execute_union.bind(q,tab,zone),40)
	sign.name="UnionSign"
	MerchantPortrait.mark(sign,false)
	sign.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_popup_back=_accord.bind(q.id,tab,zone)
	var back:=_menu_button(bar,"暂不签约",_popup_back,40)
	back.name="UnionCancel"
	back.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	back.grab_focus()

func _execute_union(q:Dictionary,tab:String,zone:int)->void:
	if not game.conclude_company_merger(q):
		_accord(q.id,tab,zone)
		return
	_save_receipt("",false)
	_president_farewell(q.id,true)


func _appeal_list(previous:=-1)->void:
	if not game.Petition.eligible(game) or "court_petition" not in _action_ids():return
	var home:=game.country_id
	var paper:=_open_ledger("提请宣战","CourtWarPetition",Vector2(574,0))
	paper.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	var rows:=_book_rows(paper,332,game.Letters.office(home)+"　"+game.Letters.title(home)+" %d"%game._court_rank())
	rows.add_theme_constant_override("separation",4)
	_book_heading(rows,"选择国家","两国友好度不高于 %d 可请战"%game.Petition.limit())
	var choice:Button
	var fallback:Button
	for target:int in game.Court.COUNTRY_IDS:
		if target==home:continue
		var q:=game.Petition.estimate(game,target)
		if q.is_empty():continue
		var row:=HBoxContainer.new()
		row.add_theme_constant_override("separation",12)
		rows.add_child(row)
		var flag:=_menu_texture(CompanyCrests.painting("self",target),Vector2(28,25))
		flag.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		row.add_child(flag)
		var nameplate:=_menu_button(row,game.Court.country_name(target),_appeal_confirm.bind(target),33)
		nameplate.name="CourtTarget%d"%target
		nameplate.custom_minimum_size.x=118
		if fallback==null:fallback=nameplate
		var active:bool=q.issue.is_empty()
		if target==previous or (previous<0 and choice==null and active):choice=nameplate
		var rel:=_label(row,"友好度 %d"%q.rel,16,BOOK_SEPIA)
		rel.custom_minimum_size.x=110
		var region:=game.merchant_board.World.region(game.merchant_board,q.zone) if q.zone>=0 else "—"
		var region_text:=_label(row,region,16,InteriorTheme.COL_INK)
		region_text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var status:=_label(row,q.label,16,InteriorTheme.COL_CRIMSON if active or q.label=="交战中" else BOOK_SEPIA)
		status.custom_minimum_size.x=72
		for item in [rel,status,region_text]:
			item.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			item.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
			item.mouse_filter=Control.MOUSE_FILTER_IGNORE
		_book_tip(nameplate,q.issue if not active else "查阅可争夺的港口和出战条件。递交前须再确认。")
	_ledger_back(paper)
	if choice!=null:choice.grab_focus()
	elif fallback!=null:fallback.grab_focus()

func _appeal_confirm(target:int)->void:
	var q:=game.Petition.estimate(game,target)
	if q.is_empty():return
	var home:=game.Court.country_name(q.home)
	var nation:=game.Court.country_name(target)
	var question:=_open_ledger("向"+nation+"宣战","CourtWarConfirm",Vector2(544,0))
	question.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	_book_heading(question,game.Letters.office(q.home),game.calendar_text())
	_book_line(question,"两国关系","%s与%s　友好度 %d"%[home,nation,q.rel])
	if q.zone>=0:
		var b:=game.merchant_board
		var n:=b.World.Wars.distribution(b,{"zone":q.zone,"a":q.home,"c":q.nation})
		_book_line(question,"争夺地区","%s　共 %d 港"%[b.World.region(b,q.zone),n[2]])
		_book_line(question,"港口归属","%s %d　　%s %d　　其余 %d"%[home,n[0],nation,n[1],n[2]-n[0]-n[1]])
	_popup_back=_appeal_list.bind(target)
	if q.issue!="":
		_ledger_text(question,q.issue,16,InteriorTheme.COL_CRIMSON).name="CourtWarRefusal"
		_ledger_back(question,_popup_back)
		return
	_book_line(question,"私掠证","已持有本国私掠证" if q.permit else "未持证，须另行申领。")
	_book_line(question,"议和","友好度回升至 %d，或一方控制全区可争夺港口。"%game.Petition.Wars.PEACE)
	_ledger_text(question,"递交后即刻开战。两国友好度将降至 %d。"%q.new_rel,16,InteriorTheme.COL_CRIMSON)
	var bar:=HBoxContainer.new()
	question.add_child(bar)
	var yes:=_menu_button(bar,"递交请战书",_submit_appeal.bind(q),40)
	yes.name="CourtSubmit"
	MerchantPortrait.mark(yes,true)
	yes.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var no:=_menu_button(bar,"暂缓",_popup_back,40)
	no.name="CourtWait"
	no.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	no.grab_focus()

func _submit_appeal(q:Dictionary)->void:
	if game.propose_war(q):
		_close_port_popup()
		_save_receipt("")
		if is_instance_valid(_interior) and _interior.view_mode==Interior.Mode.FACILITY:
			_show_counter_reply("court_petition",notice)
	elif game.Petition.eligible(game):
		_appeal_list(q.nation)
	else:
		_close_port_popup()


# Both paths get one spoken line between the irrevocable settlement and
# the existing receipt. Closing this panel must never settle the deal again.
const PresidentVoice=preload("res://merchant_farewells.gd")

func _president_farewell(id:String,return_to_guild:=false)->void:
	var b:=game.merchant_board
	var words:=PresidentVoice.line(b,id)
	var receipt:=notice
	if words.is_empty():
		if return_to_guild:_open_company("people",receipt)
		return
	var chief:=b.president(id)
	var contents:=_open_port_popup("",Vector2.ZERO,"PresidentFarewell")
	var ticket:=_port_popup.get_instance_id()
	# The receipt is the next beat. Keep it behind the sheet, including
	# during a long read, and restore warnings as well as win notices.
	var reveal:=is_instance_valid(_status) and _status.visible
	if reveal:_status.hide()
	var done:=func():
		if not is_instance_valid(_port_popup) or _port_popup.get_instance_id()!=ticket:return
		_close_port_popup()
		if reveal and is_instance_valid(_status):_status.visible=_notice_visible(notice)
		if return_to_guild:_open_company("people",receipt)
		elif is_instance_valid(sea):
			_refresh_sailing_status()
	_popup_back=done
	if is_instance_valid(sea):sea.dialogue_paused=true
	_port_popup.color=Color.TRANSPARENT
	var frame:=contents.get_parent() as PanelContainer
	var center:=frame.get_parent()
	frame.reparent(_port_popup,false)
	center.queue_free()
	SeaReport.pin_bottom(frame)
	var slip:=PanelContainer.new()
	slip.name="PresidentSpeech"
	slip.add_theme_stylebox_override("panel",SeaReport.Paper.inset(22,13))
	contents.add_child(slip)
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",16)
	slip.add_child(row)
	var face:=Portraits.for_officer(chief)
	if face:
		var image:=_menu_texture(face,Vector2(80,96))
		image.name="PresidentPortrait"
		image.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		row.add_child(MerchantPortrait.mount(image))
	var text:=VBoxContainer.new()
	text.add_theme_constant_override("separation",6)
	text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	text.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	var signature:=HBoxContainer.new()
	signature.add_theme_constant_override("separation",14)
	text.add_child(signature)
	var speaker:=_label(signature,chief.name,18,SeaReport.Paper.ACTIVE)
	speaker.name="PresidentName"
	_label(signature,b.label(id)+"商会",16,BOOK_SEPIA)
	var quote:=_label(text,words,18,SeaReport.Paper.INK)
	quote.name="PresidentWords"
	quote.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	quote.add_theme_constant_override("line_spacing",4)
	var next:=SeaReport.advance(self,row,done)
	for child in [row,text,signature,speaker,signature.get_child(1),quote]:
		child.mouse_filter=Control.MOUSE_FILTER_IGNORE
	slip.mouse_filter=Control.MOUSE_FILTER_STOP
	slip.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
			get_viewport().set_input_as_handled()
			next.pressed.emit()
	)

const MerchantPortrait=preload("res://merchant_ledger_style.gd")
const CompanyOrigins=preload("res://data/merchant_origins.json")

func _merchant_history(rows:Control,id:String,known:Dictionary,archived:=false)->void:
	var b:=game.merchant_board
	var firm:Dictionary=b.firms[id]
	var chief:=b.president(id)
	var kind:=b.policy(id)
	var harbour:String=firm.home if b.on_chart(known,firm.home_id) else "未探明"
	var group:=HBoxContainer.new()
	group.name="FirmProfile"
	group.add_theme_constant_override("separation",14)
	rows.add_child(group)
	var face:=Portraits.for_officer(chief)
	if face:
		var icon:=_menu_texture(face,Vector2(80,96))
		icon.name="FirmPortrait"
		group.add_child(MerchantPortrait.mount(icon))
	var sheet:=VBoxContainer.new()
	sheet.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	sheet.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	sheet.add_theme_constant_override("separation",6)
	group.add_child(sheet)
	var line:=HBoxContainer.new()
	line.add_theme_constant_override("separation",12)
	sheet.add_child(line)
	_label(line,"原会长" if archived else "会长",16,BOOK_SEPIA)
	var who:=_label(line,chief.name,16,InteriorTheme.COL_CRIMSON)
	who.name="FirmChair"
	var disposition:=_label(line,kind,16,Color("#195244"))
	disposition.name="FirmTemper"
	_book_tip(disposition,b.DISPOSITIONS[kind])
	var place:=_label(line,"母港 "+harbour+"　　"+str(firm.trade),16,BOOK_SEPIA)
	place.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	place.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	place.name="FirmHome"
	# The history is public once the company has been encountered. No port
	# names, estimates of present strength, or randomized traits are baked in.
	var origin:Array=CompanyOrigins.data.get(id,[])
	for i in origin.size():
		var para:=_ledger_text(sheet,origin[i],16)
		para.name="FirmOrigin"+str(i)
		para.mouse_filter=Control.MOUSE_FILTER_IGNORE

func _charter_history(id:String,tab:String,local_zone:int)->void:
	var b:=game.merchant_board
	if not b.firms.has(id) or not b.absorbed(id):return
	var record:Dictionary=b.state.world.absorbed[id]
	var title:=b.label(id)+"商会 · 旧档"
	var body:=_open_ledger(title,"CharterHistory",Vector2(732,0))
	body.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	var rows:=_book_rows(body,273,game.calendar_text())
	_merchant_history(rows,id,b.intelligence(game),true)
	var port:=game._snapshot_port_name(int(record.port))
	_book_heading(rows,"订立契约" if record.has("settlement") else "决战归附","现驻　"+port)
	_ledger_text(rows,"「"+PresidentVoice.line(b,id)+"」",16,BOOK_SEPIA).name="CharterQuote"
	_ledger_back(body,_return_to_roster.bind(id,tab,local_zone))

func _return_to_roster(id:String,tab:String,local_zone:int)->void:
	_firm_detail("self",tab,local_zone)
	if not is_instance_valid(_port_popup):return
	var row:=_port_popup.find_child("CharterRead_"+id,true,false) as Control
	if row==null:return
	row.grab_focus()
	var scroll:=_port_popup.find_child("JournalScroll",true,false) as ScrollContainer
	if scroll:scroll.ensure_control_visible.call_deferred(row)
