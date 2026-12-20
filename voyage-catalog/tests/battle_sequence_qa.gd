extends SceneTree
## Only the sequence of settled hex battles contributes to the next hex battle seed.
## Check it across a fresh opening object, a reused bridge and a JSON round trip.
const Game := preload("res://joao_opening.gd")
const Bridge := preload("res://uw2_core/runtime_bridge.gd")
const State := preload("res://uw2_core/world_state.gd")
var checks := 0
var errors := 0

func expect(test: bool, reason: String) -> void:
	checks += 1
	if not test:
		errors += 1
		push_error(reason)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var bridge := Bridge.new()
	var game := Game.new()
	game.start_east("urano")
	var before := bridge.sync_from_legacy(game)
	expect(before.flags.get("battle_sequence", -1) == 0, "new game")
	# Model the change published by BattleSettlement without injecting an encounter.
	before.flags.battle_sequence = 1
	expect(bridge.sync_back_to_legacy(game, before), "commit")
	expect(game.battle_sequence == 1, "published once")
	expect(not bridge.sync_back_to_legacy(game, before), "stale projection")
	var from_disk: Dictionary = JSON.parse_string(JSON.stringify(game.to_save()))
	expect(from_disk.get("battle_sequence", 0) == 1, "counter saved")
	var clone := Game.new()
	expect(clone.restore(from_disk), "restore")
	var again := bridge.sync_from_legacy(clone)
	expect(again.flags.battle_sequence == 1, "new bridge session")
	var input_seed := int(again.rng.ai) ^ int(again.flags.battle_sequence) ^ again.tick
	expect(input_seed == (int(before.rng.ai) ^ 1 ^ before.tick), "equal encounter seed")
	for invalid in [-1, 0.25, true, "1", null, State.MAX_SEQUENCE + 1]:
		var bad := from_disk.duplicate(true)
		bad.battle_sequence = invalid
		expect(not clone.restore(bad), "save rejects %s" % [invalid])
		expect(clone.battle_sequence == 1, "failed restore is atomic")
		var wrong := bridge.sync_from_legacy(clone)
		wrong.flags.battle_sequence = invalid
		expect(not bridge.sync_back_to_legacy(clone, wrong), "bridge rejects %s" % [invalid])
		expect(clone.battle_sequence == 1, "failed projection is atomic")
	var stale := bridge.sync_from_legacy(clone)
	stale.flags.battle_sequence = 0
	expect(not bridge.sync_back_to_legacy(clone, stale), "cannot erase count on settlement")
	var legacy := from_disk.duplicate(true)
	legacy.erase("battle_sequence")
	expect(clone.restore(legacy), "legacy save without story battles")
	expect(bridge.sync_from_legacy(clone).flags.battle_sequence == 0, "loading earlier save resets session")
	var clean := Game.new()
	var fresh := clean.to_save()
	fresh.erase("battle_sequence")
	expect(clean.restore(fresh), "legacy Joao start")
	expect(bridge.sync_from_legacy(clean).flags.battle_sequence == 0, "no invented battles")
	print("BATTLE_SEQUENCE_CHECKS ", checks, " FAILURES ", errors)
	quit(0 if errors == 0 else 2)
