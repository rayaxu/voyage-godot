extends SceneTree
## Run with Godot 4.5.2 from voyage-catalog. Use --audio-driver Dummy and omit
## --headless to check GPU readback at both resolutions and export the R4 PC battle PNG.

const OpeningScene := preload("res://opening.tscn")
const OpeningView := preload("res://opening_view.gd")
const Game := preload("res://joao_opening.gd")
const Sea := preload("res://lisbon_sea.gd")
const Battle := preload("res://naval_battle.gd")
const BattleView := preload("res://naval_battle_view.gd")
const Duel := preload("res://joao_yard_duel.gd")
const DuelView := preload("res://joao_duel_view.gd")
const InteriorTheme := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const PC := Vector2i(960, 540)
const S23U := Vector2i(1158, 540)
const BATTLE_PC_PNG := "r4-battle-pc.png"

var _viewport: SubViewport
var _gpu := false
var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	create_timer(30.0).timeout.connect(func():
		_check(false, "QA timed out")
		_finish()
	)
	_gpu = DisplayServer.get_name() != "headless"
	if _gpu:
		print("GPU: ", RenderingServer.get_video_adapter_name())
	for resolution in [S23U, PC]:
		_viewport = SubViewport.new()
		_viewport.size = resolution
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(_viewport)
		if resolution == S23U:
			await _test_sailing_hud()
			await _test_helm()
		else:
			await _test_pc_keyboard()
			await _test_pc_ports_and_drag()
		await _test_battle(resolution == S23U)
		await _test_duel(resolution == S23U)
		_viewport.free()
	_finish()


func _finish() -> void:
	print("CHECKS: ", _checks)
	print("FAILURES: ", _failures)
	quit(1 if _failures > 0 else 0)


func _mount_sailing_opening() -> OpeningView:
	var game := Game.new()
	game.location = "pier"
	game._ship = true
	game._enrico = true
	game._sailors = 20
	game.seville_tick = 24
	game.configure_campaign_flagship("coastal_caravel")
	game._set_ship_supply(0, "food", 240)
	game._set_ship_supply(0, "water", 180)
	_check(game.act("sail") and game.act("confirm_sail") and game.is_at_sea(), "first departure from Lisbon pier")
	var opening := OpeningScene.instantiate()
	opening.game = game
	opening.page = "play"
	opening.crt = false
	_mount(opening)
	return opening


