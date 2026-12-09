extends SceneTree

const Game := preload("res://joao_opening.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(1)
		return
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0])).game
	for escort in [false, true]:
		for row in [[0,100,false], [1,50,false], [1,100,true], [2,49,false], [2,50,true], [3,33,false], [3,34,true]]:
			var game := Game.new()
			if not game.restore(fixture): quit(1); return
			game.seville_tick = 24
			if not game.act("door_3"): quit(1); return
			var target := "flagship"
			if escort:
				var vessel := {"id":"md-1-0", "hull":32, "hull_max":40, "movement":2, "cell":[2,3],
					"crew":8, "crew_max":32, "guns":0, "ammo":0}
				if not game.receive_prize(vessel, "伴舰"): quit(1); return
				target = game.fleet_prizes[0].id
				game._set_escort_crew(game.fleet_prizes[0],row[0])
			else:
				game._sailors = row[0]
			game._water_tenths = 100
			game._food_tenths = 100
			if not game.set_crew_watch(target,row[1],0):
				printerr("Could not change watch at pier")
				quit(1)
				return
			var ready := game.act("sail")
			if ready != row[2] or game.act("confirm_sail") != ready or game.is_at_sea() != ready:
				printerr("Departure mismatch ", escort, " ", row, " ", game.departure_notice)
				quit(1)
				return
	print("14 pier tests passed for flagship and escort; threshold 1 assigned navigation sailor.")
	# Stocks are tenths of barrels. The last field is the estimated days,
	# zero for a low-supply warning, or -1 when departure is unavailable.
	for row in [[59,60,0,0,-1],[60,59,0,0,-1],[60,60,0,0,0],[0,0,60,60,0],
			[60,0,0,60,0],[39,21,21,39,0],[299,300,0,0,0],[0,0,300,300,10],
			[240,290,90,40,11]]:
		var game := Game.new()
		if not game.restore(fixture): quit(1); return
		game.seville_tick = 24
		if not game.act("door_3"): quit(1); return
		var vessel := {"id":"md-1-0", "hull":32, "hull_max":40, "movement":2, "cell":[2,3],
			"crew":10, "crew_max":32, "guns":0, "ammo":0}
		if not game.receive_prize(vessel, "伴舰"): quit(1); return
		game._sailors = 20
		game._set_escort_crew(game.fleet_prizes[0],10)
		game._water_tenths = row[0]
		game._food_tenths = row[1]
		game.fleet_prizes[0].water_tenths = row[2]
		game.fleet_prizes[0].food_tenths = row[3]
		var can_depart := game.act("sail")
		var notice := game.departure_notice
		if can_depart != (row[4] >= 0) or game.act("confirm_sail") != can_depart or game.is_at_sea() != can_depart:
			printerr("Wrong departure result: ", row, " ", notice)
			quit(1)
			return
		if (row[4] < 0 and not notice.contains("6.0")) or (row[4] == 0 and not notice.contains("补给不多")) or (row[4] > 0 and not notice.contains("%d 天" % row[4])):
			printerr("Wrong estimate: ", row, " ", notice)
			quit(1)
			return
	print("Nine fleet-wide water/food threshold and estimate cases passed.")
	for interrupt: String in ["watch", "food", "none"]:
		var game := Game.new()
		if not game.restore(fixture): quit(1); return
		game.seville_tick = 24
		if not game.act("door_3"): quit(1); return
		game._water_tenths = 2 * game.sailors
		game._food_tenths = 2 * game.sailors
		if not game.act("sail"): quit(1); return
		if interrupt == "watch" and not game.set_crew_watch("flagship",0,50): quit(1); return
		if interrupt == "food" and not game.discard_supply("food",1): quit(1); return
		var retained := interrupt == "none"
		var saved := game.to_save()
		if saved.departure_confirmation != retained:
			printerr("Pending departure remained in save after ", interrupt)
			quit(1)
			return
		var loaded := Game.new()
		if not loaded.restore(JSON.parse_string(JSON.stringify(saved))): quit(1); return
		for candidate in [game, loaded]:
			if not retained:
				if candidate.act("confirm_sail"): quit(1); return
				if interrupt == "watch" and not candidate.set_crew_watch("flagship",50,25): quit(1); return
				if interrupt == "food" and not candidate.resupply("food",1): quit(1); return
				if candidate.act("confirm_sail") or not candidate.act("sail"): quit(1); return
			if not candidate.act("confirm_sail") or not candidate.is_at_sea() or candidate.act("confirm_sail"):
				printerr("Unexpected confirmation state after ", interrupt)
				quit(1)
				return
	print("Pending departure remains valid across restore or is cancelled by loss of food or navigation watch; fresh confirmation sails exactly once.")
	quit()
