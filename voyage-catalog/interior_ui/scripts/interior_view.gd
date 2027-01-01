extends Control
class_name InteriorView

## A centered room and dialogue scroll, flanked by two parchment wings in facilities.

const Layout := preload("res://port_ui/scripts/responsive_layout.gd")
const Portraits := preload("res://character_portraits.gd")
const Equipment := preload("res://interior_ui/scripts/equipment_drawer.gd")
const Market := preload("res://interior_ui/scripts/market_panel.gd")
const Parchment := preload("res://interior_ui/scripts/md_parchment.gd")
const RoomStage := preload("res://rpg_stage/rpg_stage.gd")
const Music := preload("res://voyage_music.gd")
const STORY_ROOM_TITLE := "伦敦王宫 · 谒见厅"
const FACILITY_ROOM_TITLE := "里斯本 · 交易所"
const STORY_DIALOGUE_HEIGHT := 84
const FACILITY_DIALOGUE_HEIGHT := 72
const WING_GAP := 8
const ACTION_TILE_PC := Vector2(104, 78)
const ACTION_TILE_TOUCH := Vector2(120, 90)
const DIALOGUE_BREAK_FLAGS := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND \
	| TextServer.BREAK_ADAPTIVE | TextServer.BREAK_TRIM_EDGE_SPACES
const ACTION_ICONS := {
	"icon_enter": ["返回", "退出", "回到港区"],
	"icon_sail": ["出航", "出港", "启航", "起航"],
	"icon_talk": ["交谈", "女招待", "招待女郎", "露西亚", "露琪亚", "会见", "对话"],
	"icon_inn": ["酒馆", "喝酒", "喝一杯", "请客", "住宿"],
	"icon_church": ["教堂", "祈祷", "捐献", "捐款", "司祭"],
	"icon_guild": ["公会", "委托"],
	"icon_palace": ["王宫", "晋见", "谒见"],
	"icon_water": ["补水", "卸下淡水"],
	"icon_food": ["补粮", "卸下粮食"],
	"icon_fleet": ["船", "水手", "维修", "改装"],
	"icon_market": ["买", "卖", "行情", "交易", "投资"],
	"icon_bank": ["银行", "存", "取", "借"],
}

signal dock_command(id: String)
signal top_command(id: String)
signal story_advance_requested()
signal story_input()
signal tab_selected(tab_id: String)
signal equipment_action_requested(action_id: String)

enum Mode { FACILITY, STORY }
enum ProfileMode { AUTO, PC_16_9, S23U_TOUCH }

@export var view_mode: Mode = Mode.FACILITY
@export var layout_profile: ProfileMode = ProfileMode.AUTO
@export var show_s23u_safe_overlay: bool = false

var integrated := false
var top_actions: Dictionary = {}
var top_buttons: Dictionary = {}

var _theme_ref: Theme
var _action_tile_font: Font
var _safe_root: MarginContainer
var _overlay_guide: _SafeOverlay
var _top_ribbon: HBoxContainer
var _equipment_layer: ColorRect
var _equipment_drawer: Equipment
var _equipment_data: Dictionary = {}

var _room_texture: Texture2D
var _room_art_title: String
var _has_room_artwork := false
var _live_stage: Control
var _live_room_title: String
var _dialogue_visible := true
var _wings_visible := true
var md_interface := false
var md_detail := false
var _md_sheet: HBoxContainer
var _room_columns: HBoxContainer
var _counter_row: HBoxContainer
var md_counter_slot: Control
var _facility_footer: Control
var _wing_fade: Tween
var _interaction_cell := Vector2.INF
var _fac_room_backdrop: TextureRect

# Top Antique Ribbon
var _crest: TextureRect
var _lbl_room_title: Label
var _lbl_room_meta: Label
var _lbl_gold: Label
var _lbl_cargo: Label
var _lbl_food: Label
var _lbl_water: Label
var _lbl_crew: Label
var _purse_strip: HBoxContainer

# Mode A: Story Full-Stage Containers
var _story_stage: VBoxContainer
var _story_dialogue: PanelContainer
var _story_room_tex: TextureRect
var _story_plaque_lbl: Label
var _story_portrait: TextureRect
var _story_speaker_lbl: Label
var _story_text_lbl: Label
var _story_actions_box: VBoxContainer
var _story_action_scroll: ScrollContainer
var _story_words: ScrollContainer
var _story_notice: Label
var _story_pages := _DialoguePages.new()
var _story_page_indicator: Label
var _story_page_next: Button
var _story_accept_key := KEY_NONE
var _story_portrait_frame: PanelContainer
var _fac_portrait_frame: PanelContainer
var _fac_quote_scroll: ScrollContainer
var _fac_pages := _DialoguePages.new()
var _fac_page_next: Button
var _fac_ledger_scroll: ScrollContainer

# Facility wings, centered room and safe-area dock.
var _facility_stage: VBoxContainer
var _fac_left_slot: Control
var _fac_right_slot: Control
var _fac_dialogue: PanelContainer
var _fac_room_tex: TextureRect
var _fac_plaque_lbl: Label
var _fac_npc_portrait: TextureRect
var _fac_npc_name: Label
var _fac_npc_quote: Label
var _fac_dock_row: HBoxContainer
var _fac_dock_buttons: Array[Button] = []
var _fac_walk_hint: Label
var _fac_return_to_counter: Button

var _fac_ledger_panel: PanelContainer
var _fac_right_panel: PanelContainer
var _fac_ledger_icon: TextureRect
var _fac_ledger_title: Label
var _fac_ledger_sub: Label
var _fac_notice_panel: PanelContainer
var _fac_notice_label: Label
var _notice_text: String
var _notice_kind := "info"
var _fac_tab_row: HBoxContainer
var _has_facility_tabs := false
var _fac_ledger_body: VBoxContainer
var _fac_right_body: VBoxContainer
var _fac_ledger_footer: HBoxContainer
var _fac_catalog_host: VBoxContainer
var _ledger_content: Control
var _split_market: Market
var _facility_refresh_pending := false

var _is_touch: bool = false
var _safe_insets: Vector4 = Vector4.ZERO # L, T, R, B


const MDGrid = preload("res://md_pixel_display.gd")

func _ready() -> void:
	MDGrid.register(self, _apply_responsive)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Read walking and wait states after the room's own process callback.
	process_priority = 1
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_theme_ref = InteriorUITheme.build_theme()
	_theme_ref.set_color("font_focus_color", "Button", InteriorUITheme.COL_INK)
	_theme_ref.set_color("font_disabled_color", "Button", InteriorUITheme.COL_INK)
	_theme_ref.set_color("font_hover_color", "CrimsonButton", InteriorUITheme.COL_PAPER_HI)
	_theme_ref.set_color("font_focus_color", "CrimsonButton", InteriorUITheme.COL_PAPER_HI)
	_theme_ref.set_color("font_disabled_color", "CrimsonButton", InteriorUITheme.COL_INK)
	theme = _theme_ref
	_build_tree()
	set_mode(view_mode)
	_refresh_notice()
	_refresh_ledger_content()
	_refresh_equipment()
	_apply_responsive()
	get_viewport().size_changed.connect(_apply_responsive)


const PortArt=preload("res://hd/bank.gd")
var _mapmaker:=""
var _show_mapmaker:=false
func _refresh_mapmaker():
	if _mapmaker.is_empty():return
	var enabled:=PortArt.on and PortArt.round_faces and PortArt.illustrated_faces and PortArt.portrait_style=="f"
	if _show_mapmaker==enabled:return
	_show_mapmaker=enabled
	if enabled:_fac_npc_portrait.set_meta(&"hd_chart_maker",_mapmaker)
	elif _fac_npc_portrait.has_meta(&"hd_chart_maker"):_fac_npc_portrait.remove_meta(&"hd_chart_maker")
	_fac_npc_portrait.texture=PortArt.journal(_mapmaker) if enabled else null
	_fac_portrait_frame.visible=_fac_npc_portrait.texture!=null

func _process(_delta: float) -> void:
	if not _mapmaker.is_empty():_refresh_mapmaker()
	if is_instance_valid(_live_stage):
		_refresh_stage_chrome()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or key.keycode not in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		return
	# Consume the release as well. A page may have moved focus to a story action
	# during the press, and that action should wait for its own keypress.
	if key.keycode == _story_accept_key:
		get_viewport().set_input_as_handled()
		if not key.pressed:
			_story_accept_key = KEY_NONE
		return
	if not key.pressed or key.echo or view_mode != Mode.STORY or not _story_dialogue.is_visible_in_tree() \
			or (is_instance_valid(_equipment_layer) and _equipment_layer.visible):
		return
	var button: Button
	if _story_pages.has_next():
		button = _story_page_next
	elif _story_actions_box.get_child_count() == 1:
		button = _story_actions_box.get_child(0) as Button
	var focus := get_viewport().gui_get_focus_owner()
	if button == null or not button.is_visible_in_tree() or button.disabled or (focus != null and focus != button):
		return
	_story_accept_key = key.keycode
	get_viewport().set_input_as_handled()
	button.pressed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey and event.pressed and not event.echo):
		return
	var kev := event as InputEventKey
	if is_instance_valid(_equipment_layer) and _equipment_layer.visible:
		if kev.keycode == KEY_ESCAPE:
			_close_equipment()
			get_viewport().set_input_as_handled()
		return
	match kev.keycode:
		KEY_F9:
			if integrated: return
			layout_profile = ProfileMode.S23U_TOUCH if layout_profile != ProfileMode.S23U_TOUCH else ProfileMode.PC_16_9
			show_s23u_safe_overlay = (layout_profile == ProfileMode.S23U_TOUCH)
			_overlay_guide.visible = show_s23u_safe_overlay
			_apply_responsive()
			get_viewport().set_input_as_handled()
		KEY_F10:
			if integrated: return
			show_s23u_safe_overlay = not show_s23u_safe_overlay
			_overlay_guide.visible = show_s23u_safe_overlay
			_overlay_guide.queue_redraw()
			get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Public API (for opening_view.gd or standalone demo)
