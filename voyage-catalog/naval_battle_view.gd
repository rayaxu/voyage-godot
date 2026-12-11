extends Control

signal selected(action_id: String)
const WATER = preload("res://art/naval/water.png")
## Painted sea tiles, one per state. Falls back to the flat water plate when a
## file is missing, so shipping one tile at a time is safe.
const SEA_STATES := ["calm", "wave", "reef", "storm"]
var _sea_state := "calm"
static var _sea_cache := {}
const FLAGSHIP = preload("res://art/naval/flagship.png")
const BROADSIDE = preload("res://art/naval/broadside.png")
const BOW = preload("res://art/naval/bow.png")

const Battle = preload("res://naval_battle.gd")
const ShipArt = preload("res://ship_art.gd")
const DuelView = preload("res://joao_duel_view.gd")
const Voyage := preload("res://joao_opening.gd")
const InteriorTheme := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const PortLayout := preload("res://port_ui/scripts/responsive_layout.gd")
const COMPASS_ROSE := preload("res://hud/assets/ui/compass_rose_bg.png")
const WIND_NEEDLE := preload("res://hud/assets/ui/compass_wind_needle.png")
const COMMAND_HEIGHT := 42.0
const COMMAND_DOCK_HEIGHT := 138.0

const CHART_SEA := Color("#0044ac")
const CHART_HEX := Color("#2169ca")
const CHART_GRID := Color(0.58, 0.78, 1.0, 0.14)
const CHART_BRASS := Color("#ecc263")
const CHART_ACTIVE := Color("#ffdc83")
const CHART_MARKER_SHADOW := Color("#132b43")
const CHART_LOCK := Color("#b83428")
const CHART_LOCK_RIM := Color("#f2c6a0")
const WAVE_COLORS := [Color("#003b9f"), Color("#004fb9"), Color("#075bc3")]
const BADGE_DIGITS := [
	[7, 5, 5, 5, 7], [2, 6, 2, 2, 7], [7, 1, 7, 4, 7], [7, 1, 7, 1, 7], [5, 5, 7, 1, 1],
	[7, 4, 7, 1, 7], [7, 4, 7, 5, 7], [7, 1, 2, 2, 2], [7, 5, 7, 5, 7], [7, 5, 7, 1, 7],
]
static var _wave_tile: Texture2D
# Corners share edges at the chart projection's 0.87 row step.
const HEX_CORNERS := [
	Vector2(0.5, 0.29), Vector2(0, 0.58), Vector2(-0.5, 0.29),
	Vector2(-0.5, -0.29), Vector2(0, -0.58), Vector2(0.5, -0.29),
]
const HEX_EDGE_NEIGHBORS := [
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0),
	Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0),
]

enum CommandPage { ROOT, MOVE, ATTACK, INFORMATION, TACTICS }
const COMMAND_TABS := {CommandPage.MOVE: "移动", CommandPage.ATTACK: "攻击",
	CommandPage.INFORMATION: "情报", CommandPage.TACTICS: "作战"}
const COMMAND_TAB_NAMES := {CommandPage.MOVE: "MoveTab", CommandPage.ATTACK: "AttackTab",
	CommandPage.INFORMATION: "InformationTab", CommandPage.TACTICS: "TacticsTab"}
const INFO_COLUMNS := ["舰船", "耐久", "船员", "火炮", "弹药", "指挥官"]
const INFO_WIDTHS := [145, 70, 50, 50, 50, 114]

var _state: Dictionary = {}
var _map: Control
var _inset: MarginContainer
var _chart_paper: StyleBox
var _accepting_actions := false
var _battle: Battle
var _voyage: Voyage
var _direct_commands := false
var _command_page := CommandPage.ROOT
var _command_tabs: GridContainer
var _command_dock: ScrollContainer
var _order_grids: Dictionary[CommandPage, GridContainer] = {}
var _inspection: ColorRect
var _inspection_rows: ScrollContainer
var _inspect_own: Button
var _inspect_enemy: Button
var _fx: Array[Dictionary] = []

const FX_TTL := 0.5
const FX_FILES := {"muzzle": "fx_muzzle", "splash": "fx_splash",
	"sinking": "fx_sinking", "sail_hit": "fx_sail_hit"}
static var _fx_cache := {}


func _ready() -> void:
	get_viewport().size_changed.connect(_inset_commands)
	item_rect_changed.connect(_inset_commands)
	_inset_commands()


