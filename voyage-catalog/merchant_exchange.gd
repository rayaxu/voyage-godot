extends RefCounted
## Real NPC trade. Quotes are read-only. Only an accepted sailing pays and
## touches the market. At the other end the factors must obtain fresh quotes.
const Books=preload("res://merchant_accounts.gd")
const Rules=preload("res://voyage_rules.gd")
const LIMIT:=120
# Capital at risk per purchase, relative emphasis on sales rather than margin.
const STYLE:={
	"守成":[48,0.02],"争雄":[64,0.16],"逐利":[78,0.0],"开拓":[63,0.04],"称霸":[73,0.12]
}

# Coastal shuttles surveyed on the ordinary 2 x 2 water mask. Keep quest and
# expedition tables unchanged; use the very same path for costs and movement.
const COASTAL:={
	8:[[60,63],[62,63]],
	9:[[67,68],[67,144]],
	10:[[78,80],[74,77]],
	12:[[88,134],[84,88],[96,143],[133,143],[87,134]],
	13:[[130,135],[131,132],[132,139],[135,137],[136,137],[135,138],[95,140]],
}

static func local_lanes(b,z:int)->Array:
	var base:Array=b.Data.data.lanes[z]
	if not COASTAL.has(z):return base
	var result:=base.duplicate()
	for pair in COASTAL[z]:
		var path:Array=b.World.Living.Tracks.data["%d-%d"%pair]
		result.append({"source":pair[0],"to":pair[1],"distance":path.size()-1})
	return result

static func tariff_free()->bool:
	return Rules.integer("商会/trade/permit",1)==1

static func quotes(b,src:int,dst:int)->Array:
	var offers:Array=[]
	var ca:=int(b.economy.port_state(src).commerce)
	var cb:=int(b.economy.port_state(dst).commerce)
	for key in b.Raids.Registry.rules.data.ports[src].offers:
		var good:=int(key)
		if good==44:continue # Regular civilian merchants do not traffic in weapons.
		var ask:=int(b.rates.price(src,good,true,ca,tariff_free()))
		if ask<=0:continue
		var bid:=int(b.rates.price(dst,good,false,cb,false))
		if bid<=ask:continue
		# A port already awash with this cargo will take smaller lots.
		# This changes the order size only. Both counters still quote the
		# actual prices at their respective dates, even if the trade loses.
		var index:=int(b.rates.percent(dst,good))
		var caution:=Rules.integer("商会/trade/caution",2)
		offers.append([good,ask,bid,clampi(100-maxi(0,100-index)*caution,20,100)])
	return offers

static func capacity(design:Dictionary,ships:int)->int:
	return maxi(0,mini(Rules.integer("商会/trade/limit",LIMIT),ships*mini(int(design.hold)-10,floori(int(design.hold)*0.60))))

static func select(offers:Array,cash:int,space:int,kind:String,distance:int)->Dictionary:
	var style:Array=STYLE[kind]
	# Limit the value entrusted to one captain. Wealth buys more ships,
	# not an unlimited speculative position on any one commodity.
	var parcel:=Rules.integer("商会/trade/parcel",3200)
	var risk:=mini(Rules.integer("商会/trade/risk",14500),parcel+distance*Rules.integer("商会/trade/haul",22))
	var budget:=mini(risk,floori(float(cash)*int(style[0])/100.0))
	var best:={}
	var weight:=0.0
	for offer in offers:
		var ask:=int(offer[1])
		var bid:=int(offer[2])
		var units:=mini(space,floori(float(budget)/ask))
		if offer.size()>3:units=floori(units*int(offer[3])/100.0)
		if units<=0:continue
		var value:float=units*(bid-ask+bid*float(style[1]))
		if kind=="守成":value*=0.7+minf(0.6,float(bid-ask)/ask)
		if value<=weight:continue
		weight=value
		best={"good":int(offer[0]),"units":units,"ask":ask,"cost":ask*units,"sale":bid*units,"gain":units*(bid-ask)}
	return best

