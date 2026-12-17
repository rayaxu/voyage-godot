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
const Officers := preload("res://interior_ui/scripts/officer_assignment_panel.gd")
const SeaCommands := preload("res://interior_ui/scripts/sea_commands_panel.gd")
const Shore := preload("res://shore_exploration.gd")
const Duel := preload("res://joao_yard_duel.gd")
const NavalView := preload("res://naval_battle_view.gd")
const Epilogue := preload("res://epilogue_view.gd")
const APP_DATA := "f:/dsh/tools/godot-appdata-r10bot"
const LISBON := 0
const SEVILLE := 1
const BORDEAUX := 27
const NANTES := 28
const VENICE := 13
const COPENHAGEN := 34
const MADEIRA := 57
const MASSAWA := 74
const BASRA := 76
const ISTANBUL := 2
const STORM_OIL_ID := 42
const COLLECTORS := [BORDEAUX, 9, 18, 34]
const LONG_PASSAGE := 180
const SURVEY_SEA_DAYS := 125
const MIN_VOYAGE_CREW := 18
const VOYAGE_CREW := 24
const GALLEON_CREW := 70
const PURSUIT_DEPARTURES := 24
const WALL_LIMIT_MS := 2400000

var view: OpeningView
var failures := 0
var step := "startup"
var source := "voyage-catalog/opening_view.gd:201"
var finished := false
var started_at := 0
var recent_input: Array[String] = []
var opening_beats := {}
var story_scenes := {}
var ports: Array[int] = []
var checks: Array[String] = []
var trades: Array[Dictionary] = []
var bank_interest := 0
var voyage_credit := 0
var storm_oils_used := 0
var guild_jobs_completed := 0
var tavern_officer := ""
var moving_fleet := ""
var fleet_positions := {}
var last_fleet_check := -100
var visited_villages: Array[int] = []
var shore_camp_checked := false
var domingo_joined := false
var guild_reference_checked := false
var tactical_info_checked := false
var sea_rations_checked := false
var income := 0
var duels_won: Array[String] = []
var duels_lost: Array[String] = []
var battles_won: Array[String] = []
var departure_retries := 0
var sailors_hired := 0
var water_samples := 0
var land_overlaps := 0
var route_finder := Sea.SeaPursuit.new()
var chart_course: Array[Vector2i] = []
var village_ports := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	started_at = Time.get_ticks_msec()
	if OS.get_environment("APPDATA").replace("\\", "/").trim_suffix("/").to_lower() != APP_DATA:
		_fail("Use the isolated João AppData directory before starting Godot.")
		_finish(false)
		return
	root.size = Vector2i(960, 540)
	var data_dir: String = get_script().resource_path.get_base_dir().path_join("../godot-4.5.2")
	var detours: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(data_dir.path_join("ernst_village_detours.json")))
	for port: String in detours:
		for trip: Dictionary in detours[port]:
			village_ports[int(trip.id)] = int(port)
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
	if not await _bank() or not await _equipment() or not await _red_whale() or not await _shipyard():
		return false
	if not await _accept_letter():
		return false
	if not await _buy_for(SEVILLE, true) or not await _depart(15, true):
		return false
	if not await _first_helm() or not await _sail_to_port(SEVILLE):
		return false
	if not await _save_reload("foreign port with Lisbon cargo"):
		return false
	if not await _sell_cargo(true) or not await _complete_letter():
		return false
	if not await _pray_for_voyage():
		return false
	if not await _first_discoveries():
		return false
	return await _play_story_campaign()


func _opening() -> bool:
	_begin("New Game from Title", "opening_view.gd:660")
	if not _expect(view.page == "title" and view.game == null, "The fresh view must start at Title."):
		return false
	if not await _press_text(view, "新游戏"):
		return false
	var card := view.find_child("joao", true, false)
	if not await _press(_find_button(card), "João Franco captain card"):
		return false
	_begin("Confirm João's name", "opening_view.gd:771–855")
	var dialog := view.find_child("CaptainConfirmDialog", true, false)
	var entry := dialog.find_child("CaptainNameInput", true, false) as LineEdit if dialog != null else null
	if not _expect(entry != null and entry.editable and entry.text == "约翰·法雷尔" and view.page == "select",
			"The João card must open the live name confirmation with his editable default name."):
		return false
	if not await _press_named(dialog, "ConfirmCaptain"):
		return false
	var overwrite := view.find_child("ReplaceSaveDialog", true, false)
	if is_instance_valid(overwrite) and not await _press_named(overwrite, "ConfirmReplaceSave"):
		return false
	if not _expect(view.page == "play" and view.game != null and view.game.captain_id == "joao"
			and view.game.captain_name == "约翰·法雷尔" and view.game.location == "summons", "João must begin at the Lisbon summons."):
		return false
	_mark("Title → New Game → João Franco → default name confirmed → Lisbon summons")
	_visit_port(LISBON)

	_begin("Rocco's street summons and the Red Whale prologue", "opening_view.gd:1133–1230")
	var saw_rocco := false
	for turn in 30:
		if view.game.location != "summons":
			break
		var town: PortUI = view.port_ui
		if not is_instance_valid(town):
			break
		if town.is_cutscene_motion_busy():
			_key(KEY_ENTER)
			await _frames()
		elif _usable(view._town_next):
			saw_rocco = saw_rocco or view._town_speaker.text == "洛克"
			if not await _press(view._town_next, "summons dialogue"):
				return false
		else:
			await _frames()
	if not _expect(saw_rocco and view.game.location == "inn_intro", "Rocco's real street replay must lead to the Red Whale Tavern."):
		return false
	_mark("Rocco street summons played")
	if not await _drain_story():
		return false
	if not _expect(view.game.location == "street" and opening_beats.has("Lucia performance"), "Lucia's performance must lead to the Lisbon street."):
		return false
	_mark("Red Whale Tavern and Lucia's performance")
	if not await _speed_up():
		return false

	_begin("Walk to Ferrero Manor and receive Duke Leon's commission", "opening_view.gd:2027–2035; joao_opening.gd:2185–2188")
	var start_cell := view.port_ui.player_cell()
	if not await _enter(7) or not await _drain_story():
		return false
	if not _expect(view.game.location == "square" and view.game._commissioned
			and opening_beats.has_all(["Marco", "Leon", "Rocco in manor", "manor_foyer", "manor"]), "The two manor rooms must complete with Marco, the Duke, and Rocco."):
		return false
	_mark("Lisbon walk from %s, Marco foyer, red-carpet audience and Rocco" % start_cell)

	_begin("Receive the Hermes II at the shipyard", "joao_opening.gd:2189–2193")
	if not await _enter(2) or not await _drain_story():
		return false
	if not _expect(view.game._ship and view.game.sailors > 0, "The shipyard must hand over a staffed Hermes II."):
		return false
	_mark("Flagship %s and %d sailors" % [view.game.ship_name, view.game.sailors])
	if not await _leave():
		return false

	_begin("Recruit Enrico and claim the Church voyage grant", "joao_opening.gd:910–914, 2194–2198")
	if not await _enter(10) or not await _drain_story() or not await _leave() or not await _enter(10):
		return false
	var cash := view.game.balance
	if not await _press_action("accept_gift") or not _expect(view.game._enrico and view.game.balance == cash + 1000,
			"Enrico must join and the grant must credit 1,000 gold."):
		return false
	_credit(cash)
	_mark("Enrico and 1,000 gold from the Church")
	if not await _leave():
		return false

	_begin("Farewell to the Red Whale friends and nighttime visit to Mother", "opening_view.gd:1978–1984; joao_opening.gd:2207–2234")
	cash = view.game.balance
	if view.game.seville_tick < 16 and view.game.seville_tick >= 8 and not await _sleep(8):
		return false
	if not await _enter(1) or not await _drain_story():
		return false
	if not _expect(view.game._tavern_gift and view.game.balance == cash + 1000, "The tavern farewell must pay the Duke's 1,000 gold."):
		return false
	_credit(cash)
	if not await _leave() or not await _sleep(22) or not await _enter(7) or not await _drain_story():
		return false
	if not _expect(view.game._visited_mother and "银发饰" in view.game.inventory, "Mother's visit must grant the hair ornament."):
		return false
	_mark("Red Whale farewell, 1,000 gold, nighttime visit and Mother's hair ornament")
	return await _sleep(8) and await _save_reload("early Lisbon")


func _speed_up() -> bool:
	if view.fast_speed:
		return true
	return await _press_named(view, "SpeedToggleButton") \
		and _expect(view.fast_speed, "The live speed toggle must enable 2×.")


func _bank() -> bool:
	_begin("Lisbon bank deposit, monthly interest, and withdrawal", "iberian_bank_view.gd:43–87; joao_opening.gd:2417–2428, 2453–2493")
	if not await _enter(8):
		return false
	var bank := view._interior.find_child("BankCounter", true, false) as Bank
	if not _expect(bank != null, "The bank must mount its transaction counter."):
		return false
	var cash := view.game.balance
	if not await _set_number(bank.quantity.get_line_edit(), 1000) or not await _press(bank.submit, "deposit 1,000 gold"):
		return false
	if not _expect(view.game.bank_account == 1000 and view.game.balance == cash - 1000, "The deposit must transfer 1,000 gold."):
		return false
	if not await _leave():
		return false
	var month := view.game.calendar_date(view.game._bank_elapsed_days).y
	for day in 32:
		if view.game.calendar_date(view.game._bank_elapsed_days).y != month:
			break
		if not await _sleep(8):
			return false
	bank_interest = view.game.bank_account - 1000
	if not _expect(bank_interest == 30, "The account must earn exactly 30 gold at the month boundary."):
		return false
	if not await _enter(8):
		return false
	bank = view._interior.find_child("BankCounter", true, false) as Bank
	cash = view.game.balance
	if not await _press_text(view._interior, "取款") or not await _set_number(bank.quantity.get_line_edit(), 1030) \
			or not await _press(bank.submit, "withdraw 1,030 gold"):
		return false
	if not _expect(view.game.balance == cash + 1030 and view.game.bank_account == 0, "The withdrawal must clear the account and pay cash exactly."):
		return false
	income += bank_interest
	_mark("Bank deposited 1,000, credited 30 interest, and withdrew 1,030. Inn woke at 08:00.")
	return await _leave()


