extends "nagasaki_playthrough.gd"

const Ernst = preload("res://ernst_story.gd")
var detours: Dictionary = {}


func _run() -> void:
	save_directory = OS.get_environment("VOYAGE_TEST_SLOT_DIR")
	if save_directory.is_empty():
		printerr("An isolated VOYAGE_TEST_SLOT_DIR is required")
		quit(1)
		return
	var path: String = get_script().resource_path.get_base_dir().path_join("ernst_run_helm.json")
	passages = JSON.parse_string(FileAccess.get_file_as_string(path))
	passages["ocean-survey"] = JSON.parse_string(FileAccess.get_file_as_string(path.get_base_dir().path_join("ernst_ocean_survey.json")))
	passages["ocean-supplement"] = JSON.parse_string(FileAccess.get_file_as_string(path.get_base_dir().path_join("ernst_ocean_supplement.json")))
	passages["african-coast"] = JSON.parse_string(FileAccess.get_file_as_string(path.get_base_dir().path_join("ernst_coast_survey.json")))
	detours = JSON.parse_string(FileAccess.get_file_as_string(path.get_base_dir().path_join("ernst_village_detours.json")))
	_open()
	var segment := OS.get_environment("VOYAGE_ERNST_TEST_SEGMENT")
	match segment:
		"start":
			start_ernst_expedition()
		"first-chart":
			first_chart_report()
		"paula":
			recruit_paula_on_real_fame()
		"atlas":
			reach_atlas_reputation()
		"royal":
			reach_royal_academy()
		"royal-continuation":
			_click("读取即时存档")
			complete_royal_expedition()
		"royal-discoveries":
			_click("读取即时存档")
			survey_american_villages("royal-america")
			if not errors: complete_royal_expedition()
		"academy":
			reach_world_academy()
		"academy-survey":
			_click("读取即时存档")
			complete_world_academy()
		"ocean-survey":
			_click("读取即时存档")
			survey_more_villages("ocean-survey")
			if not errors: complete_world_academy()
		"coast-survey":
			_click("读取即时存档")
			survey_more_villages("african-coast")
			if not errors: complete_world_academy()
		"academy-return":
			_click("读取即时存档")
			finish_academy_survey()
		"zipang":
			reach_zipang()
		"chang-an":
			finish_ernst_in_chang_an()
		_:
			_check(false, "Unknown Ernst segment " + segment)
	print("Ernst ", segment, ": ", errors, " check failures")
	_close()
	quit(1 if errors else 0)


func start_ernst_expedition() -> void:
	_click("新游戏")
	_click("选择恩斯特")
	_check(view.game != null and view.game.captain_id == "ernst", "New-game captain selection chooses Ernst")
	if errors:
		return
	_check(view.game.current_port_id() == Ernst.AMSTERDAM and view.game.balance == 0
		and not view.game.to_save().ship, "Ernst starts in Amsterdam without a ship or gold")
	_click("去酒馆")
	read_ernst_scene("workshop_hint")
	_click("去墨卡托的地图工房")
	read_ernst_scene("contract")
	_check(view.game.balance == 5000 and view.game.ship_name == "墨卡托号" and view.game.sailors == 20,
		"Mercator provides the ship, 5,000 gold and 20 sailors")
	_check(view.game.water == 40 and view.game.food == 40 and view.game.chart.client == Ernst.AMSTERDAM
		and view.game.chart.trained, "Starting contract and supplies")
	_check("斯塔滕" in view.game.crew_names, "Staten joins at the opening")
	if errors:
		return
	_click("去出港所")
	read_ernst_scene("first_pier")
	_check(view.game.ernst.stage == Ernst.SURVEYING and view.game.at_supply_pier(),
		"First pier conversation clears departure")
	save_and_reload()
	_check(view.game.captain_id == "ernst" and view.game.balance == 5000, "Cold save keeps Ernst's captain and funds")


func first_chart_report() -> void:
	_click("读取即时存档")
	_check(view.game.captain_id == "ernst" and view.game.ernst.stage == Ernst.SURVEYING,
		"Start from Ernst's actual opening checkpoint")
	if errors:
		return
	_check(view.game.chart.pending == 0 and view.game.chart.fame == 0, "No geographic report at initial departure")
	if not follow_ernst_passage("first-chart"):
		return
	_check(view.game.chart.pending > 0, "Real North Sea sailing creates pending survey cells")
	report_to_mercator("report")
	_check(view.game.chart.fame > 0 and view.game.ernst.stage == Ernst.SURVEYING,
		"First report awards geographic fame without skipping Paula's threshold")
	save_and_reload()


