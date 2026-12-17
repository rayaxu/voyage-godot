extends "./interior_ui_qa.gd"

const Stage := preload("res://rpg_stage/rpg_stage.gd")
const SpriteBank := preload("res://rpg_stage/actor_sprite_bank.gd")
const Bridge := preload("res://port_ui_bridge.gd")
const Market := preload("res://interior_ui/scripts/market_panel.gd")
const Crew := preload("res://interior_ui/scripts/crew_allocation_panel.gd")
const Equipment := preload("res://interior_ui/scripts/equipment_drawer.gd")
const Officers := preload("res://interior_ui/scripts/officer_assignment_panel.gd")
const Shipyard := preload("res://interior_ui/scripts/shipyard_menu_panel.gd")
const CAPTURES := "F:/dsh/tools/godot-appdata"
const PC := Vector2i(960, 540)
const S23U := Vector2i(1158, 540)
var _capture_r7wire := false

const CAPTURE_SUITES := {
	"--live-port-mount": ["port_ui_mount_qa.gd", ""],
	"--isolated-rpg-stage": ["rpg_stage_qa.gd", "F:/dsh/tools/godot-appdata"],
	"--isolated-mobile-ux": ["mobile_ux_qa.gd", "F:/dsh/tools/godot-appdata"],
	"--isolated-crt": ["crt_shader_qa.gd", "F:/dsh/tools/godot-appdata-crt"],
}


func _run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	_capture_r7wire = "--capture-r7wire" in OS.get_cmdline_user_args()
	if _capture_r7wire and DisplayServer.get_name() == "headless":
		push_error("R7 host captures require a window rendering driver")
		quit(1)
		return
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--live-interior-layout":
			await super._run()
			return
		if CAPTURE_SUITES.has(arg):
			_run_capture_suite(CAPTURE_SUITES[arg])
			return
	create_timer(75.0).timeout.connect(func():
		push_error("Live RPG e2e QA did not complete")
		quit(1)
	)
	seed(0x5233a)
	root.size = PC
	view = View.instantiate()
	root.add_child(view)
	view.slots.directory = "user://live-rpg-e2e/%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	check(DirAccess.make_dir_recursive_absolute(view.slots.directory) == OK, "isolated voyage saves")
	view.music.set_muted(true)
	view.crt = true
	await test_joao_voyage()
	await test_other_captains()
	view.queue_free()
	await settle_layout()
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)


func _run_capture_suite(spec: Array) -> void:
	var source_path := (get_script() as Script).resource_path.get_base_dir().path_join(spec[0])
	var source := FileAccess.get_file_as_string(source_path)
	if source.is_empty():
		push_error("Unable to read " + source_path)
		quit(1)
		return
	if spec[0] == "port_ui_mount_qa.gd":
		# The original street keeps door denials and drops permanent labels.
		source = source.replace("view.port_ui._closed_marks.size() >= 1", "view.port_ui._closed_marks.is_empty()")
		source = source.replace("closed facilities carry a marker", "closed facilities have no plaques")
		source = source.replace('view.port_ui._door_prompt_lbl.text.contains("闭市")',
			"not view.port_ui._door_prompt_pill.visible and view.port_ui._door_prompt_lbl.text.is_empty()")
		source = source.replace("the prompt marks the closed shop", "the closed door has no floating label before interaction")
		source = source.replace('view.port_ui._closed_marks.size() == 1, "only the uninvited residence stays closed at 14:00"',
			'view.port_ui._closed_marks.is_empty(), "14:00 opening status updates without adding street plaques"')
	else:
		# Keep the other suites' captures in the isolated APPDATA for this run.
		var path_prefix := '"%s' % spec[1]
		if not source.contains(path_prefix) or DirAccess.make_dir_recursive_absolute("user://regression-artifacts") != OK:
			push_error("Unable to isolate captures for " + source_path)
			quit(1)
			return
		source = source.replace(path_prefix, '"user://regression-artifacts')
	if spec[0] == "rpg_stage_qa.gd":
		# The original suite checks an integer-only fit. Verify the new scale in place.
		var fit := 'minf((stage.size.x - 8.0) / float(info["width_px"]), (stage.size.y - 8.0) / float(info["height_px"]))'
		source = source.replace("stage._room_layer.scale.x == floorf(stage._room_layer.scale.x)",
			"stage._room_layer.scale.is_equal_approx(Vector2.ONE * maxf(1.0, %s))" % fit)
		source = source.replace("nearest-neighbor integer scaling", "nearest-neighbor aspect-fit scaling")
	var suite := GDScript.new()
	suite.source_code = source
	if suite.reload() != OK:
		quit(1)
		return
	set_script.call_deferred(suite)
	call_deferred("_run")


func test_joao_voyage() -> void:
	if not await start_captain("joao"):
		return
	await test_summons()
	var tavern := assert_room("tavern", ["joao", "carlota", "lucia"])
	if tavern == null:
		return
	check(tavern.is_motion_busy() and not view._interior._story_dialogue.visible,
		"João enters the Red Whale Tavern with its first scroll closed")
	click_at(tavern.get_global_rect().get_center())
	check(tavern.current_beat == "0061" and tavern.actor_cell("joao") == Vector2(5, 6),
		"one click fast-forwards to the settled 0061 beat without advancing its message")
	check_speaker("卡洛塔")
	await check_continuous_story_turns(["0062", "0063", "0064"])
	check(view.music.current == Music.TAVERN_TRACK, "the prologue tavern starts with the ordinary tavern cue")
	await press_story_button()
	check(tavern.is_motion_busy() and not view._interior._story_dialogue.visible, "the scroll folds for the walk to Lucia")
	await settle_story_motion()
	check(tavern.current_beat == "0065" and tavern.actor_cell("joao") == Vector2(3, 6)
		and tavern.actor_facing("joao") == "up" and view._interior._story_dialogue.visible,
		"0065 appears after João reaches (3,6) and faces up")
	check(view.music.current == "lucia_song" and (DisplayServer.get_name() == "headless" or
		view.music.stream.resource_path == Music.SCENE_TRACKS.lucia_song), "Lucia's performance cues the imported song in opening.tscn")
	var performance := view._interior as Interior
	var performance_line := performance._story_text_lbl.text
	view._render()
	check(view._interior == performance and view._live_stage == tavern and view.music.current == "lucia_song"
		and performance._story_dialogue.visible and performance._story_text_lbl.text == performance_line,
		"refreshing the performance keeps its current dialogue beat and cue")
	await continue_out_of("inn_intro")
	check(view.music.current == Music.TOWNS.data[0], "leaving the tavern restores the Lisbon street music")

	var town: PortUI = view.port_ui
	check(town != null and view._body.is_ancestor_of(town), "João's opening reaches the real Lisbon PortUI")
	if town == null:
		return
	town.set_process(false)
	town._process(0.0)
	check(town.player_dir == "up" and town._player_sprite.texture == SpriteBank.get_frame("joao", "up", -1)
		and has_sprite_color(town._player_sprite.texture), "north-facing idle João is the opaque MD actor")
	var tick: int = view.game.seville_tick
	var clock := town.find_child("TownClockBadge", true, false) as PanelContainer
	var clock_visible := clock != null and clock.is_visible_in_tree()
	if clock_visible:
		click_at(clock.get_global_rect().get_center())
	check(clock_visible and clock.size.y <= 42 and clock.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and clock.is_ancestor_of(town._lbl_clock_time) and town._lbl_clock_time.text == Bridge.hour_text(view.game)
		and not town._clock_btn.is_visible_in_tree() and view.game.seville_tick == tick,
		"the compact 24-hour clock displays voyage time and ignores clicks")
	check_townsfolk(town)
	place_player(town, Vector2i(17, 21))
	var before_y := town.player_pos.y
	town._set_walk_destination(Vector2i(17, 18))
	town._process(0.19)
	check(town.player_pos.y < before_y and town.player_dir == "up" and town.walk_anim_t > 0,
		"João's northbound walk advances his sprite animation")
	check(view.find_child("TownShortcuts", true, false) == null and view.find_child("VoyageRibbon", true, false) == null,
		"the live Lisbon HUD has no bottom shortcuts or top ribbon")
	var speed := view.find_child("SpeedToggleButton", true, false) as Button
	var menu := view.find_child("CommandMenuButton", true, false) as Button
	check(uses_parchment(speed) and uses_parchment(menu) and speed.text == "1×" and menu.text == "菜单",
		"the matching corner controls use authentic parchment and dark ink")

	root.size = S23U
	await settle_layout()
	await enter_facade("home")
	var manor := assert_room("manor_foyer", ["joao", "marco"])
	if manor == null:
		return
	await reach_story_beat("0025")
	check(manor.actor_cell("joao") == Vector2(5, 8) and manor.actor_facing("joao") == "up"
		and manor.actor_cell("leon") == Vector2(5, 3) and manor._backdrop.texture.resource_path.ends_with("/manor.png"),
		"João reaches the duke on the walkable red carpet before 0025")
	await reach_story_beat("0053")
	manor.set_process(false)
	await press_story_button()
	check(manor.is_motion_busy() and not view._interior._story_dialogue.visible, "0054 remains hidden during Rocco's entrance")
	var clip := Choreography.recording("joao_ferreiro_audience")
	manor._process(17.5 / clip.fps)
	check(manor.actor_cell("rocco").y < 13.0 and manor.actor_cell("rocco").y > 12.0
		and manor.actor_cell("joao").x < 5.0 and manor.actor_cell("joao").x > 4.0,
		"Rocco steps from the doorway while João moves left in the same frames")
	await settle_story_motion()
	check(manor.current_beat == "0054" and manor.actor_cell("rocco") == Vector2(5, 4)
		and manor.actor_facing("rocco") == "up" and manor.actor_cell("joao") == Vector2(4, 8)
		and view._interior._story_dialogue.visible, "0054 opens only after both red-carpet positions settle")
	check_speaker("洛克")
	check(view._interior._story_text_lbl.text == Player.record("joao", "0054").text, "the Rocco scroll displays exact message 0054")
	manor.set_process(true)
	await continue_out_of("manor")

	await enter_facade("yard")
	await press_until("接收赫尔墨斯二号")
	await press_and_settle(find_button(view._interior.story_actions(), "接收赫尔墨斯二号"))
	check(view.game._ship and view.game.sailors > 0, "João receives the actual Hermes II and crew")
	root.size = PC
	await settle_layout()
	await test_shipyard(true)
	await leave_room()
	await enter_facade("church")
	await press_until("邀请神父同行")
	await press_and_settle(find_button(view._interior.story_actions(), "邀请神父同行"))
	await leave_room()
	await enter_facade("church")
	await settle_facility_entry()
	var gift := find_button(view._interior, "收下 1,000 金币")
	await press_and_settle(gift)
	await leave_room()
	check(view.game._enrico and view.game.balance == 1000, "the church's voyage grant funds real purchases")

	await enter_facade("shop")
	await settle_facility_entry()
	await press_and_settle(find_button(view._interior.left_wing_body(), "领取赠礼 · 刺剑"))
	check("刺剑" in view.game.inventory, "the shop grants João his rapier")
	await press_command_tile("CommandEquipmentTile")
	var shop_drawer: Equipment = view._street_equipment
	check(shop_drawer != null and shop_drawer.is_visible_in_tree(), "the shop command opens the equipment drawer")
	if shop_drawer != null:
		await press_and_settle(equipment_action(shop_drawer, "equip_刺剑"))
		await press_and_settle(shop_drawer._close_button)
	await leave_room()
	await test_tavern_message()
	await test_tavern_and_guild()
	await test_market_visit()
	await test_closed_door()
	await test_counter_receipts()
	await test_sailing_hud()
	await test_foreign_investment()
	await test_officer_assignment()


