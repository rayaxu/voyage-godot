extends RefCounted
## The contract, cargo or captain named when the letter was sent must still match.
## Legacy letters lacking a signature may be closed, but never affect replacement ships.
static func lead(g,id:String)->String:
	match id:
		"E04":
			var contract:Dictionary=g.merchant_realm.state.contract
			return "" if contract.is_empty() else "%s@%d"%[contract.id,contract.day]
		"E06":
			for f in g.trade_convoys.snapshot():
				if f.voyages>=3 and f.state!="recalled" and not f.recall:
					return g.merchant_board.Voyage.Rare.key(f)
		"E07":
			var realm:Dictionary=g.merchant_realm.state
			if not realm.order.is_empty() and realm.order.days_left>0 and not realm.order.get("stored",false) and g.merchant_realm.ShipContract.blockade(g)>=0:
				return str(int(realm.serial))
		"E14":
			for j in g.merchant_board.state.jobs:
				if j.to==29 and j.bought>j.sold and not j.has("carrier"):return j.id
	return ""

static func caption(g,id:String,key:String)->String:
	var b=g.merchant_board
	match id:
		"E04":
			return str(g.merchant_realm.terms(key.get_slice("@",0)).get("name","当时的联合委托"))
		"E06":return b.Voyage.Rare.lead_text(g,"E18",key)
		"E07":return "第 %s 号船厂订单"%key
		"E14":
			var j:=bill(g,key)
			if j.is_empty():return "原货单已结清或撤销"
			return "%s商会　%s运往伦敦的%s，尚有 %d 箱待交。"%[b.label(j.firm),b.Map.data[j.origin].name,b.Markets.data.names[j.good],j.bought-j.sold]
	return key

static func bill(g,key:String)->Dictionary:
	for j in g.merchant_board.state.jobs:
		if j.id==key and j.to==29 and j.bought>j.sold and not j.has("carrier"):return j
	return {}

static func issue(g,id:String,key:String)->String:
	# Pre-signature letters and old save fixtures can only get a narrative response.
	if key.is_empty():return ""
	if id=="E06" and key.length()==64:
		var f:Dictionary=g.merchant_board.Voyage.Rare.convoy(g,key)
		if f.is_empty() or f.recall:return "船长已交回差事。可将这封信归档。"
	if id=="E07" and lead(g,id)!=key:return "原船单已复航或交割，毋须再付钱请人跑腿。"
	if id=="E14" and bill(g,key).is_empty():return "原单已结清或转托他人，不能改期。"
	return ""

static func clock(g,key:String,option:int)->String:
	var j:=bill(g,key)
	if j.is_empty():return "旧单已经销账。书记把多盖的那张票撕了。"
	if option==0:
		var fame:int=g.economy.grant_trade_fame(8)
		return "书记翻到昨日一页，在单上补了个押。照旧交货，贸易声望 +%d。"%fame
	# One waiting day and three days of leeway on just this outstanding bill.
	var room:=maxi(0,g.merchant_board.Voyage.Calendar.MAX_DAYS+365-int(j.deadline))
	var extension:=mini(room,4)
	j.deadline+=extension
	g._advance_bank_calendar(1)
	return "在伦敦等了一天，%s商会同意把这笔货的期限顺延 %d 天。"%[g.merchant_board.label(j.firm),extension]

static func wages(g,key:String,branch:int,option:int)->String:
	var f:Dictionary=g.merchant_board.Voyage.Rare.convoy(g,key)
	if branch==1 and option==1:
		return "船长把没动过的半份本钱退了回来，实收 %d 金。"%g.credit_cash(100)
	if f.is_empty() or f.recall:return "原船已经收班。随信的名册还留在伦敦，没动别船的账。"
	if branch==0 and option==0:
		var cash:=mini(100,2147483647-int(f.cash))
		f.cash+=cash
		return "船长签了收条。%s的营运账上添了 %d 金，船和人仍归你调派。"%[f.ship.name,cash]
	if branch==0:
		var fame:int=g.economy.grant_trade_fame(42)
		return "船长当众点清了工钱。几个刚上船的小伙子也领了一份。贸易声望 +%d。"%fame
	var gain:=mini(12,100-int(f.morale))
	f.morale+=gain
	var cash:=mini(100,2147483647-int(f.cash))
	f.cash+=cash
	return "%s留了 %d 金做周转，余钱给大伙儿安家。船上士气 +%d。"%[f.ship.name,cash,gain]

static func yard(g,key:String,branch:int,option:int)->String:
	var realm:Dictionary=g.merchant_realm.state
	var order:Dictionary=realm.order
	if order.is_empty() or key!=str(int(realm.serial)) or order.days_left<=0:
		return "船已抵埠，旧回执交还了船厂。没有再办一张新单。"
	if branch==0 and option==1:
		var paid:=int(order.get("service_fee",0))
		var refund:int=g.credit_cash(clampi(paid,0,120))
		order.paid-=refund
		if order.has("bank_paid"):order.bank_paid=mini(order.bank_paid,order.paid)
		if order.has("service_fee"):order.service_fee-=refund
		return "船厂收回错契，退回原单代办费 %d 金。原船照约交付。"%refund if refund>0 else "原单没有可退的代办费。船厂收回了错契，仍照原约交船。"
	if branch==1 and option==1:
		var fame:int=g.economy.grant_trade_fame(60)
		return "验船师在旧桅上找到了船厂的记号，照原契验收。贸易声望 +%d。"%fame
	if order.get("stored",false):return "船料封在原厂，尚未复工。船厂不敢擅开封条。"
	var days:=mini(3 if branch==0 else 5,maxi(0,int(order.days_left)-1))
	if days==0:return "船已到港外，明日开港便可入坞。"
	order.days_left-=days
	return "第 %s 号船单省了 %d 日的等候，尚需 %d 个通航日。封港时仍须等候。"%[key,days,order.days_left]
