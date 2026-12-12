extends "joao_full_campaign_bot_qa.gd"
## Otto's live campaign. Inherit the reference bot's viewport input, walking,
## A* chart, stores, recruitment, inn, trade, guild and manual save controls.
## The project main scene is res://opening.tscn (script opening_view.gd).
## No gameplay method is invoked to change the campaign.

const Otto := preload("res://otto_story.gd")
const Profiles := preload("res://captain_profiles.gd")
const OTTO_APPDATA := "f:/dsh/tools/godot-appdata-bot-otto"
const LONDON := 29
const DOMINGO := 48
const CAYENNE := 56
const STAGES := [
	"AUDIENCE", "YARD", "PIER", "MATTHEW", "SCOUT", "SEVILLE", "STEAL",
	"LAUNCH", "PURSUER", "FIRST_BATTLE", "FIVE_THOUSAND", "GHOST", "MARKET",
	"MEETING", "INTELLIGENCE", "REPORT", "ROYAL_ORDER", "GUILD", "ARMADA_ONE",
	"ARMADA_TWO", "INTERCESSION", "THIRTY_THOUSAND", "CHALLENGE", "APPOINTMENT",
	"LAST_BATTLE", "HOMECOMING", "COMPLETE"
]
const OTTO_WALL_LIMIT := 10800
var seen_stages: Array[String] = []
var fame_jobs := 0
var verified_phase := -1
var ending_at_palace := false


func _run() -> void:
	started_at = Time.get_ticks_msec()
	var app := OS.get_environment("APPDATA").replace("\\", "/").trim_suffix("/").to_lower()
	var user_dir := OS.get_user_data_dir().replace("\\", "/").simplify_path().to_lower()
	if app != OTTO_APPDATA or not user_dir.begins_with(OTTO_APPDATA + "/"):
		_fail("Otto requires %s. APPDATA=%s, user://=%s" % [OTTO_APPDATA, app, user_dir])
		_finish(false)
		return
	print("ISOLATION ", user_dir)
	root.size = Vector2i(960, 540)
	physics_frame.connect(_sample_water)
	process_frame.connect(_watchdog)
	await _mount_title()
	var reached := await _play_campaign()
	_finish(reached)


func _watchdog() -> void:
	if finished:
		return
	if Time.get_ticks_msec() - started_at > OTTO_WALL_LIMIT * 1000:
		_fail("Time limit reached while playing Otto.")
		_finish(false)
		return
	_record_story()


func _record_story() -> void:
	if not is_instance_valid(view) or view.game == null or view.game.captain_id != "otto":
		return
	var story := view.game.otto
	var chapter: String = STAGES[story.stage]
	if chapter not in seen_stages:
		seen_stages.append(chapter)
		_mark("Stage " + chapter)
	if story.scene != "":
		story_scenes["otto_story.gd/" + story.scene] = true
		if story.scene == "ending":
			ending_at_palace = view.game.current_port_id() == LONDON and view.game.seville_slot == 5


func _continuity() -> Dictionary:
	var state := super._continuity()
	var game := view.game
	state.story = game.otto.save_state()
	state.captain = game.captain_id
	state.fame = [game.piracy_fame, game.adventure_fame, game.economy.trade_fame]
	state.guild = game.guild_jobs.job.duplicate(true)
	state.rations = game.sea_ration_percent.duplicate()
	return state


func _play_campaign() -> bool:
	if not await _opening() or not await _seville():
		return false
	if not await _earn_piracy(30000) or not await _meeting():
		return false
	if not await _room(1, Otto.INTELLIGENCE, "bargain") or not _expect(view.game.otto.offer_paid
			and view.game.otto.informed, "The London intelligence bargain did not settle."):
		return false
	if not await _room(3, Otto.REPORT):
		return false
	if not await _room(3, Otto.ROYAL_ORDER, "royal_order"):
		return false
	if not await _voyage_to(LONDON) or not await _room(5, Otto.GUILD, "audience") \
			or not await _room(6, Otto.ARMADA_ONE, "guild"):
		return false
	if not await _save_reload("London orders and Nantes target") or not await _armada():
		return false
	return await _homecoming()


