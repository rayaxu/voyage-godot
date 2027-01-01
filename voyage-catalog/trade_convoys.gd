extends RefCounted

const Canals=preload("res://merchant_canal_routes.gd")
const Regional=preload("res://regional_ships.gd")
const Office=preload("res://resident_trade.gd")
const Risk = preload("res://convoy_risk.gd")
const FleetAI := preload("res://uw2_core/fleet_ai.gd")
const Harbors := preload("res://md_harbors.gd")
const MarketRates := preload("res://market_rates.gd")
const Discoveries := preload("res://adventure_fame.gd")

const NavalBattle := preload("res://naval_battle.gd")
const FleetCatalog := preload("res://fleet_contacts_catalog.gd")

# Independent of the PC officer roster. This counts detached fleets.
const LIMIT := 30
# Commercial basins, not political borders. A route can cross exactly one listed link.
const BASINS := ["欧洲与地中海","美洲","西非","印度洋","东亚与东南亚"]
const REGION_BASINS := [0,0,0,0,0,0,1,1,2,3,3,3,4,4]
const LINKS := [[1,2],[0,2],[0,1,3],[2,4],[3]]
const COMPANIES := preload("res://data/merchant_companies.json")
static var basins := _index_basins()
static var _suez_med := _members([2,3])
static var _suez_red := _members([10])

static func _members(zones:Array)->Dictionary:
	var result:={}
	for zone in zones:
		for port in COMPANIES.data.regions[zone].ports:result[int(port.id)]=true
	return result

static func _index_basins() -> Dictionary:
	var index: Dictionary={}
	for region in COMPANIES.data.regions:
		for port in region.ports:index[int(port.id)]=REGION_BASINS[int(region.id)]
	return index

static func allowed(home: int, target: int, mask:=0) -> bool:
	if home==target or not basins.has(home) or not basins.has(target):return false
	# Only the trading districts on the two shores become neighbours.
	# A shorter passage to East Asia does not lift the one-basin limit.
	if mask&1 and Canals.passage(home,target,1)==1:
		if (home in _suez_med and target in _suez_red) or (target in _suez_med and home in _suez_red):return true
	var a: int=basins[home]
	var b: int=basins[target]
	return a==b or b in LINKS[a]

static func coverage(port: int) -> String:
	if not basins.has(port):return ""
	var start: int=basins[port]
	var labels: PackedStringArray=[]
	for link in LINKS[start]:labels.append(BASINS[link])
	return "本区 · %s　可跨至 · %s"%[BASINS[start],"、".join(labels)]

const MIN_CAPITAL := 500
const MAX_CAPITAL := 50000
const BALANCE_LIMIT := 2147483647
const DAY_EXPENSE := 3

var _fleets: Array[Dictionary] = []
var _legacy_omissions:Dictionary={}
var _courses := {}
var _port_anchors := {}


func active() -> bool:
	return _fleets.any(func(fleet: Dictionary) -> bool: return fleet.state != "recalled")


func owns_officer(id: String) -> bool:
	return _fleets.any(func(fleet: Dictionary) -> bool: return fleet.officer == id)


func vessel_ids() -> Dictionary:
	var ids := {}
	for fleet: Dictionary in _fleets:
		ids[fleet.ship.id] = true
		if fleet.has("guard"):ids[fleet.guard.ship.id]=true
		for hull in fleet.get("branch",{}).get("extra",[]):ids[hull.ship.id]=true
	return ids


func movements() -> Array:
	var result := []
	for fleet: Dictionary in _fleets:
		if fleet.state != "sailing":
			continue
		var progress := float(fleet.elapsed) / float(fleet.duration)
		var pose := Canals.pose(fleet.source,fleet.to,progress,fleet.passage) if fleet.has("passage") else _sailing_pose(fleet.source, fleet.to, progress)
		result.append({"source": int(fleet.source), "to": int(fleet.to), "progress": progress,
			"name": str(fleet.ship.name), "ship_id":str(fleet.ship.id),"type":str(fleet.ship.type),
			"guard":str(fleet.guard.ship.name) if fleet.has("guard") else "", "position": pose.position, "heading": pose.heading})
	return result


func snapshot() -> Array[Dictionary]:
	return _fleets.duplicate(true)


func can_manage(game) -> bool:
	return game._ship and not game.voyage_lost and not game._departure_confirmation \
		and (game._open_facility_slot() == 6 or game.at_supply_pier())


# The remaining 40% covers provisions and automatic resupply. Existing stores count toward that reserve.
static func freight_limit(ship: Dictionary, free: int) -> int:
	var capacity:=free+int(ship.ammo)
	for key in ["water_tenths","food_tenths","materials_tenths"]:
		capacity+=floori(int(ship.get(key,0))/10.0)
	return mini(free,floori(capacity*0.60))

func candidate_ships(game) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for index: int in game.fleet_prizes.size():
		var ship: Dictionary = game.fleet_prizes[index]
		var limit:=freight_limit(ship,game.ship_hold_space(index+1))
		if int(ship.staff)>0 and ship.cargo.is_empty() and limit>0:
			result.append({"id": ship.id, "name": ship_label(game,ship), "staff": int(ship.staff),
				"hold": limit})
	return result


