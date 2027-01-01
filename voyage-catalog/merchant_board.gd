extends RefCounted
const CalendarState=preload("res://uw2_core/world_state.gd")
## Separate from the original guild jobs. Contracts record actual exchange fills.
const Harbors=preload("res://md_harbors.gd")
const Privileges=preload("res://merchant_privileges.gd")
const Data = preload("res://data/merchant_companies.json")
static var Map := preload("res://overseas_registry.gd").ports
const Ships = preload("res://regional_ships.gd")
static var Markets := preload("res://overseas_registry.gd").markets
const Commissions=preload("res://company_commissions.gd")
const Voyage = preload("res://merchant_voyage_events.gd")
const Canals=preload("res://merchant_canal_routes.gd")
const Ocean = preload("res://ocean_routes.gd")
const Books = preload("res://merchant_accounts.gd")
const Rival = preload("res://merchant_rival.gd")
const Stations = preload("res://merchant_stations.gd")
const Exchange = preload("res://merchant_exchange.gd")
const OldHull=preload("res://merchant_old_hull.gd")
const World = preload("res://merchant_world.gd")
const Agreement=preload("res://merchant_agreement.gd")
const Showdown=preload("res://merchant_showdown.gd")
const Surrender=preload("res://merchant_surrender.gd")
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
	for c in Data.data.companies:firms[c.id]=c.duplicate(true)
	for p in Data.data.officers:
		registry[p.id]=p.duplicate(true)
		if p.transfer:people[p.id]=registry[p.id]
	roll_presidents(-1)
	for z in Data.data.regions:
		for p in z.ports:
			region_of[int(p.id)]=int(z.id)

func active() -> bool:
	return state.start>=0

func start(day:int) -> void:
	if not active():
		state.start=day
		World.Living.Patrol.plan(state)
		state.sales={}
		state.months=[]
		Books.init(self)
		Stations.start(self)

func region(port:int) -> int:
	return region_of.get(port,-1)

func label(id:String) -> String:
	return ("长风商会" if longwind else "本商会") if id=="self" else str(firms[id].name) if firms.has(id) else "共同经营"

func absorbed(id:String)->bool:
	return Surrender.acquired(self,id)

func is_resident_chief(who:String)->bool:
	return registry.has(who) and not registry[who].transfer and absorbed(registry[who].company) and president(registry[who].company).id==who

func entrants(z:int) -> Array:
	var list:=[]
	for c in firms.values():
		if World.enters(self,c.id,z,state.world):list.append(c.id)
	return list

# Permanent first contact, stored in the captain's own save. The pending toast is
# transient so a reload cannot repeatedly interrupt play.
var introductions:Array[String]=[]

func acquainted(id:String)->bool:
	if id in ["self",""]:return true
	if not firms.has(id):return false
	if absorbed(id) or state.get("acquaintances",{}).has(id):return true
	# Prior saves can prove contact by dealings, not by the default world roster.
	if state.partners.has(id) or state.expeditions.has(id) or state.licenses.has(firms[id].ship):return true
	for order in state.jobs:
		if order.firm==id or order.get("carrier",{}).get("firm","")==id:return true
	for who in state.hires:
		if people.has(who) and people[who].company==id:return true
	for route in state.routes:
		if str(route).get_slice("/",1)==id:return true
	return false

func introduce(id:String,port:int)->bool:
	if not active() or not firms.has(id) or acquainted(id):return false
	state.get_or_add("acquaintances",{})[id]=[port,int(state.day)]
	introductions.append(id)
	return true

func meet_in_port(port:int)->void:
	if not active():return
	var z:=region(port)
	if z<0:return
	# Shares are regional. A charter authorizing trade alone is not a foothold.
	var scores:Dictionary=state.scores.get(str(z),{})
	for id in scores:
		if int(scores[id])>0:introduce(id,port)

func meet_at_sea(pose:Dictionary,eye:Vector2,reach:int)->bool:
	if not active() or pose.get("own",false) or not pose.has("position"):return false
	var marker:=str(pose.get("id",""))
	if not marker.begins_with("merchant/"):return false
	var id:=marker.trim_prefix("merchant/").get_slice("@",0)
	if id.begins_with("living/reprisal/"):id=id.get_slice("/",2)
	if not firms.has(id) or acquainted(id):return false
	if not preload("res://sea_observation.gd").on_watch(eye,pose.position,reach):return false
	return introduce(id,-1)

func valid_contacts(d:Dictionary)->bool:
	var met:Variant=d.get("acquaintances",{})
	if not met is Dictionary or met.size()>firms.size():return false
	for id in met:
		var entry:Variant=met[id]
		if not firms.has(id) or not entry is Array or entry.size()!=2:return false
		if not _num(entry[1],int(d.day)):return false
		if entry[0]!=-1 and not _num(entry[0],Map.data.size()-1):return false
	return true


# Rebuild this read-only index on opening a ledger, never when advancing the AI.
# Legacy 'site.known' includes European capitals on an eastern captain's blank map.
func intelligence(g) -> Dictionary:
	var areas:={}
	var contacts:={"self":true,"":true}
	var here:=-1 if g.is_at_sea() else int(g.current_port_id())
	var seen=g.discoveries
	for p in seen.PORTS.data:
		var id:=int(p.id)
		var z:=region(id)
		if z<0 or areas.has(z):continue
		if id==here or g.notes.visits.has(str(id)):
			areas[z]=true
			continue
		if seen.site_locked(p):continue
		if seen.port_seen(id) or g.chart.known(floori(p.x/float(g.chart.SECTOR_SIZE)),floori(p.y/float(g.chart.SECTOR_SIZE))):
			areas[z]=true
	for id in firms:
		if not absorbed(id) and acquainted(id):contacts[id]=true
	return {"zones":areas,"firms":contacts}

func on_chart(index:Dictionary,port:int) -> bool:
	return index.zones.has(region(port))

# Saved newspapers predate exploration filtering and contain plain sentences.
# Match full identifiers, not words like "星盘", "白帆" or "琥珀" in a cargo name.
func public_dispatch(index:Dictionary,line:String) -> bool:
	for area in Data.data.regions:
		if not index.zones.has(int(area.id)) and line.contains(area.name):return false
	for c in firms.values():
		if index.firms.has(c.id):continue
		if line.contains(c.name+"商会") or line.contains(c.name+"的护航") or line.contains(c.name+"遇袭"):return false
		if line.contains("由"+str(c.name)+"主持") or line.contains("是"+str(c.name)+"当家"):return false
		if line.contains("包围网") and line.contains(c.name):return false
	return true

