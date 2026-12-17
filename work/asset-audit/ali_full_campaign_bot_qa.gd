extends SceneTree
## Run with the project's normal main scene and --fixed-fps 60. All gameplay
## actions go through InputEvent and the live viewport. Model reads are for
## navigation, strategy, assertions, and diagnostics.

const OpeningScene := preload("res://opening.tscn")
const OpeningView := preload("res://opening_view.gd")
const Game := preload("res://joao_opening.gd")
const Interior := preload("res://interior_ui/scripts/interior_view.gd")
const Sea := preload("res://lisbon_sea.gd")
const Bridge := preload("res://port_ui_bridge.gd")
const Stage := preload("res://rpg_stage/rpg_stage.gd")
const Market := preload("res://interior_ui/scripts/market_panel.gd")
const Bank := preload("res://iberian_bank_view.gd")
const Provision := preload("res://provision_counter.gd")
const Epilogue := preload("res://epilogue_view.gd")
const APP_DATA := "f:/dsh/tools/godot-appdata-bot-ali"
const LISBON := 0
const VENICE := 13
const BASRA := 76
const ISTANBUL := 2
const STORM_OIL_ID := 42
const LONG_PASSAGE := 180
const WALL_LIMIT_MS := 2400000

var view: OpeningView
var failures := 0
var step := "startup"
var source := "voyage-catalog/opening_view.gd:201"
var finished := false
var started_at := 0
var recent_input: Array[String] = []
var story_scenes := {}
var ports: Array[int] = []
var checks: Array[String] = []
var trades: Array[Dictionary] = []
var bank_interest := 0
var voyage_credit := 0
var storm_oils_used := 0
var guild_jobs_completed := 0
var sea_rations_checked := false
var departure_retries := 0
var sailors_hired := 0
var water_samples := 0
var land_overlaps := 0
var route_finder := Sea.SeaPursuit.new()
var chart_course: Array[Vector2i] = []

const Ali := preload("res://ali_story.gd")
const ATHENS := 16
const ALEXANDRIA := 18
const BRISTOL := 30
const SAKAI := 98
var investments: Array[Dictionary] = []
var builds := 0
var visited_stages: Array[int] = []
var deposited := 0
var withdrawn := 0
var payment := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	started_at = Time.get_ticks_msec()
	if OS.get_environment("APPDATA").replace("\\", "/").trim_suffix("/").to_lower() != APP_DATA:
		_fail("Use the isolated Ali AppData directory before starting Godot.")
		_finish(false)
		return
	if not OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(APP_DATA + "/"):
		_fail("Godot user:// must resolve inside Ali's isolated directory: " + OS.get_user_data_dir())
		_finish(false)
		return
	root.size = Vector2i(960, 540)
	physics_frame.connect(_sample_water)
	process_frame.connect(_watchdog)
	await _mount_title()
	var reached := await _play_campaign()
	_finish(reached)


func _mount_title() -> void:
	view = OpeningScene.instantiate() as OpeningView
	root.add_child(view)
	current_scene = view
	await _frames()


func _play_campaign() -> bool:
	if not await _opening():
		return false
	if not await _buy_export(ATHENS) or not await _travel(ATHENS) or not await _save_reload("Athens with export cargo"):
		return false
	if not await _sell_cargo(true):
		return false
	if not await _trade_leg(ALEXANDRIA) or not await _bank_transfer("repay", -view.game.bank_account) or not await _guild_round_trip():
		return false
	for trip in 12:
		if view.game.balance >= 21000:
			break
		var circuit := [16, 2, 15, 18] if trip == 0 else [21, 18, 16, 18]
		for port in circuit:
			if not await _trade_leg(port):
				return false
	if not await _finance(1950000):
		return false
	if not await _save_reload("Alexandria trading capital"):
		return false
	return await _build_empire() and await _decoy_and_safa() and await _collection() and await _homecoming()


# Buy just enough additional Ottoman support to reach a 75% majority. Bristol
# also needs a month of commercial growth to unlock tin ore sales.
func _invest(port: int, shares := 75) -> bool:
	if not await _voyage_to(port):
		return false
	var game := view.game
	var state := game.economy.port_state(port)
	var delta := shares - int(state.shares[2])
	if delta <= 0:
		return true
	var amount := int(state.commerce) * delta
	_begin("Invest %d at %s" % [amount, game.port_display_name()], "opening_view.gd:604–607, 4515–4543")
	var cash := game.balance
	var fame := game.economy.trade_fame
	var quote := game.economy.quote_investment(port, 2, "commerce", amount, cash)
	if not _expect(quote.ok and game.country_id == 2, "No valid commercial investment quote."):
		return false
	if not await _enter(0) or not await _press(view._market_panel._invest, "commercial investment"):
		return false
	if not _expect(is_instance_valid(view._port_popup), "The market must open its investment form."):
		return false
	var amount_box := view._port_popup.find_child("InvestmentAmount", true, false) as SpinBox
	if not await _set_number(amount_box.get_line_edit() if amount_box != null else null, amount) or not await _press_text(view._port_popup, "投资商业"):
		return false
	var updated := game.economy.port_state(port)
	if not _expect(cash - game.balance == amount and int(updated.shares[2]) == shares and updated.owner == quote.owner
			and game.economy.trade_fame == fame + int(quote.trade_fame_gain), "Investment changed cash, ownership, or fame differently from quote."):
		return false
	investments.append({"port": port, "cost": amount, "shares": shares, "fame": game.economy.trade_fame - fame})
	_mark("Commerce at %d, %d allied ports" % [port, game.economy.allied_port_count(2)])
	return await _leave()


func _allies(route: Array) -> bool:
	for port: int in route:
		if not await _invest(port):
			return false
	return true


func _ocean_flagship() -> bool:
	_begin("Order a xebec in Alexandria for the long passages", "joao_opening.gd:4095–4200, 4404–4438")
	if not await _enter(2):
		return false
	var game := view.game
	var yard := view._shipyard_panel
	var escorts_before := game.fleet_prizes.size()
	if not await _press_named(yard._menu, "Category_build") or not await _press_named(yard._menu, "Vessel_md_ship_11") \
			or not await _press(yard._confirm, "commission a xebec"):
		return false
	if not await _press(yard._confirm, "wait for the xebec to be built") \
			or not await _press(yard._confirm, "collect the completed xebec"):
		return false
	if not _expect(game.fleet_prizes.size() == escorts_before + 1 and game.fleet_prizes.back().type == "md_ship_11",
			"The completed xebec must join the fleet."):
		return false
	var xebec_id := str(game.fleet_prizes.back().id)
	if not await _press_named(yard._menu, "BackToShipyardMenu") or not await _press_named(yard._menu, "Category_sell") \
			or not await _press_named(yard._menu, "Vessel_flagship"):
		return false
	var picker := yard._option
	var successor := -1
	if is_instance_valid(picker):
		for index in picker.item_count:
			if picker.get_item_metadata(index).id == xebec_id:
				successor = index
				break
	if not _expect(successor >= 0, "The completed xebec must be offered as a flagship successor.") \
			or not await _choose_option(picker, successor) or not await _press(yard._confirm, "hand the flagship over to the xebec"):
		return false
	if not _expect(game.fleet_yard_roster()[0].type == "md_ship_11"
			and not game.fleet_prizes.any(func(ship: Dictionary) -> bool: return ship.id == xebec_id),
			"The xebec must take over as flagship."):
		return false
	builds += 1
	_mark("Sold the caravel and promoted the newly built xebec")
	return await _leave() and await _hire_crew(50) and await _fit_figurehead()


func _mosque() -> bool:
	var game := view.game
	if not await _bank_transfer("withdraw", 16000 - game.balance) or not await _enter(10):
		return false
	var before := game.balance
	for visit in 12:
		if game.weather_luck() == 100:
			break
		var cash := game.balance
		var donation := maxi(500, ceili(cash / 4.0))
		var amount := view._interior.find_child("ChurchDonation", true, false) as SpinBox
		if not await _set_number(amount.get_line_edit() if amount != null else null, donation) or not await _press_text(view._interior, "捐款"):
			return false
		if not _expect(game.balance == cash - donation, "Mosque did not receive the indicated donation."):
			return false
	_mark("Mosque donations %d, weather luck %d" % [before - game.balance, game.weather_luck()])
	return _expect(game.weather_luck() == 100, "Donations did not reach full weather luck.") and await _leave()


