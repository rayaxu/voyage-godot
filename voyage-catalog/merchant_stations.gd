extends RefCounted
## A charter permits selling in a district. Only a staffed, paid factory
## or a headquarters can actually dispatch a ship. All stations share cash.
const Atlas = preload("res://data/merchant_depots.json")
const Rules = preload("res://voyage_rules.gd")
static var _lanes:={}
static var _crossings:={}

static func ports(z:int)->Array:
	return Atlas.data.depots[z]

static func lanes(port:int)->Array:
	if not _lanes.has(port):
		var list:=[]
		for pair in Atlas.data.services.get(str(port),[]):
			list.append({"source":port,"to":int(pair[0]),"distance":int(pair[1])})
		_lanes[port]=list
	return _lanes[port]

static func serves(port:int,dest:int)->bool:
	for lane in lanes(port):
		if lane.to==dest:return true
	return false

static func listed(b,id:String,z:int)->bool:
	return z in b.firms[id].regions or float(z) in b.firms[id].regions

static func port_options(b,id:String)->Array:
	var result:=[]
	for z in b.firms[id].regions:
		for p in ports(int(z)):result.append(int(p))
	return result

static func assign(b,id:String,port:int)->void:
	var f:Dictionary=b.firms[id]
	f.home_id=port
	f.home=b.Map.data[port].name
	for who in b.registry.values():
		if who.company==id:who.base_id=port

static func set_homes(b)->void:
	var used:={}
	var chosen:={}
	for id in b.firms:
		var port:=Rules.integer("商会/headports/"+id,int(b.firms[id].home_id))
		# A conflicting external preset fails as a whole, never swap half a pair.
		if used.has(port) or not port in port_options(b,id):return
		used[port]=true
		chosen[id]=port
	for id in chosen:assign(b,id,chosen[id])

static func start(b)->void:
	b.state.docks={}
	b.state.recall={}
	b.state.station_version=1
	set_homes(b)
	for id in b.firms:b.state.docks[id]=int(b.firms[id].home_id)
	for id in b.firms:
		b._dispatch(b.region(b.state.docks[id]),0,true,[id])

static func home(b,id:String)->int:
	return int(b.state.get("docks",{}).get(id,b.firms[id].home_id))

static func fleet_port(b,slot:String)->int:
	return int(b.state.docks[slot])

static func routes(b,slot:String,z:int,forced:Dictionary)->Array:
	var a:=fleet_port(b,slot)
	if b.region(a)!=z:return []
	if forced.is_empty():return lanes(a)
	if a==int(forced.source):return [forced]
	if not forced.has("ocean"):return []
	var key:="%d:%s"%[a,forced.ocean]
	if not _crossings.has(key):
		_crossings[key]=[]
		for link in Atlas.data.connections[str(a)]:
			if int(link[0])!=int(forced.source):continue
			_crossings[key]=[{"source":a,"to":int(forced.to),"ocean":forced.ocean,"distance":int(forced.distance)+int(link[1])}]
	return _crossings[key]

static func count_at(b,id:String,port:int)->int:
	var n:=0
	for slot in b.owned_slots(id):n+=int(fleet_port(b,slot)==port)
	return n

static func idle(b,id:String,z:int)->Array:
	var office:Dictionary=b.World.office_at(b.state.world,id,z)
	if int(office.get("quiet",0))>=2:return []
	var by_port:={}
	var turnaround:=Rules.integer("商会/trade/turnaround",2)
	for slot in b.owned_slots(id):
		var port:=fleet_port(b,slot)
		if b.region(port)!=z or b.state.engagement.get("id","")==slot:continue
		var f:Dictionary=b.state.fleets[slot]
		if f.ready>b.state.day or b.state.recall.has(slot):continue
		if f.has("zone") and int(f.ready)+turnaround>int(b.state.day):continue
		# One ship per company wharf per call. Keep long-idle crews in rotation.
		if by_port.has(port):
			var first:Dictionary=b.state.fleets[by_port[port]]
			if (int(first.trips)==0 and f.trips>0) or (int(first.ready)<=int(f.ready) and (first.trips>0)==(f.trips>0)):continue
		by_port[port]=slot
	return by_port.values()

