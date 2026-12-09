extends RefCounted
class_name StoryZh

## 中文对白库：data/story_zh.json 由 work/asset-audit/import_story_zh.py 从
## translate_zh/ 生成，行号与日文原稿一一对应。这里只负责取用和填宏。

const DATA := preload("res://data/story_zh.json")
const STAGES := preload("res://data/story_stages.json")

static var _token_re: RegEx = null


static func _token_regex() -> RegEx:
	if _token_re == null:
		_token_re = RegEx.new()
		_token_re.compile("\\{([^}]+)\\}")
	return _token_re

static var _by_captain: Dictionary = {}
static var _by_id: Dictionary = {}


static func _ensure() -> void:
	if not _by_captain.is_empty():
		return
	for captain: String in DATA.data.captains:
		var entry: Dictionary = DATA.data.captains[captain]
		var lines: Array = entry.get("lines", [])
		_by_captain[captain] = lines
		var index := {}
		for line: Dictionary in lines:
			index[str(line.get("id", ""))] = line
		_by_id[captain] = index


static func captains() -> Array:
	_ensure()
	return _by_captain.keys()


static func lines(captain: String) -> Array:
	_ensure()
	return _by_captain.get(captain, [])


static func line(captain: String, id: String) -> Dictionary:
	_ensure()
	var index: Dictionary = _by_id.get(captain, {})
	return index.get(id, {})


static func total() -> int:
	_ensure()
	var count := 0
	for captain: String in _by_captain:
		count += (_by_captain[captain] as Array).size()
	return count


## 把 {玩家名}/{称呼}/{数值N}/{名称N} 换成实际值；没给的就保留原样，
## 这样 QA 能一眼看出哪里还没接上。
static func render(text: String, player_name: String, surname: String,
		numbers: Dictionary = {}, names: Dictionary = {}) -> String:
	var result := text
	result = result.replace("{玩家名}", player_name)
	result = result.replace("{称呼}", surname)
	for key: String in numbers:
		result = result.replace("{%s}" % key, str(numbers[key]))
	for key: String in names:
		result = result.replace("{%s}" % key, str(names[key]))
	return result


## 文本里还剩下哪些占位符（用于 QA / 漏填检查）。
static func pending_tokens(text: String) -> Array[String]:
	var out: Array[String] = []
	for found: RegExMatch in _token_regex().search_all(text):
		out.append(found.get_string(1))
	return out


## 已核实的剧情段（MD JP 消息编号区间，含两端），目前只有奥托开篇。
static func stages(captain: String) -> Array:
	return (STAGES.data.get("stages", {}) as Dictionary).get(captain, [])


## 某条消息落在哪个剧情段；没有登记就返回空字典。
static func stage_at(captain: String, id: String) -> Dictionary:
	var message := int(id)
	for stage: Dictionary in stages(captain):
		if message >= int(stage.get("from", 0)) and message <= int(stage.get("to", -1)):
			return stage
	return {}


## MD 剧本表（scenario 字段 / 数组下标 / 消息范围）。
static func scenario_table() -> Array:
	return STAGES.data.get("scenarios", [])
