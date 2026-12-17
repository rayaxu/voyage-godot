extends SceneTree

const Sea := preload("res://lisbon_sea.gd")
const Opening := preload("res://joao_opening.gd")
const OpeningScene := preload("res://opening.tscn")
const OpeningView := preload("res://opening_view.gd")
const InteriorTheme := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Harbors := preload("res://data/md_harbors.json")
const Tiles: Image = preload("res://data/world_sea_tiles.png")
const Bridge := preload("res://uw2_core/runtime_bridge.gd")
const FleetAI := preload("res://uw2_core/fleet_ai.gd")
const FRAME := 1.0 / 60.0
const VIEW_SIZE := Vector2i(1152, 672)
const PC := Vector2i(960, 540)
const RIVER_MOUTH := Vector2(130, 376)
const SHORE_WARNING := "前方为岸线或海图边界，请转向"
const CAPTURE_DIR := "C:/Users/rayax/.gemini/antigravity/brain/72d0b791-a97c-4ea8-9811-f3f3c389018e"

var _sea: Sea
var _view: SubViewport
var _passed := 0
var _failed := 0
var _river_capture: Dictionary = {}
var _lisbon_fleet: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_view = SubViewport.new()
	_view.size = VIEW_SIZE
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	_sea = Sea.new()
	_sea.size = Vector2(VIEW_SIZE)
	_view.add_child(_sea)
	_sea.set_physics_process(false)
	_check_berths_and_saves()
	_check_cardinal_banks()
	_check_bump_dock_ports()
	_check_click_to_seville()
	_check_manual_river()
	_check_live_fleets()
	_check_contact_position()
	if "--capture" in OS.get_cmdline_user_args():
		await _capture_charts()
	await _check_live_bump_dock()
	print("PASSED ASSERTIONS: %d" % _passed)
	print("FAILURES: %d" % _failed)
	quit(int(_failed > 0))


func _check_berths_and_saves() -> void:
	_check(Harbors.data.size() == 130, "MD harbor catalog contains all 130 berths")
	for harbor: Dictionary in Harbors.data:
		var at := Vector2(harbor.berth[0], harbor.berth[1])
		_check(_sea._is_water(at) and _raw_water(at), "berth %d at %s fits over water" % [harbor.id, at])
	for at: Vector2 in [Sea.ANCHORAGE, Sea.SEVILLE_ANCHORAGE, Sea.BORDEAUX_ANCHORAGE]:
		_check(_sea._is_water(at) and _raw_water(at), "home anchorage at %s fits over water" % at)
	for at: Vector2 in [Vector2(118.95, 358.95), Vector2(140, 374.95), Vector2(140, 373.99)]:
		_check(not _sea._is_water(at) and not _raw_water(at), "fractional beaching is rejected at %s" % at)
	_check(not _sea._clear_water_segment(RIVER_MOUTH, Sea.SEVILLE_ANCHORAGE),
		"the land between two clear endpoints obstructs a direct route to Seville")
	_check(not _sea._clear_water_segment(Vector2(137.5, 376), Vector2(138.05, 374)),
		"a diagonal chord across the Seville bend clips the bank")
	_check(_sea._clear_water_segment(Vector2(2159.8, 175), Vector2(2160.2, 175)),
		"a clear swept hull crosses the longitude seam")
	_check(_place(Vector2(2159.9, 175), Vector2.RIGHT), "the helm starts just west of the longitude seam")
	_sea._advance(Vector2.RIGHT, 0.2)
	_check(_sea.ship_position().x < 0.2 and _raw_water(_sea.ship_position()), "manual sailing wraps onto clear water")
	var old_save := {"x": 118.95, "y": 358.95, "dx": 0, "dy": -1, "chart": Sea.CHART_VERSION,
		"target_x": 140.0, "target_y": 374.95}
	_check(_sea.restore_ship(old_save) and _raw_water(_sea.ship_position()) and _sea._sailing_to_point
		and _sea._destination == Vector2(140, 374), "older fractional saves recover both the hull and waypoint")
	_check(not _place(Sea.PORT), "a save whose integer hull is on Lisbon land is rejected")


