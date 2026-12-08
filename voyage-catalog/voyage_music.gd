extends AudioStreamPlayer

const TOWNS = preload("res://data/md_town_music.json")
var current := ""
var muted := false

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
