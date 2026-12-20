class_name UW2FleetService
extends RefCounted
const Regional = preload("res://regional_ships.gd")

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Shipyard := preload("res://shipyard.gd")
const LegacyYard := preload("res://fleet_shipyard.gd")
const Population := preload("res://recruit_population.gd")

const YARD_SLOT := 2
const TAVERN_SLOT := 1
const INN_SLOT := 4
const OFFICER_LIMIT := preload("res://recruit_roster.gd").MAX_OFFICERS
const RIGS := {"original": -1, "lateen": 5, "square": 4}
const DEFAULT_GUN := "demi_cannon"


static func ship_model(model_id: String) -> Dictionary:
	var row := Shipyard.native_shipyard_model(model_id)
	if row.is_empty():
		return {}
	var model: Dictionary = Catalog.plain(row)
	model.encounter = Catalog.plain(Catalog.ENCOUNTER_SHIPS.data.profiles.get(model.id, {}))
	return model


## Construction/second-hand quotes describe berths and gunports. Actual staff
## and installed guns are independent; a newly collected ship starts empty.
static func make_ship(id: String, model_id: String, profile: Dictionary = {}) -> Dictionary:
	var model := ship_model(model_id)
	if model.is_empty():
		return {}
	var hull := int(profile.get("hull", model.hull))
	return {
		"id": id, "model_id": str(model.id), "name": str(profile.get("name", model.name)),
		"hull": hull, "hull_max": int(profile.get("hull_max", hull)),
		"crew_max": int(profile.get("crew_max", model.crew)), "crew": int(profile.get("crew", 0)),
		"minimum_crew": int(model.minimum_crew), "gunports": int(profile.get("gunports", model.guns)),
		"guns": int(profile.get("guns", 0)), "hold": int(profile.get("hold", model.hold)),
		"gun_kind": str(profile.get("gun_kind", DEFAULT_GUN)), "material": str(profile.get("material", "teak")),
		"rig": str(profile.get("rig", "original")), "figurehead": -1, "rudder_wear": 0, "propulsion_wear": 0,
		"watch": LegacyYard.DEFAULT_WATCH.duplicate(), "cargo": profile.get("cargo", {}).duplicate(true),
		"supplies": {"water": 0, "food": 0, "materials": 0, "ammo": 0}.merged(profile.get("supplies", {}), true),
	}


static func construction_models(state: State, port_id: int) -> Array[String]:
	var port: Dictionary = state.ports.get(str(port_id), {})
	return [] if port.is_empty() else Shipyard.campaign_models(port_id, port.industry)


static func quote_construction(state: State, port_id: int, model_id: String, material := "teak") -> Dictionary:
	var port: Dictionary = state.ports.get(str(port_id), {})
	if port.is_empty() or (material not in Shipyard.campaign_materials(port.industry) and (model_id != "md_ship_22" or material != "ironclad")):
		return {}
	return Catalog.plain(Shipyard.campaign_quote(port_id, model_id, port.industry, material))


static func _ship_id(state: State) -> String:
	return "vessel-%d" % state.next_ship_id


static func order_ship(state: State, port_id: int, model_id: String, material := "teak", name := "") -> Dictionary:
	if not state.at_facility(port_id, YARD_SLOT):
		return {"ok": false, "code": "shipyard_required"}
	if state.ship_orders.has(str(port_id)):
		return {"ok": false, "code": "order_pending"}
	var quote := quote_construction(state, port_id, model_id, material)
	if quote.is_empty() or not _valid_name(name) or state.elapsed_days > State.MAX_DAYS - int(quote.days):
		return {"ok": false, "code": "invalid_order"}
	if quote.price > state.cash:
		return {"ok": false, "code": "funds", "price": quote.price}
	var vessel := _yard_ship(state, model_id, quote, name)
	var order := {"port_id": port_id, "ship": vessel, "price": quote.price,
		"ordered_day": state.elapsed_days, "ready_day": state.elapsed_days + int(quote.days), "days_left": quote.days}
	state.next_ship_id += 1
	state.cash -= int(quote.price)
	state.ship_orders[str(port_id)] = order
	return {"ok": true, "code": "ordered", "order": order.duplicate(true)}