# ---------------------------------------------------------------------------
func set_mode(mode: Mode) -> void:
	view_mode = mode
	if _story_stage:
		_story_stage.visible = (mode == Mode.STORY)
	if _facility_stage:
		_facility_stage.visible = (mode == Mode.FACILITY)
	if _purse_strip:
		_purse_strip.visible = (mode == Mode.FACILITY)
	_refresh_room_art()


func set_flag_crest(flag: String) -> void:
	_crest.texture = InteriorUITheme.get_tex(flag) if not flag.is_empty() else null
	_crest.visible = _crest.texture != null


func set_header_status(room_title: String, meta_text: String, gold: int, cargo_text: String, food: int, water: int, crew: int) -> void:
	_lbl_room_title.text = room_title
	_lbl_room_meta.text = meta_text
	_lbl_gold.text = "%sG" % _fmt_int(gold)
	_lbl_cargo.text = cargo_text
	_lbl_food.text = str(food)
	_lbl_water.text = str(water)
	_lbl_crew.text = str(crew)


func set_room_artwork(tex: Texture2D, hanging_label: String) -> void:
	_room_texture = tex
	_room_art_title = hanging_label
	_has_room_artwork = true
	_refresh_room_art()


## Mount the same Control across room modes. The still image is the fallback.
func set_live_stage(stage: Control, room_title: String = "") -> void:
	if not is_instance_valid(stage):
		clear_live_stage()
		return
	if stage == self or stage.is_ancestor_of(self):
		return
	for art: TextureRect in [_story_room_tex, _fac_room_tex]:
		if art != null and (stage == art or stage.is_ancestor_of(art)):
			return
	if stage != _live_stage:
		clear_live_stage()
		_live_stage = stage
		var room := stage as RoomStage
		if room:
			room.entry_arrived.connect(_refresh_stage_chrome)
			room.beat_reached.connect(_refresh_stage_chrome.unbind(1))
			if room.has_signal("motion_started"):
				room.connect("motion_started", _refresh_stage_chrome)
				room.connect("motion_finished", _refresh_stage_chrome)
			if room.has_signal("npc_interacted"):
				room.connect("npc_interacted", _on_room_interaction)
	_live_room_title = room_title
	_refresh_room_art()


## Detach the stage so its host can reuse or free it.
func clear_live_stage() -> void:
	var stage := _live_stage
	_live_stage = null
	_live_room_title = ""
	_interaction_cell = Vector2.INF
	if is_instance_valid(stage):
		var room := stage as RoomStage
		if room:
			room.entry_arrived.disconnect(_refresh_stage_chrome)
			room.beat_reached.disconnect(_refresh_stage_chrome.unbind(1))
			if room.has_signal("motion_started"):
				room.disconnect("motion_started", _refresh_stage_chrome)
				room.disconnect("motion_finished", _refresh_stage_chrome)
			if room.has_signal("npc_interacted"):
				room.disconnect("npc_interacted", _on_room_interaction)
		if stage.tree_exited.is_connected(_on_live_stage_exited):
			stage.tree_exited.disconnect(_on_live_stage_exited)
		var parent := stage.get_parent()
		if parent != null and (parent == _story_room_tex or parent == _fac_room_tex):
			parent.remove_child(stage)
	_refresh_room_art()


## Apply a host-controlled dialogue gate in either mode, in addition to room choreography.
func set_dialogue_visible(visible: bool) -> void:
	_dialogue_visible = visible
	if view_mode == Mode.STORY and not visible:
		# The host gates each new line while resolving its beat. Coalesce a
		# close and open in the same update so the scroll keeps focus and layout.
		_refresh_stage_chrome.call_deferred()
	else:
		_refresh_stage_chrome()


## Fold both facility wings away while retaining the room and dock positions.
func set_wings_visible(visible: bool) -> void:
	_wings_visible = visible
	_refresh_stage_chrome()


## Display a receipt at the top of the right wing, above its independently scrolling body.
func set_notice(text: String, kind: String = "info") -> void:
	_notice_text = text
	_notice_kind = kind
	_refresh_notice()


## Mount legacy ledger content. A MarketLedgerPanel inside it uses both wings.
func set_ledger_content(content: Control) -> void:
	if _ledger_content != content:
		if is_instance_valid(_split_market):
			_split_market.unmount_split_wings()
		_split_market = null
		if _fac_right_body and is_instance_valid(_ledger_content) and _ledger_content.get_parent() == _fac_right_body:
			_fac_right_body.remove_child(_ledger_content)
	_ledger_content = content
	_refresh_ledger_content()


## A snapshot for the optional 装备 ribbon command. Actions are forwarded to the host.
func set_equipment_data(data: Dictionary) -> void:
	_equipment_data = data.duplicate(true)
	if _top_ribbon:
		_refresh_equipment()


## Insert a two-column group of room actions by default.
func create_action_tile_grid(parent: Control, columns: int = 2) -> GridContainer:
	var grid := GridContainer.new()
	grid.name = "ActionTileGrid"
	grid.columns = maxi(1, columns)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	return grid


## Keep the full caption on the Button for callers and assistive technology.
func add_action_tile(grid: GridContainer, label: String, callback: Callable,
		primary := false, icon_key := "", subtitle := "") -> Button:
	var button := Button.new()
	button.text = label
	if primary:
		button.theme_type_variation = "CrimsonButton"
	if callback.is_valid():
		var wake_hour := grid.get_node_or_null("InnWakeHour") as SpinBox
		if wake_hour != null and icon_key == "icon_inn":
			button.pressed.connect(_stay_at_inn.bind(wake_hour, callback))
		else:
			button.pressed.connect(callback)
	grid.add_child(button)
	_style_action_tile(button, icon_key, subtitle)
	return button


func _stay_at_inn(wake_hour: SpinBox, callback: Callable) -> void:
	var music := get_tree().get_first_node_in_group(Music.GROUP) as Music
	if music == null:
		callback.call()
	else:
		var next_hour := int(wake_hour.value)
		music.play_inn_sleep_transition(next_hour, func():
			if is_instance_valid(wake_hour) and wake_hour.is_inside_tree():
				wake_hour.set_value_no_signal(next_hour)
				callback.call()
		)


func _style_action_tile(button: Button, icon_key := "", subtitle := "") -> void:
	if button.has_node("ActionTileContent"):
		return
	if _action_tile_font == null:
		_action_tile_font = InteriorUITheme.get_font()
	button.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.clip_text = true
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	button.expand_icon = true
	# The Button still owns the hit target, keyboard focus, text, icon and signals.
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color",
			"font_focus_color", "font_disabled_color", "icon_normal_color", "icon_hover_color",
			"icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color", "icon_disabled_color"]:
		button.add_theme_color_override(state, Color.TRANSPARENT)
	if button.theme_type_variation == &"CrimsonButton":
		var dimmed := InteriorUITheme.make_9slice("btn_crimson_normal", 10, 10, 10, 10)
		dimmed.modulate_color = Color(0.70, 0.67, 0.65)
		button.add_theme_stylebox_override("disabled", dimmed)
	var content := _ActionTileContent.new(button, _action_tile_font, icon_key, subtitle,
		_story_actions_box.is_ancestor_of(button))
	button.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = _ActionTileContent.PAD_X
	content.offset_right = -_ActionTileContent.PAD_X
	content.offset_top = _ActionTileContent.PAD_Y
	content.offset_bottom = -_ActionTileContent.PAD_Y
	content.set_touch_profile(_is_touch)


## Change the line while keeping the scroll, action controls and beat gate.
func update_story_dialogue_in_place(speaker: String, text: String, portrait: Texture2D) -> void:
	_story_speaker_lbl.text = speaker
	_story_portrait.texture = portrait if Portraits.is_portrait(portrait) else null
	_story_portrait_frame.visible = _story_portrait.texture != null
	_story_pages.set_text(text)
	_refresh_story_pages()


func set_story_dialogue(speaker: String, raw_text: String, portrait: Texture2D, choices: Array[Dictionary] = [], show_default := true) -> void:
	if view_mode != Mode.STORY:
		set_mode(Mode.STORY)
	update_story_dialogue_in_place(speaker, raw_text, portrait)

	for c in _story_actions_box.get_children():
		_story_actions_box.remove_child(c)
		c.queue_free()

	if choices.is_empty() and show_default:
		var cont := Button.new()
		cont.theme_type_variation = "CrimsonButton"
		cont.text = "继续 ▶"
		cont.custom_minimum_size = Vector2(114, 44 if _is_touch else 38)
		cont.pressed.connect(_run_story_choice.bind(story_advance_requested.emit))
		_story_actions_box.add_child(cont)
	elif choices.size() == 1:
		var choice := choices[0]
		var button := Button.new()
		button.theme_type_variation = "CrimsonButton"
		button.text = str(choice.get("label", "确认"))
		button.custom_minimum_size = Vector2(124, 42 if _is_touch else 34)
		var callback: Callable = choice.get("callback", Callable())
		if callback.is_valid():
			button.pressed.connect(_run_story_choice.bind(callback))
		_story_actions_box.add_child(button)
	elif choices.size() > 1:
		var grid := create_action_tile_grid(_story_actions_box)
		for i in choices.size():
			var choice := choices[i]
			var callback: Callable = choice.get("callback", Callable())
			add_action_tile(grid, str(choice.get("label", "确认")), _run_story_choice.bind(callback),
				bool(choice.get("primary", i == 0)), str(choice.get("icon_key", "")), str(choice.get("subtitle", "")))
	_focus_story_actions.call_deferred()


