extends Control

signal village_landing(site_id: int)
var discoveries: RefCounted
var nearby_village := -1

signal forecast_ready
signal fleet_contact
signal regular_fleet_contact(id: String)
var defense_wave := -1
var mission_fleet_position := Vector2.INF
var mission_fleet_id := -1
var mission_fleet_label := ""
var regular_fleets: Opening.FleetContacts
var regular_fleet_day := 0
var regular_fleets_enabled := false

func fleet_name() -> String:
	if not mission_fleet_label.is_empty():return mission_fleet_label
	if mission_fleet_id == 15: return "西班牙舰队"
	if mission_fleet_id == 60: return "马丁内斯舰队"
	return "奥斯曼舰队"

# Two encounter stations on the playable waters off Aden.
const DEFENSE_STATIONS := [Vector2(469, 544), Vector2(470, 544)]

func defense_target() -> Vector2:
	if mission_fleet_id >= 0: return mission_fleet_position
	return DEFENSE_STATIONS[defense_wave] if defense_wave in [0, 1] else Vector2.INF

func can_engage() -> bool:
	return (mission_fleet_id >= 0 or defense_wave >= 0) and _ship.distance_to(defense_target()) <= 2.5

signal returned_to_lisbon
signal arrived(port_id: String)
signal sail_level_changed(level: int)
signal distance_sailed(distance: float)
signal time_at_anchor(half_hours: int)
const HALF_HOUR_SECONDS := 8.0 / 60.0
var _anchor_seconds := 0.0
var clocked_motion := false

# MD JP E040F0DA: tile directory $093B98, Lisbon index $0961D8,
# player coordinates (118,358) in the first departure capture.
const Opening = preload("res://joao_opening.gd")
const Terrain = preload("res://lisbon_terrain.gd")
const SeaPursuit = preload("res://sea_pursuit.gd")
const PORTS = preload("res://data/adventure_ports.json")
const SHIP_SPRITES = preload("res://data/lisbon_ship.png")
const PORT := Vector2(120, 358)
const ANCHORAGE := Vector2(118, 358)
const SPAWN := ANCHORAGE
const CHART := Rect2(Vector2.ZERO, Vector2(Terrain.WORLD))
const CHART_VERSION := 3
const ATLANTIC_CHART := Rect2(34, 180, 497, 449)
const IBERIA := Rect2(101, 347, 57, 42)
const BORDEAUX := Vector2(170, 314)
const BORDEAUX_ANCHORAGE := Vector2(170, 312)
const SEVILLE := Vector2(142, 372)
const SEVILLE_ANCHORAGE := Vector2(142, 374) # JP MD Seville docking prompt.
const HOME_BERTHS := {0: ANCHORAGE, 1: SEVILLE_ANCHORAGE, 27: BORDEAUX_ANCHORAGE}
# The first coastal saves used an illustrated chart east of the Lisbon crop.
const LEGACY_LISBON_CHART := Rect2(101, 347, 32, 22)
const LEGACY_SEVILLE_ANCHORAGE := Vector2(141, 373)
const LEGACY_COAST := [
	Vector2(133, 347), Vector2(158, 347), Vector2(158, 381),
	Vector2(149, 380), Vector2(143, 379), Vector2(138, 377),
	Vector2(132, 378), Vector2(126, 374), Vector2(119, 369), Vector2(133, 369)
]
const LEGACY_ESTUARY := [
	Vector2(131, 378), Vector2(135, 376), Vector2(138, 374),
	LEGACY_SEVILLE_ANCHORAGE, SEVILLE
]
const SPEED := 2.7
const DOCK_RADIUS := 1.4
const PIER_DOCK_RADIUS := 0.95
const PORT_HIT_RADIUS := 1.8
const PORT_LABEL_SIZE := 17
const ROUTE_MARGINS := [8, 24, 64]
const SEA := Color("#0044ac")
const PAPER := Color("#fff4d2")
const INK := Color("#182631")
const TOUCH_MOUSE_GUARD_MS := 250
const DRAG_THRESHOLD := 10.0
const HELM_KEYS := {
	KEY_W: Vector2.UP, KEY_UP: Vector2.UP, KEY_S: Vector2.DOWN, KEY_DOWN: Vector2.DOWN,
	KEY_A: Vector2.LEFT, KEY_LEFT: Vector2.LEFT, KEY_D: Vector2.RIGHT, KEY_RIGHT: Vector2.RIGHT,
}

var dialogue_paused := false:
	set(value):
		dialogue_paused = value
		if value:
			_release_helm()
# 0 = anchored, 1 = half sail, 2 = full sail.
var sail_level := 2:
	set(value):
		var level := clampi(value, 0, 2)
		if sail_level != level:
			sail_level = level
			sail_level_changed.emit(level)