func _build_empire() -> bool:
	if not await _ocean_flagship():
		return false
	if not await _allies([15, 16, 11, 10, 9, 7, 3, 12, 6, 4, 26, 27, 28, BRISTOL]):
		return false
	# Northern route while the Bristol investment settles.
	if not await _allies([31, 41, 36, 34, 37, 40, 39, 38, 35, 32]) or not await _voyage_to(BRISTOL):
		return false
	if not _expect(view.game.ali.royal_notice and int(view.game.economy.port_state(BRISTOL).commerce) >= 350,
			"Foreign notice and Bristol commercial development are required."):
		return false
	if not await _buy_export(ISTANBUL, 34, 10) or not await _invest(5) or not await _invest(17):
		return false
	if not await _voyage_to(ISTANBUL):
		return false
	if not await _save_reload("Tin ore for the Sultan"):
		return false
	for pair in [[1, "repay_tavern"], [8, "repay_bank"], [3, "repay_pier"], [2, "repay_yard"], [5, "royal_request"], [5, "rank"], [5, "first_sultan"]]:
		if not await _scene(ISTANBUL, pair[0], pair[1]):
			return false
	var game := view.game
	if not _expect(game.ali.debts == 15 and game.ali.noble_rank == 1 and game.ali.pietro_invested and game.merchant_stock(34) == 0
			and game.ali.stage == Ali.RUMORS and game.balance >= 1000000, "Debt, investment, title and wealth gates must all be satisfied."):
		return false
	return await _save_reload("Istanbul after first audience")


func _decoy_and_safa() -> bool:
	if not await _scene(ISTANBUL, 3, "war_rumor") or not await _invest(23):
		return false
	if not await _scene(ISTANBUL, 1, "joao") or not await _scene(ISTANBUL, 3, "decoy_pier"):
		return false
	if not await _invest(24) or not await _scene(ISTANBUL, 1, "letter"):
		return false
	if not await _scene(BASRA, 1, "safa") or not await _scene(ISTANBUL, 1, "safa_home"):
		return false
	if not await _scene(ISTANBUL, 3, "thirty") or not await _scene(ISTANBUL, 8, "transfer"):
		return false
	return await _save_reload("Safa and thirty allies")


func _collection() -> bool:
	# Venice needs two investment windows. Return for the balance after Japan.
	if not await _invest(14) or not await _invest(VENICE, 65) or not await _scene(VENICE, 8, "assignment"):
		return false
	if not await _scene(VENICE, 3, "venice_departure") or not await _scene(LISBON, 7, "duchess") or not await _scene(LISBON, 3, "sakai"):
		return false
	if not await _allies([57, 58, 62, 63, 60, 65, 59, 61, 66, 71, 70, 69, 67, 68, 72]):
		return false
	if not await _allies([81, 85, 92, 82, 83, 90, 86, 96, 95, 94, 97, 99]):
		return false
	if not await _scene(99, 1, "nagasaki_tip") or not await _invest(SAKAI) or not await _scene(SAKAI, 1, "pietro"):
		return false
	if not await _save_reload("Sakai collection") or not await _invest(VENICE) or not await _scene(VENICE, 8, "return_funds"):
		return false
	if not await _scene(VENICE, 3, "fifty") or not await _scene(ISTANBUL, 5, "second_sultan"):
		return false
	if not _expect(view.game.economy.trade_fame >= 40000, "Family chapter requires 40,000 trade fame."):
		return false
	return await _scene(ATHENS, 3, "fame_notice") and await _scene(ATHENS, 1, "family")


func _homecoming() -> bool:
	if not await _scene(BASRA, 1, "basra") or not await _scene(ISTANBUL, 1, "house"):
		return false
	if not await _scene(VENICE, 8, "quote"):
		return false
	var game := view.game
	payment = game.ali.quotation * 10000
	if not _expect(game.ali.stage == Ali.RAISE_FUNDS and game.balance < payment, "The estate must require new funds."):
		return false
	if not await _scene(VENICE, 8, "short_funds") or not await _save_reload("Venice house quotation"):
		return false
	if not await _finance(payment + 5000) or not await _scene(VENICE, 8, "offer_payment"):
		return false
	_mark("Accepted the house offer for %d with %d cash" % [payment, view.game.balance])
	if not _expect(view.game.ali.stage == Ali.HOMECOMING, "Payment must unlock homecoming.") or not await _scene(ISTANBUL, 1, "ending"):
		return false
	_begin("Verify Ali artwork and second epilogue phase", "opening_view.gd:964–989, epilogue_view.gd:41–68")
	var epilogue := view._epilogue as Epilogue
	if not _expect(view.game.ali.is_complete() and view.game.captain_id == "ali" and is_instance_valid(epilogue)
			and epilogue.captain == "ali" and epilogue.is_visible_in_tree() and epilogue.phase == 0
			and epilogue.picture.is_visible_in_tree() and epilogue.picture.texture != null
			and epilogue.picture.texture.resource_path.ends_with("/epilogue_ali.png")
			and epilogue.picture.size.x > 0 and epilogue.picture.size.y > 0, "Ali's live epilogue must show the correct artwork."):
		return false
	if not await _press_text(view, "跳至下一幕") or not _expect(epilogue.phase == 1 and epilogue.caption.visible, "Expected the second epilogue phase."):
		return false
	_mark("Ali epilogue artwork visible, skip advanced to phase 1")
	return _expect(visited_stages == range(Ali.COMPLETE + 1) and checks.size() >= 2 and water_samples > 0 and land_overlaps == 0
		and guild_jobs_completed > 0 and trades.size() > 2 and bank_interest > 0 and sailors_hired > 0, "Incomplete campaign coverage.")


func _voyage_to(destination: int) -> bool:
	var traversed: Array[int] = []
	for stop in 45:
		var port := view.game.current_port_id()
		if port == destination:
			return true
		traversed.append(port)
		var origin := Game.Harbors.berth(port)
		var goal := Game.Harbors.berth(destination)
		var route := route_finder._find_route(Vector2i(origin), Vector2i(goal))
		if not _expect(not route.is_empty(), "The harbor map has no connected water route from %d to %d." % [port, destination]):
			return false
		var next := _supply_stop(origin, destination, route, traversed) if route.size() > LONG_PASSAGE else destination
		if not await _stock_storm_oil():
			return false
		if not await _travel(next, -1 if _world_distance(origin, Game.Harbors.berth(next)) > 260.0 else 30):
			return false
	return _expect(false, "Too many real resupply stops en route to port %d." % destination)


func _trade_leg(port: int) -> bool:
	if not await _buy_export(port) or not await _travel(port):
		return false
	return view.game.cargo_count() == 0 or await _sell_cargo()


func _guild_round_trip() -> bool:
	var game := view.game
	var origin := game.current_port_id()
	_begin("Find a coastal letter commission", "guild_jobs.gd:89–126")
	for day in 50:
		var listings := game._guild_listings(origin)
		for key: String in listings:
			var offer: Dictionary = listings[key]
			if offer.kind != "letter" or int(offer.port) not in [19, 20, 21]:
				continue
			if not await _enter(6) or not await _talk_to_npc("guild_clerk"):
				return false
			if not await _guild_action("guild_job_list_" + key):
				return false
			var destination := int(offer.port)
			if not _expect(game.guild_jobs.job.get("destination") == destination, "Failed to accept the letter.") or not await _leave():
				return false
			if not await _trade_leg(destination) or not await _enter(6) or not await _talk_to_npc("guild_clerk"):
				return false
			if not await _guild_action("guild_job_deliver") or not _expect(game.guild_jobs.job.get("phase") == Game.GuildJobs.CLAIM, "Letter not delivered."):
				return false
			if not await _leave() or not await _trade_leg(origin) or not await _enter(6) or not await _talk_to_npc("guild_clerk"):
				return false
			var cash := game.balance
			var fame := game.economy.trade_fame
			if not await _guild_action("guild_job_claim") or not _expect(game.balance > cash and game.economy.trade_fame > fame,
					"Guild must pay the timely delivery and grant trade fame."):
				return false
			guild_jobs_completed += 1
			_mark("Delivered guild letter to %d, claimed %d gold" % [destination, game.balance - cash])
			return await _leave()
		if not await _sleep(8):
			return false
	return _expect(false, "No coastal letter listing within 50 days.")


