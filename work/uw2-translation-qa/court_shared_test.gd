extends SceneTree

const Opening = preload("res://joao_opening.gd")
const Court = preload("res://court.gd")
const Diplomacy = preload("res://diplomacy.gd")
const Screen = preload("res://opening.tscn")
var failures := 0


func check(value: bool, message: String) -> void:
	if value:return
	printerr(message)
	failures+=1


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for rank in 9:
		check(Court.next_rank_fame(rank)==500*(rank+1)*(rank+1),"Promotion threshold at rank %d"%rank)
	check(Court.next_rank_fame(9)==0,"No promotion after rank 9")
	for port: int in Court.CAPITALS:
		var issuer := Court.issuer_at(port)
		var court := Court.new()
		check(not court.announce(issuer,issuer,{"trade":499}),"No summons at fame499")
		check(court.announce(issuer,issuer,{"trade":500}),"Capital %d recognizes fame500"%port)
		check(court.admit(issuer,issuer),"The summons admits a commoner at their court")
		check(not court.admit(issuer,(issuer+1)%6),"A foreign summons cannot be used")
		check(Court.tax_permit_cost(issuer,issuer,1)==60000 and Court.tax_permit_cost(issuer,issuer,6)==0,"Native permit prices")
		check(Court.tax_permit_cost(issuer,(issuer+1)%6,1)==100000,"Foreign permit price")
		check(court.begin_commission(issuer,issuer,{"trade":500},13,34,false),"Accept a court cargo order")
		var restored := Court.new()
		check(restored.restore(JSON.parse_string(JSON.stringify(court.save_state()))),"Court cargo order serializes")
		check(not restored.complete_commission(issuer,{"trade":500},13,9),"Nine units do not clear a ten-unit order")
		check(restored.complete_commission(issuer,{"trade":500},13,10) and restored.rank==1,"Complete promotion")
	check(Court.expiry(Vector3i(1522,3,31))==152204,"March permit expires at April 1")
	check(Court.expiry(Vector3i(1522,9,30))==152210,"September permit expires at October 1")
	check(Court.expiry(Vector3i(1522,12,31))==152304,"Autumn permit expiry crosses calendar year")
	check_commissions()
	check_diplomacy()
	check_opening()
	check_royal_aid()
	check_screen()
	print("Court QA completed with ",failures," failures")
	quit(1 if failures else 0)


func check_commissions() -> void:
	var court := Court.new()
	check(court.announce(0,0,{"adventure":500}) and court.begin_commission(0,0,{"adventure":500},8,34,false,{"discoveries":4}),"An adventure commission records the actual findings baseline")
	check(not court.commission_ready(0,{"adventure":50000},8,0,4),"Fame growth alone does not meet the discovery order")
	check(court.complete_commission(0,{"adventure":500},8,0,5),"A new finding meets the discovery order")
	check(court.announce(0,0,{"piracy":2000}) and court.begin_commission(0,0,{"piracy":2000},8,34,false,{"adversary":2}),"A piracy commission designates a rival navy")
	court.record_naval_victory(1)
	check(not court.commission_ready(0,{"piracy":50000},8,0),"Another rival navy and fame growth do not meet the naval order")
	court.record_naval_victory(2)
	check(court.complete_commission(0,{"piracy":2000},8,0),"Defeating the target navy fulfills the order")
	for kind in ["letter","treaty"]:
		court.rank=1
		check(court.announce(0,0,{"trade":2000}) and court.begin_commission(0,0,{"trade":2000},8,34,false,{"envoy":kind,"adversary":1}),"A titled captain receives a diplomatic commission")
		check(not court.deliver(2) and court.deliver(1) and not court.deliver(1),"Only the destination court can receive the diplomatic document")
		var cold := Court.new()
		check(cold.restore(JSON.parse_string(JSON.stringify(court.save_state()))) and cold.commission_ready(0,{},0,0),"The foreign court response survives reload")
		check(court.complete_commission(0,{},0,0),"The home court promotes the returning envoy")
	check(not Court.eligible_for_privateer(0,0,{"piracy":999}) and Court.eligible_for_privateer(0,0,{"piracy":1000,"trade":1000}),"Privateer issuance requires 1,000 leading piracy fame")
	check(not Court.eligible_for_privateer(0,0,{"piracy":1000,"trade":1001}) and not Court.eligible_for_privateer(1,0,{"piracy":1000}),"Neither a stronger trade reputation nor a foreign court qualifies")


