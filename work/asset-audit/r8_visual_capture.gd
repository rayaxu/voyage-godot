extends SceneTree

const OpeningScene := preload("res://opening.tscn")
const OpeningView := preload("res://opening_view.gd")
const Game := preload("res://joao_opening.gd")
const Sea := preload("res://lisbon_sea.gd")
const InteriorTheme := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const PortLayout := preload("res://port_ui/scripts/responsive_layout.gd")
const SupplyCounter := preload("res://provision_counter.gd")
const Outfitter := preload("res://outfitter.gd")
const PC := Vector2i(960, 540)
const S23U := Vector2i(1158, 540)
const CORRIDOR := Vector2i(14, 22)
const OUTPUT_DIR := "C:/Users/rayax/.gemini/antigravity/brain/72d0b791-a97c-4ea8-9811-f3f3c389018e"

var _viewport: SubViewport
var _view: OpeningView
var _captures := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(OUTPUT_DIR) != OK:
		push_error("R8 captures require a graphical renderer and a writable output directory")
		quit(1)
		return
	create_timer(30.0).timeout.connect(func():
		push_error("R8 visual capture timed out")
		quit(1))
	print("GPU: ", RenderingServer.get_video_adapter_name())
	seed(8)
	_viewport = SubViewport.new()
	_viewport.size = PC
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view = OpeningScene.instantiate()
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.crt = false
	_view.show_dpad = false
	_view.slots.directory = "user://r8-visual-capture"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.page = "play"

	var dock_ui_only := "--dock-ui-only" in OS.get_cmdline_user_args()
	var expected := 2 if dock_ui_only else 7
	await _capture_town_and_menu(not dock_ui_only)
	if not dock_ui_only:
		await _capture_manor()
		await _capture_pier_and_equipment()
	await _capture_sea_bump_dock()

	_view.music.stop()
	_view.music.stream = null
	_viewport.queue_free()
	await _settle()
	print("CAPTURES: %d/%d" % [_captures, expected])
	print("FAILURES: ", _failures)
	quit(0 if _captures == expected and _failures == 0 else 1)


func _capture_town_and_menu(include_town: bool) -> void:
	_view.game = _lisbon_game()
	_view.street_cell = CORRIDOR
	_view._render()
	await _settle()
	if not _require(_view.port_ui != null, "the live Lisbon street mounts"):
		return
	_view.port_ui.set_process(false)
	if include_town:
		await _capture_town("r8-town-clean-pc.png")
	_viewport.size = S23U
	await _settle()
	if include_town:
		await _capture_town("r8-town-clean-s23u.png")
	var menu := await _open_menu()
	if menu != null:
		var close := menu.find_child("CloseCommandOverlay", true, false) as Button
		var grid := menu.find_child("CommandTileGrid", true, false) as GridContainer
		var tiles_fit := grid != null and _safe_area().encloses(grid.get_global_rect())
		var ink_labels := close != null and close.has_focus() and _uses_ink_states(close)
		if grid != null:
			for tile: Button in grid.get_children():
				if tile.is_visible_in_tree():
					tiles_fit = tiles_fit and tile.size.y >= 44 and absf(tile.size.x - tile.size.y * 4.0 / 3.0) <= 1
					ink_labels = ink_labels and _uses_ink_states(tile)
		var fit := _require(tiles_fit, "the S23 Ultra command grid fits its safe area with 4:3 tiles")
		if _require(ink_labels, "the focused 返回 button and all command tiles use dark ink") and fit:
			await _save_frame("r8-menu-overlay-s23u.png")
		_click(close)
	_viewport.size = PC
	await _settle()


