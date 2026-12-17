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
const Provision := preload("res://provision_counter.gd")
const Shore := preload("res://shore_exploration.gd")
const Epilogue := preload("res://epilogue_view.gd")
const LISBON := 0
const SEVILLE := 1
const BORDEAUX := 27
const VENICE := 13
const MADEIRA := 57
const MASSAWA := 74
const STORM_OIL_ID := 42
const MIN_VOYAGE_CREW := 18
const VOYAGE_CREW := 24
const WALL_LIMIT_MS := 5400000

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
var storm_oils_used := 0
var guild_jobs_completed := 0
var visited_villages: Array[int] = []
var guild_reference_checked := false
var sea_rations_checked := false
var income := 0
var departure_retries := 0
var sailors_hired := 0
var water_samples := 0
var land_overlaps := 0
var route_finder := Sea.SeaPursuit.new()
var chart_course: Array[Vector2i] = []

const APP_DATA := "f:/dsh/tools/godot-appdata-bot-pietro"
const Pietro := preload("res://pietro_story.gd")
const GENOA := 8
var last_stage := -1
var stages: Array[int] = []
var treasure_log: Array[Dictionary] = []
var chart_reports := 0
var provisions := 0
var patron_reports := 0
var slept := 0



func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	started_at = Time.get_ticks_msec()
	var isolated := OS.get_environment("APPDATA").replace("\\", "/").trim_suffix("/").to_lower() == APP_DATA
	if not isolated or not OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(APP_DATA + "/"):
		_fail("Start Godot with Pietro's dedicated APPDATA. Resolved user data " + OS.get_user_data_dir())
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


func _opening() -> bool:
	_begin("New Game from Title", "opening_view.gd:660")
	if not _expect(view.page == "title" and view.game == null, "The fresh view must start at Title."):
		return false
	if not await _press_text(view, "新游戏"):
		return false
	var card := view.find_child("pietro", true, false)
	if not await _press(_find_button(card), "Pietro Conti captain card"):
		return false
	_begin("Confirm Pietro's name", "opening_view.gd:771–855")
	var dialog := view.find_child("CaptainConfirmDialog", true, false)
	var entry := dialog.find_child("CaptainNameInput", true, false) as LineEdit if dialog != null else null
	if not _expect(entry != null and entry.editable and entry.text == "皮耶特罗·康迪" and view.page == "select",
			"The Pietro card must open the live name confirmation with his editable default name."):
		return false
	if not await _press_named(dialog, "ConfirmCaptain"):
		return false
	var overwrite := view.find_child("ReplaceSaveDialog", true, false)
	if is_instance_valid(overwrite) and not await _press_named(overwrite, "ConfirmReplaceSave"):
		return false
	if not _expect(view.page == "play" and view.game != null and view.game.captain_id == "pietro"
			and view.game.captain_name == "皮耶特罗·康迪" and view.game.current_port_id() == GENOA,
			"Pietro must begin in Genoa."):
		return false
	_visit_port(GENOA)
	_observe_story()
	for beat in 100:
		if view._pending_town_scene.is_empty():
			break
		if view.port_ui.is_cutscene_motion_busy():
			_key(KEY_ENTER)
			await _frames()
		elif _usable(view._town_next):
			if not await _press(view._town_next, "Genoa street"):
				return false
		else:
			await _frames()
	if not _expect(view._completed_replays.has("pietro_genoa_opening_street"), "Genoa street cutscene did not finish."):
		return false
	story_scenes["pietro_genoa_opening_street"] = true
	_mark("Title → New Game → Pietro Conti → confirm name → Genoa")
	if not _expect(view.game.pietro.scene=="debt","Opening must reach the Genoa creditors.") or not await _drain_story():
		return false
	if not await _speed_up():return false
	if not _expect(view.game.pietro.stage==Pietro.CAMILO,"The creditors must release Pietro to find Camilo."):
		return false
	if not _expect(view.game.bank_account == -1000, "The creditors must post the debt."):
		return false
	for pair in [[8, "debt_bank"], [10, "debt_church"], [4, "debt_inn"]]:
		if not await _chapter(GENOA, pair[0], pair[1], Pietro.CAMILO):
			return false
	if not await _chapter(GENOA, 1, "camilo", Pietro.SPONSOR):
		return false
	if not _expect(view.game.sailors == 20 and view.game.ship_name == "猎鹰号", "Camilo must provide the Falcon and crew."):
		return false
	if not await _depart(15) or not await _set_rations(25) or not await _sail_to_port(LISBON):
		return false
	if not await _chapter(LISBON, 7, "sponsor", Pietro.LISBON_OFFICE):
		return false
	if not _expect(view.game.bank_account == 0 and view.game.balance == 5000 and view.game.collector_port == LISBON,
			"The Lisbon sponsor must settle the debt, fund Pietro and sign the contract."):
		return false
	return await _chapter(LISBON, 3, "first_departure", Pietro.MEDAL_OFFER) and await _save_reload("Lisbon sponsorship")


