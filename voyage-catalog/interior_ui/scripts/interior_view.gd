extends Control
class_name InteriorView

## Uncharted Waters 2 (MD Remake) - Aged-Parchment Building Interior UI
## Replaces the dark-teal split placeholder with two authentic 16th-century modes:
##   1. Mode.STORY    : Full-width Mahogany & Brass Gallery Frame + Full-Width Curled
##                      Parchment Dialogue Scroll (zero empty right sidebar, zero floating dock overlap!)
##   2. Mode.FACILITY : Left Mahogany Room Frame + Proprietor Rolled Speech Scroll +
##                      Clean Non-Overlapping 5-Button Dock | Right Full-Height Leather-Bound
##                      High-Density Aged-Parchment Ledger (tabs, tables, gauges, counters).
##
## Dual-adapted for PC 16:9 (960x540) and Samsung Galaxy S23 Ultra 19.3:9 (1158x540 + safe areas).

const Layout := preload("res://port_ui/scripts/responsive_layout.gd")
const Portraits := preload("res://character_portraits.gd")
const Equipment := preload("res://interior_ui/scripts/equipment_drawer.gd")
const STORY_ROOM_TITLE := "伦敦王宫 · 谒见厅"
const FACILITY_ROOM_TITLE := "里斯本 · 交易所"

signal dock_command(id: String)
signal top_command(id: String)
signal story_advance_requested()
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
var _story_room_tex: TextureRect
var _story_plaque_lbl: Label
var _story_portrait: TextureRect
var _story_speaker_lbl: Label
var _story_text_lbl: Label
var _story_actions_box: VBoxContainer
var _story_tri: TextureRect
var _story_words: ScrollContainer
var _story_notice: Label
var _story_portrait_frame: PanelContainer
var _fac_portrait_frame: PanelContainer
var _fac_art_ratio: AspectRatioContainer
var _fac_quote_scroll: ScrollContainer
var _fac_ledger_scroll: ScrollContainer

# Mode B: Facility High-Density Split Containers
var _facility_stage: HBoxContainer
var _fac_left_col: VBoxContainer
var _fac_room_tex: TextureRect
var _fac_plaque_lbl: Label
var _fac_npc_portrait: TextureRect
var _fac_npc_name: Label
var _fac_npc_quote: Label
var _fac_dock_row: HBoxContainer
var _fac_dock_buttons: Array[Button] = []

var _fac_ledger_panel: PanelContainer
var _fac_ledger_icon: TextureRect
var _fac_ledger_title: Label
var _fac_ledger_sub: Label
var _fac_notice_panel: PanelContainer
var _fac_notice_label: Label
var _fac_ledger_divider: TextureRect
var _notice_text: String
var _notice_kind := "info"
var _fac_tab_row: HBoxContainer
var _has_facility_tabs := false
var _fac_ledger_body: VBoxContainer
var _fac_ledger_footer: HBoxContainer
var _fac_content_host: VBoxContainer
var _ledger_content: Control

var _blink_t: float = 0.0
var _is_touch: bool = false
var _safe_insets: Vector4 = Vector4.ZERO # L, T, R, B


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_theme_ref = InteriorUITheme.build_theme()
	theme = _theme_ref
	_build_tree()
	set_mode(view_mode)
	_refresh_notice()
	_refresh_ledger_content()
	_refresh_equipment()
	_apply_responsive()
	get_viewport().size_changed.connect(_apply_responsive)


func _process(delta: float) -> void:
	_blink_t += delta * 3.8
	if _story_tri:
		_story_tri.modulate.a = 1.0 if int(_blink_t) % 2 == 0 else 0.35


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
		KEY_SPACE, KEY_ENTER:
			if view_mode == Mode.STORY and not integrated:
				story_advance_requested.emit()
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
	_live_room_title = room_title
	_refresh_room_art()


## Detach the stage so its host can reuse or free it.
func clear_live_stage() -> void:
	var stage := _live_stage
	_live_stage = null
	_live_room_title = ""
	if is_instance_valid(stage):
		if stage.tree_exited.is_connected(_on_live_stage_exited):
			stage.tree_exited.disconnect(_on_live_stage_exited)
		var parent := stage.get_parent()
		if parent != null and (parent == _story_room_tex or parent == _fac_room_tex):
			parent.remove_child(stage)
	_refresh_room_art()


