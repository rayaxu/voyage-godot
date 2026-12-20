extends SceneTree

const PortScene := preload("res://port_ui/scenes/port_ui.tscn")
const TownMap := preload("res://md_town_map.gd")
const Signs := {0: 8, 1: 3, 2: 12, 3: 1, 4: 2, 6: 9, 10: 6}

var _failed := false


func _initialize() -> void:
	_check_towns.call_deferred()


func _check(result: bool, context: String) -> void:
	if not result:
		push_error(context)
		_failed = true


func _check_towns() -> void:
	var distinct_layouts := {}
	for rows:Array in preload("res://harbor_residents.gd").CAST.values():
		for row:Array in rows:
			_check(row[0] not in [2,3,4,5,9,14,20],"story faces must stay out of the crowd")
			_check(ResourceLoader.exists("res://art/portraits_npc/resident_%02d.png"%row[0]),"resident image %d"%row[0])
	for port in range(130, 146):
		var id := "port_%d" % port
		var style := PortUIBridge.town_style(id)
		var doors := {}
		var opens := {}
		var room_source := str(style.get("atlas", ""))
		var geometry: Dictionary = load("res://data/%s_doors.json" % id).data
		var slots := [0, 1, 2, 3, 4, 6]
		if port == 135: slots.append(10)
		_check(geometry.size() == slots.size(), id + " registered facade count")
		for slot: int in slots:
			var fid := str(PortUIBridge.SLOT_FACILITIES[slot])
			var pair: Array = geometry[str(slot)]
			var approach := Vector2i(int(pair[0]), int(pair[1]))
			doors[fid] = {"rom_slot": slot, "door_cell": approach + Vector2i.UP,
				"approach_cell": approach, "action_id": "door_%d" % slot, "label": fid}
			opens[fid] = true
			_check(ResourceLoader.exists("res://art/%s/room_%02d.png" % [room_source, slot]), id + " room " + fid)
		var walkable := FileAccess.get_file_as_string("res://data/%s_streets.json" % id)
		distinct_layouts[walkable] = true
		_check(PortUIBridge.has_md_town(id) and TownMap.new().load_port(id), id + " resources")
		var ui := PortScene.instantiate() as PortUI
		ui.port_id = id
		root.add_child(ui)
		ui.set_process(false)
		var spawn: Vector2i = doors.pier.approach_cell
		ui.bind_live_state({"doors": doors, "facility_open": opens, "spawn_cell": spawn,
			"location": id, "port": {"id": id, "name": id}, "clock_tick": 24})
		_check(ui._md_mode and ui._md_cached_town.has("water_mask"), id + " water and MD rendering")
		for phase: String in ["dawn", "day", "dusk", "night"]:
			_check(ui._md_cached_town.periods.has(phase), id + " missing " + phase)
		_check(ui.player_cell() == spawn, id + " pier spawn")
		_check(ui.buildings.size() == slots.size(), id + " facade count")
		var tile_rows: Array = load("res://data/%s_tiles.json" % id).data
		for building: Dictionary in ui.buildings:
			var footprint := ui._building_footprint(building)
			var found := false
			for y in range(footprint.position.y, footprint.end.y):
				var tiles: PackedByteArray = tile_rows[y].hex_decode()
				for x in range(footprint.position.x, footprint.end.x):
					if tiles[x] == Signs[building.rom_slot]:
						found = not ui._is_tile_walkable(x, y)
						break
				if found:
					break
			_check(found and footprint.has_point(building.door_cell), id + " aligned sign and door " + building.id)
		var reached: Array[String] = []
		ui.street_action_requested.connect(func(action_id: String) -> void: reached.append(action_id))
		for fid: String in doors:
			var action: String = doors[fid].action_id
			ui.player_pos = ui._cell_center(spawn)
			_check(not ui._is_player_street_cell(doors[fid].door_cell), id + " collision " + fid)
			_check(not ui._compute_bfs_path(doors[fid].approach_cell).is_empty(), id + " route " + fid)
			ui.open_facility(fid)
			for _frame in range(440):
				ui._process(0.06)
				if action in reached:
					break
			_check(action in reached and ui.player_cell() == doors[fid].approach_cell, id + " walk and enter " + fid)
		_check(ui._npc_nodes.size() == 3, id + " pedestrian count")
		var faces:={}
		var sheets:={}
		for npc in ui._npc_nodes.size():
			var local:Dictionary=ui.npcs[npc]
			var path:=str(local.get("portrait",""))
			_check(path.begins_with("res://art/portraits_npc/resident_") and ResourceLoader.exists(path),id+" authored portrait")
			_check(ui.SpriteBank.has_actor(local.walker),id+" local walking frames")
			faces[path]=true
			sheets[local.walker]=true
			_check(ui._npc_nodes[npc].visible and ui._is_npc_street_cell(ui._npc_cells[npc]), id + " pedestrian on street")
		_check(faces.size()==3 and sheets.size()==3,id+" three distinct residents")
		if port == 135:
			_check_ningbo_collision(ui)
		ui.bind_live_state({"clock_tick": 42})
		for npc in ui._npc_nodes:
			_check(not npc.visible, id + " pedestrian hours")
		ui.free()
	_check(distinct_layouts.size() == 16, "Independent town layouts")
	if not _failed:
		print("16 ports: 97 room textures, live paths and entries, four lighting periods, 48 walkable daytime pedestrians and night closure")
	quit(int(_failed))


func _check_ningbo_collision(ui: PortUI) -> void:
	var market_sign := ui._world_root.get_global_transform_with_canvas() * ui._cell_center(Vector2i(5, 12))
	ui._tap_walk(market_sign)
	_check(ui.auto_enter_target == "market", "Ningbo wide market sign opens the correct facility")
	ui._cancel_walk_path()
	var start := Vector2i(16, 23)
	var origin := Vector2i(17, 23)
	var target := Vector2i(18, 23)
	ui.player_pos = ui._cell_center(start)
	ui._npc_cells[0] = target
	ui._npc_positions[0] = ui._cell_center(origin).lerp(ui._cell_center(target), 0.5)
	_check(ui._pedestrian_occupies(origin) and ui._pedestrian_occupies(target), "Ningbo moving resident's two tiles")
	ui.gamepad_direction = Vector2.RIGHT
	ui._step_pad(0.15)
	_check(ui.player_cell() == start, "Ningbo pad collision")
	ui.gamepad_direction = Vector2.ZERO
	ui._move_player_by(Vector2.RIGHT * ui.tile_size)
	_check(ui.player_cell() == start, "Ningbo free movement collision")
	ui.player_pos = ui._cell_center(start)
	ui.walk_path.assign([ui._cell_center(origin)])
	ui._follow_walk_path(ui.tile_size)
	_check(ui.player_cell() == start and ui.walk_path.size() == 1, "Ningbo tap route waits for the resident")
	ui._set_walk_destination(Vector2i(19, 23))
	_check(not ui.walk_path.is_empty() and not ui._cell_center(origin) in ui.walk_path
		and not ui._cell_center(target) in ui.walk_path, "Ningbo tap route walks around the resident")
	ui.bind_live_state({"spawn_cell": target})
	_check(ui.player_cell() == target and not ui._pedestrian_occupies(target), "Ningbo spawn clears the resident")