func _opening() -> bool:
	_begin("Select Otto and confirm his name", "opening_view.gd:660-855")
	if not _expect(view.page == "title" and view.game == null, "Expected a fresh Title.") \
			or not await _press_text(view, "新游戏"):
		return false
	var card := view.find_child("otto", true, false)
	if not await _press(_find_button(card), "Otto Baynes"):
		return false
	var dialog := view.find_child("CaptainConfirmDialog", true, false)
	var entry := dialog.find_child("CaptainNameInput", true, false) as LineEdit if dialog != null else null
	var expected := str(Profiles.ROWS.otto[1])
	if not _expect(view.page == "select" and entry != null and entry.editable and entry.text == expected,
			"The campaign card must offer Otto's default name.") or not await _press_named(dialog, "ConfirmCaptain"):
		return false
	var overwrite := view.find_child("ReplaceSaveDialog", true, false)
	if is_instance_valid(overwrite) and not await _press_named(overwrite, "ConfirmReplaceSave"):
		return false
	if not _expect(view.page == "play" and view.game != null and view.game.captain_id == "otto"
			and view._captain_display_name() == expected and view.game.current_port_id() == LONDON,
			"Otto must start in London.") or not await _speed_up():
		return false
	_visit_port(LONDON)
	if not await _room(5, Otto.YARD, "commission") or not _expect(view.game.has_privateer_permit(3),
			"The King must grant Otto an English privateering permit."):
		return false
	if not await _room(2, Otto.PIER, "simpleton") or not await _room(3, Otto.MATTHEW, "pier"):
		return false
	if not await _room(1, Otto.SCOUT, "matthew_joins") or not _expect("马修" in view.game.crew_names,
			"Matthew did not join after the tavern duel."):
		return false
	return await _save_reload("London after Matthew joins")


func _seville() -> bool:
	if not await _depart(15) or not _stage(Otto.SEVILLE) or not await _set_rations(25):
		return false
	if not await _sail_to_port(SEVILLE) or not await _room(1, Otto.STEAL, "seville") \
			or not await _room(3, Otto.LAUNCH, "bacchus"):
		return false
	var ship := view.game.fleet_yard_roster()[0]
	if not _expect(ship.type == "bacchus" and ship.guns == 70 and view.game.sailors == 150,
			"Seville must hand over the staffed Bacchus."):
		return false
	var cash := view.game.balance
	if not await _depart() or not _stage(Otto.PURSUER) or not _expect(view.game.balance == cash + 10000,
			"The launch scene must award 10,000 gold."):
		return false
	if not await _sail_to_port(SEVILLE) or not await _room(2, Otto.FIRST_BATTLE, "pursuer"):
		return false
	if not await _depart() or not await _mission_contact() or not _stage(Otto.FIVE_THOUSAND):
		return false
	if not _expect(view.game.piracy_fame == 2152, "Expected 1,652 battle fame and 500 victory fame.") \
			or not await _sail_to_port(SEVILLE) or not await _repair_if_needed():
		return false
	if not await _save_reload("Seville after Loyola") or not await _buy_for(VENICE):
		return false
	return await _voyage_to(VENICE) and await _sell_cargo()


func _stage(expected: int) -> bool:
	_record_story()
	return _expect(view.game.otto.stage == expected, "Expected %s, reached %s." % [
		STAGES[expected], STAGES[view.game.otto.stage]])


func _room(slot: int, expected: int, scene := "") -> bool:
	_begin("Walk to %s for %s" % [view.game.facility_name(slot), STAGES[expected]], "otto_story.gd:39-95")
	if not await _enter(slot) or not await _resolve_story():
		return false
	if not _stage(expected) or (scene != "" and not _expect(story_scenes.has("otto_story.gd/" + scene),
			"Missed the " + scene + " scene.")):
		return false
	if view.game.otto.is_complete() or Game._room_slot(view.game.location, view.game.seville_slot) < 0:
		return true
	return await _leave()


