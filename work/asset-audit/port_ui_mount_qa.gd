extends SceneTree

## End-to-end wiring: the game view mounts the port UI on the Lisbon street page,
## binds it to the live model, and a facility tap must open the game's own page.

const Game := preload("res://joao_opening.gd")
const PRELOAD_BRIDGE := preload("res://port_ui_bridge.gd")
const VIEW := preload("res://opening.tscn")
const Stage := preload("res://rpg_stage/rpg_stage.gd")

var failures := 0


func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var view: Control = VIEW.instantiate()
	root.add_child(view)
	await process_frame

	var game := Game.new()
	game.location = "square"
	game.balance = 1234
	game._sailors = 20
	game.configure_campaign_flagship("coastal_caravel")
	game._set_ship_supply(0, "food", 100)
	game._set_ship_supply(0, "water", 100)
	view.game = game
	view.page = "play"
	view.slots.directory = "user://port-ui-mount-qa"
	DirAccess.make_dir_recursive_absolute(view.slots.directory)
	view._render()
	await process_frame
	if view.port_ui == null:
		check(false, "view mounts the port UI on the Lisbon street page")
		quit(1)
		return
	check(view._body.is_ancestor_of(view.port_ui), "port UI is inside the street pane")
	check(str(view.port_ui.state["port"]["id"]) == "lisbon",
		"port UI bound to the live port (%s)" % view.port_ui.state["port"]["id"])
	check(int(view.port_ui.state["gold"]) == 1234,
		"port UI bound to the live balance (%d)" % view.port_ui.state["gold"])
	check(not view.port_ui._pc_walk_bar.visible,
		"the keyboard hint bar stays hidden once the host owns the town")
	check(str(view.port_ui._player_sprite.texture.resource_path).contains("art/actors/joao_"),
		"the captain is drawn with the MD actor art (%s)" % view.port_ui._player_sprite.texture.resource_path)
	var portrait_tex: Texture2D = view.port_ui._captain_portrait.texture
	var portrait_source := ""
	if portrait_tex is AtlasTexture:
		portrait_source = str(portrait_tex.atlas.resource_path) if portrait_tex.atlas != null else ""
	elif portrait_tex != null:
		portrait_source = str(portrait_tex.resource_path)
	check(portrait_source.contains("art/captains/joao"),
		"the top-left portrait shows the captain (%s)" % portrait_source)
	var shown_npcs := 0
	var npc_art := true
	var npc_size_ok := true
	for index in view.port_ui._npc_nodes.size():
		var node: TextureRect = view.port_ui._npc_nodes[index]
		if node.visible:
			shown_npcs += 1
		if node.texture == null or not str(node.texture.resource_path).contains("npc_town_"):
			npc_art = false
		if node.texture != null and not node.size.is_equal_approx(Vector2(32, 32)):
			npc_size_ok = false
	check(shown_npcs == 3, "the town keeps its three walking NPCs (%d)" % shown_npcs)
	check(npc_art, "NPCs use the townsfolk art cut from the original capture")
	check(npc_size_ok, "townsfolk are drawn at the captain's scale (32x32)")

	# NPCs really walk: hold the frame loop and watch a cell change.
	var before_cells: Array = []
	for index in view.port_ui._npc_cells.size():
		before_cells.append(view.port_ui._npc_cells[index])
	for i in 240:
		view.port_ui._process(0.05)
		if view.port_ui._npc_cells != before_cells:
			break
	check(view.port_ui._npc_cells != before_cells, "NPCs wander along the streets")

	var street: PortUI = view.port_ui
	street.open_facility("market")
	check(not street.walk_path.is_empty(), "tapping the exchange queues a walk")
	_finish_walk(street)
	await process_frame
	check(game.location == "market", "tapping the exchange opens the market page (%s)" % game.location)
	check(view.port_ui == null and view._interior._live_stage is Stage,
		"the host shows a real room after the street walk")

	view._act("back")
	view.port_ui.depart_requested.emit({})
	await process_frame
	check(game.location == "pier", "the sail button goes to the departure office (%s)" % game.location)

	# 外港：塞维利亚也挂同一套 UI，门点来自 ROM 的门表。
	game.location = "seville"
	view.street_cell = game.facility_steps()[3]
	view._render()
	await process_frame
	check(view.port_ui != null, "view mounts the port UI in a foreign port too")
	check(str(view.port_ui.state["port"]["id"]) == "seville",
		"foreign town loads its own MD map (%s)" % view.port_ui.state["port"]["id"])
	check(view.port_ui.buildings.size() == 12, "foreign town exposes twelve doors (%d)" % view.port_ui.buildings.size())
	game.location = "square"
	game.seville_tick = 28
	var tavern_cell: Vector2i = PRELOAD_BRIDGE.town_doors(game)["tavern"]["approach_cell"]
	view.street_cell = tavern_cell
	view._render()
	await process_frame

	# 红鲸亭占用 1 号门，旅馆是另一扇门。
	check(view.port_ui.try_enter_ahead(Vector2.UP), "pressing up on the tavern approach is accepted")
	await process_frame
	check(game.location == "inn", "the tavern facade opens the legacy inn page (%s)" % game.location)

	view._act("back")
	await process_frame
	check(view.port_ui.player_cell() == tavern_cell,
		"returning to town puts the captain back at the tavern approach")

	# 打烊：02:00 时交易所不营业，离开视图和时刻保持原样。
	game.seville_tick = 4
	var market_cell: Vector2i = PRELOAD_BRIDGE.town_doors(game)["market"]["approach_cell"]
	view.street_cell = market_cell
	view._render()
	await process_frame
	var open_map: Dictionary = view.port_ui.state["facility_open"]
	check(open_map.has("market") and not bool(open_map["market"]),
		"02:00 closes the exchange (market open=%s)" % str(open_map.get("market")))
	check(bool(open_map.get("pier", false)), "the departure office stays open at night")
	check(not bool(open_map.get("home", true)) and not game.facility_open(7),
		"the manor follows the game's invitation gate")
	check(view.port_ui._closed_marks.size() >= 1,
		"closed facilities carry a marker (%d)" % view.port_ui._closed_marks.size())
	check(view.port_ui._door_prompt_lbl.text.contains("闭市"),
		"the prompt marks the closed shop (%s)" % view.port_ui._door_prompt_lbl.text)
	var closed_street: PortUI = view.port_ui
	check(closed_street.try_enter_ahead(Vector2.UP) and view.port_ui == closed_street
		and game.location == "square" and game.seville_tick == 4, "a denied door keeps the real street and its clock")
	check(closed_street._door_prompt_lbl.text.contains("02:00") and game.door_denied_notice.is_empty(),
		"the door bubble consumes the model's specific refusal")
	game.seville_tick = 28
	view._render()
	await process_frame
	check(bool(view.port_ui.state["facility_open"]["market"]) and not bool(view.port_ui.state["facility_open"]["home"])
		and view.port_ui._closed_marks.size() == 1, "only the uninvited residence stays closed at 14:00")
	check(view.port_ui._minimap_frame == null,
		"the town minimap stays off by default (it earned its removal)")
	check(view.port_ui._minimap_facility_dots.is_empty(),
		"no minimap dots are spawned while the map is off")

	# Buying from the shop must move real money and land in the inventory.
	game.location = "square"
	game.seville_tick = 28
	view.port_ui.bind_live_state(PRELOAD_BRIDGE.live_state(game))
	var items: Array = view.port_ui.state["items"]
	check(not items.is_empty(), "shop shows the model's stock (%d items)" % items.size())
	if not items.is_empty():
		var item: Dictionary = items[0]
		var price := int(item["price"])
		var before := int(game.balance)
		game.balance = before + price + 500
		view.port_ui.purchase_handler.call(item)
		await process_frame
		check(int(game.balance) == before + 500,
			"buying %s costs its listed price (%d -> %d)" % [item["name"], before + price + 500, game.balance])
		check(str(item["name"]) in game.inventory,
			"%s lands in the inventory" % item["name"])

	for route in [["square", "inn", "lodging", 4],
			["seville", "inn", "door_4", 4], ["seville", "fortune_teller", "door_11", 11]]:
		game.location = route[0]
		game.seville_tick = 32
		var cell: Vector2i = PRELOAD_BRIDGE.town_doors(game)[route[1]]["approach_cell"]
		view.street_cell = cell
		view._render()
		await process_frame
		check(view._town_facility_action(route[1]) == route[2] and view.port_ui.try_enter_ahead(Vector2.UP)
			and game.location.ends_with("_room") and game.seville_slot == route[3],
			"%s opens slot %d from its actual facade" % [route[0], route[3]])
		view._act("back")
		await process_frame
		check(game.location == route[0] and view.port_ui != null and view.port_ui.player_cell() == cell,
			"%s slot %d returns to its precise approach" % [route[0], route[3]])

	print("----")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)


func _finish_walk(ui: PortUI) -> void:
	for step in 400:
		if not ui.is_visible_in_tree() or ui.walk_path.is_empty():
			return
		ui._process(0.05)

