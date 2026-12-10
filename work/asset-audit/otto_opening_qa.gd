extends SceneTree

## 奥托剧本试点：已接入的场景每一页，文字都应来自 data/story_zh.json 的消息编号，
## 而不是 otto_dialogue.json 的旧稿。

const Otto := preload("res://otto_story.gd")
const Player := preload("res://story_player.gd")
const MAP := preload("res://data/otto_opening_map.json")

var failures := 0


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)


func _initialize() -> void:
	_run()


func _run() -> void:
	var otto := Otto.new()
	var scenes: Dictionary = MAP.data["scenes"]
	check(scenes.size() >= 8, "the pilot wires %d scenes" % scenes.size())

	var pages_total := 0
	var mismatched := 0
	var legacy := 0
	var visited: Dictionary = {}
	for name: String in scenes:
		var spans: Array = scenes[name]
		var expected_pages: int = (preload("res://data/otto_dialogue.json").data[name] as Array).size()
		check(spans.size() == expected_pages,
			"%s maps every page (%d of %d)" % [name, spans.size(), expected_pages])
		for index in spans.size():
			pages_total += 1
			otto.scene = name
			otto.page = index
			var shown := otto.text()
			var span: Array = spans[index]
			var id := "%04d" % int(span[0])
			visited[id] = true
			if otto.script_message_id() != id:
				mismatched += 1
				print("      %s[%d] reports %s, expected %s" % [name, index, otto.script_message_id(), id])
			var record := Player.record("otto", id)
			var speaker := str(record.get("speaker", ""))
			if not shown.begins_with(speaker):
				mismatched += 1
				print("      %s[%d] speaker mismatch: %s vs %s" % [name, index, shown.substr(0, 12), speaker])
			var flat := shown.replace(" / ", "")
			var found := false
			for probe in range(int(span[0]), int(span[1]) + 1):
				var body := str(Player.record("otto", "%04d" % probe).get("text", "")).replace(" / ", "")
				if body.length() > 0 and flat.contains(body.substr(0, mini(8, body.length()))):
					found = true
					break
			if not found:
				legacy += 1
				print("      %s[%d] does not match any message in %s" % [name, index, str(span)])
	check(pages_total >= 88, "the pilot covers %d pages" % pages_total)
	check(mismatched == 0, "every page speaks with the message's speaker (%d off)" % mismatched)
	check(legacy == 0, "every page really reads from story_zh (%d still legacy)" % legacy)

	# 未接入的场景仍然走旧稿，不能空
	otto.scene = "reprimand"
	otto.page = 0
	check(not otto.text().is_empty(), "unmapped scenes keep their original text")
	check(otto.script_message_id() == "", "unmapped scenes report no message id")

	# 抽查两条：开篇授命与夺船
	otto.scene = "commission"
	otto.page = 5
	check(otto.text() == Player.narrative("otto", "0005"),
		"commission page 5 equals story_zh 0005")
	otto.scene = "bacchus"
	otto.page = 8
	check(otto.text() == Player.narrative("otto", "0154"),
		"bacchus page 8 equals story_zh 0154")

	print("----")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
