extends SceneTree

const Opening = preload("res://joao_opening.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2:
		printerr("Pass a pre-market checkpoint and a checkpoint with saved rates")
		quit(1)
		return
	var legacy: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var current: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	var intermediate := current.duplicate(true)
	intermediate.game.recruit_roster.erase("population")
	for record: Dictionary in [legacy, intermediate, current]:
		var first := Opening.new()
		var second := Opening.new()
		if not first.restore(record.game) or not second.restore(record.game):
			printerr("Unable to restore checkpoint")
			quit(1)
			return
		var initial := first.market_rates.save_state()
		if record.game.has("market_rates") and (initial.rates!=record.game.market_rates.rates or initial.rng!=int(record.game.market_rates.rng)):
			printerr("Stored market state overwritten")
			quit(1)
			return
		for month in 12:
			var start := first.calendar_date(first._bank_elapsed_days)
			var before := first.market_rates.save_state()
			while first.calendar_date(first._bank_elapsed_days).y==start.y:
				first._advance_bank_calendar(1)
				second._advance_bank_calendar(1)
			var after := first.market_rates.save_state()
			if before.rates==after.rates or after!=second.market_rates.save_state():
				printerr("Market diverged or failed to settle in month ",month+1)
				quit(1)
				return
			if JSON.stringify(first.recruit_roster.save_state())!=JSON.stringify(second.recruit_roster.save_state()):
				printerr("Crew population diverged in month ",month+1)
				quit(1)
				return
			if month==5:
				var refreshed := Opening.new()
				if not refreshed.restore(JSON.parse_string(JSON.stringify(second.to_save()))):
					printerr("Mid-year save failed")
					quit(1)
					return
				second=refreshed
		print("Twelve monthly markets and rosters reproduced, roster/population present: ",record.game.has("recruit_roster"),"/",record.game.get("recruit_roster",{}).has("population"))
	quit()