# Put working capital on deposit while the yard fulfills real ship orders.
# Every order is paid, collected and resold through the ordinary yard menu.
func _ship_orders(count: int) -> bool:
	if not await _enter(2):
		return false
	var game := view.game
	var yard := view._shipyard_panel
	var before := game.bank_account
	var day := game._bank_elapsed_days
	for order in count:
		if order > 0 and not await _press_named(yard._menu, "BackToShipyardMenu"):
			return false
		var cash := game.balance
		if not await _press_named(yard._menu, "Category_build") or not await _press_named(yard._menu, "Vessel_light_galley"):
			return false
		if not await _press(yard._confirm, "commission light galley") or not await _press(yard._confirm, "wait for construction") or not await _press(yard._confirm, "collect ship"):
			return false
		if not _expect(game.fleet_prizes.size() == 1 and game.fleet_prizes[0].type == "light_galley", "Yard did not deliver the galley."):
			return false
		var ship := str(game.fleet_prizes[0].id)
		if not await _press_named(yard._menu, "BackToShipyardMenu") or not await _press_named(yard._menu, "Category_sell") \
				or not await _press_named(yard._menu, "Vessel_" + ship) or not await _press(yard._confirm, "sell galley"):
			return false
		if not _expect(game.fleet_prizes.is_empty() and game.balance == cash - 420, "Expected full yard cost and quoted resale."):
			return false
		builds += 1
	_mark("%d orders over %d days, interest %d, ship costs net %d" % [count, game._bank_elapsed_days - day, game.bank_account - before, count * 420])
	return await _leave()


func _finance(target: int) -> bool:
	var game := view.game
	_begin("Finance the trading house with the local bank and yard", "joao_opening.gd:2475–2514, 4188–4200")
	for cycle in 170:
		var total := game.balance + game.bank_account
		if total >= target:
			return game.bank_account == 0 or await _bank_transfer("withdraw", game.bank_account)
		var batch := mini(6, maxi(1, floori((total - 15700) / 3000.0)))
		var reserve := 1300 + (batch - 1) * 420
		var principal := mini(total - reserve, floori(999000.0 / pow(1.03, ceili(batch * 34.0 / 30.0))))
		if not _expect(principal > 12000, "Insufficient working capital to cover shipyard expenses."):
			return false
		if principal > game.bank_account and not await _bank_transfer("deposit", principal - game.bank_account):
			return false
		if principal < game.bank_account and not await _bank_transfer("withdraw", game.bank_account - principal):
			return false
		if not await _ship_orders(batch):
			return false
		if game.current_port_id() == ALEXANDRIA and game.bank_account > 120000 and game.balance < 16000 and game.weather_luck() < 100:
			if not await _mosque():
				return false
	return _expect(false, "The bank and yard did not reach the financing target.")


func _opening() -> bool:
	_begin("New Game from Title", "opening_view.gd:660")
	if not _expect(view.page == "title" and view.game == null, "The fresh view must start at Title."):
		return false
	if not await _press_text(view, "新游戏"):
		return false
	var card := view.find_child("ali", true, false)
	if not await _press(_find_button(card), "Ali Vezas captain card"):
		return false
	_begin("Confirm Ali's name", "opening_view.gd:771–855")
	var dialog := view.find_child("CaptainConfirmDialog", true, false)
	var entry := dialog.find_child("CaptainNameInput", true, false) as LineEdit if dialog != null else null
	if not _expect(entry != null and entry.editable and entry.text == "阿里·维赞" and view.page == "select",
			"The Ali card must open the live name confirmation with his editable default name."):
		return false
	if not await _press_named(dialog, "ConfirmCaptain"):
		return false
	var overwrite := view.find_child("ReplaceSaveDialog", true, false)
	if is_instance_valid(overwrite) and not await _press_named(overwrite, "ConfirmReplaceSave"):
		return false
	if not _expect(view.page == "play" and view.game != null and view.game.captain_id == "ali"
			and view.game.captain_name == "阿里·维赞" and view.game.current_port_id() == ISTANBUL,
			"Ali must start in Istanbul."):
		return false
	_visit_port(ISTANBUL)
	var opening := "ali_istanbul_opening_street"
	for beat in 80:
		if view._completed_replays.has(opening):
			break
		if view.port_ui.is_cutscene_motion_busy():
			_key(KEY_ENTER)
			await _frames()
		elif _usable(view._town_next):
			if not await _press(view._town_next, "Istanbul street dialogue"):
				return false
		else:
			await _frames()
	if not _expect(view._completed_replays.has(opening), "Istanbul street replay did not finish."):
		return false
	_mark("New Game → Ali → confirmed name → Istanbul street → 2×")
	if not _expect(view.game.ali.scene=="before_yard_tavern","Opening must reach the tavern automatically.") or not await _drain_story():
		return false
	if Game._room_slot(view.game.location,view.game.seville_slot)>=0 and not await _leave():
		return false
	if not await _speed_up():return false
	for visit in [[2, "repairs"], [4, "lodging"], [1, "tavern"], [3, "office"], [8, "bank"], [2, "ship"]]:
		if not await _scene(ISTANBUL, visit[0], visit[1]):
			return false
	if not _expect(view.game._ship and view.game.ali.funding == 7 and view.game.balance == 4000 and "猫" in view.game.inventory,
			"Subscriptions must fund the caravel, with a cat from declining the inn gift."):
		return false
	return await _hire_crew(14) and await _bank_transfer("borrow", 1000) and await _save_reload("Istanbul before first sail")


func _scene(port: int, slot: int, expected: String) -> bool:
	if not await _voyage_to(port):
		return false
	_begin("Story %s in %d/%d" % [expected, port, slot], "ali_story.gd:35–103")
	if not await _enter(slot):
		return false
	if not _expect(view.game.ali.scene == expected, "Expected %s, entered %s." % [expected, view.game.ali.scene]) or not await _drain_story():
		return false
	if view.game.ali.is_complete():
		return true
	if Game._room_slot(view.game.location, view.game.seville_slot) >= 0:
		return await _leave()
	return true


func _bank_transfer(operation: String, amount: int) -> bool:
	_begin("Bank %s %d" % [operation, amount], "joao_opening.gd:2412–2447")
	if not await _enter(8) or not await _drain_story():
		return false
	var game := view.game
	var bank := view._interior.find_child("BankCounter", true, false) as Bank
	var quote := game.bank_quote(operation, amount)
	if not _expect(bank != null and not quote.is_empty(), "Bank transaction unavailable %s %d" % [operation, amount]):
		return false
	if operation != "deposit" and not await _press_text(view._interior, Bank.OPERATIONS[operation]):
		return false
	if not await _set_number(bank.quantity.get_line_edit(), amount) or not await _press(bank.submit, operation):
		return false
	if not _expect(game.bank_account == int(quote.account) and game.balance == int(quote.cash), "Bank settlement differs from quote."):
		return false
	if operation == "borrow":
		voyage_credit += amount
	if operation == "deposit":
		deposited += amount
	if operation == "withdraw":
		withdrawn += amount
	if game.bank_account >= 0:
		bank_interest = withdrawn + game.bank_account - deposited
	_mark("Bank %s %d → account %d" % [operation, amount, game.bank_account])
	return await _leave()


func _buy_export(destination: int, fixed_id := -1, fixed_units := 0) -> bool:
	_begin("Trade for port %d" % destination, "joao_opening.gd:2801–2810, 2904–2975")
	if not await _enter(0):
		return false
	var game := view.game
	var state := game.economy.port_state(destination)
	var best_net := 0
	var count := 0
	var good := -1
	for row: Dictionary in game.market_buy_rows():
		var id := int(row.id)
		var sell := game.market_rates.price(destination, id, false, int(state.commerce), false)
		var reserve := maxi(0, 22 - game.ship_supply_space(0))
		@warning_ignore("integer_division")
		var units := mini(game.hold_free() - reserve, mini(int(row.limit), (game.balance - 500) / int(row.price)))
		var net := (sell - int(row.price)) * units
		if fixed_id == id:
			count = fixed_units
			good = id
			break
		if fixed_id < 0 and units > 0 and net > best_net:
			count = units
			good = id
			best_net = net
	if good < 0:
		return _expect(fixed_id < 0, "Required commodity unavailable.") and await _leave()
	if not await _market_select(good, Market.Page.BUY) or not await _trade(good, true, count):
		return false
	return await _leave()


