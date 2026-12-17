class_name UW2CampaignRunner
extends RefCounted

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Clock := preload("res://uw2_core/world_clock.gd")
const Data := preload("res://uw2_core/story/campaign_catalog.gd")
const Directive := preload("res://uw2_core/story/scene_directive.gd")
const Bus := preload("res://uw2_core/story/event_bus.gd")
const Effects := preload("res://uw2_core/story/campaign_effects.gd")
const Battle := preload("res://uw2_core/combat/hex_battle_engine.gd")
const Duel := preload("res://uw2_core/combat/deck_duel_engine.gd")

const PROGRESS_VERSION := 1
const SLOT_COUNT := 14
const TRIGGERS := {Bus.GAME_STARTED: "start", Bus.PORT_ENTERED: "port", Bus.ROOM_ENTERED: "room",
	Bus.SEA_DAY_ENDED: "sea", Bus.BATTLE_FINISHED: "battle", Bus.DUEL_FINISHED: "duel"}

var _state: State
var _bus: Bus
var _scene: Directive

var last_error := ""
var beat_index: int:
	get: return int(_progress().get("active", {}).get("index", 0))


func _init(state: State = null, events: Bus = null) -> void:
	_bus = events if events != null else Bus.new()
	if state != null:
		bind_world(state)


## A fresh runner can bind a cold-read M1 world at a motion gate, choice, or beat.
func bind_world(state: State) -> bool:
	if _bus.is_dispatching():
		last_error = "reentrant_dispatch"
		return false
	if state == null or state.captain_id not in Catalog.CAPTAINS:
		last_error = "invalid_world"
		return false
	var saved: Variant = state.flags.get("story_flags", {})
	if not _valid_progress(state.captain_id, saved):
		last_error = "invalid_story_state"
		return false
	if not saved.is_empty() and not saved.active.is_empty():
		Directive.pack_timings(saved.active.directive)
	_state = state
	_scene = null
	last_error = ""
	return true


func _progress() -> Dictionary:
	return {} if _state == null else _state.flags.get("story_flags", {})


func story_flags() -> Dictionary:
	return _progress().duplicate(true)


func current_scene() -> Directive:
	var active: Dictionary = _progress().get("active", {})
	if active.is_empty():
		_scene = null
	elif _scene == null or _scene.token != int(active.directive.token):
		_scene = Directive.new(active.directive)
	return _scene


func current_beat() -> Directive.DialogueBeat:
	var scene := current_scene()
	return null if scene == null else scene.beats[beat_index]


func motion_pending() -> bool:
	var active: Dictionary = _progress().get("active", {})
	return not active.is_empty() and not active.motion_done and _has_motion(active.directive.beats[int(active.index)])


func complete_motion(beat_id := "") -> bool:
	var active: Dictionary = _progress().get("active", {})
	if _bus.is_dispatching() or not motion_pending() or (not beat_id.is_empty() and active.directive.beats[int(active.index)].beat_id != beat_id):
		return false
	active.motion_done = true
	return true


func on_game_start() -> Directive:
	return _trigger(Bus.GAME_STARTED, {})


func on_port_enter(port_id: int) -> Directive:
	return _trigger(Bus.PORT_ENTERED, {"port": port_id})


func on_room_enter(port_id: int, slot: int, details: Dictionary = {}) -> Directive:
	return _trigger(Bus.ROOM_ENTERED, details.merged({"port": port_id, "slot": slot}, true))


func on_sea_day_tick() -> Directive:
	return _trigger(Bus.SEA_DAY_ENDED, {})


func on_battle_finished(report: Dictionary) -> Directive:
	return _trigger(Bus.BATTLE_FINISHED, report)


func on_duel_finished(report: Dictionary) -> Directive:
	return _trigger(Bus.DUEL_FINISHED, report)


## A host that already routes committed domain notifications can forward the
## same typed event as a command once the publishing call has returned.
func accept_event(event: Bus.Event) -> Directive:
	return null if event == null else _trigger(event.topic, event.payload, false)


