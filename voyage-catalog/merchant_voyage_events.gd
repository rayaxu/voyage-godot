extends RefCounted

const Calls=preload("res://merchant_harbor_calls.gd")
const Letters=preload("res://merchant_correspondence.gd")
const Rare := preload("res://merchant_rare_events.gd")
const SCRIPT = preload("res://data/merchant_voyage_events.json")
const Registry = preload("res://overseas_registry.gd")
const Calendar = preload("res://uw2_core/world_state.gd")
const TRENDS = [
	[0,42,23,"陶器新式样走俏"], [1,15,-19,"酒船集中抵港"], [29,24,21,"冬装商号催收天鹅绒"],
	[32,21,-18,"纺织品压仓"], [44,13,24,"粮市正忙着备船"], [82,2,-20,"两批胡椒同日抵埠"],
	[86,3,22,"香料铺加价收货"], [94,17,20,"作坊提前采买生丝"], [130,7,23,"新焙茶引来买手"],
	[99,32,-18,"银号暂缓兑付"], [13,43,21,"玻璃工坊展销"], [85,2,20,"远洋货行订购胡椒"],
	[2,43,10,"城中宴饮，商人订购玻璃器皿"], [16,14,-12,"油坊开榨，新油装满栈房"],
	[19,13,14,"商队西行，驮夫采买口粮"], [23,35,-12,"矿船接连靠岸"], [24,19,15,"毡坊向各处收羊毛"],
	[25,21,-14,"织户赶在集日前交货"], [34,43,-10,"玻璃坊出窑，商人让价"],
	[37,33,-12,"矿车赶在封冻前进港"], [38,24,13,"行会赶制冬装"], [40,45,-13,"河水涨起，木排顺流而下"],
	[74,8,14,"咖啡商等着收下一船货"], [75,45,15,"船厂急收大料"], [77,38,-11,"商队带来一季的麝香"],
	[87,0,-12,"新摘的丁香挤满仓廊"], [89,25,16,"装货缺麻袋，布商上船收货"],
	[96,7,-10,"船家趁早市运来新茶"], [97,29,15,"珠铺为婚宴赶工"]
]
const COSTS = {"E01":[0,180],"E04":[90,0],"E06":[100,200],"E09":[45,0]}
const ARCHIVE_LIMIT = 24

# Imported buyers are destinations already present in the commodity ledger.
# The commissioning ports share prices with their regular exchange and convoys.
const SPECIAL_MARKETS={
	46:[131,135],47:[95,138],48:[99,136],49:[99,130],50:[86,143],51:[99,86],
	52:[131,139],53:[98,135],54:[138,132],55:[99,140],56:[94,136],57:[86,139],
	58:[29,32],59:[27,141],60:[86,133],61:[67,69],62:[4,26],
}

static var regional_trends:Array=[]

static func trends()->Array:
	if not regional_trends.is_empty():return regional_trends
	regional_trends=TRENDS.duplicate(true)
	for item in Registry.EXTRA.data.goods:
		var good:=int(item.id)
		var source:=int(item.origin)
		var name:String=item.name
		var bid:Array=item.get("buyers",SPECIAL_MARKETS.get(good,[]))
		regional_trends.append([source,good,-(10+good%5),name+"到货过多，货行腾仓"])
		for dest in bid:
			regional_trends.append([int(dest),good,11+good%6,name+"存货告急，商人催船"])
	return regional_trends

static func pick_trend(game,possible:Array,day:int,group:String,local_zone:int)->Array:
	var here:Array=possible.filter(func(row):return game.merchant_board.region(int(row[0]))==local_zone)
	# Often local. Retain a chance of hearing news from previously visited shores.
	if not here.is_empty() and _draw(game,"local/"+group,day,4)!=0:possible=here
	return possible[_draw(game,group,day,possible.size())]

static func initial() -> Dictionary:
	return {"facts":{},"pending":{},"letters":[],"archive":[],"seen":{},"orders":{},
		"last_long":-100,"last_short":-100,"market_day":-100,"last_sea":-1,
		"voyage_origin":-1,"voyage_loaded":false,"sailing_days":0,"short_roll":-4}

