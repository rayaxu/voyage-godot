extends RefCounted

const DATA := preload("res://data/native_outfitter.json")
const PACK_LIMIT := 20
const ARMOR := 6
const STORM_OIL := "圣香油"
const RAT_POISON := "灭鼠药"
const LIME_JUICE := "青柠汁"
const POCKET_WATCH := "怀表"
const CAT := "猫"
const CONSUMABLE_KIND := 9


static func item(id: int) -> Dictionary:
	if id < 0 or id >= DATA.data.items.size():
		return {}
	var row: Array = DATA.data.items[id]
	return {"id": id, "name": row[0], "price": int(row[1]), "kind": int(row[2]), "detail": int(row[3]),
		"summary": str(row[4]) if row.size()>4 else ""}


static func identify(name: String) -> Dictionary:
	for id in DATA.data.items.size():
		if DATA.data.items[id][0] == name:
			return item(id)
	return {}


static func is_weapon(record: Dictionary) -> bool:
	return not record.is_empty() and int(record.kind) in [0, 1, 2, 3] and int(record.detail) > 0


static func is_armor(record: Dictionary) -> bool:
	return not record.is_empty() and int(record.kind) == ARMOR


static func is_open(tick: int) -> bool:
	return is_night(tick) or (tick >= 16 and tick < 40)


static func is_night(tick: int) -> bool:
	return tick in [4, 5]


static func stock(port: int, tick: int) -> Array[int]:
	var result: Array[int] = []
	if port < 0 or port >= DATA.data.towns.size() or not is_open(tick):
		return result
	var slots: Array = DATA.data.towns[port]
	for index in (4 if is_night(tick) else 3):
		var id := int(slots[index])
		if id >= 0 and id not in result:
			result.append(id)
	return result


@warning_ignore("integer_division")
static func resale(record: Dictionary) -> int:
	return int(record.get("price", 0)) / 2


static func description(record: Dictionary) -> String:
	if is_weapon(record):
		return " · 攻击 %d" % record.detail
	if is_armor(record):
		return " · 防御 %d" % record.detail
	return ""
