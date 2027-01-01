extends RefCounted
## An encounter belongs to a single voyage. Never reserve a historical commander slot.
const Catalog = preload("res://fleet_contacts_catalog.gd")
const Battle = preload("res://naval_battle.gd")
const Registry = preload("res://overseas_registry.gd")
const Traffic = preload("res://merchant_traffic.gd")
const FLAGS = preload("res://court.gd").COUNTRY_FLAGS
const TERM = 90

static func load_freight(board, f: Dictionary) -> void:
	f.get_or_add("departure",maxi(0,int(f.due)*2-int(f.ready)))
	var source := int(f.source)
	var market: Dictionary = Registry.rules.data.ports[source]
	var stock := []
	var commerce := 0
	if board.economy != null:
		commerce = int(board.economy.port_state(source).get("commerce",0))
	for key in market.offers:
		var good := int(key)
		if good == 44 or (board.rates==null and market.offers[key][0] > commerce): continue
		if board.rates != null and board.rates.price(source,good,true,commerce,false) <= 0: continue
		stock.append(good)
	var index := ("%s:%d:%d"%[f.id,f.departure,source]).hash()
	var good := -1
	if not stock.is_empty():
		good = stock[index % stock.size()]
		if source >= 130 or source == 88 or index%3!=0:
			var local := stock.filter(func(i): return i >= 46)
			if not local.is_empty(): good = local[index % local.size()]
	# When a home route is under pressure or a long voyage would tie the
	# fleet up, compare achievable selling prices at the actual destination.
	if good>=0 and board.rates!=null and board.economy!=null and (board.policy(f.id)=="逐利" or int(f.due)-int(f.departure)>=12 or board.defense_need(f.id,int(f.zone))>=50):
		var target:=int(board.economy.port_state(int(f.to)).commerce)
		var best:=-INF
		for candidate in stock:
			var ask:=int(board.rates.price(source,candidate,true,commerce,false))
			var bid:=int(board.rates.price(f.to,candidate,false,target,false))
			if ask<=0 or bid<=0:continue
			var value:=float(bid-ask)+minf(80,0.2*bid)
			if value>best:
				good=candidate
				best=value
	var units := 0
	if good >= 0:
		units = mini(40+20*((floori(f.departure/12.0)+int(f.zone))%5),int(board.Ships.entries[board.firms[f.id].ship].hold)-10)
		if units<=0:
			units=0
			good=-1
	f.freight = {"good":good,"units":units,"purse":clampi(roundi(f.net*0.45),35,380)}
	f.engaged = false

static func valid_freight(f: Dictionary) -> bool:
	if not f.get("engaged") is bool or not f.freight is Dictionary: return false
	var c: Dictionary = f.freight
	for key in ["good","units","purse"]:
		if typeof(c.get(key)) not in [TYPE_FLOAT,TYPE_INT] or c[key]!=int(c[key]): return false
	if c.purse != clampi(roundi(f.net*0.45),35,380): return false
	if c.good == -1: return c.units == 0
	return c.good != 44 and c.units >= 1 and c.units <= 120 and Registry.rules.data.ports[f.source].offers.has(str(int(c.good)))

static func valid_board(board, d: Dictionary) -> bool:
	for id in d.incidents:
		var v: Variant = d.incidents[id]
		if not board.firms.has(id) or not v is Dictionary: return false
		if not board._num(v.get("heat"),3) or not board._num(v.get("until"),int(d.day)+TERM): return false
	var a: Dictionary = d.engagement
	if a.is_empty(): return true
	if a.has("writ") and (not a.writ is String or (a.writ != "" and (not WRITS.has(a.writ) or a.get("defense",false)))): return false
	if a.get("id") is String and a.id.begins_with("living/"):
		return board.World.Living.valid_engagement(d, a)
	var f: Dictionary = d.fleets.get(a.get("id"),{})
	if not f.get("engaged",false) or d.day >= f.ready or a.get("departure") != f.departure: return false
	return board._num(a.get("traders"),12) and a.traders >= 1 and board._num(a.get("guards"),8) and a.traders+a.guards<=20 and a.get("defense") is bool and a.get("war") is bool

static func heat(board, id: String) -> int:
	var incident: Dictionary = board.state.incidents.get(id,{})
	return int(incident.heat) if incident.get("until",0)>board.state.day else 0

