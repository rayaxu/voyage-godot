extends Control
class_name RPGStage

signal entry_arrived
signal beat_reached(beat_id: String)
signal motion_started
signal motion_finished
signal npc_interacted(npc_id: String, npc_info: Dictionary)
signal door_exited

enum Mode { FACILITY, STORY }

const SpriteBank := preload("res://rpg_stage/actor_sprite_bank.gd")
const PortPeople := preload("res://port_people.gd")
const Choreography := preload("res://rpg_stage/opening_choreography.gd")
const Navigation := preload("res://rpg_stage/room_navigation.gd")
const WalkInput := preload("res://rpg_stage/stage_walk_input.gd")
const MDReplay := preload("res://rpg_stage/md_replay.gd")
const Music := preload("res://voyage_music.gd")
const WALK_CELLS_PER_SECOND := 3.5
var controller_walk := false
const NTSC_VBLANK_HZ := 59.9227434
const WALK_POSE_VBLANKS := 4
const DOOR_FADE_SECONDS := 0.18
const PLAYER := "captain"

class Actor:
	var sprite: Sprite2D
	var sprite_id: String
	var cell: Vector2
	var facing: String
	var anchored := false
	var foot_offset := Vector2.ZERO
	var walk_time := 0.0
	var npc_info: Dictionary = {}
	var pose_frame: int = -1

class Walk:
	var path: Array[Vector2] = []
	var index := 0
	var speed := WALK_CELLS_PER_SECOND
	var exit_fade := -1.0

class Fade:
	var duration: float
	var elapsed := 0.0
	var entering: bool

@export var mode: Mode = Mode.FACILITY
var skip_on_screen := false

var current_beat: String:
	get:
		return _beat_id

var _room: Dictionary = {}
var _tile_size := 16.0
var _grid_origin := Vector2.ZERO
var _manor_floor := false
var _room_layer := Node2D.new()
var _backdrop := Sprite2D.new()
var _actor_layer := Node2D.new()
var _actors: Dictionary[String, Actor] = {}
var _walks: Dictionary[String, Walk] = {}
var _fades: Dictionary[String, Fade] = {}
var _replay: MDReplay
var _replay_frame := 0.0
var _replay_end := 0
var _steps: Array = []
var _step_index := 0
var _sequence_id := 0
var _wait_left := 0.0
var _beat_id := ""
var _awaiting_beat := false
var _beat_announced := false
var _motion_busy := false
var _entry_pending := false
var _skipped_inputs: Dictionary = {}
var _navigation := Navigation.new()
var _walk_input := WalkInput.new()
var _free_walk_enabled := false
var _player_id := PLAYER
var _guild_quick_entry := false
var _free_route: Walk
var _tap_npc := ""
var _tap_exit := false
var _steer_contact := false
var _last_steer := Vector2i.ZERO


const MDGrid = preload("res://md_pixel_display.gd")
func _ready() -> void:
	MDGrid.register(self, _refresh_pixels)
	_layout_room()

func _md_raster() -> Vector3:
	if _backdrop.texture == null or not _room_layer.is_visible_in_tree(): return Vector3.ZERO
	return MDGrid.raster(_room_layer, 1.0, Vector2.ZERO, 30.0)

func _refresh_pixels() -> void:
	_layout_room()
	for actor: Actor in _actors.values(): _update_actor(actor)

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
	_walk_input.name = "WalkInput"
	add_child(_walk_input)
	_walk_input.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_walk_input.tapped.connect(_tap_walk)
	_walk_input.steering_started.connect(_begin_steering)
	visibility_changed.connect(_reset_hidden_input)
	resized.connect(_layout_room)


func load_room(room_id: String) -> bool:
	return _load_room(room_id, true)


func _load_room(room_id: String, reset_steps: bool) -> bool:
	var room := Choreography.room_definition(room_id)
	if room.is_empty():
		return false
	if not reset_steps and room == _room:
		return true
	var texture := SpriteBank.load_texture(str(room["texture"]))
	if texture == null:
		return false
	if room_id == "temple":
		texture = PortPeople.temple_backdrop(texture)
	_set_room(room, texture, reset_steps)
	return true


