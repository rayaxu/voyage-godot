extends RefCounted
class_name OpeningChoreography

const ROOMS := preload("res://data/md_rooms.json")
const MDReplay := preload("res://rpg_stage/md_replay.gd")
const MD_PATH := "res://data/md_choreography.json"
const RED_WHALE_PERFORMANCE_FRAME := 4435
const SLOT_ROOMS := ["market", "tavern", "shipyard", "pier", "", "palace",
	"guild", "manor", "bank", "shop", "church", ""]
const ROOM_ALIASES := {
	"yard": "shipyard", "port_office": "pier", "home": "manor", "residence": "manor",
	"item_shop": "shop", "worship": "church",
}
const ROLE_SPRITES := {
	"bartender": "proprietor", "shipwright": "proprietor", "guild_clerk": "merchant",
	"priest": "enrico", "royal_escort": "guard", "second_throne_occupant": "merchant",
}
const PORT_ALIASES := {"port_08": "genoa", "port_29": "london", "port_33": "amsterdam"}
const RESIDENCE_SPRITES := {
	"istanbul": ["salim"], "genoa": ["camillo"], "amsterdam": ["mercator", "staten"],
}

const OPENINGS := {
	"joao": ["joao_tavern", "joao_manor"],
	"otto": ["otto_palace", "otto_shipyard"],
	"catalina": ["catalina_pier", "catalina_shipyard"],
	"ali": ["ali_market", "ali_manor"],
	"pietro": ["pietro_manor"],
	"ernst": ["ernst_manor"],
}
const SCENES := {
	"joao_tavern": {"captain": "joao", "port": "lisbon", "room": "tavern"},
	"joao_manor": {"captain": "joao", "port": "lisbon", "room": "manor"},
	"otto_palace": {"captain": "otto", "port": "london", "room": "palace",
		"beat": "otto.london.audience"},
	"otto_shipyard": {"captain": "otto", "port": "london", "room": "shipyard",
		"guests": [{"actor": "matthew", "sprite": "matthew", "cell": [5, 8], "face": "right"}],
		"face": "left", "beat": "otto.london.matthew"},
	"catalina_pier": {"captain": "catalina", "port": "seville", "room": "pier",
		"guests": [{"actor": "franco", "sprite": "franco", "cell": [7, 7], "face": "left"}],
		"face": "right", "beat": "catalina.seville.port_office"},
	"catalina_shipyard": {"captain": "catalina", "port": "seville", "room": "shipyard",
		"guests": [{"actor": "franco", "sprite": "franco", "cell": [5, 8], "face": "right"}],
		"face": "left", "beat": "catalina.seville.franco"},
	"ali_market": {"captain": "ali", "port": "istanbul", "room": "market",
		"beat": "ali.istanbul.market"},
	"ali_manor": {"captain": "ali", "port": "istanbul", "room": "manor",
		"beat": "ali.istanbul.salim"},
	"pietro_manor": {"captain": "pietro", "port": "genoa", "room": "manor",
		"beat": "pietro.genoa.camillo"},
	"ernst_manor": {"captain": "ernst", "port": "amsterdam", "room": "manor",
		"beat": "ernst.amsterdam.mercator",
		"after": [
			{"op": "walk", "actor": "ernst", "path": [[6, 8], [7, 8]]},
			{"op": "face", "actor": "ernst", "face": "up"},
			{"op": "beat", "id": "ernst.amsterdam.staten"},
		]},
}

static var _recordings: Dictionary[String, MDReplay] = {}
static var _recordings_loaded := false


static func recording(scene_id: String) -> MDReplay:
	if not _recordings_loaded:
		_recordings_loaded = true
		if FileAccess.file_exists(MD_PATH):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MD_PATH))
			if data is Dictionary and data.get("version") == 1.0:
				var fps := float(data.get("source", {}).get("ntsc_hz", 0.0))
				for scene: Dictionary in data.get("scenes", []):
					var replay := MDReplay.new(scene, fps)
					if replay.is_valid():
						_recordings[str(scene.scene_id)] = replay
	return _recordings.get(scene_id)


