extends SceneTree

const Opening = preload("res://joao_opening.gd")

func coastal_approach(game: Opening, site: Vector2i) -> Vector2i:
	for dy in range(-3,4):
		for dx in range(-3,4):
			var ship := site+Vector2i(dx,dy)
			for direction: Vector2i in Opening.NATIVE_LANDING_CURSORS:
				if game.shore_target(ship,direction)==site and game.shore_landing_allowed(ship,site):
					return ship
	return Opening.NO_CAMP

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(1)
		return
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	# Stage each new layout with an empty discovery ledger, before any village visits.
	record.game.discovered_ports = []
	for index in 32:
		var game := Opening.new()
		if not game.restore(record.game):
			quit(1)
			return
		game.generate_new_treasure_layout((0x9d2fb827*index)&0xffffffff)
		var sites := {}
		for item in range(90,100): sites[game.treasure_site(item)] = true
		if sites.size()!=10:
			printerr("Duplicate chart coordinate for seed ",game.treasure_seed)
			quit(1)
			return
		game.seville_tick = 24
		game.court.invitation = -1
		game.court.commission = {"kind":"treasure","nation":2,"target":1,"good":-1,"treasure":game.next_royal_treasure(),"guild":2,"seller":79,"phase":3}
		var destination := game.royal_site()
		var initial_cash := game.balance
		if not game.act("door_4") or not game.buy_treasure_chart("md_crew_079"):
			printerr("Unable to buy the chart in the inn")
			quit(1)
			return
		var resumed := Opening.new()
		if not resumed.restore(JSON.parse_string(JSON.stringify(game.to_save()))):
			printerr("Chart purchase could not reload")
			quit(1)
			return
		var chart := resumed.royal_chart_name()
		if chart not in resumed.inventory or resumed.treasure_chart_site(chart)!=destination or resumed.balance!=initial_cash-1000 or resumed.buy_treasure_chart("md_crew_079"):
			printerr("Chart destination, price or ownership diverged")
			quit(1)
			return
		resumed.location = "sea"
		resumed.seville_slot = -1
		var ship := coastal_approach(resumed,destination)
		var relic := resumed.royal_relic_name()
		if ship==Opening.NO_CAMP or not resumed.begin_camp(ship,destination):
			printerr("No selectable landing for seed ",game.treasure_seed," at ",destination)
			quit(1)
			return
		if resumed.search_shore(ship,destination)!=relic:
			printerr("Search failed after landing")
			quit(1)
			return
		var dug := Opening.new()
		if not dug.restore(JSON.parse_string(JSON.stringify(resumed.to_save()))) or dug.camp_cell!=destination or dug.court.commission.phase!=5 or dug.inventory.count(relic)!=1 or chart in dug.inventory or not dug.search_shore(ship,destination).is_empty():
			printerr("Excavation state failed to restore")
			quit(1)
			return
		dug.leave_camp()
		# Stage the return to the issuing capital, then enter through its palace door.
		dug.location = "istanbul"
		dug.seville_tick = 24
		var rank_before := dug.court.rank
		if not dug.act("door_5") or not dug.act("court_complete") or not dug.court.commission.is_empty() or dug.court.rank!=rank_before+1 or dug.act("court_complete"):
			printerr("Royal commission failed to close exactly once")
			quit(1)
			return
	print("32 layouts: chart purchase, landing, excavation, camp reload and one-time court completion")
	quit()
