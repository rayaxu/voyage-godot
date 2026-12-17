extends "res://tests/east_atlas_qa.gd"

func launch(step:int,pick:int)->Game:
	var g:=Game.new()
	g.start_east("urano")
	g.generate_new_treasure_layout(254)
	g.east.step=step
	g.east.choices="0".repeat(step)
	if pick!=-1:
		g._departed=true
		g.location="regional_pier"
		g.regional_id=131
		assert(Visits.entry(g).id=="petition")
		assert(not Visits.complete(g,"petition",pick).is_empty())
		g=checkpoint(g)
		assert(g.act("enter_harbor_town"))
	assert(g.act("door_3"))
	assert(g.act("sail") and g.act("confirm_sail"))
	assert(g.is_at_sea())
	return g

func _run()->void:
	var cases:=0
	for data in [[4,-1,0,0],[5,-1,6,4],[10,-1,6,4],[11,-1,6,4],[12,-1,2,2],[12,0,0,2],[12,1,2,0]]:
		for id in [98,99,131,130]:
			var extra:int=data[2] if id==98 else (data[3] if id==131 else 0)
			for foreign in [false,true]:
				var g:=launch(data[0],data[1])
				var start:=18 if foreign else 44
				g.seville_tick=start
				var day:int=g._bank_elapsed_days
				var wealth:int=g.balance
				var clock_at:=day*48+start+1+extra
				for n in 3:
					assert(g.east.inspection_ticks("urano",id)==extra)
					for cap in ["joao","ming","ali","ernst","catalina","otto","pietro"]:
						assert(g.east.inspection_ticks(cap,id)==0)
						assert(g.east.inspection_hint(cap,id).is_empty() and g.east.writ_log(cap).is_empty())
				assert(g.dock_foreign(str(Game.TOWN_IDS.find_key(id))) if foreign else g.dock_regional(id))
				assert(clock_at==g._bank_elapsed_days*48+g.seville_tick,"writ "+str(data)+" port "+str(id)+" tick "+str(g.seville_tick))
				assert(g.balance==wealth)
				assert(not g.dock_regional(id))
				g=checkpoint(g)
				assert(clock_at==g._bank_elapsed_days*48+g.seville_tick)
				assert(g.east.writ_log("urano").is_empty()==(data[0]<5))
				cases+=1
	print("WRIT_OK ",cases)
	quit()