const SAIL_SCALES := [0.0, 0.5, 1.0]
var _terrain := Terrain.new()
var _ship := SPAWN
var _heading := Vector2.UP
var _sail_phase := 1.0
var _destination := Vector2.ZERO
var _sailing_to_point := false
var _auto_dock_port_id := -1
var _route: Array[Vector2] = []
var voyage_model: Opening
var _dock_button: Button
var _village_button: Button
var _fleet_button: Button
var _hint: Label
var _discovery_until := 0
var _held_helm_keys: Dictionary[int, Vector2] = {}
var _application_suspended := false
var _helm_finger_id := -1
var _helm_mouse_held := false
var _last_touch_ms := -TOUCH_MOUSE_GUARD_MS
var _pointer_origin := Vector2.ZERO
var _pointer_course := Vector2.ZERO
var _pending_port_id := -1


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	focus_mode = Control.FOCUS_CLICK
	clip_contents = true
	custom_minimum_size = Vector2(192, 156)
	_dock_button = Button.new()
	_dock_button.text = "停靠里斯本"
	_dock_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_dock_button.offset_left = -146
	_dock_button.offset_right = -10
	_dock_button.offset_top = -58
	_dock_button.offset_bottom = -10
	_dock_button.pressed.connect(request_dock)
	add_child(_dock_button)
	_village_button = Button.new()
	_village_button.text = "上岸探访村落"
	add_child(_village_button)
	_village_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_village_button.offset_left = -146
	_village_button.offset_right = -10
	_village_button.offset_top = -104
	_village_button.offset_bottom = -62
	_village_button.pressed.connect(_visit_nearby_village)
	_fleet_button = Button.new()
	_fleet_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_fleet_button.offset_left = -353
	_fleet_button.offset_right = -156
	_fleet_button.offset_top = -58
	_fleet_button.offset_bottom = -10
	_fleet_button.pressed.connect(request_regular_fleet)
	add_child(_fleet_button)
	_hint = Label.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.add_theme_color_override("font_outline_color", SEA.darkened(0.4))
	_hint.position = Vector2(12, 8)
	add_child(_hint)
	_hint.text = _helm_hint()
	visibility_changed.connect(_stop_when_hidden)
	_update_dock()


func ship_state() -> Dictionary:
	var state := {"x": _ship.x, "y": _ship.y, "dx": _heading.x, "dy": _heading.y, "chart": CHART_VERSION}
	if _anchor_seconds > 0.0:
		state.clock_remainder = _anchor_seconds
	if _sailing_to_point:
		state["target_x"] = _destination.x
		state["target_y"] = _destination.y
		if _auto_dock_port_id >= 0:
			state["target_port_id"] = _auto_dock_port_id
	return state


func decode_ship_state(data: Dictionary) -> Dictionary:
	for key in ["x", "y", "dx", "dy"]:
		if not _number(data.get(key)):
			return {}
	var legacy := not data.has("chart")
	if not legacy and (not _number(data.chart) or (data.chart != 1 and data.chart != 2 and data.chart != CHART_VERSION)):
		return {}
	var saved_chart := CHART
	if not legacy and data.chart == 1:
		saved_chart = IBERIA
	elif not legacy and data.chart == 2:
		saved_chart = ATLANTIC_CHART
	var pos := Vector2(data.x, data.y)
	if legacy:
		pos = _migrate_chart_point(pos)
	var heading := Vector2(data.dx, data.dy)
	if not saved_chart.has_point(pos) or not _is_water(pos) or not is_equal_approx(heading.length(), 1.0):
		return {}
	var targeted := data.has("target_x") or data.has("target_y")
	var target := Vector2.ZERO
	if targeted:
		if not _number(data.get("target_x")) or not _number(data.get("target_y")):
			return {}
		target = Vector2(data.target_x, data.target_y)
		if legacy:
			target = _migrate_chart_point(target)
		if not saved_chart.has_point(target) or not _is_water(target):
			return {}
	var port_id := -1
	if data.has("target_port_id"):
		var id: Variant = data.target_port_id
		if not targeted or not _number(id) or id < 0 or id >= PORTS.data.size() or id != int(id):
			return {}
		port_id = int(id)
		if not target.is_equal_approx(Opening.Harbors.berth(port_id)):
			return {}
	var remainder: Variant = data.get("clock_remainder", 0.0)
	if not _number(remainder) or remainder < 0.0 or remainder >= HALF_HOUR_SECONDS:
		return {}
	return {"position":pos, "heading":heading.normalized(), "target":target, "targeted":targeted,
		"target_port_id":port_id, "remainder":float(remainder)}


