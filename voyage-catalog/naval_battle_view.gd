extends Control

signal selected(action_id: String)
signal turn_finished

const HD=preload("res://hd/bank.gd")
const Boats=preload("res://hd/flotilla.gd")
const Effects=preload("res://hd/battle.gd")
const Salvo=preload("res://hd/broadside.gd")
const Water=preload("res://hd/ocean.gd")
var _coast
const Playback := preload("res://naval_turn_playback.gd")
var _presentation: Playback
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
const MDGrid = preload("res://md_pixel_display.gd")
const Signals=preload("res://hd/tactical_ink.gd")
const BookShips=preload("res://hd/sea_tokens.gd")
const ShipArt = preload("res://ship_art.gd")
const MDShips = preload("res://md_battle_tiles.gd")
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
const MD_CORNERS := [
	Vector2(-0.375,-0.5), Vector2(0.375,-0.5), Vector2(0.625,0.0),
	Vector2(0.375,0.5), Vector2(-0.375,0.5), Vector2(-0.625,0.0),
]
const HEX_CORNERS := [
	Vector2(-0.289,-0.5),Vector2(0.289,-0.5),Vector2(0.578,0),
	Vector2(0.289,0.5),Vector2(-0.289,0.5),Vector2(-0.578,0),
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
var _md_orders
var _command_page := CommandPage.ROOT
var _command_tabs: GridContainer
var _command_dock: ScrollContainer
var _order_grids: Dictionary[CommandPage, GridContainer] = {}
var _inspection: ColorRect
var _inspection_rows: ScrollContainer
var _inspect_own: Button
var _inspect_enemy: Button
var _fx: Array[Dictionary] = []
var _cursor_status: Label
var _cursor_cell := Vector2i.ZERO
var _cursor_anchor := Vector2i.ZERO
var _cursor_active := false
var _aiming := false
var _attacks := {}
var _manual_legs: Array = []
var _cursor_orders: Dictionary[Vector2i, Dictionary] = {}

const FX_TTL := 0.5
const FX_FILES := {"muzzle": "fx_muzzle", "splash": "fx_splash",
	"sinking": "fx_sinking", "sail_hit": "fx_sail_hit"}
static var _fx_cache := {}


func _pixels_changed() -> void:
	if is_instance_valid(_map): _map.queue_redraw()

func _ready() -> void:
	add_to_group(&"hd_chart_battle")
	MDGrid.register(self, _pixels_changed)
	get_viewport().size_changed.connect(_inset_commands)
	item_rect_changed.connect(_inset_commands)
	_inset_commands()


func presenting() -> bool:
	return _presentation != null


func watch_turn() -> void:
	if _battle != null and is_instance_valid(_map) and is_inside_tree() and not presenting():
		_battle.turn_log.begin(_battle._fleet(true), _battle._fleet(false))


func play_turn(log) -> bool:
	var orders: Array[Dictionary] = log.take()
	if orders.is_empty() or not is_instance_valid(_map) or not is_inside_tree(): return false
	if _battle != null: _battle.take_fx_events()
	_presentation = Playback.new()
	_presentation.start(self, orders)
	return true


func _unlock_playback() -> void:
	if not presenting(): return
	var viewport := get_viewport()
	if viewport != null and viewport.get_meta(&"naval_playback", 0) == get_instance_id():
		viewport.remove_meta(&"naval_playback")
	_presentation = null


func _exit_tree() -> void:
	_unlock_playback()


func can_switch_ship() -> bool:
	if _aiming: return false
	if not _accepting_actions or presenting() or is_instance_valid(_inspection) or _deciding_plot(): return false
	if _state.get("follow_up", false) or _state.get("choose_heading", false): return false
	return _state.get("actions", []).any(func(a): return str(a.id).begins_with("ship_"))


func cycle_ship(direction := 1) -> bool:
	if _aiming and is_cursor_active():
		var variants: Array = _attacks.get(_cursor_cell, [])
		if variants.size() > 1:
			var position := variants.find(_cursor_orders[_cursor_cell])
			_cursor_orders[_cursor_cell] = variants[posmod(position + direction, variants.size())]
			_update_cursor()
		return true
	if not can_switch_ship(): return false
	var total: int = _state.player_fleet.size()
	for step in range(1, total):
		var id := "ship_%d" % posmod(int(_state.active_ship) + step * direction, total)
		if _state.actions.any(func(a): return a.id == id):
			_select(id)
			return true
	return false


func _process(delta: float) -> void:
	if presenting():
		# One slow frame cannot eat a whole movement or salvo. Sailing speed
		# and fast-forward have no bearing on battle presentation.
		if _presentation.tick(minf(delta / maxf(0.001, Engine.time_scale), 0.06)):
			_unlock_playback()
			turn_finished.emit()
		return
	if _battle == null:
		return
	if _md_orders!=null:_md_orders.poll_controls()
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
	_md_orders=null
	_state = state
	if _state.has("battlefield"):
		_direct_commands = false
	_voyage = _find_voyage()
	_command_page = CommandPage.ROOT
	_map = null
	_inset = null
	_inspection = null
	_command_tabs = null
	_command_dock = null
	_cursor_status = null
	_cursor_active = false
	_cursor_orders.clear()
	_attacks.clear()
	_aiming = false
	_manual_legs.clear()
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
			var branch := _branch_commander(_state.enemy)
			if not branch.is_empty():
				duel_state.hostile_name = branch.name
				duel_state.branch_officer = branch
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
	frame.name = "BattleFrame"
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
	if _state.result.is_empty() and not _state.get("challenge", false):
		_prepare_cursor()
		_activate_cursor()


func _build_chart(parent: Control) -> void:
	_map = Control.new()
	_map.name = "BattleChart"
	_map.focus_mode = Control.FOCUS_ALL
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
	_coast=Water.new()
	_coast.mount(_map,true)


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
	_add_cursor_status(column)
	if not _accepting_actions:
		_add_settlement(column, offer_settlement, InteriorTheme.COL_PAPER_HI)
		return
	var dock := _add_command_dock(column)
	var helm := _add_order_grid(dock, 4)
	for action: Dictionary in _state.actions:
		if _cursor_only(action):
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
	_add_cursor_status(theatre)

	var parchment := PanelContainer.new()
	parchment.name = "BattleInstruments"
	parchment.theme_type_variation = &"ScrollDialoguePanel"
	parchment.custom_minimum_size.x = 284
	row.add_child(parchment)
	var instruments := VBoxContainer.new()
	instruments.add_theme_constant_override("separation", 6)
	parchment.add_child(instruments)
	_add_ship_status(instruments)
	if _state.has("battlefield"):
		_add_field_status(instruments)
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


func _add_cursor_status(parent: Control) -> void:
	_cursor_status = _add_label(parent, "BattleCursorStatus", "", 15, InteriorTheme.COL_PAPER_HI)
	_cursor_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_cursor_status.hide()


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
	if _cursor_only(action):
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
	if page == CommandPage.ATTACK and not _state.get("challenge", false):
		_set_command_page(page)
		_aiming = true
		_command_dock.hide()
		_cursor_orders.clear()
		for cell: Vector2i in _attacks: _cursor_orders[cell] = _attacks[cell][0]
		_activate_cursor()
		if not _attacks.is_empty():
			_cursor_cell = _attacks.keys()[0]
			_cursor_anchor = _cursor_cell
			_update_cursor()
		return
	if page == CommandPage.MOVE:
		_set_command_page(page)
		_activate_cursor()
		return
	_set_command_page(CommandPage.ROOT if page == _command_page else page)


func _set_command_page(page: CommandPage) -> void:
	if _aiming:
		_aiming = false
		_prepare_cursor()
	_manual_legs.clear()
	_cursor_active = false
	_command_page = page
	for tab_page: CommandPage in COMMAND_TABS:
		var tab := _command_tabs.get_node(COMMAND_TAB_NAMES[tab_page]) as Button
		tab.theme_type_variation = &"ActiveParchmentButton" if tab_page == page else &""
	for order_page: CommandPage in _order_grids:
		_order_grids[order_page].visible = order_page == page
	_command_dock.scroll_vertical = 0
	_command_dock.visible = page != CommandPage.ROOT
	_map.queue_redraw()
	_update_cursor_status()


func _populate_orders(orders: GridContainer, page: CommandPage) -> void:
	if page == CommandPage.ATTACK and not _state.get("challenge", false): return
	for action: Dictionary in _state.actions:
		if _page_for(action) != page or _cursor_only(action):
			continue
		var caption := str(action.label)
		if action.id == "challenge_flagship" or action.id == "challenge_duel":
			caption = "单挑"
		elif action.id == "retreat":
			caption = "全速撤退"
		orders.add_child(_command_button(action.id, caption, page == CommandPage.ATTACK and action.id != "decline_challenge"))
	if page == CommandPage.TACTICS:
		var retreat := orders.get_node_or_null("retreat") as Button
		if retreat == null:
			retreat = _tactile_button("retreat", "全速撤退")
			retreat.disabled = true
			retreat.focus_mode = Control.FOCUS_NONE
			retreat.tooltip_text = "旗舰到达战场边缘后可撤退"
			orders.add_child(retreat)
		orders.move_child(retreat, 0)
		var hold := orders.get_node_or_null("hold") as Button
		if hold != null:
			orders.move_child(hold, 0)
	if page == CommandPage.MOVE and orders.get_child_count() == 0:
		var has_move: bool = _state.actions.any(func(action: Dictionary) -> bool: return _cursor_only(action))
		_add_label(orders, "ChartOrders", "在海图上选择海格" if has_move else "本舰暂无可移动海格", 15)


# Both battle engines supply a reason. Some names (surrender, flagship_sunk)
# can mean opposite outcomes, so always interpret them from the player's side.
static func settlement_text(state: Dictionary) -> String:
	var reason: String = state.get("resolution", "")
	match state.result:
		"win":
			match reason:
				"enemy_escaped", "enemy_withdrew": return "敌方旗舰已撤离"
				"admiral_duel": return "单挑获胜，敌军投降"
				"flagship_sunk": return "敌方旗舰沉没"
				"surrender", "enemy_surrendered":
					if state.get("enemy", {}).get("hull", 1) <= 0:
						return "敌方旗舰沉没，余舰投降"
					return "敌军已投降"
			return "我方获胜"
		"loss":
			match reason:
				"admiral_duel", "duel_loss": return "单挑落败，我军投降"
				"flagship_sunk": return "我方旗舰沉没"
				"flagship_boarded", "flagship_disabled": return "我方旗舰已失去战力"
				"surrender": return "我军已投降"
			return "我方战败"
		"retreat": return "我方舰队已撤离"
		"draw": return "日落休战" if reason == "sunset" else "双方休战"
	return state.get("log", "")


func _add_settlement(parent: Control, offer: bool, tint: Color) -> void:
	var outcome := _add_label(parent, "BattleOutcome", settlement_text(_state), 18, tint)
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
	if _state.get("actions", []).any(func(a): return str(a.id).begins_with("ship_")):
		var active := "旗舰" if _state.active_ship == 0 else "%d号舰" % (_state.active_ship if _classic_chart() else _state.active_ship+1)
		var title := "第%d回合　指挥%s"%[_state.turn,active]+quoted_ship(_active_ship(),_state.active_ship,10)
		if _battle != null and not _state.has("battlefield"):
			return title + "\n旗舰行动后余舰自动支援。"
		return title + "\n" + str(_state.log).left(16)
	return "第 %d 回合　%s" % [_state.turn, _state.log]


func _active_ship() -> Dictionary:
	return _state.player_fleet[maxi(0, _state.active_ship)]


## Do not show a generic generated “2号舰” inside the name of escort 1.
## This presentation never changes the name in the fleet or in a save.
func _chart_name(hull:Dictionary,n:int) -> String:
	var name_on_record:=str(hull.get("name","")).strip_edges()
	if _classic_chart() and name_on_record in ["旗舰","我方旗舰","敌方旗舰","敌旗舰","僚舰","%d号舰"%(n+1),"%d号舰"%n]:
		return ""
	return name_on_record


func quoted_ship(hull:Dictionary,n:int,limit:int=7) -> String:
	var detail:=_chart_name(hull,n)
	return "「"+detail.left(limit)+"」" if detail!="" else ""


func _ship_caption(ship: Dictionary, index: int) -> String:
	var ship_name: String = _chart_name(ship,index)
	if ship_name.is_empty():
		ship_name = "旗舰" if index == 0 else "僚舰"
	if _classic_chart():return ("＋  " if index==0 else "%02d  "%index)+ship_name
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


func _add_field_status(parent: VBoxContainer) -> void:
	var field: Dictionary = _state.battlefield
	_add_label(parent, "BattlefieldTitle", field.title, 16)
	var wings := PackedStringArray()
	for wing in range(1, field.orders.size()):
		if _state.player_fleet.any(func(ship): return ship.get("wing", 0) == wing and ship.hull > 0 and ship.crew > 0):
			wings.append("%s %s" % [Battle.Battlefield.WINGS[wing], Battle.Battlefield.ORDERS[field.orders[wing]]])
	if not wings.is_empty():
		_add_label(parent, "SquadronOrders", "　".join(wings), 14).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _state.turn < field.arrival_turn and field.reserve_player + field.reserve_enemy > 0:
		var schedule := _add_label(parent, "ReinforcementSchedule",
			"第 %d 轮增援　我 %d · 敌 %d" % [field.arrival_turn, field.reserve_player, field.reserve_enemy], 14)
		schedule.tooltip_text = "海图上的空心圆标示增援入阵的位置。"
	if _state.active_ship in field.spent and _accepting_actions:
		_add_label(parent, "ShipActionStatus", "本舰本轮已行动", 14)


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
	if _md_orders!=null: _md_orders.refresh()
	_inspection.name = "BattleInfoSheet"
	_inspection.color = Color(0.04, 0.09, 0.15, 0.67)
	_inspection.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_inspection)
	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_inspection.add_child(middle)
	var parchment := PanelContainer.new()
	parchment.theme_type_variation = &"ScrollDialoguePanel"
	if _md_orders!=null and _md_orders.enabled:
		parchment.add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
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


