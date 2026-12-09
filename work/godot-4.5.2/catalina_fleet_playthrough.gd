extends "fleet_contact_playthrough.gd"

const Catalina := preload("res://catalina_story.gd")


func _run() -> void:
	save_directory = OS.get_environment("VOYAGE_TEST_SLOT_DIR")
	if save_directory.is_empty():
		quit(1)
		return
	var path: String = get_script().resource_path.get_base_dir().path_join("catalina_fleet_helm.json")
	passages = JSON.parse_string(FileAccess.get_file_as_string(path))
	var segment := OS.get_environment("VOYAGE_CATALINA_TEST_SEGMENT")
	_open()
	match segment:
		"first-warrant":
			reach_warrant_from_title()
		"chases":
			complete_pursuit_battles()
		"bordeaux":
			follow_vessels_to_bordeaux()
		"8000":
			reach_perot_threshold()
		"8000-resume":
			_click("继续自动存档")
			finish_8000_intro()
		_:
			_check(false, "Unknown Catalina run segment")
	print("Catalina ", segment, ": ", errors, " check failures")
	_close()
	quit(1 if errors else 0)


func reach_warrant_from_title() -> void:
	_click("新游戏")
	_click("选择卡特琳娜")
	_check(view.game != null and view.game.captain_id == "catalina", "Begin the normal new-game campaign")
	if errors:
		return
	read_catalina("yard")
	open_for_scene(7, "orders")
	if OS.get_environment("VOYAGE_CATALINA_SABER")=="1":
		open_for_scene(7,"saber")
		open_for_scene(7,"encouragement")
		_check(view.game.inventory.count(view.game.Outfitter.item(15).name)==1 and view.game.campaign.stage==Catalina.RUMOR,"One optional heirloom survives returning to the commander twice")
	open_for_scene(1, "rumor")
	open_for_scene(7, "refusal")
	open_for_scene(1, "defection")
	open_for_scene(3, "seizure")
	var name_override:=OS.get_environment("VOYAGE_CATALINA_SHIP_NAME")
	if not name_override.is_empty():_check(view.game.ship_name==name_override,"The named transport becomes the playable flagship")
	_check(view.game.sailors == 120 and view.game.piracy_fame == 0 and view.game._flagship_guns() == 50
		and view.game._flagship_ammo() == 50 and view.game._flagship_class().crew == 180
		and view.game._flagship_class().hold == 550, "Native confirmed starting complement and battery")
	if errors:
		return
	if not view.game.at_supply_pier():
		_click("去出港所")
	depart()
	read_catalina("briefing")
	if errors or not sail_trade_waters(passages.intercept):
		return
	var initial_money: int = view.game.balance
	var patrols: Array = view.game.fleet_contacts.nearby(view.sea._ship, view.game._sea_days, 20.0)
	patrols = patrols.filter(func(fleet): return fleet.id == "md-05")
	if patrols.is_empty():
		_check(false, "No Portuguese patrol near %s on sea day %d" % [view.sea._ship, view.game._sea_days])
		return
	if patrols[0].distance > view.game.fleet_contacts.CONTACT_RANGE:
		var point: Vector2 = patrols[0].position
		if not sail_trade_waters([[int(point.x), int(point.y)]]): return
	_click("与葡萄牙舰队接战")
	if errors:
		return
	press_battle_button("move_west")
	press_battle_button("head_move_north")
	press_battle_button("accept_challenge")
	if errors:
		return
	print("Catalina true first duel RNG ", view.game.fleet_battle.save_state().duel_seed)
	save_and_reload()
	play_commander_hand()
	_check(view.game.fleet_battle.snapshot().result == "win", "Catalina wins a real first chase from the world chart")
	if errors:
		return
	_click("确认海战结算")
	_check(view.game.piracy_fame == 875 and view.game.balance == initial_money + 4100,
		"Normal battle adds piracy fame and rewards")
	if errors or not sail_trade_waters(passages.to_lisbon_first):
		return
	_click("停靠里斯本")
	open_for_scene(1, "warrant")
	_check(view.game.campaign.stage == Catalina.CHASE_ONE, "Legitimate battle fame triggers the wanted notice")
	save_and_reload()