func _run_story_choice(callback: Callable) -> void:
	story_input.emit()
	if not _advance_story_page() and callback.is_valid():
		callback.call()


func _refresh_story_pages() -> void:
	_story_pages.reflow(_story_words.size.x, _story_text_lbl)
	_story_text_lbl.text = _story_pages.current_text()
	var paging := _story_pages.has_next()
	var refocus := _story_page_next.visible != paging
	_story_page_indicator.visible = _story_pages.pages.size() > 1
	_story_page_indicator.text = _story_pages.page_number()
	_story_action_scroll.visible = not paging
	_story_page_next.visible = paging
	if refocus:
		_focus_story_actions.call_deferred()


func _advance_story_page() -> bool:
	if not _story_pages.has_next():
		return false
	_story_pages.show_page(_story_pages.current + 1)
	_refresh_story_pages()
	return true


## Mode B: High-density facility business setup
func set_facility_header(icon_name: String, title: String, subtitle: String, npc_name: String, npc_quote: String, npc_portrait: Texture2D) -> void:
	set_mode(Mode.FACILITY)
	_fac_ledger_icon.texture = InteriorUITheme.get_tex(icon_name)
	_fac_ledger_title.text = title
	_fac_ledger_sub.text = subtitle
	_fac_ledger_sub.visible = not subtitle.is_empty()
	set_facility_speaker(npc_name, npc_quote, npc_portrait)


func set_facility_speaker(npc_name: String, npc_quote: String, npc_portrait: Texture2D, counter_role: String = "") -> void:
	# This window is reused for the entire visit. A sailor at a table and the
	# innkeeper may share a pixel face. Never tag their shared resource.
	if counter_role in ["server", "patron", "court_08", "court_33"]:
		_fac_npc_portrait.set_meta(&"hd_counter_role",counter_role)
	elif _fac_npc_portrait.has_meta(&"hd_counter_role"):
		_fac_npc_portrait.remove_meta(&"hd_counter_role")
	_fac_npc_name.text = npc_name
	set_facility_quote(npc_quote)
	_fac_npc_portrait.texture = npc_portrait if Portraits.is_portrait(npc_portrait) else null
	# A change of speaker can retain the same base texture.
	_fac_npc_portrait.queue_redraw()
	_fac_portrait_frame.visible = _fac_npc_portrait.texture != null
	_fac_npc_name.visible = not npc_name.is_empty()
	if _fac_npc_portrait.has_meta(&"hd_chart_maker"):_fac_npc_portrait.remove_meta(&"hd_chart_maker")
	_mapmaker={"mercator":"story/mercator","ribeiro":"special/ribeiro"}.get(counter_role,"") if npc_portrait==null else ""
	_show_mapmaker=false
	_refresh_mapmaker()


func mark_facility_interaction() -> void:
	_on_room_interaction("", {})


func set_facility_quote(text: String) -> void:
	var quote := text.strip_edges()
	if not _fac_npc_name.text.is_empty():
		quote = quote.trim_prefix(_fac_npc_name.text + "　")
		if _fac_npc_name.text == "港务官":
			quote = quote.trim_prefix("出港所职员　")
	_fac_pages.set_text(quote)
	_refresh_facility_pages()


func _refresh_facility_pages() -> void:
	_fac_pages.reflow(_fac_quote_scroll.size.x, _fac_npc_quote)
	_fac_npc_quote.text = _fac_pages.current_text()
	_fac_page_next.visible = _fac_pages.pages.size() > 1
	_fac_page_next.text = _fac_pages.page_number() + " ▾"


func set_story_notice(text: String) -> void:
	_story_notice.text = text
	_story_notice.tooltip_text = text
	_story_notice.visible = not text.is_empty()


func story_actions() -> VBoxContainer:
	return _story_actions_box


func facility_dock_host() -> HBoxContainer:
	return _fac_dock_row


func active_art() -> TextureRect:
	return _story_room_tex if view_mode == Mode.STORY else _fac_room_tex


