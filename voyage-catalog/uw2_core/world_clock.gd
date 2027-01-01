class_name UW2WorldClock
extends RefCounted

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Economy := preload("res://uw2_core/economy_service.gd")
const Fleet := preload("res://uw2_core/fleet_service.gd")
const AI := preload("res://uw2_core/fleet_ai.gd")

const TICKS_PER_DAY := State.TICKS_PER_DAY
const MINUTES_PER_TICK := 30
const MONTH_LENGTHS := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
const CYCLE_DAYS := 146003
const EPOCH_OFFSET := 22 * 365 + 1 + 136 # 1522-05-17, measured from 1500-01-01.
const INN_SLOT := 4
const GUILD_MONTH_DAYS := 30


static func is_leap_year(year: int) -> bool:
	# Japanese MD $013544 grants February 29 to centuries outside the 400-year boundary.
	return year % 100 == 0 and year % 400 != 0


static func days_in_month(year: int, month: int) -> int:
	if month < 1 or month > MONTH_LENGTHS.size():
		return 0
	return int(MONTH_LENGTHS[month - 1]) + int(month == 2 and is_leap_year(year))


@warning_ignore("integer_division")
static func date_after(elapsed_days: int) -> Vector3i:
	if elapsed_days < 0 or elapsed_days > State.MAX_DAYS:
		return Vector3i.ZERO
	var days := EPOCH_OFFSET + elapsed_days
	var first_year := 1500 + 400 * (days / CYCLE_DAYS)
	days %= CYCLE_DAYS
	for year in range(first_year, first_year + 400):
		var year_days := 365 + int(is_leap_year(year))
		if days >= year_days:
			days -= year_days
			continue
		for month in range(1, 13):
			var length := days_in_month(year, month)
			if days < length:
				return Vector3i(year, month, days + 1)
			days -= length
	return Vector3i.ZERO


static func calendar_date(state: State) -> Vector3i:
	return date_after(state.elapsed_days)


static func clock_text(state: State) -> String:
	@warning_ignore("integer_division")
	return "%02d:%02d" % [state.tick / 2, MINUTES_PER_TICK * (state.tick % 2)]


static func guild_day(state: State) -> int:
	var date := calendar_date(state)
	return ((date.x - 1501) * 12 + date.y - 1) * GUILD_MONTH_DAYS + date.z - 1


static func begin_facility_visit(state: State, port_id: int, slot: int, forced_cost := -1) -> Dictionary:
	if state.has_active_visit():
		return {"ok": false, "code": "visit_active", "ticks": 0}
	if forced_cost != -1 and (forced_cost < 1 or forced_cost > 3):
		return {"ok": false, "code": "invalid_cost", "ticks": 0}
	if state.port_id != port_id or not Catalog.facility_port_valid(port_id, slot) or slot < 0 or slot > 11:
		return {"ok": false, "code": "invalid_facility", "ticks": 0}
	if state.visit_sequence == State.MAX_SEQUENCE:
		return {"ok": false, "code": "visit_limit", "ticks": 0}
	var approach := Catalog.door_approach(port_id, slot)
	if approach.is_empty() and not (port_id >= Catalog.PORT_COUNT and slot == 3):
		return {"ok": false, "code": "missing_door", "ticks": 0}
	if slot in Catalog.facility_harbor(port_id).get("exterior_doors", []):
		return {"ok": false, "code": "exterior_only", "ticks": 0}
	if not Catalog.Seville.is_open(slot, state.tick):
		return {"ok": false, "code": "closed", "ticks": 0}
	var cost := 1 + state.draw("visit", 3) if forced_cost == -1 else forced_cost
	state.visit_sequence += 1
	state.facility_visit = State.FacilityVisit.new({
		"visit_id": state.visit_sequence, "port_id": port_id, "slot": slot,
		"entry_day": state.elapsed_days, "entry_tick": state.tick, "entry_cost": cost,
		"return_cell": approach, "clock_committed": false, "exit_mode": "", "context": {},
	})
	if slot == Fleet.YARD_SLOT:
		Fleet.prepare_used_yard(state, port_id)
	return {"ok": true, "code": "entered", "ticks": 0, "visit": state.facility_visit.to_dict()}


