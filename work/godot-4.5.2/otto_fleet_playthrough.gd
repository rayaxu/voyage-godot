extends "fleet_contact_playthrough.gd"

const Otto := preload("res://otto_story.gd")


func _run() -> void:
	save_directory = OS.get_environment("VOYAGE_TEST_SLOT_DIR")
	if save_directory.is_empty():
		quit(1)
		return
	var path: String = get_script().resource_path.get_base_dir().path_join("otto_fleet_helm.json")
	passages = JSON.parse_string(FileAccess.get_file_as_string(path))
	var segment := OS.get_environment("VOYAGE_OTTO_TEST_SEGMENT")
	_open()
	match segment:
		"guild-upgrade":
			_click("读取即时存档")
			var board: int = int(view.game.guild_jobs.job.get("board", -1))
			_check(board in [31,58], "Archived regional letter retains its issuing board")
			if not errors:
				finish_regional_letter("hamburg-dublin" if board == 31 else "madeira-canaries")
		"bacchus":
			start_otto_expedition()
		"pursuer":
			fight_first_pursuer()
		"5000":
			reach_first_fame_gate()
		"outfitter":
			shop_in_london()
		"bargain":
			bargain_with_london_informant()
		"bordeaux-meeting","bordeaux-late":
			_click("读取即时存档")
			_check(view.game.otto.stage == Otto.GHOST, "Load the earned London rumor checkpoint")
			otto_facility(3, "ghost")
			if not errors and leave_otto_port(95) and follow_otto_route("london-bordeaux", 95, 23):
				otto_facility(0, "market")
				if segment == "bordeaux-late":
					otto_facility(4, "meeting_inn")
					view._act("inn_stay","",12)
					otto_facility(1, "missed")
				else:
					reach_later_meeting()
				_check(view.game.otto.stage == Otto.INTELLIGENCE, "The Bordeaux appointment advances Otto's chapter")
		"guild-letter":
			deliver_a_guild_letter()
		"dublin-letter":
			deliver_regional_letter(35,"london-dublin","dublin-hamburg","hamburg-dublin")
		"canary-letter":
			deliver_regional_letter(57,"london-canaries","canaries-madeira","madeira-canaries")
		"guild-procure", "guild-procure-cancel":
			fill_guild_purchase_order(segment == "guild-procure-cancel")
		"guild-freight":
			ship_guild_freight()
		"guild-debt":
			collect_venice_debt()
		"guild-hunt":
			hunt_a_pirate_for_the_guild()
		"royal":
			earn_orders_for_the_armada()
		"royal-farm-resume":
			_click("读取即时存档")
			if not errors and reintercept_spanish_patrols(30000):
				receive_armada_orders()
		"royal-dispatch-resume":
			_click("读取即时存档")
			if not errors:
				dispatch_armada_in_london()
		"armada":
			pursue_the_armada()
		"armada-atlantic-resume":
			_click("继续自动存档")
			if not errors and view.sea._ship.x>1800:
				resume_second_armada(false)
			elif not errors and follow_otto_route("atlantic-santa",255):
				finish_armada_voyage()
		"armada-resume":
			resume_second_armada()
		"return-resume":
			_click("读取即时存档")
			read_otto("challenge_news")
			return_to_bordeaux()
		"return-atlantic-resume":
			_click("继续自动存档")
			_check(view.game.otto.stage==Otto.CHALLENGE and view.game.is_at_sea(),"Resume the genuine Cayenne departure")
			if not errors and follow_otto_route("return_europe",255):
				save_and_reload()
		"ending":
			complete_appointment_and_ending()
		_:
			_check(false, "Unknown Otto voyage segment")
	print("Otto ", segment, ": ", errors, " check failures")
	_close()
	quit(1 if errors else 0)


func shop_in_london() -> void:
	_click("读取即时存档")
	_check(view.game.current_port_id() == 29 and view.game.piracy_fame >= 5000,
		"Load Otto's legitimate opening voyage and piracy rewards")
	if errors:
		return
	leave_otto_room()
	_click("去道具店")
	if not view.game.facility_open(9):
		_click("等到开门")
	var initial_gold: int = view.game.balance
	_check(initial_gold >= 1500, "The preceding voyage earns enough to pay for the weapon")
	_click("买入水手弯刀 · 1500 金币 · 攻击 10")
	var details := view.get_node("ShopItemDetails") as ConfirmationDialog
	details.get_ok_button().pressed.emit()
	_click("装备水手弯刀")
	_check(view.game.balance == initial_gold - 1500 and view.game.equipped_weapon == "水手弯刀",
		"London's normal counter charges 1500 and equips the new weapon")
	save_and_reload()
	_check(view.game.balance == initial_gold - 1500 and view.game.equipped_weapon == "水手弯刀",
		"Cold loading preserves the equipment and balance")
	_click("出售水手弯刀 · 750 金币")
	_check(view.game.equipped_weapon.is_empty() and view.game.balance == initial_gold - 750,
		"The shop clears the equipped weapon when it buys it back for half-price")


