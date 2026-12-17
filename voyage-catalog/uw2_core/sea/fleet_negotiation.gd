class_name UW2FleetNegotiation
extends RefCounted

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Fleet := preload("res://uw2_core/fleet_service.gd")
const Economy := preload("res://uw2_core/economy_service.gd")
const AI := preload("res://uw2_core/fleet_ai.gd")
const Voyage := preload("res://uw2_core/sea/sea_voyage.gd")
const Commands := preload("res://uw2_core/sea/sea_commands.gd")

const Contacts := preload("res://fleet_contacts_catalog.gd")
const PEACEFUL := ["friendly", "neutral"]
const SUPPLY_PRICES := {"water": 5, "food": 20, "materials": 90, "ammo": 120}
const NEWS_RANGE := 24.0
const MAX_NEWS_PORTS := 3


static func options(state: State, fleet_id: String) -> Dictionary:
	var approach := _contact(state, fleet_id)
	if not approach.ok:
		return approach
	var fleet: Dictionary = state.ai_fleets[fleet_id]
	var attitude := Commands.fleet_attitude(state, fleet)
	var actions: Array[String] = []
	if attitude in PEACEFUL:
		actions.append_array(["greet", "trade_supply"])
	if fleet.get("tribute_day", -1) != state.elapsed_days:
		actions.append("demand_tribute")
	if state.vessel(state.flagship_id).crew > 0:
		actions.append("engage_battle")
	actions.append("withdraw")
	var result := {"ok": true, "code": "contact", "attitude": attitude, "actions": actions,
		"contact": Commands.inspection_report(state, fleet, Voyage.position(state)), "fleet_id": fleet_id}
	if attitude in PEACEFUL:
		result.supplies = _supply_reserves(fleet)
		result.prices_per_barrel = _supply_prices(state, fleet)
	return result


static func greet(state: State, fleet_id: String) -> Dictionary:
	var encounter := options(state, fleet_id)
	if not encounter.ok:
		return encounter
	if "greet" not in encounter.actions:
		return _error("fleet_unwilling")
	var destination: int = encounter.contact.target_port
	var ports := _news_ports(state, destination)
	var markets: Array[Dictionary] = []
	for port: Dictionary in ports:
		var prices: Array[Dictionary] = []
		for good_id in Catalog.GOODS_COUNT:
			var buy := Economy.unit_price(state, port.id, good_id, true)
			var sell := Economy.unit_price(state, port.id, good_id, false)
			if buy > 0 or sell > 0:
				prices.append({"good_id": good_id, "name": Catalog.MARKETS.data.names[good_id], "buy": buy, "sell": sell})
		markets.append(port.merged({"prices": prices}))
	return {"ok": true, "code": "greeted", "attitude": encounter.attitude, "fleet_id": fleet_id,
		"commander_id": encounter.contact.commander_id, "commander_name": encounter.contact.commander_name,
		"intent": encounter.contact.intent, "target_port": destination, "target_port_name": encounter.contact.target_port_name,
		"markets": markets}


static func _news_ports(state: State, destination: int) -> Array:
	var origin := Voyage.position(state)
	var nearby: Array[Dictionary] = []
	for site: Dictionary in Catalog.PORTS.data:
		var id := int(site.id)
		if id >= Catalog.PORT_COUNT or not Voyage.site_available(state, site):
			continue
		var target := Vector2(site.x, site.y)
		var distance := Voyage.delta(origin, target).length()
		if id == destination or distance <= NEWS_RANGE:
			nearby.append({"id": id, "name": site.name, "distance_tiles": distance, "destination": id == destination})
	nearby.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		if first.destination != second.destination:
			return first.destination
		return first.id < second.id if first.distance_tiles == second.distance_tiles else first.distance_tiles < second.distance_tiles
	)
	return nearby.slice(0, MAX_NEWS_PORTS)


