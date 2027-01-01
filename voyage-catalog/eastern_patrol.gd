extends RefCounted
## Separate roster. Keep the original 70 save slots and the war-event pool intact.
const Ocean = preload("res://ocean_routes.gd")
const Ships = preload("res://regional_ships.gd")
const Court = preload("res://court.gd")
const PREFIX := "living/navy/"
# Commander, station, home, patrol terminus, days each way, days in port,
# phase, number of ships, flagship. Each rotation returns to its home.
# Stagger refits over a joint 360-day cycle to separate hulls in the
# same channel. Sail times stay unchanged. No fleet is culled at sea.
# Alternate the short Hakata and Nagasaki shuttles with the longer
# Sakai and Shuri patrols so the straits stay covered between departures.
const ROSTER := {
	"ming01":["徐镇海","应天水师",136,135,5,10,1,7,"fuchuan"],
	"ming02":["陈世安","闽海水师",130,138,6,8,14,6,"fuchuan"],
	"ming03":["林景澄","南海水师",140,95,3,6,1,6,"guangchuan"],
	"ming04":["沈宗远","浙海水师",135,137,4,10,15,5,"haicang"],
	"ming05":["何明章","泉州护航队",94,96,10,16,6,4,"guangchuan"],
	"ming06":["许文岳","福州护航队",130,94,2,6,1,4,"shachuan"],
	"ming07":["郑承恩","海门巡船",137,136,3,6,7,3,"cangshan"],
	"ming08":["梁廷威","粤海巡船",95,94,5,10,9,3,"haicang"],
	"ming09":["张济川","东海巡船",135,132,6,12,22,3,"cangshan"],
	"jp01":["松浦景信","堺水军",98,99,6,12,8,7,"md_ship_23"],
	"jp02":["小早川直房","濑户水军",98,131,5,10,13,6,"md_ship_23"],
	"jp03":["岛津忠成","南海道水军",99,138,6,8,5,6,"md_ship_23"],
	"jp04":["河野义清","西海道水军",131,99,3,14,0,5,"md_ship_23"],
	"jp05":["神屋宗久","博多护航队",131,132,3,14,6,4,"md_ship_24"],
	"jp06":["今井宗信","堺护航队",98,138,9,6,15,4,"md_ship_24"],
	"jp07":["村上武吉郎","壹岐巡船",99,132,4,12,13,3,"md_ship_24"],
	"jp08":["宗贞弘","对马巡船",131,139,6,8,3,3,"md_ship_24"],
	"jp09":["大村纯平","肥前巡船",99,135,7,10,14,3,"md_ship_24"]
}
# Keep each campaign's schedule stable across saves and rule edits. On
# upgrading, finish the current legacy round before taking the next route.
static func plan(data: Dictionary) -> void:
	if not data.world.has("navy_plan"):
		var turns := Ocean.Rules.integer("商会/ocean/patrol_turns", 2)
		data.world.navy_plan = {"day":int(data.day), "turns":turns}

static func current(data: Dictionary, key: String) -> Dictionary:
	if not ROSTER.has(key) or int(data.start) < 0: return {}
	var a: Array = ROSTER[key]
	var day := int(data.day)
	var days := int(a[4])
	var period := days * 2 + int(a[5])
	var phase := posmod(day + int(a[6]), period)
	var destination := int(a[3])
	var offshore := false
	var schedule: Dictionary = data.world.get("navy_plan", {})
	if Ocean.TRACKS.has(key) and int(schedule.get("turns", 0)) > 0:
		var since := int(schedule.day)
		var first := since + period - posmod(since + int(a[6]), period)
		if day >= first:
			var turns := int(schedule.turns)
			var passage := 1 + ceili(Ocean.distance(key) / 15.0)
			# Maintain the station's normal at-sea / refit ratio on longer legs.
			var rotation := passage * 2 + roundi(float(passage * int(a[5])) / days)
			var lead := posmod(key.hash(), turns + 1) * rotation
			var offset := posmod(day - first - lead, period + turns * rotation)
			offshore = offset >= period
			if offshore:
				destination = int(Ocean.TRACKS[key][1])
				days = passage
				phase = (offset - period) % rotation
			else:
				phase = offset
	var depart := day - phase
	if phase >= 2 * days or depart < int(data.world.get("navy_return", {}).get(key, -100)): return {}
	var row := {"kind":"navy", "owner":key, "nation":Court.MING if key.begins_with("ming") else Court.JAPAN,
		"commander":a[0], "station":a[1], "source":a[2], "to":destination, "zone":13, "departure":depart,
		"due":depart + days, "ready":depart + 2 * days, "ships":a[7], "cleared":false}
	if offshore:
		row.ocean = key
		row.station += "·外巡"
	return row

static func lookup(data:Dictionary,id:String) -> Dictionary:
	if not id.begins_with(PREFIX):return {}
	return current(data,id.trim_prefix(PREFIX))

static func leave(data:Dictionary,key:String,defeated:bool) -> void:
	var ledger:Dictionary=data.world.get_or_add("navy_return",{})
	ledger[key]=int(data.day)+(90 if defeated else 1)

static func valid(board, data:Dictionary) -> bool:
	if data.world.has("navy_plan"):
		var schedule:Variant=data.world.navy_plan
		if not schedule is Dictionary or schedule.size()!=2:return false
		if not board._num(schedule.get("day"),int(data.day)) or not board._num(schedule.get("turns"),5):return false
	var ledger:Variant=data.world.get("navy_return",{})
	if not ledger is Dictionary or ledger.size()>ROSTER.size():return false
	for key in ledger:
		if not ROSTER.has(key) or not board._num(ledger[key],int(data.day)+90):return false
	return true

static func model(row:Dictionary,index:int) -> String:
	if index==0:return ROSTER[row.owner][8]
	if row.nation==Court.JAPAN:return "md_ship_24" if index%3 else "md_ship_23"
	return "cangshan" if index%2 else "haicang"

static func spec(id:String) -> Dictionary:
	var hull:Dictionary=Ships.NATIVE.data.models[id.trim_prefix("md_ship_").to_int()] if id.begins_with("md_ship_") else Ships.build(id,"teak",2)
	return {"crew":int(hull.crew),"guns":int(hull.guns),"hull":int(hull.hull),"hull_max":int(hull.hull)}