func visit_daily_guild(kind: String, destination: int, unload_port := -1) -> void:
	for _day in 366:
		var game = view.game
		var date: Vector3i = game.calendar_date(game._bank_elapsed_days)
		var listings: Dictionary = game.guild_jobs.available_at(game.current_port_id(), date, game.voyage_experience.navigation + game.voyage_experience.navigation_xp)
		if listings.values().any(func(entry): return entry.kind == kind and entry.port == destination and (unload_port < 0 or game.guild_jobs.terms_for(entry).destination == unload_port)):
			_click("去公会")
			if not view.game.facility_open(6): _click("等到开门")
			return
		_click("去旅馆")
		_click("住宿至次日")
		if errors: return
	_check(false, "Expected the local board to offer " + kind)


func deliver_regional_letter(destination: int, approach: String, outward: String, homeward: String) -> void:
	_click("读取即时存档")
	fund_atlantic_voyage(18000)
	if errors or not leave_otto_port(150) or not follow_otto_route(approach,150): return
	visit_daily_guild("letter",destination)
	_click("投递书信 · " + str(view.game.discoveries.PORTS.data[destination].name))
	save_and_reload()
	if errors or not leave_otto_port(150) or not follow_otto_route(outward,150): return
	_click("去公会")
	if not view.game.facility_open(6): _click("等到开门")
	_click("投递书信")
	save_and_reload()
	finish_regional_letter(homeward)


func finish_regional_letter(homeward: String) -> void:
	_check(view.game.guild_jobs.job.get("phase") == "claim" and not view.game.act("guild_job_claim"), "Destination takes the letter and cannot pay the issuing guild's fee")
	if errors or not leave_otto_port(150) or not follow_otto_route(homeward,150): return
	_click("去公会")
	if not view.game.facility_open(6): _click("等到开门")
	var cash: int = view.game.balance
	_click("领取公会委托报酬")
	_check(view.game.balance == cash + 700 and view.game.guild_jobs.job.is_empty(), "The issuing guild settles its own letter")
	save_and_reload()
	_check(view.game.balance == cash + 700 and view.game.guild_jobs.settled.has("letter") and not view.game.act("guild_job_claim"), "Reload preserves exactly one payment")


func deliver_a_guild_letter() -> void:
	_click("读取即时存档")
	_check(view.game.current_port_id() == 29 and view.game.piracy_fame >= 5000, "Begin from Otto's natural London voyage checkpoint")
	fund_atlantic_voyage(3000)
	leave_otto_room()
	visit_daily_guild("letter", 31)
	_click("投递书信 · 都柏林")
	_check(view.game.guild_jobs.job.get("phase") == "active", "Accept ordinary letter without activating a story or palace commission")
	save_and_reload()
	if view.game.otto.stage == Otto.GHOST:
		otto_facility(3, "ghost")
	if errors or not leave_otto_port(90) or not follow_otto_route("london-dublin", 90):
		return
	_click("去公会")
	if not view.game.facility_open(6): _click("等到开门")
	var dublin_gold: int = view.game.balance
	_click("投递书信")
	_check(view.game.guild_jobs.job.get("phase") == "claim" and view.game.balance == dublin_gold,
		"Dublin receives the letter. London owes the reward")
	save_and_reload()
	if errors or not leave_otto_port(90) or not follow_otto_route("dublin-london", 90):
		return
	_click("去公会")
	if not view.game.facility_open(6): _click("等到开门")
	var london_gold: int = view.game.balance
	_click("领取公会委托报酬")
	_check(view.game.guild_jobs.job.is_empty() and view.game.balance == london_gold + 700, "London pays the native 700 gold only after delivery")
	save_and_reload()
	_check(view.game.guild_jobs.settled.has("letter") and not view.game.act("guild_job_claim"), "Paid letter cannot settle twice after a cold reload")