## Each capture segment retains its own cast and clock. A room can span several
## captures, such as the hall before an audience and the walk out afterwards.
static func recorded_room(scene_ids: Array) -> Dictionary:
	var steps: Array = []
	var room := ""
	for id: String in scene_ids:
		var clip := recording(id)
		if clip == null or clip.source.stage_kind != "room":
			return {}
		room = str(clip.source.room_id)
		for step: Dictionary in clip.steps():
			if id == "joao_red_whale_first_visit" and step.op == "replay" \
					and step.first <= RED_WHALE_PERFORMANCE_FRAME and step.last > RED_WHALE_PERFORMANCE_FRAME:
				var next := step.duplicate()
				next.first = RED_WHALE_PERFORMANCE_FRAME
				step.last = RED_WHALE_PERFORMANCE_FRAME
				steps.append_array([step, {"op": "scene_bgm", "track": "lucia_song"}, next])
			else:
				steps.append(step)
	if steps.is_empty():
		return {}
	steps.append({"op": "beat", "id": MDReplay.END_BEAT})
	return {"id": scene_ids[0], "room_id": room, "steps": steps, "recorded": true}


static func room_definition(room_id: String) -> Dictionary:
	return ROOMS.data["rooms"].get(room_id, {})


## A facility name or ROM slot resolves to a room and a cast for the given port.
## Slots 4 and 11 have no matching clean room in the supplied room catalog.
static func facility_setup(facility: Variant, port_id := "lisbon") -> Dictionary:
	var room_id := str(facility)
	if facility is int and facility >= 0 and facility < SLOT_ROOMS.size():
		room_id = SLOT_ROOMS[facility]
	room_id = ROOM_ALIASES.get(room_id, room_id)
	if room_definition(room_id).is_empty():
		return {}
	return {"room_id": room_id, "npc_spots": room_npcs(room_id, port_id)}


static func room_npcs(room_id: String, port_id := "lisbon") -> Array:
	port_id = PORT_ALIASES.get(port_id, port_id)
	var room := room_definition(room_id)
	var cast: Array = []
	for spot: Dictionary in room.get("npc_spots", []):
		var npc := spot.duplicate(true)
		npc["sprite_id"] = npc.get("sprite_id", ROLE_SPRITES.get(npc["id"], "proprietor"))
		if room_id == "tavern" and port_id != "lisbon":
			if npc["id"] == "carlota":
				npc["id"] = "host"
				npc["sprite_id"] = "merchant"
			elif npc["id"] == "lucia":
				npc["id"] = "server"
				npc["sprite_id"] = "townsfolk"
		if room_id == "manor":
			if npc["id"] == "duke_ferreiro":
				# The center tile in this row is occupied by the throne.
				npc["cell"] = [4, 3]
				npc["sprite_top_left_px"] = [56, 48]
			if port_id != "lisbon":
				if npc.has("phase"):
					continue
				var residents: Array = RESIDENCE_SPRITES.get(port_id, ["proprietor"])
				npc["id"] = residents[0]
				npc["sprite_id"] = residents[0]
		cast.append(npc)
	if room_id == "palace":
		cast.append({"id": "royal_escort_right", "sprite_id": "guard", "cell": [8, 12],
			"face": "left", "sprite_top_left_px": [120, 192]})
	elif room_id == "manor" and port_id == "amsterdam":
		cast.append({"id": "staten", "sprite_id": "staten", "cell": [7, 4],
			"face": "down", "sprite_top_left_px": [104, 64]})
	return cast


static func get_opening(captain_id: String) -> Array[Dictionary]:
	var opening: Array[Dictionary] = []
	for scene_id: String in OPENINGS.get(captain_id, []):
		opening.append(get_scene(scene_id))
	return opening