static func sync_captains(b)->void:
	for slot in b.state.docks:
		if "@" not in slot:continue
		var who:String=b.install_captain(slot.get_slice("@",0),int(slot.get_slice("@",1)))
		b.registry[who].base_id=int(b.state.docks[slot])

static func reposition(b,d:Dictionary,slot:String,source:int,destination:int)->void:
	var f:Dictionary=d.fleets[slot]
	var ready:=int(f.ready)
	if source!=destination:
		var distance:Vector2=b.Harbors.berth(destination)-b.Harbors.berth(source)
		distance.x=wrapf(distance.x,-1080,1080)
		var id:String=slot.get_slice("@",0)
		var design:Dictionary=b.Ships.entries[b.firms[id].ship]
		var delay:=1+ceili(distance.length()/maxf(1.0,float(design.fair)*1.55))
		ready=maxi(ready,int(d.day))+delay
	d.fleets[slot]={"ready":ready,"profit":int(f.profit),"trips":int(f.trips)}
	d.docks[slot]=destination
	d.recall.erase(slot)

static func settle(b)->void:
	if b.state.recall.is_empty():return
	for slot in b.state.recall.keys():
		if b.state.fleets[slot].ready>b.state.day or b.state.engagement.get("id","")==slot:continue
		reposition(b,b.state,slot,int(b.state.recall[slot]),fleet_port(b,slot))

static func withdraw(b,id:String,z:int)->bool:
	for slot in b.owned_slots(id):
		var f:Dictionary=b.state.fleets[slot]
		if b.region(fleet_port(b,slot))!=z and f.get("zone",-1)!=z and b.region(int(f.get("to",-1)))!=z:continue
		if f.ready>b.state.day or b.state.engagement.get("id","")==slot:return false
	for slot in b.owned_slots(id):
		var f:Dictionary=b.state.fleets[slot]
		var p:=fleet_port(b,slot)
		if b.region(p)==z:reposition(b,b.state,slot,p,home(b,id))
		elif f.get("zone",-1)==z or b.region(int(f.get("to",-1)))==z:reposition(b,b.state,slot,p,p)
	sync_captains(b)
	return true

# R16 and earlier saves have routes, not ownership of a berth. Keep signed
# itineraries including the return cargo through settlement. Rebase once.
static func restore(b,d:Dictionary)->bool:
	var migrating:=not d.has("docks") and not d.has("recall") and not d.has("station_version")
	if migrating:
		d.docks={}
		d.recall={}
		d.station_version=1
	else:
		if d.get("station_version")!=1 or not d.get("docks") is Dictionary or not d.get("recall") is Dictionary:return false
		if d.docks.size()!=d.fleets.size():return false
		for s in d.recall:
			if not d.fleets.has(s) or not b._num(d.recall[s],255):return false
	var used:={}
	for id in b.firms:
		if d.world.get("absorbed",{}).has(id):
			var home_port:int=d.world.absorbed[id].home
			if home_port not in port_options(b,id) or used.has(home_port) or d.docks.has(id):return false
			used[home_port]=true
			continue
		if not d.fleets.has(id) and not migrating:return false
		if migrating:
			if not d.fleets.has(id):d.fleets[id]={"ready":0,"profit":0,"trips":0}
			d.docks[id]=int(b.firms[id].home_id)
		if not b._num(d.docks.get(id),255):return false
		var root:=int(d.docks[id])
		if root not in port_options(b,id) or used.has(root):return false
		used[root]=true
		var branches:=[]
		for o in b.World.sites(d.world,id):
			if migrating:o.port=int(ports(int(o.zone))[0])
			if not b._num(o.get("port"),255) or b.region(int(o.port))!=o.zone or b.region(root)==o.zone:return false
			if not int(o.port) in ports(int(o.zone)) and not float(o.port) in ports(int(o.zone)):return false
			o.port=int(o.port)
			branches.append(o.port)
		for n in range(1,b.FLEET_CAPACITY+1):
			var slot:String=id if n==1 else id+"@"+str(n)
			if not d.fleets.has(slot):break
			var f:Dictionary=d.fleets[slot]
			if migrating and n>1:
				d.docks[slot]=int(branches[n-2]) if n-2<branches.size() else root
			if not b._num(d.docks.get(slot),255):return false
			var port:=int(d.docks[slot])
			if port!=root and port not in branches:return false
			d.docks[slot]=port
			var source:=int(f.get("source",port))
			if source!=port:
				if migrating:
					if f.ready>d.day:d.recall[slot]=source
					else:reposition(b,d,slot,source,port)
				elif d.recall.get(slot,-1)!=source or f.ready<=d.day:return false
			elif d.recall.has(slot):return false
	for id in b.firms:
		assign(b,id,int(d.docks[id]) if d.docks.has(id) else d.world.absorbed[id].home)
	return true

