extends SceneTree

const Voyage := preload("res://joao_fleet_voyage.gd")
const LAUNCH_CELL := Vector2i(180, 264)
const INITIAL_TARGET := Vector2i(174, 275)
const MOVED_TARGET := Vector2i(190, 305)
const NO_TARGET := Vector2i(-1, -1)
const WIND := 13
const CURRENT := 26


func _initialize() -> void:
	if not check_tracking(35, 0, 15) or not check_tracking(36, 3, 16):
		quit(1)
		return
	print("Both English fleets dispatched a tracking order, followed a moving target, returned home when it disappeared, and survived JSON cold loads.")
	quit()


func check_tracking(slot: int, seed_value: int, target_slot: int) -> bool:
	var voyage := Voyage.new(seed_value, slot)
	var home := int(voyage.profile.home)
	var berth := Voyage.point(voyage.group.ports[home])
	var window := Voyage.local_window(LAUNCH_CELL)
	# The captain index is deliberately outside the valid port index range.
	voyage._peers[target_slot] = {"flags": 1, "captain": 105 + target_slot % 2, "cell": INITIAL_TARGET}
	var order := Voyage.sailing_order(slot, home, home, voyage.group.nation, {},
		func(_limit: int) -> int: return target_slot - 15)
	if not check(int(order.get("fleet", -1)) == target_slot and not order.has("port"),
			slot, "Setup did not generate a tracking order without a port"):
		return false

	var waiting := voyage.snapshot()
	waiting.position = [LAUNCH_CELL.x * Voyage.SUBCELLS, LAUNCH_CELL.y * Voyage.SUBCELLS]
	waiting.in_port = true
	waiting.timer = 0
	if not check(voyage.resume(waiting), slot, "Could not set up the port departure"):
		return false
	voyage.tick(1, window, WIND, CURRENT, true)
	if not check(voyage.tracking_slot == target_slot and not voyage.in_port and voyage.destination_cell == INITIAL_TARGET,
			slot, "The tracking order did not send the fleet to the intended sea cell"):
		return false

	var cold := cold_load(voyage, slot)
	if not check(cold != null and cold.tracking_slot == target_slot,
			slot, "The tracking slot did not survive a JSON cold load"):
		return false
	var departure_position := voyage.position
	var previous_destination := voyage.destination_node
	voyage.update_tracking(MOVED_TARGET)
	cold.update_tracking(MOVED_TARGET)
	if not check(voyage.tracking_slot == target_slot and voyage.destination_cell == MOVED_TARGET and
			voyage.destination_node == Voyage.anchor_node(MOVED_TARGET) and voyage.destination_node != previous_destination and
			voyage.position == departure_position and same_state(voyage, cold),
			slot, "A moving target did not reroute both the live and cold-loaded fleet"):
		return false

	# Reaching the target's cell is a sea encounter, never a port arrival.
	var target_position := MOVED_TARGET * Voyage.SUBCELLS
	voyage.position = target_position
	cold.position = target_position
	voyage.tick(2, window, WIND, CURRENT, true)
	cold.tick(2, window, WIND, CURRENT, true)
	if not check(not voyage.in_port and voyage.tracking_slot == target_slot and same_state(voyage, cold),
			slot, "Reaching a tracked sea cell incorrectly ended the pursuit or docked the fleet"):
		return false

	var loss_position := voyage.position
	voyage.update_tracking(NO_TARGET)
	cold.update_tracking(NO_TARGET)
	if not check(voyage.tracking_slot == -1 and voyage.destination_cell == berth and
			voyage.destination_node == Voyage.anchor_node(berth) and voyage.position == loss_position and
			not voyage.in_port and same_state(voyage, cold),
			slot, "Losing the target did not send the fleet toward its home port"):
		return false
	var returning := cold_load(voyage, slot)
	if not check(returning != null and returning.tracking_slot == -1,
			slot, "The return voyage did not survive a JSON cold load"):
		return false
	voyage.tick(3, window, WIND, CURRENT, true)
	returning.tick(3, window, WIND, CURRENT, true)
	return check(same_state(voyage, returning), slot, "The cold-loaded return voyage moved differently")


func cold_load(voyage: Voyage, slot: int) -> Voyage:
	var fresh := Voyage.new(98765, slot)
	var decoded: Dictionary = JSON.parse_string(JSON.stringify(voyage.snapshot()))
	if fresh.resume(decoded) and same_state(fresh, voyage):
		return fresh
	return null


func same_state(first: Voyage, second: Voyage) -> bool:
	return JSON.parse_string(JSON.stringify(first.snapshot())) == JSON.parse_string(JSON.stringify(second.snapshot()))


func check(condition: bool, slot: int, message: String) -> bool:
	if not condition:
		printerr("Fleet %d: %s." % [slot, message])
	return condition