static func _state(game) -> Dictionary:
	return game.merchant_board.state.world.voyage

static func _entry(id: String) -> Dictionary:
	for row in SCRIPT.data:
		if row.id == id: return row
	return Rare.ROWS.get(id,{})

static func _draw(game, key: String, value: int, size: int) -> int:
	return int(("%s/%d/%s/%d" % [game.captain_id,game.merchant_board.state.start,key,value]).hash()) % size

static func _port_open(game, port: int) -> bool:
	if port < 0 or port >= Registry.ports.data.size() or game.realm_port_blocked(port): return false
	if port in [98,99,131] and not game.discoveries.japan_unlocked: return false
	if port == 97 and game.discoveries.changan_locked: return false
	return true

static func remember(game, key: String, amount := 1) -> void:
	if not game.merchant_board.active(): return
	var facts: Dictionary = _state(game).facts
	facts[key] = mini(1000000,int(facts.get(key,0))+amount)

static func discovery(game, site_id: int) -> void:
	var site: Dictionary = game.discoveries.site_record(site_id)
	if float(site.get("x",0)) >= 785 and float(site.get("x",0)) < 1180:
		remember(game,"eastern")

static func depart(game) -> void:
	if not game.merchant_board.active(): return
	var s := _state(game)
	s.voyage_origin = game.current_port_id()
	s.voyage_loaded = false
	for index in game.cargo_ships():
		if not game.ship_manifest(index).is_empty(): s.voyage_loaded = true

static func storm(game) -> void:
	if not game.merchant_board.active(): return
	var s := _state(game)
	s.facts["storm"] = game._bank_elapsed_days + 1
	s.facts["storm_passage"] = game._departure_day + 1

static func market_fill(game, port: int, good: int, buying: bool) -> void:
	if not game.merchant_board.active() or port < 0: return
	if port == 0: remember(game,"lisbon_trade")
	if good == 32 and not buying:
		var facts: Dictionary = _state(game).facts
		var at: int = game._departure_day
		if facts.get("silver_voyage",0) != at+1:
			facts.silver_voyage = at+1
			remember(game,"silver")

static func _market(game, port: int) -> void:
	var s := _state(game)
	var today: int = game._bank_elapsed_days
	if today-int(s.market_day) < 36: return
	var b = game.merchant_board
	var choices:Array=trends().filter(func(row):
		var where:=int(row[0])
		return (where==port or game.discoveries.port_seen(where)) and _port_open(game,where) and not game.market_rates.bulletins.has(game.market_rates.bulletin_key(where,int(row[1]))))
	var rise:Array=choices.filter(func(row):return row[2]>0)
	var fall:Array=choices.filter(func(row):return row[2]<0)
	var selection:Array=[]
	var zone:int=b.region(port)
	if not rise.is_empty():selection.append(pick_trend(game,rise,today,"rise",zone))
	if not fall.is_empty():
		# Avoid simultaneous sale and premium on the same commodity.
		if not selection.is_empty():fall=fall.filter(func(row):return row[1]!=selection[0][1])
		if not fall.is_empty():selection.append(pick_trend(game,fall,today,"fall",zone))
	if selection.is_empty(): return
	s.market_day = today
	for trend in selection:
		publish(game, int(trend[0]), int(trend[1]), int(trend[2]), 24 + _draw(game,"term",today,9), trend[3])

static func publish(game, port: int, good: int, shift: int, days: int, title: String) -> void:
	var b = game.merchant_board
	var today: int = game._bank_elapsed_days
	game.market_rates.publish_bulletin(port,good,shift,today+days,title)
	b.World.flash(b,game,today,"行情 · %s的%s%s，预计持续 %d 日。%s。"%[
		b.Map.data[port].name,b.Markets.data.names[good],"走高" if shift > 0 else "下跌",days,title])

static func _order(game, port: int, good: int, quantity: int, days: int, title: String, minimum_price := 0) -> bool:
	var rates = game.market_rates
	var price: int = rates.price(port,good,false,int(game.economy.port_state(port).commerce),false)
	if price <= 0: return false
	var key: String = rates.bulletin_key(port,good)
	var orders:Dictionary=_state(game).orders
	if orders.size()>=6 or orders.has(key):return false
	orders[key] = {"port":port,"good":good,"left":quantity,"price":maxi(minimum_price,ceili(price*1.15)),
		"end":game._bank_elapsed_days+days,"title":title}
	return true