# Purchases spend only realized, unrestricted earnings. For a new branch
# the investment includes both the charter and the first working convoy.
static func readiness(b,id:String)->Dictionary:
	if b.absorbed(id):return {}
	var count:=int(b.owned_slots(id).size())
	if count>=b.fleet_limit() or b.World.Growth.rebuilding(b,id)>0:return {}
	var bank:Dictionary=b.state.fleets[id]
	var price:=int(b.fleet_price(count+1))
	var pace:=Rules.integer("商会/purchase/trips",6)
	var achieved:=Rules.integer("商会/purchase/achieved",4)
	var kind:String=b.policy(id)
	var reserve:=Rules.integer("商会/purchase/reserve",5500)
	var funds:=int(b.Books.investable(b,id,reserve*count))
	if funds<price or bank.trips<pace:return {}
	if count>1 and b.state.fleets[id+"@"+str(count)].trips<achieved:return {}
	var use_rate:=Rules.integer("商会/purchase/use",45)
	var appetite:=int({"开拓":-6,"称霸":-5,"逐利":0,"争雄":2,"守成":7}[kind])
	appetite-=Rules.integer("商会/investment/"+id,0)
	var service:float=float(b.state.trade[id].service)*100.0/(count*b.PERIOD)
	var surplus:=funds>=price*Rules.integer("商会/purchase/idle_gold",2)
	var needed:=clampi(use_rate+appetite-(6 if surplus else 0),0,100)
	# A solvent local merchant may have its main ship idle while waiting
	# for a public load. Do not require a second port before a second ship.
	if surplus and count<=2:needed=mini(needed,18 if count==1 else 31)
	# A short, profitable shuttle also ties up a berth for loading and
	# unloading. Credit the configured loading time per profitable round trip. A
	# congested home port justifies another base, not another idle hull.
	var credit:=Rules.integer("商会/purchase/turns",2)
	var cycles:=int(b.state.get("cycles",{}).get(id,0))
	var usage:=minf(100.0,service+100.0*credit*cycles/(count*b.PERIOD))
	if surplus and count in [2,3] and cycles>=count*2:needed=mini(needed,30)
	# A veteran pair squeezed into a single local counter can test a
	# chartered market. Both home ships stay put. The factory, third
	# fleet and initial load must still be financed by genuine earnings.
	var scout:=Rules.integer("商会/overseas/trial",24)
	var venture:bool=count==2 and scout>0 and bank.trips>=scout and not surplus and b.World.sites(b.state.world,id).is_empty() and count_at(b,id,home(b,id))==2
	if usage<needed:
		if not venture or cycles<2 or usage<mini(needed,30):return {}
	var base:=Rules.integer("商会/purchase/base",8)
	var peak:=0.0
	var footholds:=0
	var depth:=Rules.integer("商会/scale/depth",16)
	var fronts:=0
	var influence:=0.0
	for z in b.Data.data.regions.size():
		var sales:=int(b.state.scores.get(str(z),{}).get(id,0))
		if not sales:continue
		var share:float=100.0*sales/b.ranking(z).total
		peak=maxf(peak,share)
		influence+=share
		if share>=depth:fronts+=1
		if share>=base:footholds+=1
	var threshold:=Rules.integer("商会/purchase/p2",12) if count==1 else Rules.integer("商会/purchase/p3",20)
	venture=venture and peak>=base and (peak<threshold or usage<needed)
	if usage<needed and not venture:return {}
	if not venture and peak<threshold and (not surplus or (peak<base and count>=3)):return {}
	if count>=3 and footholds<2 and peak<32 and not surplus:return {}
	var overseas_only:=venture or (service<use_rate and count>1)
	if count>=4:
		# A fifth convoy needs repeat business in two markets. For a sixth,
		# only a stronger network, with efficient berths, can support the payroll.
		var scale:=Rules.integer("商会/scale/scale",74)
		var activity:=Rules.integer("商会/scale/expansion",50)
		if count>=6:
			var has_seat:=false
			for key in b.state.chairs:
				if b.state.chairs[key]==id and not b.state.grace.get(key,false):has_seat=true
			var limit:=Rules.integer("商会/scale/fronts",3)
			if not has_seat or fronts<limit:return {}
			if b.World.sites(b.state.world,id).filter(func(o):return o.established and o.quiet==0).size()<Rules.integer("商会/scale/sites",2):return {}
		var additional:=Rules.integer("商会/scale/step",19)*(count-4)
		if fronts<2 or influence<scale+additional:
			if not surplus or count>5 or peak<base:return {}
			# A wealthy but geographically dispersed firm can finance its
			# sixth convoy in an outport. Still require paying work, headroom
			# for a bad season and actual sales on at least two markets.
			if count==5:
				var floor_points:=Rules.integer("商会/scale/support",50)
				if floor_points==0 or footholds<2 or peak<threshold or influence<floor_points:return {}
			overseas_only=true
		var required:=clampi(activity+appetite+mini(6,3*(count-4)),0,100)
		if count==4 and overseas_only and surplus:required=mini(maxi(needed,42),required)
		if usage<required:return {}
		if service<required and count<=5:overseas_only=true
	return {"funds":funds,"price":price,"count":count,"util":service,"peak":peak,"surplus":surplus,"trial":venture,"bases":footholds,"overseas_only":overseas_only}

