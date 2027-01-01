extends RefCounted

static var Ports := preload("res://overseas_registry.gd").ports
const ShipContract=preload("res://merchant_ship_contract.gd")
const Privileges=preload("res://merchant_privileges.gd")
const Fronts=preload("res://merchant_fronts.gd")
const Court = preload("res://court.gd")
const FleetCatalog = preload("res://fleet_contacts_catalog.gd")
const Yard = preload("res://shipyard.gd")
const Regional = preload("res://regional_ships.gd")
const Battle = preload("res://naval_battle.gd")

const TERM := 90
const CHARTER_PRICE := 12000
const SHIPPING_RATE := 60
const GRAIN := 13
const CONTRACTS := {
	"atlantic": {"name":"马德拉封锁来函", "enemy":1, "ports":[0,57,27]},
	"channel": {"name":"比斯开湾扣船案", "enemy":3, "ports":[27,0,57]},
	"india": {"name":"卡利卡特的两张收据", "enemy":0, "ports":[92,84,86]},
}
const TASKS := {
	"escort": {"name":"护送补给船", "progress":20, "trust":10},
	"grain": {"name":"交付十二箱谷物", "progress":15, "trust":10},
	"exchange": {"name":"付一千八百金换回船员", "progress":10, "trust":20},
	"docket": {"name":"公开往来账本", "progress":15, "trust":20},
	"shipping": {"name":"截断敌国商运", "progress":10, "trust":0},
	"battle": {"name":"击退敌国巡航舰队", "progress":25, "trust":0},
}

var state := {
	"contract":{}, "cooldown":{}, "last":"", "charter":-1, "discount":false,
	"charter_day":-1, "remittance":0, "order":{}, "serial":0, "yards":{}, "lanes":{}, "departure":-1, "grace":0,
}

static func port_name(id: int) -> String:
	return str(Ports.data[id].name) if id in range(Ports.data.size()) else "未知港口"

func terms(id:String) -> Dictionary:
	if CONTRACTS.has(id):return CONTRACTS[id]
	if state.contract.get("id","")==id and id.begins_with("front/"):
		return Fronts.terms(id,int(state.contract.station))
	return {}

func offers(game) -> Dictionary:
	var all:=Fronts.offers(game)
	all.merge(CONTRACTS)
	return all

# Offer generation and contract settlement remain independent of the fog of war.
func visible_offers(game) -> Dictionary:
	var board=game.merchant_board
	var known:Dictionary=board.intelligence(game)
	var available:=offers(game)
	for id in available.keys():
		var offer:Dictionary=available[id]
		var zone:=int(offer.zone) if offer.has("zone") else int(board.region(offer.ports[0]))
		if not known.zones.has(zone):available.erase(id)
	return available

func sponsors_seen(game,issuer:int) -> String:
	var b=game.merchant_board
	var known:Dictionary=b.intelligence(game)
	var names:=PackedStringArray()
	for firm in b.firms.values():
		if firm.flag==b.Raids.FLAGS[issuer] and known.firms.has(firm.id):names.append(firm.name+"商会")
	return "、".join(names) if not names.is_empty() else str(Court.COUNTRY_NAMES[issuer])+"商会"

func hostile(nation: int) -> bool:
	var active: Dictionary = state.contract
	return not active.is_empty() and active.mode == "war" and int(terms(active.id).enemy) == nation

func local_news(game) -> Array[String]:
	var board=game.merchant_board
	var lines: Array[String] = board.local_dispatches(board.intelligence(game),board.street_news(game.current_port_id()))
	var headline := bulletin(game)
	if not headline.is_empty(): lines.push_front(headline)
	return lines

func bulletin(game) -> String:
	var active: Dictionary = state.contract
	if active.is_empty():
		for offer in visible_offers(game).values():
			if not offer.has("issuer"):continue
			if int(state.cooldown.get(str(offer.enemy),0))>game._bank_elapsed_days:continue
			return "%s联合征援。前往%s或%s公会可接下%s的差遣。"%[sponsors_seen(game,offer.issuer),port_name(offer.ports[0]),port_name(offer.ports[1]),Fronts.Data.data.regions[offer.zone].name]
		return ""
	var nation: String = Court.COUNTRY_NAMES[int(terms(active.id).enemy)]
	if has_peace():
		return "听说可以议和了，去%s公会就能签约。" % port_name(terms(active.id).ports[0])
	elif active.has("station"):
		return "%s仍在进行，%s负责接应，约期还剩 %d 天。"%[terms(active.id).name,port_name(active.station),int(active.deadline)-int(game._bank_elapsed_days)]
	elif active.mode == "war":
		return "%s巡航舰正在拦船，离停火还有 %d 天。" % [nation,int(active.deadline)-int(game._bank_elapsed_days)]
	return ""