func turn_inspection_page() -> void:
	if not is_instance_valid(_inspection) or _inspection.name != "BattleInfoSheet":
		return
	var friendly := not bool(_inspection.get_meta("friendly", true))
	_inspect_fleet(friendly)
	(_inspect_own if friendly else _inspect_enemy).grab_focus()


func _inspect_fleet(friendly: bool) -> void:
	_inspection.set_meta("friendly", friendly)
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
		var caption := _ship_caption(ship, index)
		if ship.get("reserve", false):
			caption += "（待援）"
		elif ship.get("allied", false):
			caption += "（友军）"
		var details := [caption, "%d/%d" % [ship.hull, ship.hull_max],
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


func _branch_commander(ship: Dictionary) -> Dictionary:
	if _voyage == null or not str(ship.get("id","")).begins_with("trade-"):return {}
	var board = _voyage.merchant_board
	var fleet: Dictionary = board.state.fleets.get(board.state.engagement.get("id",""),{})
	var who := str(fleet.get("captain",""))
	return board.registry.get(who,{}) if who.begins_with("branch_") else {}

func _commander_name(ship: Dictionary, friendly: bool, index: int) -> String:
	if not friendly and index == 0:
		var branch := _branch_commander(ship)
		if not branch.is_empty():return str(branch.name)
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
	var previous:=str(_inspection.get_meta("return_tab","InformationTab"))
	remove_child(_inspection)
	_inspection.queue_free()
	_inspection = null
	if _md_orders!=null: _md_orders.refresh()
	var tab:=_command_tabs.get_node_or_null(previous) as Button
	if tab!=null and tab.is_visible_in_tree():tab.grab_focus()
	else:_command_tabs.get_node("InformationTab").grab_focus()
	_map.queue_redraw()


func _input(event: InputEvent) -> void:
	if presenting():
		if event.is_pressed(): get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB and is_visible_in_tree():
		if cycle_ship(-1 if event.shift_pressed else 1):
			get_viewport().set_input_as_handled()
			return
	# A raw PlayStation circle is ui_cancel to Godot. Let the voyage
	# controller translate it once, including inside inspection sheets.
	if event is InputEventJoypadButton and _voyage!=null: return
	if not is_visible_in_tree():
		return
	var back: bool = event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton
			and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed)
	if _deciding_plot():
		if back:
			get_viewport().set_input_as_handled()
			_md_orders.answer_course(false)
		return
	if is_instance_valid(_inspection):
		if back:
			get_viewport().set_input_as_handled()
			_close_inspection()
		return
	if not is_cursor_active() or not _map.has_focus():
		return
	var handled := false
	if back:
		handled = cancel_cursor()
	elif event is InputEventKey and event.pressed:
		if event.is_action_pressed("ui_accept"):
			handled = confirm_cursor()
		else:
			var axis := Vector2(
				int(event.is_action_pressed("ui_right", true)) - int(event.is_action_pressed("ui_left", true)),
				int(event.is_action_pressed("ui_down", true)) - int(event.is_action_pressed("ui_up", true)))
			if axis.is_zero_approx() and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
				axis=_keypad_course(event.keycode)
			handled = steer_cursor(axis)
	if handled:
		get_viewport().set_input_as_handled()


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
var _ship_pixel_step := 0.0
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