func set_facility_tabs(tabs: Array[Dictionary], active_id: String) -> void:
	for c in _fac_tab_row.get_children():
		_fac_tab_row.remove_child(c)
		c.queue_free()
	_has_facility_tabs = not tabs.is_empty()
	_fac_tab_row.visible = _has_facility_tabs and not is_instance_valid(_ledger_content)
	for t in tabs:
		var tid: String = str(t["id"])
		var btn := Button.new()
		btn.text = str(t["label"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size.y = 38
		btn.add_theme_font_size_override("font_size", 12)
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.tooltip_text = btn.text
		if tid == active_id:
			btn.theme_type_variation = "ActiveParchmentButton"
		btn.pressed.connect(func(): tab_selected.emit(tid))
		_fac_tab_row.add_child(btn)


func clear_ledger() -> void:
	for host in [_fac_ledger_body, _fac_right_body, _fac_ledger_footer]:
		for child in host.get_children():
			if child != _ledger_content and child != _split_market_checkout():
				host.remove_child(child)
				child.queue_free()


func left_wing_body() -> VBoxContainer:
	return _fac_ledger_body



## Keep the amount due above the scrolling form.
func ledger_header() -> VBoxContainer:
	var header := VBoxContainer.new()
	header.name = "LedgerTotals"
	var column := _fac_notice_panel.get_parent()
	column.add_child(header)
	column.move_child(header,_fac_notice_panel.get_index()+1)
	return header


func right_wing_body() -> VBoxContainer:
	return _fac_right_body



func ledger_body() -> VBoxContainer:
	return left_wing_body()


func get_ledger_body() -> VBoxContainer:
	return ledger_body()


func get_ledger_footer() -> HBoxContainer:
	return _fac_ledger_footer


func _refresh_room_art() -> void:
	if not _story_room_tex or not _fac_room_tex:
		return
	var art := active_art()
	var has_live_stage := is_instance_valid(_live_stage)
	if has_live_stage:
		if _live_stage.get_parent() != art:
			if _live_stage.tree_exited.is_connected(_on_live_stage_exited):
				_live_stage.tree_exited.disconnect(_on_live_stage_exited)
			if _live_stage.get_parent() != null:
				_live_stage.reparent(art, false)
			else:
				art.add_child(_live_stage)
		# Keep the artwork Control as the CRT host, with the stage drawn under its mask.
		if _live_stage.get_index() != 0:
			art.move_child(_live_stage, 0)
		_live_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if not _live_stage.tree_exited.is_connected(_on_live_stage_exited):
			_live_stage.tree_exited.connect(_on_live_stage_exited, CONNECT_DEFERRED)
	var live_in_story := has_live_stage and view_mode == Mode.STORY
	var live_in_facility := has_live_stage and view_mode == Mode.FACILITY
	_story_room_tex.texture = null if live_in_story else _room_texture
	_fac_room_tex.texture = null if live_in_facility else _room_texture
	_fac_room_backdrop.visible = live_in_facility
	_story_plaque_lbl.text = _live_room_title if live_in_story and not _live_room_title.is_empty() \
		else (_room_art_title if _has_room_artwork else STORY_ROOM_TITLE)
	_fac_plaque_lbl.text = _live_room_title if live_in_facility and not _live_room_title.is_empty() \
		else (_room_art_title if _has_room_artwork else FACILITY_ROOM_TITLE)
	_refresh_stage_chrome()


func _on_live_stage_exited() -> void:
	if is_inside_tree() and (not is_instance_valid(_live_stage) or _live_stage.get_parent() != active_art()):
		clear_live_stage()


func set_md_interface(active: bool) -> void:
	if md_interface == active:
		return
	md_interface = active
	md_detail = false
	_apply_responsive()
	# Move the original live ledgers into one centered sheet. Signal connections,
	# current quantities, item selection and the floor stage survive hot-plugging.
	if active:
		_md_sheet = HBoxContainer.new()
		_md_sheet.name = "MDLedger"
		_md_sheet.add_theme_constant_override("separation", 0)
		_room_columns.get_parent().add_child(_md_sheet)
		_md_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_md_sheet.alignment = BoxContainer.ALIGNMENT_CENTER
		_fac_left_slot.reparent(_md_sheet, false)
		_fac_right_slot.reparent(_md_sheet, false)
	elif is_instance_valid(_md_sheet):
		_fac_left_slot.reparent(_room_columns, false)
		_room_columns.move_child(_fac_left_slot, 0)
		_fac_right_slot.reparent(_room_columns, false)
		_md_sheet.queue_free()
		_md_sheet = null
	for background in [_fac_room_backdrop,find_child("StoryStageBackdrop",true,false),find_child("FacilityWallpaper",true,false)]:
		if is_instance_valid(background):
			background.self_modulate = Color.BLACK if active else Color.WHITE
	for panel in [_fac_ledger_panel,_fac_right_panel,_fac_dialogue,_story_dialogue]:
		if active:
			panel.set_meta("normal_paper",panel.get_theme_stylebox("panel"))
			var paper := Parchment.inset(9,9)
			panel.add_theme_stylebox_override("panel", Parchment.paper() if panel in [_fac_dialogue, _story_dialogue] else paper)
		elif panel.has_meta("normal_paper"):
			panel.add_theme_stylebox_override("panel",panel.get_meta("normal_paper"))
			panel.remove_meta("normal_paper")
	show_md_counter(false)
	_fac_dialogue.get_parent().custom_minimum_size.y = 94 if active else FACILITY_DIALOGUE_HEIGHT
	_fac_npc_name.add_theme_font_size_override("font_size", 16 if active else 14)
	_fac_npc_quote.add_theme_font_size_override("font_size", 16 if active else 13)
	_refresh_facility_pages.call_deferred()
	_top_ribbon.get_parent().visible = not active
	_refresh_stage_chrome()


func _refresh_stage_chrome() -> void:
	if not _fac_dialogue:
		return
	var room := _live_stage as RoomStage
	var moving := is_instance_valid(room) and (room.is_walking() or (
		bool(room.call("is_motion_busy")) if room.has_method("is_motion_busy") else room._wait_left > 0.0))
	var walkable := view_mode == Mode.FACILITY and is_instance_valid(room) and room.has_actor("captain")
	var away := false
	if walkable:
		var cell := room.actor_cell("captain")
		away = not cell.is_equal_approx(Vector2(_counter_cell(room))) and not cell.is_equal_approx(_interaction_cell)
	var story_dialogue := _dialogue_visible and (view_mode != Mode.STORY or not moving)
	if not _story_dialogue.visible and story_dialogue and view_mode == Mode.STORY:
		_focus_story_actions.call_deferred()
	_story_dialogue.visible = story_dialogue
	_fac_dialogue.visible = _dialogue_visible and (view_mode != Mode.FACILITY or (not moving and not away))
	_fac_walk_hint.visible = not md_interface and walkable and not moving and not away
	var at_counter := _wings_visible and not moving and not away
	var explore := md_interface and walkable and not (md_detail and at_counter)
	_fac_left_slot.visible = not explore
	_fac_right_slot.visible = not explore
	_facility_footer.visible = not md_interface or not walkable
	if is_instance_valid(_md_sheet):
		_md_sheet.visible = not explore
		var reserved := float(_fac_dialogue.get_parent().custom_minimum_size.y + 8) if _fac_dialogue.visible else 0.0
		if _md_sheet.offset_bottom != -reserved:
			_md_sheet.offset_bottom = -reserved
	_fac_plaque_lbl.get_parent().visible = not md_interface
	_story_plaque_lbl.get_parent().visible = not md_interface
	# Hold the room at the same scale while its occupants walk to the counter.
	_fac_dialogue.get_parent().visible = not md_interface or walkable or _fac_dialogue.visible
	if md_interface and walkable:
		md_counter_slot.visible=not md_detail
		_fit_md_counter()
	_fac_return_to_counter.visible = away and not moving
	_update_wings(_wings_visible and (view_mode != Mode.FACILITY or (not moving and not away)))


func _update_wings(show_wings: bool) -> void:
	if _fac_ledger_panel.visible == show_wings:
		return
	if _wing_fade and _wing_fade.is_valid():
		_wing_fade.kill()
	_fac_ledger_panel.visible = show_wings
	_fac_right_panel.visible = show_wings
	if show_wings and _facility_stage.is_visible_in_tree():
		_wing_fade = create_tween().set_parallel()
		for wing in [_fac_ledger_panel, _fac_right_panel]:
			wing.modulate.a = 0.0
			_wing_fade.tween_property(wing, "modulate:a", 1.0, 0.15)
	else:
		_fac_ledger_panel.modulate.a = 1.0
		_fac_right_panel.modulate.a = 1.0


func _focus_story_actions() -> void:
	if not _story_dialogue.is_visible_in_tree() or get_viewport().gui_get_focus_owner() != null:
		return
	if _story_page_next.is_visible_in_tree():
		_story_page_next.grab_focus()
		return
	for button: Button in _story_actions_box.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.disabled:
			button.grab_focus()
			return


func _on_room_interaction(_npc_id: String, _info: Dictionary) -> void:
	var room := _live_stage as RoomStage
	if is_instance_valid(room):
		_interaction_cell = room.actor_cell("captain")
		_refresh_stage_chrome()


func _counter_cell(room: RoomStage) -> Vector2i:
	var path: Array = room._room.get("interaction_walk_path", room._room.get("entry_walk_path", []))
	return Vector2i(RoomStage._point(path.back())) if not path.is_empty() else Vector2i(room.actor_cell("captain"))


func _on_facility_floor_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	var room := _live_stage as RoomStage
	if not is_instance_valid(room) or room.has_method("set_free_walk_enabled") \
			or room.is_walking() or not room.has_actor("captain"):
		return
	var pointer: Vector2 = _fac_room_tex.get_global_transform_with_canvas() * event.position
	var pixel: Vector2 = room._room_layer.get_global_transform_with_canvas().affine_inverse() * pointer
	var cell := Vector2i(((pixel - room._grid_origin) / room._tile_size).floor())
	if _walk_facility(room, cell):
		_fac_room_tex.accept_event()


func _return_to_counter() -> void:
	var room := _live_stage as RoomStage
	if is_instance_valid(room) and room.has_actor("captain") and not room.is_walking():
		_walk_facility(room, _counter_cell(room))


func _walk_facility(room: RoomStage, target: Vector2i) -> bool:
	var rows: Array = room._room.get("walkable_bounds", {}).get("rows", [])
	var start := Vector2i(room.actor_cell("captain").round())
	if rows.is_empty() or start == target:
		return false
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, str(rows[0]).length(), rows.size())
	if not grid.region.has_point(start) or not grid.region.has_point(target):
		return false
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	for y in grid.region.size.y:
		for x in grid.region.size.x:
			grid.set_point_solid(Vector2i(x, y), rows[y][x] != ".")
	for actor_id in room._actors:
		var cell := Vector2i(room.actor_cell(actor_id).round())
		if actor_id != "captain" and cell != start and grid.region.has_point(cell):
			grid.set_point_solid(cell)
	var path := grid.get_id_path(start, target)
	if path.is_empty():
		return false
	var steps := [{"op": "walk", "actor": "captain", "path": path}]
	if target == _counter_cell(room):
		steps.append({"op": "face", "actor": "captain", "face": room._room.get("interact_face", "up")})
	room.play_steps(steps)
	_refresh_stage_chrome()
	return true


func _queue_facility_refresh(_child: Node) -> void:
	if not _facility_refresh_pending:
		_facility_refresh_pending = true
		_refresh_facility_sections.call_deferred()


func _refresh_facility_sections() -> void:
	_facility_refresh_pending = false
	if not is_inside_tree():
		return
	# The game assembles its legacy ledger in one pass. Keep menus and their inputs
	# together and move independent counters, summaries and quantity forms as groups.
	for child: Control in _fac_ledger_body.get_children():
		if child.name == "FleetStamp" or child.name == "BankCounter" or child.name == "SupplyCounter":
			child.reparent(_fac_right_body, false)
		elif child is HBoxContainer:
			var amount: SpinBox
			for field in child.get_children():
				if field is SpinBox:
					amount = field
					break
			if amount == null or amount.name not in ["InvestmentAmount", "SailorQuantity", "ChurchDonation", "InnWakeHour"]:
				continue
			var index := child.get_index()
			if amount.name == "InvestmentAmount" and index > 0:
				var summary := _fac_ledger_body.get_child(index - 1)
				if summary is Label:
					summary.reparent(_fac_right_body, false)
			elif amount.name == "SailorQuantity" and index >= 2:
				var caption := _fac_ledger_body.get_child(index - 2)
				var vessel := _fac_ledger_body.get_child(index - 1)
				if caption is Label and vessel.name == "SailorDestination":
					caption.reparent(_fac_right_body, false)
					vessel.reparent(_fac_right_body, false)
			amount.custom_minimum_size.x = minf(amount.custom_minimum_size.x, 104.0)
			child.reparent(_fac_right_body, false)
			if integrated:
				for action: Button in child.find_children("*", "Button", false, false):
					_style_action_tile(action)
	if integrated:
		var bank := _fac_right_body.get_node_or_null("BankCounter")
		if bank:
			var submit := bank.get("submit") as Button
			if submit:
				submit.theme_type_variation = "CrimsonButton"
				_style_action_tile(submit, "icon_bank")
		_tile_legacy_actions(_fac_ledger_body)
		_tile_legacy_actions(_story_actions_box, true)
	if _story_actions_box.get_child_count() == 1:
		var advance := _story_actions_box.get_child(0) as Button
		if advance != null:
			advance.size_flags_horizontal = Control.SIZE_SHRINK_END
			advance.custom_minimum_size = Vector2(104, 40 if _is_touch else 34)
	for host: Control in [_fac_ledger_body, _fac_right_body, _fac_ledger_footer, _story_actions_box]:
		for button: Button in host.find_children("*", "Button", true, false):
			if button.custom_minimum_size.y < 34.0:
				button.custom_minimum_size.y = 34.0


## Group the host's direct actions in place so fields and their callbacks keep their order.
func _tile_legacy_actions(host: VBoxContainer, multiple_only := false) -> void:
	var children := host.get_children()
	if multiple_only and children.filter(
			func(child: Node): return child.get_class() == "Button" and child.visible).size() < 2:
		return
	var grid: GridContainer
	for child in children:
		if child.get_class() != "Button" or not child.visible:
			grid = null
			continue
		if grid == null:
			grid = create_action_tile_grid(host)
			host.move_child(grid, child.get_index())
		var focused: bool = child.has_focus()
		child.reparent(grid, false)
		_style_action_tile(child)
		if focused:
			child.grab_focus()


func _refresh_notice() -> void:
	if not _fac_notice_panel:
		return
	_fac_notice_panel.visible = not _notice_text.is_empty()
	_fac_notice_label.text = _notice_text.replace("\r\n", "\n").replace("\n", "  ·  ")
	_fac_notice_label.tooltip_text = _notice_text
	var tint := InteriorUITheme.COL_SEPIA
	match _notice_kind:
		"success": tint = InteriorUITheme.COL_GREEN
		"warning", "error": tint = InteriorUITheme.COL_CRIMSON
	_fac_notice_label.add_theme_color_override("font_color", tint)


func _refresh_ledger_content() -> void:
	if not _fac_right_body:
		return
	var mounted := is_instance_valid(_ledger_content)
	if mounted:
		_split_market = _ledger_content as Market
		if _split_market == null:
			for child in _ledger_content.get_children():
				if child is Market:
					_split_market = child
					break
		if _ledger_content.get_parent() != _fac_right_body:
			if _ledger_content.get_parent() != null:
				_ledger_content.reparent(_fac_right_body, false)
			else:
				_fac_right_body.add_child(_ledger_content)
		if _split_market:
			_split_market.mount_split_wings(_fac_catalog_host, _fac_right_body)
			_fac_right_body.move_child(_ledger_content, -1)
	_fac_catalog_host.visible = is_instance_valid(_split_market)
	_fac_ledger_scroll.visible = not _fac_catalog_host.visible
	_fac_tab_row.visible = not mounted and _has_facility_tabs
	_fac_ledger_footer.visible = not mounted and not integrated


func _split_market_checkout() -> Control:
	return _split_market._checkout if is_instance_valid(_split_market) else null


func _refresh_equipment() -> void:
	if _equipment_data.is_empty():
		if is_instance_valid(_equipment_layer):
			_close_equipment()
			if top_buttons.has("equipment") and not top_actions.has("equipment"):
				var trigger: Button = top_buttons["equipment"]
				_top_ribbon.remove_child(trigger)
				trigger.queue_free()
				top_buttons.erase("equipment")
		return
	if not top_buttons.has("equipment"):
		var trigger := _add_top_button("equipment", "装备")
		var save_button := top_buttons.get("save") as Button
		if save_button:
			_top_ribbon.move_child(trigger, save_button.get_index())
	top_buttons["equipment"].show()
	if not is_instance_valid(_equipment_layer):
		_equipment_layer = ColorRect.new()
		_equipment_layer.name = "EquipmentOverlay"
		_equipment_layer.color = Color(InteriorUITheme.COL_INK, 0.57)
		_equipment_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_equipment_layer.hide()
		add_child(_equipment_layer)
		var center := CenterContainer.new()
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_equipment_layer.add_child(center)
		_equipment_drawer = Equipment.new()
		_equipment_drawer.closed.connect(_close_equipment)
		_equipment_drawer.action_requested.connect(equipment_action_requested.emit)
		center.add_child(_equipment_drawer)
	_equipment_drawer.populate(_equipment_data)
	if _equipment_layer.visible and get_viewport().gui_get_focus_owner() == null:
		_equipment_drawer.focus_close()


func _open_equipment() -> void:
	_safe_root.process_mode = Node.PROCESS_MODE_DISABLED
	_safe_root.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_equipment_layer.show()
	_equipment_drawer.focus_close()


func _close_equipment() -> void:
	if not _equipment_layer.visible:
		return
	_equipment_layer.hide()
	_safe_root.process_mode = Node.PROCESS_MODE_INHERIT
	_safe_root.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	top_buttons["equipment"].grab_focus()


# ---------------------------------------------------------------------------
# Tree Construction
# ---------------------------------------------------------------------------
func _build_tree() -> void:
	# 1. Warm Candlelit Walnut Drafting Desk Backdrop (Tiled 16-bit Pixel Woodgrain!)
	var desk := TextureRect.new()
	desk.texture = InteriorUITheme.get_tex("bg_walnut_desk")
	desk.stretch_mode = TextureRect.STRETCH_TILE
	desk.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(desk)

	# 2. Safe-Area Margin Root
	_safe_root = MarginContainer.new()
	_safe_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_safe_root)

	var root_col := VBoxContainer.new()
	root_col.add_theme_constant_override("separation", 8)
	_safe_root.add_child(root_col)

	# 3. Compact Top Antique Ribbon (replaces the clunky teal _header!)
	root_col.add_child(_build_top_ribbon())

	# 4. Mode A: Cinematic Story Stage (Full-Width Frame + Bottom Rolled Scroll)
	_story_stage = _build_story_stage()
	_story_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_col.add_child(_story_stage)

	# 5. Centered facility with independent ledger wings and a safe-area dock.
	_facility_stage = _build_facility_stage()
	_facility_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_col.add_child(_facility_stage)

	# 6. S23 Ultra Safe-Area Debug Overlay (F10)
	_overlay_guide = _SafeOverlay.new()
	_overlay_guide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_guide.visible = show_s23u_safe_overlay
	add_child(_overlay_guide)


