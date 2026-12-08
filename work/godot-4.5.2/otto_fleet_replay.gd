extends SceneTree

const Contacts := preload("res://sea_fleet_encounters.gd")
const Catalog := preload("res://fleet_contacts_catalog.gd")
const Voyage := preload("res://joao_fleet_voyage.gd")
const FIXTURE := "jp_otto_fleet_replay.json"


func _initialize() -> void:
	var path: String = get_script().resource_path.get_base_dir().path_join(FIXTURE)
	var fixture: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not fixture is Dictionary or fixture.get("ticks", []).is_empty():
		fail("Could not load %s" % path)
		return

	var profiles := Catalog.voyages()
	var warm := Contacts.new(profiles)
	warm.first_otto_departure(int(fixture.seed))
	var initial := warm.save_state()
	if int(initial.first_fleet_slot) != int(fixture.slots[0]) or \
			int(initial.fleet_current) != int(fixture.initial.environment.current):
		fail("First departure did not initialize Otto's fleet pair and current.")
		return
	for index in fixture.slots.size():
		var native: Dictionary = fixture.initial.fleets[index]
		var active: Dictionary = initial.joao_voyage[index]
		if point(active.position) != point(native.position) or \
				point(active.destination_cell) != point(native.destination) or \
				int(active.seed) != int(fixture.seed):
			fail("First departure state differs for fleet %d." % int(fixture.slots[index]))
			return

	var cold := Contacts.new(profiles)
	if not restore(cold, initial):
		fail("Could not cold-load the first departure state.")
		return

	var first_difference := ""
	var different_ticks := 0
	var clock := int(fixture.initial_clock)
	for tick: Dictionary in fixture.ticks:
		var phase := posmod(clock + 1, 48)
		if int(tick.clock) != phase or not tick.has("settled"):
			fail("Missing original half-hour after absolute clock %d." % clock)
			return
		var observation: Dictionary = tick.settled
		var environment: Dictionary = tick.input_environment
		var player_cell := point(environment.player_position) / int(fixture.subcells_per_cell)
		var window := Voyage.local_window(player_cell)
		if window != Rect2i(point(environment.window), Vector2i(int(environment.window[2]), int(environment.window[3]))):
			fail("Chart window differs at clock %d, video frame %d." % [phase, int(observation.frame)])
			return
		warm.sail_ticks(clock, 1, player_cell, int(environment.wind))
		cold.sail_ticks(clock, 1, player_cell, int(environment.wind))
		clock += 1

		var state := warm.save_state()
		if serialized(state) != serialized(cold.save_state()):
			fail("Cold-loaded replay diverged from uninterrupted Godot at clock %d." % phase)
			return

		var differences: Array[String] = []
		for index in fixture.slots.size():
			var expected: Dictionary = observation.fleets[index]
			var actual: Dictionary = state.joao_voyage[index]
			if point(actual.position) != point(expected.position) or \
					point(actual.target) != point(expected.target) or int(actual.error) != int(expected.error):
				differences.append(
					"slot %d position %s vs %s, target %s vs %s, error %d vs %d" % [
						int(fixture.slots[index]), point(actual.position), point(expected.position),
						point(actual.target), point(expected.target), int(actual.error), int(expected.error)])
		if int(state.fleet_current) != int(environment.current):
			differences.append("current %d vs %d" % [int(state.fleet_current), int(environment.current)])
		if not differences.is_empty():
			different_ticks += 1
			if "--diagnose" in OS.get_cmdline_user_args():
				print("Clock ", phase, " at frame ", observation.frame, ": ", "; ".join(differences))
			if first_difference.is_empty():
				first_difference = "First Godot vs MD difference at clock %d (elapsed tick %d, video frame %d, wind %d): %s" % [
					phase, clock - int(fixture.initial_clock), int(observation.frame), int(environment.wind),
					"; ".join(differences)]

		cold = Contacts.new(profiles)
		if not restore(cold, state):
			fail("Could not cold-load the state at clock %d." % phase)
			return

	print("JSON cold-load preserved uninterrupted Godot state for %d half-hours." % fixture.ticks.size())
	if different_ticks > 0:
		printerr("%d of %d half-hours differed from the original." % [different_ticks, fixture.ticks.size()])
		fail(first_difference)
		return
	print("Both Otto fleets matched the original positions, targets and steering errors through all %d half-hours." % fixture.ticks.size())
	quit()


func restore(contacts: Contacts, state: Dictionary) -> bool:
	var decoded: Dictionary = serialized(state)
	if not contacts.restore_state(decoded):
		printerr("Fleet contact restore rejected the serialized state.")
		return false
	var restored := serialized(contacts.save_state())
	for key in decoded:
		if restored.get(key) != decoded[key]:
			printerr("Cold-load changed %s: %s vs %s" % [key, restored.get(key), decoded[key]])
			return false
	return true


func serialized(state: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(state))


func point(value: Array) -> Vector2i:
	return Vector2i(int(value[0]), int(value[1]))


func fail(message: String) -> void:
	printerr(message)
	quit(1)