func _cursor_only(action: Dictionary) -> bool:
	return action.has("cell") or str(action.id).begins_with("head_") or action.get("chart_only", false)


func _prepare_cursor() -> void:
	_cursor_orders.clear()
	_attacks.clear()
	var home := _focus_cell()
	for action: Dictionary in _state.actions:
		var id: String = action.id
		var kind := id.get_slice("_", 0)
		if action.has("cell"):
			var prior: Dictionary = _cursor_orders.get(action.cell, {})
			if prior.is_empty() or action.get("path", []).size() < prior.get("path", []).size():
				_cursor_orders[action.cell] = action
		elif kind == "head":
			var face := Battle.DIRECTIONS.keys().find(id.trim_prefix("head_"))
			_cursor_orders[Battle.Tactics.step(home, face)] = action
		elif kind in ["fire", "board", "challenge"]:
			var target: Dictionary = _state.enemy_fleet[id.get_slice("_", 1).to_int()]
			if not _attacks.has(target.cell): _attacks[target.cell] = []
			if kind == "board": _attacks[target.cell].push_front(action)
			else: _attacks[target.cell].append(action)
			_cursor_orders[target.cell] = _attacks[target.cell][0]


func _activate_cursor() -> void:
	_cursor_active = true
	_cursor_cell = _focus_cell()
	_cursor_anchor = _cursor_cell
	_map.focus_mode=Control.FOCUS_ALL
	_map.grab_focus()
	_update_cursor()


func is_cursor_active() -> bool:
	return _cursor_active and _accepting_actions and is_visible_in_tree() and not is_instance_valid(_inspection)


# Seville's opening interception plots one reachable leg at a time. Once
# in range (or after moving), the cursor is free to choose a target.
func _plotting() -> bool:
	if _aiming: return false
	if not _classic_chart() or not _state.get("pursuit_helm", false): return false
	if _state.choose_heading or _state.follow_up: return false
	if _state.actions.any(func(a): return str(a.id).get_slice("_", 0) in ["fire", "board"]):
		return false
	return _state.actions.any(func(a): return a.has("path"))


func _deciding_plot() -> bool:
	return _md_orders != null and is_instance_valid(_md_orders.course_prompt)


func _next_legs() -> Array[Vector2i]:
	var steps: Array = _cursor_orders.get(_cursor_cell, {}).get("path", [])
	var cells: Array[Vector2i] = []
	for order: Dictionary in _state.actions:
		if not order.has("path"): continue
		if order.path.size() == steps.size() + 1 and order.path.slice(0, steps.size()) == steps:
			cells.append(order.cell)
	return cells


func _steer_plot(axis: Vector2) -> void:
	var start := _project_cell(_cursor_cell, Vector2.ZERO, 1.0)
	var score := 0.40
	var tied := false
	var dest := _cursor_cell
	for cell in _next_legs():
		var delta := _project_cell(cell, Vector2.ZERO, 1.0) - start
		var alignment := delta.normalized().dot(axis.normalized())
		if alignment > score + 0.001:
			score = alignment
			dest = cell
			tied = false
		elif absf(alignment - score) <= 0.001:
			tied = true
	if dest == _cursor_cell or tied: return
	_cursor_cell = dest
	_update_cursor()
	if _next_legs().is_empty(): _md_orders.ask_course()


func _undo_leg() -> void:
	var path: Array = _cursor_orders.get(_cursor_cell, {}).get("path", [])
	_manual_legs = path.slice(0, maxi(0, path.size()-1))
	_cursor_cell = _focus_cell()
	for index in path.size() - 1:
		_cursor_cell = Battle.Tactics.step(_cursor_cell, path[index])
	_cursor_anchor = _cursor_cell
	_update_cursor()