func complete_pursuit_battles() -> void:
	_click("读取即时存档")
	_check(view.game.campaign.stage == Catalina.CHASE_ONE and view.game.piracy_fame == 875, "Resume after original wanted gate")
	if errors:
		return
	for scene in ["chase_one", "chase_two"]:
		exit_current_room()
		_click("去出港所")
		depart()
		_check(view.game.campaign.target.distance_to(view.sea._ship) <= 2.5, "The sortie starts beside the local pursuit fleet")
		if errors:
			return
		for helm_step in 440:
			if view.game.seville_tick == 42:
				break
			view.sea._advance(Vector2.LEFT if helm_step % 2 == 0 else Vector2.RIGHT, 0.25)
		_check(view.game.seville_tick == 42, "Physically tack in the local roadstead until 21:00")
		if errors:
			return
		view.sea.request_dock()
		read_catalina("first_intercept" if scene=="chase_one" else "second_intercept")
		_check(view.game.campaign.battle != null, "The actual mission contact opens a tactical battle")
		if errors:
			return
		save_and_reload()
		press_battle_button("hold")
		_check(view.game.campaign.battle.snapshot().result == "draw", "The first full tactical turn reaches the real sunset")
		if errors:
			return
		save_and_reload()
		_click("确认海战结算")
		read_catalina(scene)
		if errors:
			return
		if scene == "chase_one":
			_click("停靠里斯本")
	_check(view.game.campaign.stage == Catalina.JOAO_RUMOR and view.game.piracy_fame == 875,
		"Both genuine sunset pursuits continue the campaign without paying victory fame")
	_check("安德烈亚·吉吉" in view.game.crew_names,"The rescued officer joins the campaign crew")
	save_and_reload()


func follow_vessels_to_bordeaux() -> void:
	_click("读取即时存档")
	_check(view.game.campaign.stage == Catalina.JOAO_RUMOR and view.game.is_at_sea(),
		"Cold start aboard after the two real pursuit outcomes")
	if errors:
		return
	_click("停靠里斯本")
	if not provision_and_depart(66) or not follow_catalina_passage("second"):
		return
	_click("停靠波尔多")
	_check(view.game.piracy_fame == 2145, "Three local wins under the pirate flag reach the Bordeaux thresholds")
	open_for_scene(0, "joao_rumor")
	sell_initial_gold()
	open_for_scene(1, "joao_tavern")
	for old_page in [0, 1]:
		var legacy: Dictionary = view.game.campaign.save_state()
		legacy.merge({"scene": "investigate", "scene_port": 27, "slot": 6, "page": old_page}, true)
		var restored = Catalina.new()
		_check(restored.restore(legacy) and restored.scene.is_empty() and restored.stage == Catalina.FIRST_LEAD,
			"An older save inside the retired investigation dialogue resumes in the facility")
	exit_current_room()
	var facility := 8 if OS.get_environment("VOYAGE_CATALINA_INVESTIGATION") == "bank" else 6
	_click("去" + str(view.game.facility_name(facility)))
	if not view.game.facility_open(facility):
		_click("等到开门")
	_check(view.game.campaign.stage == Catalina.FIRST_LEAD and view.game.campaign.scene.is_empty(),
		"Entering the facility advances the search without a story conversation")
	save_and_reload()
	open_for_scene(0, "first_lead")
	if errors or not provision_and_depart(56) or not follow_catalina_passage("to_lisbon"):
		return
	_click("停靠里斯本")
	open_for_scene(1, "second_lead")
	if errors or not provision_and_depart(56) or not follow_catalina_passage("to_bordeaux"):
		return
	_click("停靠波尔多")
	open_for_scene(0, "third_lead")
	if OS.get_environment("VOYAGE_CATALINA_MEETING") == "pier":
		open_for_scene(3, "yard_scream")
		exit_current_room()
		_click("去" + str(view.game.facility_name(4)))
		read_catalina("yard_scream")
		_click("住宿至次日")
		open_for_scene(2, "yard_cleanup")
		open_for_scene(3, "pier_meeting")
	else:
		open_for_scene(2, "shipyard")
	_check(view.game.campaign.stage == Catalina.EXIT_AFTER_JOAO,
		"Two separate physical sea passages unlock the first shipyard meeting")
	save_and_reload()


