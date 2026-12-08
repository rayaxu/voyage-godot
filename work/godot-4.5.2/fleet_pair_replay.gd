extends SceneTree

const Contacts := preload("res://sea_fleet_encounters.gd")
const Catalog := preload("res://fleet_contacts_catalog.gd")
const Game := preload("res://joao_opening.gd")

func _initialize() -> void:
	var path: String = get_script().resource_path.get_base_dir().path_join("jp_fleet_pair.json")
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	var contacts := Contacts.new(Catalog.voyages())
	contacts.first_joao_departure(1)
	var clock := int(rows[0][0])
	for i in range(1,rows.size()):
		var row: Array = rows[i]
		if int(row[0]) % 48 != (clock+1) % 48:
			printerr("Clock discontinuity at ",i)
			quit(1)
			return
		var cell := Vector2i(int(row[1][0]),int(row[1][1]))
		contacts.sail_ticks(clock,1,cell,int(row[2]))
		clock += 1
		var save := contacts.save_state()
		# The MD may write the new clock and its fleet positions on different
		# video frames. Require both fleets to match on the same original frame.
		var matched := false
		for pair: Array in row[4]:
			if point(save.joao_voyage[0].position) == point(pair[0]) and point(save.joao_voyage[1].position) == point(pair[1]):
				matched = true
				break
		if not matched:
			printerr("Fleet positions differ at ",clock," got ",save.joao_voyage[0].position," ",save.joao_voyage[1].position," observed ",row[4])
			quit(1)
			return
		if i % 13 == 0 or save.joao_voyage[1].reset_heading:
			contacts = Contacts.new(Catalog.voyages())
			if not contacts.restore_state(JSON.parse_string(JSON.stringify(save))):
				printerr("Cold restore failed at ",clock)
				quit(1)
				return
	print("Both runtime fleets matched the original for ",rows.size()-1," half-hours through repeated cold loads.")
	var game := Game.new()
	for action in ["next","next","go_home","accept","yard","take_ship","back","church","recruit","back","pier","sail","confirm_sail"]:
		if not game.act(action):
			quit(1)
			return
	if not game.fleet_contacts.restore_state(JSON.parse_string(JSON.stringify(contacts.save_state()))):
		quit(1)
		return
	var final_pair: Array = rows[-1][4][0]
	var at := point(final_pair[1]) / 60
	var contact := game.fleet_contacts.nearest(at,game._sea_days,0.0)
	if contact.get("id") != "md-06" or game.contact_fleet("md-06",Vector2(146,295)) or not game.contact_fleet("md-06",at):
		printerr("Fleet 6 contact/battle range did not follow its re-entry into local waters.")
		quit(1)
		return
	print("Cold-loaded fleet 6 can be engaged only within range of its moving position.")
	quit()

func point(value: Array) -> Vector2i:
	return Vector2i(int(value[0]),int(value[1]))
