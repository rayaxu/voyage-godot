extends "res://tests/md_menu_audio_qa.gd"
## Same water cell (108,585) and north landing as the Japanese homeLand capture.
## Set only the sailing fixture. All decisions go through the live input path.
const Flag := preload("res://md_camp_flag.gd")
var rendered := false
var fx := -1


func _expect(label: String, tones: Array, delay := 0.78) -> void:
	if rendered: await _take(label, tones, delay)
	else:
		for i in 24: await process_frame


func _inspect_tone(child: Node) -> void:
	_heard(child)
	if child.has_meta(&"sfx_id"):
		if child.has_meta(&"input_delay"):
			var cue: String = child.get_meta(&"sfx_id")
			var expected: int = child.get_meta(&"input_delay")
			var full: AudioStreamWAV = child.stream
			var length := int(_view.music._effects()[cue].pcm_frames)
			var delay := full.data.size() / 4 - length
			_check(delay == roundi(expected * full.mix_rate / _view.music.NTSC_HZ), "PCM " + cue)
		print("ONSET ", child.get_meta(&"sfx_id"), " ", Time.get_ticks_msec(), " ", Engine.get_process_frames())


func _done() -> void:
	if rendered:
		if not folder.is_empty():
			var file := FileAccess.open(folder.path_join("mixed.json"), FileAccess.WRITE)
			file.store_string(JSON.stringify({"rate":mix_rate, "gains":gains, "samples":samples}, "  "))
			file.close()
		AudioServer.remove_bus_effect(0,fx)
		# Stop the last button cue before tearing down the test viewport.
		# The Dummy thread may still own the preceding output block.
		_view.music.set_muted(true)
		_view.music.stop()
		await create_timer(0.32).timeout
	await _finish()


func _ambient_pass(storm: bool) -> void:
	var player = _view.music
	var game = _view.game
	var sea = _view.sea
	game.sailing_weather.storm = storm
	_view._refresh_sailing_status()
	sea.queue_redraw()
	var label := "wind" if storm else "calm"
	_check(sea._terrain.storm_active == storm, label+" map on entry")
	for code in [JOY_BUTTON_B, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_B]:
		await _press_pad(code)
	var camp = sea.get_node_or_null("ShoreCamp")
	if not _check(is_instance_valid(camp) and camp._aiming, label + " anchor"): return
	_key(KEY_RIGHT)
	await _settle()
	_check(camp._bearing == 1, "keyboard east turn")
	_key(KEY_LEFT)
	await _settle()
	_check(camp.selection == Vector2i(108,584), label + " keyboard bearing")
	if rendered:
		player.set_music_muted(false)
		await _start()
		await create_timer(0.28).timeout
	_key(KEY_ENTER)
	await _settle()
	if not _check(Hands.focused(_view) != null, "Enter asks to land"): return
	if rendered:
		await _shot(label + "_question")
		await create_timer(1.34).timeout
	_key(KEY_ENTER)
	await _settle()
	_check(game.camp_cell == Vector2i(108,584), label + " enter camp")
	if rendered:
		await _shot(label + "_camp")
		await create_timer(1.30).timeout
		_check(heard==PackedStringArray(["ui_confirm","ui_cursor","ui_confirm","shore_camp"]),label+" full sequence")
		var pcm := capture.get_buffer(capture.get_frames_available())
		if not folder.is_empty():
			var file := FileAccess.open(folder.path_join("live_" + label + ".f32"), FileAccess.WRITE)
			file.store_buffer(pcm.to_byte_array())
			file.close()
		player.set_music_muted(true)
	_check(player.current == ("sea_storm" if storm else "sea_joao"), "stay in correct weather")
	_check(sea._terrain.storm_active == storm, label+" camp preserves terrain")
	_tap(JOY_BUTTON_B)
	await _settle()
	if not _check(Hands.focused(_view)!=null, label+" exit offered"): return
	_key(KEY_ESCAPE)
	# The hand uses elapsed seconds, not render frames. At 240 Hz, 72
	# process_frame signals can end immediately before its 18th MD tick.
	var waited := 0.0
	var start_frame := Engine.get_process_frames()
	while waited < 1.0 and Hands.focused(_view)!=null:
		await process_frame
		waited += _view.get_process_delta_time()
	print("HAND_RELEASE ", label, " ", waited, "s frames ", Engine.get_process_frames()-start_frame)
	_check(Hands.focused(_view)==null and waited+0.03 >= Hands.RELEASE / 60.0 and waited < 0.55, label+" dismissal on MD clock")
	_check(game.camp_cell == Vector2i(108,584) and _viewport.gui_get_focus_owner() != null and _viewport.gui_get_focus_owner().text == "出航", label + " cancel departure")
	await _press_pad(JOY_BUTTON_B)
	await _press_pad(JOY_BUTTON_B)
	_check(game.camp_cell==game.NO_CAMP and not sea.has_node("ShoreCamp"), label + " leave")


