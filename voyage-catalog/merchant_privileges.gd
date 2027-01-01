extends RefCounted
## Both charter services share the board's 90-day election cycle.
static func wait_days(game) -> int:
	var realm=game.merchant_realm
	var board=game.merchant_board
	if not board.active() or realm.state.charter<0:return -1
	var used:=int(realm.state.get("charter_day",-1))
	var age:=int(board.state.day)
	var period:=int(board.PERIOD)
	return period-age%period if used>=int(board.state.start)+age-age%period else 0

static func status(game) -> String:
	var left:=wait_days(game)
	if left<0:return ""
	return "本季特许尚可用一次，保船与代运共用。" if left==0 else "本季特许已用，%d 天后恢复。"%left

static func partner_at(game,port:int) -> String:
	var b=game.merchant_board
	var z:int=b.region(port)
	if z<0:return ""
	if port==game.merchant_realm.state.charter or b.state.chairs.get(str(z),"")=="self":return "self"
	for firm in b.entrants(z):
		if b.Showdown.mark(b).get("id")==firm:continue
		if b._contact(firm) and not game.merchant_realm.hostile(b.Raids.FLAGS.find(b.firms[firm].flag)):
			return firm
	return ""

static func yards(game) -> Array:
	var realm=game.merchant_realm
	var order:Dictionary=realm.state.order
	var result:=[]
	if wait_days(game)!=0 or order.is_empty() or order.days_left<=order.transit:return result
	if order.get("stored",false) or order.has("pickup"):return result
	if not realm._at_charter(game) or not game.realm_port_blocked(order.source):return result
	var remaining:=maxi(0,int(order.days_left)-int(order.transit))
	var block:=maxi(0,int(realm.state.contract.deadline)-int(game._bank_elapsed_days))
	for key in realm.state.yards:
		var port:=int(key)
		if port==order.source or port==realm.state.charter:continue
		var carrier:=partner_at(game,port)
		if carrier=="":continue
		# Same material, design, local industry, free yard and known open route.
		var quote:Dictionary=realm.order_quote(game,port,order.id,order.material)
		if quote.is_empty():continue
		var transit:=int(quote.transit)
		var price:=int(quote.price)
		# Legacy orders combined the handling charge and hull cost. Credit
		# all prepaid construction charges when no separate figure exists.
		var prior:=int(order.get("hull_paid",int(order.paid)-int(order.transit)*realm.SHIPPING_RATE))
		var extra:=maxi(0,price-prior)+maxi(0,transit-int(order.transit))*int(realm.SHIPPING_RATE)
		if int(order.paid)+extra>game.BANK_CASH_CAP:continue
		result.append({"route":quote.route,"port":port,"firm":carrier,"charge":extra,"hull_paid":maxi(prior,price),
			"work":remaining,"transit":transit,"saved":block+int(order.transit)-transit})
	result.sort_custom(func(a,b):return a.saved>b.saved if a.saved!=b.saved else a.charge<b.charge)
	return result

static func transfer_ship(game,serial:int,expected:Dictionary) -> String:
	var r=game.merchant_realm
	if r.state.serial!=serial:return ""
	for q in yards(game):
		if q!=expected:continue
		var port:=int(q.port)
		var order:Dictionary=r.state.order
		var bank:=mini(q.charge,maxi(0,game.bank_account))
		if not r.debit_order(game,q.charge):return ""
		if order.has("bank_paid"):order.bank_paid+=bank
		order.route=q.route
		order.source=port
		order.days_left=q.work+q.transit
		order.transit=q.transit
		order.hull_paid=q.hull_paid
		order.paid=int(order.paid)+q.charge
		r.state.charter_day=game._bank_elapsed_days
		var message:="第 %d 号保船契已交%s船厂，补付 %d 金，预计 %d 天后到港。"%[serial,r.port_name(port),q.charge,order.days_left]
		game.merchant_board._note(message)
		return message
	return ""

static func charge(sales:int,freight:int) -> int:
	return maxi(ceili(0.08*sales),ceili(0.35*freight))