func _observe_story() -> void:
	var story := view.game.pietro
	if last_stage != story.stage:
		stages.append(story.stage)
		last_stage = story.stage
		_mark("Pietro stage %d" % story.stage)
	if not story.scene.is_empty() and not story_scenes.has(story.scene):
		story_scenes[story.scene] = true
		_mark("Story %s at port %d slot %d" % [story.scene, story.scene_port, story.scene_slot])


func _chapter(port: int, slot: int, cue: String, after: int) -> bool:
	if not await _voyage_to(port):
		return false
	_begin("Pietro / %s at %d slot %d" % [cue, port, slot], "pietro_story.gd:44–97")
	if not await _enter(slot):
		return false
	var story := view.game.pietro
	if not _expect(story.scene == cue and story.scene_port == port and story.scene_slot == slot,
			"Expected %s, found %s at stage %d." % [cue, story.scene, story.stage]) or not await _drain_story():
		return false
	_observe_story()
	if not _expect(story.stage == after and story.scene.is_empty(), "Wrong stage after " + cue):
		return false
	if not story.is_complete() and Game._room_slot(view.game.location, view.game.seville_slot) == slot:
		return await _leave()
	return true


func _play_campaign() -> bool:
	if not await _opening():
		return false
	if not await _hire_flagship_crew(25, 2500) or not await _command("CommandCrewTile"):
		return false
	if not await _press_text(view._port_popup, "全速航行") or not await _press_text(view._port_popup, "应用分工"):
		return false
	if not _expect(view.game.crew_watch("flagship")[0] == 100, "The full sailing watch was not assigned."):
		return false
	if not await _accept_letter():
		return false
	if not await _buy_for(SEVILLE) or not await _travel(SEVILLE, 15) or not await _save_reload("cargo at Seville"):
		return false
	if not await _sell_cargo() or not await _complete_letter():
		return false
	if not await _voyage_to(VENICE) or not await _earn_debt_fame(4800):
		return false
	if not await _pray_for_voyage() or not await _earn_debt_fame(9900):
		return false
	if not await _workshop() or not await _fit_figurehead():
		return false
	if not await _chapter(MADEIRA, 1, "sale", Pietro.FIND_MEDAL):
		return false
	if not await _dig(Pietro.MEDAL_MAP, Pietro.MEDAL):
		return false
	if not await _chapter(view.game.current_port_id(), 3, "medal", Pietro.STAFF_COMMISSION):
		return false
	if not await _chapter(LISBON, 7, "commission", Pietro.STAFF_DEPARTURE):
		return false
	if not await _chapter(LISBON, 3, "staff_departure", Pietro.ARABIAN_RUMOR):
		return false
	if not await _survey([64, 59, 61, 66, 70, 67]) or not await _chapter(72, 1, "rumor", Pietro.FORTUNE_TELLER):
		return false
	if not await _chapter(view.game.pietro.fortune_port, 11, "fortune", Pietro.GUARDIAN):
		return false
	if not await _survey([18]) or not await _report_discoveries(LISBON):
		return false
	if not await _workshop() or not await _save_reload("guardian destination and survey receipts"):
		return false
	if not await _chapter(view.game.pietro.guardian_port, 1, "guardian", Pietro.FIND_STAFF):
		return false
	if not await _dig(Pietro.STAFF_MAP, Pietro.STAFF):
		return false
	if not await _chapter(MASSAWA, 1, "delivery", Pietro.ZIPANG_MESSAGE):
		return false
	if not _expect(Pietro.STAFF not in view.game.inventory, "Massawa must receive the staff."):
		return false
	if not await _survey([77, 76, 85, 90, 93, 91, 89, 88, 87, 96, 97, 99, 98]):
		return false
	if not await _survey([56, 45, 50, 49, 44, 55, 53, 29]):
		return false
	if not await _report_discoveries(LISBON) or not await _workshop() or not await _earn_debt_fame(40000):
		return false
	# A previous port office can already have delivered Ali's message if the
	# voyage's discovery rolls alone put Pietro over 40,000 before Venice.
	if view.game.pietro.stage == Pietro.ZIPANG_MESSAGE and not await _chapter(VENICE, 3, "ali", Pietro.JAPAN):
		return false
	if not _expect(story_scenes.has("ali") and view.game.pietro.stage == Pietro.JAPAN, "Missing Ali's message."):
		return false
	if not await _chapter(99, 3, "first_japan", Pietro.JAPAN) or not await _chapter(98, 3, "ernst", Pietro.RESCUE):
		return false
	if not _expect(view.game.pietro.japan_flags == 3, "Both Japanese port offices must be visited."):
		return false
	if not await _chapter(view.game.pietro.rescue_port, 3, "rescue", Pietro.HOME):
		return false
	if not await _chapter(LISBON, 7, "ending", Pietro.COMPLETE):
		return false
	_begin("Verify Pietro's ending and artwork", "opening_view.gd:964–988")
	var epilogue := view._epilogue as Epilogue
	if not _expect(view.game.pietro.is_complete() and is_instance_valid(epilogue) and epilogue.is_visible_in_tree()
			and epilogue.captain == "pietro" and epilogue.phase == 0 and epilogue.picture.is_visible_in_tree()
			and epilogue.picture.texture != null and epilogue.picture.texture.resource_path.ends_with("/epilogue_pietro.png")
			and epilogue.picture.size.x > 0 and epilogue.picture.size.y > 0, "Missing Pietro epilogue artwork."):
		return false
	if not await _press_text(view, "跳至下一幕") or not _expect(epilogue.phase == 1 and epilogue.caption.visible,
			"The live skip button must advance the epilogue to phase 1."):
		return false
	_mark("Pietro completed the diary and reached EpilogueView phase 1")
	_expect(stages == range(Pietro.COMPLETE + 1) and story_scenes.has("diary") and treasure_log.size() == 2,
		"Every stage and both excavations must be observed in order.")
	_expect(water_samples > 0 and land_overlaps == 0 and checks.size() >= 2 and sea_rations_checked
		and sailors_hired > 0 and guild_jobs_completed > 0 and provisions > 0 and chart_reports > 0
		and patron_reports > 0 and patron_reports == visited_villages.size() and view.game.economy.trade_fame > 0,
		"Save, economy, exploration, crew, resupply or navigational coverage is incomplete.")
	return true


