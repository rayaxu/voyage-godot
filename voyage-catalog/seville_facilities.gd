extends RefCounted

# Each pair is the exterior step below the door in Japanese MD table $090F4C.
const STEPS := [
	Vector2i(22,17), Vector2i(6,19), Vector2i(28,25), Vector2i(13,23),
	Vector2i(10,17), Vector2i(16,5), Vector2i(27,11), Vector2i(27,5),
	Vector2i(22,11), Vector2i(28,17), Vector2i(10,12), Vector2i(3,10),
]
const NAMES := ["交易所", "酒馆", "造船厂", "出港所", "旅馆", "王宫", "公会", "宅邸", "银行", "道具店", "教堂", "占卜馆"]


static func is_open(slot: int, tick: int) -> bool:
	# $02A0EA checks half-hour intervals before any story-specific lock.
	match slot:
		0, 2, 5, 6, 8: return tick >= 8 and tick < 40
		1: return tick < 8 or tick >= 16
		9: return (tick >= 4 and tick < 6) or (tick >= 16 and tick < 40)
		10: return tick >= 8
		11: return tick >= 32
		7: return false # Locked for João in the verified opening.
		_: return slot == 3 or slot == 4


static func clock_text(tick: int) -> String:
	@warning_ignore("integer_division")
	return "%02d:%02d" % [tick / 2, 30 * (tick % 2)]