func fill_guild_purchase_order(cancel_at_counter: bool) -> void:
	_click("读取即时存档")
	fund_atlantic_voyage(18000)
	leave_otto_room()
	visit_daily_guild("procure",31)
	_click("采购货物 · 都柏林")
	_check(view.game.guild_jobs.job.order[0] == 31, "London refers the fleet to the Dublin merchant")
	save_and_reload()
	if cancel_at_counter:
		if errors or not leave_otto_port(100) or not follow_otto_route("london-dublin",100): return
		open_freight_market()
		var quote := counter_terms()
		var initial_cash: int = view.game.balance
		var initial_fame: int = view.game.economy.trade_fame
		_click("接受委托 · 报酬 %d 金币 · %d 箱%s" % [quote.reward,quote.quantity,view.game.MARKET_DATA.data.names[quote.good]])
		_check(view.game.balance == initial_cash + 1000, "Dublin advances the procurement money")
		save_and_reload()
		_click("放弃采购货物委托")
		save_and_reload()
		_check(view.game.balance == initial_cash and view.game.guild_jobs.job.is_empty() and view.game.economy.trade_fame == view.game.GuildJobs.reduced_fame(initial_fame,9),
			"After reopening the slot the advance is returned and the job has ended")
		return
	if errors or not leave_otto_port(90) or not follow_otto_route("london-genoa",90):
		return
	_click("去交易所")
	if not view.game.facility_open(0): _click("等到开门")
	if view.game.otto.scene == "market":
		read_otto("market")
		if not view.game.location.ends_with("_room"):
			_click("去交易所")
			if not view.game.facility_open(0): _click("等到开门")
	_trade(32, 3, true)
	_check(view.game.merchant_stock(32) >= 3, "Buy silver in Genoa")
	if errors or not leave_otto_port(90) or not follow_otto_route("genoa-dublin",90):
		return
	var terms := counter_terms()
	for _day in 366:
		if terms.good == 32 and terms.quantity <= view.game.merchant_stock(32): break
		_click("去旅馆")
		_click("住宿至次日")
		if errors: return
		terms = counter_terms()
	_check(terms.good == 32 and terms.quantity <= view.game.merchant_stock(32), "Find a Dublin silver order covered by the Genoa cargo")
	_click("去交易所")
	if not view.game.facility_open(0): _click("等到开门")
	_check(view.game.guild_jobs.job.phase == "referral", "The referral has no delivery timer before the merchant accepts")
	var cash: int = view.game.balance
	var stock: int = view.game.merchant_stock(32)
	_click("接受委托 · 报酬 %d 金币 · %d 箱%s" % [terms.reward,terms.quantity,view.game.MARKET_DATA.data.names[32]])
	_check(view.game.balance == cash + terms.advance, "Dublin pays the advance")
	save_and_reload()
	_click("交付委托货物")
	_check(view.game.balance == cash + terms.advance + terms.reward and view.game.merchant_stock(32) == stock - terms.quantity,
		"Dublin receives the purchased cargo and pays the final balance")
	save_and_reload()
	_check(view.game.guild_jobs.settled.has("procure") and not view.game.act("guild_job_deliver"), "Paid cargo cannot settle twice")


func collect_venice_debt() -> void:
	_click("读取即时存档")
	fund_atlantic_voyage(18000)
	leave_otto_room()
	visit_daily_guild("debt",13)
	_click("催收债款 · 威尼斯")
	save_and_reload()
	for route: String in ["london-genoa","genoa-venice"]:
		if errors or not leave_otto_port(95) or not follow_otto_route(route,95): return
	for day in 366:
		_click("去银行")
		if not view.game.facility_open(8): _click("等到开门")
		var terms: Dictionary = view.game._guild_terms(view.game.guild_jobs.job)
		if terms.destination in [9, 10, 11, 13, 14] and terms.has("name"):
			_click("接受委托 · 报酬 5000 金币 · 债务人" + str(terms.name))
			save_and_reload()
			leave_otto_room()
			if terms.destination != 13:
				if not leave_otto_port(160) or not follow_otto_route("debtor-out-%d" % terms.destination,160): return
			_click("去酒馆" if terms.facility == 1 else "去旅馆")
			if not view.game.facility_open(terms.facility): _click("等到开门")
			var gold: int = view.game.balance
			_click("向%s收款" % terms.name if terms.drink == 0 else "请%s喝酒 · %d 金币" % [terms.name,terms.drink])
			_check(view.game.balance == gold + 50000 - terms.drink, "Borrower pays the principal")
			save_and_reload()
			leave_otto_room()
			if terms.destination != 13:
				if not leave_otto_port(160) or not follow_otto_route("debtor-back-%d" % terms.destination,160): return
			_click("去银行")
			if not view.game.facility_open(8): _click("等到开门")
			var before_claim: int = view.game.balance
			var fee := 2500 if view.game._bank_elapsed_days > view.game.guild_jobs.job.deadline else 5000
			_click("领取公会委托报酬")
			_check(view.game.balance == before_claim - 50000 + fee and view.game.guild_jobs.job.is_empty(), "Venice takes the principal and pays the fee")
			print("Venice borrower ", terms.name, " at ", view.game.discoveries.PORTS.data[terms.destination].name, ", fee ", fee)
			save_and_reload()
			return
		leave_otto_room()
		_click("去旅馆")
		_click("住宿至次日")
		if errors: return
	_check(false, "Find a Venice borrower on the native calendar")


func counter_terms() -> Dictionary:
	return view.game._guild_terms(view.game.guild_jobs.job)


func open_freight_market() -> void:
	_click("去交易所")
	if not view.game.facility_open(0): _click("等到开门")
	if view.game.otto.scene == "market":
		read_otto("market")
		if not view.game.location.ends_with("_room"):
			_click("去交易所")
			if not view.game.facility_open(0): _click("等到开门")


