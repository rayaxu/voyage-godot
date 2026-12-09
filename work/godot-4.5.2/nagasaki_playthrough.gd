extends "massawa_playthrough.gd"

const Nagasaki = preload("res://joao_nagasaki.gd")


func _run() -> void:
	save_directory = OS.get_environment("VOYAGE_TEST_SLOT_DIR")
	if save_directory.is_empty():
		printerr("An isolated VOYAGE_TEST_SLOT_DIR is required")
		quit(1)
		return
	var path: String = get_script().resource_path.get_base_dir().path_join("nagasaki_helm.json")
	passages = JSON.parse_string(FileAccess.get_file_as_string(path))
	_open()
	var segment := OS.get_environment("VOYAGE_NAGASAKI_TEST_SEGMENT")
	match segment:
		"expedition":
			earn_nagasaki_fame()
		"request":
			nagasaki_request()
		"lisbon-dialogue":
			lisbon_farewell_visits()
		"outbound":
			sail_to_nagasaki(false)
		"captain-outbound":
			sail_to_nagasaki(true)
		"farewell":
			nagasaki_farewell()
		"captain-warning":
			nagasaki_captain_warning()
		"sail-after-farewell":
			sail_after_farewell()
		_:
			_check(false, "Unknown Nagasaki segment " + segment)
	print("Nagasaki ", segment, ": ", errors, " check failures")
	_close()
	quit(1 if errors else 0)


func earn_nagasaki_fame() -> void:
	_click("读取即时存档")
	var resume_at_collector: bool = view.game.location == "bordeaux_room" and view.game.seville_slot == 7 and view.game.adventure_fame < Nagasaki.FAME_REQUIRED
	_check((view.game.location == "massawa" or resume_at_collector) and view.game.massawa.stage == Massawa.COMPLETE
		and "王家宝冠" in view.game.inventory, "Load the completed Massawa chapter with the crown")
	if errors:
		return
	check_party()
	if resume_at_collector: _click("回到波尔多街头")
	_click("去出港所")
	var base: String = get_script().resource_path.get_base_dir()
	var routes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base.path_join("ernst_run_helm.json")))
	var trips: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base.path_join("ernst_village_detours.json")))
	var atlas: Array = routes["atlas-expedition"]
	var asia: Array = routes["royal-asia"]
	var pacific: Array = routes["royal-more"]
	var america: Array = routes["royal-america"]
	var polar: Array = routes["academy-americas"]
	var legs := atlas.slice(13, 22) + asia.slice(12, 16) + pacific.slice(24, 30) + asia.slice(16, 34) + america.slice(0, 26) + polar.slice(11, 13) + america.slice(26, 32)
	if resume_at_collector: legs.clear()
	# Random discoveries can leave this particular itinerary below the gate.
	# Both additional circuits leave Bordeaux and bring the reports back there.
	legs.append_array(routes["paula-expedition"].slice(4, 21))
	legs.append_array(pacific.slice(1, 32)) # Bordeaux to Quanzhou
	var offshore: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base.path_join("fame40_helm.json")))
	legs.append_array(offshore["fame-expedition"])
	var ledger = view.game.discoveries
	for leg: Dictionary in legs:
		var id := int(leg.id)
		if view.game.at_supply_pier():
			var port: int = view.game.current_port_id()
			for trip: Dictionary in trips.get(str(port), []):
				var village := int(trip.id)
				if pursuit_report_fame() >= Nagasaki.FAME_REQUIRED: break
				if ledger.has_finding(village) or ledger.site_locked(ledger.VILLAGES.data[village-130]): continue
				adjust_provisions(36)
				depart()
				if errors or not sail_trade_waters(trip.points): return
				search_site(village)
				if errors or not sail_trade_waters(trip.back): return
				_click("停靠" + ("阿克苏姆" if port == 74 else str(ledger.PORTS.data[port].name)))
				if not view.game.at_supply_pier(): _click("去出港所")
			adjust_provisions(int(leg.get("water_goal", 36)))
			depart()
		if errors or not sail_trade_waters(leg.points): return
		if id < 0:
			var locked: bool = ledger.site_locked(ledger.PORTS.data[-id])
			_check(ledger.has_sighted(-id) == (not locked), "Offshore sighting respects the current chapter at %d" % -id)
		elif id >= 130:
			if not ledger.has_finding(id) and not ledger.site_locked(ledger.VILLAGES.data[id-130]): search_site(id)
		else:
			_click("停靠" + ("阿克苏姆" if id == 74 else str(ledger.PORTS.data[id].name)))
			if id == 27:
				_click("去收藏家宅邸")
				var expected := pursuit_report_fame()
				for report: Dictionary in ledger.pending_reports():
					_click("报告发现 · " + str(report.finding))
				_check(view.game.adventure_fame == expected, "Collector must credit every report")
				if view.game.adventure_fame >= Nagasaki.FAME_REQUIRED: break
				_click("回到波尔多街头")
				_click("去出港所")
			elif not view.game.at_supply_pier(): _click("去出港所")
		check_party()
		print("Visited ", id, " fame with pending reports ", pursuit_report_fame())
		if errors: return
	if errors: return
	_check(view.game.adventure_fame >= 30000 and view.game.location == "bordeaux_room",
		"Natural expedition must clear 30,000 fame at the Bordeaux collector")
	if errors: return
	save_and_reload()
	_check(view.game.adventure_fame >= 30000, "Bordeaux cold save must retain voyage fame")