func recruit_paula_on_real_fame() -> void:
	_click("读取即时存档")
	_check(view.game.captain_id == "ernst" and view.game.ernst.stage == Ernst.SURVEYING,
		"Start after Ernst's measured first map report")
	if errors:
		return
	_click("回到阿姆斯特丹街头")
	_click("去出港所")
	_check(view.game.ernst.scene.is_empty(), "The pier does not recruit Paula below 1,000 fame")
	if errors or not follow_ernst_passage("paula-expedition"):
		return
	report_to_mercator("report")
	if not errors and view.game.adventure_fame < 1000:
		# Some worlds omit the village on the first expedition. Earn the
		# balance by charting the northern route and reporting it in person.
		_click("回到阿姆斯特丹街头")
		_click("去出港所")
		var route: Array = passages["first-chart"].duplicate()
		var outward := [[208,191],[207,191],[207,187],[206,187],[206,41],[282,41]]
		var home := outward.duplicate()
		home.reverse()
		home.append([208,192])
		route.insert(1, {"id": 41, "points": outward + home})
		passages["north-sea-supplement"] = route
		if not follow_ernst_passage("north-sea-supplement"): return
		report_to_mercator("report")
	_check(view.game.adventure_fame >= 1000, "Normal surveys and village reports must reach Paula's gate")
	if errors:
		return
	_click("回到阿姆斯特丹街头")
	_click("去出港所")
	read_ernst_scene("paula")
	_check(view.game.ernst.stage == Ernst.WITH_PAULA and "保拉" in view.game.crew_names
		and "斯塔滕" in view.game.crew_names, "Paula and Staten are aboard together")
	_check(view.game.sailors == 20, "The survey voyage preserves all sailors")
	save_and_reload()
	_check(view.game.ernst.stage == Ernst.WITH_PAULA and "保拉" in view.game.crew_names,
		"Cold load retains Paula's recruitment")
	print("Paula boarded with ", view.game.adventure_fame, " adventure fame")


func reach_atlas_reputation() -> void:
	_click("读取即时存档")
	_check(view.game.ernst.stage == Ernst.WITH_PAULA and view.game.adventure_fame < Ernst.ATLAS_FAME,
		"Resume from the real Paula checkpoint")
	if errors or not follow_ernst_passage("atlas-expedition"):
		return
	report_to_mercator("report_with_paula")
	_check(view.game.adventure_fame >= Ernst.ATLAS_FAME,
		"Real Atlantic and Indian Ocean discoveries reached the atlas threshold")
	if errors:
		print("Atlas voyage fame: ", view.game.adventure_fame)
		return
	_click("回到阿姆斯特丹街头")
	_click("去出港所")
	_check(view.game.ernst.scene.is_empty(), "The home pier does not start the atlas scene")
	if errors or not follow_ernst_passage("atlas-pier"):
		return
	_click("去出港所")
	read_ernst_scene("atlas_reputation")
	_check(view.game.ernst.stage == Ernst.ATLAS_REPUTATION, "A far pier recognizes the atlas")
	save_and_reload()
	print("Atlas reputation at ", view.game.adventure_fame, " adventure fame")


func reach_royal_academy() -> void:
	_click("读取即时存档")
	_check(view.game.ernst.stage == Ernst.ATLAS_REPUTATION and view.game.adventure_fame < Ernst.ACADEMY_FAME,
		"Resume from Madeira after the actual atlas reputation scene")
	if errors or not follow_ernst_passage("royal-america", false):
		return
	report_to_mercator("report")
	if errors:
		return
	_click("回到阿姆斯特丹街头")
	_click("去出港所")
	if not follow_ernst_passage("royal-asia", false):
		return
	report_to_mercator("report")
	print("Royal Academy voyages reached ", view.game.adventure_fame, " adventure fame")
	save_and_reload()
	complete_royal_expedition()


