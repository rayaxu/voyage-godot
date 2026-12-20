extends SceneTree

const Bridge := preload("res://port_ui_bridge.gd")
const Choreography := preload("res://rpg_stage/opening_choreography.gd")
const Game := preload("res://joao_opening.gd")
const Navigation := preload("res://rpg_stage/room_navigation.gd")
const Stage := preload("res://rpg_stage/rpg_stage.gd")
const View := preload("res://opening.tscn")
const FOYER := "res://art/rooms/manor_foyer.png"
const HALL := "res://art/rooms/manor.png"
const FRAME := 1.0 / Stage.NTSC_VBLANK_HZ
## The JP ROM's 100 tileset selectors at $091924, in port order.
const ROM_TOWN_TILESETS := (
	"0001040104040000010101000001000001010404"
	+ "0404040101040401010101010101010101010101"
	+ "0101020202020202020202020202020202030303"
	+ "0303030303030303030303030404040404040404"
	+ "0406060605060505050505050605070705070808"
)
## Tile IDs from $0933B4's lists that the loader writes as $FE in RAM.
const ROM_ROOF_TILES := [
	[0x50, 0x51, 0x52, 0x53, 0x54, 0x56, 0x57],
	[0x50, 0x51, 0x52, 0x53, 0x54, 0x56, 0x57],
	[0x50, 0x51, 0x52, 0x53, 0x54, 0x55, 0x56, 0x6f, 0x71],
	[0x50, 0x51, 0x52],
	[0x52, 0x6b, 0x71, 0x72, 0x73],
	[0x50, 0x51, 0x52],
	[0x50, 0x51, 0x52, 0x53, 0x54, 0x55, 0x56, 0x57],
	[0x50, 0x51, 0x52, 0x53, 0x54],
	[0x50, 0x51, 0x52],
]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_streets()
	_test_clock()
	await _test_manor()
	print("ASSERTIONS PASSED: %d/%d" % [_checks - _failures, _checks])
	quit(1 if _failures else 0)


func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
	print("PASS  " if condition else "FAIL  ", label)
	return condition


