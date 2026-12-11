extends SceneTree

const Bank := preload("res://rpg_stage/actor_sprite_bank.gd")
const Stage := preload("res://rpg_stage/rpg_stage.gd")
const Choreography := preload("res://rpg_stage/opening_choreography.gd")
const Bridge := preload("res://port_ui_bridge.gd")
const Game := preload("res://joao_opening.gd")
const PortScene := preload("res://port_ui/scenes/port_ui.tscn")
const Layout := preload("res://port_ui/scripts/responsive_layout.gd")
const SHOT_DIR := "F:/dsh/tools/godot-appdata"
const ACTORS := ["joao", "ali", "otto", "catalina", "pietro", "ernst",
	"rocco", "lucia", "leon", "carlota", "enrico", "king", "matthew", "franco",
	"camillo", "staten", "salim", "proprietor", "guard", "sailor", "merchant",
	"townsfolk", "marco", "mercator", "ezequiel", "gilbert"]
const ROOMS := ["manor", "manor_foyer", "palace", "tavern", "market", "shipyard",
	"pier", "bank", "guild", "shop", "church"]
const CAPTAINS := ["joao", "otto", "catalina", "ali", "pietro", "ernst"]
const FRAME := 1.0 / 120.0

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
	print("PASS  " if ok else "FAIL  ", label)


func _run() -> void:
	seed(0x5232b)
	create_timer(45.0).timeout.connect(func():
		push_error("RPG stage QA timed out")
		quit(1)
	)
	_test_frames()
	var stage := Stage.new()
	root.add_child(stage)
	stage.size = Vector2(480, 500)
	stage.set_process(false)
	_test_facilities(stage)
	_test_joao(stage)
	_test_md_actor_timing(stage)
	_test_manor_floor(stage)
	_test_opening_library(stage)
	_test_parallel_and_wait(stage)
	_test_motion_gate(stage)
	_test_door_choreography(stage)
	_test_tavern_free_walk(stage)
	_test_guild_free_walk(stage)
	stage.queue_free()
	if "--stage-only" not in OS.get_cmdline_user_args():
		await _test_interior_slots()
		await _test_port()
		await _test_host_slots()
	if "--r6a-shots" in OS.get_cmdline_user_args():
		if DisplayServer.get_name() == "headless":
			_check(false, "stage captures require the Godot GL renderer")
		else:
			await _render_shots()
	print("ASSERTIONS PASSED: %d/%d" % [_passed, _passed + _failed])
	print("FAILURES: ", _failed)
	quit(1 if _failed else 0)


func _test_frames() -> void:
	for id: String in ACTORS:
		_check(Bank.has_actor(id) and Bank.get_fps(id) >= 10.0 and Bank.get_fps(id) <= 15.0,
			"%s has an authentic movement rate" % id)
		for row in Bank.DIRECTIONS.size():
			var direction: String = Bank.DIRECTIONS[row]
			for frame in 2:
				var pose := Bank.get_frame(id, direction, frame) as AtlasTexture
				_check(pose != null and pose.region == Rect2(frame * 16, row * 16, 16, 16)
					and pose.atlas.get_size() == Vector2(32, 64)
					and pose.atlas.resource_path.ends_with("%s_sheet.png" % id)
					and pose == Bank.get_frame(id, direction, frame),
					"%s %s frame %d is a cached 16×16 slice" % [id, direction, frame])
	_check(Bank.get_frame("npc_town", "up", 0) == Bank.get_frame("townsfolk", "up", 0),
		"legacy townsfolk id resolves to the shared sheet")
	_check(not Bank.has_actor("unknown") and Bank.get_frame("unknown", "invalid", -1) != null,
		"unknown actor and facing fall back to a standing pose")


func _point(pair: Array) -> Vector2:
	return Vector2(float(pair[0]), float(pair[1]))


func _test_facilities(stage: Stage) -> void:
	var arrivals := [0]
	var on_arrival := func(): arrivals[0] += 1
	stage.entry_arrived.connect(on_arrival)
	for room: String in ROOMS:
		var info := Choreography.room_definition(room)
		var loaded := stage.load_room(room)
		_check(loaded and stage._backdrop.texture.get_size() == Vector2(info["width_px"], info["height_px"])
			and stage.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
			and stage._room_layer.scale.x == stage._room_layer.scale.y,
			"%s loads its catalog room with nearest-neighbor aspect-fit scaling" % room)
		var cast: Array = Choreography.facility_setup(room)["npc_spots"]
		arrivals[0] = 0
		stage.play_facility_entry(room, "joao")
		_check(stage.actor_cell("captain") == _point(info["door_cell"])
			and _cast_present(stage, cast), "%s starts on the door tile with its room cast" % room)
		if room == "guild":
			_check(not stage.is_motion_busy() and not stage.is_walking() and arrivals[0] == 0,
				"guild hands over control on the door tile")
			stage.skip_active_walk()
			_check(stage.actor_cell("captain") == _point(info["interaction_walk_path"].back()) and arrivals[0] == 1,
				"guild retains the optional counter shortcut")
			continue
		var landing: Array = info["entry_walk_path"].back()
		stage._process(0.09)
		var foot := stage.actor_cell("captain")
		_check(foot != _point(info["door_cell"]) and foot != foot.round()
			and stage._actors["captain"].sprite.texture == Bank.get_frame("joao", stage.actor_facing("captain"), 1),
			"%s entry interpolates and switches walking frames" % room)
		_advance(stage)
		_check(stage.actor_cell("captain") == _point(landing)
			and stage.actor_facing("captain") == info["interact_face"] and arrivals[0] == 1
			and stage._actors["captain"].sprite.texture == Bank.get_frame("joao", info["interact_face"], -1),
			"%s reaches the correct counter in its standing pose" % room)
		stage.play_facility_entry(room, "otto")
		stage.skip_active_walk()
		stage.skip_active_walk()
		_check(not stage.is_walking() and stage.actor_cell("captain") == _point(landing)
			and arrivals[0] == 2, "%s skip reaches the same endpoint and emits once" % room)

	stage.play_facility_entry("market", "joao",
		[{"id": "trader", "sprite_id": "merchant", "cell": [11, 5], "face": "down"}])
	_click(stage.get_global_rect().get_center())
	_check(arrivals[0] == 3 and stage._actors["trader"].sprite_id == "merchant",
		"a stage click skips entry and a named extra cast member replaces the default")
	stage.play_facility_entry("guild", "otto")
	_key(KEY_ENTER)
	_check(arrivals[0] == 4 and stage.actor_cell("captain") == Vector2(10, 6),
		"confirm skips the guild's interaction route")
	_check(not stage.load_room("invalid") and stage.has_actor("captain"),
		"failed room lookup leaves the active room intact")
	stage.entry_arrived.disconnect(on_arrival)


func _cast_present(stage: Stage, cast: Array) -> bool:
	for spot: Dictionary in cast:
		if stage.actor_cell(spot["id"]) != _point(spot["cell"]):
			return false
		if spot.has("sprite_top_left_px"):
			var sprite := stage._actors[spot["id"]].sprite
			if sprite.position + sprite.offset != _point(spot["sprite_top_left_px"]):
				return false
	return true