func _workshop() -> bool:
	if not await _voyage_to(VENICE) or not await _enter(7):
		return false
	var game := view.game
	if not game.chart.trained:
		if not await _press_action("learn_map") or not _expect(game.chart.trained, "Cartography tuition failed."):
			return false
		if not await _press_action("sign_map") or not _expect(game.chart.client == VENICE, "Map contract missing."):
			return false
		_mark("Studied cartography and signed the Venice contract")
	elif game.chart.pending > 0:
		var cash := game.balance
		var units := game.chart.pending
		if not await _press_action("submit_map") or not _expect(game.chart.pending == 0 and game.balance > cash, "No map payment."):
			return false
		chart_reports += 1
		_credit(cash)
		_mark("Reported %d chart sectors" % units)
	return await _leave()


# Nearest navigable ports for the 98 shore rows, in adventure_villages.json order.
# The static coast determines the supply bases. Each new game rolls the actual
# treasure maps and active villages, and A* checks the live sailing route.
const BASES := [
	29, 18, 18, 18, 18, 18, 18, 18, 18, 59, 64, 64, 61, 61, 61, 61, 66, 66, 67, 70,
	70, 77, 76, 81, 85, 90, 90, 90, 93, 96, 99, 98, 99, 97, 97, 97, 97, 55, 44, 49,
	50, 45, 45, 44, 44, 56, 56, 56, 56, 56, 56, 56, 56, 56, 53, 53, 53, 53, 53, 46,
	46, 46, 46, 46, 51, 51, 51, 51, 51, 51, 51, 51, 91, 91, 89, 89, 91, 91, 89, 89,
	89, 88, 91, 93, 87, 87, 89, 31, 41, 98, 31, 31, 31, 87, 87, 89, 51, 51
]


