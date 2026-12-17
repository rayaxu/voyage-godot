extends RefCounted

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Fleet := preload("res://uw2_core/fleet_service.gd")
const Data := preload("res://uw2_core/story/campaign_catalog.gd")


static func matches(conditions: Array, state: State, progress: Dictionary, context: Dictionary) -> bool:
	for condition: Array in conditions:
		var actual: Variant = _read(condition[0], state, progress, context)
		var expected: Variant = _resolve(condition[2], state, progress, context)
		if not _compare(actual, condition[1], expected):
			return false
	return true


static func _compare(actual: Variant, operator: String, expected: Variant) -> bool:
	match operator:
		"eq": return actual == expected
		"ne": return actual != expected
		"in": return actual in expected
		"not_in": return actual not in expected
		"gte": return actual != null and expected != null and actual >= expected
		"lte": return actual != null and expected != null and actual <= expected
		"between": return actual != null and actual >= expected[0] and actual <= expected[1]
		"has_all": return expected.all(func(value: Variant) -> bool: return value in actual)
		"near":
			if not Catalog.sea_cell(actual) or not Catalog.sea_cell(expected):
				return false
			var longitude := absi(int(actual[0]) - int(expected[0]))
			var delta := Vector2i(mini(longitude, Catalog.WIDTH - longitude), int(actual[1]) - int(expected[1]))
			return delta.length_squared() <= 9
	return false


static func _read(key: String, state: State, progress: Dictionary, context: Dictionary) -> Variant:
	if context.has(key):
		return context[key]
	if key.begins_with("values."):
		return progress.values.get(key.trim_prefix("values."))
	if key.begins_with("flags."):
		return state.flags.get(key.trim_prefix("flags."))
	if key.begins_with("goods."):
		var total := 0
		for ship: Dictionary in state.ships:
			total += int(ship.cargo.get(key.trim_prefix("goods."), 0))
		return total
	if key.begins_with("roll."):
		var limit := maxi(1, key.trim_prefix("roll.").to_int())
		var seed_val := (int(state.rng.get("officers", 0)) ^ int(context.clock) ^ int(context.visit_id) ^ int(context.port)) & 0xffffffff
		return (((seed_val * 0x5D588B65 + 1) & 0xffffffff) >> 8) % limit
	if key in State.FAME_KINDS:
		return state.fame[key]
	match key:
		"cash": return state.cash
		"rank": return state.rank
		"inventory": return state.inventory
		"inventory_count": return state.inventory.size()
		"port_owner": return state.ports.get(str(context.port), {}).get("owner", -1)
		"allied_ports":
			var total := 0
			for port: Dictionary in state.ports.values():
				total += int(port.owner == state.nation_id)
			return total
	return null


static func _resolve(value: Variant, state: State, progress: Dictionary, context: Dictionary) -> Variant:
	if value is String and value.begins_with("$"):
		return _read(value.substr(1), state, progress, context)
	if not value is Dictionary:
		return value
	if value.has("port_name"):
		var port: Variant = _resolve(value.port_name, state, progress, context)
		return Catalog.PORTS.data[int(port)].name if Catalog.integer(port, 0, Catalog.PORT_COUNT - 1) else ""
	if value.has("sample"):
		var candidates: Array = value.sample.duplicate()
		candidates.erase(_resolve(value.get("exclude"), state, progress, context))
		if candidates.is_empty():
			return null
		var seed_val := (int(state.rng.get("officers", 0)) ^ int(progress.sequence) ^ int(context.day)) & 0xffffffff
		var random := (seed_val * 0x5D588B65 + 1) & 0xffffffff
		return candidates[((random >> 8) & 32767) % candidates.size()]
	if value.has("read"):
		var base: Variant = _resolve(value.read, state, progress, context)
		if not base is int and not base is float:
			return null
		var amount := floori(float(base) / maxf(1.0, float(value.get("divide", 1))))
		amount = amount * int(value.get("multiply", 1)) + int(value.get("add", 0))
		return clampi(amount, int(value.get("min", -State.CASH_CAP)), int(value.get("max", State.CASH_CAP)))
	return value


static func render_arguments(context: Dictionary, route: Dictionary, state: State, progress: Dictionary) -> void:
	for key: String in route.get("bind", {}):
		context[key] = _resolve(route.bind[key], state, progress, context)
	for category in ["names", "numbers"]:
		for token: String in route.get(category, {}):
			var value: Variant = _resolve(route[category][token], state, progress, context)
			if value != null:
				context[category][token] = value