func _set_room(room: Dictionary, texture: Texture2D, reset_steps := true) -> void:
	if reset_steps:
		_clear_steps()
	set_free_walk_enabled(false)
	_player_id = PLAYER
	_guild_quick_entry = false
	for actor_id: String in _actors.keys():
		remove_actor(actor_id)
	_room = room
	_tile_size = float(room["tile_size"])
	_grid_origin = _point(room["grid_origin_px"])
	_manor_floor = room.get("texture") == "res://art/rooms/manor.png"
	_navigation.load_rows(room.get("walkable_bounds", {}).get("rows", []))
	_backdrop.texture = texture
	_layout_room()
	if reset_steps:
		_set_motion_busy(false)


func spawn_actor(actor_id: String, sprite_id: String, cell: Vector2, facing := "down", anchored := false) -> void:
	if actor_id.is_empty() or not cell.is_finite():
		return
	remove_actor(actor_id)
	var actor := Actor.new()
	actor.sprite = Sprite2D.new()
	actor.sprite.centered = false
	actor.sprite_id = sprite_id
	actor.anchored = anchored
	actor.cell = _navigation.clamp_to_floor(cell) if _manor_floor and not anchored else cell
	actor.facing = facing if facing in SpriteBank.DIRECTIONS else "down"
	_actors[actor_id] = actor
	_actor_layer.add_child(actor.sprite)
	_update_actor(actor)
	_sort_actors()


func remove_actor(actor_id: String) -> void:
	if not _actors.has(actor_id):
		return
	if actor_id == _player_id:
		_cancel_free_input()
	var actor := _actors[actor_id]
	_walks.erase(actor_id)
	_fades.erase(actor_id)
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
	if actor_id == _player_id:
		_cancel_free_input()
	if _start_walk({"actor": actor_id, "path": [cell]}) != null and not _awaiting_beat:
		_set_motion_busy(true)


func has_actor(actor_id: String) -> bool:
	return _actors.has(actor_id)


func actor_cell(actor_id: String) -> Vector2:
	return _actors[actor_id].cell if _actors.has(actor_id) else Vector2.INF


func actor_facing(actor_id: String) -> String:
	return _actors[actor_id].facing if _actors.has(actor_id) else ""


func is_walking() -> bool:
	return not _walks.is_empty() or _free_route != null \
		or (_can_free_walk() and _actors[_player_id].walk_time > 0.0)


## Scripted movement, timed poses and fades share one busy window between beats.
func is_motion_busy() -> bool:
	return _motion_busy


func set_free_walk_enabled(enabled: bool) -> void:
	_free_walk_enabled = enabled
	if not enabled:
		_cancel_free_input()
	elif _entry_pending and mode == Mode.FACILITY:
		_clear_steps()
		if _actors.has(_player_id):
			var actor := _actors[_player_id]
			actor.cell = actor.cell.round()
			_update_actor(actor)
			_sort_actors()
		_set_motion_busy(false)


## Extra NPCs can add or replace a named spot using the same fields as md_rooms.json.
func play_facility_entry(room_id: String, captain_id: String, extra_npcs: Array = [], quick_guild := true, enter_on_foot := false, resume_cell: Array = [], port_id := "lisbon") -> void:
	if not load_room(room_id):
		return
	mode = Mode.FACILITY
	var cast := {}
	var spots := Choreography.room_npcs(room_id, port_id)
	spots.append_array(extra_npcs)
	for spot: Variant in spots:
		if spot is Dictionary and spot.has("id") and spot.has("sprite_id") and spot.has("cell"):
			cast[str(spot["id"])] = spot
	var steps: Array = []
	for spot: Dictionary in cast.values():
		var place := Choreography.npc_place_step(spot)
		place["npc_info"] = spot
		steps.append(place)
	var entry := Choreography.room_entry_steps(_room, PLAYER, captain_id, _room["interact_face"])
	_guild_quick_entry = quick_guild and room_id == "guild" and _room.has("interaction_walk_path")
	_free_walk_enabled = true
	if _guild_quick_entry or enter_on_foot:
		if resume_cell.size() == 2: entry[0].cell = resume_cell
		steps.append(entry[0])
	else:
		entry[1].path = _room.get("interaction_walk_path", entry[1].path)
		steps.append_array(entry)
	_start_steps(steps, not _guild_quick_entry)