static func _check_exit(state: State, visit_id: int) -> String:
	if not state.has_active_visit():
		return "no_active_visit"
	var visit := state.facility_visit
	if visit_id != 0 and visit_id != visit.visit_id:
		return "stale_visit"
	if visit.port_id != state.port_id or visit.entry_day != state.elapsed_days or visit.entry_tick != state.tick:
		return "visit_clock_changed"
	if state.gamble.get("phase") == "player":
		return "gamble_in_progress"
	return ""


static func commit_facility_visit(state: State, visit_id := 0) -> Dictionary:
	var issue := _check_exit(state, visit_id)
	if not issue.is_empty():
		return {"ok": false, "code": issue, "ticks": 0}
	var visit := state.facility_visit
	var crosses_day := visit.entry_tick + visit.entry_cost >= TICKS_PER_DAY
	if crosses_day and state.elapsed_days == State.MAX_DAYS:
		return {"ok": false, "code": "calendar_limit", "ticks": 0}
	visit.clock_committed = true
	visit.exit_mode = "exit"
	var day_end := {}
	if crosses_day:
		day_end = run_day_end(state)
	else:
		state.tick = visit.entry_tick + visit.entry_cost
	return {"ok": true, "code": "finished", "ticks": visit.entry_cost, "day_end": day_end, "visit": visit.to_dict()}


static func sleep_at_inn(state: State, wake_hour := 8) -> Dictionary:
	var issue := _check_exit(state, 0)
	if not issue.is_empty():
		return {"ok": false, "code": issue, "ticks": 0}
	var visit := state.facility_visit
	if visit.slot != INN_SLOT or wake_hour < 0 or wake_hour > 23:
		return {"ok": false, "code": "invalid_stay", "ticks": 0}
	if state.elapsed_days == State.MAX_DAYS:
		return {"ok": false, "code": "calendar_limit", "ticks": 0}
	visit.clock_committed = true
	visit.exit_mode = "sleep"
	var day_end := run_day_end(state)
	state.tick = wake_hour * 2
	return {"ok": true, "code": "slept", "ticks": 0, "day_end": day_end, "visit": visit.to_dict()}


static func advance_ticks(state: State, ticks: int) -> Dictionary:
	var capacity := (State.MAX_DAYS - state.elapsed_days) * TICKS_PER_DAY + TICKS_PER_DAY - 1 - state.tick
	if state.has_active_visit() or ticks < 0 or ticks > capacity:
		return {"ok": false, "code": "clock_blocked", "ticks": 0, "days_crossed": 0}
	var remaining := ticks
	var first_day := state.elapsed_days
	while remaining >= TICKS_PER_DAY - state.tick:
		remaining -= TICKS_PER_DAY - state.tick
		run_day_end(state)
	state.tick += remaining
	return {"ok": true, "code": "advanced", "ticks": ticks, "days_crossed": state.elapsed_days - first_day}


static func advance_days(state: State, days: int) -> Dictionary:
	if days < 0 or days > State.MAX_DAYS:
		return {"ok": false, "code": "calendar_limit", "ticks": 0, "days_crossed": 0}
	return advance_ticks(state, days * TICKS_PER_DAY)


static func schedule_investigation(state: State, host_id: String, target: Dictionary, days: int) -> bool:
	var host: Dictionary = state.hosts.get(host_id, {})
	if host.is_empty() or not state.at_facility(host.port, Fleet.TAVERN_SLOT):
		return false
	if days <= 0 or days > State.MAX_DAYS - state.elapsed_days or target.is_empty() or not Catalog.json_value(target):
		return false
	if host.investigation.status not in ["unassigned", "claimed"]:
		return false
	host.investigation = {"status": "pending", "target": Catalog.plain(target), "days_left": days,
		"due_day": state.elapsed_days + days}
	return true