func local_dispatches(index:Dictionary,items:Array) -> Array[String]:
	var result:Array[String]=[]
	for line in items:
		if public_dispatch(index,line):result.append(line)
	return result


func _note(text:String) -> void:
	state.news.push_front("第 %d 日　%s"%[int(state.day)+1,text])
	if state.news.size()>10:state.news.pop_back()

# A dated sale is counted once. Freight, gifts and the cancellation of a
# contract are not sales. The market is a region, not a single city.
const LEDGER_MONTHS:=60
const MAX_MONTH_GOLD:=9000000000000
func local_market(z:int)->int:
	# Long-haul lanes turn over more slowly than port count alone suggests.
	if z==12:return preload("res://voyage_rules.gd").integer("商会/sales/sea",12000)
	if z==10:return preload("res://voyage_rules.gd").integer("商会/sales/red",16000)
	return preload("res://voyage_rules.gd").integer("商会/sales/floor",12000)+preload("res://voyage_rules.gd").integer("商会/sales/byPort",1600)*Data.data.regions[z].ports.size()

func record_sale(port:int,who:String,amount:int)->void:
	if not active() or amount<=0:return
	var z:=region(port)
	if z<0:return
	if who!="self" and (not firms.has(who) or not World.enters(self,who,z,state.world)):return
	var now:Dictionary=state.get_or_add("sales",{}).get_or_add(str(z),{})
	now[who]=mini(MAX_MONTH_GOLD,int(now.get(who,0))+amount)

func record_counter_sale(port:int,good:int,units:int,paid:int,lots:Array=[])->void:
	if not active() or paid<=0 or units<=0:return
	var rest:=paid
	for j in state.jobs:
		if j.has("carrier") or not j.partner or j.to!=port or j.good!=good:continue
		var covered:=mini(units,int(j.bought-j.sold))
		if covered<=0:continue
		var credit:=0
		if lots.is_empty():credit=roundi(float(paid)*covered/units)
		for lot in lots:
			var count:=mini(covered,int(lot.units))
			credit+=count*int(lot.price)
			covered-=count
			if covered<=0:break
		credit=mini(credit,rest)
		record_sale(port,j.firm,credit)
		rest-=credit
		break
	record_sale(port,"self",rest)

# Only unexpired freight contracts from a pre-trade save use this form.
func _legacy_sale(f:Dictionary)->void:
	if rates==null or economy==null or not f.has("freight"):return
	var stock:Dictionary=f.freight
	var units:=int(stock.units)
	if units<=0 or int(stock.good)<0:return
	var port:=int(f.to)
	var commerce:=int(economy.port_state(port).commerce)
	var price:=int(rates.price(port,stock.good,false,commerce,false))
	if price<=0:return
	var effect:Vector2i=rates.trade_effect(port,stock.good,false,units,price,commerce,rates.base_percent(port,stock.good))
	var bid:=int(rates.quoted_at(port,stock.good,false,commerce,false,effect.x))
	# A canal can carry the firm's goods beyond its operating area. Only its
	# operating markets can earn influence, and a single voyage never counts twice.
	if not World.enters(self,f.id,region(port),state.world):port=int(f.source)
	record_sale(port,f.id,bid*units)

# A cohort which originally matched the local reserve (50%) is worth 7/13
# of it at age six (35%), and 1/4 at age twelve (20%). No January reset.
# Weight each vintage independently. A token new sale never renews old sales.
static func vintage_weight(age:int)->float:
	var half:=float(age)/6.0
	return exp(log(7.0/13.0)*half+0.5*log(0.25*169.0/49.0)*half*(half-1.0))

func close_sales_month()->void:
	if state.has("trade"):Books.close_month(self)
	var books:Array=state.get_or_add("months",[])
	books.push_front(state.get("sales",{}))
	state.sales={}
	if books.size()>LEDGER_MONTHS:books.pop_back()
	var combined:={}
	for age in books.size():
		var factor:=vintage_weight(age)
		for key in books[age]:
			var totals:Dictionary=combined.get_or_add(key,{})
			var month:Dictionary=books[age][key]
			for id in month:
				totals[id]=float(totals.get(id,0.0))+float(month[id])*factor
	state.last=state.scores
	state.previous_vacated=state.get("vacated",{})
	state.vacated={}
	state.scores={}
	for key in combined:
		for id in combined[key]:
			var value:=roundi(combined[key][id])
			if value>0:state.scores.get_or_add(key,{})[id]=value

func check_market_rights()->void:
	for id in state.world.get("absorbed",{}):_update_rights(int(state.world.absorbed[id].zone),id)
	for z in Data.data.regions.size():
		for id in entrants(z):
			if _route_count(z,id)>0 or state.partners.has(id):_update_rights(z,id)

func remove_closed_offices()->void:
	for key in state.scores:
		for id in state.scores[key].keys():
			if id=="self" or World.enters(self,id,int(key),state.world):continue
			var released:Dictionary=state.get_or_add("vacated",{})
			released[key]=int(released.get(key,0))+int(state.scores[key][id])
			state.scores[key].erase(id)
	for ledger in [state.sales]+state.months:
		for key in ledger:
			for id in ledger[key].keys():
				if id!="self" and not World.enters(self,id,int(key),state.world):ledger[key].erase(id)

func valid_sales(d:Dictionary)->bool:
	for shelf in ["vacated","previous_vacated"]:
		var released:Variant=d.get(shelf,{})
		if not released is Dictionary:return false
		for key in released:
			if not _zone(key) or not _num(released[key],MAX_MONTH_GOLD*LEDGER_MONTHS):return false
	if not d.has("sales") and not d.has("months"):return true
	if not d.get("sales") is Dictionary or not d.get("months") is Array or d.months.size()>LEDGER_MONTHS:return false
	for ledger in [d.sales]+d.months:
		if not ledger is Dictionary:return false
		for key in ledger:
			if not _zone(key) or not ledger[key] is Dictionary:return false
			for id in ledger[key]:
				if id!="self" and (not firms.has(id) or not World.enters(self,id,int(key),d.world)):return false
				if not _num(ledger[key][id],MAX_MONTH_GOLD):return false
	return true