func test_summons() -> void:
	var town: PortUI = view.port_ui
	check(is_instance_valid(town) and town._md_mode and town.port_id == "lisbon"
		and view._body.is_ancestor_of(town), "summons runs on the live MD Lisbon town")
	if not is_instance_valid(town):
		return
	town.set_process(false)
	var clip := Choreography.recording("joao_lisbon_estate_exterior")
	var marks := [Vector2i(22, 13), Vector2i(28, 13), Vector2i(25, 13)]
	var looks := [{}, {}, {}]
	var all_hidden := true
	for frame in 700:
		if not town.is_cutscene_motion_busy():
			break
		all_hidden = all_hidden and not view._town_dialogue.visible
		town._process(1.0 / clip.fps)
		var rocco := town._cutscene_actors.get("rocco") as PortUI.CutsceneActor
		if rocco == null or town._cutscene_frame < 2586.0:
			continue
		for index in marks.size():
			if rocco.position == town._cell_center(marks[index]):
				looks[index][rocco.facing] = true
	check(looks.all(func(faces: Dictionary): return faces.has_all(["left", "right", "down"])),
		"Rocco patrols row 13 and performs measured left and right looks at all three stops")
	check(all_hidden and view._town_dialogue.visible and town._cutscene_waiting_for_beat,
		"the outdoor scroll stays hidden throughout the patrol and opens on its settled beat")
	await settle_layout()
	check_town_speaker("洛克", "rocco")
	var rocco := town._cutscene_actors.get("rocco") as PortUI.CutsceneActor
	check(rocco != null and rocco.position == town._cell_center(marks[2]) and rocco.node.visible
		and not view._town_dialogue.get_global_rect().intersects(rocco.node.get_global_rect()),
		"Rocco is visible at his final lookout tile clear of the scroll")
	check(captain_is_occluded(town), "the VDP roof covers João's sprite at the end of the lookout")
	await capture("r7wire-outdoor-portrait-pc.png", PC)
	await press_and_settle(find_button(view._town_dialogue, "继续"))
	check(town.is_cutscene_motion_busy() and not view._town_dialogue.visible, "the outdoor scroll closes between recorded beats")
	key_press(KEY_ENTER)
	check(town._cutscene_waiting_for_beat and view._town_dialogue.visible and view.game.location == "summons",
		"one confirm skips just the outdoor motion and leaves its dialogue pending")
	await press_and_settle(find_button(view._town_dialogue, "继续"))
	click_at(town.get_global_rect().get_center())
	await settle_layout()
	check_town_speaker("约翰", "joao")
	await press_and_settle(find_button(view._town_dialogue, "继续"))
	check(not view._town_dialogue.visible and town.is_cutscene_motion_busy(), "the final approach keeps the scroll closed")
	click_at(town.get_global_rect().get_center())
	check(town.player_cell() == Vector2i(27, 19) and town.player_dir == "up", "João reaches the actual Red Whale door approach facing up")
	await settle_layout()
	check(view.game.location == "inn_intro", "reaching the prologue's door dispatches the real tavern entry")


func check_town_speaker(speaker: String, asset: String) -> void:
	var portrait := view._town_portrait as TextureRect
	check(view._town_dialogue.is_visible_in_tree() and view._town_speaker.text == speaker
		and portrait.is_visible_in_tree() and Portraits.is_portrait(portrait.texture)
		and portrait.texture.resource_path == "res://art/story/%s.png" % asset
		and portrait.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
		and view._town_dialogue.size.y <= Interior.STORY_DIALOGUE_HEIGHT,
		"the compact exterior scroll shows %s's matching 40x48 portrait" % speaker)


func captain_is_occluded(town: PortUI) -> bool:
	var player := town._player_sprite
	var roof := town._roof_overlay
	if not player.is_visible_in_tree() or roof.texture == null or roof.get_index() <= town._actor_layer.get_index():
		return false
	var mask := roof.texture.get_image()
	var sprite := player.texture.get_image()
	var origin := Vector2i(player.position / (float(town.tile_size) / PortUI.MD_TILE))
	for y in sprite.get_height():
		for x in sprite.get_width():
			if sprite.get_pixel(x, y).a > 0.0 and mask.get_pixelv(origin + Vector2i(x, y)).a >= 0.99:
				return true
	return false


func check_continuous_story_turns(beats: Array[String]) -> void:
	var interior := view._interior as Interior
	var stage := view._live_stage as Stage
	var scroll := interior._story_dialogue
	var visibility_changes: Array[bool] = []
	var track_visibility := func(): visibility_changes.append(scroll.visible)
	scroll.visibility_changed.connect(track_visibility)
	for beat: String in beats:
		var prior_text := view._interior._story_text_lbl.text as String
		await press_story_button()
		var reused: bool = is_instance_valid(interior) and view._interior == interior and view._live_stage == stage
		check(reused and stage.current_beat == beat and interior._story_dialogue == scroll
			and scroll.is_visible_in_tree() and interior._dialogue_visible and visibility_changes.is_empty()
			and interior._story_text_lbl.text != prior_text, "Continue reaches %s in place without a visibility change" % beat)
	if is_instance_valid(scroll):
		scroll.visibility_changed.disconnect(track_visibility)


