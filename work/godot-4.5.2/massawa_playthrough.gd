extends "joao_third_pursuit_playthrough.gd"

const Massawa = preload("res://joao_massawa.gd")

var passages: Dictionary


func _run() -> void:
	save_directory = OS.get_environment("VOYAGE_TEST_SLOT_DIR")
	if save_directory.is_empty():
		printerr("An isolated VOYAGE_TEST_SLOT_DIR is required")
		quit(1)
		return
	var route_file: String = get_script().resource_path.get_base_dir().path_join("massawa_helm.json")
	passages = JSON.parse_string(FileAccess.get_file_as_string(route_file))
	_open()
	var segment := OS.get_environment("VOYAGE_MASSAWA_TEST_SEGMENT")
	match segment:
		"catalina":
			catalina_from_expedition()
		"cape":
			cape_from_madeira()
		"lisbon":
			lisbon_from_aden()
		"massawa-berth":
			check_story_port("aden-massawa", "massawa")
		"basra-berth":
			check_story_port("aden-basra", "basra")
		"istanbul-berth":
			check_story_port("lisbon-istanbul", "istanbul")
		"al-approach":
			madeira_for_al()
		"carlotta-approach":
			lisbon_for_carlotta()
		"safa-approach":
			basra_for_safa()
		"al-report-approach":
			istanbul_for_al()
		"massawa-tip-approach":
			madeira_for_massawa_tip()
		"massawa-palace-approach":
			massawa_for_palace()
		"massawa-direct-temple":
			massawa_for_palace(false)
		"pietro-approach":
			lisbon_for_pietro()
		"massawa-return":
			massawa_for_return()
		"massawa-siege":
			massawa_for_siege()
		"massawa-ending":
			massawa_ending()
		"massawa-sortie":
			massawa_sortie()
		"massawa-battles":
			massawa_battles()
		_:
			_check(false, "Unknown Massawa segment " + segment)
	print("Massawa ", segment, ": ", errors, " check failures")
	_close()
	quit(1 if errors else 0)


func catalina_from_expedition() -> void:
	_click("继续自动存档")
	_check_pursuit(10, "", 0)
	var earned_fame: int = view.game.adventure_fame
	_check(view.game.location == "bordeaux_room",
		"Resume the expedition at the Bordeaux collector before the third pursuit")
	if errors:
		return
	_click("回到波尔多街头")
	_click("去出港所")
	read_scene("third_pier", 6)
	_check_pursuit(11, "", 0)
	if errors:
		return
	provision()
	depart()
	var departure_pages: int = view.game.pursuit.LINES.third_departure.size()
	for page in departure_pages:
		_check_pursuit(11, "third_departure", page)
		if page == departure_pages - 1:
			seed(20261201)
		_click("继续")
	_check_pursuit(12, "", 0)
	_check_duel()
	if errors:
		return
	save_and_reload()
	_check_pursuit(12, "", 0)
	var money: int = view.game.balance
	var deadline := 4 * 20
	for exchange in deadline:
		if not view.game.pursuit.in_duel():
			if view.game.pursuit.stage != 16:
				break
			_click("机动，与敌舰拉开距离")
			_click("继续")
		var cards := _check_duel()
		if errors:
			return
		cards[_duel_card(true)].pressed.emit()
	_check_pursuit(13, "catalina_win", 0)
	_check(view.game.balance == money + 100 and view.game.piracy_fame == 1500,
		"Catalina victory must grant 100 gold and 500 piracy fame")
	if errors:
		return
	read_scene("catalina_win", 4)
	_click("编入舰队")
	read_scene("catalina_aftermath", 2)
	_check_pursuit(14, "", 0)
	_check(view.game.prize_ship_name == "拉·雷亚尔号", "Expected the captured flagship aboard")
	if errors:
		return
	_click("停靠波尔多")
	_click("去出港所")
	provision()
	if not follow_passage("bordeaux-madeira"):
		return
	_click("去出港所")
	save_and_reload()
	_check(view.game.adventure_fame >= earned_fame and view.game.prize_ship_name == "拉·雷亚尔号",
		"Save lost genuine discoveries or the captured ship")
	print("Catalina complete, ", view.game.adventure_fame, " adventure fame, ", view.game.sailors, " sailors")


