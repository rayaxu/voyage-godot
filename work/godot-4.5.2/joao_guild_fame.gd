extends "otto_fleet_playthrough.gd"

func _run() -> void:
	save_directory = OS.get_environment("VOYAGE_TEST_SLOT_DIR")
	if save_directory.is_empty():
		quit(1)
		return
	var path := get_script().resource_path.get_base_dir().path_join("otto_fleet_helm.json") as String
	passages = JSON.parse_string(FileAccess.get_file_as_string(path))
	_open()
	_click("继续自动存档")
	var game = view.game
	if game.current_port_id() == 27:
		passages["bordeaux-genoa"] = passages["london-genoa"].slice(1)
		for route: String in ["bordeaux-genoa", "genoa-venice"]:
			if not leave_otto_port(35) or not follow_otto_route(route, 35): break
	if not errors:
		_check(game.current_port_id() == 13, "Reach the Venice bank through the normal voyage")
	while not errors and view.game.adventure_fame < 40000:
		collect_local_debt()
	if not errors:
		save_and_reload()
		_check(view.game.adventure_fame >= 40000, "Retain fame after reloading")
	if not errors:
		var outbound: Array = passages["london-genoa"] + passages["genoa-venice"]
		var homeward := []
		for index in range(outbound.size() - 1, 0, -1):
			var points: Array = outbound[index].points.duplicate()
			points.reverse()
			points.append(outbound[index-1].points.back())
			homeward.append({"kind":"port", "target":outbound[index-1].target, "points":points})
		passages["venice-bordeaux"] = homeward
		if leave_otto_port(35) and follow_otto_route("venice-bordeaux", 35):
			_click("去收藏家宅邸")
			save_and_reload()
	print("Venice guild voyage: ", view.game.adventure_fame, " fame, ", errors, " failures")
	_close()
	quit(1 if errors else 0)

func collect_local_debt() -> void:
	leave_otto_room()
	visit_daily_guild("debt", 13)
	if errors: return
	_click("催收债款 · 威尼斯")
	for day in 366:
		leave_otto_room()
		_click("去银行")
		if not view.game.facility_open(8): _click("等到开门")
		var terms := counter_terms()
		if terms.destination == 13 and terms.has("name"):
			var before: int = view.game.adventure_fame
			_click("接受委托 · 报酬 5000 金币 · 债务人" + str(terms.name))
			leave_otto_room()
			_click("去酒馆" if terms.facility == 1 else "去旅馆")
			if not view.game.facility_open(terms.facility): _click("等到开门")
			_click("向%s收款" % terms.name if terms.drink == 0 else "请%s喝酒 · %d 金币" % [terms.name, terms.drink])
			leave_otto_room()
			_click("去银行")
			if not view.game.facility_open(8): _click("等到开门")
			_click("领取公会委托报酬")
			_check(view.game.adventure_fame == before + 300, "Receive the ordinary debt reward")
			if errors: return
			save_and_reload()
			print("Guild settlement: ", view.game.adventure_fame)
			return
		if errors: return
		leave_otto_room()
		_click("去旅馆")
		_click("住宿至次日")
	_check(false, "No local debtor offered in a year")
