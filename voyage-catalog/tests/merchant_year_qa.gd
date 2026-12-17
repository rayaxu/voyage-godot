extends "res://tests/regional_markets_qa.gd"

# On-shore comparison only. All ports use the same loaded fixture and pilot.
# The first trip quotes refer to the standard 141-crate office capacity.
const BASE:=10000
const HOLD:=141
const SEED:=184197

func reset_game(data:Dictionary)->Game:
	var g:=Game.new()
	assert(g.restore(data.duplicate(true)),"could not reopen common snapshot")
	return g

func anchor(g:Game,p:int)->void:
	g._active_visit={}
	g._departed=true
	g.seville_slot=6
	g.location=str(Game.TOWN_IDS.find_key(p))+"_room"
	g.seville_tick=18
	assert(g.current_port_id()==p)

func quote(g:Game,a:int,b:int,team:Dictionary)->Dictionary:
	var office=g.trade_convoys
	var outward:Dictionary=office._schedule(g,team,a,b,false,HOLD,BASE)
	if outward.plan.is_empty():return {}
	var available:=BASE+int(outward.plan.profit)
	var back:Dictionary=office._schedule(g,team,b,a,true,HOLD,available)
	if back.plan.is_empty():return {}
	var profit:int=outward.plan.profit+back.plan.profit
	var days:int=outward.days+back.days+2
	return {"from":a,"to":b,"net":profit,"cycle":days,"daily":roundi(float(profit)/days),
		"out":g.MARKET_DATA.data.names[outward.plan.good],"return":g.MARKET_DATA.data.names[back.plan.good],
		"out_qty":outward.plan.units,"back_qty":back.plan.units}

var targets:={}

func first_trip(g:Game,a:int)->bool:
	var board=g.merchant_board
	var source:=board.region(a)
	var team:=g.trade_convoys._work_fleet(g,"old-hauler",g.recruit_roster.officers()[0].id,"old-guard")
	assert(g.trade_convoys.freight_limit(team.ship,team.hold)==HOLD)
	var best:={}
	var daily:={}
	var local:={}
	var count:=0
	for dest in board.region_of:
		if a==16 and dest!=2:continue
		if a in [94,98,86] and dest!=99:continue
		if board.region(dest)!=source and not (source in [12,13] and board.region(dest) in [12,13]):continue
		if a==dest:continue
		var offer:=quote(g,a,dest,team)
		if offer.is_empty():continue
		count+=1
		if offer.daily>daily.get("daily",0):daily=offer
		if offer.net>best.get("net",0):best=offer
		if board.region(dest)==source and offer.daily>local.get("daily",0):local=offer
	if not daily.is_empty():targets[a]=int(daily.to)
	print("FIRST_TRIP ",JSON.stringify({"id":a,"port":board.Map.data[a].name,"both":count,"best":best,"daily":daily,"local":local}))
	return count>0