static func costs(b,id:String,z:int,captain:Dictionary,design:Dictionary,distance:int,size:Dictionary)->Dictionary:
	var speed:=float(b._dispatch_speed(captain,design))*1.55
	var days:=1+ceili(distance/speed)
	var back:=1+ceili(distance/(speed*(1.15 if design.perk=="home" else 1.0)))
	var span:=days+back
	# The command ship uses the design complement. Each smaller accompanying
	# trader pays for its own hands, provisions and hull, even in ballast.
	var auxiliary:=maxi(0,int(size.traders)-1)
	var crew:=maxi(6,int(design.min_crew))+auxiliary*Rules.integer("商会/trade/hands",6)
	var stores:=ceili(span*crew*Rules.integer("商会/trade/stores",25)/100.0)
	var wages:=ceili(span*(float(captain.wage)+crew*2)/30.0)
	var hull:=ceili((2.0+auxiliary)*distance*Rules.integer("商会/trade/repair",30)/100.0)
	var escorts:=int(b.World.guards(b,id,z))
	var guards:=span*(escorts*Rules.integer("商会/trade/guard",8)+int(size.escorts)*Rules.integer("商会/trade/escort",2))
	return {"days":days,"back":back,"stores":stores,"wages":wages,"hull":hull,"guards":guards,"contested":escorts>0,"total":stores+wages+hull+guards}

static func preview(b,id:String,z:int,captain:Dictionary,design:Dictionary,lane:Dictionary,prices:Array,size:Dictionary,available:=-1)->Dictionary:
	var cash:=Books.free_cash(b,id) if available<0 else available
	var cost:=costs(b,id,z,captain,design,int(lane.distance),size)
	var purse:=clampi(20+int(cost.days)*5,35,380)
	var free:=cash-int(cost.total)-purse
	var cap:=capacity(design,size.traders)
	if free<=0 or cap<=0:return {}
	var kind:String=b.policy(id)
	var first:=select(prices[0],free,cap,kind,lane.distance)
	var outward:=int(first.get("gain",0))
	# Forecast only. The return purchase is deliberately not reserved or filled.
	var back:=select(prices[1],free+outward,cap,kind,lane.distance)
	var home:=int(back.get("gain",0))
	var delay:=int(cost.days)+int(cost.back)
	var value:=float(outward+home)-int(cost.total)
	var sales:=int(first.get("sale",0))+int(back.get("sale",0))
	# A ballast leg to a rich supply port is useful, but only at a margin
	# that can withstand a change of price before reaching the supplier.
	if first.is_empty():value-=home*0.18
	if value<=0.0:return {}
	var weight:=value+sales*float(STYLE[kind][1])
	var per_day:=weight/delay
	var contested:bool=cost.contested
	var score:=11.0*log(1.0+per_day)
	match kind:
		"守成":score-=minf(27.0,delay*0.52)+int(contested)*14.0
		"逐利":score+=7.0*log(1.0+per_day/120.0)
		"争雄":score+=5.0*log(1.0+float(sales)/(delay*1200.0))
		"开拓":score+=30.0 if lane.has("ocean") or lane.has("passage") else minf(10.0,delay*0.28)
		"称霸":score+=10.0 if contested else 0.0
	return {"size":size,"order":first,"inbound":int(back.get("sale",0)),"cost":cost,"purse":purse,"score":score,"earnings":value/delay}

static func prospects(b,id:String,z:int)->float:
	if b.rates==null or b.economy==null:return 0.0
	var best:=0.0
	for lane in local_lanes(b,z):
		var p:=[quotes(b,lane.source,lane.to),quotes(b,lane.to,lane.source)]
		var quote:=preview(b,id,z,b.president(id),b.Ships.entries[b.firms[id].ship],lane,p,b.Raids.muster(b,id,z,b.state.fleets[id]))
		best=maxf(best,float(quote.get("earnings",0.0)))
	return best

static func tender(b,z:int,tick:int,private_run:bool,eligible:Array,mask:int,crossing:Dictionary)->bool:
	var choices:=offers_for(b,z,tick,private_run,eligible,mask,crossing)
	if choices.is_empty():return false
	var best:Dictionary=choices[0]
	for item in choices:
		if item.score>best.score:best=item
	return launch(b,z,best,private_run)

