extends Control

signal village_landing(site_id: int)
var commerce_traffic:=preload("res://merchant_traffic.gd").new()
var discoveries: RefCounted
var nearby_village := -1
var landing_bearing := 0

signal forecast_ready
signal storm_damage_ready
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

# Five formations leave Aden for Massawa. Approximate their outward and
# return legs using the JP positions at $25E2 + n * $90 (half-hour clock).
const RED_SEA_ROUTE := [Vector2(458,548), Vector2(458,547), Vector2(450,546),
	Vector2(445,545), Vector2(440,544), Vector2(440,540), Vector2(436,538),
	Vector2(436,535), Vector2(433,528), Vector2(428,528)]
const RED_SEA_TIMES := [0, 14, 34, 45, 56, 61, 66, 70, 80, 86]
const RED_SEA_RATES := [1.0, 1.09, 0.99, 1.0, 1.14]

func defense_positions(legs = null) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if defense_wave not in [0, 1]: return result
	var elapsed := voyage_model.massawa.defense_ticks if voyage_model != null else 0
	for rate: float in RED_SEA_RATES:
		var phase := fmod(elapsed * rate, 172.0)
		var tick := minf(phase, 172.0 - phase)
		for i in range(1, RED_SEA_TIMES.size()):
			if tick > RED_SEA_TIMES[i]: continue
			var weight := inverse_lerp(RED_SEA_TIMES[i-1], RED_SEA_TIMES[i], tick)
			var point: Vector2 = RED_SEA_ROUTE[i-1].lerp(RED_SEA_ROUTE[i], weight)
			var aligned := _terrain.fit_water_position(point, point.floor())
			if aligned.is_finite():
				result.append(aligned)
				if legs != null:
					var course:Vector2 = RED_SEA_ROUTE[i]-RED_SEA_ROUTE[i-1]
					legs.append(course if phase < 86.0 else -course)
			break
	return result


# $3992 + $90 * n. The ten pirate squadrons leave the upper river for the
# rendezvous port. Relative speeds approximate the Cayenne JP replay.
const AMAZON_RATES := [0.92,0.87,0.88,0.91,0.86,1.0,0.94,0.95,0.94,0.87]
var _amazon_path: Array[Vector2i] = []
var _amazon_tick := -1
var _amazon_positions: Array[Vector2] = []


func _river_route(destination: Vector2i) -> Array[Vector2i]:
	var origin := Vector2i(1922,656)
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(origin, Vector2i.ONE).expand(destination).expand(Vector2i(2010,690)).grow(32)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	grid.update()
	for y in range(grid.region.position.y, grid.region.end.y):
		for x in range(grid.region.position.x, grid.region.end.x):
			var cell := Vector2i(x,y)
			if not _terrain.is_water(cell): grid.set_point_solid(cell)
	var path := grid.get_id_path(origin,destination,true)
	if path.is_empty(): path.append(origin)
	return path


func amazon_positions() -> Array[Vector2]:
	if mission_fleet_id != 60 or voyage_model == null: return []
	var ticks := voyage_model.finale.pursuit_ticks
	if ticks == _amazon_tick: return _amazon_positions
	if _amazon_path.is_empty():
		_amazon_path = _river_route(Vector2i(Opening.Harbors.berth(voyage_model.finale.south_port)))
	_amazon_positions.clear()
	_amazon_tick = ticks
	for rate: float in AMAZON_RATES:
		var step := mini(_amazon_path.size()-1, roundi(ticks * 0.64 * rate))
		_amazon_positions.append(Vector2(_amazon_path[step]))
	return _amazon_positions


func closest_mission_id() -> int:
	var group := amazon_positions()
	if group.is_empty(): return mission_fleet_id
	var closest := 0
	for i in range(1,group.size()):
		if _ship.distance_squared_to(group[i]) < _ship.distance_squared_to(group[closest]): closest = i
	return 60 + closest


func story_contact_due() -> bool:
	if voyage_model == null or voyage_model.finale.is_sea_scene(): return false
	# JP Otto pursuit. Enemy-initiated contact at the berth is a
	# daylight check after the sea clock advances, independent of Attack.
	if mission_fleet_id==1001 and voyage_model.otto.stage==Opening.Otto.FIRST_BATTLE:
		return voyage_model.seville_tick>=12 and voyage_model.seville_tick<36 and can_engage()
	if mission_fleet_id == 15: return voyage_model.finale.pursuit_ticks >= 2 and can_engage()
	if mission_fleet_id != 60 or voyage_model.finale.retreats > 0: return false
	if voyage_model.seville_tick < 10 or voyage_model.seville_tick >= 36: return false
	return _ship.distance_to(defense_target()) <= 1.0


func defense_target() -> Vector2:
	if mission_fleet_id == 60 and voyage_model != null:
		return amazon_positions()[closest_mission_id()-60]
	if mission_fleet_id >= 0: return mission_fleet_position
	var nearest := Vector2.INF
	for point: Vector2 in defense_positions():
		if _ship.distance_squared_to(point) < _ship.distance_squared_to(nearest):
			nearest = point
	return nearest


func can_engage() -> bool:
	if mission_fleet_id == 60 and voyage_model != null:
		# The manual Attack command at $022AA6 accepts 05:00 through 19:30.
		if voyage_model.seville_tick < 10 or voyage_model.seville_tick >= 40: return false
		return _ship.distance_to(defense_target()) <= 3.0
	return (mission_fleet_id >= 0 or defense_wave >= 0) and _ship.distance_to(defense_target()) <= 2.5

signal returned_to_lisbon
signal arrived(port_id: String)
signal port_dock_prompt_requested(port_id: int, port_name: String)
signal sail_level_changed(level: int)
signal distance_sailed(distance: float)
signal time_at_anchor(half_hours: int)
const Motion := preload("res://jp_sea_motion.gd")
const HALF_HOUR_SECONDS := 8.0 / 60.0
var _anchor_seconds := 0.0
const ScrollClock := preload("res://jp_scroll_clock.gd")
var _scroll_clock: ScrollClock
# The first JP departure takes 322 frames before the clock starts moving.
# Show the chart immediately, and allow any steering input to end the grace period.
var departure_frame := -1
var departure_grace := 0.0
var clocked_motion := false
# True only inside the distance signal for a discrete half-hour pulse.
# Continuous waypoint travel also sets clocked_motion, but may move several
# times without crossing a watch boundary.
var watch_step := false

# MD JP E040F0DA: tile directory $093B98, Lisbon index $0961D8,
# player coordinates (118,358) in the first departure capture.
const CompanyCrests=preload("res://merchant_crests.gd")
const Opening = preload("res://joao_opening.gd")
const Terrain = preload("res://lisbon_terrain.gd")
const FleetAI = preload("res://uw2_core/fleet_ai.gd")
const SeaPursuit = preload("res://sea_pursuit.gd")
static var PORTS := preload("res://overseas_registry.gd").ports
const SHIP_SPRITES = preload("res://data/lisbon_ship.png")
const RegionalHelm = preload("res://regional_helm_sprites.gd")
const PORT := Vector2(120, 358)
const ANCHORAGE := Vector2(118, 358)
const SPAWN := ANCHORAGE
const CanalChart := preload("res://canal_chart.gd")
const CHART := Rect2(Vector2.ZERO, Vector2(Terrain.WORLD))
const CHART_VERSION := 3
const ATLANTIC_CHART := Rect2(34, 180, 497, 449)
const IBERIA := Rect2(101, 347, 57, 42)
const MDGrid = preload("res://md_pixel_display.gd")
const CHART_ROWS := 24.0
const PORT_EDGE_REACH := 5.0
const SHIP_WATERLINE := Vector2(0, 3.0 / 8.0)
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
const HELM_STEP := 0.12
const CHANNEL_CENTER_REACH := 0.45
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
			_release_helm(true)
# 0 = anchored, 1 = half sail, 2 = full sail.
var sail_level := 2:
	set(value):
		var level := clampi(value, 0, 2)
		if level == 0:
			_release_helm()
			_cancel_destination()
		if sail_level != level:
			sail_level = level
			sail_level_changed.emit(level)
const SAIL_SCALES := [0.0, 0.5, 1.0]
var _terrain := Terrain.new()
# Only the chart and its sprite use these positions. The helm, encounters,
# clock, docking and saves always use the exact simulation coordinate.
var _chart_anchor := SPAWN
var _chart_target := SPAWN
var _ship := SPAWN:
	set(value):
		if _bump_dock_latched and value != _ship:
			_clear_bump_dock_latch()
		_ship = value
		if not clocked_motion:
			_reset_chart_anchor()
var _heading := Vector2.UP
var _sail_phase := 1.0
var _destination := Vector2.ZERO
var _sailing_to_point := false
var _auto_dock_port_id := -1
const ChartCourse = preload("res://jp_chart_course.gd")
var _chart_course: ChartCourse
var _route: Array[Vector2] = []
var voyage_model: Opening:
	set(value):
		voyage_model = value
		sync_canals()


func sync_canals() -> void:
	var mask := voyage_model.canal_mask() if voyage_model != null else 0
	if _terrain.sync_canals(mask):
		if _sailing_to_point and _auto_dock_port_id >= 0 and _plan_canal_route(_destination, _auto_dock_port_id):
			_canal_order = true
			_chart_course = null
		queue_redraw()


