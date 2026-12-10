extends Control
class_name RPGStage

signal entry_arrived
signal beat_reached(beat_id: String)

enum Mode { FACILITY, STORY }

const SpriteBank := preload("res://rpg_stage/actor_sprite_bank.gd")
const Choreography := preload("res://rpg_stage/opening_choreography.gd")
const WALK_CELLS_PER_SECOND := 3.5

class Actor:
	var sprite: Sprite2D
	var sprite_id: String
	var cell: Vector2
	var facing: String
	var foot_offset := Vector2.ZERO
	var walk_time := 0.0

class Walk:
	var path: Array[Vector2] = []
	var index := 0
	var speed := WALK_CELLS_PER_SECOND

@export var mode: Mode = Mode.FACILITY

var current_beat: String:
	get:
		return _beat_id

var _room: Dictionary = {}
var _tile_size := 16.0
var _grid_origin := Vector2.ZERO
var _room_layer := Node2D.new()
var _backdrop := Sprite2D.new()
var _actor_layer := Node2D.new()
var _actors: Dictionary[String, Actor] = {}
var _walks: Dictionary[String, Walk] = {}
var _steps: Array = []
var _step_index := 0
var _wait_left := 0.0
var _beat_id := ""
var _awaiting_beat := false
var _entry_pending := false
var _skipped_inputs: Dictionary = {}


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_room_layer.name = "Room"
	add_child(_room_layer)
	_backdrop.name = "Backdrop"
	_backdrop.centered = false
	_room_layer.add_child(_backdrop)
	_actor_layer.name = "Actors"
	_room_layer.add_child(_actor_layer)
	resized.connect(_layout_room)


func load_room(room_id: String) -> bool:
	var room := Choreography.room_definition(room_id)
	if room.is_empty():
		return false
	var texture := SpriteBank.load_texture(str(room["texture"]))
	if texture == null:
		return false
	_clear_steps()
	for actor_id: String in _actors.keys():
		remove_actor(actor_id)
	_room = room
	_tile_size = float(room["tile_size"])
	_grid_origin = _point(room["grid_origin_px"])
	_backdrop.texture = texture
	_layout_room()
	return true


func spawn_actor(actor_id: String, sprite_id: String, cell: Vector2, facing: String = "down") -> void:
	if actor_id.is_empty() or not cell.is_finite():
		return
	remove_actor(actor_id)
	var actor := Actor.new()
	actor.sprite = Sprite2D.new()
	actor.sprite.centered = false
	actor.sprite_id = sprite_id
	actor.cell = cell
	actor.facing = facing if facing in SpriteBank.DIRECTIONS else "down"
	_actors[actor_id] = actor
	_actor_layer.add_child(actor.sprite)
	_update_actor(actor)
	_sort_actors()


func remove_actor(actor_id: String) -> void:
	if not _actors.has(actor_id):
		return
	var actor := _actors[actor_id]
	_walks.erase(actor_id)
	_actors.erase(actor_id)
	_actor_layer.remove_child(actor.sprite)
	actor.sprite.queue_free()


func set_actor_facing(actor_id: String, dir: String) -> void:
	if not _actors.has(actor_id) or not dir in SpriteBank.DIRECTIONS:
		return
	var actor := _actors[actor_id]
	actor.facing = dir
	_update_actor(actor)


func move_actor_cell(actor_id: String, cell: Vector2) -> void:
	_start_walk({"actor": actor_id, "path": [cell]})


func has_actor(actor_id: String) -> bool:
	return _actors.has(actor_id)


func actor_cell(actor_id: String) -> Vector2:
	return _actors[actor_id].cell if _actors.has(actor_id) else Vector2.INF


func actor_facing(actor_id: String) -> String:
	return _actors[actor_id].facing if _actors.has(actor_id) else ""


func is_walking() -> bool:
	return not _walks.is_empty()


## Extra NPCs can add or replace a named spot using the same fields as md_rooms.json.
func play_facility_entry(room_id: String, captain_id: String, extra_npcs: Array = []) -> void:
	if not load_room(room_id):
		return
	mode = Mode.FACILITY
	var cast := {}
	var spots := Choreography.room_npcs(room_id)
	spots.append_array(extra_npcs)
	for spot: Variant in spots:
		if spot is Dictionary and spot.has("id") and spot.has("sprite_id") and spot.has("cell"):
			cast[str(spot["id"])] = spot
	var steps: Array = []
	for spot: Dictionary in cast.values():
		steps.append(Choreography.npc_place_step(spot))
	steps.append({"op": "place", "actor": "captain", "sprite": captain_id,
		"cell": _room["door_cell"], "face": "up"})
	steps.append({"op": "walk", "actor": "captain",
		"path": _room.get("interaction_walk_path", _room["entry_walk_path"])})
	steps.append({"op": "face", "actor": "captain", "face": _room["interact_face"]})
	_start_steps(steps, true)