func ship_guild_freight() -> void:
	_click("读取即时存档")
	fund_atlantic_voyage(18000)
	leave_otto_room()
	visit_daily_guild("transport",34,33)
	var ports: Array = view.game.discoveries.PORTS.data
	_click("运输货物 · %s → %s" % [ports[34].name,ports[33].name])
	save_and_reload()
	if errors or not leave_otto_port(160) or not follow_otto_route("london-freight-origin",160): return
	open_freight_market()
	var terms := counter_terms()
	var stock: int = view.game.merchant_stock(terms.good)
	_click("接受委托 · 报酬 %d 金币 · %d 箱%s" % [terms.reward,terms.quantity,view.game.MARKET_DATA.data.names[terms.good]])
	_check(view.game.merchant_stock(terms.good) == stock + terms.quantity, "Merchant actually loads the contracted freight")
	save_and_reload()
	if errors or not leave_otto_port(60) or not follow_otto_route("freight-outward",60): return
	open_freight_market()
	_click("交付委托货物")
	_check(view.game.merchant_stock(terms.good) == stock and view.game.guild_jobs.job.get("phase") == "claim",
		"Consignee unloads the exact freight and sends the captain back to the shipper")
	save_and_reload()
	if errors or not leave_otto_port(60) or not follow_otto_route("freight-return",60): return
	open_freight_market()
	var cash: int = view.game.balance
	_click("领取公会委托报酬")
	_check(view.game.balance == cash + terms.reward and view.game.guild_jobs.job.is_empty(), "Shipper pays for the delivered freight")
	print("Freight ", ports[34].name, " -> ", ports[33].name, ": ", terms.quantity,
		" ", view.game.MARKET_DATA.data.names[terms.good], ", collected ", view.game.balance - cash)
	save_and_reload()
	_check(view.game.guild_jobs.available_at(31, view.game.calendar_date(view.game._bank_elapsed_days), view.game.voyage_experience.navigation + view.game.voyage_experience.navigation_xp).size() == 3,
		"Settling London freight leaves the Dublin board available")


func hunt_a_pirate_for_the_guild() -> void:
	_click("读取即时存档")
	_check(view.game.current_port_id() == 29 and view.game.guild_jobs.settled.has("letter"),
		"Begin from the legitimate London letter reward save")
	if errors:
		return
	fund_atlantic_voyage(18000)
	leave_otto_room()
	visit_daily_guild("hunt", 29)
	_click("讨伐海盗 · 1 名 · 10000 金币")
	_check(view.game.guild_jobs.job.get("phase") == "active", "Accept the original pirate bounty")
	save_and_reload()
	if errors or not leave_otto_port(105) or not follow_otto_route("london-hunt", 105):
		return
	_check(view.game.guild_jobs.job.get("phase") == "claim", "A real pirate fleet defeat completes the bounty")
	save_and_reload()
	if errors or not leave_otto_port(105) or not follow_otto_route("hunt-london", 105):
		return
	_click("去公会")
	if not view.game.facility_open(6): _click("等到开门")
	var gold: int = view.game.balance
	var fame: int = view.game.piracy_fame
	_click("领取公会委托报酬")
	_check(view.game.balance == gold + 10000 and view.game.piracy_fame == fame + 300,
		"London pays the original bounty plus separate 300 piracy fame")
	save_and_reload()
	_check(view.game.guild_jobs.settled.has("hunt") and not view.game.act("guild_job_claim"), "Bounty cannot settle twice after a cold reload")


func start_otto_expedition() -> void:
	_click("新游戏")
	_click("选择奥托")
	_check(view.game != null and view.game.captain_id == "otto" and view.game.country_id == 3
		and view.game.current_port_id() == 29 and view.game.balance == 0 and not view.game.to_save().ship,
		"Otto starts in London with the English allegiance and no ship")
	if errors:
		return
	otto_facility(5, "commission")
	_check(view.game.balance == 300 and not view.game.to_save().ship, "The audience provides the actual opening budget")
	_check(view.game.equipped_weapon=="短剑" and view.game.equipped_armor=="硬皮甲" and view.game.court.rank==1 and view.game.has_privateer_permit(3),
		"Royal commission grants the original equipment, title and permit")
	otto_facility(2, "simpleton")
	_check(view.game.ship_name == "辛普尔顿号" and view.game.sailors == 20 and view.game.hold_capacity() == 80,
		"The first ship is the small, unarmed native starter")
	otto_facility(3, "pier")
	otto_facility(1, "matthew")
	var exchanges:=0
	while not errors and view.game.otto.duel!=null and exchanges<20:
		if exchanges in [0,3]:
			var held:Dictionary=view.game.otto.duel.save_state()
			save_and_reload()
			_check(view.game.otto.duel!=null and JSON.parse_string(JSON.stringify(view.game.otto.duel.save_state()))==JSON.parse_string(JSON.stringify(held)),"Matthew duel survives a cold load")
		var combat:Node=view.find_child("MatthewDuel",true,false)
		_check(combat!=null,"Matthew duel is playable from the tavern")
		if errors:return
		combat.emit_signal("selected",exchanges%6)
		exchanges+=1
	_check(view.game.otto.scene in ["matthew_win","matthew_loss","matthew_draw"],"Original outcome conversation")
	if errors:return
	read_otto(view.game.otto.scene)
	read_otto("matthew_joins")
	_check(view.game.otto.stage==Otto.SCOUT and not view.game.location.ends_with("_room") and "马修" in view.game.crew_names and view.game.balance==300,"Matthew joins and the pair return to the street")
	if errors or not leave_otto_port(28):
		return
	read_otto("scout")
	if errors or not follow_otto_route("scouting", 28):
		return
	_check(view.game.current_port_id() == 1 and view.game.sailors == 20, "Sail through actual waters to Seville")
	otto_facility(1, "seville")
	otto_facility(3, "bacchus")
	_check(view.game.ship_name == "巴克斯号" and view.game.sailors == 150 and view.game.water == 200
		and view.game.food == 200 and view.game.hold_capacity() == 550
		and view.game.campaign_flagship_profile().guns == 70 and view.game.campaign_flagship_profile().crew_max == 180,
		"Obtain the native Bacchus hull, crew, ordnance and provisions")
	if errors:
		return
	var before_launch:int=view.game.balance
	var hold_before: Dictionary = view.game.ship_manifest(0).duplicate()
	var escorts_before: Array = JSON.parse_string(JSON.stringify(view.game.fleet_prizes))
	save_and_reload()
	_check(view.game.ship_name == "巴克斯号" and view.game.balance == before_launch
		and view.game.ship_manifest(0) == hold_before and view.game.ship_supply(0, "ammo") == 700
		and view.game.ship_supply(0, "food") == 2000 and view.game.ship_supply(0, "water") == 2000
		and JSON.parse_string(JSON.stringify(view.game.fleet_prizes)) == escorts_before,
		"Reload the newly acquired flagship at the pier with its stores and fleet intact")
	if errors: return
	depart()
	read_otto("launch")
	_check(view.game.balance==before_launch+10000,"The captain's cabin contains ten thousand coins")
	_check(view.game.otto.stage == Otto.PURSUER and view.game.is_at_sea() and view.game.piracy_fame == 0,
		"The second actual launch arms the pursuit without granting fame")
	save_and_reload()


