extends RefCounted
const CalendarState=preload("res://uw2_core/world_state.gd")
## Separate from the original guild jobs. Contracts record actual exchange fills.
const Privileges=preload("res://merchant_privileges.gd")
const Data = preload("res://data/merchant_companies.json")
static var Map := preload("res://overseas_registry.gd").ports
const Ships = preload("res://regional_ships.gd")
static var Markets := preload("res://overseas_registry.gd").markets
const Commissions=preload("res://company_commissions.gd")
const Voyage = preload("res://merchant_voyage_events.gd")
const Canals=preload("res://merchant_canal_routes.gd")
const OldHull=preload("res://merchant_old_hull.gd")
const World = preload("res://merchant_world.gd")
const Raids = preload("res://merchant_raids.gd")
var economy
var rates

func bind_market(world, prices) -> void:
	economy = world
	rates = prices

const PERIOD := 90
const BATCH := 12
var longwind:=false
var firms := {}
var people := {}
var registry := {}
var region_of := {}
var _saved_world_features: Array[String] = []
var state := {"start":-1,"day":0,"scores":{},"chairs":{},"grace":{},"batch":{},"jobs":[],
	"partners":{},"routes":{},"licenses":{},"hires":{},"invitations":{},"news":[],"last":{},"fleets":{},"expeditions":{},"exports":{},"incidents":{},"engagement":{},"branch_credit":{},"overseas_standing":{},"world":World.initial()}

func _init():
	for c in Data.data.companies:firms[c.id]=c
	for p in Data.data.officers:
		registry[p.id]=p
		if p.transfer:people[p.id]=p
	for z in Data.data.regions:
		for p in z.ports:
			region_of[int(p.id)]=int(z.id)

func active() -> bool:
	return state.start>=0

func start(day:int) -> void:
	if not active():
		state.start=day
		# Private sailing on registration, before the first public auction.
		for z in Data.data.regions.size():_dispatch(z,0,true)

func region(port:int) -> int:
	return region_of.get(port,-1)

func label(id:String) -> String:
	return ("长风商会" if longwind else "本商会") if id=="self" else str(firms[id].name) if firms.has(id) else "共同经营"

func entrants(z:int) -> Array:
	var list:=[]
	for c in firms.values():
		if World.enters(self,c.id,z,state.world):list.append(c.id)
	return list

func _note(text:String) -> void:
	state.news.push_front("第 %d 日　%s"%[int(state.day)+1,text])
	if state.news.size()>10:state.news.pop_back()

func _add(z:int,who:String,amount:int) -> void:
	var scores:Dictionary=state.scores.get_or_add(str(z),{})
	scores[who]=int(scores.get(who,0))+amount

func ranking(z:int) -> Dictionary:
	var scores:Dictionary=state.scores.get(str(z),{}).duplicate()
	scores.get_or_add("self",0)
	for id in entrants(z):scores.get_or_add(id,0)
	var ids:=scores.keys()
	ids.sort_custom(func(a,b):return scores[a]>scores[b] if scores[a]!=scores[b] else a<b)
	var total:=0
	for n in scores.values():total+=int(n)
	var first:String=ids[0] if ids.size()>1 and total>0 and scores[ids[0]]>scores[ids[1]] else ""
	var eligible:bool=first!="" and scores[ids[0]]*100>=30*total and (scores[ids[0]]-scores[ids[1]])*100>=3*total
	return {"ids":ids,"scores":scores,"total":total,"first":first,"chair":first if eligible else ""}

func _review(z:int) -> void:
	var zkey:=str(z)
	var r:=ranking(z)
	var old:String=state.chairs.get(zkey,"")
	var seat:String=r.chair
	if seat=="" and old!="" and not state.grace.get(zkey,false):
		seat=old
		state.grace[zkey]=true
	else:
		state.grace[zkey]=false
	state.chairs[zkey]=seat
	if old!=seat and ("self" in [old,seat] or r.scores.self>0):
		_note(Data.data.regions[z].name+"新一季由"+label(seat)+"主持。")
	if seat=="self":
		for id in entrants(z):_update_rights(z,id)
	state.last[zkey]=r.scores
	state.scores[zkey]={}

