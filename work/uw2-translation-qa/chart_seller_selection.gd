extends SceneTree

const Opening = preload("res://joao_opening.gd")

func run_case(hired: int, seller_sails := false) -> bool:
	var game := Opening.new()
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		printerr("Pass the pre-departure Lisbon pier checkpoint")
		return false
	var checkpoint: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not game.restore(checkpoint.game) or not game.act("back"): return false
	game.seville_tick = 24
	game.balance = 5000
	game.generate_new_treasure_layout(173)
	for site: Dictionary in game.discoveries.PORTS.data:
		game.discoveries.scan(Vector2(site.x,site.y))
		if game.adventure_fame>=500: break
	game._advance_bank_calendar(2)
	for record in [84,102].slice(0,hired):
		game.recruit_roster.hire(game.recruit_roster.contact_details(record))
	if not game.act("pier") or not game.act("back") or not game.act("palace") or not game.act("court_commission"):
		return false
	var hunt := game.court.commission
	if hired==2: return hunt.get("kind")=="discovery"
	var number := 84 if hired==0 else 102
	if hunt.get("kind")!="treasure" or int(hunt.seller)!=number: return false
	game.location = "square"
	if not game.act("guild") or not game.act("treasure_clue") or hunt.phase!=1: return false
	# Stage only the arrivals between ports.
	if not game.act("back") or not game.act("pier") or not game.act("sail") or not game.act("confirm_sail"): return false
	game.seville_tick = 24
	game.location = Opening.TOWN_IDS.find_key(int(hunt.guild))
	game.seville_slot = -1
	if not game.act("door_6") or not game.act("treasure_clue") or hunt.phase!=2: return false
	var seller := game.recruit_roster.officer_whereabouts(number)
	game.location = Opening.TOWN_IDS.find_key(int(seller.port))
	game.seville_slot = -1
	if not game.act("door_%d"%seller.facility) or game.buy_treasure_chart(seller.id) or game.hire_officer(seller.id): return false
	if not game.treat_officer(seller.id) or hunt.phase!=3: return false
	if seller_sails:
		# Start with a reformed fleet at its home port, with this particular seller appointed.
		var id := "md-01" if number==84 else "md-41"
		var fleets := game.fleet_contacts.save_state()
		fleets.reformed[id] = {"day":0,"generation":1,"level":10,"ships":1,
			"commander":seller.id,"navigation":12,"strength":60}
		if not game.fleet_contacts.restore_state(fleets): return false
		var saved: Dictionary = JSON.parse_string(JSON.stringify(game.to_save()))
		var restored := Opening.new()
		if not restored.restore(saved): return false
		game = restored
		hunt = game.court.commission
		var previous := game.balance
		if game.buy_treasure_chart(seller.id) or game.balance!=previous or hunt.phase!=3: return false
		game.location = Opening.TOWN_IDS.find_key(int(hunt.guild))
		game.seville_slot = -1
		if not game.act("door_6") or not game.act("treasure_clue") or not game.last_receipt.contains("目前不在港内"): return false
		var position := game.fleet_contacts._fleet_position(id,game._sea_days)
		if game.fleet_contacts.begin(id,position,game._sea_days,game.campaign_flagship_profile())==null: return false
		if not game.fleet_contacts.finish(id,{"result":"win"},game._sea_days): return false
		seller = game.recruit_roster.officer_whereabouts(number)
		if int(seller.port)<0 or not game.act("treasure_clue") or not game.last_receipt.contains(str(game.discoveries.PORTS.data[int(seller.port)].name)): return false
		game.location = Opening.TOWN_IDS.find_key(int(seller.port))
		game.seville_slot = -1
		if not game.act("door_%d"%seller.facility): return false
	var cash := game.balance
	return game.buy_treasure_chart(seller.id) and hunt.phase==4 and game.balance==cash-1000 and not game.buy_treasure_chart(seller.id)

func _initialize() -> void:
	for hired in 3:
		if not run_case(hired):
			printerr("Chart seller selection failed with ",hired," candidates hired")
			quit(1)
			return
	for hired in 2:
		if not run_case(hired,true):
			printerr("Seller at sea case failed for candidate ",hired)
			quit(1)
			return
	print("Both sellers resume the original sale after an appointment, reload and defeat of the commanding fleet")
	quit()
