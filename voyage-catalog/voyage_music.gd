extends AudioStreamPlayer
## Background music plus one-shot sound effects.
##
## Background music and short cues have independent profile preferences.
## Both effects mixes share MD samples except for the softer inn jingle.

const PortRegistry = preload("res://overseas_registry.gd")
# There are six recorded sea themes. Reuse the explorer and trader themes
# for the new campaigns until separate recordings exist.
const EAST_THEMES := {"ming":"sea_ernst","urano":"sea_ali"}
const TOWNS = preload("res://data/md_town_music.json")
const SFX_TABLE = preload("res://data/sfx.json")
const DEFAULT_EFFECTS_PERCENT := 80.0
const SFX_GAIN := {"inn_sleep": 0.5, "shore_camp": 0.5, "land": 0.5}
const InteriorTheme = preload("res://interior_ui/scripts/interior_ui_theme.gd")
const SCENE_TRACKS := {"lucia_song": "res://music/lucia_song.ogg"}
const TAVERN_TRACK := "tavern"
const TAVERN_PATH := "res://music/tavern.ogg"
const NTSC_HZ := 59.9227434
const SLEEP_FADE_SECONDS := 18.0 / NTSC_HZ
const SLEEP_BLACK_LEAD_SECONDS := 50.0 / NTSC_HZ
const WAKE_NOTICE_SECONDS := 194.0 / NTSC_HZ

## Effect catalogue loaded from data/sfx.json.
static func _effects() -> Dictionary:
	return SFX_TABLE.data.get("effects", {})


static func _base() -> String:
	return str(SFX_TABLE.data.get("base", "res://music/sfx/"))


static func source() -> String:
	return str(SFX_TABLE.data.get("source", ""))

## A preference shared by all captains. Resource paths and loop offsets belong
## to the selected recording, never to a voyage save.
const HD := "hd"
const MD := "md"
const SOUNDTRACKS := [HD, MD]
const SOFT := "soft"
const EFFECT_MIXES := [SOFT, MD]
const HD_ROOT := "res://music/hd/"
const MD_EXTRA_ROOT := "res://music/md/"
const MD_EXTRA := ["select", "duel_victory", "naval_victory", "prize", "palace", "resupply", "duke", "defeat"]
const NO_REPEAT := ["title", "ending", "lucia_song", "duel_victory", "naval_victory"]
# Offsets in native 44100 Hz samples. Some recordings start with a pickup
# that should be heard only once. R30's MD tracks repeat from frame zero.
const HD_LOOP_SAMPLES := {
	"select": 184917, "iberia": 221113, "sea_joao": 168713, "sea_otto": 184687,
	"sea_catalina": 95371, "sea_pietro": 147785, "sea_ali": 179855, "sea_ernst": 123703,
	"tavern": 115998, "battle": 199514, "prize": 173054, "palace": 117415,
	"caribbean": 178968, "ottoman": 156996, "india": 242484, "china": 135644,
	"resupply": 138744, "duke": 196273,
}
const MD_LOOP_SAMPLES := {
	"select": 75958, "prize": 22123, "palace": 22000, "resupply": 13308,
	"duke": 22859, "defeat": 22859,
}
# Approximate phrase offsets, in seconds, measured on the two releases.
# Used only when changing an already playing loop in the settings panel.
const HD_OFFSETS := {
	"battle": 41.495, "caribbean": 36.658, "china": 6.713, "iberia": 37.172,
	"india": 38.917, "ottoman": -26.524, "sea_ali": 5.920, "sea_catalina": 8.272,
	"sea_ernst": 6.772, "sea_joao": 12.674, "sea_otto": -6.760,
	"sea_pietro": 10.916, "tavern": 30.264,
}
var soundtrack := HD
var effect_mix := SOFT
# Pending only until the next action. Never serialize or infer it from a saved rank.
var _duke_game: WeakRef
var _cue_stamp := ""
var _playing_once := ""
var current := ""
var muted := false
var music_volume_db := -8.0
var sfx_volume_db := -7.0 + linear_to_db(DEFAULT_EFFECTS_PERCENT / 100.0)
var sfx_muted := false
var _context_track := ""
var _context_game: WeakRef
var _tavern_fallback := ""
var _sleep_layer: CanvasLayer
var _sleep_audio_paused := false

