extends SceneTree

const Opening := preload("res://joao_opening.gd")
const Music := preload("res://voyage_music.gd")
const Bridge := preload("res://uw2_core/runtime_bridge.gd")
const OpeningView := preload("res://opening_view.gd")
const VIEW := preload("res://opening.tscn")

var passed := 0
var failures := 0
var unverified := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)
	return ok


func _fixture(tick := 18) -> Opening:
	var game := Opening.new()
	game.location = "square"
	game.seville_tick = tick
	game._forced_entry_cost_ticks = 1
	game._commissioned = true
	game._ship = true
	game._enrico = true
	game._tavern_gift = true
	game._visited_mother = true
	game._sailors = 20
	game._water_tenths = 100
	game._food_tenths = 100
	game.balance = 1000
	return game


func _escort(game: Opening) -> bool:
	if not game.receive_prize({"id": "escort", "type": "caravela_latina", "name": "远星号", "cell": [1, 1],
		"hull": 22, "hull_max": 24, "crew": 5, "crew_max": 40, "guns": 2, "ammo": 3, "movement": 3,
		"cargo": {}, "water_tenths": 100, "food_tenths": 100}):
		return false
	game._set_escort_crew(game.fleet_prizes[0], 5)
	return true


func _ids(game: Opening) -> Array:
	return game.actions().map(func(action: Dictionary): return action.id)


func _room_button(view: OpeningView, caption: String) -> Button:
	for node in view._interior.left_wing_body().find_children("*", "Button", true, false):
		var button := node as Button
		if button.text.begins_with(caption):
			return button
	return null


func _press(button: Button, label: String) -> bool:
	if not _check(is_instance_valid(button) and not button.disabled, label):
		return false
	button.pressed.emit()
	return true


func _mount_room(view: OpeningView, game: Opening, door: String) -> void:
	view.game = game
	view.page = "play"
	view._render()
	await process_frame
	view._act(door)
	if is_instance_valid(view._live_stage) and view._live_stage.is_motion_busy():
		view._live_stage.skip_active_walk()
	await process_frame


func _test_tavern(view: OpeningView) -> void:
	var game := _fixture()
	_check(_escort(game), "P0-07 prepared a staffed escort")
	await _mount_room(view, game, "tavern")
	_check(_ids(game).slice(0, 3) == ["tavern_drinks", "hire_sailors", "dismiss_sailors"]
		and "host_visit" not in _ids(game), "P0-07 Carlota's drink, hire and dismiss services precede the waitress branch")
	_check(_room_button(view, "雇用水手") != null and _room_button(view, "解雇水手") != null
		and _room_button(view, "请露琪亚喝一杯") == null, "P0-07 mounted Carlota menu keeps the paid quote in its own branch")
	_press(_room_button(view, "请水手喝酒"), "P0-08 the proprietor opens the bottle selection")
	_check("tavern_drink_1" in _ids(game) and "tavern_quantity_2" in _ids(game)
		and game.balance == 1000, "P0-08 quoting one bottle leaves the purse untouched")
	_check(game.act("tavern_drink") and game.balance == 997 and game.act("tavern_drink_5") and game.balance == 982
		and game.act("tavern_drink_50") and game.balance == 832,
		"P0-08 legacy, five-bottle and maximum orders cost 3, 15 and 150 gold")
	_check(not game.act("tavern_drink_0") and not game.act("tavern_drink_51")
		and not game.act("tavern_drink_5x") and game.balance == 832, "P0-08 rejects invalid bottle quantities")
	game.balance = 2
	game.act("tavern_drink_1")
	_check(game.balance == 2, "P0-08 an unaffordable round cannot overdraw the purse")
	game.balance = 832
	view._act("tavern_services")
	_press(_room_button(view, "雇用水手"), "P0-07 hiring is available from Carlota's menu")
	var hire := view._interior.right_wing_body().find_child("RecruitSailors", true, false) as Button
	var price := game.hire_price()
	if _press(hire, "P0-07 hiring opens the existing ship and quantity controls"):
		_check(game.sailors == 21 and game.balance == 832 - price, "P0-07 hiring settles the quoted price and one sailor")
	view._act("tavern_services")
	_press(_room_button(view, "解雇水手"), "P0-07 opening dismissal exposes the fleet")
	_check("tavern_dismiss_ship_0" in _ids(game) and "tavern_dismiss_ship_1" in _ids(game)
		and game.act("tavern_dismiss_ship_1") and game.act("dismiss_sailor_5")
		and game.fleet_prizes[0].staff == 0 and game.fleet_prizes[0].crew == 0,
		"P0-07 escort dismissal keeps both crew fields in sync")
	_check(not game.dismiss_sailors(1, 1) and not game.dismiss_sailors(game.sailors)
		and game.dismiss_sailors(game.sailors - 1) and game.sailors == 1,
		"P0-07 dismissal protects a valid flagship and allows an empty escort")
	var restored := Opening.new()
	_check(restored.restore(game.to_save()) and restored.sailors == 1, "P0-07 a minimum-crew fleet can be saved and restored")
	view._act("tavern_services")
	var before := game.balance
	_press(_room_button(view, "与露琪亚交谈"), "P0-07 waitress interaction opens separately")
	_check(game.balance == before and _ids(game).front() == "host_visit" and "tavern_drinks" not in _ids(game),
		"P0-07 entering the waitress branch opens a quote without charging")
	_press(_room_button(view, "请露琪亚喝一杯 · 10 金币"), "P0-07 the waitress visit has its own 10-gold offer")
	_check(game.balance == before - 10 and "host_leave" in _ids(game) and not game.act("host_visit"),
		"P0-07 waitress payment opens conversation and cannot be collected twice")
	_check(game.act("host_leave") and game.act("back") and game.seville_tick == 19
		and not game.act("tavern_drink") and not game.dismiss_sailors(1), "P0-07 leaving settles one visit and closes the services")


