extends SceneTree

const Opening := preload("res://joao_opening.gd")
const OpeningScene := preload("res://opening.tscn")
const ShipyardPanel := preload("res://interior_ui/scripts/shipyard_menu_panel.gd")
const OfficerPanel := preload("res://interior_ui/scripts/officer_assignment_panel.gd")
const Portraits := preload("res://character_portraits.gd")
const CAPTURE_DIR := "F:/dsh/tools/godot-appdata"

var failures := 0
var assertions := 0
var screen := Vector2i.ZERO
var safe := Rect2()
var capture := false
var last_request := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	capture = "--capture-r7d" in OS.get_cmdline_user_args()
	if capture and DisplayServer.get_name() == "headless":
		_check(false, "GPU captures require a window rendering driver")
		_finish()
		return
	create_timer(60.0).timeout.connect(func():
		_check(false, "QA completed before timeout")
		_finish()
	)
	for dimensions in [Vector2i(960, 540), Vector2i(1158, 540)]:
		screen = dimensions
		root.size = screen
		var mobile := screen.x > 960
		safe = Rect2(Vector2(34, 10), Vector2(screen) - Vector2(60, 24)) if mobile else Rect2(Vector2.ZERO, Vector2(screen))
		await _settle()
		_check(root.get_visible_rect().size.is_equal_approx(Vector2(screen)), "viewport matches target resolution")
		await _test_shipyard(mobile)
		await _test_officers(mobile)
	_finish()


func _finish() -> void:
	print("ASSERTIONS: ", assertions)
	print("FAILURES: ", failures)
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	assertions += 1
	if not ok:
		failures += 1
	print("%s %dx%d %s" % ["PASS" if ok else "FAIL", screen.x, screen.y, label])


func _settle() -> void:
	for _frame in 5:
		await process_frame


func _game() -> Opening:
	var game := Opening.new()
	game.location = "square"
	game.seville_tick = 28
	game._ship = true
	game._commissioned = true
	game._enrico = true
	game._tavern_gift = true
	game._visited_mother = true
	game.balance = 24860
	game._sailors = 20
	game.configure_campaign_flagship("coastal_caravel")
	game._set_ship_supply(0, "food", 15)
	game._set_ship_supply(0, "water", 15)
	return game


func _live_facility(game: Opening) -> Control:
	var view: Control = OpeningScene.instantiate()
	view.page = "play"
	view.game = game
	root.add_child(view)
	view.crt = false
	view.music.set_muted(true)
	view._render()
	if is_instance_valid(view._live_stage):
		view._live_stage.skip_active_walk()
	return view