func _process(delta: float) -> void:
	if _battle == null:
		return
	var incoming := _battle.take_fx_events()
	for event: Dictionary in incoming:
		_fx.append({"kind": str(event.get("kind", "")), "cell": event.get("cell", Vector2i.ZERO), "age": 0.0})
	if _fx.is_empty():
		return
	for item: Dictionary in _fx:
		item["age"] = float(item["age"]) + delta
	var alive: Array[Dictionary] = []
	for item: Dictionary in _fx:
		if float(item["age"]) < FX_TTL:
			alive.append(item)
	_fx = alive
	if is_instance_valid(_map):
		_map.queue_redraw()


static func _fx_texture(kind: String) -> Texture2D:
	if _fx_cache.has(kind):
		return _fx_cache[kind]
	var key := str(FX_FILES.get(kind, ""))
	var texture: Texture2D = null
	if not key.is_empty():
		var path := "res://art/naval/%s.png" % key
		if ResourceLoader.exists(path):
			texture = load(path) as Texture2D
	_fx_cache[kind] = texture
	return texture


func show_battle(model: Battle, offer_settlement := false, captain_id := "") -> void:
	_battle = model
	# Preserve the standalone settlement view's two-argument direct orders.
	_direct_commands = offer_settlement and captain_id.is_empty() and _find_voyage() == null
	_show_battle_state(model.snapshot(), offer_settlement, "joao" if captain_id.is_empty() else captain_id)


func _show_battle_state(state: Dictionary, offer_settlement: bool, captain_id: String) -> void:
	_fx.clear()
	_state = state
	_voyage = _find_voyage()
	_command_page = CommandPage.ROOT
	_map = null
	_inset = null
	_inspection = null
	_command_tabs = null
	_command_dock = null
	_order_grids.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if not _state.duel.is_empty():
		_accepting_actions = true
		var cards := DuelView.new()
		cards.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(cards)
		cards.selected.connect(func(index: int): _select("card_%d" % index))
		var duel_state: Dictionary = _state.duel
		if str(duel_state.opponent_name) == "generic":
			duel_state.friendly_name = str(_state.player.name)
			duel_state.hostile_name = str(_state.enemy.name)
		cards.show_duel(duel_state, captain_id)
		return
	if theme == null:
		theme = InteriorTheme.build_theme()
	var tabletop := TextureRect.new()
	tabletop.texture = InteriorTheme.get_tex("bg_walnut_desk")
	tabletop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tabletop.stretch_mode = TextureRect.STRETCH_TILE
	tabletop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabletop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(tabletop)
	var frame := PanelContainer.new()
	frame.theme_type_variation = &"WoodFramePanel"
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(frame)
	_inset = MarginContainer.new()
	frame.add_child(_inset)
	_inset_commands()
	_accepting_actions = _state.result.is_empty()
	_chart_paper = theme.get_stylebox("panel", "PanelContainer")
	if _direct_commands:
		_build_direct_orders(frame, offer_settlement)
	else:
		_build_tactical_panel(offer_settlement)


func _build_chart(parent: Control) -> void:
	_map = Control.new()
	_map.name = "BattleChart"
	_map.mouse_filter = Control.MOUSE_FILTER_STOP
	_map.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_map.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_map.set_meta("md_art_surface", true)
	_map.clip_contents = true
	_map.gui_input.connect(_chart_input)
	_map.custom_minimum_size = Vector2(280, 144)
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.draw.connect(_draw_chart)
	parent.add_child(_map)


func _build_direct_orders(frame: Control, offer_settlement: bool) -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_inset.add_child(column)
	var fleet := HBoxContainer.new()
	fleet.add_theme_constant_override("separation", 8)
	column.add_child(fleet)
	var viewer_ship := _active_ship()
	_fleet_summary(fleet, "己方舰队", viewer_ship, InteriorTheme.COL_SEPIA)
	_fleet_summary(fleet, "敌方舰队", _state.enemy, InteriorTheme.COL_CRIMSON)
	_build_chart(column)
	var briefing := PanelContainer.new()
	briefing.theme_type_variation = &"InsetPanel"
	column.add_child(briefing)
	var status := Label.new()
	status.text = _battle_log()
	if int(_state.get("battle_clock", -1)) >= 0:
		status.text = _clock_text() + "　" + status.text
	status.add_theme_font_size_override("font_size", 16)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	briefing.add_child(status)
	if not _accepting_actions:
		_add_settlement(column, offer_settlement, InteriorTheme.COL_PAPER_HI)
		return
	var dock := _add_command_dock(column)
	var helm := _add_order_grid(dock, 4)
	for action: Dictionary in _state.actions:
		if action.get("chart_only", false):
			continue
		var action_id := str(action.id)
		helm.add_child(_command_button(action_id, str(action.label), _page_for(action) == CommandPage.ATTACK))
	dock.resized.connect(_fit_command_dock.bind(dock, helm))
	frame.resized.connect(_fit_command_dock.bind(dock, helm))
	helm.minimum_size_changed.connect(_fit_command_dock.bind(dock, helm))
	_fit_command_dock(dock, helm)