func _check_cardinal_banks() -> void:
	var approaches := [
		["east", Vector2.RIGHT, Vector2(118, 358.25)],
		["south", Vector2.DOWN, Vector2(118.49, 353)],
		["west", Vector2.LEFT, Vector2(130, 375.25)],
		["north", Vector2.UP, Vector2(118.25, 375)],
	]
	for approach: Array in approaches:
		var direction: Vector2 = approach[1]
		var bank: Vector2 = approach[2]
		var clear := _place(bank - direction * 0.71, direction)
		for _frame in 40:
			_sea._step_helm(direction, FRAME)
			clear = _raw_water(_sea.ship_position()) and clear
		_check(clear and _sea.ship_position() == bank and not _raw_water(bank + direction * 0.01),
			"%s helm stops exactly at the bank with all 40 steps clear" % approach[0])
	var coast := Vector2(118, 361)
	_place(coast)
	var clear := true
	for _frame in 18:
		_sea._step_helm(Vector2(1, 1), FRAME)
		clear = _raw_water(_sea.ship_position()) and clear
	_check(clear and _sea.ship_position().x == coast.x and _sea.ship_position().y > coast.y + 0.5,
		"southeast helm slides south along the bank past Lisbon while keeping the hull clear")


func _check_bump_dock_ports() -> void:
	var prompts: Array[Array] = []
	var arrivals: Array[String] = []
	var record_prompt := func(id: int, name: String) -> void: prompts.append([id, name])
	var record_lisbon := func() -> void: arrivals.append("lisbon")
	var record_arrival := func(port: String) -> void: arrivals.append(port)
	_sea.port_dock_prompt_requested.connect(record_prompt)
	_sea.returned_to_lisbon.connect(record_lisbon)
	_sea.arrived.connect(record_arrival)
	var home_ports := [
		[Sea.ANCHORAGE, Vector2.RIGHT, 0, "里斯本"],
		[Sea.SEVILLE_ANCHORAGE, Vector2.UP, 1, "塞维利亚"],
		[Sea.BORDEAUX_ANCHORAGE, Vector2.DOWN, 27, "波尔多"],
	]
	for home: Array in home_ports:
		prompts.clear()
		var placed := _place(home[0], home[1])
		_sea._hint.text = SHORE_WARNING
		_sea._step_helm(home[1], FRAME)
		_check(placed and prompts == [[home[2], home[3]]] and _sea.ship_position() == home[0]
			and _sea._hint.text != SHORE_WARNING and _sea._bump_dock_latched,
			"steering from %s into %s prompts at the berth" % [home[0], home[3]])

	var coast := _sea.ship_position()
	_sea._step_helm(Vector2.UP, FRAME)
	_check(_sea.ship_position() != coast and not _sea._bump_dock_latched,
		"sailing away from Bordeaux clears the latch without a neutral tick")
	prompts.clear()
	_place(Sea.ANCHORAGE)
	_sea._step_helm(Vector2(1, 1), FRAME)
	_check(prompts == [[0, "里斯本"]] and _sea.ship_position() == Sea.ANCHORAGE,
		"an angled collision with Lisbon stops at the harbor before shoreline sliding")

	_sea.discoveries = Opening.new().discoveries
	var locked := _bump_approach(Sea.PORTS.data[98])
	if _check(not locked.is_empty(), "Sakai has an adjacent water approach"):
		prompts.clear()
		_place(locked[0], locked[1])
		_sea._step_helm(locked[1], FRAME)
		_sea.confirm_dock_port(98)
		_check(prompts.is_empty() and arrivals.is_empty() and _sea._hint.text == SHORE_WARNING,
			"the locked Sakai marker behaves as ordinary shoreline")
	_sea.discoveries.japan_unlocked = true
	for id in range(130,146):
		_check(not _sea._port_is_open(id),"unregistered expansion port %d remains closed"%id)
	_sea.discoveries.overseas_enabled=true
	var home_arrivals := {0: "lisbon", 1: "seville", 27: "bordeaux"}
	for port: Dictionary in Sea.PORTS.data:
		var id := int(port.id)
		var approach := _bump_approach(port)
		prompts.clear()
		arrivals.clear()
		var detected := false
		if not approach.is_empty() and _place(approach[0], approach[1]):
			_sea._step_helm(approach[1], FRAME)
			detected = prompts == [[id, port.name]] and _sea.ship_position() == approach[0]
			if detected:
				_sea.confirm_dock_port(id)
		_check(detected and arrivals == [home_arrivals.get(id, "pier_%d" % id)],
			"port %d %s responds to a manual bump and docks on confirmation" % [id, port.name])
	_sea.port_dock_prompt_requested.disconnect(record_prompt)
	_sea.returned_to_lisbon.disconnect(record_lisbon)
	_sea.arrived.disconnect(record_arrival)
	_sea.discoveries = null


