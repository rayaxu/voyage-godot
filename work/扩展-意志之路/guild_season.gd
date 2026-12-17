extends RefCounted
# Self-contained merchant extension. No global game state or shared RNG.
const Rules = preload("guild_rules.gd")
var firms := {}
var ships := {}
var zones: Array
var duty := {}
var employees := {}
var offers := {}
var demand := {}
var accounts := {}
var ledger := []
var memoranda := []
var chairs := {}
var day := 0
var season := 0
var climate := false
var intervention := false
var upgrades := true
var pending := {}

func setup(pack: Dictionary, routes: Array, enhanced := true, storm := false, competition := false) -> void:
	firms.clear()
	ships.clear()
	duty.clear()
	employees.clear()
	offers.clear()
	pending.clear()
	demand.clear()
	accounts.clear()
	ledger.clear()
	memoranda.clear()
	chairs.clear()
	day = 0
	season = 0
	zones = routes
	upgrades = enhanced
	climate = storm
	intervention = competition
	for company in pack.companies:
		var id := str(company.id)
		var variant: Dictionary = {}
		for design in pack.variants:
			if design.company == id:
				variant = design
		var team := []
		var wage := 0
		for p in pack.officers:
			if p.company != id:
				continue
			wage += int(p.wage)
			employees[p.id] = p
			if p.transfer:
				team.append(p)
		var capital := 4800
		firms[id] = {"name": company.name, "nation": company.nation, "cash": capital, "wages": wage,
			"initial": capital, "fees": 0, "cost": 0, "salaries": 0, "paid": 0, "idle": 0,
			"distress": 0, "freeze": false, "roster": team, "design":variant, "n":0}
	for region in routes:
		var z := int(region.zone)
		accounts[str(z)] = {}
		for tag in region.owners:
			var f: Dictionary = firms[tag]
			var captain: Dictionary = f.roster[f.n]
			f.n += 1
			var s: Dictionary = f.design
			var sid := str(tag)+"-"+str(f.n)
			var special: bool = enhanced and f.n==1
			var spec := Rules.quote(s,{"licenses":[s.id]},int(s.yard_id),int(s.build_level)) if special else Rules.hull_quote(s.base_id,{},int(s.yard_id),int(s.build_level))
			assert(not spec.is_empty() and not duty.has(captain.id))
			duty[captain.id] = sid
			ships[sid] = {"id":sid,"firm":tag,"captain":captain.id,"zone":z,"name":spec.name,
				"special":special,"perk":spec.get("perk_id",""),"hold":int(spec.hold),"state":"idle","job":"","next_day":1,
				"reason":"候单","wait":0,"count":0,"expertise":{},"missed":0}
			accounts[str(z)][tag]=0

func snapshot() -> Dictionary:
	return {"day":day,"season":season,"firms":firms,"ships":ships,"offers":offers,"demand":demand,
		"accounts":accounts,"ledger":ledger,"memoranda":memoranda,"chairs":chairs,"climate":climate,
		"intervention":intervention,"upgrades":upgrades}.duplicate(true)

func resume_game(previous: Dictionary) -> void:
	# Only restore snapshots produced by this simulation with the same registry.
	var s := previous.duplicate(true)
	day = int(s.day)
	season = int(s.season)
	firms = s.firms
	ships = s.ships
	offers = s.offers
	pending.clear()
	for id in offers:
		if offers[id].status=="open": pending[id]=true
	demand = s.demand
	accounts = s.accounts
	ledger = s.ledger
	memoranda = s.memoranda
	chairs = s.chairs
	climate = s.climate
	intervention = s.intervention
	upgrades = s.upgrades

func log_event(kind: String, boat: Dictionary, detail: String, value := 0) -> void:
	ledger.append({"day":day,"type":kind,"firm":boat.firm,"ship":boat.id,"note":detail,"amount":value})

func current_cell(boat: Dictionary) -> Array:
	var zone: Dictionary = zones[boat.zone]
	if boat.state == "idle":
		return zone.lanes[0].path[0]
	var contract: Dictionary = offers[boat.job]
	var track: Array = zone.lanes[contract.lane].path
	var out: bool = boat.state=="out"
	var start: int = int(contract.start if out else contract.drop)
	var elapsed := maxi(0, day-start-int(contract.delay if out else 0))
	if out and contract.delay>0:
		elapsed=maxi(day-start-int(contract.delay),int(contract.delayed_at)-start)
	var length := int(contract.out_days if out else contract.in_days)
	var i := mini(track.size()-1,floori(float(track.size()-1)*elapsed/length))
	return track[i if out else track.size()-1-i]

