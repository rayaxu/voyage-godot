extends RefCounted
## Crossings surveyed against the closed-canal 2 x 2 collision mask. Longitude
## is continuous across the chart seam until the final ship position is drawn.
const Rules = preload("res://voyage_rules.gd")
const BASINS := [
	["58-48", "44-0", "53-58", "61-52"],
	["69-91", "85-67", "86-69", "70-88"],
	["94-51", "143-46", "51-133", "138-46"]
]
const NAMES := ["大西洋", "印度洋", "太平洋"]
# Origin, destination, surveyed polyline. Patrols and trade use distinct keys.
const TRACKS := {
	"58-48": [58, 48, [Vector2(76,438), Vector2(76,440), Vector2(-55,456), Vector2(-165,491), Vector2(-255,537), Vector2(-258,540), Vector2(-261,541), Vector2(-264,541)]],
	"44-0": [44, 0, [Vector2(1816,500), Vector2(1828,492), Vector2(1849,477), Vector2(1852,477), Vector2(1962,420), Vector2(2094,392), Vector2(2278,358)]],
	"53-58": [53, 58, [Vector2(2034,826), Vector2(2042,826), Vector2(2053,815), Vector2(2090,729), Vector2(2095,720), Vector2(2095,713), Vector2(2098,599), Vector2(2135,502), Vector2(2236,440), Vector2(2236,438)]],
	"61-52": [61, 52, [Vector2(254,702), Vector2(135,700), Vector2(-48,694), Vector2(-65,720), Vector2(-70,729), Vector2(-71,731), Vector2(-72,732), Vector2(-74,733), Vector2(-78,733), Vector2(-78,732), Vector2(-80,732), Vector2(-80,731), Vector2(-81,731), Vector2(-81,730), Vector2(-83,730), Vector2(-83,729), Vector2(-84,729), Vector2(-84,728), Vector2(-87,728), Vector2(-87,727), Vector2(-89,727), Vector2(-89,726), Vector2(-91,726), Vector2(-91,725), Vector2(-95,725), Vector2(-95,724), Vector2(-96,724)]],
	"69-91": [69, 91, [Vector2(416,670), Vector2(417,672), Vector2(511,675), Vector2(650,694), Vector2(765,689), Vector2(805,667), Vector2(810,663), Vector2(819,663), Vector2(820,664)]],
	"85-67": [85, 67, [Vector2(620,536), Vector2(575,593), Vector2(516,630), Vector2(420,662)]],
	"86-69": [86, 69, [Vector2(784,607), Vector2(783,607), Vector2(782,605), Vector2(767,588), Vector2(766,587), Vector2(764,586), Vector2(761,585), Vector2(755,584), Vector2(751,583), Vector2(732,577), Vector2(659,609), Vector2(543,642), Vector2(417,668), Vector2(416,670)]],
	"70-88": [70, 88, [Vector2(422,734), Vector2(430,734), Vector2(472,706), Vector2(477,706), Vector2(482,716), Vector2(649,725), Vector2(829,710), Vector2(893,684), Vector2(900,683), Vector2(901,683), Vector2(904,682), Vector2(917,682), Vector2(933,681), Vector2(933,678), Vector2(942,659), Vector2(945,659), Vector2(946,660)]],
	"94-51": [94, 51, [Vector2(896,454), Vector2(907,454), Vector2(908,453), Vector2(912,453), Vector2(916,454), Vector2(935,468), Vector2(1067,487), Vector2(1270,503), Vector2(1474,525), Vector2(1648,559), Vector2(1759,564), Vector2(1764,566), Vector2(1768,566)]],
	"143-46": [143, 46, [Vector2(902,520), Vector2(902,517), Vector2(901,516), Vector2(901,504), Vector2(902,500), Vector2(904,498), Vector2(914,496), Vector2(917,496), Vector2(987,553), Vector2(1204,565), Vector2(1511,572), Vector2(1669,587), Vector2(1801,601), Vector2(1807,605), Vector2(1814,608), Vector2(1815,608), Vector2(1818,611), Vector2(1821,611), Vector2(1824,610), Vector2(1826,608), Vector2(1828,603), Vector2(1828,602)]],
	"51-133": [51, 133, [Vector2(1768,566), Vector2(1637,566), Vector2(1590,546), Vector2(1361,531), Vector2(1120,499), Vector2(985,502), Vector2(939,552), Vector2(935,554), Vector2(930,560), Vector2(926,560), Vector2(922,564), Vector2(917,564), Vector2(913,562), Vector2(910,557), Vector2(910,548), Vector2(911,544), Vector2(911,541), Vector2(914,541), Vector2(923,550), Vector2(923,553)]],
	"138-46": [138, 46, [Vector2(955,437), Vector2(955,435), Vector2(957,433), Vector2(1076,433), Vector2(1083,436), Vector2(1326,449), Vector2(1518,507), Vector2(1688,580), Vector2(1810,606), Vector2(1814,608), Vector2(1815,608), Vector2(1818,611), Vector2(1821,611), Vector2(1824,610), Vector2(1826,608), Vector2(1828,603), Vector2(1828,602)]],
	"ming02": [130, 143, [Vector2(904,444), Vector2(916,454), Vector2(933,475), Vector2(904,498), Vector2(902,500), Vector2(901,504), Vector2(901,518), Vector2(902,519), Vector2(902,520)]],
	"ming03": [140, 86, [Vector2(882,469), Vector2(882,498), Vector2(864,541), Vector2(805,618), Vector2(801,619), Vector2(798,619), Vector2(794,617), Vector2(794,616), Vector2(793,616), Vector2(789,612), Vector2(789,611), Vector2(788,611), Vector2(784,608), Vector2(784,607)]],
	"ming04": [135, 133, [Vector2(913,426), Vector2(946,469), Vector2(971,518), Vector2(939,552), Vector2(935,554), Vector2(930,560), Vector2(927,560), Vector2(922,564), Vector2(917,564), Vector2(913,562), Vector2(910,557), Vector2(910,548), Vector2(911,544), Vector2(911,541), Vector2(914,541), Vector2(923,550), Vector2(923,553)]],
	"ming05": [94, 90, [Vector2(896,454), Vector2(896,456), Vector2(865,521), Vector2(832,595), Vector2(805,618), Vector2(801,619), Vector2(796,619), Vector2(794,617), Vector2(794,616), Vector2(793,616), Vector2(789,612), Vector2(789,611), Vector2(787,611), Vector2(782,606), Vector2(782,605), Vector2(769,591), Vector2(767,588), Vector2(766,587), Vector2(764,586), Vector2(761,585), Vector2(751,583), Vector2(746,583), Vector2(746,589), Vector2(747,592), Vector2(751,597), Vector2(756,603), Vector2(757,604), Vector2(758,604)]],
	"ming08": [95, 133, [Vector2(864,474), Vector2(880,518), Vector2(904,543), Vector2(905,545), Vector2(910,545), Vector2(911,544), Vector2(911,541), Vector2(914,541), Vector2(923,550), Vector2(923,553)]],
	"jp01": [98, 51, [Vector2(994,390), Vector2(994,392), Vector2(993,392), Vector2(993,393), Vector2(992,393), Vector2(992,394), Vector2(991,394), Vector2(991,399), Vector2(995,402), Vector2(1065,402), Vector2(1108,384), Vector2(1335,391), Vector2(1508,437), Vector2(1650,554), Vector2(1759,564), Vector2(1764,566), Vector2(1768,566)]],
	"jp02": [98, 143, [Vector2(994,390), Vector2(994,392), Vector2(993,392), Vector2(993,393), Vector2(992,393), Vector2(992,394), Vector2(991,394), Vector2(991,399), Vector2(1020,438), Vector2(971,490), Vector2(914,496), Vector2(904,498), Vector2(902,500), Vector2(901,504), Vector2(901,518), Vector2(902,519), Vector2(902,520)]],
	"jp03": [99, 133, [Vector2(954,402), Vector2(954,404), Vector2(955,408), Vector2(957,416), Vector2(961,424), Vector2(995,452), Vector2(1002,509), Vector2(939,552), Vector2(935,554), Vector2(930,560), Vector2(926,560), Vector2(922,564), Vector2(917,564), Vector2(913,562), Vector2(910,557), Vector2(910,548), Vector2(911,544), Vector2(911,541), Vector2(914,541), Vector2(923,550), Vector2(923,553)]],
	"jp04": [131, 98, [Vector2(964,392), Vector2(955,392), Vector2(954,395), Vector2(946,404), Vector2(943,412), Vector2(961,424), Vector2(982,424), Vector2(984,423), Vector2(991,400), Vector2(991,394), Vector2(992,394), Vector2(992,393), Vector2(993,393), Vector2(993,392), Vector2(994,392), Vector2(994,390)]],
	"jp05": [131, 139, [Vector2(964,392), Vector2(955,392), Vector2(954,395), Vector2(950,395), Vector2(933,392), Vector2(924,384), Vector2(930,373), Vector2(932,371), Vector2(935,370)]],
	"jp06": [98, 134, [Vector2(994,390), Vector2(994,392), Vector2(993,392), Vector2(993,393), Vector2(992,393), Vector2(992,394), Vector2(991,394), Vector2(991,399), Vector2(1024,458), Vector2(1055,533), Vector2(1058,541), Vector2(943,634), Vector2(938,634), Vector2(938,632), Vector2(937,632), Vector2(937,630)]],
	"jp07": [99, 138, [Vector2(954,402), Vector2(954,404), Vector2(955,408), Vector2(957,416), Vector2(961,424), Vector2(976,425), Vector2(957,433), Vector2(955,435), Vector2(955,437)]],
	"jp09": [99, 143, [Vector2(954,402), Vector2(954,427), Vector2(960,433), Vector2(963,456), Vector2(914,496), Vector2(904,498), Vector2(902,500), Vector2(901,504), Vector2(901,518), Vector2(902,519), Vector2(902,520)]],
}
static var _lengths := {}

