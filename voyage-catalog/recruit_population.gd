extends RefCounted

const NAMES := preload("res://data/recruit_name_pools.json")
const FIXED_NAMES := preload("res://data/expansion.json")
const COMMANDERS := preload("res://data/recruit_fleet_commanders.json")
const LegacyFace := preload("res://legacy_officer_face.gd")
const ABILITIES := ["统率力", "航海术", "知识", "直觉", "勇气", "剑术", "魅力", "运气"]
const DRINK_QUOTES := [
	3,4,3,4,5,1,4,6,4,4,4,4,4,4,5,3,3,3,3,3,3,3,4,3,3,3,4,4,6,5,5,5,3,3,3,3,2,2,2,3,
	2,3,2,2,3,2,2,2,3,2,3,2,5,5,1,3,3,4,5,1,1,1,1,1,1,1,1,1,1,1,1,1,3,3,1,3,3,3,3,3,
	3,3,3,3,2,3,2,2,2,2,2,2,3,2,3,3,3,3,2,2,
]

var seed := randi()
var vacancies: Dictionary = {}
var officers: Dictionary = {}
var current_ports: Dictionary = {}
var released: Dictionary = {}


func register_fleet_loss(fleet: String) -> Dictionary:
	if not fleet.begins_with("md-") or not fleet.trim_prefix("md-").is_valid_int():
		return {}
	for profile: Dictionary in COMMANDERS.data:
		if int(profile.fleet)!=fleet.trim_prefix("md-").to_int(): continue
		var record := int(profile.record)
		if profile.generated:
			var id := officer_id(record)
			if not officers.has(id): vacancies[id]=record
			return {}
		var id := "md_crew_%03d"%record
		if released.has(id): return {}
		var port := _roll(42)
		var entry := released_profile(id,port)
		if not entry.is_empty(): released[id]=port
		return entry
	return {}


func released_officers() -> Dictionary:
	var result := {}
	for id: String in released:
		result[id]=released_profile(id,int(released[id]))
	return result


static func released_profile(id: String, port: int) -> Dictionary:
	for entry: Dictionary in FIXED_NAMES.data.entries.crew:
		if entry.id!=id: continue
		for profile: Dictionary in COMMANDERS.data:
			if profile.generated or int(profile.record)!=int(entry.md_record): continue
			var stats := {"年龄":int(profile.age),"航海等级":int(profile.navigation),"战斗等级":int(profile.combat)}
			for index in ABILITIES.size():
				stats[ABILITIES[index]]=int(profile.abilities[index])
			return {"id":id,"md_record":int(profile.record),"name":entry.name,"port":port,
				"facility":int(profile.facility),"flags":int(profile.flags),"skills":int(profile.skills),"stats":stats}
	return {}


func advance_month(catalog: Dictionary, hired: Array[String]) -> void:
	# Save files may reorder dictionary keys. Keep each draw tied to the same officer.
	var ids := catalog.keys()
	ids.sort()
	for id: String in ids:
		var person: Dictionary = catalog[id]
		if not hired.has(id) and (int(person.get("flags", 0)) & 64) == 0 and _roll(3) == 0:
			current_ports[id] = clampi(port_for(person) + _roll(5) - 2, 0, 96)
	var pending := vacancies.keys()
	pending.sort()
	for id: String in pending:
		if _roll(3) == 0:
			var person := _generate(profile_for(int(vacancies[id])), catalog)
			if not person.is_empty():
				officers[id] = person
				catalog[id] = person
				vacancies.erase(id)


func port_for(person: Dictionary) -> int:
	return int(current_ports.get(person.id, person.port))