func run_year(data:Dictionary,p:int,mode:String,seed:int,canal:bool=false)->bool:
	var g:=reset_game(data)
	g.market_rates.rng_state=seed
	anchor(g,p)
	if mode=="wide":
		if canal:g.canal_projects.deadlines={"suez":120,"panama":90}
		g._advance_bank_calendar(120)
	var m=g.trade_convoys
	var who:String=g.recruit_roster.officers()[0].id
	var start_cash:=g.balance
	if mode!="fixed":
		var rates:=g.market_rates.save_state().duplicate(true)
		var preview:=m.office_preview(g,"old-hauler",who,BASE,"old-guard",mode=="wide")
		assert(preview==m.office_preview(g,"old-hauler",who,BASE,"old-guard",mode=="wide"))
		assert(rates==g.market_rates.save_state() and g.balance==start_cash and not m.active())
		if not preview.is_empty() and not preview.plan.get("carriage",false):
			assert(preview.home_days>0)
			assert((preview.home_estimate>0)==(preview.home_good>=0))
	if mode=="fixed":
		assert(m.dispatch(g,"old-hauler",who,targets[p],BASE,"old-guard").is_empty())
	else:assert(m.station(g,"old-hauler",who,BASE,"old-guard",mode=="wide").is_empty())
	var losses:=0
	var greatest:=0
	var last:=""
	var visits:={}
	var passages:=0
	var days:=0
	var last_net:=0
	var returns_home:=0
	var per_port:={}
	var idle:=0
	var inward:=0
	var outward:=0
	var first_cargo:=""
	for d in 360:
		g._advance_bank_calendar(1)
		days+=1
		var f:Dictionary=g.trade_convoys._find("old-hauler")
		assert(f.net==int(f.net) and f.cash>=0 and f.payout>=0)
		if f.state=="docked" and f.port==p:
			if f.voyages==returns_home:
				idle+=1
			else:
				var key:String=g.merchant_board.Map.data[f.target].name
				per_port[key]=int(per_port.get(key,0))+int(f.net)-last_net
				last_net=int(f.net)
				returns_home+=1
		if f.elapsed==0 and f.state=="sailing":
			var manifest:Dictionary=m.Office.cargo(f)
			if f.to==f.home:
				inward+=int(not manifest.is_empty())
			else:
				outward+=1
				if first_cargo.is_empty() and not manifest.is_empty():first_cargo=g.MARKET_DATA.data.names[int(manifest.keys()[0])]
			if f.has("passage"):passages+=1
			if f.to!=f.home:
				var place:String=g.merchant_board.Map.data[f.to].name
				visits[place]=int(visits.get(place,0))+1
		if f.get("last_loss","")!=last:
			last=f.last_loss
			losses+=1
		var extras:int=f.get("branch",{}).get("extra",[]).size()
		greatest=maxi(greatest,extras)
		if days in [89,90,181,270,359]:
			var h:=reset_game(JSON.parse_string(JSON.stringify(g.to_save())))
			var restored:Dictionary=h.trade_convoys._find("old-hauler")
			assert(restored.duration==f.duration and restored.elapsed==f.elapsed and restored.payout==f.payout)
			g=h
	var fleet:Dictionary=g.trade_convoys._find("old-hauler")
	var snapshot:={"home":p,"port":g.merchant_board.Map.data[p].name,"mode":mode,"seed":seed,"canal":canal,
		"payout":fleet.payout,"net":fleet.net,"lost":losses,"voyages":fleet.voyages,"visits":visits,"gates":passages,
		"idle":idle,"outward":outward,"returns":inward,"by_port":per_port,"first_cargo":first_cargo,
		"grew":greatest,"spent":fleet.get("branch",{}).get("spent",0)}
	assert(returns_home==fleet.voyages)
	assert(outward in [returns_home,returns_home+1] and inward<=outward)
	assert(g.trade_convoys.recall(g,"old-hauler").is_empty())
	for d in 600:
		if fleet.state=="recalled":break
		g._advance_bank_calendar(1)
		days+=1
	assert(fleet.state=="recalled" and fleet.port==p)
	var total:=int(fleet.payout)+int(fleet.cash)-BASE
	assert(total+int(fleet.get("branch",{}).get("spent",0))==fleet.net,"profit not accounted for")
	var before_recovery:=g.balance
	assert(g.trade_convoys.recover(g,"old-hauler").is_empty())
	assert(g.balance-before_recovery==total+BASE)
	snapshot["cash_after_wages"]=g.balance-start_cash
	snapshot["other_cash_flow"]=before_recovery-(start_cash-BASE)
	assert(g.fleet_prizes.size()==2+greatest)
	assert(g.trade_convoys.snapshot().is_empty())
	reset_game(JSON.parse_string(JSON.stringify(g.to_save())))
	snapshot["recovered"]=total
	snapshot["days"]=days
	print("YEAR ",JSON.stringify(snapshot))
	return true

func run():
	var g:=Game.new()
	g.market_rates.rng_state=SEED
	# Identical ships and crew as the regional benchmark. Choose a captain
	# with ordinary access to both original Japanese and Chinese markets.
	g.start_east("ming")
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
	g.balance=150000
	anchor(g,16)
	var data:Dictionary=JSON.parse_string(JSON.stringify(g.to_save()))
	var fresh:=reset_game(data)
	if fresh==null:
		quit(1)
		return
	var ids:=[16,98,94,86]+range(130,146)
	var failed:=0
	for p in ids:
		if not first_trip(fresh,p):
			print("EMPTY ",p)
			failed+=1
	for seed_number in [SEED,67567,81097]:
		for p in ids:
			for mode in ["fixed","local"]:
				if mode=="fixed" and not targets.has(p):continue
				if not run_year(data,p,mode,seed_number):failed+=1
	for p in [18,75,46,47]:
		for canal in [false,true]:
			if not run_year(data,p,"wide",SEED,canal):failed+=1
	print("OFFICE_YEAR failures=",failed)
	quit(failed)