# Lanes share the same surveyed paths as the visible merchant vessels.
func _dispatch(z:int,tick:int,private_run:=false,eligible:Array=[],mask:=0) -> void:
	var lanes:Array=Data.data.lanes[z]
	var lane:=Canals.lane(z,tick,mask)
	if lane.is_empty():lane=lanes[(tick+z)%lanes.size()]
	var distance:=int(lane.distance)
	var best:Dictionary={}
	var high:=-1.0
	for id in entrants(z):
		if not eligible.is_empty() and id not in eligible:continue
		var fleet:Dictionary=state.fleets.get_or_add(id,{"ready":0,"profit":0,"trips":0})
		if fleet.ready>state.day:continue
		var captain:Dictionary={}
		for p in people.values():
			if p.company!=id or state.hires.has(p.id) or state.invitations.has(p.id):continue
			if captain.is_empty() or World.Growth.navigation(self,captain)<World.Growth.navigation(self,p):captain=p
		if captain.is_empty():
			for owner in registry.values():
				if owner.company==id and not owner.transfer:
					captain=owner
					break
		if captain.is_empty():continue
		var design:Dictionary=Ships.entries[firms[id].ship]
		var speed:float=float(design.fair)*(1.0+0.005*World.Growth.navigation(self,captain))
		var days:=1+ceili(distance/(speed*1.55))
		var back:=1+ceili(distance/(speed*1.55*(1.15 if design.perk=="home" else 1.0)))
		var units:=mini(int(design.hold)-10,40+20*((tick+z)%5))
		var gross:=100+units*2+distance
		var freight:=reward({"pay":gross,"mileage":ceili(distance*0.68)},design.id)
		var net:=freight-ceili(float(captain.wage)*(days+back)/30.0)
		if World.guards(self,id,z)>0:net-=mini(30,ceili(net*0.12))
		if net<=0:continue
		var wait:=maxi(0,int(state.day)-int(fleet.ready))
		var bid:=float(net)/(days+back)+minf(wait,120)*0.45+World.bonus(self,id,z)
		if bid<=high:continue
		high=bid
		best={"private_run":private_run,"id":id,"captain":captain.id,"zone":z,"source":int(lane.source),"to":int(lane.to),
			"departure":int(state.day),"due":int(state.day)+days,"ready":int(state.day)+days+back,"net":net,
			"profit":int(fleet.profit),"trips":int(fleet.trips),"paid":false}
	if not best.is_empty():
		if lane.has("passage"):best.passage=lane.passage
		Raids.load_freight(self, best)
		state.fleets[best.id]=best
		OldHull.assign(self,best)

func _arrive() -> void:
	for fleet in state.fleets.values():
		if fleet.get("paid",true) or fleet.due>state.day:continue
		fleet.profit+=fleet.net
		fleet.trips+=1
		World.Growth.arrive(self,fleet)
		var office:Dictionary=state.world.offices.get(fleet.id,{})
		if office.get("zone",-1)==fleet.zone:office.calls+=1
		fleet.paid=true
		Voyage.Rare.Passages.shipment(self,fleet)
		if not fleet.get("private_run",false):_add(fleet.zone,fleet.id,1)
		_update_rights(fleet.zone,fleet.id)

func reports(z:int) -> Array[String]:
	var lines:Array[String]=[]
	for id in entrants(z):
		var f:Dictionary=state.fleets.get(id,{})
		if Raids.heat(self,id)>=2:lines.append("%s商会雇了私掠船，正在这片海域追查劫船的人。"%label(id))
		if f.get("zone",-1)!=z:continue
		var when:="已回港"
		if state.day<f.due:when="预计 %d 天后交货"%[f.due-state.day]
		elif state.day<f.ready:when="已交货，%d 天后返港"%[f.ready-state.day]
		var bonus:=World.Growth.navigation_bonus(self,str(f.captain))
		if bonus>0 and f.ready>state.day:when+=" · 航海经验 +%d"%bonus
		if World.Growth.rebuilding(self,id)>=World.Growth.EXPANSION_LIMIT:when+=" · 战损整编中"
		var via:="经苏伊士运河" if f.get("passage",0)==1 else "经巴拿马运河" if f.get("passage",0)==2 else ""
		lines.append("%s商会的%s带船从%s%s去%s，%s。"%[label(id),registry[f.captain].name,Map.data[f.source].name,via,Map.data[f.to].name,when])
	return lines