func _rows(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/" + path))


func _cell(pair: Array) -> Vector2i:
	return Vector2i(int(pair[0]), int(pair[1])) if pair.size() == 2 else Vector2i(-1, -1)


func _test_streets() -> void:
	var ports := Array(DirAccess.get_files_at("res://data")).filter(func(file: String) -> bool:
		return file.ends_with("_streets.json"))
	var extra: Array = []
	for id in range(130,146):
		var filename := "port_%d_streets.json"%id
		if filename in ports:
			extra.append(filename)
			ports.erase(filename)
	_check(ports.size() == 100, "100 original street masks are present")
	_check(extra.size()==16,"16 added towns are tracked separately from the ROM")
	for file: String in extra:
		var rows: Array = _rows(file)
		var ground: Array = _rows(file.replace("_streets","_tiles"))
		_check(rows.size()==32 and ground.size()==32 and rows.all(func(s):return s.length()==32 and s.replace("#","").replace(".","").is_empty()) and ground.all(func(s):return s.hex_decode().size()==32),file+" has 32 by 32 terrain and navigation")
	var tilesets := ROM_TOWN_TILESETS.hex_decode()
	var towns: Dictionary = _rows("md_town_foreground_tiles.json")["towns"]
	for file: String in ports:
		var streets: Variant = _rows(file)
		var tiles: Variant = _rows(file.replace("_streets", "_tiles"))
		var port := int(towns.get(file.trim_suffix("_streets.json"), {}).get("rom_port", -1))
		_check(port >= 0 and port < tilesets.size() and _matches_town_tiles(streets, tiles, ROM_ROOF_TILES[tilesets[port]]),
			"%s is 32×32 and matches ROM collision and bounds" % file)

	var lisbon: Variant = _rows("lisbon_streets.json")
	if not (lisbon is Array and lisbon.size() == 32):
		return
	_check(lisbon[7] is String and lisbon[7].length() == 32 and lisbon[7][22] == ".",
		"Lisbon manor roof edge (22, 7) is walkable")
	var corridor := Navigation.new()
	var rows: Array = lisbon.slice(0, 26)
	for y in range(21):
		rows[y] = ""
	corridor.load_rows(rows)
	for cell in [Vector2i(14, 21), Vector2i(14, 22), Vector2i(15, 24)]:
		_check(corridor.has_floor(cell), "Lisbon %s is walkable" % cell)
	var waypoints: Array[Vector2i] = [Vector2i(11, 22), Vector2i(14, 22), Vector2i(15, 24), Vector2i(19, 25)]
	var length := 0
	for i in range(1, waypoints.size()):
		var parents := corridor.search(waypoints[i - 1], {})
		var leg := corridor.path_to(waypoints[i], parents)
		if leg.is_empty():
			_check(false, "Lisbon corridor reaches %s" % waypoints[i])
			return
		length += leg.size()
	_check(length == 11, "Trading Post to Port Office takes 11 cardinal steps through the corridor")


func _matches_town_tiles(streets: Variant, tiles: Variant, roof_tiles: Array) -> bool:
	if not streets is Array or not tiles is Array or streets.size() != 32 or tiles.size() != 32:
		return false
	for y in 32:
		if not streets[y] is String or streets[y].length() != 32 or not tiles[y] is String:
			return false
		var ids: PackedByteArray = tiles[y].hex_decode()
		if ids.size() != 32:
			return false
		for x in 32:
			var id := ids[x]
			var walkable := y > 0 and (id >= 0x0f and id <= 0x42 or id in [0x87, 0x88] or id in roof_tiles)
			if id > 0x8b or streets[y][x] != ("." if walkable else "#"):
				return false
	return true


func _test_clock() -> void:
	var game := Game.new()
	var periods := ["night", "dawn", "day", "day", "dusk", "night"]
	var phases := [2, 0, 0, 0, 1, 2]
	for tick in 48:
		@warning_ignore("integer_division")
		var slot := tick / 8
		game.seville_tick = tick
		_check(Bridge.time_phase(game) == phases[slot] and Bridge.lighting_period(tick) == periods[slot]
			and Bridge.town_pedestrians_visible(tick) == (tick >= 8 and tick < 40),
			"%s uses the MD %s period and its pedestrian window" % [Bridge.hour_text(game), periods[slot]])


func _test_manor() -> void:
	var texture := load(FOYER) as Texture2D
	var image := texture.get_image() if texture else null
	var room := Choreography.room_definition("manor_foyer")
	if not _check(image != null and not image.is_empty() and not room.is_empty(), "the extracted foyer and room entry load"):
		return
	_check(image.get_size() == Vector2i(room["width_px"], room["height_px"]) and room["texture"] == FOYER
		and room["tile_size"] == 16 and _cell(room["grid_origin_px"]) == Vector2i(-8, 0), "the foyer grid matches the Plane B crop")
	var bounds: Dictionary = room.get("walkable_bounds", {})
	var floor_map := Navigation.new()
	floor_map.load_rows(bounds.get("rows", []))
	var cast: Array = room.get("npc_spots", [])
	_check(cast.size() == 1 and cast[0].id == "marco" and cast[0].sprite_id == "marco"
		and _cell(cast[0].cell) == Vector2i(6, 2) and floor_map.has_floor(Vector2i(6, 2)), "Marco occupies native foyer cell (6, 2)")
	var entry: Array = room.get("entry_walk_path", [])
	_check(_cell(bounds.get("min_cell", [])) == Vector2i(1, 0) and _cell(bounds.get("max_cell", [])) == Vector2i(11, 9)
		and entry.size() == 7 and _cell(entry.front()) == Vector2i(6, 9) and _cell(entry.back()) == Vector2i(6, 3)
		and entry.all(func(cell: Array) -> bool: return floor_map.has_floor(_cell(cell))),
		"the full walk from the entrance to Marco is on the foyer floor")

	root.size = Vector2i(960, 540)
	var view := View.instantiate()
	root.add_child(view)
	await process_frame
	view.music.set_muted(true)
	view.slots.directory = "user://r8-rom-fidelity-qa"
	var game := Game.new()
	game.location = "street"
	game.seville_tick = 17
	view.game = game
	view.page = "play"
	view._render()
	await process_frame
	view._act("go_home")
	var stage := view._live_stage as Stage
	if not _check(game.location == "manor" and stage != null, "Go home mounts the live prologue stage"):
		view.queue_free()
		return
	stage.set_process(false)
	_check(stage._backdrop.texture.resource_path == FOYER and _visible(stage, "marco")
		and stage.actor_cell("marco") == Vector2(6, 2) and not stage.has_actor("leon"),
		"the foyer opens with Marco already visible")
	for beat: String in ["0022", "0023", "0024"]:
		_settle(stage)
		if not _check(stage.current_beat == beat and stage.actor_cell("joao") == Vector2(6, 3)
			and stage._backdrop.texture.resource_path == FOYER and view._interior._story_dialogue.visible,
			"line %s plays face to face with Marco in the foyer" % beat):
			view.queue_free()
			return
		await _continue_story(view)

	var reached_stairs := false
	for frame in 240:
		if stage._backdrop.texture.resource_path == HALL:
			break
		reached_stairs = reached_stairs or stage.actor_cell("joao") == Vector2(6, 0)
		stage._process(FRAME)
	_check(reached_stairs and stage._backdrop.texture.resource_path == HALL and view._live_stage == stage,
		"Joao walks to the inner stairs and the same stage switches to the red-carpet hall")
	_check(_visible(stage, "leon") and stage.actor_cell("leon") == Vector2(5, 3) and not stage.has_actor("marco")
		and not stage.has_actor("rocco") and stage.actor_cell("joao") == Vector2(5, 13) and not _visible(stage, "joao"),
		"Leon is visible on the throne before Joao appears at the hall entrance")
	var on_carpet := true
	for frame in 240:
		var cell := stage.actor_cell("joao")
		on_carpet = on_carpet and cell.is_finite() and cell.x == 5.0 and stage._navigation.has_floor(Vector2i(cell.round()))
		if not stage.is_motion_busy():
			break
		stage._process(FRAME)
	_check(on_carpet and stage.current_beat == "0025" and stage.actor_cell("joao") == Vector2(5, 8)
		and _visible(stage, "leon") and stage.actor_cell("leon") == Vector2(5, 3),
		"Joao stays on the center of the carpet and reaches the first audience line")

	for line in range(25, 54):
		if not _check(stage.current_beat == "%04d" % line and not _visible(stage, "rocco"),
			"audience line %04d precedes Rocco's arrival" % line):
			break
		await _continue_story(view)
		if line == 50:
			_settle(stage)
			_check(stage.current_beat=="0050" and not stage.has_actor("rocco"),"second page of 0050 holds the cast in place")
			await _continue_story(view)
		if line < 53:
			_settle(stage)
	var fades_in := false
	for frame in 180:
		if stage.has_actor("rocco"):
			var rocco := stage._actors["rocco"].sprite
			fades_in = rocco.visible and rocco.modulate.a < 1.0 and stage.actor_cell("rocco").y >= 12.0
			break
		stage._process(FRAME)
	_settle(stage)
	_check(fades_in and stage.current_beat == "0054" and stage.actor_cell("rocco") == Vector2(5, 4),
		"Rocco fades in at the door and walks up the carpet after Leon's briefing")
	view.queue_free()
	await process_frame


func _settle(stage: Stage) -> void:
	for frame in 480:
		if not stage.is_motion_busy():
			return
		stage._process(FRAME)


func _visible(stage: Stage, id: String) -> bool:
	if not stage.has_actor(id):
		return false
	var sprite := stage._actors[id].sprite
	return sprite.is_visible_in_tree() and sprite.texture != null and sprite.modulate.a > 0.0


func _continue_story(view: Control) -> void:
	for node: Node in view._interior.story_actions().get_children():
		if node is Button:
			node.pressed.emit()
			break
	await process_frame