func fight_first_pursuer() -> void:
	_click("读取即时存档")
	_check(view.game.captain_id == "otto" and view.game.otto.stage == Otto.PURSUER, "Resume the real Bacchus launch")
	if errors or not follow_otto_route("bacchus", 120):
		return
	otto_facility(1, "pursuer")
	if errors or not leave_otto_port(150):
		return
	_check(view.game.otto.target.distance_to(view.sea._ship) <= 2.5, "Sortie brings the authentic pursuer into contact")
	if errors:
		return
	view.sea.request_dock()
	fight_otto_mission()
	read_otto("victory")
	_check(view.game.otto.stage == Otto.FIVE_THOUSAND and view.game.piracy_fame == 2152,
		"Victory settles ordinary 1,652 plus the separate 500 story Fame")
	save_and_reload()


func reach_first_fame_gate() -> void:
	_click("读取即时存档")
	_check(view.game.otto.stage == Otto.FIVE_THOUSAND and view.game.piracy_fame == 2152, "Use the actual pursuit result")
	if errors or not follow_otto_route("early_fame", 150):
		return
	otto_facility(1, "ghost_story")
	_check(view.game.otto.stage == Otto.GHOST and view.game.piracy_fame >= 5000,
		"Only accrued battle fame advances the London tavern")
	save_and_reload()
	print("Otto earned ", view.game.piracy_fame, " real piracy fame")


func earn_orders_for_the_armada() -> void:
	_click("读取即时存档")
	_check(view.game.otto.stage == Otto.GHOST and view.game.piracy_fame >= 5000, "Start from the earned London tavern checkpoint")
	if errors:
		return
	otto_facility(3, "ghost")
	if errors or not leave_otto_port(95) or not follow_otto_route("london-bordeaux", 95, 23):
		return
	otto_facility(0, "market")
	reach_later_meeting()
	if errors:
		return
	fund_atlantic_voyage(15000)
	if errors or not leave_otto_port(150) or not follow_otto_route("bordeaux-seville", 150):
		return
	if not reintercept_spanish_patrols(30000):
		return
	receive_armada_orders()


func receive_armada_orders() -> void:
	if not leave_otto_port(140) or not follow_otto_route("seville-london", 140):
		return
	dispatch_armada_in_london()


func dispatch_armada_in_london() -> void:
	if view.game.otto.stage == Otto.INTELLIGENCE:
		leave_otto_room()
		_click("去出港所")
		_check(view.game.otto.scene.is_empty() and view.game.otto.stage == Otto.REPORT,
			"The twenty-thousand transition has no scene")
	_check(view.game.piracy_fame >= 20000 and view.game.otto.stage in [Otto.REPORT,Otto.ROYAL_ORDER],
		"An actual fleet campaign reaches twenty thousand and earns intelligence")
	if view.game.otto.stage == Otto.REPORT:
		otto_facility(3, "royal_order")
	_check(view.game.piracy_fame >= 30000 and view.game.otto.stage == Otto.ROYAL_ORDER,
		"The coastal campaign reaches thirty thousand for the next royal order")
	otto_facility(5, "audience")
	otto_facility(6, "guild")
	_check(view.game.otto.stage == Otto.ARMADA_ONE and view.game.otto.target == Vector2(163, 296),
		"The London guild dispatches the next actual mission")
	save_and_reload()
	print("Otto earned naval orders with ", view.game.piracy_fame, " organic piracy fame and ", view.game.balance, " gold")