func street_news(port:int) -> Array[String]:
	var lines:Array[String]=[]
	var z:=region(port)
	if not active():return lines
	var visitor:=Voyage.Calls.hint(self,port)
	if not visitor.is_empty():lines.append(visitor)
	if z<0:return lines
	var ship_news:=OldHull.notice(self)
	if not ship_news.is_empty() and OldHull.logbook(self).port==port:lines.append(ship_news)
	var pending:Dictionary=state.world.voyage.pending
	if not pending.is_empty():
		var event:=Voyage._entry(pending.id)
		if int(event.at)==port:lines.append("听说商会在等你回话。《%s》就在来信里。"%event.title)
	if rates!=null:
		for key in rates.bulletins:
			if key.get_slice("/",0).to_int()!=port:continue
			var good:int=key.get_slice("/",1).to_int()
			lines.append("%s的报价变了，交易所正在换牌。%s。"%[Markets.data.names[good],rates.bulletin_text(port,good)])
			break
	for id in state.invitations:
		if hireable(id,z):
			lines.append("%s想换条船，听说在酒馆就能找到。"%people[id].name)
			break
	lines.append_array(reports(z))
	var chair:String=state.chairs.get(str(z),"")
	if chair!="":lines.append("这季是%s当家，下次改选还有 %d 天。"%[label(chair),PERIOD-int(state.day)%PERIOD])
	return lines

func away(id:String) -> int:
	var fleet:Dictionary=state.fleets.get(people[id].company,{})
	return maxi(0,int(fleet.ready)-int(state.day)) if fleet.get("captain","")==id else 0

func advance(today:int,game=null) -> void:
	if not active():return
	var final:=today-int(state.start)
	var month_day:=final+1
	if game!=null:
		var cursor:=int(state.start+state.day)
		World.open_issue(self,game,cursor)
		World.Wars.sync(game,cursor)
		month_day=_next_month(game,cursor)-int(state.start)
	while state.day<final:
		var next:=mini((floori(state.day/float(BATCH))+1)*BATCH,(floori(state.day/float(PERIOD))+1)*PERIOD)
		for j in state.jobs:
			if j.has("carrier"):
				if game==null:return
				next=mini(next,int(j.carrier.due))
			else:next=mini(next,int(j.deadline)+1)
		for fleet in state.fleets.values():
			if not fleet.get("paid",true):next=mini(next,int(fleet.due))
		if game!=null:next=World.Living.next_event(self,next)
		var ring:Dictionary=state.world.coalition
		if not ring.is_empty():next=mini(next,int(state.day)+1+posmod(5-int(state.day),30))
		var prior:=int(state.day)
		state.day=mini(month_day,mini(next,final))
		if game!=null:Canals.announced(self,game,int(state.start+prior),int(state.start+state.day))
		for j in state.jobs.duplicate():
			if j.has("carrier"):
				if state.day>=j.carrier.due:Privileges.settle(game,j)
			elif state.day>j.deadline:
				_note("前往%s的货单到期，货物归船队，未支付运费。"%Map.data[j.to].name)
				state.jobs.erase(j)
				_add(j.zone,j.firm,1)
		for key in state.routes.keys():
			if state.day-state.routes[key]>=90:state.routes.erase(key)
		OldHull.back(self,game)
		_arrive()
		# One extra competitive tender per 30 days, never a free point or a duplicate fleet.
		if not ring.is_empty() and int(state.day)%30==6:
			var round_id:=floori(state.day/30.0)
			var target_zone:=int(ring.zones[round_id%ring.zones.size()])
			_dispatch(target_zone,round_id,false,ring.members)
		if int(state.day)%BATCH==0:
			var tick:=floori(state.day/float(BATCH))-1
			for index in Data.data.regions.size():
				var z:int=(index+tick)%Data.data.regions.size()
				if not state.batch.has(str(z)):_dispatch(z,tick,false,[],game.canal_projects.active_mask(int(state.start+state.day)) if game!=null else 0)
			state.batch.clear()
		if int(state.day)%PERIOD==0:
			var previous:Dictionary=state.chairs.duplicate()
			for z in Data.data.regions.size():_review(z)
			if game!=null:World.review(self,game,previous)
		if game!=null and state.day==month_day:
			var absolute:=int(state.start+state.day)
			World.open_issue(self,game,absolute)
			World.Wars.month(self,game,absolute)
			month_day=_next_month(game,absolute)-int(state.start)
		if game!=null:World.Living.advance(self,game)
	if rates != null: rates.expire_bulletins(today)
	if game != null: Voyage.expire(game,today)

