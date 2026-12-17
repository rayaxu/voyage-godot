extends RefCounted
## The merchant office retains the player's original hulls. Additional ships are
## purchased from local stock only out of realized and undistributed profit.
const Yard=preload("res://shipyard.gd")
const Risk=preload("res://convoy_risk.gd")
const COMPANIES=preload("res://data/merchant_companies.json")
const MAX_EXTRA=2

static func create(zone:int, wide:bool) -> Dictionary:
	return {"zone":zone,"wide":wide,"reserve":0,"spent":0,"contract":false,"next_job":0,"extra":[],
		"manifest":{},"ports":{},"last":"","score":0,"last_net":0}

static func name_of(zone:int) -> String:
	return COMPANIES.data.regions[zone].name

static func cargo(f: Dictionary) -> Dictionary:
	return f.branch.manifest if f.has("branch") else f.ship.cargo

static func extra_hold(f: Dictionary) -> int:
	var result:=0
	for vessel in f.get("branch",{}).get("extra",[]):
		result+=floori(0.6*int(vessel.fittings.layout.hold))
	return result

# A raid costs 15..30% of a shipment, halved and rounded up under escort.
# Estimation only. The real cargo loss is rolled at sea and capped per lot.
static func _expected(plan:Dictionary,hazard:Dictionary,escorted:bool)->float:
	var loss_fraction:=0.115 if escorted else 0.225
	return plan.profit-(plan.profit+plan.cost)*hazard.chance*loss_fraction/100.0

static func select_port(manager,game,f:Dictionary) -> Dictionary:
	var branch: Dictionary=f.branch
	var cap: int=manager.freight_limit(f.ship,f.hold)+extra_hold(f)
	var best: Dictionary={}
	var value:=-INF
	var home: int=f.home
	# An open canal links its trading districts for captains allowed to range abroad.
	# First pass considers the local circuit and that shortcut. Only a lack of
	# profitable local work can trigger the optional wider search.
	for pass_index in (2 if branch.wide else 1):
		for dest in manager.basins:
			if not manager.allowed(home,dest,game.canal_mask()):continue
			var local:bool=game.merchant_board.region(dest)==branch.zone or (branch.wide and manager.Canals.active(game,home,dest)!=0)
			if local!=(pass_index==0):continue
			if not manager._tradable(game,dest) or manager.days_at_sea(game,home,dest)<=0 or manager.days_at_sea(game,dest,home)<=0:continue
			var quote: Dictionary=manager._schedule(game,f,home,dest,false,cap,f.cash)
			if quote.plan.is_empty():continue
			var risk:=Risk.exposure(game,f.ship,f.officer,home,dest,quote.days,f.get("guard",{}).get("ship",{}))
			var expected:=_expected(quote.plan,risk,f.has("guard"))
			if expected<=0:continue
			# A good homeward cargo can make a modest outward sale worthwhile.
			# Value it conservatively. Only goods actually bought after unloading
			# affect the manifest, treasury and market indices.
			var return_cash:=int(f.cash)+floori(expected)
			var back:Dictionary=manager._schedule(game,f,dest,home,true,cap,return_cash)
			var returning:=0
			if not back.plan.is_empty():
				var hazard:=Risk.exposure(game,f.ship,f.officer,dest,home,back.days,f.get("guard",{}).get("ship",{}))
				returning=maxi(0,floori(_expected(back.plan,hazard,f.has("guard"))))
			# The return sale is still two legs away. Do not let it outweigh
			# a reliable local cargo just because of a temporary high quote.
			var score:float=(expected+0.35*returning)/(quote.days+back.days+2.0)
			if branch.ports.get(str(int(dest)), -10)>=f.voyages-1:score*=0.75
			if score<=value:continue
			value=score
			best=quote.merged({"port":dest,"risk":risk,"home_estimate":int(back.plan.get("profit",0)),"home_days":back.days,"home_good":int(back.plan.get("good",-1))})
		if not best.is_empty():break
	if best.is_empty():return _local_freight(manager,game,f,cap)
	return best

# Local carriage uses the client's goods. Post a one-coin deposit per box.
# Four coins per delivered box, no export credit and no fabricated market sale.
static func _local_freight(manager,game,f: Dictionary,cap:int) -> Dictionary:
	var board=game.merchant_board
	if board.state.day<f.branch.next_job:return {}
	var home:int=f.home
	var commerce:=int(game.economy.port_state(home).commerce)
	var goods:=[]
	for key in game.market_rates.RULES.data.ports[home].offers:
		var good:=int(key)
		if good!=44 and game.market_rates.price(home,good,true,commerce,false)>0:goods.append(good)
	if goods.is_empty():return {}
	var ports: Array=COMPANIES.data.regions[f.branch.zone].ports
	var tick:=floori(board.state.day/12.0)
	var boxes:=mini(60,cap)
	var rate:int=manager.pace(game,f,boxes)
	for step in ports.size():
		var port:=int(ports[(tick+step)%ports.size()].id)
		if not manager.allowed(home,port,game.canal_mask()) or not manager._tradable(game,port):continue
		var days:int=manager.days_at_sea(game,home,port,rate)
		var back:int=manager.days_at_sea(game,port,home,rate)
		var fee:int=manager.voyage_expense(days+back,f.ship.type)
		var earned:int=manager.client_fee(boxes,f.ship.type)
		if days<=0 or back<=0 or earned<=fee or f.cash<boxes+fee:continue
		var risk:=Risk.exposure(game,f.ship,f.officer,home,port,days,f.get("guard",{}).get("ship",{}))
		return {"port":port,"risk":risk,"days":days,"reserve":days+back,"pace":rate,
			"plan":{"carriage":true,"cost":boxes,"good":goods[tick%goods.size()],"units":boxes,"profit":earned-fee}}
	return {}