## Requests and reserves use M1 supply points. Payment is quoted per barrel.
static func trade_supply(state: State, fleet_id: String, request: Dictionary = {"water": 20, "food": 20}, ship_idx := -1) -> Dictionary:
	var approach := _contact(state, fleet_id)
	if not approach.ok:
		return approach
	var fleet: Dictionary = state.ai_fleets[fleet_id]
	if Commands.fleet_attitude(state, fleet) not in PEACEFUL:
		return _error("fleet_unwilling")
	if request.is_empty() or ship_idx < -1 or ship_idx >= state.ships.size() or (ship_idx >= 0 and state.ships[ship_idx].hull <= 0):
		return _error("invalid_request")
	var available := _supply_reserves(fleet)
	var prices := _supply_prices(state, fleet)
	var planned := state.ships.duplicate(true)
	var cost := 0
	var received := {}
	for kind: Variant in request:
		if kind not in State.SUPPLY_KINDS or not Catalog.integer(request[kind], 1, State.FLEET_LIMIT * 2000 * State.SUPPLY_SCALE):
			return _error("invalid_request")
	for kind: String in State.SUPPLY_KINDS:
		if not request.has(kind):
			continue
		var quantity := int(request[kind])
		if quantity > int(available[kind]):
			return {"ok": false, "code": "fleet_supply_limit", "kind": kind, "available": available[kind]}
		var loaded := Voyage.load_supply(planned, kind, quantity, ship_idx)
		if loaded < quantity:
			return {"ok": false, "code": "hold_capacity", "kind": kind, "available": loaded}
		available[kind] -= quantity
		received[kind] = quantity
		cost += ceili(quantity / float(State.SUPPLY_SCALE)) * int(prices[kind])
	if cost > state.cash:
		return {"ok": false, "code": "funds", "price": cost}
	for index in planned.size():
		state.ships[index].supplies = planned[index].supplies
	fleet.sea_supplies = available
	state.cash -= cost
	_set_gold(fleet, _gold(fleet) + cost)
	return {"ok": true, "code": "supplies_traded", "fleet_id": fleet_id, "paid": cost, "received": received,
		"fleet_reserves": available.duplicate(), "endurance": Voyage.endurance(state)}


static func _supply_reserves(fleet: Dictionary) -> Dictionary:
	if fleet.has("sea_supplies"):
		return fleet.sea_supplies.duplicate()
	var crew := 0
	var guns := 0
	var count := 0
	for ship: Dictionary in fleet.ships:
		if int(ship.get("hull", 0)) > 0:
			crew += int(ship.get("crew", 0))
			guns += int(ship.get("guns", 0))
			count += 1
	return {"water": 2 * crew, "food": 2 * crew, "materials": 30 * count, "ammo": 5 * guns}


static func _supply_prices(state: State, fleet: Dictionary) -> Dictionary:
	var prices := SUPPLY_PRICES.duplicate()
	var port: Dictionary = state.ports.get(str(fleet.target_port), {})
	if not port.is_empty():
		for kind: String in ["food", "materials", "ammo"]:
			var group := 9 if kind == "materials" else 2
			prices[kind] = maxi(1, floori(int(prices[kind]) * int(port.price_indices[group]) / 100.0))
	return prices


static func demand_tribute(state: State, fleet_id: String) -> Dictionary:
	var approach := _contact(state, fleet_id)
	if not approach.ok:
		return approach
	var fleet: Dictionary = state.ai_fleets[fleet_id]
	if fleet.get("tribute_day", -1) == state.elapsed_days:
		return _error("tribute_already_demanded")
	var strength := _relative_strength(state, fleet)
	var captain := Voyage.admiral(state)
	var charm := Voyage.ability(captain, "魅力")
	var reputation := minf(20.0, float(state.fame.piracy) / 1000.0)
	var chance := clampi(roundi(45.0 + 50.0 * strength + (charm - 50) / 3.0 + reputation), 5, 95)
	var surrendered := Voyage.roll(state, "negotiation", 100) < chance
	fleet.tribute_day = state.elapsed_days
	var relation := _anger_fleet(state, fleet.nation, 5 if surrendered else 8)
	var paid := 0
	var fame := 0
	if surrendered:
		var treasury := _gold(fleet)
		var tribute := mini(treasury, maxi(100, roundi(treasury * (0.20 + maxf(0.0, strength) * 0.20))))
		paid = state.credit_cash(tribute)
		_set_gold(fleet, treasury - paid)
		fame = mini(State.FAME_CAP - int(state.fame.piracy), 10 + floori(paid / 100.0))
		state.fame.piracy += fame
		_release_contact(state, fleet_id)
	return {"ok": true, "code": "tribute_paid" if surrendered else "tribute_refused", "fleet_id": fleet_id,
		"surrendered": surrendered, "chance": chance, "tribute": paid, "piracy_fame_gained": fame, "relation": relation}


static func _gold(fleet: Dictionary) -> int:
	return maxi(0, int(fleet.get("treasury", 0))) * 100 + int(fleet.get("treasury_coins", 0))


@warning_ignore("integer_division")
static func _set_gold(fleet: Dictionary, coins: int) -> void:
	fleet.treasury = coins / 100
	fleet.treasury_coins = coins % 100


static func _anger_fleet(state: State, opponent: int, penalty: int) -> int:
	var flag := State.NEUTRAL if state.flags.get("pirate_colors", false) else state.nation_id
	if opponent == flag:
		if opponent < State.NATION_COUNT:
			var nation: Dictionary = state.nations[opponent]
			nation.standing = maxi(0, int(nation.standing) - penalty)
		return int(state.relations[flag][opponent])
	var relation := maxi(0, int(state.relations[flag][opponent]) - penalty)
	state.relations[flag][opponent] = relation
	state.relations[opponent][flag] = relation
	return relation