func _build_top_ribbon() -> PanelContainer:
	var bar := PanelContainer.new()
	bar.custom_minimum_size = Vector2(0, 38)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	bar.add_child(hb)
	_top_ribbon = hb

	_crest = _ic("crest_portugal", 22)
	hb.add_child(_crest)

	_lbl_room_title = _lbl("里斯本 · 皇家交易所", 14, InteriorUITheme.COL_INK)
	hb.add_child(_lbl_room_title)
	_lbl_room_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_lbl_room_title.custom_minimum_size.x = 110
	_lbl_room_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_lbl_room_meta = _lbl("1522年5月17日 14:00 · 约翰·法雷尔", 12, InteriorUITheme.COL_SEPIA)
	hb.add_child(_lbl_room_meta)


	# Live Purse & Fleet Telemetry Strip
	_purse_strip = HBoxContainer.new()
	_purse_strip.add_theme_constant_override("separation", 8)
	hb.add_child(_purse_strip)

	_purse_strip.add_child(_ic("icon_gold", 14))
	_lbl_gold = _lbl("12,480G", 12, InteriorUITheme.COL_CRIMSON)
	_purse_strip.add_child(_lbl_gold)

	_lbl_cargo = _lbl("舱34/120", 12, InteriorUITheme.COL_SEPIA)
	_purse_strip.add_child(_lbl_cargo)

	_purse_strip.add_child(_ic("icon_food", 14))
	_lbl_food = _lbl("24", 12, InteriorUITheme.COL_INK)
	_purse_strip.add_child(_lbl_food)

	_purse_strip.add_child(_ic("icon_water", 14))
	_lbl_water = _lbl("18", 12, InteriorUITheme.COL_INK)
	_purse_strip.add_child(_lbl_water)

	_purse_strip.add_child(_ic("icon_crew", 14))
	_lbl_crew = _lbl("20", 12, InteriorUITheme.COL_INK)
	_purse_strip.add_child(_lbl_crew)

	var labels := top_actions if integrated else {
		"officers": "航海士", "save": "存档", "crt": "像素", "title": "菜单",
	}
	for uid: String in labels:
		_add_top_button(uid, labels[uid])

	return bar


