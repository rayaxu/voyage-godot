class_name UW2FacilityRouter
extends RefCounted

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Clock := preload("res://uw2_core/world_clock.gd")
const Market := preload("res://uw2_core/facilities/market_session.gd")
const Tavern := preload("res://uw2_core/facilities/tavern_session.gd")
const Shipyard := preload("res://uw2_core/facilities/shipyard_session.gd")
const GuildPalace := preload("res://uw2_core/facilities/guild_palace_session.gd")
const Services := preload("res://uw2_core/facilities/services_session.gd")

const KINDS := ["market", "tavern", "shipyard", "port_office", "inn", "palace",
	"guild", "residence", "bank", "item_shop", "worship", "fortune_teller"]
const HOURS := ["04:00–20:00", "08:00–翌日 04:00", "04:00–20:00", "全天", "全天", "04:00–20:00",
	"04:00–20:00", "全天", "04:00–20:00", "08:00–20:00、02:00 与 02:30", "04:00–24:00", "16:00–24:00"]
const MESSAGES := {
	"invalid_facility": "请在所在港口选择有效的设施。",
	"missing_door": "本港没有这座设施的入口。",
	"exterior_only": "这里只能从街上查看，当前没有可用的室内入口。",
	"visit_active": "请先结束当前设施的访问。",
	"invalid_cost": "门内访问的耗时必须为 1 到 3 刻。",
	"visit_limit": "设施访问编号已用尽。",
	"story_locked": "这里暂未开放，请在剧情推进后再来。",
	"enemy_guard": "敌国卫兵拦住了去路。",
	"no_active_visit": "当前没有需要结算的设施访问。",
	"stale_visit": "这趟设施访问已失效。",
	"visit_clock_changed": "当前时刻或港口与进门记录不符，无法结算。",
	"gamble_in_progress": "请先结算或认输结束牌局，再离开酒馆。",
	"calendar_limit": "日期已达到上限，无法结算这趟访问。",
}


static func try_enter(state: State, port_id: int, slot: int, forced_cost := -1) -> Dictionary:
	if state.has_active_visit():
		return _denied(state, "visit_active")
	if port_id != state.port_id or not Catalog.facility_port_valid(port_id, slot) or slot < 0 or slot >= KINDS.size():
		return _denied(state, "invalid_facility")
	if forced_cost != -1 and forced_cost not in range(1, 4):
		return _denied(state, "invalid_cost")
	if state.visit_sequence >= State.MAX_SEQUENCE:
		return _denied(state, "visit_limit")
	var approach := Catalog.door_approach(port_id, slot)
	if approach.is_empty() and not (port_id >= Catalog.PORT_COUNT and slot == Services.WHARF):
		return _denied(state, "missing_door")
	var exterior: Array = Catalog.plain(Catalog.facility_harbor(port_id).get("exterior_doors", []))
	if slot in exterior:
		return _denied(state, "exterior_only", approach)
	if not Catalog.Seville.is_open(slot, state.tick):
		return _denied(state, "closed", approach, "%s现在休息，营业时间为%s。" % [_facility_name(port_id, slot), HOURS[slot]])
	var story := _story_lock(state, port_id, slot)
	if not story.is_empty():
		return _denied(state, "story_locked", approach, story)
	var palace_gate := {}
	if slot == GuildPalace.PALACE_SLOT or slot == Catalog.palace_slot(port_id):
		palace_gate = GuildPalace.palace_gate(state, port_id)
		if not palace_gate.ok and slot == GuildPalace.PALACE_SLOT:
			return _denied(state, palace_gate.code, approach, palace_gate.message)
	elif _guarded(state, port_id, slot):
		return _denied(state, "enemy_guard", approach)
	var result := Clock.begin_facility_visit(state, port_id, slot, forced_cost)
	if not result.ok:
		return _denied(state, result.code, approach)
	# The eastern court and ordinary guild services share a physical counter.
	if not palace_gate.is_empty() and not palace_gate.ok:
		state.facility_visit.context.palace_denied = palace_gate.code
	return _entered(state, "entered")