var _canal_order := false
var _dock_button: Button
var _village_button: Button
var _fleet_button: Button
var _hint: Label
var _discovery_until := 0
var _gamepad_course := Vector2.ZERO
var _dpad_roll := Vector2.ZERO
# An order survives a neutral stick. The current sprite facing alone is not an order.
var _ordered_course := Vector2.ZERO
var md_interface := false
var _held_helm_keys: Dictionary[int, Vector2] = {}
var _application_suspended := false
var _helm_finger_id := -1
var _helm_mouse_held := false
var _last_touch_ms := -TOUCH_MOUSE_GUARD_MS
var _pointer_origin := Vector2.ZERO
var _pointer_course := Vector2.ZERO
var _pending_port_id := -1
var _bump_dock_latched := false
var _bump_helm_keys: Array[int] = []
var _bump_helm_finger_id := -1
var _bump_helm_mouse_held := false


const _HDGuide=preload("res://hd/destination.gd")
const _HDShips=preload("res://hd/flotilla.gd")
var _story_ships = preload("res://hd/mission_sails.gd").new()
var _painting
func _ready() -> void:
	_painting=preload("res://hd/ocean.gd").new()
	_painting.mount(self)
	MDGrid.register(self, queue_redraw)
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
	_hint.text = ""
	visibility_changed.connect(_stop_when_hidden)
	_update_dock()


func ship_state() -> Dictionary:
	var state := {"x": _ship.x, "y": _ship.y, "dx": _heading.x, "dy": _heading.y, "chart": CHART_VERSION}
	# Old sea records implicitly started at full sail.
	if sail_level!=2:state.sail_level=sail_level
	if not _ordered_course.is_zero_approx() and not _sailing_to_point:
		state.under_way = true
		# Stick input can be saved before the next physics poll. Preserve
		# launch timing and let the active fleet compute its own first delay.
		if md_interface and _scroll_clock==null:state.pending_launch=true
		state.dx = _ordered_course.x
		state.dy = _ordered_course.y
	if voyage_model!=null and Motion.position(Motion.encode(_ship))==_ship: state.jp_motion=true
	if _anchor_seconds > 0.0:
		state.clock_remainder = _anchor_seconds
	if _scroll_clock != null and _scroll_clock.remaining>0.0 and not _sailing_to_point:
		state.scroll_clock = _scroll_clock.save()
	if _sailing_to_point:
		state["target_x"] = _destination.x
		state["target_y"] = _destination.y
		if _auto_dock_port_id >= 0:
			state["target_port_id"] = _auto_dock_port_id
			if _chart_course!=null:state["chart_course"]=_chart_course.save()
			if _canal_order and not _route.is_empty():
				state.canal_legs = _route.map(func(p: Vector2) -> Array: return [int(p.x),int(p.y)])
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
	if not saved_chart.has_point(pos) or not is_equal_approx(heading.length(), 1.0):
		return {}
	if not data.get("jp_motion",false) is bool: return {}
	pos = _align_save(pos) if data.get("jp_motion",false) else _terrain.fit_water_position(pos,pos.floor())
	if not pos.is_finite():
		return {}
	var targeted := data.has("target_x") or data.has("target_y")
	var target := Vector2.ZERO
	if targeted:
		if not _number(data.get("target_x")) or not _number(data.get("target_y")):
			return {}
		target = Vector2(data.target_x, data.target_y)
		if legacy:
			target = _migrate_chart_point(target)
		if not saved_chart.has_point(target):
			return {}
	var port_id := -1
	if data.has("target_port_id"):
		var id: Variant = data.target_port_id
		if not targeted or not _number(id) or id < 0 or id >= PORTS.data.size() or id != int(id):
			return {}
		port_id = int(id)
		var previous: Array = Opening.Harbors.PREVIOUS_BERTHS.get(port_id, [])
		if not previous.is_empty() and target == Vector2(previous[0], previous[1]):
			target = Opening.Harbors.berth(port_id)
		if not target.is_equal_approx(Opening.Harbors.berth(port_id)):
			return {}
	if targeted:
		target = _terrain.fit_water_position(target, target.floor())
		if not target.is_finite():
			return {}
	var remainder: Variant = data.get("clock_remainder", 0.0)
	if not _number(remainder) or remainder < 0.0 or remainder >= HALF_HOUR_SECONDS:
		return {}
	if typeof(data.get("under_way", false)) != TYPE_BOOL or (targeted and data.get("under_way", false)):
		return {}
	var pending:Variant=data.get("pending_launch",false)
	if not pending is bool or (pending and (not data.get("under_way",false) or data.has("scroll_clock"))):return {}
	var level:Variant=data.get("sail_level",2)
	if not _number(level) or level<0 or level>2 or level!=int(level):return {}
	if level==0 and (targeted or data.get("under_way",false)):return {}
	var clock: ScrollClock
	if data.has("scroll_clock"):
		clock=ScrollClock.new()
		if targeted or not clock.restore(data.scroll_clock): return {}
	if data.has("chart_course") and (not targeted or port_id<0 or not ChartCourse.valid(data.chart_course)):return {}
	var legs: Array[Vector2] = []
	if data.has("canal_legs"):
		if not _terrain.canal_mask or port_id < 0 or data.has("chart_course") or not data.canal_legs is Array:
			return {}
		if data.canal_legs.is_empty() or data.canal_legs.size() > 4096:
			return {}
		for pair in data.canal_legs:
			if not pair is Array or pair.size()!=2 or not _number(pair[0]) or not _number(pair[1]):
				return {}
			var point := Vector2(pair[0], pair[1])
			if not CHART.has_point(point) or point.floor()!=point:
				return {}
			legs.append(point)
		if legs.front()!=target:
			return {}
		var previous := pos
		var distance := 0.0
		for i in range(legs.size()-1,-1,-1):
			var offset := _longitude_delta(previous,legs[i])
			distance += offset.length()
			if distance > 4096 or not _clear_water_segment(previous,previous+offset):
				return {}
			previous = legs[i]
	return {"pending_launch":pending,"sail_level":int(level),"canal_legs":legs,"chart_course":data.get("chart_course",{}),"scroll_clock":clock, "under_way":data.get("under_way", false), "position":pos, "heading":heading.normalized(), "target":target, "targeted":targeted,
		"target_port_id":port_id, "remainder":float(remainder)}


func restore_ship(data: Dictionary) -> bool:
	var state := decode_ship_state(data)
	if state.is_empty():
		return false
	apply_ship_state(state)
	return true


func apply_ship_state(state: Dictionary) -> void:
	var position: Vector2 = state.position
	var aligned := _align_save(position)
	if not aligned.is_finite():
		return
	_release_helm()
	_clear_bump_dock_latch()
	_cancel_destination()
	sail_level = state.get("sail_level",2)
	_ship = aligned
	_heading = state.heading
	if state.get("under_way", false):
		_ordered_course = _heading
		_raise_sails()
	_reset_chart_anchor()
	if state.targeted:
		var port_id: int = state.get("target_port_id", -1)
		var resume_canal: bool = not state.get("canal_legs",[]).is_empty()
		if port_id < 0 or (_port_is_open(port_id) and (resume_canal or _plan_port_route(state.target, port_id))):
			if resume_canal:
				_canal_order = true
				_route.assign(state.canal_legs)
			_destination = state.target
			_sailing_to_point = true
			_auto_dock_port_id = port_id
			if not state.get("chart_course",{}).is_empty():
				_start_chart_order(port_id,state.target,state.chart_course)
	_anchor_seconds = state.remainder
	_scroll_clock = state.get("scroll_clock")
	if _scroll_clock==null and md_interface and state.get("under_way",false) and voyage_model!=null and not state.get("pending_launch",false):
		# Saves predating the scroll clock were already underway.
		_scroll_clock=ScrollClock.new()
		_scroll_clock.start(_anchor_seconds*60.0,voyage_model.seville_tick,false)
	_update_dock()
	queue_redraw()


func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


func _is_water(point: Vector2) -> bool:
	return _terrain.is_water_at(point)


func _longitude_delta(from: Vector2, to: Vector2) -> Vector2:
	var delta := to - from
	# Wrapping a short vector can round away the final fraction before a bend.
	if absf(delta.x) >= CHART.size.x * 0.5:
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
	var aligned := _terrain.fit_water_position(point, point.floor())
	if aligned.is_finite():
		return aligned
	var best := Vector2.INF
	var best_distance := INF
	for y in range(int(IBERIA.position.y), int(IBERIA.end.y)):
		for x in range(int(IBERIA.position.x), int(IBERIA.end.x)):
			var cell := Vector2i(x, y)
			if not _terrain.is_water(cell):
				continue
			var origin := Vector2(cell)
			var candidate := _terrain.fit_water_position(point.clamp(origin, origin + Vector2.ONE), origin)
			var distance := point.distance_squared_to(candidate)
			if distance < best_distance:
				best_distance = distance
				best = candidate
	return best


func can_dock() -> bool:
	return nearby_village >= 0 or _nearby_port() >= 0


var restored_aksum := false
var harbor_aliases: Dictionary = {}

