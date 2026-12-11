extends SceneTree

## Contract between the game model and the port UI: the bridge must feed live
## values, and every facility the UI shows must map to the game's own door action.

const Game := preload("res://joao_opening.gd")
const Bridge := preload("res://port_ui_bridge.gd")
const Outfitter := preload("res://outfitter.gd")
const PORT_UI := preload("res://port_ui/scenes/port_ui.tscn")

var failures := 0


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)


func _initialize() -> void:
	_run()


func _run() -> void:
	var game := Game.new()
	game.location = "street"
	game.balance = 4321
	game._sailors = 20
	check(game.configure_campaign_flagship("coastal_caravel"), "flagship configured")
	game._set_ship_supply(0, "food", 120)
	game._set_ship_supply(0, "water", 90)

	check(Bridge.has_md_town("lisbon"), "Lisbon has an MD town dataset")
	check(not Bridge.has_md_town("nowhere"), "unknown port reports no dataset")

	var state := Bridge.live_state(game)
	var date: Vector3i = game.calendar_date(int(game._bank_elapsed_days))
	check(int(state["year"]) == date.x and int(state["month"]) == date.y and int(state["day"]) == date.z,
		"date comes from the game calendar (%d-%d-%d)" % [state["year"], state["month"], state["day"]])
	check(int(state["gold"]) == 4321, "gold comes from the balance (%d)" % state["gold"])
	check(int(state["food"]) == 12, "food in barrels (%d)" % state["food"])
	check(int(state["water"]) == 9, "water in barrels (%d)" % state["water"])
	check(int(state["crew"]) == 20, "crew from the fleet (%d)" % state["crew"])
	check(int(state["hull"]) > 0, "hull from the flagship (%d)" % state["hull"])
	var index := int(state["port"]["market_index"])
	check(index >= 50 and index <= 150, "price index is a real market rate (%d%%)" % index)
	check(index == int(game.market_rates.average_percent(int(game.current_port_id()))),
		"price index matches the port's average market rate (%d)" % index)
	check(str(state["port"]["id"]) == "lisbon", "port id resolved for the town map (%s)" % state["port"]["id"])

	# 人物行走图用原版 art/actors 的四向 16×16 图。
	var poses: Dictionary = state["walk_poses"]
	check(poses.size() == 4, "four walking poses supplied (%d)" % poses.size())
	for direction in ["up", "down", "left", "right"]:
		check(poses.has(direction), "pose supplied: " + direction)
		if poses.has(direction):
			check(str(poses[direction].resource_path).contains("art/actors/joao_"),
				"pose %s comes from the MD actor art (%s)" % [direction, poses[direction].resource_path])

	# Town clock comes from the voyage clock, in half-hours.
	for row in [[4, 2, "02:00"], [28, 0, "14:00"], [37, 1, "18:30"], [44, 2, "22:00"], [9, 0, "04:30"], [13, 0, "06:30"]]:
		game.seville_tick = row[0]
		var phase := Bridge.time_phase(game)
		var text := Bridge.hour_text(game)
		check(phase == row[1], "tick %d is phase %d (%d)" % [row[0], row[1], phase])
		check(text == row[2], "tick %d reads %s (%s)" % [row[0], row[2], text])
	game.seville_tick = 28
	var timed := Bridge.live_state(game)
	check(int(timed["time_phase"]) == 0, "live state carries the day phase")
	check(str(timed["hour_text"]) == "14:00", "live state carries the clock text")

	# The model has a night slot per town, but Lisbon's is empty — the UI must not
	# promise a treasure this shop does not stock.
	game.seville_tick = 28
	var day_items := Bridge.shop_items(game)
	game.seville_tick = 4
	var night_items := Bridge.shop_items(game)
	check(day_items.size() >= 3, "day stock has the normal slots (%d)" % day_items.size())
	check(night_items.size() == day_items.size(),
		"Lisbon stocks no extra item at 02:00 (%d -> %d)" % [day_items.size(), night_items.size()])
	var secrets := 0
	for item: Dictionary in night_items:
		if bool(item["secret"]):
			secrets += 1
	check(secrets == 0, "Lisbon's night slot is empty, nothing flagged secret (%d)" % secrets)
	for item: Dictionary in night_items:
		check(not str(item["name"]).is_empty() and int(item["price"]) > 0,
			"stock entry carries a real name and price (%s %d)" % [item["name"], item["price"]])
	# ... while the model really does open a fourth slot in towns that have one.
	var night_town := -1
	for port in range(100):
		if Outfitter.stock(port, 4).size() == 4 and Outfitter.stock(port, 16).size() == 3:
			night_town = port
			break
	check(night_town >= 0, "some town opens a fourth night slot (port %d)" % night_town)
	game.seville_tick = 28

	# The ROM table stores the approach square, one tile below the door.
	var lisbon_doors := Bridge.town_doors(game)
	check(lisbon_doors.size() == 11, "Lisbon exposes eleven doors (%d)" % lisbon_doors.size())
	_check_door_cells(lisbon_doors, game.facility_steps(), "Lisbon")
	check(lisbon_doors["home"]["action_id"] == "go_home", "the prologue manor uses go_home")
	check(lisbon_doors["tavern"]["action_id"] == "inn", "slot 1 uses the legacy Lisbon tavern action")
	check(lisbon_doors["inn"]["action_id"] == "lodging", "slot 4 uses the Lisbon lodging action")

	game.location = "seville"
	check(Bridge.port_id(game) == "seville", "foreign port resolves its town id")
	check(Bridge.has_md_town("seville"), "Seville has an MD town dataset")
	var foreign_doors := Bridge.town_doors(game)
	var steps: Dictionary = game.facility_steps()
	check(foreign_doors.size() == 12, "Seville exposes all twelve slots")
	_check_door_cells(foreign_doors, steps, "Seville")
	check(foreign_doors["tavern"]["action_id"] == "door_1"
		and foreign_doors["inn"]["action_id"] == "door_4"
		and foreign_doors["fortune_teller"]["action_id"] == "door_11",
		"Seville routes tavern, inn and fortune teller to their ROM slots")
	check(Bridge.live_state(game)["spawn_cell"] == Vector2i(steps[3]),
		"the captain enters Seville at the pier")
	var foreign_state: Dictionary = Bridge.live_state(game)
	check(str(foreign_state["port"]["status"]) != "本国首都",
		"foreign port is not labelled as the home capital (%s)" % foreign_state["port"]["status"])
	check(str(foreign_state["port"]["status"]).contains("港口"),
		"foreign port carries its nation (%s)" % foreign_state["port"]["status"])
	check(int(foreign_state["port"]["commerce"]) > 0,
		"commerce comes from the economy (%d)" % foreign_state["port"]["commerce"])
	game.location = "square"
	var home_state: Dictionary = Bridge.live_state(game)
	check(str(home_state["port"]["status"]) == "本国首都",
		"Lisbon still reads as the home capital (%s)" % home_state["port"]["status"])
	# 纹章按所属国换，中立港留空
	check(str(home_state["port"]["crest"]) == "crest_portugal",
		"Lisbon shows the Portuguese crest (%s)" % home_state["port"]["crest"])
	game.location = "seville"
	check(str(Bridge.live_state(game)["port"]["crest"]) == "crest_spain",
		"Seville shows the Spanish crest")
	game.location = "square"
	check(Bridge.port_crest({"owner": 99}) == "", "a neutral port gets no crest")
	check(Bridge.port_crest({"owner": 2}) == "crest_ottoman", "nation 2 maps to the Ottoman crest")
	# 五枚新纹章来自用户提供的原图，统一 30×36；葡萄牙那枚是 UI 原带（22×26）
	var theme := preload("res://port_ui/scripts/port_ui_theme.gd")
	for crest_key: String in ["crest_spain", "crest_ottoman", "crest_england",
			"crest_italy", "crest_netherlands"]:
		var texture: Texture2D = theme.get_tex(crest_key)
		check(texture != null and texture.get_size() == Vector2(30, 36),
			"%s is a 30x36 crest (%s)" % [crest_key, str(texture.get_size()) if texture else "missing"])
	check(theme.get_tex("crest_portugal") != null, "the original Portuguese crest still loads")
	# 与该国的关系：本国 / 同盟 / 友好 / 中立 / 敌对 / 空
	check(Bridge.port_relation(game, {"owner": int(game.fleet_flag())}) == "本国",
		"the home country reads as 本国")
	check(Bridge.port_relation(game, {"owner": -1}) == "", "a neutral port has no relation")
	var ally := 0
	var enemy := 0
	for nation in 6:
		if nation == int(game.fleet_flag()):
			continue
		var relation := Bridge.port_relation(game, {"owner": nation})
		if relation == "同盟":
			ally += 1
		elif relation == "敌对":
			enemy += 1
	check(ally > 0, "some nation is allied with the captain (%d)" % ally)
	check(enemy > 0, "some nation is hostile (%d)" % enemy)

	# 状态栏「在忙什么」：读真实旗标，没有就留空
	var bare_game := Game.new()
	bare_game.location = "square"
	check(Bridge.focus_text(bare_game) == "", "a fresh captain has no focus line (%s)" % Bridge.focus_text(bare_game))
	bare_game.collector_contract = true
	check(Bridge.focus_text(bare_game).contains("公会委托"),
		"the guild contract shows up in the status bar (%s)" % Bridge.focus_text(bare_game))

	var expected := {"market": "market", "tavern": "inn", "inn": "lodging", "yard": "yard", "pier": "pier",
		"palace": "palace", "guild": "guild", "home": "home", "bank": "bank",
		"shop": "shop", "church": "church"}
	for fid: String in expected:
		check(Bridge.facility_action(fid) == expected[fid],
			"%s opens the %s page" % [fid, expected[fid]])
	check(Bridge.facility_action("fortune", true) == "door_11"
		and Bridge.facility_action("door_4", true) == "door_4", "foreign facade aliases route to the same slot")
	check(Bridge.facility_action("unknown") == "", "unknown facility maps to no action")

	# Binding should keep the same facades and replace the demo's state.
	var ui: Control = PORT_UI.instantiate()
	root.add_child(ui)
	await process_frame
	await process_frame
	ui.bind_live_state(state)
	var ids: Array[String] = []
	for building: Dictionary in ui.buildings:
		ids.append(str(building["id"]))
	for fid: String in expected:
		check(ids.has(fid), "port UI shows " + fid)
	check(ui._lbl_gold.text == "4,321G", "port UI gold label reads the live balance (%s)" % ui._lbl_gold.text)
	check(int(ui.state["gold"]) == 4321, "bound state replaced the demo gold")

	print("----")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)


func _check_door_cells(doors: Dictionary, steps: Dictionary, port: String) -> void:
	for id: String in doors:
		var door: Dictionary = doors[id]
		var slot := int(door.rom_slot)
		check(door.approach_cell == steps.get(slot) and door.door_cell == door.approach_cell + Vector2i.UP,
			"%s %s door and approach match the ROM slot" % [port, id])