# Scout using the same inventory, prices, taxes and crew costs as the next
# voyage. Cache raw quotes only within a single, price-stable review.
static func outlook(b,id:String,port:int,quotes:Dictionary)->Dictionary:
	var z:=int(b.region(port))
	var design:Dictionary=b.Ships.entries[b.firms[id].ship]
	var size:Dictionary=b.Raids.muster(b,id,z,b.state.fleets[id])
	var flag:=int(b.Raids.FLAGS.find(b.firms[id].flag))
	var first:=0.0
	var second:=0.0
	var choices:=0
	for lane in lanes(port):
		var c:=int(lane.to)
		# A proposed post must have a business locally, even if its feeder is blocked.
		if b.region(c)!=z:continue
		if not b.state.world.wars.is_empty() and (b.World.Wars.fighting(b,flag,int(b.economy.port_state(c).owner)) or b.World.Wars.fighting(b,flag,int(b.economy.port_state(port).owner))):continue
		var key:=Vector2i(port,c)
		if not quotes.has(key):quotes[key]=[b.Exchange.quotes(b,port,c),b.Exchange.quotes(b,c,port)]
		var plan:Dictionary=b.Exchange.preview(b,id,z,b.president(id),design,lane,quotes[key],size)
		var value:=float(plan.get("earnings",0.0))
		if value<=0:continue
		choices+=1
		if value>first:
			second=first
			first=value
		else:second=maxf(second,value)
	return {"daily":first+0.40*second,"choices":choices}