## Walk speed is in room cells per second. A beat waits for explicit resumption.
func play_steps(steps: Array) -> void:
	_start_steps(steps, false)


func resume_beat() -> void:
	if not _awaiting_beat or not _beat_announced:
		return
	_awaiting_beat = false
	_beat_announced = false
	_beat_id = ""
	if _has_timed_motion():
		_set_motion_busy(true)
	else:
		_advance_steps()


func skip_active_walk() -> void:
	if not _motion_busy and not _has_timed_motion():
		_try_guild_shortcut(true)
		return
	_finish_timed_motion()
	_advance_steps(true)


func _start_steps(steps: Array, facility_entry: bool) -> void:
	_clear_steps()
	_cancel_free_input()
	for step: Variant in steps.duplicate(true):
		if step is Dictionary and step.get("op") == "look_around":
			for direction: String in step.get("dirs", []):
				_steps.append({"op": "face", "actor": step.get("actor", ""), "face": direction})
				_steps.append({"op": "wait", "sec": step.get("hold", 0.35)})
		else:
			_steps.append(step)
	_entry_pending = facility_entry
	_advance_steps()


func _clear_steps() -> void:
	_replay = null
	for actor_id: String in _walks:
		var actor := _actors[actor_id]
		actor.walk_time = 0.0
		_update_actor(actor)
	_walks.clear()
	for actor_id: String in _fades:
		_actors[actor_id].sprite.modulate.a = 1.0
	_fades.clear()
	_steps.clear()
	_step_index = 0
	_sequence_id += 1
	_wait_left = 0.0
	_awaiting_beat = false
	_beat_announced = false
	_beat_id = ""
	_entry_pending = false


func _advance_steps(skip_motion := false) -> void:
	if _awaiting_beat or _has_timed_motion():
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
			"enter_door":
				_enter_door(step, actor_id)
			"exit_door":
				_exit_door(step, actor_id)
			"parallel":
				for walk: Variant in step.get("walks", []):
					if walk is Dictionary:
						_start_walk(walk)
			"room":
				_load_room(str(step.room_id), false)
			"replay":
				_start_replay(step)
			"scene_bgm":
				if is_inside_tree():
					get_tree().call_group(Music.GROUP, "play_scene_bgm", str(step.track))
			"wait":
				_wait_left = _seconds(step.get("sec", 0.0))
			"beat":
				_reach_beat(str(step.get("id", "")))
				return
		if _has_timed_motion():
			if skip_motion:
				_finish_timed_motion()
			else:
				_set_motion_busy(true)
				return
	_steps.clear()
	_step_index = 0
	var arrived := _entry_pending
	_entry_pending = false
	var sequence := _sequence_id
	_set_motion_busy(false)
	if arrived and sequence == _sequence_id:
		entry_arrived.emit()


func _reach_beat(id: String) -> void:
	var sequence := _sequence_id
	_beat_id = id
	_awaiting_beat = true
	_beat_announced = false
	_set_motion_busy(false)
	if sequence == _sequence_id:
		_beat_announced = true
		beat_reached.emit(id)


func _set_motion_busy(busy: bool) -> void:
	if _motion_busy == busy:
		return
	_motion_busy = busy
	if busy:
		motion_started.emit()
	else:
		motion_finished.emit()


func _has_timed_motion() -> bool:
	return _replay != null or _wait_left > 0.0 or not _walks.is_empty() or not _fades.is_empty()


func _finish_timed_motion() -> void:
	_tick_replay(INF)
	_tick_walks(INF)
	_tick_fades(INF)
	_wait_left = 0.0


func _start_replay(step: Dictionary) -> void:
	var clip: MDReplay = step.clip
	var previous_room := _room
	if not _load_room(str(clip.source.room_id), false):
		return
	_replay = clip
	_replay_frame = float(step.first)
	_replay_end = int(step.last)
	_tick_replay(0.0)
	var captain := str(clip.source.captain)
	if _room != previous_room and _actors.has(captain):
		# The hall's waiting cast is visible while the captain enters at the threshold.
		_start_fade(captain, DOOR_FADE_SECONDS, true)