func candidate_officers(game, ship_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var posts: Dictionary = game._yard_fittings.get(ship_id, {}).get("officers", {})
	for officer: Dictionary in game.recruit_roster.officers()+game.merchant_board.officers():
		if owns_officer(officer.id):
			continue
		var available := true
		for post: String in posts:
			if post != "captain" or posts[post] != officer.id:
				available = false
		for vessel_id: String in game._yard_fittings:
			if vessel_id == ship_id:
				continue
			if officer.id in game._yard_fittings[vessel_id].get("officers", {}).values():
				available = false
		if available:
			result.append({"id": officer.id, "name": officer.name})
	return result


func routes(game) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var home: int = game.current_port_id()
	for port: int in mini(Discoveries.PORTS.data.size(), MarketRates.RULES.data.ports.size()):
		if not allowed(home,port,game.canal_mask()) or not _tradable(game,port) or not _tradable(game,home):
			continue
		var outward := days_at_sea(game,home,port)
		var inward := days_at_sea(game,port,home)
		if outward <= 0 or inward <= 0:
			continue
		result.append({"port": port, "name": game._snapshot_port_name(port), "basin":BASINS[basins[port]], "days": outward + inward,"passage":Canals.active(game,home,port)})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.days < b.days or (a.days == b.days and a.port < b.port))
	return result


static func ship_label(game, ship: Dictionary) -> String:
	var model: Dictionary=game.FleetYard.Shipyard.native_shipyard_model(ship.type)
	var hull: String=game.Regional.entries.get(ship.type,model).get("name",ship.type)
	var label := hull if str(ship.name).is_empty() or ship.name == hull else "%s · %s" % [ship.name, hull]
	return "%s · 耐久 %d/%d" % [label, ship.hull, ship.hull_max]

func _work_fleet(game, ship_id: String, officer: String, guard_id: String) -> Dictionary:
	var fleet: Dictionary={"officer":officer}
	for ship in game.fleet_prizes:
		if ship.id==ship_id:
			fleet.ship=ship
			fleet.fittings=game._yard_fittings.get(ship_id,{})
			fleet.hold=game._convoy_free_hold(ship,fleet.fittings)
		if ship.id==guard_id:
			fleet.guard={"ship":ship,"fittings":game._yard_fittings.get(guard_id,{})}
	return fleet

static func _profile(game, vessel: Dictionary, stats: Dictionary, freight: int) -> Dictionary:
	var ship: Dictionary=vessel.ship
	var gear: Dictionary=vessel.fittings
	var fit: Dictionary=game.SailingWeather.fittings(ship.type,game.FleetYard.flagship(ship.type,game.captain_id))
	if gear.has("rig"):fit.wind_class=game.YARD_RIGS[gear.rig].wind_class
	for key in ["rudder","propulsion"]:
		fit[key]=maxi(0,int(fit[key])-int(gear.get(key+"_wear",0)))
	var gun:=int(game.SAILING_GUN_IDS.get(gear.get("gun_kind",ship.get("gun_kind","")),2))
	var stores:=int(game._escort_layout_with_fittings(ship,gear).hold)-int(game._convoy_free_hold(ship,gear))
	var mass: int=game.SailingWeather.sailing_load(stores+freight,ship.staff,ship.guns,gun)
	fit.merge({"crew":ship.staff,"navigation_watch":gear.get("watch",game.FleetYard.DEFAULT_WATCH)[0],
		"minimum_watch":maxi(1,fit.crew),"load_percent":mini(100,game.SailingWeather.load_percent(mass,fit.berth_capacity)),
		"navigation_level":stats.get("航海等级",1),"navigation_skill":stats.get("航海术",70)},true)
	return fit

# Average all headings at force 5. Use the same minimum across ships as manual sailing.
static func pace(game, fleet: Dictionary, freight: int) -> int:
	var stats: Dictionary={}
	for actor in game.recruit_roster.officers()+game.merchant_board.officers(true):
		if actor.id==fleet.officer:
			stats=actor.stats
			break
	var fill:=mini(freight,freight_limit(fleet.ship,int(fleet.hold)))
	var profiles: Array[Dictionary]=[_profile(game,fleet,stats,fill)]
	freight-=fill
	for hull in fleet.get("branch",{}).get("extra",[]):
		fill=mini(freight,floori(int(hull.fittings.layout.hold)*0.6))
		profiles.append(_profile(game,hull,stats,fill))
		freight-=fill
	if fleet.has("guard"):profiles.append(_profile(game,fleet.guard,stats,0))
	var sum:=0
	for heading in 8:
		var score:int=game.SailingWeather.fleet_knots(heading,5,0,profiles,-1)
		sum+=mini(40,roundi(score*Regional.speed_multiplier(fleet.ship.type,heading)))
	return clampi(13+roundi(sum*0.575/8.0),14,36)

static func voyage_expense(days:int,model:String)->int:
	var normal:=days*DAY_EXPENSE
	return ceili(normal*0.8) if model=="variant_nl_2" else normal

static func client_fee(boxes:int,model:String)->int:
	var fee:=boxes*4
	return fee+floori(fee*0.10) if model=="variant_es_1" else fee

static func empty_return_pace(fleet:Dictionary,rate:int)->int:
	return mini(36,roundi(rate*Regional.speed_multiplier(fleet.ship.type,-1,true)))

func _schedule(game,fleet: Dictionary,source: int,destination: int,homeward: bool,hold: int,cash: int) -> Dictionary:
	# Reserve the round-trip expenses when leaving the home port. Return cargo is optional.
	var rate:=pace(game,fleet,0)
	var plan: Dictionary={}
	var days:=0
	var reserve:=0
	for retry in 3:
		days=days_at_sea(game,source,destination,rate)
		reserve=0 if homeward else days+days_at_sea(game,destination,source,rate)
		plan=_trade_plan(game,source,destination,hold,cash,reserve,fleet.ship.type)
		if plan.is_empty():break
		var loaded:=pace(game,fleet,plan.units)
		if loaded>=rate:break
		if retry<2:rate=loaded
	if homeward and plan.is_empty():
		rate=empty_return_pace(fleet,rate)
		days=days_at_sea(game,source,destination,rate)
	return {"plan":plan,"pace":rate,"days":days,"reserve":reserve}

