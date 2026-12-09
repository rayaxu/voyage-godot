extends SceneTree

const Opening = preload("res://joao_opening.gd")

func serialized(data: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(data))

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(1)
		return
	var record := serialized(JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	var live := Opening.new()
	if not live.restore(record.game):
		quit(1)
		return
	var contacts := live.fleet_contacts
	live.recruit_roster.population.seed = 1251
	var ids := ["md-18","md-17","md-12","md-09","md-07","md-06","md-04","md-03"]
	for id: String in ids:
		var where := contacts._fleet_position(id,live._sea_days)
		if contacts.begin(id,where,live._sea_days,live.campaign_flagship_profile())==null or not contacts.finish(id,{"result":"win"},live._sea_days):
			printerr("Unable to stage fleet defeat ",id)
			quit(1)
			return
	var pending_seen := {}
	var rebuilt := {}
	for month in 24:
		# Stage commander vacancies after the first shipbuilding cycle to exercise waiting hulls.
		if month==1:
			for id: String in ids:
				live.recruit_roster.release_fleet_commander(id)
		var loaded := Opening.new()
		if not loaded.restore(serialized(live.to_save())):
			printerr("Could not restore before month ",month+1)
			quit(1)
			return
		var start := live.calendar_date(live._bank_elapsed_days)
		while live.calendar_date(live._bank_elapsed_days).y==start.y:
			live._advance_bank_calendar(1)
			loaded._advance_bank_calendar(1)
		var state := contacts.save_state()
		if serialized(state)!=serialized(loaded.fleet_contacts.save_state()) or serialized(live.recruit_roster.save_state())!=serialized(loaded.recruit_roster.save_state()) or live.recruit_roster.commanding!=loaded.recruit_roster.commanding:
			printerr("Fleet, commander or ship allocation diverged in month ",month+1)
			quit(1)
			return
		for id in ids:
			if state.unassigned_ships.has(id): pending_seen[id]=true
			if state.reformed.has(id): rebuilt[id]=state.reformed[id].ships
	print("Pending hulls observed for ",pending_seen.size()," fleets. Rebuilt sizes ",rebuilt)
	quit(int(pending_seen.is_empty() or rebuilt.size()!=ids.size()))