func _test_sailing_hud() -> void:
	var opening := _mount_sailing_opening()
	var game: Game = opening.game
	var hud: SailingHUD = opening.hud
	var sea: Sea = opening.sea
	_check(is_instance_valid(hud) and is_instance_valid(sea), "the game mounts the HUD on the actual sea chart")
	if not is_instance_valid(hud) or not is_instance_valid(sea):
		opening.free()
		return
	sea.set_physics_process(false)
	await _settle()
	_check(not hud.log_banner.visible, "no wind report while the voyage has no observation")
	game.update_sailing_weather(sea.ship_position())
	game.sailing_weather.direction = 2
	game.sailing_weather.strength = 5
	opening.hud_bridge.push_status()
	await _settle()
	var safe := Rect2(34, 10, S23U.x - 60, S23U.y - 24)
	var limits := hud.safe_margin.get_global_rect()
	_check(hud.visible and hud.host_area == sea and safe.encloses(limits)
		and sea.get_global_rect().encloses(limits), "HUD uses the viewport safe area and the game chart's bounds")
	var status := hud.safe_margin.get_node("RootControl/TopLeftStatus") as Control
	var instruments := hud.safe_margin.get_node("RootControl/TopRightInstruments") as Control
	var banner := hud.log_banner.get_global_rect()
	_check(safe.encloses(status.get_global_rect()) and safe.encloses(instruments.get_global_rect())
		and safe.encloses(banner) and not banner.intersects(status.get_global_rect())
		and not banner.intersects(instruments.get_global_rect()), "status, wind, minimap and report stay in their own space")
	var hud_buttons := hud.safe_margin.find_children("*", "Button", true, false)
	_check_buttons(hud_buttons, 8, safe, "HUD sail and command buttons")
	var overlap: PackedStringArray = []
	for button: Button in sea.find_children("*", "Button", true, false):
		if button.is_visible_in_tree():
			for hud_button: Button in hud_buttons:
				if button.get_global_rect().intersects(hud_button.get_global_rect()):
					overlap.append("%s / %s" % [button.text, hud_button.text])
	_check(overlap.is_empty(), "sea buttons and HUD buttons have separate hit targets %s" % [overlap])
	_check(hud.btn_lookout.get_theme_color("font_color") == InteriorTheme.COL_INK
		and hud.btn_dock.get_theme_color("font_color") == InteriorTheme.COL_PAPER_HI, "HUD parchment and crimson text contrast")
	_check(hud.log_banner.visible and hud.log_label.text == "风吹向正东 · 风力 5"
		and hud.date_label.text == game.calendar_text(), "opening report and status read the voyage model")
	for label: Label in hud.safe_margin.find_children("*", "Label", true, false):
		_check(not label.text.contains("触控 HUD 已接入") and not label.text.contains("实况数据"),
			"%s contains player-facing text" % label.name)

	var viewport_to_screen := Transform2D.IDENTITY.scaled(Vector2(8.0 / 3.0, 8.0 / 3.0)).translated(Vector2(0, 20))
	var measured := Rect2(57, 6, 1050, 512)
	var physical := viewport_to_screen * measured
	_check(SailingHUD._fit_display_safe_area(safe, physical, viewport_to_screen).is_equal_approx(safe.intersection(measured)),
		"3088×1440 device pixels map safely to 1158×540 logical pixels with a screen offset")
	if _gpu:
		await _capture("航海 HUD")

	_tap(hud.btn_sail_half.get_global_rect().get_center(), true)
	_check(sea.sail_level == 1 and not sea._sailing_to_point, "emulated HUD button tap changes sail level without setting a waypoint")
	var zoom: bool = opening.hud_bridge.minimap_zoom
	_tap(hud.minimap_canvas.get_global_rect().get_center(), true)
	_check(opening.hud_bridge.minimap_zoom != zoom and not sea._sailing_to_point, "minimap taps toggle exactly once and stay off the helm")
	hud.show_log_message("瞭望手回报：海面平静。", 0.02)
	await create_timer(0.05).timeout
	_check(not hud.log_banner.visible and hud.log_label.text.is_empty(), "timed report clears and collapses")
	hud.show_log_message(" ")
	_check(not hud.log_banner.visible, "empty report keeps the chart clear")
	_check(hud_buttons.all(func(button: Button) -> bool: return button.focus_mode == Control.FOCUS_NONE),
		"#19 every SailingHUD button leaves keyboard focus available to the helm")
	_tap(hud.btn_sail_stop.get_global_rect().get_center(), true)
	_check(sea.sail_level == 0 and hud.btn_sail_stop.button_pressed, "#19 HUD stop anchors the flagship")
	var start := sea.ship_position()
	_key(KEY_A, true)
	for frame in 8: sea._physics_process(1.0 / 60.0)
	_key(KEY_A, false)
	_check(sea.ship_position().x < start.x and sea.sail_level == 2 and hud.btn_sail_full.button_pressed
		and not hud.btn_sail_stop.button_pressed and not hud.btn_sail_half.button_pressed,
		"#19 a keyboard sailing tick raises full sail in the sea and HUD after a HUD tap")
	_tap(hud.btn_dock.get_global_rect().get_center(), true)
	_check(game.location == "pier", "#19 the SailingHUD dock button returns the live voyage to Lisbon")
	await _settle()
	opening.free()