func _advance(stage: Stage) -> void:
	for frame in 500:
		stage._process(FRAME)
		if not stage.is_motion_busy() and not stage.is_walking():
			return


func _play_scene(stage: Stage, id: String) -> void:
	var scene := Choreography.get_scene(id)
	stage.mode = Stage.Mode.STORY
	stage.load_room(scene["room_id"])
	stage.play_steps(scene["steps"])


func _test_joao(stage: Stage) -> void:
	var beats: Array[String] = []
	var on_beat := func(id: String): beats.append(id)
	stage.beat_reached.connect(on_beat)
	_play_scene(stage, "joao_tavern")
	_check(stage.actor_cell("joao") == Vector2(5, 12)
		and stage.actor_cell("carlota") == Vector2(5, 4) and stage.actor_cell("lucia") == Vector2(3, 4)
		and stage.actor_cell("bartender") == Vector2(4, 3) and stage.actor_cell("patron") == Vector2(12, 4),
		"Red Whale Tavern starts with the measured entrance and four SAT cast anchors")
	_advance(stage)
	_check(beats == ["joao.tavern.carlota"] and stage.actor_cell("joao") == Vector2(5, 6)
		and stage.actor_facing("joao") == "up", "João walks to Carlota and waits for dialogue")
	stage.skip_active_walk()
	stage._process(3.0)
	_check(beats.size() == 1 and not stage.is_walking(), "time and skip cannot advance the Carlota beat")
	stage.resume_beat()
	stage._process(0.05)
	_check(stage.actor_facing("joao") == "left" and stage.actor_cell("joao").x < 5.0,
		"the Lucia beat starts with a separate westward walk")
	stage.skip_active_walk()
	_check(beats.back() == "joao.tavern.lucia" and stage.actor_cell("joao") == Vector2(3, 6)
		and stage.actor_facing("joao") == "up", "João lands at Lucia's spot before the second beat")
	stage.resume_beat()
	stage.skip_active_walk()
	_check(stage.actor_cell("joao") == Vector2(5, 12) and stage.current_beat.is_empty(),
		"the tavern script returns to its exit")

	_play_scene(stage, "joao_manor")
	_check(stage.actor_cell("joao") == Vector2(6, 9) and stage.actor_cell("marco") == Vector2(6, 2),
		"the manor starts in the foyer with Marco in place")
	stage.skip_active_walk()
	_check(beats.back() == "joao.manor.marco" and stage.actor_cell("joao") == Vector2(6, 3),
		"João reaches Marco before the audience")
	stage.resume_beat()
	stage.skip_active_walk()
	_check(beats.back() == "joao.manor.duke" and stage.actor_cell("joao") == Vector2(5, 8)
		and stage.actor_cell("duke_ferreiro") == Vector2(5, 3) and not stage.has_actor("rocco"),
		"João reaches the duke's audience tile")
	stage.resume_beat()
	stage.skip_active_walk()
	_check(beats.back() == "joao.manor.rocco" and stage.actor_cell("rocco") == Vector2(5, 4)
		and stage.actor_facing("rocco") == "up" and _stage_depth_sorted(stage),
		"Rocco reaches his measured anchor and the manor cast is ordered by foot Y")
	stage.resume_beat()
	stage.skip_active_walk()
	_check(beats.back() == "joao.manor.departure" and not stage.has_actor("rocco")
		and stage.actor_cell("joao") == Vector2(5, 13), "the exit walks stop at the departure dialogue")
	stage.resume_beat()
	_check(stage.current_beat.is_empty() and beats.size() == 6, "the six João dialogue gates emit once each")
	stage.beat_reached.disconnect(on_beat)


func _test_md_actor_timing(stage: Stage) -> void:
	var vblank := 1.0 / 59.9227434
	stage.mode = Stage.Mode.STORY
	stage.load_room("tavern")
	stage.play_steps([
		{"op": "place", "actor": "joao", "sprite": "joao", "cell": [5, 9], "face": "up"},
		{"op": "walk", "actor": "joao", "path": [[5, 6]], "speed": 1.0},
	])
	var correct := true
	for frame in range(1, 61):
		stage._process(vblank)
		var expected := Bank.get_frame("joao", "up", floori(frame / 4.0))
		correct = correct and stage._actors["joao"].sprite.texture == expected
	_check(correct, "scripted walking switches poses every four measured NTSC VBlanks")

	for sample: Array in [
		["tavern", "joao_red_whale_first_visit", 4068],
		["manor", "joao_ferreiro_audience", 8008],
		["manor", "joao_ferreiro_audience", 11058],
	]:
		var clip := Choreography.recording(sample[1])
		stage.load_room(sample[0])
		stage.play_steps([
			{"op": "replay", "clip": clip, "first": sample[2], "last": sample[2] + 59},
			{"op": "beat", "id": "hold"},
		])
		var stationary := {}
		for id: String in stage._actors:
			var actor := stage._actors[id]
			stationary[id] = actor.sprite.position
		var stable := stationary.size() >= 2
		for frame in 120:
			for id: String in stationary:
				var actor := stage._actors[id]
				stable = stable and actor.sprite.position == stationary[id] \
					and actor.sprite.texture == Bank.get_frame(actor.sprite_id, actor.facing, -1)
			stage._process(vblank)
		_check(stable and stage.current_beat == "hold" and not stage.is_walking(),
			"%s f%d matches 60 stationary VBlanks and keeps the pose while dialogue waits" % [sample[0], sample[2]])


func _test_manor_floor(stage: Stage) -> void:
	for id: String in ["joao_ferreiro_vestibule", "joao_ferreiro_audience", "joao_ferreiro_departure",
		"catalina_seville_residence_entry", "catalina_seville_audience",
		"ernst_amsterdam_mercator", "ernst_amsterdam_manor_departure"]:
		var clip := Choreography.recording(id)
		var first := int(clip.source.rom_frames[0])
		var last := int(clip.source.rom_frames[1]) - 1
		stage.load_room(str(clip.source.room_id))
		stage.play_steps([{"op": "replay", "clip": clip, "first": first, "last": last}])
		var foyer: bool = clip.source.room_id == "manor_foyer"
		if foyer:
			_check(stage.actor_cell("joao") == Vector2(6, 9), "the vestibule uses its own threshold")
		var on_floor := true
		for frame in range(first, last + 1):
			on_floor = on_floor and _manor_cast_on_floor(stage)
			if clip.source.captain == "joao" and not foyer:
				var x := stage.actor_cell("joao").x
				on_floor = on_floor and x >= 4.0 and x <= 6.0
			stage._process(1.0 / clip.fps)
		_check(on_floor and not stage.is_motion_busy(),
			"%s keeps actors on their recorded floor or throne over %d VBlanks" % [id, last - first + 1])

	stage.load_room("manor")
	stage.spawn_actor("joao", "joao", Vector2(2, 10), "right")
	stage.move_actor_cell("joao", Vector2(5, 10))
	var routed := true
	for frame in 300:
		routed = routed and _manor_cast_on_floor(stage)
		stage._process(FRAME)
	_check(routed and stage.actor_cell("joao") == Vector2(5, 10),
		"a scripted move between legal tiles routes around the pillar between them")


