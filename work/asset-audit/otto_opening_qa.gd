extends SceneTree

## 奥托开篇试点：commission / simpleton / pier / matthew* 八个场景的每一页，
## 文字都应该来自 data/story_zh.json 的消息编号，而不是 otto_dialogue.json 的旧稿。

const Otto := preload("res://otto_story.gd")
const Story := preload("res://story_zh.gd")
const Player := preload("res://story_player.gd")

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
	var scenes: Array = preload("res://data/otto_opening_map.json").data["scenes"].keys()
	check(scenes.size() == 8, "the pilot wires 8 opening scenes (%d)" % scenes.size())

	var visited: Dictionary = {}
	var mismatched := 0
	var legacy := 0
	var pages_total := 0
	for name: String in scenes:
		var spans: Array = preload("res://data/otto_opening_map.json").data["scenes"][name]
		for index in spans.size():
			pages_total += 1
			otto.scene = name
			otto.page = index
			var shown := otto.text()
			var span: Array = spans[index]
			var id := "%04d" % int(span[0])
			visited[id] = true
			check(otto.script_message_id() == id,
				"%s[%d] reports message %s" % [name, index, id])
			# 说话人必须和该消息一致
			var record := Player.record("otto", id)
			var speaker := str(record.get("speaker", ""))
			if not shown.begins_with(speaker):
				mismatched += 1
				print("      %s[%d] speaker mismatch: %s vs %s" % [name, index, shown.substr(0, 12), speaker])
			# 正文必须能在该区间里找到对应的中文（不分行）
			var flat := shown.replace(" / ", "")
			var found := false
			for probe in range(int(span[0]), int(span[1]) + 1):
				var body := str(Player.record("otto", "%04d" % probe).get("text", "")).replace(" / ", "")
				if body.length() > 0 and flat.contains(body.substr(0, mini(8, body.length()))):
					found = true
					break
			if not found:
				legacy += 1
	check(pages_total == 55, "the eight scenes hold 55 pages (%d)" % pages_total)
	check(mismatched == 0, "every page speaks with the message's speaker (%d off)" % mismatched)
	check(legacy == 0, "every page really reads from story_zh (%d still legacy)" % legacy)

	# 未接入的场景仍然走旧稿，不能空
	otto.scene = "reprimand"
	otto.page = 0
	var old_text := otto.text()
	check(not old_text.is_empty(), "unmapped scenes keep their original text")
	check(otto.script_message_id() == "", "unmapped scenes report no message id")

	# 覆盖检查：0000–0086 里被试点覆盖到的编号
	var covered := visited.size()
	check(covered >= 40, "the pilot covers %d distinct messages" % covered)

	# 试点文字确实来自译文而不是旧稿：抽一条比对
	otto.scene = "commission"
	otto.page = 5
	var line := otto.text()
	var expected := Player.narrative("otto", "0005")
	check(line == expected, "commission page 5 equals story_zh 0005 (%s)" % line.substr(0, 20))

	print("----")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
