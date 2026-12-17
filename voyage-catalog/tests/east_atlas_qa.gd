extends "res://tests/east_conflict_qa.gd"
const Visits=preload("res://east_visits.gd")

func setup_leg(id:String,at:int)->Game:
	var g:=Game.new()
	g.start_east(id)
	g.generate_new_treasure_layout(821)
	g._departed=true
	g.east.step=at
	g.east.armada=id=="ming" and at>=10
	g.east.choices="0".repeat(at)
	g.location="street"
	g.seville_tick=20
	return g

func checkpoint(g:Game)->Game:
	var h:=Game.new()
	assert(h.restore(JSON.parse_string(JSON.stringify(g.to_save()))))
	assert(h.east.step==g.east.step and g.east.choices==h.east.choices)
	return h

func survey(id:String,pick:int,early:bool):
	var at:=8 if id=="ming" else 11
	var g:=setup_leg(id,at)
	if early:
		g.location=str(Game.TOWN_IDS.find_key(33))
		assert(Visits.entry(g).id=="ernst")
		assert(not Visits.complete(g,"ernst",pick).is_empty())
		g.location="street"
	var page:=g.east.scene_data(g)
	assert(page.lines.any(func(l):return l[0]=="恩斯特"))
	assert(page.lines.any(func(l):return l.size()==4 and str(l[3]).begins_with("chart_")))
	assert(page.lines.any(func(l):return l[0]=="恩斯特" and "阿姆斯特丹" in l[2])==early)
	assert(g.east.ready(g) and g.east.finish(g,pick))
	g=checkpoint(g)
	if not early:
		g.location=str(Game.TOWN_IDS.find_key(33))
		var visit:=Visits.entry(g)
		assert(visit.id=="ernst" and "里斯本" in visit.lines[0][2])
		assert(not Visits.complete(g,"ernst",pick).is_empty())
		g=checkpoint(g)
	assert(Visits.entry(g).is_empty())
	assert(g.east.meetings["visit/ernst"]==pick)
	if id=="ming":
		g.location="port_29"
		assert(g.east.step==9 and not g.east.armada and g.east.ready(g) and g.east.finish(g,0))
		g=checkpoint(g)
		assert(g.east.armada and g.east.step==10)
		g.east.step=10
		assert(g.east.choices.length()==10)
		var c:=Conflict.new()
		c.setup(g,"ming_rescue")
		root.add_child(c)
		for retry in 2:
			c._start()
			var b:Conflict.Encounter=c._model
			assert(b.config.limit==(24 if pick==0 else 22))
			assert(b.config.transports[2][4]==(2 if pick==0 else 3))
			assert(b._player_escorts[-1].movement==b.config.transports[2][4])
			for n in 100:
				if not b._result.is_empty():break
				assert(b.act(_play(b,"ming_rescue")))
			assert(b._result=="win" and b.cleared==3)
		c.free()
		assert(Conflict.SCENES.ming_rescue.limit==22 and Conflict.SCENES.ming_rescue.transports[2][4]==2)
	else:
		assert(g.east.step==12)
		g.location="port_44_room"
		g.seville_slot=6
		assert(g.east.finish(g,0))
		g=checkpoint(g)
		assert(g.east.current(g).port==50 and g.east.encounter(g)=="urano_vargas")
		g.location="port_50"
		g.seville_slot=-1
		var trade:=int(g.economy.trade_fame)
		var adventure:=int(g.adventure_fame)
		assert(g.east.finish(g,0))
		assert(g.east.step==13 and g.east.first_choice==-1)
		g=checkpoint(g)
		assert(int(g.adventure_fame)==adventure+(85 if pick==0 else 0))
		assert(int(g.economy.trade_fame)==trade+(85 if pick==1 else 0))
		assert("白羽船约" in str(g.east.memories(g)))
	print("RETURN_CHART ",id," earlier=",early," pick=",pick)

func _run()->void:
	for id in ["ming","urano"]:
		for pick in 2:
			for early in [true,false]:
				survey(id,pick,early)
	print("ERNST_ATLAS_OK")
	quit()
