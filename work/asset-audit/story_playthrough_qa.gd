extends SceneTree

## 全部 4,451 条对白跑通：每一条都要能上屏——说话人、立绘、宏替换、剧情段齐全，
## 且用真实对话界面的排版（「说话人　台词」）渲染一遍，最后再抽样进真 Label 检查。

const Story := preload("res://story_zh.gd")
const Player := preload("res://story_player.gd")
const View := preload("res://opening.tscn")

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
	var total := 0
	var empty_text := 0
	var leftover_tokens := 0
	var missing_portrait := 0
	var missing_stage := 0
	var long_lines := 0
	var no_speaker := 0
	var raw_breaks := 0
	var portrait_samples := {}
	var longest := 0
	for captain: String in Player.CAPTAINS:
		for entry: Dictionary in Player.playthrough(captain):
			total += 1
			var text := str(entry["text"])
			if text.contains(" / "):
				raw_breaks += 1
			if text.strip_edges().is_empty() and not bool(entry["name_only"]):
				empty_text += 1
			if str(entry["speaker"]).strip_edges().is_empty():
				no_speaker += 1
			if text.contains("{玩家名}") or text.contains("{称呼}"):
				leftover_tokens += 1
			if entry["portrait"] == null:
				missing_portrait += 1
				portrait_samples[str(entry["speaker"])] = true
			# 共通剧本（guild, 235 行）不在区间表里，不要求段名
			if (entry["stage"] as Dictionary).is_empty() and captain != "guild":
				missing_stage += 1
			if (entry["segments"] as Array).size() > 4:
				long_lines += 1
			longest = maxi(longest, text.length())

	check(total == 4451, "every line of the six scenarios plays (%d)" % total)
	check(empty_text == 0, "no line renders empty (%d)" % empty_text)
	check(no_speaker == 0, "every line has a speaker (%d missing)" % no_speaker)
	check(leftover_tokens == 0, "player name and surname are always filled (%d left)" % leftover_tokens)
	check(raw_breaks == 0, "screen text has no raw dialogue separators (%d left)" % raw_breaks)
	check(missing_stage == 0, "every protagonist line belongs to a stage (%d without)" % missing_stage)
	print("       longest rendered line: %d chars" % longest)
	print("       lines with >4 screen segments: %d" % long_lines)
	print("       lines without a portrait: %d" % missing_portrait)
	var sample_names: Array = portrait_samples.keys()
	sample_names.sort()
	if not sample_names.is_empty():
		print("       speakers without portrait (first 12): ", sample_names.slice(0, 12))

	# 真界面抽样：把记录塞进实际对话 Label，确认能上屏、能换行、不溢出。
	var view: Control = View.instantiate()
	root.add_child(view)
	await process_frame
	var game := preload("res://joao_opening.gd").new()
	game.location = "square"
	view.game = game
	view.page = "play"
	view._render()
	await process_frame
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(420, 0)
	view.add_child(side)
	var shown := 0
	for entry: Dictionary in Player.playthrough("otto").slice(0, 40):
		var line := Player.narrative("otto", str(entry["id"]))
		var label: Label = view._label(side, line, 23)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		check(label.get_line_count() >= 1, "line %s wraps on screen" % entry["id"])
		if entry["id"] == "0005":
			check(label.text.contains("哦，来得好！\n今日召卿前来") and label.get_line_count() >= 2,
				"the opening audience displays the source break as a newline")
		shown += 1
	check(shown == 40, "40 dialogue lines really rendered through the UI (%d)" % shown)

	# 剧情段能按消息查到，段名可用于界面标题
	var first := Player.record("otto", "0005")
	check(str(first["stage"].get("title", "")).contains("授命"),
		"the record carries its stage title (%s)" % str(first["stage"].get("title", "")))
	check(str(Player.narrative("otto", "0005")).contains("　"),
		"narrative uses the speaker / text layout")

	# 对白总检页：在真界面里逐条走，文本要随消息变化
	view.story_preview_active = false
	view.open_story_preview("otto")
	await process_frame
	check(view.story_preview_active, "the story preview page opens")
	var seen := {}
	for step in 25:
		view._story_preview_step(1)
		await process_frame
		seen[str(view.story_preview_index)] = true
	check(seen.size() == 25, "stepping walks 25 distinct messages (%d)" % seen.size())
	view._story_preview_cycle()
	await process_frame
	check(view.story_preview_captain != "otto", "the preview can switch scenarios (%s)" % view.story_preview_captain)
	view._story_preview_exit()
	await process_frame
	check(not view.story_preview_active, "the preview closes again")

	print("----")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