func _publish(region: Dictionary) -> void:
	var z := int(region.zone)
	var batch := int((day-1)/12)
	var start: int = (batch * 2 + z) % region.lanes.size()
	var n := mini(region.lanes.size(),region.owners.size() - (1 if batch%3==1 else 0))
	for slot in n:
		var k: int = (start+slot)%region.lanes.size()
		var lane: Dictionary = region.lanes[k]
		var market := str(z)+"-"+str(k)
		var pressure := int(demand.get(market,0))
		var units: int = [16,23,30,36][(batch+slot+z)%4]
		if slot==0 and batch%3==1:
			units = [90,135,180,215,310,400][(z+int(batch/3))%6]
		var item: String = region.goods[(slot+batch)%region.goods.size()]
		var fee: int = 180 + mini(45,units)*5+maxi(0,units-45) + ceili(lane.distance * 2.7) + pressure*50
		var id := str(day)+"/"+market
		var blocked: bool = intervention and z==0 and slot==0 and (day<=90)
		offers[id] = {"id":id,"zone":z,"lane":k,"to":lane.port,"market":market,"fee":fee,"units":units,
			"item":item,"expires":day+10,"status":"player" if blocked else "open","ship":"","delay":0,"delayed_at":0}
		if not blocked: pending[id]=true
		if z==0 and batch%4==0 and slot==0:
			offers[id].units=160
			offers[id].item="砂糖"
			offers[id].fee=760
			var other: Dictionary=offers[id].duplicate()
			other.id=id+"b"
			other.status="open"
			other.fee=670
			other.units=145
			other.item="麻"
			offers[other.id]=other
			pending[other.id]=true
		if blocked:
			memoranda.append({"day":day,"note":"法雷尔预订马德拉至"+str(lane.port)+"的"+offers[id].item+"货单。"})

func _bid(boat: Dictionary, job: Dictionary) -> Dictionary:
	var f: Dictionary = firms[boat.firm]
	var p: Dictionary = employees[boat.captain]
	var route: Dictionary = zones[boat.zone].lanes[job.lane]
	var distance := int(route.distance)
	var terms := Rules.fleet_terms(boat.perk,9+ceili(distance/22.0),ceili(distance*0.68),int(job.fee),0)
	var reserve := int(terms.reserve)
	if job.units+reserve>boat.hold:
		return {}
	var model: Dictionary = f.design
	var pair := ""
	var load := int(job.units)+reserve
	if boat.special and model.id=="variant_pt_2" and offers.has(job.id+"b"):
		var extra: Dictionary = offers[job.id+"b"]
		if extra.status=="open" and load+extra.units<=boat.hold:
			pair=extra.id
			load+=extra.units
	var speed := Rules.knots(model,boat.special,load,3,1,int(p.navigation),int(p.abilities["航海术"]))
	var back := Rules.knots(model,boat.special,reserve,3,4,int(p.navigation),int(p.abilities["航海术"]))
	speed = Rules.convoy(boat.perk,[speed],1)
	back = Rules.convoy(boat.perk,[back],4,true)
	if minf(speed,back)<=0.0:
		return {}
	var outward := int(terms.loading)+maxi(1,ceili(distance/(speed*1.55)))
	var inward := 1+ceili(distance/(back*1.55))
	var days := outward+inward
	var cost := 48+days*9+int(terms.mileage)
	var premium := int(offers[pair].fee) if pair!="" else 0
	var advance_fee := 0
	if f.cash-cost<2*f.wages and job.units<=36 and int(job.fee)>cost and f.cash>=0:
		advance_fee=cost
	if advance_fee==0 and f.cash-cost<2*f.wages:
		boat.reason="保留两个月薪金"
		return {}
	var net: float = float(job.fee+terms.bonus+premium-cost)/days-float(f.wages)/(30*f.n)
	if net<=0:
		boat.reason="本单不足以负担航费与工资"
		return {}
	var known := mini(4,int(boat.expertise.get(job.market,0)))
	return {"boat":boat.id,"job":job.id,"score":net+known+mini(boat.wait,20)*0.2,
		"bonus":terms.bonus,"out_days":outward,"in_days":inward,"cost":cost,"prepaid":advance_fee,"pair":pair,"knots":snappedf(speed,0.01)}

func _dispatch() -> void:
	var bids := []
	var pool := {}
	for id in pending.keys():
		var j: Dictionary = offers[id]
		if j.expires<day:
			j.status="expired"
			pending.erase(id)
			demand[j.market]=mini(5,int(demand.get(j.market,0))+1)
			continue
		pool.get_or_add(j.zone,[]).append(j)
	for b in ships.values():
		if b.state!="idle" or b.next_day>day:
			continue
		b.reason="等候下批货"
		if firms[b.firm].freeze:
			b.reason="只接预付短单"
		for job in pool.get(b.zone,[]):
			if firms[b.firm].freeze and job.units>36:continue
			var bid := _bid(b,job)
			if not bid.is_empty():
				bids.append(bid)
				b.reason="等待货主选船"
	bids.sort_custom(func(a,b):
		if a.score!=b.score: return a.score>b.score
		return a.boat+"|"+a.job < b.boat+"|"+b.job)
	for bid in bids:
		var b: Dictionary = ships[bid.boat]
		var j: Dictionary = offers[bid.job]
		var f: Dictionary = firms[b.firm]
		if b.state!="idle" or j.status!="open" or (not bid.prepaid and f.cash-bid.cost<2*f.wages):
			continue
		if bid.pair!="" and offers[bid.pair].status!="open":
			continue
		j.merge(bid,true)
		j.start=day
		j.ship=b.id
		j.status="at_sea"
		pending.erase(j.id)
		if bid.pair!="":
			var extra: Dictionary = offers[bid.pair]
			extra.ship=b.id
			extra.status="at_sea"
			pending.erase(extra.id)
			extra.start=day
		if bid.prepaid>0:
			f.cash+=bid.prepaid
			f.fees+=bid.prepaid
			log_event("advance",b,"货主预付航费，交割时抵扣",bid.prepaid)
		b.job=j.id
		b.state="out"
		b.next_day=day+j.out_days
		b.wait=0
		b.reason="去"+str(j.to)
		f.cash-=j.cost
		f.cost+=j.cost
		log_event("sail",b,zones[b.zone].hub+" → "+j.to+" · "+j.item+str(j.units)+" 格"+("，双封舱另带麻145格" if bid.pair!="" else "")+"，预计第 "+str(b.next_day)+" 日交付",-j.cost)
	for b in ships.values():
		if b.state=="idle" and b.next_day<=day:
			if b.reason=="等待货主选船":
				b.reason="同行接走货单"
			if b.wait==0: log_event("wait",b,b.reason)
			b.wait+=1
			firms[b.firm].idle+=1

