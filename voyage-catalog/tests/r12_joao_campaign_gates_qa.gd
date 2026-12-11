extends SceneTree

const Opening := preload("res://joao_opening.gd")
const MANOR := 7

var passed := 0
var failures := 0


func _initialize() -> void:
	var massawa := _return_to_lisbon()
	massawa.massawa.stage = Opening.Massawa.PIETRO_REQUEST
	_check(_open_all_day(massawa), "Lisbon slot 7 opens all day for Pietro's request")
	_check(massawa.act("home") and massawa.location == "home" and massawa.massawa.scene == "pietro_request",
		"entering Ferrero Manor starts Pietro's request")

	var finale := _return_to_lisbon()
	finale.massawa.stage = Opening.Massawa.COMPLETE
	finale.nagasaki.stage = Opening.Nagasaki.COMPLETE
	finale.finale.stage = Opening.Finale.RETURN_LISBON
	_check(_open_all_day(finale), "Lisbon slot 7 opens all day on the final return")
	_check(finale.act("home") and finale.location == "home" and finale.finale.scene == "ending",
		"entering Ferrero Manor starts the final audience")
	while finale.finale.scene in ["ending", "epilogue"]:
		if not finale.act("finale_next"):
			break
	_check(finale.finale.is_complete(), "advancing the audience and epilogue completes the finale")

	var sailing := _return_to_lisbon()
	sailing.location = "sea"
	sailing.massawa.stage = Opening.Massawa.BASRA_TAVERN
	_check(not sailing.facility_open(MANOR), "Lisbon slot 7 stays closed between story visits at sea")
	sailing.location = "square"
	_check(not sailing.facility_open(MANOR) and sailing.act("home") and sailing.location == "square"
		and not sailing.door_denied_notice.is_empty() and sailing.massawa.scene.is_empty(),
		"a Lisbon stop without a manor audience leaves the door locked")
	sailing.massawa.stage = Opening.Massawa.COMPLETE
	sailing.nagasaki.stage = Opening.Nagasaki.COMPLETE
	sailing.finale.stage = Opening.Finale.SEEK_MARTINEZ
	_check(not sailing.facility_open(MANOR), "Lisbon slot 7 stays closed before the final fleet is defeated")

	print("PASSES: %d  FAILURES: %d" % [passed, failures])
	quit(0 if failures == 0 else 1)


func _return_to_lisbon() -> Opening:
	var game := Opening.new()
	game.location = "square"
	game._commissioned = true
	game._visited_mother = true
	game._tavern_gift = true
	game._departed = true
	game.tavern_seen = true
	game.crown.stage = 6
	game.pursuit.stage = 14
	return game


func _open_all_day(game: Opening) -> bool:
	for tick in Opening.DAY_TICKS:
		game.seville_tick = tick
		if not game.facility_open(MANOR):
			return false
	return true


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)
