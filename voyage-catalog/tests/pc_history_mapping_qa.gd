extends "res://tests/east_edition_banks_qa.gd"

const Game = preload("res://joao_opening.gd")

func run():
	var folder := ProjectSettings.globalize_path("res://").path_join("../work/扩展-意志之路/返港与点灯实测")
	if OS.has_environment("VOY_OLD_BANKS"):
		folder = OS.get_environment("VOY_OLD_BANKS")
	for name in ["大明存档.zip", "日本存档.zip"]:
		var zip := ZIPReader.new()
		if zip.open(folder.path_join(name)) != OK:
			push_error("Cannot open archive " + name)
			quit(2)
			return
		for file in zip.get_files():
			if file.contains("/") or not file.ends_with(".json"): continue
			label = name + " " + file
			var historical: Dictionary = JSON.parse_string(zip.read_file(file).get_string_from_utf8())
			var game = Game.new()
			if not game.restore(historical):
				check(false, "archive rejected")
				continue
			var expected: Dictionary = expected_save(historical, game)
			var rebuilt: Dictionary = JSON.parse_string(JSON.stringify(game.to_save()))
			for field in expected:
				check(rebuilt.has(field) and rebuilt[field] == expected[field], "archive field changed: " + field)
			checked += 1
		zip.close()
	print("EAST_HISTORICAL_MAPPING_EXACT ", checked, " failures ", failures)
	quit(0 if checked == 47 and failures == 0 else 1)
