class_name UW2ShoreDiscovery
extends RefCounted

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Fleet := preload("res://uw2_core/fleet_service.gd")
const Voyage := preload("res://uw2_core/sea/sea_voyage.gd")
const Icons := preload("res://data/discovery_icons.json")

const FIRST_MAP := 80
const MAP_COUNT := 10
const MEAL_COST := 20
const DAY := State.TICKS_PER_DAY


static func enter_coast(state: State, target: Array = []) -> Dictionary:
	var issue := _landing_issue(state)
	if not issue.is_empty():
		return _error(issue)
	if not target.is_empty() and not Catalog.sea_cell(target):
		return _error("invalid_landing_cell")
	for shore: Dictionary in Voyage.nearby_coasts(state):
		if target.is_empty() or shore.position == target:
			return _begin_landing(state, shore.position, shore.kind)
	# A chart can identify an exact spot just beyond the ordinary landing cursor.
	if not target.is_empty() and Voyage.is_water(Vector2i(Voyage.point(state.position))):
		var cell := Vector2i(Voyage.point(target))
		var spacing := Voyage.delta(Voyage.point(state.position), Vector2(cell)).abs()
		if maxf(spacing.x, spacing.y) <= Voyage.LAND_RANGE and not Voyage.is_water(cell):
			for id in range(FIRST_MAP, FIRST_MAP + MAP_COUNT):
				if id in state.inventory and _chart_cell(state, id) == target:
					return _begin_landing(state, target, "coast")
	return _error("coast_out_of_range")


static func enter_village(state: State, village_id: int) -> Dictionary:
	var issue := _landing_issue(state)
	if not issue.is_empty():
		return _error(issue)
	var site := Voyage.village(village_id)
	if site.is_empty() or not Voyage.site_available(state, site):
		return _error("village_unavailable")
	for contact: Dictionary in Voyage.nearby(state).villages:
		if contact.id != village_id:
			continue
		var villages: Dictionary = state.discoveries.get("villages", {})
		var entry: Dictionary = villages.get(str(village_id), {"available": true, "hospitality": 0})
		entry.sighted = true
		villages[str(village_id)] = entry
		state.discoveries.villages = villages
		var result := _begin_landing(state, contact.position, "village", village_id)
		result.hospitality = entry.hospitality
		result.actions = ["explore", "entertain", "raid", "wait", "collect_water", "search_food", "repair", "leave"]
		return result
	return _error("village_out_of_range")


static func _landing_issue(state: State) -> String:
	var issue := Voyage.action_issue(state)
	if not issue.is_empty():
		return issue
	return "already_landed" if not Voyage.landing(state).is_empty() else ""


static func _begin_landing(state: State, cell: Array, kind: String, village_id := -1) -> Dictionary:
	var spring := kind != "desert" and Voyage.roll(state, "shore", 100) < Voyage.ability(Voyage.admiral(state), "运气")
	Voyage.set_sails(state, Voyage.ANCHORED)
	state.discoveries.landing = {"origin": state.position.duplicate(), "position": cell.duplicate(), "kind": kind,
		"village_id": village_id, "spring": spring}
	return {"ok": true, "code": "landed", "landing": Voyage.landing(state)}


static func leave(state: State) -> Dictionary:
	if Voyage.landing(state).is_empty():
		return _error("landing_required")
	state.discoveries.erase("landing")
	return {"ok": true, "code": "left_shore", "position": state.position.duplicate()}


## Whole barrels are loaded before the day ends, so the party can drink the water it finds.
static func collect_water(state: State, barrels: int, ship_idx := -1) -> Dictionary:
	var camp := Voyage.landing(state)
	var issue := _camp_issue(state, camp, DAY)
	if not issue.is_empty():
		return _error(issue)
	if not _valid_recipient(state, ship_idx) or barrels <= 0:
		return _error("invalid_amount")
	var room := _barrel_room(state, "water", ship_idx)
	if barrels > room:
		return {"ok": false, "code": "hold_capacity", "barrels_available": room}
	var loaded := 0
	var casualties := 0
	if camp.spring:
		loaded = Voyage.load_supply(state.ships, "water", barrels * State.SUPPLY_SCALE, ship_idx, State.SUPPLY_SCALE)
		var risk := (100 - Voyage.ability(Voyage.admiral(state), "运气")) / 5.0
		if Voyage.roll(state, "shore", 100) < risk:
			casualties = _crew_losses(state, _attack_rate(state))
	return _spend_day(state, {"ok": true, "code": "water_collected" if loaded > 0 else "no_spring",
		"water_loaded": loaded, "crew_lost": casualties})