func _build_tactical_panel(offer_settlement: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_inset.add_child(row)
	var theatre := VBoxContainer.new()
	theatre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	theatre.add_theme_constant_override("separation", 4)
	row.add_child(theatre)
	_build_chart(theatre)
	var briefing := PanelContainer.new()
	briefing.theme_type_variation = &"InsetPanel"
	theatre.add_child(briefing)
	_add_label(briefing, "BattleLog", _battle_log(), 15).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var parchment := PanelContainer.new()
	parchment.name = "BattleInstruments"
	parchment.theme_type_variation = &"ScrollDialoguePanel"
	parchment.custom_minimum_size.x = 284
	row.add_child(parchment)
	var instruments := VBoxContainer.new()
	instruments.add_theme_constant_override("separation", 6)
	parchment.add_child(instruments)
	_add_ship_status(instruments)
	instruments.add_child(HSeparator.new())
	_add_wind_and_clock(instruments)
	instruments.add_child(HSeparator.new())
	if not _accepting_actions:
		_add_settlement(instruments, offer_settlement, InteriorTheme.COL_INK)
		return

	_command_tabs = GridContainer.new()
	_command_tabs.name = "BattleCommandTabs"
	_command_tabs.columns = 2
	_command_tabs.add_theme_constant_override("h_separation", 4)
	_command_tabs.add_theme_constant_override("v_separation", 4)
	instruments.add_child(_command_tabs)
	for page: CommandPage in COMMAND_TABS:
		var button := _tactile_button(COMMAND_TAB_NAMES[page], COMMAND_TABS[page])
		button.pressed.connect(_open_command_page.bind(page))
		_command_tabs.add_child(button)
	_command_dock = _add_command_dock(instruments)
	_command_dock.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_command_dock.add_child(pages)
	for page: CommandPage in [CommandPage.MOVE, CommandPage.ATTACK, CommandPage.TACTICS]:
		var orders := _add_order_grid(pages, 2 if page == CommandPage.MOVE else 1)
		_order_grids[page] = orders
		_populate_orders(orders, page)
	var initial := CommandPage.ROOT
	if _state.get("choose_heading", false):
		initial = CommandPage.MOVE
	elif _state.get("challenge", false):
		initial = CommandPage.ATTACK
	_set_command_page(initial)


func _add_command_dock(parent: Control) -> ScrollContainer:
	var dock := ScrollContainer.new()
	dock.name = "CommandDock"
	dock.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dock.follow_focus = true
	parent.add_child(dock)
	return dock


func _add_order_grid(parent: Control, columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)
	return grid


func _page_for(action: Dictionary) -> CommandPage:
	var command: String = action.id.get_slice("_", 0)
	if action.has("cell") or command in ["head", "turn", "move"]:
		return CommandPage.MOVE
	if command in ["fire", "board", "challenge"] or action.id in ["accept_challenge", "decline_challenge"]:
		return CommandPage.ATTACK
	return CommandPage.TACTICS


func _open_command_page(page: CommandPage) -> void:
	if not _accepting_actions or is_instance_valid(_inspection):
		return
	if page == CommandPage.INFORMATION:
		_set_command_page(CommandPage.ROOT)
		_open_inspection()
		return
	_set_command_page(CommandPage.ROOT if page == _command_page else page)


func _set_command_page(page: CommandPage) -> void:
	_command_page = page
	for tab_page: CommandPage in COMMAND_TABS:
		var tab := _command_tabs.get_node(COMMAND_TAB_NAMES[tab_page]) as Button
		tab.theme_type_variation = &"ActiveParchmentButton" if tab_page == page else &""
	for order_page: CommandPage in _order_grids:
		_order_grids[order_page].visible = order_page == page
	_command_dock.scroll_vertical = 0
	_command_dock.visible = page != CommandPage.ROOT
	_map.queue_redraw()


func _populate_orders(orders: GridContainer, page: CommandPage) -> void:
	for action: Dictionary in _state.actions:
		if _page_for(action) != page or action.get("chart_only", false):
			continue
		var caption := str(action.label)
		if action.id == "challenge_flagship" or action.id == "challenge_duel":
			caption = "单挑"
		elif action.id == "retreat":
			caption = "全速撤退"
		orders.add_child(_command_button(action.id, caption, page == CommandPage.ATTACK and action.id != "decline_challenge"))
	if page == CommandPage.ATTACK and not _state.get("challenge", false):
		_add_attack_placeholders(orders)
	if page == CommandPage.TACTICS:
		var retreat := orders.get_node_or_null("retreat") as Button
		if retreat == null:
			retreat = _tactile_button("retreat", "全速撤退")
			retreat.disabled = true
			retreat.tooltip_text = "旗舰到达战场边缘后可撤退"
			orders.add_child(retreat)
		orders.move_child(retreat, 0)
		var hold := orders.get_node_or_null("hold") as Button
		if hold != null:
			orders.move_child(hold, 0)
	if page == CommandPage.MOVE and orders.get_child_count() == 0:
		_add_label(orders, "UnavailableOrders", "没有可移动的海格", 15)


func _add_attack_placeholders(orders: GridContainer) -> void:
	var labels := {"fire": "炮击", "board": "接舷"}
	for id: String in labels:
		var has_target: bool = _state.actions.any(func(action: Dictionary) -> bool: return action.id.get_slice("_", 0) == id)
		if not has_target:
			var unavailable := _tactile_button(id, labels[id])
			unavailable.disabled = true
			orders.add_child(unavailable)


func _add_settlement(parent: Control, offer: bool, tint: Color) -> void:
	var outcomes := {"win": "敌方舰队已失去战力", "loss": "你的旗舰已失去战力",
		"retreat": "舰队撤出战场", "draw": "日落休战"}
	var outcome := _add_label(parent, "BattleOutcome", outcomes.get(_state.result, _state.log), 18, tint)
	outcome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if offer:
		parent.add_child(_command_button("fleet_finish", "确认海战结算", true))
		_accepting_actions = true


func _inset_commands() -> void:
	if _inset == null or not is_inside_tree():
		return
	var viewport := get_viewport_rect()
	var safe := PortLayout.compute(viewport.size)
	if safe.is_touch_profile:
		# The wooden frame already adds ten pixels around the content.
		var bounds := get_global_rect()
		var gap_start := bounds.position - viewport.position
		var gap_end := viewport.end - bounds.end
		_inset.add_theme_constant_override("margin_left", maxi(0, ceili(safe.safe_left - gap_start.x) - 10))
		_inset.add_theme_constant_override("margin_right", maxi(0, ceili(safe.safe_right - gap_end.x) - 10))
		_inset.add_theme_constant_override("margin_top", maxi(0, ceili(safe.safe_top - gap_start.y) - 10))
		_inset.add_theme_constant_override("margin_bottom", maxi(0, ceili(safe.safe_bottom - gap_end.y) - 10))
	else:
		for side in ["left", "right", "top", "bottom"]:
			_inset.remove_theme_constant_override("margin_" + side)


func _fit_command_dock(dock: ScrollContainer, helm: GridContainer) -> void:
	helm.columns = 5 if dock.size.x >= 900 else 4
	var height_limit := clampf(floorf(size.y * 0.26), COMMAND_HEIGHT, COMMAND_DOCK_HEIGHT)
	dock.custom_minimum_size.y = minf(helm.get_combined_minimum_size().y, height_limit)


func _command_button(action_id: String, caption: String, primary: bool) -> Button:
	var button := _tactile_button(action_id, caption)
	if primary:
		button.theme_type_variation = &"CrimsonButton"
		button.add_theme_color_override("font_focus_color", InteriorTheme.COL_PAPER_HI)
		button.add_theme_color_override("font_hover_pressed_color", InteriorTheme.COL_PAPER_LT)
	button.pressed.connect(_select.bind(action_id))
	return button


func _tactile_button(button_name: String, caption: String) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = caption
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.y = COMMAND_HEIGHT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 16)
	return button