static func open_site(b,p:Dictionary)->void:
	var w:Dictionary=b.state.world
	var row:={"zone":p.zone,"port":p.port,"origin":p.origin,"quiet":0,"calls":0,"established":false}
	if p.path.size()>1:row.path=p.path
	if p.has("link"):row.link=p.link
	if w.offices.has(p.id):w.get_or_add("branches",{}).get_or_add(p.id,{})[str(p.zone)]=row
	else:w.offices[p.id]=row
	b.Books.debit(b,p.id,p.fee,"offices")

# Sign the first profitable order before buying. If the proposed station
# sits behind an embargo, is already busy, or its margin has just vanished,
# another berth may win the same capital this quarter.
static func maiden(b,p:Dictionary,order:Dictionary)->Dictionary:
	var id:String=p.id
	var n:=int(order.count)+1
	var a:=int(p.port)
	var z:=int(p.zone)
	var flags:=int(b.Raids.FLAGS.find(b.firms[id].flag))
	var fighting:bool=not b.state.world.wars.is_empty()
	if fighting and b.World.Wars.fighting(b,flags,int(b.economy.port_state(a).owner)):return {}
	var busy:={}
	for f in b.state.fleets.values():
		if f.get("zone",-1)!=z or f.ready<=b.state.day:continue
		if f.id==id or (f.source==a and int(f.get("departure",-1))==b.state.day):busy[int(f.to)]=true
	var design:Dictionary=b.Ships.entries[b.firms[id].ship]
	var skipper:Dictionary=b.extra_captain(id,n)
	var size:Dictionary=b.Raids.muster(b,id,z,{"trips":0,"profit":0})
	var cash:=int(b.Books.free_cash(b,id))-int(p.fee)-int(order.price)
	var best:={}
	var high:=-INF
	for lane in lanes(a):
		var c:=int(lane.to)
		if busy.has(c) or b.region(c)!=z:continue
		if fighting and b.World.Wars.fighting(b,flags,int(b.economy.port_state(c).owner)):continue
		var prices:=[b.Exchange.quotes(b,a,c),b.Exchange.quotes(b,c,a)]
		var plan:Dictionary=b.Exchange.preview(b,id,z,skipper,design,lane,prices,size,cash)
		if plan.is_empty():continue
		var value:=float(plan.score)+(0.0 if plan.order.is_empty() else 25.0)
		if value<=high:continue
		high=value
		best={"slot":id+"@"+str(n),"id":id,"captain":skipper.id,"plan":plan,"lane":lane,"score":value,"zone":z}
	return best

static func buy(b,notes:Array,p:Dictionary,order:Dictionary)->bool:
	var charter:=maiden(b,p,order)
	if charter.is_empty():return false
	var n:=int(order.count)+1
	var id:String=p.id
	var slot:=id+"@"+str(n)
	var captain:String=b.install_captain(id,n)
	var port:=int(p.port)
	b.state.fleets[slot]={"ready":int(b.state.day),"profit":0,"trips":0}
	b.state.docks[slot]=port
	b.registry[captain].base_id=port
	# Quoted after deducting both capital expenses. The first cargo is
	# paid at the counter. No transfer of funds to another company account.
	if not b.Exchange.launch(b,int(p.zone),charter,true):
		b.state.docks.erase(slot)
		b.state.fleets.erase(slot)
		b.registry.erase(captain)
		return false
	if p.get("new_site",false):open_site(b,p)
	b.Books.debit(b,id,int(order.price),"ships")
	var action:="开埠，购置" if p.get("new_site",false) else "购置"
	notes.append("%s商会在%s的%s%s第%d舰队，聘%s领航，共支出 %d 金。"%[b.label(id),b.World.region(b,p.zone),b.Map.data[port].name,action,n,b.registry[captain].name,int(p.fee)+int(order.price)])
	return true

