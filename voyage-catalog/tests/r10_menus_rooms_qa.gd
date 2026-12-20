extends SceneTree

const OpeningScene := preload("res://opening.tscn")
const View := preload("res://opening_view.gd")
const Game := preload("res://joao_opening.gd")
const Profiles := preload("res://captain_profiles.gd")
const Stage := preload("res://rpg_stage/rpg_stage.gd")
const Street := preload("res://lisbon_street.gd")
const CAPTAIN_ORDER := [&"joao", &"catalina", &"otto", &"ernst", &"pietro", &"ali", &"ming", &"urano"]

var _viewport: SubViewport
var _view: View
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(60.0, true, false, true).timeout.connect(func():
		_check(false, "QA completed within 60 seconds")
		_finish()
	)
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(960, 540)
	_viewport.gui_embed_subwindows = true
	root.add_child(_viewport)
	_view = OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory = "user://r10-menus-rooms-qa/%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if not _check(DirAccess.make_dir_recursive_absolute(_view.slots.directory) == OK, "QA save banks are isolated"):
		_finish()
		return
	await _settle()
	await _test_captains()
	await _test_town_commands()
	await _test_rooms()
	await _test_palma()
	_test_rations()
	await _test_guild()
	await _test_shop()
	await _test_market_quote()
	await _test_mooring()
	if await _test_port_office():
		await _test_sea_commands()
	_finish()