func check_diplomacy() -> void:
	var neutral := Diplomacy.new()
	check(neutral.record_victory(3,1,false,Vector3i.ONE)==0,"An ordinary win abroad keeps the home flag")
	check(neutral.standing(1)==89 and neutral.standing(3)==106 and neutral.relation(1,3)==41,"An unlicensed win updates personal standing and both state relations")
	var licensed := Diplomacy.new()
	check(licensed.victory_fame(563,3,1,true)==1652,"Privateering against the assigned rival multiplies the variable share of fame")
	check(licensed.record_victory(3,1,true,Vector3i(2,1,1))==0,"Privateering abroad does not trigger home sanctions")
	check(licensed.standing(1)==99 and licensed.standing(3)==124 and licensed.relation(1,3)==40,"The licensed and unlicensed native comparisons differ at settlement")
	var pirate := Diplomacy.new()
	check(pirate.victory_fame(563,Diplomacy.PIRATE_FLAG,1,false)==1289,"The pirate flag multiplies variable fame threefold")
	pirate.record_victory(Diplomacy.PIRATE_FLAG,1,false,Vector3i(2,1,1))
	check(pirate.standing(1)==89 and pirate.standing(3)==100,"A pirate win no longer grants the original crown personal standing")
	licensed.deliver_envoy(2,1,false)
	check(licensed.relation(2,1)==40 and licensed.relation(1,2)==40,"A royal letter raises both national relations")
	licensed.deliver_envoy(2,1,true)
	check(licensed.relation(2,1)==50 and licensed.relation(1,2)==50,"The treaty response carries a larger diplomatic improvement")
	var attacker := Diplomacy.new()
	for count in 3:
		var sanction := attacker.record_victory(3,3,false,Vector3i.ZERO)
		check(sanction==count,"Repeat attacks on the home navy escalate to loss of title and flag")
	var cold := Diplomacy.new()
	check(cold.restore(JSON.parse_string(JSON.stringify(attacker.save_state()))) and cold.pirate_flag,"The new flag survives cold loading")
	check(cold.guard_response(3,"otto",12,40,149)=="","The guards allow a roll equal to the captain's standing")
	check(cold.guard_response(3,"otto",12,41,50)=="escape","A captain can escape a hostile court guard")
	check(cold.guard_response(3,"otto",12,41,149)=="fine" and cold.standing(3)==100,"Capture and a fine reset the court's personal attitude")
	check(cold.request_asylum(1,Diplomacy.PIRATE_FLAG) and not cold.confirm_asylum(2),"Asylum cannot be approved by the wrong court")
	check(cold.confirm_asylum(1) and cold.allegiance==1 and not cold.pirate_flag,"Asylum replaces the outlaw flag with the welcoming nation")


func check_envoy_round_trip(source: Opening, kind: String, assignment: int) -> void:
	var game := Opening.new()
	check(game.restore(source.to_save()), "Restore promoted captain before diplomacy")
	game.economy.grant_trade_fame(2000)
	while (game._bank_elapsed_days + game.court.rank) % 4 != assignment:
		game._advance_bank_calendar(1)
	game.location = "square"
	check(game.act("pier") and game.act("back") and game.act("palace"), "Receive another summons")
	check(game.act("court_commission") and game.court.commission.get("kind") == kind, "Accept royal " + kind)
	if game.court.commission.get("kind") != kind: return
	var country := game.country_id
	var target := int(game.court.commission.adversary)
	var port := int(Court.CAPITALS.find_key(target))
	var cash := game.balance
	var fame := game._court_fame()
	var before := game.diplomacy.relation(country,target)
	check(not game.act("court_deliver") and not game.act("court_complete"), "Home court needs the foreign reply")
	game.location = "square"
	check(game.act("church") and game.act("recruit"), "Enrico joins before departure")
	# Stage the arrival, retaining the mission earned at the Portuguese court.
	game._departed = true
	game.location = str(Opening.TOWN_IDS.find_key(port))
	game.seville_tick = 24
	check(game.act("door_5") and game.act("court_deliver"), "Present mission to the foreign monarch")
	var expected := mini(100, before + (5 if kind == "letter" else 10))
	check(game.diplomacy.relation(country,target) == expected and game.diplomacy.relation(target,country) == expected and not game.act("court_deliver"), "Diplomatic improvement applies once to both countries")
	var resumed := Opening.new()
	check(resumed.restore(JSON.parse_string(JSON.stringify(game.to_save()))) and resumed.diplomacy.relation(country,target) == expected, "Foreign reply survives reload")
	resumed.location = "square"
	resumed.seville_slot = -1
	check(resumed.act("palace") and resumed.act("court_complete") and resumed.court.rank == 2, "Return reply and receive promotion")
	check(resumed.balance == cash and resumed._court_fame() == fame and not resumed.act("court_complete"), "Diplomatic promotion preserves coins and fame and cannot repeat")
	print("Royal ", kind, " country ", country, " -> ", target, " relation ", before, " -> ", expected, ", cash ", cash, " -> ", resumed.balance)


