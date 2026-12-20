extends SceneTree

# godot --headless --path . --script res://tests/expedition_catalog_qa.gd
const Game := preload("res://joao_opening.gd")
const Sea := preload("res://lisbon_sea.gd")
const Ledger := preload("res://adventure_fame.gd")
const Bridge := preload("res://uw2_core/runtime_bridge.gd")
const Duel := preload("res://joao_yard_duel.gd")
const Terrain := preload("res://lisbon_terrain.gd")
const Shore := preload("res://shore_exploration.gd")
const Catalog := preload("res://catalog_data.gd")
const Plates := preload("res://expedition_plates.gd")

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)


func run() -> void:
	check_legacy_findings()
	var game := Game.new()
	game.location = "square"
	game.seville_tick = 18
	game._commissioned = true
	game._ship = true
	game._enrico = true
	game._tavern_gift = true
	game._visited_mother = true
	game._sailors = 30
	game._water_tenths = 100
	game._food_tenths = 400
	game.balance = 1000000
	game._forced_entry_cost_ticks = 1
	check(game.act("guild"), "enter guild")
	check(game.company_action("register"), "registered company opens Ying Tian")
	game._departed = true
	game.location = str(Game.TOWN_IDS.find_key(94)) + "_room"
	game.seville_slot = 9
	game._active_visit = {}

	var initial_cash := game.balance
	for id in [104,105,106]:
		var item := Game.Outfitter.item(id)
		check(Game.Outfitter.identify(item.name).id == id, "stable equipment ID")
		check(Game.Outfitter.icon_texture(id) != null, "shop equipment icon")
		check(game.act("outfit_buy_%d" % id), "buy at Quanzhou shop")
		check(item.name in game.inventory, "equipment acquired")
		initial_cash -= int(item.price)
	check(game.balance == initial_cash, "prices paid")
	check(game.act("outfit_buy_106") and game.inventory.count("柳叶刀") == 1 and game.balance == initial_cash, "no duplicate purchase")
	check(game.act("equip_柳叶刀"), "equip saber")
	var duel := Duel.new(-1, {"equipped_weapon":game.equipped_weapon})
	check(duel.snapshot().joao_weapon == "柳叶刀", "duel receives saber")
	check(duel._joao.weapon == 28, "saber attack implemented")

	game.location = "sea"
	game.seville_slot = -1
	game._active_visit = {}
	var sea := Sea.new()
	sea.discoveries = game.discoveries
	get_root().add_child(sea)
	sea.voyage_model = game
	sea._ship = Vector2(904,398)
	var bridge := Bridge.new()
	var survey := bridge.execute_sea_command(game, "survey", {}, sea)
	check(survey.get("instrument", {}).get("name","") == "牵星板" and survey.coordinates is Dictionary, "star boards return coordinates")

	var terrain := Terrain.new()
	var lead_confirmed := false
	for point in [Vector2i(904,398),Vector2i(905,454),Vector2i(891,456),Vector2i(1947,680)]:
		for y in range(point.y - 4, point.y + 5):
			for x in range(point.x - 4, point.x + 5):
				var ship := Vector2i(x, y)
				if not terrain.is_water(ship):
					continue
				for direction: Vector2i in Game.NATIVE_LANDING_CURSORS:
					var land := game.shore_target(ship,direction)
					if (land - ship).abs().x != 3 and (land - ship).abs().y != 3:
						continue
					check(game.begin_camp(ship,land), "lead line allows sounded landing")
					game.leave_camp()
					game.inventory.erase("测深锤")
					check(not game.shore_landing_allowed(ship,land), "extended landing requires lead line")
					game.inventory.append("测深锤")
					lead_confirmed = true
					break
				if lead_confirmed: break
			if lead_confirmed: break
		if lead_confirmed: break
	check(lead_confirmed, "at least one useful sounding")

	var berths := {300:Vector2(904,398), 301:Vector2(905,454), 302:Vector2(891,456), 303:Vector2(1947,680)}
	var neighboring_ports := {300:136,301:94,302:94,303:56}
	var inactive := Ledger.new()
	check(inactive.site_locked(Ledger.village_data(300)), "Ying Tian settlement follows route opening")
	for id: int in berths:
		sea._ship = berths[id]
		var nearby_harbor := Game.Harbors.berth(neighboring_ports[id])
		check(not sea._local_water_route(Vector2i(nearby_harbor), Vector2i(berths[id])).is_empty(), "connected water approach %d" % id)
		check(terrain.is_water(Vector2i(berths[id])), "water approach %d" % id)
		game.discoveries.scan(berths[id])
		check(game.discoveries.has_sighted(id), "seen on approach %d" % id)
		sea._update_dock()
		check(sea.nearby_village == id, "real sea landing target %d" % id)
		var shore := Shore.new()
		sea.add_child(shore)
		shore.open(game, berths[id], true)
		var village := Ledger.village_data(id)
		var heading := (Vector2i(village.x, village.y) - Vector2i(berths[id])).sign()
		shore._bearing = Shore.DIRECTIONS.values().find(heading)
		shore.turn_cursor(Vector2.ZERO)
		check(shore._village == id, "MD shore cursor targets site %d" % id)
		shore.queue_free()
		check(game.discoveries.enter_village(id), "enter site %d" % id)
		var before_food:=game.ship_supply(0,"food")
		var result := game.explore_village()
		for servings in range(1,16):
			if result.status!="need_hospitality":break
			check(game.entertain_village(),"share food")
			check(game.discoveries.hospitality==5*servings and before_food-game.ship_supply(0,"food")==20*servings,"food price")
			result=game.explore_village()
		var picture := Plates.icon(id)
		check(picture!=null and picture.get_size()==Vector2(32,32),"finding plate %d"%id)
		check(result.status == "found" and result.finding == Ledger.village_data(id).finding, "new native-style finding %d" % id)
		check(game.explore_village().status == "already_found", "site cannot award twice")
		if id == 300:
			var saved := Game.new()
			check(saved.restore(JSON.parse_string(JSON.stringify(game.to_save()))), "save mid-visit")
			check(saved.discoveries.village_id == id and saved.discoveries.has_finding(id), "visit state persists")
			var wrapped := bridge.sync_from_legacy(game, sea)
			check(bridge.sync_back_to_legacy(game, wrapped), "bridge preserves active visited site")
			check(game.discoveries.village_id == id and game.discoveries.has_finding(id), "bridge preserves expansion finding")
			sea.discoveries = game.discoveries
		game.discoveries.leave_village()

	game.discoveries.scan(Vector2(1941,682))
	check(game.discoveries.enter_village(177), "original Amazon village still available")
	check(game.explore_village().status == "already_found", "shared Amazon record cannot be double-awarded")
	game.discoveries.leave_village()
	check(game.discoveries.pending_reports().size() == 4, "four pending reports")
	game.location = "bordeaux_room"
	game.seville_slot = 7
	game.seville_tick = 18
	game.collector_contract = true
	game.collector_port = 27
	var before := game.balance
	var target_port := game.current_port_id()
	for id: int in berths:
		var quote := game.discoveries.report_quote(id,27)
		var paid_by_game := game.act("report_%d" % id)
		check(target_port == 27 and paid_by_game, "collector settlement %d" % id)
		check(not game.act("report_%d" % id), "no second payout")
		before += int(quote.gold)
	check(game.balance == before, "all report rewards credited")
	var restored := Game.new()
	check(restored.restore(JSON.parse_string(JSON.stringify(game.to_save()))), "final save")
	check(restored.discoveries.pending_reports().is_empty() and restored.discoveries.findings_count() == 4, "reported discoveries reload")
	check(restored.equipped_weapon == "柳叶刀" and "测深锤" in restored.inventory and "牵星板" in restored.inventory, "equipment reload")
	sea.queue_free()
	print("EXPEDITION CATALOG QA failures=", failures)
	quit(failures)


