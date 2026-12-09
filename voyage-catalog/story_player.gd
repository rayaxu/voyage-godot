extends RefCounted
class_name StoryPlayer

## 把 data/story_zh.json 的 4,451 条对白变成可以直接上屏的记录：
## 说话人、名牌、立绘、宏替换后的台词、所属剧情段。
## 与现有对话界面同一套排版（「说话人　台词」，全角空格分隔）。

const Story := preload("res://story_zh.gd")
const Portraits := preload("res://character_portraits.gd")

const CAPTAINS := ["joao", "catalina", "otto", "ernst", "pietro", "ali", "guild"]
const DEFAULT_NAMES := {"joao": ["约翰", "法雷尔"], "otto": ["奥托", "斯宾诺拉"],
	"catalina": ["卡特琳娜", "艾兰茨"], "ernst": ["恩斯特", "洛佩斯"],
	"pietro": ["皮耶特罗", "康迪"], "ali": ["阿里", "维赞"]}


## 某条消息的完整记录；没有这条就返回空字典。
static func record(captain: String, id: String, player_name := "", surname := "") -> Dictionary:
	var line := Story.line(captain, id)
	if line.is_empty():
		return {}
	var names: Array = DEFAULT_NAMES.get(captain, ["约翰", "法雷尔"])
	var given: String = player_name if not player_name.is_empty() else names[0]
	var family: String = surname if not surname.is_empty() else names[1]
	var speaker := str(line.get("speaker", ""))
	var body := Story.render(str(line.get("text", "")), given, family)
	var name_only := body.strip_edges().is_empty() and not str(line.get("plate", "")).is_empty()
	return {
		"captain": captain,
		"id": id,
		"rom": int(line.get("rom", 0)),
		"speaker": speaker,
		"plate": str(line.get("plate", "")),
		"text": body,
		"name_only": name_only,
		"segments": body.split(" / ", true),
		"portrait": Portraits.for_person(speaker, captain if captain != "guild" else ""),
		"stage": Story.stage_at(captain, id),
		"jp": str(line.get("jp", "")),
	}


## 对话界面用的单行文本：「说话人　台词」，与 game.narrative_text() 同格式。
## 原版有少量「只有名牌、没有说话」的行，这类只显示名牌。
static func narrative(captain: String, id: String, player_name := "", surname := "") -> String:
	var entry := record(captain, id, player_name, surname)
	if entry.is_empty():
		return ""
	if bool(entry["name_only"]):
		return str(entry["plate"])
	return "%s　%s" % [entry["speaker"], entry["text"]]


## 整个剧本的记录流（按消息编号顺序）。
static func playthrough(captain: String, player_name := "", surname := "") -> Array:
	var out: Array = []
	for line: Dictionary in Story.lines(captain):
		var entry := record(captain, str(line.get("id", "")), player_name, surname)
		if not entry.is_empty():
			out.append(entry)
	return out


static func total_lines() -> int:
	return Story.total()