func _test_music() -> void:
	var game := _fixture()
	var music := Music.new()
	root.add_child(music)
	for room in ["inn", "inn_intro", "tavern", "seville_room"]:
		game.location = room
		game.seville_slot = 1 if room == "seville_room" else -1
		music.set_context("play", game)
		_check(music.current == "tavern", "P0-09 %s selects the ordinary tavern cue" % room)
	game.location = "inn_intro"
	game.seville_slot = -1
	music.set_context("play", game)
	music.play_scene_bgm("lucia_song")
	music.set_context("play", game)
	_check(music.current == "lucia_song", "P0-09 the performance cue survives a refresh during its beat")
	music.finished.emit()
	_check(music.current == "tavern", "P0-09 Lucia finishing restores the tavern cue")
	if ResourceLoader.exists(Music.TAVERN_PATH):
		var score := load(music._bgm_path("tavern")) as AudioStreamOggVorbis
		_check(score != null and score.get_length() > 0, "P0-09 the tavern cue resolves to an imported Ogg stream")
	else:
		_check(music._bgm_path("tavern") == "res://music/iberia.ogg", "P0-09 missing tavern audio falls back to Lisbon's theme")
		unverified += 1
		print("UNVERIFIED P0-09 native score 19 recording is absent")
	game.location = "seville_room"
	game.seville_slot = 4
	music.set_context("play", game)
	_check(music.current != "tavern" and music.current != "lucia_song", "P0-09 lodging uses the port theme")
	music.free()


