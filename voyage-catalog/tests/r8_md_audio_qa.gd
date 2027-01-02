extends SceneTree
## godot --headless --path voyage-catalog --script res://tests/r8_md_audio_qa.gd

const Music = preload("res://voyage_music.gd")
const Game = preload("res://joao_opening.gd")
const CATALOGUE = preload("res://data/sfx.json")
const SOURCE := "md-ym2612-rom"
const SCORE_TABLE := 0x1F0000
const EFFECT_TABLE := 0x1FA172
const SAMPLE_RATE := 44100
const WAV_PEAK := 23197
const CUE_VBLANKS := {"inn_sleep": 339, "lucia_song": 358, "tavern": 1817}
const CUES := {
	"duel_hit": [EFFECT_TABLE, 0x04, 0x1FA262],
	"duel_evade": [EFFECT_TABLE, 0x05, 0x1FA292],
	"cannon": [EFFECT_TABLE, 0x02, 0x1FA202],
	"land": [EFFECT_TABLE, 0x00, 0x1FA1A2],
	"ui_cursor": [EFFECT_TABLE, 0x09, 0x1FA352],
	"shore_camp": [EFFECT_TABLE, 0x09, 0x1FA352],
	"sea_event": [EFFECT_TABLE, 0x06, 0x1FA2C2],
	"sea_alert": [EFFECT_TABLE, 0x06, 0x1FA2C2],
	"storm": [SCORE_TABLE, 0x18, 0x1F9392],
	"battle_loop": [SCORE_TABLE, 0x10, 0x1F706C],
	"inn_sleep": [SCORE_TABLE, 0x16, 0x1F912A],
	"ui_confirm": [EFFECT_TABLE, 0x07, 0x1FA2F2],
	"ui_cancel": [EFFECT_TABLE, 0x08, 0x1FA322],
	"coin": [EFFECT_TABLE, 0x01, 0x1FA1D2],
	"lucia_song": [SCORE_TABLE, 0x19, 0x1F94DE],
	"tavern": [SCORE_TABLE, 0x13, 0x1F8684],
}

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL  ", message)


func _duration(id: String, entry: Dictionary, stream: AudioStream) -> void:
	var duration := stream.get_length()
	var frames := int(entry.get("pcm_frames", 0))
	_check(duration > 0.0 and frames > 0, id + " has audio frames")
	_check(absf(duration - float(entry.get("duration", 0.0))) < 0.002, id + " catalogue length matches Godot")
	_check(absf(duration - float(frames) / SAMPLE_RATE) < 0.002, id + " duration matches the PCM frame count")
	if CUE_VBLANKS.has(id):
		_check(absf(duration - float(CUE_VBLANKS[id]) / Music.NTSC_HZ) < 0.002, id + " matches its measured ROM duration")
	print("%s  %s[%s] -> %s  Z80 %s  %.3f s" % [id, entry.table, entry.table_index,
		entry.rom_address, entry.z80_command, duration])


func _provenance(id: String, entry: Dictionary) -> void:
	var expected: Array = CUES.get(id, [])
	_check(not expected.is_empty(), id + " has a verified JP ROM address")
	if expected.is_empty():
		return
	var base: int = expected[0]
	var index: int = expected[1]
	var address: int = expected[2]
	_check(entry.get("source") == SOURCE, id + " source is the JP MD ROM")
	_check(entry.get("table") == ("music" if base == SCORE_TABLE else "sfx"), id + " table kind matches")
	_check(entry.get("table_address") == "0x%06X" % base, id + " table address matches")
	_check(entry.get("table_index") == "0x%02X" % index, id + " table index matches")
	_check(entry.get("sound_id") == "0x%02X" % index, id + " sound ID matches")
	_check(entry.get("table_entry") == "0x%06X" % (base + index * 4), id + " pointer slot matches")
	_check(entry.get("rom_address") == "0x%06X" % address and entry.get("voice") == entry.get("rom_address"),
		id + " ROM data address matches")
	_check(entry.get("z80_command") == ("0x00" if base == SCORE_TABLE else "0x05"), id + " Z80 dispatch matches")
	if base == SCORE_TABLE:
		var looping := id in ["battle_loop", "tavern"]
		_check(entry.get("loop", false) == looping, id + " has the correct loop setting")
		_check(entry.get("z80_mode_command") == "0x03" and entry.get("z80_mode") == ("0x01" if looping else "0x00"),
			id + " score mode matches")
	else:
		_check(entry.get("z80_patch_command") == "0x04", id + " loads the ROM's FM patches")
	_check(not str(entry.get("note", "")).is_empty(), id + " has a usage note")