func reintercept_spanish_patrols(target_fame: int) -> bool:
	var voyage := 0
	var best_fame: int = view.game.piracy_fame
	var last_gain := 0
	while view.game.piracy_fame < target_fame:
		if voyage - last_gain >= 360:
			_check(false, "No piracy fame gain in 360 passages at %d/%d" % [best_fame, target_fame])
			return false
		if view.game.balance<4000:
			fund_atlantic_voyage(10000)
		var homeland_departure: bool=view.game.current_port_id()==1
		if errors or not leave_otto_port(170): return false
		if homeland_departure:
			for _encounter in 4:
				var contact: Dictionary = view.game.fleet_contacts.nearest(view.sea._ship,view.game._sea_days)
				if contact.get("id","") not in ["md-15","md-16"]: break
				if not fight_ordinary_fleet(contact.id): return false
			if view.game.piracy_fame>=target_fame:
				_click("停靠塞维利亚")
				return not errors
		if not follow_otto_route("seville-lisbon" if homeland_departure else "lisbon-seville",170):
			return false
		if voyage%12==0: save_and_reload()
		if errors: return false
		voyage += 1
		if view.game.piracy_fame > best_fame:
			best_fame = view.game.piracy_fame
			last_gain = voyage
	return true


func bargain_with_london_informant() -> void:
	_click("读取即时存档")
	_check(view.game.otto.stage == Otto.GHOST and view.game.piracy_fame >= 5000, "Load the real London checkpoint before the optional lead")
	otto_facility(3, "ghost")
	if errors or not leave_otto_port(95) or not follow_otto_route("london-bordeaux", 95, 23):
		return
	otto_facility(0, "market")
	reach_later_meeting()
	if errors:
		return
	fund_atlantic_voyage(15000)
	if errors or not leave_otto_port(150) or not follow_otto_route("bordeaux-seville",150):
		return
	if not reintercept_spanish_patrols(15000): return
	if not leave_otto_port(140) or not follow_otto_route("seville-london",140): return
	_check(view.game.piracy_fame >= 15000 and view.game.piracy_fame<20000, "Battle-earned fame reaches the original 15,000-only lead")
	fund_atlantic_voyage(10000)
	var gold: int = view.game.balance
	otto_facility(1, "offer_intro", "听听消息")
	read_otto("offer", "还价")
	read_otto("bargain")
	_check(view.game.otto.offer_paid and view.game.otto.informed and view.game.balance == gold - 5000,
		"The negotiated lead costs exactly 5,000 gold and is remembered")
	save_and_reload()
	_check(view.game.otto.offer_paid and view.game.balance == gold - 5000, "Cold load retains the purchased lead and exact debit")


func reach_later_meeting() -> void:
	for attempt in 10:
		if errors or not view.game.otto.scene.is_empty():
			break
		leave_otto_room()
		_click("去酒馆")
		if not view.game.facility_open(1) and view.game.otto.scene.is_empty():
			_click("等到开门")
		if view.game.otto.scene == "meeting_early":
			read_otto("meeting_early")
		for action: Dictionary in view.game.actions():
			if action.id == "otto_wait_meeting":
				_click("在酒馆等到约定时刻")
				break
	_check(view.game.otto.scene in ["meeting", "missed"], "Actual port time reaches the conversation window")
	if not errors:
		read_otto(view.game.otto.scene)


func pursue_the_armada() -> void:
	_click("读取即时存档")
	_check(view.game.otto.stage == Otto.ARMADA_ONE and view.game.current_port_id() == 29,
		"Start from the real London guild commission")
	if not errors:
		fund_atlantic_voyage(15500)
	if errors or not leave_otto_port(110) or not follow_otto_route("armada_first", 110):
		return
	_check(view.game.otto.stage == Otto.ARMADA_TWO and view.game.otto.target == Vector2(1894, 542),
		"First victory awards fame and moves the remaining Armada")
	if errors or not leave_otto_port(150) or not follow_otto_route("atlantic", 255):
		return
	finish_armada_voyage()


func resume_second_armada(load_autosave := true) -> void:
	if load_autosave: _click("继续自动存档")
	_check(view.game.otto.stage == Otto.ARMADA_TWO and view.game.is_at_sea() and view.sea._ship.x > 1800,
		"Resume from the unedited autosave after the Atlantic crossing")
	if errors or not sail_trade_waters([[1896, 541]]):
		return
	view.sea.request_dock()
	fight_otto_mission()
	read_otto("armada_two")
	_click("停靠圣多明各")
	finish_armada_voyage()