func _equipment() -> bool:
	_begin("Buy real equipment and equip it in the Equipment Drawer", "opening_view.gd:1428–1434, 1704–1713, 3955–3968")
	if not await _enter(9):
		return false
	var cash := view.game.balance
	if not await _press_named(view._interior, "ShopSellTile") or not await _press_named(view._port_popup, "ShopItem_outfit_sell_52") \
			or not _expect(view.game.balance == cash + 2500,
			"Selling Mother's ornament must produce 2,500 gold at the counter."):
		return false
	_credit(cash)
	var sword := Game.Outfitter.item(3)
	cash = view.game.balance
	if not await _press_named(view._interior, "ShopBuyTile") or not await _press_named(view._port_popup, "ShopItem_outfit_buy_3"):
		return false
	var details := _visible_dialog()
	if not _expect(details != null and details.ok_button_text == "确认买入", "The shop must show the purchase confirmation."):
		return false
	_key(KEY_ENTER)
	await _frames()
	if not _expect(sword.name in view.game.inventory and view.game.balance == cash - int(sword.price), "The shop must settle the displayed equipment purchase."):
		return false
	if not await _equip(str(sword.name)):
		return false
	_mark("Purchased and equipped %s for %d gold" % [sword.name, sword.price])
	var effective := Game.Outfitter.identify(view.game.equipped_weapon)
	if int(effective.id) != int(sword.id) or int(effective.detail) != int(sword.detail):
		_begin("Check the purchased weapon's identity in combat", "outfitter.gd:52–64; joao_opening.gd:4443–4454; joao_yard_duel.gd:53–59")
		_fail("The %d-gold shop entry is item %d (attack %d), but equipping its name resolves to item %d (attack %d)." % [
			sword.price, sword.id, sword.detail, effective.id, effective.detail])
	return await _leave()


func _equip(item: String) -> bool:
	if not await _command("CommandEquipmentTile"):
		return false
	var drawer := view._street_equipment
	var action: Button
	for button: Button in drawer.find_children("*", "Button", true, false):
		if button.get_meta("action_id", "") == "equip_" + item:
			action = button
			break
	if not await _press(action, "equip " + item):
		return false
	if not _expect(item in [view.game.equipped_weapon, view.game.equipped_armor], "The equipment drawer must equip " + item):
		return false
	return await _press(drawer._close_button, "close equipment drawer")


func _red_whale() -> bool:
	_begin("Speak with the waitress and sailors, treat the sailors, and play blackjack", "opening_view.gd:1408–1442; joao_opening.gd:2944–3040")
	if not await _enter(1) or not await _talk_to_npc("lucia"):
		return false
	if not _expect(view._interior._fac_npc_name.text == "露琪亚", "The waitress must respond after the player walks up to her."):
		return false
	if not await _talk_to_npc("patron"):
		return false
	var rumor := view._interior._fac_npc_quote.text
	var cash := view.game.balance
	if not await _press_action("tavern_drinks") or not await _press_action("tavern_quantity_2") \
			or not await _press_action("tavern_drink_2") or not _expect(view.game.balance == cash - 6, "Two bottles for the sailors must cost 6 gold."):
		return false
	if not await _press_action("tavern_services"):
		return false
	var sailors := view.game.sailors
	if not await _press_action("dismiss_sailors") or not await _press_action("tavern_dismiss_ship_0") \
			or not await _press_action("dismiss_sailor_1") or not _expect(view.game.sailors == sailors - 1,
				"The flagship must lose one sailor through the dismissal counter."):
		return false
	if not await _press_action("tavern_services") or not await _press_action("hire_sailors"):
		return false
	if not await _press_named(view._interior, "RecruitSailors") or not _expect(view.game.sailors == sailors,
			"Hiring at the counter must restore the crew complement."):
		return false
	if _has_action("tavern_services") and not await _press_action("tavern_services"):
		return false
	if _has_action("tavern_waitress"):
		if not await _press_action("tavern_waitress"):
			return false
		if not await _press_action("host_visit"):
			return false
		if _has_action("host_no_story") and not await _press_action("host_no_story"):
			return false
		if not await _press_action("host_leave"):
			return false
	if not await _press_named(view._interior, "TavernGambleTile"):
		return false
	var table := view._tavern_gamble_panel
	cash = view.game.balance
	if not await _press_named(table, "BlackjackMode") or not await _press_named(table, "Deal"):
		return false
	if table._round.get("phase") == "player" and not await _press_named(table, "Stand"):
		return false
	if not _expect(table._round.get("phase") == "settled", "The blackjack table must settle a real round."):
		return false
	var outcome := table._banner.text
	_credit(cash)
	if not await _press_named(table, "Leave"):
		return false
	_mark("Waitress, sailors and blackjack (%s). Sailor conversation: %s" % [outcome, rumor])
	if not await _recruit_if_available():
		return false
	return await _leave()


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


func _recruit_if_available() -> bool:
	if not tavern_officer.is_empty():
		return true
	var game := view.game
	for offer: Dictionary in game.officer_offers():
		if game.voyage_experience.navigation + game.voyage_experience.combat <= int(offer.rank) or game.balance < int(offer.wage):
			continue
		if not await _press_text(view._interior, "会见航海士"):
			return false
		var panel := view._port_popup.find_child("OfficerAssignmentPanel", true, false) as Officers
		var id := str(offer.id)
		if not await _press_named(panel, "Officer_" + id):
			return false
		for drink in 6:
			var current := game._current_officer_offer(id)
			if int(current.facility) != 1 or int(current.loyalty) > 30:
				break
			if not await _press_named(panel, "TreatOfficer"):
				return false
		if not await _press_named(panel, "InviteOfficer"):
			return false
		if game.recruit_roster.is_hired(id):
			tavern_officer = id
			_mark("Tavern officer joined: " + str(offer.name))
		if not await _press_named(panel, "CloseOfficerRoster"):
			return false
		if not tavern_officer.is_empty():
			break
	return true


func _shipyard() -> bool:
	_begin("Shipyard remodel, officer appointment, and crew allocation", "joao_opening.gd:3893–3900; interior_ui/scripts/shipyard_menu_panel.gd:180–256")
	if not await _enter(2):
		return false
	var yard := view._shipyard_panel
	var categories := yard.find_child("ShipyardMainGrid", true, false)
	var names: Array[String] = []
	for category in categories.get_children():
		names.append(str(category.name))
	if not _expect(names == ["Category_build", "Category_used", "Category_repair", "Category_sell", "Category_remodel", "Category_invest"],
			"The shipyard categories must appear in MD order."):
		return false
	if not await _press_named(yard._menu, "Category_repair") or not await _press_named(yard._menu, "Vessel_flagship") \
			or not await _press_named(yard._menu, "BackToShipyardMenu"):
		return false
	if not await _press_named(yard._menu, "Category_remodel") or not await _press_named(yard._menu, "Refit_rename"):
		return false
	var picker := yard._menu.find_child("RemodelVessel", true, false) as OptionButton
	if not _expect(picker != null and picker.selected == -1, "Remodel must ask for the vessel after the category selection.") \
			or not await _choose_option(picker, 0):
		return false
	if not _expect(yard._item_id == "flagship", "The remodel must target the selected flagship."):
		return false
	var new_name := "Hermes II R10"
	if not await _type_text(yard._name_input, new_name) or not await _press(yard._confirm, "confirm flagship rename"):
		return false
	if not _expect(view.game.ship_name == new_name, "The remodel must persist the new flagship name."):
		return false
	if not await _command("CommandOfficersTile"):
		return false
	var panel := view._port_popup.find_child("OfficerAssignmentPanel", true, false) as Officers
	var rocco := str(Game.STORY_OFFICERS.data["洛克·阿莱姆克尔"].id)
	if not await _press_named(panel, "OfficerTab0") or not await _press_named(panel, "Officer_" + rocco) \
			or not await _press_named(panel, "Appoint_vice"):
		return false
	if not _expect(view.game.crew_officer("flagship", "vice") == rocco, "The roster must appoint Rocco as vice officer."):
		return false
	if not await _press_named(panel, "CrewAllocationShortcut"):
		return false
	var allocation := view._port_popup.find_child("CrewAllocationPanel", true, false)
	var prior := view.game.crew_watch("flagship")
	var nudge: Button
	for button: Button in allocation.find_children("*", "Button", true, false):
		if button.tooltip_text.ends_with("+1 人"):
			nudge = button
			break
	if not await _press(nudge, "allocate another crew member to sailing") or not await _press_text(allocation, "应用分工"):
		return false
	if not _expect(view.game.crew_watch("flagship") != prior, "Applying crew allocation must change the recorded watches."):
		return false
	_mark("Shipyard rename, Rocco as vice officer, and crew watch %s" % [view.game.crew_watch("flagship")])
	return await _leave()