func _add_top_button(id: String, caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 40 if _is_touch else 34
	button.add_theme_font_size_override("font_size", 12)
	if id == "equipment":
		button.add_theme_color_override("font_focus_color", InteriorUITheme.COL_INK)
	button.pressed.connect(func():
		if id == "equipment" and not _equipment_data.is_empty():
			_open_equipment()
		else:
			top_command.emit(id)
	)
	_top_ribbon.add_child(button)
	top_buttons[id] = button
	return button


func _build_story_stage() -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)

	# Upper Full-Width Mahogany & Brass Gallery Frame
	var frame := PanelContainer.new()
	frame.theme_type_variation = "WoodFramePanel"
	frame.add_theme_stylebox_override("panel", _room_frame_style())
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(frame)

	var pic_host := Control.new()
	pic_host.clip_contents = true
	frame.add_child(pic_host)
	pic_host.add_child(_stage_backdrop("StoryStageBackdrop"))

	_story_room_tex = TextureRect.new()
	_story_room_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_story_room_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_story_room_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_story_room_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_story_room_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic_host.add_child(_story_room_tex)

	# Hanging Wooden Signboard top-left inside room
	var plaque := PanelContainer.new()
	plaque.theme_type_variation = "HangingPlaque"
	plaque.position = Vector2(10, 8)
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic_host.add_child(plaque)
	_story_plaque_lbl = _lbl(STORY_ROOM_TITLE, 12, InteriorUITheme.COL_GOLD_HI)
	plaque.add_child(_story_plaque_lbl)

	# The dialogue retains its space when hidden so the actors stay in place.
	var scroll_slot := Control.new()
	scroll_slot.custom_minimum_size.y = STORY_DIALOGUE_HEIGHT
	scroll_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(scroll_slot)
	var scroll := PanelContainer.new()
	scroll.name = "StoryDialogue"
	scroll.theme_type_variation = "ScrollDialoguePanel"
	scroll.add_theme_stylebox_override("panel",
		InteriorUITheme.make_9slice("panel_scroll_rolled", 16, 14, 20, 18, 14, 8, 18, 8))
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll_slot.add_child(scroll)
	_story_dialogue = scroll

	var shb := HBoxContainer.new()
	shb.add_theme_constant_override("separation", 10)
	scroll.add_child(shb)

	# Framed Character Portrait (left)
	var pframe := PanelContainer.new()
	pframe.theme_type_variation = "WoodFramePanel"
	pframe.add_theme_stylebox_override("panel",
		InteriorUITheme.make_9slice("frame_wood_brass_9slice", 10, 10, 10, 10, 4, 5, 4, 5))
	pframe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shb.add_child(pframe)
	_story_portrait_frame = pframe

	_story_portrait = _portrait_rect()
	pframe.add_child(_story_portrait)

	# Dialogue Text Column (center)
	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 2)
	shb.add_child(text_col)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	text_col.add_child(name_row)

	var seal := TextureRect.new()
	seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	seal.texture = InteriorUITheme.get_tex("wax_seal_crimson")
	seal.custom_minimum_size = Vector2(14, 14)
	seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	name_row.add_child(seal)

	_story_speaker_lbl = _lbl("亨利八世", 14, InteriorUITheme.COL_CRIMSON)
	# Keep speaker changes from resizing the entire story column during
	# pagination (Godot 4.5.2 headless, Bordeaux challenge 0446 → 0447).
	_story_speaker_lbl.clip_text = true
	_story_speaker_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_story_speaker_lbl)

	_story_notice = _lbl("", 13, InteriorUITheme.COL_CRIMSON)
	_story_notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_story_notice.size_flags_stretch_ratio = 4.0
	_story_notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_story_notice.hide()
	name_row.add_child(_story_notice)

	var div := TextureRect.new()
	div.texture = InteriorUITheme.get_tex("divider_brass_ornate")
	div.custom_minimum_size = Vector2(0, 9)
	div.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	div.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	div.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_row.add_child(div)

	_story_page_indicator = _lbl("", 12, InteriorUITheme.COL_SEPIA)
	_story_page_indicator.hide()
	name_row.add_child(_story_page_indicator)

	_story_text_lbl = _lbl("", 14, InteriorUITheme.COL_INK)
	_story_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_story_text_lbl.clip_text = true
	_story_text_lbl.add_theme_constant_override("line_spacing", 1)
	_story_words = ScrollContainer.new()
	_story_words.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_story_words.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_story_words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text_col.add_child(_story_words)
	_story_text_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_story_text_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_story_words.add_child(_story_text_lbl)

	# Right Choices / Continue Column
	var action_column := VBoxContainer.new()
	action_column.alignment = BoxContainer.ALIGNMENT_CENTER
	action_column.custom_minimum_size.x = 232
	shb.add_child(action_column)

	_story_actions_box = VBoxContainer.new()
	_story_actions_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_story_actions_box.add_theme_constant_override("separation", 2)
	_story_action_scroll = ScrollContainer.new()
	_story_action_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_story_action_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_story_action_scroll.follow_focus = true
	action_column.add_child(_story_action_scroll)
	_story_actions_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_story_actions_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_story_action_scroll.add_child(_story_actions_box)
	_story_actions_box.child_entered_tree.connect(_queue_facility_refresh)

	_story_page_next = Button.new()
	_story_page_next.name = "StoryPageNext"
	_story_page_next.text = "继续 ▶"
	_story_page_next.theme_type_variation = "CrimsonButton"
	_story_page_next.custom_minimum_size = Vector2(114, 44)
	_story_page_next.size_flags_horizontal = Control.SIZE_SHRINK_END
	_story_page_next.pressed.connect(_run_story_choice.bind(Callable()))
	_story_page_next.hide()
	action_column.add_child(_story_page_next)
	_story_words.resized.connect(_refresh_story_pages)

	return vb


func _build_facility_stage() -> VBoxContainer:
	var facility := VBoxContainer.new()
	facility.add_theme_constant_override("separation", 8)
	var hall := Control.new()
	hall.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	facility.add_child(hall)
	var wallpaper := _stage_backdrop("FacilityWallpaper")
	wallpaper.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	hall.add_child(wallpaper)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", WING_GAP)
	columns.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hall.add_child(columns)
	_room_columns = columns

	_fac_left_slot = _build_wing_slot(columns)
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 8)
	columns.add_child(center)
	_fac_right_slot = _build_wing_slot(columns)
	_build_facility_room(center)
	_build_facility_wings()
	_facility_footer = _build_facility_dock()
	facility.add_child(_facility_footer)
	return facility


func _build_wing_slot(columns: HBoxContainer) -> Control:
	var slot := Control.new()
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.clip_contents = true
	columns.add_child(slot)
	return slot


func _fit_md_counter() -> void:
	if md_counter_slot.visible:
		md_counter_slot.custom_minimum_size.x = clampf(_counter_row.size.x * 0.24, 216, 256)


func show_md_counter(active: bool) -> void:
	md_counter_slot.visible = md_interface and (active or (view_mode==Mode.FACILITY and not md_detail and is_instance_valid(_live_stage) and _live_stage.has_actor("captain")))
	_fit_md_counter()


func _build_facility_room(center: VBoxContainer) -> void:
	var rframe := PanelContainer.new()
	rframe.name = "FacilityRoomFrame"
	rframe.theme_type_variation = "WoodFramePanel"
	rframe.add_theme_stylebox_override("panel", _room_frame_style())
	rframe.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_counter_row = HBoxContainer.new()
	_counter_row.name = "RoomAndServices"
	_counter_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_counter_row.add_theme_constant_override("separation", 10)
	center.add_child(_counter_row)
	rframe.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_counter_row.add_child(rframe)
	md_counter_slot = Control.new()
	md_counter_slot.name = "MDServiceColumn"
	md_counter_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	md_counter_slot.clip_contents = true
	md_counter_slot.hide()
	_counter_row.add_child(md_counter_slot)
	_counter_row.resized.connect(_fit_md_counter)

	var rhost := Control.new()
	rhost.clip_contents = true
	rframe.add_child(rhost)
	_fac_room_backdrop = _stage_backdrop("FacilityStageBackdrop")
	_fac_room_backdrop.hide()
	rhost.add_child(_fac_room_backdrop)

	_fac_room_tex = TextureRect.new()
	_fac_room_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fac_room_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fac_room_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_fac_room_tex.mouse_filter = Control.MOUSE_FILTER_STOP
	_fac_room_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_fac_room_tex.gui_input.connect(_on_facility_floor_input)
	rhost.add_child(_fac_room_tex)

	var rplaque := PanelContainer.new()
	rplaque.theme_type_variation = "HangingPlaque"
	rplaque.position = Vector2(8, 6)
	rplaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rhost.add_child(rplaque)
	_fac_plaque_lbl = _lbl(FACILITY_ROOM_TITLE, 12, InteriorUITheme.COL_GOLD_HI)
	rplaque.add_child(_fac_plaque_lbl)

	var dialogue_slot := Control.new()
	dialogue_slot.custom_minimum_size.y = FACILITY_DIALOGUE_HEIGHT
	dialogue_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(dialogue_slot)
	var npc_scroll := PanelContainer.new()
	npc_scroll.name = "FacilityDialogue"
	npc_scroll.theme_type_variation = "ScrollDialoguePanel"
	npc_scroll.add_theme_stylebox_override("panel",
		InteriorUITheme.make_9slice("panel_scroll_rolled", 16, 14, 20, 18, 12, 8, 14, 8))
	npc_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dialogue_slot.add_child(npc_scroll)
	_fac_dialogue = npc_scroll

	var nhb := HBoxContainer.new()
	nhb.add_theme_constant_override("separation", 10)
	npc_scroll.add_child(nhb)

	var pbox := PanelContainer.new()
	pbox.theme_type_variation = "InsetPanel"
	pbox.add_theme_stylebox_override("panel",
		InteriorUITheme.make_9slice("panel_parchment_inset", 8, 8, 8, 8, 2, 2, 2, 2))
	pbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nhb.add_child(pbox)
	_fac_portrait_frame = pbox

	_fac_npc_portrait = _portrait_rect()
	pbox.add_child(_fac_npc_portrait)

	var nvb := VBoxContainer.new()
	nvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nvb.add_theme_constant_override("separation", 2)
	nhb.add_child(nvb)

	var heading := HBoxContainer.new()
	nvb.add_child(heading)
	_fac_npc_name = _lbl("交易所老板", 14, InteriorUITheme.COL_CRIMSON)
	_fac_npc_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(_fac_npc_name)

	_fac_page_next = Button.new()
	_fac_page_next.name = "FacilityQuoteNext"
	_fac_page_next.accessibility_name = "下一页问候"
	_fac_page_next.add_theme_font_size_override("font_size", 12)
	var page_style := StyleBoxFlat.new()
	page_style.bg_color = InteriorUITheme.COL_BRASS
	page_style.set_content_margin(SIDE_LEFT, 5)
	page_style.set_content_margin(SIDE_RIGHT, 5)
	for state in ["normal", "hover", "focus", "pressed"]:
		_fac_page_next.add_theme_stylebox_override(state, page_style)
	_fac_page_next.pressed.connect(func():
		_fac_pages.show_page((_fac_pages.current + 1) % _fac_pages.pages.size())
		_refresh_facility_pages())
	_fac_page_next.hide()
	heading.add_child(_fac_page_next)

	_fac_npc_quote = _lbl("", 13, InteriorUITheme.COL_INK)
	_fac_npc_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fac_npc_quote.clip_text = true
	_fac_npc_quote.add_theme_constant_override("line_spacing", 1)
	_fac_quote_scroll = ScrollContainer.new()
	_fac_quote_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_fac_quote_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_fac_quote_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nvb.add_child(_fac_quote_scroll)
	_fac_npc_quote.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fac_npc_quote.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_fac_quote_scroll.add_child(_fac_npc_quote)
	_fac_quote_scroll.resized.connect(_refresh_facility_pages)


