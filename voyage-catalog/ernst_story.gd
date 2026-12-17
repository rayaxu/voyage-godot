extends RefCounted

enum {
	SEEK_MERCATOR, AT_FIRST_PIER, SURVEYING, WITH_PAULA, ATLAS_REPUTATION,
	ROYAL_ACADEMY, ZIPANG_READY, SEEK_ZIPANG, VISIT_ZIPANG, ASK_PAULA,
	ASK_YELLOW_SEA, TRACE_YELLOW_RIVER, FIND_HOME, COMPLETE,
}

const AMSTERDAM := 33
const CHANG_AN := 97
const PIER := 3
const WORKSHOP := 7
const PAULA_FAME := 1000
const ATLAS_FAME := 5000
const ACADEMY_FAME := 20000
const ZIPANG_FAME := 40000
const FIRST_FAR_PORT := 43
const FIRST_ASIAN_PORT := 82
const FIRST_EAST_ASIAN_PORT := 94
const FIRST_JAPANESE_PORT := 98
const LAST_JAPANESE_PORT := 99
const STARTING_GOLD := 5000
const STARTING_SAILORS := 20
const STARTING_SUPPLIES := 400

const LINES = preload("res://data/ernst_dialogue.json")
## 已核对的场景页 → story_zh 消息编号区间。
const STORY_MAP = preload("res://data/ernst_story_map.json")
const StoryPlayer = preload("res://story_player.gd")
var player_names := ["恩斯特", "洛佩斯"]

var stage := SEEK_MERCATOR
var scene := ""
var page := 0
var scene_port := -1
var scene_slot := -1
var paula_intro_reported := false
var voyage_rng := randi()

# The JP pier scripts choose a conversation before testing fame.
# The original scene names also identify saves made before variant tracking.
const PIER_MESSAGES := {
	"atlas_reputation":[[108,110],[111,114],[115,117]],
	"atlas_publication":[[123,127],[128,133],[134,138]],
	"academy":[[151,153],[154,160],[161,166]]
}
var pier_variant := -1
var pier_progress := true

# $5742A..$57484 seeds the story VM at dispatch, including the local tick.
static func event_seed(date:Vector3i, tick:int, level:int, xp:int) -> int:
	var signed_xp:=xp-65536 if xp>=32768 else xp
	return (((date.x-1501)*(date.y-1)*(level+signed_xp)+date.z-1+tick)<<8)&0xffffffff

func _pier_scene(name:String, port:int, slot:int, enough_fame:bool) -> bool:
	pier_variant=roll(3)
	pier_progress=enough_fame
	return open_scene(name,port,slot)

func page_span() -> Array:
	if pier_variant>=0 and PIER_MESSAGES.has(scene):
		var msg:=int(PIER_MESSAGES[scene][pier_variant][0])+page
		return [msg,msg]
	return StoryPlayer.page_span(STORY_MAP.data["scenes"], scene, page)

static func _length(key:String, variant:int) -> int:
	if variant<0:return LINES.data[key].size()
	var span:Array=PIER_MESSAGES[key][variant]
	return int(span[1])-int(span[0])+1


func enter(port: int, slot: int, adventure_fame := 0, map_client_is_mercator := true, dispatch_seed:=-1) -> bool:
	if port < 0 or port > LAST_JAPANESE_PORT or not scene.is_empty() or slot < 0 or slot > 10:
		return false
	if dispatch_seed>=0 and slot==PIER and stage in [WITH_PAULA,ATLAS_REPUTATION,ROYAL_ACADEMY]:
		voyage_rng=dispatch_seed
	if port == AMSTERDAM and slot == WORKSHOP:
		match stage:
			SEEK_MERCATOR:
				return open_scene("contract", port, slot)
			AT_FIRST_PIER:
				return open_scene("departure_reminder", port, slot)
			COMPLETE:
				return false
			_:
				if not map_client_is_mercator:
					return open_scene("renew", port, slot)
				if not paula_intro_reported and stage >= WITH_PAULA:
					return open_scene("report_with_paula", port, slot)
				return open_scene("report", port, slot)
	match stage:
		SEEK_MERCATOR:
			if port == AMSTERDAM and slot not in [5, 8, 10]:
				return open_scene("workshop_hint", port, slot)
		AT_FIRST_PIER:
			if port == AMSTERDAM and slot == PIER:
				return open_scene("first_pier", port, slot)
		SURVEYING:
			if port == AMSTERDAM and slot == PIER and adventure_fame >= PAULA_FAME:
				return open_scene("paula", port, slot)
		WITH_PAULA:
			if slot == PIER and port >= FIRST_FAR_PORT:
				return _pier_scene("atlas_reputation", port, slot, adventure_fame >= ATLAS_FAME)
		ATLAS_REPUTATION:
			if slot == PIER and port >= FIRST_FAR_PORT and roll(2) == 0:
				return _pier_scene("atlas_publication", port, slot, adventure_fame >= ACADEMY_FAME)
		ROYAL_ACADEMY:
			if slot == PIER and port >= FIRST_FAR_PORT and roll(2) == 0:
				return _pier_scene("academy", port, slot, adventure_fame >= ZIPANG_FAME)
		ZIPANG_READY:
			if slot == PIER and port < FIRST_EAST_ASIAN_PORT:
				return open_scene("zipang_dream", port, slot)
		SEEK_ZIPANG:
			if slot == PIER and port >= FIRST_ASIAN_PORT and port <= CHANG_AN:
				var hint := "zipang_northeast" if port >= FIRST_EAST_ASIAN_PORT else "zipang_unknown"
				return open_scene(hint, port, slot)
		VISIT_ZIPANG, ASK_PAULA:
			# JP phase 4/2 repeats the pier inquiry even after the first arrival.
			if slot == PIER and port >= FIRST_EAST_ASIAN_PORT:
				return open_scene("zipang_arrival" if port >= FIRST_JAPANESE_PORT else "zipang_repeat", port, slot)
			if stage == ASK_PAULA and port >= FIRST_JAPANESE_PORT and slot not in [PIER, WORKSHOP]:
				return open_scene("paula_memory", port, slot)
		ASK_YELLOW_SEA:
			if port >= FIRST_EAST_ASIAN_PORT and slot != WORKSHOP:
				var rumor := "yellow_sea_rumor" if roll(3) == 0 else "yellow_sea_miss"
				return open_scene(rumor, port, slot)
		TRACE_YELLOW_RIVER:
			if port >= FIRST_EAST_ASIAN_PORT and slot == PIER:
				return open_scene("yellow_river", port, slot)
		FIND_HOME:
			if port == CHANG_AN and slot == WORKSHOP:
				return open_scene("chang_an", port, slot)
	return false