static func escort_tier(fleet: Dictionary) -> int:
	if int(fleet.trips)>=28 and int(fleet.profit)>=4800:return 4
	if int(fleet.trips)>=16 and int(fleet.profit)>=2200:return 3
	if int(fleet.trips)>=12:return 2
	return int(int(fleet.trips)>=4)

# The visible lead ship and the combat lineup share this calculation.
# Do not build an encounter or touch diplomacy while painting a contact.
static func _trade_size(board, f: Dictionary, id: String) -> Dictionary:
	if f.has("trade"):
		return {"tier":int(f.trade.tier),"roll":("%s:%d"%[id,f.departure]).hash(),"traders":int(f.trade.traders)}
	var rank:Dictionary=board.ranking(int(f.zone))
	var share:=100.0*int(rank.scores.get(id,0))/maxi(1,int(rank.total))
	var tier := maxi(escort_tier(f),2 if share>=45.0 else int(share>=18.0))
	var roll := ("%s:%d"%[id,f.departure]).hash()
	if board.World.Growth.rebuilding(board,id)>=board.World.Growth.EXPANSION_LIMIT:tier=maxi(0,tier-1)
	var traders := mini(12,1+tier*2+roll%3+int(tier>=4))
	return {"tier":tier,"roll":roll,"traders":traders}

static func _merchant_model(traders: int) -> String:
	return "caravela_latina" if traders<=3 else "nao" if traders<=5 else "carrack"

static func chart_model(board, f: Dictionary) -> String:
	if f.get("slot",f.id)==f.id and board.OldHull.on_voyage(board,f):
		return str(board.OldHull.logbook(board).model)
	return _merchant_model(_trade_size(board,f,f.id).traders)

static func muster(board,id:String,z:int,fleet:Dictionary) -> Dictionary:
	var size:=_trade_size(board,{"zone":z,"trips":fleet.trips,"profit":fleet.profit,"departure":board.state.day},id)
	var tier:=int(size.tier)
	var cap:=8 if tier>=4 else 6 if tier==3 else 3
	size.escorts=mini(cap,tier+int(tier>0 and int(size.roll)%2==0)+heat(board,id)+board.World.guards(board,id,z)+board.World.Living.crisis_guard(board,z))
	return size

static func strength(game, f: Dictionary) -> Dictionary:
	var board = game.merchant_board
	var id: String = f.id
	var nation := FLAGS.find(board.firms[id].flag)
	var war: bool = game.merchant_realm.hostile(nation)
	var level := heat(board,id)
	var size:=_trade_size(board,f,id)
	var tier:int=size.tier
	var roll:int=size.roll
	var traders:int=size.traders
	var cap := 8 if tier>=4 else 6 if tier==3 else 3
	var guards := mini(cap,tier+int(tier>0 and roll%2==0)+int(war)+level+board.World.guards(board,id,int(f.zone))+board.World.Living.crisis_guard(board,int(f.zone)))
	if f.has("trade"):guards=mini(cap,int(f.trade.escorts)+int(war))
	return {"id":f.get("slot",id),"departure":f.departure,"traders":traders,"guards":guards,"war":war,"nation":nation,
		"revenge":level>=2 and not war and not board.World.Living.has_reprisal(board,id),"home":nation>=0 and nation==game.country_id}

# A war contract authorizes the target even without a royal permit.
# Filing under a royal flag additionally makes the captain answerable to the crown.
const WRITS := {
	"home":     {"name":"本国", "trade":50, "home":-20, "foreign":0},
	"war":      {"name":"交战", "trade":0,  "home":5,   "foreign":10},
	"hostile":  {"name":"敌对", "trade":0,  "home":3,   "foreign":8},
	"neutral":  {"name":"中立", "trade":10, "home":-3,  "foreign":10},
	"friendly": {"name":"友好", "trade":30, "home":-10, "foreign":15},
}
const OVERSEAS := {"ming":"大明", "jp":"日本"}

static func category(diplomacy, country: int, nation: int, war: bool) -> String:
	if nation == country: return "home"
	if war: return "war"
	if nation < 0: return "neutral"
	var relation: int = diplomacy.relation(country,nation)
	if relation <= 40: return "hostile"
	if relation >= 60: return "friendly"
	return "neutral"