func _test_shipyard(view: OpeningView) -> void:
	var game := _fixture()
	game.balance = 5000
	await _mount_room(view, game, "yard")
	var panel := view._shipyard_panel
	if not _check(is_instance_valid(panel), "P0-10 the live shipyard panel mounts"):
		return
	var categories: Array = game.shipyard_menu_snapshot().categories
	_check(categories.map(func(category: Dictionary): return category.id) ==
		["build", "buy_used", "repair", "sell", "remodel", "invest"], "P0-10 all six categories follow the native order")
	var grid := panel.find_child("ShipyardMainGrid", true, false) as GridContainer
	_check(grid != null and grid.get_child(2).name == "Category_repair", "P0-10 repair is the third rendered category")
	if _press(panel.find_child("Category_repair", true, false) as Button, "P0-12 a sound fleet can open repair"):
		var vessel := panel.find_child("Vessel_flagship", true, false) as Button
		_check(vessel != null and vessel.text.contains("赫尔墨斯二号") and vessel.text.contains("100/100 · 船体完好，无需修理")
			and panel._confirm.disabled, "P0-12 repair lists the flagship and disables settlement for a sound hull")
		var cash := game.balance
		panel._confirm.pressed.emit()
		_check(game.balance == cash, "P0-12 a disabled repair cannot debit the purse")
	_press(panel.find_child("BackToShipyardMenu", true, false) as Button, "P0-11 can return to the shipyard categories")
	_check(_escort(game), "P0-11 prepared a second ship for the refit selector")
	panel.populate(game.shipyard_menu_snapshot())
	if not _press(panel.find_child("Category_remodel", true, false) as Button, "P0-11 remodel can be opened"):
		return
	var refits := panel.find_child("RemodelCategories", true, false) as GridContainer
	var services: Array = game.shipyard_menu_snapshot().categories[4].items[0].services
	_check(services.map(func(service: Dictionary): return service.id) == ["figurehead", "guns", "layout", "rename", "rig"]
		and refits != null and refits.get_children().map(func(button: Button): return button.text) ==
		["船首像", "武装", "舱室分配", "更改船名", "帆装"] and panel.find_child("RemodelVessel", true, false) == null,
		"P0-11 the ordered refits are visible before any ship selector")
	if _press(panel.find_child("Refit_figure", true, false) as Button, "P0-11 figurehead opens its vessel selector"):
		var ships := panel.find_child("RemodelVessel", true, false) as OptionButton
		if _check(ships != null and ships.item_count == 2 and ships.selected == -1 and panel._confirm == null,
			"P0-11 choosing a refit asks which ship before enabling work"):
			ships.select(1)
			ships.item_selected.emit(1)
			var quote := game.fleet_yard_quote("escort", "figure", 0, 0, "")
			var cash := game.balance
			if _press(panel._confirm, "P0-11 selected escort can settle the figurehead refit"):
				_check(game.balance == cash - int(quote.price) and game._yard_fittings.escort.figure == 0,
					"P0-11 the refit is applied to the selected vessel at its quoted price")


func _test_market(view: OpeningView) -> void:
	var game := _fixture()
	await _mount_room(view, game, "market")
	var panel := view._market_panel
	if not _check(is_instance_valid(panel), "P0-13 the live market ledger mounts"):
		return
	var native_rows := [11, 12, 14, 15, 21, 24, 25, 41, 44, 16]
	_check(panel._row_buttons.keys() == native_rows and panel._goods_grid.columns == 2
		and panel._goods_grid.get_child(9) == panel._row_buttons[16],
		"P0-13 dairy starts the left column and rock salt ends the right column")
	var stamp := panel._row_buttons.get(16) as Button
	_check(stamp != null and stamp.find_children("*", "Label", true, false).any(func(node: Label): return node.text == "特产"),
		"P0-13 the last commodity keeps its specialty badge")
	if not _press(panel._row_buttons.get(11) as Button, "P0-14 choosing dairy starts checkout"):
		return
	var flagship := panel._ship_choices.get_node_or_null("MarketShip_0") as Button
	_check(panel._ship_card.visible and flagship != null and flagship.text.contains("赫尔墨斯二号")
		and flagship.text.contains(str(game.ship_hold_space(0))) and not panel._quantity_row.visible
		and panel._confirm.disabled and not panel._haggle.disabled, "P0-14 a single ship still needs selecting and the quote can be haggled")
	panel._confirm.pressed.emit()
	_check(game.balance == 1000 and game.merchant_stock(11) == 0, "P0-14 selecting dairy alone cannot settle a purchase")
	if _press(flagship, "P0-14 flagship is a visible purchase target"):
		_check(panel._quantity_row.visible and panel._quantity.text == "1" and panel._checkout_limit() == 27,
			"P0-14 selecting Hermes II opens quantity with the native ceiling of 27")
		_press(panel._confirm, "P0-14 the dairy order can be confirmed")
		_check(game.balance == 964 and game.ship_manifest(0).get("11", 0) == 1,
			"P0-14 one dairy costs 36 gold and goes into Hermes II")
	view._act("back")
	_check(_escort(game), "P0-14 prepared a second trading vessel")
	view._act("market")
	await process_frame
	panel = view._market_panel
	_press(panel._row_buttons.get(11) as Button, "P0-14 an escort can be selected after the good")
	var escort := panel._ship_choices.get_node_or_null("MarketShip_1") as Button
	if _check(escort != null and escort.text.contains("远星号") and panel._ship_choices.get_child_count() == 2,
		"P0-14 the selector lists the flagship and escort with their own hold space"):
		_press(escort, "P0-14 choose the escort as the target")
		_press(panel._steppers[2], "P0-14 the fast stepper is available after selecting a ship")
		var quote := game.trade_quote(11, true, 2, 1)
		var cash := game.balance
		_press(panel._confirm, "P0-14 confirm the two-box escort order")
		_check(game.balance == cash - int(quote.total) and game.ship_manifest(0).get("11", 0) == 1
			and game.ship_manifest(1).get("11", 0) == 2, "P0-14 settlement and price use the selected escort")
	var preview := game.sell_all_cargo_preview()
	var cash := game.balance
	_press(panel._sell_all, "P0-14 one-click sale remains available after buying")
	_check(game.balance == cash + int(preview.total_gold) and game.merchant_stock(11) == 0,
		"P0-14 one-click sale settles cargo from both ships")


