extends RefCounted
class_name ActorSpriteBank

const DIRECTIONS := ["down", "up", "left", "right"]
const PortPeople := preload("res://port_people.gd")
const CATALOG_PATH := "res://data/actor_sprites.json"
const DEFAULT_FPS := 14.981

static var _animations: Dictionary = {}
static var _loaded := false


## A negative frame index selects the standing pose.
static func get_frame(sprite_id: String, dir: String, frame_idx: int) -> Texture2D:
	var animation := get_animation(sprite_id)
	if animation.is_empty():
		animation = get_animation("townsfolk")
	var directions: Dictionary = animation.get("directions", {})
	var poses: Dictionary = directions.get(dir, directions.get("down", {}))
	if poses.is_empty() and not directions.is_empty():
		poses = directions.values()[0]
	if poses.is_empty():
		return null
	var walk: Array = poses["walk"]
	return poses["idle"] if frame_idx < 0 else walk[posmod(frame_idx, walk.size())]


static func get_fps(sprite_id: String) -> float:
	return float(get_animation(sprite_id).get("fps", DEFAULT_FPS))


static func has_actor(sprite_id: String) -> bool:
	return not get_animation(sprite_id).is_empty()


## Also serves the port UI's existing animation snapshot format.
static func get_animation(sprite_id: String) -> Dictionary:
	if not _loaded:
		_load_catalog()
	if sprite_id in ["nanjing_keeper", "kyoto_envoy"] and not _animations.has(sprite_id):
		_animations[sprite_id] = preload("res://rpg_stage/eastern_delegates.gd").animation(sprite_id)
	if not _animations.has(sprite_id) and (sprite_id == "abbot" or sprite_id.begins_with("local:")):
		var sheet := PortPeople.sprite_sheet(sprite_id)
		_animations[sprite_id] = slice_sheet(sheet, {"frame_w": 16, "frame_h": 16, "dirs": DIRECTIONS,
			"idle_col": 0, "walk_cols": [0]})
	return _animations.get(sprite_id, {})


static func load_texture(path: String) -> Texture2D:
	var texture := ResourceLoader.get_cached_ref(path) as Texture2D
	if texture != null:
		return texture
	if ResourceLoader.exists(path, "Texture2D"):
		return ResourceLoader.load(path, "Texture2D") as Texture2D
	if FileAccess.file_exists(path):
		var image := Image.load_from_file(path)
		if image != null and not image.is_empty():
			texture = ImageTexture.create_from_image(image)
			texture.resource_path = path
	return texture


static func _load_catalog() -> void:
	_loaded = true
	if not FileAccess.file_exists(CATALOG_PATH):
		return
	var catalog: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
	if not catalog is Dictionary or not catalog.get("actors") is Dictionary:
		return
	for sprite_id: String in catalog["actors"]:
		var actor: Variant = catalog["actors"][sprite_id]
		if not actor is Dictionary:
			continue
		var legacy := str(actor.get("legacy_prefix", sprite_id))
		var sheet:Texture2D
		if actor.get("drawing","")=="east_cast":
			sheet=preload("res://rpg_stage/east_cast.gd").sheet(sprite_id)
		else:
			sheet=load_texture(str(actor.get("sheet", "res://art/actors/%s_sheet.png" % sprite_id)))
		var animation := slice_sheet(sheet, actor, legacy)
		var poses: Dictionary = animation.get("directions", {})
		for direction: String in DIRECTIONS:
			if poses.has(direction):
				continue
			var frame := load_texture("res://art/actors/%s_%s.png" % [legacy, direction])
			if frame != null:
				poses[direction] = {"idle": frame, "walk": [frame]}
		if not poses.is_empty():
			_animations[sprite_id] = {"fps": _valid_fps(actor.get("fps")), "directions": poses}
			_animations[legacy] = _animations[sprite_id]


## Direction rows and frame columns in the catalog are zero-based.
static func slice_sheet(sheet: Texture2D, metadata: Dictionary, actor_id := "frame") -> Dictionary:
	var frame_size := Vector2i(_index(metadata.get("frame_w")), _index(metadata.get("frame_h")))
	if sheet == null or frame_size.x <= 0 or frame_size.y <= 0:
		return {}
	var columns := floori(float(sheet.get_width()) / frame_size.x)
	var rows := floori(float(sheet.get_height()) / frame_size.y)
	var idle_col := _index(metadata.get("idle_col", 0))
	var walk_cols: Variant = metadata.get("walk_cols", [])
	var dirs: Variant = metadata.get("dirs", {})
	if idle_col < 0 or idle_col >= columns or not walk_cols is Array:
		return {}
	var directions := {}
	for direction: String in DIRECTIONS:
		var row := -1
		if dirs is Array:
			row = dirs.find(direction)
		elif dirs is Dictionary:
			row = _index(dirs.get(direction))
		if row < 0 or row >= rows:
			continue
		var walk: Array[Texture2D] = []
		for value: Variant in walk_cols:
			var col := _index(value)
			if col >= 0 and col < columns:
				walk.append(_atlas_frame(sheet, frame_size, col, row, actor_id))
		if not walk.is_empty():
			directions[direction] = {
				"idle": _atlas_frame(sheet, frame_size, idle_col, row, actor_id),
				"walk": walk,
			}
	if directions.is_empty():
		return {}
	return {"fps": _valid_fps(metadata.get("fps")), "directions": directions}


static func _index(value: Variant) -> int:
	if (value is int or value is float) and is_finite(float(value)) and float(int(value)) == float(value):
		return int(value)
	return -1


static func _valid_fps(value: Variant) -> float:
	if (value is int or value is float) and is_finite(float(value)) and float(value) > 0.0:
		return float(value)
	return DEFAULT_FPS


static func _atlas_frame(sheet: Texture2D, frame_size: Vector2i, col: int, row: int, actor_id: String) -> AtlasTexture:
	var path := ""
	if not sheet.resource_path.is_empty():
		path = "%s::%s_%dx%d_%d_%d" % [sheet.resource_path, actor_id, frame_size.x, frame_size.y, col, row]
		var cached := ResourceLoader.get_cached_ref(path) as AtlasTexture
		if cached != null:
			return cached
	var frame := AtlasTexture.new()
	frame.atlas = sheet
	frame.region = Rect2(Vector2i(col, row) * frame_size, frame_size)
	frame.filter_clip = true
	if not path.is_empty():
		frame.resource_path = path
	return frame
