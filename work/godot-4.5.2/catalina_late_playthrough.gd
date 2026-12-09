extends "catalina_fleet_playthrough.gd"

const CatalinaRoster := preload("res://recruit_roster.gd")


func _run() -> void:
	save_directory = OS.get_environment("VOYAGE_TEST_SLOT_DIR")
	if save_directory.is_empty():
		quit(1)
		return
	var path: String = get_script().resource_path.get_base_dir().path_join("catalina_fleet_helm.json")
	passages = JSON.parse_string(FileAccess.get_file_as_string(path))
	_open()
	var segment := OS.get_environment("VOYAGE_CATALINA_TEST_SEGMENT")
	_click("继续自动存档" if segment == "reload-ending" else "读取即时存档")
	if not errors:
		match segment:
			"manor": visit_ferrero_manor()
			"tip": reach_tip_from_original_save()
			"lucia": return_with_lucia()
			"perot": engage_perot()
			"fame15": earn_fifteen_thousand()
			"massawa": defend_massawa()
			"south": reach_south_america()
			"fin": finish_at_amazon()
			"reload-ending":
				_check(view.game.captain_id == "catalina" and view.game.campaign.is_complete(),
					"The latest autosave restores Catalina's completed ending")
			"recruit": recruit_marseille()
			"recruit-inn": recruit_lisbon_inn()
			"recruit-full": reject_full_roster()
			"recruit-random": find_generated_officer()
			"weather": verify_physical_weather()
			"observation": await verify_sea_observation()
			"shore": verify_common_shore()
			"storm-fleet": await verify_fleet_storm()
			"sea-items": await verify_sea_items()
			"shop-oil": await buy_and_use_oil()
			"treasure-charts": await verify_treasure_charts()
			_: _check(false, "Unknown later Catalina segment")
	print("Catalina later ", segment, ": ", errors, " check failures")
	_close()
	quit(1 if errors else 0)


func read_later_scene(scene: String, entry: String = "") -> void:
	_check(view.game.campaign.scene == scene, "Later Catalina scene " + scene)
	if errors:
		return
	var text_key: String = view.game.campaign._text_key()
	if not entry.is_empty():
		_check(text_key == entry, "Expected event " + entry)
	if errors:
		return
	var pages: int = Catalina.TEXT.data[text_key].size()
	for index in pages:
		_check(view.game.campaign.scene == scene and view.game.campaign.page == index,
			"Read later scene %s page %d" % [scene, index])
		if text_key == "perot_tavern" and index == 11:
			var destination:int = view.game.campaign.tip_port
			var invitation:String = view.game.narrative_text()
			save_and_reload()
			_check(destination == view.game.campaign.tip_port and invitation == view.game.narrative_text()
				and Catalina.PORTS.data[destination].name in invitation,
				"The named harbor in Perot's speech survives a cold reload")
		if errors:
			return
		_click("继续")
	print("Completed later Catalina ", text_key, " (", pages, " pages)")


func enter_later_room(slot: int, scene: String, entry: String = "") -> void:
	visit_later_room(slot)
	read_later_scene(scene, entry)


func visit_later_room(slot: int) -> void:
	if errors:
		return
	exit_current_room()
	_click("去" + str(view.game.facility_name(slot)))
	if view.game.campaign.scene.is_empty() and not view.game.facility_open(slot):
		_click("等到开门")


func passage_and_stop(route: String, stop_for_perot: bool = false) -> bool:
	var stopped_for_perot := false
	for leg: Dictionary in passages[route]:
		fund_coastal_voyage()
		var stock := clampi(ceili(float(leg.length)*0.47)+12,58,255)
		if not provision_and_depart(stock):
			return false
		if not sail_trade_waters(leg.points):
			return false
		var port := int(leg.port)
		_check(port >= 0, "Passage uses a known port")
		if errors:
			return false
		_click("停靠" + str(Catalina.PORTS.data[port].name))
		if errors:
			return false
		if stop_for_perot and not stopped_for_perot and port not in [0, 1, 26, view.game.campaign.tip_port] and port <= 41:
			enter_later_room(1, "perot_after", "perot_after")
			stopped_for_perot = true
			if errors:
				return false
	return true


func visit_ferrero_manor() -> void:
	enter_later_room(1, "perot_tavern")
	if errors or not provision_and_depart(70) or not follow_catalina_passage("to_lisbon"): return
	_click("停靠里斯本")
	visit_later_room(7)
	var money:int = view.game.balance
	var destination:int = view.game.campaign.tip_port
	for index in 8:
		_check(view.game.campaign.scene == "manor_reward" and view.game.campaign.page == index, "First visit page")
		if index in [5,6]: save_and_reload()
		_check(view.game.balance == money + (1000 if index >= 6 else 0), "Reward changes hands exactly once")
		if index == 3: _check(Catalina.PORTS.data[destination].name in view.game.narrative_text(),"Report the actual destination")
		if errors:return
		_click("继续")
	enter_later_room(7,"manor_greeting")
	_check(view.game.balance == money+1000 and view.game.campaign.stage == Catalina.PEROT_TIP,
		"The second visit leaves the reward and active voyage intact")
	save_and_reload()


func reach_tip_from_original_save() -> void:
	_check(view.game.campaign.stage == Catalina.PEROT_TAVERN and view.game.piracy_fame >= 8000,
		"Load the organically earned 8,000-fame checkpoint")
	if errors:
		return
	enter_later_room(1, "perot_tavern")
	var target: int = view.game.campaign.tip_port
	_check(target in [18, 19, 20, 21], "Perot names a navigable real destination")
	if errors or not passage_and_stop("perot_tip_%d" % target):
		return
	enter_later_room(1, "perot_tip")
	enter_later_room(0, "perot_after", "perot_search")
	enter_later_room(1, "perot_after", "perot_return")
	for _index in 40:
		visit_later_room(2)
		if errors or not view.game.campaign.scene.is_empty():
			break
	read_later_scene("perot_after", "perot_found")
	enter_later_room(0, "perot_after", "perot_exchange")
	enter_later_room(3, "perot_after", "perot_office")
	_check(view.game.campaign.stage == Catalina.PEROT_AFTER and view.game.campaign.investigation_step == 5,
		"The named harbor search closes at the original pier")
	if not errors:
		save_and_reload()


func earn_fifteen_thousand() -> void:
	_check(view.game.campaign.stage == Catalina.FIFTEEN_THOUSAND, "Cold resume after the Perot sea victory")
	fund_coastal_voyage()
	if errors or not provision_and_depart(75):
		return
	for leg: Dictionary in passages["mediterranean_piracy"]:
		if not sail_trade_waters(leg.points):
			return
		if not str(leg.fleet).is_empty():
			if not hunt_planned_contact(leg.fleet):
				return
			if view.game.campaign.scene == "captive":
				read_catalina("captive")
			continue
		var name_at_dock: String = Catalina.PORTS.data[int(leg.port)].name
		_click("停靠" + name_at_dock)
		if view.game.campaign.stage == Catalina.FIFTEEN_THOUSAND and view.game.piracy_fame >= 15000:
			visit_later_room(0)
			_check(view.game.campaign.stage==Catalina.CAPTIVE and view.game.campaign.scene.is_empty(),"Fame gate advances silently in port")
		if int(leg.port) != 0:
			fund_coastal_voyage()
			if not provision_and_depart(75): return
	_check(view.game.campaign.stage == Catalina.MASSAWA, "Reach the Massawa lead by organically earning 15,000 fame")
	if not errors:
		save_and_reload()