func cape_from_madeira() -> void:
	_click("读取即时存档")
	_check(view.game.location == "madeira_room" and view.game.pursuit.stage == 14,
		"Begin at Madeira port office after the Catalina victory")
	if errors:
		return
	if not follow_passage("madeira-aden"):
		return
	_check(view.game.regional_id == 72, "Arrival at Aden after circling the Cape")
	_check(view.game.sailors == 3, "Did not retain the entire expedition crew")
	save_and_reload()
	_check(view.game.regional_id == 72 and view.game.prize_ship_name == "拉·雷亚尔号",
		"Cape checkpoint did not preserve Aden and the prize ship")


func lisbon_from_aden() -> void:
	_click("读取即时存档")
	_check(view.game.regional_id == 72 and view.game.pursuit.stage == 14,
		"Begin at Aden after the Catalina victory")
	if errors or not follow_passage("aden-lisbon"):
		return
	_check(view.game.location == "pier" and view.game.sailors == 3, "Return to Lisbon with the crew")
	save_and_reload()


func madeira_for_al() -> void:
	_click("读取即时存档")
	_check(view.game.location == "madeira_room" and view.game.pursuit.stage == 14,
		"Begin at Madeira port office after the Catalina victory")
	if errors:
		return
	var day: int = view.game.to_save().sea_days
	_click("回到马德拉街头")
	_click("去酒馆")
	if not view.game.facility_open(1):
		_click("等到开门")
	_check(view.game.to_save().sea_days == day, "Al's first request needs no additional sea day")
	finish_massawa_scene(Massawa.AL_REQUEST, "al_request")
	save_and_reload()


func lisbon_for_carlotta() -> void:
	_click("读取即时存档")
	_check(view.game.location == "madeira_room", "The previous scene ends in a Madeira facility")
	if errors:
		return
	_click("回到马德拉街头")
	_click("去出港所")
	if not follow_passage("madeira-lisbon"):
		return
	_click("回到港区")
	_click("去红鲸亭")
	if not view.game.Seville.is_open(1, view.game.seville_tick):
		_click("等到开门")
	finish_massawa_scene(Massawa.LISBON_TAVERN, "carlotta")
	save_and_reload()


func basra_for_safa() -> void:
	_click("读取即时存档")
	_check(view.game.location == "inn", "Depart Lisbon after visiting Carlotta")
	if errors:
		return
	_click("回到港区")
	_click("去出港所")
	if not follow_passage("lisbon-aden") or not follow_passage("aden-basra"):
		return
	_click("去酒馆")
	if not view.game.facility_open(1):
		_click("等到开门")
	finish_massawa_scene(Massawa.BASRA_TAVERN, "safa")
	save_and_reload()


func istanbul_for_al() -> void:
	_click("读取即时存档")
	_check(view.game.location in ["basra", "basra_room"], "Depart Basra after visiting Safa")
	if errors:
		return
	if view.game.location == "basra_room":
		_click("回到巴士拉街头")
	_click("去出港所")
	if not follow_passage("basra-aden") or not follow_passage("aden-lisbon") or not follow_passage("lisbon-istanbul"):
		return
	_click("去酒馆")
	if not view.game.facility_open(1):
		_click("等到开门")
	finish_massawa_scene(Massawa.ISTANBUL_TAVERN, "salim")
	if errors:
		return
	_click("回到伊斯坦布尔街头")
	_click("去旅馆")
	finish_massawa_scene(Massawa.ISTANBUL_LODGE, "al_report")
	save_and_reload()


func madeira_for_massawa_tip() -> void:
	_click("读取即时存档")
	_check(view.game.location == "istanbul_room", "Leave Istanbul after reporting about Safa")
	if errors:
		return
	_click("回到伊斯坦布尔街头")
	_click("去出港所")
	_check(view.game.massawa.stage == Massawa.AL_TIP and view.game.massawa.scene.is_empty()
		and not view.game.massawa.al_tip_armed,
		"Madeira tip must wait for at least five midnights after the prior short crossing")
	var day: int = view.game.to_save().sea_days
	if errors: return
	if view.game.adventure_fame < Massawa.FAME_REQUIRED:
		if not report_indian_ocean_findings(): return
		if not follow_passage("bordeaux-madeira"): return
	elif not follow_passage("istanbul-madeira-direct"): return
	_check(view.game.to_save().sea_days - day >= 5, "Five consecutive midnights to Madeira")
	_check(view.game.adventure_fame >= 16000, "Earn 16,000 expedition fame")
	_click("去出港所")
	finish_massawa_scene(Massawa.AL_TIP, "al_tip")
	save_and_reload()


