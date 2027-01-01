extends RefCounted
## A signed company duel is voluntary. It never reuses or rewards a pirate
## interception. The contract lives in the same save as the market and battle.
const Rules=preload("res://voyage_rules.gd")
const Battle=preload("res://naval_battle.gd")
const Catalog=preload("res://fleet_contacts_catalog.gd")
const Yard=preload("res://resident_trade.gd").Yard
const TERM:=30
const GUARDS:={
	"pt":["carrack","md_ship_10","nao"],"es":["md_ship_10","md_ship_20","carrack"],
	"ot":["md_ship_11","md_ship_20","light_galley"],"it":["md_ship_20","md_ship_11","flanders_galley"],
	"en":["md_ship_10","md_ship_06","brigantine"],"nl":["md_ship_10","carrack","md_ship_06"],
	"ming":["fuchuan","guangchuan","shachuan"],"jp":["md_ship_23","red_seal","md_ship_24"]
}
static func mark(b)->Dictionary:
	return b.state.get("showdown",{})

static func underway(b)->bool:
	return mark(b).get("fighting",false)

static func minimum()->int:
	return Rules.integer("商会/showdown/share",20)

static func rest(b,id:String)->int:
	return maxi(0,int(b.state.get("armistice",{}).get(id,0))-int(b.state.day))

static func here(b,z:int,id:String)->bool:
	if not b.firms.has(id) or b.absorbed(id) or z<0:return false
	return b.region(int(b.firms[id].home_id))==z or int(b.state.scores.get(str(z),{}).get(id,0))>0 or not b.World.office_at(b.state.world,id,z).is_empty()

static func strength(b,id:String)->int:
	# One advance squadron plus escorts drawn by the owner's scale, not
	# by the size of the admiral's fleet. The same strength is used at sea.
	var fleets:int=b.owned_slots(id).size()
	var chairs:int=b.state.chairs.values().count(id)
	var bonus:=int(chairs>0)+int(b.Rival.leader(b).get("id")==id)
	return clampi(Rules.integer("商会/showdown/base",5)+maxi(0,fleets-1)+bonus,4,12)

static func qualified(b,id:String,z:int)->bool:
	var rank:Dictionary=b.ranking(z)
	var victory:Dictionary=b.state.get("challenge",{}).get("victory",{})
	return int(rank.scores.get("self",0))*100>=minimum()*int(rank.total) or b.state.chairs.get(str(z),"")=="self" or (victory.get("id")==id and victory.zone==z)

static func problem(g,id:String)->String:
	var b=g.merchant_board
	if not b.active() or not b.firms.has(id) or not b.acquainted(id):return "尚未结识这家商会。"
	if b.absorbed(id):return "这家商会已经归附。"
	var signed:=mark(b)
	if not signed.is_empty():return "已经向%s商会递交战书。"%b.label(signed.id)
	if not g._can_use_merchant_counter(6):return "请到本港公会递交战书。"
	var port:int=g.current_port_id()
	var z:int=b.region(port)
	if not here(b,z,id):return "须在对方母港所在区、有份额或设有外埠的地区约战。"
	if g.realm_port_blocked(port) or g.trade_convoys.resident_target(b,port)<0:return "本港无法设立贸易驻队。"
	if rest(b,id)>0:return "上次交手后休战，尚余 %d 天。"%rest(b,id)
	if b.Surrender.busy(b,id):return "请先交清或退回与对方有关的货单及转运。"
	if not qualified(b,id,z):return "本区份额须满 %d%%，或取得本区首席。"%minimum()
	if not g._story_quiet() or not b.state.engagement.is_empty() or g.fleet_battle!=null:return "眼下无法递交战书。"
	return ""

static func sign(g,id:String)->bool:
	if not problem(g,id).is_empty():return false
	var b=g.merchant_board
	var port:int=g.current_port_id()
	b.state.showdown={"id":id,"port":port,"day":int(b.state.day),"ships":strength(b,id),
		"capital":Rules.integer("商会/showdown/capital",12000),"fighting":false}
	g.last_receipt="已约%s商会，%d日内从%s出港即战。"%[b.label(id),TERM,b.Map.data[port].name]
	b._note(g.last_receipt)
	return true

