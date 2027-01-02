extends "res://tests/gamepad_qa.gd"

const OfficerPanel := preload("res://interior_ui/scripts/officer_assignment_panel.gd")
var capture_dir := OS.get_environment("DOSSIER_CAPTURE_DIR")


func _run() -> void:
	create_timer(45.0).timeout.connect(func(): quit(2))
	preload("res://tests/replay_input.gd").isolate_helm()
	if DisplayServer.get_name() != "headless":
		root.unfocusable = true
		if capture_dir.is_empty() and not OS.get_cmdline_user_args().is_empty(): capture_dir = OS.get_cmdline_user_args()[0]
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(960, 540)
	_viewport.gui_embed_subwindows = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view = OpeningScene.instantiate()
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory = "user://officer_dossier_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.md_ui.switch(true)
	_check_emblems()
	var game := Game.new()
	game.start_east("ming", true)
	game.east.finish(game, 0)
	_check(game.act("door_2") and game.east.finish(game, 0) and game.act("to_street"), "longwind delivered")
	game.balance = 28740
	game._set_bank_account(12650, false)
	game.economy.grant_trade_fame(318)
	game.chart.fame = 211
	game.diplomacy.adjust_merchant_standing(7, 14)
	await _mount(game)
	_view._show_officer_roster()
	await _settle()
	var panel := _view._port_popup.find_child("OfficerAssignmentPanel", true, false) as OfficerPanel
	if not _check(is_instance_valid(panel), "real officer roster mounted"):
		_finish()
		return
	# Fleet appointments open on the duty page. Select Abilities just like
	# the player would before inspecting the portrait and attributes.
	panel.find_child("OfficerDossierTab0",true,false).pressed.emit()
	await _settle()
	var portrait := panel.find_child("DossierPortrait", true, false) as TextureRect
	_check(portrait.texture != null, "officer portrait shown")
	_check(panel.find_child("OfficerRadar", true, false) == null, "no radar")
	for name in ["OfficerLevels", "OfficerAbilities", "OfficerSkills", "Tile_nav_lv", "Tile_battle_lv", "AbilityRank"]:
		_check(panel.find_child(name, true, false) != null, name)
	_check(panel.find_child("OfficerAbilities", true, false).find_children("Ability_*", "Label", true, false).size() == 7,
		"seven attributes on the native page")
	_check(panel.find_child("Tile_luck",true,false)==null, "luck stays off the status page")
	var terms: Label = panel.find_child("OfficerTerms",true,false)
	_check("忠诚 " in terms.text and "月薪 " in terms.text and terms.text.ends_with(" 金币"), "full loyalty and monthly pay")
	_check(panel.find_child("AbilityRank",true,false).text=="爵位　"+str(game.admiral_status().rank), "rank follows title")
	for group in [["lead","nav","know","intuition"],["courage","sword","charm"]]:
		var column_end := -1.0
		var previous_y := -1.0
		for key in group:
			var rect: Rect2 = panel.find_child("Ability_"+key,true,false).get_global_rect()
			_check((column_end < 0 or rect.end.x == column_end) and rect.position.y > previous_y, key + " column alignment")
			column_end = rect.end.x
			previous_y = rect.position.y
	_check(panel.find_child("OfficerLevels", true, false).get_child_count() == 2, "only navigation and battle levels")
	_check(panel.find_child("NavLevelXP",true,false).text == "5 / 0" and panel.find_child("CombatLevelXP",true,false).text == "4 / 0", "Ming levels / earned XP")
	var skill_slots := panel.find_child("OfficerSkills", true, false)
	_check(skill_slots.get_child_count() == 6 and skill_slots.find_children("*", "Label", true, false).is_empty(),
		"skills only show icons and blank slots")
	var navigation_icon: TextureRect = panel.find_child("Tile_nav_lv", true, false)
	_check(navigation_icon.tooltip_text.begins_with("航海等级"), "icon retains mouse tooltip")
	var knowledge: Label = panel.find_child("Ability_know", true, false)
	var navigation: Label = panel.find_child("Ability_nav", true, false)
	_check(knowledge.get_theme_font("font") == panel.Digits.HIGH
		and navigation.get_theme_font("font") == panel.Digits.LIGHT, "high attributes are green")
	_check("出身" in panel.find_child("OfficerOrigin", true, false).text, "birth nationality has its own caption")
	_check(_within_dossier(panel, "OfficerSkills"), "all six skills fit in 960x540")
	await _capture("officer-abilities.png")
	var gamepad := _view.get_node("VoyageGamepad")
	var confirm := JOY_BUTTON_B if gamepad.circle_accept else JOY_BUTTON_A
	panel.find_child("OfficerLegendButton", true, false).grab_focus()
	await _press_pad(confirm)
	_check(panel.find_child("OfficerLegend", true, false) != null, "controller accept opens icon legend")
	_check(panel.find_child("Tile_luck",true,false)!=null, "luck remains available in legend")
	await _settle()
	_check(_within_dossier(panel, "OfficerLegend"), "legend and luck fully visible")
	await _capture("officer-legend.png")
	await _press_pad(confirm)
	_check(panel.find_child("OfficerLegend", true, false) == null, "controller accept closes legend")
	panel.find_child("OfficerDossierTab0", true, false).grab_focus()
	await _press_pad(JOY_BUTTON_RIGHT_SHOULDER)
	_check(panel.find_child("OfficerReputation", true, false) != null, "right shoulder opens rank and fame")
	var data := game.admiral_status()
	for pair in [["OfficerAllegiance", data.allegiance], ["OfficerRank", data.rank], ["OfficerCash", data.cash%10000], ["OfficerIngots", floori(float(data.cash)/10000)],
			["OfficerBank", data.bank], ["OfficerTradeFame", data.fame.trade], ["OfficerAdventureFame", data.fame.adventure]]:
		var item := panel.find_child(pair[0], true, false) as Label
		_check(is_instance_valid(item) and item.text == str(pair[1]), pair[0] + " follows actual captain data")
	_check(panel.find_child("Tile_bank", true, false) != null, "deposit has its own icon")
	for column in ["OfficerAccount", "OfficerFame", "OfficerContributions"]:
		var right := -1.0
		for row in panel.find_child(column,true,false).get_children():
			if not row is HBoxContainer: continue
			var value := row.get_child(-1) as Label
			var edge := value.get_global_rect().end.x
			_check((right < 0 or edge == right) and value.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT, column + " aligned")
			right = edge
	var contributions := panel.find_child("OfficerContributions", true, false)
	_check(is_instance_valid(contributions) and contributions.get_child_count() == data.contributions.size() + 1,
		"all countries have a contribution row")
	_check(_within_dossier(panel, "OfficerContributions"), "all contribution rows fit in 960x540")
	for row in data.contributions:
		var crest:=contributions.find_child("Crest_"+str(row.name),true,false) as TextureRect
		_check(is_instance_valid(crest) and crest.texture != null, "flag "+str(row.name))
	await _capture("officer-reputation.png")
	await _press_pad(JOY_BUTTON_LEFT_SHOULDER)
	_check(panel.find_child("OfficerAbilities", true, false) != null, "left shoulder returns to abilities")

	_check(panel.find_child("Ability_know", true, false).text=="88" and panel.find_child("Ability_charm", true, false).text=="80", "Ming captain knowledge and charm stay separate")
	for card in game.officer_roster_snapshot().members:
		_check(not card.has("trade_lv"), "no synthetic commercial level for "+card.name)
	panel.find_child("Officer_yuxi", true, false).grab_focus()
	await _press_pad(confirm)
	_check(panel.find_child("OfficerLevels",true,false).get_child_count()==2 and panel.find_child("NavLevelXP",true,false).text=="5 / 0" and panel.find_child("CombatLevelXP",true,false).text=="2 / 0", "yuxi levels and XP")
	_check(panel.find_child("Ability_know",true,false).text=="91" and panel.find_child("Ability_charm",true,false).text=="80","yuxi attributes")
	await _capture("officer-yuxi.png")
	panel.find_child("Officer_meihua", true, false).grab_focus()
	await _press_pad(confirm)
	_check(_viewport.gui_get_focus_owner()==panel.find_child("Officer_meihua",true,false),"keep the selected sailor focused")
	_check(panel.find_child("DossierPortrait", true, false).texture == Game.OfficerPortraits.for_person("李美华"), "real officer portrait for Meihua")
	_check(panel.find_child("OfficerLevels",true,false).get_child_count()==2 and panel.find_child("NavLevelXP",true,false).text=="4 / 0" and panel.find_child("CombatLevelXP",true,false).text=="2 / 0", "meihua levels and XP")
	_check(panel.find_child("Ability_know",true,false).text=="55" and panel.find_child("Ability_charm",true,false).text=="65","meihua attributes")
	await _capture("officer-meihua.png")
	panel.find_child("ShowDutyTable",true,false).pressed.emit()
	await _settle()
	var appoint: Button = panel.find_child("AppointDuty", true, false)
	_check(is_instance_valid(appoint) and not appoint.disabled and panel._duty=="vice", "vice appointment stays available")
	appoint.pressed.emit()
	await _settle()
	_check(game.crew_officer("flagship", "vice") == "meihua", "appointment applied by normal UI")
	panel.find_child("OfficerDossierTab1", true, false).pressed.emit()
	await _settle()
	_check(panel.find_child("OfficerService", true, false) != null and panel.find_child("OfficerCash", true, false) == null,
		"companion shows only her own known service record")
	panel.find_child("OfficerTab1", true, false).pressed.emit()
	await _settle()
	_check(panel.find_child("AppointDuty", true, false) == null and panel.find_child("ShowDutyTable",true,false)==null, "officer list remains read-only")

	_view._show_officer_roster(true)
	await _settle()
	panel = _view._port_popup.find_child("OfficerAssignmentPanel", true, false)
	_check(panel._page == OfficerPanel.Page.RECRUIT and panel.find_child("OfficerRadar", true, false) == null,
		"recruit shortcut uses the same dossier")
	# A full roster has 100 staff plus the admiral. A controller must
	# be able to reach, inspect and return from the very last record.
	var full := preload("res://tests/pc_roster_100_qa.gd").full_roster()
	var snapshot := full.officer_roster_snapshot()
	var last_id := str(snapshot.members.back().id)
	_view.game = full
	_view.slots.directory = "user://officer_full_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view._show_officer_roster()
	panel = _view._port_popup.find_child("OfficerAssignmentPanel", true, false)
	await _settle()
	_check("100 / 100" in panel._list_header.text and panel._list.get_child_count()==101, "100 available posts plus the admiral")
	for name in ["OfficerTab0","OfficerDossierTab1","OfficerLegendButton","OfficerWagesButton","AppointDuty","CloseOfficerRoster"]:
		var choice := panel.find_child(name,true,false) as Button
		_check(choice.has_meta("md_pointer") and choice.get_theme_stylebox("normal") is StyleBoxEmpty and choice.get_theme_stylebox("focus") is StyleBoxEmpty,"frameless " + name)
	var before_last := panel._list.get_child(99) as Button
	before_last.grab_focus()
	await _settle()
	await _press_pad(JOY_BUTTON_DPAD_DOWN)
	_check(_viewport.gui_get_focus_owner()==panel._list.get_child(100), "pad reaches 100th post")
	await _press_pad(confirm)
	await _settle()
	var last := panel._list.get_child(100) as Button
	_check(panel._active.id==last_id and last.has_focus(), "last entry still selected")
	_check(panel._list_scroll.get_global_rect().grow(2).encloses(last.get_global_rect()), "last entry fully scrolled into view")
	await _capture("officer-full.png")
	var payroll := panel.find_child("OfficerWagesButton", true, false) as Button
	payroll.grab_focus()
	await _press_pad(confirm)
	_check(_view._port_popup.name == &"OfficerWagesPanel", "payroll opens by controller")
	# The ledger has one column heading and a row per officer. Check the
	# rendered amounts and roles instead of looking for 101 repeated labels.
	var headers := _view._port_popup.find_children("*","Label",true,false).filter(func(line): return line.text=="月薪")
	_check(headers.size()==1, "one salary heading")
	if headers.size()==1:
		var records := []
		var table:Node=headers[0].get_parent().get_parent().get_parent()
		for row in table.get_children():
			if not row is HBoxContainer or row.is_ancestor_of(headers[0]):continue
			records.append(row.find_children("*","Label",true,false).map(func(cell):return cell.text))
		var expected:Array=snapshot.members.map(func(item):return [item.name,item.role,str(item.salary)])
		_check(records.size()==101 and records==expected, "payroll lists all 101 names, roles and salaries")
	_finish()


