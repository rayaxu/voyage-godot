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
const Provision := preload("res://provision_counter.gd")
const Duel := preload("res://joao_yard_duel.gd")
const NavalView := preload("res://naval_battle_view.gd")
const Epilogue := preload("res://epilogue_view.gd")
const APP_DATA := "f:/dsh/tools/godot-appdata-bot-catalina"
const LISBON := 0
const SEVILLE := 1
const MASSAWA := 74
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
var storm_oils_used := 0
var tactical_info_checked := false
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

const C := Game.Catalina
const ALEXANDRIA := 18
const CEUTA := 26
const SOUTH := 56
var stages := {}
var retries := 0
var sold := 0
var card_variant := 0
var trading_gold := 0

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	started_at = Time.get_ticks_msec()
	if OS.get_environment("APPDATA").replace("\\", "/").trim_suffix("/").to_lower() != APP_DATA:
		_fail("Use the isolated Catalina AppData directory before starting Godot.")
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
	if not await _opening() or not await _warrant():
		return false
	return await _chapters()


func _chapters() -> bool:
	if not await _investigate() or not await _perot() or not await _massawa():
		return false
	return await _finale()


func _stage(expected: int) -> bool:
	return _expect(view.game.campaign.stage == expected, "Expected stage %d, reached %d." % [expected, view.game.campaign.stage])


func _investigate() -> bool:
	if not _stage(C.JOAO_RUMOR) or not await _earn_fame(30000):
		return false
	if not await _fit_figurehead() or not await _save_reload("Strait patrol completed"):
		return false
	for slot in [0, 1, 4, 4]:
		if not await _room(slot):
			return false
	# Each lead needs a calendar rollover at sea. Return to the same port
	# only after the story has actually registered the passage.
	for passage in [C.FIRST_PASSAGE, C.SECOND_PASSAGE]:
		if not _stage(passage) or not await _depart():
			return false
		if not await _until(func() -> bool: return view.game.campaign.stage != passage, 500):
			return _expect(false, "A full night at anchor did not register the passage.")
		if not await _sail_to_port(SEVILLE) or not await _sleep(8):
			return false
		if view.game.campaign.stage == C.SECOND_LEAD and not await _room(4):
			return false
	if not _stage(C.THIRD_LEAD) or not await _room(0) or not _stage(C.SHIPYARD) or not await _room(2):
		return false
	if not _stage(C.EXIT_AFTER_JOAO) or not await _voyage_to(LISBON):
		return false
	return _stage(C.PEROT_INTRO)


func _perot() -> bool:
	if not await _room(4) or not await _room(1) or not _stage(C.PEROT_TIP):
		return false
	var tip := view.game.campaign.tip_port
	if not await _room(7) or not await _voyage_to(tip) or not await _room(1):
		return false
	for visit in 110:
		if view.game.campaign.stage != C.PEROT_AFTER:
			break
		var investigation := view.game.campaign.investigation_step
		if not await _room([4,1,4,0,3,1][investigation]):
			return false
	if not _stage(C.LISBON_TAVERN) or not await _voyage_to(LISBON) or not await _room(1):
		return false
	if not _stage(C.LISBON_INN) or not await _enter(4) or not await _resolve_story():
		return false
	# Use Lucia's actual wait command if available. Otherwise return on foot.
	if _has_action("wait_appointment") and _find_button(view, "等到约定时间") != null:
		if not await _press_action("wait_appointment") or not await _resolve_story():
			return false
	if not await _street():
		return false
	for visit in 3:
		if view.game.campaign.stage != C.LISBON_INN:
			break
		if not await _room(4):
			return false
	if not _stage(C.CEUTA) or not await _voyage_to(CEUTA) or not await _room(4) or not await _room(1):
		return false
	if not _stage(C.ALEXANDRIA) or not await _voyage_to(ALEXANDRIA) or not await _room(0):
		return false
	if not _stage(C.PEROT_FIGHT) or not await _buy_armor(ALEXANDRIA,18) or not await _depart():
		return false
	# Perot pursues the flagship. Wait offshore instead of plotting a stale destination.
	for frame in 4800:
		if not await _sea_dialogues():
			return false
		if view.sea.can_engage():
			break
		await process_frame
	if not _expect(view.sea.can_engage(), "Perot did not reach the anchorage.") or not await _mission():
		return false
	return _stage(C.FIFTEEN_THOUSAND)


