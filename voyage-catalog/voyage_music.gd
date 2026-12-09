extends AudioStreamPlayer
## Background music plus one-shot sound effects.
##
## SFX come from the DOS remake's OPL2 renderings (web/bgm/sfx/uw2_*.wav in
## coldshineb/koukai2). Their trigger sites were read off that project's
## scenes, which is why each entry carries the original voice address:
##   0x0bc0 duel whiff   0x0bd6 duel hit    0x0bec cannon
##   0x0c02 battle loop  0x0c18 landing      0x0c2e sea event
##   0x0c44 sea alert    0x0c5a storm/title

const TOWNS = preload("res://data/md_town_music.json")

const SFX := {
	"duel_evade": {"path": "res://music/sfx/duel_evade.wav", "voice": 0x0BC0},
	"duel_hit": {"path": "res://music/sfx/duel_hit.wav", "voice": 0x0BD6},
	"cannon": {"path": "res://music/sfx/cannon.wav", "voice": 0x0BEC},
	"battle_loop": {"path": "res://music/sfx/battle_loop.wav", "voice": 0x0C02, "loop": true},
	"land": {"path": "res://music/sfx/land.wav", "voice": 0x0C18},
	"sea_event": {"path": "res://music/sfx/sea_event.wav", "voice": 0x0C2E},
	"sea_alert": {"path": "res://music/sfx/sea_alert.wav", "voice": 0x0C44},
	"storm": {"path": "res://music/sfx/storm.wav", "voice": 0x0C5A, "loop": true},
}

var current := ""
var muted := false
var sfx_volume_db := -7.0
var sfx_muted := false

## Game-side logic that has no reference to the view (duel and battle
## resolvers) fires effects through `sfx()`, which finds the live instance in
## the scene tree by group instead of holding a static pointer.
const GROUP := "voyage_music"


func _enter_tree() -> void:
	add_to_group(GROUP)


static func sfx(id: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	for node in tree.get_nodes_in_group(GROUP):
		if node is AudioStreamPlayer and node.has_method("play_sfx"):
			node.play_sfx(id)
			return

func set_context(page: String, game) -> void:
	var key: String
	if page in ["title","select","catalog"] or game==null:
		key="title"
	elif game.voyage_lost:
		key=""
	elif game.ali.is_complete() or game.otto.is_complete() or game.campaign.is_complete() or game.pietro.is_complete() or game.ernst.is_complete() or game.finale.is_complete():
		key="ending"
	elif game.fleet_battle!=null or game.campaign.battle!=null or game.otto.battle!=null or game.otto.duel!=null or game.campaign.duel!=null or game.finale.is_battle() or game.finale.is_duel() or game.crown.in_duel() or game.massawa.is_battle():
		key="battle"
	elif game.is_at_sea() or game.current_port_id() >= TOWNS.data.size():
		key="sea_"+game.captain_id
	else:
		key=TOWNS.data[game.current_port_id()]
	if current==key:return
	current=key
	stop()
	if key.is_empty() or DisplayServer.get_name()=="headless":return
	var path:="res://music/%s.ogg"%key
	if not ResourceLoader.exists(path):return
	var music:=load(path) as AudioStreamOggVorbis
	if music==null:return
	music.loop=key not in ["title","ending"]
	stream=music
	volume_db=-8
	play()
	stream_paused=muted

func set_muted(value: bool) -> void:
	muted=value
	stream_paused=muted
	sfx_muted=value
	if value:
		_stop_sfx()

func set_sfx_muted(value: bool) -> void:
	sfx_muted=value
	if value:
		_stop_sfx()

func sfx_names() -> Array:
	return SFX.keys()


## One-shot effect. Silently ignored when muted, headless, or unknown.
func play_sfx(id: String) -> void:
	if sfx_muted or not SFX.has(id):
		return
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	var entry: Dictionary = SFX[id]
	var path := str(entry.get("path", ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var stream_res := load(path) as AudioStream
	if stream_res == null:
		return
	if bool(entry.get("loop", false)) and stream_res is AudioStreamWAV:
		(stream_res as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	var player := AudioStreamPlayer.new()
	player.stream = stream_res
	player.volume_db = sfx_volume_db
	player.name = "sfx_" + id
	add_child(player)
	if not bool(entry.get("loop", false)):
		player.finished.connect(player.queue_free)
	player.play()


func _stop_sfx() -> void:
	for child in get_children():
		if child is AudioStreamPlayer and str(child.name).begins_with("sfx_"):
			child.queue_free()