func _test_helm() -> void:
	var sea := Sea.new()
	_mount(sea)
	sea.set_physics_process(false)
	await _settle()
	var waypoint := Vector2(114.25, 361.25)
	var other_waypoint := Vector2(111.25, 365.25)
	var origin := sea._project(waypoint, sea._map_rect())
	var other := sea._project(other_waypoint, sea._map_rect())
	_check(sea._is_water(waypoint) and sea._is_water(other_waypoint), "helm checks use two real water cells")
	var emulated := InputEvent.DEVICE_ID_EMULATION
	_mouse_button(other, true, emulated)
	_check(not sea._sailing_to_point, "early emulated MouseButton does not plot a destination")
	_touch(origin, 1, true)
	_mouse_button(other, false, emulated)
	_touch(other, 2, true)
	_drag(other, 2)
	_touch(other, 2, false)
	_drag(origin + Vector2(3, 2), 1)
	_check(sea._sailing_to_point and sea._destination.is_equal_approx(waypoint), "first finger owns the waypoint through emulation, jitter and a second finger")

	var steered := origin + Vector2(-48, 0)
	_drag(steered, 1)
	_mouse_button(other, true, emulated)
	_mouse_motion(other, emulated)
	_mouse_button(other, false, emulated)
	_mouse_button(other, true)
	_mouse_button(other, false)
	var start := sea.ship_position()
	sea._step_helm(Vector2.ZERO, 0.08)
	_check(sea.ship_position().x < start.x and sea.ship_heading().is_equal_approx(Vector2.LEFT)
		and not sea._sailing_to_point, "held drag steers west despite repeated mouse input")
	steered = origin + Vector2(0, 45)
	_drag(steered, 1)
	_check(sea.ship_heading().is_equal_approx(Vector2.DOWN), "same finger can change heading again")
	_touch(steered, 1, false)
	_mouse_button(other, true)
	_mouse_button(other, false)
	start = sea.ship_position()
	sea._step_helm(Vector2.ZERO, 0.08)
	_check(sea.ship_position().y > start.y and not sea._sailing_to_point and sea.ship_heading() == Vector2.DOWN,
		"released touch keeps its course and the 250 ms guard rejects stray mouse input")

	# Compute the projected points again after moving the ship.
	origin = sea._project(waypoint, sea._map_rect())
	other = sea._project(other_waypoint, sea._map_rect())
	_touch(origin, 3, true)
	_touch(origin, 3, false, true)
	_drag(origin + Vector2(-30, 0), 3)
	_check(not sea._sailing_to_point and sea._pointer_course == Vector2.ZERO, "canceled touch cannot leave steering held")
	_tap(origin, true)
	_check(sea._sailing_to_point and sea._destination.is_equal_approx(waypoint), "short Android tap keeps its exact waypoint after release")
	# The production guard uses wall time even with --fixed-fps.
	var end_ms:=Time.get_ticks_msec()+270
	while Time.get_ticks_msec()<end_ms:
		OS.delay_msec(5)
		await process_frame
	_tap(other, false)
	_check(sea._destination.is_equal_approx(other_waypoint), "physical PC mouse works again after the touch guard")
	_test_coastal_route(sea)
	sea.free()


func _test_coastal_route(sea: Sea) -> void:
	sea.depart_from("lisbon")
	# The full 2×2 hull fits the narrow channel on its tile-aligned edge.
	for waypoint: Vector2 in [Vector2(118, 360), Vector2(115, 376), Vector2(138, 376), Vector2(138, 374.5)]:
		_tap(sea._project(waypoint, sea._map_rect()), true)
		var sailed := _run_chart_course(sea)
		_check(sailed and sea.ship_position().distance_to(waypoint) < 0.025,
			"first coastal route reaches %s by touch" % waypoint)
	var arrivals: Array[String] = []
	sea.arrived.connect(func(id: String): arrivals.append(id))
	_tap(sea._project(Sea.SEVILLE, sea._map_rect()), true)
	_check(_run_chart_course(sea) and arrivals == ["seville"] and sea.can_dock(),
		"#19 Android taps the Seville land icon and automatically docks once")


