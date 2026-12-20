extends SceneTree

const ActorBank := preload("res://rpg_stage/actor_sprite_bank.gd")
const Choreography := preload("res://rpg_stage/opening_choreography.gd")
const Navigation := preload("res://rpg_stage/room_navigation.gd")
const Stage := preload("res://rpg_stage/rpg_stage.gd")
const CATALOG_PATH := "res://data/md_rooms.json"
const ROM_MAP_COUNT := 118  # JP CRC32 E040F0DA, directory at $1460F2.
const REQUIRED_ROOMS := ["manor_foyer", "manor", "palace", "tavern", "market", "shipyard",
	"pier", "bank", "guild", "shop", "church", "inn", "fortune_teller", "mosque"]
const NEW_ROOMS := {
	"inn": {"port": "lisbon", "port_id": 0, "slot": 4, "map": 1, "address": "0x1431FA",
		"size": Vector2i(240, 208), "cast": {
			"innkeeper": [Vector2i(4, 8), "proprietor"],
			"lodger": [Vector2i(13, 3), "sailor"],
		}},
	"fortune_teller": {"port": "seville", "port_id": 1, "slot": 11, "map": 17, "address": "0x1437E6",
		"size": Vector2i(160, 208), "cast": {"fortune_teller": [Vector2i(5, 7), "carlota"]}},
	"mosque": {"port": "istanbul", "port_id": 2, "slot": 10, "map": 57, "address": "0x144708",
		"size": Vector2i(192, 208), "cast": {"imam": [Vector2i(6, 4), "salim"]}},
}

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var catalog: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
	if _check(catalog is Dictionary and catalog.get("rooms") is Dictionary, "room catalog loads"):
		var rooms: Dictionary = catalog["rooms"]
		_check(rooms.has_all(REQUIRED_ROOMS), "all 14 base rooms are registered")
		var stage := Stage.new()
		root.add_child(stage)
		stage.size = Vector2(480, 500)
		stage.set_process(false)
		for id: String in rooms:
			var room: Variant = rooms.get(id)
			if _check(room is Dictionary, "%s has a room record" % id):
				_test_room(stage, id, room)
		stage.free()
		_test_facility_routing()
	print("ASSERTIONS PASSED: %d/%d" % [_checks - _failures, _checks])
	print("FAILURES: ", _failures)
	quit(1 if _failures else 0)


func _test_room(stage: Stage, id: String, room: Dictionary) -> void:
	var dimensions := [room.get("width_px"), room.get("height_px")]
	var size := _point(dimensions) if _is_point(dimensions) else Vector2i.ZERO
	var image := Rect2i(Vector2i.ZERO, size)
	var valid_png := _check(_valid_png(room.get("texture"), size), "%s has a visible PNG of its declared dimensions" % id)
	var source: Variant = room.get("source")
	_check(_valid_map_source(source), "%s has a ROM map address and capture frame" % id)
	var expected: Dictionary = NEW_ROOMS.get(id, {})
	if not expected.is_empty():
		_check(source is Dictionary and source.get("port") == expected.port and source.get("port_id") == expected.port_id
			and source.get("door_slot") == expected.slot and source.get("stage_slot") == expected.slot
			and source.get("rom_map_index") == expected.map and source.get("rom_map_address") == expected.address
			and size == expected.size, "%s matches its ROM port, slots, map and capture size" % id)

	var tile: Variant = room.get("tile_size")
	var origin: Variant = room.get("grid_origin_px")
	var bounds: Variant = room.get("walkable_bounds")
	if not _check(_is_integer(tile) and tile > 0 and _is_point(origin) and bounds is Dictionary
			and _valid_bounds(bounds, image, _point(origin), int(tile)), "%s has valid walkable bounds" % id):
		return
	var rows: Array = bounds["rows"]
	var navigation := Navigation.new()
	navigation.load_rows(rows)
	var door: Variant = room.get("door_cell")
	var valid_door := _is_point(door) and navigation.has_floor(_point(door))
	_check(valid_door, "%s has a walkable door cell" % id)
	var valid_entry := _check(valid_door and room.get("interact_face") in ActorBank.DIRECTIONS
		and _valid_entry_path(room.get("entry_walk_path"), _point(door), navigation),
		"%s has a cardinal walk from its door and a valid interaction facing" % id)
	if valid_entry and room.has("interaction_walk_path"):
		valid_entry = _check(_valid_entry_path(room["interaction_walk_path"], _point(door), navigation),
			"%s has a walkable D-pad approach from its door" % id)
	var grid := Rect2i(0, 0, rows[0].length(), rows.size())
	var valid_spots := _check(_valid_npc_spots(room.get("npc_spots"), grid, image, _point(origin), int(tile)),
		"%s has valid NPC spots" % id)
	if valid_png and valid_entry and valid_spots:
		_test_live_room(stage, id, room, size, expected)