func _test_captains() -> void:
	await _press(_button_text(_view._body, "新游戏"), "open new game")
	var grid := _view.find_child("CaptainFiles", true, false) as GridContainer
	if not _check(grid != null and grid.columns == 4, "P0-01 the captain selector is a four-column grid"):
		return
	_check(grid.get_children().map(func(card: Node): return card.name) == CAPTAIN_ORDER,
		"P0-01 order is João, Catalina, Otto, Ernst / Pietro, Ali, Ming, Urano")
	for index in CAPTAIN_ORDER.size():
		var id := String(CAPTAIN_ORDER[index])
		var card := grid.get_node_or_null(id) as PanelContainer
		if not _check(card != null, "%s card is present" % id):
			continue
		if index == 0:
			var portrait := card.find_child("CaptainPortrait", true, false) as TextureRect
			_click(portrait.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
			await _settle()
		else:
			await _press(_button_text(card, "选择" + Profiles.ROWS[id][0]), "open captain profile for " + id)
		var dialog := _popup("CaptainConfirmDialog")
		if dialog == null:
			continue
		var portrait := dialog.find_child("CaptainPortrait", true, false) as TextureRect
		var bio := dialog.find_child("CaptainBio", true, false) as Label
		var origin := dialog.find_child("CaptainOrigin", true, false) as Label
		var entry := dialog.find_child("CaptainNameInput", true, false) as LineEdit
		var profile: Array = Profiles.ROWS[id]
		_check(portrait.texture == Profiles.portrait(id) and portrait.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
			and bio.text == profile[4] and origin.text == "%s　%d 岁" % [profile[2], profile[3]]
			and entry.editable and entry.text == profile[1], "P0-02 %s has its portrait, complete biography, age, nationality and default name" % id)
		var start := dialog.find_child("ConfirmCaptain", true, false) as Button
		_check(start.has_focus() and start.theme_type_variation == &"CrimsonButton", "P0-02 Start is focused for " + id)
		if index % 2 == 0:
			_key(KEY_ESCAPE)
		else:
			_right_click()
		await _settle()
		_check(_view._port_popup == null and grid.is_visible_in_tree() and _view.game == null,
			"P0-02 keyboard or right-click cancellation returns to the same grid")
	await _press(_button_text(grid.get_node("joao"), "选择约翰"), "choose the João default")
	_key(KEY_ENTER)
	await _settle()
	if not _check(_view.page == "play" and _view.game != null and _view.game.captain_id == "joao"
			and _view._captain_display_name() == "约翰·法雷尔", "P0-02 focused Start begins João’s campaign with the default name"):
		return
	var previous_auto: Dictionary = _view.slots.candidates("auto")[0].game
	_view._return_to_title()
	await _settle()
	await _press(_button_text(_view._body, "新游戏"), "select a new captain with an existing autosave")
	await _press(_button_text(_view._body, "选择奥托"), "open Otto’s dossier")
	var input := _view.find_child("CaptainNameInput", true, false) as LineEdit
	input.text = "阿兰·威尔斯"
	await _press_named(_view._port_popup, "ConfirmCaptain")
	var replace := _popup("ReplaceSaveDialog")
	if replace == null:
		return
	_check(_view.page == "select" and _view.slots.candidates("auto")[0].game == previous_auto,
		"P0-02 the existing autosave stays intact until replacement is confirmed")
	await _press_named(replace, "CancelReplaceSave")
	var returned := _popup("CaptainConfirmDialog")
	if returned == null:
		return
	_check((returned.find_child("CaptainNameInput", true, false) as LineEdit).text == "阿兰·威尔斯",
		"P0-02 returning from save replacement preserves the edited name")
	await _press_named(returned, "ConfirmCaptain")
	await _press_named(_view._port_popup, "ConfirmReplaceSave")
	_check(_view.page == "play" and _view.game != null and _view.game.captain_id == "otto"
		and _view.game.otto.player_names == ["阿兰", "威尔斯"]
		and _view.slots.candidates("auto")[0].game.get("captain_display_name") == "阿兰·威尔斯",
		"P0-02 confirming replacement starts the edited campaign and saves its name")
	_view._return_to_title()
	await _settle()
	await _press(_button_text(_view._body, "继续自动存档"), "reload the renamed captain")
	_check(_view.page == "play" and _view._captain_display_name() == "阿兰·威尔斯"
		and _view.game.otto.player_names == ["阿兰", "威尔斯"], "P0-02 the edited name survives a continue from title")


func _test_town_commands() -> void:
	var game := _fixture()
	await _mount(game)
	await _menu_tile("CommandCargoTile")
	var cargo_menu := _popup("CargoMenuPanel")
	var info := _button_text(cargo_menu, "积货信息")
	_check(info != null and info.has_focus() and info.get_theme_color("font_focus_color") == View.InteriorTheme.COL_INK,
		"P0-06 cargo entries have dark ink in keyboard focus")
	await _press_named(cargo_menu, "CargoFormationButton")
	var single := _popup("CargoFormationPanel")
	_check(_has_text(single, "舰队仅有一艘旗舰，无法跨船调配") and not _all_named(single, ["CargoTransferConfirm"]),
		"P0-06 single-ship formation explains why no transfer is available")
	_right_click()
	await _settle()
	_popup("CargoMenuPanel")
	await _close_popups()
	var finding: Dictionary = game.discoveries.VILLAGES.data[0]
	game.discoveries.scan(Vector2(finding.x, finding.y))
	game.discoveries.enter_village(int(finding.id))
	game.discoveries.entertain(20)
	game.discoveries.explore(20)
	game.discoveries.leave_village()
	var new_port: Dictionary = game.discoveries.PORTS.data[4]
	game.discoveries.scan(Vector2(new_port.x, new_port.y))
	game.inventory.append("刺剑")
	game.cargo["0"] = 3
	var model := Game.FleetYard.Shipyard.native_shipyard_model("caravela_latina")
	game._append_yard_vessel("qa-escort", "caravela_latina", model.merged({"name": "晨星号"}, true))
	game.fleet_prizes[0].cargo["5"] = 7
	await _mount(game)
	var town := _view.port_ui
	var cell := town.player_cell()
	var tick := game.seville_tick
	_key(KEY_A)
	await _settle()
	_check(not is_instance_valid(_view._port_popup), "A stays available for walking")
	_key(KEY_I)
	await _settle()
	var town_info := _popup("TownInfoPanel")
	_check(_has_text(town_info, "里斯本", "葡萄牙", "商业", "工业", "物价指数", "交易所", "04:00–20:00"),
		"P0-05 I opens the live port economy and facility hours")
	await _close_popups()
	_check(town == _view.port_ui and town.player_cell() == cell and game.seville_tick == tick,
		"P0-05 returning from town information preserves tile and clock")
	_key(KEY_B)
	await _settle()
	var overlay := _popup("CommandOverlay")
	_check(_view._command_grid.columns == 3 and _all_named(overlay, ["CommandTownInfoTile", "CommandBookTile",
		"CommandCargoTile", "CommandOfficersTile", "CommandCrewTile", "CommandFleetTile", "CommandSystemTile"]),
		"P0-06 B opens the town command branches")
	await _press_named(overlay, "CommandTownInfoTile")
	_popup("TownInfoPanel")
	await _close_popups()
	await _menu_tile("CommandBookTile")
	var book := _popup("VoyageBookPanel")
	await _press_named(book, "BookDiscoveriesButton")
	_check(_has_text(_popup("DiscoveriesPanel"), str(finding.finding)), "P0-06 Book shows a live discovery")
	_key(KEY_ESCAPE)
	await _settle()
	await _press_named(_popup("VoyageBookPanel"), "BookEquipmentButton")
	_check(_all_named(_view._port_popup, ["EquipmentDrawer"]) and _has_text(_view._port_popup, "刺剑"),
		"P0-06 Book opens the equipment drawer with held items")
	_key(KEY_ESCAPE)
	await _settle()
	await _press_named(_popup("VoyageBookPanel"), "BookVoyageLogButton")
	_check(_all_named(_popup("VoyageLogPanel"), ["VoyageStoryProgress", "VoyageGuildJob", "VoyageFameAndRank"]),
		"P0-06 Book opens the voyage progress, guild and fame ledger")
	await _close_popups()
	await _menu_tile("CommandCargoTile")
	await _press_named(_popup("CargoMenuPanel"), "CargoInfoButton")
	_check(_has_text(_popup("CargoInfoPanel"), game.ship_name, "晨星号", "货舱", "补给", "×3", "×7"),
		"P0-06 cargo information breaks down stock and hold space across both ships")
	_key(KEY_ESCAPE)
	await _settle()
	await _press_named(_popup("CargoMenuPanel"), "CargoListButton")
	_check(_has_text(_popup("CargoListPanel"), game.ship_name, "晨星号", "×3", "×7"),
		"P0-06 cargo list reads both ship manifests")
	_right_click()
	await _settle()
	await _test_town_cargo_transfer(game)
	await _close_popups()
	await _menu_tile("CommandFleetTile")
	_check(_has_text(_popup("FleetOverviewPanel"), game.ship_name, "晨星号", "船员", "耐久", "货舱"),
		"P0-06 Fleet opens specifications for every vessel")
	await _close_popups()
	await _menu_tile("CommandOfficersTile")
	_check(_all_named(_view._port_popup, ["OfficerAssignmentPanel", "OfficerTab0", "OfficerTab1", "OfficerWagesButton"]),
		"P0-06 Officers exposes appointments, profiles and wages")
	await _press_named(_view._port_popup, "OfficerWagesButton")
	_check(_has_text(_popup("OfficerWagesPanel"), "约翰·法雷尔", "月薪"), "P0-06 officer wages use the live roster")
	await _close_popups()
	await _menu_tile("CommandCrewTile")
	_check(_all_named(_view._port_popup, ["CrewAllocationPanel", "CrewRationsButton"]), "P0-06 Crew opens allocation and ration settings")
	await _press_named(_view._port_popup, "CrewRationsButton")
	var rations := _popup("CrewRationsPanel")
	if rations != null:
		(rations.find_child("CrewRation_water", true, false) as SpinBox).value = 75
		await _press_named(rations, "ApplyCrewRations")
	_check(game.sea_ration_percent.water == 75.0, "P0-06 ration changes apply to the current fleet")
	await _close_popups()
	await _test_system(game)


func _test_town_cargo_transfer(game: Game) -> void:
	game._set_ship_supply(0, "materials", 20)
	game._set_ship_supply(0, "ammo", 30)
	var gold := game.balance
	var tick := game.seville_tick
	var cell := _view.port_ui.player_cell()
	await _press_named(_popup("CargoMenuPanel"), "CargoFormationButton")
	var panel := _popup("CargoFormationPanel")
	if not _check(_all_named(panel, ["CargoTransferSource", "CargoTransferDestination", "CargoTransferItem",
			"CargoTransferQuantity", "CargoTransferConfirm"]), "P0-06 two ships enable live transfer controls in town"):
		return
	var destination := panel.find_child("CargoTransferDestination", true, false) as OptionButton
	_select_option(destination, 0)
	_check((panel.find_child("CargoTransferConfirm", true, false) as Button).disabled,
		"P0-06 cannot move cargo to the same ship")
	_select_option(destination, 1)
	await _transfer_cargo_item("0", 2)
	_check(game.ship_manifest(0).get("0") == 1 and game.ship_manifest(1).get("0") == 2,
		"P0-06 two commodity units move from the flagship to the escort")
	for kind: String in Game.SUPPLY_NAMES:
		var before := game.ship_supply(0, kind)
		var amount := 0.3 if kind == "water" else 1.0
		await _transfer_cargo_item(kind, amount)
		var moved := roundi(amount * Game.SUPPLY_SCALE)
		_check(game.ship_supply(0, kind) == before - moved and game.ship_supply(1, kind) == moved,
			"P0-06 %s transfers without losing or creating any stock" % kind)
	panel = _popup("CargoFormationPanel")
	var source := panel.find_child("CargoTransferSource", true, false) as OptionButton
	destination = panel.find_child("CargoTransferDestination", true, false) as OptionButton
	_select_option(source, 1)
	_select_option(destination, 0)
	await _transfer_cargo_item("5", 7)
	_check(game.ship_manifest(0).get("5") == 7 and not game.ship_manifest(1).has("5"),
		"P0-06 the escort can transfer its entire stock back to the flagship")
	var escort_hold := game.ship_manifest(1)
	var load_before := escort_hold.duplicate()
	escort_hold["0"] = int(escort_hold["0"]) + game.ship_hold_space(1)
	_check(not game.transfer_town_cargo(0, 1, "0", 1) and game.ship_manifest(0).get("0") == 1,
		"P0-06 a full hold refuses cargo without debiting the source")
	escort_hold.assign(load_before)
	_check(_view.port_ui.player_cell() == cell and game.balance == gold and game.seville_tick == tick,
		"P0-06 town cargo transfers preserve the street position, gold and clock")
	_right_click()
	await _settle()
	await _press_named(_popup("CargoMenuPanel"), "CargoListButton")
	_check(_has_text(_popup("CargoListPanel"), "晨星号", "×1", "×2", "×7"),
		"P0-06 right-click returns to the cargo menu and the list shows the new distribution")


func _transfer_cargo_item(item: String, amount: float) -> void:
	var panel := _popup("CargoFormationPanel")
	if panel == null:
		return
	var objects := panel.find_child("CargoTransferItem", true, false) as OptionButton
	for index in objects.item_count:
		if objects.get_item_metadata(index) == item:
			_select_option(objects, index)
			(panel.find_child("CargoTransferQuantity", true, false) as SpinBox).value = amount
			await _press_named(panel, "CargoTransferConfirm")
			return
	_check(false, "P0-06 selectable cargo or supply %s" % item)


func _select_option(picker: OptionButton, index: int) -> void:
	picker.select(index)
	picker.item_selected.emit(index)


func _test_system(game: Game) -> void:
	await _menu_tile("CommandSystemTile")
	var system := _popup("CommandOverlay")
	_check(_has_text(system, "系统") and _all_named(system, ["CommandSaveTile", "CommandLoadTile", "CommandChartTile",
		"CommandPortLookupTile", "CommandSpeedTile", "CommandDisplayTile", "CommandDpadTile", "CommandMusicTile", "CommandTitleTile"]),
		"P0-05 the System branch contains the full Start menu and preferences")
	await _press_named(system, "CommandSpeedTile")
	_check(Engine.time_scale == 2.0, "P0-05 System applies 2× speed immediately")
	await _press_named(system, "CommandSpeedTile")
	var display_modes := ["crt", "4x", "native", "scan"]
	var current := display_modes.find(_view.display_style)
	_check(current >= 0, "P0-05 System starts in a supported display mode")
	for step in range(1, display_modes.size() + 1):
		var expected: String = display_modes[(current + step) % display_modes.size()]
		await _press_named(system, "CommandDisplayTile")
		_check(_view.display_style == expected and _view.crt == (expected == "crt"),
			"P0-05 System cycles to " + expected)
	var dpad := _view.show_dpad
	await _press_named(system, "CommandDpadTile")
	_check(_view.show_dpad != dpad and _view.port_ui.show_dpad == _view.show_dpad, "P0-05 System changes the D-pad preference")
	await _press_named(system, "CommandDpadTile")
	var muted := _view.music.muted
	await _press_named(system, "CommandMusicTile")
	_check(_view.music.muted != muted, "P0-05 System toggles music")
	await _press_named(system, "CommandMusicTile")
	await _press_named(system, "CommandPortLookupTile")
	await _check_port_search("PortLookupPanel", "阿尔及尔")
	await _close_popups()
	_key(KEY_F1)
	await _settle()
	await _press_named(_popup("CommandOverlay"), "CommandChartTile")
	var chart := _popup("VoyageChartWindow")
	_check(chart != null and chart.visible and _view.game == game, "P0-05 Start opens the live voyage chart from town")
	if chart != null:
		var atlas := chart.find_child("ChartAtlas",true,false)
		_check(atlas != null and atlas.host == _view and not atlas.points.is_empty(), "chart is bound to live game")
		await _press(_button_text(chart, "收图"), "close voyage chart")
		await _settle()
	_check(_view._save("auto"), "QA prepares an earlier automatic checkpoint")
	var automatic_gold := game.balance
	game.balance += 340
	var manual_gold := game.balance
	_start_button()
	await _settle()
	await _press_named(_popup("CommandOverlay"), "CommandSaveTile")
	_check(_view.slots.candidates("manual")[0].game.balance == manual_gold, "P0-05 Start writes the manual slot in gameplay")
	game.balance += 200
	_key(KEY_F1)
	await _settle()
	await _press_named(_popup("CommandOverlay"), "CommandLoadTile")
	await _press_named(_popup("LoadSavePanel"), "LoadManualSave")
	_check(_view.page == "play" and _view.game.location == "square" and _view.game.balance == manual_gold
		and _view.game.sea_ration_percent.water == 75.0, "P0-05 manual load restores gameplay and the stored crew ration")
	_key(KEY_F1)
	await _settle()
	await _press_named(_popup("CommandOverlay"), "CommandLoadTile")
	await _press_named(_popup("LoadSavePanel"), "LoadAutomaticSave")
	_check(_view.page == "play" and _view.game.location == "square" and _view.game.balance == automatic_gold,
		"P0-05 automatic load restores its own checkpoint in place")


func _test_rooms() -> void:
	for visit: Array in [["square", 18, "lodging", "inn", "innkeeper"],
			["seville", 34, "door_11", "fortune_teller", "fortune_teller"],
			["istanbul", 18, "door_10", "mosque", "imam"]]:
		await _mount(_fixture(visit[0], visit[1]))
		_view._act(visit[2])
		await _finish_entry()
		var stage := _view._live_stage
		_check(is_instance_valid(stage) and stage._backdrop.texture != null
			and stage._backdrop.texture.resource_path == "res://art/rooms/%s.png" % visit[3]
			and stage.has_actor(visit[4]) and not stage.is_motion_busy(),
			"P0-17 the live town door mounts %s with its own ROM backdrop and cast" % visit[3])


func _test_palma() -> void:
	var game := _fixture("port_12")
	await _mount(game)
	_check(_view.port_ui._lbl_port_name.text == "帕尔马", "Palma resolves the numbered port through the MD catalogue")
	_view._act("door_4")
	await _finish_entry()
	_key(KEY_E)
	await _settle()
	var support := _button_text(_view._interior, "查询本港各国支持率")
	await _press(support, "open the inn's political information")
	var panel := _popup("PortSupportPanel")
	_check(_has_text(panel, "帕尔马", "%") and Game.Court.COUNTRY_IDS.size()==8 and Game.Court.COUNTRY_IDS.all(func(country: int) -> bool:
		return _has_text(panel, Game.Court.country_name(country))), "the support ledger lists all eight nations")
	await _close_popups()


func _test_rations() -> void:
	# Japanese MD snapshots, in tenths of a barrel per ship.
	for crew: int in [10, 20, 30]:
		var game := _fixture("sea")
		game._sailors = crew
		game._water_tenths = 100
		game._food_tenths = 100
		game._consume_sea_days(1)
		var expected := 99 - crew
		_check(game._water_tenths == expected and game._food_tenths == expected,
				"MD daily rations for %d sailors" % crew)
	var fleet := _fixture("sea")
	fleet.fleet_prizes.append({"staff": 10, "food_tenths": 100, "water_tenths": 0})
	fleet._water_tenths = 100
	fleet._food_tenths = 100
	fleet._consume_sea_days(1)
	_check(fleet._food_tenths == 79 and fleet.ship_supply(1, "food") == 89 and fleet._water_tenths == 68,
			"MD escorts draw locally first and borrow only an empty store")


func _test_guild() -> void:
	var game := _fixture()
	await _mount(game)
	_view._act("guild")
	await _settle()
	_key(KEY_E)
	await _finish_entry()
	_key(KEY_E)
	await _settle()
	_check(_all_named(_view._interior, ["GuildJobsTile", "GuildNationInfoTile", "GuildPortLocationTile"]),
		"P0-18 the guild groups its three top-level services")
	await _press_named(_view._interior, "GuildJobsTile")
	var jobs := _popup("GuildJobsPanel")
	_check(jobs != null and game.actions().any(func(action: Dictionary) -> bool:
		return str(action.id).begins_with("guild_job_list_") and _button_text(jobs, action.label) != null),
		"P0-18 job listings remain reachable through the guild root")
	for action: Dictionary in game.actions():
		if str(action.id).begins_with("guild_job_list_"):
			await _press(_button_text(jobs, action.label), "read the first commission")
			var details := _popup("GuildJobDetails")
			_check(_has_text(details, "期限", "报酬") and game.guild_jobs.job.is_empty(),
					"preview reveals terms without accepting the job")
			await _press(_button_text(details, "返回"), "return to the guild list")
			_check(game.guild_jobs.job.is_empty(), "preview cancellation leaves the board untouched")
			break
	await _close_popups()
	await _press_named(_view._interior, "GuildNationInfoTile")
	var nations := _popup("NationInfoPanel")
	_check(_has_text(nations, "所属国", "爵位", "个人态度", "国间关系")
		and Game.Court.COUNTRY_IDS.size()==8 and Game.Court.COUNTRY_IDS.all(func(country: int) -> bool: return _has_text(nations, Game.Court.country_name(country))),
		"P0-18 the nation ledger shows all eight countries, relations and allegiance")
	await _close_popups()
	await _press_named(_view._interior, "GuildPortLocationTile")
	await _check_port_search("PortLocationPanel", "里斯本")
	await _close_popups()


func _test_shop() -> void:
	var game := _fixture()
	game.inventory.append("望远镜")
	await _mount(game)
	_view._act("shop")
	await _finish_entry()
	_check(_all_named(_view._interior, ["ShopBuyTile", "ShopSellTile"])
		and _shop_card(_view._interior, "买入四分仪") == null, "P0-19 the item shop starts at distinct Buy and Sell roots")
	var gift := _shop_card(_view._interior, "领取赠礼")
	_check(_is_shop_icon(gift), "P0-19 the prologue Rapier gift stays at the root with its pixel icon")
	await _press(gift, "claim the prologue Rapier")
	_check("刺剑" in game.inventory, "P0-19 the Rapier gift still settles")
	await _press_named(_view._interior, "ShopSellTile")
	var sale := _shop_card(_popup("ShopSellPanel"), "出售望远镜")
	_check(_is_shop_icon(sale), "P0-19 a held item with a legal sale has an authentic atlas icon")
	await _press(sale, "sell the held spyglass")
	_check("望远镜" not in game.inventory, "P0-19 selling through the category updates inventory")
	game = _fixture("seville", 4)
	await _mount(game)
	_view._act("door_9")
	await _finish_entry()
	await _press_named(_view._interior, "ShopBuyTile")
	var buy := _popup("ShopBuyPanel")
	var stock := Game.Outfitter.stock(1, 4)
	_check(buy != null and stock.size() == 4 and stock.all(func(id: int) -> bool:
		var card := buy.find_child("ShopItem_outfit_buy_%d" % id, true, false) as Button
		return _is_shop_icon(card) and card.icon == Game.Outfitter.icon_texture(id)),
		"P0-19 all four 02:00 stock cards have authentic atlas icons")
	var special := str(Game.Outfitter.item(stock.back()).name)
	var secret := _shop_card(buy, "秘宝 · 买入" + special)
	var amount := secret.get_node_or_null("ItemPrice") as Label if is_instance_valid(secret) else null
	_check(is_instance_valid(amount) and amount.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT
		and amount.text == "%d 金币" % Game.Outfitter.item(stock.back()).price, "night stock shows the price directly on the right")
	await _press(secret, "inspect Seville’s night-only item")
	var item := _view.find_child("ShopItemDetails", true, false) as ConfirmationDialog
	_check(item != null and item.visible and item.title == special, "P0-19 the night slot opens its real item details")
	if item != null:
		item.get_ok_button().pressed.emit()
		await _settle()
	_check(special in game.inventory, "P0-19 the night item can be purchased from the details screen")


func _test_market_quote() -> void:
	var game := _fixture()
	var accountant := str(Game.STORY_OFFICERS.data["恩里科·马廖尼"].id)
	_check(game.assign_crew_officer("flagship", "accountant", accountant), "appoint the Lisbon accountant")
	await _mount(game)
	_view._act("market")
	await _finish_entry()
	var panel := _view._market_panel
	if not _check(is_instance_valid(panel) and game.market_price(16, true) == 45, "Lisbon ledger lists salt at 45"): return
	panel._select_page(MarketLedgerPanel.Page.BUY)
	panel._select_good(16)
	await _settle()
	var salt_rate := "%d%%" % game.market_rates.percent(game.current_port_id(), 16)
	_check(_has_text(panel._row_buttons[16], salt_rate), "desktop buy card shows the effective percentage")
	var entry := panel._quantity
	entry.grab_focus()
	entry.deselect()
	entry.caret_column = 0
	_key(KEY_LEFT)
	_check(int(entry.text) == panel._checkout_limit(), "desktop buy fills the purchase limit at the left edge")
	_view._attempt_market_haggle(true, 16)
	await _settle()
	var box := _view.find_child("TradeNumber", true, false) as SpinBox
	if not _check(is_instance_valid(box), "ledger opens the bid control"): return
	box.get_line_edit().text = "40"
	await _press(_button_text(_view._port_popup, "确定"), "offer 40 for salt")
	for amount: String in ["44", "42", "42"]:
		if not _check(_has_text(_view._port_popup, amount), "verify quoted price " + amount): return
		await _press(_button_text(_view._port_popup, "继续"), "advance salt negotiation")
	if not _check(game.balance == 18000 and game.cargo.is_empty(), "quotation does not spend money"): return
	await _press(_view._port_popup.find_children("*", "Button", true, false)[0], "select flagship")
	box = _view.find_child("TradeNumber", true, false) as SpinBox
	if not _check(is_instance_valid(box), "ledger opens quantity after ship selection"): return
	box.get_line_edit().deselect()
	box.get_line_edit().caret_column = 0
	_key(KEY_LEFT)
	_check(box.value == box.max_value, "desktop negotiated quantity fills the purchase limit at the left edge")
	box.get_line_edit().text = "10"
	await _press(_button_text(_view._port_popup, "确定"), "buy ten salt crates")
	_check(game.balance == 17580 and game.cargo.get("16",0) == 10, "ledger settles only once")
	panel._select_page(MarketLedgerPanel.Page.SELL)
	await _settle()
	_check(not panel._haggle.visible and panel._haggle.disabled, "sale quantity has no markup control")
	salt_rate = "%d%%" % game.market_rates.percent(game.current_port_id(), 16)
	_check(_has_text(panel._row_buttons[16], salt_rate), "desktop sell card shows the effective percentage")
	panel._select_page(MarketLedgerPanel.Page.BUY)
	await _settle()
	_check(panel._haggle.visible, "buy page restores bidding")


func _finish_pier_lesson() -> void:
	# The first visit now includes the trading tutorial before the pier menu.
	# Keep the existing escort assignment while exercising the actual UI.
	for page in 72:
		if not _view.game.offers_trade_lesson(): break
		var decline := _button_text(_view._interior, "暂不任命")
		if is_instance_valid(decline) and decline.is_visible_in_tree():
			await _press(decline, "decline changing officers")
			await _finish_entry()
			continue
		var more := _button_text(_view._interior, "继续")
		if not is_instance_valid(more) or not more.is_visible_in_tree(): break
		_click(more.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
		await _settle()
	_check(_view.game.trade_lesson_seen, "pier lesson completed before using the counters")


func _test_mooring() -> void:
	var game := _fixture()
	var model := Game.FleetYard.Shipyard.native_shipyard_model("caravela_latina")
	var vessel_id := "vessel-1"
	game._append_yard_vessel(vessel_id, "caravela_latina", model.merged({"name": "晨星号"}, true))
	game._set_escort_crew(game.fleet_prizes[0], 5)
	var officer := str(Game.STORY_OFFICERS.data["洛克·阿莱姆克尔"].id)
	_check(not officer.is_empty() and game.assign_crew_officer(vessel_id, "captain", officer)
		and game.set_crew_watch(vessel_id, 60, 25), "P0-15 fixture appoints an escort captain and sets its watch")
	game.fleet_prizes[0].cargo["0"] = 1
	await _mount(game)
	_view._act("pier")
	await _finish_entry()
	await _finish_pier_lesson()
	await _press_named(_view._interior, "MooringTile")
	var panel := _popup("MooringPanel")
	_check(_has_text(panel, "本港泊位已系留 0 / 10 艘", "在役舰队 2 / 10 艘", game.ship_name, "旗舰不可系留")
		and not game.moor_ship(-1), "P0-15 the berth and fleet counters protect the flagship")
	var store := panel.find_child("MoorShip0", true, false) as Button if panel != null else null
	_check(store != null and store.disabled and not game.moor_ship(0) and game.fleet_prizes[0].cargo.get("0") == 1,
		"P0-15 a loaded escort cannot be stored")
	game.fleet_prizes[0].cargo.erase("0")
	game._set_ship_supply(1, "water", 1)
	_check(not game.moor_ship(0), "P0-15 even a partial barrel must be transferred before mooring")
	game._set_ship_supply(1, "water", 0)
	await _close_popups()
	await _press_named(_view._interior, "MooringTile")
	await _press_named(_popup("MooringPanel"), "MoorShip0")
	_check(_has_text(_popup("MooringPanel"), "本港泊位已系留 1 / 10 艘", "在役舰队 1 / 10 艘", "晨星号")
		and game.fleet_prizes.is_empty() and game.moored_ships_at(0).size() == 1,
		"P0-15 the dock button stores the escort and refreshes both counts")
	_check(game.crew_officer(vessel_id, "captain").is_empty()
		and game.fleet_officers().any(func(member: Dictionary) -> bool: return member.id == officer),
		"P0-15 the escort's captain returns to the officer roster")
	_check(_view._save("manual"), "P0-15 write the mooring to a real save slot")
	var saves := _view.slots.candidates("manual")
	if not _check(not saves.is_empty(), "P0-15 read the persisted save slot"):
		return
	var legacy: Dictionary = saves[0].game.duplicate(true)
	legacy.erase("moored_ships")
	var old_game := Game.new()
	_check(old_game.restore(legacy) and old_game.moored_ships.is_empty(), "P0-15 old saves load with an empty dock register")
	_view._load_slot("manual")
	await _finish_entry()
	var reloaded := _view.game
	if not _check(reloaded != game and reloaded.moored_ships_at(0).size() == 1
			and reloaded.moored_ships_at(0)[0].id == vessel_id, "P0-15 the escort is moored at Lisbon after loading"):
		return
	_check(reloaded.next_captured_vessel_sequence(1) == 2, "P0-15 new battle prizes reserve the ID of a stored capture after reload")
	reloaded.location = "seville_room"
	reloaded.seville_slot = 3
	await _mount(reloaded)
	await _finish_entry()
	await _press_named(_view._interior, "MooringTile")
	panel = _popup("MooringPanel")
	_check(_has_text(panel, "本港泊位已系留 0 / 10 艘", "其他港口系留船只", "里斯本", "晨星号")
		and not _all_named(panel, ["UnmoorShip0"]) and not reloaded.unmoor_ship(0),
		"P0-15 other ports list the stored escort without retrieving it")
	_view._load_slot("manual")
	await _finish_entry()
	reloaded = _view.game
	await _press_named(_view._interior, "MooringTile")
	await _press_named(_popup("MooringPanel"), "UnmoorShip0")
	_check(_has_text(_popup("MooringPanel"), "本港泊位已系留 0 / 10 艘", "在役舰队 2 / 10 艘")
		and reloaded.moored_ships.is_empty() and reloaded.fleet_prizes.size() == 1
		and reloaded.fleet_prizes[0].id == vessel_id and reloaded.fleet_prizes[0].staff == 5
		and reloaded.crew_watch(vessel_id) == [60, 25, 15]
		and reloaded._escort_capacity(reloaded.fleet_prizes[0]) == model.hold
		and reloaded.crew_officer(vessel_id, "captain").is_empty(),
		"P0-15 retrieval restores the ship, layout and watch with the captain still available for assignment")
	await _test_mooring_capacity(model)


func _test_mooring_capacity(model: Dictionary) -> void:
	var game := _fixture("pier")
	for index in Game.MOORING_LIMIT:
		game._append_yard_vessel("qa-dock", "caravela_latina", model)
		if not _check(game.moor_ship(0), "P0-15 occupy dock berth %d" % (index + 1)):
			return
	for index in Game.NavalBattle.FLEET_LIMIT - 1:
		game._append_yard_vessel("qa-dock", "caravela_latina", model)
	await _mount(game)
	await _finish_entry()
	await _finish_pier_lesson()
	await _press_named(_view._interior, "MooringTile")
	var panel := _popup("MooringPanel")
	if panel == null:
		return
	var store := panel.find_child("MoorShip0", true, false) as Button
	var retrieve := panel.find_child("UnmoorShip0", true, false) as Button
	_check(_has_text(panel, "本港泊位已系留 10 / 10 艘", "在役舰队 10 / 10 艘")
		and store != null and store.disabled and not game.moor_ship(0)
		and retrieve != null and retrieve.disabled and not game.unmoor_ship(0),
		"P0-15 full dock and active fleet capacities prevent further storage and retrieval")
	var restored := Game.new()
	_check(restored.restore(JSON.parse_string(JSON.stringify(game.to_save())))
		and restored.moored_ships_at(0).size() == Game.MOORING_LIMIT and restored.fleet_prizes.size() == 9,
		"P0-15 all berths persist and stored vessel IDs stay distinct from new ones")


func _test_port_office() -> bool:
	var game := _fixture()
	await _mount(game)
	_view._act("pier")
	await _finish_entry()
	await _finish_pier_lesson()
	var left := _view._interior.left_wing_body()
	var right := _view._interior.right_wing_body()
	_check(_button_text(left, "出港") != null and _all_named(left, ["MooringTile"])
		and _all_named(right, ["SupplyCounter"]), "P0-15 sail, mooring and the right-wing supply counter coexist")
	await _press_named(left, "MooringTile")
	_check(_has_text(_popup("MooringPanel"), game.ship_name, "旗舰不可系留"),
		"P0-15 mooring lists the fleet and protects the flagship")
	await _close_popups()
	await _press(_button_text(left, "出港"), "open the sail confirmation")
	if not _check(game._departure_confirmation and is_instance_valid(_view._interior), "P0-16 sail confirmation is active"):
		return false
	var prompt := _view._interior
	_key(KEY_I)
	await _settle()
	_check(_has_text(_popup("SailShipInfoPanel"), game.ship_name, "船员", "值守", "配给 100%", "淡水", "粮食", "可用 8 天"),
		"P0-16 I opens the flagship crew, watches, rates and supply endurance")
	await _close_popups()
	await _press_named(prompt, "SailFleetInfoTile")
	_popup("SailShipInfoPanel")
	await _close_popups()
	_check(game._departure_confirmation and prompt == _view._interior and game.location == "pier",
		"P0-16 either information entry returns to the same uncommitted sail prompt")
	await _press(_button_text(prompt, "确认出港"), "confirm sailing after viewing ship information")
	return _check(game.is_at_sea() and is_instance_valid(_view.sea), "P0-16 the original confirmation still launches the voyage")


func _open_pc_orders(category: String, title: String) -> void:
	if is_instance_valid(_view._sea_commands_panel):
		_key(KEY_ESCAPE)
		await _settle()
	_key(KEY_TAB)
	await _settle()
	await _press_named(_popup("CommandOverlay"),category)
	var menu:=_popup("CommandOverlay")
	if category=="sail":
		for caption in ["瞭望","测量","入港","水粮配给","编队","道具","船员分工","航海士","抛锚休整"]:
			_check(_button_text(menu,caption)!=null,"classic orders / "+caption)
	if category=="fight":_check(_button_text(menu,"舰队侦察")!=null,"classic fleet inspection")
	await _press(_button_text(menu,title),"classic orders / "+title)

func _test_sea_commands() -> void:
	await _test_sea_system()
	var game := _view.game
	_key(KEY_C)
	await _settle()
	var panel := _view._sea_commands_panel
	if not _check(is_instance_valid(panel) and _view.sea.dialogue_paused, "P0-21 C opens a dedicated sea command panel"):
		return
	_check(panel.classic and panel.find_child("MDSeaOrders",true,false)!=null,"PC uses the MD sea order panel")
	_check_day(panel, 1)
	_key(KEY_ESCAPE)
	await _settle()
	game._sea_days = game._departure_day + 2
	_view._refresh_sailing_status()
	_key(KEY_C)
	await _settle()
	panel = _view._sea_commands_panel
	_check_day(panel, 3)
	await _open_pc_orders("sail","入港")
	_check(not is_instance_valid(_view._sea_commands_panel) and _popup("PortDockConfirm")!=null, "single nearby port goes straight to confirmation")
	_check(_popup("PortDockConfirm") != null and game.is_at_sea() and _view.sea.dialogue_paused,
		"P0-21 Port Travel opens the existing nearby-port dock prompt")
	await _press_named(_view._port_popup, "CancelPortDock")
	_check(game.is_at_sea() and not _view.sea.dialogue_paused, "P0-21 cancelling the dock prompt releases the helm")
	_key(KEY_C)
	await _settle()
	panel = _view._sea_commands_panel
	await _open_pc_orders("sail","入港")
	_check(not is_instance_valid(_view._sea_commands_panel) and _popup("PortDockConfirm")!=null, "single nearby port goes straight to confirmation")
	await _press_named(_view._port_popup, "ConfirmPortDock")
	_check(game.location == "pier", "P0-21 confirming Port Travel actually returns the fleet to Lisbon")
	await _test_fleet_contact()


func _test_sea_system() -> void:
	var game := _view.game
	var position := _view.sea.ship_position()
	_key(KEY_F1)
	await _settle()
	await _press(_button_text(_popup("CommandOverlay"), "航海图"), "system / 航海图")
	var chart := _popup("VoyageChartWindow")
	_check(chart != null and chart.visible and _view.sea.dialogue_paused, "P0-05 Start opens the chart and pauses the helm at sea")
	if chart != null:
		var atlas := chart.find_child("ChartAtlas",true,false)
		_check(atlas != null and atlas.host == _view and not atlas.points.is_empty(), "chart is bound to live game")
		await _press(_button_text(chart, "收图"), "close voyage chart")
		await _settle()
	_check(not _view.sea.dialogue_paused and _view.sea.ship_position().is_equal_approx(position),
		"P0-05 closing the voyage chart resumes the same sea position")
	var gold := game.balance
	_key(KEY_F1)
	await _settle()
	await _press(_button_text(_popup("CommandOverlay"), "即时存档"), "system / 即时存档")
	await _press(_button_text(_popup("MDLogDecision"), "即时存档"), "confirm 即时存档 with hand")
	game.balance += 500
	_key(KEY_F1)
	await _settle()
	await _press(_button_text(_popup("CommandOverlay"), "存读航程"), "system / 存读航程")
	await _press_named(_popup("LoadSavePanel"), "LoadManualSave")
	_check(_view.game.is_at_sea() and _view.game.balance == gold and _view.sea.ship_position().is_equal_approx(position),
		"P0-05 loading at sea restores the stored balance and helm position")


func _test_fleet_contact() -> void:
	var game := _fixture()
	game.location = "sea"
	game._departed = true
	game._sea_days = 1
	game._departure_day = 1
	await _mount(game)
	var helm := _view.sea
	var state := _view._runtime_bridge.sync_from_legacy(game, helm)
	var found := false
	for fleet: Dictionary in state.ai_fleets.values():
		if fleet.encounterable and game.diplomacy.relation(game.country_id, int(fleet.nation)) > 40 and int(fleet.nation) < 6:
			helm._ship = Vector2(fleet.position[0], fleet.position[1])
			var snapshot := _view._sea_command_snapshot()
			found = snapshot.fleets.any(func(contact: Dictionary) -> bool: return "greet" in contact.get("actions", []))
			if found:
				break
	if not _check(found, "QA locates a live nearby vessel eligible for signal and attack"):
		return
	_key(KEY_C)
	await _settle()
	var panel := _view._sea_commands_panel
	await _open_pc_orders("talk","信号")
	panel=_view._sea_commands_panel
	await _press_named(panel, "SignalFleet")
	_check(_has_text(panel, "交谈，得知舰队正驶往"), "P0-21 Signal hails the selected live fleet through negotiation")
	await _open_pc_orders("fight","攻击")
	panel=_view._sea_commands_panel
	await _press_named(panel, "AttackFleet")
	_check(is_instance_valid(_view._negotiated_battle) and _view._sea_commands_panel == null,
		"P0-21 Attack hands the chosen fleet off to the live battle")


func _check_day(panel: Control, day: int) -> void:
	var label := panel._voyage_line as Label
	var expected := "航海 %d 天" % day
	_check(label != null and expected in label.text and _view._sailing_status.text.begins_with(expected),
		"P0-23 chart and Sea Commands both display voyage day %d" % day)


func _check_port_search(node_name: String, port_name: String) -> void:
	var panel := _popup(node_name)
	if panel == null:
		return
	var input := panel.find_child("PortNameSearch", true, false) as LineEdit
	var rows := panel.find_child("KnownPortRows", true, false) as VBoxContainer
	_check(rows.get_parent() is ScrollContainer and rows.get_child_count() > 10,
		"%s scrolls through known and discovered ports" % node_name)
	input.text = port_name
	input.text_changed.emit(input.text)
	await _settle()
	var found := rows.get_child(0) as Button if rows.get_child_count()==1 else null
	_check(found != null and not found.disabled and [port_name, "欧洲", "纬", "经", "°"].all(
		func(term:String)->bool:return term in found.text),
		"%s searches %s and returns the region and coordinates" % [node_name, port_name])


func _fixture(location := "square", tick := 18) -> Game:
	var game := Game.new()
	game.location = location
	game.seville_tick = tick
	game._forced_entry_cost_ticks = 1
	game._commissioned = true
	game._ship = true
	game._enrico = true
	game._tavern_gift = true
	game._visited_mother = true
	game._sailors = 20
	game.balance = 18000
	game.configure_campaign_flagship("coastal_caravel")
	game._food_tenths = 180
	game._water_tenths = 180
	return game


func _mount(game: Game) -> void:
	_view._pending_town_scene = ""
	_view._completed_replays.clear()
	_view.game = game
	_view.street_cell = Street.MANOR
	_view.page = "play"
	_view._render()
	await _settle()


func _finish_entry() -> void:
	for index in 24:
		var stage: Stage = _view._live_stage
		if not is_instance_valid(stage) or not stage.is_motion_busy():
			break
		stage.skip_active_walk()
		await process_frame
	await _settle()


func _menu_tile(name: String) -> void:
	await _press(_view._command_menu_button, "open gameplay menu")
	await _press_named(_view._command_grid, name)


func _press_named(parent: Node, name: String) -> void:
	var button := parent.find_child(name, true, false) as Button if parent != null else null
	await _press(button, "activate " + name)


func _press(button: Button, label: String) -> void:
	if not _check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled, label):
		return
	_click(button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	await _settle()


func _button_text(parent: Node, value: String) -> Button:
	if parent != null:
		for button: Button in parent.find_children("*", "Button", true, false):
			if button.text == value:
				return button
	return null


func _shop_card(parent: Node, prefix: String) -> Button:
	if parent != null:
		for button: Button in parent.find_children("*", "Button", true, false):
			if button.text.begins_with(prefix):
				return button
	return null


func _is_shop_icon(button: Button) -> bool:
	return button != null and button.icon is AtlasTexture and button.icon.atlas.resource_path == "res://art/shop_items.png"


func _has_text(parent: Node, first: String, second := "", third := "", fourth := "", fifth := "", sixth := "", seventh := "") -> bool:
	if parent == null:
		return false
	var contents := PackedStringArray()
	for label: Label in parent.find_children("*", "Label", true, false):
		contents.append(label.text)
	var value := "\n".join(contents)
	return [first, second, third, fourth, fifth, sixth, seventh].all(func(needle: String) -> bool:
		return needle.is_empty() or needle in value)


func _all_named(parent: Node, names: Array) -> bool:
	return parent != null and names.all(func(name: String) -> bool: return parent.find_child(name, true, false) != null)


func _popup(name: String) -> Control:
	var panel := _view._port_popup
	return panel if _check(is_instance_valid(panel) and panel.name == name, name + " is mounted") else null


func _close_popups() -> void:
	for depth in 4:
		if not is_instance_valid(_view._port_popup):
			return
		_key(KEY_ESCAPE)
		await _settle()


func _right_click() -> void:
	_click(Vector2(_viewport.size) / 2, MOUSE_BUTTON_RIGHT)


func _click(point: Vector2, button_index: MouseButton) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button_index
		event.position = point
		event.global_position = point
		event.pressed = pressed
		_viewport.push_input(event, true)


func _key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		_viewport.push_input(event, true)


func _start_button() -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_START
	event.pressed = true
	_viewport.push_input(event, true)


func _settle() -> void:
	for frame in 3:
		await process_frame


func _check(ok: bool, description: String) -> bool:
	_checks += 1
	if not ok:
		_failures += 1
	print("PASS  " if ok else "FAIL  ", description)
	return ok


func _finish() -> void:
	Engine.time_scale = 1.0
	print("R10 Menus and Rooms: %d/%d passed" % [_checks - _failures, _checks])
	print("FAILURES: ", _failures)
	quit(1 if _failures else 0)
