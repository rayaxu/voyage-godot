extends SceneTree
## Regression for João's endgame prize-ship flow.
##
##   godot --headless --path voyage-catalog \
##         --script ../work/voyage-finale-prize/prize_qa.gd
##
## Covers: ten candidates after the duel, two-ship limit, naming pass-through,
## skip branch, scene chain, and save/restore in the middle of the pick.

const Finale = preload("res://joao_finale.gd")

var failures := 0


class Host extends RefCounted:
	var taken: Array[Dictionary] = []

	func receive_prize(source: Dictionary, ship_name := "") -> bool:
		taken.append({"id": source.get("id", ""), "name": ship_name,
			"hull": source.get("hull", 0), "crew": source.get("crew", 0)})
		return true


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS  ", what)
	else:
		failures += 1
		print("FAIL  ", what)


func _finish_scene(f, host) -> String:
	var name: String = f.scene
	var guard := 0
	while f.scene == name and guard < 400:
		guard += 1
		f.advance("finale_next", "", 0, {}, host, "")
	return f.scene


func _initialize() -> void:
	var host := Host.new()
	var f = Finale.new()
	f.stage = Finale.SEEK_MARTINEZ
	f.battle_active = true
	f.edge_steps_remaining = 4
	f.south_port = 50
	f.rendezvous_day = 10

	_check(f.battle_ended("win"), "battle_ended(win) accepted")
	_check(f.captured.size() == Finale.PRIZE_COUNT, "10 prize candidates generated")
	_check(f.scene == "victory", "victory scene opened first")

	_finish_scene(f, host)
	_check(f.scene == "prize_notice", "prize_notice follows victory")
	_finish_scene(f, host)
	_check(f.scene == "prize_pick", "prize_pick follows notice")
	_check(f.actions().size() == Finale.PRIZE_COUNT + 1, "list offers 10 ships + skip")

	# --- first pick, with a custom name ---
	var before: Array = f.captured.duplicate(true)
	f.advance("finale_prize_3", "", 0, {}, host, "圣乔治号")
	_check(host.taken.size() == 1, "host received first prize")
	_check(host.taken.size() == 1 and host.taken[0]["name"] == "圣乔治号", "custom ship name passed through")
	_check(f.prizes_taken == 1, "prizes_taken incremented")
	_check(f.captured.size() == Finale.PRIZE_COUNT - 1, "picked ship removed from pool")
	_check(f.scene == "prize_taken", "prize_taken scene opened")
	var kept_ids: Array = []
	for entry: Dictionary in f.captured:
		kept_ids.append(entry["id"])
	_check(not kept_ids.has(before[3]["id"]), "picked id no longer listed")

	# --- save / restore in the middle of the flow ---
	var blob: Dictionary = f.save_state()
	var g = Finale.new()
	_check(g.restore(blob), "state restores mid-flow")
	_check(g.prizes_taken == 1 and g.captured.size() == Finale.PRIZE_COUNT - 1, "restored counters match")
	_check(g.scene == "prize_taken", "restored scene matches")

	_finish_scene(g, host)
	_check(g.scene == "prize_pick", "back to pick for the second ship")

	# --- second pick, default name kept ---
	g.advance("finale_prize_0", "", 0, {}, host, "")
	_check(host.taken.size() == 2, "host received second prize")
	_check(g.prizes_taken == 2, "limit reached")
	_check(g.scene == "prize_full", "prize_full after second ship")
	_finish_scene(g, host)
	_check(g.stage == Finale.RETURN_LISBON, "stage advances to RETURN_LISBON")
	_check(g.captured.size() == Finale.PRIZE_COUNT - 2, "remaining eight ships stay unclaimed")

	# --- skip branch ---
	var s = Finale.new()
	s.stage = Finale.SEEK_MARTINEZ
	s.battle_active = true
	s.edge_steps_remaining = 4
	s.south_port = 50
	s.rendezvous_day = 10
	s.battle_ended("win")
	_finish_scene(s, host)
	_finish_scene(s, host)
	_check(s.scene == "prize_pick", "skip run reaches pick")
	s.advance("finale_prize_skip", "", 0, {}, host, "")
	_check(s.captured.is_empty() and s.stage == Finale.RETURN_LISBON, "skip clears pool and returns to Lisbon")

	# --- malformed picks are rejected ---
	var m = Finale.new()
	m.stage = Finale.SEEK_MARTINEZ
	m.battle_active = true
	m.edge_steps_remaining = 4
	m.south_port = 50
	m.rendezvous_day = 10
	m.battle_ended("win")
	_finish_scene(m, host)
	_finish_scene(m, host)
	m.advance("finale_prize_99", "", 0, {}, host, "")
	_check(m.captured.size() == Finale.PRIZE_COUNT and m.prizes_taken == 0, "out-of-range pick rejected")
	m.advance("finale_prize_0", "", 0, {}, null, "")
	_check(m.captured.size() == Finale.PRIZE_COUNT, "pick without a host rejected")

	print("----")
	print("FAILURES: ", failures)
	quit(0 if failures == 0 else 1)