func _manor_cast_on_floor(stage: Stage) -> bool:
	for actor: Stage.Actor in stage._actors.values():
		if not actor.sprite.visible:
			continue
		if actor.anchored and actor.sprite_id == "leon" and actor.cell == Vector2(5, 3):
			continue
		var sole := (actor.sprite.position - Vector2.DOWN - stage._grid_origin) / stage._tile_size
		if not stage._navigation.has_floor(Vector2i(actor.cell.round())) \
				or not stage._navigation.has_floor(Vector2i(sole.floor())):
			return false
	return not stage._actors.is_empty()


func _stage_depth_sorted(stage: Stage) -> bool:
	var y := -INF
	for actor: Sprite2D in stage._actor_layer.get_children():
		if actor.position.y < y:
			return false
		y = actor.position.y
	return true


func _test_opening_library(stage: Stage) -> void:
	for captain: String in CAPTAINS:
		var opening := Choreography.get_opening(captain)
		_check(not opening.is_empty(), "%s has an opening scene list" % captain)
		for scene: Dictionary in opening:
			_check(scene["captain_id"] == captain and _valid_scene(scene),
				"%s has valid actors, cells and beat references" % scene["id"])
			_play_scene(stage, scene["id"])
			var reached: Array[String] = []
			for i in scene["steps"].size():
				if stage.is_motion_busy():
					stage.skip_active_walk()
				elif not stage.current_beat.is_empty():
					reached.append(stage.current_beat)
					stage.resume_beat()
				else:
					break
			var expected: Array = scene["steps"].filter(func(step: Dictionary) -> bool: return step["op"] == "beat")
			_check(reached == expected.map(func(step: Dictionary) -> String: return step["id"]),
				"%s plays to completion and emits every declared beat in order" % scene["id"])


func _valid_scene(scene: Dictionary) -> bool:
	var room := Choreography.room_definition(scene["room_id"])
	if room.is_empty():
		return false
	var rows: Array = room["walkable_bounds"]["rows"]
	var cast := {}
	var beats := {}
	for step: Dictionary in scene["steps"]:
		var id := str(step.get("actor", ""))
		match step["op"]:
			"room":
				room = Choreography.room_definition(step["room_id"])
				if room.is_empty():
					return false
				rows = room["walkable_bounds"]["rows"]
				cast.clear()
			"place":
				if not Bank.has_actor(step["sprite"]) or not _valid_cell(step["cell"], rows):
					return false
				cast[id] = step["cell"]
			"face", "remove":
				if not cast.has(id):
					return false
				if step["op"] == "remove":
					cast.erase(id)
			"enter_door":
				if not Bank.has_actor(step["sprite"]) or not _valid_cell(room["door_cell"], rows):
					return false
				cast[id] = step.get("path", room["entry_walk_path"]).back()
			"exit_door":
				if not cast.has(id):
					return false
				cast[id] = room["door_cell"]
			"walk", "parallel":
				for walk: Dictionary in step.get("walks", [step]):
					var walker: String = walk["actor"]
					if not cast.has(walker):
						return false
					for cell: Array in walk["path"]:
						if not _valid_cell(cell, rows) or _point(cell).distance_to(_point(cast[walker])) > 1.0:
							return false
						if rows[int(cell[1])][int(cell[0])] != ".":
							return false
						cast[walker] = cell
			"beat":
				if str(step["id"]).is_empty() or beats.has(step["id"]):
					return false
				beats[step["id"]] = true
	return not beats.is_empty()


func _valid_cell(cell: Array, rows: Array) -> bool:
	return cell.size() == 2 and cell[1] >= 0 and cell[1] < rows.size() \
		and cell[0] >= 0 and cell[0] < rows[int(cell[1])].length()


func _test_parallel_and_wait(stage: Stage) -> void:
	stage.load_room("market")
	stage.play_steps([
		{"op": "place", "actor": "a", "sprite": "joao", "cell": [7, 8]},
		{"op": "place", "actor": "b", "sprite": "otto", "cell": [8, 8]},
		{"op": "parallel", "walks": [
			{"actor": "a", "path": [[7, 9]], "speed": 8.0},
			{"actor": "b", "path": [[8, 9]], "speed": 1.0},
		]},
		{"op": "wait", "sec": 0.3},
		{"op": "beat", "id": "parallel-arrived"},
		{"op": "remove", "actor": "a"},
	])
	stage._process(0.25)
	_check(stage.actor_cell("a") == Vector2(7, 9) and stage.actor_cell("b") == Vector2(8, 8.25),
		"parallel tracks advance independently and wait for the slower walker")
	stage._process(0.75)
	stage._process(0.1)
	_check(stage.actor_cell("b") == Vector2(8, 9) and stage.current_beat.is_empty() and stage.is_motion_busy(),
		"the scripted wait holds the beat after both walks are complete")
	stage._process(0.25)
	_key(KEY_SPACE, true, true)
	_key(KEY_SPACE, false)
	_check(stage.current_beat == "parallel-arrived" and stage.has_actor("a"),
		"the confirmation key's repeat and release leave dialogue pending")
	stage.move_actor_cell("b", Vector2(8, 10))
	stage._process(0.1)
	_check(stage.actor_cell("b").y > 9.0 and stage.actor_cell("b").y < 10.0 and _stage_depth_sorted(stage),
		"moving one actor uses the same interpolation and foot-Y depth order")
	stage.skip_active_walk()
	_check(stage.actor_cell("b") == Vector2(8, 10) and stage.current_beat == "parallel-arrived",
		"skipping an independent walk preserves the pending dialogue beat")
	stage.resume_beat()
	_check(not stage.has_actor("a"), "resume runs the next command after the beat")