func preview(game, ship_id: String, port: int, capital: int, officer:="", guard_id:="") -> Dictionary:
	for ship in candidate_ships(game):
		if ship.id!=ship_id:continue
		var home: int=game.current_port_id()
		if not allowed(home,port,game.canal_mask()):return {}
		var distance:=days_at_sea(game,home,port)+days_at_sea(game,port,home)
		if distance<=0:return {}
		if officer.is_empty():
			var staff:=candidate_officers(game,ship_id)
			if not staff.is_empty():officer=staff[0].id
		var fleet:=_work_fleet(game,ship_id,officer,guard_id)
		var quote:=_schedule(game,fleet,home,port,false,ship.hold,capital)
		if quote.plan.is_empty():return {}
		var risk:=Risk.exposure(game,fleet.ship,officer,home,port,quote.days,fleet.get("guard",{}).get("ship",{}))
		return quote.plan.merged({"days":quote.days,"pace":quote.pace,"risk":risk})
	return {}

func office_preview(game,ship_id:String,who:String,capital:int,guard_id:String,wide:bool,policy:="auto") -> Dictionary:
	var f:=_work_fleet(game,ship_id,who,guard_id)
	var home: int=game.current_port_id()
	var zone: int=game.merchant_board.region(home)
	if not f.has("ship") or zone<0 or not Office.POLICIES.has(policy):return {}
	f.merge({"home":home,"cash":capital,"voyages":0,"branch":Office.create(zone,wide,policy)})
	return Office.select_port(self,game,f)

func station(game,ship_id:String,who:String,capital:int,guard_id:="",wide:=false,policy:="auto") -> String:
	if not Office.POLICIES.has(policy):return "经营方针无效。"
	var zone: int=game.merchant_board.region(game.current_port_id())
	if not game.merchant_board.active() or zone<0:return "请先登记商会。"
	var candidates:=routes(game).filter(func(r):return game.merchant_board.region(r.port)==zone or wide)
	if candidates.is_empty():return "当前没有开放的经营港。"
	var error:=dispatch(game,ship_id,who,candidates[0].port,capital,guard_id)
	if not error.is_empty():return error
	var fleet:=_find(ship_id)
	fleet.branch=Office.create(zone,wide,policy)
	fleet.event="驻区经营，领队将在每日开航前比较行情。"
	return ""

func set_office_policy(game,ship_id:String,policy:String) -> String:
	var fleet:=_find(ship_id)
	if not can_manage(game) or fleet.is_empty() or not fleet.has("branch") or fleet.recall:return "当前无法更改经营方针。"
	if not Office.POLICIES.has(policy):return "经营方针无效。"
	fleet.branch.policy=policy
	return ""

func convert(game,ship_id:String) -> String:
	var f:=_find(ship_id)
	if not can_manage(game) or not game.merchant_board.active() or f.is_empty() or f.has("branch") or f.recall:return "无法改为驻区经营。"
	var zone: int=game.merchant_board.region(f.home)
	if zone<0:return "母港未登记。"
	f.branch=Office.create(zone,game.merchant_board.region(f.target)!=zone)
	f.branch.last_net=f.net
	f.branch.manifest=f.ship.cargo.duplicate()
	f.ship.cargo.clear()
	return ""

func guard_ships(game, ship_id: String) -> Array:
	return game.fleet_prizes.filter(func(s):
		return s.id!=ship_id and s.staff>0 and s.hull>0 and s.cargo.is_empty() and game._yard_fittings.get(s.id,{}).get("officers",{}).is_empty())

func dispatch(game, ship_id: String, officer_id: String, port: int, capital: int, guard_id:="") -> String:
	if not can_manage(game):
		return "请在开放的公会或码头登记。"
	if regular_count() >= LIMIT:
		return "分舰队编制已满。"
	if capital < MIN_CAPITAL or capital > MAX_CAPITAL or capital > game.balance:
		return "营运金须在 %d 至 %d 金币之间，并由现有现金支付。" % [MIN_CAPITAL, MAX_CAPITAL]
	if not allowed(game.current_port_id(),port,game.canal_mask()):return "只能派往本贸易大区或相邻大区。"
	if not routes(game).any(func(route: Dictionary) -> bool: return route.port == port):
		return "该港没有可用的往返贸易航线。"
	if not candidate_ships(game).any(func(ship: Dictionary) -> bool: return ship.id == ship_id):
		return "请选择已配水手、货舱无商品且仍有空位的护航船。"
	if not candidate_officers(game, ship_id).any(func(officer: Dictionary) -> bool: return officer.id == officer_id):
		return "请选择空闲的已雇航海士，或该船原有的船长。"
	var index: int = game.fleet_prizes.find_custom(func(ship: Dictionary) -> bool: return ship.id == ship_id)
	var home: int = game.current_port_id()
	var fleet := {"ship": game.fleet_prizes[index], "fittings": game._yard_fittings.get(ship_id, {}),
		"morale": int(game.crew_morale.get(ship_id, 100)), "officer": officer_id,
		"home": home, "port": home, "target": port, "source": home, "to": home,
		"elapsed": 0, "duration": 0, "state": "docked", "recall": false,
		"capital": capital, "cash": capital, "payout": 0, "net": 0, "voyages": 0,
		"hold": game.ship_hold_space(index + 1), "cost": 0, "event": "已登记，下一日开航。"}
	if not guard_id.is_empty():
		var guards:=guard_ships(game,ship_id)
		var slot:=guards.find_custom(func(s):return s.id==guard_id)
		if slot<0:return "请选择另一艘已配水手、无货物且未任命航海士的护航船。"
		fleet.guard={"ship":guards[slot],"fittings":game._yard_fittings.get(guard_id,{}),"morale":int(game.crew_morale.get(guard_id,100))}
		game._yard_fittings.erase(guard_id)
		game.crew_morale.erase(guard_id)
	fleet.hazard={}
	fleet.last_loss=""
	game.balance -= capital
	game.fleet_prizes.remove_at(index)
	if fleet.has("guard"):game.fleet_prizes.erase(fleet.guard.ship)
	game._yard_fittings.erase(ship_id)
	game.crew_morale.erase(ship_id)
	_fleets.append(fleet)
	return ""