func _meeting() -> bool:
	if not await _voyage_to(LONDON) or not await _room(1, Otto.GHOST, "ghost_story") \
			or not await _room(3, Otto.MARKET, "ghost"):
		return false
	if not await _sleep(8) or not await _room(0, Otto.MEETING, "market"):
		return false
	_begin("Meet Catalina at the tavern two hours later", "otto_story.gd:54-70")
	if not await _enter(1) or not await _resolve_story():
		return false
	if _has_action("otto_wait_meeting"):
		if not await _press_action("otto_wait_meeting") or not await _resolve_story():
			return false
	if not _stage(Otto.INTELLIGENCE) or not _expect(story_scenes.has("otto_story.gd/meeting")
			and not story_scenes.has("otto_story.gd/missed"), "Missed the appointment with Catalina."):
		return false
	return await _leave()


func _armada() -> bool:
	if not await _hire_flagship_crew(160) or not await _repair_if_needed() or not await _fit_figurehead():
		return false
	if not await _select_flagship_refit("arm"):
		return false
	var yard := view._shipyard_panel
	var amount := yard._detail.find_child("ShipyardAmount_first", true, false) as LineEdit
	if not await _choose_option(yard._option, 0) or not await _set_number(amount, 70) \
			or not await _press(yard._confirm, "refit Bacchus") or not await _leave():
		return false
	if not _expect(view.game.campaign_flagship_profile().gun_kind == "cannon",
			"The shipyard did not install the quoted refit."):
		return false
	if not await _depart(30) or not await _mission_contact() or not _stage(Otto.ARMADA_TWO):
		return false
	if not await _sail_to_port(NANTES) or not await _repair_if_needed() or not await _voyage_to(MADEIRA):
		return false
	if not await _voyage_to(CAYENNE) or not await _room(1, Otto.ARMADA_TWO, "caribbean_tip"):
		return false
	if not await _repair_if_needed() or not await _depart(-1) or not await _mission_contact() \
			or not _stage(Otto.INTERCESSION):
		return false
	if not await _sail_to_port(DOMINGO) or not await _repair_if_needed() or not await _voyage_to(CAYENNE):
		return false
	if not await _depart(-1) or not await _mission_contact() or not _stage(Otto.THIRTY_THOUSAND):
		return false
	# Leave the spared fleet alone. A second attack would violate the promise.
	if not await _sail_to_port(CAYENNE) or not await _room(3, Otto.CHALLENGE):
		return false
	return _expect(view.game.otto.promise_warnings == 0 and not view.game.otto.promise_penalty,
		"Otto must keep his promise at the Amazon.")


func _homecoming() -> bool:
	if not await _voyage_to(MADEIRA) or not await _voyage_to(BORDEAUX) or not await _repair_if_needed():
		return false
	if not await _room(1, Otto.APPOINTMENT, "accepted_challenge") or not _expect(view.game.otto.challenged,
			"Otto must accept the challenge."):
		return false
	if not await _save_reload("Bordeaux challenge accepted") or not await _enter(4) or not await _resolve_story():
		return false
	if not _stage(Otto.LAST_BATTLE) or not await _press_action("otto_wait_date"):
		return false
	if not _expect(view.game._bank_elapsed_days == view.game.otto.due, "The inn did not reach the appointed day.") \
			or not await _leave() or not await _depart(30):
		return false
	if not await _mission_contact() or not _stage(Otto.HOMECOMING) or not await _sail_to_port(BORDEAUX):
		return false
	if not await _repair_if_needed() or not await _voyage_to(LONDON) or not await _room(5, Otto.COMPLETE, "ending"):
		return false
	_begin("Check Otto's artwork and skip one epilogue scene", "opening_view.gd:965-989")
	var ending := view._epilogue as Epilogue
	if not _expect(ending_at_palace and is_instance_valid(ending) and ending.is_visible_in_tree()
			and ending.captain == "otto" and ending.phase == 0 and ending.picture.is_visible_in_tree()
			and ending.picture.size.x > 0 and ending.picture.size.y > 0 and ending.picture.texture != null
			and ending.picture.texture.resource_path.ends_with("/epilogue_otto.png"),
			"Expected Otto's visible ending artwork after the London palace audience."):
		return false
	if not await _press_text(view, "跳至下一幕") or not _expect(ending.phase == 1 and ending.caption.visible,
			"The live skip button did not show the second caption."):
		return false
	verified_phase = ending.phase
	_mark("EpilogueView for Otto, phase 0 to 1")
	_expect(seen_stages == STAGES and checks.size() >= 2 and water_samples > 0 and land_overlaps == 0
		and battles_won.size() == 4 and fame_jobs > 0 and sailors_hired > 0,
		"Incomplete stage, battle, save, economy, recruitment or water coverage.")
	return true