func _tick_replay(delta: float) -> void:
	if _replay == null:
		return
	_replay_frame = minf(_replay_frame + delta * _replay.fps, _replay_end)
	var poses := _replay.poses_at(floori(_replay_frame))
	var captain := str(_replay.source.captain)
	var offset := _replay.room_offset(_room)
	for id: String in _actors:
		if not poses.has(id):
			_actors[id].sprite.hide()
	for id: String in poses:
		var pose: Dictionary = poses[id]
		var cell: Vector2 = (pose.pixel + offset) / _tile_size
		var entering := not _actors.has(id) or not _actors[id].sprite.visible
		# León's recorded anchor sits on the throne tile, which still blocks walking.
		var anchored := _manor_floor and id == "leon"
		if not _actors.has(id) or _actors[id].sprite_id != pose.sprite:
			spawn_actor(id, pose.sprite, cell, pose.face, anchored)
		var actor := _actors[id]
		actor.sprite.show()
		actor.cell = _navigation.clamp_to_floor(cell) if _manor_floor and not anchored else cell
		actor.facing = pose.face
		actor.foot_offset = Vector2.ZERO if id == captain else Vector2(0.0, _tile_size * 0.5)
		_apply_actor_pose(actor, pose.animation)
		if entering and _manor_floor and id == "rocco" and cell == _point(_room["door_cell"]):
			_start_fade(id, DOOR_FADE_SECONDS, true)
	_sort_actors()
	if _replay_frame >= _replay_end:
		_replay = null


func _place_step(step: Dictionary, actor_id: String) -> void:
	var cell := _point(step.get("cell"))
	if actor_id.is_empty() or not cell.is_finite():
		return
	spawn_actor(actor_id, str(step.get("sprite", "")), cell, str(step.get("face", "down")), step.get("anchored", false))
	if step.get("player", false):
		_player_id = actor_id
	var actor := _actors[actor_id]
	actor.npc_info = step.get("npc_info", {})
	if step.has("sprite_top_left_px"):
		var texture := actor.sprite.texture
		if texture != null:
			var top_left := _point(step["sprite_top_left_px"])
			if top_left.is_finite():
				actor.foot_offset = top_left - actor.sprite.offset - _foot_at(cell)
				_update_actor(actor)
				_sort_actors()


func _start_walk(step: Dictionary) -> Walk:
	var actor_id := str(step.get("actor", ""))
	var points: Variant = step.get("path", [])
	if not _actors.has(actor_id) or not points is Array:
		return null
	var walk := Walk.new()
	var previous := _actors[actor_id].cell
	for value: Variant in points:
		var cell := _point(value)
		if not cell.is_finite():
			continue
		if _manor_floor:
			cell = _navigation.clamp_to_floor(cell)
			var start := Vector2i(previous.round())
			var finish := Vector2i(cell.round())
			if start != finish:
				var route := _navigation.path_to(finish, _navigation.search(start, {}))
				if route.is_empty():
					continue
				if previous != Vector2(start):
					walk.path.append(Vector2(start))
				walk.path.append_array(route)
				previous = Vector2(finish)
		if not cell.is_equal_approx(previous):
			walk.path.append(cell)
			previous = cell
	if walk.path.is_empty():
		return null
	var speed := float(step.get("speed", WALK_CELLS_PER_SECOND))
	if is_finite(speed) and speed > 0.0:
		walk.speed = speed
	_walks[actor_id] = walk
	var actor := _actors[actor_id]
	actor.walk_time = 0.0
	_face_motion(actor, walk.path[0] - actor.cell)
	_update_actor(actor)
	return walk


