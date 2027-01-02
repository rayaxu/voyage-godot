extends SceneTree

const Music = preload("res://voyage_music.gd")
const Options = preload("res://pc_options.gd")
const Shore = preload("res://shore_exploration.gd")


class MixerProbe extends Music:
	var played: Array[String] = []

	func play_sfx(id: String) -> float:
		played.append(id)
		return super.play_sfx(id)


class Coast:
	const NO_CAMP := Vector2i(-1, -1)
	var camp_cell := NO_CAMP
	var camp_spring := false
	var inventory: Array[String] = []
	var discovery := ""

	func begin_camp(_ship: Vector2i, target: Vector2i) -> bool:
		if camp_cell != NO_CAMP or target == NO_CAMP:
			return false
		camp_cell = target
		return true

	func search_shore(_ship: Vector2i, _target: Vector2i) -> String:
		var item := discovery
		discovery = ""
		return item


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var options := Options.new()
	assert(options._volume("effects") == 80.0 and options._volume("music") == 100.0)
	options.prefs.set_value("audio", "effects", 100)
	assert(options._volume("effects") == 100.0)
	options.prefs.set_value("audio", "effects", 0)
	assert(options._volume("effects") == 0.0)
	options.free()

	var music := MixerProbe.new()
	root.add_child(music)
	assert(is_equal_approx(music.sfx_volume_db, -7.0 + linear_to_db(0.8)))
	for id in ["inn_sleep", "shore_camp", "land", "cannon", "ui_confirm", "ui_cancel", "ui_cursor", "inn_sleep"]:
		var voice := AudioStreamPlayer.new()
		voice.name = "sfx_" + id
		voice.set_meta("sfx_id", id)
		music.add_child(voice)
	music.set_levels(100, 40)
	var base := -7.0 + linear_to_db(0.4)
	assert(is_equal_approx(music.music_volume_db, -8.0))
	for voice in music.get_children():
		var id: String = voice.get_meta("sfx_id")
		var adjustment := linear_to_db(0.5) if id in ["inn_sleep", "shore_camp", "land"] else 0.0
		# Independent peak ratios from the JP confirm / back / cursor samples.
		match id:
			"ui_confirm": adjustment = -8.0 + linear_to_db(2513.0 / 3655.0)
			"ui_cancel": adjustment = -8.0 + linear_to_db(1773.0 / 3655.0)
			"ui_cursor": adjustment = -8.0
		# Concurrent copies have different node names but preserve the same mix.
		assert(is_equal_approx(voice.volume_db, base + adjustment))

	# Both copies of the sleep cue and the other live voices must follow
	# an edition change without disturbing the existing volume sliders.
	var soft_levels := {}
	for voice in music.get_children():soft_levels[voice] = voice.volume_db
	music.set_effect_mix(Music.MD)
	for voice in music.get_children():
		var full_gain: bool = voice.get_meta("sfx_id") in ["inn_sleep", "shore_camp", "land"]
		assert(is_equal_approx(voice.volume_db, base if full_gain else soft_levels[voice]))
	music.set_effect_mix(Music.SOFT)
	for voice in music.get_children():assert(is_equal_approx(voice.volume_db, soft_levels[voice]))

	var coast := Coast.new()
	var shore := Shore.new()
	root.add_child(shore)
	shore.open(coast, Vector2.ZERO)
	shore.land(coast.NO_CAMP)
	assert(music.played.is_empty())
	shore.land(Vector2i.ONE)
	shore.land(Vector2i.ONE)
	assert(music.played == ["shore_camp"])
	shore.search()
	assert(music.played == ["shore_camp"])
	coast.discovery = "宝物"
	shore.search()
	shore.search()
	assert(music.played == ["shore_camp", "land"])
	var restored := Shore.new()
	root.add_child(restored)
	restored.open(coast, Vector2.ZERO)
	assert(music.played == ["shore_camp", "land"])
	assert(music.play_inn_sleep_jingle() > 0.0 and music.played.back() == "inn_sleep")
	# An active audio device may still hold the just-started streams.
	music.set_sfx_muted(true)
	shore.queue_free()
	restored.queue_free()
	music.queue_free()
	await process_frame
	if DisplayServer.get_name() != "headless":
		await create_timer(0.35).timeout
	await process_frame
	print("SHORE AUDIO AND LIVE GAIN PASSED")
	quit()