func _add_label(parent: Control, label_name: String, caption: String, font_size: int,
		tint := InteriorTheme.COL_INK) -> Label:
	var label := Label.new()
	label.name = label_name
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label


func _battle_log() -> String:
	return "第 %d 回合　%s" % [_state.turn, _state.log]


func _active_ship() -> Dictionary:
	return _state.player_fleet[maxi(0, _state.active_ship)]


func _ship_caption(ship: Dictionary, index: int) -> String:
	var ship_name: String = ship.name
	if ship_name.is_empty():
		ship_name = "旗舰" if index == 0 else "僚舰"
	return "%02d  %s" % [index + 1, ship_name]


func _add_ship_status(parent: VBoxContainer) -> void:
	var ship := _active_ship()
	var status := VBoxContainer.new()
	status.name = "SelectedShipStatus"
	status.add_theme_constant_override("separation", 1)
	parent.add_child(status)
	var title := _add_label(status, "SelectedShip", _ship_caption(ship, maxi(0, _state.active_ship)), 20)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.max_lines_visible = 2
	_add_label(status, "ShipCondition", "耐久 %d/%d　船员 %d" % [ship.hull, ship.hull_max, ship.crew], 15)
	_add_label(status, "ShipArmament", "火炮 %d　弹药 %d" % [ship.guns, ship.ammo], 15)