## Game-side logic that has no reference to the view (duel and battle
## resolvers) fires effects through `sfx()`, which finds the live instance in
## the scene tree by group instead of holding a static pointer.
const GROUP := "voyage_music"


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	finished.connect(_on_bgm_finished)


func _exit_tree() -> void:
	# Godot mixes on another thread. A stop issued in the last frame
	# may still own the Vorbis stream until the next mix block.
	var remaining:WeakRef
	# Paused streams can report playing == false and still own a voice.
	if has_stream_playback():remaining=weakref(get_stream_playback())
	_menu_serial += 1
	stream_paused = false
	stop()
	stream = null
	_delayed_samples.clear()
	if is_instance_valid(_sleep_layer):
		_sleep_layer.queue_free()
	if remaining:
		var last=Time.get_ticks_msec()+108
		while remaining.get_ref()!=null and Time.get_ticks_msec()<last:
			OS.delay_msec(3)


static func sfx(id: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for node in tree.get_nodes_in_group(GROUP):
		if node is AudioStreamPlayer and node.has_method("play_sfx"):
			node.play_sfx(id)
			return

func set_context(page: String, game, negotiated_battle := false) -> void:
	_context_game = weakref(game) if page == "play" and game != null else null
	var key := _score_for(page, game, negotiated_battle)
	_context_track = key
	if key != "duke":
		_duke_game = null
	if key == TAVERN_TRACK and current == "lucia_song" and game.captain_id == "joao" and game.location == "inn_intro":
		return
	_event_score(game if page == "play" else null, key)


func _score_for(page: String, game, negotiated: bool) -> String:
	if page == "select":
		return "select"
	if page != "play" or game == null:
		return "title"
	if game.voyage_lost:
		return "defeat"
	if game.has_reached_ending():
		return "ending"
	if negotiated or game.fleet_battle != null or game.campaign.battle != null \
			or game.otto.battle != null or game.otto.duel != null or game.campaign.duel != null \
			or game.finale.is_battle() or game.finale.is_duel() or game.crown.in_duel() \
			or game.massawa.is_battle() or game.pursuit.in_duel():
		return "battle"
	# The interception score begins with the first warning.
	if game.captain_id == "otto" and game.otto.scene == "pursuit_contact":
		return "battle"
	if game.is_at_sea():
		return "sea_storm" if _wind_audible(game) else EAST_THEMES.get(game.captain_id, "sea_" + game.captain_id)

	var town := int(game.current_port_id())
	# Supply ports have no entry in the 100-town music table.
	if town >= 0 and town < PortRegistry.ports.data.size() and PortRegistry.ports.data[town].get("supply", false):
		return "resupply"
	var port := int(PortRegistry.model(town))
	if port < 0 or port >= TOWNS.data.size():
		return EAST_THEMES.get(game.captain_id, "sea_" + game.captain_id)
	var local: String = TOWNS.data[port]
	var room: bool = game.location.ends_with("_room")
	if game.location in ["inn", "inn_intro", "tavern"] or (room and game.seville_slot == 1):
		_tavern_fallback = local
		local = TAVERN_TRACK
	if _duke_game != null and _duke_game.get_ref() == game and game.court.rank == game.Court.MAX_RANK \
			and game._court_issuer() in [0, 1, 2, 3, 4, 5]:
		return "duke"
	match game.captain_id:
		"pietro":
			if game.pietro.scene == "camilo":
				return "sea_pietro"
		"catalina":
			match game.campaign.scene:
				"orders":
					if game.campaign.page >= 7:
						return "defeat"
				"refusal":
					return "battle"
				"seizure":
					return "battle" if game.campaign.page < 11 else "iberia"
				"defection":
					if game.campaign.page < 5:
						return "select"
		"otto":
			if game.otto.scene == "commission":
				return "palace"
			if game.otto.scene == "bacchus":
				return TAVERN_TRACK
	if game.location == "palace" or (room and game.seville_slot == 5):
		if game.captain_id == "catalina" and not game.campaign.scene.is_empty():
			return local
		return "palace"
	return local


# JP selects d2ara (0x18) for the duration of the storm. The full channel
# cycle takes 7,560 VBlanks, including the wind voice that drifts in phase.
static func _wind_audible(game) -> bool:
	# The lookout speaks over the captain's theme. Wind starts after
	# acknowledgement, before the first wave changes the terrain palette.
	return game.sailing_weather.storm and game.pending_forecast != "warning"


func sea_weather_changed(game) -> void:
	if not _context_track.begins_with("sea_") or not game.is_at_sea(): return
	if _wind_audible(game) != (_context_track == "sea_storm"):
		set_context("play", game)


## The stage starts this cue at the performance beat within the first visit.
func play_scene_bgm(track_key: String) -> void:
	if SCENE_TRACKS.has(track_key):
		_play_bgm(track_key)


func _on_bgm_finished() -> void:
	if not _playing_once.is_empty() and _playing_once == current:
		_release_one_shot()
	elif SCENE_TRACKS.has(current):
		_play_bgm(_context_track)


func set_soundtrack(value: Variant) -> void:
	var next := MD if value is String and value == MD else HD
	if soundtrack == next:
		return
	soundtrack = next
	# Keep storms uninterrupted, and never start a song on a silent menu.
	if current.is_empty() or stream == null or stream.resource_path == _bgm_path(current):
		return
	var position := get_playback_position() if playing else 0.0
	var length := stream.get_length()
	var paused := stream_paused
	_play_bgm(current, true, position, length)
	stream_paused = paused or muted or _sleep_audio_paused


func _switch_position(key: String, position: float, length: float, song: AudioStreamOggVorbis) -> float:
	if position <= 0.0 or length <= 0.0:
		return 0.0
	if not song.loop:
		if key == "title":
			return 0.0
		if key == "ending":
			return minf(position, maxf(0.0, song.get_length() - 0.1))
		return minf(position / length, 0.999) * song.get_length()
	var offset := float(HD_OFFSETS.get(key, 0.0))
	var next := position + (offset if soundtrack == HD else -offset)
	var duration := song.get_length()
	if next < 0.0 or next >= duration:
		var period := duration - song.loop_offset
		if period <= 0.0:
			return 0.0
		next = song.loop_offset + fposmod(next - song.loop_offset, period)
	return next


func _play_bgm(key: String, switching := false, position := 0.0, length := 0.0) -> void:
	if current == key and not switching:
		return
	if not switching and (current == "battle" or key in ["defeat", "duel_victory"]):
		_release_duel_voices()
	current = key
	stop()
	stream = null
	if key.is_empty() or DisplayServer.get_name() == "headless":
		return
	var path := _bgm_path(key)
	if not ResourceLoader.exists(path):
		return
	var song := load(path) as AudioStreamOggVorbis
	if song == null:
		return
	var track := "china" if key == "town_86" else key
	var offsets := HD_LOOP_SAMPLES if path.begins_with(HD_ROOT) else MD_LOOP_SAMPLES
	var start := int(offsets.get(track, 0))
	song.loop = key not in NO_REPEAT
	# Godot truncates seeks to an integral sample.
	song.loop_offset = (float(start) + 0.25) / 44100.0 if start > 0 else 0.0
	stream = song
	volume_db = music_volume_db
	play(_switch_position(track, position, length, song) if switching else 0.0)
	stream_paused = muted or _sleep_audio_paused


func _bgm_path(key: String) -> String:
	if soundtrack == HD and key != "sea_storm":
		var hd_path := HD_ROOT + ("china" if key == "town_86" else key) + ".ogg"
		if ResourceLoader.exists(hd_path):
			return hd_path
	if key in MD_EXTRA:
		return MD_EXTRA_ROOT + key + ".ogg"
	if key == TAVERN_TRACK:
		return TAVERN_PATH if ResourceLoader.exists(TAVERN_PATH) else "res://music/%s.ogg" % _tavern_fallback
	return SCENE_TRACKS.get(key, "res://music/%s.ogg" % key)


func set_effect_mix(value: Variant) -> void:
	var next := MD if value is String and value == MD else SOFT
	if effect_mix == next:
		return
	effect_mix = next
	# Adjust already playing voices without starting a new cue or seeking BGM.
	_refresh_effect_levels()


func _effect_path(id: String, entry: Dictionary) -> String:
	if id == "inn_sleep" and effect_mix == SOFT and ResourceLoader.exists(HD_ROOT + "inn_sleep.wav"):
		return HD_ROOT + "inn_sleep.wav"
	return _base() + str(entry.get("file", ""))


func set_muted(value: bool) -> void:
	set_music_muted(value)
	set_sfx_muted(value)

func set_music_muted(value: bool) -> void:
	muted = value
	stream_paused = muted or _sleep_audio_paused

func set_sfx_muted(value: bool) -> void:
	sfx_muted=value
	_menu_serial += 1
	if value:
		_stop_sfx()

func set_levels(music_percent:float,effects_percent:float)->void:
	music_volume_db=-8.0+linear_to_db(maxf(0.0001,music_percent/100.0))
	sfx_volume_db=-7.0+linear_to_db(maxf(0.0001,effects_percent/100.0))
	volume_db=music_volume_db
	_refresh_effect_levels()


func _refresh_effect_levels() -> void:
	for child in get_children():
		if child is AudioStreamPlayer and child.has_meta("sfx_id"):
			child.volume_db = _sfx_level_db(str(child.get_meta("sfx_id", "")))


# The original effects were peak-normalised separately during extraction.
# Restore their measured JP YM2612 balance, leaving cursor and user gain alone.
const MENU_PEAKS := {"ui_confirm": 2513.0, "ui_cancel": 1773.0, "ui_cursor": 3655.0}

func _sfx_level_db(id: String) -> float:
	if MENU_PEAKS.has(id):
		return sfx_volume_db - 8.0 + linear_to_db(float(MENU_PEAKS[id]) / MENU_PEAKS.ui_cursor)
	if effect_mix == MD:
		return sfx_volume_db
	return sfx_volume_db + linear_to_db(float(SFX_GAIN.get(id, 1.0)))

func sfx_names() -> Array:
	return _effects().keys()


# Registered buttons cover the keyboard, pad, and pointer through the same
# pressed signal. A new list gets a single opening tone, never one per row.
var _menu_serial := 0
var _focused_choice: BaseButton

func bind_choice(button: BaseButton, back := false) -> void:
	button.pressed.connect(_choice_pressed.bind(button, back))
	button.focus_entered.connect(_choice_focused.bind(button))


func _choice_pressed(button: BaseButton, back: bool) -> void:
	# The two hand sprites play their own answer, including B's delayed "no".
	if button.has_meta(&"md_hands") or button.disabled: return
	menu_chime("ui_cancel" if back else "ui_confirm")


func _choice_focused(button: BaseButton) -> void:
	if button.has_meta(&"md_hands"): return
	var before := _focused_choice
	_focused_choice = button
	if not is_instance_valid(before) or before == button: return
	if before.is_visible_in_tree() and before.get_parent() == button.get_parent():
		menu_chime("ui_cursor")


func menu_opened(panel: Control, frames := 0, cue := "ui_cursor") -> void:
	if not is_inside_tree() or sfx_muted: return
	if frames <= 0:
		menu_chime(cue)
		return
	# Audio blocks can span several rendered frames. When an answer and its
	# next menu are built by the same input, schedule both clips together.
	# A sample-counted lead keeps 8 and 12 VBlanks distinct even with a
	# 4096-frame driver buffer. A later input still stops the pending clip.
	if _last_menu_frame == Engine.get_process_frames() and _last_menu_cue in ["ui_confirm", "ui_cancel"]:
		_menu_serial += 1
		_start_sfx(cue, frames, panel)
		return
	# A new input, a closed panel or muting cancels the queued opening sound.
	_menu_serial += 1
	get_tree().create_timer(frames / NTSC_HZ, false).timeout.connect(
		_ring_open.bind(weakref(panel), _menu_serial, cue), CONNECT_ONE_SHOT)


func _ring_open(target: WeakRef, serial: int, cue: String) -> void:
	if serial != _menu_serial or sfx_muted or not is_inside_tree(): return
	var panel := target.get_ref() as Control
	if is_instance_valid(panel) and panel.is_visible_in_tree() and not panel.is_queued_for_deletion():
		menu_chime(cue)


var _last_menu_ms := -1000
var _last_menu_frame := -1
var _delayed_samples: Dictionary = {}

var _last_menu_cue := ""

func menu_chime(cue: String = "ui_confirm")->void:
	_menu_serial += 1
	var now:=Time.get_ticks_msec()
	if cue == _last_menu_cue and now-_last_menu_ms<55: return
	_last_menu_frame = Engine.get_process_frames()
	_last_menu_ms=now
	_last_menu_cue=cue
	# MD sound effects share voices. A quick choice replaces the cursor
	# tone instead of stacking several stereo copies over the music.
	for player in get_children():
		if not player is AudioStreamPlayer: continue
		var active := str(player.get_meta("sfx_id",""))
		if active.begins_with("ui_") or active == "shore_camp":
			player.stop()
			player.queue_free()
	play_sfx(cue)

## Report duration even with audio disabled.
func play_sfx(id: String) -> float:
	return _start_sfx(id)


func _delayed_clip(clip: AudioStreamWAV, frames: int) -> AudioStreamWAV:
	var key := "%s:%d" % [clip.resource_path, frames]
	if _delayed_samples.has(key): return _delayed_samples[key]
	assert(clip.format == AudioStreamWAV.FORMAT_16_BITS)
	var padded := AudioStreamWAV.new()
	padded.mix_rate = clip.mix_rate
	padded.format = clip.format
	padded.stereo = clip.stereo
	var buffer := PackedByteArray()
	buffer.resize(roundi(clip.mix_rate * frames / NTSC_HZ) * (4 if clip.stereo else 2))
	buffer.fill(0)
	buffer.append_array(clip.data)
	padded.data = buffer
	_delayed_samples[key] = padded
	return padded


func _start_sfx(id: String, frames := 0, panel: Control = null) -> float:
	var effects := _effects()
	if not effects.has(id):
		return 0.0
	var entry: Dictionary = effects[id]
	var path := _effect_path(id, entry)
	if not ResourceLoader.exists(path):
		return 0.0
	var stream_res := load(path) as AudioStream
	if stream_res == null:
		return 0.0
	var duration := stream_res.get_length()
	if sfx_muted or DisplayServer.get_name() == "headless" or not is_inside_tree():
		return duration
	if _continues_sea_bgm(id):
		return duration
	var should_loop := bool(entry.get("loop", false))
	if should_loop and stream_res is AudioStreamWAV:
		var wav := stream_res as AudioStreamWAV
		wav.loop_end = int(entry.get("pcm_frames", wav.loop_end))
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	if id in ["duel_hit", "duel_evade"]:
		_release_duel_voices()
	var player := AudioStreamPlayer.new()
	if frames > 0 and stream_res is AudioStreamWAV:
		stream_res = _delayed_clip(stream_res, frames)
		player.set_meta(&"input_delay", frames)
		if is_instance_valid(panel) and id != "coin":
			panel.tree_exiting.connect(player.queue_free, CONNECT_ONE_SHOT)
	player.stream = stream_res
	player.volume_db = _sfx_level_db(id)
	player.set_meta("sfx_id", id)
	player.name = "sfx_" + id
	add_child(player)
	if not should_loop:
		player.finished.connect(player.queue_free)
	player.play()
	return duration


func _continues_sea_bgm(id: String) -> bool:
	# João's original stowaway script opens over the running sea score.
	if id != "sea_event" or _context_game == null:
		return false
	var game = _context_game.get_ref()
	return game != null and game.sea_event_active


func play_inn_sleep_jingle() -> float:
	return play_sfx("inn_sleep")


## The callback commits the stay while the viewport is already black.
## The curtain lives above both locations while the host redraws the page.
func play_inn_sleep_transition(wake_hour: int, commit: Callable) -> void:
	if is_instance_valid(_sleep_layer) or not commit.is_valid():
		return
	if not is_inside_tree():
		commit.call()
		return
	_sleep_layer = CanvasLayer.new()
	_sleep_layer.name = "InnSleepTransition"
	_sleep_layer.layer = 100
	get_parent().add_child(_sleep_layer)
	var curtain := SleepCurtain.new()
	curtain.color = Color.BLACK
	curtain.modulate.a = 0.0
	_sleep_layer.add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var message := Label.new()
	message.name = "WakeNotice"
	message.text = "一夜好眠，次日 %02d:00" % wake_hour
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message.add_theme_font_override("font", InteriorTheme.get_font())
	message.add_theme_font_size_override("font_size", 20)
	message.add_theme_color_override("font_color", InteriorTheme.COL_PAPER_HI)
	curtain.add_child(message)
	message.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	message.hide()

	var fade := create_tween()
	fade.tween_property(curtain, "modulate:a", 1.0, SLEEP_FADE_SECONDS)
	await fade.finished
	await get_tree().create_timer(SLEEP_BLACK_LEAD_SECONDS).timeout
	if commit.is_valid():
		_sleep_audio_paused = true
		stream_paused = true
		commit.call()
		await get_tree().create_timer(play_inn_sleep_jingle()).timeout
		_sleep_audio_paused = false
		stream_paused = muted
		message.show()
		await get_tree().create_timer(WAKE_NOTICE_SECONDS).timeout
	fade = create_tween()
	fade.tween_property(curtain, "modulate:a", 0.0, SLEEP_FADE_SECONDS)
	await fade.finished
	_sleep_layer.queue_free()
	_sleep_layer = null


# A quick series of strikes can leave several long YM2612 decays playing
# over the logbook. Leave the first 160 ms intact, then fade these voices
# alone. A voice that ends naturally frees its tween when it leaves the tree.
func _release_duel_voices() -> void:
	for participant in get_children():
		var voice := participant as AudioStreamPlayer
		if voice == null or not voice.playing or voice.is_queued_for_deletion():
			continue
		if voice.get_meta(&"sfx_id", "") not in ["duel_hit", "duel_evade"] or voice.has_meta(&"releasing"):
			continue
		voice.set_meta(&"releasing", true)
		# The stream cursor may already include the next block of samples.
		# Protect the attack in the actual output, also on a large mix buffer.
		var block := clampf(AudioServer.get_time_since_last_mix() + AudioServer.get_time_to_next_mix(), 0.0, 0.1)
		var rest := maxf(0.0, 0.16 + block - voice.get_playback_position())
		var fade := voice.create_tween()
		if rest > 0.0:
			fade.tween_interval(rest)
		fade.tween_property(voice, "volume_linear", 0.0, 0.085).set_trans(Tween.TRANS_SINE)
		fade.tween_callback(voice.queue_free)


func _stop_sfx() -> void:
	for child in get_children():
		if child is AudioStreamPlayer and child.has_meta("sfx_id"):
			child.stop()
			child.queue_free()


class SleepCurtain extends ColorRect:
	func _input(_event: InputEvent) -> void:
		get_viewport().set_input_as_handled()


func after_court_action(action: String, game) -> void:
	_duke_game = null
	if action == "court_complete" and game.court.rank == game.Court.MAX_RANK \
			and game.captain_id not in ["ming", "urano"] and game._court_issuer() in [0, 1, 2, 3, 4, 5]:
		_duke_game = weakref(game)


func _release_one_shot() -> void:
	_playing_once = ""
	_play_bgm(_context_track)


func _event_score(game, key: String) -> void:
	var cue := ""
	if game != null and not game.voyage_lost and key not in ["ending", "battle"]:
		if game.captain_id == "otto" and game.otto.scene == "matthew_win" and game.otto.page == 0:
			cue = "duel_victory"
		if game.captain_id == "catalina" and game.campaign.scene == "saber" and game.campaign.page == 1:
			cue = "naval_victory"
	var stamp := "%s|%s" % [game.get_instance_id(), cue] if game != null and not cue.is_empty() else ""
	if stamp != _cue_stamp:
		_cue_stamp = stamp
		if not cue.is_empty():
			_playing_once = cue
			_play_bgm(cue)
			return
	if not _playing_once.is_empty() and current == _playing_once and playing and not _cue_stamp.is_empty():
		return
	_playing_once = ""
	_play_bgm(key)


func battle_result(kind: String, captured: bool) -> void:
	if kind == "win":
		_context_track = "prize" if captured else ""
		_playing_once = "naval_victory"
		_play_bgm(_playing_once)


func stop_defeat() -> void:
	_context_track = ""
	_playing_once = ""
	_play_bgm("")
