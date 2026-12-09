extends SceneTree

## End-to-end wiring: the game view mounts the port UI on the Lisbon street page,
## binds it to the live model, and a facility tap must open the game's own page.

const Game := preload("res://joao_opening.gd")
const PRELOAD_BRIDGE := preload("res://port_ui_bridge.gd")
const VIEW := preload("res://opening.tscn")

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

	var host := Control.new()
	view.add_child(host)
	check(view._mount_port_ui(host), "view mounts the port UI on the Lisbon street page")
	check(view.port_ui != null, "view keeps a handle on the port UI")
	await process_frame
	check(host.get_child_count() >= 1, "port UI is inside the street pane")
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

	view.port_ui.open_facility("market")
	await process_frame
	check(game.location == "market", "tapping the exchange opens the market page (%s)" % game.location)
	check(view.port_ui.active_modal == "", "the demo drawer stays closed once the host owns facilities")

	game.location = "square"
	view.port_ui.depart_requested.emit({})
	await process_frame
	check(game.location == "pier", "the sail button goes to the departure office (%s)" % game.location)

	# 外港：塞维利亚也挂同一套 UI，门点来自 ROM 的门表。
	game.location = "seville"
	var host2 := Control.new()
	view.add_child(host2)
	check(view._mount_port_ui(host2), "view mounts the port UI in a foreign port too")
	await process_frame
	check(str(view.port_ui.state["port"]["id"]) == "seville",
		"foreign town loads its own MD map (%s)" % view.port_ui.state["port"]["id"])
	check(view.port_ui.buildings.size() == 10, "foreign town exposes the ten doors (%d)" % view.port_ui.buildings.size())
	game.location = "square"
	# 回到里斯本，后面的用例都按里斯本的城图算。
	view.port_ui.bind_live_state(PRELOAD_BRIDGE.live_state(game))

	# 原版进门：走到旅店门前按上方向键，直接进游戏的红鲸亭页面。
	game.location = "square"
	view.port_ui.player_pos = Vector2((27 + 0.5) * view.port_ui.tile_size,
		(20 + 0.5) * view.port_ui.tile_size)
	check(view.port_ui.try_enter_ahead(Vector2(0, -1)), "pressing up at the inn door is accepted")
	await process_frame
	check(game.location == "inn", "walking up into the inn opens the game's inn page (%s)" % game.location)

	game.location = "square"
	# 回到城内要落在刚离开的那扇门前，而不是出生点。
	view.street_cell = Vector2i(3, 22)  # 教堂门前（MD 门表）
	view._mount_port_ui(host)
	await process_frame
	var door_px := Vector2((3 + 0.5) * view.port_ui.tile_size, (22 + 0.5) * view.port_ui.tile_size)
	check(view.port_ui.player_pos.is_equal_approx(door_px),
		"returning to town puts the captain back at the last door (%s)" % str(view.port_ui.player_pos))

	game.location = "square"
	# 打烊：02:00 时交易所不营业，点了不能进页面，门口要挂「闭市」。
	game.seville_tick = 4
	view.port_ui.bind_live_state(PRELOAD_BRIDGE.live_state(game))
	await process_frame
	var open_map: Dictionary = view.port_ui.state["facility_open"]
	check(open_map.has("market") and not bool(open_map["market"]),
		"02:00 closes the exchange (market open=%s)" % str(open_map.get("market")))
	check(bool(open_map.get("pier", false)), "the departure office stays open at night")
	check(bool(open_map.get("home", false)), "the manor never counts as closed")
	check(view.port_ui._closed_marks.size() >= 1,
		"closed facilities carry a marker (%d)" % view.port_ui._closed_marks.size())
	# 门口提示改口成「闭市」——仍允许进门问讯，由游戏自己处理。
	view.port_ui.player_pos = Vector2((11 + 0.5) * view.port_ui.tile_size,
		(22 + 0.5) * view.port_ui.tile_size)
	view.port_ui._update_proximity()
	check(view.port_ui._door_prompt_lbl.text.contains("闭市"),
		"the prompt marks the closed shop (%s)" % view.port_ui._door_prompt_lbl.text)
	game.seville_tick = 28
	view.port_ui.bind_live_state(PRELOAD_BRIDGE.live_state(game))
	await process_frame
	check(view.port_ui._closed_marks.is_empty(), "nothing is marked closed at 14:00")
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

	print("----")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)

