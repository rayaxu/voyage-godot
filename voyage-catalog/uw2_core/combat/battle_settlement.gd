extends RefCounted

const Contacts := preload("res://fleet_contacts_catalog.gd")
const State := preload("res://uw2_core/world_state.gd")
const Fleet := preload("res://uw2_core/fleet_service.gd")
const Shipyard := preload("res://fleet_shipyard.gd")
const Diplomacy := preload("res://diplomacy.gd")
const Duel := preload("res://uw2_core/combat/deck_duel_engine.gd")

const DAMAGE_FIELDS := ["hull", "hull_max", "crew", "rudder_wear", "propulsion_wear", "morale"]


static func apply(state: State, start: Dictionary, outcome: Dictionary, vessels: Dictionary,
		player_ids: Array[String], enemy_ids: Array[String], choices: Dictionary,
		enemy_nation: int, gold: int, experience: Dictionary, rolls: Vector3i) -> Dictionary:
	if not _same_encounter(state, start):
		return _error("stale_battle")
	var draft := State.new()
	if not draft.from_dict(state.to_dict()):
		return _error("invalid_world")
	var report := outcome.merged({"ok": true, "code": "applied", "gold": 0, "piracy_fame": 0,
		"cargo": {}, "cargo_left": {}, "prizes": [], "lost_ship_ids": []})
	_apply_fleet_damage(draft, vessels, player_ids, report)
	var seized := 0
	if outcome.outcome == "win":
		var prizes := _award_prizes(draft, vessels, outcome.captured_ids, choices, report)
		if not prizes.ok:
			return prizes
		var item:=int(start.get("loot_item",255))
		var occupied:int=draft.inventory.size()+draft.flags.get("legacy_inventory",[]).size()
		var enemy:Dictionary=vessels[enemy_ids[0]]
		if outcome.reason!="enemy_withdrew" and Contacts.can_take_loot(occupied,
				item>=0 and item<Contacts.Outfitter.DATA.data.items.size(),128 if enemy.status=="sunk" else 0):
			draft.inventory.append(item)
			report["loot_item"]=item
		seized = mini(gold, State.CASH_CAP - draft.cash)
		report["gold"] = draft.credit_cash(seized + int(prizes.sales))
		_award_reputation(draft, enemy_nation, vessels[enemy_ids[0]], rolls, report)
	elif outcome.outcome == "loss":
		draft.flags.combat_defeat = outcome.reason
	for officer_id: String in experience:
		Duel.award_experience(draft, officer_id, experience[officer_id])
	_apply_enemy(draft, start.fleet_id, vessels, enemy_ids, seized)
	draft.flags.battle_sequence = int(start.sequence) + 1
	draft.flags.last_battle = report.duplicate(true)
	if not state.from_dict(draft.to_dict()):
		return _error("invalid_settlement")
	return report


static func _same_encounter(state: State, start: Dictionary) -> bool:
	if state.flags.get("battle_sequence", 0) != start.sequence or state.captain_id != start.captain_id \
		or state.nation_id != start.nation_id or state.flagship_id != start.flagship_id or state.ships != start.ships:
		return false
	if str(start.fleet_id).is_empty():
		return true
	return state.ai_fleets.get(start.fleet_id) == start.enemy_fleet and state.pending_encounter == start.pending


static func _apply_fleet_damage(state: State, vessels: Dictionary, player_ids: Array[String], report: Dictionary) -> void:
	for id: String in player_ids:
		var after: Dictionary = vessels[id]
		var ship := state.vessel(id)
		if after.status in ["sunk", "captured"]:
			state.ships.erase(ship)
			report.lost_ship_ids.append(id)
			continue
		for field: String in DAMAGE_FIELDS:
			ship[field] = after[field]
		ship.supplies.ammo = after.supplies.ammo
	if state.vessel(state.flagship_id).is_empty():
		state.flagship_id = ""
		for ship: Dictionary in state.ships:
			if state.flagship_id.is_empty() or ship.crew > 0:
				state.flagship_id = ship.id
			if ship.crew > 0:
				break
		var successor := state.vessel(state.flagship_id)
		if not successor.is_empty():
			state.ships.erase(successor)
			state.ships.push_front(successor)
	for officer: Dictionary in state.officers.values():
		if officer.role == "admiral":
			officer.vessel_id = state.flagship_id
		elif officer.role in State.ROLE_SLOTS and (state.vessel(officer.vessel_id).is_empty() \
			or (officer.role == "captain" and officer.vessel_id == state.flagship_id)):
			Fleet.assign_officer(state, officer.id, "reserve")