static func policy(game, nation: int, war: bool) -> Dictionary:
	var country: int = game.country_id
	var kind := category(game.diplomacy,country,nation,war or game.merchant_board.World.Wars.fighting(game.merchant_board,country,nation))
	var flag: int = game.fleet_flag()
	if flag == country and game.has_privateer_permit(flag):
		return WRITS[kind].merged({"writ":kind})
	# Pre-existing penalties for unlicensed merchants, including pirate colours.
	var terms := {"name":WRITS[kind].name,"writ":"","home":0,"foreign":0,"trade":0}
	if kind == "home":
		terms.home = -15
		terms.trade = 40
	elif not war:
		if nation < 0: terms.trade = 15
		else: terms.foreign = 8
	return terms

static func warning(game, a: Dictionary) -> String:
	var p := policy(game,a.nation,a.war)
	var parts := PackedStringArray()
	if p.trade: parts.append("商业声望−%d"%p.trade)
	if p.home < 0: parts.append("本国好感−%d"%(-p.home))
	if p.foreign: parts.append(("对方−%d" if p.home > 0 else "对方好感−%d")%p.foreign)
	if p.home > 0: parts.append("胜后本国+%d"%p.home)
	var title := ("持证" if p.writ!="" else "无证")+"·"+str(p.name)
	if p.home > 0: title += "　胜后海盗声望+50%"
	elif p.trade and p.foreign:
		title += "　"+parts[0]
		parts.remove_at(0)
	if a.war:
		var points: int = game.merchant_realm.shipping_points()
		parts.append("战果+%d"%points if points else "战果已满")
		if p.writ=="": title += "　委托授权"
	if a.revenge:
		if p.home > 0: parts.append("有追兵")
		else: title += "　有追兵"
	return title+"\n"+" ".join(parts)

static func _charge(game, a: Dictionary) -> void:
	var p := policy(game,a.nation,a.war)
	a.writ = p.writ
	if p.home < 0: game.diplomacy.adjust_merchant_standing(game.country_id,p.home)
	if p.foreign > 0 and a.nation >= 0:
		game.diplomacy.adjust_merchant_standing(a.nation,-p.foreign)
	game.economy.trade_fame = maxi(0,int(game.economy.trade_fame)-int(p.trade))

static func describe(game, f: Dictionary) -> Dictionary:
	var board = game.merchant_board
	var a := strength(game,f)
	var firm: Dictionary = board.firms[f.id]
	var cargo := "空舱返港" if f.paid else "空舱"
	if (not f.paid or f.has("trade")) and f.freight.units>0: cargo = "%s %d 箱"%[board.Markets.data.names[f.freight.good],f.freight.units]
	if f.get("slot",f.id)==f.id and board.OldHull.on_voyage(board,f):cargo+=" · 旧船"+str(board.OldHull.logbook(board).name)
	var risk := warning(game,a)
	if f.engaged: risk = "本航次已交战"
	return {"name":board.fleet_label(f),"captain":board.registry[f.captain],"nation_name":firm.nation,"commander_name":board.registry[f.captain].name,
		"ship_count":a.traders+a.guards,"target_port_name":board.Map.data[f.source if f.paid else f.to].name,
		"merchant":true,"freight":"%s · 商船 %d，护航 %d"%[cargo,a.traders,a.guards],"warning":risk}

static func _ship_id(f: Dictionary,i: int) -> String:
	return "trade-%s-%d-%d"%[f.get("slot",f.id),f.departure,i]

static func _line(board, f: Dictionary, a: Dictionary) -> Array:
	var line := []
	for i in int(a.traders+a.guards):
		var guard: bool = i>=a.traders
		var model := _merchant_model(a.traders)
		if guard: model = "md_ship_10" if a.guards>=3 and (a.guards<=3 or i%3==0) else "md_ship_11" if a.guards>=2 else "brigantine"
		var ship: Dictionary = Catalog.encounter_specs(model).duplicate()
		if not guard:
			ship.crew = maxi(12,roundi(ship.crew*0.55))
			ship.guns = roundi(ship.guns*0.3)
		var tag := "商船" if not guard else "私掠船" if a.defense else "海军护航" if a.war else "护航船"
		ship.merge({"id":_ship_id(f,i),"type":model,"ammo":ship.guns,
			"name":board.fleet_label(f) if i==0 else "%s%d"%[tag,i+1]})
		if i==0 and f.get("slot",f.id)==f.id:board.OldHull.mark(board,f,ship)
		line.append(ship)
	return line