func _port_is_open(id: int) -> bool:
	var port: Dictionary = PORTS.data[id]
	return not discoveries.site_locked(port) if discoveries != null else not port.locked and id<130


func _within_berth(id: int, berth: Vector2) -> bool:
	var radius := DOCK_RADIUS if id == 0 else PIER_DOCK_RADIUS
	# The fractional accumulator never moves a ship off its own berth.
	return _ship.floor() == berth.floor() or _longitude_delta(_ship, berth).length_squared() <= radius * radius


func _nearby_port() -> int:
	for id: int in HOME_BERTHS:
		if _within_berth(id, HOME_BERTHS[id]):
			return id
	for id: int in Opening.REGIONAL_PIERS:
		if _within_berth(id, Opening.REGIONAL_PIERS[id][0]) and _port_is_open(id):
			return id
	return -1


# Idle clock only. The first fleet update can run over the 8-frame
# countdown. Approximate its duration with the median second tick from
# the five non-Joao initial voyages (344), versus a warm start (332).
# Helm input still cancels the departure transition.
func begin_departure(initial: bool, port: int, captain: String) -> void:
	departure_frame = Engine.get_physics_frames()
	var frames := 328 if initial else 316
	if captain == "joao":
		frames = 322 if port == 0 else 324
	departure_grace = float(frames)/60.0


func depart_from(port_id: String, last_dock: Array = []) -> void:
	var id := port_id.trim_prefix("pier_").to_int() if port_id.begins_with("pier_") else int(Opening.TOWN_IDS.get(port_id, 0))
	_release_helm()
	_clear_bump_dock_latch()
	_cancel_destination()
	_scroll_clock = null
	_anchor_seconds = 0.0
	_ship = Opening.Harbors.berth(id)
	if last_dock.size() in [3,5] and last_dock[0] == id:
		var position_at_quay := Vector2(last_dock[1], last_dock[2])
		if _terrain.is_water(Vector2i(position_at_quay)):
			_ship=position_at_quay
			if last_dock.size()==5:
				_ship+=Vector2(last_dock[3],last_dock[4])/60.0
	_heading = Vector2.LEFT if port_id == "seville" else Vector2.UP
	_reset_chart_anchor()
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
		_release_helm(md_interface)
		_cancel_destination()
		village_landing.emit(nearby_village)


func confirm_dock_port(port_id: int) -> void:
	if port_id >= 0 and port_id < PORTS.data.size() and _port_is_open(port_id):
		_dock_at(port_id)


func _dock_at(id: int) -> void:
	_release_helm()
	_clear_bump_dock_latch()
	_cancel_destination()
	match id:
		0: returned_to_lisbon.emit()
		1: arrived.emit("seville")
		27: arrived.emit("bordeaux")
		_: arrived.emit("pier_%d" % id)


func merchant_targets() -> Array[Dictionary]:
	var targets: Array[Dictionary] = []
	if not regular_fleets_enabled or voyage_model==null or not voyage_model.can_contact_fleets():return targets
	for pose in merchant_contacts():
		if pose.get("own",false) or not pose.has("id"):continue
		var delta: Vector2=pose.position-_ship
		delta.x=wrapf(delta.x,-1080,1080)
		var distance:=delta.length()
		var near: bool=distance<=Opening.FleetContacts.CONTACT_RANGE and pose.encounterable
		if not near and not Opening.SeaObservation.on_watch(_ship,pose.position,voyage_model.sea_lookout_reach()):continue
		if pose.id.begins_with("merchant/living/"):
			var detail:Dictionary=voyage_model.merchant_board.World.Living.describe(voyage_model,pose.id)
			if detail.is_empty():continue
			detail.merge({"id":pose.id,"distance":distance,"direction":Opening.SailingWeather.heading(delta),
				"actions":(["rescue"] if detail.rescue else ["engage_battle"]) if near else [],"living":true})
			detail.merchant=true
			targets.append(detail)
			continue
		var f: Dictionary=voyage_model.merchant_board.state.fleets[pose.id.trim_prefix("merchant/")]
		var row:=Opening.Raids.describe(voyage_model,f)
		row.merge({"id":pose.id,"name":voyage_model.merchant_board.label(f.id)+"商会","distance":distance,
			"direction":Opening.SailingWeather.heading(delta),"kind":"fleet","actions":["engage_battle"] if near else []})
		targets.append(row)
	return targets


func _nearest_encounter() -> Dictionary:
	var nearest := regular_fleets.nearest(_ship,regular_fleet_day)
	if voyage_model==null or not voyage_model.merchant_board.active():return nearest
	for row in merchant_targets():
		if not row.get("rescue",false) and not row.actions.is_empty() and row.distance<nearest.get("distance",INF): nearest=row
	return nearest


var _reprisal_remaining := 0.0
var _reprisal_position := Vector2.INF
signal merchant_reprisal(id:String)

func _check_reprisal(delta:=0.0) -> bool:
	if voyage_model==null or not regular_fleets_enabled or not voyage_model.merchant_board.active():return false
	# Use simulated time and distance. Wall-clock polling makes interceptions
	# depend on the CPU and can skip whole fleets during fast simulation.
	_reprisal_remaining-=delta
	if _reprisal_remaining>0 and _ship.distance_squared_to(_reprisal_position)<0.5625:return false
	if not voyage_model.can_contact_fleets():return false
	_reprisal_position=_ship
	_reprisal_remaining=0.25
	var board=voyage_model.merchant_board
	if board.state.incidents.is_empty() and not board.state.world.living.fleets.values().any(
			func(row):return not row.cleared and row.kind in ["pirate","reprisal"]):return false
	for row in merchant_targets():
		if row.distance>1.4 or row.actions.is_empty():continue
		if row.get("living",false):
			if row.id.begins_with("merchant/living/reprisal/") or row.id.begins_with("merchant/living/pirate/"):
				_cancel_destination()
				merchant_reprisal.emit(row.id)
				return voyage_model.fleet_battle!=null
			continue
		var fleet: Dictionary=voyage_model.merchant_board.state.fleets[row.id.trim_prefix("merchant/")]
		if Opening.Raids.strength(voyage_model,fleet).revenge:
			_cancel_destination()
			merchant_reprisal.emit(row.id)
			return voyage_model.fleet_battle!=null
	return false

func request_regular_fleet() -> void:
	if dialogue_paused or not is_visible_in_tree() or not regular_fleets_enabled or regular_fleets == null:
		return
	sync_fleet_navigation()
	var contact := _nearest_encounter()
	if not contact.is_empty():
		_cancel_destination()
		regular_fleet_contact.emit(contact.id)


func set_regular_fleet_day(day: int, enabled: bool) -> void:
	regular_fleet_day = day
	regular_fleets_enabled = enabled
	_update_fleet_button()
	queue_redraw()


func sync_fleet_navigation() -> void:
	if regular_fleets != null and voyage_model != null and voyage_model.is_at_sea():
		regular_fleets.set_live_clock(voyage_model._bank_elapsed_days, voyage_model.seville_tick,
			voyage_model.sailing_weather.seed, _anchor_seconds / HALF_HOUR_SECONDS)
		for order: Dictionary in regular_fleets._navigation.ai_fleets.values():
			if order.mode == "at_sea":
				_align_fleet_leg(order)


func _align_fleet_leg(order: Dictionary) -> void:
	var start := FleetAI._cell(order.position)
	var step: int = order.route_step
	var goal := FleetAI.Route.node_cell(order.route[step]) if step < order.route.size() else FleetAI._berth(order.target_port)
	var leg := FleetAI._water_leg(start, goal)
	if leg.is_empty() or leg.has("hull_aligned"):
		return
	# The fleet clock, lookout, and encounters all sample this cached polyline.
	var points: PackedVector2Array = leg.points.duplicate()
	for i in points.size():
		points[i] -= FleetAI.CELL_CENTER
	for i in range(1, points.size()):
		if not _clear_water_segment(points[i - 1], points[i]):
			var cells := FleetAI._coastal_path(start, Vector2i(points[-1]))
			if cells.is_empty():
				return
			points = PackedVector2Array(_hull_waypoints(cells))
			break
	var distances := PackedFloat32Array([0.0])
	for i in range(1, points.size()):
		distances.append(distances[-1] + points[i - 1].distance_to(points[i]))
	leg.merge({"points": points, "distances": distances, "hull_aligned": true}, true)


func _update_fleet_button() -> void:
	if _fleet_button == null:
		return
	sync_fleet_navigation()
	var contact := _nearest_encounter() if regular_fleets_enabled and regular_fleets != null else {}
	_fleet_button.visible = not md_interface and not contact.is_empty()
	if _fleet_button.visible:
		_fleet_button.text = "与%s接战" % contact.name


func _update_dock() -> void:
	_update_fleet_button()
	nearby_village = -1
	if discoveries != null:
		for site: Dictionary in discoveries.village_records():
			if discoveries.site_locked(site): continue
			var offset := _longitude_delta(_ship.floor(), Vector2(site.x, site.y)).abs()
			if offset.x <= 2.0 and offset.y <= 2.0:
				nearby_village = int(site.id)
				break
	if _dock_button != null:
		var port_id := _nearby_port()
		var fleet_in_range := can_engage()
		_village_button.visible = not md_interface and nearby_village >= 0 and port_id >= 0 and not fleet_in_range
		if fleet_in_range:
			_dock_button.disabled = false
			_dock_button.text = "与" + fleet_name() + ("交涉" if mission_fleet_id == 15 else "接战")
		else:
			_dock_button.disabled = port_id < 0 and nearby_village < 0
			_dock_button.text = "停靠" + _port_name(PORTS.data[port_id]) if port_id >= 0 \
				else ("上岸探访村落" if nearby_village >= 0 else "接近港口后靠泊")