static func expansion(b,id:String,order:Dictionary,sites:Array,counts:Dictionary,berths:Dictionary,quotes:Dictionary)->Array:
	var offers:=[]
	if sites.size()>=Rules.integer("商会/overseas/sites",3) or int(b.state.world.get("rebuild_after",{}).get(id,0))>int(b.state.day):return offers
	if sites.any(func(o):return o.quiet>0 or not o.established):return offers
	var fee:=Rules.integer("商会/overseas/cost",1800)*(sites.size()+1)
	if order.funds<order.price+fee:return offers
	if b.home_pressure(id)>=b.World.home_crisis():
		if not order.trial and (not order.surplus or count_at(b,id,home(b,id))<2 or b.policy(id)=="守成"):return offers
	var kind:String=b.policy(id)
	var root:=int(b.region(home(b,id)))
	var sponsors:={}
	for base in b.firms[id].regions:
		var z:=int(base)
		if z!=root:sponsors[z]={"origin":root,"path":[root],"charter":true}
	for origin in [{"zone":root,"path":[]}]+sites:
		var path:Array=origin.get("path",[origin.get("origin",root)]).duplicate()
		if origin.has("link"):continue
		if listed(b,id,int(origin.zone)):path=[]
		path.append(int(origin.zone))
		for neighbor in b.World.NEIGHBORS[origin.zone]:
			if not sponsors.has(neighbor) and neighbor!=root and neighbor not in path:
				sponsors[neighbor]={"origin":int(origin.zone),"path":path,"charter":false}
	# A chartered crossing is also a possible overseas factory. The
	# company must already have undertaken a real ocean voyage.
	if int(b.state.trade[id].ocean)>0:
		for basin in b.Ocean.BASINS:
			for key in basin:
				var pair:Array=b.Ocean.TRACKS[key]
				if b.region(int(pair[0]))!=root:continue
				var other:=int(b.region(int(pair[1])))
				if not sponsors.has(other):sponsors[other]={"origin":root,"path":[root],"charter":false,"link":key}
	var per_zone:=Rules.integer("商会/overseas/competition",4)
	for z in sponsors:
		if int(counts.get(z,0))>=per_zone or not b.World.office_at(b.state.world,id,z).is_empty():continue
		var offer:Dictionary=sponsors[z]
		if order.trial and not offer.charter:continue
		var first:bool=sites.is_empty()
		if not offer.charter and first and order.peak<18.0 and not order.surplus:continue
		if kind=="守成" and not offer.charter and order.peak<32.0 and not order.surplus:continue
		var market:Dictionary=b.ranking(int(z))
		var top:=0.0
		var challengers:=0
		for other in market.scores:
			if other==id:continue
			var share:=100.0*int(market.scores[other])/maxi(int(market.total),1)
			if share>=12.0:challengers+=1
			top=maxf(top,share)
		# High sales dominated by one supplier attract competitors. A port
		# must still offer a profitable round trip and a berth to be considered.
		var market_size:=int(market.total)-int(b.local_market(z))
		var draw:=minf(1.0,market_size/450000.0)*clampf(top-32.0,0.0,36.0)
		var room:=clampf(1.40-0.25*challengers,0.4,1.0)
		var pressure:=float(Rules.integer("商会/overseas/contest",100))/100.0
		var contest:float=draw*room*pressure*float({"开拓":1.6,"称霸":2.2,"争雄":1.4,"逐利":0.9,"守成":0.30}[kind])
		var best:={}
		for index in ports(z):
			var p:=int(index)
			var margin:=outlook(b,id,p,quotes)
			if not margin.choices:continue
			var value:float=13.0*log(1.0+margin.daily)+margin.choices*2.0
			value+=minf(25.0,float(order.util)*0.25)+minf(20.0,0.35*float(order.peak))
			value+=12.0 if offer.charter else 0.0
			value+=9.0 if order.surplus else 0.0
			value-=int(berths.get(p,0))*30.0+int(counts.get(z,0))*9.0+sites.size()*13.0
			value+=contest
			if offer.charter and top>=40.0 and challengers<=2:value+=pressure*30.0
			match kind:
				"开拓":value+=38.0-top*0.2
				"称霸":value+=minf(22.0,top*0.5)
				"逐利":value+=minf(24.0,margin.daily/30.0)
				"争雄":value-=9.0
				"守成":value-=22.0
			if best.is_empty() or value>best.value:
				best={"id":id,"zone":int(z),"origin":offer.origin,"port":p,"value":value,"path":offer.path,"fee":fee,"new_site":true}
		if not best.is_empty():
			if offer.has("link"):best.link=offer.link
			offers.append(best)
	return offers