func _test_motion_gate(stage: Stage) -> void:
	stage.load_room("market")
	var events: Array[String] = []
	var on_start := func(): events.append("start" if stage.is_motion_busy() else "invalid-start")
	var on_finish := func(): events.append("finish" if not stage.is_motion_busy() else "invalid-finish")
	var on_beat := func(id: String): events.append(id if not stage.is_motion_busy() else "early-" + id)
	stage.motion_started.connect(on_start)
	stage.motion_finished.connect(on_finish)
	stage.beat_reached.connect(on_beat)
	stage.play_steps([
		{"op": "place", "actor": "lookout", "sprite": "rocco", "cell": [9, 8]},
		{"op": "walk", "actor": "lookout", "path": [[8, 8], [7, 8]], "speed": 2.0},
		{"op": "look_around", "actor": "lookout", "dirs": ["left", "right", "down"], "hold": 0.25},
		{"op": "beat", "id": "lookout-ready"},
		{"op": "walk", "actor": "lookout", "path": [[7, 9], [8, 9]]},
		{"op": "wait", "sec": 0.4},
		{"op": "look_around", "actor": "lookout", "dirs": ["right", "left"], "hold": 0.2},
		{"op": "beat", "id": "lookout-repositioned"},
		{"op": "remove", "actor": "lookout"},
	])
	stage._process(0.3)
	_check(stage.actor_cell("lookout").x > 7.0 and stage.is_motion_busy() and events == ["start"],
		"no beat fires while a walking actor is still in transit")
	stage._process(0.7)
	var pose := stage._actors["lookout"].sprite
	var left := pose.texture
	_check(stage.actor_cell("lookout") == Vector2(7, 8) and not stage.is_walking() and stage.is_motion_busy()
		and left == Bank.get_frame("rocco", "left", -1) and events == ["start"],
		"the left-facing standing frame holds the same busy window after walking")
	stage._process(0.26)
	_check(pose.texture != left and pose.texture == Bank.get_frame("rocco", "right", -1)
		and stage.actor_facing("lookout") == "right" and events == ["start"],
		"the existing lookout sprite really switches from left to right during the scan")
	stage._process(0.26)
	stage._process(0.24)
	_check(stage.actor_facing("lookout") == "down" and stage.is_motion_busy() and stage.current_beat.is_empty(),
		"the last pose must finish its hold before the dialogue beat")
	stage._process(0.02)
	_check(events == ["start", "finish", "lookout-ready"] and stage.current_beat == "lookout-ready",
		"motion signals bracket the entire segment and finish before the beat")
	stage.resume_beat()
	_key(KEY_SPACE, true)
	_key(KEY_SPACE, true, true)
	_key(KEY_SPACE, false)
	stage.skip_active_walk()
	_check(events == ["start", "finish", "lookout-ready", "start", "finish", "lookout-repositioned"]
		and stage.actor_cell("lookout") == Vector2(8, 9) and stage.actor_facing("lookout") == "left"
		and stage.current_beat == "lookout-repositioned" and not stage.is_motion_busy(),
		"one skip completes the next walk, wait and scan and leaves its beat pending")
	stage.resume_beat()
	_check(not stage.has_actor("lookout") and stage.current_beat.is_empty(), "only explicit resume can cross a beat")
	stage.motion_started.disconnect(on_start)
	stage.motion_finished.disconnect(on_finish)
	stage.beat_reached.disconnect(on_beat)
	stage.play_steps([
		{"op": "place", "actor": "visitor_player", "sprite": "otto", "cell": [7, 8], "player": true},
		{"op": "beat", "id": "input-locked"},
	])
	stage.set_free_walk_enabled(true)
	_send_key(KEY_D, true)
	stage._process(0.12)
	_send_key(KEY_D, false)
	_check(stage.actor_cell("visitor_player") == Vector2(7, 8), "free input cannot move the marked player through a beat")
	stage.resume_beat()
	_send_key(KEY_D, true)
	stage._process(0.12)
	_send_key(KEY_D, false)
	_check(stage.actor_cell("visitor_player").x > 7.0 and not stage.is_motion_busy(),
		"free walk can take over a named story actor once its beat resumes")


func _test_door_choreography(stage: Stage) -> void:
	_fixture_room(stage, "tavern")
	var beats: Array[String] = []
	var on_beat := func(id: String): beats.append(id)
	stage.beat_reached.connect(on_beat)
	stage.play_steps(_barmaid_steps())
	var waypoint := Vector2(8, 3)
	var reached_waypoint := false
	var door := _point(stage._room["door_cell"])
	var sprite := stage._actors["barmaid"].sprite
	for frame in 480:
		stage._process(FRAME)
		reached_waypoint = reached_waypoint or stage.actor_cell("barmaid").is_equal_approx(waypoint)
		if stage.actor_cell("barmaid") == door:
			break
	_check(reached_waypoint and stage.actor_cell("barmaid") == door and stage.actor_facing("barmaid") == "down"
		and sprite.visible and stage.is_motion_busy() and beats.is_empty(),
		"the barmaid rounds the counter and faces down on the door before disappearing")
	stage._process(0.08)
	_check(sprite.modulate.a > 0.0 and sprite.modulate.a < 1.0 and stage.is_motion_busy(),
		"exit fades on the door tile while continuing to hold the beat")
	stage._process(0.12)
	stage._process(0.18)
	_check(not sprite.visible and stage.actor_cell("barmaid") == door and beats.is_empty(),
		"the barmaid remains offstage for the scripted pause")
	stage._process(0.15)
	_check(sprite.visible and is_zero_approx(sprite.modulate.a) and stage.actor_cell("barmaid") == door
		and stage.actor_facing("barmaid") == "up" and stage.is_motion_busy(),
		"re-entry starts transparent on the same door tile, facing inside")
	stage._process(0.09)
	_check(sprite.modulate.a > 0.0 and sprite.modulate.a < 1.0 and stage.actor_cell("barmaid").y < door.y
		and beats.is_empty(), "the return walk and fade run together before dialogue")
	_advance(stage)
	_check(stage.actor_cell("barmaid") == Vector2(3, 4) and stage.actor_facing("barmaid") == "down"
		and sprite.visible and is_equal_approx(sprite.modulate.a, 1.0) and beats == ["barmaid-returned"],
		"the return beat fires once the barmaid is back in position")
	stage.play_steps(_barmaid_steps())
	stage.skip_active_walk()
	_check(stage.current_beat == "barmaid-returned" and not stage.is_motion_busy()
		and stage.actor_cell("barmaid") == Vector2(3, 4) and beats.size() == 2,
		"skip settles the complete door round trip up to its beat")
	stage.beat_reached.disconnect(on_beat)


func _test_tavern_free_walk(stage: Stage) -> void:
	stage.play_facility_entry("tavern", "joao")
	var interactions: Array[String] = []
	var exits: Array[Vector2] = []
	var details: Array[Dictionary] = []
	var on_npc := func(id: String, info: Dictionary):
		interactions.append(id)
		details.append(info)
	var on_exit := func(): exits.append(stage.actor_cell("captain"))
	stage.npc_interacted.connect(on_npc)
	stage.door_exited.connect(on_exit)
	_advance(stage)
	var start := stage.actor_cell("captain")
	_send_key(KEY_W, true)
	_tick_stage(stage, 90)
	_key(KEY_W, false)
	_check(stage.actor_cell("captain") == start and interactions == ["carlota"]
		and stage.actor_facing("captain") == "up" and not stage.is_motion_busy(),
		"holding W against the tavern counter respects the floor and talks once")
	_click(_npc_point(stage, "lucia"))
	_check(interactions.size() == 1, "tapping the server waits for the route to finish")
	_advance(stage)
	_check(stage.actor_cell("captain") == Vector2(3, 6) and interactions.back() == "lucia"
		and stage.actor_facing("captain") == "up" and details.back().get("sprite_id") == "lucia",
		"NPC tap walks to the server's side of the counter and emits her own metadata")
	_key(KEY_E)
	_check(interactions.size() == 3 and interactions.back() == "lucia", "confirm talks to the faced server")
	_click(_npc_point(stage, "bartender"))
	_advance(stage)
	_check(stage.actor_cell("captain") == Vector2(4, 6) and interactions.back() == "bartender",
		"the bartender has a distinct interaction point across the bar")
	_click(_cell_point(stage, Vector2(1, 2)))
	_tick_stage(stage, 30)
	_check(stage.actor_cell("captain") == Vector2(4, 6), "tapping blocked tavern floor leaves the captain in place")
	_click(_npc_point(stage, "patron"))
	var stayed_on_floor := _tick_on_floor(stage)
	_check(stayed_on_floor and interactions.back() == "patron" and interactions.size() == 5,
		"BFS takes the player around tavern obstacles to the patron's own interaction")
	var door := _point(stage._room["door_cell"])
	_click(_cell_point(stage, door + Vector2.UP))
	_advance(stage)
	_send_key(KEY_DOWN, true)
	_tick_stage(stage, 90)
	_key(KEY_DOWN, false)
	_check(exits == [door], "walking down onto the tavern door emits one exit")
	_send_key(KEY_DOWN, true)
	_tick_stage(stage, 10)
	_key(KEY_DOWN, false)
	_check(exits == [door, door], "down on the existing door tile emits one exit per press")
	stage.npc_interacted.disconnect(on_npc)
	stage.door_exited.disconnect(on_exit)