static func _relative_strength(state: State, fleet: Dictionary) -> float:
	var ours := 0.0
	var theirs := 0.0
	for ship: Dictionary in state.ships:
		if ship.hull > 0 and ship.crew > 0:
			var battery := mini(ship.guns, floori(float(ship.supplies.ammo) / State.SUPPLY_SCALE))
			var watch := int(Fleet.crew_allocation(state, ship.id).battle)
			ours += float(ship.hull) + ship.crew * 0.5 + watch * 0.5 + 2.0 * battery
	for ship: Dictionary in fleet.ships:
		if int(ship.get("hull", 0)) > 0 and int(ship.get("crew", 0)) > 0:
			var battery := mini(ship.get("guns", 0), ship.get("ammo", 0))
			theirs += float(ship.hull) + ship.crew * 0.65 + 2.0 * battery
	return (ours - theirs) / maxf(1.0, ours + theirs)


static func withdraw(state: State, fleet_id: String) -> Dictionary:
	var approach := _contact(state, fleet_id)
	if not approach.ok:
		return approach
	var fleet: Dictionary = state.ai_fleets[fleet_id]
	var chance := 100
	if Commands.fleet_attitude(state, fleet) not in PEACEFUL:
		var stamp := state.elapsed_days * State.TICKS_PER_DAY + state.tick
		if fleet.get("withdraw_tick", -1) == stamp:
			return _error("withdraw_already_attempted")
		fleet.withdraw_tick = stamp
		var navigation := Voyage.ability(Voyage.admiral(state), "航海术")
		var speed := Voyage.speed_at_heading(state, Voyage.heading(state))
		chance = clampi(roundi(30.0 + (navigation - 50) * 0.5 + speed * 2.0 + _relative_strength(state, fleet) * 15.0), 5, 95)
	var escaped := chance == 100 or Voyage.roll(state, "negotiation", 100) < chance
	if escaped:
		_release_contact(state, fleet_id)
	return {"ok": true, "code": "withdrew" if escaped else "withdrawal_blocked", "fleet_id": fleet_id,
		"escaped": escaped, "chance": chance}


static func _contact(state: State, fleet_id: String) -> Dictionary:
	var issue := Voyage.action_issue(state)
	if not issue.is_empty():
		return _error(issue)
	if not Voyage.landing(state).is_empty():
		return _error("return_from_shore")
	return AI.interact(state, fleet_id, "hail")


static func _release_contact(state: State, fleet_id: String) -> void:
	if AI.interact(state, fleet_id, "engage").ok:
		AI.release_encounter(state, fleet_id)


## Persist the handoff in M1's encounter slot until the combat consumer releases it.
static func engage_battle(state: State, fleet_id: String) -> Dictionary:
	var approach := _contact(state, fleet_id)
	if not approach.ok:
		return approach
	var flagship := state.vessel(state.flagship_id)
	if int(flagship.crew) == 0:
		return _error("flagship_uncrewed")
	var fleet: Dictionary = state.ai_fleets[fleet_id]
	var opponents: Array[Dictionary] = []
	for ship: Dictionary in fleet.ships:
		opponents.append(_opponent_ship(ship))
	if opponents.is_empty() or opponents[0].hull <= 0 or opponents[0].crew <= 0:
		return _error("opponent_unseaworthy")
	var begin := AI.interact(state, fleet_id, "engage")
	if not begin.ok:
		return begin
	var battle: Dictionary = Catalog.plain(_build_battle(state, fleet, flagship, opponents))
	state.pending_encounter.phase = "battle"
	state.pending_encounter.battle = battle.duplicate(true)
	return {"ok": true, "code": "battle_ready", "fleet_id": fleet_id, "battle": battle}


static func battle_snapshot(state: State) -> Dictionary:
	var battle: Dictionary = state.pending_encounter.get("battle", {})
	return battle.duplicate(true)


static func _opponent_ship(ship: Dictionary) -> Dictionary:
	var model := Fleet.ship_model(ship.model_id)
	var hull := int(ship.get("hull", model.hull))
	var crew := int(ship.get("crew", model.crew))
	var guns := int(ship.get("guns", 0))
	var ammo := int(ship.get("ammo", guns))
	return Fleet.make_ship(ship.id, ship.model_id, {"hull": hull, "hull_max": int(ship.get("hull_max", hull)),
		"crew": crew, "crew_max": maxi(crew, model.crew), "guns": guns, "gunports": maxi(guns, model.guns),
		"supplies": {"ammo": ammo * State.SUPPLY_SCALE}})