func assert_room(room: String, actors: Array) -> Stage:
	var interior: Interior = view._interior
	var stage := interior._live_stage as Stage if is_instance_valid(interior) else null
	check(stage != null and stage.get_parent() == interior.active_art() and interior.active_art().texture == null,
		"%s lives in the real opening scene's room frame" % room)
	if stage == null:
		return null
	check(stage._backdrop.texture != null and stage._backdrop.texture.resource_path == "res://art/rooms/%s.png" % room,
		"%s uses the clean VDP layer" % room)
	if stage._backdrop.texture != null:
		var art_size := stage._backdrop.texture.get_size()
		var zoom := maxf(1.0, minf((stage.size.x - 8.0) / art_size.x, (stage.size.y - 8.0) / art_size.y))
		check(stage.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
			and stage._room_layer.scale.is_equal_approx(Vector2.ONE * zoom)
			and stage._room_layer.position.is_equal_approx(((stage.size - art_size * zoom) * 0.5).round()),
			"%s fills its frame with a centered nearest-neighbor room and cast" % room)
	var mask := interior.active_art().get_node_or_null("CRTMask") as Control
	check(mask != null and mask.is_visible_in_tree() == view.crt and mask.get_index() > stage.get_index(),
		"CRT covers the live %s cast and room" % room)
	for actor: String in actors:
		check(stage.has_actor(actor) and stage._actors[actor].sprite.texture != null,
			"%s has a textured %s actor" % [room, actor])
	return stage


func check_speaker(speaker: String) -> void:
	var interior: Interior = view._interior
	check(interior._story_dialogue.is_visible_in_tree() and interior._story_speaker_lbl.text == speaker
		and interior._story_portrait.texture == Portraits.for_person(speaker, view.game.captain_id)
		and Portraits.is_portrait(interior._story_portrait.texture), "the scroll displays %s and the matching 40x48 portrait" % speaker)


func check_townsfolk(town: PortUI) -> void:
	var clear_of_facades := true
	var blocked := true
	for building: Dictionary in town.buildings:
		var x := int(building.door_tx)
		var y := int(building.door_ty)
		var footprint := Rect2i(x - 2, y - 3, 5, 4)
		for bounds: Rect2i in [footprint, town._building_footprint(building)]:
			for row in range(bounds.position.y, bounds.end.y):
				for column in range(bounds.position.x, bounds.end.x):
					blocked = blocked and not town._is_npc_walkable_cell(column, row)
		for cell: Vector2i in [building.door_cell, building.approach_cell]:
			blocked = blocked and not town._is_npc_walkable_cell(cell.x, cell.y)
		for index in town._npc_cells.size():
			for cell: Vector2i in [town._npc_cells[index], town._cell_at(town._npc_positions[index])]:
				clear_of_facades = clear_of_facades and not footprint.has_point(cell) \
					and cell not in [building.door_cell, building.approach_cell]
	check(blocked, "the current ROM facade footprints and both doorway cells reject NPCs")
	for index in town.npcs.size():
		var anchor: Vector2i = town.NPC_ANCHORS[town.npcs[index].id]
		check(town._npc_cells[index] == anchor and town._md_tiles[anchor.y * town.map_w + anchor.x] == 0x1c,
			"%s starts on the chosen cobblestone anchor" % town.npcs[index].id)
	var previous := -INF
	var sorted := true
	for sprite: Control in town._actor_layer.get_children():
		var foot := sprite.position.y + sprite.size.y
		sorted = sorted and foot >= previous
		previous = foot
	check(town._npc_cells.size() == 3 and clear_of_facades and sorted,
		"three townsfolk avoid roofs, walls and both door tiles and share the captain's foot-Y sort")


func uses_parchment(button: Button) -> bool:
	if button == null or not button.is_visible_in_tree():
		return false
	var surface := button.get_theme_stylebox("normal") as StyleBoxTexture
	return surface != null and surface.texture == InteriorTheme.get_tex("btn_normal") \
		and button.get_theme_color("font_color") == InteriorTheme.COL_INK


func has_sprite_color(texture: Texture2D) -> bool:
	if texture == null:
		return false
	var image := texture.get_image()
	for y in image.get_height():
		for x in image.get_width():
			var color := image.get_pixel(x, y)
			if color.a > 0.5 and color.get_luminance() > 0.2:
				return true
	return false


func test_market_visit() -> void:
	var game: Game = view.game
	game.seville_tick = 28
	view._render()
	await settle_layout()
	var tick := game.seville_tick
	var day := game._bank_elapsed_days
	await enter_facade("market")
	var room := assert_room("market", ["captain", "trader"])
	var market: Market = view._market_panel
	check(market != null and view._interior._fac_ledger_panel.is_ancestor_of(market),
		"the real market mounts the two-step ledger beside its live stage")
	if room == null or market == null:
		return
	var exit_cost := int(game._active_visit.entry_cost)
	var visit := int(game._active_visit.visit_id)
	var approach: Vector2i = game._active_visit.return_cell
	var greeting := game.visit_greeting()
	var quote: String = view._interior._fac_npc_quote.text
	check(not quote.strip_edges().is_empty() and room.is_motion_busy() and game.seville_tick == tick
		and not view._interior._fac_dialogue.visible and not view._interior._fac_ledger_panel.visible
		and not view._interior._fac_right_panel.visible, "the market walks in with both wings and the greeting closed")
	await settle_facility_entry()
	var arrived := room.actor_cell("captain")
	check(not room.is_motion_busy() and arrived == Vector2(11, 7) and view._interior._fac_dialogue.visible,
		"entry_arrived opens the market greeting at the counter")
	for resolution in [PC, S23U]:
		root.size = resolution
		await settle_layout()
		check_three_columns("market", resolution, market._goods_grid)
	var no_equipment := true
	for button: Button in view._interior.find_children("*", "Button", true, false):
		if button.is_visible_in_tree():
			no_equipment = no_equipment and "卸下刺剑" not in button.text and "卸下刺剑" not in button.tooltip_text
	check(no_equipment, "market and facility commands contain no rapier removal action")

	var buy_rows := game.market_buy_rows()
	check(market._row_buttons.keys().front() == 11, "dairy is the first Lisbon commodity tile")
	var chosen := -1
	for row: Dictionary in buy_rows:
		if int(row.limit) >= 2:
			chosen = int(row.id)
			break
	check(chosen >= 0, "the market quotes an affordable cargo from the live model")
	if chosen < 0:
		return
	var balance := game.balance
	var owned := game.merchant_stock(chosen)
	check(market._confirm.disabled, "trade confirmation waits for a commodity selection")
	await press_and_settle(market._row_buttons[chosen])
	check(market._ship_card.visible and not market._quantity_row.visible and market._confirm.disabled,
		"choosing a commodity asks for its receiving ship before quantity")
	await press_and_settle(market._ship_choices.get_node_or_null("MarketShip_0") as Button)
	await press_and_settle(market._steppers[2])
	check(game.balance == balance and market._quantity.text == "2", "ship selection and quantity leave gold unchanged until confirmation")
	var buy := game.trade_quote(chosen, true, 2)
	await press_and_settle(market._confirm)
	check(game.balance == int(buy.cash_after) and game.merchant_stock(chosen) == owned + 2,
		"confirm buy debits exactly the quoted amount and adds the stock")
	check(view._interior._fac_notice_label.text.contains("已买入") and game.consume_notice().is_empty(),
		"the model's buy receipt is consumed into the ledger strip")
	check(view._interior._fac_npc_quote.text == quote and game.visit_greeting() == greeting,
		"buying preserves the visit's proprietor scroll")

	await press_and_settle(market._tabs[Market.Page.OVERVIEW])
	await press_and_settle(market._tabs[Market.Page.SELL])
	await press_and_settle(market._row_buttons.get(chosen) as Button)
	var preview := game.sell_all_cargo_preview()
	check(not market._sell_all.disabled and market._sell_all.text.contains("一键全部卖出")
		and market._sell_all.text.contains(market._gold(int(preview.total_gold))),
		"sell-all advertises the actual model's credit")
	check(view._live_stage == room and room.actor_cell("captain") == arrived and not room.is_walking(),
		"buying and changing tabs preserve the captain's arrived live stage")
	balance = game.balance
	await press_and_settle(market._sell_all)
	check(game.balance == balance + int(preview.total_gold) and game.merchant_stock(chosen) == 0
		and game.sell_all_cargo_preview().total_boxes == 0, "one click sells all cargo at the exact preview price")
	check(view._interior._fac_notice_panel.visible and view._interior._fac_notice_label.text.contains("已卖出")
		and view._interior._fac_npc_quote.text == quote and game.consume_notice().is_empty(),
		"sell-all uses the receipt strip without replacing the proprietor scroll")

	view._render()
	await settle_layout()
	check(view._live_stage == room and room.actor_cell("captain") == arrived and not room.is_walking()
		and int(game._active_visit.visit_id) == visit and game.seville_tick == tick
		and view._interior._fac_npc_quote.text == quote and view._interior._fac_ledger_panel.visible
		and view._interior._fac_right_panel.visible,
		"a same-visit host rebuild preserves the walk, greeting, visit ID and frozen time")
	await test_equipment_drawer()
	await test_crew_drawer()
	await leave_room()
	var clock_delta := game.seville_tick - tick if game._bank_elapsed_days == day else 48 - tick
	check(view.port_ui != null and view.port_ui.player_cell() == approach and view.port_ui.player_dir == "up"
		and exit_cost in [1, 2, 3] and clock_delta == exit_cost,
		"exiting restores the precise market approach and applies its recorded %d ticks" % exit_cost)
	await enter_facade("market")
	check(view._live_stage != room and view._live_stage.is_walking() and int(game._active_visit.visit_id) != visit,
		"a fresh market visit starts a new entry walk")
	await leave_room()