static func search_food(state: State, ship_idx := -1) -> Dictionary:
	var camp := Voyage.landing(state)
	var issue := _camp_issue(state, camp, DAY)
	if not issue.is_empty():
		return _error(issue)
	if not _valid_recipient(state, ship_idx):
		return _error("invalid_ship")
	if _barrel_room(state, "food", ship_idx) == 0:
		return _error("hold_capacity")
	var found := (2 + Voyage.roll(state, "shore", 5)) * State.SUPPLY_SCALE * 10
	if camp.kind == "desert":
		found = floori(found / float(2 * State.SUPPLY_SCALE)) * State.SUPPLY_SCALE
	var attack := Voyage.roll(state, "shore", 4) == 0
	var casualties := _crew_losses(state, _attack_rate(state)) if attack else 0
	var loaded := Voyage.load_supply(state.ships, "food", found, ship_idx, State.SUPPLY_SCALE)
	return _spend_day(state, {"ok": true, "code": "food_found", "food_found": found, "food_loaded": loaded,
		"attacked": attack, "crew_lost": casualties})


static func explore(state: State) -> Dictionary:
	var camp := Voyage.landing(state)
	var issue := _village_issue(state, camp, DAY)
	if not issue.is_empty():
		return _error(issue)
	var id := int(camp.village_id)
	var key := str(id)
	var findings: Dictionary = state.discoveries.get("findings", {})
	if findings.has(key):
		return {"ok": true, "code": "already_found", "finding": findings[key].duplicate(true), "fame_gained": 0, "ticks": 0}
	if Voyage.total_supply(state, "food") <= 0:
		return _error("food_required")
	var site := Voyage.village(id)
	var resident: Dictionary = state.discoveries.villages[key]
	var score := _exploration_score(state, resident.hospitality)
	var importance := int(site.importance)
	if score <= importance:
		var casualties := 0
		if Voyage.roll(state, "shore", 100) < clampi(importance - score, 0, 40):
			casualties = _crew_losses(state, _attack_rate(state))
		return _spend_day(state, {"ok": true, "code": "exploration_failed", "score": score, "importance": importance,
			"crew_lost": casualties, "fame_gained": 0})
	var icon: Dictionary = Icons.data.items[id - Voyage.FIRST_VILLAGE]
	var finding := {"id": id, "name": site.finding, "name_ja": icon.name_ja, "kind": int(site.kind), "importance": importance,
		"icon": "res://" + str(icon.file), "position": camp.position.duplicate(), "day": state.elapsed_days}
	var fame := Voyage.grant_adventure_fame(state, site.fame)
	findings[key] = finding
	state.discoveries.findings = findings
	var losses := _crew_losses(state, _attack_rate(state)) if site.kind in [1, 5] else 0
	return _spend_day(state, {"ok": true, "code": "found", "finding": finding.duplicate(true),
		"fame_gained": fame, "score": score, "crew_lost": losses})


static func _exploration_score(state: State, hospitality: int) -> int:
	var captain := Voyage.admiral(state)
	var battle_watch := 0
	for ship: Dictionary in state.ships:
		if ship.hull > 0:
			battle_watch += int(Fleet.crew_allocation(state, ship.id).battle)
	var intuition := floori(Voyage.ability(captain, "直觉") * 0.35)
	var luck := floori(Voyage.ability(captain, "运气") * 0.15)
	var knowledge := floori(Voyage.ability(captain, "知识") * 0.1)
	var party := mini(10, floori(Voyage.total_crew(state) / 10.0))
	var defense := mini(10, floori(battle_watch / 10.0 + Voyage.ability(captain, "战斗等级", 1) / 5.0))
	return intuition + luck + knowledge + party + defense + hospitality