func military_enemy(id: String) -> bool:
	if id.begins_with("merchant/"):
		var nation:=escort_nation(id)
		return nation>=Court.MING and hostile(nation)
	var nation := FleetCatalog.national_affiliation(id)
	return nation >= 0 and hostile(nation) and id.trim_prefix("md-").to_int() % 10 <= 4

static func escort_nation(id: String) -> int:
	for firm in Fronts.Data.data.companies:
		if id.get_slice("@",0) == "merchant/"+str(firm.id):
			return Court.COUNTRY_FLAGS.find(firm.flag)
	return -1


func interception_available(day: int) -> bool:
	return not state.contract.is_empty() and state.contract.mode == "war" and day >= int(state.grace)

func note_engagement(id: String, day: int) -> void:
	if military_enemy(id): state.grace = day + 3

func can_accept(game, id: String) -> bool:
	if not state.contract.is_empty() or not game.merchant_board.active():
		return false
	var info:Dictionary=offers(game).get(id,{})
	if info.is_empty() or int(game._bank_elapsed_days)<int(state.cooldown.get(str(info.enemy),0)):return false
	return game.current_port_id()==info.ports[0] or (info.has("issuer") and game.current_port_id()==info.ports[1])

func has_peace() -> bool:
	var active: Dictionary = state.contract
	if active.is_empty(): return false
	return (active.progress >= 70 and active.trust >= 30 and active.counts.size() >= 2) or (active.mode == "war" and active.progress >= 100)

func _end(game,day: int, message: String) -> String:
	if state.contract.id.begins_with("front/"):
		game.merchant_board.World.flash(game.merchant_board,game,day,terms(state.contract.id).name+"结束。"+message)
	elif state.contract.mode=="war":
		var nation: String = Court.COUNTRY_NAMES[int(terms(state.contract.id).enemy)]
		game.merchant_board.World.flash(game.merchant_board,game,day,"本会与%s的参战委托结束。%s"%[nation,message])
	state.cooldown[str(terms(state.contract.id).enemy)] = day + TERM
	state.contract = {}
	state.last = message
	return message

# Apply elapsed shipping time under the previous day's blockade before
# a monthly port transfer or armistice changes the list of blocked yards.
func advance_shipping(game, old_day: int, day: int) -> void:
	if not state.contract.is_empty():
		for j in game.merchant_board.state.jobs:
			if j.has("carrier") and game.realm_port_blocked(j.to):
				var frozen:=maxi(0,mini(day,int(state.contract.deadline))-old_day)
				j.carrier.due+=frozen
				j.deadline+=frozen
	var order: Dictionary = state.order
	if not order.is_empty() and int(order.days_left) > 0:
		if order.get("stored",false):return
		var blocked:=ShipContract.blockade(game)>=0
		var resume:=old_day
		if blocked:resume=day if state.contract.is_empty() else clampi(int(state.contract.deadline),old_day,day)
		var saved:int=game.merchant_board.Voyage.Rare.Witness.blockade(game,self,old_day,resume,resume<day)
		order.days_left=maxi(0,int(order.days_left)-(day-resume)-saved)

		if order.days_left==0:
			game.merchant_board._note("第 %d 号订单已抵达%s，请到船厂验收。"%[state.serial,port_name(ShipContract.destination(self))])

func advance(game, day: int) -> void:
	if not state.contract.is_empty() and day >= int(state.contract.deadline):
		_end(game,int(state.contract.deadline), "约期届满，双方停火。")

func visit_yard(game) -> void:
	var port: int = game.current_port_id()
	if game._at_fleet_shipyard() and _yard_available(game,port):
		state.yards[str(port)] = true

func depart(port: int) -> void:
	state.departure = port

func dock(port: int, sea_days: int) -> void:
	var from := int(state.departure)
	state.departure = -1
	if from < 0 or from == port or port < 0: return
	state.return_port=from
	var key := _lane_key(from,port)
	var days := maxi(2, sea_days)
	state.lanes[key] = mini(int(state.lanes.get(key,days)),days)