func _test_live_room(stage: Stage, id: String, room: Dictionary, size: Vector2i, expected: Dictionary) -> void:
	var setup := Choreography.facility_setup(expected.get("slot", id), expected.get("port", room.source.port))
	if not _check(setup.get("room_id") == id, "%s resolves through facility_setup" % id):
		return
	var cast: Array = setup["npc_spots"]
	stage.play_facility_entry(id, "joao", cast, false)
	var texture := stage._backdrop.texture
	_check(texture != null and texture.resource_path == room["texture"] and texture.get_size() == Vector2(size)
		and stage.actor_cell(Stage.PLAYER) == Vector2(_point(room["door_cell"])),
		"%s starts RPGStage entry at its door with the room texture" % id)

	var cast_matches := not cast.is_empty()
	var expected_cast: Dictionary = expected.get("cast", {})
	var expected_matches := cast.size() == expected_cast.size()
	for spot: Dictionary in cast:
		var actor: String = spot["id"]
		var sprite: String = spot["sprite_id"]
		var cell := _point(spot["cell"])
		var pose := ActorBank.get_frame(sprite, spot["face"], -1)
		cast_matches = cast_matches and ActorBank.has_actor(sprite) and stage.has_actor(actor) \
			and stage.actor_cell(actor) == Vector2(cell) and stage.actor_facing(actor) == spot["face"] \
			and stage._actors[actor].sprite.texture == pose
		expected_matches = expected_matches and expected_cast.get(actor) == [cell, sprite] and spot["face"] == "down"
	_check(cast_matches, "%s renders its cast with valid actor sprites" % id)
	if not expected_cast.is_empty():
		_check(expected_matches, "%s has the expected NPC spots and sprite mappings" % id)

	for _frame in 500:
		if not stage.is_motion_busy():
			break
		stage._process(1.0 / Stage.NTSC_VBLANK_HZ)
	var route: Array = room.get("interaction_walk_path", room["entry_walk_path"])
	_check(not stage.is_motion_busy() and stage.actor_cell(Stage.PLAYER) == Vector2(_point(route.back()))
		and stage.actor_facing(Stage.PLAYER) == room["interact_face"],
		"%s walks to its interaction tile" % id)


func _test_facility_routing() -> void:
	for visit: Array in [["lodging", "lisbon", "inn"], ["fortune", "seville", "fortune_teller"],
			["mosque", "istanbul", "mosque"]]:
		_check(Choreography.facility_setup(visit[0], visit[1]).get("room_id") == visit[2],
			"%s resolves to %s" % [visit[0], visit[2]])
	for port: String in ["istanbul", "alexandria", "basra", "massawa", "port_02", "port_04", "port_05",
			"port_18", "port_19", "port_20", "port_21", "port_22", "port_25", "port_72", "port_73",
			"port_74", "port_75", "port_76", "port_77", "port_78", "port_79", "port_80"]:
		_check(Choreography.facility_setup(10, port).get("room_id") == "mosque"
			and Choreography.facility_setup("worship", port).get("room_id") == "mosque",
			"%s routes slot 10 and worship to the mosque" % port)
	for port: String in ["lisbon", "seville", "london"]:
		_check(Choreography.facility_setup(10, port).get("room_id") == "church"
			and Choreography.facility_setup("worship", port).get("room_id") == "church",
			"%s routes slot 10 and worship to the church" % port)