func hunt_planned_contact(id: String) -> bool:
	if id in ["md-15", "md-16"]:
		var contact: Dictionary = view.game.fleet_contacts.nearest(view.sea._ship, view.game._sea_days)
		if contact.get("id", "") in ["md-15", "md-16"]:
			return ordinary_intercept(contact.id)
	return ordinary_intercept(id)


func defend_massawa() -> void:
	_check(view.game.campaign.stage == Catalina.MASSAWA, "Cold resume on the Massawa lead")
	var earn_finale_fame := OS.get_environment("VOYAGE_MASSAWA_DIRECT") != "1"
	if earn_finale_fame and not errors and view.game.piracy_fame<30000:
		if not provision_and_depart(100) or not follow_catalina_passage("to_bordeaux"): return
		_click("停靠波尔多")
		earn_with_london_patrols(30000)
		_check(view.game.piracy_fame>=30000,"Regular rebuilt patrols supply the final piracy threshold")
		if errors or not provision_and_depart(100) or not follow_catalina_passage("to_lisbon"): return
		_click("停靠里斯本")
	if errors or not provision_and_depart(80):
		return
	for leg: Dictionary in passages["to_massawa"]:
		if not sail_trade_waters(leg.points):
			return
		if not str(leg.fleet).is_empty():
			if not ordinary_intercept(leg.fleet):
				return
			continue
		_click("停靠" + str(Catalina.PORTS.data[int(leg.port)].name))
		if int(leg.port) != 74:
			fund_coastal_voyage()
			if not provision_and_depart(80): return
	enter_later_room(3, "massawa_search")
	enter_later_room(1, "massawa")
	enter_later_room(0, "massawa_directions")
	enter_later_room(3, "massawa_office")
	enter_later_room(0, "massawa_city")
	if errors or not provision_and_depart(75):
		return
	var legs: Array = passages["massawa_ottomans"]
	if not sail_trade_waters(legs[0].points):
		return
	_click("与锡南的舰队接战")
	read_catalina("ottoman_intercept")
	press_battle_button("move_west")
	press_battle_button("head_move_north")
	press_battle_button("accept_challenge")
	if errors:
		return
	play_commander_hand(func() -> FleetBattle: return view.game.campaign.battle)
	if errors:
		return
	_click("确认海战结算")
	_check(view.game.campaign.stage==Catalina.AKSUM and view.game.campaign.scene.is_empty(),"Return to Massawa after settling the battle")
	if errors or not sail_trade_waters(legs[1].points):
		return
	_click("停靠马萨瓦")
	enter_later_room(0, "aksum_directions")
	visit_later_room(7)
	read_catalina("aksum")
	_check(view.game.campaign.stage == Catalina.THIRTY_THOUSAND and (not earn_finale_fame or view.game.piracy_fame >= 30000),
		"The palace meeting unlocks the next voyage gate")
	if not errors:
		save_and_reload()


func return_with_lucia() -> void:
	var target: int = view.game.campaign.tip_port
	_check(view.game.campaign.stage == Catalina.PEROT_AFTER and view.game.campaign.investigation_step == 5,
		"Cold resume after the earlier Perot search")
	if errors or not passage_and_stop("perot_return_%d" % target, true):
		return
	enter_later_room(1, "lisbon_tavern")
	if OS.get_environment("VOYAGE_LUCIA_ARRIVAL") == "late":
		enter_later_room(1,"lucia_preparing")
		enter_later_room(0,"lucia_hour")
		enter_later_room(1,"lucia_left")
		visit_later_room(4)
		save_and_reload()
		read_later_scene("lucia_late")
	else:
		enter_later_room(4, "lisbon_inn", "lucia_wait")
		enter_later_room(4, "lucia_hour")
		enter_later_room(4, "lisbon_inn")
	if errors or not passage_and_stop("to_ceuta"):
		return
	enter_later_room(4, "ceuta")
	enter_later_room(1, "ceuta", "ceuta_tavern")
	_check(view.game.campaign.stage == Catalina.ALEXANDRIA, "Lucia delivered and the next witness named")
	if not errors:
		save_and_reload()


func engage_perot() -> void:
	_check(view.game.campaign.stage == Catalina.ALEXANDRIA, "Cold resume at the next witness")
	if errors or not passage_and_stop("to_alexandria"):
		return
	enter_later_room(0, "alexandria")
	if errors or not provision_and_depart(58):
		return
	if not sail_trade_waters([]):
		return
	var departure_position: Vector2 = view.game.campaign.target
	_check(departure_position == Vector2(354,338) and not view.sea.can_engage(),"Perot starts offshore")
	var divert := OS.get_environment("VOYAGE_PEROT_DIVERT")=="1"
	if divert and not sail_trade_waters([[356,408],[351,408]]):return
	for i in 120:
		if errors or view.sea.can_engage():break
		view.sea._physics_process(view.sea.HALF_HOUR_SECONDS*4)
		if i==3:
			view.sea._physics_process(view.sea.HALF_HOUR_SECONDS)
			var prior:Vector2 = view.game.campaign.target
			var partial:int = view.game.campaign.pursuit_ticks
			_check(prior != departure_position,"The pursuer moves while the flagship is anchored")
			save_and_reload()
			_check(view.game.campaign.target == prior and view.sea.mission_fleet_position == prior
				and view.game.campaign.pursuit_ticks==partial,"Pursuit survives cold reload")
		if not errors and view.game.sea_event_active:
			_click("继续")
	if errors:return
	_check(view.sea.can_engage(),"Pursuer reaches the fleet through navigable water")
	print("Perot interception: ",departure_position," to ",view.game.campaign.target,"; flagship ",view.sea._ship)
	_click("与佩罗的舰队接战")
	read_catalina("perot_intercept")
	_check(view.game.campaign.battle.snapshot().enemy_fleet.size()==10,"Native ten-ship Perot fleet reaches battle")
	press_battle_button("move_west")
	press_battle_button("head_move_north")
	press_battle_button("accept_challenge")
	if errors:
		return
	play_commander_hand(func() -> FleetBattle: return view.game.campaign.battle)
	if errors:
		return
	_check(view.game.campaign.battle.snapshot().result == "win", "Win the live Perot engagement")
	if errors:
		return
	_click("确认海战结算")
	var room_for_prize: bool = view.game.fleet_prizes.size() < 9
	_check(view.game.campaign.captured.size()==(10 if room_for_prize else 0),"Prize selection respects the ten-ship fleet limit")
	save_and_reload()
	if room_for_prize and OS.get_environment("VOYAGE_PEROT_PRIZE")=="take":
		var before:int=view.game.fleet_prizes.size()
		var prize_id:String=view.game.campaign.captured[0].id
		_click("收编佩罗旗舰（第1艘）")
		save_and_reload()
		_check(view.game.fleet_prizes.size()==before+1 and view.game.fleet_prizes.back().id==prize_id,
			"Captured flagship persists in the player's fleet")
	elif room_for_prize:_click("放弃收编")
	read_later_scene("perot_fight")
	if errors:
		return
	if divert and not sail_trade_waters([[356,408],[356,416]]):return
	_click("停靠亚历山大")
	_check(view.game.campaign.stage == Catalina.FIFTEEN_THOUSAND, "Perot defeat starts the 15,000 fame chapter")
	if not errors:
		save_and_reload()