func _survey(bases: Array) -> bool:
	for base: int in bases:
		for row in BASES.size():
			if BASES[row] != base:
				continue
			var site: Dictionary = view.game.discoveries.VILLAGES.data[row]
			var id := int(site.id)
			if view.game.discoveries.has_finding(id) or view.game.discoveries.site_locked(site):
				continue
			if id in [131, 152, 153] or int(site.importance) < 25:
				continue
			var origin := Vector2i(Game.Harbors.berth(base))
			if route_finder.distance(origin, Vector2i(site.x, site.y)) > 205:
				continue
			if not await _voyage_to(base):
				return false
			var anchor := _village_water(site)
			if not anchor.is_finite() or route_finder._find_route(origin, Vector2i(anchor)).size() > 215:
				continue
			if not await _depart(-1) or not await _explore_village(id) or not await _sail_to_port(base):
				return false
	return true


# The shore panel can grow below the chart's clipping rectangle. Tab travels
# through the real focus chain even when the bottom of a map is clipped.
func _shore_key(camp: Shore, label: String) -> bool:
	var target := _find_button(camp, label)
	if not _expect(_usable(target), "Missing shore action " + label):
		return false
	for tab in 60:
		if root.gui_get_focus_owner() == target:
			_trace("Activate shore button with Tab/Enter: " + label)
			_key(KEY_ENTER)
			await _frames()
			return true
		_key(KEY_TAB)
	return _expect(false, "Keyboard focus did not reach " + label)


func _dig(chart: String, relic: String) -> bool:
	var game := view.game
	if not _expect(chart in game.inventory and relic not in game.inventory, "The expedition needs " + chart):
		return false
	var site := game.treasure_chart_site(chart)
	var base := -1
	for row in BASES.size():
		var data: Dictionary = game.discoveries.VILLAGES.data[row]
		if Vector2i(data.x, data.y) == site:
			base = BASES[row]
			break
	if not _expect(base >= 0, "Missing shore row for " + chart) or not await _voyage_to(base):
		return false
	if not await _depart(-1):
		return false
	_begin("Read " + chart + " and search at " + str(site), "shore_exploration.gd:46–112")
	if not await _press(view._sea_shore_button, "shore and charts"):
		return false
	var camp := view.sea.get_node_or_null("ShoreCamp") as Shore
	if not await _shore_key(camp, "查看" + chart):
		return false
	var picture := camp.find_child("TreasureChartPicture", true, false) as TextureRect
	if not _expect(picture != null and picture.texture != null and picture.is_visible_in_tree()
			and picture.get_meta("site") == site, "The displayed treasure map must mark the destination."):
		return false
	if not await _shore_key(camp, "收起藏宝图") or not await _shore_key(camp, "返回船上"):
		return false
	var origin := Vector2i(view.sea.ship_position().floor())
	var choices: Array[Vector2i] = []
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var hull := site + Vector2i(dx, dy)
			if not game.shore_landing_allowed(hull, site):
				continue
			for heading: Vector2i in Shore.DIRECTIONS.values():
				if game.shore_target(hull, heading) == site:
					choices.append(hull)
					break
	choices.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return route_finder.distance(origin, a) < route_finder.distance(origin, b))
	var chosen := Game.NO_CAMP
	for cell in choices:
		if cell == origin or not route_finder._find_route(origin, cell).is_empty():
			chosen = cell
			break
	if not _expect(chosen != Game.NO_CAMP, "No reachable landing for " + str(site)) or not await _sail_to_water(Vector2(chosen)):
		return false
	if not await _press(view._sea_shore_button, "shore exploration"):
		return false
	camp = view.sea.get_node_or_null("ShoreCamp") as Shore
	if not await _shore_key(camp, "选择上岸地点"):
		return false
	var direction := ""
	for label: String in Shore.DIRECTIONS:
		if game.shore_target(camp.ship, Shore.DIRECTIONS[label]) == site and _find_button(camp, label) != null:
			direction = label
			break
	if not _expect(not direction.is_empty(), "No live landing direction for " + str(site)) or not await _shore_key(camp, direction):
		return false
	if not _expect(game.camp_cell == site, "Camp must be on the map marker.") or not await _shore_key(camp, "探索海岸"):
		return false
	if not _expect(relic in game.inventory and chart not in game.inventory, "The coastal search must exchange the map for " + relic):
		return false
	treasure_log.append({"item": relic, "site": [site.x, site.y], "base": base, "direction": direction})
	_mark("Found " + relic + " at " + str(site))
	if not await _shore_key(camp, "返回船上") or not await _sail_to_port(base):
		return false
	return true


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