static func quote_job(game,j:Dictionary) -> Dictionary:
	var b=game.merchant_board
	var port:int=game.current_port_id()
	if wait_days(game)!=0 or not game._can_use_merchant_counter(6):return {}
	if j.has("carrier") or j.paired or j.bought!=j.qty or port==j.to or b.region(port)!=j.zone:return {}
	if game.realm_port_blocked(port) or game.realm_port_blocked(j.to):return {}
	var carrier:=partner_at(game,port)
	var units:=int(j.qty)-int(j.sold)
	if carrier=="" or units<=0 or game.merchant_stock(j.good)<units:return {}
	var origin:Dictionary=b.Map.data[port]
	var dest:Dictionary=b.Map.data[j.to]
	var days:=maxi(2,ceili(Vector2(origin.x,origin.y).distance_to(Vector2(dest.x,dest.y))/6.0))
	if int(b.state.day)+days>j.deadline:return {}
	var trade:int=game.economy.port_state(j.to).commerce
	var price:int=game.market_rates.price(j.to,j.good,false,trade,false)
	if price<=0:return {}
	var freight:int=b.reward(j,game._fleet_class)
	var fee:=charge(price*units,freight)
	return {"from":port,"firm":carrier,"days":days,"price":price,"freight":freight,
		"units":units,"fee":fee,"net":price*units+freight-fee}

static func consign(game,id:String,expected:Dictionary) -> bool:
	var b=game.merchant_board
	for j in b.state.jobs:
		if j.id!=id:continue
		var q:=quote_job(game,j)
		if q.is_empty() or q!=expected:return false
		# Mark first so the ordinary cargo removal cannot also fulfill this job.
		j["carrier"]={"port":q.from,"firm":q.firm,"due":int(b.state.day)+q.days,
			"price":q.price,"freight":q.freight}
		if not game.take_goods(j.good,q.units):
			j.erase("carrier")
			return false
		game.merchant_realm.state.charter_day=game._bank_elapsed_days
		b._note("已移交 %d 箱%s，运往%s，预计 %d 天。"%[q.units,b.Markets.data.names[j.good],b.Map.data[j.to].name,q.days])
		return true
	return false

static func valid_carrier(b,j:Dictionary,day:int) -> bool:
	var c=j.get("carrier")
	if not c is Dictionary or j.paired or j.bought!=j.qty or not c.get("firm") is String:return false
	if c.firm!="self" and not b.firms.has(c.firm):return false
	if not b._num(c.get("port"),b.Map.data.size()-1) or c.port==j.to or b.region(int(c.port))!=j.zone:return false
	if not b._num(c.get("due"),int(j.deadline)) or c.due<=day:return false
	if not b._num(c.get("price"),1000000) or c.price<1:return false
	if not b._num(c.get("freight"),640):return false
	return int(c.freight) in [b.reward(j,""),b.reward(j,"variant_es_1"),b.reward(j,"variant_nl_2")]

static func settle(game,j:Dictionary) -> void:
	var b=game.merchant_board
	var c:Dictionary=j.carrier
	var units:=int(j.qty)-int(j.sold)
	var gross:=int(c.price)*units
	var fee:=charge(gross,c.freight)
	var proceeds:=gross+int(c.freight)-fee
	var trade:int=game.economy.port_state(j.to).commerce
	game.market_rates.record_trade(j.to,j.good,false,units,c.price,trade)
	b.record_export(j.to,j.good,units)
	b.state.jobs.erase(j)
	b.record_sale(j.to,j.firm if j.partner else "self",gross)
	b.record_delivery(j)
	var paid:int=game.credit_cash(proceeds)
	if paid<proceeds:game.merchant_realm.state.remittance+=proceeds-paid
	b._note("%s商会在%s交割 %d 箱%s，扣代运费 %d 金，实收 %d 金。"%[
		b.label(j.firm),b.Map.data[j.to].name,units,b.Markets.data.names[j.good],fee,paid])
	b._update_rights(j.zone,j.firm)