func import_legacy_scores()->void:
	# Old saves only recorded orders. Retain relative shares as one opening
	# balance, leaving a 10% independent market. Do not fabricate current sales.
	var opening:={}
	for z in Data.data.regions.size():
		var key:=str(z)
		var counts:Dictionary=state.scores.get(key,{})
		var total:=market_sum(counts)
		if not total:
			counts=state.last.get(key,{})
			total=market_sum(counts)
		if not total:continue
		for id in counts:
			if id!="self" and not World.enters(self,id,z,state.world):continue
			if counts[id]>0:opening.get_or_add(key,{})[id]=roundi(9.0*local_market(z)*float(counts[id])/total)
	state.last={}
	state.scores=opening
	state.months=[opening.duplicate(true)] if not opening.is_empty() else []
	state.sales={}

static func market_sum(row:Dictionary)->int:
	var volume:=0
	for v in row.values():volume+=int(v)
	return volume

# A regional percentage has the same value everywhere. Rank only on the
# captain's charts; an unknown competitor can never leave a hole in the list.
func strength_table(known:Dictionary)->Dictionary:
	var standings:={}
	for id in known.firms:
		if id!="" and not absorbed(id):standings[id]={"areas":0,"peak":0.0,"total":0.0,"score":0}
	for z in known.zones:
		var market:=ranking(int(z))
		for id in standings:
			var sales:=int(market.scores.get(id,0))
			if sales<=0:continue
			var percent:float=100.0*sales/market.total
			var item:Dictionary=standings[id]
			item.areas+=1
			item.peak=maxf(item.peak,percent)
			item.total+=percent
	for item in standings.values():
		item.score=0 if item.areas==0 else maxi(1,roundi(5.0*(item.total+item.peak)))
	return standings

# Store the published figures, never a reference to the live market.
func publish_scores(g)->Dictionary:
	var table:=strength_table(intelligence(g))
	var numbers:={}
	for id in table:
		if table[id].score>0:numbers[id]=table[id].score
	return numbers

static func league_order(numbers:Dictionary)->Array:
	var keys:=numbers.keys()
	keys.sort_custom(func(a,c):return int(numbers[a])>int(numbers[c]) if int(numbers[a])!=int(numbers[c]) else str(a)<str(c))
	var rows:=[]
	var last:=-1
	var place:=0
	for id in keys:
		var score:=int(numbers[id])
		if score!=last:place=rows.size()+1 if score>0 else 0
		last=score
		rows.append({"id":id,"place":place,"score":score})
	return rows

func league_article(issue:Dictionary,known:Dictionary)->String:
	if not issue.has("league"):return ""
	var figures:Dictionary={}
	for id in issue.league:
		if known.firms.has(id):figures[id]=int(issue.league[id])
	var leading:=PackedStringArray()
	var mine:="本会尚未上榜"
	for row in league_order(figures):
		if row.id=="self":mine="本会第 %d 名，%d 分"%[row.place,row.score] if row.place>3 else ""
		if row.place<=3:leading.append("%d. %s  %d 分"%[row.place,label(row.id),row.score])
	if leading.is_empty():return "本期暂无商会上榜。"
	return "　　".join(leading)+("\n"+mine if not mine.is_empty() else "")


func prior_share(z:int,id:String)->float:
	var past:Dictionary=state.last.get(str(z),{})
	return 100.0*int(past.get(id,0))/(local_market(z)+market_sum(past)+int(state.get("previous_vacated",{}).get(str(z),0)))

func defense_need(id:String,z:int)->int:
	if not firms.has(id) or not z in firms[id].regions and not float(z) in firms[id].regions:return 0
	var here:Dictionary=state.scores.get(str(z),{})
	var total:=local_market(z)+market_sum(here)
	var share:=100.0*int(here.get(id,0))/total
	var last:=prior_share(z,id)
	var danger:=0.0
	for rival in here:
		if rival!=id:danger=maxf(danger,100.0*int(here[rival])/total)
	var need:=maxf(0.0,18.0-share)*2.0+4.0*maxf(0.0,last-share)
	if danger>=30.0 and share<danger:need+=minf(35.0,(danger-share)*0.9)
	if state.chairs.get(str(z),"")==id and share<32.0:need+=35.0
	if last>=15.0 and share<15.0:need=maxf(need,75.0)
	return clampi(roundi(need),0,100)

func home_pressure(id:String)->int:
	return defense_need(id,region(Stations.home(self,id)))

# Only the new-campaign seed is shared with treasure generation. All draws
# here are isolated from treasure, combat and travel RNGs.
var presidents:Dictionary={}
const NATIONAL_LIMIT:=2
const DISPOSITIONS:={
	"守成":"先稳住本港生意，偏爱近程商路。",
	"争雄":"专争本区首席，落后就增派商船。",
	"逐利":"看重货价和运期，利薄就换商路。",
	"开拓":"优先开设外埠，愿为新商路等得久些。",
	"称霸":"主动向劲敌发起商战，也会盯上本会。"
}

func valid_presidents(deck:Variant)->bool:
	if not deck is Dictionary or deck.size()!=firms.size():return false
	var nations:={}
	var total:={}
	for id in firms:
		var leader:String=president(id).id
		var kind:Variant=deck.get(leader)
		if not kind is String or not DISPOSITIONS.has(kind):return false
		var counts:Dictionary=nations.get_or_add(firms[id].flag,{})
		counts[kind]=int(counts.get(kind,0))+1
		if counts[kind]>NATIONAL_LIMIT:return false
		total[kind]=int(total.get(kind,0))+1
	for kind in DISPOSITIONS:
		if int(total.get(kind,0))!=4:return false
	return true