func test_tavern_and_guild() -> void:
	view.game.seville_tick = 36
	view._render()
	await settle_layout()
	await enter_facade("tavern")
	var room := assert_room("tavern", ["captain", "lucia", "patron"])
	if room == null:
		return
	check(room.is_motion_busy() and not view._interior._fac_dialogue.visible and not view._interior._fac_ledger_panel.visible,
		"the ordinary tavern entry gates its greeting and service tiles")
	await settle_facility_entry()
	for resolution in [PC, S23U]:
		root.size = resolution
		await settle_layout()
		check_three_columns("tavern", resolution, view._interior.left_wing_body().get_node_or_null("ActionTileGrid") as GridContainer)
	var cash: int = view.game.balance
	await press_and_settle(find_button(view._interior.left_wing_body(), "请水手喝酒 · 每瓶 3 金币"))
	check(view.game.balance == cash, "opening the bottle quote leaves gold unchanged")
	await press_and_settle(find_button(view._interior.left_wing_body(), "请喝 1 瓶 · 3 金币"))
	check(view.game.balance == cash - 3, "confirming one bottle spends three gold")
	await press_and_settle(find_button(view._interior.left_wing_body(), "返回酒馆柜台"))
	var crew: int = view.game.sailors
	await press_and_settle(find_button(view._interior.left_wing_body(), "解雇水手"))
	await press_and_settle(find_button(view._interior.left_wing_body(), view.game.ship_name))
	await press_and_settle(find_button(view._interior.left_wing_body(), view.game.ship_name + " · 解雇 1 名水手"))
	check(view.game.sailors == crew - 1 and view.game.balance == cash - 3, "dismissing one sailor updates only the crew")
	await press_and_settle(find_button(view._interior.left_wing_body(), "返回酒馆柜台"))
	await press_and_settle(find_button(view._interior.left_wing_body(), "雇用水手"))
	await press_and_settle(view._interior.find_child("RecruitSailors", true, false) as Button)
	check(view.game.sailors == crew, "hiring a replacement restores the original sailing watch")
	await press_and_settle(find_button(view._interior.left_wing_body(), "返回酒馆柜台"))
	room.set_process(false)
	var before := room.actor_cell("captain")
	send_key(KEY_D, true)
	room._process(0.24)
	send_key(KEY_D, false)
	room._process(0.01)
	await settle_layout()
	check(room.actor_cell("captain").x > before.x and not view._interior._fac_ledger_panel.visible,
		"WASD moves João away from the counter and folds both wings")
	click_at(npc_point(room, "lucia"))
	finish_room_walk(room)
	await settle_layout()
	check(view._facility_npc_id == "lucia" and view._interior._fac_npc_name.text == "露琪亚"
		and view._interior._fac_dialogue.visible and view._interior._fac_right_panel.visible,
		"tapping Lucia walks to her and restores both business wings with her greeting")
	await walk_out_of_room(room, Vector2i(5, 12))
	check(view.game.location == "square" and view.port_ui != null, "walking down into the tavern door returns to Lisbon")
	view.game.seville_tick = 28
	view._render()
	await settle_layout()
	await enter_facade("guild")
	room = assert_room("guild", ["captain", "guild_clerk"])
	if room == null:
		return
	check(not room.is_motion_busy() and room._free_walk_enabled and room.actor_cell("captain") == Vector2(7, 10),
		"the guild hands control to the player on the door tile")
	room.set_process(false)
	click_at(npc_point(room, "guild_clerk"))
	finish_room_walk(room)
	await settle_layout()
	check(view._facility_npc_id == "guild_clerk" and room.actor_cell("captain") != Vector2(7, 10)
		and view._interior._fac_dialogue.visible and view._interior._fac_ledger_panel.visible,
		"the guild clerk is reachable across the counter and opens the guild business")
	await walk_out_of_room(room, Vector2i(7, 10))
	check(view.game.location == "square" and view.port_ui != null, "walking down into the guild door returns to Lisbon")
	await enter_facade("guild")
	await press_and_settle(view._facility_dock._buttons[1])
	check(view.game.location == "square" and view.port_ui.active_modal == "_quicknav", "the dock's directory works directly from a room")
	view.port_ui.close_drawer()


func check_three_columns(name: String, resolution: Vector2i, grid: GridContainer) -> void:
	var interior: Interior = view._interior
	var left := interior._fac_ledger_panel.get_global_rect()
	var right := interior._fac_right_panel.get_global_rect()
	var stage := interior.active_art().get_global_rect()
	var axis := root.get_visible_rect().size.x * 0.5
	check(interior._fac_ledger_panel.visible and interior._fac_right_panel.visible and interior._fac_dialogue.visible
		and is_equal_approx(left.size.x, right.size.x) and left.end.x <= stage.position.x and stage.end.x <= right.position.x
		and absf(stage.get_center().x - axis) <= 24.0, "%s %s stage offset %.2f px and equal service wings" % [name, resolution, stage.get_center().x - axis])
	var tiles := 0
	var proportion := true
	if is_instance_valid(grid):
		for tile: Node in grid.get_children():
			if tile is Button:
				tiles += 1
				proportion = proportion and tile.size.y >= 64.0 and absf(tile.size.x / tile.size.y - 4.0 / 3.0) <= 0.035
	check(is_instance_valid(grid) and grid.columns == 2 and tiles >= 2 and proportion,
		"%s %s has %d touch targets in a two-column 4:3 grid" % [name, resolution, tiles])


func test_tavern_message() -> void:
	view.game.seville_tick = 36
	view._render()
	await settle_layout()
	await enter_facade("tavern")
	check(view.game.farewell_page == 0 and view._interior.view_mode == Interior.Mode.STORY
		and view._live_stage.is_motion_busy() and not view._interior._story_dialogue.visible,
		"the Red Whale facade starts the farewell entry automatically")
	check(find_button(view._interior.left_wing_body(), "向酒馆的朋友道别") == null,
		"farewell stays off the business wing")
	await reach_story_beat("0069")
	await check_continuous_story_turns(["0070", "0071", "0072"])
	await reach_story_beat("0082")
	await check_continuous_story_turns(["0083"])
	await reach_story_beat("0087")
	var room: Stage = view._live_stage
	var clip := Choreography.recording("joao_red_whale_message")
	room.set_process(false)
	await press_story_button()
	var left_at := -1
	var returned_at := -1
	var at_door := false
	var hidden := true
	for frame in 560:
		if not room.is_motion_busy():
			break
		hidden = hidden and not view._interior._story_dialogue.visible
		room._process(1.0 / clip.fps)
		var present: bool = room._actors["lucia"].sprite.visible
		var replay_frame := floori(room._replay_frame)
		if not present and left_at < 0:
			left_at = replay_frame
			at_door = room.actor_cell("lucia") == Vector2(5, 12)
		elif present and left_at >= 0 and returned_at < 0:
			returned_at = replay_frame
			at_door = at_door and room.actor_cell("lucia") == Vector2(5, 12)
	check(at_door and returned_at - left_at == 177 and hidden,
		"Lucia walks out through (5,12), stays offstage for 177 frames, and returns with the scroll hidden")
	check(room.current_beat == "0088" and room.actor_cell("lucia") == Vector2(3, 4)
		and view._interior._story_text_lbl.text == Player.record("joao", "0088").text
		and view._interior._story_dialogue.visible, "0088 opens after Lucia returns behind the bar at (3,4)")
	room.set_process(true)
	await continue_out_of("inn")
	check(view.game._tavern_gift, "the farewell completes through the original voyage model")
	await enter_facade("inn")
	await settle_facility_entry()
	await check_lodging(Game.MOTHER_VISIT_TICK >> 1, DisplayServer.get_name() != "headless")
	await enter_facade("home")
	check(view.game.mother_page == 0 and view._interior.view_mode == Interior.Mode.STORY,
		"the invited night visit begins when João enters the manor")
	await continue_out_of("home")
	check(view.game._visited_mother, "the return visit unlocks the Red Whale's regular business through the model")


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
	await check_lodging(8, rendered)


