extends SceneTree

const Game := preload("res://joao_opening.gd")
const View := preload("res://opening.tscn")
const Bridge := preload("res://port_ui_bridge.gd")
const Layout := preload("res://port_ui/scripts/responsive_layout.gd")
const PortScene := preload("res://port_ui/scenes/port_ui.tscn")
const SpriteBank := preload("res://rpg_stage/actor_sprite_bank.gd")
const TALK := "qa_opening_conversation"
const NPC_TILE := Vector2i(24, 13)
const NPC_STAND := Vector2i(23, 13)
const WALK_START := Vector2i(20, 13)
const PREFS := "user://preferences.cfg"
const ROCCO_LOOK := Vector2i(26, 14)
const SUMMONS_CELL := Vector2i(23, 13)
const TAVERN_STEP := Vector2i(27, 19)
const CUTSCENE_FRAME := 1.0 / 120.0
const CAPTURE_PATH := "F:/dsh/tools/godot-appdata/r6c-rocco-lookaround-pc.png"


class OpeningConversation extends Game:
	var talks := 0

	func street_conversations() -> Dictionary:
		if location == "street":
			return {TALK: {"position": NPC_TILE, "stand": NPC_STAND, "name": "路人"}}
		return super.street_conversations()

	func act(id: String, inn_hour: int = 8, donation: int = 0, ship_name_input := "") -> bool:
		if id == TALK and location == "street":
			talks += 1
			last_receipt = "路人提醒约翰回家见父亲。"
			return true
		return super.act(id, inn_hour, donation, ship_name_input)


var failures := 0
var view: Control


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS  " if ok else "FAIL  ", label)


func _run() -> void:
	create_timer(30.0).timeout.connect(func():
		push_error("Port walk and touch QA timed out")
		quit(1)
	)
	if "--capture-town-cutscene" in OS.get_cmdline_user_args():
		await _capture_town_cutscene()
		print("FAILURES: ", failures)
		quit(1 if failures else 0)
		return
	root.size = Vector2i(3088, 1440)
	view = View.instantiate()
	root.add_child(view)
	view.slots.directory = "user://port-walk-touch-qa"
	DirAccess.make_dir_recursive_absolute(view.slots.directory)
	var game := OpeningConversation.new()
	view.game = game
	view.page = "play"
	view._render()
	await _settle_layout()
	var old_town: PortUI = view.port_ui
	var retired := [false, false]
	old_town.tree_exiting.connect(func(): retired[0] = not old_town.is_visible_in_tree() and not old_town.can_process())
	await _finish_story_page(game, "summons")
	_check(game.location == "inn_intro" and retired[0] and not is_instance_valid(old_town),
		"the Lisbon replay disables and frees the town input when the captain enters the tavern")
	var old_interior: Control = view._interior
	old_interior.tree_exiting.connect(func(): retired[1] = not old_interior.is_visible_in_tree() and not old_interior.can_process())
	await _finish_story_page(game, "inn_intro")
	await _settle_layout()
	_check(retired[1] and not is_instance_valid(old_interior), "the finished tavern scene disables and frees its first dialogue page")
	var ui: PortUI = view.port_ui
	_check(game.location == "street" and is_instance_valid(ui) and view._body.is_ancestor_of(ui),
		"Joao's actual opening sequence mounts PortUI on street")
	if not is_instance_valid(ui):
		quit(1)
		return
	ui.layout_profile = Layout.ProfileMode.S23U_TOUCH
	ui._apply_responsive_layout()
	ui.set_process(false)
	await _settle_layout()

	_test_live_sheets(ui)
	_test_touch_walk(ui)
	_test_drawer_input(ui)
	await _test_pc_mouse(ui)
	_test_animation(ui)
	await _test_dpad(ui)
	_test_town_cutscene(ui)
	await _test_opening_actions(ui, game)
	await _test_live_conversation()
	print("FAILURES: ", failures)
	quit(1 if failures else 0)