func _massawa() -> bool:
	if not await _voyage_to(SEVILLE):
		return false
	if view.game.campaign.stage == C.FIFTEEN_THOUSAND and not await _room(4):
		return false
	if not _stage(C.CAPTIVE) or not await _earn_fame(view.game.piracy_fame + 1):
		return false
	if not _stage(C.MASSAWA) or not await _save_reload("Captive's testimony") or not await _voyage_to(MASSAWA):
		return false
	for slot in [4,3,4]:
		if view.game.campaign.stage == C.OTTOMANS:
			break
		if not await _room(slot):
			return false
	if not _stage(C.OTTOMANS) or not await _depart() or not await _mission():
		return false
	if not _stage(C.AKSUM) or not await _sail_to_port(MASSAWA) or not await _room(7):
		return false
	if not _stage(C.THIRTY_THOUSAND) or not await _depart():
		return false
	for frame in 2000:
		if view.game.campaign.stage == C.FOREIGN_INN:
			break
		if not await _sea_dialogues():
			return false
		await process_frame
	if not _stage(C.FOREIGN_INN) or not await _sail_to_port(MASSAWA) or not await _room(4):
		return false
	if not _stage(C.LISBON_MANOR) or not await _voyage_to(LISBON) or not await _room(7):
		return false
	return _stage(C.SOUTH_SEARCH)


func _finale() -> bool:
	if not await _voyage_to(SOUTH):
		return false
	for visit in 150:
		if view.game.campaign.stage != C.SOUTH_SEARCH:
			break
		if not await _room(4):
			return false
	# A resupply stop may have triggered the lead before reaching Cayenne.
	if not _stage(C.RUDOLF) or not await _voyage_to(view.game.campaign.clue_port):
		return false
	if not await _room(1) or not _stage(C.COUNCIL) or not await _room(3):
		return false
	if not _stage(C.ALLIES) or not await _depart() or not await _mission():
		return false
	if not _stage(C.MARTINEZ) or not await _mission() or not _stage(C.COMPLETE):
		return false
	_begin("Check Catalina's epilogue", "opening_view.gd:964–988, epilogue_view.gd:48–62")
	var epilogue := view._epilogue as Epilogue
	if not _expect(view.game.campaign.is_complete() and is_instance_valid(epilogue) and epilogue.is_visible_in_tree()
			and epilogue.captain == "catalina" and epilogue.phase == 0 and epilogue.picture.is_visible_in_tree()
			and epilogue.picture.texture != null and epilogue.picture.texture.resource_path.ends_with("/epilogue_catalina.png")
			and epilogue.picture.size.x > 0 and epilogue.picture.size.y > 0, "Missing Catalina epilogue artwork."):
		return false
	if not await _press_text(view, "跳至下一幕") or not _expect(epilogue.phase == 1 and epilogue.caption.visible,
			"The live next-scene button must reach phase 1."):
		return false
	_mark("Catalina epilogue artwork visible, phase 1")
	return _expect(stages.size() == C.COMPLETE + 1 and checks.size() >= 2 and water_samples > 0 and land_overlaps == 0
			and view.game.piracy_fame >= 30000 and story_scenes.has_all(["south_search","rudolf","council","allies","martinez"]),
			"Missing chapter, continuity, fame or navigational evidence.")


func _opening() -> bool:
	_begin("New Game from Title", "opening_view.gd:660")
	if not _expect(view.page == "title" and view.game == null, "The fresh view must start at Title."):
		return false
	if not await _press_text(view, "新游戏"):
		return false
	var card := view.find_child("catalina", true, false)
	if not await _press(_find_button(card), "Catalina Erantzo captain card"):
		return false
	_begin("Confirm Catalina's name", "opening_view.gd:771–855")
	var dialog := view.find_child("CaptainConfirmDialog", true, false)
	var entry := dialog.find_child("CaptainNameInput", true, false) as LineEdit if dialog != null else null
	if not _expect(entry != null and entry.editable and entry.text == "卡特琳娜·艾兰茨" and view.page == "select",
			"The Catalina card must open the live name confirmation with her editable default name."):
		return false
	if not await _press_named(dialog, "ConfirmCaptain"):
		return false
	var overwrite := view.find_child("ReplaceSaveDialog", true, false)
	if is_instance_valid(overwrite) and not await _press_named(overwrite, "ConfirmReplaceSave"):
		return false
	if not _expect(view.page == "play" and view.game != null and view.game.captain_id == "catalina"
			and view.game.captain_name == "卡特琳娜·艾兰茨" and view.game.campaign.scene == "yard",
			"Catalina must begin at Seville shipyard."):
		return false
	_visit_port(SEVILLE)
	if not await _resolve_story() or not await _speed_up():
		return false
	# Return to the commander before the tavern to receive the inherited saber.
	for slot in [7, 7, 1, 7, 1, 3]:
		if not await _room(slot):
			return false
	if not _expect(view.game._ship and view.game.campaign.inherited_saber and view.game.sailors == 120
			and view.game.campaign.stage == C.BRIEFING, "Seizure must deliver the staffed Rebellion."):
		return false
	if not await _equip(Game.Outfitter.item(15).name):
		return false
	return await _save_reload("Seville after seizure")


