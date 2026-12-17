extends SceneTree

# godot --headless --path . --script res://tests/merchant_rare_events_qa.gd
const Game := preload("res://joao_opening.gd")
const Events := preload("res://merchant_voyage_events.gd")
const RealmView := preload("res://merchant_realm_view.gd")
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func game_fixture() -> Game:
	var game := Game.new()
	game.location = "square"
	game.seville_tick = 18
	game._forced_entry_cost_ticks = 1
	game._commissioned = true
	game._ship = true
	game._enrico = true
	game._tavern_gift = true
	game._visited_mother = true
	game._sailors = 30
	game._water_tenths = 120
	game._food_tenths = 120
	game.balance = 250000
	check(game.act("guild") and game.company_action("register"), "register merchant guild")
	return game


func clone(game: Game, label: String) -> Game:
	var loaded := Game.new()
	check(loaded.restore(JSON.parse_string(JSON.stringify(game.to_save()))),label)
	return loaded


func state(game: Game) -> Dictionary:
	return game.merchant_board.state.world.voyage


func guaranteed_scene_roll(game: Game, event: String, passage: int) -> void:
	var days := 30
	for candidate in range(30, 300):
		if Events._draw(game,"rare/" + event,candidate,100) < 24:
			days = candidate
			break
	state(game).sailing_days = days - passage


func arrive(game: Game, port: int, passage: int, damage := false) -> void:
	game.location = "sea"
	game._departed = true
	game._departure_day = game._sea_days
	game._sea_days += passage
	if damage:
		game._storm_damage(70)
	if port == 0:
		check(game.dock_lisbon(), "normal Lisbon dock")
	else:
		check(game.dock_foreign(str(Game.TOWN_IDS.find_key(port))), "normal foreign dock %d" % port)


func await_letter(game: Game, event: String) -> bool:
	if state(game).letters.is_empty():
		check(false,"follow-up sent")
		return false
	var due := int(state(game).letters[0].due)
	check(Events.choose(game,event,0,true).is_empty(),"reply cannot be claimed early")
	game._advance_bank_calendar(due-game._bank_elapsed_days)
	Events.announce_letters(game)
	check(state(game).letters[0].announced,"ready reply posts to merchant bulletin")
	return true