func restore_ship(data: Dictionary) -> bool:
	var state := decode_ship_state(data)
	if state.is_empty():
		return false
	apply_ship_state(state)
	return true


func apply_ship_state(state: Dictionary) -> void:
	_release_helm()
	_cancel_destination()
	_ship = state.position
	_heading = state.heading
	if state.targeted:
		var port_id: int = state.get("target_port_id", -1)
		if port_id < 0 or (_port_is_open(port_id) and _plan_port_route(state.target)):
			_destination = state.target
			_sailing_to_point = true
			_auto_dock_port_id = port_id
	_anchor_seconds = state.remainder
	_update_dock()
	queue_redraw()


func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


func _is_water(point: Vector2) -> bool:
	if not point.is_finite() or point.y < 0 or point.y >= CHART.end.y:
		return false
	# MD $051F3A checks all four cells under the ship for solid tiles.
	return _terrain.is_water(Vector2i(point.floor()))


func _longitude_delta(from: Vector2, to: Vector2) -> Vector2:
	var delta := to - from
	delta.x = wrapf(delta.x, -CHART.size.x * 0.5, CHART.size.x * 0.5)
	return delta


func _migrate_chart_point(point: Vector2) -> Vector2:
	if not IBERIA.has_point(point):
		return Vector2.INF
	if LEGACY_LISBON_CHART.has_point(point):
		return point
	var on_estuary := false
	for index in LEGACY_ESTUARY.size() - 1:
		var nearest := Geometry2D.get_closest_point_to_segment(point, LEGACY_ESTUARY[index], LEGACY_ESTUARY[index + 1])
		if point.distance_to(nearest) < 0.85:
			on_estuary = true
			break
	if not on_estuary and Geometry2D.is_point_in_polygon(point, PackedVector2Array(LEGACY_COAST)):
		return Vector2.INF
	if point.distance_to(LEGACY_SEVILLE_ANCHORAGE) <= 0.95:
		return SEVILLE_ANCHORAGE
	if _is_water(point):
		return point
	var best := Vector2.INF
	var best_distance := INF
	for y in range(int(IBERIA.position.y), int(IBERIA.end.y)):
		for x in range(int(IBERIA.position.x), int(IBERIA.end.x)):
			var cell := Vector2i(x, y)
			if not _terrain.is_water(cell):
				continue
			var origin := Vector2(cell)
			var candidate := point.clamp(origin + Vector2(0.05, 0.05), origin + Vector2(0.95, 0.95))
			var distance := point.distance_squared_to(candidate)
			if distance < best_distance:
				best_distance = distance
				best = candidate
	return best


func can_dock() -> bool:
	return nearby_village >= 0 or _nearby_port() >= 0


var restored_aksum := false

func _port_is_open(id: int) -> bool:
	var port: Dictionary = PORTS.data[id]
	return not discoveries.site_locked(port) if discoveries != null else not port.locked


func _within_berth(id: int, berth: Vector2) -> bool:
	var radius := DOCK_RADIUS if id == 0 else PIER_DOCK_RADIUS
	return _longitude_delta(_ship, berth).length_squared() <= radius * radius


func _nearby_port() -> int:
	for id: int in HOME_BERTHS:
		if _within_berth(id, HOME_BERTHS[id]):
			return id
	for id: int in Opening.REGIONAL_PIERS:
		if _within_berth(id, Opening.REGIONAL_PIERS[id][0]) and _port_is_open(id):
			return id
	return -1


func depart_from(port_id: String) -> void:
	var id := port_id.trim_prefix("pier_").to_int() if port_id.begins_with("pier_") else int(Opening.TOWN_IDS.get(port_id, 0))
	_release_helm()
	_cancel_destination()
	_ship = Opening.Harbors.berth(id)
	_heading = Vector2.LEFT if port_id == "seville" else Vector2.UP
	_update_dock()
	queue_redraw()


func request_dock() -> void:
	if dialogue_paused or not is_visible_in_tree(): return
	if can_engage():
		_cancel_destination()
		fleet_contact.emit()
	else:
		_land_nearby()


func _land_nearby() -> void:
	var id := _nearby_port()
	if id >= 0:
		_dock_at(id)
	else:
		_visit_nearby_village()


func _visit_nearby_village() -> void:
	if not dialogue_paused and nearby_village >= 0:
		_release_helm()
		_cancel_destination()
		village_landing.emit(nearby_village)


func _dock_at(id: int) -> void:
	_release_helm()
	_cancel_destination()
	match id:
		0: returned_to_lisbon.emit()
		1: arrived.emit("seville")
		27: arrived.emit("bordeaux")
		_: arrived.emit("pier_%d" % id)


