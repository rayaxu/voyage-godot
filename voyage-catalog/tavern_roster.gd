extends RefCounted

const DAYS_PER_CYCLE := 28
const JOBS := ["领航", "会计", "炮术"]
const LOCAL_NAMES := {
	"fuzhou": ["林见潮", "陈安渡", "方守义", "叶云帆", "许伯顺", "何青屿"],
	"hakata": ["宗吉", "小次郎", "与平", "彦六", "弥太郎", "源七"],
	"jepo": ["崔顺吉", "韩石舟", "朴仁福", "金允平", "柳海成", "申义成"],
	"cebu": ["达兰", "巴洛", "马利安", "拉亚", "杜利", "阿林"],
	"tidore": ["阿明", "哈桑", "伊德里斯", "拉希德", "萨利姆", "纳西尔"],
	"banda": ["雅辛", "卡西姆", "马利克", "乌马尔", "拉蒂夫", "巴希尔"],
}
const SLOTS := {"fuzhou": 3, "hakata": 2, "jepo": 1, "cebu": 2, "tidore": 2, "banda": 1}
const HISTORICAL := {
	"fuzhou": [
		{"id": "li_yuxi", "job": "会计", "skill": 67, "fee": 115},
		{"id": "yu_dayou", "job": "炮术", "skill": 69, "fee": 120},
	],
	"hakata": [
		{"id": "song_suqing", "job": "会计", "skill": 63, "fee": 105},
		{"id": "md_crew_083", "job": "领航", "skill": 65, "fee": 110},
	],
	"jepo": [
		{"id": "deng_zilong", "job": "炮术", "skill": 66, "fee": 115},
	],
}


func cycle(day: int) -> int:
	return floori(float(day - 1) / DAYS_PER_CYCLE)


func offers(port_id: String, day: int, catalog: RefCounted, hired: Dictionary) -> Array[Dictionary]:
	var available: Array[Dictionary] = []
	if not LOCAL_NAMES.has(port_id):
		return available
	var period := cycle(day)
	var taken_names: Array[String] = []
	var names: Array = LOCAL_NAMES[port_id].duplicate()
	for recruit in hired.values():
		taken_names.append(recruit.name)
		if recruit.has("cycle") and recruit.cycle < period:
			names.erase(recruit.name)
	for entry in HISTORICAL.get(port_id, []):
		var fixed: Dictionary = entry.duplicate()
		fixed["name"] = catalog.record("crew", fixed.id).name
		fixed["origin"] = "具名"
		if fixed.name not in taken_names:
			available.append(fixed)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s/%d" % [port_id, period])
	for slot in range(mini(SLOTS[port_id], names.size())):
		var id := "%s/%d/%d" % [port_id, period, slot]
		var candidate_name: String = names.pop_at(rng.randi_range(0, names.size() - 1))
		var job: String = JOBS[rng.randi_range(0, JOBS.size() - 1)]
		var skill := rng.randi_range(28, 48)
		if rng.randi_range(1, 5) == 1:
			skill = rng.randi_range(49, 60)
		if candidate_name not in taken_names:
			available.append({
				"id": id, "name": candidate_name, "job": job,
				"skill": skill, "fee": 10 + skill, "origin": "临时", "cycle": period,
			})
	return available
