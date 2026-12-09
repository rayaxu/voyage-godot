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
const SEA := Color("#163146")
const GRID := Color("#47747f")
const OWN := Color("#86c4d6")
const ENEMY := Color("#e09780")
const CREAM := Color("#f4e7ce")

var _state: Dictionary = {}
var _map: Control
var _accepting_actions := false
var _battle: Battle
var _fx: Array[Dictionary] = []

const FX_TTL := 0.5
const FX_FILES := {"muzzle": "fx_muzzle", "splash": "fx_splash",
	"sinking": "fx_sinking", "sail_hit": "fx_sail_hit"}
static var _fx_cache := {}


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


func show_battle(model: Battle, offer_settlement := false,captain_id := "joao") -> void:
	_battle = model
	_fx.clear()
	_state = model.snapshot()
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
		cards.show_duel(duel_state,captain_id)
		return
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	var fleet := HBoxContainer.new()
	fleet.add_theme_constant_override("separation", 16)
	column.add_child(fleet)
	var viewer_ship: Dictionary = _state.player_fleet[_state.active_ship]
	_fleet_summary(fleet, "己方舰队", viewer_ship, OWN)
	_fleet_summary(fleet, "敌方舰队", _state.enemy, ENEMY)
	_map = Control.new()
	_map.mouse_filter = Control.MOUSE_FILTER_STOP
	_map.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	_map.texture_repeat=CanvasItem.TEXTURE_REPEAT_ENABLED
	_map.set_meta("md_art_surface",true)
	_map.gui_input.connect(_chart_input)
	_map.custom_minimum_size = Vector2(280, 184)
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.draw.connect(_draw_chart)
	column.add_child(_map)
	var status := Label.new()
	status.text = "第 %d 回合　%s" % [_state.turn, _state.log]
	if _state.battle_clock >= 0:
		status.text = "%02d:%02d　%s" % [int(_state.battle_clock) >> 1, (int(_state.battle_clock) % 2) * 30, status.text]
	status.add_theme_color_override("font_color", CREAM)
	status.add_theme_font_size_override("font_size", 17)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status)
	_accepting_actions = _state.result.is_empty()
	if not _accepting_actions:
		var outcome := Label.new()
		outcome.text = {"win": "敌方舰队已失去战力", "loss": "你的旗舰已失去战力",
			"retreat": "舰队撤出战场", "draw": "日落休战"}[_state.result]
		column.add_child(outcome)
		if offer_settlement:
			var confirm := Button.new()
			confirm.text = "确认海战结算"
			confirm.pressed.connect(_select.bind("fleet_finish"))
			column.add_child(confirm)
			_accepting_actions = true
		return
	var helm := GridContainer.new()
	helm.columns = 4
	column.add_child(helm)
	for action: Dictionary in _state.actions:
		var button := Button.new()
		button.name = action.id
		button.text = action.label
		button.custom_minimum_size.y = 34
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_select.bind(str(action.id)))
		helm.add_child(button)


func _fleet_summary(parent: Control, title: String, ship: Dictionary, tint: Color) -> void:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	var heading := Label.new()
	heading.text = str(ship.name) if not str(ship.name).is_empty() else title
	heading.add_theme_color_override("font_color", tint)
	heading.add_theme_font_size_override("font_size", 19)
	column.add_child(heading)
	var status := Label.new()
	status.text = "耐久 %d/%d　船员 %d　火炮 %d　弹药 %d" % [ship.hull, ship.hull_max, ship.crew, ship.guns, ship.ammo]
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
	_view_scale = minf((_map.size.x - 16.0) / span.x, (_map.size.y - 14.0) / span.y)
	var anchor := Vector2(center.x + center.y * 0.5, center.y * 0.87) * _view_scale
	_view_origin = _map.size * 0.5 - anchor
	return center


