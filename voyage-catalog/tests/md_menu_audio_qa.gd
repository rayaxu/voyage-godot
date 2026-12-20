extends "res://tests/gamepad_qa.gd"
## Use a rendered device with the Dummy driver. The event log watches real
## AudioStreamPlayer children; AudioEffectCapture taps the mixed stereo PCM.
const Hands := preload("res://md_gestures.gd")
var heard := PackedStringArray()
var gains: Dictionary = {}
var capture: AudioEffectCapture
var mix_rate: int
var folder := ""
var samples: Array[Dictionary] = []


func _heard(child: Node) -> void:
	if child is AudioStreamPlayer and child.has_meta(&"sfx_id"):
		var cue := str(child.get_meta(&"sfx_id"))
		heard.append(cue)
		gains[cue] = child.volume_db


func _take(label: String, expected: Array, delay := 0.74) -> void:
	await create_timer(delay).timeout
	var pcm := capture.get_buffer(capture.get_frames_available())
	var peak := 0.0
	for frame: Vector2 in pcm:
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	print("MIX ", label, " ", heard, " peak ", peak, " samples ", pcm.size())
	_check(heard == PackedStringArray(expected), label + " exact cues")
	_check(pcm.size() > mix_rate / 5 and peak < 1.0 and ((peak < 0.0001) == expected.is_empty()), label + " mixed output")
	if not folder.is_empty():
		var target := FileAccess.open(folder.path_join(label + ".f32"), FileAccess.WRITE)
		target.store_buffer(pcm.to_byte_array())
		target.close()
		samples.append({"id":label,"cues":Array(heard),"peak":peak,"frames":pcm.size()})
	heard.clear()
	capture.clear_buffer()


func _start() -> void:
	await create_timer(0.75).timeout
	heard.clear()
	capture.clear_buffer()


func _tap(code: JoyButton) -> void:
	_button(code, true)
	_button(code, false)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP menu mixer requires a rendered device and Dummy audio.")
		quit(0)
		return
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(960,540)
	_viewport.gui_embed_subwindows = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view = OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	var player = _view.music
	player.set_music_muted(true)
	player.set_sfx_muted(false)
	player.set_levels(100.0, 80.0)
	player.child_entered_tree.connect(_heard)
	_view.slots.directory = "user://sound-menu"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.md_ui.switch(true)
	_view.get_node("VoyageGamepad").circle_accept = true
	if not OS.get_cmdline_user_args().is_empty():
		folder = OS.get_cmdline_user_args()[0]
	capture = AudioEffectCapture.new()
	capture.buffer_length = 4.0
	mix_rate = roundi(AudioServer.get_mix_rate())
	var fx_index := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, capture)
	await _settle()
	for key in [JOY_BUTTON_START, JOY_BUTTON_START, JOY_BUTTON_B, JOY_BUTTON_B]:
		await _press_pad(key)
	await _start()
	var hands = Hands.focused(_view)
	if _check(hands != null, "profile has hands"):
		_tap(JOY_BUTTON_DPAD_RIGHT)
		await _take("pad_right", ["ui_cursor"])
		_tap(JOY_BUTTON_DPAD_RIGHT)
		_tap(JOY_BUTTON_DPAD_UP)
		_key(KEY_DOWN)
		await _take("edge_blocked", [])
		_key(KEY_LEFT)
		await _take("key_left", ["ui_cursor"])
		_tap(JOY_BUTTON_B)
		await _take("circle_then_name", ["ui_confirm","ui_cursor"], 1.0)
		_check(hands.yes.text == "更改姓名", "next question")
		_key(KEY_RIGHT)
		await _take("name_right", ["ui_cursor"])
		_click(hands.no.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
		await _take("click_no", ["ui_cancel","ui_cursor"], 1.0)
		_check(hands.yes.text == "开始航程", "mouse kept name")
		_tap(JOY_BUTTON_A)
		await _take("cross_from_yes", ["ui_cancel","ui_cursor"], 1.3)
		_check(hands.yes.text == "选择此人", "pad cross returned")
		_key(KEY_ESCAPE)
		await _take("exit_profile", ["ui_cancel"])
		_check(not is_instance_valid(_view._port_popup), "dismiss profile")
	var pier := _fixture("pier")
	pier.balance = 1000
	pier._water_tenths = 100
	pier._food_tenths = 100
	pier.trade_lesson_seen = true
	pier.sailing_lesson_seen = true
	await _mount(pier)
	await _finish_entry()
	_view.md_ui._supplies()
	await _start()
	_tap(JOY_BUTTON_DPAD_DOWN)
	await _take("choose_ship", ["ui_cursor"])
	_tap(JOY_BUTTON_B)
	await _take("open_hold", ["ui_confirm"])
	_tap(JOY_BUTTON_DPAD_RIGHT)
	await _take("select_food", ["ui_cursor"])
	_tap(JOY_BUTTON_B)
	await _take("enter_food", ["ui_confirm"])
	_tap(JOY_BUTTON_DPAD_LEFT)
	await _take("max_food", ["ui_cursor"])
	_tap(JOY_BUTTON_DPAD_LEFT)
	await _take("already_full", [])
	_tap(JOY_BUTTON_B)
	await _take("buy_food", ["ui_confirm"])
	_check(pier._food_tenths == 600 and pier.balance == 0, "50 barrels bought, no award chime")
	_view._close_port_popup()
	await _start()
	player.set_sfx_muted(true)
	player.menu_chime("ui_confirm")
	player.play_sfx("inn_sleep")
	await _take("muted", [])
	player.set_sfx_muted(false)
	player.play_sfx("shore_camp")
	await _take("camp", ["shore_camp"])
	player.play_inn_sleep_jingle()
	await _take("inn", ["inn_sleep"])
	player.set_sfx_muted(true)
	await _start()
	player.set_sfx_muted(false)
	player.play_sfx("land")
	await _take("discover", ["land"])
	for tone in ["shore_camp", "inn_sleep", "land"]:
		_check(is_equal_approx(float(gains.get(tone, 1.0)), player.sfx_volume_db + linear_to_db(0.5)), tone + " half gain")
	_check(capture.get_discarded_frames() == 0, "no dropped samples")
	if not folder.is_empty():
		var result := FileAccess.open(folder.path_join("mixed.json"),FileAccess.WRITE)
		result.store_string(JSON.stringify({"rate":mix_rate,"gains":gains,"samples":samples}, "  "))
		result.close()
	AudioServer.remove_bus_effect(0, fx_index)
	player.set_muted(true)
	player.stop()
	await create_timer(0.32).timeout
	await _finish()