func check_legacy_findings() -> void:
	var catalog := Catalog.new()
	var error := catalog.load_file("res://data/expansion.json")
	check(error.is_empty(), "catalog source and link validation " + error)
	if not error.is_empty():
		return
	var displays := catalog.records("discoveries")
	var original := displays.filter(func(row: Dictionary) -> bool: return str(row.id).begins_with("md_disc_"))
	check(original.size() == 98 and displays.size() == 101, "98 original findings and three additional plates")
	var amazon := displays.filter(func(row: Dictionary) -> bool: return row.name == "波罗罗卡涌潮")
	check(amazon.size() == 1 and amazon[0].id == "md_disc_177", "single original Amazon catalog listing")
	check(catalog.record("discoveries", "pororoca").alias_of == "md_disc_177", "legacy Amazon catalog link")
	check(catalog.record("villages", "houzhu_settlement").name == "台湾西北岸村落", "Taiwan village catalog label")
	check(catalog.record("discoveries", "watertight_bulkheads").name == "台湾蓝鹊", "legacy Taiwan catalog link")
	check(catalog.record("discoveries", "luoyang_bridge").name == "泉州洛阳桥", "Quanzhou catalog name")

	var names := {301:"台湾蓝鹊", 302:"泉州洛阳桥"}
	var gold := {301:10500, 302:7000}
	for id: int in names:
		var ledger := Ledger.new()
		var saved := {"sightings":[id], "findings":[id], "reports":[], "village":id}
		check(ledger.restore_state(saved), "restore pending legacy finding %d" % id)
		check(ledger.explore(30).status == "already_found", "restored finding cannot be awarded twice %d" % id)
		var quote := ledger.report_quote(id, 27)
		check(quote.get("finding") == names[id] and quote.get("gold") == gold[id],
			"updated pending report preserves gold %d" % id)
		saved.reports = [id]
		check(ledger.restore_state(saved) and ledger.pending_reports().is_empty() and ledger.report(id, 27).is_empty(),
			"already reported legacy finding cannot pay again %d" % id)
		check(ledger.export_state().findings == [id] and ledger.export_state().reports == [id],
			"unchanged save IDs %d" % id)

	for found: int in [177, 303]:
		var other := 303 if found == 177 else 177
		var ledger := Ledger.new()
		check(ledger.restore_state({"sightings":[177,303], "findings":[found], "reports":[found], "village":other}),
			"either original Amazon save ID restores %d" % found)
		var result := ledger.explore(30)
		check(result.status == "already_found" and result.finding == "波罗罗卡涌潮"
			and ledger.pending_reports().is_empty(), "same Amazon discovery cannot pay twice %d" % found)