func pending_combat() -> Dictionary:
	return _progress().get("pending", {}).duplicate(true)


func begin_pending_battle(options: Dictionary = {}) -> Battle:
	var pending := pending_combat()
	if pending.get("kind") != "battle" or current_scene() != null:
		return null
	return Battle.start(_state, Data.encounter(pending.id), options.merged({"mission_id": pending.id}, true), _bus)


func begin_pending_duel(seed_val := 0) -> Duel:
	var pending := pending_combat()
	if pending.get("kind") != "duel" or current_scene() != null:
		return null
	return Duel.start(_state, pending.opponent, seed_val, pending.get("rules", {}).merged({"continuation_id": pending.id}, true), _bus)


func settle_battle(battle: Battle) -> Dictionary:
	if _bus.is_dispatching():
		return _error("reentrant_dispatch")
	if battle == null or _state == null:
		return {"ok": false, "code": "no_battle"}
	var report := battle.apply_result(_state)
	if report.ok:
		report.scene = on_battle_finished(report)
	return report


func settle_duel(duel: Duel) -> Dictionary:
	if _bus.is_dispatching():
		return _error("reentrant_dispatch")
	if duel == null or _state == null:
		return {"ok": false, "code": "no_duel"}
	var report := duel.apply_result(_state)
	if report.ok:
		report.scene = on_duel_finished(report)
	return report


func _valid_trigger(topic: StringName, payload: Dictionary) -> bool:
	match topic:
		Bus.GAME_STARTED:
			return true
		Bus.PORT_ENTERED, Bus.ROOM_ENTERED:
			var port: Variant = payload.get("port")
			if not Catalog.integer(port, 0, Catalog.HARBOR_COUNT - 1) or port != _state.port_id:
				return false
			if topic == Bus.ROOM_ENTERED:
				var slot: Variant = payload.get("slot")
				return Catalog.integer(slot, 0, SLOT_COUNT - 1) \
					and (not _state.has_active_visit() or _state.at_facility(int(port), int(slot)))
			return true
		Bus.SEA_DAY_ENDED:
			return _state.port_id == -1
		Bus.BATTLE_FINISHED:
			return payload.get("ok", true) == true and payload.get("battle_id") is String \
				and not payload.battle_id.is_empty() and payload.get("outcome") in ["win", "loss", "draw", "retreat"]
		Bus.DUEL_FINISHED:
			return payload.get("ok", true) == true and payload.get("duel_id") is String \
				and not payload.duel_id.is_empty() and payload.get("outcome") in ["win", "loss", "draw", "fled"]
	return false


