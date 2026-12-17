extends SceneTree

const QA := preload("dialogue_map_qa.gd")
const Game := preload("res://joao_opening.gd")
const DATA := preload("res://data/ernst_dialogue.json")
const MAP := preload("res://data/ernst_story_map.json")


func _initialize() -> void:
	var qa := QA.new()
	var game := Game.new()
	game.start_ernst()
	var ernst := game.ernst
	qa.verify("ernst", ernst, DATA.data, MAP.data, Vector4i(22, 143, 21, 129))

	ernst.scene = "contract"
	ernst.page = 0
	qa.check(game.narrative_text().begins_with("墨卡托") and game.narrative_text().contains("恩斯特"),
		"Mercator greets Ernst by default")
	ernst.player_names = ["海因", "范德尔"]
	qa.check(game.narrative_text().contains("海因"), "Mercator greets the custom given name")
	ernst.page = 17
	var ship_mention := game.narrative_text()
	for page in range(ernst.page, DATA.data["contract"].size()):
		if not game.act("ernst_next"):
			break
	qa.check(not game.ship_name.is_empty() and ship_mention.contains(game.ship_name),
		"the contract mentions the name of the ship it grants")
	ernst.scene = "workshop_hint"
	ernst.page = 0
	qa.check(game.narrative_text().contains("范德尔先生"), "the tavern keeper uses the custom surname")
	ernst.scene = "epilogue"
	ernst.page = 5
	qa.check(game.narrative_text().contains("海因·范德尔"), "the legacy epilogue uses the custom full name")
	qa.finish(self)