func recall(game, ship_id: String) -> String:
	var fleet := _find(ship_id)
	if fleet.has("charter"):return "归附的驻队常驻本区，不能召回。"
	if not can_manage(game) or fleet.is_empty() or fleet.recall:
		return "无法发出召回令。"
	fleet.recall = true
	if fleet.state == "docked" and fleet.port == fleet.home:
		fleet.state = "recalled"
		fleet.event = "已在母港待领。"
	return ""


func claim(game, ship_id: String) -> String:
	var fleet := _find(ship_id)
	if not can_manage(game) or fleet.is_empty() or fleet.payout <= 0:
		return "暂无可领取的收益。"
	var paid := mini(int(fleet.payout), BALANCE_LIMIT - int(game.balance))
	if paid <= 0:
		return "现金已达上限。"
	game.balance += paid
	fleet.payout -= paid
	return ""


func recover(game, ship_id: String) -> String:
	var fleet := _find(ship_id)
	if fleet.has("charter"):return "此船归驻队使用。"
	if not can_manage(game) or fleet.is_empty() or fleet.state != "recalled" or fleet.home != game.current_port_id():
		return "请在船只抵达母港后办理归队。"
	var room: bool = game.realm_ship_room() if game.has_method("realm_ship_room") \
		else game.fleet_prizes.size() < NavalBattle.FLEET_LIMIT - 1
	var needed:int=1+int(fleet.has("guard"))+fleet.get("branch",{}).get("extra",[]).size()
	var reserved: int=game.merchant_realm.reserved()
	if not room or game.fleet_prizes.size()+needed+reserved>=NavalBattle.FLEET_LIMIT:
		return "主舰队需腾出 %d 个船位。"%needed
	if int(fleet.cash) + int(fleet.payout) > BALANCE_LIMIT - int(game.balance):
		return "现金空间不足，请先在银行存入现金。"
	game.balance += int(fleet.cash) + int(fleet.payout)
	game.fleet_prizes.append(fleet.ship)
	if not fleet.fittings.is_empty():
		game._yard_fittings[ship_id] = fleet.fittings
	game.crew_morale[ship_id] = fleet.morale
	if fleet.has("guard"):
		var guard: Dictionary=fleet.guard
		game.fleet_prizes.append(guard.ship)
		if not guard.fittings.is_empty():game._yard_fittings[guard.ship.id]=guard.fittings
		game.crew_morale[guard.ship.id]=guard.morale
	for extra in fleet.get("branch",{}).get("extra",[]):
		game.fleet_prizes.append(extra.ship)
		game._yard_fittings[extra.ship.id]=extra.fittings
		game.crew_morale[extra.ship.id]=extra.morale
	_fleets.erase(fleet)
	return ""


func _find(ship_id: String) -> Dictionary:
	for fleet: Dictionary in _fleets:
		if fleet.ship.id == ship_id:
			return fleet
	return {}


func advance_day(game) -> void:
	for fleet: Dictionary in _fleets:
		var stationary:bool=fleet.has("branch") and fleet.state=="docked" and fleet.port==fleet.home
		if game.realm_port_blocked(fleet.home) or (not stationary and game.realm_port_blocked(fleet.target)):
			fleet.event="航路封锁，原地待命至停火。"
			continue
		match fleet.state:
			"sailing":
				fleet.elapsed += 1
				if fleet.elapsed >= fleet.duration:
					_arrive(game, fleet)
			"docked":
				_depart(game, fleet)