func check_lodging(wake_hour: int, rendered: bool) -> void:
	var game: Game = view.game
	var inn := view._interior as Interior
	assert_room("inn", ["captain", "innkeeper", "lodger"])
	var stay := find_button(inn, "住宿至次日")
	var hour := inn.find_child("InnWakeHour", true, false) as SpinBox
	if stay == null or hour == null:
		check(false, "the lodging counter exposes a wake time and overnight action")
		return
	hour.value = wake_hour
	var music := view.music as Music
	var muted := music.muted
	music.set_muted(false)
	var town_track := music.current
	var day := game._bank_elapsed_days
	var door: Vector2i = game.facility_steps()[4]
	var scroll := inn.right_wing_body().get_parent() as ScrollContainer
	scroll.ensure_control_visible(stay)
	await settle_layout()
	click_at(stay.get_global_rect().get_center())
	var layer := view._inn_sleep_layer as CanvasLayer
	check(layer != null and game.seville_slot == 4 and game._bank_elapsed_days == day,
		"lodging starts with a fade while the visit is still open")
	if layer == null:
		music.set_muted(muted)
		return
	stay.pressed.emit()
	var curtain := layer.get_child(0) as ColorRect
	var morning := curtain.get_node("WakeNotice") as Label
	while game._bank_elapsed_days == day and is_instance_valid(view._inn_sleep_layer):
		await process_frame
	var jingle := music.get_node_or_null("sfx_inn_sleep") as AudioStreamPlayer
	check(game._bank_elapsed_days == day + 1 and game.seville_tick == wake_hour * 2 and game.location == "square"
		and curtain.color == Color.BLACK and curtain.modulate.a == 1.0 and curtain.size == root.get_visible_rect().size
		and morning.modulate.a == 0.0 and (not rendered or (music.stream_paused and jingle != null and jingle.playing
		and absf(jingle.stream.get_length() - 5.66) < 0.05)), "blackout settles one stay and plays the imported lullaby over paused town music")
	while morning.modulate.a < 1.0 and is_instance_valid(view._inn_sleep_layer):
		await process_frame
	check(morning.text == "一夜好眠…… 次日 %02d:00" % wake_hour and morning.modulate.a == 1.0
		and morning.get_theme_color("font_color") == InteriorTheme.COL_GOLD_HI and curtain.modulate.a == 1.0
		and (not rendered or music.stream_paused), "the chosen wake time fades in warm gold on a black screen")
	while is_instance_valid(view._inn_sleep_layer):
		await process_frame
	check(is_instance_valid(view.port_ui) and view.port_ui.player_cell() == door and game._bank_elapsed_days == day + 1
		and music.current == town_track and not music.stream_paused, "fade-out returns to the inn door with town music and the new clock")
	music.set_muted(muted)


func test_equipment_drawer() -> void:
	await press_command_tile("CommandEquipmentTile")
	var drawer := view._street_equipment as Equipment
	check(drawer != null and drawer.is_visible_in_tree(), "the equipment command opens an independent drawer")
	if drawer == null:
		return
	await press_and_settle(equipment_action(drawer, "unequip"))
	check(view.game.equipped_weapon.is_empty() and drawer.is_visible_in_tree(), "unequip updates the model and keeps the drawer open")
	await press_and_settle(equipment_action(drawer, "equip_刺剑"))
	check(view.game.equipped_weapon == "刺剑" and drawer._slot_labels["weapon"].text == "刺剑",
		"equipping the rapier updates the real slot")
	await press_and_settle(drawer._close_button)


func test_crew_drawer() -> void:
	var game: Game = view.game
	# Add a staffed second ship so the two tabs exercise independent writes.
	var design := Game.FleetYard.Shipyard.native_shipyard_model("caravela_latina").duplicate()
	design.name = "西风号"
	game._append_yard_vessel("westwind", "caravela_latina", design)
	Game._set_escort_crew(game.fleet_prizes[0], 12)
	view._update_interior_status(view._interior._lbl_room_title.text)
	var roster := game.fleet_yard_roster()
	var vessel := roster[0]
	var escort := roster[1]
	await press_command_tile("CommandCrewTile")
	var panel := view.find_child("CrewAllocationPanel", true, false) as Crew
	check(panel != null and panel.is_visible_in_tree() and panel._ships.size() == 2
		and panel._ships[0].total == vessel.crew and panel._ships[0].minimum == int(design.minimum_crew)
		and panel._ships[1].total == escort.crew and panel._ships[1].minimum == escort.minimum_crew,
		"crew allocation reads the flagship and escort's headcounts and operating minimums")
	if panel == null:
		return
	check(panel._ships[0].name == "赫尔墨斯二号" and panel._ships[0].total == 20
		and panel._ships[0].minimum > 0 and panel._ships[0].minimum < 20
		and panel._status.text == "操船人数达标", "Hermes II has enough sailors on its starting watch")
	check(uses_parchment(find_button(view._port_popup, "任命航海士")), "officer appointments use the parchment button skin")
	await press_and_settle(panel._presets[Crew.Preset.SAILING])
	check(panel._drafts[0] == Vector3i(vessel.crew, 0, 0) and panel._sliders[0].size.y >= 32.0,
		"the large preset and sliders show the full-sailing draft")
	await press_and_settle(panel._apply)
	check(game.crew_watch("flagship") == [100, 0, 0] and view._interior._fac_notice_label.text.contains("已登记"),
		"applying the preset commits the real flagship watch and shows a receipt")
	await press_command_tile("CommandCrewTile")
	panel = view.find_child("CrewAllocationPanel", true, false) as Crew
	await press_and_settle(panel.find_child("Ship_1", true, false) as Button)
	await press_and_settle(panel._presets[Crew.Preset.LOOKOUT])
	await press_and_settle(panel._apply)
	check(game.crew_watch(escort.id) == [0, 100, 0] and game.crew_watch("flagship") == [100, 0, 0],
		"an escort preset writes only the chosen vessel's allocation")
	game.fleet_prizes.pop_back()
	game._yard_fittings.erase(escort.id)


func test_closed_door() -> void:
	var game: Game = view.game
	game.seville_tick = 4
	view._render()
	await settle_layout()
	var town: PortUI = view.port_ui
	await enter_facade("market")
	check(view.port_ui == town and view._interior == null and game.location == "square" and game.seville_tick == 4,
		"the closed market leaves João and the clock on the same street")
	check(town._door_prompt_lbl.text.contains("交易所") and town._door_prompt_lbl.text.contains("02:00")
		and game.door_denied_notice.is_empty(), "the refusal is consumed into the door bubble")


func test_counter_receipts() -> void:
	var game: Game = view.game
	game.seville_tick = 28
	game.credit_cash(1800)
	view._render()
	await settle_layout()
	await enter_facade("bank")
	await settle_facility_entry()
	var bank = view._interior.find_child("BankCounter", true, false)
	await press_and_settle(find_button(view._interior.left_wing_body(), "取款"))
	check(bank.operation.selected == 1, "the bank's left tile selects the service on its right counter")
	await press_and_settle(find_button(view._interior.left_wing_body(), "存款"))
	bank.quantity.value = 50
	var cash := game.balance
	await press_and_settle(bank.submit)
	check(game.balance == cash - 50 and game.bank_account == 50 and game.consume_notice().is_empty()
		and view._interior._fac_notice_label.text.contains("账户余额 50 金币"),
		"the bank settles the deposit and consumes the detailed model receipt")
	await leave_room()
	await enter_facade("pier")
	var counter = view._interior.find_child("SupplyCounter", true, false)
	var greeting := game.visit_greeting()
	var quote: String = view._interior._fac_npc_quote.text
	var stage: Stage = view._live_stage
	await settle_facility_entry()
	var water := game.ship_supply(0, "water")
	var price := game.supply_price("water")
	cash = game.balance
	await press_and_settle(counter.water_button)
	check(game.ship_supply(0, "water") == water + game.SUPPLY_SCALE and game.balance == cash - price
		and view._interior._fac_notice_label.text.contains("已补给") and game.consume_notice().is_empty(),
		"provisions update the actual hold and the ledger receipt")
	check(not greeting.is_empty() and view._interior._fac_npc_quote.text == quote
		and game.visit_greeting() == greeting and view._live_stage == stage and not stage.is_walking(),
		"repainting after supply keeps the nonempty visit greeting and the arrived stage")
	await leave_room()


