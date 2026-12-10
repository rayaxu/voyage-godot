extends RefCounted

const MAP := preload("res://data/guild_court_map.json")
const Story := preload("res://story_zh.gd")
const Player := preload("res://story_player.gd")


static func render(section: String, kind: String, event: String, player: Array,
		values: Dictionary = {}, nation := -1) -> String:
	var entry: Dictionary = MAP.data[section].get(kind, {}).get(event, {})
	if entry.is_empty():
		return ""
	var spans: Array = entry.get("spans", [])
	if entry.has("by_nation"):
		if nation < 0 or nation >= entry.by_nation.size():
			push_error("Guild/court dialogue has no nation for %s.%s" % [kind, event])
			return ""
		spans = [entry.by_nation[nation]]
	var names := {}
	var numbers := {}
	for token: String in entry.get("names", {}):
		names[token] = str(values.get(entry.names[token], ""))
		if names[token].is_empty():
			push_error("Guild/court dialogue %s.%s is missing %s" % [kind, event, token])
			return ""
	for token: String in entry.get("numbers", {}):
		if not values.has(entry.numbers[token]):
			push_error("Guild/court dialogue %s.%s is missing %s" % [kind, event, token])
			return ""
		numbers[token] = int(values[entry.numbers[token]])
	var lines: Array[String] = []
	var previous_speaker := ""
	for span: Array in spans:
		for id in range(int(span[0]), int(span[1]) + 1):
			var message := Story.line("guild", "%04d" % id)
			if message.is_empty():
				push_error("Missing guild dialogue %04d" % id)
				return ""
			# The first 102 messages alternate a nameplate with its spoken line.
			if str(message.text).is_empty():
				continue
			var speaker := str(message.speaker)
			var segments := str(message.text).split(" / ")
			if span.size() == 4:
				segments = segments.slice(int(span[2]), int(span[3]) + 1)
			var body := Story.render("\n".join(segments), str(player[0]), str(player[1]), numbers, names).strip_edges()
			body = body.replace(" / ", "\n")
			if body.is_empty() or not Story.pending_tokens(body).is_empty():
				push_error("Invalid guild dialogue after rendering %04d" % id)
				return ""
			lines.append(body if speaker == previous_speaker else "%s　%s" % [speaker, body])
			previous_speaker = speaker
	return "\n".join(lines)