static func _yard_ship(state: State, model_id: String, quote: Dictionary, name: String) -> Dictionary:
	return make_ship(_ship_id(state), model_id, {
		"name": quote.name if name.strip_edges().is_empty() else name.strip_edges(),
		"crew_max": quote.crew, "gunports": quote.guns, "hold": quote.hold,
		"hull": quote.hull, "material": quote.get("material", "teak"),
	})


static func collect_ship(state: State, port_id: int) -> Dictionary:
	if not state.at_facility(port_id, YARD_SLOT):
		return {"ok": false, "code": "shipyard_required"}
	var order: Dictionary = state.ship_orders.get(str(port_id), {})
	if order.is_empty() or order.days_left > 0:
		return {"ok": false, "code": "no_ready_ship"}
	if state.ships.size() >= State.FLEET_LIMIT:
		return {"ok": false, "code": "fleet_full"}
	var vessel: Dictionary = order.ship
	state.ship_orders.erase(str(port_id))
	_add_ship(state, vessel)
	return {"ok": true, "code": "collected", "ship": vessel.duplicate(true)}


static func _add_ship(state: State, ship: Dictionary) -> void:
	state.ships.append(ship)
	if state.flagship_id.is_empty():
		state.flagship_id = ship.id
		state.officers[state.admiral_id()].vessel_id = ship.id


## Prepare the native three-port stock cache when the clock accepts a yard visit.
static func prepare_used_yard(state: State, port_id: int) -> void:
	var index := _used_yard_index(state, port_id)
	if index >= 0:
		var stock: Dictionary = state.used_yards.pop_at(index)
		state.used_yards.push_front(stock)
		return
	var port: Dictionary = state.ports[str(port_id)]
	var pool := Shipyard.used_pool(port_id, port.industry, port.commerce)
	var lots: Array = []
	if port_id == 0 and state.captain_id == "joao" and not state.flags.get("departed", false) and int(port.industry) == Shipyard.campaign_industry(0):
		lots = [7, 18, 19, 13, 2]
	else:
		if not pool.local.is_empty():
			for _draw in 3:
				lots.append(pool.local[state.draw("yard", pool.local.size())])
		for _draw in 2:
			lots.append(pool.common[state.draw("yard", pool.common.size())])
		while lots.size() < 5:
			lots.append(-1)
	state.used_yards.push_front({"port_id": port_id, "lots": lots})
	if state.used_yards.size() > 3:
		state.used_yards.pop_back()


static func _used_yard_index(state: State, port_id: int) -> int:
	return state.used_yards.find_custom(func(yard: Dictionary) -> bool: return yard.port_id == port_id)


static func used_offer(state: State, port_id: int, lot: int) -> Dictionary:
	var index := _used_yard_index(state, port_id)
	if index < 0 or lot < 0 or lot >= 5:
		return {}
	return Catalog.plain(Shipyard.used_offer(state.used_yards[index].lots[lot]))


static func buy_used_ship(state: State, port_id: int, lot: int, name := "") -> Dictionary:
	if not state.at_facility(port_id, YARD_SLOT):
		return {"ok": false, "code": "shipyard_required"}
	var offer := used_offer(state, port_id, lot)
	if offer.is_empty() or not _valid_name(name):
		return {"ok": false, "code": "unavailable"}
	if state.ships.size() >= State.FLEET_LIMIT:
		return {"ok": false, "code": "fleet_full"}
	if state.cash < offer.price:
		return {"ok": false, "code": "funds", "price": offer.price}
	var vessel := _yard_ship(state, offer.id, offer, name)
	state.used_yards[_used_yard_index(state, port_id)].lots[lot] = -1
	state.next_ship_id += 1
	state.cash -= int(offer.price)
	_add_ship(state, vessel)
	return {"ok": true, "code": "bought_used", "price": offer.price, "ship": vessel.duplicate(true)}