## Walk speed is in room cells per second. A beat waits for explicit resumption.
func play_steps(steps: Array) -> void:
	_start_steps(steps, false)


func resume_beat() -> void:
	if not _awaiting_beat:
		return
	_awaiting_beat = false
	_beat_id = ""
	_advance_steps()


func skip_active_walk() -> void:
	if _walks.is_empty():
		return
	for actor_id: String in _walks:
		var actor := _actors[actor_id]
		var walk := _walks[actor_id]
		var final_cell: Vector2 = walk.path.back()
		var previous := actor.cell if walk.index == walk.path.size() - 1 else walk.path[-2]
		_face_motion(actor, final_cell - previous)
		actor.cell = final_cell
		actor.walk_time = 0.0
		_update_actor(actor)
	_walks.clear()
	_sort_actors()
	_advance_steps()


func _start_steps(steps: Array, facility_entry: bool) -> void:
	_clear_steps()
	_steps = steps.duplicate(true)
	_entry_pending = facility_entry
	_advance_steps()


func _clear_steps() -> void:
	for actor_id: String in _walks:
		var actor := _actors[actor_id]
		actor.walk_time = 0.0
		_update_actor(actor)
	_walks.clear()
	_steps.clear()
	_step_index = 0
	_wait_left = 0.0
	_awaiting_beat = false
	_beat_id = ""
	_entry_pending = false


func _advance_steps() -> void:
	if _awaiting_beat or _wait_left > 0.0 or is_walking():
		return
	while _step_index < _steps.size():
		var value: Variant = _steps[_step_index]
		_step_index += 1
		if not value is Dictionary:
			continue
		var step: Dictionary = value
		var actor_id := str(step.get("actor", ""))
		match str(step.get("op", "")):
			"place":
				_place_step(step, actor_id)
			"face":
				set_actor_facing(actor_id, str(step.get("face", "down")))
			"remove":
				remove_actor(actor_id)
			"walk":
				_start_walk(step)
			"parallel":
				for walk: Variant in step.get("walks", []):
					if walk is Dictionary:
						_start_walk(walk)
			"wait":
				_wait_left = maxf(0.0, float(step.get("sec", 0.0)))
			"beat":
				_beat_id = str(step.get("id", ""))
				_awaiting_beat = true
				beat_reached.emit(_beat_id)
				return
		if is_walking() or _wait_left > 0.0:
			return
	_steps.clear()
	_step_index = 0
	if _entry_pending:
		_entry_pending = false
		entry_arrived.emit()


func _place_step(step: Dictionary, actor_id: String) -> void:
	var cell := _point(step.get("cell"))
	if actor_id.is_empty() or not cell.is_finite():
		return
	spawn_actor(actor_id, str(step.get("sprite", "")), cell, str(step.get("face", "down")))
	if step.has("sprite_top_left_px"):
		var actor := _actors[actor_id]
		var texture := actor.sprite.texture
		if texture != null:
			var top_left := _point(step["sprite_top_left_px"])
			if top_left.is_finite():
				actor.foot_offset = top_left - actor.sprite.offset - _foot_at(cell)
				_update_actor(actor)
				_sort_actors()


func _start_walk(step: Dictionary) -> void:
	var actor_id := str(step.get("actor", ""))
	var points: Variant = step.get("path", [])
	if not _actors.has(actor_id) or not points is Array:
		return
	var walk := Walk.new()
	var previous := _actors[actor_id].cell
	for value: Variant in points:
		var cell := _point(value)
		if cell.is_finite() and not cell.is_equal_approx(previous):
			walk.path.append(cell)
			previous = cell
	if walk.path.is_empty():
		return
	var speed := float(step.get("speed", WALK_CELLS_PER_SECOND))
	if is_finite(speed) and speed > 0.0:
		walk.speed = speed
	_walks[actor_id] = walk
	var actor := _actors[actor_id]
	actor.walk_time = 0.0
	_face_motion(actor, walk.path[0] - actor.cell)
	_update_actor(actor)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not _walks.is_empty():
		for actor_id: String in _walks.keys():
			var walk := _walks[actor_id]
			var actor := _actors[actor_id]
			if _advance_walk(actor, walk, delta):
				_walks.erase(actor_id)
			_update_actor(actor)
		_sort_actors()
		if is_walking():
			return
	elif _wait_left > 0.0:
		_wait_left = maxf(0.0, _wait_left - delta)
		if _wait_left > 0.0:
			return
	elif _steps.is_empty() or _awaiting_beat:
		return
	_advance_steps()