func _bump_approach(port: Dictionary) -> Array[Vector2]:
	var marker := Vector2(port.x, port.y)
	for direction: Vector2 in [Vector2.RIGHT, Vector2.UP, Vector2.DOWN, Vector2.LEFT]:
		for offset in range(-1, 2):
			var berth := marker - 2.0 * direction + offset * direction.orthogonal()
			if _raw_water(berth):
				return [berth, direction]
	return []


func _check_click_to_seville() -> void:
	_check(_place(RIVER_MOUTH), "auto-sailing starts at the Guadalquivir mouth")
	var arrivals: Array[String] = []
	var prompts: Array[int] = []
	var record_arrival := func(port: String) -> void: arrivals.append(port)
	var record_prompt := func(id: int, _name: String) -> void: prompts.append(id)
	_sea.arrived.connect(record_arrival)
	_sea.port_dock_prompt_requested.connect(record_prompt)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = _sea._project(Sea.SEVILLE, _sea._map_rect())
	click.pressed = true
	_sea._gui_input(click)
	click.pressed = false
	_sea._gui_input(click)
	_check(_sea._auto_dock_port_id == 1 and _sea._destination == Sea.SEVILLE_ANCHORAGE
		and not _sea._route.is_empty(), "clicking Seville plots an A* route to its berth")
	var previous := _sea.ship_position()
	var aligned := true
	var saw_bend := false
	for i in range(_sea._route.size() - 1, -1, -1):
		var point := _sea._route[i]
		aligned = aligned and point == point.floor() and _sample_segment(previous, point)
		saw_bend = saw_bend or point == Vector2(138, 374)
		previous = point
	_check(aligned and saw_bend, "integer A* waypoints round the bend and each leg clears the raw tiles")
	var clear := true
	var steps := 0
	while _sea._sailing_to_point and steps < 600:
		previous = _sea.ship_position()
		_sea._step_helm(Vector2.ZERO, FRAME)
		var at := _sea.ship_position()
		clear = _sample_segment(previous, at) and clear
		if _river_capture.is_empty() and at.x >= 139.5 and at.y == 374.0:
			_river_capture = _sea.ship_state()
		steps += 1
	_sea.arrived.disconnect(record_arrival)
	_sea.port_dock_prompt_requested.disconnect(record_prompt)
	_check(clear and steps > 0, "%d auto-sailing steps and their swept samples stayed on water" % steps)
	_check(arrivals == ["seville"] and _sea._within_berth(1, Sea.SEVILLE_ANCHORAGE)
		and _sample_segment(_sea.ship_position(), Sea.SEVILLE_ANCHORAGE), "auto-sailing docks once on a clear approach to Seville")
	_check(prompts.is_empty(), "click-to-port sails directly into the Seville berth without a prompt")


func _check_manual_river() -> void:
	_check(_place(RIVER_MOUTH, Vector2.RIGHT), "manual sailing starts at the Guadalquivir mouth")
	var clear := true
	var steps := 0
	var passed_bend := false
	while steps < 500 and _sea.ship_position() != Sea.SEVILLE_ANCHORAGE:
		var at := _sea.ship_position()
		var direction := Vector2.RIGHT if at.x < 137.65 or at.y == 374.0 else Vector2(1, -1)
		var delta := minf(FRAME, (Sea.SEVILLE_ANCHORAGE.x - at.x) / Sea.SPEED) if at.y == 374.0 else FRAME
		_sea._step_helm(direction, delta)
		var next := _sea.ship_position()
		clear = _raw_water(next) and clear
		passed_bend = passed_bend or (next.x == 138.0 and next.y < 375.5 and next.y > 374.0)
		steps += 1
	_check(clear and passed_bend and _sea.ship_position() == Sea.SEVILLE_ANCHORAGE,
		"%d manual helm steps slide through x=138 and reach Seville with clear hulls" % steps)
	_check(_place(Vector2(138, 374.35), Vector2.RIGHT), "channel assist starts 0.35 cells off center")
	clear = true
	for _frame in 36:
		_sea._step_helm(Vector2.RIGHT, FRAME)
		clear = _raw_water(_sea.ship_position()) and clear
	_check(clear and _sea.ship_position().x > 139.0 and _sea.ship_position().y == 374.0,
		"the helm centers into the narrow channel while steering east")