# Private local sailings alternate with the regional exchange auction.
# A firm with an idle foreign fleet need not wait for headquarters to return.
static func initiative(b,tick:int)->void:
	for turn in b.Data.data.regions.size():
		var z:=posmod(turn+tick,b.Data.data.regions.size())
		if b.state.batch.has(str(z)):continue
		var list:=offers_for(b,z,tick,false,[],0,{})
		list.sort_custom(func(a,c):return a.score>c.score)
		var loaded:={}
		var available:=clampi(ceili(b.Data.data.regions[z].ports.size()/3.0),2,4)
		# Independent cargoes compete for a berth in each port. On crowded
		# coasts distribute spare capacity to a waiting port before it starves.
		if list.size()>available:available=mini(6,available+floori(float(list.size()-available+1)/2.0))
		for offer in list:
			if loaded.size()>=available:break
			if loaded.has(offer.lane.source):continue
			if launch(b,z,offer,true):loaded[offer.lane.source]=true

# The same advertised prices are available to all bidders. In a market
# controlled by a single trading house, a challenger favours profitable
# orders with genuine turnover there, not an artificial share transfer.
static func prize(b,markets:Dictionary,z:int,id:String,disposition:String,receipts:int)->float:
	if receipts<=0 or b.state.day<180:return 0.0
	if not markets.has(z):
		var k:=str(z)
		var sales:Dictionary=b.state.scores.get(k,{})
		var total:int=int(b.local_market(z))+int(b.market_sum(sales))+int(b.state.get("vacated",{}).get(k,0))
		var top:=0
		var firm:=""
		for name in sales:
			if int(sales[name])>top:
				firm=str(name)
				top=int(sales[name])
		var threshold:=Rules.integer("商会/overseas/attract",40)
		var draw:=clampf((100.0*top/maxi(1,total)-threshold)/15.0,0.0,1.0)
		markets[z]=[firm,draw*Rules.integer("商会/overseas/contest",100)/100.0]
	var front:Array=markets[z]
	if front[0]==id or front[1]<=0.0:return 0.0
	var strategy:=float({"开拓":1.05,"称霸":1.3,"争雄":1.2,"逐利":0.72,"守成":0.45}[disposition])
	return minf(54.0,float(front[1])*strategy*(8.0+minf(27.0,receipts/480.0)))

