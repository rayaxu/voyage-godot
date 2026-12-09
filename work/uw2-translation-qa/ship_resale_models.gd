extends SceneTree

const Game = preload("res://joao_opening.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		quit(1)
		return
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var quotes: Array = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	var game := Game.new()
	if not game.restore(record.game):
		quit(1)
		return
	game.seville_tick = 24
	if not game.act("door_2"):
		quit(1)
		return
	var models: Array = Game.FleetYard.Shipyard._native.models
	if quotes.size() != models.size():
		quit(1)
		return
	for index in models.size():
		var model: Dictionary = models[index]
		var ship := {"id":"resale-test", "type":model.id, "hull":1, "hull_max":26, "movement":2,
			"cell":[2,3], "crew":0, "crew_max":15, "guns":0, "ammo":0}
		if not game.receive_prize(ship, "验价"):
			quit(1)
			return
		var action := "fleet_yard_sell_%d" % (game.fleet_prizes.size() - 1)
		var expected := int(quotes[index])
		var cash := game.balance
		var offers := game.actions().filter(func(entry): return entry.id == action)
		if offers.size() != 1 or not str(offers[0].label).ends_with("%d 金币" % expected) or not game.act(action) or game.balance != cash + expected:
			printerr("Resale mismatch for ", model.id, ", Japanese sale credited ", expected)
			quit(1)
			return
	print("All ", models.size(), " shipyard offers and payments match the measured Japanese sales.")
	for path in args.slice(2):
		var legacy: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path)).game
		legacy.erase("fleet_class")
		var loaded := Game.new()
		if not loaded.restore(legacy):
			printerr("Cannot restore fixture ", path)
			quit(1)
			return
		var index := 10 if loaded.captain_id == "catalina" or (loaded.captain_id == "otto" and loaded.otto.stage >= 7) else 5
		if loaded.flagship_resale_value() != int(quotes[index]):
			printerr("Incorrect legacy price ", path)
			quit(1)
			return
		print("Legacy ", loaded.captain_id, " flagship: ", loaded.flagship_resale_value())
	quit()