func roll_presidents(campaign_seed:int)->void:
	var rng:=RandomNumberGenerator.new()
	company_seed=campaign_seed
	rng.seed=campaign_seed ^ 0x1b973af5
	var leaders:=[]
	for id in firms:leaders.append(president(id).id)
	leaders.sort()
	var bag:=DISPOSITIONS.keys()
	for copy in 3:bag.append_array(DISPOSITIONS.keys())
	assert(leaders.size()==bag.size())
	# Re-draw a whole hand instead of biasing the last country by repairing it.
	var deck:={}
	for attempt in 64:
		for i in range(bag.size()-1,0,-1):
			var j:=rng.randi_range(0,i)
			var card:String=bag[i]
			bag[i]=bag[j]
			bag[j]=card
		for i in leaders.size():deck[leaders[i]]=bag[i]
		if valid_presidents(deck):
			presidents=deck
			return
	# Guild IDs are grouped by flag. A round-robin deal also satisfies the cap.
	for i in leaders.size():deck[leaders[i]]=DISPOSITIONS.keys()[i%DISPOSITIONS.size()]
	assert(valid_presidents(deck))
	presidents=deck

func president(id:String)->Dictionary:
	return registry.get("guild_"+id+"_0",{})

func policy(id:String)->String:
	return str(presidents.get(president(id).get("id",""),"守成"))

func local_priority(id:String,z:int)->float:
	var home:bool=z in firms[id].regions or float(z) in firms[id].regions
	var pressure:=home_pressure(id)
	var kind:=policy(id)
	if home:
		var need:=defense_need(id,z)
		if kind=="守成":return 16.0+0.75*need
		if kind=="争雄":
			var market:=ranking(z)
			var lead:float=100.0*int(market.scores[market.ids[0]])/market.total
			var own:float=100.0*int(market.scores.get(id,0))/market.total
			return 8.0+0.45*need+(18.0 if lead>=15.0 and market.ids[0]!=id and lead-own<=20.0 else 0.0)
		return (7.0 if kind=="逐利" else 6.0)+0.48*need
	if pressure>=World.home_crisis() and Stations.count_at(self,id,Stations.home(self,id))<2:return -55.0
	var office:=World.office_at(state.world,id,z)
	var first:bool=not office.is_empty() and office.calls==0
	if int(office.get("quiet",0))==1:return 35.0
	var pace:=float({"守成":-16,"争雄":-7,"逐利":1,"开拓":14,"称霸":4}[kind])
	return pace+(20.0 if first else 0.0)-float(pressure)*0.25


func home_first(tick:int)->Array:
	var queue:=[]
	for i in Data.data.regions.size():
		var z:int=(i+tick)%Data.data.regions.size()
		if state.batch.has(str(z)):continue
		var need:=0
		for id in entrants(z):
			for slot in owned_slots(id):
				if int(state.fleets.get(slot,{}).get("ready",0))<=state.day:
					need=maxi(need,defense_need(id,z))
					break
		# Rotate uneventful lanes. Only threatened home markets jump the queue.
		queue.append({"zone":z,"urgency":need if need>=World.home_crisis() else 0,"turn":i})
	queue.sort_custom(func(a,b):return a.urgency>b.urgency if a.urgency!=b.urgency else a.turn<b.turn)
	return queue


signal chair_income(company:String,zone:int,net:int,extra:int)

static func chair_minimum(player:bool) -> int:
	const Rules=preload("res://voyage_rules.gd")
	return Rules.integer("商会/chair/share",30) if player else Rules.integer("商会/chair/npc_share",30)

static func chair_gap(player:bool) -> int:
	const Rules=preload("res://voyage_rules.gd")
	return Rules.integer("商会/chair/lead",10) if player else Rules.integer("商会/chair/npc_lead",3)

static func chair_relief() -> int:
	return preload("res://voyage_rules.gd").integer("商会/chair/relief",15)

func chair_rebate(fleet:Dictionary) -> int:
	if fleet.get("paid",true) or fleet.get("net",0)<=0 or not fleet.has("zone"):return 0
	if fleet.get("engaged",false) or not firms.has(fleet.id):return 0
	if state.chairs.get(str(int(fleet.zone)),"")!=fleet.id:return 0
	if int(fleet.get("freight",{}).get("units",0))<=0:return 0
	return roundi(int(fleet.net)*chair_relief()/100.0)

func ranking(z:int) -> Dictionary:
	var scores:Dictionary=state.scores.get(str(z),{}).duplicate()
	scores.get_or_add("self",0)
	for id in entrants(z):scores.get_or_add(id,0)
	var ids:=scores.keys()
	ids.sort_custom(func(a,b):return scores[a]>scores[b] if scores[a]!=scores[b] else a<b)
	var total:=local_market(z)+market_sum(scores)+int(state.get("vacated",{}).get(str(z),0))
	var runner:int=int(scores[ids[1]]) if ids.size()>1 else 0
	var first:String=ids[0] if total>0 and scores[ids[0]]>runner else ""
	# Qualify only the outright leader. A failed player bid must not install the runner-up.
	var player:=first=="self"
	var minimum:=chair_minimum(player)
	var gap:=chair_gap(player)
	var eligible:bool=first!="" and scores[ids[0]]*100>=minimum*total and (scores[ids[0]]-runner)*100>=gap*total
	return {"ids":ids,"scores":scores,"total":total,"first":first,"chair":first if eligible else ""}

func _review(z:int) -> void:
	var zkey:=str(z)
	var r:=ranking(z)
	var old:String=state.chairs.get(zkey,"")
	var seat:String=r.chair
	if seat=="" and old!="":
		seat=old
		state.grace[zkey]=true
	else:
		state.grace[zkey]=false
	state.chairs[zkey]=seat
	if old!=seat and ("self" in [old,seat] or r.scores.self>0):
		_note(Data.data.regions[z].name+"新一季由"+label(seat)+"主持。")
	if seat=="self":
		for id in entrants(z):_update_rights(z,id)

# Lanes share the same surveyed paths as the visible merchant vessels.
func _dispatch_speed(captain:Dictionary,design:Dictionary)->float:
	return float(design.fair)*(1.0+0.005*World.Growth.navigation(self,captain))

# An operator can rotate captains between branches, but a returning
# captain cannot take command in a distant port on the very next day.
func _can_command(fleet:Dictionary,port:int,id:String,speed:float)->bool:
	if int(fleet.get("source",port))==port:return true
	var idle:=int(state.day)-int(fleet.ready)
	if idle<=0:return false
	if fleet.get("captain","")!=id:return true
	var delta:=Harbors.berth(port)-Harbors.berth(int(fleet.source))
	delta.x=wrapf(delta.x,-1080,1080)
	return idle>=1+ceili(delta.length()/(speed*1.55))

