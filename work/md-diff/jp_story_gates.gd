extends SceneTree
# Inputs from local JP story probes. This is a gate test, not a playthrough.
const G := preload("res://joao_opening.gd")
var failed := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		push_error(label)
		failed += 1

func _initialize() -> void:
	for row in [[4,16000,false],[5,15999,false],[5,16000,true]]:
		var story := G.Massawa.new()
		story.stage = G.Massawa.AL_TIP
		story.docked(71,1524,1,1,row[1],row[0])
		check(story.al_tip_armed == row[2], "Massawa %s" % [row])
	for fame in [29999,30000]:
		var story := G.Nagasaki.new()
		check(story.enter(1,1,fame,true) == (fame==30000),"Nagasaki %d" % fame)
	for row in [[3500,500],[20000,502],[99999999,10000]]:
		var g := G.new()
		g.balance = row[0]
		g.ali.stage = G.Ali.QUOTE
		g.ali.enter(13,8,g)
		check(g.ali.scene=="quote" and g.ali.quotation==row[1],"Venice %s" % [row])
	for amount in [5019999,5020000]:
		var g := G.new()
		g.balance = amount
		g.ali.quotation = 502
		g.ali.stage = G.Ali.RAISE_FUNDS
		g.ali.enter(13,8,g)
		check(g.ali.scene==("short_funds" if amount<5020000 else "offer_payment"),"Orphanage funds")
	var game := G.new()
	game.ali.stage = G.Ali.HOMECOMING
	game.ali.enter(2,1,game)
	game.otto.stage = G.Otto.HOMECOMING
	game.otto.enter(29,5,game)
	game.ernst.stage = G.Ernst.FIND_HOME
	game.ernst.enter(97,7,40000)
	check(game.ali.scene=="ending" and game.otto.scene=="ending" and game.ernst.scene=="chang_an","Final rooms")
	for i in 256:
		if not game.ali.scene.is_empty(): game.ali.advance("ali_next",game)
		if not game.otto.scene.is_empty(): game.otto.advance("otto_next",game)
		if not game.ernst.scene.is_empty(): game.ernst.advance("ernst_next")
	check(game.ali.is_complete(),"Ali ending")
	check(game.otto.is_complete(),"Otto ending")
	check(game.ernst.is_complete(),"Ernst diary")
	# Port 53 and a fixed initial roll. These are dispatch boundaries,
	# separate from the normal campaign's random attempts.
	for row in [[G.Ernst.WITH_PAULA,5000,"atlas_reputation"],
			[G.Ernst.ATLAS_REPUTATION,20000,"atlas_publication"],
			[G.Ernst.ROYAL_ACADEMY,40000,"academy"]]:
		for diff in [-1,0]:
			var world:=G.Ernst.new()
			world.voyage_rng=0
			world.stage=row[0]
			world.enter(53,3,row[1]+diff)
			check(world.scene==row[2],"Ernst pier dialogue %d"%(row[1]+diff))
			for i in 12:world.advance("ernst_next")
			check(world.stage==row[0]+int(diff==0),"Ernst threshold %d"%(row[1]+diff))
	for gold in [9999,10000]:
		var sailor:=G.new()
		sailor.balance=gold
		sailor.pietro.stage=G.Pietro.MEDAL_OFFER
		sailor.pietro.enter(42,1,sailor)
		check(sailor.pietro.scene==("sale" if gold==10000 else ""),"Medal offer %d"%gold)
	for fame in [39999,40000]:
		var sailor:=G.new()
		sailor.pietro.stage=G.Pietro.ZIPANG_MESSAGE
		sailor.chart.fame=fame-sailor.adventure_fame
		sailor.pietro.enter(53,3,sailor)
		check(sailor.adventure_fame==fame and sailor.pietro.scene==("ali" if fame==40000 else ""),"Zipang message %d"%fame)
	for port in [98,99]:
		var sailor:=G.new()
		sailor.pietro.stage=G.Pietro.JAPAN
		sailor.pietro.enter(port,3,sailor)
		for i in 64: sailor.pietro.advance("pietro_next")
		check(sailor.pietro.japan_flags==(1<<(port-98)),"Pietro first visit %d"%port)
	var story := game.pietro
	story.stage = G.Pietro.JAPAN
	story.japan_flags = 1
	story.enter(99,3,game)
	check(story.scene=="ernst","Second Japanese pier")
	for i in 128: story.advance("pietro_next")
	check(story.stage==G.Pietro.RESCUE and story.rescue_port>=42 and story.rescue_port<=56 and story.rescue_port!=46,"Rescue range")
	# Match the Japanese snapshot's randomized target explicitly.
	story.rescue_port = 56
	story.enter(56,3,game)
	for i in 128: story.advance("pietro_next")
	check(story.stage==G.Pietro.HOME,"Pietro homecoming")
	story.enter(0,7,game)
	for i in 256: story.advance("pietro_next")
	check(story.is_complete(),"Pietro ending")
	# JP Lisbon re-entry (3/6/0 and 4/0/0). Each page must survive a save.
	var news := G.Massawa.new()
	news.stage = G.Massawa.RETURN_AUDIENCE
	check(news.enter(0,7,30000,5,1525,1,1,true),"Pietro inquiry")
	for msg in [759,760,761]:
		var loaded := G.Massawa.new()
		check(loaded.restore(news.save_state()) and loaded.script_message_id()=="%04d"%msg,"Manor page %d"%msg)
		news = loaded
		news.advance("massawa_next")
	check(news.scene.is_empty() and news.stage==G.Massawa.RETURN_AUDIENCE and not news.return_met,"Inquiry must not advance siege")
	var waiting := G.Nagasaki.new()
	for row in [[7,919,921],[1,921,925]]:
		check(waiting.enter(0,row[0],30000,true),"Lisbon %d"%row[0])
		for msg in range(row[1],row[2]):
			var restored := G.Nagasaki.new()
			check(restored.restore(waiting.save_state()) and restored.script_message_id()=="%04d"%msg,"Lisbon page %d"%msg)
			waiting = restored
			waiting.advance("nagasaki_next")
		check(waiting.scene.is_empty() and waiting.stage==G.Nagasaki.WAITING,"Inquiry must not unlock Japan")
	check(not waiting.enter(0,5,30000,true),"No palace scene before Enrico")
	check(waiting.enter(1,1,30000,true) and waiting.scene=="request","Foreign request after Lisbon")
	print("Story gate checks ",checks," failures ",failed)
	quit(int(failed!=0))
