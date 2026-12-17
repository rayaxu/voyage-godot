extends RefCounted
class_name PortUIBridge

## Legacy action names consumed by OpeningView and João's original Lisbon pages.
const LISBON_SLOTS := {"inn": 1, "pier": 3, "home": 7, "bank": 8, "market": 0,
	"guild": 6, "yard": 2, "church": 10, "shop": 9, "palace": 5, "lodging": 4}
const SLOT_FACILITIES := ["market", "tavern", "yard", "pier", "inn", "palace",
	"guild", "home", "bank", "shop", "church", "fortune_teller"]
const FACILITY_ALIASES := {"lodging": "inn", "fortune": "fortune_teller",
	"shipyard": "yard", "outfitter": "shop", "manor": "home"}
const LISBON_SQUARE_SPAWN := Vector2i(20, 13)
const SUPPLY_SCALE := 10
const Outfitter := preload("res://outfitter.gd")
const Court := preload("res://court.gd")
const Harbors := preload("res://md_harbors.gd")
const SANTA_LAYOUT := {"atlas":"panama","tiles":preload("res://data/panama_tiles.json"),"streets":preload("res://data/panama_streets.json")}
const LisbonDoors := preload("res://data/lisbon_doors.json")
const GuildTownStyles := preload("res://data/guild_town_styles.json")
const SpriteBank := preload("res://rpg_stage/actor_sprite_bank.gd")
const Choreography := preload("res://rpg_stage/opening_choreography.gd")


static func facade_id(facility_id: String) -> String:
	var number := facility_id.trim_prefix("door_")
	if number != facility_id and number.is_valid_int():
		var slot := number.to_int()
		return SLOT_FACILITIES[slot] if slot >= 0 and slot < SLOT_FACILITIES.size() else ""
	return FACILITY_ALIASES.get(facility_id, facility_id)


## The town facade IDs distinguish the tavern (slot 1) from the inn (slot 4).
## João's legacy Lisbon action names use "inn" for slot 1 and "lodging" for slot 4.
static func facility_action(facility_id: String, foreign := false) -> String:
	var slot := SLOT_FACILITIES.find(facade_id(facility_id))
	if slot < 0:
		return ""
	if foreign:
		return "door_%d" % slot
	return str(LISBON_SLOTS.find_key(slot)) if slot < 11 else ""


static var _quays := {}

static func _quay_data() -> Dictionary:
	if _quays.is_empty():
		_quays = JSON.parse_string(FileAccess.get_file_as_string("res://data/supply_quays.json"))
	return _quays


static func pier_map(port: int) -> int:
	var maps: Array = _quay_data().pier_maps
	return int(maps[port]) if port >= 0 and port < maps.size() else -1


static func supply_quay(game) -> Dictionary:
	if not game.can_name_harbor(): return {}
	var index := int(_quay_data().ports[game.regional_id - 100])
	return _quays.maps[index]


static func settlement_layout(game) -> Dictionary:
	if game.foreign_port()!=Harbors.SANTA_TOWN:return {}
	return {"atlas":SANTA_LAYOUT.atlas,"tiles":preload("res://east_landmarks.gd").settlement_rows(SANTA_LAYOUT.tiles.data),"streets":SANTA_LAYOUT.streets.data}


## Which MD town dataset drives the map for this location.
static func port_id(game) -> String:
	var foreign := str(game.foreign_port())
	return foreign if not foreign.is_empty() else "lisbon"


static func town_style(id: String) -> Dictionary:
	return GuildTownStyles.data.get(id, {})


## Town clock and lighting come from the voyage clock (seville_tick is in
## half-hours: 48 per day), so the port UI never invents its own time of day.
static func hour_of(game) -> int:
	@warning_ignore("integer_division")
	return clampi(int(game.seville_tick) / 2, 0, 23)


static func hour_text(game) -> String:
	var tick := int(game.seville_tick)
	@warning_ignore("integer_division")
	var hour := clampi(tick / 2, 0, 23)
	return "%02d:%02d" % [hour, 30 if tick % 2 == 1 else 0]


## JP MD $0260D2 indexes the palette table at $090EC0 by half-hour tick / 8.
static func lighting_period(tick: int) -> String:
	if tick < 8 or tick >= 40:
		return "night"
	if tick < 16:
		return "dawn"
	if tick < 32:
		return "day"
	return "dusk"


