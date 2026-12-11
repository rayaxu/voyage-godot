class_name UW2EventBus
extends RefCounted

const Catalog := preload("res://uw2_core/catalog.gd")

const BASE_PACK := &"md"
const GAME_STARTED := &"GameStarted"
const PORT_ENTERED := &"PortEntered"
const ROOM_ENTERED := &"RoomEntered"
const SEA_DAY_ENDED := &"SeaDayEnded"
const BATTLE_FINISHED := &"BattleFinished"
const DUEL_FINISHED := &"DuelFinished"
const CAMPAIGN_GATE := &"CampaignScene"
const SCENE_COMMITTED := &"SceneCommitted"
const SEA_PASSAGE_CHANGED := &"SeaPassageChanged"
const SHIP_TRANSFERRED := &"ShipTransferred"
const DAY_ENDED := &"DayEnded"
const MONTH_CLOSED := &"MonthClosed"
const DOOR_ENTERED := &"DoorEntered"
const FACILITY_VISIT_FINISHED := &"FacilityVisitFinished"
const TOWN_TALKED := &"TownTalked"


class Event extends RefCounted:
	var topic: StringName:
		get: return _topic
	var event_id: String:
		get: return _event_id
	var payload: Dictionary:
		get: return _payload.duplicate(true)
	var _topic: StringName
	var _event_id: String
	var _payload: Dictionary

	func _init(name: StringName, id: String, data: Dictionary) -> void:
		_topic = name
		_event_id = id
		_payload = data.duplicate(true)


class GateDecision extends RefCounted:
	var allowed: bool
	var reason: String
	var modifiers: Dictionary

	func _init(permit := true, why := "", patch: Dictionary = {}) -> void:
		allowed = permit
		reason = why
		modifiers = patch.duplicate(true)


var _gates: Dictionary = {}
var _listeners: Dictionary = {}
var _delivered: Dictionary = {}
var _dispatching := false


func is_dispatching() -> bool:
	return _dispatching


## Events receive Event. Gate handlers receive a detached Dictionary and return
## GateDecision or null. The base pack runs first, then highest priority first.
func register_event(topic: StringName, pack_id: StringName, priority: int, handler_id: StringName, handler: Callable) -> bool:
	return _register(_listeners, topic, pack_id, priority, handler_id, handler)


func register_gate(topic: StringName, pack_id: StringName, priority: int, handler_id: StringName, handler: Callable) -> bool:
	return _register(_gates, topic, pack_id, priority, handler_id, handler)


func unregister_event(topic: StringName, pack_id: StringName, handler_id: StringName) -> bool:
	return _unregister(_listeners, topic, pack_id, handler_id)


func unregister_gate(topic: StringName, pack_id: StringName, handler_id: StringName) -> bool:
	return _unregister(_gates, topic, pack_id, handler_id)


## A deny is sticky. For each modifier the first handler that supplies it wins.
func query_gate(topic: StringName, snapshot: Dictionary = {}, base: GateDecision = null) -> GateDecision:
	if _dispatching:
		return GateDecision.new(false, "reentrant_dispatch")
	if topic.is_empty() or not Catalog.json_value(snapshot) or (base != null and not Catalog.json_value(base.modifiers)):
		return GateDecision.new(false, "invalid_query")
	var answer := GateDecision.new() if base == null else GateDecision.new(base.allowed, base.reason, base.modifiers)
	var modified := {}
	_dispatching = true
	for entry: Dictionary in _gates.get(topic, []):
		var handler: Callable = entry.handler
		if not handler.is_valid():
			continue
		var decision: Variant = handler.call(snapshot.duplicate(true))
		if not decision is GateDecision or not Catalog.json_value(decision.modifiers):
			continue
		if answer.allowed and not decision.allowed:
			answer.allowed = false
			answer.reason = decision.reason
		for key: String in decision.modifiers:
			if not modified.has(key):
				modified[key] = true
				answer.modifiers[key] = Catalog.plain(decision.modifiers[key])
	_dispatching = false
	return answer


## Use a stable event_id for retries of a committed command. It is scoped to topic.
func emit_event(topic: StringName, event_id: String, payload: Dictionary = {}) -> bool:
	if _dispatching or topic.is_empty() or event_id.is_empty() or not Catalog.json_value(payload):
		return false
	var topic_deliveries: Dictionary = _delivered.get_or_add(topic, {})
	var delivery: Dictionary = topic_deliveries.get_or_add(event_id, {})
	var dispatched := false
	_dispatching = true
	for entry: Dictionary in _listeners.get(topic, []):
		var handler: Callable = entry.handler
		var pack: Dictionary = delivery.get_or_add(entry.pack_id, {})
		if pack.has(entry.handler_id) or not handler.is_valid():
			continue
		pack[entry.handler_id] = true
		handler.call(Event.new(topic, event_id, payload))
		dispatched = true
	_dispatching = false
	return dispatched


func _register(target: Dictionary, topic: StringName, pack_id: StringName, priority: int,
		handler_id: StringName, handler: Callable) -> bool:
	if _dispatching or topic.is_empty() or pack_id.is_empty() or handler_id.is_empty() or not handler.is_valid():
		return false
	var entries: Array = target.get_or_add(topic, [])
	if _find(entries, pack_id, handler_id) >= 0:
		return false
	entries.append({"pack_id": pack_id, "priority": priority, "handler_id": handler_id, "handler": handler})
	entries.sort_custom(_before)
	return true


func _unregister(target: Dictionary, topic: StringName, pack_id: StringName, handler_id: StringName) -> bool:
	if _dispatching:
		return false
	var entries: Array = target.get(topic, [])
	var index := _find(entries, pack_id, handler_id)
	if index < 0:
		return false
	entries.remove_at(index)
	return true


static func _find(entries: Array, pack_id: StringName, handler_id: StringName) -> int:
	return entries.find_custom(func(entry: Dictionary) -> bool:
		return entry.pack_id == pack_id and entry.handler_id == handler_id
	)


static func _before(left: Dictionary, right: Dictionary) -> bool:
	if (left.pack_id == BASE_PACK) != (right.pack_id == BASE_PACK):
		return left.pack_id == BASE_PACK
	if left.priority != right.priority:
		return left.priority > right.priority
	if left.pack_id != right.pack_id:
		return str(left.pack_id) < str(right.pack_id)
	return str(left.handler_id) < str(right.handler_id)