func _build_facility_dock() -> HBoxContainer:
	var footer := HBoxContainer.new()
	footer.custom_minimum_size.y = 48
	_fac_walk_hint = _lbl("点按地板漫步", 13, InteriorUITheme.COL_GOLD_HI)
	_fac_walk_hint.hide()
	footer.add_child(_fac_walk_hint)
	_fac_return_to_counter = Button.new()
	_fac_return_to_counter.text = "回柜台"
	_fac_return_to_counter.custom_minimum_size = Vector2(90, 40)
	_fac_return_to_counter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fac_return_to_counter.pressed.connect(_return_to_counter)
	_fac_return_to_counter.hide()
	footer.add_child(_fac_return_to_counter)
	footer.add_spacer(false)
	_fac_dock_row = HBoxContainer.new()
	_fac_dock_row.add_theme_constant_override("separation", 4)
	footer.add_child(_fac_dock_row)

	var dock_items := [
		{"id": "back",     "label": "返回", "icon": "icon_enter",    "crimson": false},
		{"id": "quicknav", "label": "速行", "icon": "icon_quicknav", "crimson": false},
		{"id": "fleet",    "label": "船队", "icon": "icon_fleet",    "crimson": false},
		{"id": "logbook",  "label": "日志", "icon": "icon_logbook",  "crimson": false},
		{"id": "sail",     "label": "出航", "icon": "icon_sail",     "crimson": true},
	]
	for item: Dictionary in ([] if integrated else dock_items):
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(54, 50)
		if item["crimson"]:
			btn.theme_type_variation = "CrimsonButton"
		var bid: String = item["id"]
		btn.pressed.connect(func(): dock_command.emit(bid))
		_fac_dock_row.add_child(btn)
		_fac_dock_buttons.append(btn)

		var bv := VBoxContainer.new()
		bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bv.alignment = BoxContainer.ALIGNMENT_CENTER
		bv.add_theme_constant_override("separation", 2)
		bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(bv)

		var ic := _ic(item["icon"], 16)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bv.add_child(ic)

		var lb := _lbl(item["label"], 12, InteriorUITheme.COL_PAPER_HI if item["crimson"] else InteriorUITheme.COL_INK)
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bv.add_child(lb)
	return footer


func _build_facility_wings() -> void:
	_fac_ledger_panel = _build_wing_panel(_fac_left_slot, "LeftWing")
	_fac_right_panel = _build_wing_panel(_fac_right_slot, "RightWing")
	var lvb := _fac_ledger_panel.get_child(0) as VBoxContainer
	var rvb := _fac_right_panel.get_child(0) as VBoxContainer

	var lhdr := HBoxContainer.new()
	lhdr.add_theme_constant_override("separation", 8)
	lvb.add_child(lhdr)

	_fac_ledger_icon = _ic("icon_market", 20)
	lhdr.add_child(_fac_ledger_icon)

	var ltxt := VBoxContainer.new()
	ltxt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ltxt.add_theme_constant_override("separation", 0)
	lhdr.add_child(ltxt)

	_fac_ledger_title = _lbl("里斯本 · 皇家交易所账簿", 15, InteriorUITheme.COL_INK)
	ltxt.add_child(_fac_ledger_title)
	_fac_ledger_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fac_ledger_sub = _lbl("商业度 840 · 物价指数 102% · 尚无免税证", 11, InteriorUITheme.COL_SEPIA)
	ltxt.add_child(_fac_ledger_sub)
	_fac_ledger_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var lseal := TextureRect.new()
	lseal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lseal.texture = InteriorUITheme.get_tex("wax_seal_crimson")
	lseal.custom_minimum_size = Vector2(24, 24)
	lseal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lhdr.add_child(lseal)

	var ldiv := _ic("divider_brass_ornate", 9)
	ldiv.custom_minimum_size.x = 0.0
	ldiv.stretch_mode = TextureRect.STRETCH_SCALE
	lvb.add_child(ldiv)

	_fac_tab_row = HBoxContainer.new()
	_fac_tab_row.add_theme_constant_override("separation", 4)
	lvb.add_child(_fac_tab_row)
	_fac_tab_row.hide()
	_fac_ledger_scroll = _wing_scroll(lvb)
	_fac_ledger_body = _wing_body(_fac_ledger_scroll, "LeftWingBody")
	_fac_ledger_body.child_entered_tree.connect(_queue_facility_refresh)
	_fac_catalog_host = VBoxContainer.new()
	_fac_catalog_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_fac_catalog_host.hide()
	lvb.add_child(_fac_catalog_host)

	_fac_notice_panel = PanelContainer.new()
	_fac_notice_panel.name = "LedgerNotice"
	var notice_style := StyleBoxFlat.new()
	notice_style.bg_color = InteriorUITheme.COL_PAPER_LT.lerp(InteriorUITheme.COL_BRASS, 0.27)
	notice_style.border_color = InteriorUITheme.COL_BRASS
	notice_style.set_border_width_all(1)
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		notice_style.set_content_margin(side, 8)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		notice_style.set_content_margin(side, 3)
	_fac_notice_panel.add_theme_stylebox_override("panel", notice_style)
	rvb.add_child(_fac_notice_panel)
	_fac_notice_label = _lbl("", 12, InteriorUITheme.COL_SEPIA)
	_fac_notice_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_fac_notice_panel.add_child(_fac_notice_label)
	_fac_notice_panel.hide()

	_fac_right_body = _wing_body(_wing_scroll(rvb), "RightWingBody")
	_fac_right_body.child_entered_tree.connect(_queue_facility_refresh)
	_fac_ledger_footer = HBoxContainer.new()
	_fac_ledger_footer.alignment = BoxContainer.ALIGNMENT_END
	_fac_ledger_footer.add_theme_constant_override("separation", 6)
	rvb.add_child(_fac_ledger_footer)
	_fac_ledger_footer.child_entered_tree.connect(_queue_facility_refresh)
	_fac_ledger_footer.visible = not integrated


