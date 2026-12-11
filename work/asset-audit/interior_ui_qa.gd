extends SceneTree

const View := preload("res://opening.tscn")
const Game := preload("res://joao_opening.gd")
const Interior := preload("res://interior_ui/scripts/interior_view.gd")
const InteriorTheme := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Profiles := preload("res://captain_profiles.gd")
const Player := preload("res://story_player.gd")
const Portraits := preload("res://character_portraits.gd")
const Duel := preload("res://joao_yard_duel.gd")
const Battle := preload("res://naval_battle.gd")
const RoomStage := preload("res://rpg_stage/rpg_stage.gd")
const Choreography := preload("res://rpg_stage/opening_choreography.gd")
const Music := preload("res://voyage_music.gd")
const MarketPanelScript := preload("res://interior_ui/scripts/market_panel.gd")
const OfficerPanelScript := preload("res://interior_ui/scripts/officer_assignment_panel.gd")
const ShipyardPanelScript := preload("res://interior_ui/scripts/shipyard_menu_panel.gd")
const SupplyCounter := preload("res://provision_counter.gd")
const PortBridge := preload("res://port_ui_bridge.gd")
const TILE_CAPTURE_DIR := "F:/dsh/tools/godot-appdata"
const OLD_MENU_COLORS := [Color("#102a35"), Color("#24434d")]

var failures := 0
var assertions := 0
var profile := ""
var safe := Rect2()
var view: Control
var _capture_tiles := false
var _capture_compact := false
var _max_stage_offset := 0.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(35.0).timeout.connect(func():
		push_error("Interior UI QA did not complete")
		quit(1)
	)
	check(ProjectSettings.get_setting("display/window/stretch/aspect") == "expand", "canvas stretches by expansion")
	test_portrait_sources()
	var rendered := DisplayServer.get_name() != "headless"
	var capture_dir := ""
	var crt_capture_dir := ""
	for arg in OS.get_cmdline_user_args():
		if arg == "--r6tile-capture":
			_capture_tiles = true
		if arg == "--r7c-capture":
			_capture_compact = true
		if arg.begins_with("--opening-capture-dir="):
			capture_dir = arg.trim_prefix("--opening-capture-dir=")
		if arg.begins_with("--crt-capture-dir="):
			crt_capture_dir = arg.trim_prefix("--crt-capture-dir=")
	if not rendered and (_capture_tiles or _capture_compact or not capture_dir.is_empty() or not crt_capture_dir.is_empty()):
		push_error("Opening screenshots require a rendering driver")
		quit(1)
		return
	var profiles := [
		[Vector2i(960, 540), Vector2(960, 540), Vector4.ZERO],
		[Vector2i(3088, 1440), Vector2(1158, 540), Vector4(34, 10, 26, 14)],
	]
	for layout: Array in profiles:
		profile = "%dx%d" % [layout[1].x, layout[1].y]
		_max_stage_offset = 0.0
		root.size = Vector2i(layout[1]) if rendered else layout[0]
		await settle_layout()
		var viewport := root.get_visible_rect().size
		check(viewport.is_equal_approx(layout[1]), "logical viewport %s expands from %s" % [viewport, root.size])
		var margins: Vector4 = layout[2]
		safe = Rect2(Vector2(margins.x, margins.y), viewport - Vector2(margins.x + margins.z, margins.y + margins.w))
		view = View.instantiate()
		root.add_child(view)
		var prefs := ConfigFile.new()
		prefs.load("user://display.cfg")
		check(view.crt == (prefs.get_value("display", "crt", true) == true), "CRT defaults on and honors a saved preference")
		view.slots.directory = "user://interior-ui-qa"
		DirAccess.make_dir_recursive_absolute(view.slots.directory)
		await test_opening_pages(capture_dir, crt_capture_dir)
		view.page = "play"
		await _test_audience_layout()
		await test_story_input()
		await test_story_choices()
		await test_manor_dialogue()
		await test_lucia_cue()
		await _test_market_layout(crt_capture_dir)
		await _test_facility_layouts()
		if profile == "960x540":
			await test_inn_sleep_transition(rendered)
		await test_regional_hosts()
		await test_other_play_views(margins.x > 0)
		print("MAX FACILITY CENTER OFFSET ", profile, " = %.2f px" % _max_stage_offset)
		view.queue_free()
		await settle_layout()
	print("ASSERTIONS: ", assertions)
	print("FAILURES: ", failures)
	quit(1 if failures else 0)


func check(ok: bool, description: String) -> void:
	assertions += 1
	if not ok:
		failures += 1
	print("PASS  " if ok else "FAIL  ", profile, " ", description)


func settle_layout() -> void:
	for frame in 5:
		await process_frame


func within(node: Control) -> bool:
	if not is_instance_valid(node) or not node.is_visible_in_tree():
		return false
	if not safe.grow(1).encloses(node.get_global_rect()):
		print("Outside safe area: ", node.name, " ", node.get_global_rect(), " vs ", safe)
		return false
	return true


func separated(a: Control, b: Control) -> bool:
	return not a.get_global_rect().intersects(b.get_global_rect())