func _test_shipyard(mobile: bool) -> void:
	var game := _game()
	game._fleet_hull = 21
	game.sailing_weather.rudder_wear = 3
	_check(game.act("yard"), "entered the live shipyard")
	if mobile:
		_check(game.act("fleet_yard_used_0", 8, 0, "晨潮号") and game.fleet_prizes.size() == 1,
			"prepared second vessel for remodelling")
		game.consume_notice()
	var snapshot := game.shipyard_menu_snapshot()
	var categories: Array = snapshot.categories
	_check(categories.map(func(row: Dictionary): return row.id) == ["build", "buy_used", "repair", "sell", "remodel", "invest"],
		"snapshot has the six ordered shipyard categories")
	_check(not categories[1].items.is_empty() and not categories[2].items.is_empty(),
		"current port stock and damaged vessels are included")
	if not mobile:
		_check(not categories[3].enabled and categories[3].reason.contains("一艘"), "sole flagship has an explicit sale restriction")

	var view := _live_facility(game)
	await _settle()
	var left: Control = view._interior.left_wing_body()
	var right: Control = view._interior.right_wing_body()
	view._interior.clear_ledger()
	var panel := ShipyardPanel.new()
	panel.populate(snapshot)
	panel.mount_split_wings(left, right)
	panel.action_requested.connect(func(action: String, payload: Dictionary):
		last_request = action
		game.apply_shipyard_menu_action(action, payload)
		panel.populate(game.shipyard_menu_snapshot())
	)
	await _settle()
	var grid := panel.find_child("ShipyardMainGrid", true, false) as GridContainer
	_check(grid != null and grid.columns == 2 and grid.get_child_count() == 6, "real left wing contains a two-column grid")
	if grid == null:
		view.queue_free()
		return
	var ratio_ok := true
	for button: Button in grid.get_children():
		ratio_ok = ratio_ok and absf(button.size.x - button.size.y * 4.0 / 3.0) < 3.0
	_check(ratio_ok and _controls_fit(grid, left.get_parent().get_global_rect()), "all six 4:3 cards fit, touch height ≥ 44 and no overlap")
	_check(right.has_node("ShipyardDetails") and is_instance_valid(view._live_stage), "detail wing and live room mount separately")
	if capture and not mobile:
		await _capture("r7d-shipyard-l1-pc.png")

	await _click(grid.find_child("Category_remodel", true, false) as Button)
	var refits := panel.find_child("RemodelCategories", true, false) as GridContainer
	_check(refits != null and refits.get_children().map(func(button: Button): return button.name).slice(0, 4)
		== [&"Refit_figure", &"Refit_arm", &"Refit_layout", &"Refit_rename"]
		and panel.find_child("RemodelVessel", true, false) == null,
		"clicking 改造 opens the MD refit categories before ship selection")
	await _select_refit_ship(panel, "layout")
	_check(_controls_fit(panel, left.get_parent().get_global_rect()), "second-level left controls fit without overlap")
	var detail := right.get_node("ShipyardDetails") as Control
	_check(_controls_fit(detail, right.get_parent().get_global_rect()), "refit fields and right-side confirmation fit")
	await _click(detail.find_child("ShipyardAmount_first_More", true, false) as Button)
	if capture and mobile:
		await _capture("r7d-shipyard-l2-s23u.png")
	var refit := game.fleet_yard_quote("flagship", "layout", 31, 10, "")
	var refit_cash := game.balance
	await _click(detail.find_child("ShipyardConfirm", true, false) as Button)
	_check(not refit.is_empty() and game.balance == refit_cash - int(refit.price)
		and game.sailor_capacity(0) == 31 and game.hold_capacity() == 79,
		"the changed berth, hold and gunport ratio commits at the quote")

	await _select_refit_ship(panel, "sails")
	var rigs: Array[Node] = detail.find_children("*", "OptionButton", true, false)
	if not rigs.is_empty():
		var rig := rigs[0] as OptionButton
		var price := game.fleet_yard_quote("flagship", "sails", 0, 0, "square")
		var before := game.balance
		rig.select(1)
		rig.item_selected.emit(1)
		await _settle()
		await _click(detail.find_child("ShipyardConfirm", true, false) as Button)
		var loaded := Opening.new()
		var saved: Dictionary = JSON.parse_string(JSON.stringify(game.to_save()))
		_check(not price.is_empty() and last_request == "fleet_yard_service" and game.balance == before - int(price.price),
			"sail refit applies the quoted charge")
		_check(loaded.restore(saved) and loaded._yard_fittings.get("flagship", {}).get("rig") == "square"
			and int(loaded._yard_weather_fittings("flagship", "coastal_caravel", loaded._flagship_class()).wind_class) == 4,
			"sail refit and its wind profile survive save/load")
	else:
		_check(false, "sail refit exposes the fitting choices")
	await _select_refit_ship(panel, "arm")
	await _click(detail.find_child("ShipyardConfirm", true, false) as Button)
	_check(game._flagship_guns() == 1, "weapon service installs the chosen gun count")
	await _select_refit_ship(panel, "figure")
	await _click(detail.find_child("ShipyardConfirm", true, false) as Button)
	_check(game._yard_fittings.get("flagship", {}).get("figure") == 0, "figurehead service installs the selected carving")

	await _click(panel.find_child("BackToShipyardMenu", true, false) as Button)
	_check(panel.find_child("ShipyardMainGrid", true, false) != null, "clicking back restores the six categories")
	await _click(panel.find_child("Category_repair", true, false) as Button)
	var repair := game.fleet_yard_quote("flagship", "repair", 0, 0, "")
	var balance := game.balance
	await _click(detail.find_child("ShipyardConfirm", true, false) as Button)
	_check(not repair.is_empty() and game.balance == balance - int(repair.price)
		and game._flagship_hull() == game._flagship_hull_max() and game.sailing_weather.rudder_wear == 0,
		"one-click repair charges the quote and restores the flagship")
	await _click(panel.find_child("BackToShipyardMenu", true, false) as Button)
	await _click(panel.find_child("Category_repair", true, false) as Button)
	var vessel := panel.find_child("Vessel_flagship", true, false) as Button
	var confirm := detail.find_child("ShipyardConfirm", true, false) as Button
	_check(vessel != null and vessel.text.contains("100/100") and confirm != null and confirm.disabled,
		"repair remains accessible with a sound flagship and shows 100/100")

	await _click(panel.find_child("BackToShipyardMenu", true, false) as Button)
	await _click(panel.find_child("Category_build", true, false) as Button)
	var build: Dictionary = game.shipyard_menu_snapshot().categories[0].items[0]
	_check(build.has_all(["hull", "propulsion", "rudder", "capacity", "days", "price"]) and _controls_fit(detail, right.get_parent().get_global_rect()),
		"new-construction screen contains all six quoted fields and fits its wing")
	balance = game.balance
	await _click(detail.find_child("ShipyardConfirm", true, false) as Button)
	_check(game.balance == balance - int(build.price) and game._fleet_yard.contract("0").get("id") == build.id,
		"confirming construction creates the live contract at the displayed price")

	for slot in 5:
		game._fleet_yard.remove_used_lot(0, slot)
	panel.populate(game.shipyard_menu_snapshot())
	await _settle()
	await _click(panel.find_child("BackToShipyardMenu", true, false) as Button)
	var used_button := panel.find_child("Category_used", true, false) as Button
	_check(used_button != null and used_button.disabled and used_button.tooltip_text.contains("暂无二手船"),
		"empty stock visibly disables the secondhand category")
	view.queue_free()
	await _settle()