func _run() -> void:
	# JP frame 873 captured in the same campaign. Hash in native RGB byte
	# order, 3 palette banks of 16 x 16 tiles, 8 x 8 pixels per tile.
	var atlas := preload("res://lisbon_terrain.gd").storm_atlas()
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(atlas.get_data())
	var digest := context.finish().hex_encode()
	print("STORM ATLAS ", digest)
	_check(digest == "2ae4a97344c680b33733c1539ba1c354f99fdbad9c454675733c66686ef627f0","storm colours match JP frame 873")
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(960,540)
	_viewport.gui_embed_subwindows = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	var game := _fixture("pier")
	game.sailing_weather.seed = 1
	game.sailing_lesson_seen = true
	if not _check(game.act("sail") and game.act("confirm_sail") and game.is_at_sea(),"depart Lisbon"):
		quit(1)
		return
	_view = OpeningScene.instantiate() as View
	_view.game = game
	_view.page = "play"
	_viewport.add_child(_view)
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.crt = false
	_view._update_display()
	_view.md_ui.switch(true)
	var player = _view.music
	player.set_music_muted(true)
	player.set_sfx_muted(false)
	player.set_levels(100,80)
	_view.slots.directory = "user://test-coast"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.get_node("VoyageGamepad").circle_accept = true
	rendered = DisplayServer.get_name() != "headless"
	if not OS.get_cmdline_user_args().is_empty(): folder = OS.get_cmdline_user_args()[0]
	if rendered:
		player.child_entered_tree.connect(_inspect_tone)
		capture = AudioEffectCapture.new()
		capture.buffer_length = 4.0
		mix_rate = roundi(AudioServer.get_mix_rate())
		fx = AudioServer.get_bus_effect_count(0)
		AudioServer.add_bus_effect(0, capture)
	await _settle()
	var sea = _view.sea
	sea.set_physics_process(false)
	sea._application_suspended = false
	sea._ship = Vector2(108,585)
	sea.landing_bearing = 0
	sea._update_dock()
	sea.queue_redraw()
	_check(game.shore_landing_allowed(Vector2i(108,585), Vector2i(108,584)), "JP north landing")
	var hashes := ["3ad311d22fb895dc40ba0cbc09b40e24565d79c2f7c2dbc3c359a68c6ab9c7b8", "b9cca6a4dc534991b4e06d86b5df123bb65cc13c131c8f2555f3d97c31a36ca2"]
	for i in 2:
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		ctx.update(Flag.texture(i).get_image().get_data())
		_check(ctx.finish().hex_encode()==hashes[i],"JP 16 px flag " + str(i))
	if rendered: await _start()
	_tap(JOY_BUTTON_B)
	await _expect("commands",["ui_cursor"])
	_tap(JOY_BUTTON_DPAD_RIGHT)
	await _expect("anchor",["ui_cursor"])
	await _shot("01_anchor")
	_tap(JOY_BUTTON_B)
	await _expect("flag",["ui_confirm"])
	var camp = sea.get_node_or_null("ShoreCamp")
	if not _check(is_instance_valid(camp) and camp._aiming,"right-hand anchor opens shore selector"):
		await _done()
		return
	await _shot("02_flag")
	_tap(JOY_BUTTON_DPAD_UP)
	await _expect("invalid_vertical",[])
	_tap(JOY_BUTTON_DPAD_RIGHT)
	await _expect("turn",["ui_cursor"])
	_check(camp._bearing==1, "north-east")
	_tap(JOY_BUTTON_DPAD_LEFT)
	await _expect("return_north",["ui_cursor"])
	_check(camp.selection == Vector2i(108,584), "north")
	_tap(JOY_BUTTON_B)
	await _expect("choose_land",["ui_confirm","ui_cursor"],1.02)
	await _shot("03_land")
	var pair = Hands.focused(_view)
	if not _check(pair != null and pair.yes.text == "上陆" and camp._flag.visible,"land prompt and flag"):
		await _done()
		return
	_check(camp.find_child("ShoreOfficer",true,false).texture != null,"reply has portrait")
	var bounds: Rect2 = pair.yes.get_global_rect().merge(pair.no.get_global_rect())
	var sheet: Rect2 = camp.find_child("ShoreQuestion",true,false).get_global_rect()
	_check(_viewport.get_visible_rect().encloses(bounds.merge(sheet)) and bounds.end.y <= sheet.position.y, "no overlapping questions")
	_tap(JOY_BUTTON_A)
	await _expect("cancel_landing",["ui_cancel"])
	_check(not sea.has_node("ShoreCamp") and game.camp_cell==game.NO_CAMP and not sea.dialogue_paused,"cross removes flag with no landing")
	for code in [JOY_BUTTON_B,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_B,JOY_BUTTON_B]:
		await _press_pad(code)
	camp = sea.get_node_or_null("ShoreCamp")
	if rendered: await _start()
	if not _check(Hands.focused(_view)!=null, "retry by controller"):
		await _done()
		return
	_tap(JOY_BUTTON_B)
	await _expect("camp",["ui_confirm","shore_camp"],0.96)
	await _shot("04_camp")
	if not _check(is_instance_valid(camp) and game.camp_cell == Vector2i(108,584) and camp._flag.visible,"same camp and flag"):
		await _done()
		return
	_check(_viewport.gui_get_focus_owner().text == "出航","sail is first")
	_tap(JOY_BUTTON_DPAD_UP)
	await _expect("up_wait",["ui_cursor"])
	_check(_viewport.gui_get_focus_owner().text == "待机","up from sail wraps to wait")
	_tap(JOY_BUTTON_DPAD_DOWN)
	await _expect("down_sail",["ui_cursor"])
	_tap(JOY_BUTTON_B)
	await _expect("ask_cast_off",["ui_confirm","ui_cursor"],1.0)
	await _shot("05_leave")
	if not _check(Hands.focused(_view)!=null and Hands.focused(_view).yes.text=="出航","weigh anchor question"):
		await _done()
		return
	_tap(JOY_BUTTON_B)
	await _expect("cast_off",["ui_confirm"])
	_check(game.camp_cell==game.NO_CAMP and not sea.has_node("ShoreCamp") and not sea.dialogue_paused, "flag and camp cleared")
	_check(player.current == "sea_joao", "normal sea theme")
	game.sailing_weather.storm = true
	_view._refresh_sailing_status()
	_check(player.current == "sea_storm", "storm replaces music")
	if rendered:
		_check(player.stream is AudioStreamOggVorbis and player.stream.loop and player.stream.get_length()>126.0, "full loop")
		var pos := player.get_playback_position()
		player.set_music_muted(false)
		await create_timer(3.2).timeout
		_view._refresh_sailing_status()
		_check(player.get_playback_position() - pos > 2.6, "wind continues beyond one-shot without restarting")
		player.set_music_muted(true)
	game.sailing_weather.storm = false
	_view._refresh_sailing_status()
	_check(player.current=="sea_joao", "captain theme resumes")
	await _ambient_pass(false)
	await _ambient_pass(true)
	await _done()
