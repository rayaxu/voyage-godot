extends "atlantic_playthrough.gd"

func _run() -> void:
	save_directory = OS.get_environment("VOYAGE_TEST_SLOT_DIR")
	_open()
	_click("继续自动存档")
	_check(view.game.crown.stage == 6 and view.game.location == "pier", "Continue at Lisbon after the prince's farewell")
	var path: String = get_script().resource_path.get_base_dir().path_join("pursuit_helm.json")
	var legs: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	var detours: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path.get_base_dir().path_join("ernst_village_detours.json")))
	provision()
	depart()
	for leg: Dictionary in legs:
		if not travel(leg.points): break
		var ledger = view.game.discoveries
		var id := int(leg.id)
		if leg.op == "search":
			if not ledger.site_locked(ledger.VILLAGES.data[id-130]) and not ledger.has_finding(id):
				search_pursuit_site(id)
		elif leg.op == "sight":
			_check(ledger.has_sighted(id), "Sight %d" % id)
		else:
			var port_name: String = ledger.PORTS.data[id].name
			var berth: Vector2 = view.game.Harbors.berth(id)
			var old_berth: Array = leg.points.back()
			if not travel([[berth.x, old_berth[1]], [berth.x, berth.y]]): break
			_click("停靠" + port_name)
			if id == 27:
				_click("去收藏家宅邸")
				for report: Dictionary in ledger.pending_reports():
					_click("报告发现 · "+str(report.finding))
				_check(view.game.adventure_fame >= 8000, "Natural reward below gate")
				break
			if not view.game.at_supply_pier(): _click("去出港所")
			_check(view.game.at_supply_pier(),"Port %d provisions" % id)
			for side_trip: Dictionary in detours.get(str(id), []):
				if errors or pursuit_report_fame() >= 8000: break
				var site := int(side_trip.id)
				if ledger.has_finding(site) or ledger.site_locked(ledger.VILLAGES.data[site-130]): continue
				provision()
				depart()
				if not travel(side_trip.points): break
				search_pursuit_site(site)
				if errors or not travel(side_trip.back): break
				_click("停靠" + port_name)
				if not view.game.at_supply_pier(): _click("去出港所")
			provision()
			depart()
			if not travel([[berth.x, old_berth[1]], old_berth]): break
		print(leg.op," ",id,"　fame ",view.game.adventure_fame,"　crew ",view.game.sailors)
		if errors: break
	if errors == 0: after_reports()
	print("Farewell checkpoint to Bordeaux post-expedition: ",errors," errors; adventure fame ",view.game.adventure_fame)
	_close()
	quit(1 if errors else 0)

func pursuit_report_fame() -> int:
	var expected: int = view.game.adventure_fame
	var ledger = view.game.discoveries
	for report: Dictionary in ledger.pending_reports():
		expected += ledger._report_fame(int(ledger.VILLAGES.data[int(report.id)-130].importance))
	return expected

func search_pursuit_site(id: int) -> void:
	var ledger = view.game.discoveries
	_click("上岸探访村落")
	_check(ledger.village_id == id, "Village landing %d" % id)
	if errors: return
	for attempt in 20:
		_click("探索")
		if ledger.has_finding(id) or view.game.food < 2: break
		_click("款待村民 · 2 桶粮食")
	_check(ledger.has_finding(id), "Discover %d" % id)
	_click("返回船上")

func read_scene(expected: String, pages: int) -> void:
	for n in pages:
		_check(view.game.pursuit.scene == expected and view.game.pursuit.page == n, "Expected %s page %d" % [expected,n])
		if errors: return
		if n == 2:
			_click("即时存档")
			_click("回标题")
			_close()
			_open()
			_click("读取即时存档")
			_check(view.game.pursuit.scene == expected and view.game.pursuit.page == n, "Cold resume " + expected)
		_click("继续")

func after_reports() -> void:
	_click("回到波尔多街头")
	_click("去出港所")
	_check(view.game.pursuit.stage == 2, "8000 gate")
	_click("回到波尔多街头")
	_click("去酒馆")
	if view.game.pursuit.scene.is_empty(): _click("等到开门")
	read_scene("rumor",5)
	if errors: return
	_click("去酒馆")
	read_scene("ambush",6)
	if errors: return
	_click("去出港所")
	read_scene("reunion",9)
	_check(view.game.pursuit.stage == 5, "First pier reunion")

	if errors: return
	provision()
	depart()
	var legs: Array = JSON.parse_string(FileAccess.get_file_as_string(get_script().resource_path.get_base_dir().path_join("atlantic_helm.json")))
	if not travel(legs[3].points): return
	_click("停靠里斯本")
	_click("回到港区")
	_click("去红鲸亭")
	if view.game.pursuit.scene.is_empty(): _click("等到开门")
	read_scene("second_rumor",6)
	if errors: return
	_click("去红鲸亭")
	read_scene("second_ambush",6)
	if errors: return
	_click("去出港所")
	read_scene("second_reunion",9)
	_check(view.game.pursuit.stage == 9, "Second pier reunion")