## A receipt under the facility ledger heading. The facility dialogue is independent.
func set_notice(text: String, kind: String = "info") -> void:
	_notice_text = text
	_notice_kind = kind
	_refresh_notice()


## A full-height ledger panel with its own scrolling. Pass null to recover the legacy body.
func set_ledger_content(content: Control) -> void:
	if _fac_content_host and is_instance_valid(_ledger_content) and _ledger_content != content \
			and _ledger_content.get_parent() == _fac_content_host:
		_fac_content_host.remove_child(_ledger_content)
	_ledger_content = content
	_refresh_ledger_content()


## A snapshot for the optional 装备 ribbon command. Actions are forwarded to the host.
func set_equipment_data(data: Dictionary) -> void:
	_equipment_data = data.duplicate(true)
	if _top_ribbon:
		_refresh_equipment()


## Mode A: Story dialogue with automatic " / " -> newline cleaning
func set_story_dialogue(speaker: String, raw_text: String, portrait: Texture2D, choices: Array[Dictionary] = [], show_default := true) -> void:
	set_mode(Mode.STORY)
	_story_speaker_lbl.text = speaker
	_story_text_lbl.text = InteriorUITheme.clean_dialogue_text(raw_text)
	_story_portrait.texture = portrait if Portraits.is_portrait(portrait) else null
	_story_portrait_frame.visible = _story_portrait.texture != null
	_story_words.set_deferred("scroll_vertical", 0)

	for c in _story_actions_box.get_children():
		_story_actions_box.remove_child(c)
		c.queue_free()

	if choices.is_empty() and show_default:
		var cont := Button.new()
		cont.theme_type_variation = "CrimsonButton"
		cont.text = "继续 ▶"
		cont.custom_minimum_size = Vector2(114, 44 if _is_touch else 38)
		cont.pressed.connect(func(): story_advance_requested.emit())
		_story_actions_box.add_child(cont)
	else:
		for i in choices.size():
			var ch: Dictionary = choices[i]
			var btn := Button.new()
			if i == 0:
				btn.theme_type_variation = "CrimsonButton"
			btn.text = str(ch.get("label", "确认"))
			btn.custom_minimum_size = Vector2(124, 42 if _is_touch else 34)
			var cb: Callable = ch.get("callback", Callable())
			if cb.is_valid():
				btn.pressed.connect(cb)
			_story_actions_box.add_child(btn)


## Mode B: High-density facility business setup
func set_facility_header(icon_name: String, title: String, subtitle: String, npc_name: String, npc_quote: String, npc_portrait: Texture2D) -> void:
	set_mode(Mode.FACILITY)
	_fac_ledger_icon.texture = InteriorUITheme.get_tex(icon_name)
	_fac_ledger_title.text = title
	_fac_ledger_sub.text = subtitle
	_fac_ledger_sub.visible = not subtitle.is_empty()
	_fac_npc_name.text = npc_name
	set_facility_quote(npc_quote)
	_fac_npc_portrait.texture = npc_portrait if Portraits.is_portrait(npc_portrait) else null
	_fac_portrait_frame.visible = _fac_npc_portrait.texture != null
	_fac_npc_name.visible = not npc_name.is_empty()


func set_facility_quote(text: String) -> void:
	var quote := InteriorUITheme.clean_dialogue_text(text)
	if not _fac_npc_name.text.is_empty():
		quote = quote.trim_prefix(_fac_npc_name.text + "　")
	_fac_npc_quote.text = quote
	_fac_quote_scroll.set_deferred("scroll_vertical", 0)


func set_story_notice(text: String) -> void:
	_story_notice.text = text
	_story_notice.visible = not text.is_empty()


func story_actions() -> VBoxContainer:
	return _story_actions_box


func facility_dock_host() -> HBoxContainer:
	return _fac_dock_row


func active_art() -> TextureRect:
	return _story_room_tex if view_mode == Mode.STORY else _fac_room_tex


