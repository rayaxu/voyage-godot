extends "res://tests/merchant_raids_qa.gd"
const World=preload("res://merchant_world.gd")

func seasons():
	var g=voyage()
	var wars:=0
	var campaigns:=0
	var rings:=0
	var arrivals:=0
	var exits:=0
	var settled:=0
	var before:={}
	for season in range(1,21):
		g._advance_bank_calendar(90)
		var b=g.merchant_board
		var w=b.state.world
		var offices:Dictionary=w.offices
		for id in offices:
			var z=offices[id].zone
			assert(id in b.entrants(z) and World.linked(b,id,z))
			if not before.has(id):arrivals+=1
			if offices[id].established and not before.get(id,{}).get("established",false):settled+=1
		for id in before:
			if not offices.has(id): exits+=1
		before=offices.duplicate(true)
		for war in w.wars.values():
			wars+=1
			for id in b.entrants(war.zone):
				if b.Raids.FLAGS.find(b.firms[id].flag) in [war.a,war.c]:assert(World.guards(b,id,war.zone)==1)
			assert(not g.merchant_realm.hostile(0))
		if not w.rivalry.is_empty():campaigns+=1
		if not w.coalition.is_empty():rings+=1
		print("Q",season," offices=",offices.size()," war=",w.wars.keys()," duel=",w.rivalry.get("zone",-1)," target=",w.coalition.get("target","-")," chairs=",b.state.chairs.values() if season<4 else [])
		assert(w.issues.size()<=12 and w.issues[0].month==g._bank_month_index(g._bank_elapsed_days))
		var save=encode(g)
		var restored=Game.new()
		assert(restored.restore(save),"season %d"%season)
		g=restored
	print("SEASONS ",arrivals," opened ",settled," established ",exits," withdrawn ",wars," active nation-war quarters ",campaigns," rivalries ",rings," coalition seasons")
	assert(arrivals>=2 and settled>0 and exits>0 and wars>0 and campaigns>0 and rings>0)

func coalition_cases():
	var g=voyage()
	var b=g.merchant_board
	var w=b.state.world
	var notes:=[]
	b.state.chairs={"0":"self","1":"self"}
	b.state.last={"0":{"self":5,"es_1":2,"pt_1":1},"1":{"self":4,"it_2":2,"it_1":1}}
	World._coalition(b,{},notes)
	assert(w.coalition.is_empty())
	World._coalition(b,b.state.chairs.duplicate(),notes)
	assert(w.coalition.target=="self" and w.coalition.members.size()==3)
	assert(World.bonus(b,"es_1",0)>0 and World.guards(b,"es_1",0)==1 and World.guards(b,"pt_3",0)==0)
	assert(World.valid(b,b.state,99999))
	print("PLAYER_RING ",World.coalition_line(b))
	for id in w.coalition.members:
		b.state.fleets[id]={"ready":0,"profit":400,"trips":3}
	b.advance(int(b.state.start)+6,g)
	var extra:=[]
	for id in w.coalition.members:
		if b.state.fleets[id].get("departure",-1)==6:extra.append(id)
	assert(extra.size()==1 and b.state.fleets[extra[0]].zone==0)
	var bid=b.state.fleets[extra[0]]
	assert(not bid.paid)
	b.advance(int(b.state.start+bid.due),g)
	assert(bid.paid and bid.trips==4)
	print("RING_EXTRA_DELIVERY_OK ",extra[0])
	var previous=b.state.chairs.duplicate()
	b.state.chairs={"0":"pt_1","1":"it_2"}
	World._coalition(b,previous,notes)
	assert(w.coalition.is_empty() and notes.back().contains("解散") and World.guards(b,"es_1",0)==0)
	b.state.chairs={"0":"self"}
	b.state.last={"0":{"self":2,"es_1":1,"pt_1":1}}
	World._coalition(b,b.state.chairs.duplicate(),notes)
	assert(w.coalition.is_empty())
	b.state.last["0"].self=3
	World._coalition(b,b.state.chairs.duplicate(),notes)
	assert(w.coalition.target=="self")
	print("PLAYER_RING_END_OK")