static func _lane_key(a: int, b: int) -> String:
	return "%d:%d" % [mini(a,b),maxi(a,b)]

func _route_days(game, source: int, target: int) -> int:
	return int(shipping_route(game,source,target).get("days",-1))

func shipping_route(game, source: int, target: int) -> Dictionary:
	var preceding:={}
	var distances := {str(source):0}
	var reached := {}
	while true:
		var next := -1
		var best := 1000000000
		for key: String in distances:
			if not reached.has(key) and int(distances[key]) < best:
				next = key.to_int()
				best = int(distances[key])
		if next < 0:return {}
		if next == target:
			var route:=[]
			while next!=source:
				route.push_front([next,best-int(distances[str(next)])])
				next=preceding[next]
			route.push_front([source,best])
			return {"days":best,"route":route}
		reached[str(next)] = true
		for lane: String in state.lanes:
			var left := lane.get_slice(":",0).to_int()
			var right := lane.get_slice(":",1).to_int()
			var other := right if left == next else left if right == next else -1
			if other < 0 or game.realm_port_blocked(other): continue
			var time := best + int(state.lanes[lane])
			if time<int(distances.get(str(other),1000000000)):
				preceding[other]=next
				distances[str(other)]=time
	return {}

func reserved() -> int:
	return int(not state.order.is_empty())

func yard_busy(port: int) -> bool:
	return not state.order.is_empty() and int(state.order.source) == port and int(state.order.days_left) > int(state.order.transit)

func _yard_available(game, port: int) -> bool:
	return Yard.campaign_industry(port) >= 0 and not game.realm_port_blocked(port) and not game.economy.port_state(port).is_empty()

func can_charter(game) -> bool:
	var port: int = game.current_port_id()
	return int(state.charter) < 0 and _yard_available(game,port) and game._at_fleet_shipyard() and game.merchant_board.active() and game.balance >= CHARTER_PRICE and game.economy.trade_fame >= 300

func debit_order(game,amount:int) -> bool:
	if amount<0 or int(game.balance)+maxi(0,int(game.bank_account))<amount:return false
	var bank:=mini(amount,maxi(0,int(game.bank_account)))
	if bank>0:game._set_bank_account(game.bank_account-bank,false)
	game.balance-=amount-bank
	return true

func collect_remittance(game) -> int:
	if not game._can_use_merchant_counter(6) or state.charter<0:return 0
	var received:int=game.credit_cash(state.remittance)
	state.remittance-=received
	return received

func order_quote(game, port: int, model: String, material: String) -> Dictionary:
	var target := int(state.charter)
	if target < 0 or port == target or not state.yards.has(str(port)) or not _yard_available(game,port): return {}
	if not game._fleet_yard.contract(str(port)).is_empty(): return {}
	var lane:=shipping_route(game,port,target)
	if lane.is_empty():return {}
	var transit:=int(lane.days)
	if Regional.entries.has(model) and (Regional.entries[model].get("unique",false) or Regional.entries[model].has("company") or Regional.entries[model].has("job")): return {}
	var industry: int = int(game.economy.port_state(port).get("industry",0))
	if material not in Yard.campaign_materials(industry): return {}
	var quote: Dictionary = game._local_quote(port,model,industry,material)
	if quote.is_empty(): return {}
	quote.route=lane.route
	quote.transit = transit
	quote.total = int(quote.price) + (0 if state.discount else ceili(int(quote.price) * 0.08)) + SHIPPING_RATE * transit
	if quote.total>game.BANK_CASH_CAP or int(quote.days)<1 or int(quote.days)+transit>600000000:return {}
	return quote

func task_ports(id: String, kind: String) -> Array:
	var ports: Array = terms(id).ports
	if id.begins_with("front/") and kind=="exchange":return [ports[1],ports[0]]
	match kind:
		"escort": return [ports[0],ports[1]]
		"exchange": return [ports[0],ports[2]]
		"docket": return [ports[1],ports[0]]
		"grain": return [ports[2],ports[1]]
	return []

func shipping_points() -> int:
	var active: Dictionary = state.contract
	if active.is_empty() or active.mode != "war": return 0
	var count := int(active.counts.get("shipping",0))
	return _points("shipping",count,int(active.progress))