func _step_target(axis: Vector2) -> void:
	var cells := _attacks.keys()
	if cells.size() < 2: return
	var direction := 1 if axis.x + axis.y >= 0.0 else -1
	# Left/right always traverse the entire formation, even when several
	# targets overlap on one axis. Up/down prefer a ship in that direction.
	cells.sort_custom(func(a:Vector2i,b:Vector2i): return a.x<b.x or (a.x==b.x and a.y<b.y))
	var start := _project_cell(_cursor_cell, Vector2.ZERO, 1.0)
	var best := -1.0
	var choice: Vector2i = cells[posmod(cells.find(_cursor_cell) + direction, cells.size())]
	for cell: Vector2i in cells:
		var delta := _project_cell(cell, Vector2.ZERO, 1.0) - start
		var score := delta.normalized().dot(axis.normalized()) / maxf(delta.length(), 1.0)
		if absf(axis.y)>absf(axis.x) and score > 0.001 and score > best:
			best = score
			choice = cell
	_cursor_cell = choice
	_cursor_anchor = choice
	_update_cursor()


func _free_helm() -> bool:
	return not _aiming and _battle != null and not _state.get("pursuit_helm", false) and not _state.get("choose_heading", false)


## A pending line belongs to an uncommitted movement order. Browsing a ship
## which can be hit from the current location must not submit that movement.
func _resume_course() -> bool:
	if _manual_legs.is_empty() or not _free_helm() or not _attacks.has(_cursor_cell):
		return false
	var cell := _focus_cell()
	for direction in _manual_legs:
		cell = Battle.Tactics.step(cell, direction)
	if _cursor_orders.get(cell, {}).get("path", []) != _manual_legs:
		_manual_legs.clear()
		return false
	_cursor_cell = cell
	_cursor_anchor = cell
	_update_cursor()
	return true

## When the ship has no legal target, say why in the order line. Never
## invent an action from distance alone (e.g. a masked gun in the pursuit).
func _firing_note(_foe:Dictionary) -> String:
	return ""


func _reason_to_close() -> String:
	if _battle == null or not _state.get("fleet_mode",false) or _state.get("player_fleet",[]).is_empty():
		return "射程内没有可攻击的敌船"
	var ship := _active_ship()
	if _state.get("battlefield",{}).get("spent",[]).has(_state.active_ship):
		return "本舰本轮已经行动"
	var gap:=1000
	for foe:Dictionary in _state.enemy_fleet:
		if _draws_as_ship(foe):gap=mini(gap,Battle.Tactics.distance(ship.cell,foe.cell))
	if gap>=1000:return "没有可攻击的敌舰"
	if gap==1:return str(_state.get("boarding_blocked","此刻无法接舷"))
	if not ship.guns:return "本舰未装炮　接舷须相邻"
	if not ship.ammo:return "弹药已尽　接舷须相邻"
	var reach:int=_battle._fire_range(ship)
	if gap>reach:return "射程%d格　最近敌舰%d格"%[reach,gap]
	if _state.get("pursuit_helm",false):return "转舵使船舷朝向敌舰"
	return "本舰暂无攻击机会"


## Numeric keypad keys map to the six neighbours of a staggered column.
## In particular a diagonal step does not require spending two moves.
func _keypad_course(code:Key) -> Vector2:
	match code:
		KEY_KP_7:return Vector2(-1,-1)
		KEY_KP_8:return Vector2.UP
		KEY_KP_9:return Vector2(1,-1)
		KEY_KP_1:return Vector2(-1,1)
		KEY_KP_2:return Vector2.DOWN
		KEY_KP_3:return Vector2(1,1)
		KEY_KP_4:return Vector2.LEFT
		KEY_KP_6:return Vector2.RIGHT
	return Vector2.ZERO


func _follow_cursor(cell: Vector2i) -> bool:
	if not _free_helm(): return true
	var current: Dictionary = _cursor_orders.get(_cursor_cell, {})
	var route: Array = current.get("path", [])
	# D-pad, keys and the mouse share the set of immediately legal targets.
	# A target appearing only *after* a move is not in _attacks.
	if _attacks.has(cell): return true
	if _cursor_cell != _focus_cell() and route.is_empty():
		if not _manual_legs.is_empty():
			_manual_legs = _cursor_orders.get(cell, {}).get("path", []).duplicate()
		return true
	if cell == _focus_cell():
		_manual_legs.clear()
		return true
	if not route.is_empty() and cell == _previous_cell(route):
		_undo_leg()
		return false
	for order: Dictionary in _state.actions:
		if order.get("cell", Vector2i(-1,-1)) == cell and order.has("path") and order.path.size() == route.size()+1 and order.path.slice(0,route.size()) == route:
			_cursor_orders[cell] = order
			_manual_legs = order.path.duplicate()
			return true
	return false


func _previous_cell(route: Array) -> Vector2i:
	var previous := _focus_cell()
	for i in range(route.size()-1): previous = Battle.Tactics.step(previous, route[i])
	return previous


func steer_cursor(axis: Vector2) -> bool:
	if not is_cursor_active() or axis.is_zero_approx():
		return false
	if _deciding_plot(): return true
	if _aiming:
		_step_target(axis)
		return true
	if _plotting():
		_steer_plot(axis)
		return true
	var origin := _project_cell(_cursor_cell, Vector2.ZERO, 1.0)
	var best := 0.45
	var choice := _cursor_cell
	for face in 6:
		var step := Battle.Tactics.step(_cursor_cell, face)
		if not _can_point_at(step):
			continue
		var offset := _project_cell(step, Vector2.ZERO, 1.0) - origin
		var score := offset.dot(axis.normalized())
		if step.y == _cursor_cell.y:
			score += 0.001
		if score > best:
			choice = step
			best = score
	if choice == _cursor_cell or not _follow_cursor(choice): return true
	_cursor_cell = choice
	_cursor_anchor = choice
	_update_cursor()
	return true


func confirm_cursor() -> bool:
	if not is_cursor_active():
		return false
	if _deciding_plot(): return true
	if _cursor_orders.has(_cursor_cell):
		if _plotting() and _cursor_orders[_cursor_cell].has("path"):
			_md_orders.ask_course()
		else:
			_select(_cursor_orders[_cursor_cell].id)
	return true


func cancel_cursor() -> bool:
	if not is_cursor_active():
		return false
	if _deciding_plot():
		_md_orders.answer_course(false)
		return true
	if _aiming:
		_set_command_page(CommandPage.ROOT)
		_command_tabs.get_node("AttackTab").grab_focus()
		return true
	if _resume_course():return true
	if not _manual_legs.is_empty():
		_undo_leg()
		return true
	if _plotting() and _cursor_cell != _focus_cell():
		_undo_leg()
		return true
	if _state.get("pursuit_helm",false):
		if _state.choose_heading:
			_select("cancel_pivot")
			return true
		if _state.follow_up:
			_select("hold")
			return true
	if is_instance_valid(_command_tabs):
		_set_command_page(CommandPage.ROOT)
		_command_tabs.get_node("MoveTab").grab_focus()
	else:
		_cursor_active = false
		_map.release_focus()
		_update_cursor()
	return true