# The 32nd day counted from the start of any calendar month lies in the next.
static func _next_month(game,day:int) -> int:
	var probe:=day+32-int(game.calendar_date(day).z)
	return probe+1-int(game.calendar_date(probe).z)

func _route_count(z:int,firm:String) -> int:
	var n:=0
	for k in state.routes:
		if k.begins_with("%d/%s/"%[z,firm]):n+=1
	return n

func _contact(firm:String) -> bool:
	if int(state.partners.get(firm,0))>0:return true
	for id in state.hires:
		if people[id].company==firm and people[id].tier=="资深":return true
	return false

func _update_rights(z:int,firm:String) -> void:
	var r:=ranking(z)
	var partner:=int(state.partners.get(firm,0))
	var direct:=_route_count(z,firm)
	var rival:=int(r.scores.get(firm,0))
	var lead:=int(r.scores.self)
	var pressure:bool=r.first=="self" and lead*100>=35*r.total and rival*100<=15*r.total and (lead-rival)*100>=20*r.total
	for p in people.values():
		if p.company!=firm or state.hires.has(p.id) or state.invitations.has(p.id):continue
		if partner>=p.backup_referrals or (pressure and direct>=maxi(2,p.proof)):
			state.invitations[p.id]=true
			_note("%s愿意面谈。请到该商会经营区的酒馆。"%p.name)
	var h:Dictionary=Ships.entries[firms[firm].ship]
	if state.licenses.has(h.id):return
	if _contact(firm) and state.chairs.get(str(int(h.home_region)))=="self":
		state.expeditions.erase(firm)
		state.licenses[h.id]=true
		Voyage.Rare.refer(self)
		_note("已取得%s图纸，可到%s船厂订造。"%[h.name,yard_name(h)])

func yard_name(h: Dictionary) -> String:
	return Map.data[int(h.yard_id)].name

func route_info(z:int,id:String) -> String:
	var h:Dictionary=Ships.entries[firms[id].ship]
	if state.licenses.has(h.id):return h.name+"图纸已登记"
	return "%s · %s，或在%s取得首席并合作"%[h.name,h.contract,Data.data.regions[int(h.home_region)].name]

