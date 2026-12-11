extends SceneTree

## Run from the repository with --path voyage-catalog --audio-driver Dummy
## --script ../work/asset-audit/m6_gameplay_panels_qa.gd.
## Use --headless for assertions, or omit it and add -- --capture-r8 for GPU images.

const Tavern := preload("res://interior_ui/scripts/tavern_gamble_panel.gd")
const Market := preload("res://interior_ui/scripts/market_panel.gd")
const SeaCommands := preload("res://interior_ui/scripts/sea_commands_panel.gd")
const Interior := preload("res://interior_ui/scripts/interior_view.gd")
const SkinTheme := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Portraits := preload("res://character_portraits.gd")
const Stage := preload("res://rpg_stage/rpg_stage.gd")
const Choreography := preload("res://rpg_stage/opening_choreography.gd")
const SeaMap := preload("res://lisbon_sea.gd")
const LegacyGame := preload("res://joao_opening.gd")
const OpeningView := preload("res://opening_view.gd")
const OpeningScene := preload("res://opening.tscn")
const World := preload("res://uw2_core/world_state.gd")
const NewGame := preload("res://uw2_core/new_game.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Router := preload("res://uw2_core/facilities/facility_router.gd")
const MarketSession := preload("res://uw2_core/facilities/market_session.gd")
const Gamble := preload("res://uw2_core/tavern_gamble.gd")
const CAPTURE_DIR := "F:/dsh/tools/godot-appdata/"
const PC := Vector2i(960, 540)
const S23 := Vector2i(1158, 540)

var _viewport: SubViewport
var _screen: Vector2i
var _safe: Rect2
var _capture: bool
var _assertions := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_capture = "--capture-r8" in OS.get_cmdline_user_args()
	if _capture and DisplayServer.get_name() == "headless":
		_check(false, "GPU captures require a graphical rendering driver")
		_finish()
		return
	if _capture:
		print("GPU: ", RenderingServer.get_video_adapter_name())
	create_timer(60.0).timeout.connect(func():
		_check(false, "QA completed before the timeout")
		_finish()
	)
	for dimensions in [PC, S23]:
		_screen = dimensions
		_safe = Rect2(Vector2.ZERO, Vector2(dimensions))
		if _screen == S23:
			_safe = Rect2(34, 10, 1098, 516)
		_viewport = SubViewport.new()
		_viewport.size = _screen
		_viewport.gui_embed_subwindows = true
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(_viewport)
		await _test_tavern()
		await _test_market()
		await _test_sea()
		await _test_live_host()
		_viewport.queue_free()
		await _settle()
	_finish()


func _test_live_host() -> void:
	var view := OpeningScene.instantiate() as OpeningView
	_viewport.add_child(view)
	view.music.set_muted(true)
	view.slots.directory = "user://m6-gameplay-host"
	DirAccess.make_dir_recursive_absolute(view.slots.directory)
	var game := LegacyGame.new()
	game.location = "square"
	game.seville_tick = 24
	game._forced_entry_cost_ticks = 1
	game._commissioned = true
	game._ship = true
	game._enrico = true
	game._tavern_gift = true
	game._visited_mother = true
	game._sailors = 20
	game.balance = 5000
	game.configure_campaign_flagship("coastal_caravel")
	game._fleet_hull = 24
	game._fleet_guns = 2
	game._fleet_ammo = 4
	game._water_tenths = 207
	game._food_tenths = 204
	game.cargo = {"12": 8}
	game.sailing_weather.seed = 161
	view.game = game
	view.page = "play"
	view._render()
	await _test_live_taverns(view)
	await _test_live_checkout(view)
	await _test_live_helm(view)
	view.queue_free()
	await _settle()


func _test_live_taverns(view: OpeningView) -> void:
	var game := view.game
	for town: String in ["square", "madeira"]:
		game.location = town
		_check(game._try_enter_facility(1), "the host enters the tavern in " + town)
		view._render()
		await _settle()
		var tile := view._interior.left_wing_body().find_child("TavernGambleTile", true, false) as Button
		_check(tile != null and _is_four_three(tile), "real tavern has a 4:3 gambling card in " + town)
		if tile == null:
			return
		tile.pressed.emit()
		var panel := view._tavern_gamble_panel
		_check(panel != null and view._column.process_mode == Node.PROCESS_MODE_DISABLED, "gambling opens over the live room")
		if panel == null:
			return
		var cash := game.balance
		panel._chips[100].pressed.emit()
		panel._deal.pressed.emit()
		if panel._round.phase == "player":
			_check(game.balance == cash - 100, "the stake is debited before the player stands")
			panel._stand.pressed.emit()
		_check(game.balance == cash + int(panel._round.net) and game.balance == panel._state.cash
			and view.notice == panel._receipt(), "actual purse and receipt reflect the settled round")
		panel._leave_button.pressed.emit()
		_check(view._tavern_gamble_panel == null and view._column.process_mode == Node.PROCESS_MODE_INHERIT,
			"leaving the table restores the live room")
		view._act("back")


func _test_live_checkout(view: OpeningView) -> void:
	var game := view.game
	const BUY_GOOD := 11
	const SELL_GOOD := 12
	game.location = "square"
	game.seville_tick = 24
	game.assign_crew_officer("flagship", "accountant", "md_crew_070")
	view._act("market")
	if is_instance_valid(view._live_stage):
		view._live_stage.skip_active_walk()
	await _settle()
	var panel := view._market_panel
	_check(panel != null, "opening.tscn mounts the real market ledger")
	if panel == null or not panel._row_buttons.has(BUY_GOOD):
		return
	var original := game.market_price(BUY_GOOD, true)
	panel._row_buttons[BUY_GOOD].pressed.emit()
	_check(panel._ship_card.visible and not panel._quantity_row.visible and panel._confirm.disabled,
		"selecting a commodity opens the ship selector before quantity")
	await _settle()
	_tap_named(panel._ship_choices, "MarketShip_0")
	panel._haggle.pressed.emit()
	var cash := game.balance
	var price := game.market_price(BUY_GOOD, true)
	_check(price < original and panel._confirm.text.contains(panel._gold(price)), "the live checkout previews the buy concession")
	panel._confirm.pressed.emit()
	_check(cash - game.balance == price and game.merchant_stock(BUY_GOOD) == 1, "the live purchase charges the negotiated price")
	panel._tabs[Market.Page.SELL].pressed.emit()
	panel._row_buttons[SELL_GOOD].pressed.emit()
	original = game.market_price(SELL_GOOD, false)
	panel._haggle.pressed.emit()
	price = game.market_price(SELL_GOOD, false)
	cash = game.balance
	_check(price > original and panel._confirm.text.contains(panel._gold(price)), "the live checkout previews the sale premium")
	panel._confirm.pressed.emit()
	_check(game.balance - cash == price and game.merchant_stock(SELL_GOOD) == 7, "the live sale credits the negotiated price")
	var preview := game.sell_all_cargo_preview()
	cash = game.balance
	_check(panel._sell_all.text.contains(panel._gold(preview.total_gold)), "the fleet-wide sale previews the adjusted lots")
	panel._sell_all.pressed.emit()
	_check(game.balance - cash == preview.total_gold and game.merchant_stock(SELL_GOOD) == 0, "the fleet-wide sale settles its exact preview")
	panel._tabs[Market.Page.BUY].pressed.emit()
	panel._row_buttons[21].pressed.emit()
	await _settle()
	_tap_named(panel._ship_choices, "MarketShip_0")
	view._runtime_bridge._session(game).world.rng.haggle = 15
	panel._haggle.pressed.emit()
	_check(game.market_trade_blocked and panel._confirm.disabled and panel._sell_all.disabled,
		"a declined offer closes the checkout for this visit")
	view._act("back")
	view._act("market")
	await _settle()
	panel = view._market_panel
	var base := game.market_rates.price(0, BUY_GOOD, true, game.economy.port_state(0).commerce, game.has_tax_permit(0))
	_check(not game.market_trade_blocked and panel != null and not panel._haggle_locked
		and game.market_price(BUY_GOOD, true) == base, "a fresh market visit starts with its current base rates")


func _test_live_helm(view: OpeningView) -> void:
	var game := view.game
	view._act("back")
	game.location = "sea"
	game._departed = true
	game._sea_days = 1
	game._departure_day = 1
	game.sailing_weather.period = 3
	game.sailing_weather.direction = 3
	game.sailing_weather.strength = 5
	view._render()
	view.sea.set_physics_process(false)
	await _settle()
	view.hud.btn_measure.pressed.emit()
	var panel := view._sea_commands_panel
	_check(panel != null and panel._page == "survey" and view.sea.dialogue_paused and not view.hud.visible,
		"HUD measurement opens the live survey and pauses the helm")
	if panel == null:
		return
	panel._tiles.crew.pressed.emit()
	_check(view._sea_commands_panel == null and view.find_child("CrewAllocationPanel", true, false) != null,
		"sea commands open the full crew roster directly")
	view._close_port_popup()
	await _settle()
	_press_key(KEY_F1)
	await _settle()
	var menu := view.find_child("CommandOverlay", true, false) as Control
	_check(menu != null and menu.get_meta(&"system_menu", false) and view._column.process_mode == Node.PROCESS_MODE_DISABLED
		and menu.find_child("CommandChartTile", true, false) is Button
		and menu.find_child("CommandSeaTile", true, false) == null, "Start opens system and chart commands over the live helm")
	if menu == null:
		return
	_tap_named(menu, "CommandChartTile")
	await _settle()
	var chart := view.find_child("VoyageChartWindow", true, false) as AcceptDialog
	_check(chart != null and chart.visible and view.sea.dialogue_paused, "Start chart pauses the live helm")
	if chart != null:
		chart.get_ok_button().pressed.emit()
	await _settle()
	_press_key(KEY_C)
	await _settle()
	panel = view._sea_commands_panel
	_check(panel != null and panel._page == "lookout" and view.sea.dialogue_paused,
		"C opens the dedicated sea commands at lookout")
	if panel == null:
		return
	_tap(panel._tiles.rations)
	await _settle()
	_check(panel._page == "rations", "the rations tile opens fleet rations")
	panel.command_requested.emit("set_rations", {"food_ratio": 50, "water_ratio": 75})
	_check(panel._snapshot.endurance.food.percent == 50.0 and panel._snapshot.endurance.water.percent == 75.0,
		"the actual helm publishes the new rations")
	var food := game.fleet_supply("food")
	var water := game.fleet_supply("water")
	game.advance_sea_day()
	_check(food - game.fleet_supply("food") == 11 and water - game.fleet_supply("water") == 16,
		"the live voyage consumes food and water at the selected rates")
	panel._tiles.officers.pressed.emit()
	_check(view._sea_commands_panel == null and view.find_child("OfficerAssignmentPanel", true, false) != null,
		"sea commands open the full officer roster directly")
	view._close_port_popup()
	view._refresh_sailing_status()
	var world := view._runtime_bridge.sync_from_legacy(game, view.sea)
	var fleet_id := "md-11"
	var fleet: Dictionary = world.ai_fleets.get(fleet_id, {})
	var pose := game.fleet_contacts.fleet_pose(fleet_id, game._sea_days)
	var live_at_sea: bool = fleet.get("mode") == "at_sea" and pose.has("position")
	_check(live_at_sea, "%s is sailing at the live voyage tick" % fleet_id)
	if not live_at_sea:
		return
	var point := Vector2(fleet.position[0], fleet.position[1])
	view.sea.apply_ship_state({"position": point, "heading": Vector2.RIGHT,
		"targeted": false, "remainder": view.sea._anchor_seconds})
	_check(point.is_equal_approx(pose.position) and view.sea.watch_contacts().any(func(contact: Dictionary) -> bool:
		return contact.id == fleet_id and point.is_equal_approx(contact.position)),
		"the chart and runtime bridge agree on the intercepted fleet's live coordinates")
	view.hud.btn_lookout.pressed.emit()
	panel = view._sea_commands_panel
	_check(panel != null and panel._page == "lookout", "HUD lookout opens the live contacts page")
	if panel == null:
		return
	panel._tiles.fleets.pressed.emit()
	var fleets := panel.find_child("FleetTarget", true, false) as OptionButton
	if fleets != null:
		for index in fleets.item_count:
			if fleets.get_item_metadata(index).id == fleet_id:
				fleets.select(index)
				fleets.item_selected.emit(index)
				break
	var engage := panel.find_child("engage_battle", true, false) as Button
	_check(engage != null and not engage.disabled and panel._selected_fleet == fleet_id,
		"the real fleet can be engaged from its contact sheet")
	if engage == null or engage.disabled:
		return
	engage.pressed.emit()
	var battle := view._negotiated_battle
	_check(battle != null and battle.find_child("BattleChart", true, false) != null
		and view._sea_commands_panel == null and not view.sea.visible and view.music.current == "battle",
		"negotiation enters the tactical board with the battle track")
	if battle == null:
		return
	var moves := battle.find_children("move_*", "Button", true, false)
	if not moves.is_empty():
		var start := battle._engine.ship("flagship")
		(moves[0] as Button).pressed.emit()
		_check(battle._engine.ship("flagship").cell != start.cell, "a board order moves the active ship in the tactical engine")
	(battle.find_child("surrender", true, false) as Button).pressed.emit()
	(battle.find_child("fleet_finish", true, false) as Button).pressed.emit()
	_check(view._negotiated_battle == null and game.fleet_defeated and game.voyage_lost
		and view._runtime_bridge.sync_from_legacy(game).pending_encounter.is_empty(),
		"finishing the real battle publishes defeat and releases the encounter")


func _test_tavern() -> void:
	var room := _facility("tavern", "酒馆", "酒馆老板", "船长，手气如何？")
	var state := NewGame.create("joao", 13)
	state.cash = 12480
	var visit := Router.try_enter(state, 0, Gamble.TAVERN_SLOT, 1)
	_check(visit.ok, "a real tavern visit can start the table")
	var panel := Tavern.new()
	panel.bind_session(visit.session)
	var receipts: Array[Dictionary] = []
	var closes: Array[bool] = []
	panel.balance_delta_requested.connect(func(delta: int, summary: String): receipts.append({"delta": delta, "summary": summary}))
	panel.closed.connect(func(): closes.append(true))
	_viewport.add_child(panel)
	panel.open_over(room)
	await _settle()
	_check_layout(panel._modal, "tavern betting")
	_check(panel._chips.size() == 5 and panel._cash.text.contains("12,480 G")
		and panel._dealer_portrait.size == Vector2(40, 48) and panel._player_portrait.size == Vector2(40, 48),
		"table displays all five stakes, cash and pixel portraits")
	var actions := panel.find_child("GambleActions", true, false)
	_check(actions.get_children().all(func(button: Button): return _is_four_three(button) and button.size.y >= 60),
		"five blackjack actions are 4:3 touch targets")
	_tap(panel._chips[500])
	_tap(panel._deal)
	await _settle()
	_check(state.cash == 11980 and state.gamble.phase == "player" and receipts.size() == 1
		and receipts[0].delta == -500 and panel._cash.text.contains("11,980 G"),
		"bet and deal debit the core and notify the host once")
	_check(panel._player_cards.get_child_count() == 2 and panel._dealer_cards.has_node("CardBack1")
		and panel._dealer_score.text.begins_with("明牌") and panel._mode_buttons[Gamble.POKER].disabled,
		"active blackjack masks the dealer hole card and locks the game mode")
	_check_layout(panel._modal, "blackjack during play")
	_tap(panel._hit)
	await _settle()
	_check(state.gamble.player.size() == 3 and state.gamble.phase == "player" and receipts.size() == 1
		and panel._player_score.text == "19 点", "hit adds a card and updates the live total")
	_tap(panel._stand)
	await _settle()
	_check(state.gamble.phase == "settled" and state.gamble.outcome == "win" and state.cash == 12980
		and panel._dealer_score.text == "17 点" and panel._banner.text.contains("你赢了")
		and receipts.size() == 2 and receipts[1].delta == 1000 and receipts[1].summary == panel._banner.text,
		"stand reveals the dealer, credits winnings and sends the settlement receipt")
	_check_layout(panel._modal, "settled blackjack")
	if _capture and _screen == PC:
		await _shot("r8-gamble-pc.png")
	_tap(panel._stand)
	_check(receipts.size() == 2 and state.cash == 12980, "settlement cannot be applied twice")
	_tap(panel._again)
	await _settle()
	_check(not panel._deal.disabled and panel._player_cards.get_child_count() == 1
		and panel._banner.text.contains("准备发牌"), "replay returns to an empty table with the bet ready")
	_tap(panel._mode_buttons[Gamble.POKER])
	await _settle()
	_tap(panel._deal)
	await _settle()
	_check(state.gamble.game == Gamble.POKER and panel._dealer_cards.get_child_count() == 5
		and panel._dealer_cards.has_node("CardBack4") and panel._stand.text == "换牌并摊牌",
		"five-card draw keeps the entire dealer hand face down")
	for index in [0, 2, 4, 3]:
		_tap(panel._player_cards.get_node("Discard%d" % index) as Control)
	_check(panel._discards == [0, 2, 4] and panel._banner.text.contains("最多换三张"),
		"poker caps discard selection at three (%s · %s)" % [str(panel._discards), panel._banner.text])
	_check_layout(panel._modal, "poker draw")
	_tap(panel._stand)
	await _settle()
	_check(state.gamble.phase == "settled" and state.gamble.discarded.size() >= 3
		and not panel._dealer_cards.has_node("CardBack4") and receipts.size() == 4,
		"poker exchanges the selection and emits one settlement (%s · %d receipts)" % [state.gamble.phase, receipts.size()])
	_tap(panel._again)
	await _settle()
	_tap(panel._deal)
	await _settle()
	var leave := panel.find_child("Leave", true, false) as Button
	_tap(leave)
	_check(closes.is_empty() and panel._banner.text.contains("放弃本局"), "leaving during play asks the player to confirm the forfeited stake")
	_tap(leave)
	_check(closes.size() == 1 and not panel.visible and room.process_mode == Node.PROCESS_MODE_INHERIT and state.gamble.outcome == "forfeit"
		and receipts.size() == 6 and receipts.back().delta == 0, "confirmed departure settles a forfeit and closes exactly once")
	_check(receipts.reduce(func(total: int, entry: Dictionary) -> int: return total + int(entry.delta), 0)
		== state.cash - 12480, "the sum of host deltas equals the actual cash change")
	panel.queue_free()
	room.queue_free()
	await _settle()


func _test_market() -> void:
	var state := NewGame.create("joao", 0)
	state.cash = 12480
	state.rank = 4
	state.officers[state.admiral_id()].stats["知识"] = 100
	state.officers[state.admiral_id()].stats["魅力"] = 100
	var special := int(Catalog.MARKET_RULES.data.ports[0].special)
	state.ships[0].cargo[str(special)] = 14
	state.rng.haggle = 0
	var entry := Router.try_enter(state, 0, 0, 1)
	_check(entry.ok, "a real market visit can take buy and sell offers")
	var session := entry.session as MarketSession
	var room := _facility("market", "交易所", "交易所主人", "船长，今日的货价都在账簿上。")
	var market := Market.new()
	market.populate(_market_snapshot(session, state))
	market.mount_split_wings(room.left_wing_body(), room.right_wing_body())
	var requests: Array[Vector2i] = []
	market.haggle_requested.connect(func(buying: bool, id: int):
		requests.append(Vector2i(1 if buying else 0, id))
		var result := session.haggle(id, buying)
		market.set_haggle_state(int(result.get("adjustment", 0)), bool(result.get("trade_blocked", false)),
			result.message if result.ok else "")
		market.populate(_market_snapshot(session, state))
	)
	await _settle()
	_check(market._haggle.disabled and market._haggle.text == "杀价", "buy haggle starts disabled until a good is selected")
	_tap(market._row_buttons[special])
	await _settle()
	var before := session.quote_trade(special, true, 5)
	market._quantity.text = "5"
	market._quantity.text_submitted.emit("5")
	_tap(market._haggle)
	await _settle()
	var buy := session.quote_trade(special, true, 5)
	_check(requests == [Vector2i(1, special)] and buy.ok and int(buy.paid) < int(before.paid)
		and market._haggle_status.text == "议价成功：买价 -10%" and market._haggle.tooltip_text.contains("掌柜接受了议价")
		and market._confirm.text.contains(market._gold(buy.paid)),
		"buy haggle sends the selected good and immediately shows the actual discounted quote")
	room.set_notice("买入报价已更新", "success")
	await _settle()
	_check_layout(room._fac_right_panel, "discounted market checkout")
	_check(absf(room.active_art().get_global_rect().get_center().x - _screen.x / 2.0) <= 1,
		"the live trade room stays centered between both wings")
	if _capture and _screen == S23:
		if room._wing_fade and room._wing_fade.is_running():
			await room._wing_fade.finished
		await _shot("r8-haggle-market-s23u.png")
	_tap(market._tabs[Market.Page.SELL])
	await _settle()
	_tap(market._row_buttons[special])
	await _settle()
	before = session.quote_trade(special, false, 1)
	_check(market._haggle.text == "抬价" and not market._haggle.disabled and market._haggle_status.text == "尚未议价",
		"selling has independent negotiation terms")
	_tap(market._haggle)
	await _settle()
	var sale := session.quote_trade(special, false, 1)
	_check(requests == [Vector2i(1, special), Vector2i(0, special)] and sale.ok and int(sale.paid) > int(before.paid)
		and market._haggle_status.text == "议价成功：卖价 +10%" and market._confirm.text.contains(market._gold(sale.paid)),
		"sell haggle sends the sell direction and applies the model's premium")
	_check_layout(room._fac_right_panel, "premium market checkout")
	_tap(market._tabs[Market.Page.BUY])
	await _settle()
	_check(market._haggle_status.text == "议价成功：买价 -10%", "buy terms survive a trip to the sell page")
	for id in market._row_buttons:
		if id != special:
			_tap(market._row_buttons[id])
			break
	await _settle()
	state.rng.haggle = 15
	_tap(market._haggle)
	await _settle()
	_check(session.snapshot().trade_blocked and market._haggle.disabled
		and market._haggle_status.text == "掌柜生气，本趟谢绝议价", "a rejection locks haggling for the visit")
	_tap(market._tabs[Market.Page.SELL])
	await _settle()
	_tap(market._haggle)
	_check(requests.size() == 3 and market._haggle.disabled, "the lock also prevents another attempt on the sell page")
	_tap(market._tabs[Market.Page.OVERVIEW])
	await _settle()
	_check(not market._haggle.is_visible_in_tree() and not market._haggle_status.is_visible_in_tree(),
		"the market overview remains a price list")
	Router.leave(state)
	var next_visit := Router.try_enter(state, 0, 0, 1)
	market.populate(_market_snapshot(next_visit.session, state))
	_tap(market._tabs[Market.Page.BUY])
	await _settle()
	_tap(market._row_buttons[special])
	_check(next_visit.ok and not market._haggle.disabled and market._haggle_status.text == "尚未议价",
		"opening a new market visit clears the prior visit's bargain and lock")
	room.queue_free()
	await _settle()


func _market_snapshot(session: MarketSession, state: World) -> Dictionary:
	var data := session.snapshot()
	var rows: Array = data.get("prices", []).duplicate(true)
	for good: Dictionary in rows:
		good.special = good.specialty
		good.rate = good.index
	rows.sort_custom(func(first: Dictionary, second: Dictionary) -> bool: return first.special and not second.special)
	return {"balance": state.cash, "cargo_free": int(state.ships[0].hold) - World.occupied_hold(state.ships[0]),
		"goods": rows, "can_invest": int(data.get("investment_limit", 0)) > 0, "visit_id": session.visit_id}


func _test_sea() -> void:
	var game := LegacyGame.new()
	game.location = "sea"
	var map := SeaMap.new()
	map.voyage_model = game
	_viewport.add_child(map)
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := SeaCommands.new()
	var snapshot := _sea_snapshot()
	panel.populate(snapshot)
	var commands: Array[Dictionary] = []
	var closes: Array[bool] = []
	panel.command_requested.connect(func(id: String, payload: Dictionary): commands.append({"id": id, "payload": payload}))
	panel.closed.connect(func(): closes.append(true))
	_viewport.add_child(panel)
	panel.open_over(map)
	await _settle()
	var grid := panel.find_child("SeaCommandGrid", true, false) as GridContainer
	_check(grid != null and grid.columns == 3 and panel._tiles.keys() == ["lookout", "survey", "port_travel",
		"signal", "attack", "fleets", "rations", "formation", "items", "crew", "officers", "rest", "close"]
		and panel._tiles.values().all(func(button: Button): return button.is_visible_in_tree() and button.size.y >= 70),
		"the three-column sea menu shows all twelve touch-sized commands and Return")
	for id in SeaCommands.PAGES:
		if id == "close":
			continue
		_tap(panel._tiles[id])
		await _settle()
		_check(panel._page == id and panel._heading.text == SeaCommands.PAGES[id][0]
			and panel._tiles[id].theme_type_variation == "ActiveParchmentButton", "sea detail opens " + id)
		# The fleet action row can widen the decorative frame. Its controls still need to fit the screen.
		_check_layout(panel._sheet, "sea " + id, id != "fleets")
		_check(not panel._scroll.get_v_scroll_bar().visible, "sea %s fits its detail page at this size" % id)
		if id in ["lookout", "survey", "fleets"]:
			_check_detail_text(panel._scroll, panel._body, id)
	_check(commands.is_empty(), "switching detail pages has no model side effects")

	_tap(panel._tiles.lookout)
	await _settle()
	_check(_label_exists(panel._body, "里斯本") and _label_exists(panel._body, "村落")
		and _label_exists(panel._body, "舰队") and _label_exists(panel._body, "8.5 海里"), "lookout draws named targets with types and nautical distances")
	if _capture and _screen == S23:
		await _shot("r8-sea-commands-s23u.png")
	_tap_named(panel, "LookoutRefresh")
	_tap(panel._tiles.survey)
	await _settle()
	_check(_label_exists(panel._body, "北纬 38") and _label_exists(panel._body, "西经 9")
		and _label_exists(panel._body, "西北风") and _label_exists(panel._body, "浓雾"), "survey shows coordinates, bearings, wind and forecast")
	_tap_named(panel, "SurveyRefresh")
	_tap(panel._tiles.rations)
	await _settle()
	_check(_label_exists(panel._body, "预计续航 8 天"), "rations start at the authoritative endurance")
	_tap_named(panel, "Ration50")
	_check(_label_exists(panel._body, "预计续航 15 天"), "50% applies to both stocks and recalculates endurance immediately")
	_tap_named(panel, "Ration75")
	_check(_label_exists(panel._body, "预计续航 10 天"), "75% updates the projected days again")
	var water := panel.find_child("RationWater", true, false) as HSlider
	_tap_at(water.get_global_rect().get_center())
	_check(water.value < 75, "the ration slider accepts pointer input independently")
	_tap_named(panel, "ApplyRations")
	_check(commands == [
		{"id": "lookout", "payload": {}}, {"id": "survey", "payload": {}},
		{"id": "set_rations", "payload": {"food_ratio": 75, "water_ratio": int(water.value)}},
	], "lookout, survey and ration inputs emit their documented payloads")
	_tap_named(panel, "Ration100")
	_check(_label_exists(panel._body, "预计续航 8 天"), "full rations restore the initial estimate")

	_tap(panel._tiles.formation)
	await _settle()
	var start := commands.size()
	_tap_named(panel, "TransferCargo")
	_tap_named(panel, "JettisonCargo")
	var goods := panel.find_child("TransferGoods", true, false) as OptionButton
	_choose(goods, 1)
	_tap_named(panel, "TransferCargo")
	_choose(goods, 3)
	_tap_named(panel, "TransferCargo")
	_check(commands.slice(start) == [
		{"id": "transfer", "payload": {"from_idx": 0, "to_idx": 3, "cargo": {"1": 1}}},
		{"id": "jettison", "payload": {"ship_idx": 0, "good_id": 1, "quantity": 1}},
		{"id": "transfer", "payload": {"from_idx": 0, "to_idx": 3, "supplies": {"water": 1}}},
		{"id": "transfer", "payload": {"from_idx": 0, "to_idx": 3, "supplies": {"ammo": 10}}},
	], "formation emits native ship indices and transfers ammo in whole loads")
	_check((panel.find_child("JettisonCargo", true, false) as Button).disabled, "jettison is available for cargo only")

	_tap(panel._tiles.items)
	await _settle()
	start = commands.size()
	_check(_label_exists(panel._body, "青柠汁  ×2"), "the inventory shows the runtime stack quantity")
	for item: int in [43, 42, 25]:
		_tap_named(panel, "UseItem_%d" % item)
	_check(commands.slice(start) == [
		{"id": "use_sea_item", "payload": {"item": 43}},
		{"id": "use_sea_item", "payload": {"item": 42}},
		{"id": "use_sea_item", "payload": {"item": 25}},
	], "the item buttons request lime juice, storm oil and cat by ID")

	_tap(panel._tiles.fleets)
	await _settle()
	_check(_label_exists(panel._body, "西班牙") and _label_exists(panel._body, "通商")
		and _label_exists(panel._body, "塞维利亚"), "fleet view shows nationality, scouting and destination")
	start = commands.size()
	for action: String in ["InspectFleet", "greet", "trade_supply", "demand_tribute", "engage_battle"]:
		_tap_named(panel, action)
	_check(commands.slice(start).map(func(event: Dictionary) -> String: return event.id)
		== ["inspect_fleet", "negotiate_greet", "negotiate_supply", "negotiate_tribute", "negotiate_battle"]
		and commands.slice(start).all(func(event: Dictionary) -> bool: return event.payload == {"fleet_id": "merchant-2"}),
		"inspection and every negotiation action target the selected fleet")
	_choose(panel.find_child("FleetTarget", true, false) as OptionButton, 1)
	await _settle()
	_check(_label_exists(panel._body, "英格兰巡逻舰队") and (panel.find_child("greet", true, false) as Button).disabled,
		"lookout contacts remain inspectable outside negotiation range")

	_tap(panel._tiles.crew)
	await _settle()
	var navigation := panel.find_child("WatchNavigation", true, false) as HSlider
	_tap_at(navigation.get_global_rect().end - Vector2(10, navigation.size.y * 0.5))
	_tap_named(panel, "ApplyCrewWatch")
	var watch: Dictionary = commands.back().payload
	_check(commands.back().id == "set_crew_watch" and watch.ship_id == "flagship"
		and int(watch.navigation) + int(watch.lookout) + int(watch.battle) == 100
		and int(watch.navigation) > 80, "crew watch editing preserves a complete allocation")

	_tap(panel._tiles.officers)
	await _settle()
	_tap_named(panel, "ApplyOfficerPost")
	_check(commands.back() == {"id": "assign_officer", "payload": {
		"officer_id": "md_crew_069", "ship_id": "flagship", "role": "vice",
	}}, "the flagship officer page requests a supported assignment")
	_tap(panel._tiles.rest)
	await _settle()
	_choose(panel.find_child("RestDuration", true, false) as OptionButton, 2)
	_tap_named(panel, "ApplyAnchorRest")
	_check(commands.back() == {"id": "anchor_rest", "payload": {"ticks": 12}}, "anchor rest turns the selected hours into half-hour ticks")

	_tap(panel._tiles.lookout)
	panel.populate({})
	await _settle()
	_check(_label_exists(panel._body, "视野内暂无"), "an empty snapshot reports no sightings")
	panel.populate(snapshot)
	await _settle()
	_check(_label_exists(panel._body, "里斯本"), "snapshot updates refresh the open detail page")
	_tap(panel._tiles.close)
	_check(closes.size() == 1 and not panel.visible and map.process_mode == Node.PROCESS_MODE_INHERIT,
		"return to chart emits closed and restores helm input")
	panel.queue_free()
	map.queue_free()
	await _settle()


func _sea_snapshot() -> Dictionary:
	var merchant := {"kind": "fleet", "name": "塞维利亚商船队", "id": "merchant-2", "direction": 2,
		"distance_nm": 8.5, "nation_name": "西班牙", "commander_name": "安东尼奥", "commander_id": "md_crew_010",
		"ship_count": 3, "attitude": "neutral", "intent": "trade", "target_port_name": "塞维利亚"}
	return {
		"ship_name": "赫尔墨斯二号", "status": {"days_at_sea": 4, "speed_knots": 5.8}, "flagship_id": "flagship",
		"lookout": {"contacts": [
			merchant,
			{"kind": "port", "name": "里斯本", "direction": 1, "distance_nm": 32.4},
			{"kind": "village", "name": "圣维森特岬村", "direction": 3, "distance_nm": 61.7},
			{"kind": "port", "name": "塞维利亚", "direction": 2, "distance_nm": 175.0},
			{"kind": "fleet", "name": "英格兰巡逻舰队", "id": "patrol-4", "direction": 7, "distance_nm": 181.2},
		]},
		"fleets": [{"fleet_id": "merchant-2", "contact": merchant,
			"actions": ["greet", "trade_supply", "demand_tribute", "engage_battle"]}],
		"survey": {
			"instrument": {"name": "星盘"}, "coordinates": {"latitude": 38, "longitude": -9},
			"wind": {"direction": 7, "strength": 4},
			"forecast": {"condition": "fog", "confidence": 82, "warning": true, "ticks_until": 6},
		},
		"endurance": {"days": 8, "water": {"stock": 256, "percent": 100, "daily": 32, "days": 8},
			"food": {"stock": 310, "percent": 100, "daily": 32, "days": 9}},
		"ships": [
			{"id": "flagship", "index": 0, "name": "赫尔墨斯二号", "crew": 20, "watch": [60, 25, 15],
				"cargo": {"1": 14}, "supplies": {"water": 180, "food": 200, "ammo": 30}},
			{"id": "escort", "index": 3, "name": "圣加布里埃尔号", "crew": 10, "watch": [50, 30, 20],
				"supplies": {"water": 76, "food": 110}},
		],
		"cargo_names": {1: "岩盐"},
		"items": [
			{"id": 43, "name": "青柠汁", "quantity": 2, "summary": "用于应对坏血病"},
			{"id": 42, "name": "香油", "quantity": 1, "summary": "用于平息风暴"},
			{"id": 25, "name": "猫", "quantity": 1, "summary": "驱赶船上的老鼠"},
		],
		"officers": [{"id": "md_crew_069", "md_record": 69, "name": "洛克·阿莱姆克尔", "role": "vice"}],
	}


func _facility(key: String, caption: String, speaker: String, quote: String) -> Interior:
	var room := Interior.new()
	_viewport.add_child(room)
	var title := "里斯本 · " + caption
	room.set_header_status(title, "1522年5月17日 14:00 · 约翰·法雷尔", 12480, "舱 14/80", 20, 18, 20)
	room.set_facility_header("icon_" + key, title, "特产 岩盐" if key == "market" else "",
		speaker, quote, Portraits.for_facility(key))
	var stage := Stage.new()
	var setup := Choreography.facility_setup(key)
	stage.play_facility_entry(setup.room_id, "joao", setup.npc_spots)
	room.set_live_stage(stage, title)
	stage.skip_active_walk()
	room.set_wings_visible(true)
	room.set_dialogue_visible(true)
	return room


func _check_layout(scope: Control, context: String, check_frame := true) -> void:
	var bounds := scope.get_global_rect()
	var errors: Array[String] = []
	var occupied: Array[Rect2] = []
	if check_frame and not _safe.grow(1).encloses(bounds):
		errors.append("panel outside safe area %s" % bounds)
	var controls := scope.find_children("*", "Button", true, false)
	controls.append_array(scope.find_children("*", "LineEdit", true, false))
	controls.append_array(scope.find_children("*", "HSlider", true, false))
	for control: Control in controls:
		if not control.is_visible_in_tree():
			continue
		var rect := control.get_global_rect()
		var clip := bounds.intersection(_safe)
		var parent := control.get_parent()
		while parent is Control and parent != scope:
			if parent is ScrollContainer:
				clip = clip.intersection(parent.get_global_rect())
			parent = parent.get_parent()
		if not clip.grow(1).encloses(rect) or rect.size.y < 36:
			errors.append("%s at %s outside available touch area %s" % [control.name, rect, clip])
		if occupied.any(func(other: Rect2) -> bool: return other.intersects(rect.grow(-0.5))):
			errors.append("%s overlaps another control" % control.name)
		occupied.append(rect)
		if control is Button and control.theme_type_variation != "CrimsonButton":
			for color in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_disabled_color"]:
				var ink := control.get_theme_color(color)
				if ink.srgb_to_linear().get_luminance() > 0.15:
					errors.append("%s has light text in %s" % [control.name, color])
	_check(not occupied.is_empty() and errors.is_empty(), "%s touch bounds, separation and contrast %s" % [context, str(errors)])


func _label_exists(scope: Control, substring: String) -> bool:
	return scope.find_children("*", "Label", true, false).any(func(label: Label) -> bool:
		return label.is_visible_in_tree() and label.text.contains(substring)
	)


func _press_key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		_viewport.push_input(event, true)


func _check_detail_text(scroll: ScrollContainer, body: Control, page: String) -> void:
	var view := scroll.get_global_rect()
	var seen: Array[Rect2] = []
	var errors: Array[String] = []
	for label: Label in body.find_children("*", "Label", true, false):
		if not label.is_visible_in_tree():
			continue
		var font := label.get_theme_font("font")
		var text_size := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size"))
		var rect := label.get_global_rect()
		if not view.grow(1).encloses(rect) or rect.size.x + 1 < text_size.x:
			errors.append("clipped %s" % label.text)
		if seen.any(func(other: Rect2) -> bool: return other.intersects(rect.grow(-0.5))):
			errors.append("overlap %s" % label.text)
		seen.append(rect)
	_check(errors.is_empty(), "sea %s readouts fit without overlap %s" % [page, str(errors)])


func _is_four_three(control: Control) -> bool:
	return absf(control.size.x - control.size.y * 4.0 / 3.0) <= 1


func _choose(picker: OptionButton, index: int) -> void:
	picker.select(index)
	picker.item_selected.emit(index)


func _tap_named(scope: Control, node_name: String) -> void:
	_tap(scope.find_child(node_name, true, false) as Control)


func _tap(control: Control) -> void:
	if not is_instance_valid(control):
		_check(false, "touch target exists")
		return
	_tap_at(control.get_global_rect().get_center().floor())


func _tap_at(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	_viewport.push_input(motion, true)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		_viewport.push_input(event, true)


func _settle() -> void:
	for frame in 4:
		await process_frame


func _shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var pixels := _viewport.get_texture().get_image()
	var path := CAPTURE_DIR + filename
	var valid := pixels != null and not pixels.is_empty() and pixels.get_size() == _screen
	_check(valid and pixels.save_png(path) == OK, "saved GPU image " + path)


func _check(ok: bool, description: String) -> void:
	_assertions += 1
	if not ok:
		_failures += 1
	print("PASS  " if ok else "FAIL  ", "%dx%d " % [_screen.x, _screen.y], description.strip_edges())


func _finish() -> void:
	print("ASSERTIONS: ", _assertions)
	print("FAILURES: ", _failures)
	quit(1 if _failures else 0)