func _check_live_fleets() -> void:
	var game := _depart_lisbon()
	_set_fleets(game)
	var day_zero := game._bank_elapsed_days
	var sea_day_zero := game._sea_days
	var count := 0
	var first_invalid := ""
	var best_lisbon := 12.0
	for day in 10:
		game._bank_elapsed_days = day_zero + day
		game._sea_days = sea_day_zero + day
		_sea.regular_fleet_day = game._sea_days
		for sample in Opening.DAY_TICKS * 4:
			game.seville_tick = floori(sample * 0.25)
			_sea._anchor_seconds = (sample % 4) * 0.25 * Sea.HALF_HOUR_SECONDS
			_sea.sync_fleet_navigation()
			for contact: Dictionary in game.fleet_contacts.nearby(Vector2.ZERO, game._sea_days, 2500.0, true):
				var at: Vector2 = contact.position
				count += 1
				if first_invalid.is_empty() and not _raw_water(at):
					first_invalid = "%s at %s on day %d, quarter tick %d" % [contact.id, at, day, sample]
				var distance := Sea.ANCHORAGE.distance_to(at)
				if distance > 5.0 and distance < best_lisbon and contact.affiliation in ["葡萄牙", "西班牙"]:
					best_lisbon = distance
					_lisbon_fleet = {"day": day, "sample": sample, "id": contact.id, "position": at}
	var sample_result := "%d live fleet poses fit the raw water tiles" % count
	_check(first_invalid.is_empty() and count > 79000, sample_result if first_invalid.is_empty() else first_invalid)
	_check(not _lisbon_fleet.is_empty(), "a live Iberian fleet sails close to Lisbon")
	var chart := _sea._map_rect()
	var cell := chart.size / _sea._visible_chart().size
	var anchors := {"player": _sea.ship_position(), "moving fleet": _lisbon_fleet.get("position", Sea.ANCHORAGE),
		"mission fleet": Sea.RED_SEA_ROUTE[0]}
	for ship: String in anchors:
		var at: Vector2 = anchors[ship]
		var pin := _sea._project(at, chart)
		_check(_raw_water(at) and _sea._ship_draw_rect(pin, cell) == Rect2(pin - Vector2(0, cell.y * 3.0 / 8.0), cell * 2.0),
			"%s uses a clear 2x2 anchor and the three-pixel waterline" % ship)


func _check_contact_position() -> void:
	var game := _depart_lisbon()
	_set_fleets(game)
	game.pass_sea_ticks(Opening.DAY_TICKS * 2)
	_sea._anchor_seconds = Sea.HALF_HOUR_SECONDS * 0.5
	_sea.set_regular_fleet_day(game._sea_days, true)
	var peer := "md-59"
	var pose := game.fleet_contacts.fleet_pose(peer, game._sea_days)
	if not _check(not pose.is_empty() and _raw_water(pose.position), "Ceuta's live contact has a clear hull"):
		return
	var point: Vector2 = pose.position
	var course := Vector2.ZERO
	for direction:Vector2 in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
		var start := point-direction*(FleetAI.CONTACT_RANGE+0.08)
		if _raw_water(start) and _sea._clear_water_segment(start,start+direction*0.16):
			course=direction
			break
	if not _check(course!=Vector2.ZERO,"live contact has a clear approach"): return
	var outside := point - course * (FleetAI.CONTACT_RANGE + 0.08)
	_sea.apply_ship_state({"position": outside, "heading": course, "targeted": false,
		"remainder": Sea.HALF_HOUR_SECONDS * 0.5})
	var bridge := Bridge.new()
	_check(_sea.ship_position() == outside and _raw_water(outside)
		and bridge.execute_sea_command(game, "greet", {"fleet_id": peer}, _sea).code == "out_of_range",
		"the clear Ceuta approach starts outside contact range")
	_sea._advance(course, 0.16)
	var result := bridge.execute_sea_command(game, "negotiate_battle", {"fleet_id": peer}, _sea)
	var opponent: Dictionary = result.get("battle", {}).get("opponent_fleet", {})
	# Battle serialization represents whole coordinates as JSON integers.
	var expected: Array = FleetAI.Catalog.plain([point.x, point.y])
	if _check(_raw_water(_sea.ship_position()) and result.code == "battle_ready" and opponent.get("id") == peer
		and opponent.get("position") == expected and result.has("battle_engine"),
		"the clear approach starts battle at the exact live contact coordinates"):
		var engine: Variant = result.battle_engine
		var settlement := bridge.sync_from_legacy(game, _sea)
		_check(engine.surrender().ok and engine.apply_result(settlement).ok and bridge.sync_back_to_legacy(game, settlement)
			and game.fleet_defeated, "battle settlement returns to the same fleet route")


