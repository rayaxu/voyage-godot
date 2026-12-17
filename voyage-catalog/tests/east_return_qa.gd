extends "res://tests/east_atlas_qa.gd"
## Chapter fixtures. The independent continuous QA sails both legs from Lisbon.

func _run()->void:
	for opt in 2:
		var g:=setup_leg("urano",9)
		assert(g.east.ready(g) and g.east.encounter(g)=="")
		assert(not g.east.finish(g,2))
		assert(g.east.finish(g,opt))
		g=checkpoint(g)
		assert(g.east.step==10 and g.east.choices[9]==str(opt))
		assert(not g.east.ready(g) and not g.east.finish(g,0))
		g.location="port_86_room"
		g.seville_slot=2
		assert(g.east.ready(g))
		assert(g.east.turnabout.partner==opt and g.east.encounter(g)=="urano10")
		var before:=str(g.east.approach(g).lines)
		assert(g.east.turnabout.second() in before and "信风号" in before and "白鹭号" not in before)
		assert("金币" in before and "船上有他们的父亲！" in before)
		assert("手抖" in str(g.east.scene_data(g).lines))
		_verify_battle(g,opt)
		assert("海外另有悬赏" in g.east.writ_log("urano"))
		assert(g.east.finish(g,0))
		g=checkpoint(g)
		assert(g.east.step==11 and not g.east.ready(g))
		assert("申请重审" not in g.east.writ_log("urano"))
		g.location="street"
		g.seville_slot=-1
		var departure:=g.east.scene_data(g)
		assert("牙买加" in str(departure.lines) and "哈瓦那" in str(departure.lines))
		assert(g.east.finish(g,1-opt))
		g=checkpoint(g)
		assert(g.east.step==12 and g.east.choices[11]==str(1-opt) and g.east.turnabout.partner==opt)
		var terms:=g.east.writ_log("urano")
		var entry:=g.east.turnabout.log_line(g.east.step)
		assert(entry in terms and entry in str(g.east.memories(g)) and entry not in str(g.east.memories(g,false)))
		assert("海外另有悬赏" not in terms and "赏格已废" in terms and "申请重审" in terms)
		g.east.meetings["visit/petition"]=opt
		assert("申请重审" not in g.east.writ_log("urano"))
		var broken:=g.east.save_state()
		broken.turnabout={"leg":4}
		assert(not Game.East.new().restore("urano",broken))
	for raw in [-2,1,2,0.5,7,{},true]:
		var save:=setup_leg("urano",12).east.save_state()
		save.first_choice=raw
		assert(not Game.East.new().restore("urano",save))
	for id in ["ming","urano"]:
		var save:=setup_leg(id,10).east.save_state()
		save.first_choice=0
		assert(not Game.East.new().restore(id,save))
	print("RETURN_OK two partners, 30 ships in three groups, ten active, valid and invalid saves")
	quit()

func _verify_battle(g:Game,opt:int)->void:
	var before:=g.to_save()
	for extras in [0,2]:
		var c:=Conflict.new()
		c.setup(g,"urano10")
		var scene:=c._plan()
		var profile:=c._profile(scene)
		for i in extras:
			profile.player_escorts.push_front({"id":"additional"+str(i),"name":"航船"+str(i),"type":"caravel","crew":36,"hull":50,"cell":[13-i,14+i]})
		var b:=Conflict.Encounter.new("urano10",scene,profile)
		var own:=b._fleet(true)
		var enemy:=b._fleet(false)
		assert(enemy.size()==10 and own.size()==3+extras)
		assert(enemy[0].hull==36 and enemy[0].hull_max==72)
		var used:=[]
		for boat in own+enemy:
			assert(boat.cell not in used)
			used.append(boat.cell)
		for i in 10:assert(enemy[i].type=="md_ship_"+str(22 if i<2 else 23 if i<6 else 24))
		assert(own[-2].name=="信风号" and own[-1].name==["燕子号","圣玛尔塔号"][opt])
		assert(own[-1].movement==[3,2][opt] and own[-1].hull==[62,97][opt])
		var ids:=b.actions().map(func(row):return row.id)
		for i in [extras+1,extras+2]:assert("ship_"+str(i) in ids)
		c.free()
	assert(g.to_save()==before)