func request_regular_fleet() -> void:
	if dialogue_paused or not is_visible_in_tree() or not regular_fleets_enabled or regular_fleets == null:
		return
	var contact := regular_fleets.nearest(_ship, regular_fleet_day)
	if not contact.is_empty():
		_cancel_destination()
		regular_fleet_contact.emit(contact.id)


func set_regular_fleet_day(day: int, enabled: bool) -> void:
	if day == regular_fleet_day and enabled == regular_fleets_enabled:
		return
	regular_fleet_day = day
	regular_fleets_enabled = enabled
	_update_fleet_button()
	queue_redraw()


func _update_fleet_button() -> void:
	if _fleet_button == null:
		return
	var contact := regular_fleets.nearest(_ship, regular_fleet_day) if regular_fleets_enabled and regular_fleets != null else {}
	_fleet_button.visible = not contact.is_empty()
	if _fleet_button.visible:
		_fleet_button.text = "与%s接战" % contact.name


func _update_dock() -> void:
	_update_fleet_button()
	nearby_village = -1
	if discoveries != null:
		for site: Dictionary in discoveries.VILLAGES.data:
			if discoveries.site_locked(site): continue
			var offset := _longitude_delta(_ship.floor(), Vector2(site.x, site.y)).abs()
			if offset.x <= 2.0 and offset.y <= 2.0:
				nearby_village = int(site.id)
				break
	if _dock_button != null:
		var port_id := _nearby_port()
		var fleet_in_range := can_engage()
		_village_button.visible = nearby_village >= 0 and port_id >= 0 and not fleet_in_range
		if fleet_in_range:
			_dock_button.disabled = false
			_dock_button.text = "与" + fleet_name() + ("交涉" if mission_fleet_id == 15 else "接战")
		else:
			_dock_button.disabled = port_id < 0 and nearby_village < 0
			_dock_button.text = "停靠" + _port_name(PORTS.data[port_id]) if port_id >= 0 \
				else ("上岸探访村落" if nearby_village >= 0 else "接近港口后靠泊")


func _stop_when_hidden() -> void:
	if not is_visible_in_tree():
		_release_helm()
		_cancel_destination()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			_application_suspended = true
			_release_helm()
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			_application_suspended = false
		NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_release_helm()


func show_discovery(message: String) -> void:
	_hint.text = message
	_discovery_until = Time.get_ticks_msec() + 4500


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or dialogue_paused or not is_visible_in_tree():
		return
	var key: int = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
	var course: Vector2 = HELM_KEYS.get(key, HELM_KEYS.get(event.physical_keycode, Vector2.ZERO))
	if course != Vector2.ZERO:
		# Consume the direction before GUI focus navigation runs.
		get_viewport().set_input_as_handled()
		var physical_key: int = event.physical_keycode if event.physical_keycode != KEY_NONE else key
		if not event.pressed:
			_held_helm_keys.erase(physical_key)
		elif not event.echo:
			_held_helm_keys[physical_key] = course
			_release_helm_pointer()
			_cancel_destination()
			_raise_sails()
	elif key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] and can_dock():
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			_land_nearby()


func _physics_process(delta: float) -> void:
	if dialogue_paused or _application_suspended or not is_visible_in_tree():
		return
	var directions := _held_helm_keys.values()
	var helm := Vector2(int(directions.has(Vector2.RIGHT)) - int(directions.has(Vector2.LEFT)),
		int(directions.has(Vector2.DOWN)) - int(directions.has(Vector2.UP)))
	if directions.is_empty():
		# The built-in actions also carry the controller D-pad.
		helm = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	_step_helm(helm, delta)


func _step_helm(helm: Vector2, delta: float) -> void:
	if dialogue_paused or delta <= 0.0:
		return
	if voyage_model != null:
		voyage_model.update_sailing_weather(_ship)
		if not voyage_model.pending_forecast.is_empty():
			forecast_ready.emit()
			if dialogue_paused: return
		if _terrain.fog_active != (voyage_model.sailing_weather.fog == Opening.SailingWeather.FOG_ACTIVE):
			queue_redraw()
	clocked_motion = true
	if helm != Vector2.ZERO:
		_cancel_destination()
		_advance(helm.normalized(), _sailing_speed(helm) * delta)
	elif _pointer_course != Vector2.ZERO:
		_advance(_pointer_course, _sailing_speed(_pointer_course) * delta)
	elif _sailing_to_point:
		_follow_destination(delta)
	clocked_motion = false
	if not dialogue_paused and is_visible_in_tree():
		_anchor_seconds += delta
		var ticks := floori((_anchor_seconds + 1e-9) / HALF_HOUR_SECONDS)
		if ticks > 0:
			_anchor_seconds = maxf(0.0, _anchor_seconds - ticks * HALF_HOUR_SECONDS)
			time_at_anchor.emit(ticks)