func _trigger(topic: StringName, payload: Dictionary, announce := true) -> Directive:
	if _state == null or _bus.is_dispatching() or not Catalog.json_value(payload) \
		or not payload.get("names", {}) is Dictionary or not payload.get("numbers", {}) is Dictionary \
		or not _valid_trigger(topic, payload):
		return null
	last_error = ""
	var progress := _ensure_progress(_state)
	if not progress.active.is_empty():
		return current_scene()
	if topic == Bus.PORT_ENTERED:
		if int(progress.sea_days) > 0 or progress.get("last_port", -1) != _state.port_id:
			progress.passage_days = int(progress.sea_days)
		progress["last_port"] = _state.port_id
		progress.sea_days = 0
		progress.last_sea_day = -1
	elif topic == Bus.SEA_DAY_ENDED and int(progress.last_sea_day) != _state.elapsed_days:
		progress.sea_days = int(progress.sea_days) + 1
		progress.last_sea_day = _state.elapsed_days
	if not progress.ending.is_empty():
		return null
	var trigger: String = TRIGGERS[topic]
	var combat := trigger in ["battle", "duel"]
	var result_id := str(payload.get("battle_id", "")) if trigger == "battle" else str(payload.get("duel_id", ""))
	var mission := str(payload.get("mission_id", "")) if trigger == "battle" else str(payload.get("continuation_id", ""))
	if combat and progress.seen_results.has(result_id):
		return null
	if not progress.pending.is_empty() and (trigger != progress.pending.kind or mission != progress.pending.id):
		return null
	var context := _context(_state, progress, payload)
	context["mission"] = mission
	if trigger == "duel" and not progress.pending.is_empty():
		context.port = progress.pending.get("port", context.port)
		context.slot = progress.pending.get("slot", context.slot)
	var chosen := {}
	for route: Dictionary in Data.rules(_state.captain_id):
		if _matches(route, trigger, progress, context, _state):
			chosen = route
			break
	if chosen.is_empty() and trigger == "room":
		chosen = _common_route(context, payload.get("common", {}))
	if chosen.is_empty():
		if announce:
			_notify(topic, trigger, result_id, context, payload)
		return null
	var gate := _bus.query_gate(Bus.CAMPAIGN_GATE, {"trigger": trigger, "scene_id": chosen.id, "world": context})
	if not gate.allowed:
		last_error = gate.reason
		return null
	if not _activate(_state, progress, chosen, context, gate.modifiers):
		return null
	if combat:
		progress.seen_results[result_id] = true
	if announce:
		_notify(topic, trigger, result_id, context, payload)
	if chosen.get("auto", false):
		var reply := advance_beat()
		if not reply.ok:
			return current_scene()
	return current_scene()


func _notify(topic: StringName, trigger: String, result_id: String, context: Dictionary, payload: Dictionary) -> void:
	var nonce := result_id
	if nonce.is_empty():
		nonce = "%s/%s/%d/%d/%d/%d/%d" % [_state.captain_id, trigger, context.port, context.slot,
			context.visit_id, context.day, context.tick]
	_bus.emit_event(topic, nonce, payload.merged({"port": context.port, "slot": context.slot,
		"visit_id": context.visit_id, "day": context.day, "tick": context.tick}, true))


static func _context(state: State, progress: Dictionary, payload: Dictionary) -> Dictionary:
	var names: Array = Data.DEFAULT_NAMES[state.captain_id]
	var date := Clock.calendar_date(state)
	var context := {"captain": state.captain_id, "nation": state.nation_id, "port": state.port_id,
		"slot": int(payload.get("slot", -1)), "day": state.elapsed_days, "tick": state.tick,
		"clock": state.elapsed_days * State.TICKS_PER_DAY + state.tick, "month": date.x * 12 + date.y,
		"month_day": date.z, "position": state.position.duplicate(), "visit_id": 0,
		"sea_days": progress.sea_days, "passage_days": progress.passage_days, "outcome": str(payload.get("outcome", "")),
		"given": str(state.flags.get("player_name", names[0])), "family": str(state.flags.get("player_surname", names[1])),
		"names": payload.get("names", {}), "numbers": payload.get("numbers", {}), "officer_portraits": {},
	}
	if state.has_active_visit() and state.facility_visit.slot == context.slot:
		context.visit_id = state.facility_visit.visit_id
	for person: Dictionary in state.officers.values():
		context.officer_portraits[person.name] = person.get("portrait_id", person.id)
	return context


static func _matches(route: Dictionary, trigger: String, progress: Dictionary, context: Dictionary, state: State) -> bool:
	if trigger not in route.on:
		return false
	if progress.completed.has(route.id):
		var prior: Dictionary = progress.completed[route.id]
		if not route.get("repeat", false) or (trigger == "room" and context.visit_id > 0 and prior.visit_id == context.visit_id):
			return false
	for id: String in route.get("after", []):
		if not progress.completed.has(id):
			return false
	for id: String in route.get("before", []):
		if progress.completed.has(id):
			return false
	if route.has("any_after") and not route.any_after.any(func(id: String) -> bool: return progress.completed.has(id)):
		return false
	return Effects.matches(route.get("when", []), state, progress, context)