func click_at(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		root.push_input(event, true)


func open_command_overlay() -> Control:
	var menu := view.find_child("CommandMenuButton", true, false) as Button
	if menu == null or not menu.is_visible_in_tree() or menu.disabled:
		return null
	click_at(menu.get_global_rect().get_center())
	await settle_layout()
	return view.find_child("CommandOverlay", true, false) as Control


func press_command_tile(node_name: String) -> void:
	var overlay := await open_command_overlay()
	var tile := overlay.find_child(node_name, true, false) as Button if overlay != null else null
	if tile == null or not tile.is_visible_in_tree() or tile.disabled:
		check(false, "the command menu offers " + node_name)
		return
	click_at(tile.get_global_rect().get_center())
	await settle_layout()


func check_facility_commands() -> void:
	var overlay := await open_command_overlay()
	var fits := overlay != null
	var close: Button
	if overlay != null:
		for command in ["Crew", "Officers", "Save", "Display", "Title", "Equipment"]:
			var button := overlay.find_child("Command%sTile" % command, true, false) as Button
			fits = fits and within(button) and not button.disabled
		close = overlay.find_child("CloseCommandOverlay", true, false) as Button
	check(fits and within(close), "the facility command menu fits all six global actions")
	if close != null:
		click_at(close.get_global_rect().get_center())
		await settle_layout()


func test_opening_pages(capture_dir: String, crt_capture_dir: String) -> void:
	var original_dir: String = view.slots.directory
	var scratch := original_dir.path_join("opening-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	check(DirAccess.make_dir_recursive_absolute(scratch) == OK, "created isolated opening save slots")
	view.slots.directory = scratch
	view.crt = false
	view.music.set_muted(false)
	view._render()
	await settle_layout()
	check_opening_chrome("title")
	var frame := view._body.find_child("TitleArtFrame", true, false) as PanelContainer
	var ledger := view._body.find_child("TitleLedger", true, false) as PanelContainer
	var art := view._body.find_child("TitleVoyageArt", true, false) as TextureRect
	check(within(frame) and within(ledger) and within(art) and separated(frame, ledger)
		and has_panel_texture(frame, "frame_wood_brass_9slice.png")
		and has_panel_texture(ledger, "panel_ledger_page.png")
		and art.texture != null and art.texture.resource_path.ends_with("/title_voyage.png"),
		"title mounts the voyage artwork and leather ledger side by side")
	var start := find_button(view._body, "新游戏")
	var resume := find_button(view._body, "继续自动存档")
	var load := find_button(view._body, "读取即时存档")
	check(within(start) and start.theme_type_variation == "CrimsonButton"
		and within(resume) and resume.disabled and within(load) and load.disabled
		and resume.get_theme_color("font_disabled_color") == InteriorTheme.COL_SEPIA
		and load.get_theme_color("font_disabled_color") == InteriorTheme.COL_SEPIA
		and within(find_button(view._body, "航海资料库")), "title actions fit and empty saves use sepia disabled text")
	await check_opening_render("title", capture_dir if profile == "960x540" else "")

	if start != null:
		start.pressed.emit()
	await settle_layout()
	check(view.page == "select", "New Game opens the captain selection")
	check_opening_chrome("select")
	var scroll := view._body.find_child("CaptainScroll", true, false) as ScrollContainer
	var grid := view._body.find_child("CaptainFiles", true, false) as GridContainer
	check(within(grid) and grid.columns == 3 and grid.get_child_count() == Profiles.ROWS.size()
		and within(scroll) and not scroll.get_v_scroll_bar().is_visible_in_tree(), "all six dossiers fit in a 3 by 2 grid without scrolling")
	if grid != null:
		for id: String in Profiles.ROWS:
			check_captain_file(grid.get_node_or_null(id) as PanelContainer, id)
	await check_opening_render("select", capture_dir if profile == "1158x540" else "")
	await check_crt_stack("select", 12, view._body.find_children("CaptainBio", "Label", true, false),
		crt_capture_dir if profile == "1158x540" else "")

	check(view.slots.write("auto", Game.new().to_save(), {}), "created an existing auto-save for New Game confirmation")
	var choose := find_button(view._body, "选择奥托")
	if choose != null:
		choose.pressed.emit()
	await settle_layout()
	var profile_dialog := view.find_child("CaptainConfirmDialog", true, false) as Control
	var confirm := profile_dialog.find_child("ConfirmCaptain", true, false) as Button if profile_dialog != null else null
	var name_input := profile_dialog.find_child("CaptainNameInput", true, false) as LineEdit if profile_dialog != null else null
	check(within(name_input) and within(confirm) and view.page == "select" and view.game == null,
		"the captain action opens the biography and name confirmation")
	if confirm != null:
		confirm.pressed.emit()
	var replace := view.find_child("ReplaceSaveDialog", true, false) as Control
	var cancel := replace.find_child("CancelReplaceSave", true, false) as Button if replace != null else null
	check(cancel != null and view.page == "select" and view.game == null,
		"confirming the captain asks before replacing the existing save")
	if cancel != null:
		cancel.pressed.emit()
	await settle_layout()
	profile_dialog = view.find_child("CaptainConfirmDialog", true, false) as Control
	check(profile_dialog != null and view.page == "select" and view.game == null and view.slots.candidates("auto").size() == 1,
		"cancelling replacement returns to the biography and keeps the original voyage")
	if profile_dialog != null:
		(profile_dialog.find_child("CancelCaptain", true, false) as Button).pressed.emit()
	var back := find_button(view._header, "返回标题")
	if back != null:
		back.pressed.emit()
	resume = find_button(view._body, "继续自动存档")
	check(view.page == "title" and is_instance_valid(resume) and not resume.disabled,
		"returning to title enables the existing auto-save")
	view.slots.directory = original_dir
	for file in DirAccess.get_files_at(scratch):
		DirAccess.remove_absolute(scratch.path_join(file))
	DirAccess.remove_absolute(scratch)


func has_panel_texture(panel: PanelContainer, filename: String) -> bool:
	var style := panel.get_theme_stylebox("panel") as StyleBoxTexture
	return style != null and style.texture != null and style.texture.resource_path.ends_with("/" + filename)


func check_captain_file(card: PanelContainer, id: String) -> void:
	check(within(card) and has_panel_texture(card, "panel_parchment_chart.png"), id + " uses a parchment dossier")
	if card == null:
		return
	var portrait := card.find_child("CaptainPortrait", true, false) as TextureRect
	var scene := card.find_child("CaptainScene", true, false) as TextureRect
	var rows: Array = Profiles.ROWS[id]
	var captain := card.find_child("CaptainName", true, false) as Label
	var origin := card.find_child("CaptainOrigin", true, false) as Label
	var bio := card.find_child("CaptainBio", true, false) as Label
	var choose := find_button(card, "选择" + rows[0])
	check(within(portrait) and portrait.texture != null and portrait.texture == Profiles.portrait(id)
		and portrait.texture.get_size() == Vector2(64, 80) and portrait.size == Vector2(64, 80)
		and portrait.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and portrait.material == null
		and has_panel_texture(portrait.get_parent(), "frame_wood_brass_9slice.png")
		and within(scene) and scene.texture != null and scene.texture.resource_path.ends_with("/%s_scene.png" % id),
		id + " displays the native framed portrait and scene thumbnail")
	check(within(captain) and captain.text == rows[1] and captain.get_theme_color("font_color") == InteriorTheme.COL_INK
		and within(origin) and origin.text == "%s　%d 岁" % [rows[2], rows[3]]
		and origin.get_theme_color("font_color") == InteriorTheme.COL_CRIMSON
		and within(bio) and bio.text == rows[4] and bio.get_visible_line_count() == bio.get_line_count()
		and within(choose) and separated(bio, choose) and card.get_global_rect().encloses(choose.get_global_rect()),
		id + " fits the full name, origin, biography and Choose action")


func check_opening_chrome(stage: String) -> void:
	var ribbon := view._column.get_node_or_null("OpeningRibbon") as PanelContainer
	var inside := within(ribbon) and within(view._body) and separated(ribbon, view._body)
	var cold: bool = view._background.color in OLD_MENU_COLORS or view._fade.color in OLD_MENU_COLORS
	var parchment_buttons := true
	for control: Control in view._column.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree():
			continue
		inside = within(control) and inside
		if control is PanelContainer:
			var style := control.get_theme_stylebox("panel") as StyleBoxFlat
			cold = cold or (style != null and style.bg_color in OLD_MENU_COLORS)
		if control is Button:
			for state in ["normal", "hover", "pressed", "focus", "disabled"]:
				var style := control.get_theme_stylebox(state) as StyleBoxTexture
				parchment_buttons = parchment_buttons and style != null and style.texture != null \
					and style.texture.resource_path.get_file().begins_with("btn_")
	check(inside, stage + " visible controls stay inside the safe area")
	var desk: TextureRect = view._menu_desk
	check(desk.is_visible_in_tree() and desk.get_global_rect().size == root.get_visible_rect().size
		and desk.texture != null and desk.texture.resource_path.ends_with("/bg_walnut_desk.png")
		and ribbon != null and has_panel_texture(ribbon, "panel_parchment_chart.png")
		and parchment_buttons and not cold, stage + " uses walnut and riveted parchment without legacy teal chrome")
	var audio := find_button(view._header, "音乐　开")
	check(within(audio) and within(view._mode) and view._mode.text.contains("4×")
		and (stage == "title" or within(find_button(view._header, "返回标题"))), stage + " exposes the parchment ribbon controls")


func check_opening_render(stage: String, capture_dir: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	check(frame != null and frame.get_size() == Vector2i(root.get_visible_rect().size), stage + " rendered at the logical resolution")
	if frame == null or frame.is_empty():
		return
	frame.convert(Image.FORMAT_RGB8)
	var pixels := frame.get_data()
	var cold := false
	for offset in range(0, pixels.size(), 3):
		var rgb := (pixels[offset] << 16) | (pixels[offset + 1] << 8) | pixels[offset + 2]
		if rgb == 0x102a35 or rgb == 0x24434d:
			cold = true
			break
	check(not cold, stage + " rendered zero legacy teal pixels")
	if not capture_dir.is_empty():
		var path := capture_dir.path_join("sprint5-%s-%s.png" % [stage, profile])
		check(frame.save_png(path) == OK, "captured " + path)


func check_crt_stack(stage: String, expected_count: int, text_panels: Array[Node], capture_dir: String) -> void:
	var previous: bool = view.crt
	view.crt = true
	view._update_display()
	await settle_layout()
	var masks: Array[ColorRect] = []
	var buffers: Array[BackBufferCopy] = []
	for node in get_nodes_in_group("voyage_crt_masks"):
		var mask := node as ColorRect
		if not view.is_ancestor_of(mask) or not mask.is_visible_in_tree():
			continue
		var buffer := mask.get_child(0) as BackBufferCopy if mask.get_child_count() > 0 else null
		check(buffer != null and buffer.is_visible_in_tree() and buffer.show_behind_parent
			and buffer.copy_mode == BackBufferCopy.COPY_MODE_RECT and buffer.rect.encloses(crt_target_rect(mask)),
			stage + " refreshes the target pixels before drawing " + str(mask.get_parent().name))
		if buffer != null:
			masks.append(mask)
			buffers.append(buffer)
	check(masks.size() == expected_count, "%s has all %d CRT masks" % [stage, expected_count])
	if DisplayServer.get_name() != "headless" and masks.size() == expected_count:
		await check_crt_pixels(stage, masks, buffers, text_panels, capture_dir)
	view.crt = false
	view._update_display()
	check(buffers.all(func(buffer: BackBufferCopy): return not buffer.is_visible_in_tree()),
		stage + " stops all backbuffer copies in 4× mode")
	view.crt = previous
	view._update_display()


func crt_target_rect(control: Control) -> Rect2:
	var to_target := control.get_viewport_transform() * control.get_global_transform()
	return to_target * Rect2(Vector2.ZERO, control.size)


func check_crt_pixels(stage: String, masks: Array[ColorRect], buffers: Array[BackBufferCopy],
		text_panels: Array[Node], capture_dir: String) -> void:
	await wait_for_room_fade()
	var combined := await capture_crt_frame()
	if combined == null or combined.is_empty():
		check(false, stage + " has a GPU readback")
		return
	for mask in masks:
		mask.hide()
	var untreated := await capture_crt_frame()
	for panel: Control in text_panels:
		var region := Rect2i(crt_target_rect(panel))
		check(combined.get_region(region).get_data() == untreated.get_region(region).get_data(),
			stage + " keeps parchment text pixels intact in " + str(panel.name))
	for index in masks.size():
		var mask := masks[index]
		var buffer := buffers[index]
		# The sole screen reader gets a fresh automatic full-screen copy from Godot.
		buffer.hide()
		mask.show()
		var isolated := await capture_crt_frame()
		var region := Rect2i(crt_target_rect(mask)).intersection(Rect2i(Vector2i.ZERO, combined.get_size()))
		var artwork := combined.get_region(region)
		var raw := untreated.get_region(region)
		var result := artwork.get_data()
		var reference := isolated.get_region(region).get_data()
		check(crt_regions_match(result, reference) and result != raw.get_data()
			and sampled_luminance(artwork) > 0.85 * sampled_luminance(raw),
			"%s CRT frame %d matches its isolated GPU reference" % [stage, index + 1])
		mask.hide()
		buffer.show()
	for mask in masks:
		mask.show()
	if not capture_dir.is_empty():
		var path := capture_dir.path_join("sprint5b-%s-crt-%s.png" % [stage, profile])
		check(combined.get_size() == Vector2i(root.get_visible_rect().size) and combined.save_png(path) == OK,
			"captured " + path)


func capture_crt_frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func wait_for_room_fade() -> void:
	var interior := view._interior as Interior
	while not is_zero_approx(view._fade.modulate.a) or (is_instance_valid(interior)
			and interior._wing_fade and interior._wing_fade.is_running()):
		await process_frame


func crt_regions_match(result: PackedByteArray, reference: PackedByteArray) -> bool:
	# Regional and full-screen copies may round to adjacent byte values.
	for offset in result.size():
		if absi(int(result[offset]) - int(reference[offset])) > 1:
			return false
	return true


func sampled_luminance(image: Image) -> float:
	var sum := 0.0
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			sum += image.get_pixel(x, y).get_luminance()
	return sum


func check_quantity_action(interior: Interior, quantity: SpinBox, action: Button, label: String) -> void:
	var ledger := (interior.right_wing_body().get_parent() as Control).get_global_rect().grow(1)
	var content := action.get_node_or_null("ActionTileContent") if is_instance_valid(action) else null
	check(within(quantity) and within(action)
		and ledger.encloses(quantity.get_global_rect()) and ledger.encloses(action.get_global_rect())
		and quantity.get_parent() == action.get_parent() and separated(quantity, action)
		and quantity.size.y <= 52 and quantity.get_line_edit().size.y <= 52
		and is_tile_size(action.size) and content != null
		and content.get_global_rect().end.y <= action.get_global_rect().end.y,
		label + " keeps its quantity field and large action tile on one row")


func test_portrait_sources() -> void:
	var legacy := RegEx.create_from_string("res://port_ui/assets/ui/portrait_|\\bportrait_(merchant|harbormaster|barkeep|shipwright)\\b")
	for path in ["res://opening_view.gd", "res://character_portraits.gd", "res://sea_dialogue.gd",
		"res://interior_ui/scripts/interior_view.gd", "res://interior_ui/scripts/interior_demo.gd"]:
		var source := FileAccess.get_file_as_string(path)
		check(not source.is_empty() and legacy.search(source) == null, "%s has no legacy portrait loader" % path.get_file())


func check_portrait(rect: TextureRect, pixel_scale: int, label: String) -> void:
	check(Portraits.is_portrait(rect.texture) and within(rect)
		and rect.size.is_equal_approx(Vector2(Portraits.SIZE * pixel_scale))
		and rect.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and rect.material == null,
		"%s shows a 40x48 portrait at %d× nearest neighbor" % [label, pixel_scale])


func check_interior_textures(interior: Interior, label: String) -> void:
	var has_legacy := false
	for rect: TextureRect in interior.find_children("*", "TextureRect", true, false):
		if rect.texture != null and rect.texture.resource_path.begins_with("res://port_ui/assets/ui/portrait_"):
			has_legacy = true
	check(not has_legacy, label + " has no legacy port portrait textures")


func _test_audience_layout() -> void:
	var game := Game.new()
	game.start_otto()
	view.game = game
	view._render()
	if is_instance_valid(view.port_ui):
		view.port_ui.facility_opened.emit("palace")
	else:
		view._act("door_5")
	check(game.location.ends_with("_room") and game.seville_slot == 5 and game.otto.scene == "commission",
		"Otto enters the actual royal audience")
	game.otto.page = 5
	view._render()
	await settle_layout()
	var interior: Interior = view._interior
	check(is_instance_valid(interior) and interior.view_mode == Interior.Mode.STORY, "audience mounts story mode")
	if not is_instance_valid(interior): return
	var room := view._live_stage as RoomStage
	check(room != null and room.is_motion_busy() and not interior._story_dialogue.is_visible_in_tree(),
		"the royal audience hides its scroll during approach")
	if room == null: return
	room.skip_active_walk()
	await settle_layout()
	check(not is_instance_valid(view._facility_dock) and not interior._facility_stage.is_visible_in_tree()
		and view.find_child("VoyageRibbon", true, false) == null and not view._body.is_visible_in_tree(),
		"story clears the dock and legacy panels")
	var line := interior._story_text_lbl
	var expected := str(Player.record("otto", "0005").text)
	var next_page := interior._story_page_next
	var pages := PackedStringArray()
	var fits := true
	for page in expected.length():
		pages.append(line.text)
		fits = fits and within(line) and line.get_line_count() in [1, 2] \
			and line.get_visible_line_count() == line.get_line_count()
		if not next_page.is_visible_in_tree() or not within(next_page):
			break
		click_at(next_page.get_global_rect().get_center())
		await settle_layout()
	var displayed := "\n".join(pages)
	check(interior._story_speaker_lbl.text == "亨利八世" and game.otto.page == 5
		and fits and not next_page.is_visible_in_tree() and displayed == expected and not displayed.contains(" / "),
		"Henry VIII displays the exact localized lines in the compact scroll (%s)" % var_to_str(displayed))
	check(interior._story_portrait.texture == Portraits.for_person("亨利八世", "otto")
		and interior._story_portrait.texture != null, "Henry VIII uses his portrait")
	check_portrait(interior._story_portrait, 1, "audience")
	check_compact_dialogue(interior, "audience")
	check_interior_textures(interior, "audience")
	var art := interior.active_art()
	check(art.texture == null and room.get_parent() == art
		and room._backdrop.texture.resource_path.ends_with("/palace.png")
		and room.get_global_rect().is_equal_approx(art.get_global_rect())
		and is_equal_approx(art.get_global_rect().get_center().x, root.get_visible_rect().size.x * 0.5),
		"the live palace fits its centered story frame")
	var backdrop := art.get_parent().get_node_or_null("StoryStageBackdrop") as TextureRect
	check(backdrop != null and backdrop.texture != null and backdrop.texture.resource_path.ends_with("stage_curtain.png")
		and backdrop.get_global_rect().is_equal_approx(art.get_global_rect())
		and backdrop.get_index() < art.get_index() and art.size.x > art.size.y * (240.0 / 157.0),
		"the walnut and brocade backdrop fills the margins around the centered art")
	var advance := interior.story_actions().get_child(0) as Button
	check(interior.size.is_equal_approx(root.get_visible_rect().size)
		and art.size.x > safe.size.x * 0.9 and art.size.y > 200.0
		and within(art) and within(interior._story_words) and within(advance)
		and separated(art, interior._story_words) and separated(interior._story_words, advance)
		and advance.theme_type_variation == "CrimsonButton", "art, scroll and Continue fit independently")
	advance.pressed.emit()
	await settle_layout()
	check(game.otto.page == 6, "Continue advances the campaign page")


func test_story_input() -> void:
	var game := Game.new()
	game.start_catalina()
	game.campaign.scene = "seizure"
	game.campaign.stage = Game.Catalina.SEIZURE
	game.campaign.page = Game.Catalina.FLAGSHIP_NAMING_PAGE
	view.game = game
	view._render()
	if is_instance_valid(view._live_stage):
		view._live_stage.skip_active_walk()
	await settle_layout()
	var interior: Interior = view._interior
	var fields := interior.story_actions().find_children("*", "LineEdit", true, false)
	check(fields.size() == 1 and within(fields[0]), "flagship naming is inside the story action column")
	if fields.is_empty(): return
	var field: LineEdit = fields[0]
	field.text = "远星号"
	field.text_submitted.emit(field.text)
	await settle_layout()
	check(game.campaign.chosen_ship == "远星号" and game.campaign.page == Game.Catalina.FLAGSHIP_NAMING_PAGE + 1,
		"submitting the flagship name advances the scenario")


func test_story_choices() -> void:
	var game := Game.new()
	game.start_otto()
	game.balance = 12000
	game.otto.scene = "offer_intro"
	game.otto.page = Game.Otto.LINES.data.offer_intro.size() - 1
	view.game = game
	view._render()
	if is_instance_valid(view._live_stage):
		view._live_stage.skip_active_walk()
	await settle_layout()
	var interior := view._interior as Interior
	check(interior != null and interior.view_mode == Interior.Mode.STORY, "Otto's offer uses the story dialogue")
	if interior == null or interior.view_mode != Interior.Mode.STORY:
		return
	var actions := interior.story_actions()
	var grid := actions.get_node_or_null("ActionTileGrid") as GridContainer
	check(check_tile_grid(grid, actions.get_parent() as ScrollContainer, "Otto story choices") == 2,
		"the two branching dialogue options are fully visible")
	var decline := find_button(actions, "不听消息")
	var talk := find_button(actions, "听听消息")
	var axis := interior.active_art().get_global_rect().get_center().x
	check(absf(axis - root.get_visible_rect().size.x * 0.5) <= 24.0
		and talk != null and talk.theme_type_variation == "CrimsonButton" and decline != null,
		"the first story choice is crimson and the room keeps its axis")
	if decline != null:
		decline.pressed.emit()
		await settle_layout()
	check(game.otto.scene == "declined_intro", "declining the offer advances the actual story branch")


func check_compact_dialogue(interior: Interior, label: String) -> void:
	var story := interior.view_mode == Interior.Mode.STORY
	var scroll := interior._story_dialogue if story else interior._fac_dialogue
	var frame := interior._story_portrait_frame if story else interior._fac_portrait_frame
	var art := interior.active_art()
	var share := art.size.y / root.get_visible_rect().size.y
	var compact_height := scroll.size.y >= 76.0 and scroll.size.y <= 86.0 if story else scroll.size.y == 72.0
	check(compact_height
		and frame.size == (Vector2(48, 58) if story else Vector2(44, 52))
		and share >= (0.64 if story else 0.55),
		"%s fits a %.0f px scroll and %s portrait frame, with %.0f%% of viewport height for the stage"
		% [label, scroll.size.y, frame.size, share * 100.0])


func test_manor_dialogue() -> void:
	var game := Game.new()
	game.location = "manor"
	view.game = game
	view._render()
	await settle_layout()
	var interior := view._interior as Interior
	var stage := view._live_stage as RoomStage
	await reach_recorded_beat(interior, stage, "0026")
	check(stage.current_beat == "0026" and interior._story_dialogue.is_visible_in_tree(),
		"the recorded audience reaches León's dialogue")
	var visibility_events: Array[bool] = []
	var scroll := interior._story_dialogue
	scroll.visibility_changed.connect(func(): visibility_events.append(scroll.visible))
	var previous_line := interior._story_text_lbl.text
	var advance := find_button(interior.story_actions(), "继续")
	if advance != null:
		advance.pressed.emit()
	await settle_layout()
	check(stage.current_beat == "0027" and interior._story_dialogue == scroll
		and interior._story_text_lbl.text != previous_line and visibility_events.is_empty(),
		"Continue updates adjacent dialogue without hiding or replacing the scroll")
	check_compact_dialogue(interior, "Ferreiro manor")
	if _capture_compact and profile == "960x540":
		check(stage.has_actor("leon") and stage.actor_cell("joao") == Vector2(5, 8)
			and interior._story_dialogue.is_visible_in_tree(), "manor capture shows João in the middle of the carpet")
		await capture_tile_scene("r7c-compact-story-pc.png")


func reach_recorded_beat(interior: Interior, stage: RoomStage, beat: String) -> void:
	var scene := Choreography.recorded_room(view._opening_replays())
	var turns: Array[Dictionary] = view._story_turns(scene)
	for index in turns.size():
		if turns[index].get("beat") == beat:
			view._show_story_turn(interior, turns, index)
			break
	for segment in scene.steps.size():
		if not stage.is_motion_busy():
			break
		stage.skip_active_walk()
	await settle_layout()


func test_lucia_cue() -> void:
	var game := Game.new()
	game.location = "inn_intro"
	view.game = game
	view._render()
	await settle_layout()
	var interior := view._interior as Interior
	var stage := view._live_stage as RoomStage
	await reach_recorded_beat(interior, stage, "0064")
	var music := view.music as Music
	var town_track := music.current
	var advance := find_button(interior.story_actions(), "继续")
	check(advance != null and stage.current_beat == "0064" and town_track != "lucia_song",
		"normal port music plays up to the performance")
	if advance == null:
		return
	stage.set_process(false)
	advance.pressed.emit()
	await settle_layout()
	check(stage.is_motion_busy() and stage._replay_end == 4435, "Lucia's cue follows the measured VBlank")
	stage._process((4434.0 - stage._replay_frame) / RoomStage.NTSC_VBLANK_HZ)
	check(music.current == town_track, "the scene has no early music switch")
	stage._process(2.0 / RoomStage.NTSC_VBLANK_HZ)
	music.set_context("play", game)
	var stream := load(Music.SCENE_TRACKS.lucia_song) as AudioStream
	check(stream is AudioStreamOggVorbis and absf(stream.get_length() - 5.97) < 0.05
		and music.current == "lucia_song"
		and (DisplayServer.get_name() == "headless" or music.playing),
		"the measured scene beat plays the imported Lucia cue and a context refresh keeps it")
	music._on_bgm_finished()
	check(music.current == town_track, "the background track resumes when the performance ends")


func test_inn_sleep_transition(rendered: bool) -> void:
	var game := Game.new()
	game.location = "square"
	game.seville_tick = 46
	game._departed = true
	game._visited_mother = true
	check(game.act("lodging") and game.seville_slot == 4, "the Lisbon lodging counter is open")
	view.game = game
	view._render()
	if is_instance_valid(view._live_stage):
		view._live_stage.skip_active_walk()
	await settle_layout()
	var inn := view._interior as Interior
	check(is_instance_valid(view._live_stage) and view._live_stage._backdrop.texture != null
		and view._live_stage._backdrop.texture.resource_path == "res://art/rooms/inn.png",
		"lodging mounts the dedicated Inn stage artwork")
	var stay := find_button(inn, "住宿至次日")
	var music := view.music as Music
	var entry: Dictionary = Music._effects().inn_sleep
	var jingle := load(Music._base() + entry.file) as AudioStreamWAV
	check(stay != null and jingle != null and absf(jingle.get_length() - 5.66) < 0.05,
		"lodging exposes its normal action and the imported overnight cue")
	if stay == null:
		return
	var original_scale := Engine.time_scale
	if not rendered:
		Engine.time_scale = 12.0
	var day := game._bank_elapsed_days
	stay.pressed.emit()
	stay.pressed.emit()
	var layer := view._inn_sleep_layer as CanvasLayer
	check(layer != null and game.seville_slot == 4, "lodging starts the fade before committing the visit")
	if layer != null:
		var curtain := layer.get_child(0) as ColorRect
		var message := curtain.get_node("WakeNotice") as Label
		while game._bank_elapsed_days == day and is_instance_valid(view._inn_sleep_layer):
			await process_frame
		check(game._bank_elapsed_days == day + 1 and game.seville_tick == 16 and game.location == "square"
			and curtain.modulate.a == 1.0 and curtain.size == root.get_visible_rect().size
			and message.modulate.a == 0.0 and (not rendered or music.has_node("sfx_inn_sleep")),
			"blackout commits one overnight stay and starts the jingle")
		while message.modulate.a < 1.0 and is_instance_valid(view._inn_sleep_layer):
			await process_frame
		check(message.modulate.a == 1.0 and message.text == "一夜好眠…… 次日 08:00" and curtain.modulate.a == 1.0,
			"the wake notice follows the jingle on black")
		while is_instance_valid(view._inn_sleep_layer):
			await process_frame
		check(not music.stream_paused and is_instance_valid(view.port_ui), "the fade reveals the live morning port")
	Engine.time_scale = original_scale


func _test_market_layout(crt_capture_dir: String) -> void:
	var game := Game.new()
	game.location = "market"
	game.seville_tick = 28
	view.game = game
	view._render()
	await settle_layout()
	var entry := view._interior as Interior
	check(view._live_stage.is_walking() and not entry._fac_dialogue.is_visible_in_tree()
		and not entry._fac_ledger_panel.is_visible_in_tree() and not entry._fac_right_panel.is_visible_in_tree(),
		"market entry keeps both wings and the proprietor scroll folded")
	view._live_stage.skip_active_walk()
	await settle_layout()
	var interior := check_facility("market")
	if interior == null: return
	check(interior._fac_npc_portrait.texture == Portraits.for_facility("market"), "Lisbon market uses its own proprietor")
	var market := view._market_panel as MarketPanelScript
	check(market != null and market._split and interior._fac_ledger_panel.is_ancestor_of(market._catalog)
		and interior._fac_right_panel.is_ancestor_of(market._checkout), "the live market uses a catalog and checkout on opposite wings")
	if market == null or market._goods.is_empty(): return
	check(check_tile_grid(market._goods_grid, market._scroll, "market buy", 76.0) >= 6,
		"at least six real Lisbon goods are fully visible")
	const DAIRY := 11
	var first: Dictionary = market._goods[DAIRY]
	check(market._row_buttons.keys().front() == DAIRY and market._row_buttons.keys().back() == 16
		and market._goods[16].special and int(first.buy) > 0 and int(first.buy_limit) == 0 and market._confirm.disabled,
		"the uncommissioned Lisbon catalog starts with dairy and retains the rock salt specialty")
	check(market._goods.values().any(func(good: Dictionary): return int(good.buy) == 0 and int(good.sell) > 0),
		"the market snapshot includes import bids")
	await check_crt_stack("market", 2, [interior._fac_ledger_panel, interior._fac_right_panel],
		crt_capture_dir if profile == "960x540" else "")

	game.balance = 12480
	game._sailors = 20
	game.configure_campaign_flagship("coastal_caravel")
	game._ship = true
	var id := int(first.id)
	game.cargo[str(id)] = 14
	for good: Dictionary in market._goods.values():
		if good.id != id and int(good.sell) > 0:
			game.cargo[str(good.id)] = 12
			break
	view._render()
	view._live_stage.skip_active_walk()
	await settle_layout()
	interior = check_facility("trade counter")
	if interior == null: return
	market = view._market_panel
	if not market._row_buttons.has(id): return
	await check_facility_commands()
	var greeting := interior._fac_npc_quote.text
	var stock_before := game.merchant_stock(id)
	market._row_buttons[id].pressed.emit()
	await settle_layout()
	var flagship := market._ship_choices.get_node_or_null("MarketShip_0") as Button
	check(within(flagship) and not market._quantity_row.visible and market._confirm.disabled,
		"dairy shows the destination ship and waits before exposing quantity")
	if flagship == null: return
	flagship.pressed.emit()
	await settle_layout()
	check(within(market._quantity) and within(market._confirm) and within(market._sell_all),
		"selecting the flagship makes quantity, trade and bulk-sale controls reachable")
	await check_market_checkout(interior, market)
	market._maximum.pressed.emit()
	check(int(market._quantity.text) == game.trade_limit(id, true), "full cargo uses the atomic buy limit")
	market._quantity.text = "5"
	market._quantity.text_submitted.emit("5")
	var buy_quote := game.trade_quote(id, true, 5)
	check(int(market._quantity.text) == int(buy_quote.units) and not market._confirm.disabled
		and market._confirm.text.contains(market._gold(game.balance - int(buy_quote.cash_after))),
		"the five-unit purchase displays the exact model quote")
	market._confirm.pressed.emit()
	check(game.balance == buy_quote.cash_after and game.merchant_stock(id) == stock_before + 5
		and interior._fac_notice_label.text.contains("已买入") and interior._fac_npc_quote.text == greeting,
		"buy settles the model quote and updates the independent receipt")
	if _capture_tiles and profile == "1158x540":
		await capture_tile_scene("r6tile-market-s23u.png")
	market._tabs[MarketPanelScript.Page.SELL].pressed.emit()
	await settle_layout()
	check(check_tile_grid(market._goods_grid, market._scroll, "market sell", 76.0) == 2,
		"both ship cargo quotes are fully visible")
	market._row_buttons[id].pressed.emit()
	market._quantity.text = "5"
	market._quantity.text_submitted.emit("5")
	var sell_quote := game.trade_quote(id, false, 5)
	market._confirm.pressed.emit()
	check(game.balance == sell_quote.cash_after and game.merchant_stock(id) == stock_before
		and interior._fac_notice_label.text.contains("已卖出") and interior._fac_npc_quote.text == greeting,
		"sell settles the exact model credit and leaves the proprietor scroll intact")
	var bulk_quote := game.sell_all_cargo_preview()
	var cash := game.balance
	check(int(bulk_quote.total_boxes) == 26 and market._sell_all.text.contains(market._gold(int(bulk_quote.total_gold))),
		"bulk sale displays the exact model preview for both goods")
	market._sell_all.pressed.emit()
	check(game.balance == cash + int(bulk_quote.total_gold) and int(game.sell_all_cargo_preview().total_boxes) == 0
		and market._sell_all.disabled and interior._fac_notice_label.text.contains("已卖出"),
		"bulk sale credits the preview and refreshes the empty hold")


func _test_facility_layouts() -> void:
	var game := Game.new()
	game.balance = 80000
	game._sailors = 20
	game.configure_campaign_flagship("coastal_caravel")
	game._ship = true
	game._departed = true
	game._visited_mother = true
	game._tavern_gift = true
	view.notice = ""
	view.game = game
	for state: Array in [["inn", 36], ["pier", 28], ["shop", 28], ["shop", 4], ["bank", 28],
		["yard", 28], ["guild", 28], ["palace", 28], ["home", 46], ["church", 28],
		["seville_room", 28, 0], ["seville_room", 28, 4], ["seville_room", 4, 9], ["port_37_room", 28, 7]]:
		game.location = state[0]
		game.seville_tick = state[1]
		if game.location == "inn":
			game.location = "square"
			check(game.act("tavern") and game.location == "inn", "João enters the actual Red Whale Tavern")
		if state.size() > 2: game.seville_slot = state[2]
		if game.location == "church": game._enrico = true
		view._render()
		if is_instance_valid(view._live_stage):
			view._live_stage.skip_active_walk()
		await settle_layout()
		var interior := check_facility("%s at %s" % [state[0], Game.Seville.clock_text(state[1])])
		if interior == null: continue
		match game.location:
			"inn":
				var drinks := find_button(interior.left_wing_body(), "请水手喝酒 · 每瓶 3 金币")
				var dismiss := find_button(interior.left_wing_body(), "解雇水手")
				check(within(drinks) and within(dismiss) and separated(drinks, dismiss),
					"Red Whale presents separate 3-gold bottles and dismissal choices")
				var hire_service := find_button(interior.left_wing_body(), "雇用水手")
				check(within(hire_service), "the tavern presents hiring in the service menu")
				if hire_service == null: continue
				hire_service.pressed.emit()
				await settle_layout()
				interior = view._interior
				var recruitment := interior.find_child("SailorQuantity", true, false) as SpinBox
				var hire := interior.find_child("RecruitSailors", true, false) as Button
				check_quantity_action(interior, recruitment, hire, "Red Whale Tavern recruitment")
				if recruitment == null or hire == null: continue
				var price_tag = hire.get_node("ActionTileContent")._subtitle
				recruitment.value = 2
				await settle_layout()
				check(price_tag.text == "%d 金币" % (2 * game.hire_price()), "the recruit tile updates its price with the quantity")
				recruitment.value = 1
				var vessel := interior.find_child("SailorDestination", true, false) as OptionButton
				check(within(vessel) and vessel.disabled and vessel.get_theme_color("font_disabled_color") == InteriorTheme.COL_SEPIA,
					"the disabled flagship selector uses the sepia text color")
				var greeting := game.visit_greeting()
				var prefix := interior._fac_npc_name.text + "　"
				var quote := interior._fac_npc_quote.text
				check(not greeting.is_empty() and interior._fac_npc_name.text == greeting.get("speaker")
					and not quote.begins_with(prefix)
					and quote == InteriorTheme.clean_dialogue_text(str(greeting.get("text", ""))).trim_prefix(prefix),
					"the tavern greeting displays only the dialogue after the speaker heading")
				var tavern_grid := interior.left_wing_body().get_node_or_null("ActionTileGrid") as GridContainer
				var services := game.actions().filter(func(action: Dictionary) -> bool: return action.id != "back")
				var tile_count := services.size() + int(not game.officer_offers().is_empty()) + 1
				check(check_tile_grid(tavern_grid, interior._fac_ledger_scroll, "tavern actions") == tile_count
					and tavern_grid.has_node("TavernGambleTile"),
					"the live tavern business options fit together")
				if _capture_tiles:
					await capture_tile_scene("r6tile-tavern-%s.png" % ("pc" if profile == "960x540" else "s23u"))
				if _capture_compact and profile == "1158x540":
					await capture_tile_scene("r7c-compact-tavern-s23u.png")
				await press_command_tile("CommandOfficersTile")
				var roster := view.find_child("OfficerAssignmentPanel", true, false) as OfficerPanelScript
				check(within(roster) and roster._page == OfficerPanelScript.Page.APPOINTMENTS,
					"the command overlay opens the complete appointments panel inside the safe area")
				if roster != null:
					(roster.find_child("CloseOfficerRoster", true, false) as Button).pressed.emit()
				check(recruitment.is_visible_in_tree(), "closing appointments restores the recruitment controls")
			"yard":
				var panel := interior.left_wing_body().get_node_or_null("ShipyardMenuPanel") as ShipyardPanelScript
				var grid := panel.find_child("ShipyardMainGrid", true, false) as GridContainer if panel != null else null
				check(check_tile_grid(grid, interior._fac_ledger_scroll, "shipyard actions") == 6
					and panel._detail.get_parent() == interior.right_wing_body(),
					"the six shipyard categories share the two wings")
			"pier":
				check_supply_counter(interior)
			"bank":
				var bank = interior.find_child("BankCounter", true, false)
				check(bank != null and within(bank.quantity) and within(bank.operation) and within(bank.submit)
					and bank.quantity.size.y <= 52 and separated(bank.quantity, bank.operation),
					"bank quantity, account selector and submit button fit")
				check(bank != null and is_tile_size(bank.submit.size), "the bank submit uses a tile")
			"church":
				var donation := interior.find_child("ChurchDonation", true, false) as SpinBox
				check_quantity_action(interior, donation, find_button(interior, "捐款"), "church donation")
			"shop", "seville_room":
				if game.location == "seville_room" and game.seville_slot == 4:
					var hour := interior.find_child("InnWakeHour", true, false) as SpinBox
					check_quantity_action(interior, hour, find_button(interior, "住宿至次日"), "inn lodging")
				if game.location == "seville_room" and game.seville_slot != 9: continue
				var shop_root := interior.left_wing_body()
				var buy := shop_root.find_child("ShopBuyTile", true, false) as Button
				var sell := shop_root.find_child("ShopSellTile", true, false) as Button
				check(within(buy) and within(sell) and buy.get_index() == 0 and sell.get_index() == 1,
					"the outfitter opens with Buy and Sell before item listings")
				if buy == null: continue
				buy.pressed.emit()
				await settle_layout()
				var icons := 0
				var secret := false
				for node in view._port_popup.find_children("*", "Button", true, false):
					if node.icon is AtlasTexture and node.icon.get_size() == Vector2(32, 32):
						icons += 1
						if node.text.begins_with("秘宝 · ") and node.theme_type_variation == "CrimsonButton":
							secret = true
				check(icons > 0, "outfitter displays 32x32 item atlas icons")
				if game.seville_tick == 4 and game.location == "shop":
					check(interior._fac_ledger_sub.text.contains("02:00"), "Lisbon's 02:00 counter remains open")
				elif game.seville_tick == 4:
					check(interior._fac_ledger_sub.text.contains("02:00") and secret, "Seville highlights its 02:00 night-only stock")
				view._close_port_popup()


func test_regional_hosts() -> void:
	var game := Game.new()
	view.game = game
	for port in ["istanbul", "basra", "massawa"]:
		game.location = port + "_room"
		for slot in [0, 1]:
			game.seville_slot = slot
			game.seville_tick = 28 if slot == 0 else 36
			view._render()
			await settle_layout()
			var facility := "market" if slot == 0 else "tavern"
			var interior: Interior = view._interior
			check(is_instance_valid(interior) and interior.view_mode == Interior.Mode.FACILITY
				and interior._fac_npc_portrait.texture == Portraits.for_facility(facility, port),
				"%s uses the regional %s host" % [port, facility])


func check_supply_counter(interior: Interior) -> void:
	var wing := interior.right_wing_body()
	var supplies := wing.find_child("SupplyCounter", true, false) as SupplyCounter
	check(supplies != null and wing.find_child("FleetStamp", true, false) == null,
		"the pier right wing is dedicated to provisions")
	if supplies == null:
		return
	var scroll := wing.get_parent() as ScrollContainer
	var area := scroll.get_global_rect()
	var controls: Array[Control] = [supplies.quantity, supplies._maximum]
	controls.append_array(supplies._presets.values())
	controls.append_array(supplies._steppers.values())
	controls.append_array(supplies.operation.get_children())
	var fits := supplies._presets.has_all([15, 30, -1]) and supplies._steppers.has_all([-10, -1, 1, 10]) \
		and not scroll.get_h_scroll_bar().visible and supplies.quantity.size.y <= 52
	var occupied: Array[Rect2] = []
	for control in controls:
		var rect := control.get_global_rect()
		fits = fits and within(control) and control.size.y >= 44 and area.encloses(rect) \
			and not occupied.any(rect.intersects)
		occupied.append(rect)
	check(fits and separated(supplies.quantity, supplies.operation),
		"pier presets, operation, quantity, steppers and MAX fit at touch height in the right wing")
	var grid := supplies.water_button.get_parent() as GridContainer
	check(check_tile_grid(grid, scroll, "provision actions", 74.0) == 4
		and occupied.all(func(rect: Rect2) -> bool: return not rect.intersects(grid.get_global_rect())),
		"all four supply tiles are visible and clear of the quantity controls")


func check_facility(name: String) -> Interior:
	var interior: Interior = view._interior
	check(is_instance_valid(interior) and interior.view_mode == Interior.Mode.FACILITY, name + " mounts facility mode")
	if not is_instance_valid(interior) or interior.view_mode != Interior.Mode.FACILITY: return null
	check_portrait(interior._fac_npc_portrait, 1, name)
	check_compact_dialogue(interior, name)
	check_interior_textures(interior, name)
	var dock: Control = view._facility_dock
	var left := interior._fac_ledger_panel
	var right := interior._fac_right_panel
	var frame := interior.active_art().get_parent().get_parent() as Control
	var center := frame.get_global_rect().get_center().x
	var viewport_center := root.get_visible_rect().size.x * 0.5
	var offset := absf(center - viewport_center)
	_max_stage_offset = maxf(_max_stage_offset, offset)
	check(offset <= 24.0, "%s center %.2f px, viewport %.2f px, offset %.2f px" % [name, center, viewport_center, offset])
	check(interior.size.is_equal_approx(root.get_visible_rect().size)
		and within(frame) and within(left) and within(right) and within(dock) and within(interior._fac_dialogue)
		and left.get_global_rect().end.x <= frame.get_global_rect().position.x
		and frame.get_global_rect().end.x <= right.get_global_rect().position.x
		and separated(left, right) and separated(frame, interior._fac_dialogue)
		and separated(left, dock) and separated(right, dock) and separated(interior._fac_dialogue, dock)
		and dock.button_count() == 5, name + " keeps both wings, the room, dialogue and dock disjoint and in bounds")
	check(interior.get_ledger_body() == interior.left_wing_body() and interior.ledger_body() == interior.left_wing_body()
		and interior.left_wing_body().get_parent() is ScrollContainer
		and interior.right_wing_body().get_parent() is ScrollContainer
		and interior.left_wing_body().get_parent() != interior.right_wing_body().get_parent()
		and interior.right_wing_body().get_child_count() > 0, name + " provides independent, populated wing hosts")
	var triggers := view.find_child("CommandTriggers", true, false) as Control
	var buttons_fit := within(triggers) and _buttons_within(triggers)
	var cold := false
	for panel in interior.find_children("*", "PanelContainer", true, false):
		var style: StyleBox = panel.get_theme_stylebox("panel")
		if panel.is_visible_in_tree() and style is StyleBoxFlat:
			cold = cold or style.bg_color in [Color("#102a35"), Color("#24434d")]
	var ledger_style := left.get_theme_stylebox("panel") as StyleBoxTexture
	var right_style := right.get_theme_stylebox("panel") as StyleBoxTexture
	check(buttons_fit and not cold and view.find_child("VoyageRibbon", true, false) == null
		and not view._body.is_visible_in_tree()
		and ledger_style != null and ledger_style.texture.resource_path.ends_with("panel_ledger_page.png")
		and right_style != null and right_style.texture == ledger_style.texture,
		name + " uses compact command buttons and matching leather wings")
	check_facility_buttons(interior, dock, name)
	return interior


func check_facility_buttons(interior: Interior, dock: Control, name: String) -> void:
	var errors := PackedStringArray()
	for button: Button in interior.find_children("*", "Button", true, false):
		if not button.is_visible_in_tree():
			continue
		var minimum := 38.0 if dock.is_ancestor_of(button) else 34.0
		if button.size.y < minimum:
			errors.append("%s at %.0f px" % [button.text, button.size.y])
		if button.has_node("ActionTileContent") and not is_tile_size(button.size):
			errors.append("%s has an irregular tile size %s" % [button.text, button.size])
		var ancestor := button.get_parent()
		while ancestor is Control:
			if ancestor is ScrollContainer:
				var end_x: float = ancestor.get_global_rect().end.x
				if ancestor.get_v_scroll_bar().visible:
					end_x -= ancestor.get_v_scroll_bar().size.x
				if button.get_global_rect().end.x > end_x + 1.0:
					errors.append("%s ends at %.1f px past %s at %.1f px" % [button.name, button.get_global_rect().end.x, ancestor.name, end_x])
			ancestor = ancestor.get_parent()
	check(errors.is_empty(), name + " buttons meet touch height and stay within wing widths " + str(errors))


func is_tile_size(tile_size: Vector2) -> bool:
	return tile_size.y >= 64.0 and tile_size.x / tile_size.y >= 0.95 and tile_size.x / tile_size.y <= 1.85


func check_tile_grid(grid: GridContainer, scroll: ScrollContainer, label: String, minimum_height := 64.0) -> int:
	if not is_instance_valid(grid):
		check(false, label + " mounts a tile grid")
		return 0
	var area := scroll.get_global_rect()
	if scroll.get_v_scroll_bar().visible:
		area.size.x -= scroll.get_v_scroll_bar().size.x
	var preceding: Array[Rect2] = []
	var sizes := PackedStringArray()
	var fully_visible := 0
	var fits := grid.columns == 2 and not scroll.get_h_scroll_bar().visible
	for tile in grid.get_children():
		if not tile is Button:
			continue
		var rect: Rect2 = tile.get_global_rect()
		var ratio := rect.size.x / maxf(1.0, rect.size.y)
		fits = (fits and is_tile_size(rect.size) and rect.size.y >= minimum_height
			and rect.position.x >= area.position.x and rect.end.x <= area.end.x
			and grid.get_global_rect().encloses(rect)
			and not preceding.any(func(previous: Rect2): return previous.intersects(rect)))
		if area.encloses(rect):
			fully_visible += 1
		preceding.append(rect)
		var dimensions := "%d×%d px (%.2f:1)" % [rect.size.x, rect.size.y, ratio]
		if not sizes.has(dimensions):
			sizes.append(dimensions)
	check(fits and not preceding.is_empty(), "%s uses two columns of disjoint tiles %s" % [label, ", ".join(sizes)])
	return fully_visible


func check_market_checkout(interior: Interior, market: MarketPanelScript) -> void:
	var items: Array[Control] = [market._sell_all, market._quantity, market._maximum, market._confirm, market._invest]
	items.append_array(market._steppers)
	var scroll := interior.right_wing_body().get_parent() as ScrollContainer
	var area := scroll.get_global_rect().grow(1)
	var initial_scroll := scroll.scroll_vertical
	var seen: Array[Rect2] = []
	var fits := true
	for item in items:
		var rect := item.get_global_rect()
		fits = fits and not seen.any(func(previous: Rect2): return previous.intersects(rect))
		seen.append(rect)
	for item in items:
		if not area.encloses(item.get_global_rect()):
			scroll.ensure_control_visible(item)
			await settle_layout()
		fits = fits and area.encloses(item.get_global_rect()) and within(item)
	scroll.scroll_vertical = initial_scroll
	await settle_layout()
	var steppers_fit := market._steppers.all(func(button: Button):
		return button.size.x >= 48.0 and button.size.y >= 46.0 and button.size.x / button.size.y < 1.5)
	check(fits and steppers_fit and market._sell_all.size.y >= 56.0 and market._maximum.size.y >= 44.0
		and market._confirm.size.y >= 54.0 and market._invest.size.y >= 44.0,
		"checkout controls are reachable without overlap, steppers %s, sell-all %.0f px, max %.0f px, confirm %.0f px, invest %.0f px" % [
			market._steppers[0].size, market._sell_all.size.y, market._maximum.size.y,
			market._confirm.size.y, market._invest.size.y])


func capture_tile_scene(filename: String) -> void:
	await wait_for_room_fade()
	var image := await capture_crt_frame()
	var path := TILE_CAPTURE_DIR.path_join(filename)
	check(image != null and image.get_size() == Vector2i(root.get_visible_rect().size)
		and image.save_png(path) == OK, "captured " + path)


func test_other_play_views(touch: bool) -> void:
	var game := Game.new()
	game.balance = 5000
	game._sailors = 20
	game.configure_campaign_flagship("coastal_caravel")
	game._ship = true
	game.location = "square"
	game.seville_tick = 28
	view.game = game
	view._render()
	await settle_layout()
	var town: PortUI = view.port_ui
	check(town != null and within(town._world_clip), "the live port map fits the viewport")
	if town == null:
		return
	var clock := town.find_child("TownClockBadge", true, false) as Control
	var card := town.find_child("CaptainCard", true, false) as Control
	var plaque := town.find_child("PortPlaque", true, false) as Control
	var triggers := town.find_child("CommandTriggers", true, false) as Control
	check(within(clock) and within(card) and within(plaque) and within(triggers)
		and clock.size.y <= 42 and clock.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and clock.is_ancestor_of(town._lbl_clock_time) and town._lbl_clock_time.text == PortBridge.hour_text(game)
		and card.size.x <= 224 and card.size.y <= 46 and town._captain_portrait.size == Vector2(32, 32)
		and separated(card, plaque) and separated(plaque, triggers) and separated(clock, triggers)
		and not town._cmd_box.is_visible_in_tree() and view.find_child("TownShortcuts", true, false) == null,
		"the compact captain card, port plaque, 24-hour clock and command buttons fit without overlap")
	var town_mask: Node = town._town_map_rect.get_node_or_null("CRTMask")
	check(town_mask != null and town_mask.is_in_group("voyage_crt_masks"), "CRT covers the port map under the HUD")
	var previous_crt: bool = view.crt
	view.crt = true
	view._update_display()
	town.set_process(false)
	var camera_position: Vector2 = town._world_root.position
	town._world_root.position = camera_position - Vector2(16.0, 8.0)
	await check_crt_stack("moved port map", 1, [], "")
	town._world_root.position = camera_position
	town.set_process(true)
	view.crt = previous_crt
	view._update_display()
	if touch:
		check(town.current_metrics.is_touch_profile and town.drag_steering, "port uses its touch steering profile")
		var was_shown := town.show_dpad
		town.show_dpad = true
		await settle_layout()
		var pad := town._dpad_widget
		var directory := town._quick_directory_button
		check(within(pad) and within(directory) and separated(pad, directory)
			and within(card) and within(clock) and within(triggers)
			and separated(pad, card) and separated(pad, clock) and separated(pad, triggers),
			"the touch D-pad fits apart from quick travel and the compact HUD")
		town.show_dpad = was_shown
	var pier: Dictionary = town.state["doors"].get("pier", {})
	if not pier.is_empty():
		town.player_pos = town._cell_center(pier["approach_cell"])
		var up := InputEventKey.new()
		up.keycode = KEY_UP
		up.pressed = true
		root.push_input(up, true)
		up.pressed = false
		root.push_input(up, true)
	check(game.location == "pier", "Up at the street facade enters the real port office")
	game.location = "sea"
	view._render()
	await settle_layout()
	check(within(view.sea) and within(view._sea_watch_button) and view.hud.visible == touch, "sea chart and watch button fit")
	if touch:
		var commands := view.hud.get_node("SafeAreaMargin/RootControl/BottomRightCommands") as Control
		var instruments := view.hud.get_node("SafeAreaMargin/RootControl/TopRightInstruments") as Control
		check(within(commands) and within(instruments) and separated(commands, view.sea._dock_button)
			and separated(instruments, view._sea_watch_button), "touch HUD and legacy sea actions fit separately")
	game._stowaway_step = 0
	view._sync_sea_event()
	await settle_layout()
	check(is_instance_valid(view._interior) and is_instance_valid(view._sea_dialogue), "sea dialogue mounts an interior")
	if not is_instance_valid(view._sea_dialogue): return
	check(view._interior.view_mode == Interior.Mode.STORY and not view.hud.visible
		and within(view._sea_dialogue.next) and view._sea_dialogue.line.text == game.sea_event_text(),
		"sea dialogue temporarily replaces the HUD with a story scroll")
	check_portrait(view._sea_dialogue.portrait, 1, "sea dialogue")
	check_interior_textures(view._interior, "sea dialogue")
	game._stowaway_step = Game.STOWAWAY_JOINED
	view._sync_sea_event()
	check(not is_instance_valid(view._interior) and view.hud.visible == touch, "closing sea dialogue restores the chart")
	game.fleet_battle = Battle.new()
	view._render()
	await settle_layout()
	var battle = view.find_child("FleetBattle", true, false)
	check(battle != null and within(battle._map) and _buttons_within(battle), "naval grid and battle controls fit")
	game.fleet_battle = null
	game.otto.duel = Duel.new(42, {}, "matthew")
	view._render()
	await settle_layout()
	var duel := view.find_child("MatthewDuel", true, false) as Control
	check(within(duel) and _buttons_within(duel), "duel portraits and playable cards fit")


func _buttons_within(parent: Control) -> bool:
	if parent == null: return false
	var buttons := parent.find_children("*", "Button", true, false)
	for button: Button in buttons:
		if button.is_visible_in_tree() and not within(button):
			return false
	return not buttons.is_empty()


func find_button(parent: Control, text: String) -> Button:
	if not is_instance_valid(parent):
		return null
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == text: return button
	return null