static func offers_for(b,z:int,tick:int,private_run:bool,eligible:Array,mask:int,crossing:Dictionary,banned:Dictionary={},called:Dictionary={})->Array:
	if b.economy==null or b.rates==null or not b.state.has("trade"):return []
	var forced:Dictionary=b.Canals.lane(z,tick,mask) if crossing.is_empty() else crossing
	var ids:Array=b.entrants(z) if eligible.is_empty() else eligible
	var results:=[]
	var prices:={}
	var markets:={}
	var traffic:={}
	var departed:={}
	var busy:={}
	for moving in b.state.fleets.values():
		if moving.get("zone",-1)!=z or moving.ready<=b.state.day:continue
		var dest:=int(moving.to)
		busy.get_or_add(moving.id,{})[dest]=true
		if not moving.paid:
			traffic[dest]=int(traffic.get(dest,0))+1
			if int(moving.departure)==int(b.state.day):departed[Vector2i(moving.source,dest)]=true
	for id in ids:
		if not b.firms.has(id) or b.absorbed(id) or called.has(id):continue
		var pool:Array=b.bid_slots(id,z)
		if pool.is_empty():continue
		var design:Dictionary=b.Ships.entries[b.firms[id].ship]
		var flag:=int(b.Raids.FLAGS.find(b.firms[id].flag))
		var priority:=float(b.World.bonus(b,id,z))
		if not private_run:priority+=float(b.local_priority(id,z))
		var kind:String=b.policy(id)
		for slot in pool:
			var fleet:Dictionary=b.state.fleets[slot]
			var lanes:Array=b.Stations.routes(b,slot,z,forced)
			if lanes.is_empty():continue
			var a:int=b.state.docks[slot]
			var size:Dictionary=b.Raids.muster(b,id,z,fleet)
			var who:Dictionary=b._dispatch_captain(id,fleet,a,design) if slot==id else b.registry[b.install_captain(id,int(str(slot).get_slice("@",1)))]
			if who.is_empty():continue
			var best:={}
			var high:=-INF
			var blocked:Dictionary=busy.get(id,{})
			var initial:bool=b.state.day==0 and fleet.trips==0
			for i in lanes.size():
				var lane:Dictionary=lanes[posmod(i+tick+z,lanes.size())]
				var c:=int(lane.to)
				var key:=Vector2i(a,c)
				if blocked.has(c) or banned.has(c) or departed.has(key):continue
				var dest:=int(b.region(c))
				if forced.is_empty() and z!=dest:
					if not b.World.enters(b,id,dest,b.state.world):continue
					if int(b.World.office_at(b.state.world,id,dest).get("quiet",0))>=2:continue
				if not b.state.world.wars.is_empty() and (b.World.Wars.fighting(b,flag,int(b.economy.port_state(c).owner)) or b.World.Wars.fighting(b,flag,int(b.economy.port_state(a).owner))):continue
				if not prices.has(key):prices[key]=[quotes(b,a,c),quotes(b,c,a)]
				if prices[key][0].is_empty() and prices[key][1].is_empty():continue
				var plan:=preview(b,id,z,who,design,lane,prices[key],size)
				if plan.is_empty():continue
				var wait:=maxi(0,int(b.state.day)-int(fleet.ready))
				var bid:=float(plan.score)+priority+minf(wait,180)*0.76
				if initial and not plan.order.is_empty():bid+=200.0
				if not private_run and wait>=18:bid+=42.0+minf(45.0,wait-18)
				if b.firms[id].home_id==a:bid+=5.0
				elif kind=="开拓":bid+=8.0
				if z==dest and kind in ["争雄","守成"]:bid+=8.0
				if not initial and plan.earnings>0 and kind in ["争雄","称霸"] and z==dest:
					# Prize the value of actual cargo delivered locally.
					bid+=minf(22.0,float(plan.order.get("sale",0))/750.0)
				if z!=dest and kind=="开拓":bid+=4.0
				if slot!=id and int(fleet.trips)==0:bid+=24.0
				if forced.is_empty():
					bid-=float(traffic.get(c,0))*5.0
					var outward:=int(plan.order.get("sale",0))
					if z==dest:bid+=prize(b,markets,z,id,kind,outward+int(plan.inbound))
					else:bid+=maxf(prize(b,markets,z,id,kind,int(plan.inbound)),prize(b,markets,dest,id,kind,outward))
				if bid<=high:continue
				high=bid
				best={"slot":slot,"id":id,"captain":who.id,"plan":plan,"lane":lane,"score":bid,"zone":z}
			if not best.is_empty():results.append(best)
	return results

static func buy(b,f:Dictionary,port:int,order:Dictionary)->bool:
	if order.is_empty():return false
	var good:=int(order.good)
	var units:=int(order.units)
	var commerce:=int(b.economy.port_state(port).commerce)
	var ask:=int(b.rates.price(port,good,true,commerce,tariff_free()))
	var design:Dictionary=b.Ships.entries[b.firms[f.id].ship]
	if ask<=0 or ask!=order.ask or units<=0 or units>capacity(design,f.trade.traders):return false
	var purse:=mini(Books.free_cash(b,f.id),int(order.get("cost",ask*units)))
	if ask*units>purse or f.freight.units>0:return false
	var room:=capacity(design,1)
	var lots:=[]
	var held:=0
	# A second hull sees the first one's price move. If the specialty is
	# withdrawn or the remaining budget runs out, leave the rest on shore.
	for n in int(f.trade.traders):
		if held>=units:break
		if n>0:ask=int(b.rates.price(port,good,true,commerce,tariff_free()))
		if ask<=0:break
		var count:=mini(mini(room,units-held),floori(float(purse)/ask))
		if count<=0:break
		if tariff_free():
			var full:=int(b.rates.price(port,good,true,commerce,false))
			b.state.trade[f.id].tax_saved+=maxi(0,full-ask)*count
		Books.debit(b,f.id,ask*count,"buys")
		b.rates.record_trade(port,good,true,count,ask,commerce)
		purse-=ask*count
		held+=count
		lots.append([count,ask])
	if held==0:return false
	if lots.size()>1:f.trade.lots=lots
	f.trade.buy=lots[0][1]
	f.freight.good=good
	f.freight.units=held
	b.state.trade[f.id].loads+=1
	if f.paid:b.state.trade[f.id].returns+=1
	return true