func _raise_sails() -> void:
	if sail_level == 0:
		sail_level = 2


func _cancel_destination() -> void:
	if _sailing_to_point:
		queue_redraw()
	_sailing_to_point = false
	_destination = Vector2.ZERO
	_auto_dock_port_id = -1
	_route.clear()


func _follow_destination(delta: float) -> void:
	if _try_auto_dock() or sail_level == 0:
		return
	while not _route.is_empty() and _longitude_delta(_ship, _route.back()).length() < 0.012:
		_route.pop_back()
	var next: Vector2 = _destination if _route.is_empty() else _route.back()
	var offset := _longitude_delta(_ship, next)
	var remaining := offset.length()
	if remaining < 0.012:
		_cancel_destination()
		return
	_advance(offset.normalized(), minf(remaining, _sailing_speed(offset) * delta))
	_try_auto_dock()


func _try_auto_dock() -> bool:
	if _auto_dock_port_id < 0 or dialogue_paused or not is_visible_in_tree():
		return false
	if not _within_berth(_auto_dock_port_id, _destination):
		return false
	if _port_is_open(_auto_dock_port_id):
		_dock_at(_auto_dock_port_id)
	else:
		_cancel_destination()
	return true


func _sailing_speed(vector: Vector2) -> float:
	var scale: float = SAIL_SCALES[clampi(sail_level, 0, 2)]
	if voyage_model == null:
		return SPEED * scale
	var course := Opening.SailingWeather.heading(vector)
	var unit := vector.normalized().abs()
	var cardinal := floorf(1.5 * voyage_model.sailing_knots(course)) / 8.0
	return cardinal / maxf(unit.x, unit.y) * scale


## Read-only view of the voyage state for the touch HUD.
func ship_position() -> Vector2:
	return _ship


func ship_heading() -> Vector2:
	return _heading


func chart_bounds() -> Rect2:
	return CHART


func terrain_size() -> Vector2i:
	return Terrain.WORLD


func terrain_is_water(cell: Vector2i) -> bool:
	return _terrain.is_water(cell)


## Chart positions of the home ports and every charted pier, for the mini-map.
func port_points() -> Array[Vector2]:
	var points: Array[Vector2] = [PORT, SEVILLE, BORDEAUX]
	for id: int in Opening.REGIONAL_PIERS:
		points.append(Opening.REGIONAL_PIERS[id][0])
	return points


func current_knots() -> int:
	if voyage_model == null or sail_level == 0:
		return 0
	var course := Opening.SailingWeather.heading(_heading)
	return roundi(voyage_model.sailing_knots(course) * SAIL_SCALES[clampi(sail_level, 0, 2)])


func _advance(direction: Vector2, distance: float) -> void:
	_heading = direction
	var start := _ship
	# Short steps prevent a delayed frame from jumping a narrow coastal spit.
	while distance > 0.0:
		var step := minf(distance, 0.12)
		var next := _ship + step * direction
		next.x = fposmod(next.x, CHART.size.x)
		if not _is_water(next):
			_cancel_destination()
			_hint.text = "前方为岸线或海图边界，请转向"
			break
		_ship = next
		_sail_phase = fmod(_sail_phase + step * 2.0, 2.0)
		distance -= step
		if Time.get_ticks_msec() >= _discovery_until:
			_hint.text = _helm_hint()
	_update_dock()
	queue_redraw()
	if start != _ship:
		distance_sailed.emit(_longitude_delta(start, _ship).length())


func _gui_input(event: InputEvent) -> void:
	if dialogue_paused or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	# GUI pointer capture keeps a helm gesture on the chart as it crosses the HUD.
	if event is InputEventScreenTouch:
		_last_touch_ms = Time.get_ticks_msec()
		accept_event()
		if event.pressed and not event.canceled:
			if _helm_finger_id == -1 and not _helm_mouse_held and _map_rect().has_point(event.position):
				_helm_finger_id = event.index
				_set_chart_destination(event.position)
		elif event.index == _helm_finger_id:
			_finish_helm_pointer(event.canceled)
	elif event is InputEventScreenDrag:
		_last_touch_ms = Time.get_ticks_msec()
		if event.index == _helm_finger_id:
			_steer_pointer(event.position)
			accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and not event.canceled:
			if _helm_finger_id == -1 and not _helm_mouse_held and _map_rect().has_point(event.position) \
					and Time.get_ticks_msec() - _last_touch_ms >= TOUCH_MOUSE_GUARD_MS:
				_helm_mouse_held = true
				accept_event()
				_set_chart_destination(event.position)
		elif _helm_mouse_held:
			accept_event()
			_finish_helm_pointer(event.canceled)
	elif event is InputEventMouseMotion and _helm_mouse_held:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_steer_pointer(event.position)
		else:
			_finish_helm_pointer(true)
		accept_event()


