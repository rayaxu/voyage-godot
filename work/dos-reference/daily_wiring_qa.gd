extends SceneTree
## Revisit greetings wired into the real game state.
##
##   godot --headless --path voyage-catalog \
##         --script ../work/dos-reference/daily_wiring_qa.gd

const Opening = preload("res://joao_opening.gd")

var failures := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS  ", what)
	else:
		failures += 1
		print("FAIL  ", what)


func _initialize() -> void:
	var g = Opening.new()
	g.captain_id = "joao"
	g._departed = true
	g._ship = true

	g.location = "manor"
	_check(g.daily_place() == "manor", "manor maps to the manor greeting")
	var first := g.daily_greeting()
	_check(not first.is_empty(), "manor greeting is not empty")

	g.location = "home"
	_check(g.daily_place() == "manor_leon", "home maps to Leon")
	_check(g.daily_greeting() != first, "Leon speaks differently from the butler")

	g.location = "pier"
	_check(g.daily_place() == "pier", "pier maps to the dock")
	g.location = "inn"
	_check(g.daily_place() == "tavern", "inn maps to the tavern")
	g.location = "church"
	_check(g.daily_place() == "", "church is silent until Enrico joins")
	g._enrico = true
	_check(g.daily_place() == "church", "church maps to the priest once Enrico is aboard")

	g.location = "sea"
	_check(g.daily_greeting().is_empty(), "no greeting at sea")
	g.location = "square"
	_check(g.daily_greeting().is_empty(), "no greeting on the square")

	# a running story scene owns the panel
	g.location = "manor"
	g.massawa.scene = "arrival"
	_check(g.daily_greeting().is_empty(), "story scene suppresses the greeting")
	g.massawa.scene = ""
	_check(not g.daily_greeting().is_empty(), "greeting returns once the scene clears")

	# before departure the prologue still owns Lisbon
	g._departed = false
	_check(g.daily_greeting().is_empty(), "no greeting before departure")
	g._departed = true

	# other captains get their own lines, not João's
	g.captain_id = "catalina"
	_check(g.daily_place() == "manor", "catalina has a manor greeting too")
	var catalina_line := g.daily_greeting()
	_check(not catalina_line.is_empty(), "catalina greeting is not empty")
	_check(catalina_line != first, "catalina does not reuse João's line")
	g.captain_id = "otto"
	_check(g.daily_place() == "manor", "otto has his own manor greeting")
	g.captain_id = "ali"
	_check(g.daily_greeting().is_empty(), "captains without a table stay silent")

	# rotation: visits advance the line, and it wraps inside the table
	var g2 = Opening.new()
	g2.captain_id = "joao"
	g2._departed = true
	g2._ship = true
	g2.location = "manor"
	var seen := {}
	for i in 6:
		g2.note_daily_visit("manor")
		seen[g2.daily_greeting()] = true
	_check(seen.size() >= 3, "greeting rotates over %d distinct lines" % seen.size())

	print("----")
	print("FAILURES: ", failures)
	quit(0 if failures == 0 else 1)