func _accept_letter() -> bool:
	_begin("Walk from the Guild door to the Guild Master and accept a delivery", "rpg_stage/rpg_stage.gd:226–249; joao_opening.gd:4603–4636")
	for day in 20:
		if not await _enter(6):
			return false
		var stage := view._live_stage
		if not _expect(is_instance_valid(stage) and stage.actor_cell("captain") == Vector2(7, 10),
				"The Guild must give the player control at (7,10).") or not await _talk_to_npc("guild_clerk"):
			return false
		if not _expect(stage.actor_cell("captain") != Vector2(7, 10), "The Guild Master must be approached on foot."):
			return false
		var chosen := ""
		var nearest := INF
		for action: Dictionary in view.game.actions():
			if not str(action.id).begins_with("guild_job_list_letter"):
				continue
			var id := str(action.id).trim_prefix("guild_job_list_")
			var offer: Dictionary = view.game._guild_listings(view.game.current_port_id()).get(id, {})
			if offer.is_empty():
				continue
			var distance := Game.Harbors.berth(SEVILLE).distance_to(Game.Harbors.berth(int(offer.port)))
			if distance < nearest:
				chosen = str(action.id)
				nearest = distance
		if not chosen.is_empty() and nearest <= 90.0:
			if not await _guild_reference() or not await _guild_action(chosen) \
					or not _expect(view.game.guild_jobs.job.get("kind") == "letter", "The Guild must accept a real letter commission."):
				return false
			_mark("Guild letter accepted for port %d" % int(view.game.guild_jobs.job.destination))
			return await _leave()
		if not await _leave() or not await _sleep(8):
			return false
	return _expect(false, "The Lisbon Guild offered no short-route letter commission over twenty ordinary visit days.")


func _complete_letter() -> bool:
	_begin("Deliver the Guild letter and collect the commission", "joao_opening.gd:4633–4636, 4741–4774")
	var job := view.game.guild_jobs.job
	var destination := int(job.destination)
	if not await _travel(destination):
		return false
	if not await _enter(6) or not await _talk_to_npc("guild_clerk") or not await _guild_action("guild_job_deliver"):
		return false
	if not _expect(view.game.guild_jobs.job.get("phase") == Game.GuildJobs.CLAIM, "The recipient must accept the delivered letter."):
		return false
	if not await _leave() or not await _travel(LISBON) or not await _enter(6) or not await _talk_to_npc("guild_clerk"):
		return false
	var cash := view.game.balance
	var fame := view.game.economy.trade_fame
	if not await _guild_action("guild_job_claim") or not _expect(view.game.guild_jobs.settled.has("letter")
			and view.game.balance > cash and view.game.economy.trade_fame > fame, "Guild settlement must pay gold and grant Trade Fame before the deadline."):
		return false
	_credit(cash)
	guild_jobs_completed += 1
	_mark("Guild letter completed (+%d gold, +%d Trade Fame)" % [view.game.balance - cash, view.game.economy.trade_fame - fame])
	return await _leave()


func _guild_reference() -> bool:
	if guild_reference_checked:
		return true
	for pair in [["GuildNationInfoTile", "NationInfoPanel"], ["GuildPortLocationTile", "PortLocationPanel"]]:
		if not await _press_named(view._interior, pair[0]):
			return false
		if not _expect(is_instance_valid(view._port_popup) and view._port_popup.name == StringName(pair[1]),
				"The Guild reference must open " + str(pair[1])) \
				or not await _press_text(view._port_popup, "返回"):
			return false
	guild_reference_checked = true
	return true


func _guild_action(id: String) -> bool:
	if not await _press_named(view._interior, "GuildJobsTile") or not await _press_action(id, view._port_popup):
		return false
	if id.begins_with("guild_job_list_") or id == "guild_job_start":
		return await _press_named(view._port_popup, "GuildJobAccept")
	return true


func _first_discoveries() -> bool:
	_begin("Bordeaux trade and legitimate sightings, camp, and village discoveries", "opening_view.gd:3005–3029, 3076–3200; adventure_fame.gd:67–175")
	if not await _buy_for(BORDEAUX) or not await _depart(15):
		return false
	_key_event(KEY_A, true)
	await _frames(66)
	_key_event(KEY_A, false)
	if not await _sea_dialogues() or not await _save_reload("at sea on the Bordeaux leg"):
		return false
	if not await _set_rations(25):
		return false
	if not await _contact_world_fleet(120) or not await _sail_to_port(BORDEAUX):
		return false
	if not await _sell_cargo() or not await _visit_tavern() or not await _repair_if_needed():
		return false
	var site: Dictionary = view.game.discoveries.VILLAGES.data[0]
	if view.game.discoveries.site_locked(site):
		_mark("Stonehenge is unavailable in this voyage's village layout")
		return await _take_expedition_credit() and await _stock_storm_oil()
	if not await _depart(15):
		return false
	if not await _contact_world_fleet(120) or not await _explore_village(130):
		return false
	if not await _sail_to_port(BORDEAUX) or not await _report_discoveries():
		return false
	return _expect(view.game.adventure_fame > 0, "The collector must grant genuine Adventure Fame.") and await _stock_storm_oil()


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


func _pray_for_voyage() -> bool:
	var game := view.game
	if game.weather_luck() >= 100 or game.balance < 1050 or not game.facility_steps().has(10) \
			or game.current_port_id() in Game.MOSQUE_PORTS:
		return true
	if not await _enter(10) or not await _drain_story():
		return false
	while game.weather_luck() < 100 and game.balance >= 1050 and _has_action("worship_donate"):
		var donation := maxi(500, ceili(game.balance / 4.0))
		var cash := game.balance
		var amount := view._interior.find_child("ChurchDonation", true, false) as SpinBox
		if not await _set_number(amount.get_line_edit() if amount != null else null, donation) \
				or not await _press_text(view._interior, "捐款") or not _expect(game.balance == cash - donation, "The Church must receive the entered donation."):
			return false
		_mark("Donated %d gold at the Church, weather luck %d" % [donation, game.weather_luck()])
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


func _buy_armor(port: int, item: int) -> bool:
	var armor := Game.Outfitter.item(item)
	if view.game.duel_armor() >= int(armor.detail) or view.game.balance < int(armor.price) + 1200:
		return true
	_begin("Prepare for duels at the outfitter", "joao_opening.gd:4563–4633")
	if not await _voyage_to(port) or not await _sleep(8) or not await _enter(9):
		return false
	if not await _buy_outfitter_item(item) or not await _leave() or not await _equip(str(armor.name)):
		return false
	_mark("Purchased and equipped " + str(armor.name))
	return true


func _take_expedition_credit() -> bool:
	if view.game.balance >= 2600 or view.game.bank_account < 0 or not view.game.facility_steps().has(8):
		return true
	_begin("Finance the expedition with the live bank loan counter", "iberian_bank_view.gd:43–87; joao_opening.gd:2406–2442")
	if not await _enter(8):
		return false
	var bank := view._interior.find_child("BankCounter", true, false) as Bank
	var credit := mini(1000, view.game.bank_limit("borrow"))
	if credit <= 0:
		return await _leave()
	var cash := view.game.balance
	if not await _press_text(view._interior, "借款") or not await _set_number(bank.quantity.get_line_edit(), credit) \
			or not await _press(bank.submit, "take expedition loan"):
		return false
	if not _expect(view.game.balance == cash + credit and view.game.bank_account == -credit,
			"Expedition credit must add exactly the quoted debt and cash."):
		return false
	voyage_credit += credit
	_mark("Bank loan funded the expedition with %d gold" % credit)
	return await _leave()


func _play_story_campaign() -> bool:
	if not await _earn_adventure_fame(2000) or not await _royal_crown():
		return false
	# Report enough for both chapters on this expedition before returning to Lisbon.
	if not await _earn_adventure_fame(Game.Massawa.FAME_REQUIRED) or not await _buy_armor(COPENHAGEN, 19) \
			or not await _catalina_pursuit():
		return false
	if not await _massawa_chapter() or not await _nagasaki_chapter():
		return false
	return await _finale_chapter()


func _earn_adventure_fame(target: int) -> bool:
	var game := view.game
	if game.adventure_fame >= target:
		return true
	_begin("Earn %d Adventure Fame through exploration and collector reports" % target, "adventure_fame.gd:67–175")
	var return_day := game._sea_days + SURVEY_SEA_DAYS
	var remaining := {}
	for site: Dictionary in game.discoveries.VILLAGES.data:
		var id := int(site.id)
		if game.discoveries.has_finding(id) or game.discoveries.site_locked(site):
			continue
		var port := _survey_harbor(site)
		if port >= 0:
			if not remaining.has(port):
				remaining[port] = []
			remaining[port].append(site)
	while not remaining.is_empty() and _fame_after_reports() < target and (target == 2000 or view.game._sea_days < return_day):
		var port := _next_survey_harbor(remaining)
		var sites: Array = remaining[port]
		remaining.erase(port)
		if not await _voyage_to(port):
			return false
		game = view.game
		for site: Dictionary in sites:
			var berth := Game.Harbors.berth(port)
			var target_pos := _village_water(site)
			if not target_pos.is_finite():
				continue
			var passage := route_finder._find_route(Vector2i(berth), Vector2i(target_pos)).size()
			if passage * 2 > 460:
				continue
			if not await _depart(-1) or not await _explore_village(int(site.id)) or not await _sail_to_port(port):
				return false
			if _fame_after_reports() >= target:
				break
		if tavern_officer.is_empty() and game.facility_steps().has(1) and not await _visit_tavern():
			return false
		if game.balance < 1800 and not game.discoveries.pending_reports().is_empty():
			if not await _report_discoveries(_closest_collector(port)):
				return false
			game = view.game
	if not game.discoveries.pending_reports().is_empty() and not await _report_discoveries(_closest_collector(game.current_port_id())):
		return false
	if view.game.adventure_fame < target:
		return await _earn_debt_fame(target)
	return true