func _test_pc_keyboard() -> void:
	var opening := _mount_sailing_opening()
	var sea: Sea = opening.sea
	var game: Game = opening.game
	sea.set_physics_process(false)
	await _settle()
	var start := Vector2(113.25, 361.25)
	_check(_place_ship(sea, start), "#19 PC keyboard starts in open water")
	game.sailing_weather.period = floori((game._bank_elapsed_days * 48 + game.seville_tick) / 8.0)
	game.sailing_weather.strength = 5
	var chart_button := opening._sea_chart_button
	var chart_available := is_instance_valid(chart_button) and chart_button.is_visible_in_tree() \
		and sea.get_global_rect().encloses(chart_button.get_global_rect())
	if chart_available:
		var center := chart_button.get_global_rect().get_center()
		_mouse_motion(center, 0)
		_mouse_button(center, true)
		# Keep the focus without activating the chart window on release.
		var outside := center + Vector2(0, chart_button.size.y)
		_mouse_motion(outside, 0, MOUSE_BUTTON_MASK_LEFT)
		_mouse_button(outside, false)
	_check(chart_available and chart_button.has_focus() and not sea.dialogue_paused,
		"#19 a pointer press on the PC chart action gives it GUI focus")
	var compass := [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN,
		Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
	for keys: Array in [[KEY_A, KEY_D, KEY_W, KEY_S], [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]]:
		for direction: Vector2 in compass:
			_place_ship(sea, start)
			sea.sail_level = 0
			var chord: Array[int] = []
			if direction.x != 0:
				chord.append(keys[0] if direction.x < 0 else keys[1])
			if direction.y != 0:
				chord.append(keys[2] if direction.y < 0 else keys[3])
			var names: PackedStringArray = []
			for key in chord:
				names.append(OS.get_keycode_string(key))
				_key(key, true)
			for frame in 7: sea._physics_process(1.0 / 60.0)
			_check(sea.ship_position().is_equal_approx(start), "#19 no sub-tick displacement")
			sea._physics_process(1.0 / 60.0)
			var travel := sea.ship_position() - start
			var expected := direction.normalized()
			_check(sea.sail_level == 2 and travel.length() > 0.001 and travel.normalized().dot(expected) > 0.999
				and sea.ship_heading().is_equal_approx(expected) and chart_available and chart_button.has_focus(),
				"#19 %s raises full sail and moves %s in one sailing tick with GUI focus" % ["+".join(names), direction])
			for key in chord:
				_key(key, false)
	var released := sea.ship_position()
	for frame in 8: sea._physics_process(1.0 / 60.0)
	_check((sea.ship_position() - released).dot(sea.ship_heading()) > 0.0, "#19 neutral keys retain the last course")
	_key(KEY_X, true)
	_key(KEY_X, false)
	released = sea.ship_position()
	sea._physics_process(1.0 / 60.0)
	_check(sea.ship_position() == released and sea.sail_level == 0, "X anchors the ship")
	sea.sail_level = 0
	sea.dialogue_paused = true
	_key(KEY_W, true)
	sea._physics_process(1.0 / 60.0)
	_key(KEY_W, false)
	_check(sea.sail_level == 0 and sea.ship_position() == released, "#19 a paused dialogue keeps the helm anchored")
	sea.dialogue_paused = false
	sea.set_physics_process(true)
	_key(KEY_W, true)
	for frame in 9: await physics_frame
	_key(KEY_W, false)
	sea.set_physics_process(false)
	_check(sea.sail_level == 2 and sea.ship_position().y < released.y,
		"#19 the live physics scheduler moves the flagship after a viewport key event")
	sea.depart_from("lisbon")
	var icon := sea.get_global_transform_with_canvas() * sea._project(Sea.PORT, sea._map_rect())
	_tap(icon, false)
	_check(game.location == "pier", "#19 the PC chart's Lisbon icon returns the live voyage to port")
	await _settle()
	opening.free()


func _test_pc_ports_and_drag() -> void:
	var sea := Sea.new()
	_mount(sea)
	sea.set_physics_process(false)
	await _settle()
	var arrivals: Array[String] = []
	sea.returned_to_lisbon.connect(func(): arrivals.append("lisbon"))
	sea.arrived.connect(func(id: String): arrivals.append(id))
	sea.sail_level = 0
	_tap(sea._project(Sea.PORT, sea._map_rect()), false)
	_check(not sea._is_water(Sea.PORT) and sea.sail_level == 2 and arrivals == ["lisbon"]
		and not sea._sailing_to_point, "#19 clicking Lisbon's land icon in range immediately docks once")
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, true, true)
	_key(KEY_ENTER, false)
	_check(arrivals == ["lisbon", "lisbon"], "#19 Enter docks once with keyboard repeat")

	var offshore := Vector2(113.25, 358.25)
	_check(_place_ship(sea, offshore) and not sea.can_dock(), "#19 offshore Lisbon fixture is outside docking range")
	sea.sail_level = 0
	_tap(sea._project(Sea.PORT, sea._map_rect()), false)
	_check(sea.sail_level == 2 and sea._sailing_to_point and sea._auto_dock_port_id == 0
		and arrivals.size() == 2, "#19 offshore click raises sails and plots Lisbon's water berth")
	_check(_run_chart_course(sea) and arrivals == ["lisbon", "lisbon", "lisbon"] and sea.can_dock(),
		"#19 Lisbon auto-docks once on entering berth range")

	var west_of_iberia := Vector2(116.25, 363.25)
	_check(_place_ship(sea, west_of_iberia) and not sea._is_water(Sea.SEVILLE)
		and not sea._clear_water_segment(west_of_iberia, Sea.SEVILLE_ANCHORAGE),
		"#19 the direct route to Seville crosses the Iberian shore")
	_tap(sea._project(Sea.SEVILLE, sea._map_rect()), false)
	_check(sea._auto_dock_port_id == 1 and not sea._route.is_empty()
		and sea._destination == Sea.SEVILLE_ANCHORAGE, "#19 clicking Seville plots a water route around the coast")
	sea._physics_process(0.1)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(sea.ship_state()))
	var old_waypoint := saved.duplicate()
	old_waypoint.erase("target_port_id")
	_check(sea.restore_ship(old_waypoint) and sea._sailing_to_point and sea._auto_dock_port_id == -1,
		"#19 older saves still restore their water waypoint")
	_check(sea.restore_ship(saved) and sea._auto_dock_port_id == 1 and not sea._route.is_empty(),
		"#19 a saved automatic Seville course rebuilds the coastal detour")
	_check(_run_chart_course(sea) and arrivals.back() == "seville" and arrivals.size() == 4 and sea.can_dock(),
		"#19 the detour stays in water and docks at Seville once")

	sea.depart_from("bordeaux")
	var chart := sea._map_rect()
	var pin := sea._project(Sea.BORDEAUX, chart)
	var label := sea._port_label_rect("波尔多", pin, chart.size.x / sea._visible_chart().size.x)
	_tap(Vector2(label.end.x - 1, label.position.y + 1), false)
	_check(arrivals.back() == "bordeaux" and arrivals.size() == 5, "#19 clicking the visible Bordeaux name docks")
	sea.depart_from("pier_3")
	var berth_cell := sea.ship_position() + Vector2(0.25, 0.25)
	_tap(sea._project(berth_cell, sea._map_rect()), false)
	_check(arrivals.back() == "pier_3" and arrivals.size() == 6, "#19 regional berth clicks keep their existing docking signal")
	sea.depart_from("pier_98")
	var locked: Dictionary = Sea.PORTS.data[98]
	_tap(sea._project(Vector2(locked.x, locked.y), sea._map_rect()), false)
	_check(not sea.can_dock() and sea._auto_dock_port_id == -1 and arrivals.size() == 6,
		"#19 port clicks respect the existing Japan unlock")

	_place_ship(sea, offshore)
	var port_pin := sea._project(Sea.PORT, sea._map_rect())
	_tap(port_pin, false)
	_key(KEY_A, true)
	_check(not sea._sailing_to_point and sea._auto_dock_port_id == -1, "#19 a direction press clears auto-docking before the next tick")
	_key(KEY_A, false)
	_tap(port_pin, false)
	sea.sail_level = 0
	_mouse_button(port_pin, true)
	var drag := port_pin + Vector2(-48, 0)
	_mouse_motion(drag, 0, MOUSE_BUTTON_MASK_LEFT)
	sea._physics_process(0.08)
	_check(sea.sail_level == 2 and sea.ship_position().x < offshore.x and sea.ship_heading() == Vector2.LEFT
		and not sea._sailing_to_point and sea._auto_dock_port_id == -1 and arrivals.size() == 6,
		"#19 PC left drag takes the helm from automatic docking and raises sail")
	drag = port_pin + Vector2(0, 45)
	_mouse_motion(drag, 0, MOUSE_BUTTON_MASK_LEFT)
	var before_turn := sea.ship_position()
	sea._physics_process(0.08)
	_check(sea.ship_position().y > before_turn.y and sea.ship_heading() == Vector2.DOWN,
		"#19 the held mouse can change course continuously")
	_mouse_button(drag, false)
	var released := sea.ship_position()
	sea._physics_process(0.08)
	_check(sea.ship_position().y > released.y and arrivals.size() == 6, "#19 releasing a drag maintains the last ordered course")
	sea.sail_level = 0
	var waypoint := Vector2(111.25, 365.25)
	_tap(sea._project(waypoint, sea._map_rect()), false)
	_check(sea.sail_level == 2 and sea._sailing_to_point and sea._auto_dock_port_id == -1
		and sea._destination.is_equal_approx(waypoint), "#19 a PC water click still raises sail and sets an ordinary waypoint")
	sea.depart_from("lisbon")
	port_pin = sea._project(Sea.PORT, sea._map_rect())
	_mouse_button(port_pin, true)
	_mouse_motion(port_pin + Vector2(-48, 0), 0, MOUSE_BUTTON_MASK_LEFT)
	_mouse_button(port_pin + Vector2(-48, 0), false)
	_check(arrivals.size() == 6 and not sea._sailing_to_point, "#19 a drag started on a port icon stays at sea even in docking range")

	var villages: Array[int] = []
	sea.discoveries = Game.new().discoveries
	sea.village_landing.connect(func(id: int): villages.append(id))
	_place_ship(sea, Vector2(168.5, 272.25))
	_key(KEY_SPACE, true)
	_key(KEY_SPACE, false)
	_check(villages == [130], "#19 Space lands at the nearby village")
	sea.free()