func _dispatch_captain(id:String, fleet:Dictionary, port:int, design:Dictionary)->Dictionary:
	var captain:Dictionary={}
	var best_speed:=-1.0
	for p in registry.values():
		if p.company!=id or p.id.begins_with("branch_") or state.hires.has(p.id) or state.invitations.has(p.id):continue
		if not captain.is_empty() and captain.transfer and not p.transfer:continue
		var speed:=_dispatch_speed(p,design)
		if not _can_command(fleet,port,p.id,speed):continue
		if captain.is_empty() or (p.transfer and not captain.transfer) or speed>best_speed:
			captain=p
			best_speed=speed
	return captain

func _dispatch(z:int,tick:int,private_run:=false,eligible:Array=[],mask:=0,crossing:Dictionary={}) -> bool:
	return Exchange.tender(self,z,tick,private_run,eligible,mask,crossing)

func _legacy_arrival(fleet:Dictionary)->void:
	var rebate:=chair_rebate(fleet)
	var earned:=int(fleet.net)+rebate
	Books.credit(self,fleet.id,earned,"legacy")
	if fleet.has("slot"):fleet.profit=mini(2147483647,int(fleet.profit)+earned)
	fleet.trips+=1
	World.Growth.arrive(self,fleet)
	var office:=World.office_at(state.world,fleet.id,int(fleet.zone))
	if not office.is_empty():office.calls=mini(90,int(office.calls)+1)
	fleet.paid=true
	Voyage.Rare.Passages.shipment(self,fleet)
	_legacy_sale(fleet)
	_update_rights(fleet.zone,fleet.id)

func _arrive() -> void:
	# Same-day sellers move each other's quotes. Save files reorder dictionary keys.
	var slots:Array=state.fleets.keys()
	slots.sort()
	for slot in slots:
		var f:Dictionary=state.fleets[slot]
		if not f.has("zone"):continue
		if not f.paid and f.due<=state.day:
			if f.has("trade"):Exchange.call_at(self,f)
			else:_legacy_arrival(f)
		if f.has("trade") and f.ready==state.day and f.freight.purse>0:
			Exchange.return_home(self,f)

func fleet_label(f:Dictionary)->String:
	var title:=label(f.id)+"商会"
	if f.has("slot"):title+="第%s队"%str(f.slot).get_slice("@",1)
	return title

func reports(z:int) -> Array[String]:
	var lines:Array[String]=[]
	for item in sailing_reports(z):lines.append(item.text)
	return lines

func sailing_reports(z:int) -> Array[Dictionary]:
	var lines:Array[Dictionary]=[]
	var returned:Array[Dictionary]=[]
	for id in entrants(z):
		if Raids.heat(self,id)>=2:lines.append({"id":id,"text":"%s商会雇了私掠船，正在这片海域追查劫船的人。"%label(id)})
		for slot in owned_slots(id):
			var f:Dictionary=state.fleets.get(slot,{})
			if f.get("zone",-1)!=z:continue
			var when:="已回港"
			if state.day<f.due:when="预计 %d 天后交货"%[f.due-state.day]
			elif state.day<f.ready:when="已交货，%d 天后返港"%[f.ready-state.day]
			if f.has("trade") and state.day<f.ready:
				if f.paid:
					when=("已装回程货，%d 天后返港" if f.freight.units>0 else "空船返航，%d 天后返港")%[f.ready-state.day]
				elif f.freight.units==0:when="预计 %d 天后到港进货"%[f.due-state.day]
			if World.Growth.rebuilding(self,id)>0:when+=" · 战损整编中"
			var via:="经苏伊士运河" if f.get("passage",0)==1 else "经巴拿马运河" if f.get("passage",0)==2 else ""
			if f.has("ocean"):via="经"+Ocean.name_for(f.ocean)
			# Include a foreign region in the dispatch so local_dispatches
			# can withhold its port name on a captain's unexplored chart.
			var target:String=Map.data[f.to].name
			var destination:=region(f.to)
			if destination>=0 and destination!=z:target=Data.data.regions[destination].name+"的"+target
			var line:="%s由%s领航，从%s%s驶往%s，%s。"%[fleet_label(f),registry[f.captain].name,Map.data[f.source].name,via,target,when]
			var item:={"id":id,"ship":f,"text":line}
			if state.day<f.ready:lines.append(item)
			else:returned.append(item)
	lines.append_array(returned)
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
	if final>state.day:World.Living.Patrol.plan(state)
	var month_day:=final+1
	if game!=null:
		var cursor:=int(state.start+state.day)
		World.open_issue(self,game,cursor)
		World.Wars.sync(game,cursor)
		month_day=_next_month(game,cursor)-int(state.start)
	while state.day<final:
		var next:=(floori(state.day/6.0)+1)*6
		for j in state.jobs:
			if j.has("carrier"):
				if game==null:return
				next=mini(next,int(j.carrier.due))
			else:next=mini(next,int(j.deadline)+1)
		for fleet in state.fleets.values():
			if not fleet.get("paid",true):next=mini(next,int(fleet.due))
			elif fleet.has("trade") and fleet.ready>state.day:next=mini(next,int(fleet.ready))
		if game!=null:next=World.Living.next_event(self,next)
		var ring:Dictionary=state.world.coalition
		var warning_day:=(floori(state.day/float(PERIOD))+1)*PERIOD-12
		if game!=null and warning_day>state.day:next=mini(next,warning_day)
		var duel:Dictionary=state.world.rivalry
		if duel.get("initiated",false) or not ring.is_empty():next=mini(next,int(state.day)+1+posmod(5-int(state.day),30))
		var prior:=int(state.day)
		state.day=mini(month_day,mini(next,final))
		Books.accrue_service(self,int(state.day)-prior)
		if rates!=null:rates.expire_bulletins(int(state.start+state.day))
		# The 1st starts a fresh book, including ships which unload on that day.
		if game!=null and state.day==month_day:
			close_sales_month()
			check_market_rights()
		if game!=null:Canals.announced(self,game,int(state.start+prior),int(state.start+state.day))
		for j in state.jobs.duplicate():
			if j.has("carrier"):
				if state.day>=j.carrier.due:Privileges.settle(game,j)
			elif state.day>j.deadline:
				_note("前往%s的货单到期，货物归船队，未支付运费。"%Map.data[j.to].name)
				state.jobs.erase(j)
		for key in state.routes.keys():
			if state.day-state.routes[key]>=90:state.routes.erase(key)
		OldHull.back(self,game)
		_arrive()
		Stations.settle(self)
		if game!=null and int(state.day)%PERIOD==PERIOD-12:World.announce(self,game)
		if duel.get("initiated",false) and int(state.day)%30==6:
			_dispatch(int(duel.zone),floori(state.day/30.0),false,[duel.members[0]],game.canal_projects.active_mask(int(state.start+state.day)) if game!=null else 0)
		# One extra competitive tender per 30 days, never a free point or a duplicate fleet.
		if not ring.is_empty() and int(state.day)%30==6:
			var round_id:=floori(state.day/30.0)
			var target_zone:=int(ring.zones[round_id%ring.zones.size()])
			_dispatch(target_zone,round_id,false,ring.members)
		if int(state.day)%BATCH==6:
			Exchange.initiative(self,floori(float(state.day)/BATCH))
		if int(state.day)%BATCH==0:
			var tick:=floori(state.day/float(BATCH))-1
			if game!=null:Ocean.tender(self,game,tick)
			for district in home_first(tick):
				_dispatch(district.zone,tick,false,[],game.canal_projects.active_mask(int(state.start+state.day)) if game!=null else 0)
			state.batch.clear()
		if int(state.day)%PERIOD==0:
			var previous:Dictionary=state.chairs.duplicate()
			for z in Data.data.regions.size():_review(z)
			if game!=null:
				_pay_fleet_upkeep()
				Books.relief(self)
				World.review(self,game,previous)
				for q in state.trade.values():q.service=0
				state.erase("cycles")
				remove_closed_offices()
		if game!=null and state.day==month_day:
			var absolute:=int(state.start+state.day)
			World.open_issue(self,game,absolute)
			World.Wars.month(self,game,absolute)
			month_day=_next_month(game,absolute)-int(state.start)
		if game!=null:World.Living.advance(self,game)
	if rates != null: rates.expire_bulletins(today)
	if game != null: Voyage.expire(game,today)
	Showdown.expire(self)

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
	if Agreement.goodwill(self,firm)>0:return true
	for id in state.hires:
		if people[id].company==firm and people[id].tier=="资深":return true
	return false

