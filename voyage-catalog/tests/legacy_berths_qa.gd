extends SceneTree
# Validate six historical berth changes without using any player data.
const Contacts = preload("res://sea_fleet_encounters.gd")
const Ships = preload("res://fleet_contacts_catalog.gd")
const Harbors = preload("res://md_harbors.gd")
var checks := 0
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(label)


func _run() -> void:
	var data := Contacts.new(Ships.voyages())
	var world := data.navigation_at(0, 0, 65238)
	var saved := data.save_state()
	saved.navigation = {"day": 0, "tick": 0, "seed": world.rng.ai, "subtick": 0.0,
		"fleets":world.ai_fleets.duplicate(true)}
	var first := ""
	for id: String in saved.navigation.fleets:
		if saved.navigation.fleets[id].mode in ["docked", "at_sea"]:
			first = id
			break
	if first.is_empty():
		push_error("no movable fleet")
		quit(1)
		return
	var old := {2:[354,344], 26:[146,384], 57:[72,402], 58:[72,438], 59:[164,597], 60:[74,546]}
	var fleet: Dictionary = saved.navigation.fleets[first]
	fleet.mode = "docked"
	fleet.dock_days = 2
	fleet.encounterable = false
	var dest := Contacts.new(Ships.voyages())
	for port: int in old:
		fleet.port_id = port
		fleet.position = old[port].duplicate()
		var stored: Dictionary = JSON.parse_string(JSON.stringify(saved))
		var tag := "port %d " % port
		var ok := dest.restore_state(stored)
		check(ok, tag + "read historical berth")
		if not ok:
			continue
		check(Contacts.WorldCatalog.plain(stored.navigation.fleets[first].position) == old[port], tag + "input untouched")
		var roundtrip := dest.save_state()
		var berth: Array = Contacts.WorldCatalog.plain(Harbors.HARBORS.data[port].berth)
		check(roundtrip.navigation.fleets[first].position == berth, tag + "moved to corrected pier")
		check(dest.restore_state(roundtrip), tag + "read again")
		for bad: Variant in [[old[port][0] + 1, old[port][1]], [], null, 5, [0, 1, 2]]:
			stored.navigation.fleets[first].position = bad
			check(not dest.restore_state(stored), tag + "reject malformed position")
		check(dest.save_state().navigation.fleets[first].position == berth, tag + "atomic restore")
		stored.navigation.fleets[first].position = old[port]
		stored.navigation.fleets[first].port_id = 0
		check(not dest.restore_state(stored), tag + "wrong port")
	print("OLD_BERTHS ", checks, " checks, failures ", errors)
	quit(1 if errors else 0)