func _within_dossier(panel: OfficerPanel, node_name: String) -> bool:
	var body := panel.find_child(node_name, true, false) as Control
	var scroll := panel.find_child("DossierScroll", true, false) as ScrollContainer
	return is_instance_valid(body) and scroll.get_global_rect().grow(1).encloses(body.get_global_rect())


func _capture(filename: String) -> void:
	if capture_dir.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var shot := _viewport.get_texture().get_image()
	_check(shot != null and shot.get_size() == Vector2i(960, 540)
		and shot.save_png(capture_dir.path_join(filename)) == OK, "captured " + filename)


func _check_emblems() -> void:
	const Book := preload("res://hd/artbook.gd")
	var keys := ["lead", "courage", "nav", "sword", "know", "charm", "intuition", "nav_lv", "battle_lv",
			"survey", "chart", "gunnery", "account", "negotiate", "sail", "trade_fame", "adventure_fame", "pirate_fame"]
	var seen := {}
	for item in keys:
		var key: String = "token/" + item
		var plate := Book.sample(key) as AtlasTexture
		if not _check(plate != null and plate.atlas != null and plate == Book.Emblems.sample(key), "painted " + key):
			continue
		var bounds := Rect2(Vector2.ZERO, plate.atlas.get_size())
		_check(bounds.encloses(plate.region) and plate.region.has_area(), "valid crop " + key)
		var identity := [plate.atlas.resource_path, plate.region]
		_check(not seen.has(identity), "distinct painting " + key)
		seen[identity] = true