static func launch(b,z:int,best:Dictionary,private_run:bool)->bool:
	var id:String=best.id
	var slot:String=best.slot
	var lane:Dictionary=best.lane
	var plan:Dictionary=best.plan
	var old:Dictionary=b.state.fleets[slot]
	if old.ready>b.state.day or b.state.docks[slot]!=lane.source or b.state.recall.has(slot):return false
	var cost:Dictionary=plan.cost
	var day:=int(b.state.day)
	var due:=day+int(cost.days)
	var f:={"id":id,"zone":z,"captain":best.captain,"departure":day,"due":due,"ready":due+int(cost.back),
		"net":0,"source":int(lane.source),"to":int(lane.to),"trips":old.trips,"paid":false,"private_run":private_run,
		"freight":{"good":-1,"units":0,"purse":plan.purse},"engaged":false,
		"trade":{"distance":int(lane.distance),"traders":int(plan.size.traders),"tier":int(plan.size.tier),"escorts":int(plan.size.escorts),
			"buy":0,"spent":int(cost.total),"result":-int(cost.total),"loss":0}}
	if slot!=id:f.slot=slot
	if lane.has("ocean"):f.ocean=lane.ocean
	if lane.has("passage"):f.passage=lane.passage
	if int(cost.total)+int(plan.purse)+int(plan.order.get("cost",0))>Books.free_cash(b,id):return false
	if not plan.order.is_empty() and not buy(b,f,f.source,plan.order):return false
	for category in ["stores","wages","hull","guards"]:Books.debit(b,id,cost[category],category)
	Books.debit(b,id,plan.purse,"")
	f.profit=old.profit
	b.state.fleets[slot]=f
	var q:Dictionary=b.state.trade[id]
	q.sailings+=1
	if f.freight.units==0:q.empty_out+=1
	if f.has("ocean"):q.ocean+=1
	if slot==id:b.OldHull.assign(b,f)
	return true

static func sell(b,f:Dictionary,port:int)->void:
	var count:=int(f.freight.units)
	if count<=0:return
	var good:=int(f.freight.good)
	var commerce:=int(b.economy.port_state(port).commerce)
	var amount:=0
	var basis:=0
	var q:Dictionary=b.state.trade[f.id]
	var receipts:Array=f.trade.get("lots",[[count,f.trade.buy]])
	for lot in receipts:
		var bid:=int(b.rates.price(port,good,false,commerce,false))
		var units:=int(lot[0])
		var basis_here:=units*int(lot[1])
		if bid<=0:
			q.lost+=basis_here
			f.trade.result-=basis_here
			f.trade.loss+=basis_here
			continue
		basis+=basis_here
		amount+=units*bid
		q.units+=units
		b.rates.record_trade(port,good,false,units,bid,commerce)
	f.trade.erase("lots")
	Books.credit(b,f.id,amount,"revenue")
	q.cogs+=basis
	f.trade.result+=amount-basis
	b.record_sale(port,f.id,amount)
	var zone:=int(b.region(port))
	var outbound:=ceili(int(f.trade.spent)*float(f.due-f.departure)/float(f.ready-f.departure))
	var expense:=int(f.trade.spent)-outbound if f.paid else outbound
	var margin:=amount-basis-expense-int(f.trade.loss)
	if margin>0 and not f.engaged and b.state.chairs.get(str(zone),"")==f.id:
		var rebate:=roundi(margin*float(b.chair_relief())/100.0)
		if rebate>0:
			Books.credit(b,f.id,rebate,"rebate")
			f.trade.result+=rebate
			b.chair_income.emit(f.id,zone,margin,rebate)
	var office:Dictionary=b.World.office_at(b.state.world,f.id,zone)
	if amount>0 and not office.is_empty():office.calls=mini(90,int(office.calls)+1)
	if amount>0 and zone==12:b.Voyage.Rare.Passages.landing(b,f,port)
	f.freight.good=-1
	f.freight.units=0
	f.trade.buy=0