func _steer_pointer(at: Vector2) -> void:
	var drag := at - _pointer_origin
	if drag.length_squared() < DRAG_THRESHOLD * DRAG_THRESHOLD:
		return
	_pending_port_id = -1
	_cancel_destination()
	_raise_sails()
	_pointer_course = drag.normalized()
	_heading = _pointer_course
	queue_redraw()


func _finish_helm_pointer(canceled: bool) -> void:
	var port_id := _pending_port_id
	_release_helm_pointer()
	if canceled:
		_cancel_destination()
	elif port_id >= 0:
		_sail_to_port(port_id)


func _release_helm_pointer() -> void:
	_helm_finger_id = -1
	_helm_mouse_held = false
	_pointer_course = Vector2.ZERO
	_pending_port_id = -1


func _release_helm() -> void:
	_held_helm_keys.clear()
	_release_helm_pointer()


func _helm_hint() -> String:
	if OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or get_viewport_rect().size.aspect() >= 1.98:
		return "轻点港口靠泊 · 点海面定航点 · 拖曳转舵"
	return "WASD / 方向键操舵 · 拖曳转舵 · 点港口靠泊 · 空格 / 回车上岸"


func _set_chart_destination(at: Vector2) -> void:
	_pointer_origin = at
	var chart := _map_rect()
	var visible := _visible_chart()
	var world := visible.position + (at - chart.position) * visible.size / chart.size
	world.x = fposmod(world.x, CHART.size.x)
	_cancel_destination()
	# Let a port press turn into a drag before committing to docking on release.
	_pending_port_id = _chart_port_at(at, world, chart, chart.size / visible.size)
	if _pending_port_id >= 0:
		return
	if _is_water(world):
		_raise_sails()
		_destination = world
		_sailing_to_point = true
		if Time.get_ticks_msec() >= _discovery_until:
			_hint.text = _helm_hint()
	else:
		_hint.text = "此处为陆地，请点海面"
	queue_redraw()


func _chart_port_at(at: Vector2, world: Vector2, chart: Rect2, cell_size: Vector2) -> int:
	var closest := -1
	var best := INF
	for port: Dictionary in PORTS.data:
		var id := int(port.id)
		var marker := Vector2(port.x, port.y)
		var offset := _longitude_delta(marker, world)
		var distance := offset.length_squared()
		if distance >= best:
			continue
		var hit := distance <= PORT_HIT_RADIUS * PORT_HIT_RADIUS or Rect2(Vector2.ZERO, Vector2(2, 2)).has_point(offset)
		if not hit:
			var berth: Vector2 = HOME_BERTHS[id] if HOME_BERTHS.has(id) else Opening.REGIONAL_PIERS[id][0]
			hit = world.floor().is_equal_approx(berth.floor())
		if not hit and _port_label_visible(port):
			var pin := _project(marker, chart)
			hit = chart.has_point(pin) and _port_label_rect(_port_name(port), pin, cell_size.x).grow(2.0).has_point(at)
		if hit and _port_is_open(id):
			closest = id
			best = distance
	return closest


func _sail_to_port(id: int) -> void:
	if not _port_is_open(id):
		return
	var berth := Opening.Harbors.berth(id)
	_raise_sails()
	if _within_berth(id, berth):
		_dock_at(id)
		return
	if not _plan_port_route(berth):
		_hint.text = "没有通往该港泊位的水路"
		return
	_destination = berth
	_auto_dock_port_id = id
	_sailing_to_point = true
	if Time.get_ticks_msec() >= _discovery_until:
		_hint.text = _helm_hint()
	queue_redraw()


func _plan_port_route(berth: Vector2) -> bool:
	var local_berth := _ship + _longitude_delta(_ship, berth)
	if _clear_water_segment(_ship, local_berth):
		return true
	var start := Vector2i(_ship.floor())
	var cells := _local_water_route(start, Vector2i(local_berth.floor()))
	if cells.is_empty():
		# Ports across an isthmus can need a route outside the coastal search area.
		cells = SeaPursuit.new()._find_route(start, Vector2i(berth.floor()))
		if cells.is_empty():
			return false
		cells.append(start)
		cells.reverse()
	# Sail through the centers of the passable cells and keep only the turns.
	var previous := Vector2(cells[0]) + Vector2(0.5, 0.5)
	var previous_course := Vector2.ZERO
	_route.append(previous)
	for i in range(1, cells.size()):
		var center := Vector2(cells[i]) + Vector2(0.5, 0.5)
		var course := _longitude_delta(previous, center)
		if i > 1 and course != previous_course:
			_route.append(previous)
		previous = center
		previous_course = course
	_route.append(previous)
	_route.reverse()
	return true