static func expire(game, day: int) -> void:
	Rare.Passages.expire(_state(game),day)
	Calls.expire(_state(game),day)
	var book:=_state(game)
	if book.has("bond") and int(book.bond.end)<=day:book.erase("bond")
	var orders: Dictionary = _state(game).orders
	for key in orders.keys():
		if orders[key].end <= day: orders.erase(key)

static func order_quote(game, port: int, good: int, available: int) -> Dictionary:
	if not game.merchant_board.active() or available <= 0 or not _port_open(game,port): return {}
	var key: String = game.market_rates.bulletin_key(port,good)
	var order: Dictionary = _state(game).orders.get(key,{})
	if order.is_empty() or int(order.end) <= int(game._bank_elapsed_days): return {}
	var boxes := mini(available,int(order.left))
	return {"key":key,"units":boxes,"gold":boxes*int(order.price)}

static func settle_order(game, quote: Dictionary) -> void:
	var orders: Dictionary = _state(game).orders
	var row: Dictionary = orders[quote.key]
	row.left -= quote.units
	if int(row.left) == 0: orders.erase(quote.key)

static func deliver_order(game, port: int, good: int) -> String:
	if game.is_at_sea() or not game._can_use_port_services() or game.current_port_id() != port: return ""
	var quote := order_quote(game,port,good,game.merchant_stock(good))
	if quote.is_empty() or not game.take_goods(good,int(quote.units)): return ""
	settle_order(game,quote)
	var paid: int = game.credit_cash(int(quote.gold))
	game.merchant_board.record_sale(port,"self",int(quote.gold))
	return "交割 %d 箱，实收 %d 金。"%[int(quote.units),paid]

static func dock(game, passage: int) -> void:
	var b = game.merchant_board
	if not b.active() or passage < 0 or game.is_at_sea(): return
	var s := _state(game)
	# A channel crossing may finish before midnight. It earns the pilot fee
	# and soundings, without creating a sea day or rolling the daily events.
	if passage==0:
		var arrival:int=game.current_port_id()
		if int(s.voyage_origin)>=0 and arrival!=int(s.voyage_origin) and _port_open(game,arrival):
			Rare.Passages.dock(game,s,arrival,passage)
			s.voyage_origin=-1
		return
	if int(s.last_sea) == int(game._sea_days): return
	s.last_sea = game._sea_days
	s.sailing_days = int(s.sailing_days) + passage
	var port: int = game.current_port_id()
	var today: int = game._bank_elapsed_days
	if not _port_open(game,port): return
	if port == 130 and s.voyage_origin >= 0 and s.voyage_origin != port:
		var route := "fuzhou_%d" % int(s.voyage_origin)
		if int(s.facts.get(route,0)) >= 1 and not s.voyage_loaded: remember(game,"empty_fuzhou")
		remember(game,route)
	if port == 122: remember(game,"santa")
	if s.facts.get("storm_passage",0) == game._departure_day+1:
		s.facts["storm_region"] = b.region(port)+1
	Rare.Passages.dock(game,s,port,passage)
	Calls.dock(game,s,port)
	_market(game,port)
	announce_letters(game)
	if not game._port_interaction_available(): return
	if not s.pending.is_empty():
		var open_event := _entry(s.pending.id)
		if today-int(s.pending.day) >= 30:
			_archive(s,open_event,open_event.id,today,open_event.pass)
			s.pending = {}
	if not s.pending.is_empty() or s.letters.size() >= 2: return
	# An overdue survey waiting on a passage, or a sender under blockade,
	# must not suppress all other mail while one slot is still free.
	for letter in s.letters:
		if int(letter.due)>today:continue
		var sending:Dictionary=_sender(game,letter)
		if _port_open(game,int(sending.at)) and choice_issue(game,letter.id,letter.lead,true).is_empty():return
	var long_ready: bool = today-int(s.last_long) >= 30
	var sea: int = int(s.sailing_days)
	var short_ready: bool = sea-int(s.last_short) >= 8 and sea-int(s.short_roll) >= 4
	var candidates: Array = SCRIPT.data.filter(func(row):
		var long_form: bool = not row.follow.is_empty()
		return int(row.at) == port and not s.letters.any(func(letter):return letter.id==row.id) and today-int(s.seen.get(row.id,-360)) >= 360 and (
			long_ready if long_form else short_ready) and _eligible(game,row,passage))
	if long_ready:
		var rare := _rare_arrival(game, s, port, passage)
		if not rare.is_empty(): candidates = [rare]
	if candidates.is_empty(): return
	var long_forms: Array = candidates.filter(func(row):return not row.follow.is_empty())
	if long_forms.is_empty():
		s.short_roll = sea
		if _draw(game,"short",sea,100) >= 35: return
	else:
		candidates = long_forms
	var event: Dictionary = candidates[_draw(game,"event",sea,candidates.size())]
	var lead := _lead(game,event.id)
	s.pending = {"id":event.id,"day":today,"lead":lead}
	s.seen[event.id] = today
	if event.follow.is_empty(): s.last_short = sea
	else: s.last_long = today
	b.World.flash(b,game,today,"商会来信 · %s，《%s》。可在商会查阅。"%[event.port,event.title])