func set_facility_tabs(tabs: Array[Dictionary], active_id: String) -> void:
	for c in _fac_tab_row.get_children():
		c.queue_free()
	_has_facility_tabs = not tabs.is_empty()
	_fac_tab_row.visible = _has_facility_tabs and not _fac_content_host.visible
	for t in tabs:
		var tid: String = str(t["id"])
		var btn := Button.new()
		btn.text = str(t["label"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 34 if _is_touch else 28)
		if tid == active_id:
			btn.theme_type_variation = "ActiveParchmentButton"
		btn.pressed.connect(func(): tab_selected.emit(tid))
		_fac_tab_row.add_child(btn)


func clear_ledger() -> void:
	for c in _fac_ledger_body.get_children():
		c.queue_free()
	for c in _fac_ledger_footer.get_children():
		c.queue_free()


func get_ledger_body() -> VBoxContainer:
	return _fac_ledger_body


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


func _on_live_stage_exited() -> void:
	if is_inside_tree() and (not is_instance_valid(_live_stage) or _live_stage.get_parent() != active_art()):
		clear_live_stage()


func _refresh_notice() -> void:
	if not _fac_notice_panel:
		return
	_fac_notice_panel.visible = not _notice_text.is_empty()
	_fac_ledger_divider.visible = _notice_text.is_empty()
	_fac_notice_label.text = _notice_text.replace("\r\n", "\n").replace("\n", "  ·  ")
	_fac_notice_label.tooltip_text = _notice_text
	var tint := InteriorUITheme.COL_SEPIA
	match _notice_kind:
		"success": tint = InteriorUITheme.COL_GREEN
		"warning", "error": tint = InteriorUITheme.COL_CRIMSON
	_fac_notice_label.add_theme_color_override("font_color", tint)


func _refresh_ledger_content() -> void:
	if not _fac_content_host:
		return
	var mounted := is_instance_valid(_ledger_content)
	if mounted and _ledger_content.get_parent() != _fac_content_host:
		_ledger_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
		if _ledger_content.get_parent() != null:
			_ledger_content.reparent(_fac_content_host, false)
		else:
			_fac_content_host.add_child(_ledger_content)
	_fac_content_host.visible = mounted
	_fac_ledger_scroll.visible = not mounted
	_fac_tab_row.visible = not mounted and _has_facility_tabs
	_fac_ledger_footer.visible = not mounted and not integrated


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

	# 5. Mode B: High-Density Facility Stage (Left Room+Scroll+Dock | Right Bound Ledger)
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
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.size_flags_stretch_ratio = 1.7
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

	# Lower Full-Width Curled-Corner Rolled Parchment Dialogue Scroll!
	var scroll := PanelContainer.new()
	scroll.theme_type_variation = "ScrollDialoguePanel"
	scroll.custom_minimum_size = Vector2(0, 168)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	var shb := HBoxContainer.new()
	shb.add_theme_constant_override("separation", 14)
	scroll.add_child(shb)

	# Framed Character Portrait (left)
	var pframe := PanelContainer.new()
	pframe.theme_type_variation = "WoodFramePanel"
	pframe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shb.add_child(pframe)
	_story_portrait_frame = pframe

	_story_portrait = _portrait_rect(2)
	pframe.add_child(_story_portrait)

	# Dialogue Text Column (center)
	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 6)
	shb.add_child(text_col)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	text_col.add_child(name_row)

	var seal := TextureRect.new()
	seal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	seal.texture = InteriorUITheme.get_tex("wax_seal_crimson")
	seal.custom_minimum_size = Vector2(20, 20)
	seal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	name_row.add_child(seal)

	_story_speaker_lbl = _lbl("亨利八世", 16, InteriorUITheme.COL_CRIMSON)
	name_row.add_child(_story_speaker_lbl)

	var div := TextureRect.new()
	div.texture = InteriorUITheme.get_tex("divider_brass_ornate")
	div.custom_minimum_size = Vector2(0, 9)
	div.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	div.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	div.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_row.add_child(div)

	_story_text_lbl = _lbl("", 16, InteriorUITheme.COL_INK)
	_story_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_story_text_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_story_words = ScrollContainer.new()
	_story_words.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_story_words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_story_words.follow_focus = true
	text_col.add_child(_story_words)
	_story_text_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_story_words.add_child(_story_text_lbl)

	_story_notice = _lbl("", 13, InteriorUITheme.COL_CRIMSON)
	_story_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_story_notice.hide()
	text_col.add_child(_story_notice)

	# Blinking Golden Advance Triangle
	var tri_row := HBoxContainer.new()
	tri_row.alignment = BoxContainer.ALIGNMENT_END
	text_col.add_child(tri_row)
	_story_tri = TextureRect.new()
	_story_tri.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_story_tri.texture = InteriorUITheme.get_tex("prompt_tri_gold")
	_story_tri.custom_minimum_size = Vector2(12, 8)
	tri_row.add_child(_story_tri)

	# Right Choices / Continue Column
	_story_actions_box = VBoxContainer.new()
	_story_actions_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_story_actions_box.add_theme_constant_override("separation", 6)
	var action_scroll := ScrollContainer.new()
	action_scroll.custom_minimum_size.x = 200
	action_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	action_scroll.follow_focus = true
	shb.add_child(action_scroll)
	_story_actions_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_story_actions_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	action_scroll.add_child(_story_actions_box)

	return vb


