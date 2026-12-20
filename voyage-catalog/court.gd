extends RefCounted

const Registry = preload("res://overseas_registry.gd")
const MING := 7
const JAPAN := 8
# A ship without a sovereign flies neither a pirate flag nor a ninth national flag.
const STATELESS := 9
const COUNTRY_IDS := [0,1,2,3,4,5,MING,JAPAN]
const COUNTRY_NAMES := ["葡萄牙","西班牙","奥斯曼","英格兰","意大利","荷兰","海盗旗","大明","日本"]
const COUNTRY_FLAGS := ["pt","es","ot","en","it","nl","pirate","ming","jp"]
const CAPITALS := {0:0, 1:1, 2:2, 8:4, 29:3, 33:5, 136:MING, 98:JAPAN}
const MAX_RANK := 9
const Discovery := preload("res://adventure_fame.gd")

var rank := 0
var invitation := -1
var commission: Dictionary = {}


static func country_name(nation: int) -> String:
	if nation == STATELESS: return "无国籍"
	return COUNTRY_NAMES[nation] if nation in range(COUNTRY_NAMES.size()) else "未登记"


static func issuer_at(port: int) -> int:
	return int(CAPITALS.get(port,-1))


static func next_rank_fame(current_rank: int) -> int:
	if current_rank<0 or current_rank>=MAX_RANK:return 0
	return 500*(current_rank+1)*(current_rank+1)


func announce(nation: int, port_owner: int, fame: Dictionary) -> bool:
	if not _nation_valid(nation) or nation!=port_owner or invitation==nation or not commission.is_empty():
		return false
	var threshold := next_rank_fame(rank)
	if threshold==0 or int(fame.get(leading_career(fame),0))<threshold:
		return false
	invitation=nation
	return true


static func leading_career(fame: Dictionary) -> String:
	var highest := "trade"
	for category: String in ["piracy","adventure"]:
		if int(fame.get(category,0))>int(fame.get(highest,0)):
			highest=category
	return highest


func admit(issuer: int, nation: int, existing_rank := 0) -> bool:
	if not _nation_valid(issuer):return false
	return maxi(rank,existing_rank)>0 or (issuer==nation and (invitation==issuer or int(commission.get("nation",-1))==issuer))


func begin_commission(issuer: int, nation: int, fame: Dictionary, allied_ports: int, good: int, prefer_alliance: bool, objective: Dictionary = {}) -> bool:
	if issuer!=nation or invitation!=issuer or rank>=MAX_RANK or not commission.is_empty():
		return false
	var category := leading_career(fame)
	var current_fame := int(fame.get(category,0))
	var adversary := int(objective.get("adversary",-1))
	var envoy := String(objective.get("envoy",""))
	if rank>0 and envoy in ["letter","treaty"] and _nation_valid(adversary) and adversary!=nation:
		commission={"kind":envoy,"nation":issuer,"target":1,"good":-1,"adversary":adversary,"delivered":false}
	elif category=="adventure" and objective.has("treasure"):
		var hunt: Dictionary=objective.treasure
		commission={"kind":"treasure","nation":issuer,"target":1,"good":-1,"treasure":int(hunt.treasure),
			"guild":int(hunt.guild),"seller":int(hunt.seller),"phase":0}
	elif category=="adventure" and objective.has("discoveries"):
		commission={"kind":"discovery","nation":issuer,"target":int(objective.discoveries)+1,"good":-1}
	elif category=="piracy" and _nation_valid(adversary) and adversary!=nation:
		commission={"kind":"naval","nation":issuer,"target":1,"good":-1,"adversary":adversary,"victories":0}
	elif category=="trade" or current_fame>=50000 or not objective.is_empty():
		if prefer_alliance and allied_ports<=97:
			commission={"kind":"alliance","nation":issuer,"target":allied_ports+2,"good":-1}
		else:
			if good<0 or good>=Registry.markets.data.names.size():return false
			commission={"kind":"cargo","nation":issuer,"target":int(objective.get("cargo_units",10+rank*5)),"good":good}
	else:
		commission={"kind":category,"nation":issuer,"target":mini(50000,current_fame+100*(rank+1)),"good":-1}
	invitation=-1
	return true


