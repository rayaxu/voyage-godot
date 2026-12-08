extends Control

signal entered(action_id: String)
const TILE := 16.0
const STEP := 0.12
const MANOR := Vector2i(25, 13)
# Cells immediately outside the doors, in the original MD town coordinates.
const ENTRANCES := {
	"palace": Vector2i(16, 5), "home": MANOR, "yard": Vector2i(27, 25), "church": Vector2i(3, 22),
	"pier": Vector2i(19, 25), "inn": Vector2i(27, 19), "shop": Vector2i(5, 10),
	"market": Vector2i(11, 22), "guild": Vector2i(11, 10), "bank": Vector2i(22, 19),
}

const SEVILLE_PIER := Vector2i(13, 23)

var port := "lisbon"
var captain_id := "joao"
var entrances := ENTRANCES.duplicate()
var cell := MANOR
var scene_actions: Array[String] = []
var conversations: Dictionary = {}
var _grid := AStarGrid2D.new()
var _route: Array[Vector2i] = []
var _arrival := ""
var _timer := 0.0
var _map := preload("res://md_town_map.gd").new()
var _actor: Texture2D
var _poses := {}


func _ready() -> void:
	focus_mode = FOCUS_CLICK
	clip_contents = true
	texture_filter = TEXTURE_FILTER_NEAREST
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s_streets.json" % port))
	_grid.region = Rect2i(0, 0, rows[0].length(), rows.size())
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_grid.update()
	for y in rows.size():
		for x in rows[y].length():
			_grid.set_point_solid(Vector2i(x, y), rows[y][x] != ".")
	if not _map.load_port(port):
		push_error("港口图块加载失败 (%s)" % port)
		_map = null
	for direction in ["left","right","up","down"]:
		_poses[direction] = load("res://art/actors/%s_%s.png" % [captain_id, direction])
	_actor = _poses.down


func walkable(point: Vector2i) -> bool:
	return _grid.region.has_point(point) and not _grid.is_point_solid(point)


func set_position_cell(point: Vector2i) -> bool:
	if not walkable(point):
		return false
	cell = point
	_route.clear()
	_arrival = ""
	queue_redraw()
	return true


func go_to(action: String) -> void:
	if action not in scene_actions:
		return
	if conversations.has(action):
		_walk_to(conversations[action].stand, action)
		return
	var door := "home" if action == "go_home" else action
	if entrances.has(door):
		_walk_to(entrances[door], action)


func _walk_to(dest: Vector2i, action := "") -> void:
	if not walkable(dest):
		return
	var path := _grid.get_id_path(cell, dest)
	if path.is_empty():
		return
	path.pop_front()
	_route = path
	_arrival = action
	if _route.is_empty():
		_enter_if_requested()


func _enter_if_requested() -> void:
	if not _arrival.is_empty():
		var action := _arrival
		_arrival = ""
		entered.emit(action)


func _physics_process(delta: float) -> void:
	_timer -= delta
	if _timer > 0:
		return
	var previous := cell
	var direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down") if has_focus() else Vector2.ZERO
	if direction != Vector2.ZERO:
		_route.clear()
		_arrival = ""
		var move := Vector2i(signi(roundi(direction.x)), 0) if abs(direction.x) > abs(direction.y) else Vector2i(0, signi(roundi(direction.y)))
		if move == Vector2i.UP and _try_door(cell):
			return
		if walkable(cell + move):
			cell += move
	elif not _route.is_empty():
		cell = _route.pop_front()
	else:
		return
	_timer = STEP
	if previous != cell:
		var delta_cell := cell - previous
		var key := "left" if delta_cell.x < 0 else "right" if delta_cell.x > 0 else "up" if delta_cell.y < 0 else "down"
		_actor = _poses[key]
	queue_redraw()
	if _route.is_empty():
		_enter_if_requested()


func _try_door(step_cell: Vector2i) -> bool:
	for action in scene_actions:
		var door := "home" if action == "go_home" else action
		if entrances.get(door) == step_cell:
			go_to(action)
			return true
	return false


func _zoom() -> float:
	return minf(size.x / (15 * TILE), size.y / (13 * TILE))


func _origin() -> Vector2:
	var world := Vector2(_map.WORLD_SIZE)
	var visible_size := size / _zoom()
	var center := (Vector2(cell) + Vector2(0.5, 0.5)) * TILE
	return Vector2(clampf(center.x - visible_size.x * 0.5, 0, maxf(world.x - visible_size.x, 0)),
		clampf(center.y - visible_size.y * 0.5, 0, maxf(world.y - visible_size.y, 0)))


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		for action: String in conversations:
			if cell == conversations[action].stand:
				go_to(action)
				accept_event()
				return
	if not ((event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed)
			or (event is InputEventScreenTouch and event.pressed)):
		return
	grab_focus()
	var point := Vector2i(((_origin() + event.position / _zoom()) / TILE).floor())
	for action: String in conversations:
		if point == conversations[action].position:
			go_to(action)
			accept_event()
			return
	if not _try_door(point + Vector2i.DOWN) and not _try_door(point):
		_walk_to(point)
	accept_event()


func _draw() -> void:
	if _map == null or size.x < 1 or size.y < 1:
		return
	var zoom := _zoom()
	draw_set_transform(-_origin() * zoom, 0, Vector2(zoom, zoom))
	_map.draw_on(self, Rect2(_origin(), size / zoom))
	for conversation: Dictionary in conversations.values():
		var center := (Vector2(conversation.position) + Vector2(0.5, 0.5)) * TILE
		draw_circle(center, 5.5, Color("152d3a"))
		draw_circle(center, 5.5, Color("ead29a"), false, 1.0)
		draw_circle(center - Vector2(0, 2), 0.8, Color("ead29a"))
		draw_line(center, center + Vector2(0, 3), Color("ead29a"), 1.0)
	if _actor:
		draw_texture(_actor, Vector2(cell) * TILE + Vector2(0, -8))