func _earn_debt_fame(target: int) -> bool:
	_begin("Earn the remaining Adventure Fame through Venice debt commissions", "joao_opening.gd:4645–4670, 4835–4942")
	if not await _voyage_to(VENICE):
		return false
	while view.game.adventure_fame < target:
		if not await _accept_debt() or not await _start_nearby_debt():
			return false
		var pending := view.game.guild_jobs.job
		if not _expect(pending.phase == Game.GuildJobs.ACTIVE, "The bank must assign a live debtor."):
			return false
		if not await _leave() or not await _collect_debt(int(pending.borrower)) or not await _voyage_to(VENICE) or not await _enter(8):
			return false
		var game := view.game
		var fame := game.adventure_fame
		var cash := game.balance
		if not await _press_action("guild_job_claim") or not _expect(game.guild_jobs.job.is_empty(), "The bank must settle the debt commission."):
			return false
		var reward := maxi(0, game.balance - cash + int(Game.GuildJobs.TEMPLATES.debt.principal))
		income += reward
		guild_jobs_completed += 1
		_mark("Debt commission settled (+%d Adventure Fame and %d gold in fees)" % [game.adventure_fame - fame, reward])
		if not await _leave():
			return false
	return true


func _accept_debt() -> bool:
	for visit in 20:
		if not await _enter(6) or not await _talk_to_npc("guild_clerk"):
			return false
		if _has_action("guild_job_list_debt"):
			return await _guild_action("guild_job_list_debt") and await _leave()
		if not await _leave() or not await _sleep(8):
			return false
	return _expect(false, "The Venice Guild offered no debt commission over twenty visit days.")


func _start_nearby_debt() -> bool:
	var game := view.game
	var berth := Vector2i(Game.Harbors.berth(VENICE))
	for visit in 24:
		if not await _enter(8):
			return false
		var terms := game._guild_terms(game.guild_jobs.job)
		var port := int(terms.get("destination", -1))
		if port >= 0 and _has_action("guild_job_start"):
			var distance := route_finder._find_route(berth, Vector2i(Game.Harbors.berth(port))).size()
			if port == VENICE or (distance > 0 and distance <= (180 if visit < 12 else 260)):
				return await _press_action("guild_job_start") and await _press_named(view._port_popup, "GuildJobAccept")
		if not await _leave() or not await _sleep(8):
			return false
	return _expect(false, "The bank offered no debt collection within a practical round trip.")


func _collect_debt(record: int) -> bool:
	var game := view.game
	for visit in 40:
		var borrower := game.recruit_roster.officer_whereabouts(record)
		var port := int(borrower.get("port", -1))
		if port >= 0:
			if not await _voyage_to(port) or not await _enter(int(borrower.facility)) or not await _drain_story():
				return false
			game = view.game
			if _has_action("guild_job_deliver"):
				return await _press_action("guild_job_deliver") \
					and _expect(game.guild_jobs.job.phase == Game.GuildJobs.CLAIM, "The debtor must hand over the principal.") \
					and await _leave()
			if Game._room_slot(game.location, game.seville_slot) == int(borrower.facility) and not await _leave():
				return false
		if not await _sleep(8):
			return false
	return _expect(false, "The debtor did not appear at a reachable counter.")


func _fame_after_reports() -> int:
	var game := view.game
	var total := game.adventure_fame
	for report: Dictionary in game.discoveries.pending_reports():
		var site: Dictionary = game.discoveries.VILLAGES.data[int(report.id) - game.discoveries.FIRST_VILLAGE_ID]
		total += 1500 if int(site.importance) == 100 else 8 * int(site.importance)
	return total


func _survey_harbor(site: Dictionary) -> int:
	var game := view.game
	var preferred := int(village_ports.get(int(site.id), -1))
	if preferred >= 0 and not game.discoveries.site_locked(Sea.PORTS.data[preferred]):
		return preferred
	var point := Vector2(site.x, site.y)
	var best := -1
	var distance := 205.0
	for port: int in Game.TOWN_IDS.values():
		var gap := _world_distance(point, Game.Harbors.berth(port))
		if gap < distance and not game.discoveries.site_locked(Sea.PORTS.data[port]):
			best = port
			distance = gap
	return best


func _next_survey_harbor(remaining: Dictionary) -> int:
	var origin := Game.Harbors.berth(view.game.current_port_id())
	var best := -1
	var best_cost := INF
	for port: int in remaining:
		var cost := _world_distance(origin, Game.Harbors.berth(port)) / sqrt(remaining[port].size())
		if cost < best_cost:
			best = port
			best_cost = cost
	return best


func _closest_collector(from_port: int) -> int:
	var from := Game.Harbors.berth(from_port)
	var closest := BORDEAUX
	var distance := INF
	for port in COLLECTORS:
		if from == Game.Harbors.berth(port):
			return port
		var gap := route_finder._find_route(Vector2i(from), Vector2i(Game.Harbors.berth(port))).size()
		if gap > 0 and gap < distance:
			distance = gap
			closest = port
	return closest


func _voyage_to(destination: int) -> bool:
	if not view.game.is_at_sea():
		var from := view.game.current_port_id()
		var from_america := view.game.finale.is_south_port(from)
		var to_america := view.game.finale.is_south_port(destination)
		var east_to_america := to_america and not from_america and Game.Harbors.berth(from).x >= 500.0
		var america_to_east := from_america and not to_america and Game.Harbors.berth(destination).x >= 500.0
		if (east_to_america or america_to_east) and not await _voyage_to(MADEIRA):
			return false
	if view.game.is_at_sea():
		var origin := view.sea.ship_position()
		var route := route_finder._find_route(Vector2i(origin.floor()), Vector2i(Game.Harbors.berth(destination)))
		if route.size() <= LONG_PASSAGE:
			return await _sail_to_port(destination)
		var stop := _supply_stop(origin, destination, route, [])
		if not await _sail_to_port(stop):
			return false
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
		if not await _travel(next, -1 if route.size() > LONG_PASSAGE else 30):
			return false
	return _expect(false, "Too many real resupply stops en route to port %d." % destination)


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


func _royal_crown() -> bool:
	if not await _buy_armor(NANTES, 17) or not await _voyage_to(BORDEAUX):
		return false
	_begin("Quietly learn the missing-prince rumor in Bordeaux", "joao_opening.gd:915–919, 2219–2225")
	if not await _enter(3) or not await _leave() or not await _sleep(8) or not await _story_room(BORDEAUX, 1):
		return false
	if not _expect(view.game.tavern_seen, "The licensed daytime tavern visit must reveal the missing prince after Domingo and 2,000 discovered fame."):
		return false
	_begin("Play the Bordeaux yard duel and rescue the prince", "joao_crown_story.gd:31–46, 70–98")
	if not await _story_room(BORDEAUX, 2) or not _expect(view.game.crown.stage == 1, "The yard rescue must advance the Royal Crown story."):
		return false
	if not await _story_room(BORDEAUX, 3) or not _expect(view.game.crown.stage == 2, "The port office must reveal the prince's identity."):
		return false
	_begin("Lisbon manor duel, palace trial, and Royal Crown farewell", "joao_crown_story.gd:39–46, 103–119")
	if not await _story_room(LISBON, 7) or not _expect(view.game.crown.stage == 3, "The Lisbon manor duel must open the palace trial."):
		return false
	if not await _story_room(LISBON, 5) or not _expect(view.game.crown.stage == 4, "The trial must acquit João."):
		return false
	if not await _story_room(LISBON, 7) or not _expect(view.game.crown.stage == 5, "Choosing to continue sailing must complete the reward scene."):
		return false
	if not await _story_room(LISBON, 3) or not _expect(view.game.crown.stage == 6, "The pier farewell must complete the Crown chapter."):
		return false
	if "波刃剑" in view.game.inventory and not await _equip("波刃剑"):
		return false
	_mark("Royal Crown completed, prince rescued, and Lisbon trial resolved")
	return true


func _catalina_pursuit() -> bool:
	# Bordeaux's ambush can occur at the shipyard during its ordinary hours.
	if not await _voyage_to(BORDEAUX):
		return false
	_begin("Unlock Catalina's first pursuit rumor", "joao_opening.gd:910–924, 2278–2307; joao_pursuit.gd:128–145")
	if not await _story_room(BORDEAUX, 3):
		return false
	if not _expect(view.game.pursuit.stage == 2, "The qualifying Bordeaux entry must unlock the tavern rumor."):
		return false
	if not await _sleep(8) or not await _story_room(BORDEAUX, 1):
		return false
	if not _expect(view.game.pursuit.stage == 3, "The open tavern never started the first pursuit rumor despite stage 2 and at least 8,000 Adventure Fame."):
		return false
	if not await _story_room(BORDEAUX, 2):
		return false
	if not _expect(view.game.pursuit.stage == 4, "The first ambush must advance the pursuit.") \
			or not await _story_room(BORDEAUX, 3) or not await _voyage_to(LISBON):
		return false
	if not await _story_room(LISBON, 1):
		return false
	var ambush_slot := 2 if Game.Seville.is_open(2, view.game.seville_tick) else 4
	if not await _story_room(LISBON, ambush_slot) or not await _story_room(LISBON, 3):
		return false
	if not await _voyage_to(SEVILLE) or not await _story_room(SEVILLE, 3):
		return false
	for attempt in PURSUIT_DEPARTURES:
		if not await _depart(15):
			return false
		var cash := view.game.balance
		if not await _resolve_story(true):
			return false
		if view.game.pursuit.stage == 14:
			_credit(cash)
			_mark("Catalina pursuit complete")
			return true
		if not _expect(view.game.voyage_lost, "Catalina's duel must produce the pursuit aftermath or the defeat screen.") \
				or not await _recover_departure():
			return false
	return _expect(false, "Catalina defeated João on %d departures." % PURSUIT_DEPARTURES)


