extends SceneTree
## Save/restore round-trip for all six captains.
##
##   godot --headless --path voyage-catalog \
##         --script ../work/asset-audit/six_line_save_qa.gd

const Opening = preload("res://joao_opening.gd")

var failures := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS  ", what)
	else:
		failures += 1
		print("FAIL  ", what)


func _start(captain: String):
	var game = Opening.new()
	match captain:
		"ali": game.start_ali()
		"otto": game.start_otto()
		"catalina": game.start_catalina()
		"pietro": game.start_pietro()
		"ernst": game.start_ernst()
		_: pass
	return game


func _initialize() -> void:
	for captain: String in ["joao", "catalina", "otto", "ernst", "pietro", "ali"]:
		var game = _start(captain)
		_check(game.captain_id == captain, "%s starts as itself" % captain)
		var blob: Dictionary = game.to_save()
		_check(not blob.is_empty(), "%s produces a save blob" % captain)

		var clone = Opening.new()
		_check(clone.restore(blob), "%s blob restores" % captain)
		_check(clone.captain_id == captain, "%s keeps its captain after restore" % captain)
		_check(clone.location == game.location, "%s keeps its location" % captain)
		_check(clone.balance == game.balance, "%s keeps its balance" % captain)

		# a second round trip must be byte-identical in the fields we care about
		var again: Dictionary = clone.to_save()
		_check(str(again.get("captain_id", "")) == captain, "%s re-saves as itself" % captain)
		_check(int(again.get("balance", -1)) == int(game.balance), "%s re-saves the same balance" % captain)

	print("----")
	print("FAILURES: ", failures)
	quit(0 if failures == 0 else 1)