func _speed_up() -> bool:
	if view.fast_speed:
		return true
	return await _press_named(view, "SpeedToggleButton") \
		and _expect(view.fast_speed, "The live speed toggle must enable 2×.")


func _talk_to_npc(id: String) -> bool:
	var stage := view._live_stage
	if not _expect(is_instance_valid(stage) and stage._actors.has(id), "The facility is missing NPC " + id):
		return false
	var sprite: Sprite2D = stage._actors[id].sprite
	var point := sprite.get_global_transform_with_canvas() * (sprite.offset + sprite.texture.get_size() * 0.5)
	_trace("Walk to interior NPC " + id)
	_mouse(point)
	return _expect(await _until(func() -> bool: return view._facility_npc_id == id, 360),
		"The interior walk did not reach " + id)


func _guild_action(id: String) -> bool:
	if not await _press_named(view._interior, "GuildJobsTile") or not await _press_action(id, view._port_popup):
		return false
	if id.begins_with("guild_job_list_") or id == "guild_job_start":
		return await _press_named(view._port_popup, "GuildJobAccept")
	return true


func _stock_storm_oil() -> bool:
	var game := view.game
	var oil := Game.Outfitter.item(STORM_OIL_ID)
	var price := int(oil.price)
	if oil.name in game.inventory or game.balance < price + 850 or not game.facility_steps().has(9) \
			or STORM_OIL_ID not in Game.Outfitter.stock(game.current_port_id(), 16):
		return true
	_begin("Buy storm oil for the Atlantic voyage", "opening_view.gd:1586–1607; outfitter.gd:62–87")
	if not await _enter(9):
		return false
	if not await _buy_outfitter_item(STORM_OIL_ID):
		return false
	_mark("Bought one bottle of storm oil at the outfitter")
	return await _leave()


func _fit_figurehead() -> bool:
	var game := view.game
	if not game.facility_steps().has(2):
		return true
	var current := int(game.fleet_yard_roster()[0].figure)
	for figure in range(Game.FleetYard.FIGUREHEADS.size() - 1, current, -1):
		if game.balance < Game.FleetYard.figurehead_price(figure) + 5000:
			continue
		if not await _select_flagship_refit("figure"):
			return false
		var yard := view._shipyard_panel
		if not await _choose_option(yard._option, figure) or not await _press(yard._confirm, "fit the selected figurehead"):
			return false
		if not _expect(int(game.fleet_yard_roster()[0].figure) == figure, "The figurehead must be fitted to the flagship."):
			return false
		_mark("Fitted the %s figurehead for storm protection" % Game.FleetYard.FIGUREHEADS[figure])
		return await _leave()
	return true


func _select_flagship_refit(service: String) -> bool:
	if not await _enter(2):
		return false
	var yard := view._shipyard_panel
	if not await _press_named(yard._menu, "Category_remodel") or not await _press_named(yard._menu, "Refit_" + service):
		return false
	return await _choose_option(yard._menu.find_child("RemodelVessel", true, false) as OptionButton, 0)


func _buy_outfitter_item(id: int) -> bool:
	var game := view.game
	var item := Game.Outfitter.item(id)
	var cash := game.balance
	if not await _press_named(view._interior, "ShopBuyTile") or not await _press_named(view._port_popup, "ShopItem_outfit_buy_%d" % id):
		return false
	var confirm := _visible_dialog()
	if not _expect(confirm != null and confirm.ok_button_text == "确认买入", "The outfitter must confirm the price of " + str(item.name)):
		return false
	_key(KEY_ENTER)
	await _frames()
	return _expect(game.balance == cash - int(item.price) and item.name in game.inventory,
		"The outfitter must charge the quoted price and hand over " + str(item.name))


func _supply_stop(origin: Vector2, goal_port: int, route: Array[Vector2i], traversed: Array[int]) -> int:
	var options: Array[Dictionary] = []
	for site: Dictionary in Sea.PORTS.data:
		var port := int(site.id)
		if port == goal_port or port in traversed or Game.TOWN_IDS.find_key(port) == null or view.game.discoveries.site_locked(site):
			continue
		var berth := Game.Harbors.berth(port)
		var distance := _world_distance(origin, berth)
		if distance < 12.0 or distance > 380.0:
			continue
		var best := INF
		for offset in range(24, mini(route.size(), 480), 8):
			best = minf(best, _world_distance(berth, Vector2(route[-offset])) + absf(180.0 - offset) * 0.35)
		options.append({"port": port, "berth": berth, "score": best})
	options.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score < b.score)
	for option: Dictionary in options:
		var berth := Vector2i(option.berth)
		var leg := route_finder._find_route(Vector2i(origin.floor()), berth).size()
		if leg < 12 or leg >= route.size() or leg > 480:
			continue
		var remaining := route_finder._find_route(berth, route[0]).size()
		if remaining > 0 and remaining < route.size() - 12 and leg + remaining <= route.size() + 100:
			return int(option.port)
	return goal_port


func _hire_crew(required: int, reserve := 0, vessel := 0) -> bool:
	var game := view.game
	var before := game.sailors if vessel == 0 else int(game.fleet_prizes[vessel - 1].staff)
	if before >= required or game.balance <= reserve or not game.facility_steps().has(1):
		return true
	if game.at_supply_pier() and not await _leave():
		return false
	_begin("Hire a fresh watch at the tavern", "opening_view.gd:3241–3274; joao_opening.gd:3099–3121")
	if not await _enter(1) or not await _drain_story():
		return false
	# A story scene can return Ali to the street before the tavern services open.
	if Game._room_slot(game.location, game.seville_slot) != 1 and not await _enter(1):
		return false
	if not await _press_action("hire_sailors"):
		return false
	var price := game.hire_price()
	@warning_ignore("integer_division")
	var affordable := maxi(0, game.balance - reserve) / maxi(price, 1)
	var count := mini(required - before, mini(affordable, game.hire_limit(vessel)))
	if count == 0:
		return await _press_action("tavern_services") and await _leave()
	if vessel > 0:
		var picker := view._interior.find_child("SailorDestination", true, false) as OptionButton
		if not _expect(picker != null, "The tavern must offer a recruitment vessel picker.") or not await _choose_option(picker, vessel):
			return false
	var counter := view._interior.find_child("SailorQuantity", true, false) as SpinBox
	var cash := game.balance
	if not await _set_number(counter.get_line_edit() if counter != null else null, count) \
			or not await _press_named(view._interior, "RecruitSailors"):
		return false
	var after := game.sailors if vessel == 0 else int(game.fleet_prizes[vessel - 1].staff)
	if not _expect(after == before + count and game.balance == cash - count * price,
			"The tavern must hire the requested sailors and settle their wages."):
		return false
	sailors_hired += count
	var ship_name := str(game.fleet_yard_roster()[vessel].name)
	_mark("Hired %d sailors at %s, restoring the crew of %s from %d to %d" % [count, game.port_display_name(), ship_name, before, after])
	return await _press_action("tavern_services") and await _leave()


func _repair_if_needed() -> bool:
	var game := view.game
	if not game.facility_steps().has(2) or int(game._yard_services().fleet_yard_repair) == 0:
		return true
	_begin("Repair voyage wear at a real shipyard", "opening_view.gd:1431–1440; joao_opening.gd:4163–4169, 4207–4214")
	if not await _enter(2) or not await _drain_story():
		return false
	if not is_instance_valid(view._shipyard_panel):
		return true
	var yard := view._shipyard_panel
	var repair := yard._menu.find_child("Category_repair", true, false) as Button
	if _usable(repair):
		if not await _press(repair, "repair menu") or not await _press_named(yard._menu, "Vessel_flagship") \
				or not await _press(yard._confirm, "pay for repair"):
			return false
		var repaired := view.game.fleet_yard_roster()[0]
		if not _expect(repaired.hull == repaired.hull_max, "Shipyard repair must restore the hull."):
			return false
		_mark("Shipyard restored hull and repaired voyage wear")
	return await _leave()