func hiring_lead(z:int,firm:String) -> bool:
	var r:=ranking(z)
	var rival:=int(r.scores.get(firm,0))
	var lead:=int(r.scores.self)
	return r.first=="self" and lead*100>=35*r.total and rival*100<=15*r.total and (lead-rival)*100>=20*r.total

func _update_rights(z:int,firm:String) -> void:
	var friendship:=Agreement.goodwill(self,firm)
	var direct:=_route_count(z,firm)
	var pressure:=hiring_lead(z,firm)
	for p in people.values():
		if p.company!=firm or state.hires.has(p.id) or state.invitations.has(p.id):continue
		if friendship>=int(p.backup_referrals)*Agreement.STEP or (pressure and direct>=maxi(2,p.proof)):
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
		if Showdown.mark(self).get("id")==id:continue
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
		introduce(j.firm,int(j.origin))
		state.jobs.append(j)
		return true
	return false

func cancel(id:String) -> bool:
	for j in state.jobs:
		if j.id==id and not j.has("carrier"):
			state.jobs.erase(j)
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

# An ordinary delivery and an authorized subcontract use one receipt.
func record_delivery(j:Dictionary)->int:
	if j.partner:return Agreement.earn(self,j.firm)
	var key:="%d/%s/%d-%d"%[j.zone,j.firm,mini(j.origin,j.to),maxi(j.origin,j.to)]
	state.routes[key]=int(state.day)
	return 0

func _deliver(game,port:int,good:int,units:int,j:Dictionary) -> String:
	j.sold=mini(j.bought,j.sold+units)
	if j.sold<j.qty:return ""
	state.jobs.erase(j)
	var firm:String=j.firm
	var z:=int(j.zone)
	var gained:=record_delivery(j)
	var money:=reward(j,game._fleet_class)
	var paid:int=game.credit_cash(money)
	var msg:="%s · %s交割 %d 箱%s，运费实收 %d 金。"%[label(firm),Map.data[port].name,j.qty,Markets.data.names[good],paid]
	if paid<money:msg+="现款已达上限。"
	if gained>0:msg+="商会友好 +%d，现为 %d。"%[gained,Agreement.goodwill(self,firm)]
	_note(msg)
	_update_rights(z,firm)
	return msg

func hireable(id:String,z:int) -> bool:
	return people.has(id) and away(id)==0 and state.invitations.has(id) and not state.hires.has(id) and (people[id].company in entrants(z) or people[id].company in Surrender.district(self,z))

func hire(id:String,z:int) -> void:
	state.hires[id]=true
	state.invitations.erase(id)
	_update_rights(z,people[id].company)
	if absorbed(people[id].company):_note("%s从驻队调入本舰队。"%people[id].name)
	else:_note("%s离开%s商会，加入船队。"%[people[id].name,label(people[id].company)])