# Choose ports of call before plotting individual local A* legs. Keeping the
# two American coasts separate avoids trying to sail through the isthmus.
func _hubs(port: int) -> Array:
	if port in [46, 51]:
		return [57, 52, 53, 46]
	if port in [52, 53]:
		return [57, 52, 53]
	if port >= 42 and port <= 56:
		return [57, 56]
	if port >= 27 and port <= 41:
		return [31]
	if port < 27:
		return [26]
	if port in [57, 58]:
		return [57]
	if port <= 65:
		return [63, 59]
	if port <= 71:
		return [63, 59, 61, 66]
	if port <= 80:
		return [63, 59, 61, 66, 67, 72]
	if port in [81, 82, 83, 85, 92]:
		return [63, 59, 61, 66, 67, 83]
	if port >= 94:
		return [63, 59, 61, 66, 67, 83, 90, 95]
	return [63, 59, 61, 66, 67, 83, 90]


func _voyage_to(destination: int) -> bool:
	var origin := view.game.current_port_id()
	if origin == destination:
		return true
	var outgoing := _hubs(origin)
	var incoming := _hubs(destination)
	if origin in outgoing:
		outgoing.resize(outgoing.find(origin) + 1)
	if destination in incoming:
		incoming.resize(incoming.find(destination) + 1)
	var calls := []
	if outgoing != incoming:
		while not outgoing.is_empty() and not incoming.is_empty() and outgoing.front() == incoming.front():
			outgoing.pop_front()
			incoming.pop_front()
		outgoing.reverse()
		calls.append_array(outgoing)
		calls.append_array(incoming)
	calls.append(destination)
	for port: int in calls:
		if view.game.current_port_id() == port:
			continue
		var short_leg := view.game.current_port_id() < 42 and port < 42
		if not await _travel(port, 15 if short_leg else -1):
			return false
	return true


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
	if not await _enter(1) or not await _drain_story():
		return false
	# A story scene can return Pietro to the street before the tavern services open.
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


func _explore_village(id: int) -> bool:
	_begin("Sail to and explore village %d" % id, "lisbon_sea.gd:376–380, 459–479; opening_view.gd:3103–3106, 3166–3201")
	var site: Dictionary = view.game.discoveries.VILLAGES.data[id - view.game.discoveries.FIRST_VILLAGE_ID]
	if view.game.discoveries.site_locked(site) or view.game.discoveries.has_finding(id):
		return true
	var target := _village_water(site)
	if not _expect(target.is_finite(), "Village %d has no reachable hull anchor." % id) or not await _sail_to_water(target):
		return false
	if not _expect(view.sea.nearby_village == id, "The real sailing viewport must offer the target village."):
		return false
	var land := view.sea._village_button if _usable(view.sea._village_button) else view.sea._dock_button
	if not await _press(land, "visit village " + str(id)):
		return false
	if not _expect(view.game.discoveries.village_id == id, "The village visit must open from the chart landing action."):
		return false
	visited_villages.append(id)
	for attempt in 18:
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
		patron_reports += 1
		_mark("Collector paid %d gold for %s" % [view.game.balance - cash, finding.finding])
	return await _leave()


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
			and _expect(market._buy_ship == "flagship" and market._quantity_row.visible, "Select the Falcon as the cargo destination before entering quantity.")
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


func _depart(days := 15) -> bool:
	var game := view.game
	var flagship := game.fleet_yard_roster()[0]
	if game.sailors < MIN_VOYAGE_CREW:
		var target := mini(int(flagship.crew_max), VOYAGE_CREW)
		if not await _hire_flagship_crew(target, 400):
			return false
	var wear := maxi(game.sailing_weather.rudder_wear, game.sailing_weather.propulsion_wear)
	if (int(flagship.hull_max) - int(flagship.hull) >= 10 or wear >= 10) and not await _repair_if_needed():
		return false
	_begin("Provision at the Port Office and confirm departure", "opening_view.gd:1367–1384; provision_counter.gd:35–219; joao_opening.gd:1824–1835")
	if not await _enter(3) or not await _drain_story():
		return false
	_observe_story()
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
		provisions += 1
	if not await _press_action("sail"):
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