func _check_wav(id: String, entry: Dictionary, music: Music) -> void:
	var path: String = Music._base() + str(entry.get("file", ""))
	var wav := ResourceLoader.load(path, "AudioStreamWAV") as AudioStreamWAV
	_check(wav != null, id + " loads as WAV")
	if wav == null:
		return
	_duration(id, entry, wav)
	_check(wav.format == AudioStreamWAV.FORMAT_16_BITS and wav.stereo and wav.mix_rate == SAMPLE_RATE,
		id + " imports as native-rate 16-bit stereo PCM")
	var pcm := wav.data
	_check(pcm.size() == int(entry.pcm_frames) * 4, id + " contains the declared stereo frames")
	if wav.format == AudioStreamWAV.FORMAT_16_BITS:
		var peak := 0
		for byte_index in range(0, pcm.size() - 1, 2):
			peak = maxi(peak, absi(pcm.decode_s16(byte_index)))
		_check(peak == WAV_PEAK, id + " has non-silent PCM with -3 dBFS headroom")
	_check(is_equal_approx(music.play_sfx(id), wav.get_length()), id + " duration is available through play_sfx")


func _check_ogg(id: String, entry: Dictionary) -> void:
	var path := "res://music/" + str(entry.get("file", ""))
	var song := ResourceLoader.load(path, "AudioStreamOggVorbis") as AudioStreamOggVorbis
	_check(song != null, id + " loads as Ogg Vorbis")
	if song == null:
		return
	_duration(id, entry, song)
	_check(song.packet_sequence.sampling_rate == SAMPLE_RATE, id + " uses the native capture rate")
	var playback := song.instantiate_playback()
	playback.start()
	var peak := 0.0
	for _block in range(ceili(song.get_length() * AudioServer.get_mix_rate() / 2048.0)):
		for sample: Vector2 in playback.mix_audio(1.0, 2048):
			peak = maxf(peak, maxf(absf(sample.x), absf(sample.y)))
	playback.stop()
	_check(peak > 0.01 and peak < 1.0, id + " decodes to non-silent PCM without clipping")


func _check_music_routing(tracks: Dictionary, music: Music) -> void:
	var lucia_path := "res://music/" + str(tracks.get("lucia_song", {}).get("file", ""))
	_check(Music.SCENE_TRACKS.get("lucia_song") == lucia_path, "Lucia uses the catalogue's Ogg file")
	music.play_scene_bgm("lucia_song")
	_check(music.current == "lucia_song", "play_scene_bgm selects Lucia")
	var game := Game.new()
	game.location = "tavern"
	music.set_context("play", game)
	var tavern_path := "res://music/" + str(tracks.get("tavern", {}).get("file", ""))
	_check(music.current == Music.TAVERN_TRACK and music._bgm_path(music.current) == tavern_path,
		"a normal tavern visit selects the catalogue's Ogg file")
	if DisplayServer.get_name() != "headless":
		var score := music.stream as AudioStreamOggVorbis
		_check(score != null and score.resource_path == tavern_path and score.loop and is_zero_approx(score.loop_offset),
			"the tavern player loops the native score from the start")


func _check_stowaway(music: Music) -> void:
	var game := Game.new()
	music.set_context("play", game)
	_check(not music._continues_sea_bgm("sea_event"), "generic sea events can play the lookout cue")
	game._stowaway_step = 0
	_check(music._continues_sea_bgm("sea_event"), "Domingo's reveal continues the sea score")
	_check(not music._continues_sea_bgm("sea_alert"), "other cues still play during the reveal")
	music.set_context("title", null)
	_check(not music._continues_sea_bgm("sea_event"), "leaving the voyage clears the stowaway context")


func _run() -> void:
	var data: Dictionary = CATALOGUE.data
	_check(data.get("rom_crc32") == "E040F0DA", "catalogue identifies the Japanese ROM")
	_check(data.get("sample_rate_hz") == SAMPLE_RATE and Music.source() == SOURCE, "music exposes the capture source")
	var music := Music.new()
	root.add_child(music)
	music.set_soundtrack(Music.MD)
	music.set_effect_mix(Music.MD)
	music.set_sfx_muted(true)
	var effects: Dictionary = data.effects
	var names: Array = music.sfx_names()
	_check(names.size() == effects.size(), "sfx_names exposes the effects catalogue")
	for id: String in effects:
		_check(names.has(id), id + " is listed by sfx_names")
		var entry: Dictionary = effects[id]
		_provenance(id, entry)
		_check_wav(id, entry, music)
	var tracks: Dictionary = data.get("scene_tracks", {})
	for id: String in tracks:
		var entry: Dictionary = tracks[id]
		_provenance(id, entry)
		_check_ogg(id, entry)
	for id: String in CUES:
		_check(effects.has(id) or tracks.has(id), id + " is present")
	_check(is_equal_approx(music.play_inn_sleep_jingle(), music.play_sfx("inn_sleep")), "inn sleep API plays its jingle")
	_check_music_routing(tracks, music)
	_check_stowaway(music)
	music.stop()
	music.stream = null
	await process_frame
	music.free()
	# Allow the audio thread to release the last set of playbacks.
	if DisplayServer.get_name() != "headless":
		await create_timer(1.0).timeout
	print("ASSERTIONS PASSED: %d/%d" % [_checks - _failures, _checks])
	print("MD audio failures: ", _failures)
	quit(0 if _failures == 0 else 1)