func _can_point_at(cell: Vector2i) -> bool:
	if _aiming: return _attacks.has(cell)
	if _state.get("choose_heading", false) or _plotting():
		return cell == _focus_cell() or _cursor_orders.has(cell)
	return _on_chart(cell)


func _update_cursor() -> void:
	_update_cursor_status()
	_map.queue_redraw()


func _update_cursor_status() -> void:
	if not is_instance_valid(_cursor_status):
		return
	if _md_orders!=null: _md_orders.refresh()
	_cursor_status.visible = is_cursor_active()
	if not _cursor_status.visible:
		return
	var contact:=Signals.hint(self)
	if not contact.is_empty():
		_cursor_status.text=contact
		return
	var action: Dictionary = _cursor_orders.get(_cursor_cell, {})
	if _aiming:
		if action.is_empty():
			_cursor_status.text = _reason_to_close()
		else:
			var index := str(action.id).get_slice("_", 1).to_int()
			var verb := str({"board":"接舷","fire":"炮击","challenge":"单挑"}.get(str(action.id).get_slice("_", 0), "进攻"))
			var ship_code := "敌旗舰" if _classic_chart() and index==0 else "敌%d号舰"%(index if _classic_chart() else index+1)
			_cursor_status.text = verb+"　"+ship_code+quoted_ship(_state.enemy_fleet[index],index)
		return
	if _classic_chart() and _attacks.has(_cursor_cell) and not action.is_empty():
		var enemy_no := str(action.id).get_slice("_",1).to_int()
		var mark:="敌旗舰" if enemy_no==0 else "敌%d号舰"%enemy_no
		var intent:=str({"board":"接舷","fire":"炮击","challenge":"单挑"}.get(str(action.id).get_slice("_",0),"进攻"))
		_cursor_status.text=("原地" if not _manual_legs.is_empty() else "确认")+intent+"　"+mark+quoted_ship(_state.enemy_fleet[enemy_no],enemy_no,6)
		return
	if not _manual_legs.is_empty() and _attacks.has(_cursor_cell):
		_cursor_status.text = "原地" + str(action.label).left(12)
		return
	if not _manual_legs.is_empty() and action.has("path"):
		_cursor_status.text = "航线 %d/%d 格　取消退一格" % [_manual_legs.size(),_active_ship().movement]
		return
	if _deciding_plot():
		_cursor_status.text = "依此航向前进吗？"
		return
	if _plotting() and action.has("path"):
		_cursor_status.text = "确认航线　取消退一格"
		return
	if not action.is_empty():
		if action.id=="move_pivot":
			_cursor_status.text="确认原地转向"
		elif str(action.id).begins_with("head_"):
			_cursor_status.text="确认转舵" if _state.get("pursuit_helm",false) else "只选朝向，选定后结束行动"
		else:
			_cursor_status.text = "确认驶入此海格" if action.has("cell") else "确认%s" % action.label
		return
	var home := _focus_cell()
	if _state.get("choose_heading", false):
		_cursor_status.text = "选择舰艏朝向"
		return
	for ship: Dictionary in _state.enemy_fleet:
		if ship.cell == _cursor_cell and _draws_as_ship(ship):
			var own_reason:=_firing_note(ship)
			if not own_reason.is_empty():
				_cursor_status.text = str(ship.name).left(6)+"　"+own_reason
				return
			var adjacent := Battle.Tactics.distance(home, ship.cell) == 1
			var blocked := str(_state.get("boarding_blocked", "本舰当前无法接舷"))
			if _state.get("battlefield", {}).get("spent", []).has(_state.active_ship):
				blocked = "本舰本轮已经行动"
			if _state.get("pursuit_helm",false) and not adjacent:
				var gunner:Dictionary=_state.player
				if not gunner.guns:_cursor_status.text="本舰未装炮"
				elif not gunner.ammo:_cursor_status.text="弹药已尽"
				elif Battle.Tactics.distance(home,ship.cell)>_state.gun_range:_cursor_status.text="敌舰在射程之外"
				else:_cursor_status.text="请转舵，让船舷朝向敌舰"
				return
			if not adjacent and _battle != null and _state.fleet_mode:
				var battery := _active_ship()
				if not battery.guns:blocked = "本舰未装炮"
				elif not battery.ammo:blocked = "弹药已尽"
				elif Battle.Tactics.distance(home,ship.cell)>_battle._fire_range(battery):blocked = "敌舰在射程之外"
				else:blocked = "暂无攻击机会"
				_cursor_status.text = str(ship.name).left(7) + "　" + blocked
				return
			_cursor_status.text = str(ship.name) + "　" + (blocked if adjacent else "接舷须相邻")
			return
	if _state.get("follow_up",false):
		_cursor_status.text="选择敌舰，取消则结束行动"
		return
	_cursor_status.text = "选择海格或敌舰" if _cursor_cell == home else "本舰无法驶入此海格"


## Fits the tactical chart to its viewport and returns the active cell.
func _overview_dimensions() -> Vector2i:
	return Vector2i(Battle.WIDTH,Battle.HEIGHT)


func _layout_view() -> Vector2i:
	var center := _focus_cell()
	if _direct_commands and is_cursor_active():
		center = _cursor_anchor
	var side := float(VIEW_RADIUS * 2 + 1)
	var span := Vector2(side * _column_pitch(), side)
	var anchor := _project_cell(center, Vector2.ZERO, 1.0)
	if not _direct_commands:
		# Keep both fleets and their current destinations visible at the same zoom.
		var formation := Rect2(anchor, Vector2.ZERO)
		if _state.has("battlefield"):
			for reef: Vector2i in _state.battlefield.reefs:
				formation = formation.expand(_project_cell(reef, Vector2.ZERO, 1.0))
		for ship: Dictionary in _state.player_fleet + _state.enemy_fleet:
			if _draws_as_ship(ship):
				formation = formation.expand(_project_cell(ship.cell, Vector2.ZERO, 1.0))
		for action: Dictionary in _state.actions:
			if action.has("cell"):
				formation = formation.expand(_project_cell(action.cell, Vector2.ZERO, 1.0))
		if presenting():
			for cell in _presentation.bounds:
				formation = formation.expand(_project_cell(cell, Vector2.ZERO, 1.0))
		if is_cursor_active():
			formation = formation.expand(_project_cell(_cursor_anchor, Vector2.ZERO, 1.0))
		span = (formation.size + Vector2.ONE * 2.1).max(Vector2(11.0, 9.0))
		anchor = formation.get_center()
	var room:=_map.size
	var reserve:float=_md_orders.reserved_width() if _md_orders!=null else 0.0
	_view_scale = maxf(1.0, minf((room.x-reserve-28.0) / span.x, (room.y-26.0) / span.y))
	# Keep the water under a selected ship stationary when hiding the orders.
	var midpoint:=room*0.5
	if reserve>0.0: midpoint.x=minf(midpoint.x,room.x-reserve-14.0-span.x*_view_scale*0.5)
	_view_origin = midpoint - anchor * _view_scale
	return center


