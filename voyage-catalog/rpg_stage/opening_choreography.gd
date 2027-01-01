extends RefCounted
class_name OpeningChoreography

const ROOMS := preload("res://data/md_rooms.json")
const MDReplay := preload("res://rpg_stage/md_replay.gd")
const Harbors := preload("res://md_harbors.gd")
const PortPeople := preload("res://port_people.gd")
const Services := preload("res://uw2_core/facilities/services_session.gd")
const MD_PATH := "res://data/md_choreography.json"
const RED_WHALE_PERFORMANCE_FRAME := 4435
const SLOT_ROOMS := ["market", "tavern", "shipyard", "pier", "inn", "palace",
	"guild", "manor", "bank", "shop", "church", "fortune_teller"]
const ROOM_ALIASES := {
	"yard": "shipyard", "port_office": "pier", "home": "manor", "residence": "manor",
	"item_shop": "shop", "worship": "church", "lodging": "inn",
	"fortune": "fortune_teller", "mosque": "mosque",
}
const ROLE_SPRITES := {
	"bartender": "proprietor", "shipwright": "proprietor", "guild_clerk": "merchant",
	"priest": "enrico", "royal_escort": "guard", "second_throne_occupant": "merchant",
	"innkeeper": "proprietor", "fortune_teller": "carlota", "imam": "salim",
}
const LOCAL_ROLES := {
	"trader": "market_master", "bartender": "tavern_keeper", "port_officer": "harbormaster",
	"guild_clerk": "guild_elder", "shopkeeper": "outfitter", "patron": "sailor", "lodger": "sailor",
	"king_henry_viii": "monarch", "royal_escort": "guard", "second_throne_occupant": "palace_attendant",
	"imam": "mosque_keeper",
}
const PORT_ALIASES := {
	"port_08": "genoa", "port_29": "london", "port_33": "amsterdam", "alexandria": "port_18",
}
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
	"joao_manor": {"captain": "joao", "port": "lisbon", "room": "manor_foyer"},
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
static var _harbor_ids := Harbors.town_ids()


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


## Each capture retains its room, cast and clock. Start on the first backdrop
## and let the stage switch rooms when the next recording begins.
static func recorded_room(scene_ids: Array) -> Dictionary:
	var steps: Array = []
	var room := ""
	for id: String in scene_ids:
		var clip := recording(id)
		if clip == null or clip.source.stage_kind != "room":
			return {}
		if room.is_empty():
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
	if room_id == "temple":
		return ROOMS.data["rooms"]["church"]
	return ROOMS.data["rooms"].get(room_id, {})


## A facility name or ROM slot resolves to a room and a cast for the given port.
static func facility_setup(facility: Variant, port_id := "lisbon") -> Dictionary:
	var room_id := str(facility)
	if facility is int and facility >= 0 and facility < SLOT_ROOMS.size():
		room_id = SLOT_ROOMS[facility]
	room_id = ROOM_ALIASES.get(room_id, room_id)
	if room_id == "church":
		var harbor_id := _harbor_number(port_id)
		if PortPeople.has_temple(harbor_id):
			room_id = "temple"
		elif harbor_id in Services.MOSQUE_PORTS:
			room_id = "mosque"
	if room_definition(room_id).is_empty():
		return {}
	return {"room_id": room_id, "npc_spots": room_npcs(room_id, port_id)}


static func _harbor_number(port_id: String) -> int:
	port_id = PORT_ALIASES.get(port_id, port_id)
	var harbor_id: int = _harbor_ids.get(port_id, -1)
	var number := port_id.trim_prefix("port_")
	if harbor_id < 0 and number != port_id and number.is_valid_int():
		harbor_id = number.to_int()
	return harbor_id


static func room_npcs(room_id: String, port_id := "lisbon") -> Array:
	port_id = PORT_ALIASES.get(port_id, port_id)
	var room := room_definition(room_id)
	var cast: Array = []
	for spot: Dictionary in room.get("npc_spots", []):
		if room_id == "palace" and port_id in ["port_136", "sakai", "port_98"]:
			if spot.id == "second_throne_occupant": continue
			if spot.id == "king_henry_viii":
				var delegate := "nanjing_keeper" if port_id == "port_136" else "kyoto_envoy"
				# Keep both seats vacant. Stand by the dais, clear of the entry path.
				cast.append({"id":delegate,"sprite_id":delegate,"cell":[8,5],
					"face":"down","sprite_top_left_px":[120,80]})
				continue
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
		if room_id == "temple":
			npc["id"] = "abbot"
			npc["sprite_id"] = "abbot"
		else:
			var role: String = LOCAL_ROLES.get(npc.id, npc.id)
			if room_id == "manor":
				role = "house_steward"
			elif room_id == "tavern" and npc.id == "host":
				role = "tavern_keeper"
			elif room_id == "tavern" and npc.id == "bartender" and PortPeople.ROOM_CAST.has(PortPeople.family(port_id)):
				role = "cellarman"
			var local := PortPeople.sprite_id(port_id, role)
			if not local.is_empty():
				npc["sprite_id"] = local
		cast.append(npc)
	if room_id == "palace":
		var guard := PortPeople.sprite_id(port_id, "guard")
		cast.append({"id": "royal_escort_right", "sprite_id": guard if not guard.is_empty() else "guard", "cell": [8, 12],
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
			dialogue = {"joao.manor.marco": [22, 24], "joao.manor.duke": [25, 53], "joao.manor.rocco": [54, 57],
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
	var hall := room_definition("manor")
	var leon := npc_place_step(hall["npc_spots"][0])
	leon["anchored"] = true
	return [
		{"op": "beat", "id": "joao.manor.marco"},
		{"op": "parallel", "walks": [
			{"actor": "marco", "path": [[5, 2], [5, 3]]},
			{"actor": "joao", "path": [[6, 2], [6, 1], [6, 0]]},
		]},
		{"op": "room", "room_id": "manor"},
		leon,
		{"op": "enter_door", "actor": "joao", "sprite": "joao"},
		{"op": "beat", "id": "joao.manor.duke"},
		{"op": "walk", "actor": "joao", "path": [[4, 8]]},
		{"op": "enter_door", "actor": "rocco", "sprite": "rocco",
			"path": [[5, 12], [5, 11], [5, 10], [5, 9], [5, 8], [5, 7], [5, 6], [5, 5], [5, 4]]},
		{"op": "face", "actor": "rocco", "face": "up"},
		{"op": "beat", "id": "joao.manor.rocco"},
		{"op": "exit_door", "actor": "rocco"},
		{"op": "remove", "actor": "rocco"},
		{"op": "walk", "actor": "joao", "path": [[5, 8], [5, 9], [5, 10], [5, 11], [5, 12], [5, 13]]},
		{"op": "face", "actor": "joao", "face": "up"},
		{"op": "beat", "id": "joao.manor.departure"},
	]
