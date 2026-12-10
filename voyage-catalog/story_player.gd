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
## 韦拉克鲁斯运金船队的固定指挥官（人物名录 md_crew_015）。
const OTTO_GOLD_FLEET_NAMES := {"名称4": "埃斯特万", "名称3": "奥尔特加"}


## 某条消息的完整记录；没有这条就返回空字典。
static func record(captain: String, id: String, player_name := "", surname := "",
		names: Dictionary = {}, numbers: Dictionary = {}) -> Dictionary:
	var line := Story.line(captain, id)
	if line.is_empty():
		return {}
	var defaults: Array = DEFAULT_NAMES.get(captain, ["约翰", "法雷尔"])
	var given: String = player_name if not player_name.is_empty() else defaults[0]
	var family: String = surname if not surname.is_empty() else defaults[1]
	var speaker := str(line.get("speaker", ""))
	var line_names := names
	if captain == "otto" and id in ["0322", "0326"]:
		line_names = OTTO_GOLD_FLEET_NAMES.merged(names, true)
	var rendered := Story.render(str(line.get("text", "")), given, family, numbers, line_names)
	var segments := rendered.split(" / ", true)
	var body := "\n".join(segments).strip_edges()
	var name_only := body.is_empty() and not str(line.get("plate", "")).is_empty()
	return {
		"captain": captain,
		"id": id,
		"rom": int(line.get("rom", 0)),
		"speaker": speaker,
		"plate": str(line.get("plate", "")),
		"text": body,
		"name_only": name_only,
		"segments": segments,
		"portrait": Portraits.for_person(speaker, captain if captain != "guild" else ""),
		"stage": Story.stage_at(captain, id),
		"jp": str(line.get("jp", "")),
	}


## 对话界面用的文本：「说话人　台词」，与 game.narrative_text() 同格式。
## 原版有少量「只有名牌、没有说话」的行，这类只显示名牌。
static func narrative(captain: String, id: String, player_name := "", surname := "") -> String:
	var entry := record(captain, id, player_name, surname)
	if entry.is_empty():
		return ""
	if bool(entry["name_only"]):
		return str(entry["plate"])
	return "%s　%s" % [entry["speaker"], entry["text"]]


## 场景页与旧稿共用页号。空区间表示该页保留旧稿。
static func page_span(scenes: Dictionary, scene: String, page: int) -> Array:
	var pages: Array = scenes.get(scene, [])
	return pages[page] if page >= 0 and page < pages.size() else []


## 合并一页内的 ROM 消息。同一人连续说话只显示一次姓名。
## 有任何必需的槽位缺值时，让调用方回退整页，避免丢失台词。
## [id, id, 首段, 末段] 截取单条消息的原始 " / " 分段（从 0 开始，含两端）。
static func span_narrative(captain: String, span: Array, player_name: String, surname: String,
		names: Dictionary = {}, speaker_aliases: Dictionary = {}, numbers: Dictionary = {},
		inline_plates: Array = []) -> String:
	if span.is_empty():
		return ""
	var lines: Array[String] = []
	var last_speaker := ""
	for id in range(int(span[0]), int(span[1]) + 1):
		var entry := record(captain, "%04d" % id, player_name, surname, names, numbers)
		if entry.is_empty():
			return ""
		var speaker: String = speaker_aliases.get(entry["speaker"], entry["speaker"])
		if entry["name_only"]:
			lines.append(str(entry["plate"]))
			last_speaker = ""
			continue
		var body := str(entry["text"])
		if span.size() == 3:
			var paragraphs := body.split("\n\n")
			var part := int(span[2])
			if part < 0 or part >= paragraphs.size():
				return ""
			body = paragraphs[part]
		elif span.size() == 4:
			var first_segment := int(span[2])
			var last_segment := int(span[3])
			var segments: PackedStringArray = entry["segments"]
			if span[0] != span[1] or first_segment < 0 or last_segment < first_segment or last_segment >= segments.size():
				return ""
			body = "\n".join(segments.slice(first_segment, last_segment + 1)).strip_edges()
		# 有些自我介绍被入库脚本拆到了名牌栏，仍是原对白的一部分。
		if id in inline_plates:
			body = "%s\n%s" % [entry["plate"], body]
		if body.is_empty() or not Story.pending_tokens(body).is_empty():
			return ""
		lines.append(body if speaker == last_speaker else "%s　%s" % [speaker, body])
		last_speaker = speaker
	return "\n".join(lines)


## 工程补充页保留原剧情，也沿用主角自定义名和姓氏。
static func legacy_narrative(captain: String, line: String, player_name: String, surname: String) -> String:
	var defaults: Array = DEFAULT_NAMES[captain]
	var template := line.replace(defaults[0], "{玩家名}").replace(defaults[1], "{称呼}")
	var given: String = player_name if not player_name.is_empty() else defaults[0]
	var family: String = surname if not surname.is_empty() else defaults[1]
	return Story.render(template, given, family).replace(" / ", "\n")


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