func _local_water_route(start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var grid := AStarGrid2D.new()
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	var endpoints := Rect2i(start, Vector2i.ONE).merge(Rect2i(goal, Vector2i.ONE))
	for margin: int in ROUTE_MARGINS:
		var area := endpoints.grow(margin)
		var top := maxi(0, area.position.y)
		var bottom := mini(Terrain.WORLD.y - 1, area.end.y)
		grid.region = Rect2i(area.position.x, top, area.size.x, bottom - top)
		grid.update()
		for y in range(top, bottom):
			for x in range(area.position.x, area.end.x):
				var cell := Vector2i(x, y)
				if not _terrain.is_water(cell):
					grid.set_point_solid(cell)
		var cells := grid.get_id_path(start, goal)
		if not cells.is_empty():
			return cells
	return []


func _clear_water_segment(from: Vector2, to: Vector2) -> bool:
	var cell := Vector2i(from.floor())
	var goal := Vector2i(to.floor())
	var offset := to - from
	var step := Vector2i(offset.sign())
	var boundary := Vector2(cell + Vector2i(maxi(step.x, 0), maxi(step.y, 0)))
	var cross_x := INF if step.x == 0 else (boundary.x - from.x) / offset.x
	var cross_y := INF if step.y == 0 else (boundary.y - from.y) / offset.y
	var stride_x := INF if step.x == 0 else absf(1.0 / offset.x)
	var stride_y := INF if step.y == 0 else absf(1.0 / offset.y)
	while cell != goal:
		# At a corner both adjacent cells must be clear, as on the A* grid.
		if cell.x != goal.x and cell.y != goal.y and is_equal_approx(cross_x, cross_y):
			if not _terrain.is_water(cell + Vector2i(step.x, 0)) or not _terrain.is_water(cell + Vector2i(0, step.y)):
				return false
			cell += step
			cross_x += stride_x
			cross_y += stride_y
		elif cell.y == goal.y or (cell.x != goal.x and cross_x < cross_y):
			cell.x += step.x
			cross_x += stride_x
		else:
			cell.y += step.y
			cross_y += stride_y
		if not _terrain.is_water(cell):
			return false
	return true


func _port_label_visible(port: Dictionary) -> bool:
	return port.known or (discoveries != null and discoveries.has_sighted(int(port.id)))


func _port_name(port: Dictionary) -> String:
	return "阿克苏姆" if int(port.id) == 74 and restored_aksum else port.name


func _port_label_rect(label: String, pin: Vector2, cell_width: float) -> Rect2:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, PORT_LABEL_SIZE).x
	return Rect2(pin + Vector2(cell_width - width / 2.0, -5.0 - font.get_ascent(PORT_LABEL_SIZE)),
		Vector2(width, font.get_height(PORT_LABEL_SIZE)))


func _visible_chart() -> Rect2:
	var anchor := _ship.clamp(IBERIA.position + Vector2(2, 2), IBERIA.end - Vector2(2, 2))
	var offset := _ship - anchor
	var center_shift := Vector2(clampf(offset.x, -25, 25), clampf(offset.y, -17, 17))
	var origin := IBERIA.position + offset + center_shift
	origin.y = clampf(origin.y, CHART.position.y, CHART.end.y - IBERIA.size.y)
	var width := maxf(IBERIA.size.x, IBERIA.size.y * size.x / maxf(size.y,1.0))
	origin.x -= (width - IBERIA.size.x) * 0.5
	return Rect2(origin, Vector2(width,IBERIA.size.y))


func _map_rect() -> Rect2:
	var map_size := _visible_chart().size
	var extent := map_size * minf(size.x / map_size.x, size.y / map_size.y)
	return Rect2((size - extent) * 0.5, extent)


func _project(world: Vector2, chart: Rect2) -> Vector2:
	var visible := _visible_chart()
	var offset := _longitude_delta(visible.get_center(), world) + visible.size * 0.5
	return chart.position + offset * chart.size / visible.size