func run() -> void:
	var storm_game := game_fixture()
	storm_game._advance_bank_calendar(88)
	guaranteed_scene_roll(storm_game,"E17",6)
	arrive(storm_game,27,6)
	check(state(storm_game).pending.get("id") != "E17", "no loss notice without an actual storm")
	state(storm_game).pending = {}
	guaranteed_scene_roll(storm_game,"E17",6)
	arrive(storm_game,27,6,true)
	if state(storm_game).pending.get("id") != "E17":
		check(false,"storm-damaged flagship triggers Bordeaux notice")
		quit(1)
		return
	check(state(storm_game).pending.lead == storm_game.ship_name, "notice records the actual flagship")
	check(storm_game._flagship_hull() > 0, "surviving flagship still under command")
	var storm_hull := storm_game._flagship_hull()
	var remained := storm_game.fleet_prizes.size()
	var notice_copy := clone(storm_game,"pending notice reload")
	var cash := notice_copy.balance
	check(not Events.choose(notice_copy,"E17",0,false).is_empty(), "pay notarization choice")
	check(notice_copy.balance == cash - 90, "actual fee")
	check(Events.choose(notice_copy,"E17",0,false).is_empty(), "no duplicate first choice")
	notice_copy = clone(notice_copy,"pending maritime letter reload")
	var season := floori(notice_copy.merchant_board.state.day / 90.0)
	if await_letter(notice_copy,"E17"):
		check(floori(notice_copy.merchant_board.state.day / 90.0) > season,"reply crosses a real season rollover")
		cash = notice_copy.balance
		check(not Events.choose(notice_copy,"E17",0,true).is_empty() and notice_copy.balance == cash + 310, "documented compensation")
		check(Events.choose(notice_copy,"E17",0,true).is_empty(), "no second compensation")
		check(notice_copy._flagship_hull() == storm_hull and notice_copy.fleet_prizes.size() == remained, "event never alters fleet ownership")
		notice_copy._advance_bank_calendar(380)
		guaranteed_scene_roll(notice_copy,"E17",6)
		arrive(notice_copy,27,6,true)
		check(Events.Rare.eligible(notice_copy,"E17",state(notice_copy),6),"new eligible storm after annual cooldown")
		check(state(notice_copy).pending.get("id") != "E17","rare event remains one-time")

	var harbor_copy := clone(storm_game,"alternate maritime reply")
	check(not Events.choose(harbor_copy,"E17",1,false).is_empty(),"ask the ports to correct the register")
	if await_letter(harbor_copy,"E17"):
		check(not Events.choose(harbor_copy,"E17",1,true).is_empty(),"publish supply notice")
		check(harbor_copy.market_rates.bulletins["28/45"].shift == 22,"Nantes timber prices change")
		var published := clone(harbor_copy,"temporary rate and archive persist")
		published._advance_bank_calendar(18)
		check(not published.market_rates.bulletins.has("28/45"),"Nantes rate expires")

	var trade_game := game_fixture()
	trade_game._advance_bank_calendar(80)
	guaranteed_scene_roll(trade_game,"E18",6)
	arrive(trade_game,0,6)
	check(state(trade_game).pending.get("id") != "E18","no apprentice letter without convoy voyage history")
	state(trade_game).pending = {}
	trade_game.location = "guild"
	check(trade_game.receive_prize({"id":"training-ship","type":"caravela_latina","name":"望星号","cell":[1,1],
		"hull":22,"hull_max":24,"crew":5,"crew_max":40,"guns":2,"ammo":3,"movement":3,
		"cargo":{},"water_tenths":100,"food_tenths":100}),"acquire a real escort")
	trade_game._set_escort_crew(trade_game.fleet_prizes[0],5)
	var officer: String = trade_game.recruit_roster._catalog.keys()[0]
	trade_game.recruit_roster.hire(trade_game.recruit_roster._details(officer))
	trade_game.crew_morale["training-ship"] = 61
	var destination := -1
	for route: Dictionary in trade_game.trade_convoys.routes(trade_game):
		if not trade_game.trade_convoys.preview(trade_game,"training-ship",route.port,5000,officer).is_empty():
			destination = int(route.port)
			break
	check(destination >= 0,"profitable convoy route")
	if destination < 0:
		quit(1)
		return
	check(trade_game.trade_convoys.dispatch(trade_game,"training-ship",officer,destination,5000).is_empty(),"dispatch real convoy")
	if trade_game.trade_convoys.snapshot().is_empty():
		quit(1)
		return
	for cycle in 30:
		if int(trade_game.trade_convoys.snapshot()[0].voyages) >= 4: break
		trade_game._advance_bank_calendar(6)
	check(int(trade_game.trade_convoys.snapshot()[0].voyages) >= 4,"four genuine completed convoy voyages")
	guaranteed_scene_roll(trade_game,"E18",6)
	arrive(trade_game,0,6)
	if state(trade_game).pending.get("id") != "E18":
		check(false,"veteran convoy causes apprentice invitation")
		quit(1)
		return
	check(Events.Rare.lead_text(trade_game,"E18",state(trade_game).pending.lead).contains("望星号"),"actual convoy and captain identified")
	var ui := preload("res://opening.tscn").instantiate()
	get_root().add_child(ui)
	ui.game = trade_game
	RealmView.show_voyage_events(ui)
	check(ui.find_child("MerchantVoyageEvents",true,false) != null,"rare notice uses real merchant UI")
	ui.queue_free()

	var trained := clone(trade_game,"apprentice notice reloads")
	check(not Events.choose(trained,"E18",0,false).is_empty(),"training funding")
	trained = clone(trained,"paid apprentice letter reloads")
	if await_letter(trained,"E18"):
		var morale := int(trained.trade_convoys.snapshot()[0].morale)
		check(not Events.choose(trained,"E18",0,true).is_empty(),"collect training outcome")
		check(trained.trade_convoys.snapshot()[0].morale == mini(100,morale+14),"improves only the real convoy morale")
		check(Events.choose(trained,"E18",0,true).is_empty(),"training cannot be awarded twice")
		check(clone(trained,"trained convoy reloads").trade_convoys.snapshot()[0].morale == mini(100,morale+14),"morale persists")
		check_apprentice(trained)
	var audited := clone(trade_game,"alternative apprentice decision")
	check(not Events.choose(audited,"E18",1,false).is_empty(),"audit port fees")
	if await_letter(audited,"E18"):
		var budget := int(audited.trade_convoys.snapshot()[0].cash)
		check(not Events.choose(audited,"E18",0,true).is_empty(),"credit original convoy")
		check(audited.trade_convoys.snapshot()[0].cash == budget + 240,"convoy-only refund applied")
		check(Events.choose(audited,"E18",0,true).is_empty(),"refund cannot be duplicated")
	var retired := clone(trade_game,"stale apprentice lead fixture")
	retired.location = "guild"
	check(retired.trade_convoys.recall(retired,"training-ship").is_empty(),"request recall")
	for day in 60:
		if retired.trade_convoys.snapshot()[0].state == "recalled": break
		retired._advance_bank_calendar(1)
	var reserve := retired.balance
	check(Events.choose(retired,"E18",0,false).is_empty() and retired.balance == reserve,"retired convoy cannot be billed for training")
	check(not Events.choose(retired,"E18",2,false).is_empty(),"archive the stale proposal")
	print("MERCHANT RARE EVENTS QA failures=", failures)
	quit(failures)


func check_apprentice(game:Game)->void:
	var g:=clone(game,"wait for yard introduction")
	var b=g.merchant_board
	check(state(g).get("apprentice","")=="waiting","apprentice waits for ship designs")
	b.state.partners.pt_1=1
	b.state.chairs["0"]="self"
	b._update_rights(0,"pt_1")
	var who:String=state(g).get("apprentice","")
	if not b.people.has(who):
		check(false,"missing junior candidate")
		return
	var candidate:Dictionary=b.people[who]
	check(candidate.tier in ["见习","初阶"],"existing junior only")
	check(b.state.invitations.has(who) and not b.state.hires.has(who),"no instant hire")
	check(Events.Rare.introduction(b).contains(candidate.name),"candidate named")
	var size:int=b.state.invitations.size()
	Events.Rare.refer(b)
	check(size==b.state.invitations.size(),"only one introduction")
	g=clone(g,"introduced candidate")
	g._advance_bank_calendar(g.merchant_board.away(who))
	g.location="inn"
	g._active_visit={}
	g.seville_tick=18
	var price:=2*int(candidate.wage)
	g.balance=price-1
	check(not g.company_action("hire",who),"normal hiring price applies")
	g.balance=price
	check(g.company_action("hire",who) and g.balance==0,"recruited at tavern")
	check(not g.company_action("hire",who),"cannot recruit twice")
	check(Events.Rare.introduction(g.merchant_board).is_empty(),"hired officer no longer advertised")
	clone(g,"hired candidate")
	print("APPRENTICE ",who," ",candidate.name," fee=",price)