func _place_ship(sea: Sea, point: Vector2) -> bool:
	return sea.restore_ship({"x": point.x, "y": point.y, "dx": 0, "dy": -1, "chart": Sea.CHART_VERSION})


func _run_chart_course(sea: Sea) -> bool:
	for tick in 400:
		if not sea._sailing_to_point:
			break
		sea._physics_process(0.10)
		if not sea._is_water(sea.ship_position()):
			return false
	return not sea._sailing_to_point


func _test_battle(phone: bool) -> void:
	var profile := {
		"mode": "fleet", "duel_variant": "generic", "duel_seed": 7,
		"sunset_enabled": true, "start_clock": 26,
		"player": {"cell": [7, 8], "type": "md_ship_10", "name": "圣母玛利亚号", "crew": 120, "hull": 100, "guns": 40, "ammo": 30},
		"player_escorts": [{"cell": [6, 9], "type": "nao", "name": "圣加布里埃尔号", "crew": 65, "hull": 70}],
		"enemy": {"cell": [9, 7], "type": "md_ship_20", "name": "威尼斯旗舰", "crew": 92, "hull": 90, "guns": 32, "ammo": 24},
		"enemy_escorts": [{"cell": [8, 6], "type": "flanders_galley", "name": "圣马可号", "crew": 41, "hull": 54}],
	}
	var battle := Battle.new(profile)
	var view := BattleView.new()
	_mount(view)
	var actions: Array[String] = []
	view.selected.connect(func(id: String): actions.append(id))
	view.show_battle(battle, true)
	view.set_sea_state("wave")
	await _settle()
	var bounds := _viewport.get_visible_rect()
	_check_buttons(view.find_children("*", "Button", true, false), battle.actions().size(), bounds, "naval orders")
	var fire := view.find_child("fire_0", true, false) as Button
	_check(fire != null and fire.theme_type_variation == &"CrimsonButton"
		and fire.get_theme_color("font_color") == InteriorTheme.COL_PAPER_HI, "broadside uses the shared crimson button")
	if _gpu:
		await _test_battle_render(view, battle)
	var hold := view.find_child("hold", true, false) as Button
	if hold != null:
		_tap(hold.get_global_rect().get_center(), phone)
		_tap(hold.get_global_rect().get_center(), phone)
	_check(actions == ["hold"], "naval button emits the original action once")

	view.show_battle(battle, true)
	await _settle()
	for action: Dictionary in battle.actions():
		if action.has("cell"):
			view._layout_view()
			var target := view._map.get_global_rect().position + view._project_cell(action.cell, view._view_origin, view._view_scale)
			_tap(target, phone)
			_check(actions == ["hold", action.id], "naval chart hit test emits the correct cell order once")
			break

	profile.player.cell = [0, 0]
	var retreat := Battle.new(profile)
	_check(retreat.act("retreat"), "retreat fixture reaches settlement")
	view.show_battle(retreat, true)
	await _settle()
	_check_buttons(view.find_children("*", "Button", true, false), 1, bounds, "naval settlement button")
	var settlement := view.find_child("fleet_finish", true, false) as Button
	if settlement != null:
		_tap(settlement.get_global_rect().get_center(), phone)
	_check(actions.size() == 3 and actions.back() == "fleet_finish", "settlement emits the existing fleet_finish signal payload")
	if not phone:
		await _test_full_fleet_command_dock(view, profile, actions)
	else:
		await _test_boarding_duel(view, profile, actions)
	view.free()