func _stop_when_hidden() -> void:
	if not is_visible_in_tree():
		# A forecast temporarily covers the chart. JP resumes the standing
		# order after acknowledgement, including a plotted destination.
		if dialogue_paused:
			_release_helm(true)
			return
		_release_helm()
		_clear_bump_dock_latch()
		_cancel_destination()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			_application_suspended = true
			_release_helm()
			_clear_bump_dock_latch()
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			_application_suspended = false
		NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_release_helm()
			_clear_bump_dock_latch()


func show_discovery(message: String) -> void:
	_hint.text = message
	_discovery_until = Time.get_ticks_msec() + 4500


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if _bump_dock_latched and _has_bump_helm_input():
		_track_bump_helm_release(event)
	if not event is InputEventKey:
		return
	var key: int = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
	var physical_key: int = event.physical_keycode if event.physical_keycode != KEY_NONE else key
	if dialogue_paused:
		if event.pressed and event.echo and _bump_helm_keys.has(physical_key):
			get_viewport().set_input_as_handled()
		return
	var course: Vector2 = HELM_KEYS.get(key, HELM_KEYS.get(event.physical_keycode, Vector2.ZERO))
	if course != Vector2.ZERO:
		# Consume the direction before GUI focus navigation runs.
		get_viewport().set_input_as_handled()
		if not event.pressed:
			_held_helm_keys.erase(physical_key)
		elif not event.echo:
			_held_helm_keys[physical_key] = course
			var direction:=_arrow_helm()
			if direction!=Vector2.ZERO: _ordered_course = direction.normalized()
			_release_helm_pointer()
			_cancel_destination()
			_raise_sails()
	elif key == KEY_X or (key == KEY_SPACE and not can_dock()):
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			stop_sailing()
	elif key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] and can_dock():
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			_land_nearby()


func _physics_process(delta: float) -> void:
	if (dialogue_paused and not _bump_dock_latched) or _application_suspended or not is_visible_in_tree():
		return
	if not _dpad_roll.is_zero_approx():
		set_gamepad_course(_dpad_roll)
	var helm := _gamepad_course if _held_helm_keys.is_empty() else _arrow_helm()
	if helm != Vector2.ZERO:
		_ordered_course = helm.normalized()
	if departure_grace > 0.0:
		if helm.is_zero_approx() and _pointer_course.is_zero_approx() and _ordered_course.is_zero_approx() and not _sailing_to_point:
			var paused := minf(delta, departure_grace)
			delta -= paused
			departure_grace -= paused
			if delta < 0.000001:
				return
		else:
			departure_grace = 0.0
	_step_helm(helm, delta)


var _realm_scan_ms := 0


func _check_realm_interception() -> bool:
	if not regular_fleets_enabled or regular_fleets == null or voyage_model == null: return false
	var realm := voyage_model.merchant_realm
	if not realm.interception_available(voyage_model._bank_elapsed_days) or not voyage_model.can_contact_fleets(): return false
	var now := Time.get_ticks_msec()
	if now < _realm_scan_ms: return false
	_realm_scan_ms = now + 250
	# This stays inside the usual contact radius and uses the existing fleet positions.
	for contact in regular_fleets.nearby(_ship, regular_fleet_day, 1.4):
		if realm.military_enemy(contact.id):
			regular_fleet_contact.emit(contact.id)
			return voyage_model.fleet_battle != null
	return false


func _step_helm(helm: Vector2, delta: float) -> void:
	if _bump_dock_latched and helm == Vector2.ZERO and _pointer_course == Vector2.ZERO and not _has_bump_helm_input():
		_bump_dock_latched = false
	if dialogue_paused or delta <= 0.0:
		return
	if _check_realm_interception() or _check_reprisal(delta): return
	if voyage_model != null:
		sync_canals()
		if _observe_sailing_weather(): return
		if _terrain.fog_active != (voyage_model.sailing_weather.fog == Opening.SailingWeather.FOG_ACTIVE):
			queue_redraw()
	clocked_motion = true
	if helm != Vector2.ZERO: _cancel_destination()
	var stick := helm if helm!=Vector2.ZERO else _pointer_course
	var course := stick if stick!=Vector2.ZERO else _ordered_course
	if _sailing_to_point and stick==Vector2.ZERO and _chart_course!=null:
		_step_chart_order(delta)
		_advance_chart(delta)
		clocked_motion=false
		return
	if _sailing_to_point and stick==Vector2.ZERO:
		_follow_destination(delta)
	elif course!=Vector2.ZERO:
		_heading=course.normalized()
		if voyage_model==null: _advance(_heading,_sailing_speed(course)*delta,true)
	if not dialogue_paused and is_visible_in_tree():
		if md_interface and voyage_model!=null and not _sailing_to_point and course!=Vector2.ZERO and sail_level>0:
			_step_md_clock(course,delta,stick!=Vector2.ZERO)
		else:
			_scroll_clock=null
			_anchor_seconds=_elapsed_frames(delta*60.0)/60.0
			var ticks := floori((_anchor_seconds+1e-9)/HALF_HOUR_SECONDS)
			_anchor_seconds=maxf(0.0,_anchor_seconds-ticks*HALF_HOUR_SECONDS)
			for tick in ticks:
				if dialogue_paused or not is_visible_in_tree(): break
				if voyage_model!=null and not _sailing_to_point and sail_level>0:
					if tick > 0 and _observe_sailing_weather(): break
					if stick==Vector2.ZERO: course=_ordered_course
					if course!=Vector2.ZERO: _pulse_helm(course)
				if not dialogue_paused and is_visible_in_tree(): time_at_anchor.emit(1)
		if regular_fleets_enabled:
			_update_fleet_button()
			queue_redraw()
	clocked_motion = false
	_advance_chart(delta)


func _reset_chart_anchor() -> void:
	_chart_target = _ship.floor() if md_interface and voyage_model != null else _ship
	_chart_anchor = _chart_target


func _advance_chart(delta: float) -> void:
	# One source pixel on each moving axis per logical 60 Hz frame.
	# Take the short path across longitude zero, including a seam skip.
	var gap := _longitude_delta(_chart_anchor, _chart_target)
	if gap == Vector2.ZERO:
		return
	var limit := delta * 60.0 / Terrain.TILE_PX
	_chart_anchor += gap.clampf(-limit, limit)
	_chart_anchor.x = fposmod(_chart_anchor.x, CHART.size.x)
	queue_redraw()


func _camera_anchor() -> Vector2:
	return (_chart_anchor * Terrain.TILE_PX).round() / Terrain.TILE_PX


func _observe_sailing_weather() -> bool:
	var model := voyage_model
	model.update_sailing_weather(_ship)
	if model.voyage_lost or model.storm_impact_notice:
		storm_damage_ready.emit()
	if not dialogue_paused and not model.voyage_lost and not model.pending_forecast.is_empty():
		forecast_ready.emit()
	return dialogue_paused or model.voyage_lost


# Five frames stored as decimal seconds can round down on reload. At
# the eighth frame this could leave a full interval to spend on stopping.
# Keep fractional steps intact and use the same clock after a change of helm.
func _elapsed_frames(budget:float) -> float:
	var phase:=_anchor_seconds*60.0+budget
	return roundf(phase) if absf(phase-roundf(phase))<1e-9 else phase


func _step_md_clock(course:Vector2, delta:float, steering:=true) -> void:
	if _scroll_clock==null:
		_scroll_clock=ScrollClock.new()
		_scroll_clock.start(_anchor_seconds*60.0, voyage_model.seville_tick, true)
		if regular_fleets!=null and regular_fleets.route_due_at_anchor(Vector2i(_ship.floor())):
			# The first local path expansion occupies four polls at rest.
			_scroll_clock.remaining+=4.0
	var budget:=delta*60.0
	while _scroll_clock!=null and budget+1e-7>=_scroll_clock.remaining:
		budget=maxf(0.0,budget-_scroll_clock.remaining)
		var prior:=Vector2i(_ship.floor())
		var timer:=_scroll_clock
		_pulse_helm(course,steering)
		if _scroll_clock!=timer or dialogue_paused or not is_visible_in_tree():return
		var cell:=Vector2i(_ship.floor())
		var east_edge:=course.x>0 and posmod(cell.x,24)==23 and _ship.x>cell.x
		timer.schedule(prior,cell,east_edge)
		_anchor_seconds=0.0
		time_at_anchor.emit(1)
		if _scroll_clock!=timer or dialogue_paused or not is_visible_in_tree() or sail_level==0:return
		if budget+1e-7>=timer.remaining and _observe_sailing_weather(): return
	if _scroll_clock!=null:
		_scroll_clock.remaining=maxf(0.0,_scroll_clock.remaining-budget)
		_anchor_seconds=fposmod(_elapsed_frames(budget),HALF_HOUR_SECONDS*60.0)/60.0