func _set_rations(percent: int) -> bool:
	_begin("Set longer-voyage rations through Sea Commands", "opening_view.gd:3230–3297; interior_ui/scripts/sea_commands_panel.gd:335–371")
	if not await _command("CommandSeaTile"):
		return false
	var commands := view._sea_commands_panel
	if not await _press_named(commands, "Command_rations"):
		return false
	var preset := commands.find_child("Ration%d" % percent, true, false) as Button
	if _usable(preset):
		if not await _press(preset, "ration preset"):
			return false
	else:
		for name in ["RationWater", "RationFood"]:
			var slider := commands.find_child(name, true, false) as HSlider
			if not _expect(slider != null and await _scroll_to(slider), "Missing accessible " + name + " slider."):
				return false
			_mouse(_point(slider))
			for change in 100:
				if int(slider.value) == percent:
					break
				_key(KEY_LEFT if slider.value > percent else KEY_RIGHT)
			if not _expect(int(slider.value) == percent, "The real slider must accept the ration percentage."):
				return false
	if not await _press_named(commands, "ApplyRations"):
		return false
	if not _expect(float(view.game.sea_ration_percent.food) == percent and float(view.game.sea_ration_percent.water) == percent,
			"Both rations must match the selected live preset."):
		return false
	sea_rations_checked = true
	_mark("Sea Commands applied %d%% water and food rations" % percent)
	return await _press_named(commands, "Command_close")


func _choose_option(picker: OptionButton, index: int) -> bool:
	if picker.selected == index:
		return true
	if not await _press(picker, "open option list"):
		return false
	var popup := picker.get_popup()
	if not _expect(popup.visible, "The option list did not open."):
		return false
	var id := picker.get_instance_id()
	var count := picker.item_count
	for step_index in count + 1:
		if popup.get_focused_item() == index:
			break
		_key(KEY_DOWN)
	if popup.get_focused_item() == index:
		_key(KEY_ENTER)
	else:
		var point := Vector2(popup.position) + Vector2(popup.size.x * 0.5, popup.size.y * (index + 0.5) / count)
		_trace("Click option row %d in popup at %s" % [index, point])
		_mouse(point)
	await _frames()
	return _expect(not is_instance_id_valid(id) or picker.selected == index, "The option list did not select row %d." % index)


func _market_select(good: int, page: int) -> bool:
	var market := view._market_panel
	if not await _press(market._tabs[page], "market trade tab"):
		return false
	if not await _press(market._row_buttons.get(good), "trade row %d" % good):
		return false
	if page == Market.Page.BUY:
		if not _expect(not market._quantity_row.visible or market._buy_ship == "flagship", "The quantity must wait for an explicit target ship."):
			return false
		return await _press_named(market._ship_choices, "MarketShip_0") \
			and _expect(market._buy_ship == "flagship" and market._quantity_row.visible, "Select the flagship as the cargo destination before entering quantity.")
	return true


func _trade(good: int, buying: bool, quantity: int) -> bool:
	var game := view.game
	var before := game.merchant_stock(good)
	var cash := game.balance
	var quote := game.trade_quote(good, buying, quantity, 0 if buying else Game.ALL_SHIPS)
	if not await _set_number(view._market_panel._quantity, quantity):
		return false
	if not await _press(view._market_panel._confirm, "confirm market trade"):
		return false
	if not _expect(int(quote.units) == quantity and game.merchant_stock(good) == before + (quantity if buying else -quantity)
			and game.balance == int(quote.cash_after), "Market trade must match the live cargo and gold quote."):
		return false
	trades.append({"port": game.current_port_id(), "side": "buy" if buying else "sell", "good": good,
		"units": quantity, "gold_delta": game.balance - cash})
	_mark("Settled market %s of %d × %s" % ["purchase" if buying else "sale", quantity, game.MARKET_DATA.data.names[good]])
	return true


func _sell_cargo(single_first := false) -> bool:
	_begin("Sell foreign cargo through the ledger and One-Click Sell All", "opening_view.gd:555–563, 3469–3472; joao_opening.gd:2757–2788")
	if not await _enter(0):
		return false
	var game := view.game
	if single_first:
		var rows := game.market_sell_rows()
		if not _expect(not rows.is_empty(), "The destination market must bid for the imported cargo."):
			return false
		var good := int(rows[0].id)
		if not await _market_select(good, Market.Page.SELL) or not await _trade(good, false, 1):
			return false
	var quote := game.sell_all_cargo_preview()
	var cash := game.balance
	var count := game.cargo_count()
	if not await _press(view._market_panel._sell_all, "one-click Sell All"):
		return false
	if not _expect(int(quote.total_boxes) > 0 and game.cargo_count() == count - int(quote.total_boxes)
			and game.balance == cash + int(quote.total_gold), "Sell All must settle all quoted boxes and gold in one action."):
		return false
	trades.append({"port": game.current_port_id(), "side": "sell_all", "units": quote.total_boxes,
		"gold_delta": game.balance - cash, "items": quote.items})
	_mark("One-click sold %d boxes for %d gold" % [quote.total_boxes, quote.total_gold])
	return await _leave()


func _supply_counter() -> Provision:
	return view._interior.find_child("SupplyCounter", true, false) as Provision


func _depart(days := 15) -> bool:
	var game := view.game
	var flagship := game.fleet_yard_roster()[0]
	if game.sailors < 12 and not await _hire_crew(14, 450):
		return false
	var wear := maxi(game.sailing_weather.rudder_wear, game.sailing_weather.propulsion_wear)
	if (int(flagship.hull_max) - int(flagship.hull) >= 4 or wear >= 4) and not await _repair_if_needed():
		return false
	_begin("Provision at the Port Office and confirm departure", "opening_view.gd:1367–1384; provision_counter.gd:35–219; joao_opening.gd:1824–1835")
	if not await _enter(3) or not await _drain_story():
		return false
	var counter := _supply_counter()
	if not _expect(counter != null, "The Port Office must mount the provision counter."):
		return false
	var preset: Button = counter._presets[days]
	if _usable(preset):
		var water := view.game.ship_supply(0, "water")
		var food := view.game.ship_supply(0, "food")
		if not await _press(preset, "balanced water and food preset"):
			return false
		if not _expect(view.game.ship_supply(0, "water") + view.game.ship_supply(0, "food") > water + food,
				"The provision preset must buy and load stores."):
			return false
	if not await _press_action("sail"):
		return false
	if not await _press_action("confirm_sail"):
		return false
	if not _expect(view.game.is_at_sea(), "Confirmed departure must launch the fleet."):
		return false
	if not await _sea_dialogues():
		return false
	if not sea_rations_checked and not await _set_rations(50):
		return false
	if game.balance > 100000 and float(game.sea_ration_percent.food) != 10 and not await _set_rations(10):
		return false
	_mark("Departed with %s water and %s food" % [game.stock_text("water"), game.stock_text("food")])
	return true


func _has_action(id: String) -> bool:
	return view.game.actions().any(func(action: Dictionary) -> bool: return action.id == id)


func _travel(destination: int, days := 15) -> bool:
	for attempt in 6:
		if not view.game.is_at_sea():
			if view.game.current_port_id() == destination:
				return true
			if not await _depart(days):
				return false
		if await _sail_to_port(destination):
			return true
		if not view.game.voyage_lost or not await _recover_departure():
			return false
		if not await _leave() or not await _sleep(4 + attempt * 3):
			return false
	return _expect(false, "The fleet could not reach port %d after six departures." % destination)


func _world_distance(from: Vector2, to: Vector2) -> float:
	return Vector2(wrapf(to.x - from.x, -1080.0, 1080.0), to.y - from.y).length()


func _sail_to_port(port_id: int) -> bool:
	var berth := Game.Harbors.berth(port_id)
	var marker: Dictionary = Sea.PORTS.data[port_id]
	_begin("Sail to %s (%d) by chart" % [marker.name, port_id], "lisbon_sea.gd:595–626, 867–948; opening_view.gd:3496–3512")
	if not _expect(view.game.is_at_sea() and is_instance_valid(view.sea), "A sailing viewport must be mounted."):
		return false
	for leg in 220:
		if not await _sea_dialogues():
			return false
		if not view.game.is_at_sea():
			if not _expect(view.game.current_port_id() == port_id, "The helm landed at a different port."):
				return false
			_visit_port(port_id)
			_mark("Docked at " + str(marker.name))
			return true
		var sea := view.sea
		if sea._nearby_port() == port_id:
			_trace("Press Enter to dock at port %d" % port_id)
			_key(KEY_ENTER)
			await _frames()
			continue
		var chart := sea._map_rect()
		var point := sea._project(Vector2(marker.x, marker.y), chart)
		var clickable := chart.grow(-4.0).has_point(point) and sea._chart_port_at(point, _chart_world(sea, point),
			chart, chart.size / sea._visible_chart().size) == port_id
		if clickable and not _chart_button_covers(point):
			_trace("Click %s harbor marker at %s" % [marker.name, point])
			_mouse(sea.get_global_transform_with_canvas() * point)
			if not await _sailing_leg():
				return false
			if not view.game.is_at_sea():
				continue
			if view.sea._hint.text.contains("没有通往"):
				_fail("The live route planner rejected the clicked harbor berth.")
		var waypoint := _course_waypoint(berth)
		if waypoint.is_finite():
			if not await _click_water_waypoint(waypoint):
				return false
		elif not await _helm_through_channel(berth):
			return false
	return _expect(false, "The plotted coastal route did not reach the harbor in 220 legs.")


