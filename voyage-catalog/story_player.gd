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

static var _dialogue_breaks := RegEx.create_from_string(
	"[ \\t]+/[ \\t]*|[ \\t]*/[ \\t]+|(?<=[^\\x00-\\x7f])/(?=[^\\x00-\\x7f])")


## ROM slashes are layout hints. Keep literal slashes in expressions like 15/30.
static func dialogue_with_line_breaks(raw_text: String) -> String:
	var text := raw_text.replace("\r\n", "\n").replace("\r", "\n")
	return _dialogue_breaks.sub(text, "\n", true).strip_edges()


static func join_dialogue_lines(text: String) -> String:
	var joined := ""
	for segment: String in text.split("\n", false):
		var line := segment.strip_edges()
		if line.is_empty():
			continue
		# Chinese can flow across the export breaks. Keep spacing between Latin words.
		if not joined.is_empty() and joined.unicode_at(joined.length() - 1) < 128 \
				and line.unicode_at(0) < 128 and line.left(1) not in ".,!?:;)]}" \
				and joined.right(1) not in "([{":
			joined += " "
		joined += line
	return joined


## Keep the first pause of an utterance. Later MD line breaks reflect the
## original display width. Paragraph boundaries and the ROM segments are kept.
static func _display_paragraphs(text: String) -> String:
	var paragraphs := text.split("\n\n")
	for i in paragraphs.size():
		var first := paragraphs[i].find("\n")
		if first >= 0 and paragraphs[i].find("\n", first + 1) >= 0:
			paragraphs[i] = paragraphs[i].left(first + 1) + join_dialogue_lines(paragraphs[i].substr(first + 1))
	return "\n\n".join(paragraphs)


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
	# Catalina's flagship naming replaces the first two lines and uses the break before the third.
	var text := body if captain == "catalina" and id == "0153" else _display_paragraphs(body)
	return {
		"captain": captain,
		"id": id,
		"rom": int(line.get("rom", 0)),
		"speaker": speaker,
		"plate": str(line.get("plate", "")),
		"text": text,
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
	var lines: Array[String] = []
	var last_speaker := ""
	# JSON numbers load as floats. Array.has() distinguishes 906 from 906.0.
	var plate_ids: Array[int] = []
	plate_ids.assign(inline_plates)
	for entry: Dictionary in span_records(captain, span, player_name, surname, names, speaker_aliases, numbers, plate_ids):
		var body: String = entry.text
		if body.is_empty():
			lines.append(str(entry.plate))
			last_speaker = ""
			continue
		if str(entry.id).to_int() in plate_ids:
			body = "%s\n%s" % [entry.plate, body]
		var speaker: String = entry.speaker
		lines.append(body if speaker == last_speaker else "%s　%s" % [speaker, body])
		last_speaker = speaker
	return "\n".join(lines)


## One record per message, in order. A nameplate-only record has empty text.
static func span_records(captain: String, span: Array, player_name := "", surname := "",
		names: Dictionary = {}, speaker_aliases: Dictionary = {}, numbers: Dictionary = {},
		inline_plates: Array = []) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var plate_ids: Array[int] = []
	plate_ids.assign(inline_plates)
	if span.size() < 2:
		return rows
	for id in range(int(span[0]), int(span[1]) + 1):
		var entry := record(captain, "%04d" % id, player_name, surname, names, numbers)
		if entry.is_empty():
			return []
		var speaker: String = speaker_aliases.get(entry["speaker"], entry["speaker"])
		var body := str(entry["text"])
		if not entry.name_only and span.size() == 3:
			var paragraphs := body.split("\n\n")
			var part := int(span[2])
			if part < 0 or part >= paragraphs.size():
				return []
			body = paragraphs[part]
		elif not entry.name_only and span.size() == 4:
			var first_segment := int(span[2])
			var last_segment := int(span[3])
			var segments: PackedStringArray = entry["segments"]
			if span[0] != span[1] or first_segment < 0 or last_segment < first_segment or last_segment >= segments.size():
				return []
			body = "\n".join(segments.slice(first_segment, last_segment + 1)).strip_edges()
		if not entry.name_only:
			var rendered := "%s\n%s" % [entry.plate, body] if id in plate_ids else body
			if rendered.is_empty() or not Story.pending_tokens(rendered).is_empty():
				return []
		var portrait: Texture2D = entry.portrait
		if speaker != entry.speaker:
			portrait = Portraits.for_person(speaker, captain if captain != "guild" else "")
		rows.append({"id": entry.id, "speaker": speaker, "plate": entry.plate,
			"text": body, "portrait": portrait, "rom": entry.rom})
	return rows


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
