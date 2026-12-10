extends SceneTree

const QA := preload("dialogue_map_qa.gd")
const Game := preload("res://joao_opening.gd")
const Player := preload("res://story_player.gd")
const DATA := preload("res://data/otto_dialogue.json")
const MAP := preload("res://data/otto_opening_map.json")


func _initialize() -> void:
	var qa := QA.new()
	var game := Game.new()
	game.start_otto()
	var otto := game.otto
	var names := {"名称3": "奥尔特加", "名称4": "埃斯特万"}
	qa.verify("otto", otto, DATA.data, MAP.data, Vector4i(54, 410, 48, 386),
		{"full_price": names, "bargain": names}, {
			"0427": "陌生人", "0429": "陌生人", "0431": "陌生人", "0432": "陌生人",
			"0436": "陌生人", "0437": "陌生人", "0442": "陌生人",
		})

	otto.scene = "commission"
	otto.page = 5
	var line := game.narrative_text()
	qa.check(line == Player.narrative("otto", "0005"), "commission page 5 equals story_zh 0005")
	qa.check(line.contains("哦，来得好！\n今日召卿前来"), "the king's opening line wraps in campaign dialogue")
	otto.scene = "bacchus"
	otto.page = 8
	qa.check(otto.text() == Player.narrative("otto", "0154"), "bacchus page 8 equals story_zh 0154")

	for scene: String in ["full_price", "bargain"]:
		otto.scene = scene
		otto.page = 1
		qa.check(otto.text().contains("埃斯特万·奥尔特加"), "%s identifies the gold fleet commander" % scene)
		qa.check(Player.narrative("otto", otto.script_message_id()).contains("埃斯特万·奥尔特加"),
			"the standalone record also identifies the gold fleet commander")
	var countdown := Player.record("otto", "0505", "", "", {}, {"数值12": 7})
	qa.check(str(countdown["text"]).ends_with("还剩7天呢。"), "a supplied countdown renders in the ROM record")
	otto.scene = "deployment"
	otto.page = 0
	qa.check(otto.text() == DATA.data["deployment"][0], "the deployment page retains its sailing instruction")
	otto.scene = "reprimand"
	otto.page = 2
	otto.player_names = ["罗兰", "卡莱尔"]
	qa.check(otto.text().contains("败犬卡莱尔"), "the reprimand uses the custom surname")
	qa.finish(self)
