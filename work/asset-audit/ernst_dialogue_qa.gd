extends SceneTree

## 恩斯特的对白改成从 data/ernst_dialogue.json 读之后，文本必须一字不差、
## 场景与页数不变，且每个场景都能取到非空台词。

const Ernst := preload("res://ernst_story.gd")
const DATA := preload("res://data/ernst_dialogue.json")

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
	var scenes: Dictionary = DATA.data
	check(scenes.size() == 21, "the JSON carries 21 scenes (%d)" % scenes.size())
	var lines := 0
	var empty := 0
	for name: String in scenes:
		var rows: Array = scenes[name]
		lines += rows.size()
		for row: String in rows:
			if row.strip_edges().is_empty():
				empty += 1
	check(lines == 139, "the JSON carries 139 lines (%d)" % lines)
	check(empty == 0, "no line is empty (%d)" % empty)

	# 通过 ernst_story 取页：接了映射的页要来自 story_zh，其余仍等于 JSON
	var ernst := Ernst.new()
	var mapped_pages := 0
	var legacy_pages := 0
	var mismatched := 0
	var map: Dictionary = preload("res://data/ernst_story_map.json").data.get("scenes", {})
	for name: String in scenes:
		var rows: Array = scenes[name]
		var spans: Array = map.get(name, [])
		for page in rows.size():
			ernst.scene = name
			ernst.page = page
			var shown := ernst.text()
			if page < spans.size():
				mapped_pages += 1
				var id := "%04d" % int((spans[page] as Array)[0])
				if ernst.script_message_id() != id or not shown.begins_with("墨卡托") and page == 0:
					mismatched += 1
					print("      %s[%d] mapped to %s but showed %s" % [name, page, id, shown.substr(0, 12)])
			else:
				legacy_pages += 1
				if shown != str(rows[page]):
					mismatched += 1
					print("      %s[%d] legacy text changed" % [name, page])
	check(mapped_pages == 26, "26 pages read from story_zh (%d)" % mapped_pages)
	check(legacy_pages == 113, "the other 113 pages keep the JSON text (%d)" % legacy_pages)
	check(mismatched == 0, "no page drifted (%d off)" % mismatched)

	# 抽样：开篇第一句仍是墨卡托的委托
	ernst.scene = "contract"
	ernst.page = 0
	check(ernst.text().begins_with("墨卡托"), "the opening line is still Mercator (%s)" % ernst.text().substr(0, 12))

	print("----")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