func _on_chart(cell: Vector2i) -> bool:
	return Rect2i(0, 0, Battle.WIDTH, Battle.HEIGHT).has_point(cell)


func _hull_pitch(cell_pixels: float, width: float) -> float:
	var whole := roundf(cell_pixels * (0.95 if _direct_commands else 1.12) / width)
	# Preserve targeting geometry, even if one more texel would cross the hex.
	if whole * width > cell_pixels * 1.1: whole -= 1.0
	return whole


func _md_raster() -> Vector3:
	if not is_instance_valid(_map) or not _map.is_visible_in_tree(): return Vector3.ZERO
	var density := MDGrid.target_scale(_map)
	# The 32 px model plates and the 16 px fallback can share a
	# battlefield. Use the finest visible grid, measured during draw.
	return MDGrid.raster(_map, maxf(1.0, _ship_pixel_step) / density, Vector2.ZERO, 40.0)


var _v28_flags:Array=[]
func _draw_chart() -> void:
	_v28_flags.clear()
	_ship_pixel_step = 0.0
	var area := Rect2(Vector2.ZERO, _map.size)
	var water := area if _classic_chart() else area.grow(-6)
	if not _classic_chart(): _map.draw_style_box(_chart_paper, area)
	var painted:bool=HD.on and is_instance_valid(_coast) and _coast.enabled
	if not painted:_map.draw_rect(water, CHART_SEA)
	_view_center = _layout_view()
	var scale_factor := _view_scale
	var origin := _view_origin
	if _md_orders==null or not _md_orders.enabled: _draw_grid()
	var shimmer := 0.20 if _direct_commands else (1.0 if _sea_state == "wave" else 0.78)
	if painted:
		var sea_wind = _voyage.sailing_weather if _voyage != null else null
		var shoals: bool = _state.has("battlefield") and not _state.battlefield.reefs.is_empty()
		_coast.tactics(water, origin, scale_factor, _sea_state, sea_wind, shoals)
	elif _classic_chart():
		var density := MDGrid.target_scale(_map)
		var step := maxf(1.0, roundf(scale_factor * density / 16.0))
		var pitch := MDGrid.equal_axes(_map, step / density)
		_map.draw_set_transform(water.position, 0.0, pitch)
		_map.draw_texture_rect(MDShips.sea(), Rect2(Vector2.ZERO, water.size / pitch), true)
		_map.draw_set_transform(Vector2.ZERO)
	else:
		_map.draw_texture_rect(_waves(), water, true, Color(1, 1, 1, shimmer))
	if not painted and _sea_state in ["reef", "storm"]:
		_map.draw_texture_rect(_sea_texture(), water, true, Color(1, 1, 1, 0.14))
	if _state.has("battlefield"):
		_draw_reefs(origin, scale_factor)
		_draw_reserve_markers(origin, scale_factor)
	var moving := _moves_visible()
	var attacking := _direct_commands or _command_page == CommandPage.ATTACK
	var targets := {}
	if moving and _classic_chart():
		_draw_classic_route()
	elif moving:
		for cell: Vector2i in _cursor_orders:
			var order: Dictionary = _cursor_orders[cell]
			if not _cursor_only(order):
				continue
			var point := _project_cell(cell, origin, scale_factor)
			if _md_orders!=null and _md_orders.enabled:
				var step:=clampf(floorf(scale_factor*0.68),10,30)
				var box:=Rect2(point.round()-Vector2.ONE*floorf(step/2),Vector2.ONE*step)
				_map.draw_rect(box.grow(1),CHART_MARKER_SHADOW,false,4)
				_map.draw_rect(box,Color("#acceee"),false,2)
			else:
				if not _direct_commands:
					_map.draw_colored_polygon(_hex_outline(point, scale_factor * 0.88), Color(0.25, 0.64, 1.0, 0.19))
				_draw_cell_highlight(point, scale_factor, false)
			_map.draw_rect(Rect2(point.round() - Vector2.ONE * 2.0, Vector2(4, 4)), CHART_BRASS)
	if attacking:
		for action: Dictionary in _state.actions:
			var action_id: String = action.id
			if action_id.get_slice("_", 0) in ["fire", "board"]:
				# Single-ship orders have no suffix and target the flagship at index 0.
				targets[action_id.get_slice("_", 1).to_int()] = true
	if painted and presenting() and _presentation.current.kind=="move":Salvo.wake(_presentation)
	for index in _state.player_fleet.size():
		var ship: Dictionary = _state.player_fleet[index]
		if _draws_as_ship(ship):
			_draw_ship(ship.cell, origin, scale_factor, _ship_art(ship, FLAGSHIP), index + 1, true, index == _state.active_ship)
	for index in _state.enemy_fleet.size():
		var ship: Dictionary = _state.enemy_fleet[index]
		if _draws_as_ship(ship):
			var art := _ship_art(ship, BOW if index == 0 else BROADSIDE)
			_draw_ship(ship.cell, origin, scale_factor, art, index + 1, false, false, targets.has(index))
	if presenting():
		_presentation.draw()
	elif is_cursor_active():
		if _classic_chart():
			_draw_classic_targets()
		else:
			_draw_cursor()
	for flag in _v28_flags:
		if not Signals.pennant(_map,flag[0],scale_factor,flag[1],flag[2]):
			BookShips.flag(_map,flag[0],scale_factor,flag[1],flag[2])
	for item: Dictionary in _fx:
		if painted:
			if presenting() and _presentation.current.kind in ["board","fire"]:continue
			Effects.fx(_map,str(item.get("kind","")),_project_cell(item["cell"],origin,scale_factor),scale_factor,clampf(float(item["age"])/FX_TTL,0.,1.))
			continue
		var texture := _fx_texture(str(item.get("kind", "")))
		if texture == null:
			continue
		var at := _project_cell(item["cell"], origin, scale_factor)
		var progress := clampf(float(item["age"]) / FX_TTL, 0.0, 1.0)
		var span := scale_factor * (0.9 + progress * 0.5)
		_map.draw_texture_rect(texture, Rect2(at - Vector2.ONE * span * 0.5, Vector2.ONE * span),
			false, Color(1, 1, 1, 1.0 - progress))
	if presenting(): _presentation.draw_losses()


func _draw_reefs(origin: Vector2, scale_factor: float) -> void:
	for cell: Vector2i in _state.battlefield.reefs:
		var center := _project_cell(cell, origin, scale_factor)
		if HD.on:
			Effects.reef(_map,center,scale_factor,cell)
			continue
		var shape := _hex_outline(center, scale_factor * 0.92)
		_map.draw_colored_polygon(shape, Color("#305c60"))
		var rim := shape.duplicate()
		rim.append(shape[0])
		_map.draw_polyline(rim, Color("#a2b09b"), 1.0, true)
		var rock := [Vector2(-0.21, 0.05), Vector2(-0.12, -0.12), Vector2(0.12, -0.16),
			Vector2(0.23, 0.08), Vector2(0.07, 0.19)]
		var points := PackedVector2Array()
		for point: Vector2 in rock:
			points.append(center + point * scale_factor)
		_map.draw_colored_polygon(points, Color("#abb3a1"))


