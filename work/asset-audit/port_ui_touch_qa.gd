extends SceneTree

## Touch side of the port UI: the brass d-pad appears on the S23U profile and
## really walks the captain, and tapping a building builds a path to its door.

const Game := preload("res://joao_opening.gd")
const Bridge := preload("res://port_ui_bridge.gd")
const PORT_UI := preload("res://port_ui/scenes/port_ui.tscn")
const Layout := preload("res://port_ui/scripts/responsive_layout.gd")

var failures := 0


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)


func _initialize() -> void:
	_run()


func _run() -> void:
	var game := Game.new()
	game.location = "square"
	game.balance = 5000
	game._sailors = 20
	game.configure_campaign_flagship("coastal_caravel")
	var ui: Control = PORT_UI.instantiate()
	root.add_child(ui)
	await process_frame
	ui.bind_live_state(Bridge.live_state(game))
	await process_frame

	ui.layout_profile = Layout.ProfileMode.PC_16_9
	ui._apply_responsive_layout()
	check(not ui._dpad_widget.visible, "PC profile hides the virtual d-pad")

	ui.layout_profile = Layout.ProfileMode.S23U_TOUCH
	ui._apply_responsive_layout()
	check(not ui._dpad_widget.visible, "S23U hands steering to the whole screen, d-pad hidden")
	ui.drag_steering = false
	ui._apply_responsive_layout()
	check(ui._dpad_widget.visible, "the brass d-pad is still available as an option")
	ui.drag_steering = true
	ui._apply_responsive_layout()

	# Drag anywhere: press, pull up, release -> the captain walks north, ring visible.
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(500, 400)
	ui._on_world_tap(press)
	check(ui._drag_active and not ui._drag_moved, "pressing the street starts a drag")
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(500, 350)
	ui._on_world_tap(motion)
	check(ui._drag_moved, "pulling upwards turns the drag into steering")
	check(ui.dpad_vec.y < -0.9, "the drag points north (%.2f)" % ui.dpad_vec.y)
	var before_drag: Vector2 = ui.player_pos
	ui._process(0.15)
	check(ui.player_pos.y < before_drag.y,
		"dragging north walks the captain (%.1f -> %.1f)" % [before_drag.y, ui.player_pos.y])
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = Vector2(500, 350)
	ui._on_world_tap(release)
	check(not ui._drag_active and ui.dpad_vec == Vector2.ZERO, "releasing stops the captain")

	# Holding up on the d-pad must walk the captain north.
	var before: Vector2 = ui.player_pos
	ui.dpad_vec = Vector2(0, -1)
	ui._process(0.15)
	ui.dpad_vec = Vector2.ZERO
	check(ui.player_pos.y < before.y,
		"holding up on the d-pad walks forward (%.1f -> %.1f)" % [before.y, ui.player_pos.y])

	# Tapping a building builds a path to its door and walks it.
	var start: Vector2 = ui.player_pos
	ui._walk_to_building("church")
	check(ui.walk_path.size() > 0, "tapping the church builds a path (%d steps)" % ui.walk_path.size())
	check(ui.auto_enter_target == "church", "the path remembers the destination")
	for i in 400:
		ui._process(0.05)
		if ui.walk_path.is_empty():
			break
	check(ui.player_pos.distance_to(start) > 4.0,
		"the captain really walks along the path (%.1f px)" % ui.player_pos.distance_to(start))

	print("----")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