static func claim_investigation(state: State, host_id: String) -> Dictionary:
	var host: Dictionary = state.hosts.get(host_id, {})
	if host.is_empty() or not state.at_facility(host.port, Fleet.TAVERN_SLOT) or host.investigation.status != "ready":
		return {}
	host.investigation.status = "claimed"
	return host.investigation.target.duplicate(true)


static func start_guild_deadline(state: State, job_id: String, months := 1) -> bool:
	if job_id.is_empty() or state.guild_jobs.has(job_id) or months < 1 or months > 120:
		return false
	var duration := months * GUILD_MONTH_DAYS
	state.guild_jobs[job_id] = {"phase": "active", "deadline": guild_day(state) + duration, "days_left": duration}
	return true


static func run_day_end(state: State) -> Dictionary:
	if state.has_active_visit() or state.elapsed_days >= State.MAX_DAYS:
		return {"ok": false, "code": "clock_blocked"}
	state.elapsed_days += 1
	state.tick = 0
	var finished: Array[int] = []
	for order: Dictionary in state.ship_orders.values():
		if order.days_left > 0:
			order.days_left = maxi(0, int(order.ready_day) - state.elapsed_days)
			if order.days_left == 0:
				finished.append(order.port_id)
	var reports: Array[String] = []
	for host: Dictionary in state.hosts.values():
		var inquiry: Dictionary = host.investigation
		if inquiry.status == "pending":
			inquiry.days_left -= 1
			if inquiry.days_left == 0:
				inquiry.status = "ready"
				reports.append(host.id)
	var expired: Array[String] = []
	var now := guild_day(state)
	for id: String in state.guild_jobs:
		var job: Dictionary = state.guild_jobs[id]
		if job.phase == "active":
			job.days_left = maxi(0, int(job.deadline) - now)
			if now > int(job.deadline):
				job.phase = "expired"
				expired.append(id)
	var transfers := Economy.settle_support(state)
	AI.advance_day(state)
	var month := run_month_end(state)
	if not month.is_empty(): month.transfers = transfers
	return {"ok": true, "code": "day_ended", "transfers": transfers, "day": state.elapsed_days,
		"finished_orders": finished, "ready_investigations": reports, "expired_jobs": expired, "month_end": month}


static func run_month_end(state: State) -> Dictionary:
	var date := calendar_date(state)
	var closed_month := date.x * 12 + date.y - 2
	if state.has_active_visit() or closed_month <= state.last_closed_month:
		return {}
	var settlement := Economy.settle_month(state)
	var income := []
	var standing := []
	var owners := []
	var total := 0
	for i in State.NATION_COUNT:
		income.append(int(state.nations[i].revenue))
		standing.append(int(state.nations[i].standing))
		total += int(state.nations[i].revenue)
	income.append(floori(float(total) / State.NATION_COUNT))
	standing.append(int(state.nations[State.NEUTRAL].standing) if state.nations.size() > State.NEUTRAL else 100)
	for port in Catalog.PORT_COUNT:
		owners.append(int(state.ports[str(port)].owner))
	AI.plan_month(state, income, state.relations, standing, owners, state.fleet_flag())
	for fleet: Dictionary in state.ai_fleets.values():
		fleet.dock_revenue = income[int(fleet.nation)]
	state.last_closed_month = closed_month
	settlement.closed_month = closed_month
	if date.y in [4, 10]:
		for index in range(state.inventory.size() - 1, -1, -1):
			if int(state.inventory[index]) in range(35, 41):
				state.inventory.remove_at(index)
	Fleet.advance_roster_month(state)
	settlement.payroll = Fleet.settle_payroll(state)
	return settlement
