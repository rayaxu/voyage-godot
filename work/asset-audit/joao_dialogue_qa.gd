extends SceneTree

const QA := preload("dialogue_map_qa.gd")
const Game := preload("res://joao_opening.gd")
const Dialogue := preload("res://joao_dialogue.gd")
const Story := preload("res://story_zh.gd")
const MAP := preload("res://data/joao_story_map.json")
const CUSTOM_NAMES := ["若昂", "席尔瓦"]


class OpeningFlow:
	const PAGE_FIELDS := {"missing": "tavern_page", "farewell": "farewell_page", "mother": "mother_page"}
	const GIFT_ACTIONS := {
		"church_accept": "accept_gift", "church_donate": "donate_gift", "church_decline": "decline_gift",
	}
	const LOCATIONS := {
		"yard_offer": "yard", "yard_delivered": "yard",
		"church_recruit": "church", "church_gift": "church", "church_joined": "church",
		"church_completed": "church", "market_no_ship": "market", "shop_rapier": "shop",
		"inn_mother": "inn", "inn_present": "inn",
		"home_invitation": "home", "home_done": "home", "home_closed": "home",
		"pier_crown": "pier", "pier_no_ship": "pier", "pier_no_enrico": "pier",
		"pier_after_nagasaki": "pier", "pier_no_cash": "pier", "pier_ready": "pier",
		"bordeaux_inn": "bordeaux_room", "seville_manor": "seville_room",
	}

	var scene := ""
	var page := 0
	var player_names: Array = Dialogue.DEFAULT_NAMES


	func text() -> String:
		var game := Game.new()
		game.player_names = player_names.duplicate()
		if scene == "church_first_visit":
			# opening_view plays these spans directly, before recruiting Enrico.
			return Dialogue.text("opening", scene, page, "", player_names)
		if scene == "stowaway":
			game.location = "sea"
			game._stowaway_step = page
			if game.sea_event_portrait() != Game.STOWAWAY_LINES[page][1]:
				return ""
			return "%s　%s" % [game.sea_event_speaker(), game.sea_event_text()]
		if PAGE_FIELDS.has(scene):
			game.set(PAGE_FIELDS[scene], page)
			return game.narrative_text()
		if GIFT_ACTIONS.has(scene):
			game.location = "church"
			game._enrico = true
			game._second_church_visit = true
			return game.last_receipt if game.act(GIFT_ACTIONS[scene]) else ""
		game.location = LOCATIONS.get(scene, scene)
		game._ship = scene in ["yard_delivered", "pier_no_enrico", "pier_after_nagasaki", "pier_no_cash", "pier_ready"]
		game._enrico = scene in ["church_gift", "church_joined", "pier_no_cash", "pier_ready"]
		game._second_church_visit = scene == "church_gift"
		game._tavern_gift = scene in ["inn_mother", "home_invitation"]
		game._visited_mother = scene == "home_done"
		match scene:
			"pier_after_nagasaki", "church_completed": game.nagasaki.stage = game.Nagasaki.COMPLETE
			"pier_crown": game.crown.stage = 2
			"pier_ready": game.balance = 1000
			"bordeaux_inn":
				game.seville_slot = 4
				game.tavern_seen = true
			"seville_manor": game.seville_slot = 7
		return game.narrative_text()


	func script_message_id() -> String:
		return Dialogue.message_id("opening", scene, page)


func _initialize() -> void:
	var qa := QA.new()
	var game := Game.new()
	var opening := OpeningFlow.new()
	var opening_legacy := {
		"missing": Game.MISSING_LINES, "farewell": Game.FAREWELL_LINES,
		"mother": Game.MOTHER_LINES, "stowaway": [],
	}
	for scene: String in Game.OPENING_PAGES:
		opening_legacy[scene] = [Game.OPENING_PAGES[scene]]
	for row: Array in Game.STOWAWAY_LINES:
		opening_legacy.stowaway.append("%s　%s" % [row[0], row[2]])

	# Each span must resolve to real text, even if a fallback is later added.
	opening_legacy["church_first_visit"] = ["", "", "", "", "", "", "", "", "", ""]
	# Only the prize prompt is dynamic. Verify the original line independently.
	var pursuit_pages: Dictionary = Game.Pursuit.LINES.duplicate(true)
	game.pursuit.scene = "catalina_win"
	game.pursuit.page = 4
	qa.check(game.pursuit.text() == "洛克　要把拉·雷亚尔号编入舰队吗？", "original prize question")
	pursuit_pages.catalina_win[4] = "洛克　没有空余船位或可以任命的船长了。"
	qa.check(game.narrative_text() == pursuit_pages.catalina_win[4], "no officer for a prize")
	game._commissioned = true
	game._enrico = true
	qa.check(game.narrative_text() == "洛克　还能收编 2 艘皇家桨帆船。每艘耐久 60，火炮 30，货舱 260，随船水手 32 名。", "prize prompt reflects available officers")
	game._commissioned = false
	game._enrico = false
	game.pursuit.scene = ""
	game.pursuit.page = 0
	var modules: Dictionary = MAP.data.modules
	var used_messages := {}
	_verify(qa, "opening", opening, opening_legacy, opening.text, opening, Vector4i(34, 118, 22, 106), used_messages)
	_verify(qa, "crown", game.crown, Game.Crown.TEXT.data, game.narrative_text, game, Vector4i(16, 125, 16, 125), used_messages)
	_verify(qa, "pursuit", game.pursuit, pursuit_pages, game.narrative_text, game, Vector4i(14, 66, 11, 57), used_messages)
	_verify(qa, "massawa", game.massawa, Game.Massawa.LINES, game.narrative_text, game, Vector4i(35, 347, 34, 346), used_messages)
	_verify(qa, "nagasaki", game.nagasaki, Game.Nagasaki.LINES, game.narrative_text, game, Vector4i(9, 45, 9, 45), used_messages)
	_verify(qa, "finale", game.finale, Game.Finale.LINES, game.narrative_text, game, Vector4i(30, 244, 23, 207), used_messages)
	qa.check(modules.size() == 6 and Story.lines("joao").size() == 1179 and used_messages.size() == 857,
		"all six modules reference 857 distinct source messages in the 1,179-message catalog")

	opening.player_names = CUSTOM_NAMES
	opening.scene = "mother"
	opening.page = 0
	qa.check(opening.text().contains("席尔瓦公爵夫人") and opening.text().contains("若昂"), "custom duke's wife title")
	opening.page = 3
	qa.check(opening.text().contains("席尔瓦家子弟"), "custom family name in Rocco's dialogue")
	opening.scene = "manor"
	qa.check(opening.text().contains("莱昂·席尔瓦") and opening.text().contains("祭司王约翰王国"),
		"Leon uses the custom surname and Prester John keeps his name")
	opening.scene = "farewell"
	opening.page = 12
	qa.check(opening.text().contains("席尔瓦公爵"), "custom duke's title in the split tavern page")
	game.player_names = CUSTOM_NAMES.duplicate()
	game.finale.scene = "alliance"
	game.finale.page = 3
	qa.check(game.narrative_text().contains("若昂·席尔瓦") and game.narrative_text().contains("席尔瓦公爵家"),
		"the alliance introduction uses the custom full name and title")
	game.finale.scene = "victory"
	game.finale.page = 0
	qa.check(game.narrative_text().contains("席尔瓦家的"), "Martinez uses the custom surname in defeat")
	game.finale.scene = ""
	_verify_staff_delivery(qa, used_messages)
	qa.finish(self)