func complete_royal_expedition() -> void:
	_check(view.game.current_port_id() == Ernst.AMSTERDAM and view.game.ernst.stage == Ernst.ATLAS_REPUTATION,
		"Resume the unedited atlas checkpoint in Amsterdam")
	if errors:
		return
	if view.game.adventure_fame < Ernst.ACADEMY_FAME:
		_click("回到阿姆斯特丹街头")
		_click("去出港所")
		if not follow_ernst_passage("royal-more", false):
			return
		report_to_mercator("report")
		print("Southern oceans expedition reached ", view.game.adventure_fame, " adventure fame")
		save_and_reload()
	if view.game.adventure_fame < Ernst.ACADEMY_FAME:
		survey_more_villages("royal-asia")
	if not errors and view.game.adventure_fame < Ernst.ACADEMY_FAME:
		survey_american_villages("royal-america")
	_check(view.game.adventure_fame >= Ernst.ACADEMY_FAME, "Reach the publication threshold solely by discoveries")
	if errors:
		return
	_click("回到阿姆斯特丹街头")
	_click("去出港所")
	if not follow_ernst_passage("atlas-pier", false):
		return
	for attempt in 40:
		_click("去出港所")
		if view.game.ernst.scene == "atlas_publication":
			read_ernst_scene("atlas_publication")
			print("Publication dialogue on far-pier visit ", attempt + 1)
			break
		_click("回到马德拉街头")
		if errors:
			return
	_check(view.game.ernst.stage == Ernst.ROYAL_ACADEMY, "The native-style pier roll publishes the atlas")
	save_and_reload()


func reach_world_academy() -> void:
	_click("读取即时存档")
	_check(view.game.ernst.stage == Ernst.ROYAL_ACADEMY and view.game.adventure_fame < Ernst.ZIPANG_FAME,
		"Resume from the finished atlas publication scene")
	if errors or not follow_ernst_passage("academy-americas", false):
		return
	report_to_mercator("report")
	if errors:
		return
	_click("回到阿姆斯特丹街头")
	_click("去出港所")
	if not follow_ernst_passage("academy-north", false):
		return
	report_to_mercator("report")
	print("World academy voyages reached ", view.game.adventure_fame,
		" adventure fame with ", view.game.chart.surveyed, " surveyed sectors")
	save_and_reload()
	complete_world_academy()


func complete_world_academy() -> void:
	_check(view.game.current_port_id() == Ernst.AMSTERDAM and view.game.ernst.stage == Ernst.ROYAL_ACADEMY,
		"Resume from the geographic report after the academy expedition")
	if errors:
		return
	if view.game.adventure_fame < Ernst.ZIPANG_FAME:
		_click("回到阿姆斯特丹街头")
		_click("去出港所")
		if not follow_ernst_passage("academy-survey", false):
			return
		report_to_mercator("report")
		print("Pacific chart survey reached ", view.game.adventure_fame, " adventure fame after ",
			view.game.chart.surveyed, " surveyed sectors")
		save_and_reload()
	if view.game.adventure_fame < Ernst.ZIPANG_FAME:
		survey_more_villages("academy-north")
	if not errors and view.game.adventure_fame < Ernst.ZIPANG_FAME:
		survey_american_villages("academy-americas")
	if not errors and view.game.adventure_fame < Ernst.ZIPANG_FAME:
		survey_more_villages("ocean-survey")
	if not errors and view.game.adventure_fame < Ernst.ZIPANG_FAME:
		survey_more_villages("african-coast")
	finish_academy_survey()


func finish_academy_survey() -> void:
	if errors: return
	_check(view.game.current_port_id() == Ernst.AMSTERDAM and view.game.ernst.stage == Ernst.ROYAL_ACADEMY,
		"Resume the academy survey at Mercator's workshop")
	if not errors and view.game.adventure_fame < Ernst.ZIPANG_FAME:
		survey_more_villages("ocean-supplement")
	_check(view.game.adventure_fame >= Ernst.ZIPANG_FAME, "Reach Zipang's forty-thousand threshold")
	if errors:
		return
	_click("回到阿姆斯特丹街头")
	_click("去出港所")
	if not follow_ernst_passage("atlas-pier", false):
		return
	for attempt in 40:
		_click("去出港所")
		if view.game.ernst.scene == "academy":
			read_ernst_scene("academy")
			print("Academy dialogue on far-pier visit ", attempt + 1)
			break
		_click("回到马德拉街头")
		if errors:
			return
	_check(view.game.ernst.stage == Ernst.ZIPANG_READY, "Recognition starts Staten's Zipang voyage")
	save_and_reload()


