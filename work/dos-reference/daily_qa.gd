extends SceneTree
## Sanity check for the revisit-greeting table.
##
##   godot --headless --path voyage-catalog \
##         --script ../work/dos-reference/daily_qa.gd

const Daily = preload("res://joao_daily.gd")

var failures := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS  ", what)
	else:
		failures += 1
		print("FAIL  ", what)


func _initialize() -> void:
	var places: Array = Daily.places()
	_check(places.size() >= 5, "at least five talking spots")
	for place: String in places:
		var first: Dictionary = Daily.line("joao", place, 0)
		_check(not first.is_empty(), "%s has a greeting" % place)
		_check(not str(first.get("text", "")).is_empty(), "%s text non-empty" % place)
		var count := int(first.get("count", 0))
		_check(count >= 3, "%s cycles through %d lines" % [place, count])
		var wrapped: Dictionary = Daily.line("joao", place, count)
		_check(wrapped.get("index", -1) == 0, "%s wraps to the first line" % place)
		var again: Dictionary = Daily.line("joao", place, count - 1)
		_check(again.get("text", "") == Daily.line("joao", place, -1).get("text", ""), "%s tolerates negative visits" % place)

	var ghost: Dictionary = Daily.line("joao", "atlantis", 0)
	_check(ghost.is_empty(), "unknown place returns nothing")

	# speakers must resolve to a plate we actually ship, when a plate is named
	for place: String in places:
		var line: Dictionary = Daily.line("joao", place, 0)
		var plate := str(line.get("plate", ""))
		if plate.is_empty():
			continue
		var path := "res://art/story/%s.png" % plate
		_check(ResourceLoader.exists(path, "Texture2D"), "%s portrait exists (%s)" % [place, plate])

	print("----")
	print("PASS sample  manor#0 ", Daily.line("joao", "manor", 0).get("text", ""))
	print("PASS sample  manor#2 ", Daily.line("joao", "manor", 2).get("text", ""))
	print("FAILURES: ", failures)
	quit(0 if failures == 0 else 1)
