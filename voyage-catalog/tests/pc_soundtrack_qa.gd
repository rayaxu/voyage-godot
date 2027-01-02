extends SceneTree
# Both catalogues, stage entrances, one-shot cues and switching without
# rebuilding the game. Uses no profile or save-file writes.
const Music = preload("res://voyage_music.gd")
const Game = preload("res://joao_opening.gd")
const TRACKS := [
	"title", "select", "iberia", "sea_joao", "sea_otto", "sea_catalina",
	"sea_pietro", "sea_ali", "sea_ernst", "tavern", "lucia_song", "battle",
	"duel_victory", "naval_victory", "prize", "palace", "caribbean", "ottoman",
	"india", "china", "resupply", "duke", "ending", "defeat",
]
var count := 0
var errors := 0
var player: Music


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	count += 1
	if not ok:
		errors += 1
		push_error(message)


func _bank(mode: String) -> void:
	player.set_soundtrack(mode)
	var found := {}
	for id: String in TRACKS:
		var path := player._bgm_path(id)
		var loaded := load(path) as AudioStreamOggVorbis
		check(not found.has(path), "reused " + path)
		found[path] = true
		check(path.begins_with("res://music/hd/") == (mode == Music.HD), "arrangement " + path)
		check(loaded != null and loaded.get_length() > 1.0, "unreadable " + path)
		if loaded == null:
			continue
		player._play_bgm(id)
		check(player.current == id, "selected " + id)
		if DisplayServer.get_name() != "headless":
			check(player.stream == loaded and player.playing, "not playing " + path)
			check(loaded.loop == (id not in Music.NO_REPEAT), "loop flag " + path)
			check(loaded.loop_offset >= 0.0 and loaded.loop_offset < loaded.get_length(), "loop start " + path)
			if mode == Music.MD and id not in Music.MD_EXTRA:
				check(is_zero_approx(loaded.loop_offset), "MD loop must start at zero " + path)
			var first := player.get_stream_playback()
			player._play_bgm(id)
			check(player.get_stream_playback() == first, "restarted " + path)
	var local := "res://music/hd/china.ogg" if mode == Music.HD else "res://music/town_86.ogg"
	check(player._bgm_path("town_86") == local, "East Asian port music")
	var effects: Dictionary = Music._effects()
	var playing := player.get_stream_playback() if player.playing else null
	for mix: String in Music.EFFECT_MIXES:
		player.set_effect_mix(mix)
		check(player.soundtrack == mode and player.effect_mix == mix, "independent editions")
		if playing != null:
			check(player.get_stream_playback() == playing, "effect switch restarted BGM")
		for id: String in effects:
			var path := player._effect_path(id, effects[id])
			var use_hd := mix == Music.SOFT and id == "inn_sleep"
			var expected := Music.HD_ROOT + "inn_sleep.wav" if use_hd else Music._base() + str(effects[id].file)
			check(path == expected, "sound effect source " + path)
			var clip := load(path) as AudioStreamWAV
			check(clip != null and clip.get_length() > 0.0, "unreadable " + path)
			if id == "inn_sleep":
				check(clip != null and clip.stereo and clip.format == AudioStreamWAV.FORMAT_16_BITS, "inn PCM")
				check(clip != null and absf(clip.get_length() - 5.65728) < 0.001, "inn timing")
			if id in ["land", "shore_camp", "inn_sleep"]:
				var gain := 0.5 if mix == Music.SOFT else 1.0
				check(is_equal_approx(player._sfx_level_db(id), player.sfx_volume_db + linear_to_db(gain)), "mix " + id)
		player.set_soundtrack(Music.HD if mode == Music.MD else Music.MD)
		check(player.effect_mix == mix, "music switch changed effect mix")
		player.set_soundtrack(mode)
		playing = player.get_stream_playback() if player.playing else null


func _route(mode: String) -> void:
	player.set_soundtrack(mode)
	var game := Game.new()
	player.set_context("title", null)
	check(player.current == "title", "title")
	player.set_context("select", null)
	check(player.current == "select", "choice")
	game.location = "inn_intro"
	player.set_context("play", game)
	check(player.current == "tavern", "tavern")
	player.play_scene_bgm("lucia_song")
	player.set_context("play", game)
	check(player.current == "lucia_song", "performance")
	player.finished.emit()
	check(player.current == "tavern", "tavern after performance")
	game.location = "palace"
	player.set_context("play", game)
	check(player.current == "palace", "palace")
	game.location = "regional_pier"
	for port: Dictionary in Music.PortRegistry.ports.data:
		if port.get("supply", false):
			game.regional_id = int(port.id)
			player.set_context("play", game)
			check(player.current == "resupply", "supply port %s" % port.id)
	game.location = "sea"
	for id: String in ["joao", "otto", "catalina", "ernst", "pietro", "ali", "ming", "urano"]:
		game.captain_id = id
		player.set_context("play", game)
		check(player.current == Music.EAST_THEMES.get(id, "sea_" + id), "captain " + id)
	player.set_context("play", game, true)
	check(player.current == "battle", "battle")
	player.battle_result("retreat", false)
	check(player.current == "battle", "retreat")
	player.battle_result("win", true)
	check(player.current == "naval_victory", "victory")
	player.finished.emit()
	check(player.current == "prize", "prize")
	player.set_context("play", game)
	game.fleet_defeated = true
	player.set_context("play", game)
	check(player.current == "defeat", "defeat")
	player.stop_defeat()
	check(player.current.is_empty() and player.stream == null, "recovery screen")
	player.set_soundtrack(Music.MD if mode == Music.HD else Music.HD)
	check(player.current.is_empty() and player.stream == null, "recovery stays silent")
	game.fleet_defeated = false
	player.set_context("play", game)
	check(player.current == "sea_ali", "restored")


func _run() -> void:
	player = Music.new()
	root.add_child(player)
	check(player.soundtrack == Music.HD and player.effect_mix == Music.SOFT, "new profile")
	for invalid: Variant in ["legacy", "", null, 1, true, []]:
		player.set_soundtrack(Music.MD)
		player.set_soundtrack(invalid)
		player.set_effect_mix(Music.MD)
		player.set_effect_mix(invalid)
		check(player.soundtrack == Music.HD and player.effect_mix == Music.SOFT, "unknown preference")
	for edition: String in [Music.MD, Music.HD]:
		_bank(edition)
		_route(edition)
	player.set_soundtrack(Music.MD)
	player._play_bgm("sea_storm")
	var storm := player.stream
	if DisplayServer.get_name() != "headless":
		var handle := player.get_stream_playback()
		player.set_soundtrack(Music.HD)
		check(player.get_stream_playback() == handle and player.stream == storm, "storm continues across switch")
		check(player.stream != null and player.stream.resource_path == "res://music/sea_storm.ogg", "storm source")
	player.stop()
	player.stream = null
	player.queue_free()
	# Allow the audio thread to retire the rapidly switched playbacks.
	await create_timer(0.45).timeout
	for frame in 4: await process_frame
	print("PC_SOUNDTRACK ", count, " checks, failures ", errors)
	quit(1 if errors else 0)
