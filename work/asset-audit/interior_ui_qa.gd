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
const OLD_MENU_COLORS := [Color("#102a35"), Color("#24434d")]

var failures := 0
var profile := ""
var safe := Rect2()
var view: Control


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
		if arg.begins_with("--opening-capture-dir="):
			capture_dir = arg.trim_prefix("--opening-capture-dir=")
		if arg.begins_with("--crt-capture-dir="):
			crt_capture_dir = arg.trim_prefix("--crt-capture-dir=")
	if not rendered and (not capture_dir.is_empty() or not crt_capture_dir.is_empty()):
		push_error("Opening screenshots require a rendering driver")
		quit(1)
		return
	var profiles := [
		[Vector2i(960, 540), Vector2(960, 540), Vector4.ZERO],
		[Vector2i(3088, 1440), Vector2(1158, 540), Vector4(34, 10, 26, 14)],
	]
	for layout: Array in profiles:
		profile = "%dx%d" % [layout[1].x, layout[1].y]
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
		await test_audience()
		await test_story_input()
		await test_market(crt_capture_dir)
		await test_facilities()
		await test_regional_hosts()
		await test_other_play_views(margins.x > 0)
		view.queue_free()
		await settle_layout()
	print("FAILURES: ", failures)
	quit(1 if failures else 0)


func check(ok: bool, description: String) -> void:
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
	var dialog: ConfirmationDialog
	for child in view.get_children():
		if child is ConfirmationDialog:
			dialog = child
			break
	check(is_instance_valid(dialog) and dialog.visible and view.page == "select" and view.game == null,
		"the captain action waits for existing-save confirmation")
	if is_instance_valid(dialog):
		dialog.get_cancel_button().pressed.emit()
	await settle_layout()
	check(view.page == "select" and view.game == null and view.slots.candidates("auto").size() == 1,
		"cancelling confirmation keeps the original voyage")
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
	# A room transition changes the whole screen until the fade settles.
	while not is_zero_approx(view._fade.modulate.a):
		await process_frame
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
	var ledger := interior._fac_ledger_scroll.get_global_rect().grow(1)
	check(within(quantity) and within(action)
		and ledger.encloses(quantity.get_global_rect()) and ledger.encloses(action.get_global_rect())
		and quantity.get_parent() == action.get_parent() and separated(quantity, action)
		and quantity.size.y <= 52 and quantity.get_line_edit().size.y <= 52
		and action.size.x >= 120 and action.size.y <= 56
		and action.autowrap_mode == TextServer.AUTOWRAP_OFF and not action.clip_text,
		label + " keeps its quantity field and full button label on one row")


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


func test_audience() -> void:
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
	check(not is_instance_valid(view._facility_dock) and not interior._facility_stage.is_visible_in_tree()
		and not view._header.is_visible_in_tree() and not view._body.is_visible_in_tree(), "story clears the dock and legacy panels")
	var expected := Player.narrative("otto", "0005").split("　", true, 1)
	check(interior._story_speaker_lbl.text == "亨利八世" and interior._story_text_lbl.text == expected[1]
		and not interior._story_text_lbl.text.contains(" / "), "Henry VIII displays the exact localized multiline dialogue")
	check(interior._story_portrait.texture == Portraits.for_person("亨利八世", "otto")
		and interior._story_portrait.texture != null, "Henry VIII uses his portrait")
	check_portrait(interior._story_portrait, 2, "audience")
	check_interior_textures(interior, "audience")
	var art := interior.active_art()
	check(art.texture != null and art.texture.resource_path.ends_with("lisbon_trial.png")
		and art.texture.get_size() == Vector2(240, 157)
		and art.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "240x157 audience artwork stays fully visible")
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
	check(game.otto.page == 6, "Continue advances the campaign page")


func test_story_input() -> void:
	var game := Game.new()
	game.start_catalina()
	game.campaign.scene = "seizure"
	game.campaign.stage = Game.Catalina.SEIZURE
	game.campaign.page = Game.Catalina.FLAGSHIP_NAMING_PAGE
	view.game = game
	view._render()
	await settle_layout()
	var interior: Interior = view._interior
	var fields := interior.story_actions().find_children("*", "LineEdit", true, false)
	check(fields.size() == 1 and within(fields[0]), "flagship naming is inside the story action column")
	if fields.is_empty(): return
	var field: LineEdit = fields[0]
	field.text = "远星号"
	field.text_submitted.emit(field.text)
	check(game.campaign.chosen_ship == "远星号" and game.campaign.page == Game.Catalina.FLAGSHIP_NAMING_PAGE + 1,
		"submitting the flagship name advances the scenario")