func _test_battle_render(view: BattleView, battle: Battle) -> void:
	var image := await _capture("海战")
	if image == null:
		return
	_check_battle_colors(image, view, battle, "battle")
	if _viewport.size == PC:
		var directory := OS.get_environment("APPDATA") if OS.has_environment("APPDATA") else "user://"
		var path := directory.path_join(BATTLE_PC_PNG)
		_check(image.save_png(path) == OK, "saved " + path)

	var crt := OpeningView.CRTMask.new()
	var material := ShaderMaterial.new()
	material.shader = OpeningView.CRT
	crt.material = material
	crt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.add_child(crt)
	crt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _settle()
	var crt_image := await _capture("海战 CRT")
	if crt_image != null:
		_check(crt_image.get_data() != image.get_data(), "CRT shader changes the battle render")
		_check_battle_colors(crt_image, view, battle, "battle CRT")
	crt.free()


func _check_battle_colors(image: Image, view: BattleView, battle: Battle, label: String) -> void:
	var chart := view._map.get_global_rect()
	var origin := chart.position + view._view_origin
	var scale_factor := view._view_scale
	var state := battle.snapshot()
	var flagship := view._project_cell(state.player.cell, origin, scale_factor)
	var water := image.get_pixelv(Vector2i(chart.position + chart.size * Vector2(0.055, 0.27)))
	var hex_center := view._project_cell(state.player.cell + Vector2i(0, -1), origin, scale_factor)
	var hex := image.get_pixelv(Vector2i(hex_center))
	_check(water.b > water.g + 0.10 and water.g > water.r + 0.08
		and hex.b > water.b + 0.045 and hex.g > water.g + 0.037,
		label + " has blue water and a lighter blue hex fill")
	var hull := image.get_pixelv(Vector2i(flagship))
	_check(hull.r > hex.r + 0.25 and hull.g > hex.g + 0.16, label + " shows the wooden flagship against blue water")
	var frame_offset := Vector2(scale_factor * 0.44, 0)
	_check(_has_marker_color(image, flagship + frame_offset, Color("#ffdc83")), label + " has a brass active-ship frame")
	var move_frame_visible := false
	for action: Dictionary in state.actions:
		if action.has("cell"):
			var point := view._project_cell(action.cell, origin, scale_factor)
			move_frame_visible = _has_marker_color(image, point + frame_offset, Color("#ecc263"))
			break
	_check(move_frame_visible, label + " has a brass movement frame")
	for ship: Dictionary in state.enemy_fleet:
		var target := view._project_cell(ship.cell, origin, scale_factor)
		_check(_has_marker_color(image, target + Vector2(scale_factor * 0.46, 0), Color("#b83428")),
			label + " has a crimson target lock on " + str(ship.name))