func _depart(game, fleet: Dictionary) -> void:
	var source: int = fleet.port
	var chosen:Dictionary={}
	if fleet.has("branch") and source==fleet.home and not fleet.recall:
		chosen=Office.select_port(self,game,fleet)
		if chosen.is_empty():
			fleet.event="暂未找到符合方针的航线，领队明日再查行情。"
			return
		fleet.target=chosen.port
	var destination: int = fleet.target if source == fleet.home else fleet.home
	var plan := {}
	var speed:=pace(game,fleet,0)
	var days:=days_at_sea(game,source,destination,speed)
	var reserve:=0
	if not fleet.recall and int(fleet.cash)<BALANCE_LIMIT-100000 and int(fleet.payout)<BALANCE_LIMIT-100000:
		var quote:=chosen if not chosen.is_empty() else _schedule(game,fleet,source,destination,source!=fleet.home,freight_limit(fleet.ship,fleet.hold)+Office.extra_hold(fleet),fleet.cash)
		plan=quote.plan
		if source!=fleet.home and fleet.has("branch") and not plan.is_empty():
			var risk:=Risk.exposure(game,fleet.ship,fleet.officer,source,destination,quote.days,fleet.get("guard",{}).get("ship",{}))
			if not Office.accepts(fleet.branch.policy,risk,risk):plan={}
		if not plan.is_empty():
			speed=quote.pace
			days=quote.days
			reserve=quote.reserve
	if source == fleet.home and plan.is_empty():
		fleet.event = "待命：行情或营运金未达到出航条件。"
		return
	if not plan.is_empty():
		Office.cargo(fleet)[str(plan.good)] = plan.units
		fleet.cost = plan.cost
		fleet.cash -= plan.cost
		if plan.get("carriage",false):
			fleet.branch.contract=true
			if not str(plan.get("front","")).is_empty():fleet.branch.front=plan.front
			fleet.branch.next_job=int(game.merchant_board.state.day)+12
			fleet.event=("战区补给 · " if fleet.branch.has("front") else "")+"承运 %d 箱%s，按送达量收运费。"%[plan.units,game.MARKET_DATA.data.names[plan.good]]
		else:
			game.market_rates.record_trade(source, plan.good, true, plan.units, plan.buy, plan.commerce)
			fleet.event = "已装 %d 箱%s。" % [plan.units, game.MARKET_DATA.data.names[plan.good]]
	else:
		speed=empty_return_pace(fleet,speed)
		days=days_at_sea(game,source,destination,speed)
		fleet.event = "归帆号领航，空舱返航。" if fleet.ship.type=="variant_jp_3" else "空舱返航。"
	# The outbound sailing fee also covers an empty return.
	if source == fleet.home:
		var expense := voyage_expense(reserve,fleet.ship.type)
		fleet.cash -= expense
		var opening_net:int=fleet.net
		fleet.net = maxi(-BALANCE_LIMIT, int(fleet.net) - expense)
		if fleet.has("branch"):Office.record_year(game,fleet,int(fleet.net)-opening_net)
	fleet.state = "sailing"
	fleet.source = source
	fleet.to = destination
	fleet.elapsed = 0
	fleet.pace = speed
	fleet.duration = days
	var gate:=Canals.active(game,source,destination)
	if gate!=0:
		fleet.passage=gate
		fleet.gate_day=game._bank_elapsed_days
		fleet.event+=" 经%s。"%("苏伊士运河" if gate==1 else "巴拿马运河")
	Risk.prepare(game,fleet)


func _arrive(game, fleet: Dictionary) -> void:
	Risk.resolve(game,fleet)
	game.merchant_board.convoy_arrived(game,fleet)
	var port: int = fleet.to
	var cargo: Dictionary = Office.cargo(fleet)
	var opening_net:int=fleet.net
	if not cargo.is_empty():
		var good := str(cargo.keys()[0]).to_int()
		var units := int(cargo[str(good)])
		if fleet.has("branch") and fleet.branch.contract:
			fleet.branch.contract=false
			var fee:=client_fee(units,fleet.ship.type)
			var relief:=false
			if fleet.branch.has("front"):
				relief=fleet.branch.front==Office.relief_front(game,port)
				fleet.branch.erase("front")
				if relief:fee+=units
			fleet.cash+=units+fee
			fleet.net=clampi(int(fleet.net)+units+fee-int(fleet.cost),-BALANCE_LIMIT,BALANCE_LIMIT)
			fleet.event=("战区补给 · 加付 %d 金。"%units if relief else "")+"送达%s %d 箱，收到运费 %d 金。"%[game._snapshot_port_name(port),units,fee]
		else:
			var commerce: int = game.economy.port_state(port).get("commerce", 0)
			var rates: MarketRates = game.market_rates
			var unit := rates.price(port, good, false, commerce, false)
			var board = game.merchant_board
			var order: Dictionary = board.Voyage.order_quote(game,port,good,units)
			var market_units := units-int(order.get("units",0))
			var sale := int(order.get("gold",0))
			if not order.is_empty(): board.Voyage.settle_order(game,order)
			if market_units>0:
				sale += _sale_unit(rates, port, good, market_units, unit, commerce) * market_units
				rates.record_trade(port, good, false, market_units, unit, commerce)
			var profit := sale - int(fleet.cost)
			game.merchant_board.record_export(port,good,units)
			fleet.cash += sale
			board.record_sale(port,"self",sale)
			fleet.net = clampi(int(fleet.net) + profit, -BALANCE_LIMIT, BALANCE_LIMIT)
			fleet.event = "在%s售出 %d 箱%s，成交 %d 金。" % [
				game._snapshot_port_name(port), units, game.MARKET_DATA.data.names[good], sale]
		cargo.clear()
		fleet.cost = 0
		if fleet.has("branch"):Office.record_year(game,fleet,int(fleet.net)-opening_net)
	else:
		fleet.event = "已抵达" + game._snapshot_port_name(port) + "。"
	fleet.erase("passage")
	fleet.erase("gate_day")
	fleet.state = "docked"
	fleet.port = port
	fleet.elapsed = 0
	fleet.duration = 0
	fleet.source = port
	fleet.to = port
	if port == fleet.home:
		fleet.voyages = mini(BALANCE_LIMIT, int(fleet.voyages) + 1)
		if fleet.has("branch"):Office.homecoming(game,fleet)
		var available := maxi(0, int(fleet.cash) - int(fleet.capital)-int(fleet.get("branch",{}).get("reserve",0)))
		var payout := mini(available, BALANCE_LIMIT - int(fleet.payout))
		fleet.payout += payout
		fleet.cash -= payout
		if fleet.recall:
			fleet.state = "recalled"
			fleet.event += " 已在母港待领。"


static func _tradable(game, port: int) -> bool:
	return _market_port(port) and not game.realm_port_blocked(port) and not game.discoveries.site_locked(Discoveries.PORTS.data[port]) and not game.economy.port_state(port).is_empty() \
		and (port < 130 or game.merchant_board.active())


