extends RefCounted

const START := {
	"ming": [5,4,0,0], "urano": [3,4,0,0],
	"joao": [1, 1, 0, 0], "catalina": [8, 10, 190, 170], "otto": [10, 12, 140, 210],
	"ernst": [11, 1, 120, 0], "pietro": [4, 1, 110, 0], "ali": [1, 1, 0, 0],
}
const MAX_LEVEL := 100

var navigation := 1
var combat := 1
var navigation_xp := 0
var combat_xp := 0


func _init(captain := "joao") -> void:
	var initial: Array = START[captain]
	navigation = initial[0]
	combat = initial[1]
	navigation_xp = initial[2]
	combat_xp = initial[3]


func arrive(days: int) -> void:
	var passage := clampi(days, 0, 70)
	var next := _advance(navigation, navigation_xp + 2 * passage * passage)
	navigation = next.x
	navigation_xp = next.y


# Port arrival, MD JP $52C5E–$52D60. Positions 2 and 3 share the admiral's
# rate. The other positions use the square of up to 100 days.
const SKILLS := ["统率力", "航海术", "知识", "直觉"]
# JP records 6..119, ROM $D2BAA + 32*n → RAM $FF0694 + 32*n.
# Only fixed records have these initial values. A generated successor may
# occupy the same slot but has a separate md_random_* identity.
const INITIAL_XP := preload("res://data/md_officer_experience.json")
var crew_training := {}
var crew_combat := {}
const ATTRS := ["统率力","航海术","知识","直觉","勇气","剑术"]
var training_seed := -1
var combat_bonus := [0,0,0,0,0,0]


func _roll(limit: int) -> int:
	training_seed = (training_seed * 0x41c64e6d + 0x3039) & 0xffffffff
	return ((training_seed >> 16) & 0x7fff) % limit


func officer_xp(id: String) -> Vector2i:
	var initial: Array = INITIAL_XP.data.get(id, [0, 0])
	return Vector2i(int(crew_training.get(id, {}).get("xp", initial[0])),
		int(crew_combat.get(id, {}).get("xp", initial[1])))


func award_passage(days: int, members: Array[Dictionary], seed: int) -> Array[String]:
	var reports: Array[String] = []
	if days <= 0: return reports
	if training_seed == -1: training_seed = seed & 0xffffffff
	for member: Dictionary in members:
		var id: String = member.id
		var leader: bool = member.admiral
		var base: Dictionary = member.stats
		var record: Dictionary = crew_training.get(id, {
			"level":int(base.get("航海等级",1)), "xp":officer_xp(id).x, "bonus":[0,0,0,0]})
		var level := navigation if leader else int(record.level)
		var experience := navigation_xp if leader else int(record.xp)
		var passage := mini(days, 70 if member.full_rate else 100)
		var points := passage * passage * (2 if member.full_rate else 1)
		var next := _advance(level, experience + points)
		record.level = next.x
		record.xp = next.y
		if leader:
			navigation = next.x
			navigation_xp = next.y
		crew_training[id] = record
		if next.x <= level: continue
		# $52ABE rolls four stats once. $52B76 rolls the first three again;
		# only this second roll contributes names to the level-up message.
		var gains := PackedStringArray()
		for count in [4, 3]:
			for i in count:
				var stat: String = SKILLS[i]
				var current := int(base.get(stat, 0)) + int(record.bonus[i])
				var delta := mini(_roll(3), maxi(0,100-current))
				if not base.has(stat): continue
				record.bonus[i] += delta
				if count == 3 and delta > 0: gains.append(stat)
		var line := "%s的航海等级提高了！" % member.name
		if not gains.is_empty():
			line += "\n%s有所提升。" % "、".join(gains)
		reports.append(line)
	return reports


func award_officer(member:Dictionary, events:Array, seed:int) -> void:
	if events.is_empty(): return
	var stats := []
	for k in ATTRS: stats.append(int(member.stats.get(k,0)))
	var prior: Dictionary = crew_combat.get(member.id,{})
	var growth = get_script().new()
	growth.combat = int(member.stats.get("战斗等级",1))
	growth.combat_xp = officer_xp(member.id).y
	growth.combat_bonus = prior.get("bonus",[0,0,0,0,0,0]).duplicate()
	growth.award_attacks(events,stats,seed if training_seed<0 else training_seed)
	training_seed=growth.training_seed
	crew_combat[member.id]={"level":growth.combat,"xp":growth.combat_xp,"bonus":growth.combat_bonus}


