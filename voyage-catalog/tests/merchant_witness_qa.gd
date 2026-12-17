extends "res://tests/merchant_permit_qa.gd"
const Events=preload("res://merchant_voyage_events.gd")
const Witness=Events.Rare.Witness
const Realm=Game.MerchantRealm

func history(g)->Dictionary:
	return g.merchant_board.state.world.voyage

func trigger(g,port:int,event:String)->void:
	var book:=history(g)
	for d in range(int(book.sailing_days)+30,int(book.sailing_days)+401):
		if Events._draw(g,"rare/"+event,d,100)<24:
			book.sailing_days=d-3
			break
	g._active_visit={}
	g.location="sea"
	g._departed=true
	g._departure_day=g._sea_days
	g._sea_days+=3
	g.seville_slot=-1
	assert(g.dock_foreign(str(Game.TOWN_IDS.find_key(port))))
	assert(book.pending.get("id")==event,str(book.pending))

func visit(g,port:int,slot:int)->void:
	g._active_visit={}
	g.location=str(Game.TOWN_IDS.find_key(port))+"_room" if port else {2:"yard",6:"guild"}[slot]
	g.seville_slot=slot if port else -1
	g.seville_tick=20

func release_case()->void:
	for war in [false,true]:
		var g=voyage(war)
		var target=find_target(g,"es")
		var company:String=target.id.trim_prefix("merchant/")
		var who:String=g.merchant_board.state.fleets[company].captain
		assert(g.contact_fleet(target.id,target.position))
		g=resume(g)
		force_win(g)
		if not war:
			assert(not history(g).has("witness"))
			continue
		assert(history(g).witness.captain==who and g.last_receipt.contains(g.merchant_board.registry[who].name))
		assert(not Witness.eligible(g,"E21",history(g)))
		g=resume(g)
		assert(g.dock_lisbon())
		g.balance=200000
		visit(g,0,6)
		assert(g.receive_prize({"id":"rescue-ship","type":"caravela_latina","name":"望星号","cell":[1,1],
			"hull":22,"hull_max":24,"crew":5,"crew_max":40,"guns":2,"ammo":3,"movement":3,
			"cargo":{},"water_tenths":100,"food_tenths":100}))
		g._set_escort_crew(g.fleet_prizes.back(),5)
		var officer:String=g.recruit_roster._catalog.keys()[0]
		g.recruit_roster.hire(g.recruit_roster._details(officer))
		g.crew_morale["rescue-ship"]=62
		var destination:=-1
		for route in g.trade_convoys.routes(g):
			if not g.trade_convoys.preview(g,"rescue-ship",route.port,5000,officer).is_empty():
				destination=route.port
				break
		assert(destination>=0)
		assert(g.trade_convoys.dispatch(g,"rescue-ship",officer,destination,5000).is_empty())
		var f:Dictionary=g.trade_convoys._find("rescue-ship")
		for n in 50:
			if not f.hazard.is_empty():
				f.hazard.roll=0
				break
			g._advance_bank_calendar(1)
		g._advance_bank_calendar(45)
		assert(not f.last_loss.is_empty())
		assert(not Witness.eligible(g,"E21",history(g)))
		g._advance_bank_calendar(46)
		assert(Witness.eligible(g,"E21",history(g)))
		trigger(g,27,"E21")
		g=resume(g)
		var note:=Events.Rare.lead_text(g,"E21",history(g).pending.lead)
		assert(note.contains("望星号") and note.contains(g.merchant_board.registry[who].name))
		for branch in 2:
			var h=resume(g)
			assert(not Events.choose(h,"E21",branch,false).is_empty())
			h._advance_bank_calendar(30)
			h=resume(h)
			var original:Dictionary=h.trade_convoys._find("rescue-ship")
			var before:=int(original.cash if branch==0 else original.morale)
			assert(not Events.choose(h,"E21",0,true).is_empty())
			if branch==0:assert(original.cash==before+220)
			else:assert(original.morale==mini(100,before+12))
			assert(Events.choose(h,"E21",0,true).is_empty())
			resume(h)
		print("WITNESS_OK ",note)

func sponsor_case()->void:
	var g=voyage(false)
	assert(g.dock_lisbon())
	g._advance_bank_calendar(82)
	g.economy.trade_fame=390
	g.balance=250000
	visit(g,0,2)
	assert(not g.merchant_realm.action(g,"charter").is_empty())
	visit(g,1,2)
	g.shipyard_menu_snapshot()
	g.merchant_realm.depart(1)
	g.location="sea"
	g._departure_day=g._sea_days
	g._sea_days+=4
	assert(g.dock_lisbon())
	visit(g,0,2)
	var model:String=Realm.Yard.campaign_models(1,int(g.economy.port_state(1).industry))[0]
	assert(not g.merchant_realm.action(g,"order",model,1).is_empty())
	visit(g,0,6)
	assert(not g.merchant_realm.action(g,"aid","atlantic").is_empty())
	trigger(g,44,"E04")
	assert(not Witness.eligible(g,"E22",history(g)))
	var other=resume(g)
	assert(not Events.choose(other,"E04",1,false).is_empty())
	assert(not Witness.eligible(other,"E22",history(other)))
	assert(not Events.choose(g,"E04",0,false).is_empty())
	g._advance_bank_calendar(31)
	assert(not Events.choose(g,"E04",0,true).is_empty())
	assert(Witness.eligible(g,"E22",history(g)))
	visit(g,0,6)
	assert(not g.merchant_realm.action(g,"withdraw").is_empty())
	trigger(g,44,"E22")
	for branch in 2:
		var h=resume(g)
		assert(not Events.choose(h,"E22",branch,false).is_empty())
		h._advance_bank_calendar(30)
		h=resume(h)
		var charity=resume(h)
		assert(not Events.choose(charity,"E22",1,true).is_empty() and not history(charity).has("bond"))
		assert(not Events.choose(h,"E22",0,true).is_empty())
		assert(not Witness.bond_text(h).is_empty())
		h._advance_bank_calendar(60)
		visit(h,0,2)
		assert(not h.merchant_realm.action(h,"collect").is_empty())
		assert(not h.merchant_realm.action(h,"order",model,1).is_empty())
		var duration:=int(h.merchant_realm.state.order.days_left)
		visit(h,0,6)
		assert(not h.merchant_realm.action(h,"war","atlantic").is_empty())
		assert(h.realm_port_blocked(44))
		h._advance_bank_calendar(15)
		assert(h.realm_port_blocked(1) and history(h).bond.days==(7 if branch==0 else 5))
		assert(int(h.merchant_realm.state.order.days_left)==duration)
		h=resume(h)
		var remaining:=int(h.merchant_realm.state.contract.deadline)-int(h._bank_elapsed_days)
		var batched=resume(h)
		batched._advance_bank_calendar(remaining+2)
		h._advance_bank_calendar(remaining)
		assert(not h.realm_port_blocked(1))
		h._advance_bank_calendar(2)
		assert(not history(h).has("bond"))
		assert(int(h.merchant_realm.state.order.days_left)==maxi(0,duration-2-(7 if branch==0 else 5)))
		assert(h.merchant_realm.state.order.days_left==batched.merchant_realm.state.order.days_left)
		resume(h)
		print("GUARANTEE_OK ",duration," -> ",h.merchant_realm.state.order.days_left)

func run():
	release_case()
	sponsor_case()
	print("MERCHANT_WITNESS_OK")
	quit()