func _test_clock(view: OpeningView) -> void:
	var game := _fixture()
	await _mount_room(view, game, "pier")
	view._act("sail")
	_check(game.seville_tick == 18 and game.location == "pier" and "confirm_sail" in _ids(game),
		"P0-22 the departure prompt freezes the 09:00 office clock")
	view._act("cancel_sail")
	_check(game.seville_tick == 18 and game.fleet_supply("water") == 100,
		"P0-22 cancel consumes neither clock time nor starting rations")
	view._act("sail")
	view._act("confirm_sail")
	# MD JP E040F0DA, Joao prefix frames 61392/61393. The office cost
	# applies when returning to town. Confirming at the pier keeps tick 18.
	_check(game.is_at_sea() and game.seville_tick == 18 and game._active_visit.is_empty(),
		"P0-22 Joao first chart preserves the 09:00 pier clock")
	_check(game.fleet_supply("water") == 79 and game.fleet_supply("food") == 79 and game._sea_days == 1,
		"P0-22 first departure still charges one ration debit for 20 crew")
	var bridge := Bridge.new()
	var snapshot := bridge.sea_commands_snapshot(game)
	_check(view._voyage_day() == 1 and snapshot.status.days_at_sea == view._voyage_day(),
		"P0-23 chart and commands both report voyage day one at first sail")
	game.sail_distance(Opening.DISTANCE_PER_CLOCK_TICK * (Opening.DAY_TICKS - game.seville_tick + 1))
	_check(view._voyage_day() == 2 and bridge.sea_commands_snapshot(game).status.days_at_sea == 2,
		"P0-23 both readouts advance to day two on the voyage")
	_check(game.dock_lisbon() and game.act("back"), "P0-22 a return visit can leave the office normally")
	# Return to Lisbon, take full supplies, then put to sea again.
	game.seville_tick = 29
	for item in ["water","food"]:game._set_ship_supply(0,item,406)
	var date_before:=game._bank_elapsed_days
	game._forced_entry_cost_ticks = 3
	_check(game.act("pier") and game.act("sail") and game.act("confirm_sail") and game.is_at_sea()
		and game.seville_tick == 29 and game._active_visit.is_empty() and game._bank_elapsed_days==date_before,
		"P0-22 re-embarkation retains the 14:30 pier clock and date")
	_check(game.ship_supply(0,"water")==385 and game.ship_supply(0,"food")==385,
		"P0-22 re-embarkation issues one ration per crew, once")
	var walk_out:=_fixture(18)
	walk_out._forced_entry_cost_ticks=3
	_check(walk_out.act("pier") and walk_out.act("back") and walk_out.seville_tick==21,
		"P0-22 walking out instead of sailing settles the three visit ticks")
	_check(game._sea_days > 1 and view._voyage_day() == 1 and bridge.sea_commands_snapshot(game).status.days_at_sea == 1,
		"P0-23 chart and commands restart the count together on a new voyage")
	var midnight := _fixture(47)
	midnight._forced_entry_cost_ticks = 3
	_check(midnight.act("pier") and midnight.act("back") and midnight.seville_tick == 0 and midnight._bank_elapsed_days == 1,
		"P0-22 ordinary office exit still settles midnight once")


func _run() -> void:
	var view := VIEW.instantiate() as OpeningView
	root.add_child(view)
	await process_frame
	await _test_tavern(view)
	_test_music()
	await _test_shipyard(view)
	await _test_market(view)
	await _test_clock(view)
	view.queue_free()
	await process_frame
	print("PASSES: %d  FAILURES: %d  UNVERIFIED: %d" % [passed, failures, unverified])
	quit(0 if failures == 0 else 1)