func report_indian_ocean_findings() -> bool:
	var path: String = get_script().resource_path.get_base_dir().path_join("joao_indian_ocean_reports.json")
	var legs: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	for leg: Dictionary in legs:
		if not view.game.is_at_sea():
			if not view.game.at_supply_pier(): _click("去出港所")
			provision()
			depart()
		if errors or not travel(leg.points): return false
		var id := int(leg.id)
		var ledger = view.game.discoveries
		if id >= ledger.FIRST_VILLAGE_ID:
			if not ledger.has_finding(id) and not ledger.site_locked(ledger.VILLAGES.data[id - ledger.FIRST_VILLAGE_ID]):
				search_pursuit_site(id)
		else:
			_click("停靠" + str(ledger.PORTS.data[id].name))
		if errors: return false
	_click("去收藏家宅邸")
	var expected := pursuit_report_fame()
	for report: Dictionary in view.game.discoveries.pending_reports():
		_click("报告发现 · " + str(report.finding))
	_check(view.game.adventure_fame == expected and expected >= Massawa.FAME_REQUIRED,
		"The Bordeaux collector credits the discoveries and unlocks sufficient fame")
	print("Indian Ocean reports settled at ", view.game.adventure_fame, " adventure fame")
	_click("回到波尔多街头")
	return not errors


func massawa_for_palace(read_tavern_tip := true) -> void:
	_click("读取即时存档")
	_check(view.game.location == "madeira_room", "Continue from Madeira toward Massawa")
	if errors or not follow_passage("madeira-aden") or not follow_passage("aden-massawa"):
		return
	_check(view.game.location == "massawa" and is_instance_valid(view.street) and view.street._map != null,
		"Enter the walkable Massawa town")
	if errors:
		return
	if read_tavern_tip:
		_click("去酒馆")
		if not view.game.facility_open(1):
			_click("等到开门")
		finish_massawa_scene(Massawa.MASSAWA_ARRIVAL, "arrival")
		if errors:
			return
		_click("回到马萨瓦街头")
	_click("去" + str(view.game.facility_name(10)))
	if not view.game.facility_open(10):
		_click("等到开门")
	finish_massawa_scene(Massawa.MASSAWA_TEMPLE, "temple")
	if errors:
		return
	if view.game.location == "massawa_room":
		_click("回到马萨瓦街头")
	_click("去" + str(view.game.facility_name(7)))
	hear_audience(Massawa.FIRST_AUDIENCE, "audience")
	if errors:
		return
	if view.game.location == "massawa_room":
		_click("回到马萨瓦街头")
	_click("去酒馆")
	if not view.game.facility_open(1):
		_click("等到开门")
	finish_massawa_scene(Massawa.PIETRO_PLAN, "pietro_plan")
	save_and_reload()


func lisbon_for_pietro() -> void:
	_click("读取即时存档")
	_check(view.game.location in ["massawa", "massawa_room"], "Leave Massawa after planning the Staff search")
	if errors:
		return
	if view.game.location == "massawa_room":
		_click("回到马萨瓦街头")
	_click("去出港所")
	if not follow_passage("massawa-aden") or not follow_passage("aden-lisbon"):
		return
	_click("回到港区")
	_click("回宅邸")
	finish_massawa_scene(Massawa.PIETRO_REQUEST, "pietro_request")
	save_and_reload()


func massawa_for_return() -> void:
	_click("读取即时存档")
	_check(view.game.location in ["home", "square"], "Leave Lisbon after asking Pietro for help")
	if errors:
		return
	if view.game.location == "home":
		_click("回到港区")
	_click("去出港所")
	if not follow_passage("lisbon-aden") or not follow_passage("aden-massawa"):
		return
	_check(view.game.massawa.massawa_return_month < 0, "Docking alone must not start the siege calendar")
	_click("去出港所")
	_check(view.game.massawa.massawa_return_month >= 0 and view.game.massawa.scene.is_empty(),
		"The first ordinary facility visit latches the month before any royal audience")
	save_and_reload()


