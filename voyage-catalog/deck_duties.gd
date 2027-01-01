extends RefCounted
## A single flagship watch serves the entire player's fleet. The two input
## paths use the same skill mask and integer caps. No derived stats are saved.
const Rules = preload("res://voyage_rules.gd")
const SLOTS := ["sailmaster","helmsman","watchman","cook","carpenter","artillerist","assault","doctor"]
const COMBAT := ["artillerist","assault","doctor"]
# Caption, two or three original abilities (60/40 or 50/30/20), specialty,
# maximum effect and a compact label for the assignment panel.
const ROLES := {
	"sailmaster":["操帆手",["航海术","统率力"],"操帆",10,"航速"],
	"helmsman":["操舵手",["航海术","直觉","勇气"],"测量",8,"逆风航速"],
	"watchman":["瞭望手",["直觉","知识"],"测量",3,"视野"],
	"cook":["主厨",["知识","统率力","直觉"],"会计",15,"粮水消耗"],
	"carpenter":["船匠",["知识","航海术"],"制图",2,"每桶修理"],
	"artillerist":["炮击手",["直觉","知识","统率力"],"炮术",12,"炮击伤害"],
	"assault":["冲锋队长",["剑术","勇气","统率力"],"",12,"接舷杀伤"],
	"doctor":["船医",["知识","直觉","魅力"],"",12,"接舷伤亡"]
}
const MASKS := {"测量":16,"制图":8,"炮术":4,"会计":2,"交涉":1}
const DERIVE := {"测量":"航海术","制图":"知识","炮术":"勇气","会计":"知识","交涉":"魅力","操帆":"航海术"}
const ATTRS := ["航海术","剑术","知识","统率力","魅力","直觉","勇气","运气"]

static func caption(post: String) -> String:
	return ROLES[post][0]

static func limit(post:String) -> int:
	return Rules.integer("规则/deck/"+post,ROLES[post][3])

static func skill_from_stats(attrs:Dictionary, mask:int, skill:String) -> bool:
	if mask<0 or skill=="操帆":return int(attrs.get(DERIVE[skill],0))>=75
	return (mask & int(MASKS[skill]))!=0

static func effect(post:String,person:Dictionary) -> int:
	if person.is_empty() or post not in ROLES:return 0
	var job:Array=ROLES[post]
	var attrs:Dictionary=person.get("attrs",person.get("stats",{}))
	var observed:=0
	var total:=0
	for key in ATTRS:
		if attrs.has(key):
			observed+=1
			total+=int(attrs[key])
	if observed<ATTRS.size():
		attrs=attrs.duplicate()
		var average:=roundi(float(total)/observed) if observed else 50
		for key in ATTRS:
			if not attrs.has(key):attrs[key]=average
	var weights: Array=[60,40] if job[1].size()==2 else [50,30,20]
	var score:=0.0
	for i in weights.size():score+=float(attrs[job[1][i]])*float(weights[i])*0.01
	var skill:String=job[2]
	if not skill.is_empty():
		var skills=person.get("skills",-1)
		var known:=bool(skills.get(skill,false)) if skills is Dictionary else skill_from_stats(attrs,int(skills),skill)
		if known:score+=12.0
	var cap:=limit(post)
	if cap<=0:return 0
	return clampi(roundi(cap*clampf((score-28.0)/72.0,0.0,1.0)),1,cap)

static func describe(post:String,value:int) -> String:
	if value<=0:return "—"
	if post=="watchman":return "+%d 格"%value
	if post=="carpenter":return "+%d 点"%value
	return ("−" if post in ["cook","doctor"] else "+")+str(value)+"%"

static func basis(post:String) -> String:
	var job:Array=ROLES[post]
	var summary:=String("、").join(job[1])
	if job[2]!="":summary+="　特技 "+job[2]
	return summary

static func from_game(g,requested:Array=SLOTS)->Dictionary:
	var crew:Dictionary=g._yard_fittings.get("flagship",{}).get("officers",{})
	var result:={}
	var owners:={}
	for job in requested:
		if not str(crew.get(job,"")).is_empty():owners[crew[job]]=job
	if owners.is_empty():return result
	for person in g.fleet_officers():
		if not owners.has(person.id):continue
		var post:String=owners[person.id]
		result[post]=effect(post,person)
		if result.size()==owners.size():break
	return result

static func in_session(state,requested:Array)->Dictionary:
	var result:={}
	for entry:Dictionary in state.officers.values():
		var role:String=entry.get("role","")
		if role in requested and entry.get("vessel_id","")==state.flagship_id:
			result[role]=effect(role,entry)
	return result

static func speed(bonuses:Dictionary,relative:int)->int:
	return int(bonuses.get("sailmaster",0))+(int(bonuses.get("helmsman",0)) if relative in [3,4,5] else 0)