func _warrant() -> bool:
	if not await _sell_cargo() or not await _depart() or not await _resolve_story():
		return false
	if not await _set_rations(25):
		return false
	if not await _hunt(2000) or not await _sail_to_port(SEVILLE):
		return false
	if not await _room(1) or not await _sell_prizes():
		return false
	for expected in [C.CHASE_ONE, C.CHASE_TWO]:
		if not _expect(view.game.campaign.stage == expected, "Missing Spanish pursuit."):
			return false
		if view.game.seville_tick >= 36 and not await _sleep(8):
			return false
		if not await _depart() or not await _mission() or not await _sail_to_port(SEVILLE):
			return false
	return await _save_reload("Spanish pursuit completed")


func _room(slot: int) -> bool:
	_begin("Visit %s, slot %d, stage %d" % [view.game.port_display_name(), slot, view.game.campaign.stage], "catalina_story.gd:68–171")
	if not await _enter(slot) or not await _resolve_story():
		return false
	return await _street()


func _street() -> bool:
	if Game._room_slot(view.game.location, view.game.seville_slot) >= 0:
		return await _leave()
	return true


func _sell_cargo() -> bool:
	if not await _enter(0) or not await _resolve_story():
		return false
	var quote := view.game.sell_all_cargo_preview()
	var cash := view.game.balance
	if not await _press(view._market_panel._sell_all, "sell seized cargo"):
		return false
	trading_gold = view.game.balance - cash
	if not _expect(trading_gold > 0 and trading_gold == int(quote.total_gold), "Sale must pay the market quote."):
		return false
	_credit(cash)
	_mark("Sold the Rebellion's cargo")
	return await _leave()


func _sell_prizes() -> bool:
	var game := view.game
	if game.fleet_prizes.is_empty():
		return true
	if not await _enter(2) or not await _resolve_story():
		return false
	var cash := game.balance
	var count := game.fleet_prizes.size()
	for i in count:
		var yard := view._shipyard_panel
		if _usable(yard._menu.find_child("Category_sell",true,false) as Button):
			if not await _press_named(yard._menu,"Category_sell"):
				return false
		var id := str(game.fleet_prizes.front().id)
		if not await _press_named(yard._menu,"Vessel_" + id) or not await _press(yard._confirm,"sell unstaffed prize"):
			return false
		if not _expect(game.fleet_prizes.size() == count-i-1,"Sale must remove the unstaffed prize."):
			return false
		sold += 1
	_credit(cash)
	_mark("Sold %d captured ships for %d" % [count,game.balance-cash])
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
	_mark("Sea Commands applied %d%% water and food rations" % percent)
	return await _press_named(commands, "Command_close")


func _earn_fame(goal: int) -> bool:
	for voyage in 30:
		if view.game.piracy_fame >= goal:
			return true
		if not await _depart() or not await _hunt(goal) or not await _sail_to_port(SEVILLE):
			return false
		if not await _sell_prizes():
			return false
	return _expect(false, "Patrol limit reached before earning %d fame." % goal)


func _hunt(goal: int) -> bool:
	# Ships sailing between the Mediterranean and the Atlantic pass this junction.
	if not await _sail_to_water(Vector2(132,382),0.7):
		return false
	_mark("Patrolling the Strait at %s" % view.sea.ship_position())
	for attempt in 30000:
		if view.game.piracy_fame >= goal:
			return true
		if not await _sea_dialogues():
			return false
		if _usable(view.sea._fleet_button):
			if not await _fight(false):
				return false
			continue
		await process_frame
		if view.game._least_supply() < view.game.sailors * 3 or view.game.sailors < 50:
			return true
	return _expect(false, "Hunting timed out.")