func sail_with_later_story(points: Array) -> bool:
	var goals := [view.sea._ship.floor() + Vector2(0.25, 0.25)]
	for pair: Array in points:
		goals.append(Vector2(pair[0] + 0.25, pair[1] + 0.25))
	for goal: Vector2 in goals:
		while not errors:
			var helm: Sea = view.sea
			var before := helm._ship
			var offset := helm._longitude_delta(before, goal)
			if offset.length() <= 0.002:
				break
			helm._advance(offset.normalized(), minf(0.25, offset.length()))
			_check(is_instance_valid(view.sea) and before.distance_to(view.sea._ship) > 0.001,
				"Sailing continues during the terminal route")
	return not errors


func reach_south_america() -> void:
	_check(view.game.campaign.stage == Catalina.THIRTY_THOUSAND, "Cold resume from the earned 31,250 fame")
	for leg: Dictionary in passages["massawa_home"]:
		if errors or not provision_and_depart(78) or not sail_with_later_story(leg.points):
			return
		var port := int(leg.port)
		_click("停靠" + str(Catalina.PORTS.data[port].name))
		if view.game.campaign.stage == Catalina.FOREIGN_INN:
			enter_later_room(0,"ali_directions")
			open_for_scene(4, "foreign_inn")
	open_for_scene(7, "lisbon_manor")
	if errors or not passage_and_stop("to_south_america"):
		return
	for _attempt in 160:
		visit_later_room(0)
		if view.game.campaign.scene=="south_no_lead":
			read_later_scene("south_no_lead")
			continue
		if errors or not view.game.campaign.scene.is_empty():
			break
	read_later_scene("south_search")
	enter_later_room(1, "rudolf")
	var desired:=OS.get_environment("VOYAGE_RUDOLF_OUTCOME")
	for _turn in 32:
		if errors or view.game.campaign.duel == null:
			break
		var best:=0
		var score:=-201 if desired=="win" else 201
		var current=view.game.campaign.duel
		for index in current.snapshot().cards.size():
			var preview=preload("res://joao_yard_duel.gd").new(0,{},"rudolf")
			_check(preview.restore_state(current.save_state()),"Restore the live hand for card comparison")
			preview.choose(index)
			var next:int=preview.snapshot().joao_score
			if (desired=="win" and next>score) or (desired!="win" and next<score):
				score=next
				best=index
		press_battle_button("Card%d"%(best+1))
	var conclusion:String=view.game.campaign.scene
	_check(conclusion in ["rudolf_won","rudolf_rescue"],"Duel produces its story outcome")
	if desired in ["win","loss"]:_check(conclusion==("rudolf_won" if desired=="win" else "rudolf_rescue"),"Play the requested outcome")
	if errors:return
	read_catalina(conclusion)
	_check(view.game.campaign.stage == Catalina.COUNCIL, "Rudolf's duel resolves into the war council")
	if not errors:
		save_and_reload()


func finish_at_amazon() -> void:
	_check(view.game.campaign.stage == Catalina.COUNCIL, "Cold resume after Rudolf")
	open_for_scene(3, "council")
	if errors or not provision_and_depart(75) or not sail_trade_waters([]):
		return
	_click("与西班牙舰队接战")
	read_later_scene("allies")
	if errors:
		return
	_click("停靠" + str(Catalina.PORTS.data[56].name))
	if errors or not passage_and_stop("south_to_rio"):
		return
	if view.game.fleet_prizes.size() >= 9:
		visit_later_room(2)
		for action: Dictionary in view.game.actions():
			if action.id.begins_with("fleet_yard_sell_"):
				_click(action.label)
				break
		_check(view.game.fleet_prizes.size() < 9, "Sell an idle escort in Rio to make room for the final prize")
	if errors or not provision_and_depart(75):
		return
	if not sail_trade_waters(passages["rio_martinez"][0].points):
		return
	for tack in 600:
		if view.game.seville_tick in range(16,28): break
		view.sea._advance(Vector2.LEFT if tack%2==0 else Vector2.RIGHT,0.08)
	_check(view.game.seville_tick in range(16,28),"Approach the hostile flagship in daylight")
	if errors:return
	_click("与马丁内斯舰队接战")
	read_catalina("martinez_intercept")
	press_battle_button("move_west")
	press_battle_button("head_move_north")
	for _turn in 8:
		if errors: return
		var choices: Array = view.game.campaign.battle.actions()
		if choices.any(func(action): return action.id=="accept_challenge"):
			press_battle_button("accept_challenge")
			break
		if choices.any(func(action): return action.id=="challenge_flagship"):
			press_battle_button("challenge_flagship")
			break
		press_battle_button("hold")
	_check(view.game.campaign.battle.snapshot().duel.size()>0,"A daylight maneuver results in a duel with the final commander")
	if errors:
		return
	play_final_hand()
	if errors:
		return
	_check(view.game.campaign.battle.snapshot().result == "win", "Win the final flagship battle")
	if errors:
		return
	var ships_before: int = view.game.fleet_prizes.size()
	var gold_before: int = view.game.balance
	var experience_before := combat_experience_total()
	_click("确认海战结算")
	_check(view.game.balance == gold_before + 3600, "Final flagship settlement pays 3,600 gold")
	_check(combat_experience_total() - experience_before == 10122,
		"Hayreddin's duel and the hostile formation pay the observed 10,122 combat experience")
	var capture: Array = view.game.campaign.captured
	_check(not capture.is_empty(), "The final settlement provides a captured ship choice")
	if errors:
		return
	_click("收编%s（第1艘）" % capture[0].name)
	_check(view.game.fleet_prizes.size() == ships_before + 1, "Recruit exactly one captured ship at the final battle")
	read_catalina("martinez")
	_check(view.game.campaign.is_complete(), "Catalina's ending reaches Fin")
	if not errors:
		_click("返回标题")


func play_final_hand() -> void:
	var battle: FleetBattle = view.game.campaign.battle
	var candidates := [{"state":battle.save_state(), "moves":[]}]
	for exchange in 20:
		var options: Array[Dictionary] = []
		for candidate in candidates:
			for index in candidate.state.duel.player.size():
				var preview := FleetBattle.new()
				if not preview.restore_state(candidate.state):
					_check(false,"Restore final duel before comparing legal cards")
					return
				preview.act("card_%d" % index)
				var after := preview.snapshot()
				var moves: Array = candidate.moves + [index]
				if after.result == "win":
					for card in moves:
						press_battle_button("Card%d" % (card+1))
					return
				if not after.duel.is_empty():
					options.append({"state":preview.save_state(),"moves":moves,"score":after.duel.joao_score})
		options.sort_custom(func(a,b): return a.score > b.score)
		candidates.assign(options.slice(0,32))
	_check(false,"Find a winning sequence of legal cards for the final duel")