static func _vessel(id:String, model:String) -> Dictionary:
	var q:=Yard.campaign_build(model)
	if q.is_empty():return {}
	var staff:=mini(int(q.crew),maxi(8,int(q.minimum_crew)*2))
	return {"ship":{"id":id,"name":q.name,"type":model,"hull":q.hull,"hull_max":q.hull,
		"crew":staff,"crew_max":q.crew,"staff":staff,"guns":0,"ammo":0,"movement":q.movement,
		"cargo":{},"cell":[0,0]},"fittings":{"layout":{"crew":q.crew,"gunports":q.guns,"hold":q.hold}},"morale":85}

static func _grow(game,f: Dictionary) -> void:
	var b: Dictionary=f.branch
	if b.extra.size()>=MAX_EXTRA or f.voyages<3+7*b.extra.size():return
	var industry:=int(game.economy.port_state(f.home).get("industry",Yard.campaign_industry(f.home)))
	var best:={}
	var price:=0
	var scale:=0
	for model in Yard.campaign_models(f.home,industry):
		var q:=Yard.campaign_build(model)
		if q.is_empty() or q.hold<20 or model=="md_ship_22":continue
		var cost:=int(q.price)+int(q.minimum_crew)*20
		if cost>b.reserve or cost>f.cash-f.capital:continue
		if q.hold<=scale:continue
		scale=int(q.hold)
		price=cost
		best=_vessel(game._available_vessel_id("branch-"+f.ship.id+"-"+str(b.extra.size()+1)),model)
	if best.is_empty():return
	b.extra.append(best)
	b.spent+=price
	b.reserve-=price
	f.cash-=price
	b.last="以留利 %d 金添置%s，随队经营。"%[price,best.ship.name]
	game.merchant_board._note("%s驻队%s"%[name_of(b.zone),b.last])

static func upkeep(f:Dictionary,profit:int) -> int:
	# Crew shares, routine maintenance and provisioning; do not tax losses or principal.
	var percent:int=20+5*f.branch.extra.size()+5*int(f.has("guard"))
	return floori(maxi(0,profit)*percent/100.0)

static func homecoming(game,f:Dictionary) -> void:
	var b:Dictionary=f.branch
	var board=game.merchant_board
	b.ports[str(int(f.target))]=int(f.voyages)
	var profitable:bool=f.net>b.last_net
	var costs:=mini(int(f.cash),upkeep(f,int(f.net)-int(b.last_net)))
	f.cash-=costs
	f.net-=costs
	if costs>0:f.event+=" 船员分成及维护 %d 金。"%costs
	b.last_net=int(f.net)
	var key:=str(int(b.zone))
	# Share one monthly influence credit across all of the player's offices in this region.
	if profitable and board.active() and not f.recall:
		var month:=floori(board.state.day/30.0)
		if board.state.branch_credit.get(key,-1)!=month:
			board._add(b.zone,"self",1)
			board.state.branch_credit[key]=month
			b.score+=1
			for firm in board.entrants(b.zone):board._update_rights(b.zone,firm)
	var surplus:=maxi(0,int(f.cash)-int(f.capital))
	b.reserve=mini(surplus,int(b.reserve))
	var earned:=surplus-int(b.reserve)
	if b.extra.size()<MAX_EXTRA and not f.recall:
		b.reserve+=mini(floori(earned/2.0),maxi(0,50000-int(b.reserve)))
		_grow(game,f)
	else:b.reserve=0

static func validate(manager,f:Dictionary,raw:Variant,ids:Dictionary,mask:=0) -> bool:
	if not raw is Dictionary or not raw.get("wide") is bool or not raw.get("ports") is Dictionary:return false
	if not raw.get("extra") is Array or raw.extra.size()>MAX_EXTRA or not raw.get("manifest") is Dictionary:return false
	if not raw.get("last") is String or raw.last.length()>120 or not f.ship.cargo.is_empty():return false
	if not raw.get("contract") is bool:return false
	if raw.contract and (raw.manifest.size()!=1 or f.cost>60 or f.cost!=raw.manifest.values()[0] or f.source!=f.home):return false
	for k in ["zone","reserve","spent","score","next_job"]:
		if not manager._within(raw.get(k),0,2147483647):return false
	if not manager._within(raw.get("last_net"),-2147483647,2147483647) or raw.reserve>50000:return false
	if raw.zone>=COMPANIES.data.regions.size():return false
	var region: Dictionary=COMPANIES.data.regions[raw.zone]
	if not region.ports.any(func(p):return p.id==f.home):return false
	if not raw.wide and not region.ports.any(func(p):return p.id==f.target):return false
	for key in raw.ports:
		if not key is String or not key.is_valid_int() or not manager.allowed(f.home,int(key),mask) or not manager._within(raw.ports[key],0,f.voyages):return false
	var b:Dictionary=raw.duplicate(true)
	var cost:=0
	var extra:=[]
	for item in b.extra:
		if not item is Dictionary or not item.get("ship") is Dictionary:return false
		var id:Variant=item.ship.get("id")
		var model:Variant=item.ship.get("type")
		if not id is String or not id.begins_with("branch-"+f.ship.id+"-") or ids.has(id) or id==f.ship.id:return false
		if not model is String or model not in Yard.campaign_models(f.home,1000) or model=="md_ship_22":return false
		var q:=Yard.campaign_build(model)
		cost+=int(q.price)+int(q.minimum_crew)*20
		ids[id]=true
		extra.append(_vessel(id,model))
	if cost!=b.spent:return false
	b.extra=extra
	f.branch=b
	return true