func check_opening() -> void:
	var game := Opening.new()
	game.location="square"
	game._ship=true
	game._commissioned=true
	game._sailors=Opening.STARTING_SAILORS
	game.seville_tick=24
	game.balance=160000
	game.economy.grant_trade_fame(500)
	check(game.act("pier") and game.court.invitation==0,"Harbor office opens the Portuguese summons")
	check(game.act("back") and game.act("palace"),"Player can enter the Lisbon palace from the square")
	check(game.act("court_commission"),"Court commission starts through the public action")
	for port in [15,17]:
		var state := game.economy.port_state(port)
		check(game.economy.invest(port,0,"commerce",75*int(state.commerce),game.balance).ok,"Native economy exercises the commissioned ally count")
	check(game.act("court_complete") and game.court.rank==1,"Court promotion settles through the on-screen action")
	check_envoy_round_trip(game, "letter", 2)
	check_envoy_round_trip(game, "treaty", 3)
	check(game.act("court_permit") and game.balance==100000 and game.has_tax_permit(0),"Domestic permit uses the shared inventory and price")
	game.credit_piracy_fame(10000)
	check(game.act("court_privateer") and game.has_privateer_permit(0) and game.balance==100000,"The court issues the domestic privateer permit for free")
	var cold := Opening.new()
	check(cold.restore(JSON.parse_string(JSON.stringify(game.to_save()))) and cold.location=="palace" and cold.court.rank==1 and cold.has_tax_permit(0),
		"The ordinary palace, title and permit survive cold loading")
	game.location="istanbul_room"
	game.seville_slot=0
	var undiscounted := game.market_price(33,true)
	var taxed_sale := game.market_price(33,false)
	game.seville_slot=5
	check(game.act("court_permit") and game.balance==0 and game.has_tax_permit(2),"A noble can buy a foreign permit")
	game.seville_slot=0
	check(game.market_price(33,true)<undiscounted,"Istanbul market honors the Ottoman permit")
	check(game.market_price(33,false)==taxed_sale,"The permit changes purchase duty and leaves sale proceeds unchanged")
	var days:=0
	while game.calendar_date(game._bank_elapsed_days+days)!=Vector3i(1522,9,30):days+=1
	game._advance_bank_calendar(days)
	check(game.has_tax_permit(2) and game.has_tax_permit(0),"Both permits remain on September 30")
	game._advance_bank_calendar(1)
	check(not game.has_tax_permit(2) and not game.has_tax_permit(0) and game.has_privateer_permit(0),"Tax permits expire on October 1 while the privateer permit remains")
	var city: Dictionary=game.economy.port_state(2)
	check(game.market_price(33,true)==game.market_rates.price(2,33,true,int(city.commerce),false),"Current market applies tax again after expiry")
	game.balance=100000
	game.seville_slot=5
	check(game.act("court_permit") and game.has_tax_permit(2),"An expired foreign permit can be renewed")
	days=0
	while game.calendar_date(game._bank_elapsed_days+days)!=Vector3i(1523,3,31):days+=1
	game._advance_bank_calendar(days)
	check(game.has_tax_permit(2),"Renewed permit remains until March 31")
	game._advance_bank_calendar(1)
	check(not game.has_tax_permit(2),"Renewed permit expires on April 1")
	check(game.act("court_asylum") and game.country_id==0,"The first asylum action keeps the present country until confirmation")
	check(game.act("court_asylum_cancel") and game.country_id==0,"Canceling asylum keeps the current flag")
	check(game.act("court_asylum") and game.act("court_asylum_confirm") and game.country_id==2 and game.fleet_flag()==2 and game.court.rank==1,
		"Foreign palace confirmation changes nationality and fleet flag with the title preserved")
	var path := OS.get_environment("VOYAGE_COURT_ALI_SLOT")
	if path.is_empty():
		print("Skipped Ali story subsidy and summons checks (no checkpoint specified)")
	else:
		var json := JSON.new()
		if not FileAccess.file_exists(path) or json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary or not json.data.get("game") is Dictionary:
			check(false, "Cannot read the requested Ali checkpoint: " + path)
			return
		var slot: Dictionary = json.data
		var ali := Opening.new()
		check(ali.restore(slot.game) and ali.ali.noble_rank==1,"Older genuine Ali checkpoint restores and keeps its story title")
		var ali_story := preload("res://ali_story.gd")
		ali.ali.stage=ali_story.FIRST_AUDIENCE
		ali.ali.scene=""
		ali.location="istanbul"
		ali.seville_slot=-1
		ali.seville_tick=24
		ali.economy.trade_fame=2000
		check(ali.act("door_3") and ali.court.invitation==-1,"Ali may collect the first story subsidy without a generic summons intervening")
		check(ali.act("to_street"),"Ali can return to the exterior after using the office")
		ali.ali.stage=ali_story.THIRTY_ALLIES
		check(ali.act("door_3") and ali.court.invitation==2 and ali.court.rank==1,
			"After the first subsidy, Ali receives an ordinary summons at the rank-one threshold")


