extends SceneTree

const Opening = preload("res://joao_opening.gd")
const Harbors = preload("res://data/md_harbors.json")

func check_spanish_rebuild(with_vacancy: bool) -> bool:
	var game := Opening.new()
	game.recruit_roster.population.seed = 173
	var contacts := game.fleet_contacts
	var id := "md-18"
	var start := contacts.save_state()
	start.rebuild_seed = 173
	start.resolved = [id]
	if not contacts.restore_state(start): return false
	if with_vacancy:
		game.recruit_roster.release_fleet_commander(id)
		if not game.recruit_roster.population.vacancies.has("md_random_022"): return false
	for month in range(1,8):
		var previous_month := game.calendar_date(game._bank_elapsed_days).y
		while game.calendar_date(game._bank_elapsed_days).y==previous_month:
			game._advance_bank_calendar(1)
		var state := contacts.save_state()
		var waiting: Array = state.unassigned_ships.get(id,[])
		var fleet: Dictionary = state.reformed.get(id,{})
		print("md-18 vacancy=",with_vacancy," month=",month," pending=",waiting.size()," commissioned=",fleet.get("ships",0)," commander=",fleet.get("commander",""))
		if not fleet.is_empty(): return fleet.ships==10 and waiting.is_empty()
		if waiting.size()!=10: return false
	return false

func _initialize() -> void:
	var failures := 0
	for with_vacancy: bool in [false,true]:
		if not check_spanish_rebuild(with_vacancy): failures+=1
	# Each row is a separate Japanese fleet-rebuilt-original-<slot>.state.
	for row in [[15,91,1],[18,91,1],[35,97,29],[45,101,8],[65,95,4]]:
		var game := Opening.new()
		game.recruit_roster.population.seed = 173
		var contacts := game.fleet_contacts
		var id := "md-%02d" % row[0]
		var start := contacts.save_state()
		start.rebuild_seed = 173
		start.resolved = [id]
		if not contacts.restore_state(start):
			quit(1)
			return
		for month in range(1,8):
			var previous_month := game.calendar_date(game._bank_elapsed_days).y
			while game.calendar_date(game._bank_elapsed_days).y==previous_month:
				game._advance_bank_calendar(1)
			if not contacts.is_reformed(id): continue
			var fleet: Dictionary = contacts.save_state().reformed[id]
			var commander := int(game.recruit_roster._catalog[fleet.commander].md_record)
			var berth: Array = Harbors.data[row[2]].berth
			var home_matches := contacts._fleet_position(id,game._sea_days)==Vector2(berth[0],berth[1])
			print(id," cycle ",month,", ships ",fleet.ships,", home matches ",home_matches,", commander ",commander," (reference ",row[1],")")
			if fleet.ships!=10 or not home_matches or commander!=row[1]: failures+=1
			break
		if not contacts.is_reformed(id):
			failures+=1
			printerr(id," did not rebuild")
	quit(int(failures>0))