static func _rare_arrival(game, state: Dictionary, port: int, passage: int) -> Dictionary:
	for id: String in Rare.ROWS:
		var record: Dictionary = Rare.ROWS[id]
		if int(record.at) != port or state.seen.has(id) or not Rare.eligible(game,id,state,passage):
			continue
		if _draw(game, "rare/" + id, int(state.sailing_days), 100) < 24:
			return record
	return {}


static func _lead(game, id: String) -> String:
	match id:
		"E21":return Rare.key(Rare.Witness.lost_fleet(game))
		"E22":return str(_state(game).facts.rescued)
		"E19","E20":return Rare.Passages.lead(game,id,_state(game))
		"E17":
			return str(game.ship_name).left(80)
		"E18":
			return Rare.key(Rare.veteran(game))
		"E04","E06","E07","E14":return Letters.lead(game,id)
	return ""

static func _eligible(game, row: Dictionary, passage: int) -> bool:
	var b = game.merchant_board
	var facts: Dictionary = _state(game).facts
	var port := int(row.at)
	var realm = game.merchant_realm
	var fleets: Array = b.state.fleets.values()
	var player_fleets: Array = game.trade_convoys.snapshot()
	var storm_day := int(facts.get("storm",0))
	match str(row.id):
		"E01": return facts.get("silver",0) >= 2
		"E02": return facts.get("eastern",0) > 0 and facts.get("lisbon_trade",0) > 0
		"E03": return (storm_day > 0 and game._bank_elapsed_days+1-storm_day <= 70 and facts.get("storm_region",-1) == b.region(port)+1) or player_fleets.any(func(f):return not str(f.get("last_loss","")).is_empty() and b.region(int(f.to)) == b.region(port))
		"E04": return not realm.state.contract.is_empty() or not b.state.world.wars.is_empty()
		"E05":
			var routes: Dictionary = {}
			for fleet in fleets:
				if fleet.get("source",-1) == port: routes[int(fleet.to)] = true
				elif fleet.get("to",-1) == port: routes[int(fleet.source)] = true
			for fleet in player_fleets:
				if fleet.source == port and fleet.to != port: routes[int(fleet.to)] = true
				elif fleet.to == port and fleet.source != port: routes[int(fleet.source)] = true
			return routes.size() >= 2
		"E06","E07","E14":return not Letters.lead(game,row.id).is_empty()
		"E08": return facts.get("santa",0) >= 2 or realm.state.charter == port
		"E09": return facts.get("empty_fuzhou",0) > 0 and not _state(game).voyage_loaded
		"E10": return facts.get("survey",0) > 0 or game.chart.fame > 0
		"E11": return passage >= 2 and game._sailors > 1
		"E12": return storm_day > 0 and game._bank_elapsed_days+1-storm_day <= 30 and facts.get("storm_region",-1) == b.region(port)+1
		"E13": return fleets.any(func(f):return f.get("source",-1) == port or f.get("to",-1) == port)
		"E15": return facts.get("refit",0) > 0
		"E16": return facts.get("santa",0) >= 2 or realm.state.charter == port
	return false