static func _common_route(context: Dictionary, request: Variant) -> Dictionary:
	if not request is Dictionary or request.is_empty():
		return {}
	var group := str(request.get("group", ""))
	if not ((group == "court" and context.slot == 5) or (group == "guild" and context.slot == 6)):
		return {}
	var chapter := str(request.get("chapter", ""))
	var phase := str(request.get("phase", ""))
	var args: Variant = request.get("args", {})
	if not args is Dictionary:
		return {}
	var plan := Data.common_spans(group, chapter, phase, args)
	if plan.is_empty():
		return {}
	context.names = plan.names
	context.numbers = plan.numbers
	return {"id": "%s/%s/%s" % [group, chapter, phase], "text_group": "guild", "spans": plan.spans, "fallback": false}


func _activate(state: State, progress: Dictionary, route: Dictionary, context: Dictionary, modifiers: Dictionary = {}) -> bool:
	if int(progress.sequence) >= State.MAX_SEQUENCE:
		last_error = "story_limit"
		return false
	var token := int(progress.sequence) + 1
	var scene_context := context.duplicate(true)
	Effects.render_arguments(scene_context, route, state, progress)
	if Catalog.integer(route.get("scene_port"), -1, Catalog.HARBOR_COUNT - 1):
		scene_context.port = int(route.scene_port)
	if Catalog.integer(route.get("scene_slot"), -1, SLOT_COUNT - 1):
		scene_context.slot = int(route.scene_slot)
	var directive := Data.compile(state.captain_id, route, scene_context, token)
	Directive.pack_timings(directive)
	if modifiers.get("bgm_key") is String:
		directive.bgm_key = modifiers.bgm_key
	progress.sequence = token
	progress.active = {"route": route.id, "index": 0, "motion_done": false, "directive": directive,
		"context": Catalog.plain(scene_context)}
	return true


## Most acknowledgements only advance the cursor. Effects and a scene transition
## commit together at the affected beat, using a detached M1 snapshot.
func advance_beat(choice_id := "", expected_beat_id := "") -> Dictionary:
	if _bus.is_dispatching():
		return _error("reentrant_dispatch")
	var progress := _progress()
	var active: Dictionary = progress.get("active", {})
	if active.is_empty():
		return _error("no_scene")
	var beats: Array = active.directive.beats
	var index: int = active.index
	var beat: Dictionary = beats[index]
	if not expected_beat_id.is_empty() and beat.beat_id != expected_beat_id:
		return _error("stale_beat")
	if motion_pending():
		return _error("motion_pending")
	var choices: Array = beat.get("choices", [])
	var chosen := {}
	for option: Dictionary in choices:
		if option.id == choice_id:
			chosen = option
			break
	if (not choices.is_empty() and chosen.is_empty()) or (choices.is_empty() and not choice_id.is_empty()):
		return _error("choice_required" if choice_id.is_empty() else "invalid_choice")
	if not Effects.matches(chosen.get("when", []), _state, progress, active.context):
		return _error("choice_unavailable")
	var commands: Array = beat.get("on_complete_effects", []) + chosen.get("effects", [])
	if index + 1 < beats.size() and commands.is_empty():
		active.index = index + 1
		active.motion_done = false
		return _advanced(false)
	return _commit_beat(active, commands, chosen, index + 1 == beats.size())