static func reinforce(b,id:String,order:Dictionary,sites:Array,quotes:Dictionary)->Dictionary:
	var best:={}
	var kind:String=b.policy(id)
	var root:=home(b,id)
	for site in [{"port":root,"quiet":0}]+sites:
		if int(site.quiet)>=2:continue
		var p:=int(site.port)
		var z:=int(b.region(p))
		var local:=count_at(b,id,p)
		if order.overseas_only and (p==root or local>=2):continue
		if order.overseas_only and order.count==4 and site.quiet==0 and local==1 and order.peak<20.0:continue
		if int(site.quiet)==1 and (not order.surplus or local>1):continue
		var margin:=outlook(b,id,p,quotes)
		if margin.choices<=local or local>=Rules.integer("商会/purchase/berths",3):continue
		var value:float=13.0*log(1.0+margin.daily)-local*22.0
		if p==root:
			value+=float(b.home_pressure(id))*0.6
			if kind in ["争雄","守成"]:value+=22.0
		if local==0:value+=60.0
		elif int(site.quiet)==1:value+=39.0
		elif p!=root and local<2:
			var market:Dictionary=b.ranking(z)
			var my_share:=100.0*int(market.scores.get(id,0))/maxi(int(market.total),1)
			var top:=0.0
			for score in market.scores.values():top=maxf(top,100.0*int(score)/maxi(int(market.total),1))
			if my_share>=5 and my_share<top and top>=35:
				value+=minf(44.0,(top-30.0)*1.25)*Rules.integer("商会/overseas/contest",100)/100.0
		if best.is_empty() or value>best.value:best={"id":id,"zone":z,"port":p,"value":value,"fee":0}
	return best

static func invest(b,notes:Array)->void:
	if b.economy==null or b.rates==null:return
	var orders:={}
	var offers:=[]
	var counts:={}
	var berths:={}
	var quotes:={}
	for slot in b.state.docks:
		var port:=fleet_port(b,slot)
		berths[port]=int(berths.get(port,0))+1
	for id in b.firms:
		for office in b.World.sites(b.state.world,id):
			counts[int(office.zone)]=int(counts.get(int(office.zone),0))+1
	for id in b.firms:
		var order:=readiness(b,id)
		if order.is_empty():continue
		orders[id]=order
		var sites:Array=b.World.sites(b.state.world,id)
		var local:=reinforce(b,id,order,sites,quotes)
		if not local.is_empty():offers.append(local)
		offers.append_array(expansion(b,id,order,sites,counts,berths,quotes))
	offers.sort_custom(func(a,c):return a.value>c.value if a.value!=c.value else a.id<c.id if a.id!=c.id else a.zone<c.zone)
	var budget:=Rules.integer("商会/overseas/openings",4)
	var visited:={}
	for p in offers:
		if not orders.has(p.id):continue
		if p.get("new_site",false):
			if visited.size()>=budget or visited.has(p.zone):continue
		if not buy(b,notes,p,orders[p.id]):continue
		if p.get("new_site",false):visited[p.zone]=true
		orders.erase(p.id)
