extends Control

signal selected(action_id: String)
const WATER = preload("res://art/naval/water.png")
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


func show_battle(model: Battle, offer_settlement := false,captain_id := "joao") -> void:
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


func _draw_chart() -> void:
	_map.draw_texture_rect(WATER,Rect2(Vector2.ZERO,_map.size),true)
	_map.draw_rect(Rect2(Vector2.ZERO,_map.size),Color(0.025,0.09,0.14,0.22))
	var span := Vector2(Battle.WIDTH + (Battle.HEIGHT - 1) * 0.5, Battle.HEIGHT * 0.87)
	var scale_factor := minf((_map.size.x - 16.0) / span.x, (_map.size.y - 14.0) / span.y)
	var origin := (_map.size - span * scale_factor) * 0.5 + Vector2.ONE * scale_factor * 0.5
	for row in Battle.HEIGHT:
		for column in Battle.WIDTH:
			var cell := Vector2i(column, row)
			var center := _project_cell(cell, origin, scale_factor)
			var outline := PackedVector2Array()
			for side in 7:
				var angle := PI / 6.0 + float(side) * TAU / 6.0
				outline.append(center + Vector2.from_angle(angle) * scale_factor * 0.55)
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


## Hull plate for this ship, falling back to the old placeholder art.
func _ship_art(ship: Dictionary, fallback: Texture2D) -> Texture2D:
	var plate := ShipArt.battle_plate(str(ship.get("type", "")))
	return plate if plate != null else fallback


func _draws_as_ship(ship: Dictionary) -> bool:
	return not _state.fleet_mode or ship.hull > 0


func _project_cell(cell: Vector2i, origin: Vector2, scale_factor: float) -> Vector2:
	return origin + Vector2(cell.x + cell.y * 0.5, cell.y * 0.87) * scale_factor


func _draw_ship(cell: Vector2i, origin: Vector2, scale_factor: float, art: Texture2D, active: bool) -> void:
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
	var span:=Vector2(Battle.WIDTH+(Battle.HEIGHT-1)*0.5,Battle.HEIGHT*0.87)
	var zoom:=minf((_map.size.x-16.0)/span.x,(_map.size.y-14.0)/span.y)
	var origin:=(_map.size-span*zoom)*0.5+Vector2.ONE*zoom*0.5
	for action: Dictionary in _state.actions:
		if action.has("cell") and touch.distance_to(_project_cell(action.cell,origin,zoom))<=zoom*0.5:
			_map.accept_event()
			_select(action.id)
			return

func _select(action_id: String) -> void:
	if _accepting_actions:
		_accepting_actions = false
		selected.emit(action_id)