func _verify(qa, module: String, flow, legacy: Dictionary, render: Callable, owner, expected: Vector4i,
		used_messages: Dictionary) -> void:
	print("## Joao / ", module)
	var data: Dictionary = MAP.data.modules[module]
	var first_speakers := {}
	var default_pages := {}
	for scene: String in data.scenes:
		var aliases: Dictionary = data.get("speaker_aliases", {}).merged(data.get("scene_aliases", {}).get(scene, {}), true)
		flow.scene = scene
		var shown: Array[String] = []
		for page in data.scenes[scene].size():
			flow.page = page
			shown.append(render.call())
			var span: Array = data.scenes[scene][page]
			if span.is_empty():
				continue
			var id := "%04d" % int(span[0])
			var speaker := str(Story.line("joao", id).get("speaker", ""))
			first_speakers[id] = aliases.get(speaker, speaker)
			if scene == "stowaway":
				first_speakers[id] = Game.STOWAWAY_LINES[page][0]
			for message in range(int(span[0]), int(span[1]) + 1):
				used_messages[message] = true
		default_pages[scene] = shown
	qa.verify("joao", flow, legacy, data.merged({"captain": "joao"}), expected, {}, first_speakers, {"render": render})

	owner.player_names = CUSTOM_NAMES.duplicate()
	var failures_before := int(qa.failures)
	for scene: String in data.scenes:
		flow.scene = scene
		for page in data.scenes[scene].size():
			flow.page = page
			var original: String = default_pages[scene][page]
			var custom: String = render.call()
			var span: Array = data.scenes[scene][page]
			var expected_text := original.replace("祭司王约翰", "{祭司王}") \
				.replace("法雷尔", CUSTOM_NAMES[1]).replace("约翰", CUSTOM_NAMES[0]).replace("{祭司王}", "祭司王约翰")
			if not span.is_empty() and original.begins_with("约翰　"):
				expected_text = "约翰" + expected_text.substr(CUSTOM_NAMES[0].length())
			# 约翰也可能在同一页的后续台词中作为固定说话人出现。
			if not span.is_empty():
				expected_text = expected_text.replace("\n若昂　", "\n约翰　")
			if custom != expected_text or custom.strip_edges().is_empty() or custom.contains(" / ") \
					or not Story.pending_tokens(custom).is_empty():
				qa.check(false, "%s/%s[%d] renders custom names and preserves fixed names" % [module, scene, page])
	qa.check(qa.failures == failures_before, "%s renders all %d pages with custom names and no raw tokens" % [module, expected.y])
	owner.player_names = Dialogue.DEFAULT_NAMES.duplicate()
	flow.scene = ""
	flow.page = 0


func _verify_staff_delivery(qa, used_messages: Dictionary) -> void:
	var row := Story.line("joao", "0861")
	qa.check(Story.pending_tokens(row.text) == ["名称3"] and MAP.data.excluded_messages.has("0861")
		and not used_messages.has(861), "0861 is an item-exchange line with no exchange in the implemented delivery")
	var game := Game.new()
	game.location = "massawa_room"
	game.seville_slot = game.Massawa.PIER
	game.seville_tick = 16
	game.pursuit.stage = 14
	game.massawa.stage = game.Massawa.PIETRO_DELIVERY
	game.inventory.append("银发饰")
	game._check_massawa_entry()
	qa.check(game.massawa.scene == "delivery", "the Massawa delivery opens through the game")
	for page in Game.Massawa.LINES.delivery.size():
		qa.check("名称3" not in game.narrative_text() and game.act("massawa_next"),
			"staff delivery advances on page %d" % page)
	qa.check("圣者之杖" in game.inventory and "银发饰" in game.inventory,
		"Pietro delivers the staff and the player's previous item is retained")