func _find_voyage() -> Voyage:
	var host := get_parent()
	while host != null:
		if "game" in host and host.get("game") is Voyage:
			return host.get("game") as Voyage
		host = host.get_parent()
	return null


func _clock_text() -> String:
	var tick := int(_state.get("battle_clock", -1))
	if tick < 0 and _voyage != null:
		tick = posmod(_voyage.seville_tick + int(_state.turn) - 1, 48)
	return Voyage.Seville.clock_text(tick) if tick >= 0 else "--:--"


func _add_wind_and_clock(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var compass := TextureRect.new()
	compass.name = "WindCompass"
	compass.texture = COMPASS_ROSE
	compass.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	compass.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	compass.custom_minimum_size = Vector2(64, 64)
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(compass)
	var direction := _voyage.sailing_weather.direction if _voyage != null else 0
	var strength := _voyage.sailing_weather.strength if _voyage != null else -1
	if strength > 0:
		var needle := TextureRect.new()
		needle.name = "WindNeedle"
		needle.texture = WIND_NEEDLE
		needle.mouse_filter = Control.MOUSE_FILTER_IGNORE
		needle.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		compass.add_child(needle)
		needle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		needle.pivot_offset = compass.custom_minimum_size * 0.5
		needle.rotation = direction * PI / 4.0
	var text := VBoxContainer.new()
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 0)
	row.add_child(text)
	_add_label(text, "BattleClock", _clock_text(), 26)
	var wind := "风向未测"
	if strength >= 0:
		wind = "无风" if strength == 0 else "吹向%s　风力 %d" % [Voyage.SailingWeather.DIRECTIONS[direction], strength]
	_add_label(text, "WindReading", wind, 14, InteriorTheme.COL_SEPIA)


func _open_inspection() -> void:
	_inspection = ColorRect.new()
	_inspection.name = "BattleInfoSheet"
	_inspection.color = Color(0.04, 0.09, 0.15, 0.67)
	_inspection.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_inspection)
	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_inspection.add_child(middle)
	var parchment := PanelContainer.new()
	parchment.theme_type_variation = &"ScrollDialoguePanel"
	middle.add_child(parchment)
	_inspection.resized.connect(_fit_inspection.bind(parchment))
	_fit_inspection(parchment)
	var sheet := VBoxContainer.new()
	sheet.add_theme_constant_override("separation", 8)
	parchment.add_child(sheet)
	var header := HBoxContainer.new()
	sheet.add_child(header)
	var title := _add_label(header, "FleetInspectionTitle", "舰队情报", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := _tactile_button("CloseBattleInfo", "返回")
	close.custom_minimum_size.x = 90
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.pressed.connect(_close_inspection)
	header.add_child(close)
	var tabs := HBoxContainer.new()
	sheet.add_child(tabs)
	_inspect_own = _tactile_button("OwnFleetTab", "己方舰队")
	_inspect_enemy = _tactile_button("EnemyFleetTab", "敌方舰队")
	_inspect_own.pressed.connect(_inspect_fleet.bind(true))
	_inspect_enemy.pressed.connect(_inspect_fleet.bind(false))
	tabs.add_child(_inspect_own)
	tabs.add_child(_inspect_enemy)
	_inspection_rows = ScrollContainer.new()
	_inspection_rows.name = "FleetInspectionRows"
	_inspection_rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inspection_rows.follow_focus = true
	sheet.add_child(_inspection_rows)
	_inspect_fleet(true)
	_inspect_own.grab_focus()


func _fit_inspection(parchment: PanelContainer) -> void:
	parchment.custom_minimum_size = (_inspection.size - Vector2(32, 24)).clamp(Vector2(284, 220), Vector2(642, 360))


func _inspect_fleet(friendly: bool) -> void:
	_inspect_own.theme_type_variation = &"ActiveParchmentButton" if friendly else &""
	_inspect_enemy.theme_type_variation = &"" if friendly else &"ActiveParchmentButton"
	for child in _inspection_rows.get_children():
		_inspection_rows.remove_child(child)
		child.queue_free()
	_inspection_rows.scroll_vertical = 0
	var table := GridContainer.new()
	table.columns = INFO_COLUMNS.size()
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.add_theme_constant_override("h_separation", 8)
	table.add_theme_constant_override("v_separation", 4)
	_inspection_rows.add_child(table)
	_info_row(table, INFO_COLUMNS, "FleetColumn", 15, InteriorTheme.COL_SEPIA)
	var ships: Array = _state.player_fleet if friendly else _state.enemy_fleet
	for index in ships.size():
		var ship: Dictionary = ships[index]
		var details := [_ship_caption(ship, index), "%d/%d" % [ship.hull, ship.hull_max],
			str(ship.crew), str(ship.guns), str(ship.ammo), _commander_name(ship, friendly, index)]
		_info_row(table, details, "Vessel%d" % (index + 1), 16, InteriorTheme.COL_INK)


func _info_row(table: GridContainer, values: Array, prefix: String, font_size: int, tint: Color) -> void:
	for index in values.size():
		var label := _add_label(table, "%s_%d" % [prefix, index], values[index], font_size, tint)
		label.custom_minimum_size = Vector2(INFO_WIDTHS[index], 31)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if index == 0 or index == values.size() - 1:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		else:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _commander_name(ship: Dictionary, friendly: bool, index: int) -> String:
	var recorded := str(ship.get("commander", ship.get("captain", {}).get("name", "")))
	if not recorded.is_empty() or _voyage == null:
		return recorded if not recorded.is_empty() else "—"
	if friendly:
		if index == 0:
			return _voyage.captain_name
		var captain := _voyage.crew_officer(ship.id, "captain")
		for officer: Dictionary in _voyage.fleet_officers():
			if str(officer.id) == captain:
				return str(officer.name)
		return "未任命"
	if index == 0:
		var fleet_id := _voyage.fleet_contacts.active_id()
		var officer := _voyage.fleet_contacts.reformed_commander(fleet_id)
		if officer.has("name"):
			return str(officer.name)
		for entry: Dictionary in Voyage.FleetCatalog.COMMANDERS.data:
			if fleet_id == "md-%02d" % int(entry.fleet):
				return str(_voyage.recruit_roster.officer_whereabouts(int(entry.record)).get("name", "—"))
	return "—"


func _close_inspection() -> void:
	if not is_instance_valid(_inspection):
		return
	remove_child(_inspection)
	_inspection.queue_free()
	_inspection = null
	_command_tabs.get_node("InformationTab").grab_focus()


func _input(event: InputEvent) -> void:
	if not is_instance_valid(_inspection):
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton
			and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed):
		get_viewport().set_input_as_handled()
		_close_inspection()