func combat_experience_total() -> int:
	var progress = view.game.voyage_experience
	var total: int = progress.combat_xp
	for level in range(1, progress.combat):
		total += progress._threshold(level)
	return total


func recruit_marseille() -> void:
	const CANDIDATE := "切萨雷·费代里奇"
	const ID := "md_crew_113"
	_check(view.game.piracy_fame >= 8000 and view.game.recruit_roster.count() == 0,
		"Start with the original sailed save made before recruitment existed")
	if errors or not passage_and_stop("recruit_marseille"):
		return
	visit_later_room(1)
	print("Recruitment at ", view.game.location, " port ", view.game.current_port_id(), " facility ", view.game.officer_facility(), " tick ", view.game.seville_tick, " catalog ", view.game.recruit_roster._catalog.size(), " room ", view.game.campaign.scene, " candidates ", view.game.officer_offers().size())
	_check(view.game.officer_offers().size() == 1, "The original Marseille candidate is available in the tavern")
	if errors:
		return
	var before: int = view.game.balance
	var sailors: int = view.game.sailors
	_click("会见航海士")
	_click("邀请" + CANDIDATE)
	_check("谢绝" in view.notice and view.game.recruit_roster.count() == 0,
		"The candidate refuses an immediate unprepared invitation")
	for _cup in 6:
		_click("请%s喝酒 · 6 金币" % CANDIDATE)
	_check(view.game.balance == before - 36 and view.game.officer_offers()[0].loyalty == 36,
		"Six native-priced drinks raise loyalty without recruiting ordinary sailors")
	_click("邀请" + CANDIDATE)
	_click("暂不雇用" + CANDIDATE)
	_check(view.game.recruit_roster.count() == 0 and view.game.balance == before - 36,
		"Declining the contract leaves money and roster intact")
	_click("邀请" + CANDIDATE)
	_click("同意雇用" + CANDIDATE)
	_check(view.game.recruit_roster.count() == 1 and view.game.balance == before - 36 and view.game.sailors == sailors,
		"Accept the monthly contract without an upfront wage or change to the ordinary sailors")
	_click("关闭名册")
	if errors:
		return
	save_and_reload()
	_click("航海士")
	var members: Array[Dictionary] = view.game.recruit_roster.officers()
	_check(members.size() == 1 and members[0].id == ID and members[0].loyalty == 46 and members[0].wage == 20,
		"Cold loading retains the named officer, loyalty and monthly wage")
	_click("关闭名册")
	_check(view.game.officer_offers().is_empty(), "The employed officer cannot be recruited a second time")


func recruit_lisbon_inn() -> void:
	const NAME := "米格尔·雷亚尔"
	if not passage_and_stop("to_lisbon"):
		return
	visit_later_room(1)
	_check(view.game.officer_offers().is_empty(), "The resident inn officers are absent from Lisbon tavern")
	visit_later_room(4)
	_check(view.game.officer_offers().size() == 2, "The two fixed Lisbon inn residents are listed in the inn")
	if errors:
		return
	var before: int = view.game.balance
	_click("会见航海士")
	_click("邀请" + NAME)
	_click("同意雇用" + NAME)
	_check(view.game.recruit_roster.count() == 1 and view.game.balance == before,
		"A qualified captain signs the inn resident directly without a drink or upfront pay")
	if not errors:
		_click("关闭名册")
		save_and_reload()
		_check(view.game.recruit_roster.officers()[0].name == NAME, "Cold restore retains the recruited inn resident")


func reject_full_roster() -> void:
	const NAME := "切萨雷·费代里奇"
	const ID := "md_crew_113"
	if not passage_and_stop("recruit_marseille"):
		return
	visit_later_room(1)
	var roster = view.game.recruit_roster
	var members: Array[String] = []
	for id: String in roster._catalog:
		if id != ID:
			members.append(id)
		if members.size() == roster.MAX_OFFICERS - (view.game.crew_names.size() - 1):
			break
	_check(roster.restore({"officers": members, "loyalty": {ID: 100}}), "Capacity test sets a controlled crew complement in the sailed town")
	view._render()
	_click("会见航海士")
	var invite: Button
	for candidate: Button in view.find_children("*", "Button", true, false):
		if candidate.text == "邀请" + NAME and candidate.is_visible_in_tree():
			invite = candidate
			break
	_check(invite != null and invite.disabled, "The normally reached Marseille contract is disabled with 30 officers")
	var before: int = view.game.balance
	_check(not view.game.hire_officer(ID) and view.game.balance == before and roster.count() == members.size(),
		"Direct acceptance also enforces the same full-roster limit")
	_click("关闭名册")
	if not errors:
		save_and_reload()
		_check(view.game.officer_capacity_count() == roster.MAX_OFFICERS, "Cold restore retains every officer in the full roster")