static func _valid_name(name: String) -> bool:
	return name.strip_edges().length() <= 24 and not name.contains("\n") and not name.contains("\r")


static func sell_ship(state: State, port_id: int, ship_id: String, allow_loaded := false, successor_id := "") -> Dictionary:
	if not state.at_facility(port_id, YARD_SLOT):
		return {"ok": false, "code": "shipyard_required"}
	var ship := state.vessel(ship_id)
	if ship.is_empty():
		return {"ok": false, "code": "unknown_ship"}
	if not allow_loaded and (not ship.cargo.is_empty() or ship.supplies.values().any(func(amount: int) -> bool: return amount > 0)):
		return {"ok": false, "code": "loaded_ship"}
	var flagship_sale := ship_id == state.flagship_id
	if flagship_sale:
		var successor := state.vessel(successor_id)
		if successor_id == ship_id or successor.is_empty() or successor.hull <= 0:
			return {"ok": false, "code": "successor_required"}
	var gross := LegacyYard.resale_value({"type": ship.model_id, "hull": ship.hull, "hull_max": ship.hull_max,
		"crew": ship.crew, "crew_max": ship.crew_max, "guns": ship.guns})
	for person: Dictionary in state.officers.values():
		if flagship_sale and person.vessel_id == successor_id:
			_set_reserve(person)
		elif person.vessel_id == ship_id:
			if flagship_sale:
				person.vessel_id = successor_id
			else:
				_set_reserve(person)
	state.ships.erase(ship)
	if flagship_sale:
		state.flagship_id = successor_id
		var successor := state.vessel(successor_id)
		state.ships.erase(successor)
		state.ships.push_front(successor)
	return {"ok": true, "code": "sold_ship", "ship_id": ship_id, "gross": gross, "paid": state.credit_cash(gross)}


static func quote_refit(state: State, port_id: int, ship_id: String, service: String, first := 0, second := 0, detail := "") -> Dictionary:
	if not state.at_facility(port_id, YARD_SLOT):
		return {}
	var ship := state.vessel(ship_id)
	if ship.is_empty():
		return {}
	var quote := {"price": 0}
	match service:
		"layout":
			var layout := LegacyYard.refit_quote(ship.model_id, first, second)
			if layout.is_empty() or first < ship.crew or second < ship.guns or layout.hold < State.occupied_hold(ship):
				return {}
			quote = {"price": int(layout.price), "crew_max": first, "gunports": second, "hold": int(layout.hold)}
		"arm":
			if first < 0 or first > ship.gunports or not LegacyYard.CANNONS.has(detail):
				return {}
			if first == ship.guns and (first == 0 or detail == ship.gun_kind):
				return {}
			quote = {"price": first * int(LegacyYard.CANNONS[detail].price), "guns": first, "gun_kind": detail}
		"figurehead":
			var price := LegacyYard.figurehead_price(first)
			if price < 0 or first == ship.figurehead:
				return {}
			quote = {"price": price, "figurehead": first}
		"rig":
			var model := ship_model(ship.model_id)
			var native_index: int = model.native_index
			var fitting: Dictionary = Regional.fittings(ship.model_id) if native_index<0 else Catalog.WEATHER.data.fittings[native_index]
			if not RIGS.has(detail) or native_index >= 18 or fitting.get("oared",false) or detail == ship.rig:
				return {}
			if detail != "original" and int(RIGS[detail]) == int(fitting.wind_class):
				return {}
			quote = {"price": int(model.base_price_unit), "rig": detail}
		"repair":
			var price := LegacyYard.repair_price(int(ship.hull_max) - int(ship.hull), ship.rudder_wear, ship.propulsion_wear)
			if price == 0:
				return {}
			quote = {"price": price, "hull": ship.hull_max, "rudder_wear": 0, "propulsion_wear": 0}
		"rename":
			var name := detail.strip_edges()
			if name.is_empty() or not _valid_name(detail) or name == ship.name:
				return {}
			quote.name = name
		_:
			return {}
	return quote