func reach_zipang() -> void:
	_click("读取即时存档")
	_check(view.game.ernst.stage == Ernst.ZIPANG_READY and not view.game.discoveries.japan_unlocked,
		"After the academy, Japan still requires Staten's search")
	if errors:
		return
	_click("回到马德拉街头")
	_click("去出港所")
	read_ernst_scene("zipang_dream")
	_click("去出港所")
	if errors or not follow_ernst_passage("seek-zipang", false):
		return
	_click("去出港所")
	read_ernst_scene("zipang_northeast")
	_check(view.game.ernst.stage == Ernst.VISIT_ZIPANG and view.game.discoveries.japan_unlocked,
		"An East Asian pier unlocks the Japanese ports")
	if errors or not follow_ernst_passage("to-nagasaki", false):
		return
	_click("去出港所")
	read_ernst_scene("zipang_arrival")
	_check(view.game.ernst.stage == Ernst.ASK_PAULA and view.game.current_port_id() == 99,
		"Nagasaki starts the search for Paula's family")
	save_and_reload()


func finish_ernst_in_chang_an() -> void:
	_click("读取即时存档")
	_check(view.game.ernst.stage == Ernst.ASK_PAULA and view.game.current_port_id() == 99
		and view.game.discoveries.changan_locked, "Resume from the legitimate Nagasaki arrival")
	if errors:
		return
	_click("去酒馆")
	if not view.game.facility_open(1):
		_click("等到开门")
	read_ernst_scene("paula_memory")
	for attempt in 40:
		if errors or view.game.ernst.stage != Ernst.ASK_YELLOW_SEA:
			break
		_click("回到长崎街头")
		_click("去酒馆")
		if not view.game.facility_open(1):
			_click("等到开门")
		if view.game.ernst.scene in ["yellow_sea_rumor", "yellow_sea_miss"]:
			read_ernst_scene(view.game.ernst.scene)
	_check(view.game.ernst.stage == Ernst.TRACE_YELLOW_RIVER, "A genuine facility roll obtains the Yellow Sea rumor")
	if errors:
		return
	_click("回到长崎街头")
	_click("去出港所")
	read_ernst_scene("yellow_river")
	_check(view.game.ernst.stage == Ernst.FIND_HOME and not view.game.discoveries.changan_locked,
		"Riverside clue unlocks the inland destination")
	if errors or not follow_ernst_passage("to-chang-an", false):
		return
	_click("去" + str(view.game.facility_name(7)))
	read_ernst_scene("chang_an")
	read_ernst_scene("epilogue")
	_check(view.game.ernst.is_complete() and view.game.current_port_id() == Ernst.CHANG_AN,
		"Chang'an followed by the natural ending completes the story")
	_check("保拉" in view.game.crew_names and "斯塔滕" in view.game.crew_names,
		"Paula and Staten stay with Ernst after the ending")
	save_and_reload()
	_check(view.game.ernst.is_complete(), "The final cold load preserves the ending")
	print("Ernst Fin: ", view.game.adventure_fame, " adventure fame, ", view.game.sailors, " sailors")


func survey_more_villages(route: String) -> void:
	_click("回到阿姆斯特丹街头")
	_click("去出港所")
	if follow_ernst_passage(route, false, true):
		report_to_mercator("report")
		save_and_reload()

func survey_american_villages(route: String) -> void:
	_click("回到阿姆斯特丹街头")
	_click("去出港所")
	if not follow_ernst_passage("atlas-pier", false, true): return
	_click("去出港所")
	if not follow_ernst_passage(route, false, true): return
	report_to_mercator("report")
	save_and_reload()

func survey_nearby_villages() -> bool:
	var port: int = view.game.current_port_id()
	var ledger = view.game.discoveries
	for trip: Dictionary in detours.get(str(port), []):
		var id := int(trip.id)
		if ledger.has_finding(id) or ledger.site_locked(ledger.VILLAGES.data[id - 130]): continue
		provision()
		depart()
		if errors or not sail_trade_waters(trip.points): return false
		search_site(id)
		if errors or not sail_trade_waters(trip.back): return false
		_click("停靠" + str(ledger.PORTS.data[port].name))
		if view.game.location in view.game.FOREIGN_TOWNS: _click("去出港所")
		if errors: return false
		print("Ernst explored village ", id, " from port ", port)
	return true