func _generate(profile: Array, catalog: Dictionary, nation := -1, character := -1) -> Dictionary:
	var temperament := _roll(3) if character < 0 else character
	var group := _roll(6) if nation < 0 else nation
	var names: Dictionary = NAMES.data[group]
	var reserved := {}
	for entry: Dictionary in FIXED_NAMES.data.entries.crew:
		reserved[entry.name] = true
	for entry: Dictionary in catalog.values():
		reserved[entry.name] = true
	var name := ""
	for _attempt in 256:
		name = "%s·%s" % [names.first[_roll(16)], names.last[_roll(16)]]
		if not reserved.has(name):
			break
	if reserved.has(name):
		return {}
	var stats := {"年龄": 20 + _roll(16)}
	for attribute in ABILITIES:
		stats[attribute] = 60 + _roll(35)
	stats["航海等级"] = mini(100, maxi(8 + _roll(5), int(profile[1]) + 2 + _roll(4)))
	stats["战斗等级"] = mini(100, maxi(8 + _roll(5), int(profile[2]) + 2 + _roll(4)))
	var disposition := (_roll(16) << 4) + temperament
	var skills := _roll(16)
	var face_code := 0x8000 | (group << 12) | _roll(4095)
	return {"id": officer_id(profile[0]), "md_record": profile[0], "name": name, "port": _roll(42),
		"facility": 1 if (disposition & 16) != 0 else 4, "flags": 32 + group, "temperament": temperament, "skills": skills, "stats": stats, "face_code":face_code}


func _roll(limit: int) -> int:
	seed = (seed * 0x41c64e6d + 0x3039) & 0xffffffff
	return ((seed >> 16) & 0x7fff) % limit


func save_state() -> Dictionary:
	return {"seed": seed, "vacancies": vacancies.duplicate(), "officers": officers.duplicate(true), "current_ports": current_ports.duplicate(),
		"released":released.duplicate()}


func restore(data: Variant, fixed: Dictionary) -> bool:
	if not data is Dictionary or not _integer_in(data.get("seed"), 0, 0xffffffff):
		return false
	for field in ["vacancies", "officers", "current_ports"]:
		if not data.get(field) is Dictionary:
			return false
	var released_next: Variant = data.get("released",{})
	if not released_next is Dictionary: return false
	for id in released_next:
		if not id is String or not _integer_in(released_next[id],0,41) or fixed.has(id) or released_profile(id,int(released_next[id])).is_empty():
			return false
	for id in data.officers:
		var entry: Variant = data.officers[id]
		if not entry is Dictionary or not _integer_in(entry.get("md_record"), 6, 119):
			return false
		var slot := int(entry.md_record)
		if entry.get("id") != id or officer_id(slot) != id or profile_for(slot).is_empty() or fixed.has(id):
			return false
		if not entry.get("name") is String or entry.name.is_empty() or not entry.get("stats") is Dictionary:
			return false
		if not _integer_in(entry.get("port"), 0, 41) or int(entry.get("facility", -1)) not in [1, 4]:
			return false
		if entry.has("face_code"):
			if not _integer_in(entry.face_code,0x8000,0xdffe) or (int(entry.face_code)&0xfff)==4095:return false
			if (int(entry.face_code)>>12)-8 != int(entry.get("flags",0))-32:return false
	for id in data.vacancies:
		if not _integer_in(data.vacancies[id], 6, 119) or data.officers.has(id):
			return false
		var slot := int(data.vacancies[id])
		if id != officer_id(slot) or profile_for(slot).is_empty():
			return false
	for id in data.current_ports:
		if (not fixed.has(id) and not data.officers.has(id) and not released_next.has(id)) or not _integer_in(data.current_ports[id], 0, 96):
			return false
	seed = int(data.seed)
	vacancies = {}
	for id in data.vacancies: vacancies[id]=int(data.vacancies[id])
	officers = data.officers.duplicate(true)
	for entry: Dictionary in officers.values():
		# Saves through 0.33 named the final three ability bytes one position off.
		var stats: Dictionary = entry.stats
		if stats.has("体力") and not stats.has("运气"):
			if stats.has("魅力"): stats["运气"] = stats["魅力"]
			if stats.has("剑术"): stats["魅力"] = stats["剑术"]
			stats["剑术"] = stats["体力"]
			stats.erase("体力")
		if not entry.has("face_code"):
			var recovered := LegacyFace.recover(entry, ABILITIES)
			if recovered >= 0:entry.face_code=recovered
	current_ports = {}
	for id in data.current_ports: current_ports[id]=int(data.current_ports[id])
	released = {}
	for id in released_next: released[id]=int(released_next[id])
	return true


static func profile_for(slot: int) -> Array:
	for profile: Dictionary in COMMANDERS.data:
		if profile.generated and int(profile.record)==slot:
			return [slot,int(profile.navigation),int(profile.combat)]
	return []


static func officer_id(slot: int) -> String:
	return "md_random_%03d" % slot


static func _integer_in(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floor(value) and value >= low and value <= high