func advance_fleet_clock(fleets:Opening.FleetContacts, start:int, ticks:int, wind:int) -> void:
	var cell:=Vector2i(_ship.floor())
	var entry:=ticks==1 and _scroll_clock!=null and fleets.local_entry(_scroll_clock.prior_cell,cell)
	var outgoing:=ticks==1 and _scroll_clock!=null and fleets.outgoing_route(_scroll_clock.prior_cell,cell,_scroll_clock.tick)
	var held_at_anchor:=ticks==1 and _scroll_clock!=null and _scroll_clock._starting and fleets.route_due_at_anchor(_scroll_clock.prior_cell)
	var rebuild:=fleets.sail_ticks(start,ticks,cell,wind)
	if ticks==1 and clocked_motion and _scroll_clock!=null and not _sailing_to_point:
		var service:=fleets.paired_service(_scroll_clock.tick)
		var next_service:=service and _scroll_clock._starting and fleets.paired_service((_scroll_clock.tick+1)%48)
		_scroll_clock.finish_fleets(rebuild,fleets.scroll_contacts(cell),service,entry,fleets.scroll_route_count,outgoing,
			fleets.scheduled_arrival,held_at_anchor,next_service,is_equal_approx(_ship.x,float(cell.x)) and _ship.y!=float(cell.y),fleets.coast_entry)


func _align_save(pos:Vector2) -> Vector2:
	# The original collision rectangle belongs to the integer cell, not its
	# 1/60 offset. Keep the exact remainder across a coastal save and reload.
	if Motion.position(Motion.encode(pos))==pos and _terrain.is_water(Vector2i(pos.floor())): return pos
	return _terrain.fit_water_position(pos,pos.floor())


func _pulse_helm(input:Vector2, steering:=true) -> void:
	var course := Opening.SailingWeather.heading(input)
	var units := Opening.SailingWeather.movement_units(voyage_model.sailing_knots(course,_ship))
	if sail_level==1: units=roundi(units*0.5)
	if units<=0: return
	var before := Motion.encode(_ship)
	_heading=Vector2(Motion.DIR[course]).normalized()
	# JP $524EA checks a cardinal approach to a quay before $5256A.
	var port := -1
	if course%2==0:
		port=_bumped_port(Vector2(before.x,before.y)+Vector2(Motion.DIR[course]),true)
	var after := Motion.BLOCKED if port>=0 else Motion.pulse(before,course,units,_terrain.is_water)
	if after==Motion.BLOCKED:
		var projected := _ship+Vector2(Motion.DIR[course])*units/60.0
		if port<0 and not md_interface: port=_bumped_port(projected)
		if port>=0:
			# $52534 enters $531FE on the first held approach. The
			# confirmation blocks $284BE, so no half-hour is charged.
			if md_interface and not steering:
				_ordered_course=Vector2.ZERO
			elif not _bump_dock_latched:
				_prompt_bump_dock(port)
			return
		after=Motion.steer(before,course,units,_terrain.is_water)
	if after==Motion.BLOCKED:
		_finish_sailing(0.0,true)
		return
	var next := Motion.position(after)
	var sailed := _longitude_delta(_ship,next).length()
	_ship=next
	_finish_sailing(sailed, false, true)


func _raise_sails() -> void:
	if sail_level == 0:
		sail_level = 2


func _cancel_destination() -> void:
	if _sailing_to_point:
		queue_redraw()
	_sailing_to_point = false
	_destination = Vector2.ZERO
	_auto_dock_port_id = -1
	_chart_course = null
	_canal_order = false
	_route.clear()


func _start_chart_order(port: int, berth: Vector2, saved := {}) -> void:
	if _canal_order:
		return
	var planned := ChartCourse.new()
	_chart_course = planned if planned.plan(Vector2i(_ship.floor()),port,Vector2i(berth),saved) else null
	_scroll_clock = null


func _step_chart_order(delta: float) -> void:
	_anchor_seconds=_elapsed_frames(delta*60.0)/60.0
	while _anchor_seconds+1e-9>=HALF_HOUR_SECONDS:
		_anchor_seconds=maxf(0.0,_anchor_seconds-HALF_HOUR_SECONDS)
		if sail_level>0:
			var next := _chart_course.step(Motion.encode(_ship),voyage_model.sailing_knots.bind(_ship),_terrain.is_water,sail_level==1)
			if next==Motion.BLOCKED:
				# A graph leg can be cut by a coastline. Replan from the last
				# navigable cell with the existing coastal pathfinder.
				_chart_course=null
				if not _plan_port_route(_destination,_auto_dock_port_id): _finish_sailing(0.0,true)
				return
			var position_after := Motion.position(next)
			var sailed := _longitude_delta(_ship,position_after).length()
			if _chart_course.heading<8:_heading=Vector2(Motion.DIR[_chart_course.heading]).normalized()
			_ship=position_after
			_finish_sailing(sailed, false, true)
		if not is_inside_tree() or _chart_course==null or dialogue_paused:return
		time_at_anchor.emit(1)
		if not is_inside_tree() or _chart_course==null or dialogue_paused or _try_auto_dock():return
		if _anchor_seconds+1e-9>=HALF_HOUR_SECONDS and _observe_sailing_weather(): return


func _follow_destination(delta: float) -> void:
	if _try_auto_dock() or sail_level == 0:
		return
	while not _route.is_empty() and _longitude_delta(_ship, _route.back()) == Vector2.ZERO:
		_route.pop_back()
	var next: Vector2 = _destination if _route.is_empty() else _route.back()
	var offset := _longitude_delta(_ship, next)
	if offset == Vector2.ZERO:
		_cancel_destination()
		return
	_heading = offset.normalized()
	var travel := _sailing_speed(offset) * delta
	var target := _ship + offset if travel >= offset.length() else _ship + offset.limit_length(travel)
	var end := _terrain.water_step(_ship, target)
	# A diagonal can touch a single grid corner. Repeated floating-point
	# steps may put the hull just short of it on one axis. Reach that
	# corner only if the correction itself and the onward leg are clear.
	if end.is_finite() and end != target and not _route.is_empty():
		var corner := end.round()
		if corner != end and end.distance_to(corner) < 0.001 \
				and _clear_water_segment(end, corner) and _clear_water_segment(corner, _ship + offset):
			# Recompute heading on the next frame rather than keeping the
			# old fractional slope across a second narrow corner.
			end = corner
			target = corner
	var sailed := 0.0
	if end.is_finite():
		sailed = _ship.distance_to(end)
		_ship = end
	_finish_sailing(sailed, end != target)
	_try_auto_dock()


func _try_auto_dock() -> bool:
	if _auto_dock_port_id < 0 or dialogue_paused or not is_visible_in_tree():
		return false
	if _chart_course!=null:
		if _ship.floor()!=_destination.floor():return false
	elif not _within_berth(_auto_dock_port_id, _destination) \
			or not _clear_water_segment(_ship, _ship + _longitude_delta(_ship, _destination)):
		return false
	# The MD route ends at the actual berth. Proximity alone is for
	# manual docking and the touch shortcut.
	if _chart_course==null and md_interface and _ship != _destination and not _route.is_empty():
		return false
	if _port_is_open(_auto_dock_port_id):
		if md_interface:
			_prompt_bump_dock(_auto_dock_port_id)
		else:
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
	var cardinal := Opening.SailingWeather.movement_units(voyage_model.sailing_knots(course,_ship)) / 8.0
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


func terrain_canal_lines() -> Array:
	return _terrain.canal_lines()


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
	var motion := Opening.SailingWeather.movement_units(voyage_model.sailing_knots(course,_ship))
	var landed := voyage_model.camp_cell != Opening.NO_CAMP or voyage_model.discoveries.village_id >= 0
	return Opening.SailingWeather.compass_knots(roundi(motion * SAIL_SCALES[clampi(sail_level, 0, 2)]), landed)


func _advance(direction: Vector2, distance: float, manual := false) -> void:
	_heading = direction
	var sailed := 0.0
	var blocked := false
	# Short steps let the helm pick up the intended course again after a bend.
	while distance > 0.0:
		var step := minf(distance, HELM_STEP)
		var target := _ship + step * direction
		var contact := _terrain.water_step(_ship, target)
		if not contact.is_finite():
			blocked = true
			break
		var next := contact
		if contact != target:
			var port_id := _bumped_port(target) if manual and not _sailing_to_point else -1
			if port_id >= 0 and md_interface and direction.x * direction.y == 0:
				# A glancing contact near the outside corner of a quay can
				# be followed along its edge (e.g. Madeira from the north).
				var pin := Vector2(PORTS.data[port_id].x, PORTS.data[port_id].y)
				if absf(_longitude_delta(contact, pin).dot(direction.orthogonal())) >= 1.0:
					var slide := _round_coast_corner(direction, step)
					if slide != _ship:
						port_id = -1
			if port_id >= 0:
				sailed += _ship.distance_to(contact)
				_ship = contact
				if not _bump_dock_latched:
					_prompt_bump_dock(port_id)
				break
			next = _slide_along_shore(contact, target)
			if next == _ship:
				next = _center_in_channel(direction, step)
				if next == _ship and manual and _ordered_course != Vector2.ZERO:
					next = _round_coast_corner(direction, step)
		if next == _ship:
			blocked = contact != target
			break
		sailed += _ship.distance_to(contact) + contact.distance_to(next)
		_ship = next
		distance -= step
	_finish_sailing(sailed, blocked)