func check_royal_aid() -> void:
	var game := Opening.new()
	game.location="palace"
	game.seville_tick=24
	game._ship=true
	game._commissioned=true
	game._sailors=Opening.STARTING_SAILORS
	game.court.rank=3
	var politics := game.diplomacy.save_state()
	politics.standing[0]=129
	check(game.diplomacy.restore(politics),"A friendly but ineligible court loads")
	game.diplomacy.accrue_royal_aid(0,1880,3)
	check(game.diplomacy.royal_gold(0)==0 and game.diplomacy.royal_ship(0)==-1,"Attitude 129 does not accrue royal aid")
	politics.standing[0]=130
	check(game.diplomacy.restore(politics),"The captured month-boundary control loads")
	game._advance_bank_calendar(30)
	check(game.act("court_influence") and "欧洲" in game.last_receipt,"The palace provides a regional alliance and revenue report")
	var cash_before: int=game.balance
	var aid := Opening.new()
	check(aid.restore(game.to_save()), "Load the available royal grant")
	var amount := aid.diplomacy.royal_gold(0)
	aid.balance = Opening.BANK_CASH_CAP - amount + 1
	var before := aid.balance
	check(aid.act("court_aid_gold") and aid.balance == before and aid.diplomacy.royal_gold(0) == amount, "Reject an overflowing grant in full and keep it available")
	var resumed := Opening.new()
	check(resumed.restore(JSON.parse_string(JSON.stringify(aid.to_save()))), "Reload after refusing the overflowing grant")
	resumed.balance -= 1
	check(resumed.act("court_aid_gold") and resumed.balance == Opening.BANK_CASH_CAP and resumed.diplomacy.royal_gold(0) == 0, "Grant can be retried when the full amount fits")
	check(game.act("court_aid_gold") and game.balance==cash_before+1000 and game.act("court_aid_gold")
		and game.balance==cash_before+1000,"Royal funds pay once through the palace player action")
	var controls := [[27,15,5,30],[18,20,5,35],[27,15,5,50],[63,150,30,320],[18,15,10,55],[27,30,10,80],[27,30,10,80],[36,45,15,120]]
	for index in controls.size():
		var branch := Opening.new()
		check(branch.restore(game.to_save()), "Load available ship")
		var state := branch.diplomacy.save_state()
		state.royal_ship_models[0] = index
		check(branch.diplomacy.restore(state) and branch.act("court_aid_ship", 8, 0, "海燕号"), "Claim and name gift")
		var reload := Opening.new()
		check(reload.restore(JSON.parse_string(JSON.stringify(branch.to_save()))), "Reload the named royal ship")
		var ship: Dictionary = reload.fleet_yard_roster()[1]
		print("Royal model ", index, " ", [ship.hull, ship.crew_max, ship.gunports, ship.hold], " ", ship.name, " crew ", ship.crew, " guns ", ship.guns, " remaining ", reload.diplomacy.royal_ship(0))
		check([int(ship.hull),ship.crew_max,ship.gunports,ship.hold] == controls[index] and ship.name == "海燕号" and ship.crew == 0 and ship.guns == 0 and reload.diplomacy.royal_ship(0) == -1, "Native royal ship configuration %d" % index)
	check(game.act("court_aid_ship") and game.fleet_prizes.size()==1 and game.fleet_prizes[0].type=="hansa_cog","Royal ship aid adds the original class to the fleet")
	var restored := Opening.new()
	check(restored.restore(JSON.parse_string(JSON.stringify(game.to_save()))) and restored.fleet_prizes.size()==1 and restored.diplomacy.royal_ship(0)==-1,
		"The assisted vessel and spent stock survive reload")