func commission_ready(issuer: int, fame: Dictionary, allied_ports: int, cargo_units: int, discoveries := 0) -> bool:
	if commission.is_empty() or int(commission.nation)!=issuer:return false
	var target: int=commission.target
	match commission.kind:
		"alliance": return allied_ports>=target
		"cargo": return cargo_units>=target
		"discovery": return discoveries>=target
		"treasure": return int(commission.phase)==5
		"naval": return int(commission.victories)>=target
		"letter","treaty": return bool(commission.delivered)
		_: return int(fame.get(commission.kind,0))>=target


func complete_commission(issuer: int, fame: Dictionary, allied_ports: int, cargo_units: int, discoveries := 0) -> bool:
	if rank>=MAX_RANK or not commission_ready(issuer,fame,allied_ports,cargo_units,discoveries):
		return false
	rank+=1
	commission={}
	return true


func record_naval_victory(nation: int) -> void:
	if commission.get("kind","")=="naval" and int(commission.adversary)==nation:
		commission.victories=1


func record_discovery(site_id: int) -> void:
	if commission.get("kind") == "discovery" and not commission.has("finding_id"):
		commission.finding_id = site_id


func can_deliver(issuer: int) -> bool:
	return commission.get("kind") in ["letter","treaty"] and int(commission.adversary)==issuer and not commission.delivered


func deliver(issuer: int) -> bool:
	if not can_deliver(issuer):return false
	commission.delivered=true
	return true


static func eligible_for_privateer(issuer: int, nation: int, fame: Dictionary) -> bool:
	var piracy := int(fame.get("piracy",0))
	return _nation_valid(issuer) and issuer==nation and piracy>=1000 and piracy>=maxi(int(fame.get("trade",0)),int(fame.get("adventure",0)))


static func tax_permit_cost(issuer: int, nation: int, current_rank: int) -> int:
	var clamped := clampi(current_rank,0,MAX_RANK)
	if issuer==nation and clamped>=6:return 0
	return (7-clamped if issuer==nation else 11-clamped)*10000


static func expiry(date: Vector3i) -> int:
	if date.y<=3:return date.x*100+4
	if date.y<=9:return date.x*100+10
	return (date.x+1)*100+4


func save_state() -> Dictionary:
	return {"rank":rank,"invitation":invitation,"commission":commission.duplicate(true)}


func restore(data: Dictionary) -> bool:
	var title: Variant=data.get("rank",0)
	var notice: Variant=data.get("invitation",-1)
	var pending: Variant=data.get("commission",{})
	if not _integer_between(title,0,MAX_RANK) or not (notice == -1 or _valid_nation_value(notice)) or not pending is Dictionary:
		return false
	if not pending.is_empty():
		if pending.get("kind") not in ["alliance","cargo","adventure","piracy","discovery","naval","letter","treaty","treasure"] or not _valid_nation_value(pending.get("nation")):
			return false
		if not _integer_between(pending.get("target"),1,50000) or not _integer_between(pending.get("good"),-1,Registry.markets.data.names.size()-1):
			return false
		if (pending.kind=="cargo")!=(int(pending.good)>=0) or int(title)>=MAX_RANK or int(notice)!=-1:
			return false
		if pending.kind=="naval" and (not _valid_nation_value(pending.get("adversary")) or pending.adversary==pending.nation or pending.target!=1 or not _integer_between(pending.get("victories"),0,1)):
			return false
		if pending.kind=="treasure" and (not _integer_between(pending.get("treasure"),90,96) or not _integer_between(pending.get("guild"),0,99) or not _integer_between(pending.get("seller"),79,118) or not _integer_between(pending.get("phase"),0,5)):
			return false
		if pending.kind in ["letter","treaty"] and (int(title)==0 or not _valid_nation_value(pending.get("adversary")) or pending.adversary==pending.nation or pending.target!=1 or not pending.get("delivered") is bool):
			return false
		if pending.has("finding_id") and (pending.kind != "discovery" or not _integer_between(pending.finding_id, Discovery.FIRST_VILLAGE_ID, 9999) or not Discovery.village_exists(int(pending.finding_id))):
			return false
	rank=int(title)
	invitation=int(notice)
	commission=pending.duplicate(true)
	return true


static func _nation_valid(nation: int) -> bool:
	return nation in COUNTRY_IDS


static func _valid_nation_value(value: Variant) -> bool:
	return _integer_between(value,0,JAPAN) and _nation_valid(int(value))


static func _integer_between(value: Variant, lower: int, upper: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value>=lower and value<=upper and int(value)==value