static func refit(state: State, port_id: int, ship_id: String, service: String, first := 0, second := 0, detail := "") -> Dictionary:
	var quote := quote_refit(state, port_id, ship_id, service, first, second, detail)
	if quote.is_empty():
		return {"ok": false, "code": "invalid_refit"}
	if quote.price > state.cash:
		return {"ok": false, "code": "funds", "price": quote.price}
	state.cash -= int(quote.price)
	var updates := quote.duplicate()
	updates.erase("price")
	state.vessel(ship_id).merge(updates, true)
	return {"ok": true, "code": service, "price": quote.price, "ship": state.vessel(ship_id).duplicate(true)}


static func set_crew_watch(state: State, ship_id: String, navigation: int, lookout: int, battle: int) -> bool:
	var ship := state.vessel(ship_id)
	if ship.is_empty() or mini(navigation, mini(lookout, battle)) < 0 or maxi(navigation, maxi(lookout, battle)) > 100:
		return false
	if navigation + lookout + battle != 100:
		return false
	ship.watch = [navigation, lookout, battle]
	return true


@warning_ignore("integer_division")
static func crew_allocation(state: State, ship_id: String) -> Dictionary:
	var ship := state.vessel(ship_id)
	if ship.is_empty():
		return {}
	var navigation := int(ship.crew) * int(ship.watch[0]) / 100
	var lookout := int(ship.crew) * (int(ship.watch[0]) + int(ship.watch[1])) / 100 - navigation
	return {"navigation": navigation, "lookout": lookout, "battle": int(ship.crew) - navigation - lookout}


static func departure_readiness(state: State) -> Dictionary:
	if state.flagship_id.is_empty():
		return {"ok": false, "code": "no_flagship"}
	for ship: Dictionary in state.ships:
		if ship.hull <= 0:
			return {"ok": false, "code": "unseaworthy", "ship_id": ship.id}
		if ship.crew < ship.minimum_crew:
			return {"ok": false, "code": "minimum_crew", "ship_id": ship.id, "required": ship.minimum_crew}
		if crew_allocation(state, ship.id).navigation == 0:
			return {"ok": false, "code": "no_navigation_watch", "ship_id": ship.id}
	return {"ok": true, "code": "ready"}


@warning_ignore("integer_division")
static func hire_sailors(state: State, port_id: int, ship_id: String, count: int) -> Dictionary:
	if not state.at_facility(port_id, TAVERN_SLOT):
		return {"ok": false, "code": "tavern_required"}
	var ship := state.vessel(ship_id)
	var wage := int(state.ports[str(port_id)].commerce) / 20 + 5
	if ship.is_empty() or count <= 0 or count > mini(int(ship.crew_max) - int(ship.crew), state.cash / wage):
		return {"ok": false, "code": "limit", "price": wage}
	ship.crew += count
	state.cash -= count * wage
	return {"ok": true, "code": "hired_sailors", "crew": ship.crew, "paid": count * wage}


static func transfer_sailors(state: State, source_id: String, target_id: String, count: int) -> bool:
	var source := state.vessel(source_id)
	var target := state.vessel(target_id)
	if state.port_id < 0 or source_id == target_id or source.is_empty() or target.is_empty():
		return false
	if count <= 0 or count > source.crew or count > int(target.crew_max) - int(target.crew):
		return false
	source.crew -= count
	target.crew += count
	return true


static func _set_reserve(person: Dictionary) -> void:
	person.role = "reserve"
	person.vessel_id = ""