func _settle_layout() -> void:
	for frame in 5:
		await process_frame


func _advance_story() -> void:
	var advance: Button
	if is_instance_valid(view._town_dialogue):
		advance = view._town_next
	elif is_instance_valid(view._interior):
		advance = view._interior.story_actions().get_child(0)
	if is_instance_valid(advance) and advance.is_visible_in_tree():
		_tap(advance.get_global_rect().get_center())
	else:
		_confirm(true)
		_confirm(false)


func _finish_story_page(game: Game, location: String) -> void:
	for press in 35:
		_advance_story()
		await _settle_layout()
		if game.location != location:
			return


func _place_player(ui: PortUI, cell: Vector2i) -> void:
	ui._cancel_walk_path()
	ui.player_pos = ui._cell_center(cell)
	ui._update_world_camera(true)
	ui._process(0.0)


func _at_cell(ui: PortUI, cell: Vector2i) -> Vector2:
	return ui._world_root.get_global_transform_with_canvas() * ui._cell_center(cell)


func _touch(point: Vector2, pressed: bool, index := 0) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = pressed
	event.index = index
	root.push_input(event, true)


func _drag(point: Vector2, index := 0) -> void:
	var event := InputEventScreenDrag.new()
	event.position = point
	event.index = index
	root.push_input(event, true)


func _mouse_button(point: Vector2, pressed: bool, device := InputEvent.DEVICE_ID_EMULATION) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	event.device = device
	root.push_input(event, true)


func _mouse_motion(point: Vector2, device: int) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.device = device
	root.push_input(event, true)


func _tap(point: Vector2) -> void:
	_touch(point, true)
	_mouse_button(point, true)
	_touch(point, false)
	_mouse_button(point, false)


