class_name UW2SceneDirective
extends RefCounted

const MICROSECONDS_PER_SECOND := 1_000_000


class DialogueBeat extends RefCounted:
	var beat_id: String
	var rom_id: String
	var rom_address: String
	var script_address: String
	var speaker: String
	var nameplate: String
	var portrait_key: String
	var text: String
	var choices: Array[Dictionary] = []
	var motion_gate: Dictionary
	var on_complete_effects: Array[Dictionary] = []
	var source: String
	var text_stage: Dictionary

	func _init(data: Dictionary) -> void:
		beat_id = data.beat_id
		rom_id = data.get("rom_id", "")
		rom_address = data.get("rom_address", "")
		script_address = data.get("script_address", "")
		speaker = data.get("speaker", "")
		nameplate = data.get("nameplate", "")
		portrait_key = data.get("portrait_key", "")
		text = data.get("text", "")
		choices.assign(data.get("choices", []).duplicate(true))
		motion_gate = data.get("motion_gate", {}).duplicate(true)
		on_complete_effects.assign(data.get("on_complete_effects", []).duplicate(true))
		source = data.get("source", "")
		text_stage = data.get("text_stage", {}).duplicate(true)

	func to_dict() -> Dictionary:
		return {"beat_id": beat_id, "rom_id": rom_id, "rom_address": rom_address, "script_address": script_address, "speaker": speaker,
			"nameplate": nameplate, "portrait_key": portrait_key, "text": text, "source": source, "text_stage": text_stage.duplicate(true),
			"choices": choices.duplicate(true), "motion_gate": motion_gate.duplicate(true),
			"on_complete_effects": on_complete_effects.duplicate(true)}


## The recording uses six decimal places for time. Store integer microseconds
## so repeated Godot JSON reads keep the saved choreography exactly the same.
static func pack_timings(data: Dictionary) -> void:
	for beat: Dictionary in data.beats:
		_convert_timings(beat.get("motion_gate", {}).get("steps", []), true)


static func _convert_timings(steps: Array, pack: bool) -> void:
	for step: Dictionary in steps:
		_convert_duration(step, pack)
		for pose: Dictionary in step.get("poses", []):
			_convert_duration(pose, pack)


static func _convert_duration(row: Dictionary, pack: bool) -> void:
	if pack and row.has("seconds"):
		row["seconds_us"] = roundi(float(row.seconds) * MICROSECONDS_PER_SECOND)
		row.erase("seconds")
	elif not pack and row.has("seconds_us"):
		row["seconds"] = float(row.seconds_us) / MICROSECONDS_PER_SECOND
		row.erase("seconds_us")


var scene_id: String
var stage_kind: String
var room_id: String
var choreography_scene_id: String
var bgm_key: String
var port_id: int
var slot: int
var stage_slot: int
var visit_id: int
var token: int
var return_mode: String
var cast: Array[Dictionary] = []
var map: Dictionary
var beats: Array[DialogueBeat] = []


func _init(data: Dictionary) -> void:
	scene_id = data.scene_id
	stage_kind = data.stage_kind
	room_id = data.room_id
	choreography_scene_id = data.choreography_scene_id
	bgm_key = data.bgm_key
	port_id = data.port_id
	slot = data.slot
	stage_slot = data.stage_slot
	visit_id = data.visit_id
	token = data.token
	return_mode = data.return_mode
	cast.assign(data.cast.duplicate(true))
	map = data.map.duplicate(true)
	for beat: Dictionary in data.beats:
		var entry := DialogueBeat.new(beat)
		_convert_timings(entry.motion_gate.get("steps", []), false)
		beats.append(entry)


func to_dict() -> Dictionary:
	var records: Array[Dictionary] = []
	for beat: DialogueBeat in beats:
		records.append(beat.to_dict())
	return {"scene_id": scene_id, "stage_kind": stage_kind, "room_id": room_id,
		"choreography_scene_id": choreography_scene_id, "bgm_key": bgm_key, "port_id": port_id,
		"slot": slot, "stage_slot": stage_slot, "visit_id": visit_id, "token": token, "return_mode": return_mode,
		"cast": cast.duplicate(true), "map": map.duplicate(true), "beats": records}
