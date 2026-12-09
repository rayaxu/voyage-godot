extends SceneTree
## Sea hazard sound: fires once when rats or scurvy start, not every day after.
##
##   godot --headless --path voyage-catalog \
##         --script ../work/sfx/sea_hazard_sfx_qa.gd

const Health = preload("res://sea_health.gd")

var failures := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS  ", what)
	else:
		failures += 1
		print("FAIL  ", what)


func _initialize() -> void:
	# alternate: pass the gate with 0, then beat luck with a high roll
	var state := [0]
	var always := func(_limit: int) -> int:
		state[0] += 1
		return 0 if state[0] % 2 == 1 else 200
	var health = Health.new()
	_check(not health.rats, "clean before the voyage")
	health.advance_day(31, 0, 0, false, always)
	_check(health.rats, "rats trigger after day 30 without a cat")
	var had_rats: bool = health.rats
	health.advance_day(32, 0, 0, false, always)
	_check(health.rats == had_rats, "rats stay on, so the cue fires only once")

	var unlucky := func(_limit: int) -> int: return 105
	var scurvy_run = Health.new()
	scurvy_run.advance_day(61, 0, 0, false, unlucky)
	_check(scurvy_run.scurvy, "scurvy triggers after day 60 with bad luck")
	_check(Health.scurvy_losses(50, 1) == 11, "scurvy loss formula: (100-50)/5+1")

	print("----")
	print("FAILURES: ", failures)
	quit(0 if failures == 0 else 1)