func _bumped_port(target: Vector2, strict := false) -> int:
	# JP: a projected step must overlap the port, not just touch its corner.
	var hull := Rect2(Vector2.ZERO, Vector2(Terrain.HULL_SIZE))
	var closest := -1
	var best := INF
	for port: Dictionary in PORTS.data:
		var offset := _longitude_delta(target, Vector2(port.x, port.y))
		var id := int(port.id)
		if offset.length_squared() < best and hull.intersects(Rect2(offset, Vector2(2, 2)), not (strict or md_interface)) and _port_is_open(id):
			closest = id
			best = offset.length_squared()
	return closest


func _prompt_bump_dock(port_id: int) -> void:
	# The helm stops immediately. Remember which inputs are still physically held.
	_bump_helm_keys.assign(_held_helm_keys.keys())
	_bump_helm_finger_id = _helm_finger_id
	_bump_helm_mouse_held = _helm_mouse_held
	_release_helm()
	_cancel_destination()
	_bump_dock_latched = true
	if Time.get_ticks_msec() >= _discovery_until:
		_hint.text = ""
	port_dock_prompt_requested.emit(port_id, _port_name(PORTS.data[port_id]))


func _has_bump_helm_input() -> bool:
	return not _bump_helm_keys.is_empty() or _bump_helm_finger_id >= 0 or _bump_helm_mouse_held


func _track_bump_helm_release(event: InputEvent) -> void:
	if event is InputEventKey and not event.pressed:
		_bump_helm_keys.erase(event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode)
	elif event is InputEventScreenTouch and event.index == _bump_helm_finger_id and (not event.pressed or event.canceled):
		_bump_helm_finger_id = -1
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed \
			and event.device != InputEvent.DEVICE_ID_EMULATION:
		_bump_helm_mouse_held = false
	if not _has_bump_helm_input():
		_bump_dock_latched = false


func _clear_bump_dock_latch() -> void:
	_bump_dock_latched = false
	_bump_helm_keys.clear()
	_bump_helm_finger_id = -1
	_bump_helm_mouse_held = false


func _slide_along_shore(contact: Vector2, target: Vector2) -> Vector2:
	var horizontal := _terrain.water_step(contact, Vector2(target.x, contact.y))
	var vertical := _terrain.water_step(contact, Vector2(contact.x, target.y))
	return horizontal if absf(horizontal.x - contact.x) >= absf(vertical.y - contact.y) else vertical


# MD cardinal orders can follow a stepped headland. Only slide if a nearby
# parallel lane is actually open, and never skip a hull collision or a berth.
func _round_coast_corner(direction: Vector2, step: float) -> Vector2:
	if direction.x != 0.0 and direction.y != 0.0:
		return _ship
	var side := direction.orthogonal()
	var across := _ship.dot(side)
	# A pad order may deflect into the adjacent diagonal (Arguin, 68/524),
	# but not search two cells sideways around a cape (Seville, 138/374).
	for reach in ([1.0] if md_interface else [1.0, 2.0]):
		var candidate := _ship
		for sign_value in [-1.0, 1.0]:
			var shift: float = float(sign_value) * (floorf(across * sign_value) + reach) - across
			var turn := _ship + side * shift
			if not _clear_water_segment(_ship, turn) or not _clear_water_segment(turn, turn + direction):
				continue
			if candidate != _ship:
				return _ship # A fork needs a player decision.
			candidate = turn
		if candidate != _ship:
			return _ship.move_toward(candidate, step)
	return _ship


func _center_in_channel(direction: Vector2, step: float) -> Vector2:
	var forward := Vector2(signf(direction.x), 0) if absf(direction.x) >= absf(direction.y) else Vector2(0, signf(direction.y))
	var cross_axis := Vector2(absf(forward.y), absf(forward.x))
	var across := _ship.dot(cross_axis)
	var shift := roundf(across) - across
	if shift == 0.0 or absf(shift) > CHANNEL_CENTER_REACH:
		return _ship
	var centered := _ship + cross_axis * shift
	if _clear_water_segment(_ship, centered) and _clear_water_segment(centered, centered + forward * CHANNEL_CENTER_REACH):
		return _ship.move_toward(centered, step)
	return _ship


func _finish_sailing(distance: float, blocked: bool, elapsed_watch := false) -> void:
	_ship.x = fposmod(_ship.x, CHART.size.x)
	if _ship.x == CHART.size.x:
		_ship.x = 0.0
	if clocked_motion:
		# JP uses the integer hull cell. The /60 remainder only carries
		# into the next watch. Pointer travel has continuous coordinates.
		_chart_target = _ship.floor() if elapsed_watch else _ship
	if blocked:
		_ordered_course = Vector2.ZERO
		_cancel_destination()
		_hint.text = "前方为岸线或海图边界，请转向"
	elif distance > 0.0 and Time.get_ticks_msec() >= _discovery_until:
		_hint.text = ""
	_sail_phase = fmod(_sail_phase + distance * 2.0, 2.0)
	_update_dock()
	queue_redraw()
	if distance > 0.0:
		watch_step = elapsed_watch and clocked_motion
		distance_sailed.emit(distance)
		watch_step = false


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
	if not canceled and _pointer_course != Vector2.ZERO:
		_ordered_course = _pointer_course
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


# A directional press can open the dock prompt. The bump latch prevents
# the held direction from confirming the modal or opening a second one.
func _arrow_helm() -> Vector2:
	var directions := _held_helm_keys.values()
	return Vector2(int(directions.has(Vector2.RIGHT)) - int(directions.has(Vector2.LEFT)),
		int(directions.has(Vector2.DOWN)) - int(directions.has(Vector2.UP)))


func set_gamepad_course(course: Vector2, digital := false) -> void:
	# Consume a split D-pad release on the next physics poll. Both contacts
	# can lift in one tick. Do not overwrite the last diagonal in that case.
	_dpad_roll=Vector2.ZERO
	if digital and md_interface and not dialogue_paused and course!=Vector2.ZERO and \
			_gamepad_course.x!=0 and _gamepad_course.y!=0 and (course.x==0 or course.y==0):
		_dpad_roll=course
		return
	_gamepad_course = Vector2.ZERO if dialogue_paused else course
	if _gamepad_course != Vector2.ZERO:
		_ordered_course = _gamepad_course.normalized()
		_cancel_destination()
		_release_helm_pointer()
		_raise_sails()


func stop_sailing() -> void:
	_release_helm()
	_cancel_destination()
	sail_level = 0


func _release_helm(keep_order := false) -> void:
	if not keep_order:
		_ordered_course = Vector2.ZERO
	_gamepad_course = Vector2.ZERO
	_dpad_roll = Vector2.ZERO
	_held_helm_keys.clear()
	_release_helm_pointer()


func _set_chart_destination(at: Vector2) -> void:
	_ordered_course = Vector2.ZERO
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
			_hint.text = ""
	else:
		_hint.text = "此处为陆地，请点海面"
	queue_redraw()


func _chart_port_at(at: Vector2, world: Vector2, chart: Rect2, cell_size: Vector2) -> int:
	var closest := -1
	var best := INF
	var visible := _visible_chart()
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
			var raw_pin := _project_chart_position(marker, chart, visible)
			var pin := _port_pin(raw_pin, chart, cell_size.x)
			hit = chart.has_point(pin) and _port_label_rect(_port_name(port), pin, cell_size.x).grow(2.0).has_point(at)
			if not hit and pin != raw_pin:
				hit = Rect2(pin - Vector2(5, 5), Vector2(cell_size.x * 2.0 + 5.0, cell_size.y)).has_point(at)
		if hit and _port_is_open(id):
			closest = id
			best = distance
	return closest


func _sail_to_port(id: int) -> void:
	if not _port_is_open(id):
		return
	# Tapping the current berth is manual docking, not a voyage order.
	if not md_interface and id == _nearby_port() and not dialogue_paused and is_visible_in_tree():
		_raise_sails()
		_dock_at(id)
		return
	if voyage_model != null and not voyage_model.can_navigate_to_port():
		show_discovery("自动航行需要一位懂测量的副官。")
		return
	var berth := Opening.Harbors.berth(id)
	_raise_sails()
	if not _plan_port_route(berth, id):
		_hint.text = "没有通往该港泊位的水路"
		return
	_destination = berth
	_auto_dock_port_id = id
	_sailing_to_point = true
	_chart_course = null
	if voyage_model!=null and not _within_berth(id,berth):
		_start_chart_order(id,berth)
	if _try_auto_dock():
		return
	if Time.get_ticks_msec() >= _discovery_until:
		_hint.text = ""
	queue_redraw()