func check_screen() -> void:
	var page := Screen.instantiate()
	page.slots.directory = OS.get_temp_dir().path_join("voyage-court-screen-%d" % Time.get_ticks_usec())
	check(DirAccess.make_dir_absolute(page.slots.directory) == OK, "Create an isolated screen-test slot")
	root.add_child(page)
	var game := Opening.new()
	game.location="palace"
	game._ship=true
	game._commissioned=true
	game.court.rank=1
	game.seville_tick=24
	game.balance=60000
	game._sailors=Opening.STARTING_SAILORS
	var state := game.diplomacy.save_state()
	state.royal_ship_models[0] = 1
	state.royal_ship_stock[0] = 1
	check(game.diplomacy.restore(state), "The Portuguese court has a Hansa cog available")
	page.game=game
	page._navigate("play")
	var permit: Button
	for button: Button in page.find_children("*","Button",true,false):
		if button.text=="申请免税许可证 · 60000 金币" and not button.disabled:
			permit=button
			break
	check(is_instance_valid(permit),"The main palace screen renders an enabled permit button")
	if is_instance_valid(permit):permit.pressed.emit()
	check(game.has_tax_permit(0) and game.balance==0,"The rendered button settles the permit purchase")
	var entry: LineEdit
	for field: LineEdit in page.find_children("*","LineEdit",true,false):
		if field.is_visible_in_tree() and field.placeholder_text.begins_with("赠船船名"):
			entry = field
	var claim: Button
	for button: Button in page.find_children("*","Button",true,false):
		if button.is_visible_in_tree() and button.text.begins_with("领取王室船舶"):
			claim = button
	check(is_instance_valid(entry) and is_instance_valid(claim), "Court renders the naming field and grant button")
	if is_instance_valid(entry) and is_instance_valid(claim):
		entry.text = "远洋号"
		claim.pressed.emit()
		var fresh := Screen.instantiate()
		fresh.slots.directory = page.slots.directory
		root.add_child(fresh)
		fresh._load_slot("auto")
		check(fresh.game != null and fresh.game.fleet_prizes.size() == 1, "Fresh screen restores the awarded ship from the automatic slot")
		if fresh.game != null and fresh.game.fleet_prizes.size() == 1:
			fresh._act("back")
			fresh._act("yard")
			var vessel: Dictionary = fresh.game.fleet_yard_roster()[1]
			check(fresh.game.location == "yard" and vessel.name == "远洋号" and vessel.hold == 35 and vessel.gunports == 5, "Shipyard sees the named royal ship and original layout")
			check(fresh.game.fleet_yard_service(vessel.id,"rename",0,0,"归航号"), "Rename the royal ship through the shipyard")
			fresh._save_manual()
			fresh._load_slot("manual")
			check(fresh.game.fleet_yard_roster()[1].name == "归航号" and fresh.game.diplomacy.royal_ship(0) == -1, "Manual restore keeps the shipyard name and spent aid")
		root.remove_child(fresh)
		fresh.free()
	root.remove_child(page)
	page.free()