static func _points(kind: String, count: int, progress: int) -> int:
	if count >= 2: return 0
	return mini(100-progress,floori(float(TASKS[kind].progress)/(1+count)))

func reward_preview(kind:String) -> Vector2i:
	var active:Dictionary=state.contract
	if active.is_empty() or not TASKS.has(kind):return Vector2i.ZERO
	var count:=int(active.counts.get(kind,0))
	if count>=2:return Vector2i.ZERO
	var trust:=mini(100-int(active.trust),floori(float(TASKS[kind].trust)/(1+count)))
	return Vector2i(_points(kind,count,int(active.progress)),trust)

func _credit(kind: String) -> String:
	var active: Dictionary = state.contract
	var task: Dictionary = TASKS[kind]
	var count := int(active.counts.get(kind,0))
	if count >= 2 or (kind == "shipping" and shipping_points() == 0): return ""
	var award:=reward_preview(kind)
	active.counts[kind] = count + 1
	active.progress = int(active.progress)+award.x
	active.trust = int(active.trust)+award.y
	return "%s已登记。战果 %d，互信 %d。" % [task.name,active.progress,active.trust]

func victory(id: String) -> String:
	if not military_enemy(id) or state.contract.victories.has(id): return ""
	state.contract.victories.append(id)
	return _credit("battle")

func action(game, key: String, arg := "", source := -1, material := "teak") -> String:
	var port: int = game.current_port_id()
	var day: int = game._bank_elapsed_days
	var active: Dictionary = state.contract
	var counter: bool = game._can_use_merchant_counter(6)
	match key:
		"war", "aid":
			if not counter or not can_accept(game,arg): return ""
			var info:Dictionary=offers(game)[arg]
			var enemy := int(info.enemy)
			if key == "war" and (game.country_id == enemy or game.realm_port_nation(port) == enemy): return ""
			state.contract = {"id":arg,"mode":key,"day":day,"deadline":day+TERM,"progress":0,"trust":0,"counts":{},"victories":[],"task":""}
			state.last=""
			if info.has("issuer"):
				state.contract["station"]=info.ports[1]
				game.merchant_board.World.flash(game.merchant_board,game,day,"本会响应%s，%s为接应港。%s"%[info.name,port_name(info.ports[1]),"临时封锁%s港口。"%Court.COUNTRY_NAMES[enemy] if key=="war" else "民间援助保持通航。"])
			elif key=="war":game.merchant_board.World.flash(game.merchant_board,game,day,"本会接受%s，%s港口临时封锁，期限 %d 天。"%[CONTRACTS[arg].name,Court.COUNTRY_NAMES[enemy],TERM])
			return "已签参战委托。敌国舰队和港口实施临时敌对。" if key == "war" else "已加入民间援助。各国仍按原关系通行。"
		"withdraw", "peace":
			if not counter or active.is_empty(): return ""
			if key == "withdraw": return _end(game,day,"已退出争端，临时敌对解除。")
			if not has_peace() or port != int(terms(active.id).ports[0]): return ""
			if arg not in ["discount","funds"]: return ""
			var info:=terms(active.id)
			if info.has("issuer") and Fronts.match_war(game.merchant_board,active.id,game.country_id).is_empty():return ""
			if arg == "discount":
				if state.discount:return ""
				state.discount=true
			if arg == "funds": game.credit_cash(3000 if active.mode == "war" else 1200)
			if info.has("issuer"):
				var result:=_end(game,day,"已促成两国和谈，恢复通航。")
				Fronts.sign(game,day,info)
				return result
			return _end(game,day,"已签署和约，恢复通航。")
		"task":
			if not counter or active.is_empty() or active.task != "" or int(active.counts.get(arg,0)) >= 2: return ""
			var ports := task_ports(active.id,arg)
			if ports.is_empty() or port != int(ports[0]): return ""
			active.task = arg
			return "已领取%s差遣，请前往%s。" % [TASKS[arg].name,port_name(int(ports[1]))]
		"deliver":
			if not counter or active.is_empty() or active.task == "": return ""
			var kind := str(active.task)
			if port != int(task_ports(active.id,kind)[1]): return ""
			if kind == "grain" and not game.take_goods(GRAIN,12): return ""
			if kind == "exchange":
				if game.balance < 1800: return ""
				game.balance -= 1800
			if kind == "escort":
				var food: int = 8 * game.SUPPLY_SCALE
				var stock: int = game.ship_supply(0,"food")
				if stock < food: return ""
				game._set_ship_supply(0,"food",stock-food)
			active.task = ""
			return _credit(kind)
		"cancel_task":
			if not counter or active.is_empty() or active.task == "": return ""
			active.task = ""
			return "已退回差遣。"
		"charter":
			if not can_charter(game): return ""
			game.balance -= CHARTER_PRICE
			state.charter = port
			return "%s自治港区已开设，船厂现可办理跨港订造。" % port_name(port)
		"order":
			if not _at_charter(game) or reserved() > 0 or not game.realm_ship_room(): return ""
			var quote := order_quote(game,source,arg,material)
			if quote.is_empty() or state.serial>=600000000:return ""
			var bank_paid:=mini(quote.total,maxi(0,game.bank_account))
			if not debit_order(game,int(quote.total)):return ""
			state.serial += 1
			state.order = {"source":source,"id":arg,"material":material,"days_left":int(quote.days)+int(quote.transit),"transit":int(quote.transit),"paid":int(quote.total),"hull_paid":int(quote.price),"service_fee":int(quote.total)-int(quote.price)-SHIPPING_RATE*int(quote.transit)}
			state.order.merge({"route":quote.route,"bank_paid":bank_paid,"waiver_used":state.discount,"work_days":int(quote.days)})
			state.discount = false
			return "第 %d 号订单已足额托管，已预留一艘船位。" % int(state.serial)
		"collect":
			var order: Dictionary = state.order
			if order.is_empty() or int(order.days_left)>0 or game.fleet_prizes.size()>=Battle.FLEET_LIMIT-1:return ""
			if port!=ShipContract.destination(self) or not game._at_fleet_shipyard() or not _yard_available(game,port):return ""
			var spec := Yard.ordered_ship(order)
			if spec.is_empty(): return ""
			game._append_yard_vessel("realm-%d" % int(state.serial),order.id,spec)
			state.order = {}
			return "%s已在%s船坞交付，请安排船员。" % [spec.name,port_name(port)]
	return ""