func advance(action: String) -> String:
	if action != "ernst_next" or scene.is_empty():
		return ""
	page += 1
	if page < _length(scene,pier_variant):
		return ""
	var completed := scene
	var finished_port := scene_port
	var finished_slot := scene_slot
	scene = ""
	page = 0
	scene_port = -1
	scene_slot = -1
	var can_progress:=pier_progress
	pier_progress=true
	pier_variant=-1
	if not can_progress:return ""
	match completed:
		"contract":
			stage = AT_FIRST_PIER
			return "ernst_contract"
		"departure_reminder", "workshop_hint":
			return "exterior"
		"first_pier":
			stage = SURVEYING
		"report":
			return "ernst_report"
		"report_with_paula":
			paula_intro_reported = true
			return "ernst_report"
		"renew":
			return "ernst_renew_contract"
		"paula":
			stage = WITH_PAULA
			return "ernst_paula"
		"atlas_reputation":
			stage = ATLAS_REPUTATION
		"atlas_publication":
			stage = ROYAL_ACADEMY
		"academy":
			stage = ZIPANG_READY
		"zipang_dream":
			stage = SEEK_ZIPANG
			return "exterior"
		"zipang_northeast":
			stage = VISIT_ZIPANG
			return "ernst_japan_unlocked"
		"zipang_arrival":
			stage = ASK_PAULA
			return "exterior"
		"paula_memory":
			stage = ASK_YELLOW_SEA
		"yellow_sea_rumor":
			stage = TRACE_YELLOW_RIVER
			if finished_slot == PIER:
				open_scene("yellow_river", finished_port, finished_slot)
		"yellow_river":
			stage = FIND_HOME
			return "ernst_chang_an_unlocked"
		"chang_an":
			open_scene("epilogue", CHANG_AN, WORKSHOP)
		"epilogue":
			stage = COMPLETE
			return "ernst_complete"
	return ""


func is_complete() -> bool:
	return stage == COMPLETE


func text() -> String:
	if scene.is_empty():
		return ""
	var span := page_span()
	var mapped := StoryPlayer.span_narrative("ernst", span, player_names[0], player_names[1])
	if not mapped.is_empty():
		return mapped
	return StoryPlayer.legacy_narrative("ernst", LINES.data[scene][page], player_names[0], player_names[1])


## 当前页对应的消息编号（没接入就返回空串）。
func script_message_id() -> String:
	var span := page_span()
	return "" if span.is_empty() else "%04d" % int(span[0])


func actions() -> Array[Dictionary]:
	if scene.is_empty():
		return []
	return [{"id": "ernst_next", "label": "继续"}]


func save_state() -> Dictionary:
	return {"stage": stage, "scene": scene, "page": page, "port": scene_port,
		"slot": scene_slot, "paula_intro_reported": paula_intro_reported, "voyage_rng": voyage_rng,
		"contract_split":true,"pier_intro":true,"pier_variant":pier_variant,"pier_progress":pier_progress}