static func lengths(key: String) -> PackedFloat64Array:
	if _lengths.has(key): return _lengths[key]
	var path: Array = TRACKS[key][2]
	var marks := PackedFloat64Array([0.0])
	for i in range(1, path.size()):
		marks.append(marks[i - 1] + path[i - 1].distance_to(path[i]))
	_lengths[key] = marks
	return marks

static func distance(key: String) -> int:
	return ceili(lengths(key)[-1])

static func name_for(key: String) -> String:
	for i in BASINS.size():
		if key in BASINS[i]: return NAMES[i]
	return ""

const Connecting = preload("res://data/merchant_depots.json")
const Coastal = preload("res://data/merchant_tracks.json")
static var _approaches:={}

static func valid(row: Dictionary) -> bool:
	if not row.ocean is String or not TRACKS.has(row.ocean) or not row.has("departure") or row.has("passage"):return false
	var gate:=int(TRACKS[row.ocean][0])
	if int(row.to)!=int(TRACKS[row.ocean][1]):return false
	if int(row.source)==gate:return true
	for link in Connecting.data.connections.get(str(int(row.source)),[]):
		if int(link[0])==gate:return true
	return false

# Between the berth and the charted ocean passage, follow surveyed coastal
# cells, unwrapping the longitude at the seam. Reverse the same track home.
static func approach(key:String,source:int)->Array:
	var id:="%d:%s"%[source,key]
	if _approaches.has(id):return _approaches[id]
	var gate:=int(TRACKS[key][0])
	var link:Array=Coastal.data["%d-%d"%[source,gate]]
	var path:=[]
	var marks:=PackedFloat64Array([0.0])
	for xy in link:
		var v:=Vector2(xy[0],xy[1])
		if not path.is_empty():
			var last:Vector2=path.back()
			v.x=last.x+wrapf(v.x-last.x,-1080.0,1080.0)
			marks.append(marks[-1]+last.distance_to(v))
		path.append(v)
	var waypoints:Array=TRACKS[key][2]
	var shift:Vector2=path.back()-waypoints[0]
	for n in range(1,waypoints.size()):
		var next:Vector2=waypoints[n]+shift
		marks.append(marks[-1]+path.back().distance_to(next))
		path.append(next)
	_approaches[id]=[path,marks]
	return _approaches[id]