func _select_refit_ship(panel: ShipyardPanel, service: String) -> void:
	await _click(panel.find_child("Refit_" + service, true, false) as Button)
	var selector := panel.find_child("RemodelVessel", true, false) as OptionButton
	var ready := selector != null and selector.is_visible_in_tree() and selector.item_count > 0
	_check(ready and selector.selected == -1 and selector.get_item_metadata(0).id == "flagship",
		"%s asks for a vessel with the flagship first" % service)
	if ready:
		selector.select(0)
		selector.item_selected.emit(0)
		await _settle()


func _test_officers(mobile: bool) -> void:
	var game := _game()
	_check(game.act("yard") and game.act("fleet_yard_used_0", 8, 0, "晨潮号")
		and game.fleet_prizes.size() == 1 and game.act("back"),
		"prepared a genuine vessel for the captain appointment")
	game._departed = true
	game.location = "seville"
	game.seville_tick = 28
	_check(game.act("tavern") and game.officer_facility() == 1, "entered the Seville tavern through the facility action")
	var snapshot := game.officer_roster_snapshot()
	var people: Array = snapshot.members + snapshot.candidates
	_check(snapshot.members.size() >= 3 and not snapshot.candidates.is_empty()
		and people.all(_complete_officer), "all members and local candidates have complete dossier fields")
	var rocco: Dictionary = snapshot.members[1]
	_check(rocco.age == 65 and rocco.nationality == "葡萄牙" and rocco.skills["测量"] and rocco.skills["炮术"]
		and not rocco.derived.has("age"), "the story mate uses the matching reference age, nationality and skill bits")
	var view := _live_facility(game)
	await _settle()
	var panel := OfficerPanel.new()
	var samples := VBoxContainer.new()
	for score in [79, 80, 81]:
		panel._ability(samples, "知识", score, "推算")
		var number := samples.get_child(-1).get_child(-1) as Label
		var expected := OfficerPanel.InteriorSkin.COL_GREEN if score > 80 else OfficerPanel.InteriorSkin.COL_INK
		_check(number.get_theme_color("font_color") == expected, "ability threshold at %d" % score)
	samples.free()
	panel.name = "HeadquartersRoster"
	panel.open_roster(snapshot, true)
	view.add_child(panel)
	panel.position = safe.position + Vector2(12, 8)
	panel.size = safe.size - Vector2(24, 16)
	panel.action_requested.connect(func(action: String, payload: Dictionary):
		last_request = action
		game.apply_officer_action(action, payload)
		panel.populate(game.officer_roster_snapshot())
	)
	await _settle()
	var candidate_id := str(panel._active.get("id", ""))
	var candidate_name := str(panel._active.get("name", ""))
	_check(panel._page == OfficerPanel.Page.RECRUIT and panel._active.get("recruitable", false),
		"recruitment shortcut opens the tab on a tavern guest")
	_check(_dossier_fits(panel) and _controls_fit(panel, safe), "complete recruit dossier, tabs and actions fit")
	var offer := game._current_officer_offer(candidate_id)
	_check(not game.officer_response(offer).is_empty() and game.last_recruit_feedback.speaker == candidate_name
		and game.last_recruit_feedback.outcome == "affection", "the legacy invite check also publishes a named refusal")
	await _click(panel.find_child("InviteOfficer", true, false) as Button)
	_check(_reply_shown(game, panel, candidate_name, "affection") and not game.recruit_roster.is_hired(candidate_id),
		"clicking 邀请入伙 shows the guest's refusal, name and portrait in place")

	var cash := game.balance
	await _click(panel.find_child("TreatOfficer", true, false) as Button)
	_check(_reply_shown(game, panel, candidate_name, "treated") and game.balance < cash,
		"treating a guest spends the price and shows the reply immediately")
	for _round in 12:
		var updated_offer := game._current_officer_offer(candidate_id)
		if int(updated_offer.get("loyalty", 0)) > 30:
			break
		game.treat_officer(candidate_id)
	panel.populate(game.officer_roster_snapshot())
	await _settle()
	await _click(panel.find_child("InviteOfficer", true, false) as Button)
	_check(_reply_shown(game, panel, candidate_name, "experience"), "experience refusal has an explicit character reply")
	game.voyage_experience.navigation = 45
	game.voyage_experience.combat = 40
	game.balance = 0
	await _click(panel.find_child("InviteOfficer", true, false) as Button)
	_check(_reply_shown(game, panel, candidate_name, "funds"), "insufficient wage funds have an explicit character reply")
	game.balance = cash
	for id: String in game.recruit_roster._catalog:
		if game.officer_capacity_count() >= game.RecruitRoster.MAX_OFFICERS:
			break
		if id != candidate_id:
			game.recruit_roster._officers.append(id)
	await _click(panel.find_child("InviteOfficer", true, false) as Button)
	_check(_reply_shown(game, panel, candidate_name, "full"), "full roster has an explicit character reply")
	game.recruit_roster._officers.clear()
	await _click(panel.find_child("InviteOfficer", true, false) as Button)
	_check(_reply_shown(game, panel, candidate_name, "joined") and game.recruit_roster.is_hired(candidate_id),
		"a successful invitation joins the guest and keeps the reply visible")

	await _click(panel.find_child("OfficerTab1", true, false) as Button)
	_check(panel._page == OfficerPanel.Page.ROSTER and not panel._actions.visible,
		"roster tab switches to read-only dossiers")
	await _click(panel.find_child("OfficerTab0", true, false) as Button)
	await _click(panel.find_child("Officer_" + candidate_id, true, false) as Button)
	await _click(panel.find_child("Appoint_accountant", true, false) as Button)
	_check(game.crew_officer("flagship", "accountant") == candidate_id
		and panel._active.get("role", "") == "会计", "appointment click changes the model post and dossier badge")
	_check(_dossier_fits(panel) and _controls_fit(panel, safe), "full appointments and portrait reply fit together")
	if capture and not mobile:
		await _capture("r7d-officer-panel-pc.png")

	await _click(panel.find_child("AppointCaptain", true, false) as Button)
	await _click(panel.find_child("ConfirmCaptain", true, false) as Button)
	var escort_id := str(game.fleet_prizes[0].id)
	_check(game.crew_officer(escort_id, "captain") == candidate_id
		and game.crew_officer("flagship", "accountant").is_empty()
		and panel._active.get("ship_name") == "晨潮号", "captain picker moves the officer and shows the chosen ship")
	await _click(panel.find_child("Appoint_navigator", true, false) as Button)
	_check(game.crew_officer("flagship", "navigator") == candidate_id, "navigator appointment uses the existing crew post")
	await _click(panel.find_child("Appoint_vice", true, false) as Button)
	_check(game.crew_officer("flagship", "vice") == candidate_id, "vice appointment updates the flagship")
	await _click(panel.find_child("RelieveOfficer", true, false) as Button)
	_check(game.crew_officer("flagship", "vice").is_empty() and panel._active.get("role") == "候补",
		"relieving an officer clears the actual post and restores reserve status")
	await _click(panel.find_child("CrewAllocationShortcut", true, false) as Button)
	_check(last_request == "crew_allocation", "crew allocation has a direct action signal")
	var duplicate := game.hire_officer(candidate_id)
	_check(not duplicate and game.last_recruit_feedback.outcome == "already_joined"
		and game.last_recruit_feedback.portrait_key == candidate_id, "repeat invitation returns a named reply without duplicating the hire")
	view.queue_free()
	await _settle()