func _draw_reserve_markers(origin: Vector2, scale_factor: float) -> void:
	for friendly in [true, false]:
		var ships: Array = _state.player_fleet if friendly else _state.enemy_fleet
		for ship: Dictionary in ships:
			if not ship.get("reserve", false) or ship.hull <= 0 or ship.crew <= 0:
				continue
			var center := _project_cell(ship.cell, origin, scale_factor)
			var tint := CHART_ACTIVE if friendly else CHART_LOCK_RIM
			_map.draw_arc(center, scale_factor * 0.24, 0, TAU, 20, tint, 1.0, true)


func _moves_visible() -> bool:
	return is_cursor_active() and not _aiming


func _draw_grid() -> void:
	var start := (-_view_origin / _view_scale / Vector2(0.8660254, 1.0)).floor()
	var finish := ((_map.size - _view_origin) / _view_scale / Vector2(0.8660254, 1.0)).ceil()
	var window := Rect2i(Vector2i(start) - Vector2i.ONE, Vector2i(finish - start) + Vector2i.ONE * 2)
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
				var neighbor := Battle.Tactics.step(cell, edge)
				if edge >= 3 and window.has_point(neighbor) and _on_chart(neighbor):
					continue
				grid.append(hex[edge])
				grid.append(hex[(edge + 1) % hex.size()])
	if not grid.is_empty():
		_map.draw_multiline(grid, CHART_GRID, 1.0, true)


# Keep every route cell on the same pixel grid as its ship. Crosses,
# numbers and arrows come from the battle planes, not the sea chart.
func _stamp(cell: Vector2i, symbol: int) -> void:
	var center := _project_cell(cell, _view_origin, _view_scale)
	if HD.on:
		if not Signals.stamp(_map,center,_view_scale,symbol):Effects.mark(_map,center,_view_scale,symbol)
		return
	var density := MDGrid.target_scale(_map)
	var step := _hull_pitch(_view_scale * density, 16.0)
	var size_px := 16.0 * MDGrid.equal_axes(_map, step / density) if step > 0 else Vector2.ONE * _view_scale
	var corner := MDGrid.align(center - size_px * 0.5, _map)
	_map.draw_texture_rect(MDShips.marker(symbol), Rect2(corner, size_px), false)


func _route_to(order: Dictionary) -> Array:
	if order.has("path"): return order.path
	var id := str(order.get("id", ""))
	if id.begins_with("head_"): return [Battle.DIRECTIONS.keys().find(id.trim_prefix("head_"))]
	if not order.has("cell") or order.cell == _focus_cell(): return []
	# The straight-line encounter variant has just a destination.
	var from := _focus_cell()
	var count := Battle.Tactics.distance(from, order.cell)
	for face in 6:
		var cell := from
		for i in count: cell = Battle.Tactics.step(cell, face)
		if cell == order.cell:
			var line := []
			line.resize(count)
			line.fill(face)
			return line
	return []


func _preview_route() -> Dictionary:
	var path := _route_to(_cursor_orders.get(_cursor_cell, {}))
	var route := {}
	var cell := _focus_cell()
	for face: int in path:
		cell = Battle.Tactics.step(cell, face)
		route[cell] = face
	return route


func _draw_classic_route() -> void:
	var route := _preview_route()
	var base := _cursor_cell if not route.is_empty() else _focus_cell()
	var adjacent: Array = _next_legs() if not route.is_empty() else []
	for cell: Vector2i in _cursor_orders:
		var order: Dictionary = _cursor_orders[cell]
		if not _cursor_only(order) or route.has(cell) or cell == _focus_cell(): continue
		var path := _route_to(order)
		if not route.is_empty():
			if cell in adjacent:
				_stamp(cell, MDShips.NEXT)
				continue
			if path.size() <= route.size() or path.slice(0, route.size()) != route.values(): continue
		var near := Battle.Tactics.distance(base, cell) == 1
		_stamp(cell, MDShips.NEXT if near else MDShips.REACH)


func _draw_classic_targets() -> void:
	var route := _preview_route()
	for cell: Vector2i in route:
		_stamp(cell, MDShips.ARROW + int(route[cell]))
	if not route.is_empty():
		var preview: Dictionary = _cursor_orders[_cursor_cell].get("preview", {})
		for cell: Vector2i in preview:
			_stamp(cell, MDShips.BOARD if preview[cell] == "board" else MDShips.FIRE)
		return
	for cell: Vector2i in _cursor_orders:
		var id := str(_cursor_orders[cell].id).get_slice("_", 0)
		if id in ["board", "fire", "challenge"]:
			_stamp(cell, MDShips.FIRE if id == "fire" else MDShips.BOARD)
	_stamp(_cursor_cell, MDShips.SELECTED)


func _draw_cursor() -> void:
	var center := _project_cell(_cursor_cell, _view_origin, _view_scale)
	var outline := _hex_outline(center, _view_scale * 0.91)
	outline.append(outline[0])
	_map.draw_polyline(outline, CHART_MARKER_SHADOW, 5.0, true)
	_map.draw_polyline(outline, Color.WHITE, 2.0, true)
	var order: Dictionary = _cursor_orders.get(_cursor_cell, {})
	if order.is_empty():
		return
	if str(order.id).begins_with("board"):
		var anchor := center + Vector2(_view_scale * 0.24, -_view_scale * 0.22)
		var radius := clampf(_view_scale * 0.25, 9.0, 15.0)
		_map.draw_circle(anchor, radius, CHART_MARKER_SHADOW, true, -1.0, true)
		_map.draw_circle(anchor, radius, CHART_ACTIVE, false, 1.5, true)
		for direction in [-1.0, 1.0]:
			var blade := Vector2(direction, -1.0) * radius * 0.48
			var crossguard := blade.orthogonal() * 0.40
			_map.draw_line(anchor - blade, anchor + blade, Color.WHITE, 2.0, true)
			_map.draw_line(anchor - blade * 0.55 - crossguard, anchor - blade * 0.55 + crossguard, CHART_ACTIVE, 2.0, true)
	elif str(order.id).begins_with("fire"):
		_map.draw_circle(center, _view_scale * 0.27, CHART_LOCK_RIM, false, 2.0, true)


func _hex_outline(center: Vector2, scale_factor: float) -> PackedVector2Array:
	var outline := PackedVector2Array()
	# The original chart uses 16 px per column and an 8 px half-step.
	# The midpoint bisectors meet at 3/8 and 5/8, exactly tiling the chart.
	for corner: Vector2 in (MD_CORNERS if _classic_chart() else HEX_CORNERS):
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
	if HD.on and HD.REALISTIC_TACTICS:return fallback
	var plate := ShipArt.battle_plate(str(ship.get("type", "")))
	return plate if plate != null else fallback


func _draws_as_ship(ship: Dictionary) -> bool:
	if presenting() and (ship.hull <= 0 or ship.crew <= 0 or ship.get("escaped", false)): return false
	return not _state.fleet_mode or (ship.hull > 0 and ship.get("status", "afloat") == "afloat"
		and (not _state.has("battlefield") or ship.crew > 0)
		and not ship.get("escaped", false) and not ship.get("reserve", false))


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