func _draw_chart() -> void:
	_map.draw_texture_rect(_sea_texture(),Rect2(Vector2.ZERO,_map.size),true)
	_map.draw_rect(Rect2(Vector2.ZERO,_map.size),Color(0.025,0.09,0.14,0.22))
	var center := _layout_view()
	_view_center = center
	var scale_factor := _view_scale
	var origin := _view_origin
	var first_row := maxi(0, center.y - VIEW_RADIUS)
	var last_row := mini(Battle.HEIGHT, center.y + VIEW_RADIUS + 1)
	var first_col := maxi(0, center.x - VIEW_RADIUS)
	var last_col := mini(Battle.WIDTH, center.x + VIEW_RADIUS + 1)
	for row in range(first_row, last_row):
		for column in range(first_col, last_col):
			var cell := Vector2i(column, row)
			var center_px := _project_cell(cell, origin, scale_factor)
			var outline := PackedVector2Array()
			for side in 7:
				var angle := PI / 6.0 + float(side) * TAU / 6.0
				outline.append(center_px + Vector2.from_angle(angle) * scale_factor * 0.55)
			_map.draw_polyline(outline, Color(0.63,0.84,1,0.37), 0.8, true)
	for action: Dictionary in _state.actions:
		if action.has("cell"):
			_map.draw_circle(_project_cell(action.cell, origin, scale_factor), scale_factor * 0.16, OWN.darkened(0.25))
	for index in _state.player_fleet.size():
		var ship: Dictionary = _state.player_fleet[index]
		if _draws_as_ship(ship):
			_draw_ship(ship.cell, origin, scale_factor, _ship_art(ship, FLAGSHIP), index==_state.active_ship)
	for index in _state.enemy_fleet.size():
		var ship: Dictionary=_state.enemy_fleet[index]
		if _draws_as_ship(ship):
			_draw_ship(ship.cell,origin,scale_factor,_ship_art(ship, BOW if index==0 else BROADSIDE),false)
	for item: Dictionary in _fx:
		var texture := _fx_texture(str(item.get("kind", "")))
		if texture == null:
			continue
		var at := _project_cell(item["cell"], origin, scale_factor)
		var progress := clampf(float(item["age"]) / FX_TTL, 0.0, 1.0)
		var span := scale_factor * (0.9 + progress * 0.5)
		_map.draw_texture_rect(texture, Rect2(at - Vector2.ONE * span * 0.5, Vector2.ONE * span),
			false, Color(1, 1, 1, 1.0 - progress))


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


func _draw_ship(cell: Vector2i, origin: Vector2, scale_factor: float, art: Texture2D, active: bool) -> void:
	# anything outside the zoom window would spill over the panel chrome
	if absi(cell.x - _view_center.x) > VIEW_RADIUS + 1 or absi(cell.y - _view_center.y) > VIEW_RADIUS + 1:
		return
	var center:=_project_cell(cell,origin,scale_factor)
	var extent:=Vector2.ONE*scale_factor*0.95
	if active:
		_map.draw_arc(center,scale_factor*0.53,0,TAU,32,Color("#ffe69c"),2.0,true)
	_map.draw_texture_rect(art,Rect2(center-extent/2,extent),false)

func _chart_input(event: InputEvent) -> void:
	if not _accepting_actions:return
	var touch: Vector2
	if event is InputEventScreenTouch and event.pressed:touch=event.position
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:touch=event.position
	else:return
	var span:=Vector2(VIEW_RADIUS*2+1.0,(VIEW_RADIUS*2+1.0)*0.87)
	var zoom:=minf((_map.size.x-16.0)/span.x,(_map.size.y-14.0)/span.y)
	var center:=_focus_cell()
	var anchor:=Vector2(center.x+center.y*0.5,center.y*0.87)*zoom
	var origin:=_map.size*0.5-anchor
	for action: Dictionary in _state.actions:
		if action.has("cell") and touch.distance_to(_project_cell(action.cell,origin,zoom))<=zoom*0.5:
			_map.accept_event()
			_select(action.id)
			return

func _select(action_id: String) -> void:
	if _accepting_actions:
		_accepting_actions = false
		selected.emit(action_id)