func officers(with_resident_chiefs:=false) -> Array[Dictionary]:
	var members:Array[Dictionary]=[]
	var roster:Array=state.hires.keys()
	if with_resident_chiefs:
		for id in state.world.get("absorbed",{}):roster.append(president(id).id)
	for id in roster:
		var p:Dictionary=registry[id]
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
	saved.presidents=presidents.duplicate()
	saved.company_seed=company_seed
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
	if d.has("company_seed"):
		if d.company_seed!=-1 and not _num(d.company_seed,0xffffffff):return false
		company_seed=int(d.company_seed)
	if d.has("presidents"):
		if not valid_presidents(d.presidents):return false
		presidents=d.presidents.duplicate()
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
	var legacy:bool=not d.has("trade") and not d.has("trade_version")
	if not register_fleets(d):return false
	if not valid_contacts(d):return false
	for k in state:
		if k in ["showdown","armistice","goodwill","sales","months","acquaintances","vacated","previous_vacated","trade","docks","recall","challenge"]:continue
		if state[k] is Dictionary and not d.get(k) is Dictionary:return false
	if not _num(d.get("start"),today) or not _num(d.get("day"),today) or d.day+d.start!=today:return false
	if not d.get("jobs") is Array or d.jobs.size()>2 or not d.get("news") is Array or d.news.size()>10:return false
	for entry in d.news:
		if not entry is String:return false
	if not Surrender.valid_book(self,d) or not World.valid(self,d,month) or not valid_sales(d):return false
	for z in d.branch_credit:
		if not _zone(z) or not _num(d.branch_credit[z],floori(d.day/30.0)):return false
	for field in ["scores","last","grace","chairs","batch"]:
		for k in d[field]:
			if not _zone(k):return false
			var val:Variant=d[field][k]
			if field in ["scores","last"]:
				if not val is Dictionary:return false
				for who in val:
					if who!="self" and not World.enters(self,who,int(k),d.world):
						# A distant station can close while its last-month figure is
						# still displayed. Cooldown survives that final published row.
						if field!="last":return false
						if not World.linked(self,who,int(k)) and int(d.world.get("rebuild_after",{}).get(who,0))<=int(d.day):return false
					if not _num(val[who],MAX_MONTH_GOLD*LEDGER_MONTHS):return false
			elif field=="chairs":
				if val not in ["","self"] and not World.enters(self,val,int(k),d.world):return false
			elif not val is bool:return false
	for id in d.expeditions:
		if not Commissions.RUNS.has(id) or not _num(d.expeditions[id],Commissions.RUNS[id].size()-1):return false
	for key in d.exports:
		if not _num(d.exports[key]) or not Commissions.Registry.EXTRA.data.goods.any(func(g):return g.key==key):return false
	for id in d.partners:
		if not firms.has(id) or not _num(d.partners[id]):return false
	if not Agreement.valid(self,d):return false
	for slot in d.fleets:
		var id:String=slot.get_slice("@",0)
		var f:Dictionary=d.fleets[slot]
		for key in ["ready","profit","trips"]:
			if not _num(f.get(key),CalendarState.MAX_DAYS+365 if key=="ready" else Books.MAX_BOOK if key=="profit" else 2147483647):return false
		if not f.has("zone"):
			if f.size()!=3:return false
			continue
		for key in ["zone","source","to","due","net"]:
			if not _num(f.get(key),CalendarState.MAX_DAYS+365 if key in ["ready","due"] else 2147483647):return false
		if f.get("slot",id)!=slot or f.has("slot")!=(slot!=id):return false
		if str(f.get("captain","")).begins_with("branch_")!=(slot!=id):return false
		if f.get("id")!=id or not f.get("paid") is bool or not registry.has(f.get("captain")):return false
		if not f.get("private_run",false) is bool:return false
		if not _num(f.get("departure",0),mini(d.day,int(f.due)-1)) or (f.has("passage") and not f.has("departure")):return false
		if f.paid!=(f.due<=d.day) or f.ready<=f.due or registry[f.captain].company!=id:return false
		if region(f.source)!=f.zone or not World.enters(self,id,int(f.zone),d.world):return false
		if f.has("ocean"):
			if not Ocean.valid(f):return false
		elif f.has("passage"):
			if projects==null or [int(f.source),int(f.to)] not in Canals.SERVICE.get(int(f.zone),[]):return false
			var launched:=int(f.departure)+int(d.start)
			var flag:=Canals.passage(int(f.source),int(f.to),projects.active_mask(launched))
			if flag==0 or f.passage!=flag:return false
			f.passage=flag
		elif region(f.to)!=f.zone and (not Stations.serves(int(f.source),int(f.to)) or not World.enters(self,id,region(f.to),d.world)):return false
		if f.ready>d.day and d.hires.has(f.captain):return false
		if f.has("trade"):
			if legacy or f.has("old_contract") or not Exchange.valid_cargo(self,d,f):return false
		else:
			if not legacy and f.get("old_contract")!=true:return false
			if not f.has("freight"):Raids.load_freight(self,f)
			if not Raids.valid_freight(f):return false
			f.old_contract=true
	if not legacy and not Books.valid(self,d):return false
	if d.has("cycles"):
		if not d.cycles is Dictionary or d.cycles.size()>firms.size():return false
		for id in d.cycles:
			if not firms.has(id) or not _num(d.cycles[id],999) or d.cycles[id]<1:return false
			d.cycles[id]=int(d.cycles[id])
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
	if not OldHull.valid(self,d) or not Rival.valid(self,d) or not Stations.restore(self,d):return false
	if not Surrender.valid_links(self,d) or not Showdown.validate(self,d):return false
	state=d.duplicate(true)
	state.erase("presidents")
	introductions.clear()
	if not state.has("sales"):import_legacy_scores()
	if legacy:Books.init(self)
	Stations.sync_captains(self)
	_remember_world_fields(original_world)
	return true

const BRANCH_NAMES := {
	"pt":[0,["迪奥戈","贡萨洛","鲁伊","费尔南","洛伦索","阿尔瓦罗"],["阿维拉","蒙泰罗","塞拉","科斯塔","马托斯","阿布雷乌"]],
	"es":[1,["迭戈","托雷斯","阿隆索","埃斯特班","加西亚","罗德里戈"],["索里亚","桑切斯","莱昂","卡雷拉","奥尔特加","罗萨莱斯"]],
	"ot":[2,["哈桑","萨迪克","伊利亚斯","穆拉特","奥斯曼","尤素夫"],["卡亚","德米尔","伊南","阿克苏","巴尔塔","萨里"]],
	"en":[3,["埃德蒙","休","理查","吉尔斯","马丁","沃尔特"],["霍尔特","韦伯","布鲁克","阿什","兰利","费舍尔"]],
	"it":[4,["托马索","马泰奥","达里奥","卢卡","雷纳托","维托"],["贝利尼","罗西","巴尔迪","莫罗","里瓦","科隆博"]],
	"nl":[5,["彼得","尤斯特","德克","亨德里克","扬","西蒙"],["范莱顿","德弗里斯","范达伦","德维特","范霍恩","范德梅尔"]],
	"ming":[0,["沈","顾","陆","徐","陈","周"],["承舟","子衡","伯清","海平","景和","文远"]],
	"jp":[1,["松浦","村上","小西","安宅","田中","佐伯"],["清次郎","宗吉","彦兵卫","忠久","直之","源八"]]
}

