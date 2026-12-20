extends SceneTree
## Capture only a dedicated in-game output bus, without a microphone.
## Run with --audio-driver Dummy and a display. Headless disables the players.

const Music := preload("res://voyage_music.gd")
const IDS := ["shore_camp", "land", "inn_sleep", "cannon", "ui_confirm", "ui_cursor", "ui_cancel"]
# Relative PCM peaks of MD menu SFX 07/08/09 from the reference capture.
const PEAKS := {"ui_confirm": 2513.0, "ui_cancel": 1773.0, "ui_cursor": 3655.0}
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		push_error(reason)

func _run() -> void:
	if DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() != "Dummy":
		print("SKIP requires window with --audio-driver Dummy")
		quit(2)
		return
	var music := Music.new()
	root.add_child(music)
	var cap := AudioEffectCapture.new()
	cap.buffer_length = 12.0
	var bus := AudioServer.get_bus_index(&"Master")
	var index := AudioServer.get_bus_effect_count(bus)
	AudioServer.add_bus_effect(bus, cap)
	var hz := AudioServer.get_mix_rate()
	await create_timer(0.18).timeout
	var measurements := []
	for id: String in IDS:
		for slider in [80, 100]:
			music.set_levels(100, slider)
			var attenuation := linear_to_db(0.5) if id in ["shore_camp", "land", "inn_sleep"] else 0.0
			if PEAKS.has(id):
				attenuation = -8.0 + linear_to_db(float(PEAKS[id]) / PEAKS.ui_cursor)
			var expected := -7.0 + linear_to_db(slider / 100.0) + attenuation
			cap.clear_buffer()
			var duration := music.play_inn_sleep_jingle() if id=="inn_sleep" else music.play_sfx(id)
			var voice := music.get_node_or_null("sfx_" + id) as AudioStreamPlayer
			_check(duration > 0.0 and voice != null and voice.playing, "could not play " + id)
			if not voice: continue
			_check(absf(expected - voice.volume_db) < 0.001, "wrong gain for "+id)
			var elapsed := Time.get_ticks_msec()
			while is_instance_valid(voice) and Time.get_ticks_msec() - elapsed < (duration + 2.0) * 1000.0:
				await process_frame
			await create_timer(0.16).timeout
			var frames := cap.get_frames_available()
			var buf := cap.get_buffer(frames)
			var peak := 0.0
			for pair in buf:
				peak = maxf(peak, maxf(absf(pair.x), absf(pair.y)))
			_check(frames > int(hz*(duration-0.08)) and peak>0.0001 and peak<1.0, "invalid mix " + id + " frames "+str(frames))
			_check(cap.get_discarded_frames() == 0, "buffer overrun for " + id)
			var stem := "%s_%d" % [id, slider]
			var dest := FileAccess.open("user://"+stem+".raw",FileAccess.WRITE)
			dest.store_buffer(buf.to_byte_array())
			dest.close()
			measurements.append({"key":id,"slider":slider,"frames":frames,"rate":hz,"level":expected,"duration":duration,"peak":peak,"stem":stem})
			print("MIX ",stem," ",frames," ",hz," ",peak," ",expected)
	var file := FileAccess.open("user://measurements.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(measurements))
	file.close()
	AudioServer.remove_bus_effect(bus,index)
	music.queue_free()
	await create_timer(0.25).timeout
	print("PC_LIVE_GAIN ",measurements.size()," cases FAILURES: ",failures)
	quit(1 if failures else 0)