func _complete_officer(person: Dictionary) -> bool:
	return person.has_all(["id", "name", "portrait_path", "nationality", "age", "nav_lv", "combat_lv",
		"trade_lv", "attrs", "skills", "role", "ship_name", "loyalty", "salary", "recruitable",
		"recruit_action", "treat_action", "already_joined"]) and not str(person.portrait_path).is_empty() \
		and not str(person.nationality).is_empty() and int(person.age) > 0 \
		and person.attrs.has_all(OfficerPanel.ATTRS) and person.skills.has_all(OfficerPanel.SKILLS) \
		and not str(person.role).is_empty() and not str(person.ship_name).is_empty()


func _reply_shown(game: Opening, panel: OfficerPanel, speaker_name: String, outcome: String) -> bool:
	var speaker := panel.find_child("RecruitFeedbackSpeaker", true, false) as Label
	var message := panel.find_child("RecruitFeedbackText", true, false) as Label
	var portrait := panel.find_child("RecruitFeedbackPortrait", true, false) as TextureRect
	var feedback := game.last_recruit_feedback
	return feedback.get("outcome") == outcome and speaker != null and speaker.text == speaker_name \
		and message != null and message.is_visible_in_tree() and message.text == feedback.message \
		and portrait != null and Portraits.is_portrait(portrait.texture) \
		and game.last_action_notice == "%s：%s" % [speaker_name, message.text]


