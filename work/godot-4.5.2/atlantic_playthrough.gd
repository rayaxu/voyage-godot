extends "joao_playthrough.gd"

func travel(points: Array) -> bool:
	var helm: Sea = view.sea
	var goals := [helm._ship.floor() + Vector2(0.25,0.25)]
	for pair: Array in points:
		goals.append(Vector2(pair[0]+0.25,pair[1]+0.25))
	for goal: Vector2 in goals:
		while helm._ship.distance_to(goal) > 0.002:
			finish_sea_pages()
			helm = view.sea
			if not is_instance_valid(helm):
				_check(false, "Ship view closed before waypoint %s" % goal)
				return false
			var before := helm._ship
			helm._advance(before.direction_to(goal), minf(0.25,before.distance_to(goal)))
			if not is_instance_valid(view.sea) or helm._ship.distance_to(before) < 0.001:
				_check(false,"Grounded/lost at %s toward %s" % [before,goal])
				return false
	finish_sea_pages()
	return errors == 0

func finish_sea_pages() -> void:
	for _page in 21:
		if not view.game.sea_event_active: break
		_click("继续")

func provision() -> void:
	for kind in ["water","food"]:
		var stock: int = view.game.water if kind=="water" else view.game.food
		var count := mini(40-stock,view.game.supply_limit(kind))
		if count>0: _supply(kind,count)

func depart() -> void:
	_click("离开" + view.game.port_display_name() if view.game.location.ends_with("_room") else "出港")
	if not view.game.is_at_sea(): _click("确认出港")

func _run() -> void:
	save_directory = OS.get_environment("VOYAGE_TEST_SLOT_DIR")
	_open()
	view._start_game()
	if not OS.get_environment("VOYAGE_ATLANTIC_RETRY_LAYOUT").is_empty():
		# The first discovery report finances the next leg of this test route.
		var valid := false
		for attempt in 100:
			if attempt > 0: view._start_game()
			var ledger = view.game.discoveries
			valid = not ledger.site_locked(ledger.VILLAGES.data[130 - ledger.FIRST_VILLAGE_ID])
			if valid:
				print("Fixed itinerary fits title start ", attempt + 1)
				break
		if not valid:
			printerr("No generated title start fits the fixed Atlantic itinerary")
			_close()
			quit(1)
			return
	for step in ["继续","继续","回家见父亲","领命，与洛克同行","去造船厂","接收赫尔墨斯二号","回到港区","去教堂","邀请神父同行","回到港区","去红鲸亭","向酒馆的朋友道别","回到港区","去出港所"]:
		_click(step)
		if step == "向酒馆的朋友道别":
			for page in view.game.FAREWELL_LINES.size(): _click("继续")
	provision()
	depart()
	var file_path: String = get_script().resource_path.get_base_dir().path_join("atlantic_helm.json")
	var route: Array = JSON.parse_string(FileAccess.get_file_as_string(file_path))
	var final_fame := 0
	var index := -1
	var extended := false
	while index + 1 < route.size():
		index += 1
		var leg: Dictionary = route[index]
		var id := int(leg.id)
		if not travel(leg.points): break
		if leg.op == "dock" and id == 64 and not travel([[156, 532], [156, 531]]): break
		var ledger = view.game.discoveries
		if leg.op == "search":
			var site: Dictionary = ledger.VILLAGES.data[id - ledger.FIRST_VILLAGE_ID]
			if ledger.site_locked(site):
				print("leg ", index + 1, " site ", id, " unavailable in this voyage's native layout")
				continue
			_click("上岸探访村落")
			_check(ledger.village_id==id,"Landing failed at %d" % id)
			if id==130:
				_click("即时存档")
				_click("回标题")
				_close()
				_open()
				_click("读取即时存档")
				_check(view.game.discoveries.village_id==130 and view.sea.dialogue_paused,"Village resume")
				ledger = view.game.discoveries
			for attempt in 20:
				_click("探索")
				if ledger.has_finding(id) or view.game.food < 2: break
				_click("款待村民 · 2 桶粮食")
			_click("返回船上")
		elif leg.op == "sight":
			_check(ledger.has_sighted(id),"Sight failed %d" % id)
		else:
			var port_name: String = ledger.PORTS.data[id].name
			_click("停靠"+port_name)
			if id != 27 and not view.game.at_supply_pier():
				_click("去出港所")
			if id==27:
				_click("去收藏家宅邸")
				if not view.game.collector_contract: _click("签订独家报告契约")
				for report: Dictionary in view.game.discoveries.pending_reports():
					_click("报告发现 · "+str(report.finding))
				_click("回到波尔多街头")
				_click("去出港所")
			_check(view.game.at_supply_pier(),"No counter at %d" % id)
			if index==route.size()-1:
				final_fame=view.game.discoveries.total()
				if final_fame >= 2000 or extended: break
				var atlas_path := file_path.get_base_dir().path_join("ernst_run_helm.json")
				var atlas: Array = JSON.parse_string(FileAccess.get_file_as_string(atlas_path))["atlas-expedition"]
				# Continue from Bordeaux and return to the same collector.
				for stop: Dictionary in atlas.slice(1, atlas.size() - 1):
					route.append({"id":stop.id, "op":"search" if stop.id >= 130 else "dock", "points":stop.points})
				extended = true
			provision()
			depart()
		print("leg ",index+1," ",leg.op," ",id," fame ",view.game.discoveries.total()," gold ",view.game.balance)
		if errors>0: break
	_check(final_fame>=2000 and view.game.identity_armed,"Natural route failed to arm story: %d" % final_fame)
	if errors==0:
		# Pick an arrival time through sailing, as the local clock advances at sea.
		while view.game.seville_tick < 16 or view.game.seville_tick > 35:
			depart()
			var helm: Sea = view.sea
			for side in 2:
				var target := helm._ship+Vector2(0,-1 if side==0 else 1)
				helm._advance(helm._ship.direction_to(target),1)
			_click("停靠波尔多")
			_click("去出港所")
		_click("回到波尔多街头")
		_click("去酒馆")
		for page in 15:
			_check(view.game.tavern_page==page,"Tavern page %d" % page)
			if page==7:
				_click("即时存档")
				_click("回标题")
				_close()
				_open()
				_click("读取即时存档")
				_check(view.game.tavern_page==7,"Tavern cold resume")
			_click("继续")
		_check(view.game.tavern_seen and view.game.location=="bordeaux","Scene completion")
		_click("去旅馆")
		_check(view.game.narrative_text().contains("造船厂"),"Inn lead missing")
	await after_inn()
	print("Atlantic natural opening to Bordeaux inn: ",errors," errors; fame ",final_fame)
	_close()
	quit(1 if errors else 0)


func after_inn() -> void:
	pass
