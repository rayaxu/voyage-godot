extends SceneTree
## Context selection and resource decoding. Driver output is not required.
const Music=preload("res://voyage_music.gd")
const Game=preload("res://joao_opening.gd")
const PORTS=preload("res://overseas_registry.gd")
var tracks:={}
var checks:=0

func _initialize():
	call_deferred("run")

func check(player,context:String,expected:String)->void:
	assert(player.current==expected,context+" "+player.current+" != "+expected)
	var path=player._bgm_path(expected)
	if not tracks.has(path):
		var stream=load(path)
		assert(stream is AudioStreamOggVorbis)
		assert(stream.get_length()>1.0 and stream.get_length()<600.0)
		tracks[path]=stream.get_length()
	checks+=1

func run():
	var player:=Music.new()
	root.add_child(player)
	player.set_muted(true)
	for mode: String in [Music.HD, Music.MD]:
		player.set_soundtrack(mode)
		player.set_context("title",null)
		check(player,"title","title")
		for id in ["joao","catalina","otto","ali","ernst","pietro","urano","ming"]:
			var g:=Game.new()
			if id in ["urano","ming"]:g.start_east(id)
			else:g.captain_id=id
			var sea:String={"urano":"sea_ali","ming":"sea_ernst"}.get(id,"sea_"+id)
			for port in PORTS.ports.data.size():
				g.location="regional_pier"
				g.regional_id=port
				player.set_context("play",g)
				var model=PORTS.model(port)
				var expected: String = Music.TOWNS.data[model] if model < Music.TOWNS.data.size() else sea
				if PORTS.ports.data[port].get("supply", false):
					expected = "resupply"
				check(player,mode+" "+id+" port "+str(port),expected)
			g.location="sea"
			player.set_context("play",g)
			check(player,id,sea)
			player.set_context("play",g,true)
			check(player,id,"battle")
			if id in ["ming","urano"]:
				g.east.step=g.east.BOOK.data[id].size()
				player.set_context("play",g)
				check(player,id,"ending")
	print("EAST_SCORE_OK ",checks," contexts ",tracks.size()," decoded ",tracks)
	player.stop()
	player.stream=null
	player.queue_free()
	await process_frame
	quit()
