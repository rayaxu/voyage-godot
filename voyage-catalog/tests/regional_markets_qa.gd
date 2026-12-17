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
	var m=g.trade_convoys
	var who=g.recruit_roster.officers()[0].id
	var prices=g.market_rates
	var native=Game.new()
	var old=Game.MarketRates.new()
	for good in Game.Raids.Registry.EXTRA.data.goods:
		var p=int(good.origin)
		assert(prices.price(p,good.id,true,1000,false)>0)
		if p<100:assert(native.market_rates.price(p,good.id,true,1000,false)==0)
	assert(old.price(59,31,true,300,false)==0 and prices.price(59,31,true,300,false)>0)
	for entry in [[59,60,31],[66,69,31],[64,65,28],[67,70,38],[51,49,112],[49,51,86]]:
		var good:int=entry[2]
		if entry[0]==51:good=g.MARKET_DATA.data.names.find("中美洲可可豆")
		if entry[0]==49:good=g.MARKET_DATA.data.names.find("胭脂虫红")
		var buy=prices.price(entry[0],good,true,g.economy.port_state(entry[0]).commerce,false)
		var sell=prices.price(entry[1],good,false,g.economy.port_state(entry[1]).commerce,false)
		print("OUTLET ",entry[0]," to ",entry[1]," ",g.MARKET_DATA.data.names[good]," ",buy," to ",sell)
		assert(buy>0 and sell>buy)
	var result=[]
	var total=0
	var best_count=0
	for region in Manager.COMPANIES.data.regions:
		var missing:=[]
		var pairs:=0
		var best:={}
		for port in region.ports:
			var home=int(port.id)
			var ok=false
			for dest in region.ports:
				var market=int(dest.id)
				if home==market:continue
				var team=m._work_fleet(g,"old-hauler",who,"old-guard")
				var out=m._schedule(g,team,home,market,false,141,10000)
				if out.plan.is_empty():continue
				ok=true
				var back=m._schedule(g,team,market,home,true,141,10000)
				if back.plan.is_empty():continue
				pairs+=1
				var sum=out.plan.profit+back.plan.profit
				if sum>best.get("net",0):
					best={"net":sum,"route":port.name+" → "+dest.name,"out":g.MARKET_DATA.data.names[out.plan.good],"back":g.MARKET_DATA.data.names[back.plan.good],"days":out.days+back.days}
			if ok:total+=1
			else:missing.append(home)
		if pairs>0:best_count+=1
		print("AREA ",region.name," ",pairs," ",missing," ",JSON.stringify(best))
		result.append({"region":region.name,"pairs":pairs,"missing":missing,"best":best})
	print("MARKET_COVERAGE ",total,"/116, two way areas ",best_count)
	assert(best_count==14 and total==116)
	var board=g.merchant_board
	var buyer=Game.new()
	var game=g
	game._active_visit={}
	game._departed=true
	game.seville_slot=0
	game.location=str(Game.TOWN_IDS.find_key(52))+"_room"
	var ware:Dictionary=Game.Raids.Registry.EXTRA.data.goods.filter(func(x):return x.origin==52)[0]
	assert(game.trade(ware.id,true,2),"buy redwood")
	assert(buyer.restore(JSON.parse_string(JSON.stringify(game.to_save()))))
	assert(buyer.merchant_stock(ware.id)==2)
	buyer._active_visit={}
	buyer.location=str(Game.TOWN_IDS.find_key(53))+"_room"
	assert(buyer.trade(ware.id,false,2))
	assert(buyer.merchant_stock(ware.id)==0)
	print("NEW_GOOD_OK ",ware.name)
	quit()
