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
const InteriorTheme := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const PortLayout := preload("res://port_ui/scripts/responsive_layout.gd")
const COMMAND_HEIGHT := 42.0
const COMMAND_DOCK_HEIGHT := 138.0

const CHART_SEA := Color("#1d436a")
const CHART_HEX := Color("#265684")
const CHART_GRID := Color(0.88, 0.80, 0.60, 0.30)
const CHART_RHUMB := Color(0.88, 0.80, 0.60, 0.095)
const CHART_ROSE := Color(0.88, 0.80, 0.60, 0.20)
const CHART_BRASS := Color("#ecc263")
const CHART_ACTIVE := Color("#ffdc83")
const CHART_MARKER_SHADOW := Color("#132b43")
const CHART_LOCK := Color("#b83428")
const CHART_LOCK_RIM := Color("#f2c6a0")
# Corners share edges at the chart projection's 0.87 row step.
const HEX_CORNERS := [
	Vector2(0.5, 0.29), Vector2(0, 0.58), Vector2(-0.5, 0.29),
	Vector2(-0.5, -0.29), Vector2(0, -0.58), Vector2(0.5, -0.29),
]
const HEX_EDGE_NEIGHBORS := [
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0),
	Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0),
]

var _state: Dictionary = {}
var _map: Control
var _inset: MarginContainer
var _chart_paper: StyleBox
var _accepting_actions := false
var _battle: Battle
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


func show_battle(model: Battle, offer_settlement := false, captain_id := "joao") -> void:
	_battle = model
	_show_battle_state(model.snapshot(), offer_settlement, captain_id)


func _show_battle_state(state: Dictionary, offer_settlement: bool, captain_id: String) -> void:
	_fx.clear()
	_state = state
	_map = null
	_inset = null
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
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_inset.add_child(column)
	var fleet := HBoxContainer.new()
	fleet.add_theme_constant_override("separation", 8)
	column.add_child(fleet)
	var viewer_ship: Dictionary = _state.player_fleet[_state.active_ship]
	_fleet_summary(fleet, "己方舰队", viewer_ship, InteriorTheme.COL_SEPIA)
	_fleet_summary(fleet, "敌方舰队", _state.enemy, InteriorTheme.COL_CRIMSON)
	_chart_paper = theme.get_stylebox("panel", "PanelContainer")
	_map = Control.new()
	_map.name = "BattleChart"
	_map.mouse_filter = Control.MOUSE_FILTER_STOP
	_map.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_map.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_map.set_meta("md_art_surface", true)
	_map.clip_contents = true
	_map.gui_input.connect(_chart_input)
	_map.custom_minimum_size = Vector2(280, 144)
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.draw.connect(_draw_chart)
	column.add_child(_map)
	var briefing := PanelContainer.new()
	briefing.theme_type_variation = &"InsetPanel"
	column.add_child(briefing)
	var status := Label.new()
	status.text = "第 %d 回合　%s" % [_state.turn, _state.log]
	if _state.battle_clock >= 0:
		status.text = "%02d:%02d　%s" % [int(_state.battle_clock) >> 1, (int(_state.battle_clock) % 2) * 30, status.text]
	status.add_theme_font_size_override("font_size", 16)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	briefing.add_child(status)
	_accepting_actions = _state.result.is_empty()
	if not _accepting_actions:
		var outcome := Label.new()
		outcome.text = {"win": "敌方舰队已失去战力", "loss": "你的旗舰已失去战力",
			"retreat": "舰队撤出战场", "draw": "日落休战"}[_state.result]
		outcome.add_theme_color_override("font_color", InteriorTheme.COL_PAPER_HI)
		outcome.add_theme_font_size_override("font_size", 18)
		column.add_child(outcome)
		if offer_settlement:
			column.add_child(_command_button("fleet_finish", "确认海战结算", true))
			_accepting_actions = true
		return
	var dock := ScrollContainer.new()
	dock.name = "CommandDock"
	dock.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dock.follow_focus = true
	column.add_child(dock)
	var helm := GridContainer.new()
	helm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	helm.add_theme_constant_override("h_separation", 6)
	helm.add_theme_constant_override("v_separation", 6)
	dock.add_child(helm)
	for action: Dictionary in _state.actions:
		if action.get("chart_only", false):
			continue
		var action_id := str(action.id)
		var primary := action_id.get_slice("_", 0) in ["fire", "board", "challenge"] or action_id == "accept_challenge"
		helm.add_child(_command_button(action_id, str(action.label), primary))
	dock.resized.connect(_fit_command_dock.bind(dock, helm))
	frame.resized.connect(_fit_command_dock.bind(dock, helm))
	helm.minimum_size_changed.connect(_fit_command_dock.bind(dock, helm))
	_fit_command_dock(dock, helm)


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
	var button := Button.new()
	button.name = action_id
	button.text = caption
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.y = COMMAND_HEIGHT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 16)
	if primary:
		button.theme_type_variation = &"CrimsonButton"
		button.add_theme_color_override("font_focus_color", InteriorTheme.COL_PAPER_HI)
		button.add_theme_color_override("font_hover_pressed_color", InteriorTheme.COL_PAPER_LT)
	button.pressed.connect(_select.bind(action_id))
	return button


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