func massawa_for_siege() -> void:
	_click("读取即时存档")
	_check(view.game.massawa.stage == Massawa.RETURN_AUDIENCE and view.game.at_supply_pier(),
		"Wait in Massawa after starting the siege calendar at the port office")
	if errors:
		return
	_check(view.game.massawa.scene.is_empty(), "Siege must stay dormant before the next month's eleventh day")
	provision()
	depart()
	var outbound: Array = passages["massawa-aden"][0].points
	var inbound: Array = passages["aden-massawa"][0].points
	var earliest_month: int = view.game.massawa.massawa_return_month + 1
	for loop in 20:
		if not travel(outbound) or not travel(inbound):
			return
		var date: Vector3i = view.game.calendar_date(view.game.to_save().bank_elapsed_days)
		if view.game.massawa.month_index(date.x, date.y) >= earliest_month and date.z >= 11:
			print("Siege clock reached ", date, " after ", loop + 1, " open-water loops")
			break
	_click("停靠马萨瓦")
	_click("去出港所")
	_check(view.game.massawa.stage == Massawa.RETURN_AUDIENCE and view.game.massawa.scene.is_empty(),
		"On the eligible date the port office remains quiet until revisiting the king")
	if errors:
		return
	print("Eligible-date port office was quiet before the return audience")
	_click("回到马萨瓦街头")
	_click("去" + str(view.game.facility_name(7)))
	hear_audience(Massawa.RETURN_AUDIENCE, "return_audience")
	_check(view.game.location == "massawa", "The eligible return audience must end on the street")
	if errors:
		return
	_click("去出港所")
	finish_massawa_scene(Massawa.SIEGE_RUMOR, "siege_rumor")
	if errors:
		return
	_click("回到马萨瓦街头")
	_click("去" + str(view.game.facility_name(7)))
	hear_audience(Massawa.DEFENSE_AUDIENCE, "defense_audience")
	if errors:
		return
	_check(view.game.location == "massawa", "War council must end on the street")
	_click("去出港所")
	finish_massawa_scene(Massawa.CATALINA_TRUCE, "truce")
	save_and_reload()


func massawa_sortie() -> void:
	_click("读取即时存档")
	_check(view.game.massawa.stage == Massawa.READY_FOR_BATTLE and view.game.at_supply_pier(),
		"Expected Massawa's defended departure")
	if errors:
		return
	provision()
	depart()
	_check(view.game.massawa.stage == Massawa.BATTLE and view.game.is_at_sea(),
		"The promised defense must start out of Massawa")
	if errors:
		return
	sail_to_encounter("sea_sortie")
	finish_massawa_scene(Massawa.BATTLE, "sea_sortie")
	if errors:
		return
	save_and_reload()
	_check(view.game.massawa.is_battle() and view.game.massawa.battles_completed == 0,
		"Cold load must restore the first tactical fight")
	print("Massawa defensive sortie reached the first tactical encounter")


func sail_to_encounter(expected: String) -> void:
	var helm: Sea = view.sea
	var target: Vector2 = helm.defense_target()
	_check(target.is_finite(), "An opposing fleet must be present on the sea chart")
	var points: Array = passages["massawa-fleet"][0].points if expected == "sea_sortie" else [[target.x, target.y]]
	if errors or not travel(points):
		return
	_check(helm._ship.distance_to(target) <= 2.5, "Get within engagement range of the opposing fleet")
	if errors:
		return
	_click("与奥斯曼舰队接战")
	_check(view.game.massawa.scene == expected, "Expected an offshore encounter: " + expected)