func officer_record(member: Dictionary) -> Dictionary:
	if not crew_training.has(member.id) and not crew_combat.has(member.id): return member
	var updated := member.duplicate(true)
	for record in [crew_training,crew_combat]:
		if not record.has(member.id): continue
		var info:Dictionary = record[member.id]
		updated.stats["战斗等级" if info.bonus.size()==6 else "航海等级"]=int(info.level)
		for i in info.bonus.size():
			if updated.stats.has(ATTRS[i]):
				updated.stats[ATTRS[i]]=mini(100,int(updated.stats[ATTRS[i]])+int(info.bonus[i]))
	return updated


func _load_training(data: Dictionary, field:String, count:int) -> bool:
	var raw: Variant = data.get(field, {})
	var state: Variant = data.get("training_seed", -1)
	if not raw is Dictionary or raw.size() > 1024: return false
	if not _integer(state, -1, 0xffffffff): return false
	var checked := {}
	for id: Variant in raw:
		if not id is String or id.is_empty() or not raw[id] is Dictionary: return false
		var row: Dictionary = raw[id]
		if not _integer(row.get("level"),1,100) or not _integer(row.get("xp"),0,65535): return false
		if not row.get("bonus") is Array or row.bonus.size() != count: return false
		var bonus := []
		for n: Variant in row.bonus:
			if not _integer(n,0,100): return false
			bonus.append(int(n))
		checked[id] = {"level":int(row.level), "xp":int(row.xp), "bonus":bonus}
	set(field,checked)
	training_seed = int(state)
	return true


static func _integer(n: Variant, low: int, high: int) -> bool:
	return (n is int or n is float) and is_finite(n) and n == floor(n) and n >= low and n <= high


# $1EF46 calls $52A72 once per attack, even if it earns several levels.
# The first four stats roll once per promotion event. Courage and strength
# roll separately for each level. Current stats already include prior gains.
func award_attacks(events: Array, current: Array, seed: int) -> void:
	if events.is_empty(): return
	if training_seed == -1: training_seed = seed & 0xffffffff
	var stats := current.duplicate()
	for points in events:
		var previous := combat
		gain_combat(int(points))
		if combat <= previous: continue
		for i in 4: _increase(stats,i,3)
		for level in range(previous, combat):
			_increase(stats,4,3)
			_increase(stats,5,2)


func _increase(stats: Array, i: int, limit: int) -> void:
	var delta := mini(_roll(limit), maxi(0,100-int(stats[i])))
	combat_bonus[i] = mini(100, int(combat_bonus[i]) + delta)
	stats[i] = int(stats[i]) + delta


func gain_combat(points: int) -> void:
	var next := _advance(combat, combat_xp + points)
	combat = next.x
	combat_xp = next.y

func remaining_experience() -> Vector2i:
	return Vector2i(_threshold(navigation) - navigation_xp, _threshold(combat) - combat_xp)


func _advance(level: int, xp: int) -> Vector2i:
	# MD JP $52A88 adds a word and $52AB4 compares it as signed. At
	# level 100 the remainder survives until the next threshold is met.
	xp &= 0xffff
	while xp < 0x8000 and xp >= _threshold(level):
		if level >= MAX_LEVEL: return Vector2i(MAX_LEVEL, 0)
		xp -= _threshold(level)
		level += 1
	return Vector2i(level, xp)


func _threshold(level: int) -> int:
	var rated := mini(level, 18)
	return 30 * rated * rated


func save_state() -> Dictionary:
	return {"navigation": navigation, "combat": combat, "navigation_xp": navigation_xp, "combat_xp": combat_xp,
		"combat_bonus":combat_bonus.duplicate(), "crew_training":crew_training.duplicate(true), "crew_combat":crew_combat.duplicate(true), "training_seed":training_seed}


func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	for field in ["navigation", "combat", "navigation_xp", "combat_xp"]:
		var value: Variant = data.get(field)
		if not (value is int or value is float) or not is_finite(value) or value != floor(value):
			return false
		var low := 0 if field.ends_with("_xp") else 1
		if value < low or value > (65535 if low == 0 else MAX_LEVEL):
			return false
		set(field, int(value))
	var bonus: Variant = data.get("combat_bonus", [0,0,0,0,0,0])
	if not bonus is Array or bonus.size() != 6: return false
	for value in bonus:
		if not _integer(value,0,100): return false
	if not _load_training(data,"crew_training",4) or not _load_training(data,"crew_combat",6): return false
	for i in 6: combat_bonus[i] = int(bonus[i])
	return true