func test_sailing_hud() -> void:
	var town: PortUI = view.port_ui
	key_press(KEY_Q)
	await settle_layout()
	var portrait: TextureRect = town._drawer_npc_portrait
	check(town.active_modal == "_sail" and portrait.is_visible_in_tree()
		and Portraits.is_portrait(portrait.texture) and portrait.texture.resource_path.ends_with("/harbormaster.png")
		and town.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"the top-layer sail confirmation uses the original nearest-neighbor port officer portrait")
	town.close_drawer()
	await enter_facade("pier")
	await settle_facility_entry()
	await press_and_settle(view._facility_dock._buttons.back())
	var ledger: VBoxContainer = view._interior.get_ledger_body()
	var confirm := find_button(ledger, "确认出港")
	if confirm != null:
		var scroll := ledger.get_parent() as ScrollContainer
		scroll.ensure_control_visible(confirm)
		await settle_layout()
	await press_and_settle(confirm)
	var chart: Control = view.sea
	var hud: SailingHUD = view.hud
	check(view.game.is_at_sea() and is_instance_valid(chart) and is_instance_valid(hud),
		"João departs Lisbon through the real pier and mounts SailingHUD")
	if not is_instance_valid(chart) or not is_instance_valid(hud):
		return
	chart.set_physics_process(false)
	view.game.update_sailing_weather(chart.ship_position())
	view.hud_bridge.push_status()
	check(hud.visible and not view._sailing_status.is_visible_in_tree()
		and not chart._dock_button.is_visible_in_tree() and not view._sea_chart_button.is_visible_in_tree(),
		"the touch HUD replaces the duplicate chart status, chart and docking controls")
	var deck_buttons := [view._sea_watch_button, view._sea_shore_button]
	var clear_of_hud := true
	for shortcut: Button in deck_buttons:
		if not uses_parchment(shortcut):
			clear_of_hud = false
			continue
		for button: Button in hud.safe_margin.find_children("*", "Button", true, false):
			clear_of_hud = clear_of_hud and not shortcut.get_global_rect().intersects(button.get_global_rect())
	check(clear_of_hud, "both parchment shortcuts remain visible and clear of the touch command buttons")
	var overlay := await open_command_overlay()
	if overlay == null:
		check(false, "the sea command menu opens over the chart")
	else:
		var display := overlay.find_child("CommandDisplayTile", true, false) as Button
		var original_crt: bool = view.crt
		await press_and_settle(display)
		check(view.crt != original_crt and display != null and display.text.contains(view._display_mode_name()),
			"the display tile switches the live chart and updates its caption")
		await press_and_settle(display)
		check(view.crt == original_crt, "the display tile restores the previous rendering mode")
		await press_and_settle(overlay.find_child("CloseCommandOverlay", true, false) as Button)
	var wind_report: SceneTreeTimer = hud._log_timer
	if wind_report != null and wind_report.time_left > 0.0:
		await wind_report.timeout
	check(not hud.log_banner.visible, "the wind report expires before docking")

	root.size = PC
	await settle_layout()
	check(not hud.visible and view._sailing_status.is_visible_in_tree()
		and uses_parchment(chart._dock_button) and uses_parchment(view._sea_chart_button),
		"desktop resize restores its chart commands with the same parchment skin")
	key_press(KEY_C)
	await settle_layout()
	var commands: SeaCommandsPanel = view._sea_commands_panel
	check(is_instance_valid(commands) and commands._voyage_line.text.contains("航海 1 天")
		and view._sailing_status.text.begins_with("航海 1 天"), "chart and sea commands both show voyage day one")
	key_press(KEY_ESCAPE)
	await settle_layout()
	root.size = S23U
	await settle_layout()
	await press_and_settle(hud.btn_dock)
	check(view.game.location == "pier" and is_instance_valid(view._facility_dock), "the touch HUD docks at Lisbon through the voyage model")
	if is_instance_valid(view._facility_dock):
		await leave_room()


func test_foreign_investment() -> void:
	var game: Game = view.game
	# Use an investable port. The Lisbon model protects the capital.
	game.location = "bordeaux"
	game.seville_tick = 28
	view.street_cell = game.facility_steps()[3]
	view._render()
	await settle_layout()
	await enter_facade("market")
	await settle_facility_entry()
	var market: Market = view._market_panel
	check(market != null and view._interior._fac_ledger_panel.is_ancestor_of(market), "foreign slot 0 uses the same ledger")
	if market == null:
		return
	var cash := game.balance
	var port_id := game.current_port_id()
	var pending := int(game.economy.port_state(port_id).commerce_pending)
	await press_and_settle(market._invest)
	var amount := view._port_popup.find_child("InvestmentAmount", true, false) as SpinBox
	amount.value = 100
	await press_and_settle(find_button(view._port_popup, "投资商业"))
	check(game.balance == cash - 100 and int(game.economy.port_state(port_id).commerce_pending) == pending + 100
		and view._interior._fac_notice_label.text.contains("已投资"), "commercial investment commits through the economy and issues a receipt")
	await leave_room()
	await enter_facade("yard")
	await test_shipyard(false)
	await leave_room()


func check_shipyard_menu(interior: Interior) -> Shipyard:
	var panel := interior.left_wing_body().get_node_or_null("ShipyardMenuPanel") as Shipyard
	if panel == null:
		check(false, "the shipyard mounts its panel in the left wing")
		return null
	var grid := panel.find_child("ShipyardMainGrid", true, false) as GridContainer
	check_three_columns("shipyard", root.size, grid)
	check(panel._detail.get_parent() == interior.right_wing_body() and grid != null and grid.get_child_count() == 6,
		"the six categories share the two wings with the shipyard ledger")
	check(interior._fac_dialogue.is_visible_in_tree() and interior._fac_dialogue.size.y <= Interior.FACILITY_DIALOGUE_HEIGHT
		and Portraits.is_portrait(interior._fac_npc_portrait.texture), "the shipwright keeps the compact portrait scroll")
	return panel


func test_shipyard(capture_pc: bool) -> void:
	await settle_facility_entry()
	var interior := view._interior as Interior
	var panel := check_shipyard_menu(interior)
	if panel == null:
		return
	if capture_pc:
		await capture("r7wire-shipyard-pc.png", PC)
	await press_and_settle(panel.find_child("Category_remodel", true, false) as Button)
	check(panel.find_child("RemodelCategories", true, false) != null
		and panel.find_child("RemodelVessel", true, false) == null,
		"remodel shows the refit categories before any vessel picker")
	await press_and_settle(panel.find_child("Refit_rename", true, false) as Button)
	var selector := panel.find_child("RemodelVessel", true, false) as OptionButton
	check(selector != null and selector.selected == -1 and panel._detail.find_child("ShipyardQuote", true, false) == null,
		"choosing a refit asks which ship before showing a quote")
	if selector != null and selector.item_count > 0:
		selector.select(0)
		selector.item_selected.emit(0)
		await settle_layout()
		check(panel._detail.find_child("ShipyardQuote", true, false) != null, "choosing the ship opens the live quote")
	await press_and_settle(panel.find_child("BackToShipyardMenu", true, false) as Button)
	if capture_pc:
		return
	var game: Game = view.game
	var stage: Stage = view._live_stage
	var port_id := game.current_port_id()
	var cash := game.balance
	var pending := int(game.economy.port_state(port_id).industry_pending)
	await press_and_settle(panel.find_child("Category_invest", true, false) as Button)
	var amount := panel._detail.find_child("ShipyardAmount_amount", true, false) as LineEdit
	if amount == null:
		check(false, "foreign slot 2 offers industrial investment")
		return
	amount.text = "100"
	amount.text_changed.emit(amount.text)
	await press_and_settle(panel._confirm)
	check(game.balance == cash - 100 and int(game.economy.port_state(port_id).industry_pending) == pending + 100
		and view._interior == interior and view._live_stage == stage and view._shipyard_panel == panel
		and panel._category_id == "invest" and int(panel._data.balance) == cash - 100,
		"foreign shipyard investment commits and refreshes the open submenu in place")