func _check_live_bump_dock() -> void:
	var viewport := SubViewport.new()
	viewport.size = PC
	root.add_child(viewport)
	var opening := OpeningScene.instantiate() as OpeningView
	var game := _depart_lisbon()
	opening.game = game
	opening.page = "play"
	AudioServer.set_bus_mute(0, true)
	viewport.add_child(opening)
	opening.music.set_muted(false)
	opening.slots.directory = "user://r8-sea-shore-qa"
	DirAccess.make_dir_recursive_absolute(opening.slots.directory)
	var sea := opening.sea
	sea.set_physics_process(false)
	await process_frame

	var prompt := _press_helm(viewport, opening, KEY_RIGHT)
	var contact_position := sea.ship_position()
	if not _check(prompt != null and sea.dialogue_paused and sea._held_helm_keys.is_empty() and not sea._sailing_to_point,
			"bumping Lisbon in the live chart opens PortDockConfirm and pauses the released helm"):
		viewport.queue_free()
		return
	var dock := prompt.find_child("ConfirmPortDock", true, false) as Button
	var cancel := prompt.find_child("CancelPortDock", true, false) as Button
	_check(dock != null and cancel != null and dock.text == "停靠" and cancel.text == "继续航行" and dock.has_focus()
		and dock.theme_type_variation == &"CrimsonButton" and dock.get_theme_color("font_focus_color") == InteriorTheme.COL_PAPER_HI
		and cancel.get_theme_color("font_focus_color") == InteriorTheme.COL_INK,
		"the dock action has default focus and both actions use readable focus colors")
	_check(_key(viewport, KEY_RIGHT, true, true) and dock != null and dock.has_focus(),
		"repeating a held helm key preserves focus on 停靠")

	var outside := Vector2(20, PC.y / 2.0)
	var handled := _mouse_button(viewport, outside, MOUSE_BUTTON_RIGHT, true)
	_mouse_button(viewport, outside, MOUSE_BUTTON_RIGHT, false)
	_check(handled and opening._port_popup == null and not sea.dialogue_paused and game.is_at_sea(),
		"right-click outside the parchment dismisses the prompt and resumes the voyage")
	_key(viewport, KEY_RIGHT, true, true)
	sea._physics_process(FRAME)
	sea._step_helm(Vector2.RIGHT, FRAME)
	_check(opening._port_popup == null and sea._bump_dock_latched and sea.ship_position() == contact_position and contact_position.floor()==Sea.ANCHORAGE.floor(),
		"the still-held course and keyboard echo keep the ship at the berth without reopening")
	_key(viewport, KEY_RIGHT, false)
	_check(not sea._bump_dock_latched, "releasing the helm after dismissal clears the latch")

	prompt = _press_helm(viewport, opening, KEY_RIGHT)
	_check(prompt != null and sea.dialogue_paused, "a fresh eastward press reopens the dock prompt")
	_key(viewport, KEY_RIGHT, false)
	_check(not sea._bump_dock_latched and sea.dialogue_paused, "the prompt receives a helm release while still open")
	handled = _key(viewport, KEY_ESCAPE, true)
	_key(viewport, KEY_ESCAPE, false)
	_check(handled and opening._port_popup == null and not sea.dialogue_paused and game.is_at_sea(),
		"Escape cancels the prompt and resumes the voyage")

	var start := sea.get_global_transform_with_canvas() * sea._project(Sea.PORT, sea._map_rect())
	var drag := InputEventMouseMotion.new()
	drag.position = start + Vector2(40, 0)
	drag.global_position = drag.position
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	_mouse_button(viewport, start, MOUSE_BUTTON_LEFT, true)
	viewport.push_input(drag, true)
	for i in 32:
		sea._physics_process(FRAME)
		if sea.dialogue_paused: break
	prompt = opening.get_node_or_null("PortDockConfirm") as Control
	_check(prompt != null and sea.dialogue_paused and sea._bump_dock_latched and sea._pointer_course == Vector2.ZERO,
		"dragging east on the chart bumps Lisbon and releases the pointer helm")
	_mouse_button(viewport, drag.position, MOUSE_BUTTON_LEFT, false)
	_check(not sea._bump_dock_latched, "releasing the drag while the prompt is open clears the latch")
	await process_frame
	_click_popup_button(viewport, prompt, "CancelPortDock")
	_check(opening._port_popup == null and not sea.dialogue_paused and game.is_at_sea(),
		"clicking 继续航行 closes the prompt and resumes the voyage")

	prompt = _press_helm(viewport, opening, KEY_RIGHT)
	_key(viewport, KEY_RIGHT, false)
	await process_frame
	_click_popup_button(viewport, prompt, "ConfirmPortDock")
	_check(opening._port_popup == null and game.location == "pier" and opening.sea == null,
		"clicking 停靠 docks in the live Lisbon Port Office")

	for approach: Array in [["seville", KEY_UP, KEY_SPACE], ["bordeaux", KEY_DOWN, KEY_ENTER]]:
		game.location = "sea"
		opening._render()
		sea = opening.sea
		sea.set_physics_process(false)
		sea.depart_from(approach[0])
		await process_frame
		prompt = _press_helm(viewport, opening, approach[1])
		_key(viewport, approach[1], false)
		_key(viewport, approach[2], true)
		_key(viewport, approach[2], false)
		_check(prompt != null and opening._port_popup == null and game.location == approach[0] and opening.sea == null,
			"%s confirms the live %s prompt through the focused dock button" % [OS.get_keycode_string(approach[2]), approach[0]])
	opening.music.stop()
	opening.music.stream = null
	viewport.queue_free()
	await process_frame