func offers(game) -> Array:
	var port:int=game.current_port_id()
	var z:=region(port)
	if not active() or z<0:return []
	var extra:bool=not state.jobs.is_empty()
	if extra:
		var first:Dictionary=state.jobs[0]
		if first.has("carrier") or game._fleet_class!="variant_pt_2" or state.jobs.size()!=1 or first.paired or first.origin!=port:return []
	elif state.batch.has(str(z)):return []
	var goods:=[]
	var commerce:=int(game.economy.port_state(port).commerce)
	for good in Markets.data.names.size():
		if good==44:continue
		var cost:int=game.market_rates.price(port,good,true,commerce,false)
		if cost>0 and cost<=600:goods.append(good)
	if goods.is_empty():return []
	var dest:=[]
	for p in Data.data.regions[z].ports:
		var id:=int(p.id)
		if id==port or game.realm_port_blocked(id) or (id in [98,99] and not game.discoveries.japan_unlocked) or (id==97 and game.discoveries.changan_locked):continue
		dest.append(id)
	if dest.is_empty():return []
	var result:=[]
	var tick:=floori(state.day/float(BATCH))
	var i:=0
	for id in entrants(z):
		var to:int=dest[(tick+i)%dest.size()]
		if extra:to=int(state.jobs[0].to)
		var market:=int(game.economy.port_state(to).commerce)
		var good:=-1
		var best:=-100000
		for k in goods.size():
			var candidate:int=goods[(i+tick+k)%goods.size()]
			if extra and candidate==state.jobs[0].good:continue
			var net:int=game.market_rates.price(to,candidate,false,market,false)
			if net<=0:continue
			net-=int(game.market_rates.price(port,candidate,true,commerce,false))
			if net>best:
				best=net
				good=candidate
		i+=1
		if good<0:continue
		var a:Dictionary=Map.data[port]
		var b:Dictionary=Map.data[to]
		var distance:=ceili(Vector2(a.x,a.y).distance_to(Vector2(b.x,b.y)))
		var units:=8+4*((i-1+tick)%3)
		var pay:=80+units*6+mini(distance,400)
		if best*units+pay-ceili(distance*0.3)<=0:continue
		result.append({"id":"%d-%d-%s-%d-%d"%[tick,port,id,to,good],"firm":id,"zone":z,"origin":port,
			"to":to,"good":good,"qty":units,"bought":0,"sold":0,"pay":pay,"mileage":ceili(distance*0.3),
			"deadline":int(state.day)+30+ceili(distance/6.0)})
	return result

func accept(game,id:String,partner:bool) -> bool:
	for row in offers(game):
		if row.id!=id:continue
		var j:Dictionary=row.duplicate()
		j.partner=partner
		j.paired=not state.jobs.is_empty()
		if j.paired:state.jobs[0].paired=true
		state.batch[str(j.zone)]=true
		state.jobs.append(j)
		return true
	return false

func cancel(id:String) -> bool:
	for j in state.jobs:
		if j.id==id and not j.has("carrier"):
			state.jobs.erase(j)
			_add(j.zone,j.firm,1)
			_note("已放弃货单，%s接回承运。"%label(j.firm))
			return true
	return false

func reward(j:Dictionary,flag:String) -> int:
	var fee:=int(j.pay)
	if flag=="variant_es_1":fee+=floori(fee*0.10)
	var mileage:=ceili(j.mileage*0.8) if flag=="variant_nl_2" else int(j.mileage)
	return fee-mileage

func convoy_arrived(game,fleet:Dictionary) -> void:
	if not active():return
	var cargo:Dictionary=game.trade_convoys.Office.cargo(fleet)
	var port:=int(fleet.to)
	if int(cargo.get("32",0))>0 and not fleet.get("branch",{}).get("contract",false):
		Voyage.remember(game,"silver")
	if port==130 and cargo.is_empty() and int(fleet.voyages)>0:
		Voyage.remember(game,"empty_fuzhou")


func fill(game,port:int,good:int,buy:bool,units:int) -> String:
	if units>0: Voyage.market_fill(game,port,good,buy)
	if not buy:record_export(port,good,units)
	if units<=0 or state.jobs.is_empty():return ""
	var j:Dictionary={}
	for order in state.jobs:
		if good==order.good and not order.has("carrier"):j=order
	if j.is_empty():return ""
	if buy:
		if port==j.origin:j.bought=mini(j.qty,j.bought+units)
		return ""
	if port!=j.to:
		j.bought=maxi(j.sold,j.bought-units)
		return ""
	return _deliver(game,port,good,units,j)

func record_export(port:int,good:int,units:int) -> void:
	if active() and port>=0 and good>=46 and units>0:
		var item:Dictionary=Commissions.Registry.EXTRA.data.goods[good-46]
		if port!=item.origin:state.exports[item.key]=int(state.exports.get(item.key,0))+units

func _deliver(game,port:int,good:int,units:int,j:Dictionary) -> String:
	j.sold=mini(j.bought,j.sold+units)
	if j.sold<j.qty:return ""
	state.jobs.erase(j)
	var firm:String=j.firm
	var z:=int(j.zone)
	if j.partner:state.partners[firm]=int(state.partners.get(firm,0))+1
	else:
		var key:="%d/%s/%d-%d"%[z,firm,mini(j.origin,j.to),maxi(j.origin,j.to)]
		state.routes[key]=int(state.day)
	_add(z,firm if j.partner else "self",1)
	var money:=reward(j,game._fleet_class)
	var paid:int=game.credit_cash(money)
	var msg:="%s · %s交割 %d 箱%s，运费实收 %d 金。"%[label(firm),Map.data[port].name,j.qty,Markets.data.names[good],paid]
	if paid<money:msg+="现款已达上限。"
	_note(msg)
	_update_rights(z,firm)
	return msg