static func get_scene(scene_id: String) -> Dictionary:
	var spec: Dictionary = SCENES.get(scene_id, {})
	if spec.is_empty():
		return {}
	var captain: String = spec["captain"]
	var port_id: String = spec["port"]
	var room_id: String = spec["room"]
	var room := room_definition(room_id)
	var steps: Array = []
	for npc: Dictionary in room_npcs(room_id, port_id):
		# Rocco's arrival in the red-carpet hall is a separate beat.
		if scene_id == "joao_manor" and npc.has("phase"):
			continue
		steps.append(npc_place_step(npc))
	for guest: Dictionary in spec.get("guests", []):
		var place := guest.duplicate(true)
		place["op"] = "place"
		steps.append(place)
	steps.append_array(room_entry_steps(room, captain, captain, spec.get("face", room["interact_face"])))

	var dialogue := {}
	match scene_id:
		"joao_tavern":
			steps.append_array(_joao_tavern())
			dialogue = {"joao.tavern.carlota": [61, 61], "joao.tavern.lucia": [62, 67]}
		"joao_manor":
			steps.append_array(_joao_manor())
			dialogue = {"joao.manor.duke": [25, 53], "joao.manor.rocco": [54, 57],
				"joao.manor.departure": [58, 59]}
		_:
			steps.append({"op": "beat", "id": spec["beat"]})
			steps.append_array(spec.get("after", []).duplicate(true))
	return {"id": scene_id, "port_id": port_id, "room_id": room_id, "captain_id": captain,
		"steps": steps, "dialogue": dialogue}


static func room_entry_steps(room: Dictionary, actor_id: String, sprite_id: String, face: String) -> Array:
	return [
		{"op": "place", "actor": actor_id, "sprite": sprite_id, "cell": room["door_cell"].duplicate(),
			"face": "up", "player": true},
		{"op": "walk", "actor": actor_id, "path": room["entry_walk_path"].duplicate(true)},
		{"op": "face", "actor": actor_id, "face": face},
	]


static func npc_place_step(npc: Dictionary) -> Dictionary:
	var step := {"op": "place", "actor": npc["id"], "sprite": npc["sprite_id"],
		"cell": npc["cell"], "face": npc.get("face", "down")}
	if npc.has("sprite_top_left_px"):
		step["sprite_top_left_px"] = npc["sprite_top_left_px"]
	return step


static func _joao_tavern() -> Array:
	return [
		{"op": "beat", "id": "joao.tavern.carlota"},
		{"op": "walk", "actor": "joao", "path": [[4, 6], [3, 6]]},
		{"op": "face", "actor": "joao", "face": "up"},
		{"op": "scene_bgm", "track": "lucia_song"},
		{"op": "beat", "id": "joao.tavern.lucia"},
		{"op": "walk", "actor": "joao", "path": [[4, 6], [5, 6], [5, 7], [5, 8],
			[5, 9], [5, 10], [5, 11], [5, 12]]},
	]


static func _joao_manor() -> Array:
	# The replay confirms Rocco at (5, 4). The approach gives him a visible entrance from the side.
	return [
		{"op": "beat", "id": "joao.manor.duke"},
		{"op": "place", "actor": "rocco", "sprite": "rocco", "cell": [8, 4], "face": "left",
			"sprite_top_left_px": [120, 64]},
		{"op": "walk", "actor": "rocco", "path": [[7, 4], [6, 4], [5, 4]]},
		{"op": "face", "actor": "rocco", "face": "up"},
		{"op": "beat", "id": "joao.manor.rocco"},
		{"op": "parallel", "walks": [
			{"actor": "rocco", "path": [[6, 4], [7, 4], [8, 4]]},
			{"actor": "joao", "path": [[5, 9], [5, 10], [5, 11], [5, 12], [5, 13]]},
		]},
		{"op": "remove", "actor": "rocco"},
		{"op": "face", "actor": "joao", "face": "up"},
		{"op": "beat", "id": "joao.manor.departure"},
	]