# Before Japan opens, the Quanzhou agent relays the shipwright's reply.
# Never mutate the shared story catalogue or reveal a locked port to the player.
static func _sender(game,letter:Dictionary)->Dictionary:
	var scene:Dictionary=_entry(letter.id).follow[int(letter.branch)]
	if letter.id=="E07" and scene.at==99 and not game.discoveries.japan_unlocked:
		return scene.merged({"at":94,"port":"泉州"},true)
	return scene

static func announce_letters(game) -> void:
	var s := _state(game)
	var b = game.merchant_board
	var today: int = game._bank_elapsed_days
	for letter in s.letters:
		if letter.announced or int(letter.due) > today: continue
		var scene: Dictionary = _sender(game,letter)
		if not _port_open(game,int(scene.at)): continue
		letter.announced = true
		b.World.flash(b,game,today,"远洋回信 · %s寄来的《%s》已送至商会。"%[scene.port,scene.title])

static func inbox(game) -> Array:
	var b = game.merchant_board
	if not b.active(): return []
	var s := _state(game)
	var rows := []
	for letter in s.letters:
		var entry := _entry(letter.id)
		var scene: Dictionary = _sender(game,letter)
		rows.append({"id":entry.id,"scene":scene,"letter":true,"due":int(letter.due),
			"ready":_port_open(game,int(scene.at)) and int(letter.due) <= int(game._bank_elapsed_days),"lead":letter.lead})
	if not s.pending.is_empty():
		var scene := _entry(s.pending.id)
		rows.append({"id":scene.id,"scene":scene,"letter":false,"due":int(s.pending.day),
			"ready":game.current_port_id()==int(scene.at) and _port_open(game,int(scene.at)),"lead":s.pending.lead})
	return rows

static func cost(id: String, option: int) -> int:
	if option not in [0,1]: return 0
	if Rare.COSTS.has(id): return int(Rare.COSTS[id][option])
	return int(COSTS[id][option]) if COSTS.has(id) else 0


static func choice_issue(game, id: String, lead: String, letter: bool) -> String:
	if not letter and id in ["E06","E07","E14"]:return Letters.issue(game,id,lead)
	if id=="E19" and letter:return Rare.Passages.missing(_state(game))
	if id == "E18" and not letter and Rare.convoy(game, lead).is_empty():
		return "原船班组已离任，可将来信归档。"
	return ""

static func choose(game, id: String, option: int, letter: bool) -> String:
	if option not in [0,1,2] or game.is_at_sea() or not game._port_interaction_available(): return ""
	if game.current_port_id() < 0: return ""
	var s := _state(game)
	var today: int = game._bank_elapsed_days
	for row in inbox(game):
		if row.id != id or row.letter != letter or (not row.ready and (option != 2 or (letter and row.due>today))): continue
		var charge := 0 if letter else cost(id,option)
		if option != 2 and not choice_issue(game,id,row.lead,letter).is_empty(): return ""
		if game.balance < charge: return ""
		game.balance -= charge
		var scene: Dictionary = row.scene
		var outcome: String = ""
		if letter:
			var index: int = s.letters.find_custom(func(item):return item.id == id)
			var saved: Dictionary = s.letters.pop_at(index)
			outcome = _finish_letter(game,id,int(saved.branch),option,str(saved.lead))
		else:
			var lead: String = str(s.pending.lead)
			s.pending = {}
			if option == 2: outcome = scene.pass
			elif scene.follow.is_empty(): outcome = _finish_short(game,id,option,lead)
			else:
				var due := today + clampi(scene.days+_draw(game,id,today,7)-3,12,30)
				s.letters.append({"id":id,"branch":option,"due":due,"announced":false,"lead":lead})
				outcome = "商会已按你的决定登记，约 %d 日后可查回信。"%(due-today)
				if id=="E04" and option==0 and Letters.lead(game,id)==lead:Rare.Witness.rescue(game,lead.get_slice("@",0))
				if id in ["E19","E20"]:outcome+=" "+Rare.Passages.signed(game,id,option)
				if id == "E02":
					publish(game,0,42,28 if option == 0 else 16,24,"宫廷陶器流行" if option == 0 else "作坊征集样品")
					if option == 0 and _order(game,0,42,24,24,"宫廷陶器征购"):
						outcome += " 王宫限收 24 箱陶瓷器，二十四日内在里斯本交货。"
		if charge: outcome += " 已付 %d 金。" % charge
		_archive(s,scene,id,today,outcome)
		return outcome
	return ""