func _massawa_chapter() -> bool:
	_begin("Follow Al's request, tavern leads, and the Massawa audiences", "joao_massawa.gd:348–429, 481–515; joao_opening.gd:2263–2276")
	if not await _story_room(SEVILLE, 1) or not await _story_room(LISBON, 1):
		return false
	if not await _story_room(BASRA, 1) or not await _story_room(ISTANBUL, 1) or not await _story_room(ISTANBUL, 4):
		return false
	if not await _earn_adventure_fame(Game.Massawa.FAME_REQUIRED):
		return false
	if not await _voyage_to(MASSAWA):
		return false
	if view.game.massawa.stage == Game.Massawa.AL_TIP and not view.game.massawa.al_tip_armed:
		# Supply stops reset the consecutive sea-day requirement. An anchored
		# watch outside Massawa can finish the required passage before docking.
		if not await _depart(30):
			return false
		var sea_days := view.game._sea_days
		for frame in 2000:
			if not await _sea_dialogues():
				return false
			if view.game._sea_days - sea_days >= Game.Massawa.SEA_DAYS_REQUIRED:
				break
			await process_frame
		if not _expect(view.game._sea_days - sea_days >= Game.Massawa.SEA_DAYS_REQUIRED,
				"Waiting at anchor must cover the remaining days for Al's tip.") or not await _sail_to_port(MASSAWA):
			return false
	if not await _story_room(MASSAWA, 3) or not await _story_room(MASSAWA, 1) or not await _story_room(MASSAWA, 10) \
			or not await _story_room(MASSAWA, 7) or not await _story_room(MASSAWA, 7):
		return false
	if not _expect(view.game.massawa.stage == Game.Massawa.PIETRO_REQUEST, "Massawa must send João back to the Lisbon manor for Pietro."):
		return false
	if not await _story_room(LISBON, 7) or not await _story_room(MASSAWA, 7):
		return false
	for night in 48:
		if view.game.massawa.stage != Game.Massawa.RETURN_AUDIENCE:
			break
		if not await _sleep(8):
			return false
		var date := view.game.calendar_date(view.game._bank_elapsed_days)
		if view.game.massawa.month_index(date.x, date.y) > view.game.massawa.massawa_return_month and date.z >= 11:
			if not await _story_room(MASSAWA, 7):
				return false
	if not await _story_room(MASSAWA, 1) or not await _story_room(MASSAWA, 7) or not await _story_room(MASSAWA, 3):
		return false
	if not await _depart(30):
		return false
	for wave in 2:
		if not await _mission_contact() or not await _resolve_story():
			return false
		if not _expect(view.game.massawa.battles_completed == wave + 1, "The Massawa wave must advance through its live orders."):
			return false
		_mark("Resolved Massawa wave %d through the story's maneuver and retreat orders" % (wave + 1))
	if not await _story_room(MASSAWA, 3) or not await _story_room(MASSAWA, 7) or not await _story_room(MASSAWA, 3):
		return false
	return _expect(view.game.massawa.stage == Game.Massawa.COMPLETE, "Massawa must complete after the two waves, delivery, coronation, and farewell.")


func _nagasaki_chapter() -> bool:
	if not await _earn_adventure_fame(Game.Nagasaki.FAME_REQUIRED):
		return false
	_begin("Enrico's request, unlocked Japan crossing, and Nagasaki farewell", "joao_nagasaki.gd:80–107, 127–147")
	var request_port := clampi(view.game.current_port_id(), SEVILLE, Game.Nagasaki.LAST_REQUEST_PORT)
	if not view.game.nagasaki.is_japan_unlocked() and not await _story_room(request_port, 1):
		return false
	if not _expect(view.game.nagasaki.is_japan_unlocked(), "Enrico's foreign tavern request must unlock Japan."):
		return false
	if not await _story_room(Game.Nagasaki.NAGASAKI, 1) or not await _story_room(Game.Nagasaki.NAGASAKI, 3):
		return false
	if not _expect(view.game.nagasaki.stage == Game.Nagasaki.COMPLETE and not view.game._enrico, "Nagasaki's port office must finish Enrico's farewell."):
		return false
	_mark("Nagasaki chapter complete")
	return true


func _finale_chapter() -> bool:
	if not await _earn_adventure_fame(Game.Finale.FAME_REQUIRED) or not await _buy_armor(COPENHAGEN, 19) \
			or not await _prepare_finale_flagship():
		return false
	_begin("Deliver the Lisbon Guild letter, reunite in Sakai, and rescue Lucia", "joao_finale.gd:288–326, 447–523")
	if not await _story_room(LISBON, 3) or not await _story_room(LISBON, 6) or not await _story_room(Game.Finale.SAKAI, 7):
		return false
	if not _expect(view.game.finale.stage == Game.Finale.SOUTH_AMERICA, "The Guild letter and Sakai reunion must open the South America chapter."):
		return false
	var port := 56
	if not await _voyage_to(port):
		return false
	for attempt in 120:
		if view.game.finale.south_visits >= 2:
			break
		if not await _sleep(8):
			return false
		if view.game.finale.south_visits >= 2:
			break
		if not await _story_room(port, 0):
			return false
	if not _expect(view.game.finale.south_visits >= 2, "The daytime street-chase event did not occur after 120 valid attempts."):
		return false
	if not await _story_room(port, 1) or not await _repair_if_needed() or not await _story_room(port, 3):
		return false
	# The passage from the rendezvous to Martinez can exceed thirty sea days.
	if not await _command("CommandWaitTile") or not await _depart(-1):
		return false
	if not await _mission_contact() or not await _mission_contact():
		return false
	if not _expect(view.game.finale.stage == Game.Finale.RETURN_LISBON, "Martinez's fleet must be defeated before the final return."):
		return false
	if not await _story_room(LISBON, 7):
		return false
	_begin("Verify João's real EpilogueView", "opening_view.gd:891–915; epilogue_view.gd:16–28, 49–68")
	var epilogue := view._epilogue as Epilogue
	if not _expect(view.game.finale.is_complete() and is_instance_valid(epilogue) and epilogue.is_visible_in_tree()
			and epilogue.captain == "joao" and epilogue.picture.texture != null and epilogue.size.x > 0 and epilogue.size.y > 0,
			"The completed finale must mount João's visible epilogue artwork."):
		return false
	if not await _press_text(view, "跳至下一幕") or not _expect(epilogue.phase == 1 and epilogue.caption.visible,
			"The epilogue must display the second chapter through its live skip button."):
		return false
	_mark("João's ending and epilogue reached")
	_expect(not tavern_officer.is_empty() and not moving_fleet.is_empty() and domingo_joined and shore_camp_checked
		and guild_jobs_completed > 0 and checks.size() == 3 and land_overlaps == 0,
		"The epilogue run must also cover the required save, economy, coastal, and recruitment milestones.")
	return true


func _prepare_finale_flagship() -> bool:
	_begin("Order, arm, and crew a galleon for the Martinez battle", "shipyard.gd:109–164; joao_opening.gd:4072–4156")
	if not await _voyage_to(SEVILLE) or not await _enter(2):
		return false
	var game := view.game
	var yard := view._shipyard_panel
	var escorts_before := game.fleet_prizes.size()
	if not await _press_named(yard._menu, "Category_build") or not await _press_named(yard._menu, "Vessel_md_ship_10") \
			or not await _press(yard._confirm, "commission a galleon"):
		return false
	if not await _press(yard._confirm, "wait for the galleon to be built") \
			or not await _press(yard._confirm, "collect the completed galleon"):
		return false
	if not _expect(game.fleet_prizes.size() == escorts_before + 1 and game.fleet_prizes.back().type == "md_ship_10",
			"The completed galleon must join the fleet."):
		return false
	var galleon_id := str(game.fleet_prizes.back().id)
	if not await _press_named(yard._menu, "BackToShipyardMenu") or not await _press_named(yard._menu, "Category_sell") \
			or not await _press_named(yard._menu, "Vessel_flagship"):
		return false
	var picker := yard._option
	var successor := -1
	if is_instance_valid(picker):
		for index in picker.item_count:
			if picker.get_item_metadata(index).id == galleon_id:
				successor = index
				break
	if not _expect(successor >= 0, "The completed galleon must be offered as a flagship successor.") \
			or not await _choose_option(picker, successor) or not await _press(yard._confirm, "hand the flagship over to the galleon"):
		return false
	if not _expect(game.fleet_yard_roster()[0].type == "md_ship_10"
			and not game.fleet_prizes.any(func(ship: Dictionary) -> bool: return ship.id == galleon_id),
			"The galleon must take over as flagship."):
		return false
	_mark("Commissioned a galleon in Seville and sold the remodeled Hermes II")
	if not await _leave() or not await _hire_flagship_crew(GALLEON_CREW) or not await _select_flagship_refit("arm"):
		return false
	yard = view._shipyard_panel
	var cannons := yard._detail.find_child("ShipyardAmount_first", true, false) as LineEdit
	if not await _choose_option(yard._option, 0) or not await _set_number(cannons, 70) \
			or not await _press(yard._confirm, "install seventy cannons"):
		return false
	if not _expect(game.fleet_yard_roster()[0].guns == 70, "The flagship must mount the paid cannon refit."):
		return false
	if not await _leave() or not await _fit_figurehead() or not await _enter(3):
		return false
	var counter := _supply_counter()
	if not _expect(counter != null, "The Port Office must supply the galleon with ammunition.") \
			or not await _set_number(counter.quantity, 12) or not await _press(counter._buttons.ammo, "load ammunition"):
		return false
	_mark("Remodeled and provisioned the galleon with 70 cannons, 70 hands, and 12 loads of ammunition")
	return _expect(game.fleet_yard_roster()[0].ammo >= 12, "The galleon must carry the bought ammunition.") and await _leave()