func finish_armada_voyage() -> void:
	if errors:
		return
	_check(view.game.otto.stage == Otto.INTERCESSION and view.game.otto.target == Vector2(1977, 678),
		"Second victory physically relocates the Armada to South America")
	if errors or not leave_otto_port(145) or not follow_otto_route("armada_third", 145):
		return
	_check(view.game.otto.stage == Otto.THIRTY_THOUSAND, "Accept the actual intervention and let the fleet sail")
	if not errors:
		open_challenge_chapter()
		return_to_bordeaux()


func return_to_bordeaux() -> void:
	if not errors:
		fund_atlantic_voyage(11000)
	if errors or not leave_otto_port(255) or not follow_otto_route("return_europe", 255):
		return
	if view.game.otto.stage == Otto.THIRTY_THOUSAND:
		open_challenge_chapter()
	_check(view.game.otto.stage == Otto.CHALLENGE and view.game.current_port_id() == 27,
		"Return to the expected continental port for the challenge")
	save_and_reload()


func open_challenge_chapter() -> void:
	leave_otto_room()
	_click("去出港所")
	_check(view.game.otto.stage==Otto.CHALLENGE and view.game.otto.scene.is_empty(), "The last fame gate progresses without a messenger")


func fund_atlantic_voyage(target_gold: int) -> void:
	leave_otto_room()
	_click("去造船厂")
	if not view.game.facility_open(2):
		_click("等到开门")
	var original: int = view.game.balance
	for attempt in view.game.fleet_prizes.size():
		if view.game.balance >= target_gold:
			break
		var sales: Array = view.game.actions().filter(func(action): return action.id.begins_with("fleet_yard_sell_"))
		if sales.is_empty():
			break
		_click(sales[0].label)
		if errors:
			return
	_check(view.game.balance >= target_gold, "Sell uncrewed prizes to fund the true Atlantic crossing")
	print("Otto sells acquired prize vessels for ", view.game.balance - original, " gold")


func complete_appointment_and_ending() -> void:
	_click("读取即时存档")
	_check(view.game.otto.stage == Otto.CHALLENGE and view.game.current_port_id() == 27,
		"Resume after the genuine Armada victories")
	if errors:
		return
	otto_facility(1, "challenge", "接受约战")
	read_otto("accepted_challenge")
	otto_facility(4, "deployment")
	_check(view.game.otto.stage == Otto.LAST_BATTLE and view.game.otto.challenged
		and view.game._bank_elapsed_days < view.game.otto.due and view.game.otto.target.x < 0,
		"Accepting the monthly appointment leaves the final fleet undispatched before the date")
	if errors:
		return
	_click("在旅馆等到约定日期")
	_check(view.game._bank_elapsed_days == view.game.otto.due, "A legal inn stay advances the ordinary calendar to the appointment")
	if errors or not leave_otto_port(100):
		return
	_check(view.game.otto.target.distance_to(view.sea._ship) <= 2.5, "On-time sortie brings the opponent into contact")
	if errors:
		return
	view.sea.request_dock()
	fight_otto_mission()
	read_otto("last_victory")
	_click("停靠波尔多")
	if errors or not leave_otto_port(100) or not follow_otto_route("bordeaux-london", 100):
		return
	otto_facility(5, "ending")
	_check(view.game.otto.is_complete(), "The actual palace audience reaches Fin")
	save_and_reload()
	_check(view.game.otto.is_complete(), "Fin survives the final cold load")
	print("Otto Fin with ", view.game.piracy_fame, " piracy fame, ", view.game.sailors, " crew")


func follow_otto_route(route: String, stock: int, arrival_tick := -1) -> bool:
	var legs: Array = passages[route]
	for index in legs.size():
		var leg: Dictionary = legs[index]
		var points: Array = leg.points
		if route == "freight-outward":
			var split := maxi(1, points.size() / 2)
			if not sail_trade_waters(points.slice(0, split)): return false
			var position: Vector2 = view.sea._ship
			var job: Dictionary = view.game.guild_jobs.job.duplicate(true)
			var loaded_units: int = view.game.merchant_stock(int(job.accepted_cargo[0]))
			var water: int = view.game.water
			save_and_reload()
			if errors: return false
			_check(view.game.is_at_sea() and view.sea._ship.is_equal_approx(position)
				and view.game.guild_jobs.job == job and view.game.water == water
				and view.game.merchant_stock(int(job.accepted_cargo[0])) == loaded_units, "Reopen the laden convoy at sea")
			if errors: return false
			points = points.slice(split)
		if not sail_trade_waters(points):
			return false
		_check(view.game.sailors > 0 and view.game.water > 0 and view.game.food > 0, "Active crew and supplies on " + route)
		if errors:
			return false
		match leg.kind:
			"port":
				if index + 1 == legs.size() and arrival_tick >= 0 and not tack_until(arrival_tick):
					return false
				_click("停靠" + str(view.game.discoveries.PORTS.data[int(leg.target)].name))
				if index + 1 < legs.size() and not leave_otto_port(stock):
					return false
			"fleet":
				if leg.target in ["md-15","md-16"] and leg.target in view.game.fleet_contacts.save_state().resolved:
					continue
				if not fight_ordinary_fleet(leg.target):
					return false
			"mission":
				view.sea.request_dock()
				if view.game.otto.scene == "spare":
					read_otto("spare")
					if OS.get_environment("VOYAGE_OTTO_REFUSE_SPARE") == "1":
						view.sea.request_dock()
						read_otto("promise_warning")
						_check(view.game.otto.battle == null and view.game.otto.stage == Otto.THIRTY_THOUSAND,
							"The intervention vetoes the attempt without starting another battle")
				else:
					fight_otto_mission()
					if view.game.otto.scene in ["armada_one", "armada_two"]:
						read_otto(view.game.otto.scene)
		if errors:
			return false
	return true