func hireable(id:String,z:int) -> bool:
	return people.has(id) and away(id)==0 and state.invitations.has(id) and not state.hires.has(id) and people[id].company in entrants(z)

func hire(id:String,z:int) -> void:
	state.hires[id]=true
	state.invitations.erase(id)
	_update_rights(z,people[id].company)
	_note("%s离开%s商会，加入船队。"%[people[id].name,label(people[id].company)])

func officers() -> Array[Dictionary]:
	var members:Array[Dictionary]=[]
	for id in state.hires:
		var p:Dictionary=people[id]
		var stats:Dictionary=p.abilities.duplicate()
		stats.merge({"年龄":int(p.age),"航海等级":int(p.navigation),"战斗等级":int(p.combat)})
		members.append({"id":id,"name":p.name,"nationality":p.nation,"stats":stats,
			"skills":int(p.skills),"wage":int(p.wage),"loyalty":70,"portrait_slot":int(p.get("portrait_slot",-1))})
	return members

func _num(n:Variant,limit:=2147483647) -> bool:
	return (n is float or n is int) and n>=0 and n<=limit and n==int(n)

func _zone(key:Variant) -> bool:
	return key is String and str(int(key))==key and int(key)>=0 and int(key)<Data.data.regions.size()

func save_state() -> Dictionary:
	var saved := state.duplicate(true)
	# These two ledgers were introduced together. Keep the older wire shape
	# until either ledger has real entries, while retaining explicit saved fields.
	var defaults := {"living": World.Living.initial(), "growth": World.Growth.initial()}
	for field in defaults:
		if field not in _saved_world_features and saved.world[field] == defaults[field]:
			saved.world.erase(field)
	return saved

func _remember_world_fields(raw: Variant) -> void:
	_saved_world_features.clear()
	if raw is Dictionary:
		for field in ["living", "growth"]:
			if raw.has(field): _saved_world_features.append(field)