# JP auto-navigation follows the chart network before closing on the berth.
# Keep the collision sweep on every leg, including the two harbor approaches.
func _charted_course(berth: Vector2, port: int) -> Array[Vector2]:
	var points: Array[Vector2] = []
	if port < 0 or port >= FleetAI._port_nodes.size(): return points
	var origin := FleetAI.Route.anchor_node(Vector2i(_ship.floor()))
	var goal: int = FleetAI._port_nodes[port]
	# Even a shared anchor is a real leg. JP crosses (139,374) before
	# returning to the Ceuta quay from (146,384).
	if origin < 0 or goal < 0: return points
	var nodes := FleetAI._charted_route(origin, goal)
	if nodes.is_empty(): return points
	var start := _ship
	for idx in range(nodes.size() + 1):
		var end := Vector2(FleetAI.Route.node_cell(nodes[idx])) if idx < nodes.size() else berth
		var local := start + _longitude_delta(start, end)
		if local == start: continue
		if _clear_water_segment(start, local):
			points.append(end)
		else:
			var cells := _local_water_route(Vector2i(start.floor()), Vector2i(local.floor()))
			if cells.is_empty(): return []
			var turns := _hull_waypoints(cells)
			for turn in turns:
				if not _clear_water_segment(start, start + _longitude_delta(start, turn)): return []
				points.append(turn)
				start = turn
		start = end
	return points


func _plan_port_route(berth: Vector2, port := -1) -> bool:
	if not _is_water(berth):
		return false
	_canal_order = _plan_canal_route(berth, port)
	if _canal_order:
		return true
	var local_berth := _ship + _longitude_delta(_ship, berth)
	if not _within_berth(port, berth):
		var course := _charted_course(berth, port)
		if not course.is_empty():
			_route = course
			_route.reverse()
			return true
	if _clear_water_segment(_ship, local_berth):
		_route.clear()
		return true
	var start := Vector2i(_ship.floor())
	var cells := _local_water_route(start, Vector2i(local_berth.floor()))
	if cells.is_empty():
		# Ports across an isthmus can need a route outside the coastal search area.
		var search := SeaPursuit.new()
		search.terrain = _terrain
		cells = search._find_route(start, Vector2i(berth.floor()))
		if cells.is_empty():
			return false
		cells.append(start)
		cells.reverse()
	_route = _hull_waypoints(cells)
	_route.reverse()
	return true


func _plan_canal_route(berth: Vector2, port: int) -> bool:
	if not _terrain.canal_mask or port < 0:
		return false
	var start := Vector2i(_ship.floor())
	var cells := CanalChart.voyage(start, port, _terrain.canal_mask)
	if cells.is_empty() or cells.back()!=Vector2i(berth):
		return false
	# Retain the original fractional offset whenever the full hull fits.
	_ship = _terrain.fit_water_position(_ship, Vector2(start))
	_route = _hull_waypoints(cells)
	_route.reverse()
	if _route.size() > 1:
		var next := _ship + _longitude_delta(_ship,_route[-2])
		if _clear_water_segment(_ship,next):
			_route.pop_back()
	return true


func _hull_waypoints(cells: Array[Vector2i]) -> Array[Vector2]:
	# The grid cells already mark the top-left of each clear 2x2 hull.
	var previous := Vector2(cells[0])
	var previous_course := Vector2.ZERO
	var waypoints: Array[Vector2] = [previous]
	for i in range(1, cells.size()):
		var point := Vector2(cells[i])
		var course := _longitude_delta(previous, point)
		# Preserve every diagonal grid crossing: a 2x2 hull can fit
		# exactly at the corner but miss it on a rounded multi-cell leg.
		if i > 1 and (course != previous_course or (course.x != 0 and course.y != 0) \
				or absf(_longitude_delta(waypoints.back(),previous).x) >= Terrain.WORLD.x/2-1):
			waypoints.append(previous)
		previous = point
		previous_course = course
	if waypoints[-1] != previous:
		waypoints.append(previous)
	return waypoints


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
	return to.is_finite() and _terrain.water_step(from, to) == to


func _port_label_visible(port: Dictionary) -> bool:
	return port.known or (discoveries != null and discoveries.port_seen(int(port.id)))


func _port_name(port: Dictionary) -> String:
	return "阿克苏姆" if int(port.id) == 74 and restored_aksum else str(harbor_aliases.get(str(int(port.id)), port.name))


func _port_label_rect(label: String, pin: Vector2, cell_width: float) -> Rect2:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, PORT_LABEL_SIZE).x
	return Rect2(pin + Vector2(cell_width - width / 2.0, -5.0 - font.get_ascent(PORT_LABEL_SIZE)),
		Vector2(width, font.get_height(PORT_LABEL_SIZE)))


func _md_raster() -> Vector3:
	if size.x < 1.0 or size.y < 1.0: return Vector3.ZERO
	var extent := _map_rect()
	var step := extent.size.y / (_visible_chart().size.y * Terrain.TILE_PX)
	return MDGrid.raster(self, step, extent.position, 10.0)


func _visible_chart() -> Rect2:
	var width := minf(CHART.size.x, CHART_ROWS * maxf(size.x, 1.0) / maxf(size.y, 1.0))
	var span := Vector2(width, CHART_ROWS)
	if MDGrid.enabled(self) and size.x>=1.0 and size.y>=1.0:
		var physical := MDGrid.target_scale(self)
		var pitch := maxf(1.0, roundf(size.y * physical / (CHART_ROWS * Terrain.TILE_PX)))
		# Width and height can have slightly different stretch factors
		# (1366 × 768). Derive each span from the physical framebuffer.
		var axes := MDGrid.equal_axes(self, 1.0)
		span = (size * physical / axes / (pitch * Terrain.TILE_PX)).min(CHART.size)
	var focus := _camera_anchor() + Vector2(Terrain.HULL_SIZE) * 0.5 - SHIP_WATERLINE
	var origin := focus - span * 0.5
	if MDGrid.enabled(self): origin = (origin * Terrain.TILE_PX).round() / Terrain.TILE_PX
	origin.y = clampf(origin.y, CHART.position.y, CHART.end.y - span.y)
	return Rect2(origin, span)


func _map_rect() -> Rect2:
	var map_size := _visible_chart().size
	if MDGrid.enabled(self):
		# Keep draw and pointer projection on the same physical grid.
		map_size *= MDGrid.equal_axes(self, 1.0)
	var extent := map_size * minf(size.x / map_size.x, size.y / map_size.y)
	return Rect2((size - extent) * 0.5, extent)


func _project(world: Vector2, chart: Rect2) -> Vector2:
	var visible := _visible_chart()
	var pin := _project_chart_position(world, chart, visible)
	var edge := _port_pin(pin, chart, chart.size.x / visible.size.x)
	if edge != pin:
		for port: Dictionary in PORTS.data:
			if world == Vector2(port.x, port.y) and _port_label_visible(port):
				return edge
	return pin


func _project_chart_position(world: Vector2, chart: Rect2, visible: Rect2) -> Vector2:
	var offset := _longitude_delta(visible.get_center(), world) + visible.size * 0.5
	return chart.position + offset * chart.size / visible.size


func _port_pin(pin: Vector2, chart: Rect2, cell_width: float) -> Vector2:
	# Nearby ports just beyond a side of the chart keep a clickable bearing.
	if pin.y < chart.position.y + cell_width or pin.y >= chart.end.y - cell_width:
		return pin
	var reach := cell_width * PORT_EDGE_REACH
	if pin.x < chart.position.x and pin.x >= chart.position.x - reach:
		return Vector2(chart.position.x + cell_width, pin.y)
	if pin.x >= chart.end.x and pin.x < chart.end.x + reach:
		return Vector2(chart.end.x - cell_width * 3.0, pin.y)
	return pin


func _ship_draw_rect(pin: Vector2, cell_size: Vector2) -> Rect2:
	var corner := pin - cell_size * SHIP_WATERLINE
	if MDGrid.enabled(self): corner = MDGrid.align(corner, self)
	return Rect2(corner, cell_size * Vector2(Terrain.HULL_SIZE))


# At camp the MD keeps the old chart under the all-clear message until
# the player acknowledges it. The wind track can finish before this.
var hold_storm_chart := false

func sync_weather_chart() -> void:
	var fog := voyage_model != null and voyage_model.sailing_weather.fog == Opening.SailingWeather.FOG_ACTIVE
	var active := voyage_model != null and voyage_model.sailing_weather.storm and not voyage_model.sailing_weather.storm_pending
	var brown := active or hold_storm_chart
	if _terrain.fog_active != fog or _terrain.storm_active != brown:
		_terrain.fog_active = fog
		_terrain.storm_active = brown
		queue_redraw()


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


func merchant_contacts() -> Array[Dictionary]:
	return commerce_traffic.movements(voyage_model,_anchor_seconds/HALF_HOUR_SECONDS)


func merchant_pins(chart:Rect2) -> Array[Dictionary]:
	var visible_fleets:Array[Dictionary]=[]
	for fleet in merchant_contacts():
		var pin:=_project(fleet.position,chart)
		if chart.has_point(pin):visible_fleets.append(fleet.merged({"pin":pin}))
	return visible_fleets


func watch_contacts() -> Array[Dictionary]:
	var visible: Array[Dictionary] = []
	if not regular_fleets_enabled or regular_fleets == null or voyage_model == null:
		return visible
	sync_fleet_navigation()
	var reach := voyage_model.sea_lookout_reach()
	for contact: Dictionary in regular_fleets.nearby(_ship, regular_fleet_day, float(reach) * sqrt(2.0) + 2.0, true):
		if Opening.SeaObservation.on_watch(_ship, contact.position, reach):
			visible.append(contact)
	for fleet in merchant_contacts():
		if Opening.SeaObservation.on_watch(_ship,fleet.position,reach):visible.append(fleet)
	return visible