static func withdraw(g,id:String)->bool:
	var b=g.merchant_board
	if mark(b).get("id")!=id or underway(b) or not g._can_use_merchant_counter(6):return false
	b.state.erase("showdown")
	g.last_receipt="已收回递给%s商会的战书。"%b.label(id)
	b._note(g.last_receipt)
	return true

static func expire(b)->void:
	var order:=mark(b)
	if not order.is_empty() and not order.fighting and int(b.state.day)-int(order.day)>=TERM:
		b._note("约期已过，%s商会撤回了战船。"%b.label(order.id))
		b.state.erase("showdown")
	var truce:Dictionary=b.state.get("armistice",{})
	for id in truce.keys():
		if truce[id]<=b.state.day:truce.erase(id)
	if truce.is_empty():b.state.erase("armistice")

static func _identity(order:Dictionary,i:int)->String:
	return "duel-%s-%d-%d-%d"%[order.id,order.port,order.day,i]

static func _model(b,order:Dictionary,i:int)->String:
	var company:Dictionary=b.firms[order.id]
	if i==0:return company.ship
	var group:Array=GUARDS[company.flag]
	return group[(i-1)%group.size()]

static func line(b,order:Dictionary)->Array:
	var boss:Dictionary=b.president(order.id)
	var hulls:=[]
	for i in int(order.ships):
		var kind:=_model(b,order,i)
		var ship:Dictionary=Catalog.encounter_specs(kind).duplicate()
		if ship.is_empty():
			var plan:Dictionary=Yard.campaign_build(kind)
			if plan.is_empty():return []
			ship={"hull":plan.hull,"hull_max":plan.hull,"crew":plan.crew,"guns":plan.guns,"movement":plan.movement}
		var title:String=b.Ships.entries[kind].name if i==0 else "%s护卫%d"%[b.label(order.id),i]
		ship.merge({"id":_identity(order,i),"type":kind,"ammo":int(ship.guns),"name":title})
		if i==0:
			ship.commander=boss.name
			ship.tactics={"skill":int(boss.abilities["航海术"]),"level":int(boss.navigation),
				"sword":int(boss.abilities["剑术"]),"gunner":int((int(boss.skills)&4)!=0)}
		hulls.append(ship)
	return hulls

static func depart(g,port:int)->bool:
	var b=g.merchant_board
	var order:=mark(b)
	if order.is_empty() or order.fighting:return false
	if order.port!=port or not g.can_contact_fleets() or not g._story_quiet() or not g.fleet_contacts.active_id().is_empty() or not b.state.engagement.is_empty() or b.Surrender.busy(b,order.id) or g.realm_port_blocked(port):
		b.state.erase("showdown")
		g.last_receipt="未能赴约，战书撤回。可回公会另约。"
		b._note(g.last_receipt)
		return false
	var chief:Dictionary=b.president(order.id)
	var skill:int=chief.combat
	var fleet:=line(b,order)
	if fleet.is_empty():
		b.state.erase("showdown")
		g.last_receipt="对方未能列阵，本次约战作罢。"
		return false
	var profile:={"mode":"fleet","objective":"flagship","enemy":fleet[0],"enemy_escorts":fleet.slice(1),
		"player":g.campaign_flagship_profile(),"player_escorts":g.campaign_escort_profiles(),
		"admiral":{"leadership":int(chief.abilities["统率力"]),"courage":int(chief.abilities["勇气"])},
		"equipped_weapon":g.equipped_weapon,"duel_variant":"generic","duel_combat_level":skill,
		"duel_enemy":Catalog.duel_equipment(skill,int(chief.navigation)).merged({"strength":int(chief.abilities["剑术"]),"fencing":skill}),
		"duel_seed":_identity(order,0).hash(),"gold":0,"piracy_fame":0}
	if fleet.size()>10:
		profile.battlefield={"theatre":"open_sea","reserve_enemy":fleet.size()-9,"reserve_player":0,"arrival_turn":3}
	g.fleet_battle=Battle.new(profile)
	g.fleet_battle._log="%s商会 · %s坐镇%s，击败旗舰即胜。"%[b.label(order.id),chief.name,fleet[0].name]
	# Charge once, at actual sortie. A mere signature costs nothing.
	b.Raids._charge(g,b.Agreement.rival(g,order.id))
	b.Agreement.attack(b,order.id)
	order.fighting=true
	return true