func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var next_stage: Variant = data.get("stage")
	var next_scene: Variant = data.get("scene")
	var next_page: Variant = data.get("page")
	var next_port: Variant = data.get("port")
	var next_slot: Variant = data.get("slot")
	var next_paula: Variant = data.get("paula_intro_reported", false)
	var next_rng: Variant = data.get("voyage_rng", 0)
	if not valid_integer(next_stage, SEEK_MERCATOR, COMPLETE) or not next_scene is String:
		return false
	if not next_paula is bool or (next_paula and next_stage < WITH_PAULA):
		return false
	if not valid_integer(next_rng, 0, 0xFFFFFFFF):
		return false
	var variant:Variant=data.get("pier_variant",-1)
	var progress:Variant=data.get("pier_progress",true)
	if not valid_integer(variant,-1,2) or not progress is bool:return false
	if (variant>=0 and not PIER_MESSAGES.has(next_scene)) or (variant<0 and not progress):return false
	if next_scene=="contract" and not data.has("contract_split"):
		if not valid_integer(next_page,0,_length(next_scene,-1)-2):return false
		if next_page>14:next_page=int(next_page)+1
	if next_scene == "zipang_arrival" and not data.has("pier_intro"):
		if not valid_integer(next_page, 0, 3): return false
		next_page = int(next_page) + 1
	if next_scene.is_empty():
		if next_page != 0 or next_port != -1 or next_slot != -1:
			return false
	elif not LINES.data.has(next_scene) or not valid_integer(next_page, 0, _length(next_scene,int(variant)) - 1):
		return false
	elif not valid_integer(next_port, 0, LAST_JAPANESE_PORT) or not valid_integer(next_slot, 0, 10):
		return false
	elif not valid_scene(next_scene, int(next_stage), int(next_port), int(next_slot)):
		return false
	stage = int(next_stage)
	scene = next_scene
	page = int(next_page)
	scene_port = int(next_port)
	scene_slot = int(next_slot)
	paula_intro_reported = next_paula
	voyage_rng = int(next_rng)
	pier_variant=int(variant)
	pier_progress=progress
	return true


func open_scene(name: String, port: int, slot: int) -> bool:
	scene = name
	page = 0
	scene_port = port
	scene_slot = slot
	return true


func valid_scene(name: String, current_stage: int, port: int, slot: int) -> bool:
	match name:
		"contract":
			return current_stage == SEEK_MERCATOR and port == AMSTERDAM and slot == WORKSHOP
		"workshop_hint":
			return current_stage == SEEK_MERCATOR and port == AMSTERDAM and slot not in [5, 7, 8, 10]
		"first_pier":
			return current_stage == AT_FIRST_PIER and port == AMSTERDAM and slot == PIER
		"departure_reminder":
			return current_stage == AT_FIRST_PIER and port == AMSTERDAM and slot == WORKSHOP
		"report", "renew":
			return current_stage >= SURVEYING and current_stage < COMPLETE and port == AMSTERDAM and slot == WORKSHOP
		"report_with_paula":
			return current_stage >= WITH_PAULA and current_stage < COMPLETE and port == AMSTERDAM and slot == WORKSHOP
		"paula":
			return current_stage == SURVEYING and port == AMSTERDAM and slot == PIER
		"atlas_reputation":
			return current_stage == WITH_PAULA and port >= FIRST_FAR_PORT and slot == PIER
		"atlas_publication":
			return current_stage == ATLAS_REPUTATION and port >= FIRST_FAR_PORT and slot == PIER
		"academy":
			return current_stage == ROYAL_ACADEMY and port >= FIRST_FAR_PORT and slot == PIER
		"zipang_dream":
			return current_stage == ZIPANG_READY and port < FIRST_EAST_ASIAN_PORT and slot == PIER
		"zipang_unknown":
			return current_stage == SEEK_ZIPANG and port >= FIRST_ASIAN_PORT and port < FIRST_EAST_ASIAN_PORT and slot == PIER
		"zipang_northeast":
			return current_stage == SEEK_ZIPANG and port >= FIRST_EAST_ASIAN_PORT and port <= CHANG_AN and slot == PIER
		"zipang_arrival":
			return current_stage in [VISIT_ZIPANG, ASK_PAULA] and port >= FIRST_JAPANESE_PORT and slot == PIER
		"zipang_repeat":
			return current_stage in [VISIT_ZIPANG, ASK_PAULA] and port >= FIRST_EAST_ASIAN_PORT and port < FIRST_JAPANESE_PORT and slot == PIER
		"paula_memory":
			return current_stage == ASK_PAULA and port >= FIRST_JAPANESE_PORT and slot not in [PIER, WORKSHOP]
		"yellow_sea_rumor", "yellow_sea_miss":
			return current_stage == ASK_YELLOW_SEA and port >= FIRST_EAST_ASIAN_PORT and slot != WORKSHOP
		"yellow_river":
			return current_stage == TRACE_YELLOW_RIVER and port >= FIRST_EAST_ASIAN_PORT and slot == PIER
		"chang_an", "epilogue":
			return current_stage == FIND_HOME and port == CHANG_AN and slot == WORKSHOP
	return false


func roll(limit: int) -> int:
	voyage_rng = (voyage_rng * 0x5D588B65 + 1) & 0xFFFFFFFF
	return ((voyage_rng >> 8) & 0x7FFF) % limit


func valid_integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or (value is float and is_finite(value) and value == floor(value))) \
		and value >= minimum and value <= maximum