func _has_marker_color(image: Image, point: Vector2, expected: Color) -> bool:
	var pixel := Vector2i(point.round())
	for x in range(pixel.x - 2, pixel.x + 3):
		var difference := image.get_pixel(x, pixel.y) - expected
		if Vector3(difference.r, difference.g, difference.b).length() < 0.18:
			return true
	return false


func _test_full_fleet_command_dock(view: BattleView, profile: Dictionary, actions: Array[String]) -> void:
	# The embedded game page leaves less height than a full-window screenshot.
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(904, 424)
	profile.player.cell = [7, 8]
	var long_name := "圣".repeat(24)
	var escorts: Array[Dictionary] = []
	for index in 9:
		escorts.append({"cell": [index, 1], "name": long_name})
	profile.player_escorts = escorts
	var battle := Battle.new(profile)
	view.show_battle(battle, true)
	await _settle()
	var dock := view.find_child("CommandDock", true, false) as ScrollContainer
	var order := view.find_child("ship_1", true, false) as Button
	var hold := view.find_child("hold", true, false) as Button
	_check(dock != null and order != null and hold != null and dock.get_v_scroll_bar().visible,
		"large fleet makes the command list scroll within the embedded battle page")
	if dock == null or order == null or hold == null:
		return
	var style := order.get_theme_stylebox("normal")
	var wrapped := TextParagraph.new()
	wrapped.add_string(order.text, order.get_theme_font("font"), order.get_theme_font_size("font_size"))
	wrapped.break_flags = TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	wrapped.width = order.size.x - style.get_minimum_size().x
	_check(order.text == "指挥" + long_name and wrapped.get_line_count() > 1
		and wrapped.get_size().y + style.get_minimum_size().y <= order.size.y,
		"long ship names wrap inside their command button")
	dock.ensure_control_visible(hold)
	await _settle()
	var dock_rect := dock.get_global_rect()
	var hold_rect := hold.get_global_rect()
	_check(dock_rect.encloses(hold_rect) and view.get_global_rect().encloses(dock_rect),
		"last command scrolls fully into the embedded battle page (order %s, dock %s, page %s)"
		% [hold_rect, dock_rect, view.get_global_rect()])
	_tap(hold.get_global_rect().get_center(), false)
	_check(actions.size() == 4 and actions.back() == "hold", "scrolling preserves the last command's selection")


func _test_boarding_duel(view: BattleView, profile: Dictionary, actions: Array[String]) -> void:
	profile.player.cell = [7, 8]
	profile.enemy.cell = [8, 8]
	var boarding := Battle.new(profile)
	_check(boarding.act("challenge_flagship"), "adjacent fleet can start a deck duel through the battle model")
	view.show_battle(boarding, true)
	await _settle()
	var card := view.find_child("Card6", true, false) as Button
	if card != null:
		_tap(card.get_global_rect().get_center(), true)
	_check(actions.size() == 4 and actions.back() == "card_5", "naval duel forwards the chosen card as the original action ID")