func _dossier_fits(panel: OfficerPanel) -> bool:
	var scroll := panel.find_child("DossierScroll", true, false) as ScrollContainer
	var dossier := panel.find_child("OfficerData", true, false) as Control
	var portrait := panel.find_child("DossierPortrait", true, false) as TextureRect
	var levels := panel.find_child("OfficerLevels", true, false) as Control
	var abilities := panel.find_child("OfficerAbilities", true, false) as GridContainer
	var skills := panel.find_child("OfficerSkills", true, false) as Control
	return scroll != null and dossier != null and scroll.get_global_rect().grow(1).encloses(dossier.get_global_rect()) \
		and portrait != null and Portraits.is_portrait(portrait.texture) and levels.get_child_count() == 3 \
		and abilities.columns == 2 and abilities.get_child_count() == 8 and skills.get_child_count() == 7


func _controls_fit(container: Control, visible_area: Rect2) -> bool:
	var occupied: Array[Rect2] = []
	for button: Button in container.find_children("*", "Button", true, false):
		if not button.is_visible_in_tree():
			continue
		var space := button.get_global_rect()
		if space.size.y < 44.0 or not visible_area.grow(1.0).encloses(space):
			print("Button outside target or too small ", button.name, " ", space, " within ", visible_area)
			return false
		for previous: Rect2 in occupied:
			if previous.intersects(space):
				print("Overlapping button ", button.name, " ", space, " with ", previous)
				return false
		occupied.append(space)
	return not occupied.is_empty()


func _click(button: Button) -> void:
	if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:
		_check(false, "target button is visible and enabled: %s" % (str(button.name) if is_instance_valid(button) else "missing"))
		return
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = button.get_global_rect().get_center()
		click.global_position = click.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		root.push_input(click, true)
	await _settle()


func _capture(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var target := CAPTURE_DIR.path_join(filename)
	_check(image != null and image.get_size() == screen and image.save_png(target) == OK, "captured " + target)