## Recomputes scale and origin so the focus cell sits in the middle.
func _layout_view() -> Vector2i:
	var center := _focus_cell()
	var side := float(VIEW_RADIUS * 2 + 1)
	var span := Vector2(side, side * 0.87)
	_view_scale = minf((_map.size.x - 28.0) / span.x, (_map.size.y - 26.0) / span.y)
	var anchor := Vector2(center.x + center.y * 0.5, center.y * 0.87) * _view_scale
	_view_origin = _map.size * 0.5 - anchor
	return center


func _on_chart(cell: Vector2i) -> bool:
	return Rect2i(0, 0, Battle.WIDTH, Battle.HEIGHT).has_point(cell)


func _draw_chart() -> void:
	var area := Rect2(Vector2.ZERO, _map.size)
	var water := area.grow(-6)
	_map.draw_style_box(_chart_paper, area)
	_map.draw_rect(water, CHART_SEA)
	var center := _layout_view()
	_view_center = center
	var scale_factor := _view_scale
	var origin := _view_origin
	var window := Rect2i(center - Vector2i.ONE * VIEW_RADIUS, Vector2i.ONE * (VIEW_RADIUS * 2 + 1))
	var grid := PackedVector2Array()
	for row in range(window.position.y, window.end.y):
		for column in range(window.position.x, window.end.x):
			var cell := Vector2i(column, row)
			if not _on_chart(cell):
				continue
			var hex := _hex_outline(_project_cell(cell, origin, scale_factor), scale_factor)
			_map.draw_colored_polygon(hex, CHART_HEX)
			for edge in hex.size():
				# Draw shared edges once so their translucent strokes stay even.
				var neighbor := cell + Vector2i(HEX_EDGE_NEIGHBORS[edge])
				if edge >= 3 and window.has_point(neighbor) and _on_chart(neighbor):
					continue
				grid.append(hex[edge])
				grid.append(hex[(edge + 1) % hex.size()])
	_map.draw_texture_rect(_sea_texture(), water, true, Color(1, 1, 1, 0.16))
	_draw_rhumb_lines(water.grow(-1))
	_map.draw_multiline(grid, CHART_GRID, 1.0, true)
	var targets := {}
	for action: Dictionary in _state.actions:
		if action.has("cell"):
			var point := _project_cell(action.cell, origin, scale_factor)
			_draw_cell_highlight(point, scale_factor, false)
			_map.draw_circle(point, scale_factor * 0.08, CHART_BRASS, true, -1.0, true)
		else:
			var action_id: String = action.id
			if action_id.get_slice("_", 0) in ["fire", "board"]:
				# Single-ship orders have no suffix and target the flagship at index 0.
				targets[action_id.get_slice("_", 1).to_int()] = true
	for index in _state.player_fleet.size():
		var ship: Dictionary = _state.player_fleet[index]
		if _draws_as_ship(ship):
			_draw_ship(ship.cell, origin, scale_factor, _ship_art(ship, FLAGSHIP), index == _state.active_ship)
	for index in _state.enemy_fleet.size():
		var ship: Dictionary = _state.enemy_fleet[index]
		if _draws_as_ship(ship):
			var art := _ship_art(ship, BOW if index == 0 else BROADSIDE)
			_draw_ship(ship.cell, origin, scale_factor, art, false, targets.has(index))
	for item: Dictionary in _fx:
		var texture := _fx_texture(str(item.get("kind", "")))
		if texture == null:
			continue
		var at := _project_cell(item["cell"], origin, scale_factor)
		var progress := clampf(float(item["age"]) / FX_TTL, 0.0, 1.0)
		var span := scale_factor * (0.9 + progress * 0.5)
		_map.draw_texture_rect(texture, Rect2(at - Vector2.ONE * span * 0.5, Vector2.ONE * span),
			false, Color(1, 1, 1, 1.0 - progress))