func _advance_walk(actor: Actor, walk: Walk, delta: float) -> bool:
	var distance := walk.speed * delta
	while walk.index < walk.path.size() and distance > 0.0:
		var target := walk.path[walk.index]
		_face_motion(actor, target - actor.cell)
		var leg := actor.cell.distance_to(target)
		actor.cell = actor.cell.move_toward(target, distance)
		if leg > distance:
			break
		distance -= leg
		walk.index += 1
	var arrived := walk.index == walk.path.size()
	actor.walk_time = 0.0 if arrived else actor.walk_time + delta
	return arrived


func _face_motion(actor: Actor, motion: Vector2) -> void:
	if absf(motion.x) > absf(motion.y):
		actor.facing = "right" if motion.x > 0.0 else "left"
	elif not is_zero_approx(motion.y):
		actor.facing = "down" if motion.y > 0.0 else "up"


func _update_actor(actor: Actor) -> void:
	var frame := -1
	if actor.walk_time > 0.0:
		frame = floori(actor.walk_time * SpriteBank.get_fps(actor.sprite_id))
	var pose := SpriteBank.get_frame(actor.sprite_id, actor.facing, frame)
	actor.sprite.texture = pose
	if pose != null:
		actor.sprite.offset = Vector2(-pose.get_width() * 0.5, -pose.get_height())
	actor.sprite.position = _foot_at(actor.cell) + actor.foot_offset


func _foot_at(cell: Vector2) -> Vector2:
	# The player SAT anchor is half a tile above the logical cell.
	return _grid_origin + (cell + Vector2(0.5, 0.5)) * _tile_size


func _sort_actors() -> void:
	var ordered := _actor_layer.get_children()
	ordered.sort_custom(func(a: Sprite2D, b: Sprite2D) -> bool:
		if a.position.y == b.position.y:
			return a.get_index() < b.get_index()
		return a.position.y < b.position.y
	)
	for index in ordered.size():
		if ordered[index].get_index() != index:
			_actor_layer.move_child(ordered[index], index)


func _layout_room() -> void:
	if _backdrop.texture == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var art_size := _backdrop.texture.get_size()
	var zoom := maxf(1.0, minf((size.x - 8.0) / art_size.x, (size.y - 8.0) / art_size.y))
	_room_layer.scale = Vector2.ONE * zoom
	_room_layer.position = ((size - art_size * zoom) * 0.5).round()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			if (is_walking() and _contains(event.position)) or _skipped_inputs.keys().any(
					func(key: String) -> bool: return key.begins_with("touch")):
				get_viewport().set_input_as_handled()
			return
		_skip_from_input(event, "mouse", _contains(event.position))
	elif event is InputEventScreenTouch and event.device != InputEvent.DEVICE_ID_EMULATION:
		_skip_from_input(event, "touch%d" % event.index, _contains(event.position))
	elif event is InputEventKey and (event.is_action("ui_accept") or event.keycode == KEY_E):
		_skip_from_input(event, "key%d" % event.keycode, true)
	elif event is InputEventJoypadButton and event.is_action("ui_accept"):
		_skip_from_input(event, "pad%d" % event.device, true)


func _skip_from_input(event: InputEvent, source: String, inside: bool) -> void:
	if _skipped_inputs.has(source):
		if not event.is_pressed():
			_skipped_inputs.erase(source)
		get_viewport().set_input_as_handled()
	elif is_walking() and inside and event.is_pressed() and not event.is_echo():
		_skipped_inputs[source] = true
		get_viewport().set_input_as_handled()
		skip_active_walk()


func _contains(point: Vector2) -> bool:
	var local := get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, size).has_point(local)


static func _point(value: Variant) -> Vector2:
	if value is Vector2 or value is Vector2i:
		return Vector2(value)
	if value is Array and value.size() == 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.INF