func _fleet_summary(parent: Control, title: String, ship: Dictionary, tint: Color) -> void:
	var summary := PanelContainer.new()
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(summary)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 1)
	summary.add_child(column)
	var heading := Label.new()
	heading.text = "%s · %s" % [title, ship.name] if not str(ship.name).is_empty() else title
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_theme_color_override("font_color", tint)
	heading.add_theme_font_size_override("font_size", 19)
	column.add_child(heading)
	var status := Label.new()
	status.text = "耐久 %d/%d　船员 %d　火炮 %d　弹药 %d" % [ship.hull, ship.hull_max, ship.crew, ship.guns, ship.ammo]
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size", 15)
	column.add_child(status)


## Board zoom. The whole 15x13 grid used to be squeezed into the panel, which
## made every ship a speck; we now show a window around the active hull.
const VIEW_RADIUS := 4
var _view_scale := 1.0
var _view_origin := Vector2.ZERO
var _view_center := Vector2i.ZERO


func _focus_cell() -> Vector2i:
	for index in _state.player_fleet.size():
		if index == _state.active_ship:
			return _state.player_fleet[index].cell
	if not _state.player_fleet.is_empty():
		return _state.player_fleet[0].cell
	var enemy: Dictionary = _state.get("enemy", {})
	if enemy.has("cell"):
		return enemy.cell
	return Vector2i(Battle.WIDTH / 2, Battle.HEIGHT / 2)


## Fits the tactical chart to its viewport and returns the active cell.
func _layout_view() -> Vector2i:
	var center := _focus_cell()
	var side := float(VIEW_RADIUS * 2 + 1)
	var span := Vector2(side, side * 0.87)
	var anchor := _project_cell(center, Vector2.ZERO, 1.0)
	if not _direct_commands:
		# Keep both fleets and their current destinations visible at the same zoom.
		var formation := Rect2(anchor, Vector2.ZERO)
		for ship: Dictionary in _state.player_fleet + _state.enemy_fleet:
			if _draws_as_ship(ship):
				formation = formation.expand(_project_cell(ship.cell, Vector2.ZERO, 1.0))
		for action: Dictionary in _state.actions:
			if action.has("cell"):
				formation = formation.expand(_project_cell(action.cell, Vector2.ZERO, 1.0))
		span = (formation.size + Vector2.ONE * 2.1).max(Vector2(11.0, 9.0))
		anchor = formation.get_center()
	_view_scale = maxf(1.0, minf((_map.size.x - 28.0) / span.x, (_map.size.y - 26.0) / span.y))
	_view_origin = _map.size * 0.5 - anchor * _view_scale
	return center


func _on_chart(cell: Vector2i) -> bool:
	return Rect2i(0, 0, Battle.WIDTH, Battle.HEIGHT).has_point(cell)