static func time_phase(game) -> int:
	match lighting_period(int(game.seville_tick)):
		"night": return 2
		"dusk": return 1
		_: return 0  # Dawn and day share the legacy phase value.


## JP MD $02AC06 compares $FFA95B with ticks $08 and $28.
## Pedestrian hours follow their own clock window, independent of map lighting.
static func town_pedestrians_visible(clock_tick: int) -> bool:
	return clock_tick >= 8 and clock_tick < 40


static func has_md_town(id: String) -> bool:
	return (ResourceLoader.exists("res://art/towns/%s.png" % id)
		and FileAccess.file_exists("res://data/%s_tiles.json" % id)
		and FileAccess.file_exists("res://data/%s_streets.json" % id))


## Item shop stock, straight from the model: `Outfitter.stock()` already returns a
## fourth, night-only slot between 02:00 and 02:30 (tick 4–5), which is exactly the
## 02:00 treasure window the port UI advertises.
static func shop_items(game) -> Array:
	var port := int(game.current_port_id())
	var tick := int(game.seville_tick)
	var night := Outfitter.is_night(tick)
	var day_stock := Outfitter.stock(port, 16)
	var out: Array = []
	for id: int in Outfitter.stock(port, tick):
		var record: Dictionary = Outfitter.item(id)
		if record.is_empty():
			continue
		out.append({
			"id": "outfit_%d" % id,
			"action": "outfit_buy_%d" % id,
			"name": str(record.name),
			"price": int(record.price),
			"desc": str(record.summary) + str(Outfitter.description(record)),
			"owned": str(record.name) in game.inventory,
			"secret": night and not (id in day_stock),
		})
	return out


## The extracted tables store the square south of the door. Keep that square,
## the actual door tile, and the action understood by the current host page.
static func town_doors(game) -> Dictionary:
	var legacy_lisbon := str(game.foreign_port()).is_empty()
	var steps: Dictionary = {}
	if legacy_lisbon:
		for slot: String in LisbonDoors.data:
			var pair: Array = LisbonDoors.data[slot]
			steps[int(slot)] = Vector2i(int(pair[0]), int(pair[1]))
	else:
		steps = game.facility_steps()
	var out: Dictionary = {}
	for slot in SLOT_FACILITIES.size():
		if not steps.has(slot):
			continue
		var id: String = SLOT_FACILITIES[slot]
		var action := facility_action(id, not legacy_lisbon)
		if str(game.location) == "street" and id == "home":
			action = "go_home"
		var approach: Vector2i = steps[slot]
		out[id] = {"rom_slot": slot, "door_cell": approach + Vector2i.UP,
			"approach_cell": approach, "action_id": action,
			"label": "红鲸亭" if port_id(game) == "lisbon" and slot == 1 else game.facility_name(slot)}
	return out


## Stage the Lisbon summons and leave the captain at the tavern's approach tile.
static func joao_summons_cutscene_steps(use_recording := true) -> Array:
	var recorded := town_cutscene_steps("joao_lisbon_estate_exterior") if use_recording else []
	if not recorded.is_empty():
		return recorded
	return [
		{"op": "move_player", "cell": [21, 12], "face": "down"},
		{"op": "spawn", "actor": "rocco", "sprite": "rocco", "cell": [22, 14], "face": "right"},
		{"op": "camera", "target": [24, 13]},
		{"op": "parallel", "walks": [
			{"actor": "rocco", "path": [[23, 14], [24, 14], [25, 14], [26, 14]], "speed": 96.0},
			{"actor": "player", "path": [[21, 13], [22, 13], [23, 13]], "speed": 72.0},
		]},
		{"op": "look_around", "actor": "rocco", "dirs": ["down", "left", "right", "up"], "hold": 0.35},
		{"op": "face", "actor": "rocco", "face": "left"},
		{"op": "wait", "sec": 0.20},
		{"op": "beat", "id": "summons_call"},
		{"op": "camera", "target": "player"},
		{"op": "parallel", "walks": [
			{"actor": "rocco", "path": [[27, 14], [28, 14]], "speed": 72.0},
			{"actor": "player", "path": [[23, 14], [24, 14], [25, 14], [25, 15], [25, 16],
				[25, 17], [25, 18], [25, 19], [26, 19], [27, 19]], "speed": 96.0},
		]},
		{"op": "face", "actor": "player", "face": "up"},
		{"op": "beat", "id": "arrive_tavern"},
	]


static func town_cutscene_steps(scene_id: String) -> Array:
	var clip := Choreography.recording(scene_id)
	return clip.steps() if clip != null and clip.source.stage_kind == "town" else []