func _drain_story(stop := Callable()) -> bool:
	for turn in 420:
		_record_story()
		if stop.is_valid() and stop.call():
			return true
		var town: PortUI = view.port_ui
		if is_instance_valid(town) and town.is_cutscene_active():
			if town.is_cutscene_motion_busy():
				_key(KEY_ENTER)
				await _frames()
			elif _usable(view._town_next):
				if not await _press(view._town_next, "palace approach"):
					return false
			else:
				await _frames()
			continue
		var interior := view._interior
		if not is_instance_valid(interior) or interior.view_mode != Interior.Mode.STORY:
			return await _wait_for_facility_entry()
		var stage := view._live_stage
		if is_instance_valid(stage) and interior.is_ancestor_of(stage) and stage.is_motion_busy():
			_mouse(_point(stage))
			await _frames()
			continue
		var button := interior._story_page_next
		if not _usable(button):
			var choices := interior.story_actions()
			for label in ["听听消息", "还价", "接受约战", "继续"]:
				button = _find_button(choices, label)
				if _usable(button):
					break
			if not _usable(button):
				button = _find_button(choices)
		if not _expect(_usable(button), "Story lacks a usable choice or next button.") \
				or not await _press(button, button.text):
			return false
	return _expect(false, "Dialogue did not resolve in 420 inputs.")


func _resolve_story(allow_departure_recovery := false) -> bool:
	for segment in 16:
		if not await _drain_story():
			return false
		var story := view.game.otto
		if story.duel != null:
			if not await _matthew(story.duel):
				return false
		elif story.battle != null:
			if not await _play_naval():
				return false
		else:
			return _expect(story.scene.is_empty() and (allow_departure_recovery or not view.game.voyage_lost),
				"Otto's story was interrupted before reaching the next playable screen.")
	return _expect(false, "Encounter did not resolve.")


func _matthew(duel: Duel) -> bool:
	_begin("Play Matthew's tavern duel", "opening_view.gd:990-997")
	for exchange in Duel.EXCHANGES:
		var state := duel.snapshot()
		if state.result != "":
			break
		if not await _play_card(view.find_child("MatthewDuel", true, false), state):
			return false
	var outcome := str(duel.snapshot().result)
	match outcome:
		"win": duels_won.append("matthew")
		"loss": duels_lost.append("matthew")
		"draw": pass
		_: return _expect(false, "Matthew duel did not end.")
	_mark("Matthew duel " + outcome)
	return _expect(view.game.otto.scene == "matthew_" + outcome, "Duel result and story disagree.")


func _play_naval() -> bool:
	# All four story battles share one board. Keep a gap of three hexes
	# after the enemy moves, then use the tactical attack menu each turn.
	var story := view.game.otto
	var battle: Game.NavalBattle = story.battle
	var title := str(STAGES[story.stage]) + " / " + story.mission_name()
	_begin(title, "otto_story.gd:247-278")
	for turn in 40:
		var state := battle.snapshot()
		# Otto's tactical view is mounted without an explicit node name.
		var screen: NavalView
		for child in view._body.get_children():
			if child is NavalView and child.is_visible_in_tree():
				screen = child
				break
		if not _expect(is_instance_valid(screen), "Missing live Otto tactical view."):
			return false
		if state.result != "":
			if not _expect(state.result == "win", "Battle result " + str(state.result)) \
					or not await _press_named(screen, "fleet_finish") \
					or not _expect(story.battle == null and not story.scene.is_empty(), "No victory after settlement."):
				return false
			battles_won.append(title)
			_mark("Won " + title)
			return true
		if not tactical_info_checked:
			if not await _press_named(screen, "InformationTab") or not await _press_named(screen, "EnemyFleetTab") \
					or not await _press_named(screen, "CloseBattleInfo"):
				return false
			tactical_info_checked = true
		var order := "fire_0"
		if state.choose_heading:
			order = "head_move_north"
		elif state.turn == 1:
			order = "move_northeast"
		elif state.turn == 2:
			order = "move_north"
		if not await _naval_order(screen, state.actions, order):
			return false
	return _expect(false, "Tactical action limit reached.")


