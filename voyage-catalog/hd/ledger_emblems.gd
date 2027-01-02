extends RefCounted
## Paints in the officer book, legend and fleet statistics. Keep their MD
## subjects and hit boxes intact. A texture may occur in more than one UI.
const SHEETS := [
	preload("res://hd/officer_traits.png"),
	preload("res://hd/officer_skills.png"),
	preload("res://hd/officer_honours.png"),
	preload("res://hd/officer_seamanship.png"),
]
# Each rectangle includes a little clear paper. Several paintings extend
# past the nominal 512px cell. Use their actual silhouettes, not a grid.
const MARKS := {
	"token/lead": [0, Rect2(60,16,445,472)],
	"token/courage": [0, Rect2(579,22,341,491)],
	"token/nav": [3, Rect2(3,28,488,458)],
	"token/sword": [0, Rect2(38,536,433,443)],
	"token/know": [0, Rect2(500,556,498,401)],
	"token/charm": [0, Rect2(1045,556,445,427)],
	"token/intuition": [2, Rect2(167,15,171,473)],
	"token/nav_lv": [3, Rect2(540,34,459,452)],
	"token/battle_lv": [3, Rect2(1066,25,441,467)],
	"token/survey": [1, Rect2(67,10,377,467)],
	"token/chart": [1, Rect2(522,63,463,399)],
	"token/gunnery": [1, Rect2(1022,73,491,388)],
	"token/account": [3, Rect2(9,551,485,443)],
	"token/negotiate": [1, Rect2(511,644,503,258)],
	"token/sail": [3, Rect2(1035,534,473,475)],
	"token/trade_fame": [2, Rect2(25,559,449,424)],
	"token/adventure_fame": [2, Rect2(534,536,456,460)],
	"token/pirate_fame": [2, Rect2(1057,539,463,458)],
}
static var _cache: Dictionary = {}


static func sample(key: String) -> AtlasTexture:
	if not MARKS.has(key): return null
	if not _cache.has(key):
		var mark: Array = MARKS[key]
		var plate := AtlasTexture.new()
		plate.atlas = SHEETS[mark[0]]
		plate.region = mark[1]
		plate.filter_clip = true
		_cache[key] = plate
	return _cache[key]
