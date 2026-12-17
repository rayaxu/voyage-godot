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
	var total=0
	var missed=[]
	var far=0
	for a in Manager.basins:
		for b in Manager.basins:
			assert(Manager.allowed(a,b)==Manager.allowed(b,a))
			if not Manager.allowed(a,b):continue
			total+=1
			if m._duration(a,b)<=0:missed.append([a,b])
			if m._duration(a,b)+m._duration(b,a)>36:far+=1
	print("NETWORK ",total," eligible, ",far," old limit exceeded, missing ",missed.size()," ",missed.slice(0,6))
	assert(missed.is_empty())
	assert(Manager.allowed(0,44) and Manager.allowed(140,86) and Manager.allowed(140,92))
	assert(not Manager.allowed(0,140) and not Manager.allowed(0,92))
	assert(not m.dispatch(g,"old-hauler",who,140,4000).is_empty())
	assert(not m.dispatch(g,"old-hauler",who,1,4000,"old-hauler").is_empty())
	var normal=Risk.exposure(g,g.fleet_prizes[0],who,0,1,5)
	assert(not g.merchant_realm.action(g,"war","atlantic").is_empty())
	var wartime=Risk.exposure(g,g.fleet_prizes[0],who,0,1,5)
	assert(wartime.chance>normal.chance,"war exposure")
	print("WAR_RISK ",normal," / ",wartime)
	g.merchant_realm.action(g,"withdraw")
	var range_list=m.routes(g)
	var target=-1
	for route in range_list:
		if route.days<=36:continue
		var plan=m.preview(g,"old-hauler",route.port,18000,who,"old-guard")
		if not plan.is_empty() and plan.units>24:
			target=route.port
			print("LONG_ROUTE ",route.name," ",plan)
			break
	assert(target>=0)
	var orig=g.fleet_prizes.duplicate(true)
	var orig_gear=g._yard_fittings.duplicate(true)
	assert(Manager.freight_limit(orig[0],225)==141)
	assert(Manager.freight_limit({"ammo":0},99)==59)
	assert(Manager.freight_limit({"ammo":80},20)==20)
	assert(m.dispatch(g,"old-hauler",who,target,18000,"old-guard").is_empty())
	assert(g.fleet_prizes.is_empty() and m.vessel_ids().size()==2)
	assert(g._available_vessel_id("old-guard")!="old-guard")
	g._advance_bank_calendar(1)
	var fleet=m.snapshot()[0]
	assert(fleet.ship.type=="carrack" and fleet.guard.ship.type=="md_ship_10")
	assert(fleet.ship.cargo.values()[0]<=141 and fleet.ship.cargo.values()[0]>24)
	var saved=JSON.parse_string(JSON.stringify(g.to_save()))
	# Legacy in-transit saves retain both their manifest and original ETA.
	var legacy=saved.duplicate(true)
	var row=legacy.trade_convoys.fleets[0]
	for key in ["guard","hazard","pace","last_loss"]:row.erase(key)
	row.target=1
	row.to=1
	row.duration=m._duration(0,1)
	row.ship.cargo={"16":12}
	row.cost=500
	var old=Game.new()
	assert(old.restore(legacy))
	assert(old.trade_convoys.snapshot()[0].duration==row.duration)
	old._advance_bank_calendar(row.duration)
	assert(old.trade_convoys.snapshot()[0].port==1)
	var excess=saved.duplicate(true)
	excess.trade_convoys.fleets[0].ship.cargo={"16":142}
	assert(not Game.new().restore(excess))
	print("LEGACY_ETA_AND_CAP_OK")
	var other=Game.new()
	assert(other.restore(saved),"merchant and guard save")
	var bad=saved.duplicate(true)
	bad.trade_convoys.fleets[0].guard.ship.id="old-hauler"
	assert(not Game.new().restore(bad))
	bad=saved.duplicate(true)
	bad.trade_convoys.fleets[0].hazard.chance=70
	assert(not Game.new().restore(bad))
	var inbound=other.trade_convoys
	assert(inbound.recall(other,"old-hauler").is_empty())
	other._advance_bank_calendar(300)
	assert(inbound.recover(other,"old-hauler").is_empty())
	assert(other.fleet_prizes==orig and other._yard_fittings==orig_gear)
	assert(other.crew_morale["old-guard"]==72 and other.crew_morale["old-hauler"]==91)
	assert(inbound.vessel_ids().is_empty())
	print("REAL_SHIPS_OK ",Manager.ship_label(other,orig[0])," / ",Manager.ship_label(other,orig[1]))
	var solo=fleet.duplicate(true)
	solo.erase("guard")
	print("PACE ",Manager.pace(g,solo,0)," / ",Manager.pace(g,solo,141)," / ",Manager.pace(g,fleet,141))
	var slow=fleet.duplicate(true)
	slow.guard.ship.crew=1
	slow.guard.ship.staff=1
	var fast_speed=Manager.pace(g,solo,141)
	var slow_speed=Manager.pace(g,slow,141)
	assert(slow_speed<fast_speed)
	print("SLOWEST_OK ", fast_speed, " vs ",slow_speed)
	var hits=[0,0]
	var losses=[0,0]
	var chance=[0,0]
	for i in 2:
		var trial=[solo,fleet][i]
		for day in 1000:
			g._bank_elapsed_days=day
			trial.ship.cargo={"16":100}
			Risk.prepare(g,trial)
			chance[i]=trial.hazard.chance
			Risk.resolve(g,trial)
			var n=100-trial.ship.cargo["16"]
			assert(n<=30)
			if n>0:hits[i]+=1
			losses[i]+=n
	print("RISK 1000 each ",chance," hits ",hits," lost ",losses)
	assert(chance[0]>chance[1] and hits[0]>hits[1] and losses[0]>losses[1])
	var load1=Game.new()
	var load2=Game.new()
	saved.trade_convoys.fleets[0].hazard.roll=0
	assert(load1.restore(saved) and load2.restore(saved))
	var elapsed=fleet.duration-fleet.elapsed
	load1._advance_bank_calendar(elapsed)
	for day in elapsed:load2._advance_bank_calendar(1)
	var entry=load1.trade_convoys.snapshot()[0]
	assert(not entry.last_loss.is_empty() and entry==load2.trade_convoys.snapshot()[0])
	print("LOSS_OK ",entry.last_loss," ",entry.event)
	quit()