static func validate(b,d:Dictionary)->bool:
	var order:Variant=d.get("showdown",{})
	var truce:Variant=d.get("armistice",{})
	if not order is Dictionary or not truce is Dictionary or truce.size()>b.firms.size():return false
	for id in truce:
		if not b.firms.has(id) or d.world.get("absorbed",{}).has(id):return false
		if not b._num(truce[id],int(d.day)+365) or truce[id]<=d.day:return false
	if order.is_empty():return not d.has("showdown")
	if order.size()!=6 or not order.get("fighting") is bool:return false
	if not b.firms.has(order.get("id")) or not d.fleets.has(order.id) or truce.has(order.id) or not d.engagement.is_empty():return false
	if not b._num(order.get("port"),b.Map.data.size()-1) or b.region(int(order.port))<0:return false
	if not b._num(order.get("day"),int(d.day)) or int(d.day)-int(order.day)>=TERM:return false
	if not b._num(order.get("ships"),12) or order.ships<4:return false
	if not b._num(order.get("capital"),50000) or order.capital<500:return false
	for field in ["port","ships","day","capital"]:order[field]=int(order[field])
	for job in d.jobs:
		if job.firm==order.id or job.get("carrier",{}).get("firm","")==order.id:return false
	return true

static func matches(b,saved:Dictionary)->bool:
	if not underway(b) or saved.get("mode")!="fleet" or saved.get("win_by_flagship")!=true:return false
	var order:=mark(b)
	if not saved.get("enemy") is Dictionary or not saved.get("enemy_escorts") is Array:return false
	if saved.get("gold")!=0 or saved.get("piracy_fame")!=0 or saved.get("duel_variant")!="generic":return false
	var ships:Array=[saved.enemy]+saved.enemy_escorts
	if ships.size()!=order.ships or not ships[0] is Dictionary or ships[0].get("commander")!=b.president(order.id).name:return false
	if saved.get("duel_combat_level")!=b.president(order.id).combat:return false
	for i in ships.size():
		if not ships[i] is Dictionary or ships[i].get("id")!=_identity(order,i) or ships[i].get("type")!=_model(b,order,i):return false
	return true

static func _victory(result:Dictionary)->bool:
	return result.result=="win" and result.resolution=="surrender"

static func settle(g)->bool:
	var b=g.merchant_board
	if not underway(b) or g.fleet_battle==null or not matches(b,g.fleet_battle.save_state()):return false
	var signed:=mark(b)
	var id:String=signed.id
	# Claim only after the office can be registered. Surrender is a single
	# transfer. There is no second prize, tax, piracy notoriety or cash award.
	var result:Dictionary=g.fleet_battle.claim_settlement(func(outcome:Dictionary)->bool:
		return not _victory(outcome) or g.trade_convoys.enroll_local(g,id,signed.port,signed.capital))
	if result.is_empty():return false
	g.apply_campaign_ship_damage(result)
	b.state.erase("showdown")
	g.fleet_battle=null
	if _victory(result):
		var name:String=b.label(id)+"商会"
		var place:String=b.Map.data[signed.port].name
		g.last_receipt="%s归附。%s率驻队常驻%s。"%[name,b.president(id).name,place]
		g.last_receipt+=b.Agreement.reward(g,id)
		b.World.flash(b,g,g._bank_elapsed_days,g.last_receipt)
	else:
		var delay:=Rules.integer("商会/showdown/rest",60)
		if delay>0:b.state.get_or_add("armistice",{})[id]=int(b.state.day)+delay
		var what:="对方旗舰脱离战场" if result.resolution=="enemy_escaped" else "决战失利" if result.result=="loss" else "撤出战场"
		g.last_receipt="%s，%s商会仍然独立。"%[what,b.label(id)]
		if delay>0:g.last_receipt+="休战 %d 天。"%delay
		b._note(g.last_receipt)
	return true