static func assign_officer(state: State, officer_id: String, role: String, ship_id := "") -> bool:
	var person: Dictionary = state.officers.get(officer_id, {})
	var post := "surveyor" if role == "navigator" else role
	if person.is_empty() or person.role not in State.PLAYER_ROLES or person.role == "admiral":
		return false
	if post == "reserve":
		_set_reserve(person)
		return true
	if post not in State.ROLE_SLOTS:
		return false
	var destination := state.flagship_id if ship_id.is_empty() else ship_id
	if state.vessel(destination).is_empty() or (post == "captain") == (destination == state.flagship_id):
		return false
	for current: Dictionary in state.officers.values():
		if current.id != officer_id and current.role == post and current.vessel_id == destination:
			_set_reserve(current)
			break
	person.role = post
	person.vessel_id = destination
	return true


static func _available_at(state: State, person: Dictionary, port_id: int, slot: int, tick: int) -> bool:
	if person.get("role") != "candidate" or person.port != port_id or person.get("facility") != slot:
		return false
	if state.elapsed_days < int(person.get("first_day", 0)) or state.elapsed_days > int(person.get("last_day", State.MAX_DAYS)):
		return false
	var opens := int(person.get("opens_tick", 0))
	var closes := int(person.get("closes_tick", State.TICKS_PER_DAY))
	return tick >= opens and tick < closes if opens <= closes else tick >= opens or tick < closes


static func officer_offers(state: State) -> Array[Dictionary]:
	var offers: Array[Dictionary] = []
	if not state.has_active_visit() or state.facility_visit.slot not in [TAVERN_SLOT, INN_SLOT]:
		return offers
	var visit := state.facility_visit
	for person: Dictionary in state.officers.values():
		if _available_at(state, person, visit.port_id, visit.slot, visit.entry_tick):
			offers.append(person.duplicate(true))
	return offers


static func _reply(person: Dictionary, officer_id: String, code: String, line: String, ok: bool) -> Dictionary:
	return {"ok": ok, "outcome": code, "officer_id": officer_id, "speaker": str(person.get("name", "航海士")),
		"portrait_id": str(person.get("portrait_id", "")), "message": line, "wage": int(person.get("wage", 0))}


static func _recruitment_block(state: State, person: Dictionary, officer_id: String) -> Dictionary:
	if person.get("role") in State.PLAYER_ROLES:
		return _reply(person, officer_id, "already_joined", "我已经在您的舰队效力了。", false)
	if not state.has_active_visit() or state.facility_visit.slot not in [TAVERN_SLOT, INN_SLOT]:
		return _reply(person, officer_id, "unavailable", "要谈入伙，请到我落脚的地方来。", false)
	var visit := state.facility_visit
	if not _available_at(state, person, visit.port_id, visit.slot, visit.entry_tick):
		return _reply(person, officer_id, "unavailable", "眼下我在别处，改日再谈吧。", false)
	if _player_officers(state).size() - 1 >= OFFICER_LIMIT:
		return _reply(person, officer_id, "full", "舰队的航海士名额已满，腾出空位后我们再谈。", false)
	if visit.slot == TAVERN_SLOT and person.loyalty <= 30:
		return _reply(person, officer_id, "affection", "我还不够了解您，不如先喝一杯聊聊？", false)
	var stats: Dictionary = state.officers[state.admiral_id()].stats
	if int(stats["航海等级"]) + int(stats["战斗等级"]) <= _officer_rank(person):
		return _reply(person, officer_id, "experience", "等您多积累些航海或海战经验，我再随您出海。", false)
	if state.cash < person.wage:
		return _reply(person, officer_id, "funds", "先备足首月薪金 %d 金币，我们再谈入伙。" % int(person.wage), false)
	return {}


static func quote_recruit(state: State, officer_id: String) -> Dictionary:
	var person: Dictionary = state.officers.get(officer_id, {})
	var block := _recruitment_block(state, person, officer_id)
	if not block.is_empty():
		return block
	return _reply(person, officer_id, "offered", "月薪 %d 金币的话，我愿意随您出海。" % int(person.wage), true)


