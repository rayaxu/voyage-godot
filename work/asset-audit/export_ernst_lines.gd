extends SceneTree
## 把 ernst_story.gd 里内联的 LINES 导成 data/ernst_dialogue.json，
## 之后恩斯特就能像奥托那样按「场景 + 页」映射到 story_zh 的消息编号。
##
##   godot --headless --path voyage-catalog --script ../work/asset-audit/export_ernst_lines.gd

const Ernst := preload("res://ernst_story.gd")
const OUT := "res://data/ernst_dialogue.json"


func _initialize() -> void:
	var payload := {}
	for scene: String in Ernst.LINES:
		payload[scene] = Ernst.LINES[scene]
	var text := JSON.stringify(payload, "  ", true)
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	if file == null:
		print("FAIL cannot write ", OUT)
		quit(1)
		return
	file.store_string(text)
	file.close()
	var lines := 0
	for scene: String in payload:
		lines += (payload[scene] as Array).size()
	print("scenes %d, lines %d -> %s" % [payload.size(), lines, OUT])
	var probe: Array = payload.get("contract", [])
	print("probe[0] ", str(probe[0]) if probe.size() > 0 else "(missing)")
	quit(0)