func _draw_chart() -> void:
	var area := Rect2(Vector2.ZERO, _map.size)
	var water := area.grow(-6)
	_map.draw_style_box(_chart_paper, area)
	_map.draw_rect(water, CHART_SEA)
	_view_center = _layout_view()
	var scale_factor := _view_scale
	var origin := _view_origin
	if _direct_commands:
		_draw_direct_grid()
	var shimmer := 0.20 if _direct_commands else (1.0 if _sea_state == "wave" else 0.78)
	_map.draw_texture_rect(_waves(), water, true, Color(1, 1, 1, shimmer))
	if _sea_state in ["reef", "storm"]:
		_map.draw_texture_rect(_sea_texture(), water, true, Color(1, 1, 1, 0.14))
	var moving := _moves_visible()
	var attacking := _direct_commands or _command_page == CommandPage.ATTACK
	var targets := {}
	for action: Dictionary in _state.actions:
		if moving and action.has("cell"):
			var point := _project_cell(action.cell, origin, scale_factor)
			if not _direct_commands:
				_map.draw_colored_polygon(_hex_outline(point, scale_factor * 0.88), Color(0.25, 0.64, 1.0, 0.19))
			_draw_cell_highlight(point, scale_factor, false)
			_map.draw_rect(Rect2(point.round() - Vector2.ONE * 2.0, Vector2(4, 4)), CHART_BRASS)
		elif attacking:
			var action_id: String = action.id
			if action_id.get_slice("_", 0) in ["fire", "board"]:
				# Single-ship orders have no suffix and target the flagship at index 0.
				targets[action_id.get_slice("_", 1).to_int()] = true
	for index in _state.player_fleet.size():
		var ship: Dictionary = _state.player_fleet[index]
		if _draws_as_ship(ship):
			_draw_ship(ship.cell, origin, scale_factor, _ship_art(ship, FLAGSHIP), index + 1, true, index == _state.active_ship)
	for index in _state.enemy_fleet.size():
		var ship: Dictionary = _state.enemy_fleet[index]
		if _draws_as_ship(ship):
			var art := _ship_art(ship, BOW if index == 0 else BROADSIDE)
			_draw_ship(ship.cell, origin, scale_factor, art, index + 1, false, false, targets.has(index))
	for item: Dictionary in _fx:
		var texture := _fx_texture(str(item.get("kind", "")))
		if texture == null:
			continue
		var at := _project_cell(item["cell"], origin, scale_factor)
		var progress := clampf(float(item["age"]) / FX_TTL, 0.0, 1.0)
		var span := scale_factor * (0.9 + progress * 0.5)
		_map.draw_texture_rect(texture, Rect2(at - Vector2.ONE * span * 0.5, Vector2.ONE * span),
			false, Color(1, 1, 1, 1.0 - progress))


func _moves_visible() -> bool:
	return _accepting_actions and (_direct_commands or _command_page == CommandPage.MOVE)


func _draw_direct_grid() -> void:
	var window := Rect2i(_view_center - Vector2i.ONE * VIEW_RADIUS, Vector2i.ONE * (VIEW_RADIUS * 2 + 1))
	var grid := PackedVector2Array()
	for row in range(window.position.y, window.end.y):
		for column in range(window.position.x, window.end.x):
			var cell := Vector2i(column, row)
			if not _on_chart(cell):
				continue
			var hex := _hex_outline(_project_cell(cell, _view_origin, _view_scale), _view_scale)
			_map.draw_colored_polygon(hex, CHART_HEX)
			for edge in hex.size():
				# Draw shared edges once so their translucent strokes stay even.
				var neighbor := cell + Vector2i(HEX_EDGE_NEIGHBORS[edge])
				if edge >= 3 and window.has_point(neighbor) and _on_chart(neighbor):
					continue
				grid.append(hex[edge])
				grid.append(hex[(edge + 1) % hex.size()])
	_map.draw_multiline(grid, CHART_GRID, 1.0, true)


func _hex_outline(center: Vector2, scale_factor: float) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for corner: Vector2 in HEX_CORNERS:
		outline.append(center + corner * scale_factor)
	return outline


func _draw_cell_highlight(center: Vector2, scale_factor: float, active: bool) -> void:
	var outline := _hex_outline(center, scale_factor * 0.88)
	outline.append(outline[0])
	var width := 3.0 if active else 2.0
	_map.draw_polyline(outline, CHART_MARKER_SHADOW, width + 2.0, true)
	_map.draw_polyline(outline, CHART_ACTIVE if active else CHART_BRASS, width, true)