## Door steps take an optional path, speed and fade duration (seconds).
func _enter_door(step: Dictionary, actor_id: String) -> void:
	var door := _point(step.get("door_cell", _room.get("door_cell")))
	if actor_id.is_empty() or not door.is_finite():
		return
	var existing: Actor = _actors.get(actor_id)
	var sprite_id := str(step.get("sprite", existing.sprite_id if existing != null else ""))
	if existing == null or sprite_id != existing.sprite_id:
		spawn_actor(actor_id, sprite_id, door, "up")
	var actor := _actors[actor_id]
	actor.cell = _navigation.clamp_to_floor(door) if _manor_floor else door
	actor.walk_time = 0.0
	set_actor_facing(actor_id, str(step.get("face", "up")))
	_start_fade(actor_id, _seconds(step.get("fade", DOOR_FADE_SECONDS)), true)
	_start_walk({"actor": actor_id, "path": step.get("path", _room.get("entry_walk_path", [])),
		"speed": step.get("speed", WALK_CELLS_PER_SECOND)})
	_sort_actors()


func _exit_door(step: Dictionary, actor_id: String) -> void:
	var door := _point(step.get("door_cell", _room.get("door_cell")))
	if not _actors.has(actor_id) or not door.is_finite():
		return
	var actor := _actors[actor_id]
	var path: Array = step.get("path", []).duplicate()
	if path.is_empty() and actor.cell != door:
		var start := Vector2i(actor.cell.round())
		var parents := _navigation.search(start, _occupied_cells(actor_id))
		if not parents.has(Vector2i(door)):
			push_warning("RPGStage has no walkable exit route for %s" % actor_id)
			return
		path = _navigation.path_to(Vector2i(door), parents)
	path.append(door)
	var fade := _seconds(step.get("fade", DOOR_FADE_SECONDS))
	var walk := _start_walk({"actor": actor_id, "path": path, "speed": step.get("speed", WALK_CELLS_PER_SECOND)})
	if walk != null:
		walk.exit_fade = fade
	else:
		set_actor_facing(actor_id, "down")
		_start_fade(actor_id, fade, false)


func _start_fade(actor_id: String, seconds: float, entering: bool) -> void:
	var sprite := _actors[actor_id].sprite
	_fades.erase(actor_id)
	if seconds <= 0.0:
		sprite.modulate.a = 1.0
		sprite.visible = entering
		return
	var fade := Fade.new()
	fade.duration = seconds
	fade.entering = entering
	_fades[actor_id] = fade
	sprite.show()
	sprite.modulate.a = 0.0 if entering else 1.0


func _tick_fades(delta: float) -> void:
	for actor_id: String in _fades.keys():
		var fade := _fades[actor_id]
		fade.elapsed += delta
		var progress := minf(fade.elapsed / fade.duration, 1.0)
		var sprite := _actors[actor_id].sprite
		sprite.modulate.a = progress if fade.entering else 1.0 - progress
		if progress >= 1.0:
			sprite.visible = fade.entering
			sprite.modulate.a = 1.0
			_fades.erase(actor_id)


static func _seconds(value: Variant) -> float:
	if (value is float or value is int) and is_finite(float(value)):
		return maxf(float(value), 0.0)
	return 0.0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _has_timed_motion() or _motion_busy:
		_tick_replay(delta)
		_tick_fades(delta)
		_tick_walks(delta)
		_wait_left = maxf(0.0, _wait_left - delta)
		_advance_steps()
	elif _can_free_walk():
		_tick_free_walk(delta)


func _tick_walks(delta: float) -> void:
	if _walks.is_empty():
		return
	for actor_id: String in _walks.keys():
		var walk := _walks[actor_id]
		var actor := _actors[actor_id]
		if _advance_walk(actor, walk, delta):
			_walks.erase(actor_id)
			if walk.exit_fade >= 0.0:
				actor.facing = "down"
				_start_fade(actor_id, walk.exit_fade, false)
		_update_actor(actor)
	_sort_actors()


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
	# SAT captures hold the standing tile during dialogue. Only movement
	# alternates the two steps, every four NTSC VBlanks.
	var frame := -1
	if actor.walk_time > 0.0:
		frame = floori(actor.walk_time * NTSC_VBLANK_HZ / WALK_POSE_VBLANKS + 0.000000001)
	_apply_actor_pose(actor, frame)


