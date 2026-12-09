extends SceneTree

## 中文对白库进 Godot 之后的自检：行数、主角归属、宏替换、名牌拆分。

const Story := preload("res://story_zh.gd")

const EXPECTED := {
	"joao": 1179, "catalina": 948, "otto": 539, "ernst": 250,
	"pietro": 337, "ali": 963, "guild": 235,
}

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
	check(Story.total() == 4451, "the whole script is loaded (%d lines)" % Story.total())
	for captain: String in EXPECTED:
		var count := Story.lines(captain).size()
		check(count == EXPECTED[captain],
			"%s carries %d lines (%d)" % [captain, EXPECTED[captain], count])

	# 文件名互换已按真实主角归类：奥托的文件里装着卡特琳娜的 948 行
	var swapped := Story.lines("catalina")
	check(swapped.size() == 948, "catalina owns the 948-line scenario after the swap")
	var first: Dictionary = swapped[0]
	check(str(first.get("speaker", "")).contains("萨努德")
		or str(first.get("text", "")).contains("萨努德"),
		"the swapped scenario opens on Sanudo (%s)" % str(first.get("speaker", "")))
	check(str(first.get("jp", "")).length() > 0, "each line keeps the Japanese source")
	check(Story.lines("otto").size() == 539, "otto gets the 539-line scenario")

	# 名牌行拆成 plate + text
	var plated := 0
	for line: Dictionary in Story.lines("joao"):
		if not str(line.get("plate", "")).is_empty():
			plated += 1
	check(plated > 0, "name-plate lines are split out (%d)" % plated)

	# 宏替换：把名字填掉之后不该再剩下 {玩家名} / {称呼}
	var unresolved := 0
	var sample := ""
	for line: Dictionary in Story.lines("joao"):
		var text := str(line.get("text", ""))
		var rendered := Story.render(text, "约翰", "法雷尔")
		if rendered.contains("{玩家名}") or rendered.contains("{称呼}"):
			unresolved += 1
		if sample.is_empty() and text.contains("{称呼}"):
			sample = rendered
	check(unresolved == 0, "player name and surname fill in cleanly (%d left)" % unresolved)
	check(not sample.is_empty() and sample.contains("法雷尔"),
		"a rendered line reads naturally (%s)" % sample)

	# MD 剧本表：scenario 字段 / 数组下标 / 行数与索引一致
	var table := Story.scenario_table()
	check(table.size() == 7, "the MD scenario table lists 7 scripts (%d)" % table.size())
	for row: Dictionary in table:
		var captain := str(row.get("id", ""))
		var scenario := int(row.get("scenario", -1))
		var index := int(row.get("array_index", -1))
		check(Story.lines(captain).size() == int(str(row.get("messages", "0-0")).split("-")[1]) + 1,
			"%s spans the messages the table claims" % captain)
		if captain != "guild":
			check(scenario >= 0 and index == scenario + 1,
				"%s sits at array index %d for MD scenario %d" % [captain, index, scenario])

	# 剧情区间表：六位主角全量 62 段，逐段连续、合起来正好覆盖全剧本
	var expected_stages := {"joao": 10, "catalina": 8, "otto": 24, "ernst": 5, "pietro": 6, "ali": 9}
	var total_stages := 0
	var coarse := 0
	for captain: String in expected_stages:
		var rows := Story.stages(captain)
		total_stages += rows.size()
		check(rows.size() == expected_stages[captain],
			"%s carries %d stages (%d)" % [captain, expected_stages[captain], rows.size()])
		var expected_start := 0
		for stage: Dictionary in rows:
			if stage["coarse"]:
				coarse += 1
			check(int(stage["from"]) == expected_start,
				"%s stage %04d starts where the previous ended" % [captain, int(stage["from"])])
			check(stage["order"] == null, "%s stage keeps order empty" % captain)
			expected_start = int(stage["to"]) + 1
		check(expected_start == Story.lines(captain).size(),
			"%s stages cover the whole script (%d of %d)" % [captain, expected_start, Story.lines(captain).size()])
	check(total_stages == 62, "the table holds 62 stages (%d)" % total_stages)
	check(coarse == 45, "the 〔粗分〕 marker is kept on the coarse stages (%d)" % coarse)

	# 抽查：段名确实落在对应消息上
	check(str(Story.stage_at("otto", "0005").get("title", "")).contains("授命"),
		"message 0005 lands in the audience stage")
	check(str(Story.stage_at("otto", "0042").get("title", "")).contains("马修"),
		"message 0042 lands in the Matthew quarrel")
	check(str(Story.stage_at("otto", "0065").get("title", "")).contains("行会"),
		"message 0065 lands in the guild reply")
	check(str(Story.stage_at("joao", "1178").get("title", "")).contains("里斯本"),
		"the last João message lands in the homecoming stage")
	check(Story.stage_at("otto", "0999").is_empty(), "an out-of-range message belongs to no stage")

	print("----")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