func _hire_flagship_crew(required: int, reserve := 0) -> bool:
	return await _hire_crew(required, reserve)


func _hire_crew(required: int, reserve := 0, vessel := 0) -> bool:
	var game := view.game
	var before := game.sailors if vessel == 0 else int(game.fleet_prizes[vessel - 1].staff)
	if before >= required or game.balance <= reserve or not game.facility_steps().has(1):
		return true
	if game.at_supply_pier() and not await _leave():
		return false
	_begin("Hire a fresh watch at the tavern", "opening_view.gd:3241–3274; joao_opening.gd:3099–3121")
	if not await _enter(1) or not await _resolve_story():
		return false
	# A story scene can return João to the street before the tavern services open.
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


func _story_room(port: int, slot: int) -> bool:
	if not await _voyage_to(port) or not await _enter(slot):
		return false
	if slot == 6 and view.game._story_quiet() and not await _talk_to_npc("guild_clerk"):
		return false
	if _has_action("massawa_audience") and not await _press_action("massawa_audience"):
		return false
	if not await _resolve_story():
		return false
	if view.game.finale.is_complete() or view.game.is_at_sea():
		return true
	if Game._room_slot(view.game.location, view.game.seville_slot) == slot:
		return await _leave()
	return true


func _mission_contact() -> bool:
	_begin("Sail into the chapter fleet's contact zone", "lisbon_sea.gd:25–34, 359–365; opening_view.gd:3335–3358")
	if not _expect(view.game.is_at_sea(), "A chapter fleet encounter requires real sailing."):
		return false
	var target := view.sea.defense_target()
	if not _expect(target.is_finite(), "The sea view did not expose the chapter fleet station.") \
			or not await _sail_to_water(target, 1.5):
		return false
	if not _expect(view.sea.can_engage(), "The chapter fleet must be in contact range.") or not await _command("CommandSeaTile"):
		return false
	var orders := view._sea_commands_panel
	var page := "Command_signal" if view.sea.mission_fleet_id == 15 else "Command_attack"
	if not await _press_named(orders, page) or not await _press_named(orders, "MissionFleetContact"):
		return false
	if view.game.massawa.stage == Game.Massawa.BATTLE:
		# Stop at the real Massawa tactical prompt so the available actions can be audited.
		return await _drain_story(func() -> bool: return view.game.massawa.is_battle())
	return await _resolve_story()


func _resolve_story(allow_departure_recovery := false) -> bool:
	for segment in 16:
		if not await _drain_story():
			return false
		var game := view.game
		var duel: Duel
		var screen := ""
		if game.crown.in_duel():
			duel = game.crown.duel
			screen = "CrownDuel"
		elif game.pursuit.in_duel():
			duel = game.pursuit.duel
			screen = "CatalinaDuel"
		elif game.finale.is_duel():
			duel = game.finale.duel
			screen = "RudolfDuel"
		if duel != null:
			if not await _play_duel(duel, screen):
				return false
		elif game.naval != null or game.fleet_battle != null:
			if not await _play_naval():
				return false
		else:
			return _expect(allow_departure_recovery or not game.voyage_lost, "A story sequence ended the voyage in defeat.")
	return _expect(false, "The story continued restarting the same encounter after 16 segments.")


func _play_duel(duel: Duel, screen: String) -> bool:
	var name := str(duel.snapshot().opponent_name)
	for exchange in Duel.EXCHANGES:
		var state := duel.snapshot()
		if not str(state.result).is_empty():
			break
		var duel_view := view.find_child(screen, true, false)
		if not await _play_card(duel_view, state):
			return false
	var result := str(duel.snapshot().result)
	if result == "win":
		duels_won.append(name)
		_mark("Won %s duel against %s" % [screen, name])
		return true
	if result == "draw" and screen == "CatalinaDuel":
		_mark("Catalina duel drew. Continue through the authorized maneuver and rematch.")
		return true
	if result == "loss":
		duels_lost.append(name)
		_mark("Lost %s duel against %s" % [screen, name])
		return true
	return _expect(false, "%s duel against %s ended in %s." % [screen, name, result])


func _play_card(screen: Node, state: Dictionary) -> bool:
	var item := Game.Outfitter.identify(view.game.equipped_weapon)
	var family := int(item.get("kind", 0))
	var opponent: Dictionary = {"catalina": Duel.CATALINA, "hayreddin": Duel.HAYREDDIN}.get(state.opponent_name, Duel.ANTONIO)
	var attacks: bool = state.phase == "attack"
	var thresholds: Array = Duel.NPC_DEFENSE[int(opponent.armor) / 20] if attacks else Duel.NPC_ATTACK[int(opponent.family)]
	var odds := [float(thresholds[0]), float(thresholds[1] - thresholds[0] + 1), float(9 - thresholds[1])]
	var best := -INF
	var choice := -1
	for index in state.cards.size():
		var card: Dictionary = state.cards[index]
		var score := 0.0
		var type := (Duel.ATTACK_NAMES if attacks else Duel.DEFENSE_NAMES).find(card.action)
		for enemy_type in odds.size():
			var effect: int = Duel.DEFENSE_EFFECT[type][enemy_type] if attacks else Duel.DEFENSE_EFFECT[enemy_type][type]
			if effect == 4:
				continue
			if attacks:
				var power: int = Duel.WEAPON_POWER[family][type]
				score += odds[enemy_type] * (8.0 + float(card.value)) * (3.0 + power) / effect
			else:
				var power: int = Duel.WEAPON_POWER[int(opponent.family)][enemy_type]
				score -= odds[enemy_type] * (3.0 + power) / (effect * (8.0 + float(card.value)))
		if score > best:
			best = score
			choice = index
	return await _press_named(screen, "Card%d" % (choice + 1))


func _play_naval() -> bool:
	var battle := view.game.naval if view.game.naval != null else view.game.fleet_battle
	var node_name := "MartinezBattle" if view.game.naval != null else "FleetBattle"
	var cash := view.game.balance
	for turn in 220:
		var state := battle.snapshot()
		var screen := view.find_child(node_name, true, false) as NavalView
		if str(state.result) == "win":
			battles_won.append(node_name)
			_credit(cash)
			_mark("Won " + node_name)
			return not is_instance_valid(screen) or await _press_named(screen, "fleet_finish")
		if not _expect(str(state.result).is_empty(), "The live tactical battle ended in " + str(state.result)):
			return false
		if not state.duel.is_empty():
			if not await _play_card(screen, state.duel):
				return false
			continue
		if not tactical_info_checked:
			if not await _press_named(screen, "InformationTab") or not await _press_named(screen, "EnemyFleetTab") \
					or not await _press_named(screen, "CloseBattleInfo"):
				return false
			tactical_info_checked = true
			_mark("Naval fleet information viewed through the live tactical menu")
		var chosen := "hold"
		var score := INF
		for action: Dictionary in state.actions:
			var id := str(action.id)
			if id in ["accept_challenge", "challenge_flagship"]:
				chosen = id
				break
			if id in ["fire", "fire_0"] or (node_name != "MartinezBattle" and id in ["board", "board_0"]):
				chosen = id
				break
			if node_name == "MartinezBattle" and id == "move_north" and Vector2i(state.player.cell) == Vector2i(7, 9):
				chosen = id
				break
			if id.begins_with("head_") and chosen == "hold":
				chosen = id
			if action.has("cell") and not (node_name == "MartinezBattle" \
					and Vector2(state.player.cell).distance_squared_to(Vector2(state.enemy.cell)) <= 2.0):
				var distance := Vector2(action.cell).distance_squared_to(Vector2(state.enemy.cell))
				if distance < score:
					score = distance
					chosen = id
		if not await _naval_order(screen, state.actions, chosen):
			return false
	return _expect(false, "The live naval battle did not resolve after 220 tactical inputs.")


func _naval_order(screen: NavalView, actions: Array, id: String) -> bool:
	var option: Dictionary = {}
	for action: Dictionary in actions:
		if action.id == id:
			option = action
			break
	if not _expect(not option.is_empty(), "The battle does not offer tactical action " + id):
		return false
	var page := screen._page_for(option)
	if screen._command_page != page and not await _press_named(screen, str(NavalView.COMMAND_TAB_NAMES[page])):
		return false
	return await _press_named(screen._order_grids[page], id)


func _visit_tavern() -> bool:
	if not await _enter(1) or not await _drain_story():
		return false
	if Game._room_slot(view.game.location, view.game.seville_slot) != 1:
		return true
	return await _recruit_if_available() and await _leave()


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