func test_market(crt_capture_dir: String) -> void:
	var game := Game.new()
	game.location = "market"
	game.seville_tick = 28
	view.game = game
	view._render()
	await settle_layout()
	var interior := check_facility("market")
	if interior == null: return
	check(interior._fac_npc_portrait.texture == Portraits.for_facility("market"), "Lisbon market uses its own proprietor")
	var local := interior.find_child("LocalGoods", true, false) as GridContainer
	var imports := interior.find_child("ImportGoods", true, false) as GridContainer
	check(local != null and local.get_child_count() >= 8
		and local.get_child(6).text.to_int() > 0
		and local.get_child(4).text.contains("特产"), "read-only market starts with a local specialty and a real buy price")
	check(imports != null and imports.get_child_count() == 20 and imports.get_child(6).text == "—"
		and imports.get_child(7).text.to_int() >= imports.get_child(11).text.to_int(),
		"four highest-priced imports follow the local offers")
	check(interior.find_child("FleetStamp", true, false) != null, "market includes a fleet stamp")
	await check_crt_stack("market", 2, [interior._fac_ledger_panel], crt_capture_dir if profile == "960x540" else "")

	game.balance = 5000
	game._sailors = 20
	game.configure_campaign_flagship("coastal_caravel")
	game._ship = true
	view._render()
	await settle_layout()
	interior = check_facility("trade counter")
	if interior == null: return
	var counter = interior.find_child("TradeCounter", true, false)
	check(counter != null and within(counter.cargo_meter) and within(counter.quantity)
		and within(counter.buy) and within(counter.sell), "trade prices, cargo gauge and both operations fit")
	if counter == null: return
	var arrows: Texture2D = counter.quantity.get_theme_icon("updown")
	check(arrows != null and arrows.resource_path == "res://interior_ui/assets/ui/spin_updown.png"
		and counter.quantity.size.y <= 52, "market quantity uses the brass spinner within a compact field")
	check(interior.top_buttons.has("crew") and interior.top_buttons.has("officers")
		and interior.top_buttons.has("save") and interior.top_buttons.has("crt")
		and interior.top_buttons.has("title"), "ribbon exposes all facility commands")
	var initial := int(counter.cargo_meter.value)
	var id: int = counter.chooser.get_selected_id()
	var stock_before := game.merchant_stock(id)
	var quick := find_button(counter, "×5")
	var full := find_button(counter, "满仓")
	check(quick != null and full != null and find_button(counter, "×1") != null
		and find_button(counter, "×10") != null, "trade mounts all quantity presets")
	if quick == null or full == null: return
	full.pressed.emit()
	check(int(counter.quantity.value) == game.trade_limit(id, true), "full cargo uses the atomic buy limit")
	quick.pressed.emit()
	var buy_quote := game.trade_quote(id, true, 5)
	check(int(counter.quantity.value) == 5 and not counter.buy.disabled, "×5 prepares a five-unit buy")
	counter.buy.pressed.emit()
	check(game.balance == buy_quote.cash_after and game.merchant_stock(id) == stock_before + 5
		and int(counter.cargo_meter.value) == initial + 5
		and interior._fac_npc_quote.text.contains("已买入"), "buy settles and updates the gauge and receipt")
	var sell_quote := game.trade_quote(id, false, 5)
	counter.sell.pressed.emit()
	check(game.balance == sell_quote.cash_after and game.merchant_stock(id) == stock_before
		and int(counter.cargo_meter.value) == initial
		and interior._fac_npc_quote.text.contains("已卖出"), "sell settles and updates the gauge and receipt")