func _classic_chart() -> bool:
	return _md_orders != null and _md_orders.enabled and _state.has("courses")


func _column_pitch() -> float:
	return 1.0 if _classic_chart() else 0.8660254


func _project_cell(cell: Vector2i, origin: Vector2, scale_factor: float) -> Vector2:
	return origin + Vector2(cell.x * _column_pitch(), cell.y + 0.5 * (cell.x & 1)) * scale_factor


func _draw_ship(cell: Vector2i, origin: Vector2, scale_factor: float, art: Texture2D,
		number: int, friendly: bool, active: bool, targeted := false) -> void:
	if _direct_commands and (absi(cell.x - _view_center.x) > VIEW_RADIUS + 1 or absi(cell.y - _view_center.y) > VIEW_RADIUS + 1):
		return
	var center := _project_cell(cell, origin, scale_factor)
	if presenting():
		active = false
		if number - 1 + (0 if friendly else _state.player_fleet.size()) == _presentation.current.actor:
			center = _presentation.actor_point()
	var extent := Vector2.ONE * scale_factor * (0.95 if _direct_commands else 1.12)
	if active and not _classic_chart():
		_draw_cell_highlight(center, scale_factor, true)
	elif targeted and not _classic_chart():
		var radius := scale_factor * 0.46
		_map.draw_arc(center, radius, 0, TAU, 48, CHART_LOCK_RIM, 5.0, true)
		_map.draw_arc(center, radius, 0, TAU, 48, CHART_LOCK, 3.0, true)
	if HD.on and HD.REALISTIC_TACTICS:
		var side:Array=_state.player_fleet if friendly else _state.enemy_fleet
		var position_in_line:=number-1+int(0 if friendly else _state.player_fleet.size())
		var bearing:int=0 if friendly else 3
		if _state.has("courses") and position_in_line<_state.courses.size():
			bearing=posmod(int(_state.courses[position_in_line]),6)
		var current:Dictionary=side[number-1]
		var id:String=Boats.fallback(current)
		var seconds:=-1.
		if presenting() and _presentation.current.kind=="move" and _presentation.current.actor==position_in_line:
			var moved_time:float=_presentation.elapsed-Playback.SELECT
			if moved_time>=0. and moved_time<Playback.PER_HEX*_presentation.current.faces.size():
				seconds=moved_time
		Boats.tactical(_map,id,bearing,center,scale_factor,friendly,active and not _classic_chart(),targeted and not _classic_chart(),seconds)
		Effects.badge(_map,center,scale_factor,friendly,number)
		if _ship_pixel_step==0.0:_ship_pixel_step=1.0
		return
	var original := false
	if _state.has("courses"):
		var fleet: Array = _state.player_fleet if friendly else _state.enemy_fleet
		var slot: int = number - 1 + (0 if friendly else _state.player_fleet.size())
		var record: Dictionary = fleet[number - 1]
		var model := str(record.get("type", ""))
		# The art lookup must never change the ship record, course or hit area.
		if HD.on and HD.paint_battle and slot<_state.courses.size():
			if BookShips.draw_unit(_map,BookShips.chart_model(record),int(_state.courses[slot]),center,scale_factor):
				if _classic_chart():_v28_flags.append([center,number,friendly])
				else:Effects.badge(_map,center,scale_factor,friendly,number)
				if _ship_pixel_step==0.:_ship_pixel_step=1.
				return
		# Some scripted enemies only have a name and crew limit.
		if MDShips.family(model) < 0:
			model = "galleon" if int(record.get("crew_max", 0)) >= 180 else "carrack"
		if slot < _state.courses.size():
			var image := MDShips.hull(model, int(_state.courses[slot]), friendly)
			if image != null:
				original = true
				art = image
	var corner := center - extent * .5
	if original or MDGrid.enabled(self):
		var density := MDGrid.target_scale(_map)
		var cell_pixels := scale_factor * density
		var whole := _hull_pitch(cell_pixels, art.get_width())
		if whole >= 1.0:
			extent = art.get_size() * MDGrid.equal_axes(_map, whole / density)
		# Fractionally reduced or single-pixel art cannot support a beam.
		var step := maxf(1.0, whole)
		if _ship_pixel_step == 0.0 or step < _ship_pixel_step:
			_ship_pixel_step = step
		corner = MDGrid.align(center - extent * .5, _map)
	_map.draw_texture_rect(art, Rect2(corner, extent), false)
	if original and _classic_chart() and number <= 10:
		if HD.on and HD.paint_battle:
			_v28_flags.append([center,number,friendly])
			return
		_map.draw_texture_rect(MDShips.number(number, friendly), Rect2(corner, extent * 0.5), false)
		return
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
		Vector2(height + (5.0 if number >= 10 else 0.0), height))


func _chart_input(event: InputEvent) -> void:
	if _deciding_plot() or not _accepting_actions or is_instance_valid(_inspection) or _state.get("challenge", false) \
			or event.device == InputEvent.DEVICE_ID_EMULATION or not _state.result.is_empty():
		return
	var touch: Vector2
	var commit := true
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		touch = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		touch = event.position
	elif event is InputEventMouseMotion and is_cursor_active():
		touch = event.position
		commit = false
	else:
		return
	_layout_view()
	var point := (touch - _view_origin) / _view_scale
	var column := roundi(point.x / _column_pitch())
	for x in range(column - 1, column + 2):
		var cell := Vector2i(x, roundi(point.y - 0.5 * (x & 1)))
		if not _can_point_at(cell):
			continue
		if not Geometry2D.is_point_in_polygon(touch, _hex_outline(_project_cell(cell, _view_origin, _view_scale), _view_scale)):
			continue
		if not is_cursor_active():
			_activate_cursor()
		_cursor_cell = cell
		if not _manual_legs.is_empty() and not _attacks.has(cell):
			_manual_legs = _cursor_orders.get(cell, {}).get("path", []).duplicate()
		_update_cursor()
		if commit:
			_map.accept_event()
			confirm_cursor()
		return

func _select(action_id: String) -> void:
	if _accepting_actions and not is_instance_valid(_inspection):
		_accepting_actions = false
		_update_cursor_status()
		if is_instance_valid(_map):
			_map.queue_redraw()
		selected.emit(action_id)

## On the MD chart, the leading cross belongs to the flagship. The nine
## numbered pennants start on the next vessel. The order IDs remain zero based.
## The order panel is attached after the initial text has been laid out.
func refresh_chart_captions() -> void:
	if _state.is_empty() or not _state.has("player_fleet") or _state.player_fleet.is_empty():return
	var log_label:=find_child("BattleLog",true,false) as Label
	var title:=find_child("SelectedShip",true,false) as Label
	if log_label!=null:log_label.text=_battle_log()
	if title!=null:title.text=_ship_caption(_active_ship(),maxi(0,_state.active_ship))
	if is_instance_valid(_inspection) and _inspection.name=="BattleInfoSheet":
		_inspect_fleet(bool(_inspection.get_meta("friendly",true)))