func follow_ernst_passage(passage: String, preserve_all_sailors := true, extra_sites := false) -> bool:
	var legs: Array = passages[passage]
	for index in legs.size():
		var leg: Dictionary = legs[index]
		var id := int(leg.id)
		if index == 0 or (int(legs[index - 1].id) >= 0 and int(legs[index - 1].id) < 130):
			_check(view.game.at_supply_pier(), "Provision Ernst at the preceding legal pier")
			if errors:
				return false
			if extra_sites and not survey_nearby_villages(): return false
			provision()
			var water_goal := int(leg.get("water_goal", 40))
			if water_goal < 40:
				adjust_provisions(water_goal)
			depart()
		if not sail_trade_waters(leg.points):
			return false
		var ledger = view.game.discoveries
		var can_resupply := id >= 0 and id < 130
		_check(not view.game.voyage_lost and view.game.sailors > 0 and (not preserve_all_sailors or view.game.sailors == 20)
			and (can_resupply or (view.game.fleet_supply("water") > 0 and view.game.fleet_supply("food") > 0)),
			"Ernst supply check at stop %d: %d sailors, %d water, %d food" % [id, view.game.sailors, view.game.water, view.game.food])
		if id < 0:
			continue
		if id >= 130:
			if ledger.has_finding(id): continue
			if ledger.site_locked(ledger.VILLAGES.data[id - 130]):
				print("Village ", id, " is absent from this voyage; continue charting")
				continue
			var sailors_before: int = view.game.sailors
			search_site(id)
			if view.game.sailors != sailors_before:
				print("Village ", id, " expedition sailing crew ", sailors_before, " to ", view.game.sailors)
		else:
			_click("停靠" + str(ledger.PORTS.data[id].name))
			if id == 27 and not ledger.pending_reports().is_empty():
				_click("去收藏家宅邸")
				if not view.game.collector_contract:
					_click("签订独家报告契约")
				for discovery: Dictionary in ledger.pending_reports():
					_click("报告发现 · " + str(discovery.finding))
					print("Ernst reports ", discovery.finding, ": ", view.game.adventure_fame, " fame")
				_click("回到波尔多街头")
			if index + 1 < legs.size() and view.game.location in view.game.FOREIGN_TOWNS:
				_click("去出港所")
				if not view.game.ernst.scene.is_empty():
					read_ernst_scene(view.game.ernst.scene)
		if errors:
			return false
		print(passage, " ", id, ", pending sectors ", view.game.chart.pending, ", fame ", view.game.adventure_fame,
			", water ", view.game.water, ", food ", view.game.food)
	return true


func report_to_mercator(scene: String) -> void:
	_check(view.game.current_port_id() == Ernst.AMSTERDAM, "Bring the charts back to the contracted cartographer")
	var pending: int = view.game.chart.pending
	var gold: int = view.game.balance
	var fame: int = view.game.chart.fame
	_click("去墨卡托的地图工房")
	read_ernst_scene(scene)
	if errors:
		return
	if view.game.chart.pending > 0:
		_click("报告地理发现")
	_check(view.game.chart.pending == 0 and view.game.balance == gold + pending * 80
		and view.game.chart.fame == fame + pending * 5, "Report awards the actual surveyed sectors once")
	print("Mercator report: ", pending, " sectors; ", view.game.chart.fame, " cartography fame")


func read_ernst_scene(scene: String) -> void:
	var count: int = Ernst.LINES[scene].size()
	for page in count:
		_check(view.game.ernst.scene == scene and view.game.ernst.page == page,
			"Expected Ernst page %d of %s, got %s" % [page, scene, view.game.ernst.save_state()])
		if errors:
			return
		if page == mini(count - 1, 2):
			var saved: Dictionary = view.game.ernst.save_state()
			save_and_reload()
			_check(view.game.ernst.save_state() == saved, "Cold restore must preserve " + scene)
		_click("继续")
	print("Completed Ernst ", scene, " (", count, " pages)")
