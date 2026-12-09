extends SceneTree

const Roster = preload("res://recruit_roster.gd")

func _initialize() -> void:
	var live := Roster.new()
	live.population.seed = 1251
	for fleet in [12,9,7,6,4,3]:
		live.release_fleet_commander("md-%02d" % fleet)
	if live.population.vacancies.size()!=6:
		quit(1)
		return
	for month in 24:
		var loaded := Roster.new()
		if not loaded.restore(JSON.parse_string(JSON.stringify(live.save_state()))):
			printerr("Cannot restore month ",month)
			quit(1)
			return
		live.advance_month()
		loaded.advance_month()
		if JSON.parse_string(JSON.stringify(live.save_state()))!=JSON.parse_string(JSON.stringify(loaded.save_state())):
			printerr("Reopening before month ",month+1," changes officer generation or movement")
			quit(1)
			return
	print("Generated officers ",live.population.officers.size()," across 24 replayed months")
	quit(int(live.population.officers.size()!=6))