func _test_duel(phone: bool) -> void:
	var model := Duel.new(7, {"strength": 80, "fencing": 20, "weapon": 10, "armor": 80},
		"catalina", 110, {"weapon": 10, "fencing": 8})
	_check(model.choose(0), "duel fixture starts from a real exchange")
	var view := DuelView.new()
	_mount(view)
	var chosen: Array[int] = []
	view.selected.connect(func(index: int): chosen.append(index))
	view.show_duel(model)
	await _settle()
	var bounds := _viewport.get_visible_rect()
	_check_buttons(view.find_children("Card*", "Button", true, false), 6, bounds, "attack cards")
	var card := view.find_child("Card6", true, false) as Button
	_check(card != null and card.icon != null and card.theme_type_variation == &"CrimsonButton", "attack cards use real card art and the crimson theme")
	if _gpu:
		await _capture("单挑甲板", Rect2i(300, 16, 320, 95))
	if card != null:
		_tap(card.get_global_rect().get_center(), phone)
		_tap(card.get_global_rect().get_center(), phone)
	_check(chosen == [5], "sixth card emits zero-based index exactly once")

	_check(model.choose(5), "duel advances to defense")
	view.show_duel(model)
	await _settle()
	_check_buttons(view.find_children("Card*", "Button", true, false), 6, bounds, "defense cards")
	card = view.find_child("Card1", true, false) as Button
	if card != null:
		_check(card.get_theme_color("font_color") == InteriorTheme.COL_INK, "defense card uses dark ink on shared parchment")
		_tap(card.get_global_rect().get_center(), phone)
	_check(chosen == [5, 0], "new round re-enables card selection and keeps the original index")
	view.free()


func _check_buttons(buttons: Array[Node], expected: int, bounds: Rect2, label: String) -> void:
	var problems: PackedStringArray = []
	for button: Button in buttons:
		var style := button.get_theme_stylebox("normal")
		var available_width := button.size.x - style.get_minimum_size().x
		var font := button.get_theme_font("font")
		var font_size := button.get_theme_font_size("font_size")
		if button.icon != null and button.vertical_icon_alignment == VERTICAL_ALIGNMENT_CENTER:
			available_width -= button.icon.get_width() + button.get_theme_constant("h_separation")
		if not button.is_visible_in_tree() or not bounds.encloses(button.get_global_rect()) or button.size.y < 38 \
				or font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > available_width:
			problems.append("%s %s" % [button.name, button.get_global_rect()])
	_check(buttons.size() == expected and problems.is_empty(), "%s: %d/%d buttons checked at 38 px minimum %s"
		% [label, buttons.size(), expected, problems])


func _mount(view: Control) -> void:
	_viewport.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _settle() -> void:
	for frame in 4:
		await process_frame


func _tap(point: Vector2, phone: bool) -> void:
	var device := InputEvent.DEVICE_ID_EMULATION if phone else 0
	_mouse_motion(point, device)
	_mouse_button(point, true, device)
	if phone:
		_touch(point, 0, true)
	_mouse_button(point, false, device)
	if phone:
		_touch(point, 0, false)


func _mouse_button(point: Vector2, down: bool, device := 0) -> void:
	var event := InputEventMouseButton.new()
	event.device = device
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	_viewport.push_input(event, true)


func _mouse_motion(point: Vector2, device: int, button_mask := 0) -> void:
	var event := InputEventMouseMotion.new()
	event.device = device
	event.position = point
	event.global_position = point
	event.button_mask = button_mask
	_viewport.push_input(event, true)


func _touch(point: Vector2, index: int, down: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.index = index
	event.pressed = down
	event.canceled = canceled
	_viewport.push_input(event, true)


func _drag(point: Vector2, index: int) -> void:
	var event := InputEventScreenDrag.new()
	event.position = point
	event.index = index
	_viewport.push_input(event, true)


func _key(code: Key, down: bool, repeated := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = repeated
	_viewport.push_input(event, true)


func _capture(label: String, sample := Rect2i()) -> Image:
	await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	var colors := {}
	if image != null and image.get_size() == _viewport.size:
		var region := sample if sample.has_area() else Rect2i(Vector2i.ZERO, image.get_size())
		for y in range(region.position.y, region.end.y, 19):
			for x in range(region.position.x, region.end.x, 19):
				colors[image.get_pixel(x, y)] = true
	_check(colors.size() >= 24, "%s has a populated GPU render" % label)
	return image if colors.size() >= 24 else null


func _check(ok: bool, details: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	var size_text := "%dx%d" % [_viewport.size.x, _viewport.size.y] if is_instance_valid(_viewport) else "QA"
	print("PASS  " if ok else "FAIL  ", size_text, " ", details)