func tack_until(tick: int) -> bool:
	for step in 440:
		if view.game.seville_tick == tick:
			return true
		view.sea._advance(Vector2.LEFT if step % 2 == 0 else Vector2.RIGHT, 0.25)
	_check(false, "Physically tack in the roadstead to the desired port hour")
	return false


func leave_otto_port(stock_target: int) -> bool:
	if not view.game.at_supply_pier():
		leave_otto_room()
		_click("去出港所")
	if view.game.otto.scene in ["intelligence", "royal_order", "challenge_news","nantes_reminder","offshore_reminder","domingo_reminder","amazon_reminder"]:
		print("Threshold ", view.game.piracy_fame, " at ", view.game.port_display_name())
		read_otto(view.game.otto.scene)
	if errors:
		return false
	for kind: String in ["water", "food"]:
		var stock: int = view.game.water if kind == "water" else view.game.food
		var use := mini(stock_target - stock, view.game.supply_limit(kind))
		if use > 0:
			_supply(kind, use)
	print("Otto provisions ", view.game.water, "/", view.game.food, "; ", view.game.balance, " gold")
	depart()
	return not errors


func fight_ordinary_fleet(id: String) -> bool:
	var contact: Dictionary = view.game.fleet_contacts.nearest(view.sea._ship, view.game._sea_days)
	if contact.is_empty():
		var target: Vector2 = view.game.fleet_contacts._fleet_position(id, view.game._sea_days)
		if target.is_finite() and target.distance_to(view.sea._ship) <= 12:
			if not sail_trade_waters([[int(target.x), int(target.y)]]): return false
			contact = view.game.fleet_contacts.nearest(view.sea._ship, view.game._sea_days)
	_check(not contact.is_empty() and contact.id == id, "Intercept %s on sea day %d at %s; target %s, nearest %s" % [
		id, view.game._sea_days, view.sea._ship, view.game.fleet_contacts._fleet_position(id, view.game._sea_days), contact.get("id", "none")])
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
	_check(view.game.fleet_battle.snapshot().result == "win", "Win fleet duel " + id)
	if errors:
		return false
	_click("确认海战结算")
	print("Otto fairly won ", id, " (seed ", seed_value, "); fame ", view.game.piracy_fame)
	return not errors


func fight_otto_mission() -> void:
	if view.game.otto.scene=="last_encounter":read_otto("last_encounter")
	_check(view.game.otto.battle != null, "Normal contact starts the story fleet battle")
	if errors:
		return
	press_battle_button("move_west")
	press_battle_button("head_move_north")
	press_battle_button("accept_challenge")
	if errors:
		return
	_check(view.game.otto.battle.snapshot().duel.phase == "defense", "The configured special duel begins on defense")
	save_and_reload()
	for duel_count in 7:
		var state: Dictionary = view.game.otto.battle.snapshot()
		if not str(state.result).is_empty():
			break
		if state.duel.is_empty():
			press_battle_button("challenge_flagship")
		if errors:
			return
		print("Otto duel seed ", view.game.otto.battle.save_state().duel_seed, " attempt ", duel_count + 1)
		play_commander_hand(func(): return view.game.otto.battle)
		if errors:
			return
	_check(view.game.otto.battle.snapshot().result == "win", "Resolve the actual mission victory")
	if errors:
		return
	save_and_reload()
	_click("确认海战结算")


func otto_facility(slot: int, scene: String, choice := "继续") -> void:
	if errors:
		return
	leave_otto_room()
	_click("去" + str(view.game.facility_name(slot)))
	if view.game.otto.scene.is_empty() and not view.game.facility_open(slot):
		_click("等到开门")
	read_otto(scene, choice)


func leave_otto_room() -> void:
	if view.game.location.ends_with("_room"):
		_click("回到" + str(view.game.port_display_name()) + "街头")


func read_otto(scene: String, final_choice := "继续") -> void:
	_check(view.game.otto.scene == scene, "Expected Otto scene %s, got %s" % [scene, view.game.otto.scene])
	if errors:
		return
	var pages: int = Otto.LINES.data[scene].size()
	for index in pages:
		_check(view.game.otto.scene == scene and view.game.otto.page == index, "Read page %d of %s" % [index, scene])
		if index == mini(2, pages - 1):
			save_and_reload()
		if errors:
			return
		_click(final_choice if index == pages - 1 else "继续")
		if scene=="launch" and index==5:save_and_reload()
	print("Completed Otto ", scene, " (", pages, " pages)")