func _press_helm(viewport: SubViewport, opening: OpeningView, key: Key) -> Control:
	_key(viewport, key, true)
	for i in 32:
		opening.sea._physics_process(FRAME)
		if opening.sea.dialogue_paused: break
	return opening.get_node_or_null("PortDockConfirm") as Control


func _key(viewport: SubViewport, key: Key, pressed: bool, echo := false) -> bool:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	event.echo = echo
	viewport.push_input(event, true)
	return viewport.is_input_handled()


func _mouse_button(viewport: SubViewport, at: Vector2, button: MouseButton, pressed: bool) -> bool:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = at
	event.global_position = at
	event.pressed = pressed
	viewport.push_input(event, true)
	return viewport.is_input_handled()


func _click_popup_button(viewport: SubViewport, popup: Control, name: String) -> void:
	var button := popup.find_child(name, true, false) as Button if is_instance_valid(popup) else null
	if _check(is_instance_valid(button) and button.is_visible_in_tree(), "%s is visible and clickable" % name):
		var at := button.get_global_rect().get_center()
		_mouse_button(viewport, at, MOUSE_BUTTON_LEFT, true)
		_mouse_button(viewport, at, MOUSE_BUTTON_LEFT, false)


func _capture_charts() -> void:
	if not _check(DisplayServer.get_name() != "headless", "GPU capture is available"):
		return
	if not _check(not _lisbon_fleet.is_empty() and not _river_capture.is_empty(), "both capture poses were reached in QA"):
		return
	var error := DirAccess.make_dir_recursive_absolute(CAPTURE_DIR)
	if not _check(error == OK, "screenshot directory is writable"):
		return
	print("GPU: %s" % RenderingServer.get_video_adapter_name())
	var game := _depart_lisbon()
	_set_fleets(game)
	game._bank_elapsed_days += _lisbon_fleet.day
	game._sea_days += _lisbon_fleet.day
	game.seville_tick = floori(_lisbon_fleet.sample * 0.25)
	_sea._anchor_seconds = (int(_lisbon_fleet.sample) % 4) * 0.25 * Sea.HALF_HOUR_SECONDS
	_sea.depart_from("lisbon")
	_sea.set_regular_fleet_day(game._sea_days, true)
	var pose := game.fleet_contacts.fleet_pose(_lisbon_fleet.id, game._sea_days)
	if not _check(pose.get("position") == _lisbon_fleet.position and _raw_water(pose.position) and pose.heading != Vector2.ZERO,
		"the Lisbon capture contains the verified live Iberian fleet"):
		return
	var lisbon := await _save_chart("r8-sea-lisbon-coast.png")
	var sail_frame := floori((game.seville_tick + _sea._anchor_seconds / Sea.HALF_HOUR_SECONDS) / 4.0) % 2
	_check(_matches_sprite(lisbon, pose.position, _sea._ship_sprite(pose.heading, sail_frame)),
		"GPU pixels place the moving fleet at its verified waterline")
	_check(_matches_sprite(lisbon, _sea.ship_position(), _sea._ship_sprite(_sea.ship_heading(), int(_sea._sail_phase))),
		"GPU pixels place the player at the same waterline")
	_sea.set_regular_fleet_day(0, false)
	_sea.voyage_model = null
	_check(_sea.restore_ship(_river_capture) and _sea.ship_position().y == 374.0 and _raw_water(_sea.ship_position()),
		"the river capture uses the centered hull from the Seville approach")
	var seville := await _save_chart("r8-sea-seville-river.png")
	_check(_matches_sprite(seville, _sea.ship_position(), _sea._ship_sprite(_sea.ship_heading(), int(_sea._sail_phase))),
		"GPU pixels place the hull on the Seville channel waterline")