static func _market_port(port: int) -> bool:
	return port >= 0 and port < MarketRates.RULES.data.ports.size() and port < Discoveries.PORTS.data.size() \
		and MarketRates.RULES.data.ports[port].has("offers") \
		and not Discoveries.PORTS.data[port].get("supply", false)


func days_at_sea(game,source:int,to:int,pace_per_day:=25)->int:
	return _duration(source,to,pace_per_day,Canals.active(game,source,to))

func _duration(source: int, to: int, pace_per_day:=25, passage:=0) -> int:
	if passage!=0:
		if Canals.passage(source,to,passage)!=passage:return 0
		return maxi(2,ceili(float(Canals.Chart.distance(source,to,passage))/pace_per_day))
	var course := _course(source, to)
	return 0 if course.is_empty() else maxi(2, ceili(float(course.distance) / float(pace_per_day)))


func _course(source: int, to: int) -> Dictionary:
	if source == to or not _market_port(source) or not _market_port(to):
		return {}
	var key := Vector2i(source, to)
	if _courses.has(key):
		return _courses[key]
	var start := _port_anchor(source)
	var goal := _port_anchor(to)
	var course := FleetAI.Route.course(start, goal)
	if course.is_empty():
		_courses[key] = {}
		return {}
	course.push_front(Vector2i(Harbors.berth(source)))
	course.append(Vector2i(Harbors.berth(to)))
	var cumulative := PackedFloat32Array([0.0])
	for step: int in range(1, course.size()):
		cumulative.append(cumulative[-1] + _world_delta(Vector2(course[step - 1]), Vector2(course[step])).length())
	var result := {"points": course, "distances": cumulative, "distance": cumulative[-1]}
	_courses[key] = result
	return result


func _port_anchor(port: int) -> int:
	if port < FleetAI._port_nodes.size():
		return int(FleetAI._port_nodes[port])
	if _port_anchors.has(port):
		return _port_anchors[port]
	var berth := Vector2i(Harbors.berth(port))
	var candidates: Array = []
	for node: int in FleetAI._port_nodes:
		if node >= 0 and node not in candidates:
			candidates.append(node)
	candidates.sort_custom(func(a: int, b: int) -> bool:
		var first := _world_delta(Vector2(berth), Vector2(FleetAI.Route.node_cell(a))).length_squared()
		var second := _world_delta(Vector2(berth), Vector2(FleetAI.Route.node_cell(b))).length_squared()
		return first < second or (first == second and a < b))
	var choice := -1 if candidates.is_empty() else int(candidates[0])
	for node: int in candidates.slice(0, 6):
		if not FleetAI._water_leg(berth, FleetAI.Route.node_cell(node)).is_empty():
			choice = node
			break
	_port_anchors[port] = choice
	return choice


func _sailing_pose(source: int, to: int, progress: float) -> Dictionary:
	var course := _course(source, to)
	var distances: PackedFloat32Array = course.distances
	var target := float(course.distance) * progress
	var segment := clampi(distances.bsearch(target, false), 1, distances.size() - 1)
	var start: Vector2i = course.points[segment - 1]
	var finish: Vector2i = course.points[segment]
	var heading := _world_delta(Vector2(start), Vector2(finish)).normalized()
	var position := Vector2(start) + heading * (target - distances[segment - 1])
	if start != finish:
		var water := FleetAI._water_leg(start, finish)
		if not water.is_empty():
			var leg: PackedFloat32Array = water.distances
			var leg_progress := inverse_lerp(distances[segment - 1], distances[segment], target)
			var distance := leg[-1] * leg_progress
			var index := clampi(leg.bsearch(distance, false), 1, leg.size() - 1)
			var points: PackedVector2Array = water.points
			heading = (points[index] - points[index - 1]).normalized()
			position = points[index - 1] + heading * (distance - leg[index - 1])
	position.x = fposmod(position.x, FleetAI.Route.WORLD_SIZE.x)
	return {"position": position, "heading": heading}


static func _world_delta(start: Vector2, finish: Vector2) -> Vector2:
	var half_width := float(FleetAI.Route.WORLD_SIZE.x) * 0.5
	return Vector2(wrapf(finish.x - start.x, -half_width, half_width), finish.y - start.y)


@warning_ignore("integer_division")
static func _trade_plan(game, source: int, to: int, hold: int, capital: int, days: int,model:="") -> Dictionary:
	var expense:=voyage_expense(days,model)
	if not _tradable(game, source) or not _tradable(game, to):
		return {}
	var commerce: int = game.economy.port_state(source).commerce
	var other_commerce: int = game.economy.port_state(to).commerce
	var rates: MarketRates = game.market_rates
	var best := {}
	var best_profit := 0
	for key: String in MarketRates.RULES.data.ports[source].offers:
		var good := key.to_int()
		var buy := rates.price(source, good, true, commerce, false)
		if buy <= 0:
			continue
		var units := mini(hold, (mini(MAX_CAPITAL,capital) - expense) / buy)
		if units <= 0:
			continue
		var sale := rates.price(to, good, false, other_commerce, false)
		# A full hold may move the price against us. Compare smaller lots too.
		for boxes: int in [units,units/2,units/4,units/8,mini(24,units)]:
			if boxes<=0:continue
			var cost := boxes * buy
			var profit := boxes * _sale_unit(rates,to,good,boxes,sale,other_commerce) - cost - expense
			if profit > best_profit and profit * 100 >= cost * 8:
				best_profit = profit
				best = {"good":good,"units":boxes,"buy":buy,"cost":cost,"profit":profit,"commerce":commerce}
	return best


