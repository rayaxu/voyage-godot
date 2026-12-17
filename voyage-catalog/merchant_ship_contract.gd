extends RefCounted
## Ship contract accounting. Never infer refundable work from a modern yard
## quote: old saves may lack a breakdown or use a different industrial level.

static func at_counter(game) -> bool:
	var r=game.merchant_realm
	if r.state.charter<0 or not game._at_fleet_shipyard():return false
	var here:int=game.current_port_id()
	return r._yard_available(game,here) and (here==r.state.charter or game.realm_port_blocked(r.state.charter))

static func cancellation(game) -> Dictionary:
	var r=game.merchant_realm
	var o:Dictionary=r.state.order
	if not at_counter(game) or o.is_empty() or o.days_left<=o.transit:return {}
	for field in ["hull_paid","work_days","bank_paid","waiver_used","service_fee"]:
		if not o.has(field):return {}
	var left:=int(o.days_left)-int(o.transit)
	var days:=int(o.work_days)
	if left>days or left<=0:return {}
	var full:=left==days
	@warning_ignore("integer_division")
	var hull:=int(o.hull_paid)*left/days
	var paid:=int(o.paid)
	var shipping:=paid-int(o.hull_paid)-int(o.service_fee)
	var service:=int(o.service_fee) if full else 0
	var total:=hull+shipping+service
	if shipping<0 or total<1 or total>paid:return {}
	var bank_room:=0 if game.bank_account<0 else maxi(0,game.BANK_ACCOUNT_CAP-game.bank_account)
	var cash_room:=maxi(0,game.BANK_CASH_CAP-game.balance)
	var bank:=mini(bank_room,mini(total,o.bank_paid))
	var cash:=mini(cash_room,total-bank)
	# Overflow can still go to savings if the till is full. Never silently
	# offset a loan, and never discard a coin against a capped account.
	bank=mini(bank_room,total-cash)
	var pending:=total-cash-bank
	return {"serial":int(r.state.serial),"from":int(o.source),"counter":int(game.current_port_id()),
		"model":str(o.id),"wood":str(o.material),"paid":paid,"days":days,"finished":days-left,
		"hull":hull,"shipping":shipping,"service":service,"retained":paid-total,"total":total,
		"bank":bank,"cash":cash,"pending":pending,"waiver":full and o.waiver_used and not r.state.discount,
		"can_settle":pending<=game.BANK_ACCOUNT_CAP-int(r.state.remittance)}

static func cancel(game,expected:Dictionary) -> String:
	var q:=cancellation(game)
	if q.is_empty() or q!=expected or not q.can_settle:return ""
	var state:Dictionary=game.merchant_realm.state
	state.order={}
	if q.waiver:state.discount=true
	if q.bank>0:game._set_bank_account(game.bank_account+q.bank,false)
	game.balance+=q.cash
	state.remittance+=q.pending
	var message:="第 %d 号船单已撤，退回 %d 金，收取工料及代办费 %d 金。"%[q.serial,q.total,q.retained]
	if q.pending>0:message+="公会暂存 %d 金。"%q.pending
	if q.waiver:message+="代办费减免已归还。"
	game.merchant_board._note(message)
	return message

static func destination(r) -> int:
	return int(r.state.order.get("pickup",r.state.charter))

static func station(r) -> int:
	var o:Dictionary=r.state.order
	if o.is_empty():return -1
	var last:=int(o.source)
	for stop in o.get("route",[]):
		if int(stop[1])<int(o.days_left):break
		last=int(stop[0])
	return last

static func blockade(game) -> int:
	var r=game.merchant_realm
	var o:Dictionary=r.state.order
	if o.is_empty() or o.days_left==0:return -1
	var port:=station(r)
	if game.realm_port_blocked(port):return port
	for stop in o.get("route",[]):
		if int(stop[1])<int(o.days_left) and game.realm_port_blocked(int(stop[0])):return int(stop[0])
	if game.realm_port_blocked(destination(r)):return destination(r)
	return -1

