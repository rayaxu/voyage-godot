extends SceneTree

## The port UI imported from the H:/AI/port_ui_godot build must load inside this
## project: town map, facilities, the five-button dock, the 02:00 treasure night
## and the live-state hooks the game will drive.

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
	var ui: Control = PORT_UI.instantiate()
	root.add_child(ui)
	await process_frame
	await process_frame

	check(ui._md_mode, "MD original town map is active")
	check(ui.map_w == 32 and ui.map_h == 32, "town map is the MD 32x32 grid (%dx%d)" % [ui.map_w, ui.map_h])
	check(ui._md_town_tex != null, "MD town image built from art/towns + tiles json")
	check(ui.walkable_rows.size() == 32, "walkable rows padded to the MD grid (%d)" % ui.walkable_rows.size())
	var spawn_tile := Vector2i(int(ui.player_pos.x / ui.tile_size), int(ui.player_pos.y / ui.tile_size))
	check(spawn_tile == Vector2i(25, 13), "spawn on the MD manor tile (%s)" % str(spawn_tile))
	check(ui._is_tile_walkable(25, 13), "manor tile is walkable")
	check(ui._is_tile_walkable(16, 5), "palace door tile is walkable")
	check(not ui._is_tile_walkable(0, 0), "map corner stays blocked")
	check(not ui.walkable_rows.is_empty(), "walkable grid loaded")
	check(ui.buildings.size() >= 10, "ten facilities on the map (%d)" % ui.buildings.size())
	check(ui.npcs.size() >= 3, "city NPCs present (%d)" % ui.npcs.size())
	var npc_cells := {}
	for npc: Dictionary in ui.npcs:
		var cell := Vector2i(int(npc["tx"]), int(npc["ty"]))
		check(ui._is_tile_walkable(cell.x, cell.y),
			"NPC %s stands on a walkable MD cell %s" % [str(npc.get("id", "?")), str(cell)])
		check(not npc_cells.has(cell), "NPC %s has its own cell" % str(npc.get("id", "?")))
		npc_cells[cell] = true
	var dock_buttons := 0
	for child in ui._cmd_box.get_children():
		if child is Button:
			dock_buttons += 1
	check(dock_buttons == 5, "five command buttons in the dock (%d)" % dock_buttons)
	check(ui._cmd_buttons.size() == 4, "four parchment tiles plus the crimson CTA")
	check(ui._btn_sail != null, "crimson sail button exists")

	var ids: Array[String] = []
	var doors := {}
	for building: Dictionary in ui.buildings:
		ids.append(str(building.get("id", "")))
		doors[str(building.get("id", ""))] = Vector2i(int(building["door_tx"]), int(building["door_ty"]))
	var street := load("res://lisbon_street.gd")
	for wanted: String in street.ENTRANCES:
		check(ids.has(wanted), "facility present: " + wanted)
		check(doors.get(wanted, Vector2i(-1, -1)) == street.ENTRANCES[wanted],
			"%s door sits on the MD cell %s" % [wanted, str(street.ENTRANCES[wanted])])
	check(ui.buildings.size() == 10, "ten facilities, one per MD door (%d)" % ui.buildings.size())
	check(not ids.has("tavern"), "the invented tavern door is gone")
	check(ui._roof_tags.is_empty(), "no roof name plates over the buildings")

	# Day -> dusk -> 02:00 treasure night
	ui.cycle_time_phase()
	ui.cycle_time_phase()
	check(int(ui.state["time_phase"]) == 2, "time phase reaches night")
	check(str(ui.state["hour_text"]) == "02:00", "clock shows 02:00")
	check(ui._lbl_clock_status.text == "秘宝夜", "night status reads 秘宝夜")
	var closed := false
	for building: Dictionary in ui.buildings:
		if not bool(building.get("open_night", true)):
			closed = true
			break
	check(closed, "some facilities close at night")

	# Facility drawer + signal
	var opened := [""]
	ui.facility_opened.connect(func(fid: String) -> void: opened[0] = fid)
	ui.open_facility("shop")
	check(ui.active_modal != "", "facility drawer opens (%s)" % ui.active_modal)
	check(opened[0] == "shop", "facility_opened reports the id (%s)" % opened[0])
	ui.close_drawer()
	check(ui.active_modal == "", "drawer closes again")
	ui.open_facility("home")
	check(ui.active_modal == "home", "manor drawer opens on its new MD door")
	ui.close_drawer()

	# 原版进门方式：站在门前按上方向键。
	ui.player_pos = Vector2((27 + 0.5) * ui.tile_size, (20 + 0.5) * ui.tile_size)
	check(ui._door_ahead(Vector2(0, -1)).get("id", "") == "inn", "a door sits above the inn doorstep")
	check(ui.try_enter_ahead(Vector2(0, -1)), "pressing up at the doorstep enters")
	check(ui.active_modal == "inn", "walking up opens the inn (%s)" % ui.active_modal)
	ui.close_drawer()
	check(not ui.try_enter_ahead(Vector2(0, 1)), "walking down at the doorstep does not enter")

	# Quick navigation directory
	ui.open_quick_directory()
	check(ui.active_modal == "_quicknav", "quick navigation opens")
	ui.close_drawer()

	# Live state from the game
	ui.bind_live_state({
		"gold": 7777,
		"crew": 33,
		"food": 41,
		"port": {"id": "seville", "name": "塞维利亚", "commerce": 500, "industry": 400, "market_index": 96},
	})
	check(ui._lbl_gold.text == "7,777G", "gold label follows live state (%s)" % ui._lbl_gold.text)
	check(ui._lbl_crew.text == "33", "crew label follows live state")
	check(ui._lbl_port_name.text == "塞维利亚", "port name follows live state (%s)" % ui._lbl_port_name.text)

	# Departure signal
	var departed := [false]
	ui.depart_requested.connect(func(_state: Dictionary) -> void: departed[0] = true)
	ui.open_sail_confirm()
	check(ui.active_modal != "", "sail confirmation opens")
	ui.close_drawer()

	print("----")
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)