## MD 原版行走图：art/actors/<captain>_{up,down,left,right}.png（16×16，四向）。
static func walk_poses(game) -> Dictionary:
	var id:=str(game.captain_id)
	if id not in ["ming","urano"]:return _directional_poses(id)
	var poses:={}
	for direction in SpriteBank.DIRECTIONS:
		poses[direction]=SpriteBank.get_frame(id,direction,-1)
	return poses


static func _directional_poses(actor_id: String) -> Dictionary:
	var out := {}
	for direction: String in SpriteBank.DIRECTIONS:
		var pose := SpriteBank.load_texture("res://art/actors/%s_%s.png" % [actor_id, direction])
		if pose != null:
			out[direction] = pose
	return out


## Standalone preview clients can still supply their own animation sheets.
static func sheet_animation(sheet: Texture2D, metadata: Dictionary, actor_id := "frame") -> Dictionary:
	return SpriteBank.slice_sheet(sheet, metadata, actor_id)


## 主角立绘（64×80，来自 art/captains/<captain>.png），给港口 UI 左上角用。
static func captain_portrait(game) -> Texture2D:
	var captain := str(game.captain_id)
	for path in ["res://art/captains/%s.png" % captain, "res://art/captains/joao.png"]:
		if ResourceLoader.exists(path):
			return load(path)
	return null


## Directional stand-ins for clients without the atlas animation.
static func npc_poses() -> Dictionary:
	var out := {}
	var town := _directional_poses("npc_town")
	for id in ["npc_sailor", "npc_merchant", "npc_guard"]:
		var poses := town.duplicate() if not town.is_empty() else _directional_poses(id)
		if not poses.is_empty():
			out[id] = poses
	return out


static func port_name(game) -> String:
	return game._snapshot_port_name()


## The prologue's go_home command is its own scripted admission.
static func facility_open_map(game, doors: Dictionary = {}) -> Dictionary:
	var out := {}
	if doors.is_empty():
		doors = town_doors(game)
	for id: String in doors:
		var door: Dictionary = doors[id]
		out[id] = true if door["action_id"] == "go_home" else game.facility_open(int(door["rom_slot"]))
	return out


## 状态栏里「当前在忙什么」的一行。只读模型里确实存在的旗标，不猜剧情；
## 没有可说的就返回空串，状态栏那格自动隐藏。
static func focus_text(game) -> String:
	if game.at_workshop() and int(game.chart.client) == int(game.current_port_id()):
		return "测绘委托 · 待交 %d 张" % int(game.chart.pending)
	if bool(game.collector_contract):
		return "公会委托"
	var found := int(game.discoveries.total())
	if found > 0:
		return "发现 %d 处" % found
	return ""


## 国别纹章：按港口所属国换（Court.COUNTRY_NAMES 的顺序），中立/无主港留空。
## 只有葡萄牙那枚是港口 UI 原带的，其余五枚是按同一规格画的（make_crests.py）。
const CRESTS := ["crest_portugal", "crest_spain", "crest_ottoman",
	"crest_england", "crest_italy", "crest_netherlands", "", "crest_ming", "crest_japan.svg"]


static func port_crest(pstate: Dictionary) -> String:
	var owner := int(pstate.get("owner", -1))
	if not Court._nation_valid(owner):
		return ""
	return CRESTS[owner]


## 玩家与该港所属国的关系：本国 / 同盟 / 中立 / 敌对 / 交战中（关系值越低越紧张）。
## 中立港（无主）没有关系可言，返回空串。
static func port_relation(game, pstate: Dictionary) -> String:
	var owner := int(pstate.get("owner", -1))
	if not Court._nation_valid(owner):
		return ""
	if owner == int(game.fleet_flag()):
		return "本国"
	if game.merchant_board.World.Wars.fighting(game.merchant_board,game.country_id,owner):
		return "交战中"
	var score := int(game.diplomacy.relation(int(game.fleet_flag()), owner))
	if score >= 80:
		return "同盟"
	if score >= 55:
		return "友好"
	if score >= 40:
		return "中立"
	return "敌对"


## Short line under the port name: home capital or "<nation> port".
static func port_status(game, pstate: Dictionary) -> String:
	if str(game.foreign_port()).is_empty():
		return "本国首都"
	var owner_id := int(pstate.get("owner", -1))
	if Court._nation_valid(owner_id):
		return "%s港口" % str(Court.COUNTRY_NAMES[owner_id])
	return "外港"