static func recruit_officer(state: State, officer_id: String) -> Dictionary:
	var offer := quote_recruit(state, officer_id)
	if not offer.ok:
		return offer
	var person: Dictionary = state.officers[officer_id]
	_set_reserve(person)
	person.port = -1
	person.loyalty = mini(100, int(person.loyalty) + 10)
	return _reply(person, officer_id, "joined", "承蒙提督赏识，愿随您扬帆四海！", true)


static func treat_officer(state: State, officer_id: String) -> Dictionary:
	var person: Dictionary = state.officers.get(officer_id, {})
	var visit := state.facility_visit
	if not state.has_active_visit() or visit.slot != TAVERN_SLOT or not _available_at(state, person, visit.port_id, visit.slot, visit.entry_tick):
		return _reply(person, officer_id, "unavailable", "眼下不便饮酒，改日到酒馆再聊吧。", false)
	var port := visit.port_id
	var cost := int(Population.DRINK_QUOTES[port])
	if state.cash < cost:
		return _reply(person, officer_id, "funds", "一杯酒要 %d 金币，等您带足钱我们再喝。" % cost, false)
	var modifier: Dictionary = person.get("drink_bonus", {})
	state.cash -= cost
	person.loyalty = mini(100, int(person.loyalty) + int(modifier.get(state.captain_id, 6)))
	var reply := _reply(person, officer_id, "treated", "多谢款待！我愿意再听听您的航海计划。", true)
	reply.loyalty = person.loyalty
	reply.paid = cost
	return reply


static func _officer_rank(person: Dictionary) -> int:
	return int(person.stats.get("航海等级", 1)) + int(person.stats.get("战斗等级", 1))


@warning_ignore("integer_division")
static func officer_wage(person: Dictionary) -> int:
	return mini(200, 20 + 10 * (_officer_rank(person) * 17 / 80))


static func _player_officers(state: State) -> Array[Dictionary]:
	var people: Array[Dictionary] = []
	for person: Dictionary in state.officers.values():
		if person.role in State.PLAYER_ROLES:
			people.append(person)
	return people


static func officer_snapshot(state: State) -> Dictionary:
	var roster: Array[Dictionary] = []
	var people: Array[Dictionary] = []
	var vessels: Array[Dictionary] = []
	for ship: Dictionary in state.ships:
		var row := {"id": ship.id, "name": ship.name, "watch": ship.watch.duplicate(), "allocation": crew_allocation(state, ship.id), "posts": {}}
		for person: Dictionary in _player_officers(state):
			if person.vessel_id == ship.id:
				row.posts[person.role] = person.id
		vessels.append(row)
	for person: Dictionary in state.officers.values():
		var detail := person.duplicate(true)
		detail.salary = person.wage
		detail.rank = _officer_rank(person)
		detail.vessel_name = state.vessel(person.vessel_id).get("name", "")
		people.append(detail)
		if person.role in State.PLAYER_ROLES:
			roster.append(detail.duplicate(true))
	return {"people": people, "roster": roster, "ships": vessels, "offers": officer_offers(state)}


static func settle_payroll(state: State) -> Dictionary:
	var due := 0
	for person: Dictionary in _player_officers(state):
		due += int(person.wage)
	var paid := mini(state.cash, due)
	state.cash -= paid
	state.last_payroll = {"day": state.elapsed_days, "due": due, "paid": paid, "unpaid": due - paid}
	return state.last_payroll.duplicate()


static func advance_roster_month(state: State) -> void:
	var ids := state.officers.keys()
	ids.sort()
	for id: String in ids:
		var person: Dictionary = state.officers[id]
		if person.role == "candidate" and (int(person.flags) & 64) == 0 and state.draw("officers", 3) == 0:
			person.port = clampi(int(person.port) + state.draw("officers", 5) - 2, 0, 96)
