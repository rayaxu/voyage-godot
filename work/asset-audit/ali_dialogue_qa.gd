extends SceneTree

const QA := preload("dialogue_map_qa.gd")
const Game := preload("res://joao_opening.gd")
const Story := preload("res://story_zh.gd")
const DATA := preload("res://data/ali_dialogue.json")
const MAP := preload("res://data/ali_story_map.json")


func _initialize() -> void:
	var qa := QA.new()
	var game := Game.new()
	game.start_ali()
	var ali := game.ali
	var allies := game.economy.allied_port_count(2)
	ali.quotation = 731
	qa.verify("ali", ali, DATA.data, MAP.data, Vector4i(75, 433, 69, 427), {}, {
		"0297": "职员", "0381": "水手", "0325": "萨利姆",
		"0645": "公爵夫人", "0648": "公爵夫人", "0650": "公爵夫人", "0652": "公爵夫人",
		"0654": "公爵夫人", "0657": "公爵夫人", "0660": "公爵夫人", "0662": "公爵夫人",
		"0789": "酒客", "0791": "酒客", "0793": "酒客",
		"0796": "港口居民", "0798": "港口居民", "0800": "港口居民",
		"0802": "港口居民", "0804": "港口居民",
	}, {
		"render": game.narrative_text,
		"scene_numbers": {
			"first_sultan": {"数值16": allies}, "second_sultan": {"数值3": allies},
			"quote": {"数值21": 731}, "quote_firm": {"数值21": 731}, "short_funds": {"数值21": 731},
		},
	})

	ali.scene = "second_sultan"
	ali.page = 0
	qa.check(game.narrative_text().contains("阿里·维赞"), "the audience uses Ali's default full name")
	ali.player_names = ["哈桑", "卡里姆"]
	qa.check(game.narrative_text().contains("哈桑·卡里姆"), "the audience uses Ali's custom full name")
	ali.page = 2
	qa.check(ali.text(57).contains("57座") and ali.text(62).contains("62座"),
		"the second audience renders the supplied alliance count")
	qa.check(Story.pending_tokens(ali.text()).is_empty(), "the audience without an economy context shows no raw slot")
	ali.scene = "first_sultan"
	ali.page = 0
	qa.check(ali.text(23).contains("23座") and ali.text(29).contains("29座"),
		"the first audience renders the supplied alliance count")

	ali.stage = ali.QUOTE
	ali.scene = ""
	game.balance = 2310000
	ali.enter(13, 8, game)
	ali.page = 6
	qa.check(ali.quotation == 731 and game.narrative_text().contains("731块金块"),
		"the Venice quote uses the calculated price")
	var reloaded := Game.new()
	reloaded.start_ali()
	qa.check(reloaded.ali.restore(ali.save_state()), "the quote scene restores")
	qa.check(reloaded.narrative_text().contains("731块金块"), "the quote uses the saved price")

	ali.scene = "bank"
	ali.page = 2
	qa.check(ali.script_message_id() == "0093", "the first credit stays on the withdrawal page")
	ali.page = 10
	qa.check(ali.script_message_id() == "0105" and game.narrative_text().contains("投给您的本钱"),
		"the second credit stays on the private investment page")
	ali.scene = "pietro"
	ali.page = 3
	qa.check(ali.script_message_id() == "0705", "the personal loan uses the ten-bar repayment")
	ali.scene = "pietro_no_loan"
	ali.page = 4
	qa.check(ali.script_message_id() == "0723", "the bank-only loan uses its own repayment branch")
	qa.finish(self)
