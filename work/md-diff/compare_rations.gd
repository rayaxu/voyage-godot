extends SceneTree

# Supply the unmodified JSON capture folder as the first argument after --.
# Each subdirectory is one MD run from the same departure, at the named rate.
const Rations = preload("res://sea_rations.gd")

func _initialize() -> void:
	var root := OS.get_cmdline_user_args()[0]
	var checked := 0
	var failures := 0
	for rate in [10, 40, 60, 70, 80, 90, 100]:
		var path := root.path_join(str(rate))
		var initial: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path.path_join("md_move.json")))
		var ships: Array[Dictionary] = [{"morale": initial.hold_raw[18], "leader": 94, "crew": initial.crew,
			"food": initial.food, "water": initial.water}]
		var ship := ships[0]
		for day in 16:
			var file := path.path_join("md_watch%d.json" % day)
			var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
			Rations.issue(ships, {"water": rate, "food": rate}, false)
			var expected := [int(record.crew), int(record.hold_raw[18]), int(record.food), int(record.water)]
			var actual := [int(ship.crew), int(ship.morale), int(ship.food), int(ship.water)]
			checked += 1
			if expected != actual:
				printerr(file, " MD ", expected, " Godot ", actual)
				failures += 1
			if record.crew == 0: break
	print(checked, " daily comparisons, ", failures, " mismatches")
	quit(1 if failures else 0)