func _mission() -> bool:
	_begin("Contact " + view.game.campaign.mission_name(),"catalina_story.gd:313–346")
	var stage := view.game.campaign.stage
	if not view.sea.can_engage() and not await _sail_to_water(view.sea.defense_target(),1.5):
		return false
	for contact in 3:
		while view.game.seville_tick >= 39:
			if not await _sea_dialogues():
				return false
			await process_frame
		if not _expect(view.sea.can_engage(), "Missing mission fleet contact.") or not await _fight(true):
			return false
		if view.game.campaign.stage != stage:
			return true
	return _expect(false,"Mission did not progress after three contacts.")


func _fight(mission: bool) -> bool:
	var fame := view.game.piracy_fame
	if not await _press_named(view, "CommandMenuButton") \
			or not await _press(view._command_overlay.find_child("CommandSaveTile", true, false), "battle checkpoint", 0) \
			or not _expect(view.notice == "即时存档已保存", "Missing sea save receipt."):
		return false
	for attempt in (24 if mission else 4):
		card_variant = attempt
		if mission:
			if not await _command("CommandSeaTile"):
				return false
			var orders := view._sea_commands_panel
			if not await _press_named(orders, "Command_attack") or not await _press_named(orders,"MissionFleetContact"):
				return false
		else:
			if not _usable(view.sea._fleet_button):
				card_variant = 0
				await process_frame
				return true
			if not await _press(view.sea._fleet_button,"challenge nearby fleet"):
				return false
		if not await _resolve_story():
			return false
		if not view.game.voyage_lost:
			card_variant = 0
			return _expect(mission or view.game.piracy_fame > fame, "Ordinary victory must add piracy fame.")
		retries += 1
		if not await _press(_find_button(view,"读取即时存档"),"reload battle checkpoint",1) or not _expect(view.game.is_at_sea() and not view.game.voyage_lost,
				"Restore the pre-battle manual save.") or not await _speed_up():
			return false
	if not mission:
		_mark("Let this fleet pass after repeated defeats")
		card_variant = 0
		await _frames(54)
		return true
	return _expect(false,"Unable to win the battle after manual retries.")


func _resolve_story() -> bool:
	for segment in 24:
		if not await _drain_story():
			return false
		var game := view.game
		if game.campaign.duel != null:
			if not await _play_duel(game.campaign.duel, "RudolfDuel"):
				return false
		elif game.campaign.battle != null or game.fleet_battle != null:
			if not await _play_naval():
				return false
		else:
			return true
	return _expect(false, "Too many consecutive scenes or battles.")


func _play_naval() -> bool:
	var game := view.game
	var battle: Game.NavalBattle = game.campaign.battle if game.campaign.battle != null else game.fleet_battle
	var enemy := game.campaign.mission_name() if game.campaign.battle != null else game.fleet_contacts.active_id()
	var cash := game.balance
	var last_duel := false
	for turn in 220:
		var state := battle.snapshot()
		var screen: NavalView
		for child in view._body.get_children():
			if child is NavalView and child.is_visible_in_tree():
				screen = child
				break
		if not _expect(is_instance_valid(screen),"Missing naval battle view."):
			return false
		if not str(state.result).is_empty():
			if not await _press_named(screen,"fleet_finish"):
				return false
			if state.result == "win":
				battles_won.append(enemy)
				if last_duel:
					duels_won.append(enemy)
				_credit(cash)
			elif state.result == "loss" and last_duel:
				duels_lost.append(enemy)
			_mark("%s vs %s, %s, level %d" % [state.result, enemy, state.resolution, game.voyage_experience.combat])
			return true
		last_duel = not state.duel.is_empty()
		if last_duel:
			if not await _play_card(screen, state.duel):
				return false
			continue
		if not tactical_info_checked:
			if not await _press_named(screen, "InformationTab") or not await _press_named(screen, "EnemyFleetTab") 					or not await _press_named(screen, "CloseBattleInfo"):
				return false
			tactical_info_checked = true
		# Move west to meet the advancing flagship before its escorts can fire.
		var chosen := "hold"
		var score := INF
		for action: Dictionary in state.actions:
			var id := str(action.id)
			if id in ["accept_challenge","challenge_flagship"] or id.begins_with("head_"):
				chosen = id
				break
			if id == "move_west" and state.player.cell == Vector2i(7,9):
				chosen = id
				break
			if action.has("cell"):
				var distance := Vector2(action.cell).distance_squared_to(Vector2(state.enemy.cell))
				if distance < score:
					chosen = id
					score = distance
		if not await _naval_order(screen,state.actions,chosen):
			return false
	return _expect(false,"Battle did not resolve.")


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
		if card_variant > 0:
			# Try another available card after a real defeat and manual reload.
			score += float(hash([card_variant, state.round, state.phase, index]) % 1000) * (0.03 if attacks else 0.0001)
		if score > best:
			best = score
			choice = index
	return await _press_named(screen, "Card%d" % (choice + 1))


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