func _sail_to_water(target: Vector2) -> bool:
	for leg in 600:
		if view.game.voyage_lost:
			return false
		if not await _sea_dialogues():
			return false
		if not _expect(view.game.is_at_sea() and not view.game.voyage_lost, "The voyage cannot reach the open-water waypoint."):
			return false
		if view.sea.ship_position().floor() == target.floor():
			return true
		var waypoint := _course_waypoint(target)
		if waypoint.is_finite():
			if not await _click_water_waypoint(waypoint):
				return false
		elif not await _helm_through_channel(target):
			return false
	return _expect(false, "The sailing viewport did not reach %s." % target)


func _sail_to_port(port_id: int) -> bool:
	var berth := Game.Harbors.berth(port_id)
	var marker: Dictionary = Sea.PORTS.data[port_id]
	_begin("Sail to %s (%d) by chart" % [marker.name, port_id], "lisbon_sea.gd:595–626, 867–948; opening_view.gd:3496–3512")
	if not _expect(view.game.is_at_sea() and is_instance_valid(view.sea), "A sailing viewport must be mounted."):
		return false
	for leg in 600:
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
	return _expect(false, "The plotted coastal route did not reach the harbor in 600 legs.")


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
	if is_instance_valid(view._sea_dialogue):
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
		_observe_story()
		if is_instance_valid(stage) and interior.is_ancestor_of(stage) and stage.is_motion_busy():
			_mouse(_point(stage))
			await _frames()
			continue
		var button := interior._story_page_next
		if not _usable(button):
			var choices := interior.story_actions()
			button = _find_button(choices, "这个价太贵了") if view.game.pietro.scene == "price" else _find_button(choices)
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
		if not await _sleep(16 if slot == 11 else 8):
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
		if view.game.pietro.is_complete():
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
	slept += 1
	return _expect(view.game._bank_elapsed_days == day + 1 and view.game.seville_tick == hour * 2,
		"The inn must advance one day and wake Pietro at %02d:00." % hour)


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
		"captain": game.captain_id, "story": game.pietro.save_state(), "layout": game.treasure_seed,
		"discoveries": game.discoveries.export_state(), "patron": [game.collector_port, game.collector_contract],
		"chart": game.chart.save_state(), "fame": [game.adventure_fame, game.economy.trade_fame, game.piracy_fame],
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
			payload["story"] = view.game.pietro.save_state()
			payload["location"] = [view.game.location, view.game.seville_slot, view.game.seville_tick]
			payload["crew"] = view.game.sailors
			payload["supplies"] = [view.game.food, view.game.water]
			payload["inventory"] = view.game.inventory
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
		"gold": game.balance if game != null else 0, "bank": game.bank_account if game != null else 0,
		"guild_jobs_completed": guild_jobs_completed, "sailors_hired": sailors_hired,
		"captain": game.captain_id if game != null else "", "stages": stages,
		"epilogue_phase": view._epilogue.phase if epilogue else -1,
		"pietro": game.pietro.save_state() if game != null else {},
		"chart_reports": chart_reports, "provisions": provisions, "inn_nights": slept,
		"patron_reports": patron_reports, "treasure": treasure_log, "villages_visited": visited_villages,
		"piracy_fame": game.piracy_fame if game != null else 0, "departure_retries": departure_retries,
		"companions": game.crew_names if game != null else [], "storm_oils_used": storm_oils_used,
		"sea_rations_checked": sea_rations_checked, "trade_proceeds": trade_proceeds, "trade_net": trade_net,
		"trades": trades, "ports": ports, "ships": game.fleet_yard_roster() if game != null else [],
		"story_scenes": story_scenes, "saves_verified": checks,
		"adventure_fame": game.adventure_fame if game != null else 0,
		"trade_fame": game.economy.trade_fame if game != null else 0,
		"discoveries": game.discoveries.export_state() if game != null else {},
		"water_samples": water_samples, "land_overlaps": land_overlaps, "epilogue": epilogue}))
	print("FAILURES: ", failures)
	quit(0 if failures == 0 and epilogue else 1)