func reach_perot_threshold() -> void:
	_click("读取即时存档")
	_check(view.game.campaign.stage == Catalina.EXIT_AFTER_JOAO and view.game.piracy_fame == 2145,
		"Resume exactly after the organic shipyard scene")
	if errors or not provision_and_depart(70) or not follow_catalina_passage("northern_1"):
		return
	_click("停靠伦敦")
	if not provision_and_depart(75) or not follow_catalina_passage("northern_2"):
		return
	_click("停靠波尔多")
	earn_with_london_patrols(8000)
	_check(view.game.piracy_fame>=8000, "Earn the original 8,000 threshold with coastal encounters and replacements")
	if errors:
		return
	_click("去交易所")
	finish_8000_intro()


func finish_8000_intro() -> void:
	if view.game.campaign.scene.is_empty() and not view.game.facility_open(0):
		_click("等到开门")
	_check(view.game.piracy_fame >= 8000, "The port briefing uses organically earned fame")
	read_catalina("perot_intro")
	_check(view.game.campaign.stage == Catalina.PEROT_TAVERN and view.game.piracy_fame >= 8000,
		"A normal post-voyage trade office opens the 8,000 threshold scene")
	save_and_reload()
	print("Catalina continuity checkpoint: ", view.game.piracy_fame, " piracy fame; stage ", view.game.campaign.stage)


func earn_with_london_patrols(target_fame: int) -> void:
	for crossing in 100:
		if view.game.piracy_fame>=target_fame or errors: return
		fund_coastal_voyage()
		if errors or not provision_and_depart(105) or not follow_catalina_passage("northern_1"):
			return
		_click("停靠伦敦")
		fund_coastal_voyage()
		if errors or not provision_and_depart(105): return
		for _patrol in 3:
			var contact: Dictionary = view.game.fleet_contacts.nearest(view.sea._ship,view.game._sea_days)
			if contact.get("id","") not in ["md-35","md-36"]: break
			if not ordinary_intercept(contact.id): return
		if not follow_catalina_passage("northern_return"): return
		_click("停靠波尔多")
		if crossing%6==0: save_and_reload()


func fund_coastal_voyage() -> void:
	if view.game.balance>=4500 or errors: return
	exit_current_room()
	if not view.game.actions().any(func(action): return action.label=="去造船厂"): return
	_click("去造船厂")
	if not view.game.facility_open(2): _click("等到开门")
	var sales: Array = view.game.actions().filter(func(action): return action.id.begins_with("fleet_yard_sell_"))
	if not sales.is_empty(): _click(sales[0].label)


func sell_initial_gold() -> void:
	if errors:
		return
	if not view.game.facility_open(0):
		_click("等到开门")
	var counters: Array[Node] = view.find_children("TradeCounter", "", true, false)
	_check(counters.size() == 1, "The normal trade office provides a counter")
	if errors:
		return
	var counter = counters[0]
	var index: int = counter.chooser.get_item_index(31)
	_check(index >= 0, "A gold quote exists at the trade counter")
	if errors:
		return
	var before: int = view.game.balance
	counter.chooser.select(index)
	counter.chooser.item_selected.emit(index)
	counter.quantity.value = 10
	_check(not counter.sell.disabled, "The ten starting gold trade units can be sold")
	if not errors:
		counter.sell.pressed.emit()
		_check(view.game.balance > before and not view.game.cargo.has("31"), "Finance sailing by selling the original trade gold")


