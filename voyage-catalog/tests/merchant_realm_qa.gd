extends SceneTree

const Game = preload("res://joao_opening.gd")
const Realm = preload("res://merchant_realm.gd")
const View = preload("res://opening_view.gd")

func _initialize() -> void:
	run.call_deferred()

func visit(game: Game, port: int, slot: int) -> void:
	game._active_visit = {}
	game.seville_tick = 20
	game.seville_slot = slot if port else -1
	game.location = str(Game.TOWN_IDS.find_key(port)) + "_room" if port else {2:"yard",6:"guild"}[slot]
	assert(game.current_port_id() == port and game._open_facility_slot() == slot, "counter at %d/%d" % [port,slot])

func press_shoulder(code: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 7
		event.button_index = code
		event.pressed = pressed
		root.push_input(event, true)


func run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	var game := Game.new()
	game._commissioned = true
	game._ship = true
	game._enrico = true
	game._tavern_gift = true
	game._visited_mother = true
	game._sailors = 20
	game._water_tenths = 300
	game._food_tenths = 300
	game.balance = 180000
	visit(game,0,6)
	assert(game.company_action("register"))
	var legacy := game.to_save()
	legacy.erase("merchant_realm")
	assert(Game.new().restore(legacy))
	var realm := game.merchant_realm
	assert(realm.action(game,"war","atlantic") != "")
	assert(game.realm_port_blocked(1) and not game.realm_port_blocked(57))
	assert(realm.military_enemy("md-10") and not realm.military_enemy("md-16"))
	game.location = "sea"
	assert(not game.dock_seville())
	visit(game,0,6)
	assert(realm.action(game,"peace","discount") == "")
	assert(realm.action(game,"withdraw") != "")
	assert(not game.realm_port_blocked(1) and not realm.can_accept(game,"atlantic"))
	assert(realm.action(game,"aid","channel") == "")
	game._advance_bank_calendar(90)
	assert(realm.action(game,"aid","atlantic") != "")
	assert(not realm.hostile(1) and realm.victory("md-10") == "")
	for task: String in ["escort","grain","exchange","docket","escort"]:
		var ports := realm.task_ports("atlantic",task)
		visit(game,int(ports[0]),6)
		assert(realm.action(game,"task",task) != "")
		if task == "grain": game._change_manifest(game.ship_manifest(0),Realm.GRAIN,12)
		visit(game,int(ports[1]),6)
		assert(realm.action(game,"deliver") != "",task)
	assert(realm.state.contract.progress == 70 and realm.has_peace())
	assert(game.merchant_stock(Realm.GRAIN) == 0)
	visit(game,0,6)
	assert(realm.action(game,"peace","discount") != "" and realm.state.discount)
	assert(realm.action(game,"peace","funds") == "")
	print("REALM_COMMISSION_OK")

	game.economy.trade_fame = 300
	visit(game,0,2)
	assert(not game.has_reached_ending() and realm.action(game,"charter") != "")
	assert(realm.order_quote(game,1,"md_ship_03","teak").is_empty())
	visit(game,1,2)
	game.shipyard_menu_snapshot()
	assert(realm.state.yards.has("1"))
	realm.depart(1)
	game.location = "sea"
	game._sea_days = 4
	game._departed = true
	game._departure_day = 0
	assert(game.dock_lisbon())
	visit(game,0,2)
	var options := Realm.Yard.campaign_models(1,int(game.economy.port_state(1).industry))
	var model := options[0]
	var quote := realm.order_quote(game,1,model,"teak")
	assert(not quote.is_empty() and int(quote.transit) == 5)
	assert(int(quote.total) == int(quote.price) + 300)
	game._set_bank_account(500,false)
	var cash := game.balance
	assert(realm.action(game,"order",model,1) != "")
	assert(game.bank_account == 0 and game.balance == cash - int(quote.total) + 500 and realm.reserved() == 1)
	assert(realm.action(game,"order",model,1) == "" and realm.action(game,"collect") == "")
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(game.to_save()))
	assert(Realm.new().restore(snapshot.merchant_realm,game._bank_elapsed_days),"standalone order restore")
	var restored := Game.new()
	assert(restored.restore(snapshot),"pending order must restore through campaign save")
	snapshot.merchant_realm.order.paid = -5
	assert(not restored.restore(snapshot),"invalid escrow rejected")
	game._advance_bank_calendar(90)
	visit(game,0,2)
	assert(realm.action(game,"collect") != "" and realm.action(game,"collect") == "")
	assert(game.fleet_prizes.size() == 1 and game.fleet_prizes[0].type == model and game.fleet_prizes[0].staff == 0)
	print("REALM_ORDER_OK")

	var view := View.new()
	root.add_child(view)
	view.game = game
	visit(game,0,6)
	view._open_company("news")
	assert(view.find_child("MerchantRealmCommissionsTile",true,false) != null)
	await process_frame
	assert(view._port_popup.find_child("ReadingTabs", true, false).get_meta("page") == 4)
	press_shoulder(JOY_BUTTON_RIGHT_SHOULDER)
	await process_frame
	assert(view._port_popup.find_child("ReadingTabs", true, false).get_meta("page") == 5, "RB turns the company ledger page")
	press_shoulder(JOY_BUTTON_LEFT_SHOULDER)
	await process_frame
	assert(view._port_popup.find_child("ReadingTabs", true, false).get_meta("page") == 4, "LB returns to the company section")
	view._open_realm_commissions()
	assert(view._port_popup.name == "MerchantRealmCommissions")
	var target: String = realm.Court.COUNTRY_NAMES[int(realm.CONTRACTS.atlantic.enemy)]
	var labels := view._port_popup.find_children("*", "Label", true, false)
	assert(labels.any(func(label): return "交战目标 · " + target in label.text), "Offer identifies the opposing nation")
	await process_frame
	var tabs := view._port_popup.find_child("ReadingTabs", true, false)
	var page := int(tabs.get_meta("page"))
	var next := (page + 1) % tabs.get_child_count()
	press_shoulder(JOY_BUTTON_RIGHT_SHOULDER)
	await process_frame
	assert(view._port_popup.find_child("ReadingTabs", true, false).get_meta("page") == next, "RB reviews the next commission")
	press_shoulder(JOY_BUTTON_LEFT_SHOULDER)
	await process_frame
	assert(view._port_popup.find_child("ReadingTabs", true, false).get_meta("page") == page, "LB returns to the previous commission")
	view._close_port_popup()
	visit(game,0,2)
	view._show_facility()
	assert(view.find_child("MerchantRealmYardTile",true,false) != null)
	view._open_realm_yard()
	assert(view._port_popup.name == "MerchantRealmYard")
	view._close_port_popup()
	assert(realm.action(game,"order",model,1) != "")
	var days_left := int(realm.state.order.days_left)

	visit(game,0,6)
	assert(realm.action(game,"war","atlantic") != "")
	view._open_realm_commissions()
	labels = view._port_popup.find_children("*", "Label", true, false)
	assert(labels.any(func(label): return target + "旗商船" in label.text), "Active commission identifies eligible shipping")
	view.queue_free()
	print("REALM_PANELS_OK")
	assert(realm.victory("md-10") != "" and realm.victory("md-10") == "")
	game._advance_bank_calendar(12)
	assert(int(realm.state.order.days_left) == days_left,"embargo freezes construction")
	game._advance_bank_calendar(79)
	assert(int(realm.state.order.days_left) == days_left-1,"construction resumes after truce")
	assert(not realm.hostile(1) and not game.realm_port_blocked(1) and not realm.can_accept(game,"atlantic"))
	print("REALM_TRUCE_OK")
	await process_frame
	quit()
