extends RefCounted
## A reading layer for the catalogue only. Never update a campaign record or its price.
const NOTES := preload("res://data/catalog_notes.json")
const DISCOVERY_NAMES := preload("res://data/discovery_names_ja.json")
const Registry := preload("res://overseas_registry.gd")
const Regional := preload("res://regional_ships.gd")
const COMMANDERS := preload("res://data/recruit_fleet_commanders.json")
const CANDIDATES := preload("res://data/recruit_candidates.json")
const COMPANIONS := preload("res://data/md_story_officers.json")


static func heading(category: String, record: Dictionary) -> String:
	var code := str(record.get("id", ""))
	if code in ["li_yuxi", "li_guangjin"]:
		return "大明篇 · 人物与史料"
	if category == "discoveries" and code.begins_with("md_disc_"):
		return "村落调查 · MD 日版"
	if category == "goods" and code.begins_with("commodity_"):
		return "交易所 · 货物"
	if category == "ports" and record.has("trade_region"):
		return "航海图 · 贸易港"
	return str(record.get("origin", ""))


static func description(category: String, record: Dictionary) -> String:
	var original := str(record.get("description", ""))
	var code := str(record.get("id", ""))
	var text := str(NOTES.data.get(category, {}).get(code, "")).strip_edges()
	if text.is_empty():
		return original
	match category:
		"crew":
			return _crew(record, text)
		"ports":
			if code.begins_with("harbour_"):
				return text + "\n\n" + original
		"goods":
			if code.begins_with("commodity_"):
				return text + "\n\n" + (original if original == "没有固定供货港" else "供货港　" + original)
		"villages":
			if code.begins_with("village_"):
				return text + "\n\n" + original
		"discoveries":
			if code.begins_with("md_disc_"):
				var key := code.trim_prefix("md_disc_")
				var discovery: Dictionary = DISCOVERY_NAMES.data.discoveries.get(key, {})
				var jp := str(discovery.get("name_ja", ""))
				if not jp.is_empty():
					text += "\n\n日文名　" + jp
				return text + "\n村落调查后可向收藏家报告，获得冒险声望。"
		"equipment":
			# Keep the live shop's damage, protection and price even for a price-only item.
			if record.has("item_id"):
				var pos := original.find(" · ")
				if pos < 0:
					pos = original.find("\n标价")
				if pos >= 0:
					text += ("\n" + original.substr(pos + 3)) if original.substr(pos).begins_with(" · ") else original.substr(pos)
		"ships":
			if record.has("md_base_price"):
				var index := code.trim_prefix("md_ship_").to_int()
				var models: Array = Regional.NATIVE.data.models
				if index >= 0 and index < models.size() and models[index].name == record.name:
					return text + "\n\n新造标准　" + _capacity(models[index])
			elif Regional.entries.has(code):
				var ship: Dictionary = Regional.entries[code]
				if ship.get("source", "") == "新增设计" or ship.has("company"):
					return text + "\n\n" + original.strip_edges()
				var ports := PackedStringArray()
				for yard in ship.yards:
					ports.append(yard.name)
				text += "\n\n订造港　" + "、".join(ports)
				text += "\n工业 %d　" % int(ship.industry) + _capacity(ship)
	return text


static func _capacity(ship: Dictionary) -> String:
	return "货舱 %d　水手 %d　炮位 %d　最低水手 %d" % [
		ship.hold, ship.crew, ship.guns, ship.minimum_crew
	]


static func _crew(record: Dictionary, text: String) -> String:
	var code := str(record.id)
	if code.begins_with("f5_crew_"):
		if code in ["f5_crew_124", "f5_crew_128"]:
			return "大明篇　" + text
		return "码头传闻（本作补写）\n" + text
	if not record.has("md_record"):
		return text
	var index := int(record.md_record)
	for officer in COMMANDERS.data:
		if int(officer.record) != index:
			continue
		var home := _port_name(int(officer.home))
		var kind := "海盗" if (int(officer.flags) & 15) == 6 else "舰队"
		var result := kind + "轶闻（本作补写）\n" + text
		result += "\n\n母港　%s　航海 %d　战斗 %d" % [home, officer.navigation, officer.combat]
		if officer.generated:
			result += "\n该职位可由新人物接替，姓名以本次航行为准。"
		return result
	for person in CANDIDATES.data:
		if str(person.id) == code:
			return "船员轶闻（本作补写）\n%s\n\n初始港　%s　航海 %d　战斗 %d" % [
				text, _port_name(int(person.port)), person.stats["航海等级"], person.stats["战斗等级"]
			]
	for person in COMPANIONS.data.values():
		if str(person.id) == code:
			return "%s\n\n初始等级　航海 %d　战斗 %d" % [
				text, person.stats["航海等级"], person.stats["战斗等级"]
			]
	if index in [60, 114]:
		return "码头传闻（本作补写）\n" + text
	return text


static func _port_name(index: int) -> String:
	if index >= 0 and index < Registry.ports.data.size():
		return str(Registry.ports.data[index].name)
	return "未详"