func massawa_battles() -> void:
	_click("读取即时存档")
	_check(view.game.massawa.is_battle() and view.game.massawa.battles_completed == 0,
		"Cold load must restore tactical fight 1 with zero outcomes")
	if errors:
		return
	retreat_from_battle()
	_check(view.game.massawa.stage == Massawa.BATTLE and view.game.massawa.battles_completed == 1,
		"Disengaging from the first combat must activate the second fleet")
	if errors:
		return
	sail_to_encounter("fleet_support")
	finish_massawa_scene(Massawa.BATTLE, "fleet_support")
	if errors:
		return
	save_and_reload()
	_check(view.game.massawa.is_battle() and view.game.massawa.battles_completed == 1,
		"Cold load must restore tactical fight 2 and the first outcome")
	if errors:
		return
	retreat_from_battle()
	_check(view.game.massawa.stage == Massawa.PIETRO_DELIVERY and view.game.massawa.battles_completed == 2,
		"Two valid tactical outcomes must make Pietro's return available")
	if errors:
		return
	if not travel(passages["fleet-massawa"][0].points):
		return
	save_and_reload()


func retreat_from_battle() -> void:
	var completed: int = view.game.massawa.battles_completed
	view._act("massawa_retreat")
	_check(view.game.massawa.is_battle() and view.game.massawa.battles_completed == completed,
		"Retreat must be rejected before reaching the battle edge")
	if errors:
		return
	for step in 4:
		_click("驶向战场边缘")
		if step == 1: save_and_reload()
		_check(view.game.massawa.edge_steps_remaining == 3 - step, "Retain tactical distance after maneuver")
		if step < 3:
			_check(not view.game.act("massawa_retreat"), "Cannot withdraw from the interior")
	save_and_reload()
	_check(view.game.massawa.is_battle() and view.game.massawa.at_battle_edge,
		"Save must retain the tactical movement to the edge")
	if errors:
		return
	_click("下令撤退")
	print("Tactical encounter ", completed + 1, ": four maneuvers, out-of-range retreat rejected, edge restored, retreat accepted")

func massawa_ending() -> void:
	_click("读取即时存档")
	_check(view.game.massawa.stage == Massawa.PIETRO_DELIVERY and view.game.massawa.battles_completed == 2,
		"Both encounters must be resolved before Pietro returns")
	if errors:
		return
	var opening_fame: int = view.game.adventure_fame
	var opening_piracy: int = view.game.piracy_fame
	if view.game.is_at_sea():
		_click("停靠马萨瓦")
	if view.game.massawa.scene.is_empty() and view.game.location == "massawa":
		_click("去出港所")
	finish_massawa_scene(Massawa.PIETRO_DELIVERY, "delivery")
	_check("圣者之杖" in view.game.inventory, "Pietro must hand over the Holy Staff")
	if errors:
		return
	save_and_reload()
	_check(view.game.inventory.count("圣者之杖") == 1, "Restore exactly one Holy Staff")
	if view.game.location == "massawa_room":
		_click("回到马萨瓦街头")
	_click("去" + str(view.game.facility_name(7)))
	hear_audience(Massawa.CORONATION, "coronation")
	_check(view.game.inventory.count("王家宝冠") == 1 and "圣者之杖" not in view.game.inventory,
		"Giving the staff to the king must award one Royal Crown")
	_check(view.game.adventure_fame == opening_fame + 5000 and view.game.massawa_restored(),
		"Restoring Aksum must award 5,000 adventure fame and activate the restored port")
	if errors:
		return
	if view.game.location == "massawa_room":
		_click("回到马萨瓦街头")
	_click("去出港所")
	finish_massawa_scene(Massawa.FAREWELL, "farewell")
	if errors:
		return
	save_and_reload()
	var final_save: Dictionary = view.game.to_save()
	_check(view.game.massawa.stage == Massawa.COMPLETE and view.game.massawa.battles_completed == 2,
		"Ending and encounters must survive loading")
	_check(view.game.inventory.count("王家宝冠") == 1 and view.game.adventure_fame == opening_fame + 5000,
		"Final save must preserve the reward without awarding it twice")
	_check(view.game.crown.stage == 6 and view.game.pursuit.stage == 14 and view.game.piracy_fame == opening_piracy
		and view.game.prize_ship_name == "拉·雷亚尔号" and final_save.enrico and final_save.stowaway_step == -2,
		"Final save must preserve earlier stories, captured ship and companions")
	if view.game.location == "massawa":
		_click("去出港所")
	provision()
	_click("离开阿克苏姆")
	if not view.game.is_at_sea():
		_click("确认出港")
	_check(view.game.is_at_sea() and view.sea.restored_aksum, "The sea chart must show restored Aksum")
	if errors:
		return
	_click("停靠阿克苏姆")
	_check(view.game.location == "massawa" and view.game.massawa.stage == Massawa.COMPLETE,
		"Docking in restored Aksum must retain the ending")
	save_and_reload()
	print("Massawa completed, adventure fame ", view.game.adventure_fame, ", piracy fame ", view.game.piracy_fame,
		", awards ", view.game.inventory, ", crew ", view.game.sailors)