func _apply_actor_pose(actor: Actor, frame: int) -> void:
	actor.pose_frame = frame
	var pose := SpriteBank.get_frame(actor.sprite_id, actor.facing, frame)
	actor.sprite.texture = pose
	if pose != null:
		actor.sprite.offset = Vector2(-pose.get_width() * 0.5, -pose.get_height())
	var foot := _foot_at(actor.cell) + actor.foot_offset
	if _manor_floor and not actor.anchored:
		# The bottom of a sprite can land exactly on a tile boundary.
		# Use the last visible row of its feet for the floor check.
		var support := (foot - Vector2.DOWN - _grid_origin) / _tile_size - Vector2(0.5, 0.5)
		foot = _foot_at(_navigation.clamp_to_floor(support)) + Vector2.DOWN
	actor.sprite.position = foot.round() if MDGrid.enabled(self) else foot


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
	if MDGrid.enabled(self):
		var physical := MDGrid.target_scale(self)
		var native_size := art_size * MDGrid.equal_axes(self, 1.0)
		var entire := minf(size.x / native_size.x, size.y / native_size.y) * physical
		var whole := floorf(entire + .0001)
		# A 224-line palace can miss 2x by a few lines on a small monitor.
		# Fit the complete floor there rather than reducing it to a thumbnail.
		if whole >= 2.0 or (whole == 1.0 and whole >= entire * .72): zoom = whole / physical
		_room_layer.scale = MDGrid.equal_axes(self, zoom)
		_room_layer.position = MDGrid.align((size - art_size * _room_layer.scale) * .5, self)
	else:
		_room_layer.position = ((size - art_size * zoom) * 0.5).round()
		_room_layer.scale = Vector2.ONE * zoom


func _can_free_walk() -> bool:
	return _free_walk_enabled and not _motion_busy and not _awaiting_beat \
		and not _has_timed_motion() and _actors.has(_player_id) and _actors[_player_id].sprite.visible


func _try_guild_shortcut(skip := false) -> bool:
	if not _guild_quick_entry or mode != Mode.FACILITY or _player_id != PLAYER \
			or not _can_free_walk() or _free_route != null \
			or actor_cell(PLAYER) != _point(_room.get("door_cell")):
		return false
	_guild_quick_entry = false
	_start_steps([
		{"op": "walk", "actor": PLAYER, "path": _room["interaction_walk_path"]},
		{"op": "face", "actor": PLAYER, "face": _room["interact_face"]},
	], true)
	# Confirm at the door walks to the clerk. Only a separate skip
	# request may snap the actor to the end of that route.
	if skip: skip_active_walk()
	return true


func _occupied_cells(except_actor: String) -> Dictionary[Vector2i, String]:
	var cells: Dictionary[Vector2i, String] = {}
	for id: String in _actors:
		var actor := _actors[id]
		if id != except_actor and actor.sprite.visible:
			cells[Vector2i(actor.cell.round())] = id
	return cells


func _tap_walk(point: Vector2) -> void:
	if not _can_free_walk() or _walk_input.direction() != Vector2i.ZERO:
		return
	var local := _room_layer.get_global_transform_with_canvas().affine_inverse() * point
	var cell := Vector2i(((local - _grid_origin) / _tile_size).floor())
	var actor := _actors[_player_id]
	var start := Vector2i(actor.cell.round())
	var occupied := _occupied_cells(_player_id)
	var parents := _navigation.search(start, occupied)
	var npc := _npc_at_point(local)
	if npc.is_empty():
		npc = occupied.get(cell, "")
	if not npc.is_empty():
		var stand := _navigation.npc_stand(Vector2i(_actors[npc].cell.round()), parents, occupied)
		if not stand.is_finite():
			return
		cell = Vector2i(stand)
	elif not _navigation.has_floor(cell) or not parents.has(cell):
		return
	_cancel_tap_walk()
	var route := _navigation.path_to(cell, parents)
	if actor.cell != Vector2(start):
		route.push_front(Vector2(start))
	_tap_npc = npc
	var door := _point(_room.get("door_cell"))
	_tap_exit = npc.is_empty() and Vector2(cell) == door
	var previous := actor.cell
	for index in route.size():
		if route[index] == door and previous.x == door.x and previous.y < door.y:
			route.resize(index + 1)
			_tap_exit = true
			break
		previous = route[index]
	if route.is_empty():
		_finish_tap_walk()
		return
	_free_route = Walk.new()
	_free_route.path = route