static func begin(game, id: String, player: Vector2, course: int, fraction: float, defense: bool) -> Battle:
	if id.begins_with("living/"):return game.merchant_board.World.Living.begin(game,id,player,course,fraction,defense)
	var board = game.merchant_board
	var f: Dictionary = board.state.fleets.get(id,{})
	var owner := id.get_slice("@",0)
	if not f.has("zone") or f.engaged or not board.state.engagement.is_empty() or not game.can_contact_fleets(): return null
	var now: float = board.state.day+(game.seville_tick+clampf(fraction,0,1))/48.0
	if not player.is_finite() or now>=f.ready: return null
	var pose := Traffic.new()._pose(f,now)
	if pose.is_empty(): return null
	var offset: Vector2 = pose.position-player
	offset.x = wrapf(offset.x,-1080,1080)
	if offset.length()>game.FleetContacts.CONTACT_RANGE: return null
	var a := strength(game,f)
	if defense and (not a.revenge or offset.length()>1.4):return null
	a.defense = defense
	var line := _line(board,f,a)
	var captain: Dictionary = board.registry[f.captain]
	var skill := int(captain.combat)
	var profile := {"mode":"fleet","objective":"flagship","enemy":line[0],"enemy_escorts":line.slice(1),
		"player":game.campaign_flagship_profile(),"player_escorts":game.campaign_escort_profiles(),
		"equipped_weapon":game.equipped_weapon,"duel_variant":"generic","duel_combat_level":skill,
		"duel_enemy":Catalog.duel_equipment(skill,int(captain.navigation)).merged({"strength":int(captain.abilities["剑术"]),"fencing":skill}),
		"duel_seed":_ship_id(f,0).hash(),"gold":f.freight.purse,"piracy_fame":20+10*a.guards,
		"relative_cell":Vector2i(roundi(offset.x),-roundi(offset.y)),"player_course":course,
		"enemy_course":8 if pose.heading==Vector2.ZERO else Battle.Weather.heading(pose.heading)}
	if line.size()>10:
		profile.battlefield={"theatre":"open_sea","reserve_enemy":mini(5,a.guards),"reserve_player":0,"arrival_turn":3}
	var battle := Battle.new(profile)
	board.state.engagement=a
	f.engaged=true
	if not defense:
		board.state.incidents[owner]={"heat":mini(3,heat(board,owner)+1),"until":int(board.state.day)+TERM}
		board.Agreement.attack(board,owner)
		_charge(game,a)
		board._note("%s商会遇袭，已要求增派护航。"%board.label(owner))
		board.World.Living.reprisal(game,f)
	else:
		board.state.incidents.erase(owner)
		board._note("%s商会的私掠船发起报复，自卫不扣好感。"%board.label(owner))
	return battle

static func matches(board, saved: Dictionary, realm, diplomacy, country: int, licensed: bool, fleet_flag := -1) -> bool:
	var a: Dictionary = board.state.engagement
	if str(a.get("id","")).begins_with("living/"):return board.World.Living.matches(board, saved, realm, diplomacy, country if fleet_flag < 0 else fleet_flag)
	var f: Dictionary = board.state.fleets.get(a.id,{})
	if not f.get("engaged",false) or f.get("slot",f.id)!=a.id or f.departure!=a.departure:return false
	var nation := FLAGS.find(board.firms[f.id].flag)
	if a.war != realm.hostile(nation) or (a.defense and a.war): return false
	if a.has("writ"):
		var writ_nation := -1 if int(a.get("nation",nation)) == -1 and nation in [7,8] else nation
		var expected := category(diplomacy,country,writ_nation,a.war or board.World.Wars.fighting(board,country,writ_nation)) if licensed and not a.defense else ""
		if a.writ != expected: return false
	if saved.get("piracy_fame") != 20+10*a.guards: return false
	if not saved.get("enemy") is Dictionary or saved.enemy.get("id")!=_ship_id(f,0): return false
	if saved.get("gold")!=f.freight.purse or not saved.get("enemy_escorts") is Array: return false
	if saved.enemy_escorts.size()!=a.traders+a.guards-1: return false
	for i in saved.enemy_escorts.size():
		if not saved.enemy_escorts[i] is Dictionary or saved.enemy_escorts[i].get("id")!=_ship_id(f,i+1):return false
	return true

