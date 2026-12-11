extends Control

signal tapped(point: Vector2)
signal steering_started

const DRAG_THRESHOLD := 10.0
const TOUCH_MOUSE_GUARD_MS := 250
const KEYS := {
	KEY_UP: Vector2i.UP, KEY_W: Vector2i.UP,
	KEY_DOWN: Vector2i.DOWN, KEY_S: Vector2i.DOWN,
	KEY_LEFT: Vector2i.LEFT, KEY_A: Vector2i.LEFT,
	KEY_RIGHT: Vector2i.RIGHT, KEY_D: Vector2i.RIGHT,
}

var _keys: Array[int] = []
var _finger_id := -1
var _mouse_down := false
var _last_touch_ms := -TOUCH_MOUSE_GUARD_MS
var _drag_moved := false
var _origin := Vector2.ZERO
var _pointer := Vector2.ZERO
var _steering := Vector2i.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 10


static func movement_key(event: InputEventKey) -> int:
	return event.keycode if event.keycode != 0 else event.physical_keycode


func direction() -> Vector2i:
	if _steering != Vector2i.ZERO:
		return _steering
	return Vector2i.ZERO if _keys.is_empty() else KEYS[_keys.back()]


func reset() -> void:
	_keys.clear()
	_cancel_pointer()


func handle_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := movement_key(event)
		if not KEYS.has(key):
			return
		get_viewport().set_input_as_handled()
		if not event.pressed:
			_keys.erase(key)
		elif not event.echo and key not in _keys:
			_keys.append(key)
			steering_started.emit()
		return

	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		if event.index == _finger_id and (not event.pressed or event.canceled):
			get_viewport().set_input_as_handled()
			_last_touch_ms = Time.get_ticks_msec()
			if event.canceled:
				_cancel_pointer()
			else:
				_end_pointer(event.position)
		elif event.pressed and not event.canceled and _finger_id == -1 and _contains(event.position):
			get_viewport().set_input_as_handled()
			_cancel_pointer()
			_finger_id = event.index
			_last_touch_ms = Time.get_ticks_msec()
			_begin_pointer(event.position)
	elif event is InputEventScreenDrag and event.index == _finger_id:
		get_viewport().set_input_as_handled()
		_move_pointer(event.position)
	elif _finger_id == -1 and Time.get_ticks_msec() - _last_touch_ms >= TOUCH_MOUSE_GUARD_MS:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and not _mouse_down and _contains(event.position):
				get_viewport().set_input_as_handled()
				_mouse_down = true
				_begin_pointer(event.position)
			elif not event.pressed and _mouse_down:
				get_viewport().set_input_as_handled()
				_end_pointer(event.position)
		elif event is InputEventMouseMotion and _mouse_down:
			get_viewport().set_input_as_handled()
			_move_pointer(event.position)


func _begin_pointer(point: Vector2) -> void:
	_origin = _local(point)
	_pointer = _origin


func _move_pointer(point: Vector2) -> void:
	_pointer = _local(point)
	var offset := _pointer - _origin
	var beyond_threshold := offset.length_squared() >= DRAG_THRESHOLD * DRAG_THRESHOLD
	if beyond_threshold:
		_steering = cardinal(offset)
		if not _drag_moved:
			_drag_moved = true
			steering_started.emit()
	else:
		_steering = Vector2i.ZERO
	queue_redraw()


func _end_pointer(point: Vector2) -> void:
	var tap := not _drag_moved and (_local(point) - _origin).length_squared() < DRAG_THRESHOLD * DRAG_THRESHOLD
	_cancel_pointer()
	if tap and _contains(point):
		tapped.emit(point)


func _cancel_pointer() -> void:
	_finger_id = -1
	_mouse_down = false
	_steering = Vector2i.ZERO
	_drag_moved = false
	queue_redraw()


func _local(point: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * point


func _contains(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(_local(point))


static func cardinal(offset: Vector2) -> Vector2i:
	if absf(offset.x) > absf(offset.y):
		return Vector2i(int(signf(offset.x)), 0)
	return Vector2i(0, int(signf(offset.y)))


func _draw() -> void:
	if not _drag_moved:
		return
	var ink := Color("#261a12")
	var brass := Color("#d9b25f")
	var radius := 30.0
	draw_arc(_origin, radius, 0.0, TAU, 32, ink, 4.0, true)
	draw_arc(_origin, radius, 0.0, TAU, 32, brass, 1.5, true)
	for i in 16:
		var edge := _origin + Vector2.from_angle(TAU * float(i) / 16.0) * radius
		draw_rect(Rect2(edge - Vector2(2, 2), Vector2(4, 4)), ink)
		draw_rect(Rect2(edge - Vector2.ONE, Vector2(2, 2)), Color("#a63228") if i == 12 else brass)
	var offset := (_pointer - _origin).limit_length(56.0)
	if offset.length_squared() < 4.0:
		return
	var needle := offset.normalized()
	var tip := _origin + needle * radius
	var back := tip - needle * 10.0
	var side := needle.orthogonal() * 6.0
	draw_line(_origin, _origin + offset, ink, 3.0, true)
	draw_line(_origin, _origin + offset, brass, 1.0, true)
	draw_colored_polygon(PackedVector2Array([tip + needle * 2.0, back + side, back - side]), ink)
	draw_colored_polygon(PackedVector2Array([tip, back + side * 0.7, back - side * 0.7]), brass)