static func _attack_rate(state: State) -> int:
	var captain := Voyage.admiral(state)
	var fencing := floori(Voyage.ability(captain, "剑术") / 2.0)
	var defense := mini(100, fencing + floori(fencing * Voyage.ability(captain, "战斗等级", 1) / 25.0))
	return floori((100 - defense) / 2.0)


static func _crew_losses(state: State, rate: int) -> int:
	var losses := 0
	for ship: Dictionary in state.ships:
		if ship.hull > 0:
			var lost := floori(ship.crew * rate / 100.0)
			ship.crew -= lost
			losses += lost
	return losses


## Without a trade good, the party hosts a meal for two barrels of provisions.
static func entertain(state: State, good_id := -1, quantity := 1) -> Dictionary:
	var camp := Voyage.landing(state)
	var issue := _village_issue(state, camp, 0)
	if not issue.is_empty():
		return _error(issue)
	var gain := 5
	if good_id == -1:
		if Voyage.total_supply(state, "food") < MEAL_COST:
			return _error("food_required")
		Voyage.take_supply(state, "food", MEAL_COST)
	else:
		if good_id < 0 or good_id >= Catalog.GOODS_COUNT or quantity <= 0:
			return _error("invalid_gift")
		if not _give_trade_good(state, str(good_id), quantity):
			return _error("insufficient_cargo")
		gain = mini(15, 3 + quantity)
	var village_state: Dictionary = state.discoveries.villages[str(camp.village_id)]
	village_state.hospitality = mini(100, int(village_state.hospitality) + gain)
	return {"ok": true, "code": "entertained", "village_id": camp.village_id, "hospitality": village_state.hospitality,
		"food_spent": MEAL_COST if good_id == -1 else 0, "good_id": good_id, "quantity": quantity if good_id >= 0 else 0}


static func _give_trade_good(state: State, key: String, quantity: int) -> bool:
	var available := 0
	for ship: Dictionary in state.ships:
		if ship.hull > 0:
			available += int(ship.cargo.get(key, 0))
	if available < quantity:
		return false
	var remaining := quantity
	for ship: Dictionary in state.ships:
		if ship.hull <= 0 or not ship.cargo.has(key):
			continue
		var gifted := mini(remaining, int(ship.cargo[key]))
		ship.cargo[key] -= gifted
		if ship.cargo[key] == 0:
			ship.cargo.erase(key)
		remaining -= gifted
		if remaining == 0:
			break
	return true


static func raid(state: State) -> Dictionary:
	var camp := Voyage.landing(state)
	var issue := _village_issue(state, camp, DAY)
	if not issue.is_empty():
		return _error(issue)
	var found := (2 + Voyage.roll(state, "shore", 5)) * 10 * State.SUPPLY_SCALE
	var attack := Voyage.roll(state, "shore", 4) == 0
	var casualties := _crew_losses(state, _attack_rate(state)) if attack else 0
	var loaded := Voyage.load_supply(state.ships, "food", found, -1, State.SUPPLY_SCALE)
	var stats: Dictionary = Voyage.admiral(state).stats
	var charm_loss := clampi(int(stats.get("魅力", 0)) - 50, 0, 2)
	var luck_loss := clampi(int(stats.get("运气", 0)), 0, 2)
	stats["魅力"] = int(stats.get("魅力", 0)) - charm_loss
	stats["运气"] = int(stats.get("运气", 0)) - luck_loss
	var resident: Dictionary = state.discoveries.villages[str(camp.village_id)]
	resident.hospitality = maxi(-100, int(resident.hospitality) - 25)
	return _spend_day(state, {"ok": true, "code": "raided", "food_found": found, "food_loaded": loaded,
		"attacked": attack, "crew_lost": casualties, "charm_lost": charm_loss, "luck_lost": luck_loss, "hospitality": resident.hospitality})


static func wait(state: State, ticks := DAY) -> Dictionary:
	var issue := _camp_issue(state, Voyage.landing(state), ticks)
	if not issue.is_empty():
		return _error(issue)
	return Voyage.advance_ticks(state, ticks)