static func _sale_unit(rates: MarketRates, port: int, good: int, units: int, price: int, commerce: int) -> int:
	var effect := rates.trade_effect(port, good, false, units, price, commerce, rates.base_percent(port, good))
	return rates.quoted_at(port, good, false, commerce, false, effect.x)

func save_state() -> Dictionary:
	var units:=snapshot()
	for fleet in units:
		if not fleet.has("branch"):continue
		var fields:Array=_legacy_omissions.get(fleet.ship.id,[])
		for k in fields:
			if (k=="policy" and fleet.branch.policy=="auto") or (k in ["years","routes"] and fleet.branch[k].is_empty()):
				fleet.branch.erase(k)
	return {"version": 1, "fleets": units}


func restore(raw: Variant, occupied_ids: Dictionary, fittings: Dictionary, hired: Callable,
		restore_fittings: Callable, free_hold: Callable, has_expansion: bool, projects=null, day:=0) -> bool:
	var mask:int=0 if projects==null else projects.active_mask(day)
	if not raw is Dictionary:
		return false
	if raw.is_empty():
		_legacy_omissions.clear()
		_fleets.clear()
		return true
	var rows: Variant = raw.get("fleets")
	if raw.get("version") != 1 or not rows is Array or rows.size() > LIMIT + COMPANIES.data.companies.size():
		return false
	var ship_ids := occupied_ids.duplicate()
	var officers := {}
	for fit: Dictionary in fittings.values():
		for officer: String in fit.get("officers", {}).values():
			officers[officer] = true
	var restored: Array[Dictionary] = []
	var omissions:Dictionary={}
	for row: Variant in rows:
		if not row is Dictionary:
			return false
		var ship := NavalBattle.restore_captured_ship(row.get("ship"))
		if ship.is_empty() or ship.id == "flagship" or ship_ids.has(ship.id):
			return false
		if not _within(ship.get("staff"), 1, ship.crew_max) or int(ship.staff) != int(ship.crew):
			return false
		ship.staff = int(ship.staff)
		FleetCatalog.restore_prize_type(ship)
		var officer: Variant = row.get("officer")
		if not officer is String or officers.has(officer) or not hired.call(officer):
			return false
		var gear: Variant = restore_fittings.call({ship.id: row.get("fittings")})
		if gear == null:
			return false
		var posts: Dictionary = gear[ship.id].get("officers", {})
		if not posts.is_empty() and posts != {"captain": officer}:
			return false
		var fleet := {"ship": ship, "fittings": gear[ship.id], "officer": officer}
		if row.has("charter"):
			if not row.charter is String or not row.has("branch") or officer!="guild_"+row.charter+"_0":return false
			fleet.charter=row.charter
		var market_limit: int = mini(MarketRates.RULES.data.ports.size(), Discoveries.PORTS.data.size()) - 1
		var bounds := {"home": [0, market_limit], "port": [0, market_limit],
			"target": [0, market_limit], "source": [0, market_limit], "to": [0, market_limit],
			"elapsed": [0, BALANCE_LIMIT], "duration": [0, BALANCE_LIMIT], "capital": [MIN_CAPITAL, MAX_CAPITAL],
			"hold": [1, 2000], "morale": [0, 100], "cash": [0, BALANCE_LIMIT],
			"cost": [0, MAX_CAPITAL * 2], "payout": [0, BALANCE_LIMIT],
			"net": [-BALANCE_LIMIT, BALANCE_LIMIT], "voyages": [0, BALANCE_LIMIT]}
		for key: String in bounds:
			if not _within(row.get(key), bounds[key][0], bounds[key][1]):
				return false
			fleet[key] = int(row[key])
		if row.has("branch"):
			if not has_expansion or not Office.validate(self,fleet,row.branch,ship_ids,mask,day):return false
			for key in ["policy","routes","years"]:
				if not row.branch.has(key):omissions.get_or_add(ship.id,[]).append(key)
		var capacity:=freight_limit(ship,fleet.hold)+Office.extra_hold(fleet) if row.has("pace") else mini(24,fleet.hold)
		if fleet.hold != free_hold.call(ship, gear[ship.id]) or _invalid_cargo(Office.cargo(fleet),capacity, fleet.cost):
			return false
		if str(row.get("state")) not in ["sailing", "docked", "recalled"] or not row.get("recall") is bool \
				or not row.get("event") is String or row.event.length() > 120:
			return false
		fleet.merge({"state": row.state, "recall": row.recall, "event": row.event})
		if (fleet.home >= 130 or fleet.target >= 130) and not has_expansion:
			return false
		if not _within(row.get("pace",25),14,36):return false
		if row.has("pace"):fleet.pace=int(row.pace)
		if row.has("passage") or row.has("gate_day"):
			if projects==null or row.state!="sailing" or not _within(row.get("gate_day"),0,day):return false
			var departure_mask:int=projects.active_mask(int(row.gate_day))
			var gate:=Canals.passage(fleet.source,fleet.to,departure_mask)
			if gate==0 or row.get("passage")!=gate or not allowed(fleet.source,fleet.to,departure_mask):return false
			if day-int(row.gate_day)<fleet.elapsed:return false
			fleet.passage=gate
			fleet.gate_day=int(row.gate_day)
		if not _valid_voyage(fleet):
			return false
		if not Risk.valid(row):return false
		fleet.hazard=row.get("hazard",{}).duplicate()
		fleet.last_loss=row.get("last_loss","")
		ship_ids[ship.id] = true
		if row.has("guard"):
			if not row.guard is Dictionary or not _within(row.guard.get("morale"),0,100):return false
			var guard:=NavalBattle.restore_captured_ship(row.guard.get("ship"))
			if guard.is_empty() or guard.id=="flagship" or ship_ids.has(guard.id) or not guard.cargo.is_empty():return false
			if not _within(guard.get("staff"),1,guard.crew_max) or guard.staff!=guard.crew:return false
			var guard_gear: Variant=restore_fittings.call({guard.id:row.guard.get("fittings")})
			if guard_gear==null or not guard_gear[guard.id].get("officers",{}).is_empty():return false
			guard.staff=int(guard.staff)
			FleetCatalog.restore_prize_type(guard)
			fleet.guard={"ship":guard,"fittings":guard_gear[guard.id],"morale":int(row.guard.morale)}
			ship_ids[guard.id]=true
		officers[officer] = true
		# Legacy shipments outside the new network finish at sea and come home once.
		if not allowed(fleet.home,fleet.target,mask):
			if row.has("pace") and not fleet.recall:return false
			fleet.recall=true
			if fleet.state=="docked" and fleet.port==fleet.home:fleet.state="recalled"
			fleet.event="旧航线已超出经营区，完成在途运输后自动归队待领。"
		restored.append(fleet)
	var regular:=0
	for f in restored:
		if not f.has("charter"):regular+=1
	if regular>LIMIT:return false
	_legacy_omissions=omissions
	_fleets = restored
	return true