func sail_trade_waters(points: Array) -> bool:
	var helm: Sea = view.sea
	var goals := [helm._ship.floor() + Vector2(0.25, 0.25)]
	for pair: Array in points:
		goals.append(Vector2(pair[0] + 0.25, pair[1] + 0.25))
	for goal: Vector2 in goals:
		var offset := helm._longitude_delta(helm._ship, goal)
		while offset.length() > 0.002:
			var before := helm._ship
			helm._advance(offset.normalized(), minf(0.25, offset.length()))
			if not is_instance_valid(view.sea) or helm._longitude_delta(before, helm._ship).length() < 0.001:
				_check(false, "Navigation halted at %s toward %s" % [before, goal])
				return false
			offset = helm._longitude_delta(helm._ship, goal)
	return true


func adjust_provisions(water_goal: int) -> void:
	for kind: String in ["water", "food"]:
		var goal := water_goal if kind == "water" else 80 - water_goal
		var stock: int = view.game.water if kind == "water" else view.game.food
		if stock > goal:
			_supply(kind, stock - goal, true)
	for kind: String in ["water", "food"]:
		var goal := water_goal if kind == "water" else 80 - water_goal
		var stock: int = view.game.water if kind == "water" else view.game.food
		var purchase := mini(goal - stock, view.game.supply_limit(kind))
		if purchase > 0:
			_supply(kind, purchase)


func search_site(id: int) -> void:
	var ledger = view.game.discoveries
	_click("上岸探访村落")
	_check(ledger.village_id == id, "Expected to find village %d" % id)
	if errors:
		return
	for attempt in 20:
		_click("探索")
		if ledger.pending_reports().any(func(site): return site.id == id):
			break
		if view.game.food < 2:
			break
		_click("款待村民 · 2 桶粮食")
	_check(ledger.pending_reports().any(func(site): return site.id == id), "Failed to secure village report %d" % id)
	_click("返回船上")


func depart() -> void:
	_click("离开" + str(view.game.port_display_name()) if view.game.location.ends_with("_room") else "出港")
	if not view.game.is_at_sea():
		_click("确认出港")


func check_party(enrico_expected := true) -> void:
	var data: Dictionary = view.game.to_save()
	_check(view.game.sailors > 0 and bool(data.enrico) == enrico_expected and data.stowaway_step == -2
		and view.game.prize_ship_name == "拉·雷亚尔号" and "王家宝冠" in view.game.inventory,
		"The expedition must retain a living crew, Enrico, Domingo, the captured flagship and crown")


