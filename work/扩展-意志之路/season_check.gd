extends SceneTree
const World = preload("guild_season.gd")
const Rules = preload("guild_rules.gd")
const Reference = preload("reference9.gd")
var pack: Dictionary
var routes: Array

func fresh(mode: int) -> RefCounted:
	var engine=World.new()
	engine.setup(pack,routes,mode!=0,mode==2,mode==3)
	return engine

func verify_models() -> void:
	var readings:=0
	for d in pack.variants:
		var m=Rules.quote(d,{"licenses":[d.id]},int(d.yard_id),int(d.build_level))
		assert(m.hold>=d.base_hold and m.crew>=d.base_crew and m.guns>=d.base_guns)
		var refit=Rules.refit(m,int(m.minimum_crew),0)
		assert(refit.hold+refit.unused+refit.crew+m.reserved==m.gross_volume)
		assert(Rules.refit(m,int(m.crew)+1,0).is_empty())
		assert(Rules.refit(m,0,0).is_empty())
		assert(Rules.refit(m,int(m.crew),int(m.guns)+1).is_empty())
		assert(Rules.knots(d,true,int(d.hold)+1,3,0,1,75)==0)
		for special in [false,true]:
			var pre: String="" if special else "base_"
			for strength in [0,3,7]:
				for cargo in [0,int(d.base_hold)*2/3,int(d[pre+"hold"])]:
					for wind in range(8):
						var load_ratio=minf(1.0,float(cargo+d.base_crew+d.base_guns)/d.base_volume)
						var profile={"rig":int(d.rig),"force":maxi(3,strength) if d.rowing else strength,
							"watch":1.0,"propulsion":int(d[pre+"propulsion"]),"rudder":int(d[pre+"rudder"]),
							"load_factor":clampf(1.8-load_ratio,0.0,1.5),"level":1,"skill":75,"fatigue_factor":1.0}
						var expected=Reference._ship_speed(profile,wind)*0.5
						var knots=Rules.knots(d,special,int(cargo),strength,wind,1,75)
						assert(is_equal_approx(knots,expected))
						readings+=1
			for angle in [0,4]:
				var mass=int(d.demo_units)
				var expected=d[pre+("fair" if angle==0 else "head")]
				assert(absf(expected-Rules.knots(d,special,mass,3,angle,1,75))<0.0001)
	print("MODEL_OK ",readings)

func verify_season(mode: int) -> Dictionary:
	var w=fresh(mode)
	var trace: Array=[]
	var restored
	var captains: Dictionary={}
	for b in w.ships.values():
		assert(not captains.has(b.captain))
		captains[b.captain]=true
	assert(w.ships.size()==40 and w.firms.size()==20 and w.zones.size()==14)
	for day in range(1,91):
		w.advance(1)
		if day==5:
			restored=fresh(mode)
			restored.resume_game(bytes_to_var(var_to_bytes(w.snapshot())))
		var rows: Dictionary={}
		for b in w.ships.values():
			var xy=w.current_cell(b)
			assert(xy.size()==2)
			rows[b.id]=[xy[0],xy[1],b.reason,b.count,w.firms[b.firm].cash]
			if b.job!="":
				var j=w.offers[b.job]
				assert(j.ship==b.id and j.zone==b.zone)
				assert((b.state=="out" and j.status=="at_sea") or (b.state=="back" and j.status=="paid"))
				var units:=int(j.units)
				if j.pair!="":
					assert(w.offers[j.pair].ship==b.id and w.offers[j.pair].status==j.status)
					units+=int(w.offers[j.pair].units)
				assert(units+Rules.fleet_terms(b.perk,9+ceili(w.zones[b.zone].lanes[j.lane].distance/22.0),0,0,0).reserve<=b.hold)
		trace.append(rows)
	restored.advance(85)
	assert(restored.snapshot()==w.snapshot(),"roundtrip")
	var total:=0
	var spent:=0
	var inbound:=0
	var pending:=0
	for bill in w.offers.values():
		if bill.status=="at_sea":
			inbound+=int(bill.fee)+int(bill.get("bonus",0))-int(bill.get("prepaid",0))
			pending+=1
	var rows: Array=[]
	var vessels: Array=[]
	var units:=0
	var cases:=0
	for b in w.ships.values():
		vessels.append([b.id,b.firm,b.name,w.employees[b.captain].name,w.zones[b.zone].hub,b.zone])
	for id in w.firms:
		var f=w.firms[id]
		var paid:=0
		var cash:=int(f.initial)
		for j in w.offers.values():
			if j.status=="paid" and w.ships[j.ship].firm==id:
				paid+=1
				units+=int(j.units)
				if j.get("pair","")!="": cases+=1
		for evt in w.ledger:
			if evt.firm==id: cash+=int(evt.amount)
		assert(f.paid==paid and f.cash==cash and f.salaries==f.wages*3)
		assert(f.cash==f.initial+f.fees-f.cost-f.salaries)
		total+=paid
		spent+=cash-int(f.initial)
		rows.append([id,f.nation,f.name,paid,f.fees,f.cost,f.salaries,cash-int(f.initial),f.idle])
	var shares:=0
	for zone in w.chairs.values():
		shares+=int(zone.total)
	assert(shares==units)
	print("SCENARIO ",mode," deliveries ",total," cash ",spent," volume ",units," dual ",cases)
	return {"pending":pending,"inbound":inbound,"units":units,"paired":cases,"rows":rows,"ships":vessels,"total":total,"profit":spent,"events":w.ledger,"days":trace,"news":w.memoranda,"chairs":w.chairs}

func _initialize() -> void:
	pack=JSON.parse_string(FileAccess.get_file_as_string("res://八国商会.json"))
	routes=JSON.parse_string(FileAccess.get_file_as_string("res://商会航路.json"))
	verify_models()
	var results: Array=[]
	for mode in 4:results.append(verify_season(mode))
	assert(results[1].events!=results[2].events)
	assert(results[3].news.size()>=8)
	var w=fresh(1)
	for f in w.firms.values():
		f.cash=f.wages*2
	w.advance(60)
	assert(w.ledger.any(func(x):return x.type=="advance"))
	w.advance(300)
	assert(w.season==4)
	var file=FileAccess.open("res://season_report.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(results))
	file.close()
	print("SEASON_OK")
	quit()