func _build_facility_stage() -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)

	# --- LEFT COLUMN (~45%): Mahogany Room Frame + Proprietor Rolled Scroll + Clean 5-Button Dock ---
	_fac_left_col = VBoxContainer.new()
	_fac_left_col.size_flags_horizontal = Control.SIZE_FILL
	_fac_left_col.add_theme_constant_override("separation", 8)
	hb.add_child(_fac_left_col)

	# 1. Mahogany & Brass Gallery Frame (native 1.5:1 ratio for MD room art!)
	var rframe := PanelContainer.new()
	rframe.theme_type_variation = "WoodFramePanel"
	_fac_art_ratio = AspectRatioContainer.new()
	_fac_art_ratio.ratio = 1.5
	_fac_art_ratio.stretch_mode = AspectRatioContainer.STRETCH_FIT
	_fac_left_col.add_child(_fac_art_ratio)
	_fac_art_ratio.add_child(rframe)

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
	_fac_room_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fac_room_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rhost.add_child(_fac_room_tex)

	var rplaque := PanelContainer.new()
	rplaque.theme_type_variation = "HangingPlaque"
	rplaque.position = Vector2(8, 6)
	rplaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rhost.add_child(rplaque)
	_fac_plaque_lbl = _lbl(FACILITY_ROOM_TITLE, 12, InteriorUITheme.COL_GOLD_HI)
	rplaque.add_child(_fac_plaque_lbl)

	# 2. Compact Rolled Parchment Proprietor Scroll (underneath room, NEVER blocking ledger!)
	var npc_scroll := PanelContainer.new()
	npc_scroll.theme_type_variation = "ScrollDialoguePanel"
	npc_scroll.custom_minimum_size = Vector2(0, 86)
	npc_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_fac_left_col.add_child(npc_scroll)

	var nhb := HBoxContainer.new()
	nhb.add_theme_constant_override("separation", 10)
	npc_scroll.add_child(nhb)

	var pbox := PanelContainer.new()
	pbox.theme_type_variation = "InsetPanel"
	pbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nhb.add_child(pbox)
	_fac_portrait_frame = pbox

	_fac_npc_portrait = _portrait_rect(1)
	pbox.add_child(_fac_npc_portrait)

	var nvb := VBoxContainer.new()
	nvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nvb.add_theme_constant_override("separation", 2)
	nhb.add_child(nvb)

	_fac_npc_name = _lbl("交易所老板", 12, InteriorUITheme.COL_CRIMSON)
	nvb.add_child(_fac_npc_name)

	_fac_npc_quote = _lbl("", 12, InteriorUITheme.COL_INK)
	_fac_npc_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fac_quote_scroll = ScrollContainer.new()
	_fac_quote_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_fac_quote_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nvb.add_child(_fac_quote_scroll)
	_fac_npc_quote.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fac_quote_scroll.add_child(_fac_npc_quote)

	# 3. Clean Dedicated 5-Button Navigation Dock (zero overlap with carpet or ledger!)
	_fac_dock_row = HBoxContainer.new()
	_fac_dock_row.add_theme_constant_override("separation", 4)
	_fac_left_col.add_child(_fac_dock_row)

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

	# --- RIGHT COLUMN (~55%): Full-Height Leather-Bound High-Density Aged Parchment Ledger! ---
	_fac_ledger_panel = PanelContainer.new()
	_fac_ledger_panel.theme_type_variation = "LedgerPanel"
	_fac_ledger_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(_fac_ledger_panel)

	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 6)
	_fac_ledger_panel.add_child(lvb)

	# Ledger Title + Crimson Wax Seal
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
	lvb.add_child(_fac_notice_panel)
	_fac_notice_label = _lbl("", 12, InteriorUITheme.COL_SEPIA)
	_fac_notice_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_fac_notice_panel.add_child(_fac_notice_label)
	_fac_notice_panel.hide()

	# Ornate Brass Rule Divider
	var ldiv := TextureRect.new()
	ldiv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ldiv.texture = InteriorUITheme.get_tex("divider_brass_ornate")
	ldiv.custom_minimum_size = Vector2(0, 9)
	ldiv.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lvb.add_child(ldiv)
	_fac_ledger_divider = ldiv

	# Ledger Tabs Row
	_fac_tab_row = HBoxContainer.new()
	_fac_tab_row.add_theme_constant_override("separation", 4)
	lvb.add_child(_fac_tab_row)
	_fac_tab_row.hide()

	# Scrollable High-Density Ledger Body
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lvb.add_child(scroll)
	scroll.follow_focus = true
	_fac_ledger_scroll = scroll

	_fac_ledger_body = VBoxContainer.new()
	_fac_ledger_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fac_ledger_body.add_theme_constant_override("separation", 4)
	scroll.add_child(_fac_ledger_body)

	_fac_content_host = VBoxContainer.new()
	_fac_content_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_fac_content_host.hide()
	lvb.add_child(_fac_content_host)

	# Pinned Ledger Action Footer
	_fac_ledger_footer = HBoxContainer.new()
	_fac_ledger_footer.alignment = BoxContainer.ALIGNMENT_END
	_fac_ledger_footer.add_theme_constant_override("separation", 6)
	lvb.add_child(_fac_ledger_footer)
	_fac_ledger_footer.visible = not integrated

	return hb