func _arrivals() -> void:
	for b in ships.values():
		if b.state=="idle":
			continue
		var j: Dictionary = offers[b.job]
		var f: Dictionary = firms[b.firm]
		if climate and day==4 and b.zone==0 and b.state=="out" and j.delay==0:
			j.delay=Rules.fleet_terms(b.perk,0,0,0,5).storm
			j.delayed_at=day
			b.next_day+=j.delay
			f.cash-=280
			f.cost+=280
			log_event("storm",b,"近海风暴，停航"+str(j.delay)+"日并支付修理费",-280)
		if day<b.next_day:continue
		if b.state=="out":
			assert(j.status=="at_sea" and j.ship==b.id)
			j.status="paid"
			j.drop=day
			if j.pair!="":
				var extra: Dictionary=offers[j.pair]
				assert(extra.status=="at_sea" and extra.ship==b.id)
				extra.status="paid"
				extra.drop=day
				f.cash+=extra.fee
				f.fees+=extra.fee
				f.paid+=1
				b.count+=1
				accounts[str(b.zone)][b.firm]+=extra.units
				log_event("pay",b,j.to+"独立封舱交割"+extra.item,extra.fee)
			f.cash+=j.fee+j.bonus-j.prepaid
			f.fees+=j.fee+j.bonus-j.prepaid
			f.paid+=1
			b.count+=1
			b.expertise[j.market]=int(b.expertise.get(j.market,0))+1
			demand[j.market]=maxi(-2,int(demand.get(j.market,0))-1)
			accounts[str(b.zone)][b.firm]+=j.units
			b.state="back"
			b.reason="从"+j.to+"返航"
			b.next_day=day+j.in_days
			log_event("pay",b,j.to+"交割"+j.item+"，回程空载",j.fee+j.bonus-j.prepaid)
		else:
			assert(j.status=="paid")
			j.returned=day
			b.state="idle"
			b.job=""
			b.next_day=day+1
			b.reason="靠港整备"
			log_event("home",b,"回到"+zones[b.zone].hub+"，次日重新接单")

func _close() -> void:
	if day%30==0:
		for id in firms:
			var f: Dictionary=firms[id]
			f.salaries+=f.wages
			f.cash-=f.wages
			f.distress=f.distress+1 if f.cash<2*f.wages else 0
			f.freeze=f.distress>=2
			ledger.append({"day":day,"type":"wage","ship":"","firm":id,"note":"全会月薪","amount":-f.wages})
			if f.distress==2:
				memoranda.append({"day":day,"note":f.name+"连续两月储备不足，暂停垫付。"})
	if day%90==0:
		season+=1
		if day>180:
			for key in offers.keys():
				var job: Dictionary = offers[key]
				if job.expires<day-180 and (job.status in ["expired","player"] or (job.status=="paid" and ships[job.ship].job!=key)):
					offers.erase(key)
			while ledger.size()>0 and ledger[0].day<day-180: ledger.pop_front()
			while memoranda.size()>0 and memoranda[0].day<day-180: memoranda.pop_front()
		for zone in accounts:
			var scores: Dictionary = accounts[zone]
			var total:=0
			var order:=scores.keys()
			for k in order: total+=int(scores[k])
			order.sort_custom(func(a,b):return scores[a]>scores[b] if scores[a]!=scores[b] else a<b)
			var lead: String=order[0]
			var winner: bool=total>0 and scores[lead]*100>=30*total and (scores[lead]-scores[order[1]])*100>=3*total
			var old: Dictionary=chairs.get(zone,{})
			var chair: String=lead if winner else str(old.get("firm","")) if not old.get("grace",true) else ""
			chairs[zone]={"firm":chair,"grace":not winner,"scores":scores.duplicate(),"total":total}
			for k in order:scores[k]=0

func advance(days: int) -> void:
	for i in days:
		day+=1
		_arrivals()
		if (day-1)%12==0:
			for region in zones:_publish(region)
		_close()
		_dispatch()
