extends RefCounted
# Stock fleets at JP story contacts, prior to drawing the tactical map.
const Catalog := preload("res://fleet_contacts_catalog.gd")
const Form := preload("res://jp_battle_formation.gd")
const River := preload("res://joao_finale.gd")
const PURSES := {15:45,16:35,17:45,18:55,19:40,25:45,60:35,65:35}
# Installed equipment from the JP fleet records, in deployed order
# (move the flagship to the front before using this list).
const BATTERIES := {
	15:[2,2,2,2,3,4,4],16:[2,2,2,3,3,4],18:[2,2,3,3,4,4],
	25:[4,1,2,3,3,4,4],60:[2,2,2,2,3,4,4,3,3,3],65:[1,1,2,2,2,3,3]
}
const KINDS := ["","cannon","demi_cannon","cannon_pedro","culverin"]
const COURSES := {15:6,16:2,17:0,18:0,19:0,25:2,60:0,65:4}
const Yard := preload("res://shipyard.gd")

# The guild places slots 15..19 on the same square. The contact scan
# selects the lowest eligible slot, independently of the winning admiral.
static func armada_contact(excluded:Array) -> int:
	for slot in range(15,20):
		if slot not in excluded:return slot
	return -1

static func approach(position:Vector2, target:Vector2, course:int) -> Array:
	var delta:=Vector2i(position.floor())-Vector2i(target.floor())
	return [clampi(delta.x,-2,2),clampi(delta.y,-2,2),clampi(course,0,8)]

static func valid(data:Variant) -> bool:
	if not data is Array:return false
	if data.is_empty():return true
	if data.size()!=3:return false
	for i in 3:
		var x:Variant=data[i]
		if not (x is int or x is float) or not is_finite(x) or x!=floor(x):return false
		if x<(-2 if i<2 else 0) or x>(2 if i<2 else 8):return false
	return true

static func prepare(profile:Dictionary, slot:int, arrival:Array, attacker:bool) -> void:
	if slot not in PURSES:return
	var models:Array=River.RIVER_SHIPS if slot==60 else Catalog._ships.fleets[str(slot)]
	var line:=[]
	var hulls:=[]
	for i in models.size():
		var model:String=models[i]
		var ship:=Catalog.encounter_specs(model).duplicate()
		ship.merge({"id":"mission-%d-%d"%[slot,i],"name":Yard.campaign_model(model).get("name","%d号舰"%(i+1)),"type":model,"ammo":ship.guns})
		line.append(ship)
		hulls.append(ship.hull_max)
	var lead:=Form.flagship(hulls)
	var flagship:Dictionary=line.pop_at(lead)
	if BATTERIES.has(slot) and BATTERIES[slot].size()==line.size()+1:
		flagship.gun_kind=KINDS[BATTERIES[slot][0]]
		for index in line.size():
			line[index].gun_kind=KINDS[BATTERIES[slot][index+1]]
	flagship.name=profile.enemy.name
	profile.enemy=flagship
	profile.enemy_escorts=line
	profile.world_slot=slot
	profile.gold=Catalog.victory_gold(PURSES[slot])
	profile.enemy_course=COURSES[slot]
	profile.player_course=int(arrival[2]) if not arrival.is_empty() else 8
	profile.relative_cell=Vector2i(arrival[0],arrival[1]) if not arrival.is_empty() else Vector2i(-1,0)
	# $7458 is the initiator. In Otto's pursuit the enemy has this row.
	profile.enemy_first=attacker