func hear_audience(stage: int, scene: String) -> void:
	if view.game.massawa.scene.is_empty():
		_click("上前觐见国王")
	finish_massawa_scene(stage, scene)


func finish_massawa_scene(stage: int, scene: String) -> void:
	var count: int = Massawa.LINES[scene].size()
	for page in count:
		var story = view.game.massawa
		_check(story.stage == stage and story.scene == scene and story.page == page,
			"Expected Massawa stage %d scene %s page %d, got %s" % [stage, scene, page, story.save_state()])
		if errors:
			return
		if page == mini(count - 1, 2):
			var saved: Dictionary = story.save_state()
			save_and_reload()
			_check(view.game.massawa.save_state() == saved, "Cold load changed " + scene)
		_click("继续")
	if stage == Massawa.BATTLE:
		_check(view.game.massawa.is_battle(), "The dialogue must enable tactical battle")
	elif stage != Massawa.LOST:
		_check(view.game.massawa.stage == stage + 1 and view.game.massawa.scene.is_empty(),
			"Finishing " + scene + " must advance its flag once")
	print("Completed ", scene, " in ", count, " pages; ", view.game.massawa.save_state())


func check_story_port(passage: String, port_location: String) -> void:
	_click("读取即时存档")
	if errors or not follow_passage(passage):
		return
	_check(view.game.location == port_location, "Expected the streets of " + port_location)
	if port_location == "massawa":
		_check(is_instance_valid(view.street) and view.street._map != null
			and view.street.walkable(view.street.cell), "Expected a walkable native Massawa map")
	if errors:
		return
	_click("去出港所")
	_check(view.game.at_supply_pier(), "Expected a supply counter in " + port_location)
	if errors:
		return
	save_and_reload()
	_check(view.game.location == port_location + "_room" and view.game.at_supply_pier(),
		"Cold load must restore the " + port_location + " port office")


func follow_passage(passage: String) -> bool:
	var legs: Array = passages[passage]
	for index in legs.size():
		var leg: Dictionary = legs[index]
		var id := int(leg.id)
		var site: Dictionary = view.game.discoveries.PORTS.data[id]
		if not view.game.at_supply_pier(): _click("去出港所")
		_check(view.game.at_supply_pier(), "Expected provisions at passage start")
		if errors:
			return false
		provision()
		var origin: int = view.game.current_port_id()
		depart()
		for route: Array in passages.values():
			var found := false
			for stop: Dictionary in route:
				if int(stop.id) != origin: continue
				var start: Array = stop.points.back()
				var anchor: Vector2 = view.game.Harbors.berth(origin)
				if not travel([[anchor.x, start[1]], start]): return false
				found = true
				break
			if found: break
		if not travel(leg.points):
			return false
		var berth: Vector2 = view.game.Harbors.berth(id)
		var old: Array = leg.points.back()
		if not travel([[berth.x, old[1]], [berth.x, berth.y]]): return false
		_click("停靠" + str(site.name))
		_check(view.game.water > 0 and view.game.food > 0, "Ran out of provisions before port %d" % id)
		print(passage, " dock ", id, " ", site.name, ", sea day ", view.game.to_save().sea_days,
			", crew ", view.game.sailors, ", water ", view.game.water, ", food ", view.game.food)
		if errors:
			return false
		if index + 1 < legs.size() and not view.game.at_supply_pier():
			_click("去出港所")
	return not errors


func save_and_reload() -> void:
	_click("即时存档")
	_click("回标题")
	_close()
	_open()
	_click("读取即时存档")