# The first two hired captains keep their original names, portraits and skill rolls.
# The later three draw from a separate pool of family names (given names in Asia).
const EXTRA_NAMES:={
	"pt":["丰塞卡","佩雷拉","卡瓦略"], "es":["鲁伊斯","维加","梅迪纳"],
	"ot":["阿尔斯兰","耶尔马兹","艾登"], "en":["韦斯特","柯林斯","里德"],
	"it":["法布里","曼奇尼","孔蒂"], "nl":["范迪克","德容","博斯"],
	"ming":["安澜","廷显","守义"], "jp":["正信","隆之","秀政"]
}

func extra_captain(id:String,index:int)->Dictionary:
	if not firms.has(id) or index<2 or index>FLEET_CAPACITY:return {}
	var firm:Dictionary = firms[id]
	var pool:Array = BRANCH_NAMES[firm.flag]
	var key := "branch_%s_%d"%[id,index]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([company_seed,key])
	var company := id.get_slice("_",1).to_int()-1
	var slot := 2*company+index-2
	var first := posmod(slot+hash([company_seed,firm.flag]),6)
	var separator := "" if firm.flag in ["ming","jp"] else "·"
	var last:String = pool[2][rng.randi_range(0,5)]
	if index>=4:
		var names:Array=EXTRA_NAMES[firm.flag]
		last=names[posmod(company+index-4+hash([company_seed,firm.flag,"crew"]),names.size())]
	var full_name:String = pool[1][first]+separator+last
	var pilot := rng.randi_range(0,1)==0
	var navigation := rng.randi_range(30,38) if pilot else rng.randi_range(22,29)
	var combat := rng.randi_range(21,29) if pilot else rng.randi_range(30,38)
	var abilities := {
		"统率力":rng.randi_range(72,88),"航海术":navigation+50,
		"知识":rng.randi_range(64,86),"直觉":rng.randi_range(65,89),
		"勇气":rng.randi_range(72,90),"剑术":combat+50,
		"魅力":rng.randi_range(60,85),"运气":rng.randi_range(53,89)
	}
	# The atlas uses nine variation bits. Reserve distinct slots per company.
	var company_index:=firms.keys().find(id)
	var ordinal := 2*company_index+index-2
	if index>=4:ordinal=(index-2)*firms.size()+company_index
	var variation := posmod(hash([company_seed,"branch_face"])+ordinal*73,512)
	return {
		"id":key,"company":id,"name":full_name,"nation":firm.nation,"base_id":firm.home_id,
		"role":"船长","tier":"资深","age":rng.randi_range(29,53),
		"navigation":navigation,"combat":combat,"abilities":abilities,
		"skills":35 if pilot else 20,"specialties":["测量","制图","操帆"] if pilot else ["炮术","交涉"],
		"wage":5*roundi((navigation+combat+5)/2.0),"transfer":false,"proof":0,"backup_referrals":0,
		"face_code":0x8000 | (int(pool[0])<<12) | variation
	}

# The primary fleet's profit is the firm's spendable cash. Secondary profits
# are service records only. They are never added up again to fund purchases.
# The file format accepts the full roster even when the current buying
# limit has been lowered. A rules change can never confiscate a saved fleet.
const FLEET_CAPACITY:=8
var company_seed:int=-1

func fleet_limit()->int:
	return clampi(preload("res://voyage_rules.gd").integer("商会/purchase/max",8),1,FLEET_CAPACITY)

func fleet_price(n:int)->int:
	match n:
		2:return preload("res://voyage_rules.gd").integer("商会/purchase/cost2",16000)
		3:return preload("res://voyage_rules.gd").integer("商会/purchase/cost3",36000)
		4:return preload("res://voyage_rules.gd").integer("商会/purchase/cost4",72000)
		5:return preload("res://voyage_rules.gd").integer("商会/purchase/cost5",120000)
		6:return preload("res://voyage_rules.gd").integer("商会/purchase/cost6",200000)
		7:return preload("res://voyage_rules.gd").integer("商会/purchase/cost7",290000)
		8:return preload("res://voyage_rules.gd").integer("商会/purchase/cost8",430000)
	return 0

func owned_slots(id:String)->Array:
	if absorbed(id):return []
	var slots:=[id]
	for n in range(2,FLEET_CAPACITY+1):
		var key:=id+"@"+str(n)
		if not state.fleets.has(key):break
		slots.append(key)
	return slots

func fleet_upkeep(id:String)->int:
	return maxi(0,owned_slots(id).size()-1)*preload("res://voyage_rules.gd").integer("商会/purchase/upkeep",600)

# Wages are included in each voyage's net. Mooring and hull maintenance
# also apply to idle crews, once per period, before any new orders.
func _pay_fleet_upkeep()->void:
	for id in firms:
		if not state.fleets.has(id+"@2"):continue
		Books.debit(self,id,fleet_upkeep(id),"upkeep")

func install_captain(id:String,n:int)->String:
	if not firms.has(id) or n<2 or n>FLEET_CAPACITY:return ""
	var who:="branch_"+id+"_"+str(n)
	if not registry.has(who):registry[who]=extra_captain(id,n)
	return who

func register_fleets(data:Dictionary)->bool:
	if not data.get("fleets") is Dictionary or data.fleets.size()>firms.size()*FLEET_CAPACITY:return false
	var crews:={}
	for slot in data.fleets:
		if not slot is String or not data.fleets[slot] is Dictionary:return false
		if firms.has(slot):continue
		var owner:String=slot.get_slice("@",0)
		if not firms.has(owner) or not data.fleets.has(owner):return false
		var n:=int(slot.get_slice("@",1))
		if n<2 or n>FLEET_CAPACITY or slot!=owner+"@"+str(n):return false
		if n>2 and not data.fleets.has(owner+"@"+str(n-1)):return false
		var captain:=extra_captain(owner,n)
		if data.fleets[slot].get("captain",captain.id)!=captain.id:return false
		crews[captain.id]=captain
	# Restoring a different campaign into a reused board also changes its seed.
	for who in registry.keys():
		if who.begins_with("branch_"):registry.erase(who)
	registry.merge(crews)
	return true

func invest_in_fleets(notes:Array)->void:
	Stations.invest(self,notes)

func pull_out(id:String,z:int)->bool:
	return Stations.withdraw(self,id,z)

func bid_slots(id:String,z:int)->Array:
	return Stations.idle(self,id,z)
