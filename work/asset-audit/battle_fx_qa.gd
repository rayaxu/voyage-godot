extends SceneTree
## Battle effect queue: the rules layer must raise events and the view must be
## able to drain them without touching the model.
##
##   godot --headless --path voyage-catalog \
##         --script ../work/asset-audit/battle_fx_qa.gd

const Battle = preload("res://naval_battle.gd")

var failures := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS  ", what)
	else:
		failures += 1
		print("FAIL  ", what)


func _initialize() -> void:
	var profile := {
		"mode": "fleet",
		"player": {"type": "md_ship_10", "crew": 120, "hull": 100, "guns": 40, "ammo": 30},
		"player_escorts": [{"type": "caravela_latina", "crew": 40, "hull": 40, "guns": 10, "ammo": 10}],
		"enemy": {"type": "md_ship_20", "name": "威尼斯舰队", "crew": 200, "hull": 12, "guns": 40, "ammo": 40},
		"enemy_escorts": [{"type": "flanders_galley", "crew": 100, "hull": 30, "guns": 30, "ammo": 30}],
		"objective": "flagship",
	}
	var battle = Battle.new(profile)
	_check(battle.fx_events.is_empty(), "no effects before the first shot")

	# fire straight at the enemy hull so the test does not depend on range
	battle._fire(battle._player, battle._enemy)
	var events := battle.take_fx_events()
	_check(not events.is_empty(), "a shot produces effects")
	var kinds := {}
	for event: Dictionary in events:
		kinds[str(event.get("kind", ""))] = true
		_check(event.has("cell"), "event carries a cell")
	_check(kinds.has("muzzle"), "shot raises a muzzle flash")
	_check(kinds.has("splash") or kinds.has("sinking"), "impact raises a splash or a sinking")
	_check(battle.take_fx_events().is_empty(), "queue drains once")

	print("----")
	print("FAILURES: ", failures)
	quit(0 if failures == 0 else 1)