func test_facilities() -> void:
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
		if state.size() > 2: game.seville_slot = state[2]
		if game.location == "church": game._enrico = true
		view._render()
		await settle_layout()
		var interior := check_facility("%s at %s" % [state[0], Game.Seville.clock_text(state[1])])
		if interior == null: continue
		match game.location:
			"inn":
				var recruitment := interior.find_child("SailorQuantity", true, false) as SpinBox
				var hire := interior.find_child("RecruitSailors", true, false) as Button
				check_quantity_action(interior, recruitment, hire, "Red Whale Tavern recruitment")
				var vessel := interior.find_child("SailorDestination", true, false) as OptionButton
				check(within(vessel) and vessel.disabled and vessel.get_theme_color("font_disabled_color") == InteriorTheme.COL_SEPIA,
					"the disabled flagship selector uses the sepia text color")
				var prefix := interior._fac_npc_name.text + "　"
				var greeting := game.daily_greeting()
				var quote := interior._fac_npc_quote.text
				check(greeting.begins_with(prefix) and not quote.begins_with(prefix)
					and quote == InteriorTheme.clean_dialogue_text(greeting.trim_prefix(prefix)),
					"the tavern greeting displays only the dialogue after the speaker heading")
				interior.top_buttons["officers"].pressed.emit()
				await settle_layout()
				var roster := interior.find_child("OfficerRoster", true, false) as Control
				check(within(roster) and interior._fac_ledger_panel.is_ancestor_of(roster),
					"the ribbon opens the officer roster inside the ledger")
				var back := find_button(interior, "返回账簿")
				if back != null: back.pressed.emit()
				check(recruitment != null and recruitment.is_visible_in_tree(), "return restores the recruitment controls")
			"yard":
				var fitting := find_button(interior, "维修与改装")
				if fitting != null: fitting.pressed.emit()
				await settle_layout()
				var controller = view.find_child("FleetFitWindow", true, false)
				check(controller != null and within(controller._service)
					and interior._fac_ledger_panel.is_ancestor_of(controller._service),
					"shipyard refit controls stay in the ledger")
			"pier":
				var supplies = interior.find_child("SupplyCounter", true, false)
				check(supplies != null and within(supplies.quantity) and within(supplies.operation)
					and within(supplies.water_button) and within(supplies.food_button)
					and supplies.quantity.size.y <= 52 and separated(supplies.quantity, supplies.operation),
					"departure office quantity, operation and provision buttons fit")
			"bank":
				var bank = interior.find_child("BankCounter", true, false)
				check(bank != null and within(bank.quantity) and within(bank.operation) and within(bank.submit)
					and bank.quantity.size.y <= 52 and separated(bank.quantity, bank.operation),
					"bank quantity, account selector and submit button fit")
			"church":
				var donation := interior.find_child("ChurchDonation", true, false) as SpinBox
				check_quantity_action(interior, donation, find_button(interior, "捐款"), "church donation")
			"shop", "seville_room":
				if game.location == "seville_room" and game.seville_slot == 4:
					var hour := interior.find_child("InnWakeHour", true, false) as SpinBox
					check_quantity_action(interior, hour, find_button(interior, "住宿至次日"), "inn lodging")
				if game.location == "seville_room" and game.seville_slot != 9: continue
				var icons := 0
				var secret := false
				for node in interior.get_ledger_body().find_children("*", "Button", true, false):
					if node.icon is AtlasTexture and node.icon.get_size() == Vector2(32, 32):
						icons += 1
						if node.text.begins_with("秘宝 · ") and node.theme_type_variation == "CrimsonButton":
							secret = true
				check(icons > 0, "outfitter displays 32x32 item atlas icons")
				if game.seville_tick == 4 and game.location == "shop":
					check(interior._fac_ledger_sub.text.contains("02:00"), "Lisbon's 02:00 counter remains open")
				elif game.seville_tick == 4:
					check(interior._fac_ledger_sub.text.contains("02:00") and secret, "Seville highlights its 02:00 night-only stock")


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


func check_facility(name: String) -> Interior:
	var interior: Interior = view._interior
	check(is_instance_valid(interior) and interior.view_mode == Interior.Mode.FACILITY, name + " mounts facility mode")
	if not is_instance_valid(interior): return null
	check_portrait(interior._fac_npc_portrait, 1, name)
	check_interior_textures(interior, name)
	var dock: Control = view._facility_dock
	var ledger := interior._fac_ledger_panel
	var frame := interior.active_art().get_parent().get_parent() as Control
	check(interior.size.is_equal_approx(root.get_visible_rect().size)
		and ledger.get_global_rect().end.x > safe.end.x - 12.0 and ledger.size.y > 410.0
		and is_equal_approx(frame.size.x / frame.size.y, 1.5)
		and within(frame) and within(ledger) and within(dock) and within(interior._fac_quote_scroll)
		and separated(frame, dock) and separated(ledger, dock)
		and separated(interior._fac_quote_scroll, dock)
		and dock.button_count() == 5, name + " keeps room, quote, ledger and five-button dock inside the safe area")
	var buttons_fit := true
	for button: Button in interior.top_buttons.values():
		buttons_fit = buttons_fit and within(button)
	var cold := false
	for panel in interior.find_children("*", "PanelContainer", true, false):
		var style: StyleBox = panel.get_theme_stylebox("panel")
		if panel.is_visible_in_tree() and style is StyleBoxFlat:
			cold = cold or style.bg_color in [Color("#102a35"), Color("#24434d")]
	var ledger_style := ledger.get_theme_stylebox("panel") as StyleBoxTexture
	check(buttons_fit and not cold and not view._header.is_visible_in_tree() and not view._body.is_visible_in_tree()
		and ledger_style != null and ledger_style.texture.resource_path.ends_with("panel_ledger_page.png"),
		name + " uses the parchment ribbon and leather ledger")
	return interior


func test_other_play_views(touch: bool) -> void:
	var game := Game.new()
	game.balance = 5000
	game._sailors = 20
	game.configure_campaign_flagship("coastal_caravel")
	game._ship = true
	game.location = "square"
	view.game = game
	view._render()
	await settle_layout()
	var town: Control = view.port_ui
	check(within(town._world_clip) and within(town._cmd_box) and within(town._btn_sail)
		and within(find_button(view._body, "去出港所")), "port map, command dock and direct facilities fit")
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
		town.drag_steering = false
		town._apply_responsive_layout()
		await settle_layout()
		check(within(town._dpad_widget) and separated(town._dpad_widget, town._cmd_box), "port touch controls fit separately")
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
	check_portrait(view._sea_dialogue.portrait, 2, "sea dialogue")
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
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == text: return button
	return null