func _capture_sea_bump_dock() -> void:
	var game := _lisbon_game()
	game.location = "pier"
	game.sailing_weather.seed = 1
	if not _require(game.act("sail") and game.act("confirm_sail"), "the captain departs from Lisbon"):
		return
	_view.game = game
	_view._render()
	var sea := _view.sea
	if not _require(sea != null and sea.ship_position() == Sea.ANCHORAGE, "the live PC chart opens off Lisbon"):
		return
	sea.set_physics_process(false)
	await _settle()
	var helm := InputEventKey.new()
	helm.keycode = KEY_RIGHT
	helm.pressed = true
	_viewport.push_input(helm, true)
	sea._physics_process(1.0 / 60.0)
	helm.pressed = false
	_viewport.push_input(helm, true)
	await _settle()
	var prompt := _view.get_node_or_null("PortDockConfirm") as Control
	if not _require(prompt != null and sea.dialogue_paused and sea.ship_position() == Sea.ANCHORAGE,
			"steering into Lisbon opens the dock confirmation on the chart"):
		return
	var titles := prompt.find_children("*", "Label", true, false)
	var heading := titles[0] as Label if not titles.is_empty() else null
	var dock := prompt.find_child("ConfirmPortDock", true, false) as Button
	var cancel := prompt.find_child("CancelPortDock", true, false) as Button
	if _require(heading != null and heading.text == "要停靠 里斯本 吗？" and dock != null and dock.has_focus()
			and dock.get_theme_color("font_focus_color") == InteriorTheme.COL_PAPER_HI and cancel != null and _uses_ink_states(cancel),
			"the Lisbon prompt shows a focused crimson dock action and an ink-colored cancel action"):
		await _save_frame("r8-sea-bump-dock-pc.png")


func _uses_ink_states(button: Button) -> bool:
	return button.get_theme_color("font_focus_color") == InteriorTheme.COL_INK \
		and button.get_theme_color("font_hover_color") == InteriorTheme.COL_INK \
		and button.get_theme_color("font_pressed_color") == InteriorTheme.COL_INK


func _capture_town(filename: String) -> void:
	var town := _view.port_ui
	var safe := _safe_area()
	var clean := town.player_cell() == CORRIDOR and town._is_player_street_cell(CORRIDOR) \
		and town._world_clip.get_global_rect().has_point(town._player_sprite.get_global_rect().get_center()) \
		and _view.find_child("VoyageRibbon", true, false) == null \
		and _view.find_child("TownShortcuts", true, false) == null and not town._cmd_box.is_visible_in_tree()
	for node_name in ["CaptainCard", "PortPlaque", "TownClockBadge", "SpeedToggleButton", "CommandMenuButton"]:
		var control := town.find_child(node_name, true, false) as Control
		clean = clean and control != null and control.is_visible_in_tree() and safe.encloses(control.get_global_rect())
	clean = clean and town._lbl_port_name.text == "里斯本" and not town._lbl_port_zone.is_visible_in_tree() \
		and town._lbl_clock_time.text == "14:30" and _view._speed_button.text == "1×"
	if _require(clean, "Lisbon shows the compact HUD and João in the (14, 22) corridor"):
		await _save_frame(filename)


func _capture_manor() -> void:
	var game := Game.new()
	game.location = "street"
	game.seville_tick = 17
	_view.game = game
	_view._render()
	_view._act("go_home")
	var stage := _view._live_stage
	if not _require(stage != null and game.location == "manor", "the street entrance mounts Ferrero Manor"):
		return
	stage.set_process(false)
	for frame in 600:
		if not stage.is_motion_busy():
			break
		stage._process(1.0 / 120.0)
	await _settle()
	var interior := _view._interior
	var line := interior._story_text_lbl
	if _require(stage._backdrop.texture.resource_path.ends_with("/manor_foyer.png")
			and stage.current_beat == "0022" and stage.has_actor("marco") and stage.actor_cell("marco") == Vector2(6, 2)
			and stage.actor_cell("joao") == Vector2(6, 3) and interior._story_dialogue.is_visible_in_tree()
			and line.get_line_count() == 2 and line.get_visible_line_count() == 2,
			"the outer foyer shows João and Marco with both lines of the greeting"):
		await _save_frame("r8-manor-foyer-pc.png")