## Spawn the prologue at the manor and an unpositioned Lisbon free-roam visit on the street.
static func _spawn_cell(game, doors: Dictionary) -> Vector2i:
	if game.location != "regional_pier" and str(game.foreign_port()).is_empty() and doors.has("home"):
		return doors["home"]["approach_cell"] if game.location == "street" else LISBON_SQUARE_SPAWN
	if doors.has("pier"):
		return doors["pier"]["approach_cell"]
	return Vector2i(25, 13)


## Everything the HUD prints, read from the live model. Numbers stay in the units
## the UI already uses: supplies in barrels, hull as current/max.
static func live_state(game, spawn_override := Vector2i(-1, -1)) -> Dictionary:
	var date: Vector3i = game.calendar_date(int(game._bank_elapsed_days))
	var pid := port_id(game)
	var quay := supply_quay(game)
	var shore := not quay.is_empty()
	var santa: bool = game.current_port_id()==Harbors.SANTA_BARBARA
	var supply := shore or santa
	var pstate: Dictionary = {} if supply else game.economy.port_state(int(game.current_port_id()))
	var doors := {} if shore else town_doors(game)
	if shore:
		pid = "quay_%d" % game.regional_id
		var pier := Vector2i(quay.approach[0], quay.approach[1])
		doors.pier = {"rom_slot": 3, "door_cell": pier + Vector2i.UP, "approach_cell": pier,
			"action_id": "enter_supply_office", "label": "出港所"}
		if santa:
			# Keep the entire one-tile wharf open, including old saved positions.
			doors.home={"rom_slot":7,"door_cell":Vector2i(18,1),"approach_cell":Vector2i(18,2),
				"action_id":"enter_harbor_town","label":"聚落小径"}
	elif santa:
		doors.home={"rom_slot":7,"door_cell":Vector2i(10,25),"approach_cell":Vector2i(10,24),
			"action_id":"santa_return_shore","label":"返回补给岸"}
	var door_hours := {"pier":true,"home":true} if shore else facility_open_map(game,doors)
	if santa:door_hours.home=true
	var spawn := spawn_override if spawn_override.x >= 0 and spawn_override.y >= 0 else _spawn_cell(game, doors)
	return {
		"captain_name": str(game.captain_name),
		"title": "提督",
		"year": date.x,
		"month": date.y,
		"day": date.z,
		"voyage_day": maxi(0, int(game._sea_days) - int(game._departure_day)),
		"focus": focus_text(game),
		"facility_open": door_hours,
		"time_phase": time_phase(game),
		"lighting_period": lighting_period(int(game.seville_tick)),
		"clock_tick": int(game.seville_tick),
		"hour_text": hour_text(game),
		"gold": int(game.balance),
		"bank_deposit": int(game.bank_account),
		"food": int(round(float(game.fleet_supply("food")) / SUPPLY_SCALE)),
		"water": int(round(float(game.fleet_supply("water")) / SUPPLY_SCALE)),
		"crew": int(game._fleet_crew_count()),
		"crew_max": int(game.sailor_capacity(0)),
		"hull": int(game._flagship_hull()),
		"hull_max": int(game._flagship_hull_max()),
		"ships": int(game.fleet_prizes.size()) + 1,
		"flagship_name": str(game._flagship_class().get("name", "")),
		"cargo_used": int(game.hold_used()),
		"cargo_max": int(game.hold_capacity()),
		"doors": doors,
		"location": str(game.location),
		"street_conversations": game.street_conversations(),
		"company_news": [] if supply else game.merchant_realm.local_news(game),
		"spawn_cell": spawn,
		"walk_poses": walk_poses(game),
		"walk_animation": SpriteBank.get_animation(str(game.captain_id)),
		"captain_portrait": captain_portrait(game),
		"npc_poses": npc_poses(),
		"npc_animation": SpriteBank.get_animation("townsfolk"),
		"items": [] if supply else shop_items(game),
		"port": {
			"id": pid,
			"name": port_name(game),
			"status": "补给港" if supply else port_status(game, pstate),
			"relation": port_relation(game, pstate),
			"crest": port_crest(pstate),
			"commerce": int(pstate.get("commerce", 0)),
			"industry": int(pstate.get("industry", 0)),
			"market_index": 100 if supply else int(game.market_rates.average_percent(int(game.current_port_id()))),
		},
	}