func _commit_beat(active: Dictionary, commands: Array, chosen: Dictionary, finished: bool) -> Dictionary:
	var before := _state.to_dict()
	var draft := State.new()
	if not draft.from_dict(before):
		return _error("invalid_world")
	var progress: Dictionary = draft.flags.story_flags
	var route_id: String = active.route
	var route := Data.rule(draft.captain_id, route_id)
	if not Effects.apply(commands, draft, progress, active.context):
		return _error("effect_unavailable")
	if finished:
		if not route.is_empty():
			progress.completed[route_id] = {"day": draft.elapsed_days, "visit_id": active.directive.visit_id, "choice": chosen.get("id", "")}
		progress.active = {}
		var successor: String = chosen.get("next", route.get("next", ""))
		if not successor.is_empty():
			var next := Data.rule(draft.captain_id, successor)
			if next.is_empty() or not _activate(draft, progress, next, active.context):
				return _error("invalid_successor")
	else:
		progress.active.index = int(active.index) + 1
		progress.active.motion_done = false
	var after := draft.to_dict()
	if not draft.from_dict(after):
		return _error("invalid_story_result")
	# Keep live references to other domains and to the open facility visit.
	for field: String in State.SNAPSHOT_FIELDS:
		if before[field] != after[field]:
			_state.set(field, draft.get(field))
	if before.facility_visit != after.facility_visit:
		_state.facility_visit = draft.facility_visit
	if finished:
		_scene = null
		_bus.emit_event(Bus.SCENE_COMMITTED, "%s/%s/%d" % [draft.captain_id, route_id, active.directive.token],
			{"scene_id": active.directive.scene_id, "visit_id": active.directive.visit_id, "choice": chosen.get("id", ""),
			"pending": pending_combat(), "ending": check_ending(_state)})
	return _advanced(finished)


func _advanced(finished: bool) -> Dictionary:
	return {"ok": true, "code": "scene_finished" if finished else "advanced", "scene": current_scene(),
		"beat_index": beat_index, "pending": pending_combat()}


static func check_ending(state: State) -> Dictionary:
	if state == null:
		return {}
	var progress: Dictionary = state.flags.get("story_flags", {})
	var ending: Dictionary = progress.get("ending", {})
	if not ending.is_empty():
		return ending.duplicate(true)
	if state.flags.has("combat_defeat") and progress.get("active", {}).is_empty():
		return {"kind": "defeat", "captain": state.captain_id, "code": 26, "reason": state.flags.combat_defeat}
	if state.rank == 9 and progress.get("active", {}).is_empty():
		return {"kind": "rank", "captain": state.captain_id, "code": 15, "nation_id": state.nation_id, "bgm_key": "ending"}
	return {}


static func source_counts() -> Dictionary:
	return Data.source_counts()


static func _ensure_progress(state: State) -> Dictionary:
	var progress: Dictionary = state.flags.get("story_flags", {})
	if progress.is_empty():
		progress = {"version": PROGRESS_VERSION, "captain": state.captain_id,
			"sequence": 0, "completed": {}, "values": {}, "pending": {}, "active": {}, "ending": {},
			"seen_results": {}, "sea_days": 0, "passage_days": 0, "last_sea_day": -1}
		state.flags["story_flags"] = progress
	return progress


static func _valid_progress(captain: String, raw: Variant) -> bool:
	if not raw is Dictionary or not Catalog.json_value(raw):
		return false
	if raw.is_empty():
		return true
	if raw.get("version") != PROGRESS_VERSION or raw.get("captain") != captain:
		return false
	for key in ["completed", "values", "pending", "active", "ending", "seen_results"]:
		if not raw.get(key) is Dictionary:
			return false
	for key in ["sequence", "sea_days", "passage_days", "last_sea_day"]:
		if not Catalog.integer(raw.get(key), -1 if key == "last_sea_day" else 0, State.MAX_SEQUENCE if key=="sequence" else State.MAX_DAYS):
			return false
	for value: Variant in raw.completed.values():
		if not value is Dictionary or not Catalog.integer(value.get("visit_id"), 0, State.MAX_SEQUENCE):
			return false
	if not _valid_pending(raw.pending):
		return false
	var active: Dictionary = raw.active
	if active.is_empty():
		return true
	if not active.get("directive") is Dictionary or not active.get("context") is Dictionary or not active.get("motion_done") is bool:
		return false
	var directive: Dictionary = active.directive
	if directive.get("token") != raw.sequence or not directive.get("beats") is Array \
		or not Catalog.integer(active.get("index"), 0, directive.beats.size() - 1):
		return false
	for key in ["scene_id", "stage_kind", "room_id", "choreography_scene_id", "bgm_key", "return_mode"]:
		if not directive.get(key) is String:
			return false
	if not Catalog.integer(directive.get("port_id"), -1, Catalog.HARBOR_COUNT - 1) \
		or not Catalog.integer(directive.get("slot"), -1, SLOT_COUNT - 1) \
		or not Catalog.integer(directive.get("stage_slot"), -1, SLOT_COUNT - 1) \
		or not Catalog.integer(directive.get("visit_id"), 0, State.MAX_SEQUENCE):
		return false
	if not _dictionary_list(directive.get("cast")) or not directive.get("map") is Dictionary \
		or not active.get("route") is String or not _valid_context(active.context):
		return false
	for index in directive.beats.size():
		if not _valid_beat(directive.beats[index], "%d/%d" % [int(directive.token), index]):
			return false
	return true