func _npc_at_point(point: Vector2) -> String:
	var id := ""
	var best_z := -1
	for candidate: String in _actors:
		var sprite := _actors[candidate].sprite
		if candidate == _player_id or not sprite.visible or sprite.texture == null or sprite.get_index() <= best_z:
			continue
		if Rect2(sprite.position + sprite.offset, sprite.texture.get_size()).has_point(point):
			best_z = sprite.get_index()
			id = candidate
	return id


func _tick_free_walk(delta: float) -> void:
	var actor := _actors[_player_id]
	var direction := _walk_input.direction()
	if direction != _last_steer:
		_steer_contact = false
		_last_steer = direction
	if direction != Vector2i.ZERO:
		_steer(actor, direction, delta)
	elif _free_route != null:
		var occupied := _occupied_cells(_player_id)
		for index in range(_free_route.index, _free_route.path.size()):
			if occupied.has(Vector2i(_free_route.path[index])):
				_cancel_tap_walk()
				_idle_actor(actor)
				return
		var arrived := _advance_walk(actor, _free_route, delta)
		_update_actor(actor)
		_sort_actors()
		if arrived:
			_finish_tap_walk()
	else:
		_idle_actor(actor)


func _steer(actor: Actor, direction: Vector2i, delta: float) -> void:
	var door := _point(_room.get("door_cell"))
	var step := Vector2(direction)
	_face_motion(actor, step)
	if direction == Vector2i.DOWN and actor.cell == door:
		_update_actor(actor)
		_leave_room()
		return
	var center := actor.cell.round()
	var offset := actor.cell - center
	var across := step.orthogonal()
	var target := actor.cell - across * offset.dot(across)
	# A turn from a fractional position first lines up with the perpendicular row.
	if target == actor.cell:
		target = center if offset.dot(step) < 0.0 else center + step
		var cell := Vector2i(target)
		var occupied := _occupied_cells(_player_id)
		if not _navigation.has_floor(cell) or occupied.has(cell):
			actor.walk_time = 0.0
			_update_actor(actor)
			if not controller_walk and not _steer_contact and actor.cell == center:
				_steer_contact = true
				_talk_ahead(direction)
			return
	actor.cell = actor.cell.move_toward(target, (7.5 if controller_walk else WALK_CELLS_PER_SECOND) * delta)
	actor.walk_time += delta
	_steer_contact = false
	_update_actor(actor)
	_sort_actors()
	# In the Barcelona tavern a step onto the door tile leaves the
	# captain inside. The next downward step crosses the threshold.
	if direction == Vector2i.DOWN and actor.cell == door and not get_meta("step_onto_door", false):
		_leave_room()


func _finish_tap_walk() -> void:
	var npc := _tap_npc
	var exit := _tap_exit
	_cancel_tap_walk()
	if exit:
		set_actor_facing(_player_id, "down")
		_leave_room()
	elif not npc.is_empty():
		_talk_to(npc)


func _talk_ahead(direction: Vector2i) -> bool:
	var position := actor_cell(_player_id)
	# Variable frame lengths can leave a visually centred captain at 6.99997.
	# Only accept subpixel drift. Keep the existing floor and reach checks.
	var center := position.round()
	if position.distance_to(center) * _tile_size > 0.5:
		return false
	var start := Vector2i(center)
	var occupied := _occupied_cells(_player_id)
	var next := start + direction
	if occupied.has(next):
		return _talk_to(occupied[next], true)
	if _navigation.has_floor(next):
		return false
	var parents := _navigation.search(start, occupied)
	for distance in range(2, Navigation.COUNTER_REACH + 1):
		var cell := start + direction * distance
		if occupied.has(cell):
			return _talk_to(occupied[cell], true)
		if parents.has(cell):
			break
	return false