func restore(d:Variant,today:int,month:=CalendarState.MAX_DAYS,projects=null) -> bool:
	if not d is Dictionary:return false
	var original_world: Variant = d.get("world")
	if d.is_empty() or d.get("start")==-1:
		_remember_world_fields(original_world)
		return true
	d=d.duplicate(true)
	d.get_or_add("expeditions",{})
	d.get_or_add("exports",{})
	d.get_or_add("incidents",{})
	d.get_or_add("branch_credit",{})
	d.get_or_add("engagement",{})
	d.get_or_add("overseas_standing",{})
	d.get_or_add("world",World.initial())
	if not d.overseas_standing is Dictionary: return false
	for flag in d.overseas_standing:
		if not Raids.OVERSEAS.has(flag) or not _num(d.overseas_standing[flag],200): return false
	for k in state:
		if state[k] is Dictionary and not d.get(k) is Dictionary:return false
	if not _num(d.get("start"),today) or not _num(d.get("day"),today) or d.day+d.start!=today:return false
	if not d.get("jobs") is Array or d.jobs.size()>2 or not d.get("news") is Array or d.news.size()>10:return false
	for entry in d.news:
		if not entry is String:return false
	if not World.valid(self,d,month):return false
	for z in d.branch_credit:
		if not _zone(z) or not _num(d.branch_credit[z],floori(d.day/30.0)):return false
	for field in ["scores","last","grace","chairs","batch"]:
		for k in d[field]:
			if not _zone(k):return false
			var val:Variant=d[field][k]
			if field in ["scores","last"]:
				if not val is Dictionary:return false
				for who in val:
					if who!="self" and not World.enters(self,who,int(k),d.world) and not (field=="last" and World.linked(self,who,int(k))):return false
					if not _num(val[who]):return false
			elif field=="chairs":
				if val not in ["","self"] and not World.enters(self,val,int(k),d.world):return false
			elif not val is bool:return false
	for id in d.expeditions:
		if not Commissions.RUNS.has(id) or not _num(d.expeditions[id],Commissions.RUNS[id].size()-1):return false
	for key in d.exports:
		if not _num(d.exports[key]) or not Commissions.Registry.EXTRA.data.goods.any(func(g):return g.key==key):return false
	for id in d.partners:
		if not firms.has(id) or not _num(d.partners[id]):return false
	for id in d.fleets:
		if not firms.has(id) or not d.fleets[id] is Dictionary:return false
		var f:Dictionary=d.fleets[id]
		for key in ["ready","profit","trips"]:
			if not _num(f.get(key),CalendarState.MAX_DAYS+365 if key in ["ready","due"] else 2147483647):return false
		if not f.has("zone"):
			if f.size()!=3:return false
			continue
		for key in ["zone","source","to","due","net"]:
			if not _num(f.get(key),CalendarState.MAX_DAYS+365 if key in ["ready","due"] else 2147483647):return false
		if f.get("id")!=id or not f.get("paid") is bool or not registry.has(f.get("captain")):return false
		if not f.get("private_run",false) is bool:return false
		if not _num(f.get("departure",0),mini(d.day,int(f.due)-1)) or (f.has("passage") and not f.has("departure")):return false
		if f.paid!=(f.due<=d.day) or f.ready<=f.due or registry[f.captain].company!=id:return false
		if region(f.source)!=f.zone or not World.enters(self,id,int(f.zone),d.world):return false
		if f.has("passage"):
			if projects==null or [int(f.source),int(f.to)] not in Canals.SERVICE.get(int(f.zone),[]):return false
			var launched:=int(f.departure)+int(d.start)
			var flag:=Canals.passage(int(f.source),int(f.to),projects.active_mask(launched))
			if flag==0 or f.passage!=flag:return false
			f.passage=flag
		elif region(f.to)!=f.zone:return false
		if f.ready>d.day and d.hires.has(f.captain):return false
		if not f.has("freight"): Raids.load_freight(self,f)
		if not Raids.valid_freight(f):return false
	if not Raids.valid_board(self,d):return false
	for id in d.routes:
		if not id is String or not _num(d.routes[id],d.day):return false
		var parts:PackedStringArray=id.split("/")
		if parts.size()!=3 or not _zone(parts[0]) or not World.enters(self,parts[1],int(parts[0]),d.world):return false
	for id in d.licenses:
		if not Ships.entries.has(id) or not Ships.entries[id].has("company") or d.licenses[id]!=true:return false
	for k in ["hires","invitations"]:
		for id in d[k]:
			if not people.has(id) or d[k][id]!=true or (k=="hires" and d.invitations.has(id)):return false
	for j in d.jobs:
		if not j is Dictionary or not j.get("id") is String or not j.get("partner") is bool or not j.get("paired") is bool:return false
		for field in ["origin","to","zone","good","qty","bought","sold","pay","mileage","deadline"]:
			if not _num(j.get(field),CalendarState.MAX_DAYS+365 if field=="deadline" else 2147483647):return false
		if region(j.origin)!=j.zone or region(j.to)!=j.zone or j.to==j.origin or not World.enters(self,j.get("firm",""),int(j.zone),d.world):return false
		if j.good>=Markets.data.names.size() or int(j.qty) not in [8,12,16] or j.sold>=j.qty or j.bought>j.qty or j.sold>j.bought:return false
		if j.deadline<d.day or j.pay>576 or j.mileage>j.pay:return false
		if j.has("carrier") and not Privileges.valid_carrier(self,j,d.day):return false
	if d.jobs.size()==2:
		var a:Dictionary=d.jobs[0]
		var b:Dictionary=d.jobs[1]
		if a.good==b.good or a.origin!=b.origin or a.to!=b.to or not a.paired or not b.paired:return false
	if not Voyage.Rare.valid_trainee(self,d):return false
	if not OldHull.valid(self,d):return false
	state=d.duplicate(true)
	_remember_world_fields(original_world)
	return true