func _save_chart(filename: String) -> Image:
	_sea.queue_redraw()
	await RenderingServer.frame_post_draw
	var image := _view.get_texture().get_image()
	var path := CAPTURE_DIR.path_join(filename)
	_check(image != null and not image.is_empty() and image.get_size() == VIEW_SIZE and image.save_png(path) == OK, "saved " + path)
	return image


func _matches_sprite(image: Image, at: Vector2, source: Rect2) -> bool:
	if image == null or image.is_empty():
		return false
	var chart := _sea._map_rect()
	var cell := chart.size / _sea._visible_chart().size
	var pixel_size := cell / 8.0
	var origin := _sea._project(at, chart) - Vector2(0, 3.0 * pixel_size.y)
	var sprites := Sea.SHIP_SPRITES.get_image()
	var opaque := 0
	var matched := 0
	# Fleet names can cover the upper rows. Match the hull below the label.
	for y in range(4, 16):
		for x in 16:
			var color := sprites.get_pixel(int(source.position.x) + x, int(source.position.y) + y)
			if color.a < 1.0:
				continue
			var pixel := Vector2i((origin + (Vector2(x, y) + Vector2.ONE * 0.5) * pixel_size).floor())
			if not Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel):
				return false
			opaque += 1
			matched += int(image.get_pixelv(pixel).is_equal_approx(color))
	return opaque > 0 and float(matched) / opaque >= 0.95


func _depart_lisbon() -> Opening:
	var game := Opening.new()
	game.sailing_weather.seed = 1
	for action in ["next", "next", "go_home", "accept", "yard", "take_ship", "back", "church", "recruit",
			"back", "pier", "sail", "confirm_sail"]:
		_check(game.act(action), "opening action " + action)
	game.sailing_weather.seed = 1
	game.seville_tick = Opening.FIRST_DEPARTURE_TICK
	return game


func _set_fleets(game: Opening) -> void:
	_sea.regular_fleets = game.fleet_contacts
	_sea.voyage_model = game
	_sea._anchor_seconds = 0.0
	_sea.set_regular_fleet_day(game._sea_days, true)


func _place(at: Vector2, heading := Vector2.UP) -> bool:
	return _sea.restore_ship({"x": at.x, "y": at.y, "dx": heading.x, "dy": heading.y, "chart": Sea.CHART_VERSION})


func _sample_segment(from: Vector2, to: Vector2) -> bool:
	var steps := maxi(1, ceili(from.distance_to(to) * 64.0))
	for sample in steps + 1:
		if not _raw_water(from.lerp(to, float(sample) / steps)):
			return false
	return true


func _raw_water(at: Vector2) -> bool:
	if not at.is_finite() or at.y < 0.0 or at.y + 2.0 > Tiles.get_height():
		return false
	for y in range(floori(at.y), ceili(at.y + 2.0)):
		for x in range(floori(at.x), ceili(at.x + 2.0)):
			if Tiles.get_pixel(posmod(x, Tiles.get_width()), y).r8 >= 128:
				return false
	return true


func _check(condition: bool, label: String) -> bool:
	if condition:
		_passed += 1
		print("PASS ", label)
	else:
		_failed += 1
		printerr("FAIL ", label)
	return condition