static func _valid_pending(pending: Dictionary) -> bool:
	if pending.is_empty():
		return true
	if not pending.get("id") is String or pending.id.is_empty():
		return false
	match pending.get("kind"):
		"battle":
			return not Data.encounter(pending.id).is_empty()
		"duel":
			return pending.get("opponent") is String and not pending.opponent.is_empty() \
				and pending.get("rules", {}) is Dictionary \
				and Catalog.integer(pending.get("port"), -1, Catalog.HARBOR_COUNT - 1) \
				and Catalog.integer(pending.get("slot"), -1, SLOT_COUNT - 1)
	return false


static func _valid_context(context: Dictionary) -> bool:
	return Catalog.integer(context.get("port"), -1, Catalog.HARBOR_COUNT - 1) \
		and Catalog.integer(context.get("slot"), -1, SLOT_COUNT - 1) \
		and Catalog.integer(context.get("visit_id"), 0, State.MAX_SEQUENCE) \
		and context.get("given") is String and context.get("family") is String \
		and context.get("names") is Dictionary and context.get("numbers") is Dictionary


static func _valid_beat(beat: Variant, id: String) -> bool:
	if not beat is Dictionary or beat.get("beat_id") != id:
		return false
	for key: String in ["rom_id", "rom_address", "script_address", "speaker", "nameplate", "portrait_key", "text", "source"]:
		if not beat.get(key, "") is String:
			return false
	var motion: Variant = beat.get("motion_gate", {})
	var choices: Variant = beat.get("choices", [])
	if not motion is Dictionary or not _dictionary_list(motion.get("steps", [])) or not beat.get("text_stage", {}) is Dictionary \
		or not _dictionary_list(choices) or not _dictionary_list(beat.get("on_complete_effects", [])):
		return false
	for step: Dictionary in motion.get("steps", []):
		if not _dictionary_list(step.get("poses", [])) or not _valid_duration(step):
			return false
		for pose: Dictionary in step.get("poses", []):
			if not _valid_duration(pose):
				return false
	for option: Dictionary in choices:
		if not option.get("id") is String or not option.get("next", "") is String \
			or not _dictionary_list(option.get("effects", [])) or not option.get("when", []) is Array:
			return false
	return true


static func _valid_duration(row: Dictionary) -> bool:
	const MAX_JSON_INTEGER := 0x1fffffffffffff
	if row.has("seconds_us"):
		return not row.has("seconds") and Catalog.integer(row.seconds_us, 0, MAX_JSON_INTEGER)
	var seconds: Variant = row.get("seconds", 0)
	return (seconds is int or seconds is float) and seconds >= 0 \
		and seconds <= MAX_JSON_INTEGER / float(Directive.MICROSECONDS_PER_SECOND)


static func _dictionary_list(rows: Variant) -> bool:
	return rows is Array and rows.all(func(row: Variant) -> bool: return row is Dictionary)


static func _has_motion(beat: Dictionary) -> bool:
	return not beat.get("motion_gate", {}).get("steps", []).is_empty()


func _error(code: String) -> Dictionary:
	last_error = code
	return {"ok": false, "code": code, "beat_index": beat_index}