func _draw_terrain(visible: Rect2, chart: Rect2) -> void:
	var chunk_size := Vector2.ONE * Terrain.CHUNK_CELLS
	var first := Vector2i((visible.position / chunk_size).floor())
	var end := Vector2i((visible.end / chunk_size).ceil())
	var scale_factor := chart.size / visible.size
	for y in range(first.y, end.y):
		for x in range(first.x, end.x):
			var chunk := Vector2i(x, y)
			var bounds := Rect2(Vector2(chunk) * chunk_size, chunk_size)
			var part := visible.intersection(bounds)
			var target := Rect2(chart.position + (part.position - visible.position) * scale_factor, part.size * scale_factor)
			var source := Rect2((part.position - bounds.position) * Terrain.TILE_PX, part.size * Terrain.TILE_PX)
			draw_texture_rect_region(_terrain.chunk_texture(chunk), target, source)


func watch_contacts() -> Array[Dictionary]:
	var visible: Array[Dictionary] = []
	if not regular_fleets_enabled or regular_fleets == null or voyage_model == null:
		return visible
	var reach := voyage_model.sea_lookout_reach()
	for contact: Dictionary in regular_fleets.nearby(_ship, regular_fleet_day, float(reach) * sqrt(2.0) + 2.0):
		if Opening.SeaObservation.on_watch(_ship, contact.position, reach):
			visible.append(contact)
	return visible


func watch_land() -> PackedStringArray:
	var names := PackedStringArray()
	if voyage_model == null or discoveries == null:
		return names
	var reach := voyage_model.sea_lookout_reach()
	for id: int in Opening.REGIONAL_PIERS:
		var site: Dictionary = PORTS.data[id]
		if not discoveries.site_locked(site) and (site.known or discoveries.has_sighted(id)) and Opening.SeaObservation.on_watch(_ship, Vector2(site.x, site.y), reach):
			names.append(_port_name(site))
	return names


func _draw() -> void:
	var chart := _map_rect()
	if chart.size.x < 1:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("#213e48"))
	var visible := _visible_chart()
	_terrain.fog_active = voyage_model != null and voyage_model.sailing_weather.fog == Opening.SailingWeather.FOG_ACTIVE
	_draw_terrain(visible, chart)
	var cell_size := chart.size / visible.size
	var font := ThemeDB.fallback_font
	for port: Dictionary in PORTS.data:
		if not _port_label_visible(port): continue
		var pin := _project(Vector2(port.x, port.y), chart)
		if not chart.has_point(pin): continue
		var label := _port_name(port)
		var label_pos := _port_label_rect(label, pin, cell_size.x).position + Vector2(0, font.get_ascent(PORT_LABEL_SIZE))
		draw_string_outline(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, PORT_LABEL_SIZE, 4, INK)
		draw_string(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, PORT_LABEL_SIZE, PAPER)
	if mission_fleet_id >= 0 or defense_wave >= 0:
		var fleet_pos := _project(defense_target(), chart)
		if chart.has_point(fleet_pos):
			draw_texture_rect_region(SHIP_SPRITES, Rect2(fleet_pos, cell_size * 2.0), Rect2(96, 0, 16, 16))
			draw_string_outline(font, fleet_pos, fleet_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 4, INK)
			draw_string(font, fleet_pos, fleet_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, PAPER)
	if regular_fleets_enabled and regular_fleets != null:
		var identified := watch_contacts()
		var search_radius := visible.size.length()*0.5 + _longitude_delta(visible.get_center(),_ship).length()
		for contact: Dictionary in regular_fleets.nearby(_ship, regular_fleet_day, search_radius):
			var fleet_pos := _project(contact.position, chart)
			if chart.has_point(fleet_pos):
				draw_texture_rect_region(SHIP_SPRITES, Rect2(fleet_pos, cell_size * 2.0), Rect2(96, 0, 16, 16))
				var can_identify := identified.any(func(fleet: Dictionary) -> bool: return fleet.id == contact.id)
				if can_identify:
					draw_string_outline(font, fleet_pos, contact.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 4, INK)
					draw_string(font, fleet_pos, contact.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, PAPER)
	var sprite_pos := _project(_ship, chart) - cell_size * Vector2(0, 3.0 / 8.0)
	if _sailing_to_point:
		var next: Vector2 = _destination if _route.is_empty() else _route.back()
		draw_dashed_line(sprite_pos + cell_size, _project(next, chart) + cell_size, Color("#eedfb0"), 1.2, 6, true)
		draw_arc(_project(_destination, chart) + cell_size, 4, 0, TAU, 16, PAPER, 1.3, true)
	var direction_index := posmod(roundi(atan2(_heading.x, -_heading.y) / (PI / 4.0)), 8)
	var source := Rect2(16 * direction_index, 16 * int(_sail_phase), 16, 16)
	draw_texture_rect_region(SHIP_SPRITES, Rect2(sprite_pos, cell_size * 2.0), source)
