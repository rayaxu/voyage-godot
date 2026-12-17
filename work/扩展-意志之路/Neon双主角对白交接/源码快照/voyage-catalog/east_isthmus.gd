extends RefCounted

# The mule road carries the travelling company, never a hull or a cargo.
# Store only the inactive fleet. Both ways use the same day clock, purse,
# convictions, warehouses, convoys and port economy.
const EAST := 47
const WEST := 46
const DAYS := 4
const FEE := 600
const HULL := "coastal_caravel"
const NAME := "白鹭号"
const FLEET := {
	"fleet_class":"_fleet_class", "fleet_hull":"_fleet_hull", "fleet_guns":"_fleet_guns",
	"fleet_ammo":"_fleet_ammo", "fleet_prizes":"fleet_prizes", "fleet_yard_fittings":"_yard_fittings",
	"cargo":"cargo", "water_tenths":"_water_tenths", "food_tenths":"_food_tenths",
	"materials_tenths":"_materials_tenths", "sailors":"_sailors", "crew_morale":"crew_morale",
	"shortage_progress":"_shortage_progress"
}
const WEAR := ["hull_wear","rudder_wear","propulsion_wear"]
var receipt := {}

func hired() -> bool:
	return not receipt.is_empty()

func offered(g) -> bool:
	return g.captain_id=="urano" and g.east.step>=12 and g._departed and g.at_supply_pier() \
		and g.current_port_id()==(WEST if hired() else EAST) and g._story_quiet() and not g._departure_confirmation

func issue(g) -> String:
	if not offered(g):return "这份契得去另一头的出港所办。"
	if g.realm_port_blocked(EAST if hired() else WEST):return "山那头封了港，眼下走不了。"
	if not hired():
		if g.balance<FEE:return "连回程在内共收 %d 金币。钱不够，仍可乘原船绕行。"%FEE
		if g._sailors<1:return "原船得留人照看。"
		return ""
	if not g.fleet_prizes.is_empty():return "先把随船在巴拿马系留或另行安置，别把船落在这儿。"
	if not g.cargo.is_empty():return "租船上还有货。请先在交易所售清，或转给随船。"
	if receipt.fleet_prizes.size()+g.merchant_realm.reserved()>=10:return "请先领回商会代订的船并安置妥当。"
	return ""

func note(g) -> String:
	if g.captain_id!="urano" or g.east.step<12:return ""
	if not hired():
		return "往圣巴巴拉，可带原船南绕，或在波托韦洛出港所寄船，翻山至巴拿马租船。" if g.east.step==12 else ""
	var men:=int(receipt.sailors)
	var boxes:=0
	for qty in receipt.cargo.values():boxes+=int(qty)
	for ship in receipt.fleet_prizes:
		men+=int(ship.staff)
		for qty in ship.cargo.values():boxes+=int(qty)
	return "寄船契　波托韦洛存%s等 %d 艘，水手 %d 人，货 %d 箱。到巴拿马出港所归还%s，凭契过山取回原船。"%[
		receipt.fleet_yard_fittings.get("flagship",{}).get("name","片羽丸"),1+receipt.fleet_prizes.size(),men,boxes,NAME]

func reserve(ids:Dictionary, hulls:Dictionary) -> void:
	if not hired():return
	hulls[receipt.fleet_class]=true
	for ship in receipt.fleet_prizes:
		ids[ship.id]=true
		hulls[ship.type]=true

func _pack(g) -> Dictionary:
	var bag:={}
	for key in FLEET:bag[key]=g.get(FLEET[key])
	for field in WEAR:bag[field]=g.sailing_weather.get(field)
	return bag.duplicate(true)

# Reuse the game's ship / crew / manifest validator in a neutral berth.
# Only the explicit fields above can enter this check. No nested contracts,
# player progress, cash or campaign state is accepted from the receipt.
func decode(g,raw:Variant,taken:Dictionary) -> bool:
	if not raw is Dictionary:return false
	if raw.is_empty():return true
	if raw.size()!=FLEET.size()+WEAR.size():return false
	var probe=g.get_script().new()
	probe.start_east("urano")
	probe.generate_new_treasure_layout(254)
	var sample:Dictionary=probe.to_save()
	for key in FLEET:
		if not raw.has(key):return false
		sample[key]=raw[key]
	for field in WEAR:
		if not raw.has(field):return false
		sample.sailing_weather[field]=raw[field]
	if not probe.restore(sample) or probe._sailors<1:return false
	for i in probe.fleet_prizes.size():
		var id:String=probe.fleet_prizes[i].id
		if taken.has(id) or id!=raw.fleet_prizes[i].id:return false
	receipt=_pack(probe)
	return true

func _release(g) -> void:
	for key in FLEET:g.set(FLEET[key],receipt[key])
	for field in WEAR:g.sailing_weather.set(field,receipt[field])
	# Old posts are restored only for people who can still serve.
	for gear in g._yard_fittings.values():
		var posts:Dictionary=gear.get("officers",{})
		for role in posts.keys():
			if not g._officer_aboard(str(posts[role])):posts.erase(role)
	receipt={}

func _hire(g) -> void:
	g.balance-=FEE
	g.fleet_prizes.clear()
	var posts:Dictionary=g._yard_fittings.get("flagship",{}).get("officers",{}).duplicate()
	g._yard_fittings={"flagship":{"officers":posts}}
	g.configure_campaign_flagship(HULL)
	g._yard_fittings.flagship.name=NAME
	g.cargo={}
	g._sailors=16
	g._shortage_progress=0
	g._water_tenths=300
	g._food_tenths=300
	g._materials_tenths=0
	g.crew_morale={"flagship":80}

func cross(g,returning:bool) -> bool:
	if returning!=hired() or not issue(g).is_empty():return false
	if not returning and not decode(g,_pack(g),{}):return false
	g._finish_facility_visit()
	g._advance_bank_calendar(DAYS)
	if returning:_release(g)
	else:_hire(g)
	var destination:=EAST if returning else WEST
	g.location=str(g.TOWN_IDS.find_key(destination))
	g.seville_slot=-1
	g.regional_id=-1
	g.dock_cell=[]
	g.facility_return_cell=g.facility_steps()[3]
	var port:Dictionary=g.discoveries.PORTS.data[destination]
	g.discoveries.scan(Vector2(port.x,port.y),0)
	g._arrive_used_yard(destination)
	return true