func _course_waypoint(goal: Vector2) -> Vector2:
	var sea := view.sea
	var start := sea.ship_position()
	var goal_cell := Vector2i(goal.floor())
	var next := _chart_course_next(Vector2i(start.floor()), goal_cell)
	if next < 0 and Vector2i(start.floor()) != goal_cell:
		return Vector2.INF
	var chart := sea._map_rect()
	var points := [goal]
	for index in range(maxi(0, next - 25), next + 1):
		var point := Vector2(chart_course[index])
		points.append(point)
		points.append(point + Vector2(0.2, 0.2))
	var anchor := start.floor()
	points.append_array([anchor, Vector2(anchor.x, start.y), Vector2(start.x, anchor.y)])
	for candidate: Vector2 in points:
		if start.distance_squared_to(candidate) < 0.000002:
			continue
		var at := sea._project_chart_position(candidate, chart, sea._visible_chart())
		if not chart.grow(-14.0).has_point(at) or _chart_button_covers(at):
			continue
		var world := _chart_world(sea, at)
		if sea._chart_port_at(at, world, chart, chart.size / sea._visible_chart().size) >= 0:
			continue
		if sea._clear_water_segment(start, start + sea._longitude_delta(start, world)):
			return candidate
	return Vector2.INF


func _chart_course_next(start: Vector2i, goal: Vector2i) -> int:
	if start == goal:
		return -1
	if not chart_course.is_empty() and chart_course.front() == goal:
		var index := chart_course.find(start)
		if index > 0:
			return index - 1
	chart_course = route_finder._find_route(start, goal)
	return chart_course.size() - 1


func _chart_world(sea: Sea, point: Vector2) -> Vector2:
	var transform := sea.get_global_transform_with_canvas()
	var local := transform.affine_inverse() * (transform * point)
	var bounds := sea._map_rect()
	var visible := sea._visible_chart()
	var world := visible.position + (local - bounds.position) * visible.size / bounds.size
	world.x = fposmod(world.x, Sea.CHART.size.x)
	return world


func _helm_through_channel(goal: Vector2) -> bool:
	var sea := view.sea
	var start := sea.ship_position()
	var index := _chart_course_next(Vector2i(start.floor()), Vector2i(goal.floor()))
	if not _expect(index >= 0, "No water route exists from %s to %s." % [start, goal]):
		return false
	var next := Vector2(chart_course[index])
	var offset := sea._longitude_delta(start, next)
	var choices := [[KEY_D if offset.x > 0 else KEY_A, Vector2(signf(offset.x), 0.0)],
		[KEY_S if offset.y > 0 else KEY_W, Vector2(0.0, signf(offset.y))]]
	var key := KEY_NONE
	var best := INF
	for choice: Array in choices:
		var direction: Vector2 = choice[1]
		var near := sea._terrain.water_step(start, start + direction * 0.13)
		if near.is_finite() and near.distance_to(start) > 0.002 and _world_distance(near, next) < best:
			best = _world_distance(near, next)
			key = choice[0]
	if key == KEY_NONE:
		key = KEY_D if offset.x > 0 else KEY_A
		if absf(offset.y) >= absf(offset.x):
			key = KEY_S if offset.y > 0 else KEY_W
	_trace("Steer through channel from %s toward %s" % [start, next])
	_key_event(key, true)
	var moved := await _until(func() -> bool:
		if not is_instance_valid(view.sea) or view.sea.dialogue_paused:
			return true
		var position := view.sea.ship_position()
		return Vector2i(position.floor()) == Vector2i(next), 100)
	_key_event(key, false)
	if is_instance_valid(view._port_popup) and view._port_popup.name == &"PortDockConfirm":
		return await _press_named(view._port_popup, "CancelPortDock")
	return _expect(moved or view.sea.ship_position().distance_to(start) > 0.005,
		"The real helm could not leave the channel at %s toward %s." % [start, next])


func _chart_button_covers(local_point: Vector2) -> bool:
	var point := view.sea.get_global_transform_with_canvas() * local_point
	for button in [view._sea_watch_button, view._sea_chart_button, view._sea_shore_button,
			view.sea._dock_button, view.sea._fleet_button, view.sea._village_button,
			view._speed_button, view._command_menu_button]:
		if is_instance_valid(button) and button.is_visible_in_tree() and button.get_global_rect().has_point(point):
			return true
	return false


func _click_water_waypoint(world: Vector2) -> bool:
	var sea := view.sea
	var local := sea._project_chart_position(world, sea._map_rect(), sea._visible_chart())
	_trace("Click water waypoint %s" % world)
	_mouse(sea.get_global_transform_with_canvas() * local)
	if not _expect(sea._sailing_to_point, "The visible water click did not start a chart route."):
		return false
	return await _sailing_leg()


func _sailing_leg() -> bool:
	var last := view.sea.ship_position()
	var stationary := 0
	for frame in 6200:
		if view.game.voyage_lost:
			return false
		if not view.game.is_at_sea():
			return true
		if not await _sea_dialogues():
			return false
		if not view.sea._sailing_to_point or view.sea.dialogue_paused:
			return true
		if frame % 30 == 0:
			var position := view.sea.ship_position()
			var weather := view.game.sailing_weather
			var can_make_way := weather.strength > 0 and weather.calm == 0 and not weather.storm
			stationary = stationary + 1 if can_make_way and position.is_equal_approx(last) else 0
			last = position
			if stationary >= 8:
				return _expect(false, "A chart route remained active without movement for four seconds at %s." % position)
		await process_frame
	return _expect(false, "The active chart leg timed out.")


func _sea_dialogues() -> bool:
	if is_instance_valid(view._sea_dialogue) or not view.game.ali.scene.is_empty():
		if not await _drain_story():
			return false
	if view.game.is_at_sea() and not view.game.voyage_lost and not view.sea.dialogue_paused \
			and view.game.sailing_weather.storm and Game.Outfitter.STORM_OIL in view.game.inventory:
		return await _use_storm_oil()
	return true


func _use_storm_oil() -> bool:
	var game := view.game
	var before := game.inventory.count(Game.Outfitter.STORM_OIL)
	if not await _command("CommandSeaTile"):
		return false
	var commands := view._sea_commands_panel
	if not await _press_named(commands, "Command_items") or not await _press_named(commands, "UseItem_%d" % STORM_OIL_ID):
		return false
	if not _expect(game.inventory.count(Game.Outfitter.STORM_OIL) == before - 1 \
			and not game.sailing_weather.storm and game.sailing_weather.oil_days > 0,
			"Using the storm oil through Sea Commands must consume a bottle and end the storm."):
		return false
	storm_oils_used += 1
	_mark("Sea Commands used storm oil and calmed the storm")
	return await _press_named(commands, "Command_close")


func _frames(count := 4) -> void:
	for frame in count:
		await process_frame


func _until(condition: Callable, limit: int) -> bool:
	for frame in limit:
		if condition.call():
			return true
		await process_frame
	return bool(condition.call())


func _mouse(point: Vector2, button := MOUSE_BUTTON_LEFT, viewport: Viewport = root) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = point
		event.global_position = point
		event.pressed = pressed
		viewport.push_input(event, true)


