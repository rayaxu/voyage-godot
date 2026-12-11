extends RefCounted

## A Genesis Plus GX capture. SAT and plane B scroll retain the sub-tile path
## through overlapping walks, turns and doors. The compiled steps mark dialogue.
const TILE := 16.0
const PLAYER_SAT := 53
const END_BEAT := "replay_end"

var source: Dictionary
var fps: float
var _town: bool
var _crop: Vector2
var _camera_runs: Array
var _tracks: Dictionary


func _init(scene: Dictionary, ntsc_hz: float) -> void:
	source = scene
	fps = ntsc_hz
	_town = scene.get("stage_kind") == "town"
	_crop = _pair(scene.get("map", {}).get("grid_offset", [0, 0])) * TILE
	_camera_runs = scene.get("evidence", {}).get("ram_runs", [])
	_tracks = scene.get("evidence", {}).get("sat_runs", {})


func is_valid() -> bool:
	if fps <= 0.0 or source.get("rom_frames", []).size() != 2 or _camera_runs.is_empty():
		return false
	var cast: Array = source.get("cast", [])
	if cast.is_empty() or not _tracks.has(source.get("captain")) or not source.has("steps"):
		return false
	for role: Dictionary in cast:
		if _tracks.get(role.actor, []).is_empty():
			return false
	return true


func steps() -> Array:
	var result: Array = []
	var cursor := int(source.rom_frames[0])
	var beats: Array = source.steps.filter(func(op: Dictionary) -> bool: return op.op == "beat")
	for beat: Dictionary in beats:
		var frame := maxi(cursor, _settled_frame(int(beat.rom_frames[0])))
		result.append(_segment(cursor, frame))
		var id := str(beat.rom_address) if beat.dialogue_id == null else "%04d" % int(beat.dialogue_id)
		result.append({"op": "beat", "id": id})
		# Drop the recorded player's reading time. The next motion keeps its own timing.
		cursor = maxi(frame, int(beat.rom_frames[1]))
	var last := int(source.rom_frames[1]) - 1
	result.append(_segment(mini(cursor, last), last))
	return result


func _settled_frame(frame: int) -> int:
	var settled := frame
	for step: Dictionary in source.steps:
		if int(step.rom_frames[0]) > settled:
			break
		if int(step.rom_frames[1]) <= settled:
			continue
		match step.op:
			"parallel", "walk":
				settled = int(step.rom_frames[1])
			"look_around":
				# A final held pose can contain a text call. All turns must be complete.
				settled = maxi(settled, int(step.poses.back().rom_frames[0]) + 1)
	return mini(settled, int(source.rom_frames[1]) - 1)


func _segment(first: int, last: int) -> Dictionary:
	return {"op": "replay", "clip": self, "first": first, "last": last}


func poses_at(frame: int) -> Dictionary:
	var result := {}
	var scroll := scroll_at(frame) if _town else Vector2.ZERO
	for role: Dictionary in source.cast:
		var row := _at_frame(_tracks[role.actor], frame)
		if row.size() != 5:
			continue
		var slot := int(role.sat_index)
		var pixel := Vector2(float(row[1]), float(row[2])) - _crop + scroll
		# Hero SAT origin sits half a tile above the logical foot position.
		if _town or slot == PLAYER_SAT:
			pixel.y += TILE * 0.5
		var attr := int(row[3])
		var bank := 0x500 + (slot - PLAYER_SAT) * 0x18
		var offset := (attr & 0x7ff) - bank
		var face := "down"
		var animation := -1
		if slot != 52:
			face = "up" if offset < 8 else ("down" if offset >= 16 else ("left" if attr & 0x800 else "right"))
			if offset & 4:
				animation = 1
		result[role.actor] = {"sprite": role.sprite_id, "pixel": pixel, "face": face, "animation": animation}
	return result


func scroll_at(frame: int) -> Vector2:
	var row := _at_frame(_camera_runs, frame)
	return Vector2(-float(row[5]), float(row[6]))


func room_offset(canonical_crop: Array) -> Vector2:
	return _crop - (_pair(canonical_crop) / TILE).floor() * TILE


static func _pair(pair: Array) -> Vector2:
	return Vector2(float(pair[0]), float(pair[1]))


static func _at_frame(runs: Array, frame: int) -> Array:
	var low := 0
	var high := runs.size()
	while low < high:
		var middle := (low + high) >> 1
		if int(runs[middle][0]) <= frame:
			low = middle + 1
		else:
			high = middle
	return runs[maxi(0, low - 1)]