func find_generated_officer() -> void:
	const GENERATED_ID := "md_random_047"
	if not passage_and_stop("recruit_genoa"):
		return
	var elapsed: int = view.game._bank_elapsed_days
	var roster = view.game.recruit_roster
	var preexisting: int = roster._catalog.size()
	_check(preexisting == 40 and roster.population.officers.is_empty(), "The opening population holds forty fixed residents and zero generated")
	if errors or not provision_and_depart(78):
		return
	var route: Array = passages["succession_fleet"]
	if not sail_trade_waters(route[0].points):
		return
	var contact: Dictionary = view.game.fleet_contacts.nearest(view.sea._ship, view.game._sea_days)
	_check(contact.get("id") == "md-46", "Reach an actual fleet whose admiral can leave a vacancy")
	if errors:
		return
	_click("与%s接战" % contact.name)
	# Control only the enemy's remaining hull so the armed encounter can prove a
	# finishing blow without an unrelated boarding loss from six intact escorts.
	view.game.fleet_battle._enemy.hull = 6
	var before_xp = view.game.voyage_experience.save_state()
	for _turn in 30:
		var battle: FleetBattle = view.game.fleet_battle
		var state := battle.snapshot()
		if not state.result.is_empty() or errors:
			break
		var options := battle.actions()
		if options.any(func(entry): return entry.id == "decline_challenge"):
			press_battle_button("decline_challenge")
		elif options.any(func(entry): return entry.id == "fire_0"):
			press_battle_button("fire_0")
		else:
			press_battle_button("hold")
	var battle: FleetBattle = view.game.fleet_battle
	var result := battle.snapshot()
	_check(result.result == "win" and int(result.enemy.hull) == 0,
		"Sink the designated flagship by actual tactical cannon fire")
	if errors:
		return
	var gun_xp: int = battle.save_state().combat_experience
	_check(gun_xp == 20 * int(result.enemy.hull_max), "The controlled finishing blow pays twenty times the original hull")
	_click("确认海战结算")
	_check(view.game.voyage_experience.save_state() != before_xp and roster.population.vacancies.has(GENERATED_ID),
		"The real battle allocates experience and opens a generation vacancy")
	if errors or not sail_trade_waters(route[1].points):
		return
	_click("停靠" + str(Catalina.PORTS.data[8].name))
	var original: Dictionary = roster.save_state()
	var found_seed := false
	for seed in 500:
		var forecast := CatalinaRoster.new()
		forecast.restore(original)
		forecast.population.seed = seed
		forecast.advance_month()
		var predicted: Dictionary = forecast.population.officers.get(GENERATED_ID, {})
		if not predicted.is_empty() and int(predicted.port) == 8:
			roster.population.seed = seed
			found_seed = true
			break
	_check(found_seed, "Choose a controlled lottery seed for the already-earned vacancy")
	if errors or not provision_and_depart(85):
		return
	var month: int = view.game._bank_month_index(view.game._bank_elapsed_days)
	for _passage in 9:
		for leg: Dictionary in passages["succession_month"]:
			if not sail_trade_waters(leg.points):
				return
		if view.game._bank_month_index(view.game._bank_elapsed_days) != month:
			break
	_check(view.game._bank_elapsed_days > elapsed and roster.population.officers.has(GENERATED_ID),
		"Normal helm travel crosses the month and creates the replacement")
	if errors:
		return
	var generated: Dictionary = roster.population.officers[GENERATED_ID]
	print("Generated officer ", generated.name, " at port ", generated.port, ", facility ", generated.facility)
	_check(roster._catalog.size() == preexisting + 1 and int(generated.stats["年龄"]) in range(20,36),
		"All original resident records are preserved and the replacement follows the age range")
	_click("停靠" + str(Catalina.PORTS.data[8].name))
	visit_later_room(int(generated.facility))
	_click("会见航海士")
	var visible := false
	for label: Label in view.find_children("*", "Label", true, false):
		if label.text == generated.name and label.is_visible_in_tree():
			visible = true
			break
	_check(visible, "The new named officer appears in the ordinary tavern or inn list")
	_click("关闭名册")
	if not errors:
		save_and_reload()
		_check(view.game.officer_offers().any(func(entry): return entry.id == GENERATED_ID and entry.name == generated.name),
			"Cold restore retains the generated name, berth and visible nomination")
	if errors:
		return
	# Only in the QA branch, make the captain eligible to sign this higher-rank
	# resident. The offer and acceptance still use the ordinary facility UI.
	view.game.voyage_experience.gain_combat(200000)
	_click("会见航海士")
	if int(generated.facility) == 1:
		var price: int = view.game.officer_offers().filter(func(entry): return entry.id == GENERATED_ID)[0].drink_cost
		for _cup in 6:
			_click("请%s喝酒 · %d 金币" % [generated.name, price])
	_click("邀请" + str(generated.name))
	_click("同意雇用" + str(generated.name))
	_click("关闭名册")
	if not errors:
		save_and_reload()
		_check(view.game.recruit_roster.officers().any(func(member): return member.id == GENERATED_ID),
			"The hired generated officer remains in the public roster after cold restore")


func sea_clock() -> int:
	return view.game._bank_elapsed_days * 48 + view.game.seville_tick


