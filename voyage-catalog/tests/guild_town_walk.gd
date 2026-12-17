extends SceneTree

const PortScene := preload("res://port_ui/scenes/port_ui.tscn")
const TownMap := preload("res://md_town_map.gd")
const Slots := [0, 1, 2, 3, 4, 6]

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
		for slot: int in Slots:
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
		_check(ui.buildings.size() == Slots.size(), id + " facade count")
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
		ui.bind_live_state({"clock_tick": 42})
		for npc in ui._npc_nodes:
			_check(not npc.visible, id + " pedestrian hours")
		ui.free()
	_check(distinct_layouts.size() == 16, "Independent town layouts")
	if not _failed:
		print("16 ports: 96 room textures, live paths and entries, four lighting periods, 48 walkable daytime pedestrians and night closure")
	quit(int(_failed))