func _test_guild_free_walk(stage: Stage) -> void:
	stage.play_facility_entry("guild", "otto", [
		{"id": "visitor", "sprite_id": "merchant", "cell": [8, 8], "face": "down", "service": "visitor"},
	])
	var interactions: Array[Dictionary] = []
	var exits: Array[Vector2] = []
	var on_npc := func(_id: String, info: Dictionary): interactions.append(info)
	var on_exit := func(): exits.append(stage.actor_cell("captain"))
	stage.npc_interacted.connect(on_npc)
	stage.door_exited.connect(on_exit)
	var door := _point(stage._room["door_cell"])
	var origin := _cell_point(stage, door)
	_touch(origin, true, 7)
	_drag(origin + Vector2(9, 0), 7)
	_touch(origin, true, 8)
	_drag(origin + Vector2(0, -45), 8)
	_mouse(origin + Vector2(80, 0), InputEvent.DEVICE_ID_EMULATION)
	_tick_stage(stage, 20)
	_check(not stage._walk_input._drag_moved and stage.actor_cell("captain") == door and not stage.is_motion_busy(),
		"sub-threshold drag, another finger and emulated mouse leave the guild idle")
	_drag(origin + Vector2(10, 0), 7)
	_touch(origin, false, 8)
	_tick_stage(stage, 19)
	var partial := stage.actor_cell("captain")
	_check(stage._walk_input._drag_moved and partial.x > door.x and partial.x < door.x + 1.0
		and partial.y == door.y and stage.is_walking() and not stage.is_motion_busy(),
		"the first finger drives fractional walking at 10 pixels while the brass ring is active")
	_touch(origin + Vector2(10, 0), false, 7)
	_tick_stage(stage, 30)
	_check(not stage._walk_input._drag_moved and stage.actor_cell("captain") == partial and not stage.is_walking(),
		"releasing the first finger hides the ring and stops without drift")
	_send_key(KEY_RIGHT, true)
	_tick_stage(stage, 300)
	_key(KEY_RIGHT, false)
	var wall := stage.actor_cell("captain") + Vector2.RIGHT
	_check(stage._navigation.has_floor(Vector2i(stage.actor_cell("captain")))
		and not stage._navigation.has_floor(Vector2i(wall)), "arrow-key walking stops exactly at the guild's blocked tile")
	_touch_tap(_npc_point(stage, "visitor"), 7)
	_check(_tick_on_floor(stage) and interactions.size() == 1 and interactions.back().get("service") == "visitor"
		and stage.actor_cell("captain").distance_to(stage.actor_cell("visitor")) == 1.0,
		"guild touch tap routes to an adjacent tile and preserves extra NPC metadata")
	var adjacent := stage.actor_cell("captain")
	var push := KEY_UP if stage.actor_facing("captain") == "up" else KEY_LEFT if stage.actor_facing("captain") == "left" \
		else KEY_DOWN if stage.actor_facing("captain") == "down" else KEY_RIGHT
	_send_key(push, true)
	_tick_stage(stage, 80)
	_key(push, false)
	_check(stage.actor_cell("captain") == adjacent and interactions.size() == 2,
		"an adjacent NPC blocks movement and pushing only speaks once")
	_touch_tap(_npc_point(stage, "guild_clerk"), 7)
	_check(_tick_on_floor(stage) and stage.actor_cell("captain") == Vector2(10, 6)
		and interactions.back().get("id") == "guild_clerk", "the guild clerk can be reached across the counter")
	_touch_tap(_cell_point(stage, door), 7)
	_advance(stage)
	_check(exits == [door] and not stage.is_motion_busy(), "tapping the guild exit walks back to the door before exiting")
	stage.npc_interacted.disconnect(on_npc)
	stage.door_exited.disconnect(on_exit)
	stage.play_facility_entry("market", "otto")
	stage._process(0.15)
	_send_key(KEY_D, true)
	stage._process(0.12)
	_key(KEY_D, false)
	_check(not stage.is_motion_busy() and stage.actor_cell("captain").x > 11.0,
		"a movement key can take over a facility entry before it reaches the counter")
	stage.set_free_walk_enabled(false)
	var stopped := stage.actor_cell("captain")
	_send_key(KEY_A, true)
	_tick_stage(stage, 30)
	_key(KEY_A, false)
	_check(stage.actor_cell("captain") == stopped, "disabling free walk hands control back to the host")


func _tick_stage(stage: Stage, frames: int) -> void:
	for frame in frames:
		stage._process(FRAME)


func _tick_on_floor(stage: Stage) -> bool:
	var stayed_on_floor := true
	for frame in 800:
		stage._process(FRAME)
		var cell := Vector2i(stage.actor_cell("captain").round())
		stayed_on_floor = stayed_on_floor and stage._navigation.has_floor(cell)
		if not stage.is_walking():
			return stayed_on_floor
	return false


func _cell_point(stage: Stage, cell: Vector2) -> Vector2:
	return stage._room_layer.get_global_transform_with_canvas() * stage._foot_at(cell)


func _npc_point(stage: Stage, id: String) -> Vector2:
	var sprite := stage._actors[id].sprite
	return stage._room_layer.get_global_transform_with_canvas() * (sprite.position + sprite.offset + sprite.texture.get_size() * 0.5)