func test_officer_assignment() -> void:
	var game: Game = view.game
	game.location = "seville"
	game.seville_tick = 28
	game.balance = 80000
	view.street_cell = game.facility_steps()[3]
	view._render()
	root.size = S23U
	await settle_layout()
	await enter_facade("tavern")
	await settle_facility_entry()
	var interior := view._interior as Interior
	await press_command_tile("CommandOfficersTile")
	var panel := view.find_child("OfficerAssignmentPanel", true, false) as Officers
	check(panel != null and panel._page == Officers.Page.APPOINTMENTS, "the command menu opens live fleet appointments")
	if panel == null:
		return
	await press_and_settle(panel.find_child("CloseOfficerRoster", true, false) as Button)
	await press_and_settle(find_button(interior.left_wing_body(), "会见航海士"))
	panel = view._port_popup.find_child("OfficerAssignmentPanel", true, false) as Officers
	check(panel != null and panel._page == Officers.Page.RECRUIT and panel._active.get("recruitable", false),
		"the tavern opens recruitment on one of its guests")
	if panel == null or panel._active.is_empty():
		return
	var id := str(panel._active.id)
	var guest := game._current_officer_offer(id)
	await press_and_settle(panel.find_child("InviteOfficer", true, false) as Button)
	check_officer_feedback(panel, guest, false)
	await press_and_settle(panel.find_child("TreatOfficer", true, false) as Button)
	for round in 12:
		if int(game._current_officer_offer(id).get("loyalty", 0)) > 30:
			break
		game.treat_officer(id)
	game.voyage_experience.navigation = 45
	game.voyage_experience.combat = 40
	await press_and_settle(panel.find_child("InviteOfficer", true, false) as Button)
	check_officer_feedback(panel, guest, true)
	await press_and_settle(panel.find_child("OfficerTab0", true, false) as Button)
	await press_and_settle(panel.find_child("Officer_" + id, true, false) as Button)
	await press_and_settle(panel.find_child("Appoint_navigator", true, false) as Button)
	var dossier := panel.find_child("DossierPortrait", true, false) as TextureRect
	var abilities := panel.find_child("OfficerAbilities", true, false) as GridContainer
	var skills := panel.find_child("OfficerSkills", true, false) as HBoxContainer
	check(game.crew_officer("flagship", "navigator") == id and panel._active.role_id == "navigator"
		and Portraits.is_portrait(dossier.texture) and abilities.get_child_count() == Officers.ATTRS.size()
		and skills.get_child_count() == Officers.SKILLS.size() + 1,
		"the real navigator appointment refreshes the full eight-ability and six-skill dossier")
	await capture("r7wire-officers-s23u.png", S23U)
	await press_and_settle(panel.find_child("CrewAllocationShortcut", true, false) as Button)
	check(view._port_popup.find_child("CrewAllocationPanel", true, false) is Crew, "appointments jump to crew allocation")
	await press_and_settle(find_button(view._port_popup, "任命航海士"))
	check(view._port_popup.find_child("OfficerAssignmentPanel", true, false) is Officers, "crew allocation opens the same appointments panel")
	view._close_port_popup()


func check_officer_feedback(panel: Officers, guest: Dictionary, accepted: bool) -> void:
	var feedback: Dictionary = view.game.last_recruit_feedback
	var message := panel.find_child("RecruitFeedbackText", true, false) as Label
	var portrait := panel.find_child("RecruitFeedbackPortrait", true, false) as TextureRect
	check(view._port_popup.is_ancestor_of(panel) and feedback.get("officer_id") == guest.id
		and feedback.get("ok") == accepted and view.game.recruit_roster.is_hired(guest.id) == accepted
		and message != null and message.is_visible_in_tree() and message.text == feedback.message
		and portrait != null and portrait.texture == Portraits.for_officer(guest) and Portraits.is_portrait(portrait.texture),
		"the same recruitment panel shows the guest's 40x48 portrait and immediate %s" % ("acceptance" if accepted else "refusal"))


func test_other_captains() -> void:
	root.size = PC
	await settle_layout()
	if not await start_captain("otto"):
		return
	await enter_facade("tavern")
	await reach_story_beat("0036")
	assert_room("tavern", ["otto", "proprietor", "hostess"])
	await continue_out_of("port_29_room")
	await enter_facade("palace")
	await finish_town_replay()
	await reach_story_beat("0005")
	assert_room("palace", ["otto", "henry_viii", "royal_escort", "throne_attendant"])
	check_speaker("亨利八世")
	await continue_out_of("port_29_room")
	await enter_facade("yard")
	assert_room("shipyard", ["otto", "matthew"])

	if not await start_captain("catalina"):
		return
	await finish_town_replay()
	await reach_story_beat("0073")
	assert_room("shipyard", ["catalina", "shipwright"])
	await continue_out_of("seville_room")
	await enter_facade("home")
	await reach_story_beat("0051")
	assert_room("manor", ["catalina", "franco", "ezequiel"])
	if not await start_captain("ali"):
		return
	await finish_town_replay()
	await enter_facade("tavern")
	await reach_story_beat("0000")
	assert_room("tavern", ["ali", "proprietor", "hostess"])
	await continue_out_of("istanbul_room")
	await enter_facade("pier")
	await reach_story_beat("0007")
	assert_room("pier", ["ali", "port_officer"])
	await continue_out_of("istanbul_room")
	await enter_facade("yard")
	await reach_story_beat("0016")
	assert_room("shipyard", ["ali", "salim"])
	check_speaker("萨利姆")
	if not await start_captain("pietro"):
		return
	await finish_town_replay()
	await enter_facade("pier")
	await reach_story_beat("0025")
	assert_room("pier", ["pietro", "port_officer"])
	await continue_out_of("port_08_room")
	await enter_facade("tavern")
	await reach_story_beat("0002")
	assert_room("tavern", ["pietro", "camillo"])
	check_speaker("卡米洛")
	if not await start_captain("ernst"):
		return
	await finish_town_replay()
	await enter_facade("home")
	await reach_story_beat("0000")
	assert_room("manor", ["ernst", "mercator"])
	check_speaker("墨卡托")
	await reach_story_beat("0030")
	assert_room("manor", ["ernst", "mercator", "staten"])


func start_captain(id: String) -> bool:
	if view.page != "title":
		view._return_to_title()
	await settle_layout()
	await press_and_settle(find_button(view._body, "新游戏"))
	await press_and_settle(find_button(view._body, "选择" + Profiles.ROWS[id][0]))
	var dialog := view.find_child("CaptainConfirmDialog", true, false) as Control
	check(is_instance_valid(dialog) and view.game == null, "%s opens a confirmation before starting" % id)
	if dialog == null:
		return false
	await press_and_settle(dialog.find_child("ConfirmCaptain", true, false) as Button)
	var replace := view.find_child("ConfirmReplaceSave", true, false) as Button
	if replace != null:
		await press_and_settle(replace)
	var started: bool = view.page == "play" and view.game != null and view.game.captain_id == id
	check(started, "%s starts after confirming the name" % id)
	return started


func equipment_action(drawer: Equipment, id: String) -> Button:
	for button: Button in drawer.find_children("*", "Button", true, false):
		if button.get_meta("action_id", "") == id:
			return button
	return null


func enter_facade(id: String) -> void:
	var town: PortUI = view.port_ui
	if town == null:
		check(false, "street is mounted before approaching " + id)
		return
	for building: Dictionary in town.buildings:
		if building.id == id:
			place_player(town, building.approach_cell)
			check(town.try_enter_ahead(Vector2.UP), "up at the ROM approach dispatches " + id)
			await settle_layout()
			return
	check(false, "street has a facade for " + id)


func place_player(town: PortUI, cell: Vector2i) -> void:
	town._cancel_walk_path()
	town.player_pos = town._cell_center(cell)
	town._update_world_camera(true)


func leave_room() -> void:
	var dock: Control = view._facility_dock
	await press_and_settle(dock._buttons[0] if is_instance_valid(dock) else null)


func continue_out_of(location: String) -> void:
	for turn in 75:
		if view.game.location != location:
			return
		if not is_instance_valid(view._interior):
			break
		if view._interior.view_mode == Interior.Mode.FACILITY:
			await leave_room()
		else:
			await press_story_button()
	check(false, "the dialogue advances out of " + location)


func press_until(label: String) -> void:
	for turn in 40:
		await settle_story_motion()
		if is_instance_valid(view._interior) and find_button(view._interior.story_actions(), label) != null:
			return
		await press_story_button()
	check(false, "the dialogue reaches " + label)