func watch_land() -> PackedStringArray:
	var names := PackedStringArray()
	if voyage_model == null or discoveries == null:
		return names
	var reach := voyage_model.sea_lookout_reach()
	for id: int in Opening.REGIONAL_PIERS:
		var site: Dictionary = PORTS.data[id]
		if not discoveries.site_locked(site) and (site.known or discoveries.port_seen(id)) and Opening.SeaObservation.on_watch(_ship, Vector2(site.x, site.y), reach):
			names.append(_port_name(site))
	return names


func _draw() -> void:
	var chart := _map_rect()
	if chart.size.x < 1:
		return
	if not _painting.enabled:draw_rect(Rect2(Vector2.ZERO, size), Color("#213e48"))
	var visible := _visible_chart()
	sync_weather_chart()
	_terrain.sync_landmarks(discoveries)
	if _painting.enabled:_painting.survey(_terrain,voyage_model,chart,visible)
	else:_draw_terrain(visible, chart)
	var cell_size := chart.size / visible.size
	var font := ThemeDB.fallback_font
	for port: Dictionary in PORTS.data:
		if md_interface or not _port_label_visible(port): continue
		var raw_pin := _project_chart_position(Vector2(port.x, port.y), chart, visible)
		var pin := _port_pin(raw_pin, chart, cell_size.x)
		if not chart.has_point(pin): continue
		if pin != raw_pin:
			var direction := signf(raw_pin.x - pin.x)
			var center := pin + Vector2(cell_size.x, 4)
			var bearing := PackedVector2Array([center + Vector2(-5 * direction, -5),
				center + Vector2(5 * direction, 0), center + Vector2(-5 * direction, 5)])
			draw_polyline(bearing, INK, 5.0, true)
			draw_polyline(bearing, PAPER, 2.0, true)
		var label := _port_name(port)
		var label_pos := _port_label_rect(label, pin, cell_size.x).position + Vector2(0, font.get_ascent(PORT_LABEL_SIZE))
		draw_string_outline(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, PORT_LABEL_SIZE, 4, INK)
		draw_string(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, PORT_LABEL_SIZE, PAPER)
	var mission_position := defense_target()
	var labelled := false
	if _painting.enabled:
		if mission_position.is_finite() or defense_wave >= 0:
			labelled = _story_ships.paint(self, chart, cell_size, mission_position)
	else:
		if defense_wave >= 0 and mission_fleet_id < 0:
			for escort: Vector2 in defense_positions():
				if escort.is_equal_approx(mission_position): continue
				var marker := _project(escort, chart)
				if chart.has_point(marker):
					draw_texture_rect_region(SHIP_SPRITES, _ship_draw_rect(marker, cell_size), Rect2(96, 0, 16, 16))
		if mission_fleet_id == 60:
			var drawn := {mission_position:true}
			for squadron: Vector2 in amazon_positions():
				if drawn.has(squadron): continue
				drawn[squadron] = true
				var marker := _project(squadron, chart)
				if chart.has_point(marker):
					draw_texture_rect_region(SHIP_SPRITES, _ship_draw_rect(marker, cell_size), Rect2(96, 0, 16, 16))
		if _is_water(mission_position):
			var fleet_pos := _project(mission_position, chart)
			if chart.has_point(fleet_pos):
				draw_texture_rect_region(SHIP_SPRITES, _ship_draw_rect(fleet_pos, cell_size), Rect2(96, 0, 16, 16))
				draw_string_outline(font, fleet_pos, fleet_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 4, INK)
				draw_string(font, fleet_pos, fleet_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, PAPER)
	if regular_fleets_enabled and regular_fleets != null:
		sync_fleet_navigation()
		var reach := voyage_model.sea_lookout_reach() if voyage_model != null else -1
		var tick := voyage_model.seville_tick if voyage_model != null else 0
		var sail_frame := floori((tick + _anchor_seconds / HALF_HOUR_SECONDS) / 4.0) % 2
		var search_radius := visible.size.length()*0.5 + _longitude_delta(visible.get_center(),_ship).length()
		for contact: Dictionary in regular_fleets.nearby(_ship, regular_fleet_day, search_radius, true):
			var anchor: Vector2 = contact.position
			var position := _terrain.fit_water_position(anchor, anchor.floor())
			if not position.is_finite():
				continue
			var fleet_pos := _project(position, chart)
			if chart.has_point(fleet_pos):
				if _painting.enabled:_painting.ship(_HDShips.known(regular_fleets,contact),fleet_pos,cell_size,contact.heading)
				else:draw_texture_rect_region(SHIP_SPRITES, _ship_draw_rect(fleet_pos, cell_size),
					_ship_sprite(contact.heading, sail_frame))
				if not md_interface and Opening.SeaObservation.on_watch(_ship, contact.position, reach):
					draw_string_outline(font, fleet_pos, contact.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 4, INK)
					draw_string(font, fleet_pos, contact.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, PAPER)
	for fleet in merchant_pins(chart):
		var pin:Vector2=fleet.pin
		var frame:=floori(_sail_phase)%2
		var pennant:=Color("#4ec6b1") if fleet.get("own",false) else Color("#edb953")
		if _painting.enabled:
			_painting.ship(_HDShips.merchant(fleet,voyage_model),pin,cell_size,fleet.heading,false,pennant,not fleet.get("rescue",false))
		else:
			draw_texture_rect_region(SHIP_SPRITES,_ship_draw_rect(pin,cell_size),_ship_sprite(fleet.heading,frame))
			draw_rect(Rect2(pin-Vector2(3,cell_size.y+5),Vector2(7,4)),INK)
			draw_rect(Rect2(pin-Vector2(2,cell_size.y+4),Vector2(5,2)),pennant)
		if not md_interface and Opening.SeaObservation.on_watch(_ship,fleet.position,voyage_model.sea_lookout_reach()):
			var anchor:=pin+Vector2(9,-cell_size.y)
			var badge:=CompanyCrests.painting(CompanyCrests.at_sea(fleet))
			if badge!=null:
				var icon_size:=badge.get_size()*minf(18.0/badge.get_height(),21.0/badge.get_width())
				draw_texture_rect(badge,Rect2((anchor-Vector2(0,5)-Vector2(0,icon_size.y*0.5)).round(),icon_size.round()),false)
				anchor.x+=icon_size.x+3
			draw_string_outline(font,anchor,fleet.name,HORIZONTAL_ALIGNMENT_LEFT,-1,14,4,INK)
			draw_string(font,anchor,fleet.name,HORIZONTAL_ALIGNMENT_LEFT,-1,14,PAPER)
	var ship_pin := _project_chart_position(_camera_anchor(), chart, visible)
	var hd_course:=Vector2.ZERO
	var visual_pin:Vector2=ship_pin+cell_size*_painting.flagship_offset if _painting.enabled else ship_pin
	if voyage_model!=null and (voyage_model.notes.target>=0 or voyage_model.notes.destination_site>=0):
		var goal:Dictionary=voyage_model.notes.destination(voyage_model)
		var delta:Vector2=voyage_model.notes.position(goal)-_ship
		delta.x=wrapf(delta.x,-1080,1080)
		if delta.length()>2:
			var d:=delta.normalized()
			if _painting.enabled:
				hd_course=d
			else:
				var tip:=visual_pin+cell_size+d*29.0
				var side:=d.orthogonal()*5.0
				var arrow:=PackedVector2Array([tip,tip-d*13+side,tip-d*9,tip-d*13-side])
				draw_colored_polygon(arrow,Color("#ffe29b"))
				arrow.append(tip)
				draw_polyline(arrow,Color("#602817"),1.4)
	if _sailing_to_point:
		var next: Vector2 = _destination if _route.is_empty() else _route.back()
		draw_dashed_line(visual_pin + cell_size, _project(next, chart) + cell_size, Color("#eedfb0"), 1.2, 6, true)
		draw_arc(_project(_destination, chart) + cell_size, 4, 0, TAU, 16, PAPER, 1.3, true)
	if _painting.enabled:
		var model:String=voyage_model._fleet_class if voyage_model!=null else "caravela_latina"
		_painting.ship(model,ship_pin,cell_size,_heading,true)
		if not hd_course.is_zero_approx():
			_HDGuide.paint(self,chart,cell_size,_painting.ship_center(ship_pin,cell_size,true),model,hd_course,md_interface)
		if labelled:_story_ships.label(self, chart, cell_size, visual_pin)
	else:
		draw_texture_rect_region(_flagship_sheet(), _ship_draw_rect(ship_pin, cell_size), _ship_sprite(_heading, int(_sail_phase)))


func _flagship_sheet() -> Texture2D:
	if voyage_model==null: return SHIP_SPRITES
	return RegionalHelm.for_model(voyage_model._fleet_class,SHIP_SPRITES)


func _ship_sprite(heading: Vector2, frame: int) -> Rect2:
	var direction_index := posmod(roundi(atan2(heading.x, -heading.y) / (PI / 4.0)), 8)
	return Rect2(16 * direction_index, 16 * frame, 16, 16)
