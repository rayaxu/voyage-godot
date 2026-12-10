extends SceneTree

const QA := preload("dialogue_map_qa.gd")
const Game := preload("res://joao_opening.gd")
const Story := preload("res://story_zh.gd")
const DATA := preload("res://data/catalina_dialogue.json")
const MAP := preload("res://data/catalina_story_map.json")


func _initialize() -> void:
	var qa := QA.new()
	var game := Game.new()
	game.start_catalina()
	var catalina := game.campaign
	catalina.tip_port = 19
	# 巡检直接按数据键遍历。单独测试由调查步数选出的运行态分支。
	catalina.investigation_step = 5
	qa.verify("catalina", catalina, DATA.data, MAP.data, Vector4i(78, 752, 75, 749), {
		"perot_tavern": {"名称17": "雅法"}, "manor_reward": {"名称17": "雅法"},
	}, {
		"0234": "落水军官", "0775": "居民", "0777": "居民", "0779": "居民", "0780": "居民",
		"0783": "约翰的母亲", "0785": "约翰的母亲", "0786": "约翰的母亲", "0788": "约翰的母亲",
		"0848": "鲁道夫", "0850": "鲁道夫", "0856": "鲁道夫", "0929": "马丁内斯", "0933": "马丁内斯",
	}, {
		"render": game.narrative_text,
		"text_overrides": {
			"0152": "我想想，舰名就叫「反叛号」，\n你看如何？",
			"0153": "反叛号……\n倒真配得上女海盗的旗舰呢。",
		},
	})

	catalina.scene = "foreign_inn"
	catalina.page = 0
	qa.check(game.narrative_text().contains("卡特琳娜·艾兰茨"), "Ali uses Catalina's default full name")
	catalina.player_names = ["伊莎贝尔", "罗哈斯"]
	qa.check(game.narrative_text().contains("伊莎贝尔·罗哈斯"), "Ali uses Catalina's custom full name")
	catalina.scene = "martinez"
	catalina.page = 14
	qa.check(catalina.script_message_id() == "0947" and game.narrative_text().contains("伊莎贝尔·罗哈斯"),
		"the ROM ending uses the custom full name")

	catalina.stage = catalina.SEIZURE
	catalina.scene = "seizure"
	catalina.investigation_step = 0
	catalina.scene_port = 1
	catalina.scene_slot = 3
	catalina.page = catalina.FLAGSHIP_NAMING_PAGE
	qa.check(catalina.script_message_id() == "0151" and game.narrative_text().contains("新名字"),
		"the flagship input stays on the naming prompt")
	catalina.chosen_ship = "海燕号"
	qa.check(game.act("campaign_next") and game.narrative_text().contains("「海燕号」"),
		"the next page proposes the chosen flagship name")
	var reloaded := Game.new()
	reloaded.start_catalina()
	qa.check(reloaded.campaign.restore(catalina.save_state()), "the naming scene restores")
	qa.check(reloaded.act("campaign_next") and reloaded.narrative_text().contains("海燕号……"),
		"the confirmation page uses the saved flagship name")

	catalina.stage = catalina.PEROT_TAVERN
	catalina.scene = ""
	catalina.investigation_step = 0
	catalina.clue_port = 4
	catalina.enter(4, 1, game)
	catalina.page = 11
	var destination: String = catalina.PORTS.data[catalina.tip_port].name
	qa.check(reloaded.campaign.restore(catalina.save_state()), "the port clue scene restores")
	qa.check(reloaded.narrative_text().contains(destination + "港"), "the clue uses the saved destination")
	reloaded.campaign.tip_port = -1
	var missing_port := reloaded.narrative_text()
	qa.check(missing_port.contains("附近港口") and Story.pending_tokens(missing_port).is_empty(),
		"a missing destination uses the legacy dialogue without a raw token")

	catalina.scene = "perot_after"
	catalina.page = 0
	qa.check(catalina.script_message_id() == "0394", "the first investigation uses the search scene")
	catalina.investigation_step = 3
	qa.check(catalina.script_message_id() == "0414", "the later investigation uses the rescue scene")
	catalina.scene = "lisbon_inn"
	catalina.investigation_step = 0
	qa.check(catalina.script_message_id() == "0533", "early inn visits use the waiting scene")
	catalina.scene = "ceuta"
	catalina.investigation_step = 1
	qa.check(catalina.script_message_id() == "0564", "the second Ceuta visit uses the tavern scene")
	qa.finish(self)
