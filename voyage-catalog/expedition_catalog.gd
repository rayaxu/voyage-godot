extends RefCounted

const Catalog := preload("res://data/expansion.json")
const STAR_BOARDS := "牵星板"
const LEAD_LINE := "测深锤"
const JUBAO_SETTLEMENT := 300
const AMAZON_ORIGINAL := 177
const AMAZON_SETTLEMENT := 303
const VILLAGE_ROWS := {
	JUBAO_SETTLEMENT: ["jubao_outskirts", "baoen_pagoda", Vector2i(902,399), 55, 4],
	301: ["houzhu_settlement", "watertight_bulkheads", Vector2i(907,456), 42, 4],
	302: ["haoge", "", Vector2i(889,454), 28, 4],
	AMAZON_SETTLEMENT: ["amazon_riverbank", "pororoca", Vector2i(1945,682), 60, 6],
}
const EQUIPMENT_ROWS := {
	104: ["star_boards", 3600, 7, 6, 20, "没有其他仪器时，可用于航海测量。"],
	105: ["lead_line", 1800, 8, 0, 24, "可以测定近岸浅滩，勘查更远一格的上陆点。"],
	106: ["willow_saber", 21500, 2, 28, 15, "可装备为提督的单挑武器。"],
}
const EQUIPMENT_STOCK := {94:[104,105,106],95:[105],97:[104,106],130:[104,105],136:[104,106]}

static var villages: Array[Dictionary] = _build_villages()
static var equipment: Dictionary = _build_equipment()


static func _records(group: String) -> Dictionary:
	var records := {}
	for entry: Dictionary in Catalog.data.entries[group]:
		records[entry.id] = entry
	return records


# Short first-hand notes for the voyage book. The source catalogue keeps
# the historical descriptions separate from the fictional crew narrative.
const NOTES := {
	300:"还没进聚宝门，先望见了塔尖。日头一偏，塔上的琉璃便一层层亮起来。",
	301:"船匠领我们下到舱底，指着一道道隔板说：“这间舱进了水，隔壁的米袋还干着呢。”",
	303:"先听见一阵雷声，天上却没有云。转眼间，一道白浪从河口涌了进来，直往上游奔去。"
}

static func _build_villages() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var locations := _records("villages")
	var findings := _records("discoveries")
	for id: int in VILLAGE_ROWS:
		var row: Array = VILLAGE_ROWS[id]
		var location: Dictionary = locations[row[0]]
		var finding: Dictionary = findings.get(row[1], {
			"name":"濠格村水师旧闻",
			"description":"村里的老人说，后生们去卫所那天，船已过了河湾，岸上还有人喊着他们的小名。",
		})
		var cell: Vector2i = row[2]
		result.append({"id":id,"x":cell.x,"y":cell.y,"name":location.name,
			"finding":finding.name,"summary":NOTES.get(id,finding.description),"importance":row[3],"kind":row[4],
			"village":true,"known":false,"locked":false,"fame":50,"supply":false,"expedition_village":true})
	return result


static func _build_equipment() -> Dictionary:
	var result := {}
	var records := _records("equipment")
	for id: int in EQUIPMENT_ROWS:
		var rule: Array = EQUIPMENT_ROWS[id]
		var record: Dictionary = records[rule[0]]
		result[id] = {"id":id,"name":record.name,"price":rule[1],"kind":rule[2],"detail":rule[3],
			"summary":record.description + rule[5]}
	return result