func _test_interior_slots() -> void:
	var script := load("res://interior_ui/scripts/interior_view.gd") as GDScript
	if script == null or not script.can_instantiate():
		_check(false, "InteriorView compiles for stage mounting")
		return
	var interior: Control = script.new()
	root.add_child(interior)
	var stage := Stage.new()
	stage.play_facility_entry("market", "joao")
	interior.set_live_stage(stage, "交易所")
	await _settle()
	_check(stage.mode == Stage.Mode.FACILITY and stage.get_parent() == interior.active_art()
		and stage.size.is_equal_approx(interior.active_art().size) and stage.size.x > 0,
		"the facility stage fills InteriorView's room pane")
	interior.set_mode(Stage.Mode.STORY)
	_play_scene(stage, "otto_palace")
	await _settle()
	_check(stage.mode == Stage.Mode.STORY and stage.get_parent() == interior.active_art()
		and stage.size.is_equal_approx(interior.active_art().size) and stage.size.x > 0,
		"the same stage mounts and scales in InteriorView's central story pane")
	if interior.has_method("set_dialogue_visible"):
		stage.set_process(false)
		stage.play_steps([
			{"op": "look_around", "actor": "otto", "dirs": ["left", "right"], "hold": 0.25},
			{"op": "beat", "id": "story-panel-ready"},
		])
		var choices: Array[Dictionary] = []
		interior.set_story_dialogue("Guard", "The room is ready.", null, choices, false)
		await _settle()
		_check(stage.is_motion_busy() and not interior._story_dialogue.is_visible_in_tree(),
			"the mounted dialogue stays hidden during a stationary look-around")
		stage.skip_active_walk()
		await _settle()
		_check(stage.current_beat == "story-panel-ready" and interior._story_dialogue.is_visible_in_tree(),
			"the mounted dialogue is visible when the actor reaches the beat")
	interior.queue_free()
	await _settle()


func _test_port() -> void:
	var game := Game.new()
	game.location = "square"
	var ui := PortScene.instantiate() as PortUI
	ui.layout_profile = Layout.ProfileMode.S23U_TOUCH
	ui.show_building_signs = true
	root.add_child(ui)
	ui.set_process(false)
	ui.bind_live_state(Bridge.live_state(game))
	await _settle()

	_check(ui.buildings.size() == 11 and _door(ui, "tavern")["rom_slot"] == 1
		and _door(ui, "tavern")["door_cell"] == Vector2i(27, 18)
		and _door(ui, "inn")["rom_slot"] == 4 and _door(ui, "inn")["approach_cell"] == Vector2i(11, 16)
		and _door(ui, "inn")["door_cell"] == Vector2i(11, 15), "Lisbon exposes eleven distinct ROM doors")
	for tick in [3, 4, 5, 6, 16, 37, 45]:
		game.seville_tick = tick
		ui.bind_live_state(Bridge.live_state(game))
		var phase := {4: "秘宝夜", 5: "秘宝夜", 16: "白昼", 37: "黄昏"}
		_check(ui._lbl_clock_time.text == Bridge.hour_text(game)
			and ui._lbl_clock_status.text == phase.get(tick, "夜间"), "host clock tick %d reads the correct status" % tick)
	_click(ui._clock_btn.get_global_rect().get_center())
	_key(KEY_T)
	ui._clock_btn.pressed.emit()
	_check(ui._clock_btn.disabled and ui.state["clock_tick"] == 45 and game.seville_tick == 45
		and ui._lbl_clock_time.text == "22:30" and ui._lbl_clock_status.text == "夜间",
		"the bound clock absorbs mouse and keyboard without changing time")

	var actions: Array[String] = []
	ui.street_action_requested.connect(func(id: String): actions.append(id))
	var approach := Vector2i(22, 19)
	game.seville_tick = 16
	ui.bind_live_state(Bridge.live_state(game, approach + Vector2i.DOWN))
	_key(KEY_UP)
	_check(actions.is_empty() and ui.player_cell() == approach + Vector2i.DOWN,
		"an upward key press two tiles from the bank does not enter")
	_place_player(ui, approach)
	_key(KEY_UP, true)
	_key(KEY_UP, true, true)
	_key(KEY_UP, false)
	_check(actions == ["bank"] and ui.player_cell() == approach, "keyboard entry dispatches once from the approach")

	ui.show_dpad = true
	await _settle()
	var pad_point := ui._dpad_widget.get_global_rect().get_center() + Vector2(0, -38)
	_touch(pad_point, true)
	_tick_port(ui, 90)
	_touch(pad_point, false)
	_check(actions == ["bank", "bank"], "holding the virtual up button submits one entry")
	_place_player(ui, approach + Vector2i.DOWN)
	var origin := ui._world_clip.get_global_rect().get_center()
	_touch(origin, true)
	_drag(origin + Vector2(0, -40))
	_tick_port(ui, 90)
	_drag(origin)
	_tick_port(ui, 1)
	_drag(origin + Vector2(0, -40))
	_tick_port(ui, 30)
	_touch(origin + Vector2(0, -40), false)
	_check(actions == ["bank", "bank", "bank"] and ui.player_cell() == approach,
		"an Android drag walks up to the approach and enters once while still held")

	game.seville_tick = 7
	ui.bind_live_state(Bridge.live_state(game, approach))
	_key(KEY_UP)
	_check(actions.size() == 3 and ui._door_prompt_lbl.text == "银行 现已打烊"
		and ui.player_cell() == approach and ui.active_modal.is_empty(), "closed bank push stays on the street")
	_place_player(ui, approach + Vector2i.DOWN)
	ui._closed_hint_timer = 0.0
	var door := ui._world_root.get_global_transform_with_canvas() * ui._cell_center(Vector2i(22, 18))
	_touch(door, true)
	_touch(door, false)
	_tick_port(ui, 90)
	_check(actions.size() == 3 and ui._door_prompt_lbl.text == "银行 现已打烊"
		and ui.player_cell() == approach, "tapping the actual closed door walks to its approach and shows the same hint")
	ui.bind_live_state({"facility_open": {"bank": null}})
	_key(KEY_UP)
	_check(actions.size() == 4, "an unspecified opening flag leaves admission to the host")
	_test_townsfolk(ui, "Lisbon")

	game.location = "seville"
	game.seville_tick = 32
	ui.bind_live_state(Bridge.live_state(game))
	_check(ui.buildings.size() == 12 and _door(ui, "inn")["action_id"] == "door_4"
		and _door(ui, "fortune_teller")["action_id"] == "door_11"
		and _door(ui, "tavern")["action_id"] == "door_1", "Seville exposes all twelve ROM slots")
	_test_townsfolk(ui, "Seville")
	for id: String in Game.FOREIGN_TOWNS:
		game.location = id
		if Bridge.has_md_town(id) and not Bridge.town_doors(game).has("shop"):
			game.seville_tick = 4
			ui.bind_live_state(Bridge.live_state(game))
			break
	_check(ui.state["clock_tick"] == 4 and ui._lbl_clock_time.text == "02:00"
		and ui._lbl_clock_status.text == "夜间" and _door(ui, "shop").is_empty(),
		"02:00 is an ordinary night in a port without an item shop")
	ui.queue_free()
	await _settle()


func _door(ui: PortUI, id: String) -> Dictionary:
	for door: Dictionary in ui.buildings:
		if door["id"] == id:
			return door
	return {}