func _depart(days := 15, test_steppers := false) -> bool:
	# The Bacchus is the story galleon. Keep a full navigation watch and
	# enough crew for its battery, paying actual tavern prices.
	var game := view.game
	if game.otto.stage >= Otto.FIVE_THOUSAND and game.sailors < 85 \
			and not await _hire_flagship_crew(110, 3000):
		return false
	if not await super._depart(days, test_steppers) or not await _resolve_story():
		return false
	if game.sea_ration_percent.food != 25 and game.otto.stage > Otto.SEVILLE:
		return await _set_rations(25)
	return true


func _earn_piracy(target: int) -> bool:
	# The Guild explicitly pays piracy AND adventure fame for on-time debt
	# jobs. Work out of Venice before returning to London. Read each offer
	# and take it only when an ordinary round trip is practical.
	if not await _voyage_to(VENICE):
		return false
	for job in 250:
		if view.game.piracy_fame >= target:
			return true
		if fame_jobs == 8 and not await _fit_figurehead():
			return false
		_begin("Venice Guild commission %d" % (job + 1), "joao_opening.gd:4932-5092")
		if not await _accept_debt() or not await _start_nearby_debt():
			return false
		var pending := view.game.guild_jobs.job
		if not _expect(pending.phase == Game.GuildJobs.ACTIVE, "Bank did not issue a debt commission."):
			return false
		var record := int(pending.borrower)
		if not await _leave() or not await _collect_debt(record) or not await _voyage_to(VENICE) or not await _enter(8):
			return false
		var game := view.game
		var piracy := game.piracy_fame
		var adventure := game.adventure_fame
		var cash := game.balance
		var terms := game._guild_terms(game.guild_jobs.job)
		var on_time := game._bank_elapsed_days <= int(game.guild_jobs.job.deadline)
		var reward := int(terms.reward) if on_time else floori(float(terms.reward) * 0.5)
		if not await _press_action("guild_job_claim") \
				or not _expect(game.guild_jobs.job.is_empty() and game.balance == cash - int(terms.principal) + reward
				and game.piracy_fame == piracy + (int(terms.piracy) if on_time else 0)
				and game.adventure_fame == mini(50000, adventure + (int(terms.adventure) if on_time else 0)),
				"The real bank settlement did not match its quote, deadline and fame."):
			return false
		guild_jobs_completed += 1
		if on_time:
			fame_jobs += 1
		_mark("Guild job %d, +%d piracy, +%d adventure, %d gold fee" % [
			guild_jobs_completed, game.piracy_fame - piracy, game.adventure_fame - adventure, reward])
		if not await _leave():
			return false
	return _expect(false, "Guild commissions did not reach the required fame.")


func _finish(epilogue: bool) -> void:
	if finished:
		return
	finished = true
	if not epilogue and failures == 0:
		_fail("Campaign stopped before the epilogue.")
	var game: Game = view.game if is_instance_valid(view) else null
	print("LEDGER ", JSON.stringify({
		"captain": game.captain_id if game != null else "", "epilogue": epilogue, "phase": verified_phase,
		"days_elapsed": game._bank_elapsed_days if game != null else 0,
		"wall_seconds": float(Time.get_ticks_msec() - started_at) / 1000.0,
		"adventure_fame": game.adventure_fame if game != null else 0,
		"piracy_fame": game.piracy_fame if game != null else 0,
		"trade_fame": game.economy.trade_fame if game != null else 0,
		"gold": game.balance if game != null else 0, "ports": ports,
		"battles_won": battles_won, "duels_won": duels_won, "duels_lost": duels_lost,
		"story_scenes": story_scenes, "stages": seen_stages, "saves_verified": checks,
		"water_samples": water_samples, "land_overlaps": land_overlaps,
		"guild_jobs_completed": guild_jobs_completed, "on_time": fame_jobs,
		"sailors_hired": sailors_hired, "trades": trades, "departure_retries": departure_retries,
		"ending_at_london_palace": ending_at_palace}))
	print("FAILURES: ", failures)
	quit(0 if epilogue and failures == 0 else 1)
