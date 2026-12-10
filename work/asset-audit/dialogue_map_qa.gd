extends RefCounted

const Story := preload("res://story_zh.gd")
const Player := preload("res://story_player.gd")

var failures := 0


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)


func verify(captain: String, flow, legacy: Dictionary, mapping: Dictionary, expected: Vector4i,
		scene_names: Dictionary = {}, speaker_aliases: Dictionary = {}, context: Dictionary = {}) -> void:
	var scenes: Dictionary = mapping["scenes"]
	var fallbacks: Dictionary = mapping["fallbacks"]
	var render: Callable = context.get("render", Callable(flow, "text"))
	var scene_numbers: Dictionary = context.get("scene_numbers", {})
	var text_overrides: Dictionary = context.get("text_overrides", {})
	var inline_plates: Array = mapping.get("inline_plates", [])
	check(mapping["captain"] == captain and scenes.size() == legacy.size() and legacy.size() == expected.x,
		"%s has entries for all %d scenes" % [captain, expected.x])
	var pages_total := 0
	var mapped_pages := 0
	var mapped_scenes := 0
	var documented := 0
	for scene: String in legacy:
		var rows: Array = legacy[scene]
		var spans: Array = scenes.get(scene, [])
		pages_total += rows.size()
		check(spans.size() == rows.size(), "%s has %d page entries" % [scene, rows.size()])
		if spans.size() != rows.size():
			continue
		var scene_mapped := 0
		var legacy_pages := []
		flow.scene = scene
		for page in rows.size():
			flow.page = page
			var shown: String = render.call()
			var label := "%s[%d]" % [scene, page]
			if shown.strip_edges().is_empty() or shown.contains(" / ") or not Story.pending_tokens(shown).is_empty():
				check(false, "%s must have visible text without raw separators or macros" % label)
			var span: Array = spans[page]
			if span.is_empty():
				legacy_pages.append(page)
				if not flow.script_message_id().is_empty() or shown != rows[page]:
					check(false, "%s must retain its original text" % label)
				continue
			scene_mapped += 1
			var first_id := "%04d" % int(span[0])
			if flow.script_message_id() != first_id or not _matches_span(captain, span, shown,
					scene_names.get(scene, {}), speaker_aliases.get(first_id, ""),
					scene_numbers.get(scene, {}), text_overrides, inline_plates):
				check(false, "%s did not show its source messages %s" % [label, str(span)])
		mapped_pages += scene_mapped
		if scene_mapped > 0:
			mapped_scenes += 1
		if not legacy_pages.is_empty():
			var notes: Dictionary = fallbacks.get(scene, {})
			var noted_pages := PackedInt32Array(notes.get("pages", []))
			check(PackedInt32Array(legacy_pages) == noted_pages and not str(notes.get("reason", "")).is_empty(),
				"%s documents every legacy page" % scene)
			documented += 1
	check(documented == fallbacks.size(), "every fallback note corresponds to a legacy page")
	check(pages_total == expected.y and mapped_scenes == expected.z and mapped_pages == expected.w,
		"%d/%d scenes and %d/%d pages use story_zh" % [mapped_scenes, expected.x, mapped_pages, pages_total])


func _matches_span(captain: String, span: Array, shown: String, names: Dictionary, alias: String,
		numbers: Dictionary, text_overrides: Dictionary, inline_plates: Array) -> bool:
	var first := int(span[0])
	var last := int(span[1])
	if span.size() > 4 or first < 0 or last < first or last >= Story.lines(captain).size():
		return false
	var offset := 0
	for id in range(first, last + 1):
		var message := "%04d" % id
		var line := Player.record(captain, message, "", "", names, numbers)
		if line.is_empty():
			return false
		var content := str(line["plate"] if line["name_only"] else line["text"])
		if span.size() == 3:
			var paragraphs := content.split("\n\n")
			var part := int(span[2])
			if first != last or part < 0 or part >= paragraphs.size():
				return false
			content = paragraphs[part]
		elif span.size() == 4:
			var segments: PackedStringArray = line["segments"]
			var begin := int(span[2])
			var end := int(span[3])
			if first != last or begin < 0 or end < begin or end >= segments.size():
				return false
			content = "\n".join(segments.slice(begin, end + 1)).strip_edges()
		if id in inline_plates:
			content = "%s\n%s" % [line["plate"], content]
		content = text_overrides.get(message, content)
		if id == first:
			var speaker := str(line["speaker"]) if alias.is_empty() else alias
			if not shown.begins_with(content if line["name_only"] else speaker + "　"):
				return false
		var at := shown.find(content, offset)
		if content.is_empty() or at < 0:
			return false
		offset = at + content.length()
	return true


func finish(tree: SceneTree) -> void:
	print("----")
	print("FAILURES: ", failures)
	tree.quit(1 if failures > 0 else 0)