func _contact_world_fleet(wait_frames: int) -> bool:
	if not moving_fleet.is_empty():
		return true
	_begin("Lookout, live fleet movement, and negotiation", "opening_view.gd:2677–2741; interior_ui/scripts/sea_commands_panel.gd:260–276, 493–553")
	for frame in wait_frames:
		if view.game.voyage_lost or not await _sea_dialogues():
			return false
		if not _usable(view.sea._fleet_button) or view.sea.dialogue_paused:
			await process_frame
			continue
		last_fleet_check = view.game._bank_elapsed_days * 48 + view.game.seville_tick
		if not await _press(view._sea_watch_button, "open Lookout"):
			return false
		var commands := view._sea_commands_panel
		if not await _press_named(commands, "LookoutRefresh") or not await _press_named(commands, "Command_fleets"):
			return false
		var picker := commands.find_child("FleetTarget", true, false) as OptionButton
		if picker != null:
			var eligible := -1
			for i in picker.item_count:
				var candidate: Dictionary = picker.get_item_metadata(i)
				if "greet" in candidate.get("actions", []):
					eligible = i
					break
			if eligible >= 0:
				var ship_name := picker.get_item_text(eligible)
				var fleet: Dictionary = picker.get_item_metadata(eligible)
				if not await _choose_option(picker, eligible) or not await _press_named(commands, "InspectFleet") \
						or not await _press_named(commands, "greet"):
					return false
				var receipt := commands._receipt.text
				if not _expect(not receipt.is_empty(), "Negotiation with the nearby world fleet must return a receipt."):
					return false
				var id := str(fleet.id)
				var position: Variant = fleet.get("position")
				if fleet_positions.has(id) and fleet_positions[id] != position:
					moving_fleet = id
					_mark("Lookout, scout, and greet moving %s (%s) from %s to %s: %s" % [
						ship_name, id, fleet_positions[id], position, receipt])
				elif position != null:
					fleet_positions[id] = position
					_mark("Lookout, scout, and greet %s (%s) at %s: %s" % [ship_name, id, position, receipt])
		if not await _press_named(commands, "Command_close"):
			return false
		if not moving_fleet.is_empty():
			break
		await _frames(8)
	return true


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


func _explore_village(id: int) -> bool:
	_begin("Sail to and explore village %d" % id, "lisbon_sea.gd:376–380, 459–479; opening_view.gd:3103–3106, 3166–3201")
	var site: Dictionary = view.game.discoveries.VILLAGES.data[id - view.game.discoveries.FIRST_VILLAGE_ID]
	if view.game.discoveries.site_locked(site) or view.game.discoveries.has_finding(id):
		return true
	var target := _village_water(site)
	if not _expect(target.is_finite(), "Village %d has no reachable hull anchor." % id) or not await _sail_to_water(target):
		return false
	if not await _shore_camp():
		return false
	if not _expect(view.sea.nearby_village == id, "The real sailing viewport must offer the target village."):
		return false
	var land := view.sea._village_button if _usable(view.sea._village_button) else view.sea._dock_button
	if not await _press(land, "visit village " + str(id)):
		return false
	if not _expect(view.game.discoveries.village_id == id, "The village visit must open from the chart landing action."):
		return false
	visited_villages.append(id)
	for attempt in 14:
		if not await _press_text(view._village_panel, "探索"):
			return false
		if view.game.discoveries.has_finding(id):
			break
		if not await _press_text(view._village_panel, "款待村民", true):
			return false
	if not _expect(view.game.discoveries.has_finding(id), "Exploration and hospitality did not yield a recorded finding."):
		return false
	_mark("Explored village %d, found %s" % [id, site.finding])
	var leave := _find_button(view._village_panel, "返回船上")
	if _usable(leave) and not root.get_visible_rect().has_point(_point(leave)):
		_trace("Use Tab and Enter to return from the village")
		for tab in 70:
			_key(KEY_TAB)
			if root.gui_get_focus_owner() == leave:
				_key(KEY_ENTER)
				await _frames()
				return _expect(view.game.discoveries.village_id < 0, "Keyboard activation did not leave the village.")
		return _expect(false, "The offscreen village exit could not be activated with the normal Tab/Enter controls.")
	return await _press(leave, "返回船上")


func _village_water(site: Dictionary) -> Vector2:
	var terrain := Sea.Terrain.new()
	var center := Vector2i(int(site.x), int(site.y))
	var start: Vector2 = view.sea.ship_position() if view.game.is_at_sea() else Game.Harbors.berth(view.game.current_port_id())
	var best := Vector2.INF
	var best_distance := INF
	for y in range(-2, 3):
		for x in range(-2, 3):
			var cell := center + Vector2i(x, y)
			if not terrain.is_water(cell):
				continue
			var point := Vector2(cell)
			var distance := _world_distance(start, point)
			if distance < best_distance and not Sea.SeaPursuit.new()._find_route(Vector2i(start.floor()), cell).is_empty():
				best = point
				best_distance = distance
	return best


func _shore_camp() -> bool:
	if shore_camp_checked:
		return true
	var button := view._sea_shore_button
	if not await _press(button, "shore exploration menu"):
		return false
	var camp := view.sea.get_node_or_null("ShoreCamp") as Shore
	if not await _press_text(camp, "选择上岸地点"):
		return false
	for direction: String in Shore.DIRECTIONS:
		if _find_button(camp, direction) == null:
			continue
		if not await _press_text(camp, direction) or not await _press_text(camp, "探索海岸"):
			return false
		if _find_button(camp, "返回营地") != null and not await _press_text(camp, "返回营地"):
			return false
		shore_camp_checked = view.game.camp_cell != Game.NO_CAMP
		if shore_camp_checked:
			_mark("Shore camp and coastal search through the live shore controls")
		return await _press_text(camp, "出航")
	return await _press_text(camp, "返回船上")


func _report_discoveries(collector := BORDEAUX) -> bool:
	if view.game.discoveries.pending_reports().is_empty():
		return true
	_begin("Report discoveries to a real patron", "adventure_fame.gd:147–175; joao_opening.gd:1244–1248, 2253–2258")
	if not await _voyage_to(collector) or not await _enter(7) or not await _drain_story():
		return false
	if _has_action("sign_collector") and not await _press_action("sign_collector"):
		return false
	for finding: Dictionary in view.game.discoveries.pending_reports():
		var cash := view.game.balance
		if not await _press_action("report_%d" % int(finding.id)):
			return false
		_credit(cash)
		_mark("Collector paid %d gold for %s" % [view.game.balance - cash, finding.finding])
	return await _leave() and await _pray_for_voyage() and await _fit_figurehead()


func _buy_for(destination: int, haggle := false) -> bool:
	_begin("Buy export cargo for port %d" % destination, "opening_view.gd:514–598; interior_ui/scripts/market_panel.gd:238–347")
	if not await _enter(0):
		return false
	var game := view.game
	var best: Dictionary = {}
	var best_net := -INF
	var destination_state := game.economy.port_state(destination)
	for row: Dictionary in game.market_buy_rows():
		var profit := game.market_rates.price(destination, int(row.id), false,
			int(destination_state.get("commerce", 0)), false) - int(row.price)
		if int(row.limit) > 0 and profit > best_net:
			best = row
			best_net = profit
	if not _expect(not best.is_empty(), "The live ledger has no affordable export commodity."):
		return false
	var market := view._market_panel
	var good := int(best.id)
	if haggle and game.current_port_id() == LISBON and not _expect(not market._row_buttons.is_empty()
			and int(market._row_buttons.keys()[0]) == 11, "Lisbon's native Market must list dairy first."):
		return false
	if not await _market_select(good, Market.Page.BUY):
		return false
	if haggle:
		if not await _press(market._haggle, "market haggle"):
			return false
		var receipt := market._haggle_status.text
		if not _expect(market._haggle_quotes.has(Vector2i(Market.Page.BUY, good)) or market._haggle_locked,
				"Haggle must return a quote or the real visit lock."):
			return false
		_mark("Market haggle: " + receipt)
		if market._haggle_locked:
			if not await _leave() or not await _enter(0) or not await _market_select(good, Market.Page.BUY):
				return false
	var quantity := mini(12, mini(game.trade_limit(good, true), maxi(2, (game.balance - 500) / maxi(1, int(best.price)))))
	if not _expect(quantity >= 2, "At least two boxes are needed to verify both individual sale and Sell All."):
		return false
	if not await _trade(good, true, quantity):
		return false
	return await _leave()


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
			and _expect(market._buy_ship == "flagship" and market._quantity_row.visible, "Select Hermes II as the cargo destination before entering quantity.")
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
	_credit(cash)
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
	_credit(cash)
	trades.append({"port": game.current_port_id(), "side": "sell_all", "units": quote.total_boxes,
		"gold_delta": game.balance - cash, "items": quote.items})
	_mark("One-click sold %d boxes for %d gold" % [quote.total_boxes, quote.total_gold])
	return await _leave()


func _supply_counter() -> Provision:
	return view._interior.find_child("SupplyCounter", true, false) as Provision


