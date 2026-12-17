extends "res://tests/regional_markets_qa.gd"

const Registry=preload("res://regional_ships.gd")
const Bridge=preload("res://uw2_core/runtime_bridge.gd")
const Sea=preload("res://uw2_core/sea/sea_voyage.gd")
const Rations=preload("res://sea_rations.gd")
const Counter=preload("res://provision_counter.gd")

func reload(g:Game)->Game:
	var copy:=Game.new()
	assert(copy.restore(JSON.parse_string(JSON.stringify(g.to_save()))),"bad save for "+g._fleet_class)
	return copy

func lead(model:String)->Game:
	var g:Game=make_game()
	g._active_visit={}
	g.location="pier"
	g._fleet_class=model
	var profile:=g._flagship_class()
	g._fleet_hull=profile.hull
	g._sailors=50
	g._departed=true
	g._fleet_guns=0
	g._fleet_ammo=0
	g.sailing_weather.seed=22110
	g.sailing_weather.direction=0
	g.sailing_weather.strength=5
	for index in g.cargo_ships():
		for kind in ["food","water"]:g._set_ship_supply(index,kind,200)
	return reload(g)

func daily():
	var g:=lead("variant_ot_2")
	var h:=lead("variant_pt_1")
	var c:=Counter.new()
	c.game=g
	root.add_child(c)
	var days:=15
	var total:=0
	var standard:=0
	for idx in range(3):
		var d:=h._ship_ration(idx,"water")
		var amount:=g._ship_ration(idx,"water")
		assert(amount==ceili(0.8*d))
		var want:=ceili(maxi(0,days*amount-200)/10.0)
		var buy:=c._preset_plan(days,idx)
		assert(buy==Vector2i(want,want),"preset %s vs %s"%[buy,want])
		total+=amount
		standard+=d
	c.free()
	assert(g._daily_ration("water")==total and h._daily_ration("food")==standard)
	assert(g._minimum_departure_supply()==ceili(h._minimum_departure_supply()*0.8))
	var bridge:=Bridge.new()
	var state:=bridge.sync_from_legacy(g)
	assert(Sea.endurance(state).food.daily==total)
	var events:Array[Dictionary]=[]
	Sea._sea_day(state,Sea.voyage_data(state),events)
	assert(Sea.endurance(state).food.stock==600-total)
	g._issue_rations()
	h._issue_rations()
	assert(g.crew_morale==h.crew_morale)
	for k in ["water","food"]:
		assert(g.fleet_supply(k)==600-total and h.fleet_supply(k)==600-standard)
	assert(reload(g).fleet_supply("food")==600-total)
	for r in [25,50,75,100]:
		for camped in [false,true]:
			for people in [1,12,65,301,500]:
				var d:=Rations.daily_amount(people,r,camped)
				assert(Rations.daily_amount(people,r,camped,true)==ceili(d*0.8))
	g._promote_escort(0)
	assert(g._ship_ration(0,"food")==Rations.daily_amount(g._sailors,int(g.sea_ration_percent.food),false))
	print("CORAL_OK ",standard," -> ",total," per kind, including escorts")

func wind():
	for lead_id in ["variant_pt_1","variant_ming_1","variant_jp_3"]:
		var g:=lead(lead_id)
		g.location="sea"
		g.merchant_realm.depart(0)
		g.merchant_realm.dock(2,10)
		g.merchant_realm.depart(2)
		g=reload(g)
		assert(g.merchant_realm.state.return_port==0)
		var at:=Vector2(140,358)
		var eligible:=0
		var boosted:=0
		for direction in 8:
			g.sailing_weather.direction=direction
			for course in 8:
				var delta:=posmod(direction-course,8)
				var valid:bool=delta in [3,4,5] if lead_id=="variant_pt_1" else delta in [1,2,6,7]
				if lead_id=="variant_jp_3":valid=course in [5,6,7]
				var rate:=Registry.speed_multiplier(lead_id,delta,g._returning_empty(course,at))
				var full:=g.sailing_knots(course,at)
				assert((rate>1.0)==valid)
				if valid:eligible+=1
				if lead_id=="variant_jp_3":
					g.fleet_prizes[1].cargo={"2":1}
					assert(not g._returning_empty(course,at))
					g.fleet_prizes[1].cargo={}
					var empty:=g.sailing_knots(course)
					assert(full==mini(40,roundi(empty*rate)))
					if full>empty:boosted+=1
		if lead_id=="variant_jp_3":
			assert(boosted>0)
			assert(Registry.returning(0,Vector2(2159,358),2))
			assert(not Registry.returning(0,Vector2(2159,358),6))
			g.cargo={"2":1}
			assert(not g._returning_empty(6,at))
			g.cargo={}
			var old:=g.to_save().duplicate(true)
			old.merchant_realm.erase("return_port")
			var prior:=Game.new()
			assert(prior.restore(old) and not prior._returning_empty(6,at))
			old.merchant_realm.return_port=200
			assert(not Game.new().restore(old))
			var core:=Bridge.new().sync_from_legacy(g)
			Bridge._set_position(core,at)
			Sea.voyage_data(core).sail_level=2
			var normal:=Sea.speed_at_direction(core,6)
			Sea.voyage_data(core).erase("return_port")
			var no_bonus:=Sea.speed_at_direction(core,6)
			assert(normal>no_bonus)
		print("WIND_OK ",lead_id," angles=",eligible," home_improvements=",boosted)