func _talk_to(id: String, align_to_tile := false) -> bool:
	if not _actors.has(id) or not _actors[id].sprite.visible:
		return false
	var npc := _actors[id]
	var actor := _actors[_player_id]
	var origin := actor.cell.round() if align_to_tile else actor.cell
	var separation := npc.cell - origin
	var distance := separation.length()
	if not is_zero_approx(separation.x) and not is_zero_approx(separation.y):
		return false
	if distance < 1.0 or distance > Navigation.COUNTER_REACH:
		return false
	actor.cell = origin
	_face_motion(actor, separation)
	actor.walk_time = 0.0
	_update_actor(actor)
	var info := npc.npc_info.duplicate(true)
	info.merge({"id": id, "sprite_id": npc.sprite_id, "cell": [npc.cell.x, npc.cell.y], "face": npc.facing}, true)
	npc_interacted.emit(id, info)
	return true


func _leave_room() -> void:
	_cancel_free_input()
	door_exited.emit()


func _begin_steering() -> void:
	_steer_contact = false
	_cancel_tap_walk()


func _cancel_tap_walk() -> void:
	_free_route = null
	_tap_npc = ""
	_tap_exit = false


func _cancel_free_input() -> void:
	_cancel_tap_walk()
	_walk_input.reset()
	_last_steer = Vector2i.ZERO
	_steer_contact = false
	if _actors.has(_player_id) and not _walks.has(_player_id):
		_idle_actor(_actors[_player_id])


func _idle_actor(actor: Actor) -> void:
	if actor.walk_time > 0.0:
		actor.walk_time = 0.0
		_update_actor(actor)


func _reset_hidden_input() -> void:
	if not is_visible_in_tree():
		_cancel_free_input()
		_skipped_inputs.clear()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_cancel_free_input()
		_skipped_inputs.clear()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var source := ""
	var inside := true
	var confirm := false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		inside = skip_on_screen or _contains(event.position)
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			if (_motion_busy and inside) or _skipped_inputs.keys().any(
					func(key: String) -> bool: return key.begins_with("touch")):
				get_viewport().set_input_as_handled()
			return
		source = "mouse"
	elif event is InputEventScreenTouch and event.device != InputEvent.DEVICE_ID_EMULATION:
		source = "touch%d" % event.index
		inside = (skip_on_screen or _contains(event.position)) and not event.canceled
	elif event is InputEventKey:
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit:
			_walk_input.reset()
			return
		var key := WalkInput.movement_key(event)
		if mode == Mode.FACILITY and not _motion_busy and focus is Button and event.is_action("ui_accept"):
			return
		if mode == Mode.FACILITY and _entry_pending and _free_walk_enabled and event.pressed and not event.echo and WalkInput.KEYS.has(key):
			set_free_walk_enabled(true)
		confirm = event.is_action("ui_accept") or key == KEY_E
		if confirm:
			source = "key%d" % key
	elif event is InputEventJoypadButton and event.is_action("ui_accept"):
		confirm = true
		source = "pad%d" % event.device
	if not source.is_empty() and _skip_from_input(event, source, inside):
		return
	if not _can_free_walk():
		return
	if confirm and event.is_pressed() and not event.is_echo() and _confirm_free_walk():
		_skipped_inputs[source] = true
		get_viewport().set_input_as_handled()
	else:
		_walk_input.handle_input(event)


func _confirm_free_walk() -> bool:
	if _free_route != null:
		return false
	var facing := Vector2i.ZERO
	match actor_facing(_player_id):
		"up": facing = Vector2i.UP
		"down": facing = Vector2i.DOWN
		"left": facing = Vector2i.LEFT
		"right": facing = Vector2i.RIGHT
	return _talk_ahead(facing) or _try_guild_shortcut()


func _skip_from_input(event: InputEvent, source: String, inside: bool) -> bool:
	if _skipped_inputs.has(source):
		if not event.is_pressed() or event.is_canceled():
			_skipped_inputs.erase(source)
		get_viewport().set_input_as_handled()
		return true
	if (_motion_busy or _has_timed_motion()) and inside and event.is_pressed() and not event.is_echo():
		_skipped_inputs[source] = true
		get_viewport().set_input_as_handled()
		skip_active_walk()
		return true
	return false


func _contains(point: Vector2) -> bool:
	var local := get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, size).has_point(local)


static func _point(value: Variant) -> Vector2:
	if value is Vector2 or value is Vector2i:
		return Vector2(value)
	if value is Array and value.size() == 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.INF