func nagasaki_request() -> void:
	_click("读取即时存档")
	var fame_before: int = view.game.adventure_fame
	_check(view.game.adventure_fame >= Nagasaki.FAME_REQUIRED and view.game.nagasaki.stage == Nagasaki.WAITING,
		"Start from the organic report checkpoint before the request")
	_check(not view.game.nagasaki.is_japan_unlocked() and not view.game.discoveries.japan_unlocked,
		"Japan stays unavailable before Enrico's request")
	if errors:
		return
	_click("回到波尔多街头")
	_click("去出港所")
	_check(view.game.nagasaki.scene.is_empty(), "Bordeaux port office should not trigger Enrico's request")
	_click("回到波尔多街头")
	_click("去酒馆")
	if not view.game.facility_open(1):
		_click("等到开门")
	read_nagasaki_scene("request")
	_check(view.game.nagasaki.stage == Nagasaki.TO_NAGASAKI and view.game.discoveries.japan_unlocked,
		"Finishing Enrico's request unlocks the Japanese coast")
	_check(view.game.adventure_fame == fame_before, "Request should not award the farewell fame early")
	save_and_reload()
	_check(view.game.nagasaki.is_japan_unlocked() and view.game.discoveries.japan_unlocked,
		"Cold load must preserve access to Japan")


func lisbon_farewell_visits() -> void:
	_click("读取即时存档")
	_check(view.game.nagasaki.stage == Nagasaki.TO_NAGASAKI, "Expected Japan request complete")
	if errors:
		return
	if view.game.location == "bordeaux_room":
		_click("回到波尔多街头")
	_click("去出港所")
	if not follow_passage("bordeaux-lisbon"):
		return
	for visit: Array in [
		["回宅邸", "lisbon_manor", 7], ["去王宫", "lisbon_palace", 5], ["去红鲸亭", "lisbon_tavern", 1]
	]:
		if view.game.location != "square":
			_click("回到港区")
		_click(visit[0])
		if int(visit[2]) != 7 and not view.game.Seville.is_open(int(visit[2]), view.game.seville_tick):
			_click("等到开门")
		read_nagasaki_scene(visit[1])
		_check(view.game.nagasaki.stage == Nagasaki.TO_NAGASAKI, "Optional Lisbon visits must preserve Nagasaki objective")
		check_party()
		if errors:
			return
	if view.game.location != "square":
		_click("回到港区")
	_click("去出港所")
	save_and_reload()


func sail_to_nagasaki(assign_captain: bool) -> void:
	_click("读取即时存档")
	_check(view.game.location == "pier" and view.game.nagasaki.stage == Nagasaki.TO_NAGASAKI,
		"Expected Lisbon pier after the departure conversations")
	if errors:
		return
	if assign_captain:
		_click("任命恩里科为俘获船船长")
		_check(view.game.prize_captain == "enrico", "Assign Enrico to La Real through the port office")
	var before: int = view.game.adventure_fame
	_check(not view.game.discoveries.has_sighted(99), "Nagasaki should not be pre-discovered")
	if errors or not follow_passage("lisbon-nagasaki"):
		return
	_check(view.game.location == "nagasaki" and is_instance_valid(view.street) and view.street._map != null,
		"Physically dock and load the native Nagasaki town")
	_check(view.game.discoveries.has_sighted(99) and view.game.adventure_fame >= before + 175,
		"Nagasaki sighting should award 175 adventure fame during approach")
	check_party()
	save_and_reload()
	_check(view.game.location == "nagasaki" and view.game.nagasaki.stage == Nagasaki.TO_NAGASAKI,
		"Reload after docking must not skip the Nagasaki facilities")


func nagasaki_farewell() -> void:
	_click("读取即时存档")
	_check(view.game.location == "nagasaki" and view.game.prize_captain != "enrico",
		"Default farewell begins on the Nagasaki street with Enrico free to leave")
	if errors:
		return
	_click("去酒馆")
	if not view.game.facility_open(1):
		_click("等到开门")
	read_nagasaki_scene("nagasaki_tavern")
	check_party()
	if errors:
		return
	if view.game.location == "nagasaki_room":
		_click("回到长崎街头")
	finish_enrico_departure()