func _confirm(pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ENTER
	event.pressed = pressed
	event.echo = echo
	root.push_input(event, true)


func _test_touch_walk(ui: PortUI) -> void:
	_place_player(ui, WALK_START)
	var goal := Vector2i(17, 13)
	_tap(_at_cell(ui, goal))
	_check(ui.walk_path.size() == 3 and ui.walk_path.back() == ui._cell_center(goal),
		"a light Android tap builds the three-step BFS route to clear ground")

	var origin := _at_cell(ui, WALK_START)
	_mouse_button(origin, true)
	_check(not ui._drag_active and not ui._mouse_drag_active, "an emulated mouse press alone cannot start a world gesture")
	_touch(origin, true)
	_mouse_button(origin, true)
	_drag(origin + Vector2(9, 0))
	_check(ui._touch_input_seen and ui._drag_finger_id == 0 and not ui._mouse_drag_active
		and not ui._drag_moved and not ui._drag_ring.visible and not ui.walk_path.is_empty(),
		"a 9 px touch keeps owning the gesture and leaves the route intact")

	_drag(origin + Vector2(10, 0))
	_check(ui._drag_moved and ui.dpad_vec == Vector2.RIGHT and ui._drag_ring.visible
		and ui._drag_ring.z_index > ui._world_root.z_index and ui.walk_path.is_empty(),
		"10 logical pixels start steering, cancel BFS, and show the brass compass above the world")
	_mouse_motion(origin + Vector2(-90, 0), InputEvent.DEVICE_ID_EMULATION)
	_mouse_button(origin, false)
	_mouse_button(origin, true, 0)
	_mouse_motion(origin + Vector2(0, -90), 0)
	_touch(origin, true, 1)
	_drag(origin + Vector2(-80, 0), 1)
	_touch(origin, false, 1)
	_check(ui._drag_moved and ui.dpad_vec == Vector2.RIGHT and ui._drag_finger_id == 0,
		"marked and recent unmarked mouse events plus another finger cannot reset the drag")

	var start := ui.player_pos
	ui._process(1.0 / 120.0)
	var first := ui.player_pos
	_drag(origin + Vector2(50, 0))
	ui._process(1.0 / 120.0)
	_check(first.x > start.x and ui.player_pos.x > first.x and ui.player_pos.y == start.y
		and is_equal_approx(ui.player_pos.x - start.x, PortUI.WALK_SPEED / 60.0),
		"each 120 Hz tick advances east by a fraction of a street tile")

	var clip := ui._world_clip.get_global_rect()
	var outside := Vector2(clip.end.x + 30, origin.y)
	_drag(outside)
	var before := ui.player_pos
	ui._process(1.0 / 60.0)
	_check(ui.player_pos.x > before.x and ui.dpad_vec == Vector2.RIGHT,
		"the captured finger keeps steering beyond the world clip")
	_touch(outside, false)
	_check(ui._drag_finger_id == -1 and ui.dpad_vec == Vector2.ZERO and not ui._drag_ring.visible,
		"releasing outside the world clip still stops immediately")

	_touch(origin, true)
	_drag(origin + Vector2(0, 30))
	_check(ui.dpad_vec == Vector2.DOWN, "the next drag steers south")
	_drag(origin)
	_check(ui._drag_moved, "returning inside the dead zone keeps the drag latched")
	_touch(origin, false)
	_mouse_button(origin, true)
	_mouse_button(origin, false)
	_mouse_button(origin, true, 0)
	_mouse_button(origin, false, 0)
	var stopped := ui.player_pos
	ui._process(1.0 / 60.0)
	_check(not ui._drag_active and ui.walk_path.is_empty() and ui.player_pos == stopped,
		"lifting at a walkable cell and receiving mouse events afterward does not become a tap")

	ui.player_pos = ui._cell_center(Vector2i(20, 10)) + Vector2(8, 0)
	ui._update_world_camera(true)
	origin = _at_cell(ui, Vector2i(20, 10))
	_touch(origin, true)
	_drag(origin + Vector2(30, 20))
	var by_wall := ui.player_pos
	ui._process(1.0 / 60.0)
	_check(is_equal_approx(ui.player_pos.x, by_wall.x) and ui.player_pos.y > by_wall.y and ui.player_dir == "right",
		"a diagonal drag slides down the wall while facing its dominant east axis")
	_touch(origin + Vector2(30, 20), false)


func _test_drawer_input(ui: PortUI) -> void:
	ui.open_quick_directory()
	var clip := ui._world_clip.get_global_rect()
	var point := clip.position + Vector2(18, clip.size.y * 0.65)
	_mouse_button(point, true)
	_touch(point, true)
	_drag(point + Vector2(50, 0))
	_check(ui.active_modal == "_quicknav" and ui._drag_finger_id == -1 and not ui._drag_ring.visible,
		"a drawer press stays with the HUD when Godot delivers the mouse event first")
	_mouse_button(point, false)
	_touch(point, false)
	_check(ui.active_modal.is_empty() and ui.walk_path.is_empty(), "the drawer dismisses without starting a street walk")


func _test_pc_mouse(ui: PortUI) -> void:
	await create_timer(0.27).timeout
	_place_player(ui, WALK_START)
	var point := _at_cell(ui, WALK_START)
	_mouse_button(point, true, 0)
	_mouse_motion(point + Vector2(24, 0), 0)
	_check(ui._mouse_drag_active and ui._drag_finger_id == -1 and ui.dpad_vec == Vector2.RIGHT,
		"a real mouse owns its own drag once the 250 ms touch guard expires")
	_mouse_button(point + Vector2(24, 0), false, 0)
	_check(not ui._mouse_drag_active and ui.dpad_vec == Vector2.ZERO and ui.walk_path.is_empty(),
		"a PC mouse release stops steering without a click-to-walk")


func _test_animation(ui: PortUI) -> void:
	var sheet := ImageTexture.create_from_image(Image.create_empty(64, 64, false, Image.FORMAT_RGBA8))
	var animation := Bridge.sheet_animation(sheet, {"frame_w": 16, "frame_h": 16,
		"dirs": {"down": 0, "left": 1, "right": 2, "up": 3}, "idle_col": 0, "walk_cols": [1, 2, 3], "fps": 6})
	_check(animation.get("directions", {}).size() == 4, "the sheet loader slices all four directions")
	if animation.is_empty():
		return
	var imported: Texture2D = load("res://art/actors/joao_down.png")
	var imported_metadata := {"frame_w": 8, "frame_h": 8, "dirs": ["down", "up"], "walk_cols": [1, 4]}
	var down: Dictionary = Bridge.sheet_animation(imported, imported_metadata)["directions"]["down"]
	var idle: AtlasTexture = down["idle"]
	_check(idle.resource_path.begins_with(imported.resource_path) and down["walk"].size() == 1
		and idle == Bridge.sheet_animation(imported, imported_metadata)["directions"]["down"]["idle"],
		"atlas frames keep their source path, skip out-of-bounds columns, and share cached slices")
	var live_animations := {"walk_animation": ui._walk_animation, "npc_animation": ui._npc_animation}
	ui.bind_live_state({"walk_animation": animation, "npc_animation": animation})
	ui.player_dir = "right"
	_place_player(ui, WALK_START)
	_check(_frame_offset(ui._player_sprite) == Vector2(0, 32), "standing draws idle_col from the facing row")
	ui.dpad_vec = Vector2.RIGHT
	ui._process(1.0 / 120.0)
	_check(_frame_offset(ui._player_sprite) == Vector2(16, 32), "walking starts at the first configured column")
	for i in 23:
		ui._process(1.0 / 120.0)
	_check(_frame_offset(ui._player_sprite) == Vector2(32, 32), "walking advances the atlas column at 6 fps")
	for i in 39:
		ui._process(1.0 / 120.0)
	_check(_frame_offset(ui._player_sprite) == Vector2(16, 32), "walking wraps the configured frame sequence")
	ui.dpad_vec = Vector2.ZERO
	ui._process(1.0 / 120.0)
	_check(ui.walk_anim_t == 0.0 and _frame_offset(ui._player_sprite) == Vector2(0, 32),
		"stopping resets the animation clock and draws the idle column")

	ui._npc_positions[0] = ui._cell_center(WALK_START)
	ui._npc_cells[0] = WALK_START + Vector2i.RIGHT
	ui._npc_dirs[0] = "right"
	ui._npc_anim_times[0] = 0.0
	ui._update_npcs(0.2)
	_check(ui._npc_positions[0].distance_to(ui._cell_center(WALK_START)) < ui.tile_size
		and _frame_offset(ui._npc_nodes[0]) == Vector2(32, 32), "NPCs translate between tiles and advance their sheet frames")
	ui._update_npcs(0.5)
	_check(_frame_offset(ui._npc_nodes[0]) == Vector2(0, 32), "an arriving NPC returns to its idle frame")

	var camera_start := ui._cell_center(WALK_START)
	var camera_60 := _sample_camera(ui, camera_start, 60)
	var camera_120 := _sample_camera(ui, camera_start, 120)
	_check(camera_60.is_equal_approx(camera_120) and not is_equal_approx(camera_120.y, roundf(camera_120.y)),
		"the camera retains fractions and reaches the same point at 60 and 120 Hz")
	ui._update_player_sprite()
	var sprite_start := ui._player_sprite.position
	var fraction := Vector2(0.25, 0.375)
	ui.player_pos += fraction
	ui._update_player_sprite()
	_check((ui._player_sprite.position - sprite_start).is_equal_approx(fraction), "the captain sprite retains fractional movement")
	ui.bind_live_state(live_animations)


func _sample_camera(ui: PortUI, start: Vector2, fps: int) -> Vector2:
	ui.player_pos = start
	ui._update_world_camera(true)
	ui.player_pos.y += 64.0
	for i in int(fps * 0.1):
		ui._update_world_camera(false, 1.0 / fps)
	return ui._world_root.position


func _frame_offset(sprite: TextureRect) -> Vector2:
	var atlas := sprite.texture as AtlasTexture
	return atlas.region.position if atlas != null else Vector2(-1, -1)


func _test_live_sheets(ui: PortUI) -> void:
	if not FileAccess.file_exists("res://data/actor_sprites.json"):
		return
	if FileAccess.file_exists("res://art/actors/joao_sheet.png"):
		var captain := ui._player_sprite.texture as AtlasTexture
		_check(captain != null and captain.atlas.resource_path.ends_with("joao_sheet.png"),
			"live Joao loads the R1-A sheet from the actor catalog")
	if FileAccess.file_exists("res://art/actors/townsfolk_sheet.png"):
		var npc := ui._npc_nodes[0].texture as AtlasTexture
		_check(npc != null and npc.atlas.resource_path.ends_with("townsfolk_sheet.png"),
			"the live NPC resolves the R1-A townsfolk sheet via its npc_town legacy prefix")


func _test_dpad(ui: PortUI) -> void:
	var saved: bool = view.show_dpad
	var toggle := ui._dpad_toggle.get_global_rect().get_center()
	if saved:
		_tap(toggle)
	_check(ui._dpad_toggle.is_visible_in_tree() and not ui._dpad_widget.visible,
		"the safe-area toggle is available with the D-pad off")
	_tap(toggle)
	await _settle_layout()
	_check(ui.show_dpad and ui._dpad_widget.is_visible_in_tree() and not ui._drag_active and ui.walk_path.is_empty(),
		"a touch activates the toggle through GUI input without starting a world gesture")
	var prefs := ConfigFile.new()
	_check(prefs.load(PREFS) == OK and prefs.get_value("controls", "show_dpad", false), "the toggle saves show_dpad to preferences.cfg")
	var reopened: Control = View.instantiate()
	root.add_child(reopened)
	_check(reopened.show_dpad, "a newly mounted opening view restores the D-pad preference")
	reopened.queue_free()
	await _settle_layout()

	_place_player(ui, WALK_START)
	var pad_point := ui._dpad_widget.get_global_rect().get_center() + Vector2(0, 38)
	_touch(pad_point, true)
	_mouse_button(pad_point, true)
	var start := ui.player_pos
	ui._process(1.0 / 60.0)
	_check(ui.dpad_vec == Vector2.DOWN and ui.player_pos.y > start.y and not ui._drag_ring.visible,
		"the optional D-pad owns the touch and steers without opening the world compass")
	_touch(pad_point, false)
	_mouse_button(pad_point, false)
	_tap(toggle)
	_check(not ui._dpad_widget.visible and ui.dpad_vec == Vector2.ZERO and ui.walk_path.is_empty(),
		"switching the D-pad off hides it immediately")
	_check(prefs.load(PREFS) == OK and not prefs.get_value("controls", "show_dpad", true), "switching off updates preferences.cfg")
	if saved:
		_tap(toggle)


func _finish_walk(ui: PortUI) -> void:
	for frame in 240:
		if ui.walk_path.is_empty() or not ui.is_visible_in_tree():
			return
		ui._process(1.0 / 60.0)


func _test_town_cutscene(ui: PortUI) -> void:
	var streets: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/lisbon_streets.json"))
	var base_actor_count := ui._actor_layer.get_child_count()
	var beats: Array[String] = []
	var poses_at_beat: Array[Dictionary] = []
	var finished: Array[bool] = []
	var on_beat := func(id: String) -> void:
		beats.append(id)
		poses_at_beat.append({"pos": ui.player_pos, "face": ui.player_dir,
			"moving": ui.is_cutscene_motion_busy()})
	var on_finished := func() -> void:
		finished.append(not ui.is_cutscene_active() and ui._actor_layer.get_child_count() == base_actor_count)
	ui.cutscene_beat_reached.connect(on_beat)
	ui.cutscene_finished.connect(on_finished)

	_place_player(ui, Vector2i(20, 11))
	ui._set_walk_destination(Vector2i(17, 11))
	var camera_start := ui._world_root.position
	ui.play_town_cutscene(Bridge.joao_summons_cutscene_steps(false))
	ui.resume_cutscene_beat()
	_check(ui.is_cutscene_active() and ui.is_cutscene_motion_busy() and beats.is_empty()
		and ui.walk_path.is_empty() and not ui._safe_root.visible and not ui._door_prompt_pill.visible,
		"starting a cutscene cancels free walking and hides town prompts before the first beat")
	ui._process(CUTSCENE_FRAME)
	_check(ui._world_root.position.y < camera_start.y and ui._world_root.position.y > camera_start.y - 64.0,
		"the director eases the street camera toward a tile")

	var rocco := ui._cutscene_actors.get("rocco") as PortUI.CutsceneActor
	if rocco == null:
		_check(false, "Rocco spawns on the shared actor layer")
		ui.stop_town_cutscene()
		ui.cutscene_beat_reached.disconnect(on_beat)
		ui.cutscene_finished.disconnect(on_finished)
		return
	var looks: Array[String] = []
	var look_frames := {}
	var rocco_walk_frames := {}
	var clear_streets := true
	var simultaneous_walk := false
	var foot_order := true
	for frame in 480:
		var rocco_before := rocco.position
		var player_before := ui.player_pos
		ui._process(CUTSCENE_FRAME)
		if not beats.is_empty() or not ui.is_cutscene_active():
			break
		clear_streets = clear_streets and _on_lisbon_street(ui, streets, rocco.position)
		clear_streets = clear_streets and _on_lisbon_street(ui, streets, ui.player_pos)
		if rocco.position != rocco_before:
			rocco_walk_frames[_frame_offset(rocco.node).x] = true
			simultaneous_walk = simultaneous_walk or ui.player_pos != player_before
			foot_order = foot_order and rocco.node.get_index() > ui._player_sprite.get_index()
		if rocco.position == ui._cell_center(ROCCO_LOOK) and rocco.node.texture == SpriteBank.get_frame("rocco", rocco.facing, -1):
			if looks.is_empty() or looks.back() != rocco.facing:
				looks.append(rocco.facing)
			look_frames[rocco.facing] = int(look_frames.get(rocco.facing, 0)) + 1
	_check(simultaneous_walk and rocco_walk_frames.size() == 2 and foot_order,
		"Rocco and João walk in parallel with both Rocco sheet frames and shared foot-Y sorting")
	_check(clear_streets, "every sampled patrol and avoidance position lies on a Lisbon street")
	_check(looks == ["down", "left", "right", "up", "left"]
		and look_frames.get("left", 0) >= 41 and look_frames.get("right", 0) >= 41 and look_frames.get("up", 0) >= 41,
		"Rocco idles at the patrol mark and completes held left, right, and up looks before any beat")
	_check(beats == ["summons_call"] and poses_at_beat[0]["pos"] == ui._cell_center(SUMMONS_CELL)
		and not poses_at_beat[0]["moving"] and ui.is_cutscene_active(),
		"summons_call fires once with both actors settled and waits for the host dialogue")
	ui._process(2.0)
	ui.skip_cutscene_motion()
	_check(beats == ["summons_call"] and ui.player_cell() == SUMMONS_CELL,
		"elapsed time and motion skipping leave summons dialogue pending")

	ui.resume_cutscene_beat()
	var player_walk_frames := {}
	var smooth_walk := false
	for frame in 540:
		var before := ui.player_pos
		ui._process(CUTSCENE_FRAME)
		clear_streets = clear_streets and _on_lisbon_street(ui, streets, ui.player_pos)
		clear_streets = clear_streets and _on_lisbon_street(ui, streets, rocco.position)
		if ui.player_pos != before and ui.is_cutscene_motion_busy():
			player_walk_frames[_frame_offset(ui._player_sprite).x] = true
			smooth_walk = smooth_walk or absf(ui.player_pos.distance_to(before) - 96.0 * CUTSCENE_FRAME) < 0.001
		if beats.size() >= 2 or not ui.is_cutscene_active():
			break
	_check(smooth_walk and player_walk_frames.has(0.0) and player_walk_frames.has(16.0) and clear_streets,
		"resuming summons walks João around the buildings at sub-tile speed using both leg frames")
	_check(beats == ["summons_call", "arrive_tavern"] and poses_at_beat[1]["pos"] == ui._cell_center(TAVERN_STEP)
		and poses_at_beat[1]["face"] == "up" and not poses_at_beat[1]["moving"],
		"arrive_tavern fires centered on the tavern approach with João already facing up")
	ui.resume_cutscene_beat()
	_check(finished == [true] and ui._safe_root.visible and ui._dpad_toggle.visible
		and rocco.node.get_parent() == null, "finishing removes the temporary actor and restores the town HUD")

	var point := _at_cell(ui, TAVERN_STEP)
	var before_drag := ui.player_pos
	_touch(point, true)
	_drag(point + Vector2(-36, 0))
	ui._process(1.0 / 60.0)
	_check(ui._drag_moved and ui.player_pos.x < before_drag.x, "a fresh touch drag steers immediately after the cutscene")
	_touch(point + Vector2(-36, 0), false)
	var walk_goal := Vector2i(25, 19)
	_tap(_at_cell(ui, walk_goal))
	var queued_walk := not ui.walk_path.is_empty()
	_finish_walk(ui)
	_check(queued_walk and ui.player_pos == ui._cell_center(walk_goal), "tap-to-walk pathfinding runs again after the cutscene")

	beats.clear()
	poses_at_beat.clear()
	ui.play_town_cutscene(Bridge.joao_summons_cutscene_steps(false))
	_tap(point)
	_check(beats == ["summons_call"] and ui.player_cell() == SUMMONS_CELL and not ui.is_cutscene_motion_busy(),
		"touch and its emulated mouse events fast-forward only to summons_call")
	_tap(point)
	_check(beats == ["summons_call"] and ui.walk_path.is_empty() and not ui._drag_active,
		"another tap during dialogue cannot advance the cutscene or start free walking")
	ui.resume_cutscene_beat()
	_confirm(true)
	_confirm(true, true)
	_confirm(false)
	_check(beats == ["summons_call", "arrive_tavern"] and ui.player_cell() == TAVERN_STEP
		and ui.player_dir == "up" and finished == [true],
		"confirm fast-forwards the second walk while release and echo leave its dialogue paused")
	ui.stop_town_cutscene()
	_check(not ui.is_cutscene_active() and ui._cutscene_actors.is_empty() and finished == [true],
		"explicit stop releases actors at a paused beat without signaling story completion")
	ui.cutscene_beat_reached.disconnect(on_beat)
	ui.cutscene_finished.disconnect(on_finished)


func _on_lisbon_street(ui: PortUI, streets: Array, point: Vector2) -> bool:
	var cell := ui._cell_at(point)
	return Rect2i(0, 0, 32, streets.size()).has_point(cell) and streets[cell.y][cell.x] == "." \
		and ui._md_tiles[cell.y * ui.map_w + cell.x] < 0x50 and not ui._door_cells.has(cell)


func _capture_town_cutscene() -> void:
	if DisplayServer.get_name() == "headless":
		_check(false, "capture requires a rendered PC window")
		return
	root.size = Vector2i(960, 540)
	var game := Game.new()
	game.location = "square"
	game.seville_tick = 28
	var ui := PortScene.instantiate() as PortUI
	ui.layout_profile = Layout.ProfileMode.PC_16_9
	root.add_child(ui)
	ui.bind_live_state(Bridge.live_state(game))
	await _settle_layout()
	ui.play_town_cutscene(Bridge.joao_summons_cutscene_steps(false))
	while ui.is_cutscene_motion_busy():
		await process_frame
		var rocco := ui._cutscene_actors.get("rocco") as PortUI.CutsceneActor
		if rocco == null or rocco.position != ui._cell_center(ROCCO_LOOK) or rocco.facing != "left":
			continue
		if rocco.node.texture != SpriteBank.get_frame("rocco", "left", -1) or ui.player_cell() != SUMMONS_CELL:
			continue
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var captured := image != null and image.get_size() == Vector2i(960, 540) and image.save_png(CAPTURE_PATH) == OK
		_check(captured, "Godot PC viewport captures the left look at 960x540")
		if captured:
			print("SHOT ", CAPTURE_PATH)
		return
	_check(false, "the cutscene exposes a rendered left look before dialogue")


func _test_opening_actions(ui: PortUI, game: OpeningConversation) -> void:
	_place_player(ui, WALK_START)
	_check(ui.street_conversations.has(TALK), "the opening bridge passes the NPC position and interaction tile")
	_tap(_at_cell(ui, NPC_TILE))
	_check(ui.walk_path.size() == 3 and ui.walk_path.back() == ui._cell_center(NPC_STAND),
		"tapping the gold NPC marker routes to its stand cell")
	_finish_walk(ui)
	_check(game.talks == 1 and view.notice.contains("回家见父亲")
		and game.consume_notice().is_empty() and view.street_cell == NPC_STAND,
		"arrival invokes the opening dialogue action and preserves the captain's position")
	await _settle_layout()

	ui = view.port_ui
	ui.set_process(false)
	_check(ui._lbl_context.text == "交谈", "a nearby street conversation takes the context button")
	_tap(ui._btn_context.get_global_rect().get_center())
	_check(game.talks == 2, "the actual context button triggers the nearby dialogue")
	await _settle_layout()
	var up := InputEventKey.new()
	up.keycode = KEY_UP
	up.pressed = true
	root.push_input(up, true)
	_check(game.talks == 3, "a key press up also triggers the nearby dialogue")
	await _settle_layout()

	ui = view.port_ui
	ui.set_process(false)
	_tap(_at_cell(ui, Vector2i(24, 12)))
	_check(ui.auto_enter_target == "home" and not ui.walk_path.is_empty(), "tapping the manor facade routes to its door")
	_finish_walk(ui)
	_check(game.location == "manor" and view.port_ui == null, "the manor door sends Joao's go_home action")
	_check(ui.is_inside_tree() and not ui.is_visible_in_tree() and not ui.can_process(),
		"the old port is still in the tree during teardown and no longer receives input")
	await _settle_layout()
	_check(not is_instance_valid(ui), "the retired port is freed at the end of the frame")


func _test_live_conversation() -> void:
	var game := Game.new()
	game.location = "port_29"
	game.seville_tick = 16
	view.game = game
	view.street_cell = Vector2i(5, 16)
	view._render()
	await _settle_layout()
	var ui: PortUI = view.port_ui
	_check(is_instance_valid(ui) and ui.port_id == "port_29" and ui.street_conversations.has("street_permit_tip"),
		"the foreign port uses its own street grid and the game's live NPC action")
	if not is_instance_valid(ui):
		return
	ui.set_process(false)
	_tap(_at_cell(ui, Vector2i(3, 16)))
	_finish_walk(ui)
	_check(view.notice.contains("免税证") and game.consume_notice().is_empty()
		and view.street_cell == Vector2i(2, 16),
		"the real permit-tip NPC is reached and executes the model dialogue")
