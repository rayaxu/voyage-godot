extends SceneTree

const QA := preload("dialogue_map_qa.gd")
const Game := preload("res://joao_opening.gd")
const Story := preload("res://story_zh.gd")
const DATA := preload("res://data/pietro_dialogue.json")
const MAP := preload("res://data/pietro_story_map.json")


func _initialize() -> void:
	var qa := QA.new()
	var game := Game.new()
	game.start_pietro()
	var pietro := game.pietro
	pietro.stage = pietro.GUARDIAN
	pietro.fortune_port = 19
	pietro.guardian_port = 76
	pietro.rescue_port = 54
	qa.verify("pietro", pietro, DATA.data, MAP.data, Vector4i(30, 223, 26, 201), {
		"rumor": {"名称19": "雅法"}, "fortune": {"名称19": "巴士拉"},
		"guardian": {"名称19": "雅法"}, "rescue": {"名称1": "马拉开波"},
	}, {"0272": "老人", "0274": "老人"})

	pietro.scene = "rescue"
	pietro.page = 7
	qa.check(game.narrative_text().contains("皮耶特罗·康迪"), "the rescue uses the default full name")
	pietro.player_names = ["马特奥", "罗西"]
	qa.check(game.narrative_text().contains("马特奥·罗西"), "the rescue uses the custom full name")

	pietro.stage = pietro.RESCUE
	pietro.scene = ""
	pietro.page = 0
	pietro.japan_flags = 3
	pietro.rescue_port = 53
	pietro.enter(53, 3, game)
	pietro.page = 5
	var reloaded := Game.new()
	reloaded.start_pietro()
	qa.check(reloaded.pietro.restore(pietro.save_state()), "an in-progress rescue scene restores")
	qa.check(reloaded.narrative_text().contains("里约热内卢港"), "the restored page uses the saved rescue port")

	pietro.scene = "full_bag"
	pietro.page = 0
	pietro.stage = pietro.MEDAL_OFFER
	qa.check(pietro.script_message_id().is_empty() and pietro.text() == DATA.data["full_bag"][0],
		"the medal seller's full-bag branch keeps Camilo's warning")
	pietro.scene = "rumor"
	pietro.page = 3
	pietro.fortune_port = -1
	var missing_port := pietro.text()
	qa.check(missing_port.contains("附近港口") and Story.pending_tokens(missing_port).is_empty(),
		"a missing port uses the legacy line without exposing a token")
	qa.finish(self)