func verify_physical_weather() -> void:
	var rules = view.game.SailingWeather
	var benchmark := {"oared": false, "wind_class": 5, "propulsion": 75, "rudder": 90,
		"crew": 20, "navigation_watch": 50, "minimum_watch": 10,
		"load_percent": 25, "navigation_level": 1, "navigation_skill": 75}
	_check(rules.seasonal_wind(Vector2(80, 322), 5) == 0x25 and rules.seasonal_wind(Vector2(80, 322), 10) == 0x0d,
		"Warm and cool counters select the actual original climate cells")
	var native_speed: Array[int] = []
	for course in [0, 2, 4, 6]:
		native_speed.append(floori(rules.knots(0, 3, course, benchmark) * 1.5))
	_check(native_speed == [28, 36, 25, 36], "The four Hermes directions match the original movement counters")
	if errors or not provision_and_depart(65):
		return
	var helm: Sea = view.sea
	var starting_time := sea_clock()
	var starting_point := helm._ship
	Input.action_press("ui_left")
	for _frame in 40:
		helm._step_helm(Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down"), STEP)
	Input.action_release("ui_left")
	_check(sea_clock() - starting_time == 5 and helm._ship.x < starting_point.x,
		"Physical steering leaves Bordeaux and advances five half-hours in forty frames")
	if errors:
		return
	var test_position := Vector2(140.25, 311.25)
	var wind = view.game.sailing_weather
	var measured: Array[int] = []
	var underway: Array[int] = []
	for action in ["ui_right", "ui_left"]:
		var data := {"x":test_position.x,"y":test_position.y,"dx":1,"dy":0,"chart":Sea.CHART_VERSION}
		_check(helm.restore_ship(data), "Use the same observed open-water starting point for both wind controls")
		view.game.seville_tick = 47
		wind.period = floori(float(sea_clock()) / 8.0)
		wind.direction = 2
		wind.strength = 4
		wind.storm = false
		var before := sea_clock()
		var before_days: int = view.game._sea_days
		Input.action_press(action)
		for _frame in 63:
			helm._step_helm(Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down"), STEP)
			if absf(helm._ship.x - test_position.x) >= 0.65:
				break
		Input.action_release(action)
		measured.append(sea_clock() - before)
		underway.append(view.game._sea_days - before_days)
	_check(measured[1] > measured[0], "The same physical distance consumes more game time while sailing into the wind")
	_check(underway == [0, 1], "On the same near-midnight route, only the headwind crosses a game day")
	print("Physical east and west half-hour counts: ", measured)
	if not errors:
		var coordinate := helm._ship
		var started := sea_clock()
		for _frame in 32:
			helm._step_helm(Vector2.ZERO, STEP)
		_check(sea_clock() == started + 4 and helm._ship == coordinate, "Stationary sailing clock advances four half-hours without displacement")
	if errors:
		return
	var hull: int = view.game._flagship_hull()
	var maximum: int = view.game._flagship_hull_max()
	wind.seed = 14
	wind.period = floori(float(sea_clock()) / 8.0) - 1
	wind.storm = true
	helm._step_helm(Vector2.ZERO, STEP)
	var damage: int = hull - view.game._flagship_hull()
	_check(damage > 0 and view.game._flagship_hull_max() == maximum - 1,
		"A controlled storm phase immediately reduces the flagship hull and maximum hull")
	_check(wind.rudder_wear == damage >> 1 and wind.propulsion_wear == damage >> 1,
		"The same storm phase reduces rudder and thrust by half the hull damage")
	var damage_state: Dictionary = wind.save_state()
	save_and_reload()
	_check(view.game.sailing_weather.save_state() == damage_state and view.game._flagship_hull() == hull - damage,
		"Cold restoring retains the storm and its structural damage")


func verify_sea_observation() -> void:
	if not provision_and_depart(65):
		return
	var helm: Sea = view.sea
	var point := Vector2(104, 358)
	_check(helm.restore_ship({"x": point.x, "y": point.y, "dx": 1, "dy": 0, "chart": Sea.CHART_VERSION}),
		"Use the original instrument sample position outside Lisbon")
	var reach: int = view.game.sea_lookout_reach()
	var target := {"id": "observation-qa", "position": point + Vector2(maxi(3, reach + 1), 0),
		"name": "瞭望测试船", "affiliation": "葡萄牙", "enemy": {}}
	_check(helm.regular_fleets.add_fleet(target), "Place one controlled fleet just beyond the current lookout")
	helm.set_regular_fleet_day(view.game._sea_days, true)
	_check(not helm.watch_contacts().any(func(fleet: Dictionary) -> bool: return fleet.id == target.id),
		"Without a spyglass the distant fleet is unidentified")
	view.game.inventory.append("望远镜")
	_check(view.game.sea_lookout_reach() == reach * 2, "Spyglass doubles the staffed lookout range")
	_check(helm.watch_contacts().any(func(fleet: Dictionary) -> bool: return fleet.id == target.id),
		"The spyglass identifies the same distant fleet")
	view.game.inventory.append_array(["四分仪", "六分仪", "经纬仪"])
	var before := sea_clock()
	_click("观测")
	_check(helm.dialogue_paused, "Opening the lookout pauses the helm")
	for sample in [["四分仪", "北纬35°　西经10°"], ["六分仪", "北纬38°　西经12°"], ["经纬仪", "北纬39°　西经12°"]]:
		_click("使用" + str(sample[0]))
		_check(view.find_children("*", "Label", true, false).any(func(label: Label) -> bool: return label.text == sample[1]),
			"Measured bearing matches Japanese MD for " + str(sample[0]))
	for window in view.find_children("*", "AcceptDialog", false, false):
		window.close_requested.emit()
	await process_frame
	_click("航海图")
	_check(helm.dialogue_paused and view.find_children("*", "AcceptDialog", false, false).any(
		func(window: AcceptDialog) -> bool: return window.title == "测绘海图"), "The explored map opens from the sea")
	helm._step_helm(Vector2.LEFT, 1.0)
	_check(sea_clock() == before and helm._ship == point, "Observation and the chart keep the ship anchored at its prior clock")
	for window in view.find_children("*", "AcceptDialog", false, false):
		window.close_requested.emit()
	await process_frame
	_check(not helm.dialogue_paused, "Closing the chart releases the helm")
	save_and_reload()
	_check("六分仪" in view.game.inventory and "望远镜" in view.game.inventory,
		"Instruments are available from the persisted pack after reload")


func verify_common_shore() -> void:
	if not provision_and_depart(20): return
	var helm: Sea = view.sea
	var point := Vector2(1070, 860)
	var land := Vector2i(1070, 858)
	_check(helm.restore_ship({"x":point.x,"y":point.y,"dx":0,"dy":-1,"chart":Sea.CHART_VERSION}), "Use the native shore inlet")
	var luck: int = view.game.SHORE_RECORDS.data.catalina.attributes[7]
	for tick in 48:
		if posmod(hash(Vector3i(land.x,land.y,view.game._bank_elapsed_days*48+tick)),100)<luck:
			view.game.seville_tick=tick
			break
	var before := sea_clock()
	_click("上岸与藏宝图")
	_click("选择上岸地点")
	_click("北")
	_check(view.game.camp_cell==land and view.game.camp_spring and helm.dialogue_paused,"Ordinary Catalina lands on the north coast and discovers a spring on this roll")
	var water: int=view.game.ship_supply(0,"water")
	var price: int=view.game.balance
	view.game._set_ship_supply(0,"water",floori(water/10.0)*10+9)
	_click("探索海岸")
	var quantity := view.find_child("SpringWaterAmount0",true,false) as SpinBox
	_check(is_instance_valid(quantity),"The spring shows the flagship's available barrel count")
	if not is_instance_valid(quantity): return
	quantity.value=3
	_click("为%s装水" % view.game.ship_name)
	_check(view.game.ship_supply(0,"water")==floori(water/10.0)*10+30 and view.game.balance==price,"The spring replaces the fractional stock with the displayed whole-barrel amount plus three")
	_click("返回营地")
	view.game._fleet_hull=view.game._flagship_hull_max()-12
	view.game.sailing_weather.rudder_wear=6
	view.game.sailing_weather.propulsion_wear=4
	view.game._set_ship_supply(0,"materials",40)
	_click("应急修理")
	_click("修复%s的船体 · 12 点" % view.game.ship_name)
	_click("确认应急修理")
	_click("修复%s的转向 · 6 点" % view.game.ship_name)
	_click("确认应急修理")
	_click("修复%s的推进 · 4 点" % view.game.ship_name)
	_check(view.game._flagship_hull()==view.game._flagship_hull_max() and view.game.sailing_weather.rudder_wear==1 and view.game.sailing_weather.propulsion_wear==4,
		"Repairs use three barrels for twelve hull points and the last barrel for five rudder points")
	_check(view.game.ship_supply(0,"materials")==0 and sea_clock()==before,"Repair and spring menus keep camp time stopped")
	view.game._set_ship_supply(0,"materials",20)
	_click("全部应急修理")
	_click("确认全部修理")
	_check(view.game.sailing_weather.rudder_wear==0 and view.game.sailing_weather.propulsion_wear==0 and view.game.fleet_supply("materials")==0,
		"All repair completes the remaining rudder and propulsion work in order")
	_click("返回营地")
	view.game.seville_tick=47
	var days: int=view.game._sea_days
	water=view.game.ship_supply(0,"water")
	_click("待机")
	var camp = view.find_child("ShoreCamp",true,false)
	for _frame in 16: camp.wait_frames(STEP)
	_click("停止待机")
	_check(view.game._sea_days==days+1 and view.game.seville_tick==1 and helm._ship==point and view.game.ship_supply(0,"water")<water,
		"Two camp half-hours cross midnight, consume water, and leave the ship at anchor")
	save_and_reload()
	_check(view.game.camp_cell==land and view.game.camp_spring and view.sea.dialogue_paused and view.sea._ship==point,
		"Cold reload restores the anchored vessel, spring, and land camp")
	_click("出航")
	_check(view.game.camp_cell==view.game.NO_CAMP and not view.sea.dialogue_paused and view.sea._ship==point,
		"Departing closes the camp and returns control to the anchored ship")


func verify_fleet_storm() -> void:
	if not provision_and_depart(65): return
	var game = view.game
	var point := Vector2(1835.25,467.25)
	var helm: Sea = view.sea
	_check(helm.restore_ship({"x":point.x,"y":point.y,"dx":-1,"dy":0,"chart":Sea.CHART_VERSION}), "Use the storm-prone native sea position")
	if game.fleet_prizes.size() >= game.NavalBattle.FLEET_LIMIT - 1:
		var spare: Dictionary=game.fleet_prizes.pop_back()
		game._yard_fittings.erase(spare.id)
	var quote: Dictionary = game.FleetYard.Shipyard.campaign_model("caravela_latina")
	game._append_yard_vessel("weather-escort","caravela_latina",quote)
	var escort: Dictionary = game.fleet_prizes.back()
	escort.staff=20
	game._set_ship_supply(game.fleet_prizes.size(),"water",200)
	game._set_ship_supply(game.fleet_prizes.size(),"food",200)
	var reis: Dictionary = game.recruit_roster.contact_details(79)
	game.recruit_roster.hire(reis)
	_check(game.assign_crew_officer(escort.id,"captain",reis.id), "Assign the same experienced controlled captain as the native test")
	var flagship_fittings: Dictionary = game._yard_fittings.get("flagship",{})
	flagship_fittings.figure=7
	game._yard_fittings.flagship=flagship_fittings
	_check(game._fleet_figurehead_protection()==4,"The Dragon shares its rating across both vessels")
	game._yard_fittings[escort.id].figure=5
	_check(game._fleet_figurehead_protection()==7,"The second figure raises the fleet average to seven")
	var rules = game.SailingWeather
	var month: int = game.calendar_date(game._bank_elapsed_days).y
	var luck: int = rules.captain_profile(game.captain_id).y
	var counterfactual_seed := -1
	for seed in 300:
		var exposed = rules.new()
		exposed.seed=seed
		exposed.period=0
		var fitted = rules.new()
		fitted.seed=seed
		fitted.period=0
		if exposed.advance(point,month,8,luck,4)=="warning" and fitted.advance(point,month,8,luck,7).is_empty():
			counterfactual_seed=seed
			break
	_check(counterfactual_seed>=0,"Under one repeatable hazard roll, rated figureheads prevent storm onset")
	var before: int=game._flagship_hull()
	var escort_before: int=escort.hull
	var escort_max: int=escort.hull_max
	var weather = game.sailing_weather
	weather.seed=14
	weather.period=floori((game._bank_elapsed_days*48+game.seville_tick)/8.0)-1
	weather.storm=true
	helm._step_helm(Vector2.ZERO,STEP)
	_check(game._flagship_hull()<before and escort.hull==escort_before-1 and escort.hull_max==escort_max-1,
		"The active storm damages each captain's ship independently, despite fitted figureheads")
	_check(weather.rudder_wear>0 and game._yard_fittings[escort.id].rudder_wear==0,"Reis limits escort damage to one point and avoids fitting damage")
	game.assign_crew_officer(escort.id,"captain","")
	weather.period-=1
	weather.storm=true
	helm._step_helm(Vector2.ZERO,STEP)
	var damaged_hull: int=escort.hull
	var damaged_rudder: int=game._yard_fittings[escort.id].rudder_wear
	_check(damaged_rudder>0,"The same escort's rudder suffers under a less skilled captain")
	save_and_reload()
	game=view.game
	helm=view.sea
	if not is_instance_valid(helm):
		_check(false,"Cold loading the damaged fleet returns to sea")
		return
	weather=game.sailing_weather
	escort=game.fleet_prizes.back()
	_check(escort.id=="weather-escort" and escort.hull==damaged_hull and game._yard_fittings[escort.id].rudder_wear==damaged_rudder,
		"A surviving escort preserves its independent hull and rudder after cold reload")
	escort.hull=1
	weather.period-=1
	weather.storm=true
	helm._step_helm(Vector2.ZERO,STEP)
	_check(not game.fleet_prizes.any(func(ship: Dictionary) -> bool: return ship.id=="weather-escort") and not game._yard_fittings.has(escort.id) and not game.voyage_lost,
		"A sunk escort and its fittings leave the fleet while the flagship survives")
	weather.storm=true
	game.inventory.append_array(["圣香油","圣香油"])
	_click("观测")
	_click("使用圣香油")
	await process_frame
	_check(not weather.storm and game.inventory.count("圣香油")==1 and weather.oil_days in range(10,16),
		"Using one oil flask through the observation menu immediately ends a storm and starts 10–15 days of protection")
	var duration: int=weather.oil_days
	game.seville_tick=47
	helm._step_helm(Vector2.ZERO,STEP*8)
	_check(weather.oil_days==duration-1,"One actual midnight subtracts one protection day")
	save_and_reload()
	_check(view.game.sailing_weather.oil_days==duration-1 and view.game.inventory.count("圣香油")==1 and not view.game.fleet_prizes.any(func(ship: Dictionary) -> bool: return ship.id=="weather-escort"),
		"Cold reload retains the oil duration, remaining bottle and sunk fleet state")


func buy_and_use_oil() -> void:
	_check(view.game.current_port_id()==27,"Begin at the Bordeaux counter")
	visit_later_room(9)
	var before: int = view.game.balance
	var count: int = view.game.inventory.count("圣香油")
	var seen_icon := false
	for button: Button in view.find_children("*","Button",true,false):
		if button.text=="买入圣香油 · 1000 金币" and button.icon is AtlasTexture:
			seen_icon = button.icon.region == Rect2(64,128,32,32) and button.icon.atlas.resource_path=="res://art/shop_items.png"
	_check(seen_icon,"The Bordeaux oil button displays the Japanese MD item 42 picture")
	_click("买入圣香油 · 1000 金币")
	var details := view.get_node("ShopItemDetails") as ConfirmationDialog
	_check(details.visible and "暴风雨" in details.dialog_text and view.game.balance==before,"Reading the Japanese item description is free")
	details.get_cancel_button().pressed.emit()
	await process_frame
	_check(view.game.inventory.count("圣香油")==count and view.game.balance==before,"Return from the item page without paying")
	_click("买入圣香油 · 1000 金币")
	details = view.get_node("ShopItemDetails") as ConfirmationDialog
	details.get_ok_button().pressed.emit()
	await process_frame
	_check(view.game.balance==before-1000 and view.game.inventory.count("圣香油")==count+1,"Pay the listed price for one dose")
	if errors or not provision_and_depart(65):return
	_click("观测")
	_click("使用圣香油")
	await process_frame
	var days: int = view.game.sailing_weather.oil_days
	_check(days in range(10,16) and view.game.inventory.count("圣香油")==count,"Consume the purchased oil at sea and activate protection")
	save_and_reload()
	_check(view.game.sailing_weather.oil_days==days and view.game.inventory.count("圣香油")==count,"Reload with the same duration and remaining stock")


func verify_sea_items() -> void:
	if not provision_and_depart(65): return
	var game = view.game
	var helm: Sea = view.sea
	var food: int = game.ship_supply(0,"food")
	var water: int = game.ship_supply(0,"water")
	var crew: int = game.sailors
	var seed := -1
	for candidate in 150:
		var environment = game.SailingWeather.new()
		environment.seed = candidate
		var modeled = game.SeaHealth.new()
		modeled.advance_day(61,45,game.voyage_experience.navigation,false,environment._roll)
		if modeled.rats and modeled.scurvy:
			seed = candidate
			break
	_check(seed >= 0,"Find a deterministic first illness day")
	if seed < 0: return
	game._bank_elapsed_days += 59 - (game._sea_days - game._departure_day)
	game._sea_days = game._departure_day + 59
	game.seville_tick = 47
	game.sailing_weather.period = floori((game._bank_elapsed_days * 48 + game.seville_tick) / 8.0)
	game.sailing_weather.seed = seed
	for _frame in 8: helm._step_helm(Vector2.ZERO,STEP)
	_check(game.sea_health.rats and game.sea_health.scurvy,"An actual anchored midnight produces both hazards on the controlled 61st day")
	_check(food-game.ship_supply(0,"food")==crew+11 and water-game.ship_supply(0,"water")==crew+1,"Rats cost one extra food barrel and no water")
	_check(crew-game.sailors in [7,8],"Catalina knowledge 65 limits daily scurvy casualties to seven or eight")
	game.inventory.append_array(["怀表","猫","灭鼠药","灭鼠药","青柠汁"])
	_click("观测")
	_click("使用怀表")
	_check(view.find_children("*","Label",true,false).any(func(label: Label) -> bool: return label.text == "00:00"),"Pocket watch reports the anchored midnight clock")
	_click("看看猫")
	_check(view.find_children("*","Label",true,false).any(func(label: Label) -> bool: return label.text == "喵——") and "猫" in game.inventory and game.sea_health.rats,
		"Looking at the cat does not consume it or cure an existing infestation")
	_click("使用灭鼠药")
	await process_frame
	_check(not game.sea_health.rats and game.sea_health.scurvy and game.inventory.count("灭鼠药")==1,"One dose treats only rats")
	save_and_reload()
	game=view.game
	_check(not game.sea_health.rats and game.sea_health.scurvy and game.inventory.count("灭鼠药")==1,"Cold reload retains the remaining disease and doses")
	_click("观测")
	_click("使用青柠汁")
	await process_frame
	_check(not game.sea_health.scurvy and "青柠汁" not in game.inventory,"Lime juice cures scurvy and is consumed")
	_click("观测")
	_click("使用灭鼠药")
	await process_frame
	_check("灭鼠药" not in game.inventory,"Using an extra dose consumes it even on a healthy ship")
	var no_cat = game.SeaHealth.new()
	var with_cat = game.SeaHealth.new()
	# Alternate the native gate roll 0 and the failed luck check 104.
	var step := [0]
	var rolls := func(_bound: int) -> int:
		step[0] += 1
		return 0 if step[0] % 2 else 104
	no_cat.advance_day(31,45,1,false,rolls)
	with_cat.advance_day(31,45,1,true,rolls)
	_check(no_cat.rats and not with_cat.rats,"Cat possession prevents the first eligible rat outbreak")
	game.sea_health.rats=true
	game.sea_health.scurvy=true
	for id in range(45,50):
		var name: String = game.Outfitter.item(id).name
		game.inventory.append(name)
		_click("观测")
		_click("使用" + name)
		await process_frame
		_check(name not in game.inventory and game.sea_health.rats and game.sea_health.scurvy and game.sailing_weather.oil_days == 0 and game.sea_item_notice == "在这里无法使用。", "Native no-effect consumable %d" % id)
	_click("停靠波尔多")
	_check(not game.is_at_sea() and not game.sea_health.rats and not game.sea_health.scurvy,"Ordinary docking clears both native conditions")


func verify_treasure_charts() -> void:
	if not provision_and_depart(65): return
	var game = view.game
	var charts = game.TreasureCharts
	var original := [Vector2i(330,644),Vector2i(936,368),Vector2i(854,390),Vector2i(374,536),Vector2i(938,842),
		Vector2i(8,166),Vector2i(1940,682),Vector2i(386,502),Vector2i(1876,784),Vector2i(1970,670)]
	var appraised_longitude := "西经60°"
	if game.treasure_seed == 2557063576:
		# Bordeaux checkpoint. Independently derived using treasure_layout_native_probe.py.
		original = [Vector2i(472,712),Vector2i(404,460),Vector2i(1886,658),Vector2i(1574,888),Vector2i(888,642),
			Vector2i(1752,400),Vector2i(1090,592),Vector2i(364,444),Vector2i(1776,332),Vector2i(1872,694)]
		appraised_longitude = "西经75°"
	elif game.treasure_seed != -1:
		_check(false,"Load a checkpoint with independently verified chart coordinates")
		return
	for id in range(80,90): game.inventory.append(str(game.Outfitter.item(id).name))
	var pack: Array[String] = game.inventory.duplicate()
	var shore: Vector2i = original.back()
	var heading := ""
	var ship := Vector2i(-1,-1)
	var panel = preload("res://shore_exploration.gd")
	for label in panel.DIRECTIONS:
		var neighbor: Vector2i = shore - panel.DIRECTIONS[label]*2
		if game.shore_landing_allowed(neighbor,shore):
			heading=label
			ship=neighbor
			break
	_check(not heading.is_empty(),"Ancient chart points to a coast with a native landing direction")
	if heading.is_empty(): return
	_check(view.sea.restore_ship({"x":ship.x,"y":ship.y,"dx":1,"dy":0,"chart":Sea.CHART_VERSION}),"Use that original anchorage")
	var clock := sea_clock()
	_click("观测")
	_click("藏宝图")
	verify_treasure_readings(charts.held(pack),original)
	_click("返回观测")
	for window in view.find_children("*","AcceptDialog",false,false):window.close_requested.emit()
	await process_frame
	_click("上岸与藏宝图")
	_click("选择上岸地点")
	_click(heading)
	_check(game.camp_cell==shore,"Land in the same chart location")
	verify_treasure_readings(charts.held(pack),original)
	_click("探索海岸")
	_check(game.inventory==pack and sea_clock()==clock,"Querying and digging at an unarmed chart preserve every map and the clock")
	save_and_reload()
	_check(view.game.camp_cell==shore and view.game.inventory==pack,"Ten maps and camp persist through cold reload")
	_click("查看古地图")
	var restored := view.find_child("TreasureChartPicture",true,false) as TextureRect
	_check(is_instance_valid(restored) and restored.get_meta("site")==shore,"The oldest previously omitted map remains viewable after reload")
	_click("收起藏宝图")
	_click("出航")
	game=view.game
	var barcelona: Vector2 = game.Harbors.berth(3)
	_check(view.sea.restore_ship({"x":barcelona.x,"y":barcelona.y,"dx":1,"dy":0,"chart":Sea.CHART_VERSION}), "Approach the verified Barcelona berth")
	game.seville_tick=24
	_click("停靠巴塞罗那")
	if game.at_supply_pier(): _click("回到巴塞罗那街头")
	game.balance=39999
	_click("去里贝罗的地图工房")
	_check(game.at_workshop(),"Appraise a chart through the ordinary Barcelona workshop")
	if errors: return
	game.inventory.erase("古地图")
	game.inventory.push_front("古地图")
	var appraised_pack: Array[String] = game.inventory.duplicate()
	_click("鉴定藏宝图 · 20000 金币")
	_check(game.balance==19999 and game.inventory==appraised_pack and game.last_receipt.begins_with("古地图") and appraised_longitude in game.last_receipt,
		"Appraisal charges 20000, keeps the map, and reads the first packed map in five-degree increments")
	_check(not game.act("appraise_treasure_map") and game.balance==19999,"Insufficient funds prevent another appraisal")


func verify_treasure_readings(maps: Array[String], original: Array) -> void:
	_check(maps.size()==10,"List every held native map")
	for index in maps.size():
		_click("查看" + maps[index])
		var reading := view.find_child("TreasureChartPicture",true,false) as TextureRect
		_check(is_instance_valid(reading) and reading.get_meta("site")==original[index] and reading.texture.get_size()==Vector2(240,208),
			"Native chart %s displays the expected shore and 30 by 26 tiles" % maps[index])
		_click("收起藏宝图")
