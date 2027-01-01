extends RefCounted
# Active voyages, not forecasts, generate the two sources of evidence here.
const MAP_ID:="E19"
const SPICE_ID:="E20"
const SOUNDINGS:={32:1,29:2}
const PASSAGE:=[29,32,33]
const SPICES:=[0,1,2,3,5,51,63,64,116]
const COMPANIES=preload("res://data/merchant_companies.json")
const DAYS:=120

static func shipment(board,ship:Dictionary)->void:
	if not board.active() or int(ship.get("zone",-1))!=12 or not ship.get("paid",false):return
	landing(board,ship,int(ship.to))

static func landing(board,ship:Dictionary,port:int)->void:
	if board.region(port)!=12:return
	var cargo:Dictionary=ship.get("freight",{})
	if int(cargo.get("good",-1)) not in SPICES or int(cargo.get("units",0))<=0:return
	var book:Dictionary=board.state.world.voyage
	if book.seen.has(SPICE_ID):
		book.erase("spices")
		return
	var day:=int(board.state.start+board.state.day)
	var loads:Dictionary=book.get_or_add("spices",{})
	for id in loads.keys():
		if day-int(loads[id].day)>=DAYS:loads.erase(id)
	loads[ship.id]={"day":day,"units":int(cargo.units),"to":port,"good":int(cargo.good)}

static func incoming(state:Dictionary,day:int)->Dictionary:
	var loads:Dictionary=state.get("spices",{})
	var amount:=0
	var companies:=0
	for row in loads.values():
		if day-int(row.day)>=DAYS:continue
		amount+=int(row.units)
		companies+=1
	return {"amount":amount,"companies":companies}

static func eligible(game,id:String,state:Dictionary)->bool:
	if id==MAP_ID:return state.facts.get("survey",0)>0
	if id!=SPICE_ID:return false
	var arrivals:=incoming(state,game._bank_elapsed_days)
	return arrivals.companies>=2 and arrivals.amount>=120

static func lead(game,id:String,state:Dictionary)->String:
	if id==MAP_ID:return "安特卫普与伦敦的进港水道"
	var arrivals:=incoming(state,game._bank_elapsed_days)
	return "核过近四个月 %d 家商会的末笔货单，南洋已卸香料 %d 箱。"%[arrivals.companies,arrivals.amount]

static func signed(game,id:String,branch:int)->String:
	var book:Dictionary=game.merchant_board.state.world.voyage
	if id==MAP_ID:
		book.facts.sounding=0
		return "请亲自驶抵安特卫普和伦敦，两港先后不限。回函须凭两次测深记录核销。"
	if id==SPICE_ID:
		book.erase("spices")
		if branch==0:
			game.merchant_board.Voyage.publish(game,86,2,-18,24,"香料仓腾位，胡椒折卖")
			return "马六甲胡椒降价二十四日。可自行买进，舱位与货款照算。"
		game.merchant_board.Voyage.publish(game,85,2,22,24,"果阿商人接手南洋积货")
		return "果阿收货行已抬价收胡椒，二十四日后封账。"
	return ""

static func dock(game,book:Dictionary,port:int,passage:int)->void:
	var origin:=int(book.voyage_origin)
	if passage<0 or origin<0 or port==origin:return
	var b=game.merchant_board
	var facts:Dictionary=book.facts
	if SOUNDINGS.has(port) and book.letters.any(func(row):return row.id==MAP_ID):
		var before:=int(facts.get("sounding",0))
		facts.sounding=before|int(SOUNDINGS[port])
		if before!=int(facts.sounding):
			b._note("%s进港测深已记入图册。%s"%[b.Map.data[port].name,missing(book)])
	var pilot:Dictionary=book.get("pilot",{})
	if not pilot.is_empty() and pilot.remaining>0 and origin in PASSAGE and port in PASSAGE:
		var paid:int=game.credit_cash(180)
		pilot.remaining-=1
		b._note("%s领港费实收 %d 金，契内尚余 %d 趟。"%[b.Map.data[port].name,paid,pilot.remaining])
		if pilot.remaining==0:book.erase("pilot")