func _capture_pier_and_equipment() -> void:
	var game := _lisbon_game()
	game._append_yard_vessel("visual-escort", "coastal_caravel",
		{"name": "海鸥号", "hull": 27, "crew": 30, "guns": 10, "movement": 3, "hold": 80})
	game._set_escort_crew(game.fleet_prizes[0], 9)
	game.inventory.assign(["刺剑", "锁子甲", "望远镜", "圣香油"])
	game.equipped_weapon = "刺剑"
	game.equipped_armor = "锁子甲"
	_view.game = game
	_view.street_cell = CORRIDOR
	_view._render()
	_view._act("pier")
	if _view._live_stage != null:
		_view._live_stage.skip_active_walk()
	await _settle()
	var interior := _view._interior
	if _require(interior != null and game.location == "pier", "the live Lisbon Port Office mounts"):
		var wing := interior.right_wing_body()
		var counter := wing.find_child("SupplyCounter", true, false) as SupplyCounter
		if _require(counter != null and wing.find_child("FleetStamp", true, false) == null,
				"the pier right wing shows provisions without a fleet stamp"):
			_click(counter._steppers[1])
			var controls: Array[Control] = [counter.water_button, counter.food_button, counter.materials_button,
				counter.ammo_button, counter.quantity, counter._maximum]
			controls.append_array(counter._presets.values())
			controls.append_array(counter._steppers.values())
			var bounds := (wing.get_parent() as ScrollContainer).get_global_rect()
			if _require(counter.quantity.value == 2 and controls.all(func(control: Control) -> bool:
					return control.is_visible_in_tree() and bounds.encloses(control.get_global_rect())),
					"all provision presets, steppers and supply tiles are fully visible"):
				await _save_frame("r8-pier-provision-pc.png")

	_view._act("back")
	await _settle()
	var menu := await _open_menu()
	if menu == null or not _click(menu.find_child("CommandEquipmentTile", true, false) as Button):
		return
	await _settle()
	var drawer := _view._street_equipment as EquipmentDrawer
	if not _require(drawer != null and drawer.is_visible_in_tree(), "the menu opens the live equipment drawer"):
		return
	var icons := drawer._items.find_children("ItemIcon", "TextureRect", true, false)
	var pack := (drawer._items.get_parent() as ScrollContainer).get_global_rect()
	if _require(drawer._slot_icons.weapon.texture == Outfitter.icon_texture(3)
			and drawer._slot_icons.armor.texture == Outfitter.icon_texture(17) and icons.size() == game.inventory.size()
			and icons.all(func(icon: TextureRect) -> bool:
				return (pack.encloses(icon.get_global_rect()) and icon.texture is AtlasTexture
					and icon.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST)),
			"equipped and carried items use the native MD icons"):
		await _save_frame("r8-equip-icons-pc.png")


func _safe_area() -> Rect2:
	var metrics := PortLayout.compute(Vector2(_viewport.size))
	return Rect2(Vector2.ZERO, Vector2(_viewport.size)).grow_individual(
		-metrics.safe_left, -metrics.safe_top, -metrics.safe_right, -metrics.safe_bottom)


func _lisbon_game() -> Game:
	var game := Game.new()
	game.location = "square"
	game.seville_tick = 29
	game._commissioned = true
	game._ship = true
	game._enrico = true
	game._tavern_gift = true
	game._visited_mother = true
	game._sailors = 20
	game.balance = 12480
	game.configure_campaign_flagship("coastal_caravel")
	game._set_ship_supply(0, "food", 240)
	game._set_ship_supply(0, "water", 180)
	game._set_ship_supply(0, "materials", 40)
	game._set_ship_supply(0, "ammo", 60)
	return game


func _open_menu() -> Control:
	if not _click(_view.find_child("CommandMenuButton", true, false) as Button):
		return null
	await _settle()
	var menu := _view.find_child("CommandOverlay", true, false) as Control
	return menu if _require(menu != null and menu.is_visible_in_tree(), "the command menu opens") else null


func _click(button: Button) -> bool:
	if not _require(button != null and button.is_visible_in_tree() and not button.disabled, "the capture control is available"):
		return false
	var point := button.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		_viewport.push_input(event, true)
	return true


func _settle() -> void:
	for frame in 5:
		await process_frame


func _save_frame(filename: String) -> void:
	await create_timer(0.22).timeout
	await RenderingServer.frame_post_draw
	var frame := _viewport.get_texture().get_image()
	var path := OUTPUT_DIR.path_join(filename)
	if _require(frame != null and not frame.is_empty() and frame.get_size() == _viewport.size
			and frame.save_png(path) == OK, "GPU writes " + filename):
		_captures += 1
		print("PASS  %s %dx%d" % [filename, frame.get_width(), frame.get_height()])


func _require(condition: bool, label: String) -> bool:
	if not condition:
		_failures += 1
		print("FAIL  ", label)
	return condition