static func _build_battle(state: State, fleet: Dictionary, flagship: Dictionary, opponents: Array[Dictionary]) -> Dictionary:
	var captain := Voyage.admiral(state)
	var commander: Dictionary = state.officers[fleet.commander_id]
	var own_ships: Array[Dictionary] = []
	var own_escorts: Array[Dictionary] = []
	var enemy_ships: Array[Dictionary] = []
	var enemy_escorts: Array[Dictionary] = []
	var officers: Array[Dictionary] = []
	for ship: Dictionary in state.ships:
		var snapshot := _combat_ship(ship, Voyage.skipper(state, ship).get("id", state.admiral_id()))
		own_ships.append(snapshot)
		if ship.id != state.flagship_id and ship.hull > 0 and ship.crew > 0:
			own_escorts.append(snapshot)
	for index in opponents.size():
		var ship := opponents[index]
		var snapshot := _combat_ship(ship, fleet.commander_id if index == 0 else "")
		enemy_ships.append(snapshot)
		if index > 0 and ship.hull > 0 and ship.crew > 0:
			enemy_escorts.append(snapshot)
	for person: Dictionary in state.officers.values():
		if person.role in State.PLAYER_ROLES:
			officers.append(person.duplicate(true))
	officers.sort_custom(func(first: Dictionary, second: Dictionary) -> bool: return first.id < second.id)
	var flagship_snapshot := _combat_ship(flagship, state.admiral_id())
	var combat := Voyage.ability(commander, "战斗等级", 1)
	var weapon := int(state.flags.get("equipped_weapon", -1))
	var armor := int(state.flags.get("equipped_armor", -1))
	return {"schema_version": 1, "mode": "fleet", "objective": "flagship", "fleet_id": fleet.id,
		"day": state.elapsed_days, "tick": state.tick, "start_clock": state.tick, "position": state.position.duplicate(),
		"heading": Voyage.heading(state), "wind": Voyage.wind_at(state), "attitude": Commands.fleet_attitude(state, fleet),
		"player": flagship_snapshot, "player_escorts": own_escorts, "enemy": enemy_ships[0], "enemy_escorts": enemy_escorts,
		"player_fleet": {"nation": state.nation_id, "pirate_colors": state.flags.get("pirate_colors", false),
			"flagship_id": state.flagship_id, "commander_id": state.admiral_id(), "ships": own_ships, "officers": officers},
		"opponent_fleet": {"id": fleet.id, "name": fleet.name, "nation": fleet.nation, "position": fleet.position.duplicate(),
			"flagship_id": opponents[0].id, "commander_id": commander.id, "commander": commander.duplicate(true),
			"target_port": fleet.target_port, "gold": _gold(fleet), "supply_reserves": _supply_reserves(fleet), "ships": enemy_ships},
		"duel_variant": "generic", "duel_seed": Voyage.roll(state, "negotiation", 0x8000), "duel_combat_level": combat,
		"duel_attributes": _duel_stats(captain, weapon, armor), "duel_enemy": _duel_stats(commander),
		"equipped_weapon": str(Catalog.OUTFITTER.data.items[weapon][0]) if weapon in range(Catalog.OUTFITTER.data.items.size()) else "",
		"gold": Contacts.victory_gold(int(fleet.get("treasury",0))), "piracy_fame": 200 + mini(combat, 30) * mini(combat, 15)}


static func _combat_ship(ship: Dictionary, commander_id: String) -> Dictionary:
	var result := ship.duplicate(true)
	var model := Fleet.ship_model(ship.model_id)
	var fitting: Dictionary = Catalog.WEATHER.data.fittings[model.native_index]
	var thrust := int(fitting.propulsion) - int(ship.propulsion_wear)
	result.merge({"type": ship.model_id, "commander_id": commander_id, "movement": clampi(floori(thrust / 30.0) + 1, 1, 3),
		"ammo": floori(float(ship.supplies.ammo) / State.SUPPLY_SCALE), "water_tenths": ship.supplies.water,
		"food_tenths": ship.supplies.food, "materials_tenths": ship.supplies.materials})
	return result


static func _duel_stats(officer: Dictionary, weapon := -1, armor := -1) -> Dictionary:
	var items: Array = Catalog.OUTFITTER.data.items
	var attack: Array = items[weapon] if weapon in range(items.size()) else []
	var defense: Array = items[armor] if armor in range(items.size()) else []
	return {"strength": Voyage.ability(officer, "剑术"), "fencing": Voyage.ability(officer, "战斗等级", 1),
		"weapon": int(attack[3]) if not attack.is_empty() else 0,
		"family": int(attack[2]) if not attack.is_empty() else 0,
		"armor": int(defense[3]) if not defense.is_empty() else 0}


static func _error(code: String) -> Dictionary:
	return {"ok": false, "code": code}
