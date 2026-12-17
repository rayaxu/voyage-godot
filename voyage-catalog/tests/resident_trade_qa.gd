extends SceneTree
const Game=preload("res://joao_opening.gd")
const Manager=preload("res://trade_convoys.gd")
const Risk=preload("res://convoy_risk.gd")

func _initialize():
	run.call_deferred()

func make_game():
	var g:=Game.new()
	g.location="square"
	g.seville_tick=18
	g._forced_entry_cost_ticks=1
	g._commissioned=true
	g._ship=true
	g._enrico=true
	g._tavern_gift=true
	g._visited_mother=true
	g._sailors=20
	g._water_tenths=100
	g._food_tenths=100
	g.balance=150000
	assert(g.act("guild"))
	assert(g.company_action("register"))
	g.discoveries.japan_unlocked=true
	g.discoveries.changan_locked=false
	for id in ["old-hauler","old-guard"]:
		var escort: bool=id=="old-guard"
		assert(g.receive_prize({"id":id,"type":"md_ship_10" if escort else "carrack","name":"海鸥" if escort else "远星",
			"cell":[1,1],"hull":47 if escort else 40,"hull_max":80 if escort else 50,"crew":30,"crew_max":130,
			"guns":32 if escort else 4,"ammo":32 if escort else 4,"movement":3,"cargo":{},"water_tenths":30,"food_tenths":30}))
		g._set_escort_crew(g.fleet_prizes[-1],50 if escort else 30)
		g.crew_morale[id]=72 if escort else 91
	g._yard_fittings["old-hauler"]={"layout":{"crew":100,"gunports":30,"hold":235}}
	var id: String=g.recruit_roster._catalog.keys()[0]
	g.recruit_roster.hire(g.recruit_roster._details(id))
	return g

func run():
	var g=make_game()
	g.market_rates.rng_state=184197
	var m=g.trade_convoys
	var who=g.recruit_roster.officers()[0].id
	# Every region has at least one viable local home base without cross-basin voyages.
	var ready:=0
	for region in Manager.COMPANIES.data.regions:
		for port in region.ports:
			var home=int(port.id)
			if not Manager._tradable(g,home):continue
			var team=m._work_fleet(g,"old-hauler",who,"old-guard")
			team.merge({"home":home,"cash":10000,"voyages":0,"branch":Manager.Office.create(region.id,false)})
			var quote=Manager.Office.select_port(m,g,team)
			if not quote.is_empty():
				assert(g.merchant_board.region(quote.port)==region.id)
				print("VIABLE ",region.name," ",home," ",quote.port)
				ready+=1
				break
	print("REGIONS ",ready,"/14")
	assert(ready==14)
	var courier=make_game()
	courier._active_visit.clear()
	courier.location=str(Game.TOWN_IDS.find_key(7))+"_room"
	courier.seville_slot=6
	courier._departed=true
	# Force unprofitable prices to exercise the fallback independently of tuning.
	for city in [7,8,9,10,11,13,14]:
		for k in 10:courier.market_rates._indices[city*10+k]=0 if city!=7 else 100
	var cm=courier.trade_convoys
	assert(cm.station(courier,"old-hauler",who,10000).is_empty())
	courier._advance_bank_calendar(1)
	var leg=cm.snapshot()[0]
	assert(leg.branch.contract and leg.cost==60)
	var copy=Game.new()
	var waybill=JSON.parse_string(JSON.stringify(courier.to_save()))
	waybill.trade_convoys.fleets[0].hazard.roll=0
	assert(copy.restore(waybill))
	copy._advance_bank_calendar(leg.duration)
	var docked=copy.trade_convoys.snapshot()[0]
	assert(not docked.branch.contract and docked.cash<leg.cash+300 and docked.cash>leg.cash)
	print("FREIGHT_OK ",docked.last_loss," ",docked.event)
	var old=make_game()
	var legacy=old.trade_convoys
	assert(legacy.dispatch(old,"old-hauler",who,1,1000).is_empty())
	old._advance_bank_calendar(1)
	assert(legacy.convert(old,"old-hauler").is_empty())
	assert(Game.new().restore(JSON.parse_string(JSON.stringify(old.to_save()))))
	assert(m.station(g,"old-hauler",who,10000,"old-guard").is_empty())
	for i in 12:
		g._advance_bank_calendar(30)
		var fleet=g.trade_convoys.snapshot()[0]
		print("MONTH ",i+1," trade ",fleet.voyages," gains ",fleet.net," expanded ",fleet.branch.extra.size()," share ",fleet.branch.score," calls ",fleet.branch.ports.size()," ",fleet.event)
		assert(g.merchant_board.region(fleet.target)==0)
		var saved=JSON.parse_string(JSON.stringify(g.to_save()))
		var other:=Game.new()
		assert(other.restore(saved),"monthly save "+str(i))
		g=other
	var f=g.trade_convoys.snapshot()[0]
	assert(f.branch.ports.size()>=2 and f.branch.extra.size()>0 and f.payout>0)
	assert(f.branch.score>0 and f.branch.score<=13)
	assert(g.trade_convoys.claim(g,"old-hauler").is_empty())
	assert(g.trade_convoys.active() and g.fleet_prizes.is_empty())
	assert(g.trade_convoys.recall(g,"old-hauler").is_empty())
	g._advance_bank_calendar(90)
	assert(g.trade_convoys.recover(g,"old-hauler").is_empty())
	assert(g.fleet_prizes.size()==2+f.branch.extra.size() and g.fleet_prizes[0].id=="old-hauler")
	assert(Game.new().restore(JSON.parse_string(JSON.stringify(g.to_save()))))
	print("RESIDENT_OK ",g.fleet_prizes.size()," ships, spent ",f.branch.spent," payout ",f.payout)
	quit()