func _build_wing_panel(slot: Control, panel_name: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = panel_name
	panel.theme_type_variation = "LedgerPanel"
	panel.add_theme_stylebox_override("panel", InteriorUITheme.make_9slice("panel_ledger_page", 22, 16, 16, 16, 18, 12, 12, 12))
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	slot.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	panel.add_child(body)
	return panel


func _wing_scroll(parent: Container) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	parent.add_child(scroll)
	return scroll


func _wing_body(scroll: ScrollContainer, body_name: String) -> VBoxContainer:
	var body := VBoxContainer.new()
	body.name = body_name
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	scroll.add_child(body)
	return body


func _stage_backdrop(node_name: String) -> TextureRect:
	var backing := TextureRect.new()
	backing.name = node_name
	backing.texture = InteriorUITheme.get_tex("stage_curtain")
	backing.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return backing


func _room_frame_style() -> StyleBoxTexture:
	return InteriorUITheme.make_9slice("frame_wood_brass_9slice", 14, 14, 14, 14, 10, 6, 10, 6)


# ---------------------------------------------------------------------------
# Dual-Screen Responsive Adaptation (PC 16:9 <-> Samsung S23 Ultra 19.3:9)
# ---------------------------------------------------------------------------
func _apply_responsive() -> void:
	var vp := get_viewport_rect().size
	var metrics := Layout.compute(vp, int(layout_profile))
	_is_touch = metrics.is_touch_profile
	_safe_insets = Vector4(metrics.safe_left, metrics.safe_top, metrics.safe_right, metrics.safe_bottom)
	# Recover twelve layout pixels for 208-line interiors without moving
	# the clerk's counter, trimming the art or reducing the dialogue area.
	var compact := md_interface and MDGrid.enabled(self) and not _is_touch
	if compact:
		_safe_insets.y = maxf(4.0, _safe_insets.y - 4.0)
		_safe_insets.w = maxf(4.0, _safe_insets.w - 4.0)
	if is_instance_valid(_counter_row):
		_counter_row.get_parent().add_theme_constant_override("separation", 4 if compact else 8)
	for btn in _fac_dock_buttons:
		btn.custom_minimum_size = Vector2(50, 56) if _is_touch else Vector2(46, 48)
	for btn: Button in top_buttons.values():
		btn.custom_minimum_size.y = 40 if _is_touch else 34
	for content: _ActionTileContent in find_children("ActionTileContent", "VBoxContainer", true, false):
		content.set_touch_profile(_is_touch)
	# Equal outer margins and fixed wing slots lock the room to the viewport axis.
	var side_inset := ceili(maxf(_safe_insets.x, _safe_insets.z))
	var safe_width := vp.x - 2 * side_inset
	var wing_width := floorf(maxf(0.0, (safe_width * 0.58 - 2 * WING_GAP) * 0.5))
	_fac_left_slot.custom_minimum_size.x = wing_width
	_fac_right_slot.custom_minimum_size.x = wing_width
	_fac_dock_row.custom_minimum_size.x = wing_width

	_safe_root.add_theme_constant_override("margin_left", side_inset)
	_safe_root.add_theme_constant_override("margin_top", ceili(_safe_insets.y))
	_safe_root.add_theme_constant_override("margin_right", side_inset)
	_safe_root.add_theme_constant_override("margin_bottom", ceili(_safe_insets.w))

	_overlay_guide.insets = _safe_insets
	_overlay_guide.is_s23u = _is_touch
	_overlay_guide.queue_redraw()


func _portrait_rect() -> TextureRect:
	var rect := TextureRect.new()
	rect.custom_minimum_size = Vector2(Portraits.SIZE)
	rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _lbl(txt: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l


func _ic(icon_name: String, sz: int) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = InteriorUITheme.get_tex(icon_name)
	tr.custom_minimum_size = Vector2(sz, sz)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return tr


## Keep existing line breaks where they fit. Otherwise let the text server reflow
## the whole turn using its Unicode word, punctuation and grapheme boundaries.
static func paginate_dialogue(raw_text: String, max_width: float, font: Font, font_size: int,
		max_lines: int = 2) -> Array[String]:
	var source := StoryPlayer.dialogue_with_line_breaks(raw_text)
	if source.is_empty():
		return [""]
	max_lines = maxi(1, max_lines)
	var paragraph := TextParagraph.new()
	paragraph.width = maxf(1.0, max_width)
	paragraph.break_flags = DIALOGUE_BREAK_FLAGS
	paragraph.add_string(source, font, font_size)
	if source.contains("\n") and paragraph.get_line_count() > max_lines:
		source = StoryPlayer.join_dialogue_lines(source)
		paragraph.clear()
		paragraph.add_string(source, font, font_size)

	var pages: Array[String] = []
	var lines := PackedStringArray()
	for i in paragraph.get_line_count():
		var span := paragraph.get_line_range(i)
		lines.append(source.substr(span.x, span.y - span.x).strip_edges())
		if lines.size() == max_lines:
			pages.append("\n".join(lines))
			lines.clear()
	if not lines.is_empty():
		pages.append("\n".join(lines))
	return pages


static func _fmt_int(n: int) -> String:
	var s := str(n)
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		if c > 0 and c % 3 == 0:
			out = "," + out
		out = s[i] + out
		c += 1
	return out


class _DialoguePages:
	var pages: Array[String] = [""]
	var current := 0
	var _text := ""
	var _width := -1.0
	var _reading_offset := 0

	func set_text(text: String) -> void:
		_text = StoryPlayer.dialogue_with_line_breaks(text)
		_width = -1.0
		_reading_offset = 0
		current = 0
		pages.assign([""])

	func reflow(available_width: float, label: Label) -> void:
		# Leave room for pixel rounding and glyph overhang at the parchment edge.
		var width := floorf(available_width) - 2.0
		if width <= 0.0 or width == _width:
			return
		_width = width
		pages = InteriorView.paginate_dialogue(_text, width, label.get_theme_font("font"),
			label.get_theme_font_size("font_size"))
		current = 0
		var offset := _reading_offset
		while has_next():
			var length := _reading_length(pages[current])
			if offset < length:
				break
			offset -= length
			current += 1

	func show_page(index: int) -> void:
		current = index
		_reading_offset = 0
		for i in current:
			_reading_offset += _reading_length(pages[i])

	func current_text() -> String:
		if pages.size() == 1 and not _text.contains("\n"):
			return _text
		return pages[current]

	func has_next() -> bool:
		return current + 1 < pages.size()

	func page_number() -> String:
		return "%d/%d" % [current + 1, pages.size()]

	static func _reading_length(text: String) -> int:
		return text.replace("\n", "").replace(" ", "").replace("\t", "").length()


class _ActionTileContent extends VBoxContainer:
	const PAD_X := 8
	const PAD_Y := 5
	const LINE_SPACING := -3

	var _button: Button
	var _icon: TextureRect
	var _title: Label
	var _subtitle: Label
	var _icon_key: String
	var _subtitle_override: String
	var _last_caption: String
	var _last_icon: Texture2D
	var _touch := false
	var _compact_story: bool

	func _init(button: Button, title_font: Font, icon_key: String, subtitle: String, compact_story: bool) -> void:
		name = "ActionTileContent"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_theme_constant_override("separation", 1)
		_button = button
		_icon_key = icon_key
		_subtitle_override = subtitle
		_compact_story = compact_story
		var primary := button.theme_type_variation == &"CrimsonButton"

		_icon = TextureRect.new()
		_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		add_child(_icon)

		_title = Label.new()
		_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_title.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_title.max_lines_visible = 2
		_title.add_theme_constant_override("line_spacing", LINE_SPACING)
		_title.add_theme_font_override("font", title_font)
		_title.add_theme_color_override("font_color", InteriorUITheme.COL_PAPER_HI if primary else InteriorUITheme.COL_INK)
		add_child(_title)

		_subtitle = Label.new()
		_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_subtitle.add_theme_color_override("font_color",
			InteriorUITheme.COL_GOLD_HI if primary else InteriorUITheme.COL_BRONZE.darkened(0.16))
		add_child(_subtitle)
		button.draw.connect(_refresh_caption)

	func set_touch_profile(touch: bool) -> void:
		_touch = touch
		_button.custom_minimum_size = ACTION_TILE_TOUCH if touch else ACTION_TILE_PC
		_icon.custom_minimum_size = Vector2(22, 22) if touch else Vector2(19, 19)
		if _compact_story:
			_button.custom_minimum_size = Vector2(108 if touch else 96, 64)
			_icon.custom_minimum_size = Vector2(18, 18)
		_refresh_caption(true)

	func _refresh_caption(force := false) -> void:
		if not force and _button.text == _last_caption and _button.icon == _last_icon:
			return
		_last_caption = _button.text
		_last_icon = _button.icon
		var caption := _last_caption.strip_edges()
		var bottom := _subtitle_override
		if bottom.is_empty() and "·" in caption:
			var parts := caption.split("·", true, 1)
			caption = parts[0].strip_edges()
			bottom = parts[1].strip_edges()
			# Night-shop captions put their badge before the item name.
			if caption == "秘宝":
				caption = bottom
				bottom = "秘宝"
		caption = caption.replace("\n", " ")
		_button.accessibility_name = _last_caption if _subtitle_override.is_empty() else "%s · %s" % [_last_caption, bottom]
		_button.tooltip_text = _button.accessibility_name
		_icon.texture = _resolve_icon(caption)
		_title.text = caption
		_subtitle.text = bottom.replace("\n", " ")
		_subtitle.visible = not bottom.is_empty()

		var width := _button.custom_minimum_size.x - 2 * PAD_X
		var height := _button.custom_minimum_size.y - 2 * PAD_Y - _icon.custom_minimum_size.y - 1
		if _subtitle.visible:
			var font := _subtitle.get_theme_font("font")
			var font_size := 12 if _touch else 11
			while font_size > 1 and font.get_string_size(_subtitle.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
				font_size -= 1
			_subtitle.add_theme_font_size_override("font_size", font_size)
			height -= ceilf(font.get_height(font_size)) + 1
		_fit_title(width, height)

	func _fit_title(width: float, height: float) -> void:
		var font := _title.get_theme_font("font")
		var single_line_size := 13 if _touch else 12
		var max_lines := 1 if font.get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, single_line_size).x <= width else 2
		var paragraph := TextParagraph.new()
		paragraph.width = width
		paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		for font_size in range(16 if _touch else 15, 0, -1):
			paragraph.clear()
			paragraph.add_string(_title.text, font, font_size)
			var lines := paragraph.get_line_count()
			var height_used := lines * ceilf(font.get_height(font_size)) + maxi(0, lines - 1) * LINE_SPACING
			if (lines <= max_lines and height_used <= height) or font_size == 1:
				_title.add_theme_font_size_override("font_size", font_size)
				return

	func _resolve_icon(caption: String) -> Texture2D:
		var explicit := InteriorUITheme.get_tex(_icon_key) if not _icon_key.is_empty() else _last_icon
		if explicit:
			return explicit
		for key: String in ACTION_ICONS:
			for keyword: String in ACTION_ICONS[key]:
				if keyword in caption:
					return InteriorUITheme.get_tex(key)
		return InteriorUITheme.get_tex("icon_talk")


class _SafeOverlay extends Control:
	var insets: Vector4 = Vector4(34, 10, 26, 14)
	var is_s23u: bool = false

	func _draw() -> void:
		var r := Rect2(
			Vector2(insets.x, insets.y),
			Vector2(size.x - insets.x - insets.z, size.y - insets.y - insets.w)
		)
		draw_rect(r, Color(0.95, 0.78, 0.28, 0.85), false, 1.5)
		if is_s23u:
			var cam := Vector2(15.0, size.y * 0.5)
			draw_circle(cam, 9.0, Color(0.05, 0.05, 0.06, 0.95))
			draw_arc(cam, 9.5, 0.0, TAU, 24, Color(0.95, 0.35, 0.30, 0.9), 1.5)
			draw_rect(Rect2(Vector2(size.x * 0.5 - 70.0, size.y - 6.0), Vector2(140.0, 3.0)), Color(1.0, 1.0, 1.0, 0.55), true)