func _key_event(key: Key, pressed: bool, viewport: Viewport = root, unicode := 0, ctrl := false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.unicode = unicode
	event.ctrl_pressed = ctrl
	event.pressed = pressed
	viewport.push_input(event, true)


func _key(key: Key, viewport: Viewport = root, unicode := 0, ctrl := false) -> void:
	_key_event(key, true, viewport, unicode, ctrl)
	_key_event(key, false, viewport, unicode, ctrl)


func _usable(button: BaseButton) -> bool:
	return is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled


func _find_button(scope: Node, label := "", partial := false) -> Button:
	if not is_instance_valid(scope):
		return null
	for button: Button in scope.find_children("*", "Button", true, false):
		if _usable(button) and (label.is_empty() or button.text == label or (partial and button.text.contains(label))):
			return button
	return null


func _point(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)


func _scroll_to(control: Control) -> bool:
	var ancestors: Array[ScrollContainer] = []
	var parent := control.get_parent()
	while parent is Control:
		if parent is ScrollContainer:
			ancestors.push_front(parent)
		parent = parent.get_parent()
	for scroll in ancestors:
		for attempt in 20:
			var bounds := scroll.get_global_rect()
			var target := _point(control)
			if bounds.has_point(target):
				break
			_mouse(_point(scroll), MOUSE_BUTTON_WHEEL_UP if target.y < bounds.position.y else MOUSE_BUTTON_WHEEL_DOWN)
			await _frames(2)
		if not scroll.get_global_rect().has_point(_point(control)):
			return false
	return control.get_viewport().get_visible_rect().has_point(_point(control))


func _press(button: BaseButton, description: String, settle_frames := 4) -> bool:
	if is_instance_valid(view._shipyard_panel) and settle_frames > 2:
		settle_frames = 2
	if not _expect(_usable(button), "Missing or disabled UI control: " + description):
		return false
	if not _expect(await _scroll_to(button), "UI control cannot be reached by scrolling: " + description):
		return false
	_trace("Click %s [%s] at %s" % [description, button.name, _point(button)])
	_mouse(_point(button), MOUSE_BUTTON_LEFT, button.get_viewport())
	if settle_frames > 0:
		await _frames(settle_frames)
	return true


func _press_text(scope: Node, label: String, partial := false) -> bool:
	return await _press(_find_button(scope, label, partial), label)


func _press_named(scope: Node, node_name: String) -> bool:
	var button := scope.find_child(node_name, true, false) as BaseButton if is_instance_valid(scope) else null
	return await _press(button, node_name)


func _press_action(id: String, scope: Node = null) -> bool:
	for action: Dictionary in view.game.actions():
		if action.id == id:
			return await _press_text(view if scope == null else scope, str(action.label), id.begins_with("outfit_buy_"))
	return _expect(false, "The live model does not advertise action " + id)


func _visible_dialog() -> AcceptDialog:
	for child in view.get_children():
		if child is AcceptDialog and child.visible:
			return child
	return null


func _drain_story() -> bool:
	for turn in 300:
		var ali := view.game.ali
		if ali.stage not in visited_stages:
			visited_stages.append(ali.stage)
		if not ali.scene.is_empty() and not story_scenes.has(ali.scene):
			story_scenes[ali.scene] = true
			_mark("Story %d / %s" % [ali.stage, ali.scene])
		var interior := view._interior
		if not is_instance_valid(interior) or interior.view_mode != Interior.Mode.STORY:
			return true
		var stage := view._live_stage
		if is_instance_valid(stage) and interior.is_ancestor_of(stage) and stage.is_motion_busy():
			_mouse(_point(stage))
			await _frames()
			continue
		var button := interior._story_page_next
		if not _usable(button):
			var choices := interior.story_actions()
			var decision := "ali_no" if ali.scene == "lodging" else "ali_yes"
			for action: Dictionary in ali.actions():
				if action.id == decision:
					button = _find_button(choices, action.label)
			if not _usable(button):
				button = _find_button(choices)
		if not _usable(button):
			return _expect(false, "Story is mounted without a playable action.")
		if not await _press(button, button.text):
			return false
	return _expect(false, "Story failed to reach an interactive scene in 300 turns.")


func _enter(slot: int) -> bool:
	if Game._room_slot(view.game.location, view.game.seville_slot) == slot:
		return await _wait_for_facility_entry()
	if view.game.location == "pier" and not await _leave():
		return false
	var town: PortUI = view.port_ui
	var id: String = Bridge.SLOT_FACILITIES[slot]
	if not _expect(is_instance_valid(town), "No town street before walking to " + id):
		return false
	if slot != 4 and not Game.Seville.is_open(slot, view.game.seville_tick):
		if not await _sleep(8):
			return false
		town = view.port_ui
	var destination := {}
	for building: Dictionary in town.buildings:
		if building.id == id:
			destination = building
			break
	if not _expect(not destination.is_empty(), "Town has no facade for " + id):
		return false
	var label := str(destination.label)
	var from := town.player_cell()
	_trace("Walk from %s to %s approach %s" % [from, id, destination.approach_cell])
	if not view.game.facility_open(slot):
		# Walk to a closed door first so the real street notice/menu can offer waiting.
		if not await _walk_to_closed_door(town, destination):
			return false
		if not await _press_action("wait_open", town):
			return false
	else:
		_key(KEY_M)
		await _frames()
		if not await _press_text(town._drawer_body, label):
			return false
	if not _expect(await _until(func() -> bool: return Game._room_slot(view.game.location, view.game.seville_slot) == slot, 720),
			"Walking to %s did not enter the facility from %s." % [label, from]):
		return false
	await _frames()
	return await _wait_for_facility_entry()


func _walk_to_closed_door(town: PortUI, building: Dictionary) -> bool:
	var cell: Vector2i = building.approach_cell
	var world := town._world_root.get_global_transform_with_canvas()
	var door := world * town._cell_center(building.door_cell)
	if not _expect(town._world_clip.get_global_rect().has_point(door),
			"The closed door is offscreen at %s and the directory disables its walking button." % cell):
		return false
	_mouse(door)
	return _expect(await _until(func() -> bool: return town.player_cell() == cell and town.walk_path.is_empty(), 720),
		"Walking to the closed door did not reach %s." % cell)


func _wait_for_facility_entry() -> bool:
	var stage := view._live_stage
	if not is_instance_valid(stage) or stage.mode != Stage.Mode.FACILITY:
		return true
	return _expect(await _until(func() -> bool:
		return not is_instance_valid(view._live_stage) or not view._live_stage.is_motion_busy(), 360),
		"The facility entry animation did not finish.")


func _leave() -> bool:
	var location := view.game.location
	var dock = view._facility_dock
	if not await _press(dock._buttons[0] if is_instance_valid(dock) else null, "return to the street"):
		return false
	return _expect(view.game.location != location and is_instance_valid(view.port_ui), "The facility exit must return to the town.")


func _sleep(hour: int) -> bool:
	if not await _enter(4):
		return false
	for attempt in 3:
		if view.game._story_quiet():
			break
		if not await _drain_story():
			return false
		if view.game.ali.is_complete():
			return true
		if Game._room_slot(view.game.location, view.game.seville_slot) != 4 and not await _enter(4):
			return false
	if not _expect(view.game._story_quiet(), "The inn story did not clear after three attempts."):
		return false
	if view.game.current_port_id() == LISBON:
		var stage := view._live_stage
		if not _expect(is_instance_valid(stage) and stage._backdrop.texture != null
				and stage._backdrop.texture.resource_path.ends_with("/inn.png"), "Lisbon's Inn must mount the real VDP inn room."):
			return false
	var spin := view._interior.find_child("InnWakeHour", true, false) as SpinBox
	var day := view.game._bank_elapsed_days
	if not await _set_number(spin.get_line_edit() if spin != null else null, hour):
		return false
	if not await _press_text(view._interior, "住宿至次日"):
		return false
	if not _expect(await _until(func() -> bool: return not is_instance_valid(view._inn_sleep_layer), 400), "Inn sleep transition did not finish."):
		return false
	return _expect(view.game._bank_elapsed_days == day + 1 and view.game.seville_tick == hour * 2,
		"The inn must advance one day and wake Ali at %02d:00." % hour)


func _set_number(edit: LineEdit, amount: int) -> bool:
	if not await _type_text(edit, str(amount)):
		return false
	_key(KEY_ENTER, edit.get_viewport())
	await _frames()
	return _expect(edit.text.to_int() == amount, "Number field did not accept %d (now %s)." % [amount, edit.text])


func _type_text(edit: LineEdit, text: String) -> bool:
	if not _expect(is_instance_valid(edit) and edit.is_visible_in_tree() and edit.editable, "Missing editable quantity or time."):
		return false
	if not _expect(await _scroll_to(edit), "The number field is outside the visible scroll area."):
		return false
	if edit.text == text or (text.is_valid_int() and edit.text.to_int() == text.to_int()):
		return true
	_trace("Type %s into %s at %s" % [text, edit.get_parent().name, _point(edit)])
	_mouse(_point(edit), MOUSE_BUTTON_LEFT, edit.get_viewport())
	await _frames(2)
	_key(KEY_A, edit.get_viewport(), 0, true)
	_key(KEY_BACKSPACE, edit.get_viewport())
	for character in text:
		var key := character.to_upper().unicode_at(0) as Key
		_key(key, edit.get_viewport(), character.unicode_at(0))
	await _frames()
	return _expect(edit.text == text or (text.is_valid_int() and edit.text.to_int() == text.to_int()),
		"The focused field did not accept %s (now %s)." % [text, edit.text])


func _command(tile: String) -> bool:
	if not await _press_named(view, "CommandMenuButton"):
		return false
	return await _press_named(view._command_overlay, tile)


func _continuity() -> Dictionary:
	var game := view.game
	# The roster includes the last UI toast, which clears on returning to Title.
	var officers := game.officer_roster_snapshot().duplicate(true)
	officers.erase("notice")
	var stores: Array[Array] = []
	for index in game.fleet_yard_roster().size():
		stores.append([game.ship_supply(index, "water"), game.ship_supply(index, "food"),
			game.ship_supply(index, "materials"), game.ship_supply(index, "ammo")])
	var sea_state := view.sea.ship_state() if is_instance_valid(view.sea) else {}
	if sea_state.has("clock_remainder"):
		# JSON serializes the accumulated sub-tick fraction to decimal. The
		# integer clock is compared exactly, and the fraction to a picosecond.
		sea_state["clock_remainder"] = snappedf(float(sea_state["clock_remainder"]), 1e-12)
	return {"name": view._captain_display_name(), "gold": game.balance, "bank": game.bank_account, "ships": game.fleet_yard_roster(),
		"officers": officers, "rations": game.sea_ration_percent.duplicate(), "cargo": game.cargo.duplicate(true),
		"escorts": game.fleet_prizes.duplicate(true), "inventory": game.inventory.duplicate(), "stores": stores,
		"clock": [game._bank_elapsed_days, game.seville_tick, game._sea_days],
		"location": [game.location, game.seville_slot, game.regional_id],
		"story": game.ali.save_state(), "economy": game.economy.save_state(), "guild": game.guild_jobs.save_state(),
		"market": game.market_rates.save_state(), "fame": [game.adventure_fame, game.piracy_fame],
		"sea": sea_state}


func _save_reload(label: String) -> bool:
	_begin("Manual save and fresh title reload: " + label, "opening_view.gd:1971, 4165–4204")
	if not await _press_named(view, "CommandMenuButton"):
		return false
	var before := _continuity()
	var save := view._command_overlay.find_child("CommandSaveTile", true, false) as Button
	if not await _press(save, "manual save", 0):
		return false
	if not _expect(view.notice == "即时存档已保存", "The manual save must display its success receipt."):
		return false
	if not await _command("CommandTitleTile"):
		return false
	if not _expect(view.page == "title" and view.game == null, "Manual load must begin in a fresh scene at Title."):
		return false
	if not await _press(_find_button(view, "读取即时存档"), "load manual slot", 0):
		return false
	if not _expect(view.page == "play" and view.game != null, "The Title manual-load action did not restore the campaign."):
		return false
	var after := _continuity()
	for key: String in before:
		if before[key] != after[key]:
			return _expect(false, "Save continuity changed %s. Before %s. After %s." % [key, before[key], after[key]])
	checks.append(label)
	_mark("Manual save continuity verified · " + label)
	await _frames()
	return await _speed_up()


func _recover_departure() -> bool:
	if not await _press_text(view, "读取出港前存档"):
		return false
	if not _expect(not view.game.voyage_lost and not view.game.is_at_sea(), "The departure checkpoint must restore a playable port."):
		return false
	departure_retries += 1
	_mark("Retried from the game's departure checkpoint")
	if not view.fast_speed:
		return await _speed_up()
	return true


func _begin(label: String, file_and_line: String) -> void:
	step = label
	source = "voyage-catalog/" + file_and_line
	print("STEP ", label)


func _trace(line: String) -> void:
	recent_input.append(line)
	if recent_input.size() > 14:
		recent_input.pop_front()


func _mark(label: String) -> void:
	var game := view.game
	print("MILESTONE ", JSON.stringify({"milestone": label, "location": game.location, "day": game._bank_elapsed_days,
		"tick": game.seville_tick, "gold": game.balance, "adventure_fame": game.adventure_fame,
		"trade_fame": game.economy.trade_fame, "piracy_fame": game.piracy_fame}))


func _visit_port(port: int) -> void:
	if port not in ports:
		ports.append(port)


func _sample_water() -> void:
	if not is_instance_valid(view) or not is_instance_valid(view.sea) or not view.sea.is_visible_in_tree():
		return
	var sea := view.sea
	var position := sea.ship_position()
	water_samples += 1
	if not sea._is_water(position):
		land_overlaps += 1
		if land_overlaps == 1:
			_fail("The ship overlapped land at world position %s." % position)


func _expect(ok: bool, message: String) -> bool:
	if not ok:
		_fail(message)
	return ok


func _fail(message: String) -> void:
	failures += 1
	var payload := {"step": step, "source": source, "failure": message, "input": recent_input}
	if is_instance_valid(view):
		payload["page"] = view.page
		payload["notice"] = view.notice
		var controls: Array[String] = []
		for button: Button in view.find_children("*", "Button", true, false):
			if button.is_visible_in_tree():
				controls.append("%s %s%s" % [button.name, button.text, " (disabled)" if button.disabled else ""])
		payload["buttons"] = controls
		if is_instance_valid(view.port_ui):
			payload["street_cell"] = str(view.port_ui.player_cell())
			payload["street_notice"] = view.port_ui._speech_text.text
		if is_instance_valid(view.sea):
			payload["sea"] = view.sea.ship_state()
			payload["chart_notice"] = view.sea._hint.text
		if view.game != null:
			payload["actions"] = view.game.actions()
			payload["ali"] = view.game.ali.save_state()
			payload["gold"] = view.game.balance
			payload["bank"] = view.game.bank_account
			payload["location"] = view.game.location
			payload["sailors"] = view.game.sailors
	print("FAIL ", JSON.stringify(payload))


func _watchdog() -> void:
	if not finished and Time.get_ticks_msec() - started_at >= WALL_LIMIT_MS:
		_fail("The campaign exceeded the %.0f-second wall-clock watchdog." % (WALL_LIMIT_MS / 1000.0))
		_finish(false)


func _finish(epilogue: bool) -> void:
	if finished:
		return
	finished = true
	if not epilogue and failures == 0:
		_fail("Campaign ended before the EpilogueView milestone.")
	var game: Game = view.game if is_instance_valid(view) else null
	var trade_proceeds := 0
	var trade_net := 0
	for trade in trades:
		trade_net += int(trade.gold_delta)
		trade_proceeds += maxi(0, int(trade.gold_delta))
	print("LEDGER ", JSON.stringify({"days_elapsed": game._bank_elapsed_days if game != null else 0,
		"wall_seconds": float(Time.get_ticks_msec() - started_at) / 1000.0,
		"gold": game.balance if game != null else 0, "bank_interest": bank_interest, "credit": voyage_credit,
		"deposited": deposited, "withdrawn": withdrawn, "bank": game.bank_account if game != null else 0,
		"ali": game.ali.save_state() if game != null else {}, "epilogue_phase": view._epilogue.phase if epilogue else -1,
		"piracy_fame": game.piracy_fame if game != null else 0, "guild_jobs_completed": guild_jobs_completed,
		"sailors_hired": sailors_hired, "storm_oils_used": storm_oils_used, "departure_retries": departure_retries,
		"ships_built": builds, "investments": investments, "stages": visited_stages, "house_quote_gold": payment,
		"allies": game.economy.allied_port_count(2) if game != null else 0,
		"trade_proceeds": trade_proceeds, "trade_net": trade_net,
		"trades": trades, "ports": ports, "ships": game.fleet_yard_roster() if game != null else [],
		"story_scenes": story_scenes, "saves_verified": checks,
		"adventure_fame": game.adventure_fame if game != null else 0,
		"trade_fame": game.economy.trade_fame if game != null else 0,
		"water_samples": water_samples, "land_overlaps": land_overlaps, "epilogue": epilogue}))
	print("FAILURES: ", failures)
	quit(0 if failures == 0 and epilogue else 1)