func nagasaki_captain_warning() -> void:
	_click("读取即时存档")
	_check(view.game.location == "nagasaki" and view.game.prize_captain == "enrico",
		"Alternate branch begins on the Nagasaki street with Enrico captaining La Real")
	if errors:
		return
	var fame: int = view.game.adventure_fame
	_click("去出港所")
	read_nagasaki_scene("captain_warning")
	_check(view.game.nagasaki.stage == Nagasaki.TO_NAGASAKI and view.game.to_save().enrico
		and view.game.adventure_fame == fame, "An assigned Enrico cannot leave or grant fame")
	if errors:
		return
	if view.game.location == "nagasaki":
		# The warning returns outside, so appoint the new captain through a neighboring port.
		_click("离开长崎")
		if not view.game.is_at_sea():
			_click("确认出港")
		if not follow_open_port_leg("nagasaki-lisbon", 0):
			return
		if not view.game.at_supply_pier(): _click("去出港所")
		_click("任命洛克为俘获船船长")
		_check(view.game.prize_captain == "rocco", "Rocco takes the captaincy through the supply pier")
		depart()
		if not follow_open_port_leg("quanzhou-nagasaki", 0):
			return
	_check(view.game.location == "nagasaki", "Revisit Nagasaki after appointing Rocco")
	finish_enrico_departure()


func follow_open_port_leg(passage: String, index: int) -> bool:
	var leg: Dictionary = passages[passage][index]
	if errors or not travel(leg.points):
		return false
	var site: Dictionary = view.game.discoveries.PORTS.data[int(leg.id)]
	_click("停靠" + str(site.name))
	return errors == 0


func finish_enrico_departure() -> void:
	var before: int = view.game.adventure_fame
	_click("去出港所")
	read_nagasaki_scene("farewell")
	if errors:
		return
	_check(view.game.nagasaki.stage == Nagasaki.COMPLETE and not view.game.to_save().enrico
		and view.game.adventure_fame == before + 1000, "Farewell removes Enrico and grants 1,000 fame once")
	check_party(false)
	save_and_reload()
	_check(view.game.nagasaki.stage == Nagasaki.COMPLETE and not view.game.to_save().enrico
		and view.game.adventure_fame == before + 1000, "Cold load preserves the farewell and one-time reward")


func sail_after_farewell() -> void:
	_click("读取即时存档")
	_check(view.game.nagasaki.stage == Nagasaki.COMPLETE and not view.game.to_save().enrico,
		"The ship must continue without rehiring Enrico")
	if errors:
		return
	var before: int = view.game.adventure_fame
	if view.game.location == "nagasaki_room":
		_click("回到长崎街头")
	_click("去出港所")
	_check(view.game.nagasaki.scene.is_empty(), "Reentering Nagasaki pier must not repeat the farewell")
	provision()
	depart()
	if errors or not follow_open_port_leg("nagasaki-lisbon", 0):
		return
	_check(view.game.current_port_id() == 94 and view.game.adventure_fame == before, "Sail back to Quanzhou with awards intact")
	check_party(false)
	save_and_reload()


func read_nagasaki_scene(scene: String) -> void:
	var pages: int = Nagasaki.LINES[scene].size()
	for page in pages:
		var story = view.game.nagasaki
		_check(story.scene == scene and story.page == page,
			"Expected %s page %d, found %s" % [scene, page, story.save_state()])
		if errors:
			return
		if page == mini(2, pages - 1):
			var snapshot: Dictionary = story.save_state()
			save_and_reload()
			_check(view.game.nagasaki.save_state() == snapshot, "Cold load must retain " + scene)
		_click("继续")
	_check(view.game.nagasaki.scene.is_empty(), "End " + scene)
	print("Completed Nagasaki scene ", scene, " (", pages, " pages), adventure fame ", view.game.adventure_fame)
