class_name PortData
extends RefCounted

## Live data container for Top-Down Walkable Port UI (MD Uncharted Waters 2 Remake)
## Call PortUI.bind_live_state(dict) from your sailing/overworld manager.

enum TimePhase { DAY, DUSK, NIGHT }

static func create_default_state() -> Dictionary:
	return {
		"captain_name": "约翰·法雷尔",
		"title": "葡萄牙准男爵",
		"year": 1522,
		"month": 5,
		"day": 17,
		"voyage_day": 7,
		"time_phase": TimePhase.DAY,
		"hour_text": "14:00",
		"gold": 12480,
		"bank_deposit": 8500,
		"luck": 62,
		"food": 24,
		"food_max": 120,
		"water": 18,
		"water_max": 120,
		"crew": 20,
		"crew_max": 36,
		"hull": 100,
		"hull_max": 100,
		"ships": 2,
		"flagship_name": "拉丁卡拉维尔·圣玛利亚号",
		"cargo_used": 34,
		"cargo_max": 120,
		"fame_trade": 420,
		"fame_adventure": 310,
		"port": {
			"id": "lisbon",
			"name": "里斯本",
			"nation": "葡萄牙",
			"region": "伊比利亚",
			"status": "本国首都",
			"commerce": 840,
			"industry": 720,
			"market_index": 102,
			"specialties": ["岩盐", "杏仁", "葡萄酒"],
		},
		"goods": [
			{"id": "rock_salt", "name": "岩盐",   "origin": "里斯本特产", "buy": 28,  "sell": 24,  "trend": "down", "owned": 14},
			{"id": "almond",    "name": "杏仁",   "origin": "伊比利亚",   "buy": 52,  "sell": 46,  "trend": "flat", "owned": 10},
			{"id": "olive_oil", "name": "橄榄油", "origin": "地中海",     "buy": 84,  "sell": 76,  "trend": "up",   "owned": 6},
			{"id": "wine",      "name": "葡萄酒", "origin": "波尔图",     "buy": 96,  "sell": 88,  "trend": "flat", "owned": 4},
			{"id": "glassware", "name": "玻璃器", "origin": "威尼斯",     "buy": 215, "sell": 238, "trend": "up",   "owned": 0},
		],
		"items": [
			{"id": "spyglass", "name": "单筒望远镜",   "desc": "扩大海上瞭望视野",     "price": 1200, "secret": false, "owned": false},
			{"id": "sextant",  "name": "黄铜六分仪",   "desc": "精准测量当前经纬度",   "price": 3600, "secret": false, "owned": false},
			{"id": "rapier",   "name": "托莱多西洋剑", "desc": "单挑剑术攻击力 +18",   "price": 4500, "secret": false, "owned": false},
			{"id": "paladin",  "name": "圣骑士板甲",   "desc": "【凌晨2时秘宝】防+38", "price": 9800, "secret": true,  "owned": false},
			{"id": "astrolabe","name": "黄金星盘",     "desc": "【凌晨2时秘宝】测量极精","price": 8200, "secret": true,  "owned": false},
		],
		"shipyard_catalogue": [
			{"id": "caravel_lat", "name": "轻型卡拉维尔", "cargo": 90,  "crew": 30, "guns": 12, "price": 6800},
			{"id": "caravel_red", "name": "横帆卡拉维尔", "cargo": 140, "crew": 45, "guns": 20, "price": 11500},
			{"id": "carrack",     "name": "克拉克帆船",   "cargo": 260, "crew": 80, "guns": 36, "price": 24000},
		],
		"rumors": [
			"酒馆传闻：塞维利亚近来羊毛行情看涨，运去可多赚三成。",
			"水手闲谈：凌晨两点去城西道具店，掌柜会悄悄摆出罕见珍宝！",
			"港务告示：王室正在悬赏探索西非黄金海岸的新航路。",
		],
		"contracts": [
			{"title": "运送 20 箱岩盐至塞维利亚", "reward": 1800, "days": 12, "accepted": false},
			{"title": "护送王室信使前往休达港",   "reward": 2400, "days": 15, "accepted": false},
			{"title": "采购威尼斯玻璃器 5 箱",    "reward": 3200, "days": 30, "accepted": false},
		],
	}


static func load_town_map_json(path: String = "res://port_ui/assets/data/lisbon_town_map.json") -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(txt)
	return parsed if parsed is Dictionary else {}


static func format_date(state: Dictionary) -> String:
	return "%d年%d月%d日" % [state.get("year", 1522), state.get("month", 5), state.get("day", 17)]


static func phase_short(phase: int) -> String:
	match phase:
		TimePhase.DAY:
			return "昼"
		TimePhase.DUSK:
			return "昏"
		_:
			return "夜"


static func phase_key(phase: int) -> String:
	match phase:
		TimePhase.DAY:
			return "day"
		TimePhase.DUSK:
			return "dusk"
		_:
			return "night"