func _test_townsfolk(ui: PortUI, port: String) -> void:
	var blocked := true
	for building: Dictionary in ui.buildings:
		blocked = blocked and not ui._is_npc_street_cell(building["door_cell"])
		blocked = blocked and not ui._is_npc_street_cell(building["approach_cell"])
		var rect := ui._building_footprint(building)
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				blocked = blocked and not ui._is_npc_street_cell(Vector2i(x, y))
	_check(blocked, "%s excludes every door, approach and building footprint" % port)
	var street_only := true
	var layer_sorted := true
	var changed_frame := false
	var fractional_motion := false
	for i in 1200:
		ui._process(FRAME)
		var last_foot := -INF
		for actor: TextureRect in ui._actor_layer.get_children():
			var foot := actor.position.y + actor.size.y
			layer_sorted = layer_sorted and foot >= last_foot and actor.z_index == 0
			layer_sorted = layer_sorted and actor.size.is_equal_approx(Vector2(32, 32))
			last_foot = foot
		for n in ui._npc_cells.size():
			var position := ui._npc_positions[n]
			var cell := ui._cell_at(position)
			var pose := ui._npc_nodes[n].texture as AtlasTexture
			street_only = street_only and ui._is_npc_street_cell(cell) and ui._is_npc_street_cell(ui._npc_cells[n])
			street_only = street_only and not _inside_facade(ui, cell)
			fractional_motion = fractional_motion or position != ui._cell_center(cell)
			changed_frame = changed_frame or (pose != null and pose.region.position.x == 16.0)
	_check(street_only and fractional_motion and changed_frame, "%s townsfolk wander smoothly on street cells with two-frame sprites" % port)
	_check(layer_sorted and ui._actor_layer.get_index() < ui._building_overlay.get_index(),
		"%s actors share one foot-Y layer below the building plates" % port)


func _inside_facade(ui: PortUI, cell: Vector2i) -> bool:
	for building: Dictionary in ui.buildings:
		if cell in [building["door_cell"], building["approach_cell"]] or ui._building_footprint(building).has_point(cell):
			return true
	return false


func _test_host_slots() -> void:
	var scene := load("res://opening.tscn") as PackedScene
	if scene == null:
		_check(false, "opening scene loads for the host slot checks")
		return
	var game := Game.new()
	game.seville_tick = 32
	var view := scene.instantiate()
	if not view.has_method("_render"):
		view.free()
		_check(false, "opening view compiles for the host slot checks")
		return
	root.add_child(view)
	view.game = game
	view.page = "play"
	var visits := [
		["square", "inn", 4, "lisbon_room"], ["lisbon", "inn", 4, "lisbon_room"],
		["seville", "tavern", 1, "seville_room"], ["seville", "inn", 4, "seville_room"],
		["seville", "fortune_teller", 11, "seville_room"],
	]
	for visit: Array in visits:
		game.location = visit[0]
		view.street_cell = Bridge.town_doors(game)[visit[1]]["approach_cell"]
		view._render()
		await _settle()
		var ui: PortUI = view.port_ui
		var entered := ui != null and ui.try_enter_ahead(Vector2.UP)
		_check(entered and game.location == visit[3] and game.seville_slot == visit[2],
			"the existing host admits %s slot %d" % [visit[0], visit[2]])
	view.queue_free()
	await _settle()


func _place_player(ui: PortUI, cell: Vector2i) -> void:
	ui._cancel_pointer()
	ui._cancel_walk_path()
	ui.player_pos = ui._cell_center(cell)
	ui._update_world_camera(true)


func _tick_port(ui: PortUI, frames: int) -> void:
	for i in frames:
		ui._process(1.0 / 60.0)


func _settle() -> void:
	for frame in 4:
		await process_frame


func _click(point: Vector2) -> void:
	_mouse(point, 0)


func _mouse(point: Vector2, device: int) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.device = device
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		root.push_input(event, true)


func _key(code: Key, pressed := true, echo := false) -> void:
	_send_key(code, pressed, echo)
	if pressed and not echo and code not in [KEY_SPACE, KEY_UP]:
		_send_key(code, false)