## Hull plate for this ship, falling back to the old placeholder art.
func _ship_art(ship: Dictionary, fallback: Texture2D) -> Texture2D:
	var plate := ShipArt.battle_plate(str(ship.get("type", "")))
	return plate if plate != null else fallback


func _draws_as_ship(ship: Dictionary) -> bool:
	return not _state.fleet_mode or ship.hull > 0


## Switch the board's sea tile (calm / wave / reef / storm).
func set_sea_state(state: String) -> void:
	if state in SEA_STATES and state != _sea_state:
		_sea_state = state
		if is_instance_valid(_map):
			_map.queue_redraw()


static func _waves() -> Texture2D:
	if _wave_tile == null:
		var random := RandomNumberGenerator.new()
		random.seed = 224
		var tile := Image.create_empty(192, 128, false, Image.FORMAT_RGBA8)
		for wave in 570:
			var point := Vector2i(random.randi_range(0, 92) * 2, random.randi_range(0, 63) * 2)
			var span := Vector2i(random.randi_range(1, 3) * 2, 2)
			tile.fill_rect(Rect2i(point, span), WAVE_COLORS[random.randi_range(0, WAVE_COLORS.size() - 1)])
		_wave_tile = ImageTexture.create_from_image(tile)
	return _wave_tile


func _sea_texture() -> Texture2D:
	if _sea_cache.has(_sea_state):
		return _sea_cache[_sea_state]
	var path := "res://art/naval/sea_%s.png" % _sea_state
	var texture: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else WATER
	_sea_cache[_sea_state] = texture
	return texture


func _project_cell(cell: Vector2i, origin: Vector2, scale_factor: float) -> Vector2:
	return origin + Vector2(cell.x + cell.y * 0.5, cell.y * 0.87) * scale_factor


func _draw_ship(cell: Vector2i, origin: Vector2, scale_factor: float, art: Texture2D,
		number: int, friendly: bool, active: bool, targeted := false) -> void:
	if _direct_commands and (absi(cell.x - _view_center.x) > VIEW_RADIUS + 1 or absi(cell.y - _view_center.y) > VIEW_RADIUS + 1):
		return
	var center := _project_cell(cell, origin, scale_factor)
	var extent := Vector2.ONE * scale_factor * (0.95 if _direct_commands else 1.12)
	if active:
		_draw_cell_highlight(center, scale_factor, true)
	elif targeted:
		var radius := scale_factor * 0.46
		_map.draw_arc(center, radius, 0, TAU, 48, CHART_LOCK_RIM, 5.0, true)
		_map.draw_arc(center, radius, 0, TAU, 48, CHART_LOCK, 3.0, true)
	_map.draw_texture_rect(art, Rect2(center - extent * 0.5, extent), false)
	var badge := _badge_rect(center, scale_factor, number)
	var rim := CHART_ACTIVE if friendly else CHART_LOCK_RIM
	_map.draw_rect(badge.grow(1), CHART_MARKER_SHADOW)
	_map.draw_rect(badge, Color("#63332a") if not friendly else Color("#173f70"))
	_map.draw_rect(badge, rim, false, 1.0)
	var digits := str(number)
	var pixel := floorf((badge.size.y - 2.0) / 5.0)
	var size_in_pixels := Vector2(digits.length() * 4 - 1, 5)
	var origin_pixel := (badge.get_center() - size_in_pixels * pixel * 0.5).floor()
	for index in digits.length():
		var rows: Array = BADGE_DIGITS[digits[index].to_int()]
		for y in rows.size():
			for x in 3:
				if int(rows[y]) & (4 >> x):
					var dot := origin_pixel + Vector2(index * 4 + x, y) * pixel
					_map.draw_rect(Rect2(dot, Vector2.ONE * pixel), Color("#fff4c9"))


func _badge_rect(center: Vector2, scale_factor: float, number: int) -> Rect2:
	var height := clampf(roundf(scale_factor * 0.34), 12, 20)
	return Rect2((center - Vector2.ONE * scale_factor * 0.48).round(),
		Vector2(height + (5.0 if number == 10 else 0.0), height))


func _chart_input(event: InputEvent) -> void:
	if not _moves_visible() or is_instance_valid(_inspection) or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var touch: Vector2
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		touch = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		touch = event.position
	else:
		return
	_layout_view()
	for action: Dictionary in _state.actions:
		if not action.has("cell"):
			continue
		var point := _project_cell(action.cell, _view_origin, _view_scale)
		if Geometry2D.is_point_in_polygon(touch, _hex_outline(point, _view_scale)):
			_map.accept_event()
			_select(action.id)
			return

func _select(action_id: String) -> void:
	if _accepting_actions and not is_instance_valid(_inspection):
		_accepting_actions = false
		if is_instance_valid(_map):
			_map.queue_redraw()
		selected.emit(action_id)