func _speed_up() -> bool:
	if view.fast_speed:
		return true
	return await _press_named(view, "SpeedToggleButton") \
		and _expect(view.fast_speed, "The live speed toggle must enable 2×.")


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


func _stock_storm_oil() -> bool:
	var game := view.game
	var oil := Game.Outfitter.item(STORM_OIL_ID)
	var price := int(oil.price)
	if oil.name in game.inventory or game.balance < price + 850 or not game.facility_steps().has(9) \
			or STORM_OIL_ID not in Game.Outfitter.stock(game.current_port_id(), 16):
		return true
	_begin("Buy storm oil for the Atlantic voyage", "opening_view.gd:1586–1607; outfitter.gd:62–87")
	if not await _enter(9) or not await _resolve_story():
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


func _voyage_to(destination: int) -> bool:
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
	# A story scene can return Catalina to the street before the tavern services open.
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


func _supply_counter() -> Provision:
	return view._interior.find_child("SupplyCounter", true, false) as Provision


func _depart(days := -1) -> bool:
	var game := view.game
	if not await _street():
		return false
	if game.sailors < 65 and not await _hire_flagship_crew(70, 400):
		return false
	if not await _repair_if_needed():
		return false
	_begin("Provision at the Port Office and confirm departure", "opening_view.gd:1367–1384; provision_counter.gd:35–219; joao_opening.gd:1824–1835")
	if not await _enter(3) or not await _drain_story():
		return false
	if not is_instance_valid(view._interior) and not await _enter(3):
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


func _drain_story() -> bool:
	for turn in 300:
		var story := view.game.campaign
		if not story.scene.is_empty():
			var key := story._text_key()
			if not story_scenes.has(key):
				story_scenes[key] = true
				_mark("Story " + key)
		if is_instance_valid(view.port_ui) and view.port_ui.is_cutscene_active():
			if _usable(view._town_next):
				if not await _press(view._town_next,"street conversation"):
					return false
			else:
				_key(KEY_ENTER)
				await _frames()
			continue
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
			button = _find_button(choices, "放弃收编")
			if button == null:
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
		if not await _resolve_story():
			return false
		if view.game.campaign.is_complete():
			return true
		if Game._room_slot(view.game.location, view.game.seville_slot) != 4 and not await _enter(4):
			return false
	if not _expect(view.game._story_quiet(), "The inn story did not clear after three attempts."):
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
		"The inn must advance one day and wake Catalina at %02d:00." % hour)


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
		"story": game.campaign.save_state(), "fame": [game.adventure_fame,game.piracy_fame,game.economy.trade_fame],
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
	if is_instance_valid(view) and view.game != null:
		stages[view.game.campaign.stage] = true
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
			payload["state"] = view.game.campaign.save_state()
			payload["ship"] = view.game.fleet_yard_roster()
			payload["location"] = [view.game.location,view.game.seville_slot,view.game.seville_tick]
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
	print("LEDGER ", JSON.stringify({"days_elapsed": game._bank_elapsed_days if game != null else 0,
		"wall_seconds": float(Time.get_ticks_msec() - started_at) / 1000.0,
		"gold": game.balance if game != null else 0, "piracy_fame": game.piracy_fame if game != null else 0,
		"ports": ports, "stages": stages.keys(), "prizes_sold": sold, "battle_retries": retries,
		"trade_proceeds": trading_gold, "sailors_hired": sailors_hired, "storm_oils_used": storm_oils_used,
		"battles_won": battles_won, "duels_won": duels_won, "duels_lost": duels_lost, "departure_retries": departure_retries,
		"story_scenes": story_scenes, "saves_verified": checks,
		"adventure_fame": game.adventure_fame if game != null else 0,
		"trade_fame": game.economy.trade_fame if game != null else 0,
		"water_samples": water_samples, "land_overlaps": land_overlaps, "epilogue": epilogue}))
	print("FAILURES: ", failures)
	quit(0 if failures == 0 and epilogue else 1)