static func repair(state: State, ship_idx: int, part: String, barrels: int) -> Dictionary:
	var issue := _camp_issue(state, Voyage.landing(state), 0)
	if not issue.is_empty():
		return _error(issue)
	if ship_idx < 0 or not _valid_recipient(state, ship_idx) or part not in ["hull", "rudder", "propulsion"] or barrels <= 0:
		return _error("invalid_repair")
	var ship: Dictionary = state.ships[ship_idx]
	var damage := int(ship.hull_max) - int(ship.hull) if part == "hull" else int(ship[part + "_wear"])
	var room := mini(ceili(damage / 5.0), floori(Voyage.total_supply(state, "materials") / float(State.SUPPLY_SCALE)))
	if barrels > room:
		return {"ok": false, "code": "repair_limit", "barrels_available": room}
	var paid := Voyage.take_supply(state, "materials", barrels * State.SUPPLY_SCALE)
	var repaired := mini(damage, barrels * 5)
	if part == "hull":
		ship.hull += repaired
	else:
		ship[part + "_wear"] -= repaired
	return {"ok": true, "code": "repaired", "ship_id": ship.id, "part": part, "points": repaired, "materials_spent": paid}


static func chart(state: State, item: Variant) -> Dictionary:
	var id := Voyage.item_id(item)
	if id < FIRST_MAP or id >= FIRST_MAP + MAP_COUNT:
		return _error("invalid_chart")
	if id not in state.inventory:
		return _error("chart_not_held")
	var target := _chart_cell(state, id)
	if target.is_empty():
		return _error("unknown_treasure_site")
	return {"ok": true, "code": "chart_read", "chart_id": id, "item_id": id + 10,
		"name": Catalog.OUTFITTER.data.items[id][0], "position": target}


static func dig(state: State, item: Variant) -> Dictionary:
	var map := chart(state, item)
	if not map.ok:
		return map
	var camp := Voyage.landing(state)
	var issue := _camp_issue(state, camp, DAY)
	if not issue.is_empty():
		return _error(issue)
	if camp.position != map.position:
		return _error("wrong_dig_site")
	var treasures: Dictionary = state.discoveries.get("treasures", {})
	var key := str(map.item_id)
	if treasures.has(key) or map.item_id in state.inventory:
		return _error("already_excavated")
	state.inventory[state.inventory.find(map.chart_id)] = map.item_id
	treasures[key] = {"position": map.position.duplicate(), "day": state.elapsed_days, "chart_id": map.chart_id}
	state.discoveries.treasures = treasures
	return _spend_day(state, {"ok": true, "code": "treasure_excavated", "position": map.position,
		"chart_id": map.chart_id, "item_id": map.item_id, "name": Catalog.OUTFITTER.data.items[map.item_id][0]})


static func _chart_cell(state: State, id: int) -> Array:
	var profile: Dictionary = Catalog.CAPTAIN_ATTRIBUTES.data.get(state.captain_id, {})
	return Catalog.plain(profile.get("sites", {}).get(str(id + 10), []))


static func _camp_issue(state: State, camp: Dictionary, ticks: int) -> String:
	var issue := Voyage.advance_issue(state, ticks)
	if not issue.is_empty():
		return issue
	return "landing_required" if camp.is_empty() else ""


static func _village_issue(state: State, camp: Dictionary, ticks: int) -> String:
	var issue := _camp_issue(state, camp, ticks)
	if not issue.is_empty():
		return issue
	return "village_required" if camp.village_id < 0 else ""


static func _spend_day(state: State, result: Dictionary) -> Dictionary:
	var elapsed := Voyage.advance_ticks(state, DAY)
	result.merge({"ticks": elapsed.ticks, "days_crossed": elapsed.days_crossed, "events": elapsed.events,
		"endurance": elapsed.status.endurance, "voyage_lost": elapsed.status.lost})
	return result


static func _valid_recipient(state: State, ship_idx: int) -> bool:
	return ship_idx == -1 or (ship_idx >= 0 and ship_idx < state.ships.size() and state.ships[ship_idx].hull > 0)


static func _barrel_room(state: State, kind: String, ship_idx: int) -> int:
	var room := 0
	for index in state.ships.size():
		var ship: Dictionary = state.ships[index]
		if ship.hull > 0 and (ship_idx == -1 or ship_idx == index):
			room += floori(Voyage.supply_room(ship, kind) / float(State.SUPPLY_SCALE))
	return room


static func _error(code: String) -> Dictionary:
	return {"ok": false, "code": code}