func _depart(days := 15, test_steppers := false) -> bool:
	var game := view.game
	var flagship := game.fleet_yard_roster()[0]
	var galleon: bool = flagship.type == "md_ship_10"
	if game.sailors < (GALLEON_CREW - 10 if galleon else MIN_VOYAGE_CREW):
		var target := mini(int(flagship.crew_max), GALLEON_CREW if galleon else VOYAGE_CREW)
		if not await _hire_flagship_crew(target, 400):
			return false
	if game.finale.stage == Game.Finale.RETURN_LISBON and not game.fleet_prizes.is_empty():
		days = -1
		for index in game.fleet_prizes.size():
			var escort := game.fleet_prizes[index]
			var watch := int(game.crew_watch(escort.id)[0])
			var minimum_watch := int(game._escort_weather_fittings(escort).crew)
			var target := mini(int(escort.crew_max), ceili(minimum_watch * 100.0 / maxi(1, watch)))
			if not await _hire_crew(target, 400, index + 1):
				return false
	var wear := maxi(game.sailing_weather.rudder_wear, game.sailing_weather.propulsion_wear)
	if (int(flagship.hull_max) - int(flagship.hull) >= 10 or wear >= 10) and not await _repair_if_needed():
		return false
	_begin("Provision at the Port Office and confirm departure", "opening_view.gd:1367–1384; provision_counter.gd:35–219; joao_opening.gd:1824–1835")
	if not await _enter(3) or not await _drain_story():
		return false
	var counter := _supply_counter()
	if not _expect(counter != null, "The Port Office must mount the provision counter."):
		return false
	if test_steppers:
		if not await _press_named(view._interior, "MooringTile") or not await _press_text(view._port_popup, "返回"):
			return false
		if not await _press(counter._steppers[1], "provision +1 stepper"):
			return false
		for kind in ["materials", "ammo"]:
			counter = _supply_counter()
			var old := view.game.ship_supply(0, kind)
			var delta := int(counter.quantity.value) * Game.SUPPLY_SCALE
			if not await _press(counter._buttons[kind], "load " + kind) or not _expect(view.game.ship_supply(0, kind) == old + delta,
					"The steppers must apply the requested amount of " + kind):
				return false
		counter = _supply_counter()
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
	if test_steppers:
		if not await _press_named(view._interior, "SailFleetInfoTile") \
				or not _expect(view._port_popup.name == &"SailShipInfoPanel", "Sail confirmation must expose fleet information.") \
				or not await _press_text(view._port_popup, "返回"):
			return false
	if not await _press_action("confirm_sail"):
		return false
	if not _expect(view.game.is_at_sea(), "Confirmed departure must launch the fleet."):
		return false
	_mark("Departed with %s water and %s food" % [view.game.stock_text("water"), view.game.stock_text("food")])
	return true


func _has_action(id: String) -> bool:
	return view.game.actions().any(func(action: Dictionary) -> bool: return action.id == id)


func _travel(destination: int, days := 15) -> bool:
	for attempt in 4:
		if not view.game.is_at_sea():
			if view.game.current_port_id() == destination:
				return true
			if days == -1 and not await _stock_storm_oil():
				return false
			if not await _depart(days):
				return false
		if await _sail_to_port(destination):
			return true
		if not view.game.voyage_lost or not await _recover_departure():
			return false
		if not await _leave() or not await _sleep(8):
			return false
	return _expect(false, "The fleet could not reach port %d after four departures." % destination)


func _world_distance(from: Vector2, to: Vector2) -> float:
	return Vector2(wrapf(to.x - from.x, -1080.0, 1080.0), to.y - from.y).length()


func _sail_to_water(target: Vector2, reach := 0.06) -> bool:
	for leg in 220:
		if view.game.voyage_lost:
			return false
		if not await _sea_dialogues():
			return false
		if not _expect(view.game.is_at_sea() and not view.game.voyage_lost, "The voyage cannot reach the open-water waypoint."):
			return false
		if _world_distance(view.sea.ship_position(), target) <= reach:
			return true
		var waypoint := _course_waypoint(target)
		if waypoint.is_finite():
			if not await _click_water_waypoint(waypoint):
				return false
		elif not await _helm_through_channel(target):
			return false
	return _expect(false, "The sailing viewport did not reach %s." % target)


func _first_helm() -> bool:
	_begin("Steer the helm by key and exercise the collision docking prompt", "lisbon_sea.gd:507–578, 675–776; opening_view.gd:1537–1556")
	if not _expect(is_equal_approx(view.sea._visible_chart().size.y, 24.0), "The live sailing camera must span 24 chart rows."):
		return false
	var position := view.sea.ship_position()
	_trace("Hold A to steer west out of the Lisbon berth")
	_key_event(KEY_A, true)
	await _frames(40)
	_key_event(KEY_A, false)
	if not _expect(view.sea.ship_position().x < position.x - 0.2, "A real helm key must move the ship west."):
		return false
	_trace("Hold D back toward the Lisbon pier")
	_key_event(KEY_D, true)
	var bumped := await _until(func() -> bool:
		return is_instance_valid(view._port_popup) and view._port_popup.name == &"PortDockConfirm", 420)
	_key_event(KEY_D, false)
	if bumped:
		if not await _press_named(view._port_popup, "CancelPortDock"):
			return false
		_mark("Manual steering reached Lisbon's bump-to-dock prompt. Continued sailing.")
	else:
		_fail("Steering west and then east into Lisbon never produced the bump-to-dock prompt.")
	return view.game.is_at_sea() and await _sea_dialogues()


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
		var clock := view.game._bank_elapsed_days * 48 + view.game.seville_tick
		if moving_fleet.is_empty() and clock >= last_fleet_check + 6 and _usable(view.sea._fleet_button):
			var previous_step := step
			var previous_source := source
			if not await _contact_world_fleet(1):
				return false
			step = previous_step
			source = previous_source
			if not view.game.is_at_sea() or not is_instance_valid(view.sea):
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
	if is_instance_valid(view._sea_dialogue):
		var before := view.game._stowaway_step
		if not await _drain_story():
			return false
		if before >= 0 and view.game._stowaway_step == Game.STOWAWAY_JOINED:
			if not _expect(Game.DOMINGO in view.game.crew_names, "The sea event must add Domingo to the live crew."):
				return false
			_mark("Domingo joined after the natural stowaway sequence")
			domingo_joined = true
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


func _drain_story(stop := Callable()) -> bool:
	for turn in 300:
		if stop.is_valid() and stop.call():
			return true
		var interior := view._interior
		if not is_instance_valid(interior) or interior.view_mode != Interior.Mode.STORY:
			return true
		var stage := view._live_stage
		_observe_story(stage)
		if is_instance_valid(stage) and interior.is_ancestor_of(stage) and stage.is_motion_busy():
			_mouse(_point(stage))
			await _frames()
			continue
		var button := interior._story_page_next
		if not _usable(button):
			var choices := interior.story_actions()
			button = _find_button(choices, "不，继续航海")
			if view.game.finale.scene == "prize_pick":
				button = _find_button(choices, "收编威尼斯桨帆船", true)
			if button == null:
				button = _find_button(choices)
		if not _usable(button):
			return _expect(false, "Story is mounted without a playable action.")
		if not await _press(button, button.text):
			return false
	return _expect(false, "Story failed to reach an interactive scene in 300 turns.")


func _observe_story(stage: Stage) -> void:
	if view.music.current == "lucia_song":
		opening_beats["Lucia performance"] = true
	if is_instance_valid(stage) and view.game.location == "manor":
		var asset := stage._backdrop.texture
		if asset != null:
			opening_beats[asset.resource_path.get_file().get_basename()] = true
		var speaker := view._interior._story_speaker_lbl.text
		for pair in [["马尔科", "Marco"], ["莱昂", "Leon"], ["洛克", "Rocco in manor"]]:
			if speaker.contains(pair[0]) and view._interior._story_dialogue.is_visible_in_tree():
				opening_beats[pair[1]] = true
	for chapter in [view.game.crown, view.game.pursuit, view.game.massawa, view.game.nagasaki, view.game.finale]:
		if not chapter.scene.is_empty():
			story_scenes[chapter.get_script().resource_path.get_file() + "/" + chapter.scene] = true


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
		if not await _resolve_story():
			return false
		if view.game.finale.is_complete():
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
		"The inn must advance one day and wake João at %02d:00." % hour)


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
		"officers": game.officer_roster_snapshot(), "cargo": game.cargo.duplicate(true),
		"escorts": game.fleet_prizes.duplicate(true), "inventory": game.inventory.duplicate(), "stores": stores,
		"clock": [game._bank_elapsed_days, game.seville_tick, game._sea_days],
		"location": [game.location, game.seville_slot, game.regional_id],
		"story": [game.crown.save_state(), game.pursuit.save_state(), game.massawa.save_state(),
			game.nagasaki.save_state(), game.finale.save_state(), game._stowaway_step],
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


func _credit(previous: int) -> void:
	income += maxi(0, view.game.balance - previous)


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
			payload["state"] = view.game.to_save()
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
		"gold": game.balance if game != null else 0, "gold_received": income, "bank_interest": bank_interest,
		"expedition_credit": voyage_credit,
		"guild_jobs_completed": guild_jobs_completed, "recruited_officer": tavern_officer, "sailors_hired": sailors_hired,
		"companions": game.crew_names if game != null else [], "storm_oils_used": storm_oils_used,
		"catalina_prize": game.prize_ship_name if game != null else "",
		"moving_fleet_contact": moving_fleet, "villages_visited": visited_villages,
		"shore_camp_checked": shore_camp_checked, "domingo_joined": domingo_joined,
		"sea_rations_checked": sea_rations_checked, "trade_proceeds": trade_proceeds, "trade_net": trade_net,
		"trades": trades, "ports": ports, "ships": game.fleet_yard_roster() if game != null else [],
		"battles_won": battles_won, "duels_won": duels_won, "duels_lost": duels_lost, "departure_retries": departure_retries,
		"massawa_waves_resolved": game.massawa.battles_completed if game != null else 0, "opening_beats": opening_beats,
		"story_scenes": story_scenes, "saves_verified": checks,
		"adventure_fame": game.adventure_fame if game != null else 0,
		"trade_fame": game.economy.trade_fame if game != null else 0,
		"discoveries": game.discoveries.export_state() if game != null else {},
		"water_samples": water_samples, "land_overlaps": land_overlaps, "epilogue": epilogue}))
	print("FAILURES: ", failures)
	quit(0 if failures == 0 and epilogue else 1)
