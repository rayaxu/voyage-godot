extends SceneTree

const Opening = preload("res://joao_opening.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(1)
		return
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var expected := []
	for attempt in 2:
		var game := Opening.new()
		if not game.restore(record.game) or not game.act("sail") or not game.act("confirm_sail") or not game.is_at_sea():
			printerr("Unable to depart from checkpoint")
			quit(1)
			return
		var rows := []
		for tick in 96:
			game.fleet_contacts.sail_ticks(game.seville_tick+tick,1,Vector2i(145,382),4)
			rows.append(game.fleet_contacts.save_state().joao_voyage)
		if attempt==1 and expected!=rows:
			printerr("Old pier checkpoint produced different voyage state")
			quit(1)
			return
		expected = rows
	print("Replayed both fleet states at 96 sailing ticks from the pier checkpoint")
	quit()