func provision_and_depart(target_stock: int) -> bool:
	exit_current_room()
	if not view.game.at_supply_pier():
		_click("去出港所")
	if errors:
		return false
	for kind: String in ["water", "food"]:
		var stock: int = view.game.water if kind == "water" else view.game.food
		var buy := mini(target_stock - stock, view.game.supply_limit(kind))
		if buy > 0:
			_supply(kind, buy)
	print("Provisioned Catalina ", view.game.water, " water, ", view.game.food, " food, ", view.game.balance, " gold")
	depart()
	return not errors


func follow_catalina_passage(route: String) -> bool:
	var legs: Array = passages[route]
	for index in legs.size():
		var leg: Dictionary = legs[index]
		var sailing_crew:int = view.game.sailors
		if not sail_trade_waters(leg.points):
			return false
		_check(view.game.sailors == sailing_crew and sailing_crew > 0 and view.game.water > 0 and view.game.food > 0,
			"The sailing flagship keeps all hands and provisions at the " + route + " waypoint")
		if not str(leg.fleet).is_empty() and not ordinary_intercept(leg.fleet):
			return false
		if int(leg.port)>=0 and index+1<legs.size():
			_click("停靠"+str(Catalina.PORTS.data[int(leg.port)].name))
			if not provision_and_depart(75): return false
		if errors:
			return false
	return true


func ordinary_intercept(id: String) -> bool:
	var contact: Dictionary = view.game.fleet_contacts.nearest(view.sea._ship, view.game._sea_days)
	_check(not contact.is_empty() and contact.id == id, "Intercept the selected physical fleet " + id)
	if errors:
		return false
	_click("与%s接战" % contact.name)
	press_battle_button("move_west")
	press_battle_button("head_move_north")
	press_battle_button("accept_challenge")
	if errors:
		return false
	var seed_value: int = view.game.fleet_battle.save_state().duel_seed
	play_commander_hand()
	_check(view.game.fleet_battle.snapshot().result == "win", "Win the active tactical fleet encounter " + id)
	if errors:
		return false
	_click("确认海战结算")
	print("Won ", id, " with RNG ", seed_value, "; accumulated piracy fame ", view.game.piracy_fame)
	return not errors


func open_for_scene(slot: int, scene: String) -> void:
	if errors:
		return
	exit_current_room()
	_click("去" + str(view.game.facility_name(slot)))
	if view.game.campaign.scene.is_empty() and not view.game.facility_open(slot):
		_click("等到开门")
	read_catalina(scene)


func exit_current_room() -> void:
	if view.game.location.ends_with("_room"):
		_click("回到" + str(view.game.port_display_name()) + "街头")


func read_catalina(scene: String) -> void:
	_check(view.game.campaign.scene == scene, "Expected Catalina scene " + scene)
	if errors:
		return
	var pages: int = Catalina.TEXT.data[scene].size()
	for index in pages:
		_check(view.game.campaign.scene == scene and view.game.campaign.page == index, "Read actual scene page %d of %s" % [index, scene])
		if errors:
			return
		if index == mini(2, pages - 1):
			save_and_reload()
		if scene=="seizure" and not OS.get_environment("VOYAGE_CATALINA_SHIP_NAME").is_empty():
			var chosen:=OS.get_environment("VOYAGE_CATALINA_SHIP_NAME")
			if index==Catalina.FLAGSHIP_NAMING_PAGE:
				var fields:Array=view.find_children("*","LineEdit",true,false)
				for field in fields:
					if field.is_visible_in_tree():field.text=chosen
			if index==Catalina.FLAGSHIP_NAMING_PAGE+1:
				save_and_reload()
				_check(chosen in view.game.narrative_text(),"Cold load preserves the custom flagship name in dialogue")
		_click("继续")
	print("Completed Catalina ", scene, " (", pages, " pages)")