func press_story_button() -> void:
	await settle_story_motion()
	if not is_instance_valid(view._interior) or view._interior.view_mode != Interior.Mode.STORY:
		return
	var actions: VBoxContainer = view._interior.story_actions()
	var button: Button
	for child: Button in actions.find_children("*", "Button", true, false):
		if not child.disabled:
			button = child
			break
	await press_and_settle(button)


func reach_story_beat(id: String) -> void:
	for turn in 45:
		await settle_story_motion()
		if is_instance_valid(view._live_stage) and view._live_stage.current_beat == id \
				and is_instance_valid(view._interior) and view._interior._story_dialogue.visible:
			return
		if not is_instance_valid(view._interior) or view._interior.view_mode != Interior.Mode.STORY:
			break
		await press_story_button()
	check(false, "story reaches replay beat " + id)


func settle_story_motion() -> void:
	for step in 4:
		var room: Stage = view._live_stage
		if not is_instance_valid(room) or room.mode != Stage.Mode.STORY or not room.is_motion_busy():
			return
		check(not view._interior._story_dialogue.visible, "the story scroll is closed during scripted motion")
		click_at(room.get_global_rect().get_center())
		await settle_layout()


func settle_facility_entry() -> void:
	if is_instance_valid(view._live_stage) and view._live_stage.is_motion_busy():
		click_at(view._live_stage.get_global_rect().get_center())
		await settle_layout()


func finish_town_replay() -> void:
	for step in 12:
		var town: PortUI = view.port_ui
		if not is_instance_valid(town) or not town.is_cutscene_active():
			return
		if town.is_cutscene_motion_busy():
			check(not view._town_dialogue.visible, "town motion hides the outdoor scroll")
			click_at(town.get_global_rect().get_center())
			await settle_layout()
		elif is_instance_valid(view._town_dialogue):
			await press_and_settle(find_button(view._town_dialogue, "继续"))
	check(false, "town replay completes")


func npc_point(room: Stage, id: String) -> Vector2:
	var sprite: Sprite2D = room._actors[id].sprite
	return sprite.to_global(sprite.offset + sprite.texture.get_size() * 0.5)


func finish_room_walk(room: Stage) -> void:
	for frame in 240:
		if not is_instance_valid(room) or not room.is_walking():
			return
		room._process(1.0 / 60.0)


func walk_out_of_room(room: Stage, door: Vector2i) -> void:
	var tile := room._room_layer.to_global(room._foot_at(Vector2(door + Vector2i.UP)))
	click_at(tile)
	finish_room_walk(room)
	send_key(KEY_DOWN, true)
	for step in 30:
		if room != view._live_stage:
			break
		room._process(1.0 / 60.0)
	send_key(KEY_DOWN, false)
	await settle_layout()


func send_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = pressed
	root.push_input(event, true)


func key_press(key: Key) -> void:
	send_key(key, true)
	send_key(key, false)


func press_and_settle(button: Button) -> void:
	if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:
		check(false, "expected an enabled on-screen action in %s (%s)" % [view.game.location if view.game != null else view.page,
			button.text if is_instance_valid(button) else "missing button"])
		return
	var ancestor := button.get_parent()
	while ancestor is Control:
		if ancestor is ScrollContainer and not ancestor.get_global_rect().encloses(button.get_global_rect()):
			ancestor.ensure_control_visible(button)
			await settle_layout()
		ancestor = ancestor.get_parent()
	click_at(button.get_global_rect().get_center())
	await settle_layout()


func capture(filename: String, resolution: Vector2i) -> void:
	if not _capture_r7wire:
		return
	await create_timer(0.24).timeout
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var path := CAPTURES.path_join(filename)
	check(frame != null and frame.get_size() == resolution and frame.save_png(path) == OK,
		"GPU %s rendered at %s" % [resolution, path])


# Keep the earlier two-profile layout suite and update the checks whose host
# contracts moved from the static image / trade counter to the live components.
func test_audience() -> void:
	view._start_game("otto")
	await settle_layout()
	await enter_facade("palace")
	await finish_town_replay()
	var game: Game = view.game
	check(game.location.ends_with("_room") and game.seville_slot == 5 and game.otto.scene == "commission",
		"Otto enters the actual royal audience")
	game.otto.page = 5
	view._render()
	await settle_layout()
	await settle_story_motion()
	var interior: Interior = view._interior
	var stage := assert_room("palace", ["otto", "henry_viii", "royal_escort", "throne_attendant"])
	if stage == null:
		return
	check(interior.view_mode == Interior.Mode.STORY and not is_instance_valid(view._facility_dock)
		and not interior._facility_stage.is_visible_in_tree() and view.find_child("VoyageRibbon", true, false) == null
		and not view._body.is_visible_in_tree(), "the audience owns the story layout")
	check_speaker("亨利八世")
	var expected := Player.narrative("otto", "0005").split("　", true, 1)
	check(interior._story_text_lbl.text == expected[1], "Henry VIII displays the exact localized multiline message")
	check_portrait(interior._story_portrait, 2, "audience")
	check_interior_textures(interior, "audience")
	var art := interior.active_art()
	var backdrop := art.get_parent().get_node_or_null("StoryStageBackdrop") as TextureRect
	check(backdrop != null and backdrop.texture.resource_path.ends_with("stage_curtain.png")
		and backdrop.get_global_rect().is_equal_approx(art.get_global_rect()) and backdrop.get_index() < art.get_index()
		and within(stage) and art.get_global_rect().encloses(stage.get_global_rect()),
		"the stage is centered inside its walnut and brocade backdrop")
	var advance := interior.story_actions().get_child(0) as Button
	check(interior.size.is_equal_approx(root.get_visible_rect().size)
		and art.size.x > safe.size.x * 0.9 and art.size.y > 200.0
		and within(art) and within(interior._story_words) and within(advance)
		and separated(art, interior._story_words) and separated(interior._story_words, advance)
		and advance.theme_type_variation == "CrimsonButton", "art, scroll and Continue fit independently")
	advance.pressed.emit()
	await settle_layout()
	check(game.otto.page == 6 and view._live_stage == stage, "Continue advances the campaign with the same live stage")


func test_market(crt_capture_dir: String) -> void:
	var game := Game.new()
	game.location = "market"
	game.seville_tick = 28
	view.game = game
	view._render()
	await settle_layout()
	await settle_facility_entry()
	var interior := check_facility("market")
	if interior == null:
		return
	var market: Market = view._market_panel
	check(interior._fac_npc_portrait.texture == Portraits.for_facility("market"), "Lisbon market uses its own proprietor")
	var first: Dictionary = market._goods.values()[0]
	check(first.special and int(first.buy) > 0 and int(first.buy_limit) == 0 and market._confirm.disabled,
		"the read-only ledger shows the local specialty and its actual offer")
	check(market._goods.values().any(func(good: Dictionary): return int(good.buy) == 0 and int(good.sell) > 0),
		"the overview includes the port's import bids")
	await check_crt_stack("market", 2, [interior._fac_ledger_panel], crt_capture_dir if profile == "960x540" else "")

	game.balance = 5000
	game._sailors = 20
	game.configure_campaign_flagship("coastal_caravel")
	game._ship = true
	view._render()
	await settle_layout()
	interior = check_facility("two-step market")
	market = view._market_panel
	check(interior != null and within(market._tabs[Market.Page.BUY]) and within(market._tabs[Market.Page.SELL])
		and within(market._scroll) and within(market._quantity) and within(market._confirm)
		and market._quantity.size.y <= 52, "trade tabs, prices, quantity and separate confirmation fit")
	await check_facility_commands()
	var quote := interior._fac_npc_quote.text
	var id := int(game.market_buy_rows()[0].id)
	market._row_buttons[id].pressed.emit()
	market._maximum.pressed.emit()
	check(market._quantity.text.to_int() == game.trade_limit(id, true), "full cargo uses the atomic buy limit")
	market._quantity.text = "5"
	var buy := game.trade_quote(id, true, 5)
	market._confirm.pressed.emit()
	check(game.balance == buy.cash_after and game.merchant_stock(id) == 5
		and interior._fac_notice_label.text.contains("已买入") and interior._fac_npc_quote.text == quote,
		"buy settles once and keeps the proprietor scroll")
	market._tabs[Market.Page.SELL].pressed.emit()
	market._row_buttons[id].pressed.emit()
	market._maximum.pressed.emit()
	var sell := game.trade_quote(id, false, 5)
	market._confirm.pressed.emit()
	check(game.balance == sell.cash_after and game.merchant_stock(id) == 0
		and interior._fac_notice_label.text.contains("已卖出") and interior._fac_npc_quote.text == quote,
		"individual sale settles and updates the separate receipt")