static func _archive(state: Dictionary, scene: Dictionary, id: String, day: int, outcome: String) -> void:
	state.archive.push_front({"id":id,"title":scene.port+" · "+scene.title,"text":outcome,"day":day})
	if state.archive.size() > ARCHIVE_LIMIT: state.archive.pop_back()

static func _finish_short(game, id: String, option: int,lead: String="") -> String:
	var scene := _entry(id)
	match id:
		"E09":
			publish(game,130,7,26 if option==0 else 16,18,"福州茶样走俏")
			if option==1 and _order(game,130,7,12,18,"茶行试销量"):
				return "茶行留了一罐茶样。十八日内凭单可另交十二箱，茶价也涨了。"
			return "跑街的伙计把价牌捎回来了。十八日里，福州茶价上涨。"
		"E10":
			if option==0:
				game._advance_bank_calendar(2)
				return "花了两日校准礁线。"+Calls.guard_region(game,0,3,60)
			return "图师在纸角写下一个名字。"+Calls.leave(game,id,0)
		"E11":
			if option==0:
				game._advance_bank_calendar(3)
				return "等了三日，新娘的父亲也赶到了。他是这一带的领港人。"+Calls.guard_region(game,85,3,60)
			return "小艇过河去接家人，天黑前就回来了。"+Calls.morale(game,6)
		"E12":
			if option==0:game._advance_bank_calendar(1)
			return ("找了一天，只拾到半截缆绳。" if option==0 else "桶底烙的是牙买加一位箍桶匠的记号。")+Calls.leave(game,id,option)
		"E13","E15","E16":
			return scene.options[option].result+Calls.leave(game,id,option)
		"E14":return Letters.clock(game,lead,option)
	return scene.options[option].result

static func _finish_letter(game, id: String, branch: int, option: int, lead: String) -> String:
	if option == 2: return "公会转交了回函，由当地人自行处理。"
	if Rare.ROWS.has(id): return Rare.finish(game,id,branch,option,lead)
	match id:
		"E01":
			if branch == 1 and option == 1:
				var refund: int = game.credit_cash(180)
				return "证人交出私仓收据。追回垫款 %d 金。"%refund
			return Calls.leave(game,id,2*branch+option)
		"E02":
			var goods := 42 if branch==0 else 43
			var port := 1 if branch==0 else 0
			publish(game,port,goods,23 if option==0 else 12,20,"器皿样品开市")
			if option==1 and _order(game,port,goods,12,20,"器皿样品分销"):
				return "作坊留下十二箱的单子。二十日内凭单交货，市价也略有上调。"
			return "城里传开了消息。二十日内，买手肯多出些钱收货。"
		"E03","E08":return Calls.leave(game,id,2*branch+option)
		"E04":
			var contract: Dictionary = game.merchant_realm.state.contract
			if option==0 and not contract.is_empty() and Letters.lead(game,id)==lead:
				var delta:=mini(5 if branch==0 else 3,100-int(contract.trust))
				contract.trust+=delta
				return ("引水人搭上了回家的船。" if branch==0 else "两边的账房重算了运钱。")+"原委托互信 +%d。"%delta
			var praise:int=game.economy.grant_trade_fame(35 if branch==0 else 22)
			return ("伤员的家人送来一篮柑橘。" if branch==0 else "公会把两张运单贴到了门外。")+"贸易声望 +%d。"%praise
		"E05":
			var at:=88 if branch==0 else 86
			publish(game,at,13,22 if option==0 else 10,16,"粮船到港前加购")
			# This one relief consignment covers imported grain and freight.
			# Preserve the spot market and prices on already signed orders.
			if option==1 and _order(game,at,13,18,16,"码头粮仓",30):
				var bill:Dictionary=_state(game).orders[game.market_rates.bulletin_key(at,13)]
				return "%s粮仓收十八箱谷物，每箱 %d 金，连水脚在内。十六日内送到。"%[game.merchant_board.Map.data[at].name,bill.price]
			return "粮铺连夜换了价牌，十六日内加价收谷物。"
		"E06":return Letters.wages(game,lead,branch,option)
		"E07":return Letters.yard(game,lead,branch,option)
	return _entry(id).follow[branch].options[option].result