static func pose(row: Dictionary, now: float) -> Dictionary:
	var key: String = row.ocean
	var path: Array = TRACKS[key][2]
	var marks := lengths(key)
	if int(row.get("source",TRACKS[key][0]))!=int(TRACKS[key][0]):
		var parts:=approach(key,int(row.source))
		path=parts[0]
		marks=parts[1]
	var back: bool = now >= row.due
	var fraction := (float(row.ready) - now) / float(row.ready - row.due) if back else (now - float(row.departure)) / float(row.due - row.departure)
	var offset := clampf(fraction, 0.0, 1.0) * marks[-1]
	var i := clampi(marks.bsearch(offset, back), 1, marks.size() - 1)
	var a: Vector2 = path[i - 1]
	var b: Vector2 = path[i]
	var pos := a.lerp(b, (offset - marks[i - 1]) / (marks[i] - marks[i - 1]))
	pos.x = wrapf(pos.x, 0.0, 2160.0)
	return {"position":pos, "heading":a.direction_to(b) * (-1 if back else 1)}

# Informational only. The exchange prices both legs before committing.
static func cargo(b, source: int, target: int) -> Dictionary:
	var origin := int(b.economy.port_state(source).commerce)
	var destination := int(b.economy.port_state(target).commerce)
	var margin := 0
	var good := -1
	for item in b.Raids.Registry.rules.data.ports[source].offers:
		var candidate := int(item)
		if candidate == 44: continue
		var ask := int(b.rates.price(source, candidate, true, origin, false))
		if ask <= 0: continue
		var bid := int(b.rates.price(target, candidate, false, destination, false))
		if bid - ask > margin:
			margin = bid - ask
			good = candidate
	return {"margin":margin, "good":good}

static func tender(b, game, tick: int) -> void:
	var interval := Rules.integer("商会/ocean/tender_batches", 3)
	if interval <= 0 or b.economy == null or b.rates == null: return
	var busy := {}
	for ship in b.state.fleets.values():
		if ship.has("ocean") and ship.ready > b.state.day: busy[ship.ocean] = true
	for basin in BASINS.size():
		var phase := tick - basin % interval
		if phase < 0 or phase % interval != 0: continue
		var lines: Array = BASINS[basin]
		# A delayed ship keeps its track. Try the next available service
		# when no captain can take a profitable load on the scheduled one.
		for i in lines.size():
			var key: String = lines[(floori(float(phase) / interval) + i) % lines.size()]
			if busy.has(key): continue
			var a: int = TRACKS[key][0]
			var c: int = TRACKS[key][1]
			var z := int(b.region(a))
			if b.state.batch.has(str(z)):continue
			var lane:={"source":a, "to":c, "distance":distance(key), "ocean":key}
			if b._dispatch(z, tick, false, [], 0, lane): break