static func missing(book:Dictionary)->String:
	match int(book.facts.get("sounding",0)):
		0:return "待亲航安特卫普、伦敦。"
		1:return "还缺伦敦的测深记录。"
		2:return "还缺安特卫普的测深记录。"
	return ""

static func expire(book:Dictionary,day:int)->void:
	if book.has("pilot") and int(book.pilot.end)<=day:book.erase("pilot")

static func escort(game,source:int,to:int)->bool:
	if not game.merchant_board.active():return false
	var pilot:Dictionary=game.merchant_board.state.world.voyage.get("pilot",{})
	return not pilot.is_empty() and int(pilot.end)>game._bank_elapsed_days and int(pilot.remaining)==0 \
		and source!=to and game.merchant_board.region(source)==4 and game.merchant_board.region(to)==4

static func summary(game)->String:
	var book:Dictionary=game.merchant_board.state.world.voyage
	var pilot:Dictionary=book.get("pilot",{})
	if pilot.is_empty():return ""
	var left:=int(pilot.end)-int(game._bank_elapsed_days)
	if pilot.remaining==0:return "海峡公图　区内分舰队新航次遇袭率减 4 个百分点，最低 1%%，还剩 %d 日。"%left
	return "领港契　亲航伦敦、安特卫普、阿姆斯特丹任意两港，每趟 180 金。还剩 %d 趟、%d 日。"%[pilot.remaining,left]

static func finish(game,id:String,branch:int,option:int)->String:
	var book:Dictionary=game.merchant_board.state.world.voyage
	if id==MAP_ID:
		var public_chart:bool=(branch==option)
		book.pilot={"end":game._bank_elapsed_days+90,"remaining":0 if public_chart else 3}
		return summary(game)
	var destination:=85 if branch==0 else 86
	if option==0:
		# The Goa contract includes freight from Malacca. Keep the local bid
		# and any previously accepted contracts at their original prices.
		var floor_price:=30 if destination==85 else 12
		if not game.merchant_board.Voyage._order(game,destination,2,20,24,"南洋胡椒余货",floor_price):
			return "旧单还没交完，货主把订金留到了下趟。"
		var bill:Dictionary=book.orders[game.market_rates.bulletin_key(destination,2)]
		return "%s另收二十箱胡椒，每箱 %d 金。二十四日内，凭这张单子交货。"%[game.merchant_board.Map.data[destination].name,bill.price]
	var fame:int=game.economy.grant_trade_fame(55)
	game.merchant_board.Voyage.publish(game,destination,5,24,18,"香料铺改收生姜")
	return "%s十八日内加价收生姜。贸易声望 +%d。"%[game.merchant_board.Map.data[destination].name,fame]

static func whole(n:Variant,lo:int,hi:int)->bool:
	return (n is int or n is float) and is_finite(n) and n==floor(n) and n>=lo and n<=hi

static func valid(book:Dictionary,day:int)->bool:
	if book.facts.has("sounding") and (not book.seen.has(MAP_ID) or not whole(book.facts.sounding,0,3)):return false
	if book.has("pilot"):
		var p:Variant=book.pilot
		if not p is Dictionary or p.size()!=2 or not book.seen.has(MAP_ID):return false
		if book.facts.get("sounding",0)!=3 or book.pending.get("id")==MAP_ID or book.letters.any(func(r):return r.id==MAP_ID):return false
		if not whole(p.get("end"),day+1,day+90) or not whole(p.get("remaining"),0,3):return false
		p.end=int(p.end)
		p.remaining=int(p.remaining)
	if not book.has("spices"):return true
	if not book.spices is Dictionary or book.spices.size()>COMPANIES.data.companies.size():return false
	for firm in book.spices:
		if not firm is String or not COMPANIES.data.companies.any(func(c):return c.id==firm):return false
		var row:Variant=book.spices[firm]
		if not row is Dictionary or row.size()!=4:return false
		if not whole(row.get("day"),0,day) or not whole(row.get("units"),1,120) or not whole(row.get("good"),0,116) or int(row.good) not in SPICES:return false
		if not whole(row.get("to"),0,145) or not COMPANIES.data.regions[12].ports.any(func(port):return port.id==row.to):return false
		for k in row:row[k]=int(row[k])
	return true
