extends RefCounted

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Clock := preload("res://uw2_core/world_clock.gd")

var _state: State
var _visit: State.FacilityVisit

var port_id: int:
	get: return _visit.port_id if _visit != null else -1

var slot: int:
	get: return _visit.slot if _visit != null else -1

var visit_id: int:
	get: return _visit.visit_id if _visit != null else 0


func _init(state: State) -> void:
	_state = state
	_visit = state.facility_visit


func _active(slots: Array) -> bool:
	return _visit != null and _state.facility_visit == _visit and slot in slots \
		and _state.at_facility(port_id, slot) and _state.elapsed_days == _visit.entry_day and _state.tick == _visit.entry_tick


static func _ok(code: String, message: String, details := {}) -> Dictionary:
	return {"ok": true, "code": code, "message": message}.merged(details)


static func _error(code: String, message: String, details := {}) -> Dictionary:
	return {"ok": false, "code": code, "message": message}.merged(details)


static func _inactive() -> Dictionary:
	return _error("inactive_visit", "请先进入对应设施。")


static func _reply(result: Dictionary, messages: Dictionary) -> Dictionary:
	result.message = messages.get(result.code, "已办理。" if result.ok else "当前无法办理，请检查条件。")
	return result