static func valid(raw: Variant, day: int) -> bool:
	if not raw is Dictionary: return false
	raw.get_or_add("orders",{})
	for key in initial():
		if not raw.has(key) or (raw[key] is Dictionary) != (initial()[key] is Dictionary) or (raw[key] is Array) != (initial()[key] is Array): return false
	for key in ["last_long","last_short","market_day","last_sea","voyage_origin","sailing_days","short_roll"]:
		if not _number(raw[key],-100,Calendar.MAX_DAYS): return false
		raw[key]=int(raw[key])
	if not raw.voyage_loaded is bool or raw.facts.size() > 200 or raw.seen.size() > SCRIPT.data.size() + Rare.ROWS.size() or raw.letters.size() > 2 or raw.archive.size() > ARCHIVE_LIMIT: return false
	for key in raw.facts:
		if not key is String or key.length() > 48 or not _number(raw.facts[key],0,1000000): return false
		raw.facts[key]=int(raw.facts[key])
	for id in raw.seen:
		if not id is String or _entry(id).is_empty() or not _number(raw.seen[id],0,day): return false
		raw.seen[id]=int(raw.seen[id])
	if raw.orders.size()>6: return false
	for key in raw.orders:
		var order: Variant = raw.orders[key]
		if not order is Dictionary or not _number(order.get("port"),0,145) or not _number(order.get("good"),0,Registry.markets.data.names.size()-1): return false
		if key != "%d/%d"%[int(order.port),int(order.good)] or not _number(order.get("left"),1,24): return false
		if not _number(order.get("price"),1,100000) or not _number(order.get("end"),day+1,day+30) or not order.get("title") is String or order.title.length()>80: return false
		for field in ["port","good","left","price","end"]:
			order[field]=int(order[field])
	if not raw.pending.is_empty():
		if not _record(raw.pending,day,"day"): return false
		if Rare.ROWS.has(raw.pending.id) and not raw.seen.has(raw.pending.id): return false
		raw.pending.day=int(raw.pending.day)
	var letters := {}
	for item in raw.letters:
		if not _record(item,day+30,"due") or not _number(item.get("branch"),0,1) or not item.get("announced") is bool: return false
		if _entry(item.id).follow.size()!=2 or letters.has(item.id): return false
		if raw.pending.get("id")==item.id or (Rare.ROWS.has(item.id) and not raw.seen.has(item.id)):return false
		letters[item.id] = true
		item.due=int(item.due)
		item.branch=int(item.branch)
	for row in raw.archive:
		if not row is Dictionary or not _number(row.get("day"),0,day) or not row.get("id") is String: return false
		if _entry(row.id).is_empty() or not row.get("title") is String or not row.get("text") is String: return false
		if row.title.length() > 80 or row.text.length() > 250: return false
		row.day=int(row.day)
	return Calls.valid(raw,day,_number) and Rare.Passages.valid(raw,day) and Rare.Witness.valid(raw,day,_number)

static func _record(row: Variant, day: int, time: String) -> bool:
	if not (row is Dictionary and row.get("id") is String and not _entry(row.id).is_empty() \
			and _number(row.get(time),0,day) and row.get("lead") is String and row.lead.length() <= 80):
		return false
	if row.id == "E22":return row.lead.is_valid_int() and int(row.lead)>0 and int(row.lead)<=Rare.Witness.NATIONS.size()
	if row.id in ["E18","E21"]:
		return row.lead.length() == 64 and row.lead.is_valid_hex_number(false)
	return row.id not in ["E17","E19","E20"] or not row.lead.is_empty()

static func _number(value: Variant, lo: int, hi: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floor(value) and value >= lo and value <= hi