static func _award_prizes(state: State, vessels: Dictionary, captures: Array, choices: Dictionary, report: Dictionary) -> Dictionary:
	var sales := 0
	for id: String in captures:
		var ship: Dictionary = vessels[id]
		var choice: Dictionary = choices.get(id, {"action": "abandon"})
		var prize := {"origin_id": id, "action": choice.action}
		match choice.action:
			"recruit":
				var recruited := _recruit_prize(state, ship, choice)
				if not recruited.ok:
					return recruited
				prize["vessel_id"] = recruited.vessel_id
			"sell":
				prize["price"] = Shipyard.resale_value(ship.merged({"type": ship.model_id}))
				sales += int(prize.price)
		report.prizes.append(prize)
	for id: String in captures:
		_distribute_cargo(state, vessels[id].cargo, report)
	return {"ok": true, "sales": sales}


@warning_ignore("integer_division")
static func _recruit_prize(state: State, ship: Dictionary, choice: Dictionary) -> Dictionary:
	if state.ships.size() >= State.FLEET_LIMIT or state.next_ship_id >= State.MAX_SEQUENCE:
		return _error("fleet_full")
	var id := "vessel-%d" % state.next_ship_id
	var vessel := Fleet.make_ship(id, ship.model_id, {
		"name": ship.name if choice.name.is_empty() else choice.name, "hull": ship.hull, "hull_max": ship.hull_max,
		"crew": int(ship.crew) / 10, "crew_max": ship.crew_max, "hold": ship.hold, "guns": ship.guns,
		"gunports": ship.gunports, "gun_kind": ship.gun_kind, "material": ship.material,
		"rig": ship.rig, "supplies": ship.supplies,
	})
	vessel.merge({"watch": [25, 50, 25], "morale": 60, "rudder_wear": ship.rudder_wear,
		"propulsion_wear": ship.propulsion_wear, "figurehead": ship.figurehead}, true)
	state.ships.append(vessel)
	if not choice.captain_id.is_empty():
		var officer: Dictionary = state.officers.get(choice.captain_id, {})
		if officer.get("role") != "reserve" or not Fleet.assign_officer(state, choice.captain_id, "captain", id):
			return _error("prize_captain_unavailable")
	state.next_ship_id += 1
	return {"ok": true, "vessel_id": id}


static func _distribute_cargo(state: State, cargo: Dictionary, report: Dictionary) -> void:
	for key: String in cargo:
		var units: int = cargo[key]
		for ship: Dictionary in state.ships:
			if units == 0:
				break
			if not ship.cargo.has(key) and ship.cargo.size() >= State.MANIFEST_SLOTS:
				continue
			var load_units := mini(units, int(ship.hold) - State.occupied_hold(ship))
			if load_units > 0:
				ship.cargo[key] = int(ship.cargo.get(key, 0)) + load_units
				units -= load_units
				report.cargo[key] = int(report.cargo.get(key, 0)) + load_units
		if units > 0:
			report.cargo_left[key] = int(report.cargo_left.get(key, 0)) + units