func storm():
	var g:=lead("variant_en_2")
	g.location="sea"
	g.sailing_weather.storm=true
	g.sailing_weather.period=0
	g.sailing_weather.hazard_day=0
	g.sailing_weather.current=0
	g._storm_damage(100)
	assert(g.sailing_weather.signal_ready)
	g=reload(g)
	var baseline:=reload(g)
	baseline.sailing_weather.signal_ready=false
	var before:=[g._fleet_hull,g.fleet_prizes.duplicate(true),g._yard_fittings.duplicate(true)]
	g._storm_damage(100)
	baseline._storm_damage(100)
	assert(g.sailing_weather.seed==baseline.sailing_weather.seed)
	assert(g.weather_notice.contains("回声号") and not g.sailing_weather.signal_ready)
	assert([g._fleet_hull,g.fleet_prizes,g._yard_fittings]==before)
	assert(baseline._fleet_hull<g._fleet_hull)
	g._storm_damage(100)
	assert(g._fleet_hull<before[0] and g.sailing_weather.signal_ready)
	var core:=Bridge.new().sync_from_legacy(g)
	var events:Array[Dictionary]=[]
	Sea._storm_damage(core,events)
	assert(events.size()==1 and events[0].type=="storm_avoided")
	var corrupt:=g.sailing_weather.save_state()
	corrupt.storm=false
	assert(not Game.SailingWeather.new().restore(corrupt))
	g.sailing_weather.use_oil()
	assert(not g.sailing_weather.signal_ready)
	baseline.sailing_weather.enter_port()
	assert(not baseline.sailing_weather.signal_ready)
	print("ECHO_OK same draw after save, damage / signal / damage")

func jobs():
	var g:=lead("variant_es_1")
	var b=g.merchant_board
	var order:={"pay":117,"mileage":19}
	assert(b.reward(order,"")==98)
	assert(b.reward(order,"variant_es_1")==109)
	assert(b.reward(order,"variant_nl_2")==101)
	assert(Manager.voyage_expense(13,"variant_nl_2")==32)
	assert(Manager.client_fee(37,"variant_es_1")==162)
	assert(Manager.empty_return_pace({"ship":{"type":"variant_jp_3"}},20)==23)
	assert(Manager.empty_return_pace({"ship":{"type":"variant_pt_1"}},20)==20)
	for design in Registry.DATA.data.variants:
		var desc:=Registry.label(design.id,design.yard_id)
		if design.unique:assert("旗舰" in desc and "模拟" not in desc)
		if design.id=="variant_pt_2":assert("旗舰" in desc and "双封舱" in desc)
	print("CONTRACT_OK freight, mileage, return, 20 hull descriptions")

func detachment(model:String):
	var g:=lead("variant_pt_1")
	var spec:=Game.FleetYard.Shipyard.campaign_build(model)
	g._append_yard_vessel("charter",model,spec)
	g._set_escort_crew(g.fleet_prizes[-1],spec.minimum_crew*2)
	var who:String=g.recruit_roster.officers()[0].id
	var m=g.trade_convoys
	var port:=-1
	var offer:={}
	for route in m.routes(g):
		if route.days<10:continue
		offer=m.preview(g,"charter",route.port,10000,who)
		if not offer.is_empty():
			port=route.port
			break
	assert(port>=0 and m.dispatch(g,"charter",who,port,10000).is_empty())
	g._advance_bank_calendar(1)
	var f:Dictionary=m._find("charter")
	assert(f.state=="sailing" and f.source==0)
	var full_days:int=f.duration+m.days_at_sea(g,port,0,f.pace)
	var expense:=Manager.voyage_expense(full_days,model)
	assert(f.cash==10000-f.cost-expense and f.net==-expense)
	assert(m.recall(g,"charter").is_empty())
	g._advance_bank_calendar(f.duration+1)
	assert(f.state=="sailing" and f.to==0 and f.ship.cargo.is_empty())
	var normal:int=m.pace(g,f,0)
	var score:int=Manager.empty_return_pace(f,normal)
	assert(f.pace==score)
	if model=="variant_jp_3":assert(f.pace>normal)
	if model=="variant_nl_2":assert(expense<full_days*3)
	var after:=reload(g)
	var fleet:Dictionary=after.trade_convoys._find("charter")
	assert(fleet.pace==score and fleet.elapsed==0)
	after._advance_bank_calendar(fleet.duration)
	assert(fleet.state=="recalled")
	assert(after.trade_convoys.recover(after,"charter").is_empty())
	assert(reload(after).fleet_prizes.size()==3)
	print("DETACHMENT_OK ",model," speed ",normal," -> ",score," fee ",full_days*3," -> ",expense)

func run():
	daily()
	wind()
	storm()
	jobs()
	for model in ["variant_jp_3","variant_nl_2"]:detachment(model)
	print("FLAGSHIP_PASSIVES_FINISHED")
	quit()
