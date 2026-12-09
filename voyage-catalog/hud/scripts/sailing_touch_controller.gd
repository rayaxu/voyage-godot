extends Node2D
class_name SailingTouchController

## Full-touchscreen sailing controller for Uncharted Waters II remake.
## Uses _unhandled_input so HUD buttons always consume taps first without conflict:
## - Short tap on sea: set golden pixel waypoint + auto-sail
## - Hold & drag anywhere on sea: floating Portolan compass ring for direct steering
## - Short tap on ship: quick toggle anchor / full sail

@export var hud_path: NodePath
@export var full_sail_speed: float = 52.0
@export var half_sail_speed: float = 24.0
@export var drag_threshold_px: float = 12.0

@onready var ship_sprite: Sprite2D = $ShipSprite

var _hud: SailingHUD = null
var _sail_level: int = 2
var _heading_rad: float = 0.0
var _world_pos: Vector2 = Vector2.ZERO
var _has_waypoint: bool = false
var _waypoint_world: Vector2 = Vector2.ZERO

var _touch_active: bool = false
var _is_dragging: bool = false
var _drag_origin_screen: Vector2 = Vector2.ZERO
var _drag_curr_screen: Vector2 = Vector2.ZERO
var _time_acc: float = 0.0

func _ready() -> void:
	if not hud_path.is_empty():
		_hud = get_node_or_null(hud_path) as SailingHUD
	if _hud:
		_hud.sail_level_changed.connect(_on_hud_sail_changed)
		_hud.command_pressed.connect(_on_hud_command)
		_hud.update_voyage_status("1522年5月18日", 12, 85, 78, 42, 100)
		_hud.set_wind(deg_to_rad(225.0), 5)
		_hud.show_log_message("全触屏航海：轻点海面定航点，按住拖拽转向", 3.5)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_begin_pointer(touch.position)
		else:
			_end_pointer(touch.position)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_move_pointer(drag.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_begin_pointer(event.position)
		else:
			_end_pointer(event.position)
	elif event is InputEventMouseMotion and _touch_active:
		_move_pointer(event.position)

func _begin_pointer(screen_pos: Vector2) -> void:
	_touch_active = true
	_is_dragging = false
	_drag_origin_screen = screen_pos
	_drag_curr_screen = screen_pos

func _move_pointer(screen_pos: Vector2) -> void:
	if not _touch_active:
		return
	_drag_curr_screen = screen_pos
	var delta := _drag_curr_screen - _drag_origin_screen
	if delta.length() >= drag_threshold_px:
		_is_dragging = true
		_has_waypoint = false
		_heading_rad = delta.angle()
		if _sail_level == 0:
			_sail_level = 1
			if _hud:
				_hud.set_sail_level(1, false)

func _end_pointer(screen_pos: Vector2) -> void:
	if not _touch_active:
		return
	var center := get_viewport_rect().size * 0.5
	if not _is_dragging:
		var offset_from_ship := screen_pos - center
		if offset_from_ship.length() < 22.0:
			# Tap on ship toggles anchor / full sail
			var next_lvl := 2 if _sail_level == 0 else 0
			_on_hud_sail_changed(next_lvl)
			if _hud:
				_hud.set_sail_level(next_lvl, false)
		else:
			# Tap on sea sets waypoint
			_has_waypoint = true
			_waypoint_world = _world_pos + offset_from_ship
			_heading_rad = offset_from_ship.angle()
			if _sail_level == 0:
				_sail_level = 2
				if _hud:
					_hud.set_sail_level(2, false)
			if _hud:
				_hud.show_log_message("已定航标，自动向目标海域航行")
	elif _hud:
		_hud.show_log_message("转舵完毕，保持当前航向")

	_touch_active = false
	_is_dragging = false

func _on_hud_sail_changed(level: int) -> void:
	_sail_level = level
	if level == 0:
		_has_waypoint = false
	if _hud:
		var msgs := ["已抛锚停船", "切换半帆慢航", "满帆全速破浪前进！"]
		_hud.show_log_message(msgs[level])

func _on_hud_command(cmd_id: String) -> void:
	if not _hud:
		return
	match cmd_id:
		"lookout":
			_hud.show_log_message("瞭望手：西北方可见里斯本港灯塔，海面风平浪静。")
		"measure":
			_hud.show_log_message("星盘测量完毕：坐标已记入航海日志。")
		"chart":
			_hud.show_log_message("展开羊皮纸世界海图（可在此切换海图场景）。")
		"crew":
			_hud.show_log_message("大副报告：水手士气良好，补给可支撑 18 日。")
		"dock":
			_hud.show_log_message("正在靠泊 里斯本 港码头……")

func _process(delta: float) -> void:
	_time_acc += delta
	var speed := full_sail_speed if _sail_level == 2 else (half_sail_speed if _sail_level == 1 else 0.0)

	if _has_waypoint and speed > 0.0:
		var to_wp := _waypoint_world - _world_pos
		if to_wp.length() < 6.0:
			_has_waypoint = false
			if _hud:
				_hud.show_log_message("已抵达预定航标，维持航向。")
		else:
			_heading_rad = to_wp.angle()

	_world_pos += Vector2.from_angle(_heading_rad) * speed * delta

	var vp_size := get_viewport_rect().size
	var center := vp_size * 0.5
	ship_sprite.position = center + Vector2(0.0, round(sin(_time_acc * 3.5) * 1.5))
	ship_sprite.flip_h = cos(_heading_rad) < 0.0

	if _hud:
		var knots := 8.0 if _sail_level == 2 else (4.0 if _sail_level == 1 else 0.0)
		var lat := clampi(38 - int(round(_world_pos.y * 0.02)), -60, 60)
		var lon := clampi(-9 + int(round(_world_pos.x * 0.02)), -180, 180)
		var mm_norm := Vector2(0.55 + _world_pos.x * 0.0004, 0.52 + _world_pos.y * 0.0004)
		_hud.update_navigation(_heading_rad, knots, lat, lon, mm_norm)

	queue_redraw()

## Renders MD-style tile ocean, Portolan rhumb lines, waypoint route & floating drag compass
func _draw() -> void:
	var vp := get_viewport_rect().size
	var center := vp * 0.5

	# 1. Classic MD Prussian-blue nautical sea
	draw_rect(Rect2(Vector2.ZERO, vp), Color("#1d4575"))

	# 2. Subtle Portolan chart rhumb / graticule lines scrolling with sea
	var grid_step := 48.0
	var gx0 := fposmod(-_world_pos.x, grid_step)
	var gy0 := fposmod(-_world_pos.y, grid_step)
	var line_col := Color(0.94, 0.89, 0.75, 0.09)
	var x := gx0
	while x < vp.x:
		draw_line(Vector2(x, 0), Vector2(x, vp.y), line_col, 1.0)
		x += grid_step
	var y := gy0
	while y < vp.y:
		draw_line(Vector2(0, y), Vector2(vp.x, y), line_col, 1.0)
		y += grid_step

	# 3. Rhythmic 16-bit MD pixel wave dashes
	var tile := 24.0
	var ox := fposmod(-_world_pos.x, tile)
	var oy := fposmod(-_world_pos.y, tile)
	var shift := 2.0 if int(_time_acc * 2.5) % 2 == 0 else 0.0
	var wy := oy - tile
	while wy < vp.y + tile:
		var wx := ox - tile
		while wx < vp.x + tile:
			draw_rect(Rect2(wx + 4.0 + shift, wy + 7.0, 6.0, 1.0), Color("#2f639e"))
			draw_rect(Rect2(wx + 13.0 - shift, wy + 17.0, 5.0, 1.0), Color("#2f639e"))
			draw_rect(Rect2(wx + 6.0 + shift, wy + 7.0, 2.0, 1.0), Color("#6ea4d8"))
			wx += tile
		wy += tile

	# 4. Demo Mediterranean / Lisbon coastline (parchment-tinted vintage MD tiles)
	var land_origin := center + Vector2(-210.0, -90.0) - _world_pos * 0.75
	draw_rect(Rect2(land_origin + Vector2(-120, -60), Vector2(220, 118)), Color("#2b669e"))
	draw_rect(Rect2(land_origin + Vector2(-120, -60), Vector2(208, 106)), Color("#d4be84"))
	draw_rect(Rect2(land_origin + Vector2(-120, -60), Vector2(198, 96)), Color("#4d7c42"))
	# Port Lisbon pixel buildings & pier
	draw_rect(Rect2(land_origin + Vector2(56, 16), Vector2(16, 12)), Color("#efe2be"))
	draw_rect(Rect2(land_origin + Vector2(54, 13), Vector2(20, 4)), Color("#a63228"))
	draw_rect(Rect2(land_origin + Vector2(72, 24), Vector2(14, 4)), Color("#784d28"))

	# 5. Active Waypoint + Antique Ink/Gold Dotted Route
	if _has_waypoint:
		var wp_screen := center + (_waypoint_world - _world_pos)
		_draw_pixel_dotted_line(center + Vector2(0, 6), wp_screen, Color("#efe2be", 0.85), 8.0)
		var pulse := 2.0 if int(_time_acc * 4.0) % 2 == 0 else 0.0
		draw_rect(Rect2(wp_screen + Vector2(-6 - pulse, -1), Vector2(4, 2)), Color("#d9b25f"))
		draw_rect(Rect2(wp_screen + Vector2(2 + pulse, -1), Vector2(4, 2)), Color("#d9b25f"))
		draw_rect(Rect2(wp_screen + Vector2(-1, -6 - pulse), Vector2(2, 4)), Color("#d9b25f"))
		draw_rect(Rect2(wp_screen + Vector2(-1, 2 + pulse), Vector2(2, 4)), Color("#d9b25f"))
		draw_rect(Rect2(wp_screen - Vector2(1, 1), Vector2(2, 2)), Color("#a63228"))

	# 6. Floating Portolan Drag Compass (only visible while dragging)
	if _is_dragging:
		var ring_r := 26.0
		for i in range(16):
			var a := (float(i) / 16.0) * TAU
			var pt := _drag_origin_screen + Vector2.from_angle(a) * ring_r
			var col := Color("#a63228") if i == 12 else Color("#efe2be", 0.9)
			draw_rect(Rect2(pt - Vector2(1, 1), Vector2(2, 2)), col)
		_draw_pixel_dotted_line(_drag_origin_screen, _drag_curr_screen, Color("#d9b25f"), 6.0)
		draw_rect(Rect2(_drag_curr_screen - Vector2(3, 3), Vector2(6, 6)), Color("#261a12"))
		draw_rect(Rect2(_drag_curr_screen - Vector2(2, 2), Vector2(4, 4)), Color("#efe2be"))

func _draw_pixel_dotted_line(p0: Vector2, p1: Vector2, col: Color, step: float) -> void:
	var dist := p0.distance_to(p1)
	if dist < step:
		return
	var d := step
	while d < dist:
		var pt := p0.lerp(p1, d / dist)
		draw_rect(Rect2(pt.round() - Vector2(1, 1), Vector2(2, 2)), col)
		d += step