static func call_at(b,f:Dictionary)->void:
	sell(b,f,int(f.to))
	f.paid=true
	f.trade.loss=0
	var prices:=quotes(b,f.to,f.source)
	var design:Dictionary=b.Ships.entries[b.firms[f.id].ship]
	var order:=select(prices,Books.free_cash(b,f.id),capacity(design,f.trade.traders),b.policy(f.id),int(f.trade.distance))
	if not buy(b,f,int(f.to),order):b.state.trade[f.id].empty_back+=1
	b._update_rights(f.zone,f.id)

static func return_home(b,f:Dictionary)->void:
	sell(b,f,int(f.source))
	Books.credit(b,f.id,int(f.freight.purse),"")
	f.freight.purse=0
	f.trips+=1
	f.net=maxi(0,int(f.trade.result))
	if f.net>0:
		var cycles:Dictionary=b.state.get_or_add("cycles",{})
		cycles[f.id]=mini(999,int(cycles.get(f.id,0))+1)
	if int(f.trade.result)<0:b.state.trade[f.id].losses+=1
	if f.has("slot"):f.profit=clampi(int(f.profit)+int(f.trade.result),0,2147483647)
	b.World.Growth.arrive(b,f)
	b._update_rights(f.zone,f.id)

static func valid_cargo(b,d:Dictionary,f:Dictionary)->bool:
	if not f.get("engaged") is bool or not f.get("freight") is Dictionary or not f.trade is Dictionary:return false
	var lot:Dictionary=f.freight
	var detail:Dictionary=f.trade
	if lot.size()!=3 or detail.size()!=8+int(detail.has("lots")):return false
	for key in ["distance","traders","tier","escorts"]:
		if not b._num(detail.get(key),{"distance":10000,"traders":12,"tier":4,"escorts":8}[key]):return false
		detail[key]=int(detail[key])
	if detail.distance<1 or detail.traders<1:return false
	for k in ["buy","spent","loss"]:
		if not b._num(detail.get(k),Books.MAX_BOOK):return false
		detail[k]=int(detail[k])
	var net:Variant=detail.get("result")
	if not (net is int or net is float) or not is_finite(net) or absf(net)>Books.MAX_BOOK or net!=int(net):return false
	detail.result=int(net)
	if not b._num(lot.get("units"),LIMIT) or not b._num(lot.get("purse"),380):return false
	if not b._num(lot.get("good"),b.Markets.data.names.size()-1) and lot.get("good")!=-1:return false
	for key in lot:lot[key]=int(lot[key])
	if detail.has("lots"):
		if not detail.lots is Array or detail.lots.size()<2 or detail.lots.size()>detail.traders:return false
		var loaded:=0
		for part in detail.lots:
			if not part is Array or part.size()!=2:return false
			if not b._num(part[0],LIMIT) or not b._num(part[1],Books.MAX_BOOK) or part[0]<1 or part[1]<1:return false
			part[0]=int(part[0])
			part[1]=int(part[1])
			loaded+=part[0]
		if loaded!=lot.units or int(detail.lots[0][1])!=detail.buy:return false
	if f.ready<=d.day:return lot.units==0 and lot.good==-1 and detail.buy==0 and lot.purse==0
	if lot.purse<35:return false
	if lot.units==0:return detail.buy==0 and lot.good==-1
	if lot.good<0 or lot.good==44 or detail.buy<=0:return false
	var port:=int(f.to if f.paid else f.source)
	return b.Raids.Registry.rules.data.ports[port].offers.has(str(lot.good))