static func store(game,serial:int,value:bool) -> String:
	var r=game.merchant_realm
	var o:Dictionary=r.state.order
	if not at_counter(game) or r.state.serial!=serial or o.is_empty() or o.days_left<=o.transit:return ""
	if o.get("stored",false)==value or (value and blockade(game)<0):return ""
	if value:o.stored=true
	else:o.erase("stored")
	var msg:="第 %d 号船单留在%s船厂，复工前不再计日。"%[serial,r.port_name(o.source)] if value else "第 %d 号船单已请船厂复工，遇封港仍须等候。"%serial
	game.merchant_board._note(msg)
	return msg

# A diversion is a new delivery from the last port reached. A partly sailed
# leg cannot be cashed out, nor can it advance a second route for free.
static func neutral_ports(game) -> Array:
	var r=game.merchant_realm
	var o:Dictionary=r.state.order
	var options:=[]
	if not at_counter(game) or o.is_empty() or o.get("stored",false) or blockade(game)<0:return options
	var origin:=station(r)
	if game.realm_port_blocked(origin):return options
	var work:=maxi(0,int(o.days_left)-int(o.transit))
	var afloat:=int(o.days_left)<=int(o.transit)
	var allowance:=mini(o.transit,o.days_left)
	for key in r.state.yards:
		var p:=int(key)
		if p in [origin,int(o.source),destination(r),int(r.state.charter)]:continue
		if game.realm_port_nation(p)!=game.Economy.NEUTRAL or not r._yard_available(game,p):continue
		var lane:Dictionary=r.shipping_route(game,origin,p)
		if lane.is_empty():continue
		var extra:=maxi(0,int(lane.days)-allowance)*int(r.SHIPPING_RATE)
		if int(o.paid)+extra>game.BANK_CASH_CAP:continue
		options.append({"serial":int(r.state.serial),"origin":origin,"port":p,"days":lane.days,"route":lane.route,
			"work":work,"at_sea":afloat,"extra":extra,"paid":int(o.paid),"left":int(o.days_left)})
	options.sort_custom(func(a,b):return a.days<b.days if a.days!=b.days else a.port<b.port)
	return options

static func redirect(game,expected:Dictionary) -> String:
	var r=game.merchant_realm
	for q in neutral_ports(game):
		if q!=expected:continue
		var o:Dictionary=r.state.order
		var bank:=mini(q.extra,maxi(0,game.bank_account))
		if not r.debit_order(game,q.extra):return ""
		if o.has("bank_paid"):o.bank_paid+=bank
		o.paid+=q.extra
		o.pickup=q.port
		o.route=q.route
		if q.at_sea:o.relay=q.origin
		o.transit=q.days
		o.days_left=q.days+q.work
		var msg:="第 %d 号船单改送%s，补运费 %d 金。请在当地船厂验收。"%[r.state.serial,r.port_name(q.port),q.extra]
		game.merchant_board._note(msg)
		return msg
	return ""

static func valid_route(r,raw:Dictionary) -> bool:
	var o:Dictionary=raw.order
	if o.has("stored") and (not o.stored is bool or (o.stored and o.days_left<=o.transit)):return false
	if o.has("pickup"):
		if not r._int_in(o.pickup,0,r.Ports.data.size()-1) or o.pickup in [o.source,raw.charter]:return false
		if not raw.yards.has(str(int(o.pickup))) or not o.has("route"):return false
	if o.has("relay"):
		if not o.has("pickup") or o.days_left>o.transit or not r._int_in(o.relay,0,r.Ports.data.size()-1):return false
	if not o.has("route"):return true
	if not o.route is Array or o.route.size()<2 or o.route.size()>r.Ports.data.size():return false
	var previous:=-1
	var last:=int(o.transit)
	var used:={}
	for stop in o.route:
		if not stop is Array or stop.size()!=2 or not r._int_in(stop[0],0,r.Ports.data.size()-1) or not r._int_in(stop[1],0,last):return false
		var here:=int(stop[0])
		if used.has(here):return false
		used[here]=true
		if previous<0:
			if here!=o.get("relay",o.source) or stop[1]!=last:return false
		else:
			var key:String=r._lane_key(previous,here)
			if not raw.lanes.has(key) or last-int(stop[1])<int(raw.lanes[key]):return false
		previous=here
		last=int(stop[1])
	return previous==o.get("pickup",raw.charter) and last==0
