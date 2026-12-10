extends SceneTree

const Bank := preload("res://rpg_stage/actor_sprite_bank.gd")
const Stage := preload("res://rpg_stage/rpg_stage.gd")
const Choreography := preload("res://rpg_stage/opening_choreography.gd")
const Bridge := preload("res://port_ui_bridge.gd")
const Game := preload("res://joao_opening.gd")
const Opening := preload("res://opening.tscn")
const Interior := preload("res://interior_ui/scripts/interior_view.gd")
const PortScene := preload("res://port_ui/scenes/port_ui.tscn")
const Layout := preload("res://port_ui/scripts/responsive_layout.gd")
const SHOT_DIR := "F:/dsh/tools/godot-appdata"
const ACTORS := ["joao", "ali", "otto", "catalina", "pietro", "ernst",
	"rocco", "lucia", "leon", "carlota", "enrico", "king", "matthew", "franco",
	"camillo", "staten", "salim", "proprietor", "guard", "sailor", "merchant",
	"townsfolk", "marco", "mercator", "ezequiel", "gilbert"]
const ROOMS := ["manor", "palace", "tavern", "market", "shipyard",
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
	_test_opening_library(stage)
	_test_parallel_and_wait(stage)
	stage.queue_free()
	await _test_interior_slots()
	await _test_port()
	await _test_host_slots()
	if DisplayServer.get_name() != "headless":
		await _render_shots()
	else:
		print("PC captures require the Godot GL renderer.")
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
			and stage._room_layer.scale.x == floorf(stage._room_layer.scale.x),
			"%s loads the original room with nearest-neighbor integer scaling" % room)
		var cast: Array = Choreography.facility_setup(room)["npc_spots"]
		var landing: Array = info.get("interaction_walk_path", info["entry_walk_path"]).back()
		arrivals[0] = 0
		stage.play_facility_entry(room, "joao")
		_check(stage.actor_cell("captain") == _point(info["door_cell"])
			and _cast_present(stage, cast), "%s starts on the door tile with its room cast" % room)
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
		if not stage.is_walking():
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
	_check(stage.actor_cell("joao") == Vector2(5, 13)
		and stage.actor_cell("duke_ferreiro") == Vector2(5, 3) and not stage.has_actor("rocco"),
		"the manor starts on the measured carpet entrance before Rocco appears")
	stage.skip_active_walk()
	_check(beats.back() == "joao.manor.duke" and stage.actor_cell("joao") == Vector2(5, 8),
		"João reaches the duke's audience tile")
	stage.resume_beat()
	_check(stage.is_walking() and stage.has_actor("rocco"), "Rocco appears only after the duke's briefing")
	stage.skip_active_walk()
	_check(beats.back() == "joao.manor.rocco" and stage.actor_cell("rocco") == Vector2(5, 4)
		and stage.actor_facing("rocco") == "up" and _stage_depth_sorted(stage),
		"Rocco reaches his measured anchor and the manor cast is ordered by foot Y")
	stage.resume_beat()
	stage.skip_active_walk()
	_check(beats.back() == "joao.manor.departure" and not stage.has_actor("rocco")
		and stage.actor_cell("joao") == Vector2(5, 13), "parallel exit stops at the departure dialogue")
	stage.resume_beat()
	_check(stage.current_beat.is_empty() and beats.size() == 5, "the five João dialogue gates emit once each")
	stage.beat_reached.disconnect(on_beat)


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
				if stage.is_walking():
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
			"place":
				if not Bank.has_actor(step["sprite"]) or not _valid_cell(step["cell"], rows):
					return false
				cast[id] = step["cell"]
			"face", "remove":
				if not cast.has(id):
					return false
				if step["op"] == "remove":
					cast.erase(id)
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
	_key(KEY_SPACE, true)
	stage._process(0.1)
	_check(stage.actor_cell("b") == Vector2(8, 9) and stage.current_beat.is_empty(),
		"confirmation completes the walks and preserves the scripted wait")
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


func _test_interior_slots() -> void:
	var interior := Interior.new()
	root.add_child(interior)
	var stage := Stage.new()
	stage.play_facility_entry("market", "joao")
	interior.set_live_stage(stage, "交易所")
	await _settle()
	_check(stage.mode == Stage.Mode.FACILITY and stage.get_parent() == interior.active_art()
		and stage.size.is_equal_approx(interior.active_art().size) and stage.size.x > 0,
		"the facility stage fills InteriorView's room pane")
	interior.set_mode(Interior.Mode.STORY)
	_play_scene(stage, "otto_palace")
	await _settle()
	_check(stage.mode == Stage.Mode.STORY and stage.get_parent() == interior.active_art()
		and stage.size.is_equal_approx(interior.active_art().size) and stage.size.x > 0,
		"the same stage mounts and scales in InteriorView's central story pane")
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
	var game := Game.new()
	game.seville_tick = 32
	var view := Opening.instantiate()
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
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		root.push_input(event, true)


func _key(code: Key, pressed := true, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	root.push_input(event, true)
	if pressed and not echo and code not in [KEY_SPACE, KEY_UP]:
		_key(code, false)


func _touch(point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = down
	root.push_input(event, true)


func _drag(point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.position = point
	root.push_input(event, true)


func _render_shots() -> void:
	for room: String in ["manor", "palace", "tavern", "market"]:
		var info := Choreography.room_definition(room)
		var viewport := SubViewport.new()
		viewport.size = Vector2i(info["width_px"], info["height_px"]) * 3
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
		match room:
			"manor":
				_play_scene(stage, "joao_manor")
				stage.skip_active_walk()
				stage.resume_beat()
				stage.skip_active_walk()
			"palace":
				_play_scene(stage, "otto_palace")
				stage.skip_active_walk()
			"tavern":
				_play_scene(stage, "joao_tavern")
				stage.skip_active_walk()
				stage.resume_beat()
				stage.skip_active_walk()
			"market":
				stage.play_facility_entry("market", "joao")
				_advance(stage)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		var path := SHOT_DIR.path_join("r2b-stage-%s.png" % room)
		var written := image != null and image.get_size() == viewport.size and image.save_png(path) == OK
		_check(written, "Godot rendered %s at %s" % [room, path])
		viewport.queue_free()