func _hex_outline(center: Vector2, scale_factor: float) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for corner: Vector2 in HEX_CORNERS:
		outline.append(center + corner * scale_factor)
	return outline


func _draw_rhumb_lines(water: Rect2) -> void:
	var rose := water.position + water.size * Vector2(0.145, 0.67)
	for bearing in 16:
		var direction := Vector2.from_angle(float(bearing) * TAU / 16.0)
		var edge := Vector2(water.end.x if direction.x > 0 else water.position.x,
			water.end.y if direction.y > 0 else water.position.y)
		var reach := (edge - rose).abs() / direction.abs().max(Vector2(0.001, 0.001))
		_map.draw_line(rose, rose + direction * minf(reach.x, reach.y), CHART_RHUMB, 1.0, true)
	var radius := clampf(water.size.y * 0.09, 12.0, 28.0)
	_map.draw_arc(rose, radius, 0, TAU, 48, CHART_ROSE, 1.0, true)
	_map.draw_arc(rose, radius * 0.73, 0, TAU, 32, CHART_RHUMB, 1.0, true)
	for cardinal in 4:
		var direction := Vector2.from_angle(float(cardinal) * TAU / 4.0)
		var wing := direction.orthogonal() * radius * 0.16
		var base := rose + direction * radius * 0.22
		var tip := rose + direction * radius * 1.26
		_map.draw_colored_polygon(PackedVector2Array([base - wing, tip, base + wing]), CHART_ROSE)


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
		active: bool, targeted := false) -> void:
	# anything outside the zoom window would spill over the panel chrome
	if absi(cell.x - _view_center.x) > VIEW_RADIUS + 1 or absi(cell.y - _view_center.y) > VIEW_RADIUS + 1:
		return
	var center := _project_cell(cell, origin, scale_factor)
	var extent := Vector2.ONE * scale_factor * 0.95
	if active:
		_draw_cell_highlight(center, scale_factor, true)
	elif targeted:
		var radius := scale_factor * 0.46
		_map.draw_arc(center, radius, 0, TAU, 48, CHART_LOCK_RIM, 5.0, true)
		_map.draw_arc(center, radius, 0, TAU, 48, CHART_LOCK, 3.0, true)
	_map.draw_texture_rect(art, Rect2(center - extent * 0.5, extent), false)

func _chart_input(event: InputEvent) -> void:
	if not _accepting_actions or event.device == InputEvent.DEVICE_ID_EMULATION:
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
		if action.has("cell") and touch.distance_to(_project_cell(action.cell, _view_origin, _view_scale)) <= _view_scale * 0.5:
			_map.accept_event()
			_select(action.id)
			return

func _select(action_id: String) -> void:
	if _accepting_actions:
		_accepting_actions = false
		selected.emit(action_id)