func _valid_voyage(fleet: Dictionary) -> bool:
	var gate:=int(fleet.get("passage",0))
	var outward := _duration(fleet.home, fleet.target,25,gate)
	var inward := _duration(fleet.target, fleet.home,25,gate)
	if outward <= 0 or inward <= 0 or fleet.port not in [fleet.home, fleet.target]:
		return false
	if fleet.state == "sailing":
		var destination: int = fleet.target if fleet.port == fleet.home else fleet.home
		return fleet.port == fleet.source and fleet.to == destination \
			and fleet.duration == _duration(fleet.source, fleet.to, fleet.get("pace",25),gate) and fleet.elapsed < fleet.duration
	return fleet.to == fleet.port and fleet.source == fleet.port and fleet.duration == 0 \
		and fleet.elapsed == 0 and Office.cargo(fleet).is_empty() \
		and (fleet.state == "recalled") == (fleet.port == fleet.home and fleet.recall)


static func _invalid_cargo(cargo: Dictionary, hold: int, cost: int) -> bool:
	if cargo.is_empty():
		return cost != 0
	if cargo.size() != 1 or cost <= 0:
		return true
	var key := str(cargo.keys()[0])
	return not key.is_valid_int() or key != str(key.to_int()) \
		or key.to_int() not in range(MarketRates.RULES.data.groups.size()) \
		or not _within(cargo[key], 1, hold)


static func _within(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floor(value) and value >= low and value <= high


# A ceded fleet has a separate charter. The admiral may set its policy
# and draw earned profits, never recall or sell the settlement a second time.
func regular_count()->int:
	var count:=0
	for f in _fleets:
		if not f.has("charter"):count+=1
	return count

func resident_target(b,port:int)->int:
	var z:int=b.region(port)
	if z<0 or not _market_port(port):return -1
	for p in b.Data.data.regions[z].ports:
		var other:int=p.id
		if _market_port(other) and allowed(port,other) and _duration(port,other)>0 and _duration(other,port)>0:return other
	return -1

func company_model(b,id:String)->String:
	var model:String=b.Ships.entries[b.firms[id].ship].base_id
	var q:Dictionary=Office.Yard.campaign_build(model)
	if q.is_empty() or int(q.hold)<30 or b.Ships.entries.get(model,{}).get("unique",false):return "carrack"
	return model

func enroll_local(game,id:String,port:int,capital:int)->bool:
	var b=game.merchant_board
	if not b.active() or not b.firms.has(id) or b.absorbed(id) or b.Surrender.busy(b,id):return false
	if capital<MIN_CAPITAL or capital>MAX_CAPITAL:return false
	var target:=resident_target(b,port)
	if target<0:return false
	var boss:Dictionary=b.president(id)
	if boss.is_empty() or owns_officer(boss.id):return false
	var vessel:String=game._available_vessel_id("resident-"+id+"-1")
	var fleet:=Office._vessel(vessel,company_model(b,id))
	if fleet.is_empty():return false
	var z:int=b.region(port)
	fleet.merge({"charter":id,"officer":boss.id,"home":port,"port":port,"target":target,
		"source":port,"to":port,"elapsed":0,"duration":0,"state":"docked","recall":false,
		"capital":capital,"cash":capital,"payout":0,"net":0,"voyages":0,
		"hold":game._convoy_free_hold(fleet.ship,fleet.fittings),"cost":0,
		"event":"归入本会，明日起在本区寻访商路。","branch":Office.create(z,false),
		"hazard":{},"last_loss":""})
	b.Surrender.sign_over(b,id,port,vessel,capital)
	_fleets.append(fleet)
	return true

func valid_charters(b)->bool:
	var unfilled:Dictionary=b.state.world.get("absorbed",{}).duplicate()
	for f in _fleets:
		if not f.has("charter"):
			if b.is_resident_chief(f.officer):return false
			continue
		if not unfilled.has(f.charter) or not f.has("branch") or f.branch.wide or f.recall or f.has("guard"):return false
		var deal:Dictionary=unfilled[f.charter]
		if deal.port!=f.home or deal.zone!=f.branch.zone or deal.ship!=f.ship.id or deal.capital!=f.capital:return false
		if f.officer!=b.president(f.charter).id or f.ship.type!=company_model(b,f.charter):return false
		unfilled.erase(f.charter)
	return unfilled.is_empty() and regular_count()<=LIMIT