func _valid_png(path: Variant, expected_size: Vector2i) -> bool:
	if not path is String or path.get_extension().to_lower() != "png" or not ResourceLoader.exists(path, "Texture2D"):
		return false
	var texture := load(path) as Texture2D
	var image := texture.get_image() if texture else null
	return image != null and not image.is_empty() \
		and image.get_size() == expected_size and image.get_used_rect().has_area()


func _valid_bounds(bounds: Dictionary, image: Rect2i, origin: Vector2i, tile: int) -> bool:
	var rows: Variant = bounds.get("rows")
	var min_cell: Variant = bounds.get("min_cell")
	var max_cell: Variant = bounds.get("max_cell")
	if not (rows is Array and not rows.is_empty() and rows[0] is String and not rows[0].is_empty()
			and _is_point(min_cell) and _is_point(max_cell)):
		return false
	var columns: int = rows[0].length()
	var lower := Vector2i(columns, rows.size())
	var upper := Vector2i(-1, -1)
	for y in rows.size():
		var row: Variant = rows[y]
		if not (row is String and row.length() == columns and row.replace(".", "").replace("#", "").is_empty()):
			return false
		var left: int = row.find(".")
		if left == -1:
			continue
		var first := Vector2i(left, y)
		var last := Vector2i(row.rfind("."), y)
		if not (image.has_point(_cell_center(first, origin, tile)) and image.has_point(_cell_center(last, origin, tile))):
			return false
		lower = lower.min(first)
		upper = upper.max(last)
	return upper.x >= 0 and lower == _point(min_cell) and upper == _point(max_cell)


func _valid_entry_path(path: Variant, door: Vector2i, navigation: Navigation) -> bool:
	if not path is Array or path.is_empty() or not _is_point(path[0]) or _point(path[0]) != door:
		return false
	var previous := door
	for vertex in path.slice(1):
		if not _is_point(vertex):
			return false
		var cell := _point(vertex)
		if not navigation.has_floor(cell) or cell - previous not in Navigation.DIRECTIONS:
			return false
		previous = cell
	return true


func _valid_npc_spots(spots: Variant, grid: Rect2i, image: Rect2i, origin: Vector2i, tile: int) -> bool:
	if not spots is Array or spots.is_empty():
		return false
	var ids := {}
	for spot in spots:
		if not (spot is Dictionary and spot.get("id") is String and not spot["id"].is_empty()
				and spot.get("face") in ActorBank.DIRECTIONS and _is_point(spot.get("cell"))):
			return false
		var cell := _point(spot["cell"])
		if ids.has(spot["id"]) or not grid.has_point(cell) or not image.has_point(_cell_center(cell, origin, tile)):
			return false
		ids[spot["id"]] = true
	return true


func _valid_map_source(source: Variant) -> bool:
	if not source is Dictionary:
		return false
	var index: Variant = source.get("rom_map_index")
	var address: Variant = source.get("rom_map_address")
	var frame: Variant = source.get("capture_frame")
	return _is_integer(index) and index >= 0 and index < ROM_MAP_COUNT and address is String \
		and address.length() == 8 and address.is_valid_hex_number(true) and _is_integer(frame) and frame >= 0


func _is_integer(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floorf(value))


func _is_point(value: Variant) -> bool:
	return value is Array and value.size() == 2 and _is_integer(value[0]) and _is_integer(value[1])


func _point(value: Array) -> Vector2i:
	return Vector2i(int(value[0]), int(value[1]))


func _cell_center(cell: Vector2i, origin: Vector2i, tile: int) -> Vector2i:
	@warning_ignore("integer_division")
	var half := tile / 2
	return origin + cell * tile + Vector2i(half, half)


func _check(ok: bool, label: String) -> bool:
	_checks += 1
	if not ok:
		_failures += 1
	print("PASS  " if ok else "FAIL  ", label)
	return ok
