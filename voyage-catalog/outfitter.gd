extends RefCounted

const DATA := preload("res://data/native_outfitter.json")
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

static var _icon_cache: Dictionary[Rect2i, AtlasTexture] = {}


@warning_ignore("integer_division")
static func icon_region(item_id: int) -> Rect2i:
	if item_id < 0 or item_id >= DATA.data.items.size():
		return Rect2i()
	var tile: int = 35 if item_id >= 80 and item_id < 90 else SHARED_ICON_TILES.get(item_id, item_id)
	return Rect2i(tile % ICON_COLUMNS * ICON_SIZE, tile / ICON_COLUMNS * ICON_SIZE, ICON_SIZE, ICON_SIZE)


static func icon_texture(item_id_or_name: Variant) -> Texture2D:
	var id := -1
	if item_id_or_name is int:
		id = item_id_or_name
	elif item_id_or_name is String or item_id_or_name is StringName:
		var item_name := str(item_id_or_name)
		# Older equipment snapshots use the short name for the leather armor.
		id = int(identify("硬皮甲" if item_name == "皮甲" else item_name).get("id", -1))
	var region := icon_region(id)
	if not region.has_area():
		return null
	if not _icon_cache.has(region):
		var texture := AtlasTexture.new()
		texture.atlas = ICON_ATLAS
		texture.region = region
		texture.filter_clip = true
		_icon_cache[region] = texture
	return _icon_cache[region]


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