## Only the campaign interpreter calls these commands, on a detached world.
static func apply(commands: Array, state: State, progress: Dictionary, context: Dictionary) -> bool:
	for command: Dictionary in commands:
		if not _apply(command, state, progress, context):
			return false
	return true


static func _apply(command: Dictionary, state: State, progress: Dictionary, context: Dictionary) -> bool:
	var value: Variant = _resolve(command.get("value"), state, progress, context)
	match command.op:
		"value":
			if value == null:
				return false
			progress.values[command.key] = value
		"flag":
			state.flags[command.key] = value
		"discovery":
			state.discoveries[command.key] = value
		"cash":
			if value == null or state.cash + int(value) < 0:
				return false
			if int(value) < 0:
				state.cash += int(value)
			else:
				state.credit_cash(int(value))
		"opening_credit":
			if not state.flags.get("opening_provisioned", false):
				state.credit_cash(int(value))
		"clear_opening_debt":
			if state.bank_balance == -1000:
				state.bank_balance = 0
				state.bank_counter_encoding = false
		"fame":
			state.fame[command.key] = clampi(int(state.fame[command.key]) + int(value), 0, State.FAME_CAP)
		"rank":
			state.rank = maxi(state.rank, int(value))
		"give_item":
			if not Catalog.integer(value, 0, Catalog.OUTFITTER.data.items.size() - 1):
				return false
			if value not in state.inventory:
				state.inventory.append(value)
		"take_item":
			state.inventory.erase(value)
		"take_goods":
			return _take_goods(state, str(command.key), int(value))
		"join":
			var person: Dictionary = state.officers.get(str(value), {})
			if person.is_empty():
				return false
			if person.role not in State.PLAYER_ROLES:
				person.role = "reserve"
				person.vessel_id = ""
				person.port = -1
				person.loyalty = maxi(40, person.loyalty)
		"leave":
			var person: Dictionary = state.officers.get(str(value), {})
			if person.is_empty() or person.role == "admiral":
				return false
			person.role = "story"
			person.vessel_id = ""
			person.port = int(context.port)
		"ready_flagship":
			var ship := state.vessel(state.flagship_id)
			if ship.is_empty():
				return false
			ship.crew = clampi(maxi(int(ship.crew), int(value)), 0, ship.crew_max)
			for kind in ["food", "water"]:
				var free := int(ship.hold) - State.occupied_hold(ship)
				ship.supplies[kind] = maxi(int(ship.supplies[kind]), mini(200, free * State.SUPPLY_SCALE))
		"replace_flagship":
			return _replace_flagship(state, str(value), command.profile)
		"battle":
			if Data.encounter(str(value)).is_empty():
				return false
			progress.pending = {"kind": "battle", "id": str(value)}
		"duel":
			if not state.officers.has(str(command.opponent)):
				return false
			progress.pending = {"kind": "duel", "id": str(value), "opponent": str(command.opponent),
				"rules": command.get("rules", {}), "port": context.port, "slot": context.slot}
		"clear_combat":
			progress.pending = {}
		"ending":
			progress.ending = {"kind": "story", "captain": state.captain_id, "code": Catalog.CAPTAINS.find(state.captain_id),
				"nation_id": state.nation_id, "chapter": str(value), "day": state.elapsed_days, "bgm_key": "ending"}
		_:
			return false
	return true


static func _replace_flagship(state: State, model: String, profile: Dictionary) -> bool:
	var old := state.vessel(state.flagship_id)
	if old.is_empty() or state.next_ship_id >= State.MAX_SEQUENCE:
		return false
	var id := "vessel-%d" % state.next_ship_id
	var ship := Fleet.make_ship(id, model, profile.merged({"cargo": old.cargo}, true))
	if not State._valid_ship(ship):
		return false
	ship.watch = old.watch.duplicate()
	for person: Dictionary in state.officers.values():
		if person.vessel_id == state.flagship_id:
			person.vessel_id = id
	state.ships.erase(old)
	state.ships.push_front(ship)
	state.flagship_id = id
	state.next_ship_id += 1
	return true


static func _take_goods(state: State, good: String, units: int) -> bool:
	for ship: Dictionary in state.ships:
		var stock := int(ship.cargo.get(good, 0))
		var transferred := mini(stock, units)
		if transferred == 0:
			continue
		units -= transferred
		if transferred == stock:
			ship.cargo.erase(good)
		else:
			ship.cargo[good] = stock - transferred
	return units == 0
