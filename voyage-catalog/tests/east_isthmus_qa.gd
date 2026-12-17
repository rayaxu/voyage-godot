extends "res://tests/east_atlas_qa.gd"

func harbor(step:int,regional:=false)->Game:
	var g:=setup_leg("urano",step)
	g.location="port_47"
	if regional:
		g.regional_id=47
		g.location="regional_pier"
	else:assert(g.act("door_3"))
	return g

func refuse(g:Game)->void:
	var old:=g.to_save()
	assert(not g.isthmus.cross(g,g.isthmus.hired()))
	assert(old==g.to_save())

func _run()->void:
	var early:=harbor(11)
	assert(not early.isthmus.offered(early))
	refuse(early)
	var broke:=harbor(12)
	broke.balance=599
	refuse(broke)
	for regional in [false,true]:
		var g:=harbor(12,regional)
		assert(g.isthmus.offered(g))
		g.cargo={"2":5}
		g._yard_fittings.flagship.name="片羽丸改"
		g.sailing_weather.rudder_wear=1
		g.sailing_weather.propulsion_wear=2
		g.sailing_weather.hull_wear=1
		g.crew_morale.flagship=66
		g._append_yard_vessel("spare","caravela_latina",{"name":"早潮","hull":27,"crew":30,"guns":10,"movement":3,"hold":80})
		g._set_escort_crew(g.fleet_prizes[0],8)
		g.fleet_prizes[0].cargo={"1":4}
		g=checkpoint(g)
		var original:=g.isthmus._pack(g)
		var days:=g._bank_elapsed_days
		var wallet:=g.balance
		var sailed:=g._sea_days
		assert(g.isthmus.cross(g,false))
		assert(not g.isthmus.cross(g,false))
		assert(g.current_port_id()==46 and g._bank_elapsed_days==days+4 and g.balance==wallet-600)
		assert(g.discoveries.port_seen(46) and g._sea_days==sailed and g.ship_name=="白鹭号" and g.fleet_prizes.is_empty())
		assert(g.crew_officer("flagship","accountant")=="asumi" and g.merchant_stock(2)==0)
		assert(g._available_vessel_id("spare")!="spare" and g._held_hulls().has("caravela_latina"))
		assert("货 9 箱" in g.isthmus.note(g))
		g=checkpoint(g)
		for key in ["cargo","water_tenths","sailors","fleet_prizes","hull_wear","unknown"]:
			var broken:=g.to_save()
			broken.isthmus[key]=-1
			assert(not Game.new().restore(broken),key)
		assert(g.act("door_3"))
		g.cargo={"2":1}
		refuse(g)
		g.cargo.clear()
		g._append_yard_vessel("spare","caravela_latina",{"name":"晚潮","hull":27,"crew":30,"guns":10,"movement":3,"hold":80})
		assert(not g._can_promote_escort(0))
		refuse(g)
		var dup:=g.to_save()
		dup.isthmus.fleet_prizes[0].id=dup.fleet_prizes[0].id
		assert(not Game.new().restore(dup))
		assert(g.moor_ship(0))
		g=checkpoint(g)
		g.balance=0
		assert(g.isthmus.cross(g,true))
		assert(g.current_port_id()==47 and g._bank_elapsed_days==days+8 and g.balance==0)
		assert(not g.isthmus.hired() and not g.isthmus.cross(g,true))
		g=checkpoint(g)
		assert(g.isthmus._pack(g)==original)
		assert(g.moored_ships_at(46).size()==1 and g.moored_ships_at(46)[0].name=="晚潮")
		assert(g.crew_officer("flagship","accountant")=="asumi" and g.merchant_stock(2)==5)
	print("EAST_ISTHMUS_OK")
	quit()