static func _story_lock(state: State, port_id: int, slot: int) -> String:
	# A campaign can set a port/slot lock to true or supply its dialogue line.
	var locks: Dictionary = state.flags.get("facility_locks", {})
	var key := "%d/%d" % [port_id, slot]
	if locks.has(key):
		var lock: Variant = locks[key]
		return str(lock) if lock is String else (MESSAGES.story_locked if lock == true else "")
	if slot != Services.RESIDENCE:
		return ""
	if port_id == 0:
		if state.captain_id == "joao":
			if state.flags.get("mother_invited", false) and not state.flags.get("mother_visited", false):
				return "公爵夫人约你今晚 22:00 至午夜见面。" if state.tick < 44 else ""
			if state.flags.get("departed", false):
				return "公爵夫人的宅邸目前不接待来客。"
		return ""
	if port_id == 1 and state.captain_id == "catalina" and not state.flags.get("departed", false):
		return ""
	return "" if Catalog.HARBORS.data[port_id].get("mansion_open", false) else MESSAGES.story_locked


static func _guarded(state: State, port_id: int, slot: int) -> bool:
	if port_id >= Catalog.PORT_COUNT or slot in [Services.WHARF, Services.RESIDENCE, Services.WORSHIP]:
		return false
	var owner: int = state.ports[str(port_id)].owner
	var flag := state.fleet_flag()
	if owner >= State.NATION_COUNT or owner == flag:
		return false
	return state.flag_relation(owner, flag) <= GuildPalace.ENEMY_RELATION and int(state.nations[owner].standing) <= 80


## Rebind a saved visit without repeating the door roll or its effects.
static func resume(state: State) -> Dictionary:
	if not state.has_active_visit():
		return _denied(state, "no_active_visit")
	var visit := state.facility_visit
	if state.port_id != visit.port_id or state.elapsed_days != visit.entry_day or state.tick != visit.entry_tick:
		return _denied(state, "visit_clock_changed")
	return _entered(state, "resumed")


static func _entered(state: State, code: String) -> Dictionary:
	var visit := state.facility_visit
	var facility_name := _facility_name(visit.port_id, visit.slot)
	var session: RefCounted
	match visit.slot:
		Market.SLOT: session = Market.new(state)
		Tavern.SLOT: session = Tavern.new(state)
		Shipyard.SLOT: session = Shipyard.new(state)
		GuildPalace.PALACE_SLOT, GuildPalace.GUILD_SLOT: session = GuildPalace.new(state)
		_: session = Services.new(state)
	var result := {"ok": true, "code": code, "ticks": 0, "location": "facility", "slot": visit.slot,
		"facility": KINDS[visit.slot], "name": facility_name, "visit": visit.to_dict(), "session": session,
		"message": "你已进入%s。" % facility_name}
	if visit.slot in GuildPalace.GUILD_COUNTERS:
		result.guild = session if visit.slot == GuildPalace.GUILD_SLOT else GuildPalace.new(state)
	return result


static func _facility_name(port: int, slot: int) -> String:
	return "清真寺" if slot == Services.WORSHIP and port in Services.MOSQUE_PORTS else Catalog.Seville.NAMES[slot]


static func leave(state: State) -> Dictionary:
	var result := Clock.commit_facility_visit(state)
	if not result.ok:
		var approach := state.facility_visit.return_cell if state.has_active_visit() else []
		return _denied(state, result.code, approach)
	result.merge({"message": "你回到了街上。", "location": "street", "return_cell": state.facility_visit.return_cell.duplicate()})
	return result


static func _denied(state: State, code: String, cell: Array = [], message := "") -> Dictionary:
	var location := "facility" if state.has_active_visit() else ("sea" if state.port_id < 0 else "street")
	return {"ok": false, "code": code, "ticks": 0, "location": location, "return_cell": cell.duplicate(),
		"message": message if not message.is_empty() else str(MESSAGES.get(code, "当前无法进入设施。"))}