static func settle(game) -> bool:
	var board = game.merchant_board
	var a: Dictionary = board.state.engagement
	if a.is_empty(): return false
	if str(a.get("id","")).begins_with("living/"):return board.World.Living.settle(game)
	var f: Dictionary = board.state.fleets.get(a.id,{})
	if not f.get("engaged",false) or f.departure!=a.departure: return false
	var s: Dictionary = game.fleet_battle.claim_settlement(func(_result):return true)
	if s.is_empty(): return false
	game.apply_campaign_ship_damage(s)
	board.state.engagement={}
	game.fleet_battle=null
	if s.result!="win" or s.resolution=="enemy_escaped":
		if a.id==f.id:board.OldHull.after_battle(board,f,s,"",_ship_id(f,0))
		game.last_receipt="交战结束，未夺得货物或船只。该船团已脱离接触。"
		return true
	var sunk := 0
	var afloat := 0
	for i in s.defeated_fleet.size():
		var ship: Dictionary = s.defeated_fleet[i]
		if ship.hull<=0: sunk+=1
		elif i<a.traders and not ship.get("escaped",false): afloat+=1
	var prize := ""
	var prize_id:=""
	# Only one boarding party can bring a prize home. No unique designs on this roster.
	for ship: Dictionary in s.captured_ships:
		if game.receive_prize(ship):
			prize=ship.name
			prize_id=ship.id
			break
	if a.id==f.id:board.OldHull.after_battle(board,f,s,prize_id,_ship_id(f,0))
	var gold: int = game.credit_cash(int(f.freight.purse))
	# Legacy engagements paid their old costs and carry no royal reward.
	var writ: String = a.get("writ","")
	var legal: bool = not a.defense and writ in ["war","hostile"]
	var reward := int(s.piracy_fame)
	var favor := 0
	if legal:
		reward += floori(reward * 0.5)
		favor = game.diplomacy.adjust_merchant_standing(game.country_id,WRITS[writ].home)
	var fame: int = game.credit_piracy_fame(reward)
	var report := "截获%s，实收 %d 金，海盗声望 +%d。"%[board.fleet_label(f),gold,fame]
	var release: String = ""
	if a.id==f.id:release=board.Voyage.Rare.Witness.returned(game,f,a,s)
	if not release.is_empty():report+="\n"+release
	if legal: report+=" 合法私掠，已计加成，本国好感 +%d。"%favor
	if not prize.is_empty(): report+=" 接收 %s。"%prize
	if (not f.paid or f.has("trade")) and f.freight.units>0:
		var good := int(f.freight.good)
		var salvage := mini(24,floori(f.freight.units*0.5*afloat/a.traders))
		var units := mini(salvage,game.merchant_space(good))
		if units>0 and not game._load_goods(good,units): units=0
		report+="\n%s入舱 %d / %d 箱。"%[board.Markets.data.names[good],units,salvage]
		if units<salvage: report+=" 余货因舱位不足放弃。"
	else: report+=" 船上未载货。"
	var cost: int = int(f.freight.purse)+sunk*80+s.captured_ships.size()*60
	board.World.Growth.record_loss(board,str(f.id),sunk*140+s.captured_ships.size()*110+int(f.freight.purse))
	var downtime := mini(45,18+3*sunk+2*s.captured_ships.size())
	board.Books.wreck(board,f,downtime,cost)
	board._note("%s损失 %d 艘，休整 %d 天。"%[board.fleet_label(f),sunk+s.captured_ships.size(),downtime])
	if a.war and not a.defense and game.merchant_realm.hostile(FLAGS.find(board.firms[f.id].flag)):
		var credit: String = ""
		var escorts: Array = s.defeated_fleet.slice(a.traders)
		if escorts.any(func(ship): return not ship.get("escaped",false)):
			credit = game.merchant_realm.victory("merchant/"+str(a.id))
		if credit.is_empty():
			credit = game.merchant_realm._credit("shipping")
		if not credit.is_empty(): report+="\n"+credit
	game.last_receipt=report
	return true
