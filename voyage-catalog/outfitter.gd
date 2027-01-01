extends RefCounted

const Expedition := preload("res://expedition_catalog.gd")
const DATA := preload("res://data/native_outfitter.json")
const EASTERN_PERMITS := {
	100:["大明私掠证", "允许悬挂大明旗的舰队截击敌国商船。"],
	101:["日本私掠证", "允许悬挂日本旗的舰队截击敌国商船。"],
	102:["大明免税许可证", "免除在大明港口购入货物的税金。"],
	103:["日本免税许可证", "免除在日本港口购入货物的税金。"],
}
const ICON_ATLAS := preload("res://art/shop_items.png")
const ICON_SIZE := 32
const ICON_COLUMNS := 10
const PACK_ICON := 63
## The shop sheet omits privateering papers, story treasures and reserved IDs.
## Reuse the closest sprite for each of those catalog entries.
const SHARED_ICON_TILES := {
	27: 24, 28: PACK_ICON,
	29: 35, 30: 36, 31: 37, 32: 38, 33: 39, 34: 40,
	44: 64, 45: 42, 46: 35, 47: 35, 48: PACK_ICON, 49: PACK_ICON,
	59: 64, 70: PACK_ICON, 71: PACK_ICON, 72: PACK_ICON, 79: PACK_ICON,
	90: 64, 91: 63, 92: 68, 93: 67, 94: 66, 95: 42, 96: 74, 97: 68, 98: 61, 99: PACK_ICON,
}
const PACK_LIMIT := 20
const ARMOR := 6
const STORM_OIL := "圣香油"
const RAT_POISON := "灭鼠药"
const LIME_JUICE := "青柠汁"
const POCKET_WATCH := "怀表"
const CAT := "猫"
const CONSUMABLE_KIND := 9

static var _icon_cache: Dictionary[int, AtlasTexture] = {}


@warning_ignore("integer_division")
static func icon_region(item_id: int) -> Rect2i:
	if Expedition.EQUIPMENT_ROWS.has(item_id):
		var icon: int = Expedition.EQUIPMENT_ROWS[item_id][4]
		return Rect2i(icon % ICON_COLUMNS * ICON_SIZE, icon / ICON_COLUMNS * ICON_SIZE, ICON_SIZE, ICON_SIZE)
	if (item_id < 0 or item_id >= DATA.data.items.size()) and not EASTERN_PERMITS.has(item_id):
		return Rect2i()
	var tile: int = 35 if (item_id >= 80 and item_id < 90) or EASTERN_PERMITS.has(item_id) else SHARED_ICON_TILES.get(item_id, item_id)
	return Rect2i(tile % ICON_COLUMNS * ICON_SIZE, tile / ICON_COLUMNS * ICON_SIZE, ICON_SIZE, ICON_SIZE)


static func icon_texture(item_id_or_name: Variant) -> Texture2D:
	var id := -1
	if item_id_or_name is int:
		id = item_id_or_name
	elif item_id_or_name is String or item_id_or_name is StringName:
		id = int(identify(str(item_id_or_name)).get("id", -1))
	var region := icon_region(id)
	if not region.has_area():
		return null
	if not _icon_cache.has(id):
		var texture := AtlasTexture.new()
		texture.atlas = ICON_ATLAS
		texture.region = region
		texture.filter_clip = true
		# The original sheet shares cells for permits. Each HD object has its own plate.
		texture.set_meta(&"hd_subject","outfit/%02d" % id)
		_icon_cache[id] = texture
	return _icon_cache[id]


static func permit(issuer: int, tax: bool) -> Dictionary:
	if issuer in [7,8]:
		return item(100 + int(tax)*2 + issuer - 7)
	if issuer in range(6):
		return item((35 if tax else 29) + issuer)
	return {}


static func item(id: int) -> Dictionary:
	if Expedition.equipment.has(id):
		return Expedition.equipment[id].duplicate()
	if EASTERN_PERMITS.has(id):
		var permit_row: Array = EASTERN_PERMITS[id]
		return {"id":id,"name":permit_row[0],"price":0,"kind":10,"detail":0,"summary":permit_row[1]}
	if id < 0 or id >= DATA.data.items.size():
		return {}
	var row: Array = DATA.data.items[id]
	return {"id": id, "name": row[0], "price": int(row[1]), "kind": int(row[2]), "detail": int(row[3]),
		"summary": str(row[4]) if row.size()>4 else ""}


static func identify(name: String) -> Dictionary:
	# Older equipment snapshots use the short name for the leather armor.
	if name == "皮甲":
		name = "硬皮甲"
	for id in EASTERN_PERMITS:
		if EASTERN_PERMITS[id][0] == name:
			return item(id)
	for id: int in Expedition.equipment:
		if Expedition.equipment[id].name == name:
			return item(id)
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
	if port < 0 or not is_open(tick):
		return result
	if port < DATA.data.towns.size():
		var slots: Array = DATA.data.towns[port]
		for index in (4 if is_night(tick) else 3):
			var id := int(slots[index])
			if id >= 0 and id not in result:
				result.append(id)
	result.append_array(Expedition.EQUIPMENT_STOCK.get(port, []))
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