@warning_ignore("integer_division")
static func _apply_enemy(state: State, fleet_id: String, vessels: Dictionary, enemy_ids: Array[String], seized: int) -> void:
	if fleet_id.is_empty():
		return
	var fleet: Dictionary = state.ai_fleets[fleet_id]
	var survivors: Array = []
	for index in fleet.ships.size():
		var original: Dictionary = fleet.ships[index]
		var id := str(original.get("id", "enemy-%d" % index))
		if id not in enemy_ids:
			continue
		var after: Dictionary = vessels[id]
		if after.status in ["sunk", "captured", "disabled"]:
			continue
		for field: String in DAMAGE_FIELDS:
			original[field] = after[field]
		original.ammo = int(after.supplies.ammo) / State.SUPPLY_SCALE
		if original.has("supplies"):
			original.supplies = after.supplies.duplicate(true)
		survivors.append(original)
	fleet.ships = survivors
	if seized > 0:
		# JP victory money may include a bonus beyond the actual purse.
		var remaining := maxi(0, fleet_gold(fleet) - seized)
		fleet["treasury"] = remaining / 100
		fleet["treasury_coins"] = remaining % 100
	if fleet.has("flagship_id") and not survivors.any(func(ship: Dictionary) -> bool: return ship.get("id") == fleet.flagship_id):
		fleet.erase("flagship_id")
	if survivors.is_empty():
		fleet.merge({"mode": "inactive", "port_id": -1, "dock_days": 0, "route": [], "route_step": 0}, true)
	fleet.cooldown_until = mini(state.elapsed_days + 1, State.MAX_DAYS)
	fleet.encounterable = fleet.mode == "at_sea" and int(fleet.cooldown_until) <= state.elapsed_days
	if state.pending_encounter.get("fleet_id") == fleet_id:
		state.pending_encounter.clear()


static func fleet_gold(fleet: Dictionary) -> int:
	return maxi(0, int(fleet.get("treasury", 0))) * 100 + clampi(int(fleet.get("treasury_coins", 0)), 0, 99)


@warning_ignore("integer_division")
static func _award_reputation(state: State, enemy: int, flagship: Dictionary, rolls: Vector3i, report: Dictionary) -> void:
	var flag := State.NEUTRAL if state.flags.get("pirate_colors", false) else state.nation_id
	var relation := maxi(0, int(state.relations[flag][enemy]) - 3 - rolls.x)
	state.relations[flag][enemy] = relation
	state.relations[enemy][flag] = relation
	var privateer := state.has_permit(flag,false)
	var classification := _privateer_class(flag, enemy, relation) if privateer else 0
	var level := int(flagship.captain.get("combat_level", 1))
	var multiplier: int = 3 if flag == State.NEUTRAL else [1, 1, 2, 3, 4, 1, 1][classification]
	var base := mini(level, 30) * mini(level, 15)
	var victory_factor := 1 if report.reason == "enemy_withdrew" else 3
	report.piracy_fame = mini(State.FAME_CAP - int(state.fame.piracy), 200 + victory_factor * base * multiplier)
	state.fame.piracy += int(report.piracy_fame)
	var weight: int = [30, 30, 10, 6, 3, 90, 60][classification]
	if State.Court._nation_valid(enemy) and enemy < state.nations.size():
		state.nations[enemy].standing = maxi(0, int(state.nations[enemy].standing) - (10 + rolls.y) * weight / 30)
	if State.Court._nation_valid(flag) and flag < state.nations.size():
		var change: int = -10 - rolls.z if flag == enemy else (5 + rolls.z) * int([1, 1, 2, 3, 4, -1, -1][classification])
		state.nations[flag].standing = clampi(int(state.nations[flag].standing) + change, 0, 200)
		if flag == enemy and state.nations[flag].standing <= 70:
			state.rank = 0
			if state.nations[flag].standing <= 40:
				state.flags.pirate_colors = true
	report["diplomacy"] = {"flag": flag, "enemy_nation": enemy, "relation": relation, "classification": classification}


static func _privateer_class(flag: int, enemy: int, relation: int) -> int:
	if int(Diplomacy.POLICIES[flag][enemy]) & 32:
		return 6
	if relation >= 60:
		return 5
	if enemy == Diplomacy.RIVALS[flag]:
		return 4
	if int(Diplomacy.POLICIES[enemy][flag]) & 16:
		return 3
	return 2 if relation <= 40 else 1


static func _error(code: String) -> Dictionary:
	return {"ok": false, "code": code}