func calendar_and_saves():
	var g=voyage()
	var old=encode(g)
	old.merchant_board.erase("world")
	assert(Game.new().restore(old))
	var daily=resume(g)
	g._advance_bank_calendar(395)
	for i in 395:daily._advance_bank_calendar(1)
	var w=g.merchant_board.state.world
	assert(w.issues.size()==12)
	var a=JSON.stringify(w,"",true)
	var c=JSON.stringify(daily.merchant_board.state.world,"",true)
	assert(a==c,"bulk vs daily")
	for i in 11:assert(w.issues[i].month==w.issues[i+1].month+1)
	var bad=encode(g)
	bad.merchant_board.world.issues[0].news=[123]
	assert(not Game.new().restore(bad))
	bad=encode(g)
	var id=bad.merchant_board.world.offices.keys()[0]
	bad.merchant_board.world.offices[id].zone=bad.merchant_board.world.offices[id].origin
	assert(not Game.new().restore(bad))
	bad=encode(g)
	bad.merchant_board.world.coalition={"target":"self","members":["es_1","es_1"],"zones":[0,1]}
	assert(not Game.new().restore(bad))
	print("CALENDAR_SAVE_OK")

func panel():
	var g=voyage()
	g._advance_bank_calendar(181)
	var b=g.merchant_board
	var view:=View.new()
	view.game=g
	view.page="play"
	var screen:=SubViewport.new()
	screen.size=Vector2i(960,540)
	screen.gui_embed_subwindows=true
	root.add_child(screen)
	screen.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	view._arrive("seville")
	await process_frame
	await process_frame
	print("ARRIVED ",g.location," quiet ",g._port_interaction_available()," unread ",b.state.world.unread)
	var paper=view.find_child("PortGazette",true,false)
	assert(paper!=null and not b.state.world.unread)
	var close=paper.find_child("GazetteClose",true,false)
	assert(close!=null and close.get_global_rect().end.y<=540)
	print("PAPER ",close.get_global_rect()," ",b.state.world.issues[0])
	var key:=InputEventKey.new()
	key.keycode=KEY_DOWN
	key.pressed=true
	view._input(key)
	var scroll=paper.find_child("GazetteScroll",true,false)
	assert(scroll.scroll_vertical>0 or scroll.get_v_scroll_bar().max_value<=scroll.size.y)
	var headline=paper.find_child("GazetteHeadline",true,false)
	assert(headline!=null and not headline.text.contains("日　"))
	for label in paper.find_children("*","Label",true,false):
		assert(not label.text.contains("日　") and not label.text.contains(" 单") and not label.text.contains("交货 "))
	close.pressed.emit()
	await process_frame
	view._deliver_gazette()
	assert(not is_instance_valid(view._port_popup))
	assert(not resume(g).merchant_board.state.world.unread)
	g._advance_bank_calendar(32)
	assert(b.state.world.unread)
	view._open_company("news")
	var archive=view.find_child("GazetteArchive",true,false)
	assert(archive!=null)
	archive.pressed.emit()
	await process_frame
	assert(view._port_popup.name=="PortGazette" and not b.state.world.unread)
	view._gazette(1,false)
	await process_frame
	view._back_from_port_popup()
	assert(view._port_popup.name=="CompanyPanel")
	view._close_port_popup()
	World.flash(b,g,g._bank_elapsed_days,"测试急报")
	assert(b.state.world.unread)
	view._deliver_gazette()
	assert(view._port_popup.name=="PortGazette")
	view._close_port_popup()
	screen.queue_free()
	await process_frame
	print("ARRIVAL_ARCHIVE_OK")

func run():
	seasons()
	coalition_cases()
	calendar_and_saves()
	await panel()
	print("WORLD_OK")
	quit()
