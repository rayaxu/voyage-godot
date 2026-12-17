extends AudioStreamPlayer
## Background music plus one-shot sound effects.
##
## The audio catalogue records the Japanese MD driver commands, ROM pointers,
## and lengths for the Genesis Plus GX captures.

const PortRegistry = preload("res://overseas_registry.gd")
# There are six recorded sea themes. Reuse the explorer and trader themes
# for the new campaigns until separate recordings exist.
const EAST_THEMES := {"ming":"sea_ernst","urano":"sea_ali"}
const TOWNS = preload("res://data/md_town_music.json")
const SFX_TABLE = preload("res://data/sfx.json")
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

var current := ""
var muted := false
var sfx_volume_db := -7.0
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
	if is_instance_valid(_sleep_layer):
		_sleep_layer.queue_free()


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
	var key: String
	var port:int=PortRegistry.model(game.current_port_id()) if game!=null and page=="play" else -1
	if page in ["title","select","catalog"] or game==null:
		key="title"
	elif game.voyage_lost:
		key=""
	elif game.has_reached_ending():
		key="ending"
	elif negotiated_battle or game.fleet_battle!=null or game.campaign.battle!=null or game.otto.battle!=null or game.otto.duel!=null or game.campaign.duel!=null or game.finale.is_battle() or game.finale.is_duel() or game.crown.in_duel() or game.massawa.is_battle():
		key="battle"
	elif game.is_at_sea() or port<0 or port>=TOWNS.data.size():
		key=EAST_THEMES.get(game.captain_id,"sea_"+game.captain_id)
	else:
		key=TOWNS.data[port]
		if game.location in ["inn", "inn_intro", "tavern"] or (game.location.ends_with("_room") and game.seville_slot == 1):
			_tavern_fallback = key
			key = TAVERN_TRACK
	_context_track = key
	var is_lucia_scene: bool = key == TAVERN_TRACK and game.captain_id == "joao" and game.location == "inn_intro"
	if not (is_lucia_scene and current == "lucia_song"):
		_play_bgm(key)


## The stage starts this cue at the performance beat within the first visit.
func play_scene_bgm(track_key: String) -> void:
	if SCENE_TRACKS.has(track_key):
		_play_bgm(track_key)


func _on_bgm_finished() -> void:
	if SCENE_TRACKS.has(current):
		_play_bgm(_context_track)


func _play_bgm(key: String) -> void:
	if current == key:
		return
	current = key
	stop()
	stream = null
	if key.is_empty() or DisplayServer.get_name() == "headless":
		return
	var path := _bgm_path(key)
	if not ResourceLoader.exists(path):
		return
	var music := load(path) as AudioStreamOggVorbis
	if music == null:
		return
	music.loop = not SCENE_TRACKS.has(key) and key not in ["title", "ending"]
	stream = music
	volume_db = -8
	play()
	stream_paused = muted or _sleep_audio_paused


func _bgm_path(key: String) -> String:
	if key == TAVERN_TRACK:
		return TAVERN_PATH if ResourceLoader.exists(TAVERN_PATH) else "res://music/%s.ogg" % _tavern_fallback
	return SCENE_TRACKS.get(key, "res://music/%s.ogg" % key)


func set_muted(value: bool) -> void:
	muted = value
	stream_paused = muted or _sleep_audio_paused
	sfx_muted = value
	if value:
		_stop_sfx()

func set_sfx_muted(value: bool) -> void:
	sfx_muted=value
	if value:
		_stop_sfx()

func sfx_names() -> Array:
	return _effects().keys()


## Play a one-shot and report its duration even with audio disabled.
func play_sfx(id: String) -> float:
	var effects := _effects()
	if not effects.has(id):
		return 0.0
	var entry: Dictionary = effects[id]
	var path := _base() + str(entry.get("file", ""))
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
	var player := AudioStreamPlayer.new()
	player.stream = stream_res
	player.volume_db = sfx_volume_db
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


func _stop_sfx() -> void:
	for child in get_children():
		if child is AudioStreamPlayer and str(child.name).begins_with("sfx_"):
			child.queue_free()


class SleepCurtain extends ColorRect:
	func _input(_event: InputEvent) -> void:
		get_viewport().set_input_as_handled()