func _at_charter(game) -> bool:
	return int(state.charter) == game.current_port_id() and game._at_fleet_shipyard() and not game.realm_port_blocked(int(state.charter))

func restore(raw: Variant, day: int) -> bool:
	if not raw is Dictionary: return false
	if raw.is_empty(): return true
	if not _int_in(raw.get("grace",0),0,day+3): return false
	if not _int_in(raw.get("return_port",-1),-1,Ports.data.size()-1):return false
	if not _int_in(raw.get("charter"),-1,Ports.data.size()-1) or not _int_in(raw.get("departure"),-1,Ports.data.size()-1): return false
	if raw.charter >= 0 and Yard.campaign_industry(int(raw.charter)) < 0: return false
	if not _int_in(raw.get("serial"),0,600000000) or not raw.get("discount") is bool: return false
	if not raw.get("last") is String or raw.last.length() > 160: return false
	for key in ["contract","cooldown","yards","lanes","order"]:
		if not raw.get(key) is Dictionary: return false
	for nation in raw.cooldown:
		if not nation is String or nation != str(nation.to_int()) or not Court._nation_valid(nation.to_int()) or not _int_in(raw.cooldown[nation],0,day+TERM): return false
	for port in raw.yards:
		if not port is String or not port.is_valid_int() or str(port.to_int()) != port or port.to_int() not in range(Ports.data.size()) or Yard.campaign_industry(port.to_int()) < 0 or raw.yards[port] != true: return false
	for lane in raw.lanes:
		if not lane is String or lane.get_slice_count(":") != 2: return false
		var a: String = lane.get_slice(":",0)
		var b: String = lane.get_slice(":",1)
		if not a.is_valid_int() or not b.is_valid_int() or not _int_in(a.to_int(),0,Ports.data.size()-1) or not _int_in(b.to_int(),a.to_int()+1,Ports.data.size()-1): return false
		if lane != _lane_key(a.to_int(),b.to_int()) or not _int_in(raw.lanes[lane],2,600000000): return false
	var active: Dictionary = raw.contract
	if not active.is_empty():
		var id=active.get("id")
		if not id is String or (not CONTRACTS.has(id) and not id.begins_with("front/")):return false
		if id.begins_with("front/"):
			if id.get_slice_count("/")!=5 or not _int_in(active.get("station"),0,145):return false
			for i in range(1,5):
				var part:String=id.get_slice("/",i)
				if not part.is_valid_int() or part!=str(int(part)) or not _int_in(int(part),0,Court.JAPAN if i<=2 else Fronts.Data.data.regions.size()-1 if i==3 else day):return false
			if not Court._nation_valid(id.get_slice("/",1).to_int()) or not Court._nation_valid(id.get_slice("/",2).to_int()):return false
			if id.get_slice("/",1)==id.get_slice("/",2):return false
		if active.get("mode") not in ["aid","war"]: return false
		if not _int_in(active.get("day"),maxi(0,day-TERM+1),day) or active.get("deadline") != active.day+TERM: return false
		if not _int_in(active.get("progress"),0,100) or not _int_in(active.get("trust"),0,100): return false
		if not active.get("counts") is Dictionary or not active.get("victories") is Array or active.victories.size()>5: return false
		for kind in active.counts:
			if not TASKS.has(kind) or not _int_in(active.counts[kind],1,2): return false
		if active.get("task") not in ["","escort","docket","grain","exchange"]: return false
		var expected:int=CONTRACTS[id].enemy if CONTRACTS.has(id) else int(id.get_slice("/",2))
		for fleet in active.victories:
			if not fleet is String: return false
			if FleetCatalog.national_affiliation(fleet) == expected: continue
			if expected < Court.MING or escort_nation(fleet) != expected: return false
	if not _int_in(raw.get("charter_day",-1),-1,day) or not _int_in(raw.get("remittance",0),0,9007199254740991):return false
	if raw.charter<0 and (raw.get("charter_day",-1)>=0 or raw.get("remittance",0)>0):return false
	var order: Dictionary = raw.order
	if not order.is_empty():
		if raw.charter < 0 or raw.serial < 1 or not _int_in(order.get("source"),0,Ports.data.size()-1) or order.source == raw.charter: return false
		if not raw.yards.has(str(int(order.source))) or not order.get("id") is String or not Yard.CAMPAIGN_MATERIALS.has(order.get("material")): return false
		if not _int_in(order.get("paid"),1,600000000) or not _int_in(order.get("transit"),2,600000000) or not _int_in(order.get("days_left"),0,600000000): return false
		if order.has("hull_paid") and not _int_in(order.hull_paid,1,int(order.paid)-int(order.transit)*SHIPPING_RATE):return false
		if order.has("service_fee") and not _int_in(order.service_fee,0,int(order.paid)-int(order.get("hull_paid",1))-int(order.transit)*SHIPPING_RATE):return false
		if order.has("work_days"):
			if not _int_in(order.work_days,1,600000000) or int(order.days_left)>int(order.work_days)+int(order.transit):return false
			if not _int_in(order.get("bank_paid"),0,int(order.paid)) or not order.get("waiver_used") is bool:return false
			if order.waiver_used and order.get("service_fee",0)!=0:return false
		elif order.has("bank_paid") or order.has("waiver_used"):return false
		if not ShipContract.valid_route(self,raw) or Yard.ordered_ship(order).is_empty(): return false
	state = raw.duplicate(true)
	# Without an itemized hull price there is no proof of a refundable fee.
	if not state.order.has("hull_paid"):state.order.erase("service_fee")
	if not state.order.has("service_fee"):
		for key in ["work_days","bank_paid","waiver_used"]:state.order.erase(key)
	for key in ["relay","pickup","work_days","bank_paid","hull_paid","service_fee","paid","days_left","transit","source"]:
		if state.order.has(key):state.order[key]=int(state.order[key])
	if not state.contract.is_empty():
		for field in ["day","deadline","progress","trust","station"]:
			if state.contract.has(field):state.contract[field]=int(state.contract[field])
		for kind in state.contract.counts:
			state.contract.counts[kind]=int(state.contract.counts[kind])
	if state.has("return_port"):state.return_port=int(state.return_port)
	state.charter_day=int(raw.get("charter_day",-1))
	state.remittance=int(raw.get("remittance",0))
	state.get_or_add("grace",0)
	for key in ["grace","charter","departure","serial"]:state[key]=int(state[key])
	for table in [state.lanes,state.cooldown]:
		for key in table:table[key]=int(table[key])
	return true

static func _int_in(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floor(value) and value >= low and value <= high