func _stage_backdrop(node_name: String) -> TextureRect:
	var backing := TextureRect.new()
	backing.name = node_name
	backing.texture = InteriorUITheme.get_tex("stage_curtain")
	backing.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return backing


# ---------------------------------------------------------------------------
# Dual-Screen Responsive Adaptation (PC 16:9 <-> Samsung S23 Ultra 19.3:9)
# ---------------------------------------------------------------------------
func _apply_responsive() -> void:
	var vp := get_viewport_rect().size
	var metrics := Layout.compute(vp, int(layout_profile))
	_is_touch = metrics.is_touch_profile
	_safe_insets = Vector4(metrics.safe_left, metrics.safe_top, metrics.safe_right, metrics.safe_bottom)
	for btn in _fac_dock_buttons:
		btn.custom_minimum_size = Vector2(60, 56) if _is_touch else Vector2(50, 48)
	for btn: Button in top_buttons.values():
		btn.custom_minimum_size.y = 40 if _is_touch else 34
	var safe_width := vp.x - _safe_insets.x - _safe_insets.z
	var safe_height := vp.y - _safe_insets.y - _safe_insets.w
	var left_width := floorf(minf(safe_width * 0.44, (safe_height - 218.0) * 1.5))
	_fac_left_col.custom_minimum_size.x = maxf(260.0, left_width)
	_fac_art_ratio.custom_minimum_size.y = _fac_left_col.custom_minimum_size.x / 1.5

	_safe_root.add_theme_constant_override("margin_left", ceili(_safe_insets.x))
	_safe_root.add_theme_constant_override("margin_top", ceili(_safe_insets.y))
	_safe_root.add_theme_constant_override("margin_right", ceili(_safe_insets.z))
	_safe_root.add_theme_constant_override("margin_bottom", ceili(_safe_insets.w))

	_overlay_guide.insets = _safe_insets
	_overlay_guide.is_s23u = _is_touch
	_overlay_guide.queue_redraw()


func _portrait_rect(pixel_scale: int) -> TextureRect:
	var rect := TextureRect.new()
	rect.custom_minimum_size = Vector2(Portraits.SIZE * pixel_scale)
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