func _send_key(code: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	root.push_input(event, true)


func _touch(point: Vector2, down: bool, finger := 0) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = point
	event.pressed = down
	root.push_input(event, true)


func _touch_tap(point: Vector2, finger: int) -> void:
	_touch(point, true, finger)
	_touch(point, false, finger)


func _drag(point: Vector2, finger := 0) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = point
	root.push_input(event, true)


func _barmaid_steps() -> Array:
	return [
		{"op": "place", "actor": "barmaid", "sprite": "qa_barmaid", "cell": [4, 2]},
		{"op": "place", "actor": "guest", "sprite": "qa_captain", "cell": [2, 6], "face": "right"},
		{"op": "exit_door", "actor": "barmaid", "speed": 5.0, "fade": 0.18,
			"path": [[5, 2], [6, 2], [7, 2], [8, 2], [8, 3], [8, 4], [8, 5], [8, 6],
				[8, 7], [7, 7], [6, 7], [5, 7], [5, 8]]},
		{"op": "wait", "sec": 0.3},
		{"op": "enter_door", "actor": "barmaid", "speed": 5.0, "fade": 0.18,
			"path": [[5, 8], [5, 7], [4, 7], [3, 7], [3, 6], [3, 5], [3, 4]]},
		{"op": "face", "actor": "barmaid", "face": "down"},
		{"op": "beat", "id": "barmaid-returned"},
	]


func _fixture_room(stage: Stage, room: String) -> void:
	var tavern := room == "tavern"
	var rows := ["############", "#..........#", "#..........#", "#.######...#", "#..........#",
		"#...###....#", "#...###....#", "#..........#", "#..........#", "#####.######"] if tavern else \
		["############", "#..........#", "#..........#", "#......#...#", "#.####.....#",
			"#..........#", "#..........#", "#.......#..#", "#..........#", "########.###"]
	var door := Vector2i(5, 9) if tavern else Vector2i(8, 9)
	var tile := 24
	var origin := Vector2i(9, 9)
	var dimension := Vector2i(rows[0].length(), rows.size()) * tile + origin * 2
	var image := Image.create(dimension.x, dimension.y, false, Image.FORMAT_RGBA8)
	image.fill(Color("#221e24"))
	image.fill_rect(Rect2i(Vector2i(4, 4), dimension - Vector2i(8, 8)), Color("#614c40"))
	image.fill_rect(Rect2i(Vector2i(6, 6), dimension - Vector2i(12, 12)), Color("#33272a"))
	for y in rows.size():
		for x in rows[y].length():
			var p := origin + Vector2i(x, y) * tile
			if rows[y][x] == ".":
				_paint_floor_tile(image, p, x, y, tavern)
			elif x == 0 or x == rows[y].length() - 1 or y in [0, rows.size() - 1]:
				image.fill_rect(Rect2i(p, Vector2i(tile, tile)), Color("#393037"))
				image.fill_rect(Rect2i(p + Vector2i(1, 2), Vector2i(tile - 2, 7)), Color("#59484b"))
				image.fill_rect(Rect2i(p + Vector2i(3, 11), Vector2i(tile - 6, 2)), Color("#81625a"))
			else:
				_paint_counter_tile(image, p, x, y, tavern)
	var threshold := origin + door * tile
	image.fill_rect(Rect2i(threshold + Vector2i(1, 15), Vector2i(22, 6)), Color("#5c4231"))
	image.fill_rect(Rect2i(threshold + Vector2i(1, 14), Vector2i(22, 2)), Color("#d9b46f"))
	_fixture_actor("qa_barmaid", Color("#d95745"), Color("#ffd79f"))
	_fixture_actor("qa_captain", Color("#3d92ae"), Color("#d5e8dc"))
	_fixture_actor("qa_clerk", Color("#5c8c62"), Color("#e2ba77"))
	stage._set_room({"door_cell": [door.x, door.y], "entry_walk_path": [], "tile_size": tile,
		"grid_origin_px": Vector2(origin), "walkable_bounds": {"rows": rows}}, ImageTexture.create_from_image(image))


func _paint_floor_tile(image: Image, p: Vector2i, x: int, y: int, tavern: bool) -> void:
	var rugs := not tavern and y in [6, 7, 8] and x in [3, 4, 5, 6, 7]
	if rugs:
		image.fill_rect(Rect2i(p, Vector2i(24, 24)), Color("#4c6150"))
		image.fill_rect(Rect2i(p + Vector2i(3, 3), Vector2i(18, 18)), Color("#405545"))
		image.fill_rect(Rect2i(p + Vector2i(10, 10), Vector2i(4, 4)), Color("#c2a566"))
		return
	var base := (Color("#8a5744") if tavern else Color("#696069")).lightened(float((x * 7 + y * 13) % 5) * 0.019)
	image.fill_rect(Rect2i(p, Vector2i(24, 24)), base)
	for row in [0, 8, 16]:
		image.fill_rect(Rect2i(p + Vector2i(0, row), Vector2i(24, 1)), base.darkened(0.23))
		image.fill_rect(Rect2i(p + Vector2i((x * 5 + y * 3 + row) % 12, row + 3), Vector2i(11, 1)), base.lightened(0.13))


func _paint_counter_tile(image: Image, p: Vector2i, x: int, y: int, tavern: bool) -> void:
	image.fill_rect(Rect2i(p, Vector2i(24, 24)), Color("#492f2c"))
	image.fill_rect(Rect2i(p + Vector2i(0, 2), Vector2i(24, 12)), Color("#ad7850"))
	image.fill_rect(Rect2i(p + Vector2i(0, 3), Vector2i(24, 1)), Color("#d3a269"))
	image.fill_rect(Rect2i(p + Vector2i(2, 16), Vector2i(20, 4)), Color("#734936"))
	if (x + y) % 2 == 0:
		var item := Color("#bd934d") if tavern else Color("#e9cf9f")
		image.fill_rect(Rect2i(p + Vector2i(8, 5), Vector2i(8, 6)), item)
		image.fill_rect(Rect2i(p + Vector2i(9, 6), Vector2i(5, 1)), item.lightened(0.25))


func _fixture_actor(id: String, coat: Color, trim: Color) -> void:
	if Bank.has_actor(id):
		return
	var image := Image.create(48, 96, false, Image.FORMAT_RGBA8)
	for row in 4:
		for frame in 2:
			var p := Vector2i(frame * 24, row * 24)
			var ink := Color("#2b2428")
			image.fill_rect(Rect2i(p + Vector2i(5, 21), Vector2i(14, 2)), Color("#29232a90"))
			image.fill_rect(Rect2i(p + Vector2i(7, 10), Vector2i(10, 11)), ink)
			image.fill_rect(Rect2i(p + Vector2i(5, 12), Vector2i(14, 5)), ink)
			image.fill_rect(Rect2i(p + Vector2i(8, 11), Vector2i(8, 8)), coat)
			image.fill_rect(Rect2i(p + Vector2i(6, 13), Vector2i(12, 3)), coat)
			image.fill_rect(Rect2i(p + Vector2i(8, 16), Vector2i(8, 1)), trim)
			image.fill_rect(Rect2i(p + Vector2i(8, 20 + frame), Vector2i(3, 2)), ink)
			image.fill_rect(Rect2i(p + Vector2i(13, 21 - frame), Vector2i(3, 2)), ink)
			image.fill_rect(Rect2i(p + Vector2i(8, 3), Vector2i(8, 8)), ink)
			image.fill_rect(Rect2i(p + Vector2i(9, 5), Vector2i(6, 5)), Color("#dfaa80") if row != 1 else coat.darkened(0.16))
			image.fill_rect(Rect2i(p + Vector2i(7, 4), Vector2i(10, 2)), trim)
			var eye_x := 10 if row < 3 else 13
			if row != 1:
				image.fill_rect(Rect2i(p + Vector2i(eye_x, 7), Vector2i(2, 1)), ink)
	Bank._animations[id] = Bank.slice_sheet(ImageTexture.create_from_image(image),
		{"frame_w": 24, "frame_h": 24, "idle_col": 0, "walk_cols": [0, 1], "dirs": Bank.DIRECTIONS, "fps": 10.0})


func _render_shots() -> void:
	for room: String in ["tavern", "guild"]:
		var viewport := SubViewport.new()
		viewport.size = Vector2i(942, 798)
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var matte := ColorRect.new()
		matte.color = Color("#121014")
		matte.size = Vector2(viewport.size)
		viewport.add_child(matte)
		var stage := Stage.new()
		stage.size = Vector2(viewport.size)
		viewport.add_child(stage)
		stage.set_process(false)
		_fixture_room(stage, room)
		var filename := ""
		match room:
			"tavern":
				stage.play_steps(_barmaid_steps())
				stage._process(1.35)
				_check(stage.is_motion_busy() and stage.actor_cell("barmaid").x == 8.0
					and stage.actor_cell("barmaid").y > 4.0 and stage.actor_cell("barmaid").y < 5.0,
					"tavern capture samples the real animation in the counter aisle")
				filename = "r6a-tavern-barmaid-walk.png"
			"guild":
				stage.spawn_actor("captain", "qa_captain", Vector2(4, 6), "up")
				stage.spawn_actor("clerk", "qa_clerk", Vector2(4, 3), "down")
				stage.set_free_walk_enabled(true)
				var point := _cell_point(stage, Vector2(7, 7))
				var touch := InputEventScreenTouch.new()
				touch.index = 3
				touch.pressed = true
				touch.position = point
				stage._input(touch)
				var drag := InputEventScreenDrag.new()
				drag.index = touch.index
				drag.position = point + Vector2(0, -42)
				stage._input(drag)
				stage._process(0.15)
				_check(not stage.is_motion_busy() and stage.is_walking() and stage._walk_input._drag_moved
					and stage.actor_cell("captain").y < 6.0, "guild capture samples active free walking and its brass direction ring")
				filename = "r6a-guild-freewalk.png"
		await process_frame
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		var path := SHOT_DIR.path_join(filename)
		var written := image != null and image.get_size() == viewport.size and image.save_png(path) == OK
		_check(written, "Godot rendered %s at %s" % [room, path])
		viewport.queue_free()
