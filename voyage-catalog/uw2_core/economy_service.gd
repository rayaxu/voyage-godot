class_name UW2EconomyService
extends RefCounted

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const LegacyEconomy := preload("res://economy.gd")

const MARKET_SLOT := 0
const YARD_SLOT := 2
const BANK_SLOT := 8
const MAX_INVESTMENT := 50_000
const DEVELOPMENT_COST := 300
const DEVELOPMENT_CAP := 1000
const MAJORITY := 75
const MAX_HAGGLE := 20


static func market_definition(port_id: int, good: int) -> Dictionary:
	if not _valid_good(good) or port_id < 0 or port_id >= Catalog.PORT_COUNT:
		return {}
	var row: Dictionary = Catalog.MARKETS.data.ports[port_id]
	var offer: Array = Catalog.MARKET_REQUIREMENTS.data[port_id].get(str(good), [])
	var rules: Dictionary = Catalog.MARKET_RULES.data.ports[port_id]
	return {
		"id": good, "name": Catalog.MARKETS.data.names[good], "group": int(Catalog.MARKET_RULES.data.groups[good]),
		"opening_buy": int(row.buy[good]), "opening_sell": int(row.sell[good]),
		"minimum_commerce": -1 if offer.is_empty() else int(offer[0]), "specialty": int(rules.special) == good,
	}


static func _valid_good(good: int) -> bool:
	return good >= 0 and good < Catalog.GOODS_COUNT


static func _tax_exempt(state: State, port: Dictionary) -> bool:
	return int(port.owner) < State.NATION_COUNT and 35 + int(port.owner) in state.inventory


@warning_ignore("integer_division")
static func _base_price(port_id: int, port: Dictionary, good: int, buying: bool, rate: int, tax_exempt: bool) -> int:
	var rules: Dictionary = Catalog.MARKET_RULES.data.ports[port_id]
	if buying:
		var offer: Array = rules.offers.get(str(good), [])
		if offer.is_empty() or port.commerce < offer[0] or (int(rules.special) == good and rate >= 140):
			return 0
		var net := int(offer[1]) * rate / 100
		return net if tax_exempt else net * 12 / 10
	if int(rules.special) == good:
		return int(rules.special_base) * rate / 200
	return int(rules.sales[good]) * rate / 100


static func _bargain_key(good: int, buying: bool) -> String:
	return "%d/%s" % [good, "buy" if buying else "sell"]


static func _bargains(state: State) -> Dictionary:
	var records: Variant = state.facility_visit.context.get("haggles", {})
	return records if records is Dictionary else {}


static func _adjustment(state: State, port_id: int, good: int, buying: bool) -> int:
	if not state.at_facility(port_id, MARKET_SLOT):
		return 0
	var record: Variant = _bargains(state).get(_bargain_key(good, buying))
	if record is Dictionary and Catalog.integer(record.get("adjustment"), -MAX_HAGGLE, MAX_HAGGLE):
		return int(record.adjustment)
	return 0


@warning_ignore("integer_division")
static func _price_at(state: State, port_id: int, good: int, buying: bool, rate: int) -> int:
	var port: Dictionary = state.ports[str(port_id)]
	var base := _base_price(port_id, port, good, buying, rate, _tax_exempt(state, port))
	if base == 0:
		return 0
	return maxi(1, base * (100 + _adjustment(state, port_id, good, buying)) / 100)


static func unit_price(state: State, port_id: int, good: int, buying: bool) -> int:
	if not _valid_good(good) or not state.ports.has(str(port_id)):
		return 0
	var group := int(Catalog.MARKET_RULES.data.groups[good])
	return _price_at(state, port_id, good, buying, state.ports[str(port_id)].price_indices[group])


@warning_ignore("integer_division")
static func haggle(state: State, port_id: int, good: int, buying: bool, percent := 10) -> Dictionary:
	var old_price := unit_price(state, port_id, good, buying)
	if not state.at_facility(port_id, MARKET_SLOT):
		return {"ok": false, "code": "market_required"}
	if percent < 1 or percent > MAX_HAGGLE or old_price <= 0:
		return {"ok": false, "code": "invalid_offer"}
	var key := _bargain_key(good, buying)
	var bargains := _bargains(state)
	if bargains.has(key):
		return {"ok": false, "code": "already_negotiated", "price": old_price}
	var negotiator: Dictionary = state.officers[state.admiral_id()]
	for person: Dictionary in state.officers.values():
		if person.role == "accountant":
			negotiator = person
			break
	var stats: Dictionary = negotiator.stats
	var skill := (int(stats.get("知识", 0)) + int(stats.get("魅力", 0))) / 2
	var chance := clampi(20 + skill - 3 * percent, 5, 95)
	var accepted := state.draw("haggle", 100) < chance
	var adjustment := percent * (-1 if buying else 1) if accepted else 0
	bargains[key] = {"adjustment": adjustment, "accepted": accepted, "officer_id": negotiator.id}
	state.facility_visit.context.haggles = bargains
	return {
		"ok": accepted, "code": "accepted" if accepted else "declined", "officer_id": negotiator.id,
		"before": old_price, "price": unit_price(state, port_id, good, buying), "adjustment": adjustment,
	}


static func quote_trade(state: State, port_id: int, good: int, buying: bool, quantity: int, ship_id := "") -> Dictionary:
	if not state.at_facility(port_id, MARKET_SLOT):
		return {"ok": false, "code": "market_required", "units": 0}
	if not _valid_good(good) or quantity <= 0 or (not ship_id.is_empty() and state.vessel(ship_id).is_empty()):
		return {"ok": false, "code": "invalid_order", "units": 0}
	var rates: Array = state.ports[str(port_id)].price_indices.duplicate()
	return _plan_trade(state, port_id, good, buying, quantity, ship_id, state.cash, rates)


@warning_ignore("integer_division")
static func _plan_trade(state: State, port_id: int, good: int, buying: bool, quantity: int, ship_id: String, cash: int, rates: Array) -> Dictionary:
	var plan := {"ok": false, "code": "limit", "units": 0, "gross": 0, "lots": [], "cash_after": cash, "rates_after": rates}
	var group := int(Catalog.MARKET_RULES.data.groups[good])
	var key := str(good)
	var commerce: int = state.ports[str(port_id)].commerce
	for ship: Dictionary in state.ships:
		if not ship_id.is_empty() and ship.id != ship_id:
			continue
		var price := _price_at(state, port_id, good, buying, rates[group])
		if price <= 0:
			break
		var available: int = ship.cargo.get(key, 0)
		if buying:
			# MD's vessel selector requires an empty manifest slot even for topping up a lot.
			if ship.cargo.size() >= State.MANIFEST_SLOTS or (ship.id != state.flagship_id and ship.crew == 0):
				continue
			available = mini(int(ship.hold) - State.occupied_hold(ship), int(plan.cash_after) / price)
		var units := mini(available, quantity - int(plan.units))
		if units <= 0:
			continue
		var value := units * price
		plan.lots.append({"ship_id": ship.id, "units": units, "price": price})
		plan.units += units
		plan.gross += value
		plan.cash_after = int(plan.cash_after) - value if buying else mini(State.CASH_CAP, int(plan.cash_after) + value)
		_record_trade_effect(state, port_id, good, buying, units, price, commerce, group, rates)
		if plan.units == quantity:
			break
	plan.ok = plan.units == quantity
	plan.code = "quoted" if plan.ok else "limit"
	plan.paid = absi(int(plan.cash_after) - cash)
	return plan


@warning_ignore("integer_division")
static func _record_trade_effect(state: State, port_id: int, good: int, buying: bool, units: int, price: int, commerce: int, group: int, rates: Array) -> void:
	var direction := 1 if buying else -1
	var value := units * price
	rates[group] = clampi(int(rates[group]) + direction * mini(10, value / (commerce + 500)), 50, 150)
	if not buying:
		value = units * _price_at(state, port_id, good, false, rates[group])
	var delta := direction * mini(3, value / 1000)
	for index in rates.size():
		rates[index] = clampi(int(rates[index]) + delta, 50, 150)


static func _commit_lots(state: State, good: int, buying: bool, lots: Array) -> void:
	var key := str(good)
	for lot: Dictionary in lots:
		var cargo: Dictionary = state.vessel(lot.ship_id).cargo
		var units := int(cargo.get(key, 0)) + int(lot.units) * (1 if buying else -1)
		if units == 0:
			cargo.erase(key)
		else:
			cargo[key] = units


static func _trade(state: State, port_id: int, good: int, buying: bool, quantity: int, ship_id: String) -> Dictionary:
	var plan := quote_trade(state, port_id, good, buying, quantity, ship_id)
	if not plan.ok:
		return plan
	_commit_lots(state, good, buying, plan.lots)
	state.ports[str(port_id)].price_indices = plan.rates_after.duplicate()
	state.cash = plan.cash_after
	plan.code = "bought" if buying else "sold"
	return plan


static func buy(state: State, port_id: int, good: int, quantity: int, ship_id := "") -> Dictionary:
	return _trade(state, port_id, good, true, quantity, ship_id)


static func sell(state: State, port_id: int, good: int, quantity: int, ship_id := "") -> Dictionary:
	return _trade(state, port_id, good, false, quantity, ship_id)


static func quote_sell_all(state: State, port_id: int) -> Dictionary:
	if not state.at_facility(port_id, MARKET_SLOT):
		return {"ok": false, "code": "market_required", "units": 0}
	var rates: Array = state.ports[str(port_id)].price_indices.duplicate()
	var orders := {"ok": false, "code": "empty_hold", "units": 0, "gross": 0, "items": [], "cash_after": state.cash}
	for good in Catalog.GOODS_COUNT:
		var total := 0
		for ship: Dictionary in state.ships:
			total += int(ship.cargo.get(str(good), 0))
		if total == 0:
			continue
		var plan := _plan_trade(state, port_id, good, false, total, "", orders.cash_after, rates)
		if not plan.ok:
			return {"ok": false, "code": "cannot_quote_all", "good": good, "units": 0}
		orders.items.append({"good": good, "units": plan.units, "lots": plan.lots, "gross": plan.gross, "paid": plan.paid})
		orders.units += int(plan.units)
		orders.gross += int(plan.gross)
		orders.cash_after = plan.cash_after
	orders.paid = int(orders.cash_after) - state.cash
	orders.rates_after = rates
	if orders.units > 0:
		orders.ok = true
		orders.code = "quoted"
	return orders


static func sell_all_cargo(state: State, port_id: int) -> Dictionary:
	var orders := quote_sell_all(state, port_id)
	if not orders.ok:
		return orders
	for item: Dictionary in orders.items:
		_commit_lots(state, item.good, false, item.lots)
	state.ports[str(port_id)].price_indices = orders.rates_after.duplicate()
	state.cash = orders.cash_after
	orders.code = "sold_all"
	return orders


@warning_ignore("integer_division")
static func invest(state: State, port_id: int, sector: String, amount: int) -> Dictionary:
	if sector not in ["commerce", "industry"]:
		return {"ok": false, "code": "invalid_sector"}
	var slot := MARKET_SLOT if sector == "commerce" else YARD_SLOT
	if not state.at_facility(port_id, slot):
		return {"ok": false, "code": "counter_required"}
	var port: Dictionary = state.ports[str(port_id)]
	var key := sector + "_pending"
	if port.protected:
		return {"ok": false, "code": "protected_port", "limit": 0}
	var limit := mini(state.cash, MAX_INVESTMENT - int(port[key]))
	if amount <= 0 or amount > limit:
		return {"ok": false, "code": "limit", "limit": limit}
	var influence := mini(amount / int(port[sector]), 100 - int(port.shares[state.nation_id]))
	_apply_influence(port.shares, state.nation_id, influence)
	port[key] += amount
	state.cash -= amount
	return {"ok": true, "code": "invested", "cost": amount, "shares": port.shares.duplicate(),
		"owner": port.owner, "pending_owner": _majority_owner(port)}


@warning_ignore("integer_division")
static func _apply_influence(shares: Array, nation: int, gain: int) -> void:
	shares[nation] += gain
	var rivals: Array[int] = []
	for id in State.NATION_COUNT:
		if id != nation and int(shares[id]) > 0:
			rivals.append(id)
	if rivals.is_empty():
		return
	var remaining := gain
	var equal_share := gain / rivals.size()
	for id in rivals:
		var reduced := mini(shares[id], equal_share)
		shares[id] -= reduced
		remaining -= reduced
	while remaining > 0:
		var previous := remaining
		for id in rivals:
			if shares[id] > 0:
				shares[id] -= 1
				remaining -= 1
				if remaining == 0:
					return
		if previous == remaining:
			return


static func _majority_owner(port: Dictionary) -> int:
	for id in State.NATION_COUNT:
		if port.shares[id] >= MAJORITY:
			return id
	return int(port.owner)


static func bank_limit(state: State, operation: String) -> int:
	if not state.at_facility(state.port_id, BANK_SLOT):
		return 0
	var account := state.bank_balance
	match operation:
		"deposit":
			return mini(state.cash, State.BANK_CAP - account) if account >= 0 and state.cash > 1000 else 0
		"withdraw":
			return mini(account, State.CASH_CAP - state.cash) if account > 0 and state.cash <= State.CASH_CAP - 100 else 0
		"borrow":
			var credit := mini(State.BANK_CAP, 1000 + 10_000 * state.rank * state.rank)
			# At the counter an exact negative hundred has a signed quotient one lower.
			var hundreds := floori(float(account) / 100.0) - int(state.bank_counter_encoding and account % 100 == 0)
			if account > 0 or hundreds <= -floori(float(credit) / 100.0):
				return 0
			return maxi(0, mini(credit + account, State.CASH_CAP - state.cash))
		"repay":
			return mini(state.cash, maxi(-account, 0))
	return 0


static func bank_quote(state: State, operation: String, amount: int) -> Dictionary:
	var limit := bank_limit(state, operation)
	if amount <= 0 or amount > limit:
		return {"ok": false, "code": "limit", "limit": limit}
	var transfer := amount if operation in ["deposit", "repay"] else -amount
	return {"ok": true, "code": operation, "cash": state.cash - transfer, "account": state.bank_balance + transfer}


static func bank_transaction(state: State, operation: String, amount: int) -> Dictionary:
	var quote := bank_quote(state, operation, amount)
	if quote.ok:
		state.cash = quote.cash
		state.bank_balance = quote.account
		state.bank_counter_encoding = state.bank_balance < 0
	return quote


@warning_ignore("integer_division")
static func settle_month(state: State) -> Dictionary:
	var rate := 10 if state.bank_balance < 0 else 3
	var before := state.bank_balance
	state.bank_balance = clampi(before + before * rate / 100, -State.BANK_CAP, State.BANK_CAP)
	state.bank_counter_encoding = false
	var transfers: Array[Dictionary] = []
	for id in Catalog.PORT_COUNT:
		var port: Dictionary = state.ports[str(id)]
		var invested := int(port.commerce_pending) + int(port.industry_pending)
		for sector: String in ["commerce", "industry"]:
			var pending := sector + "_pending"
			port[sector] = mini(DEVELOPMENT_CAP, int(port[sector]) + int(port[pending]) / DEVELOPMENT_COST)
			port[pending] = 0
		var owner: int = port.owner
		var winner := _majority_owner(port)
		if not port.protected and winner != owner:
			port.owner = winner
			transfers.append({"port_id": id, "previous_owner": owner, "owner": winner})
			if owner < State.NATION_COUNT:
				state.nations[owner].standing = maxi(0, int(state.nations[owner].standing) - 5)
			state.nations[winner].standing = mini(200, int(state.nations[winner].standing) + 5)
			if invested > 0 and winner == state.nation_id:
				state.fame.trade = mini(State.FAME_CAP, int(state.fame.trade) + int(port.commerce) + int(port.industry))
		for group in port.price_indices.size():
			var delta := 1 + state.draw("market", 5)
			var current: int = port.price_indices[group]
			port.price_indices[group] = clampi(100, current - delta, current + delta)
	recompute_nations(state)
	return {"interest": state.bank_balance - before, "transfers": transfers}


@warning_ignore("integer_division")
static func recompute_nations(state: State) -> void:
	for nation: Dictionary in state.nations:
		var commerce := [0, 0, 0, 0, 0, 0, 0, 0]
		var industry := commerce.duplicate()
		nation.owned_ports = 0
		nation.commerce = 0
		nation.industry = 0
		for id in Catalog.PORT_COUNT:
			var port: Dictionary = state.ports[str(id)]
			if port.owner != nation.id:
				continue
			var region: int = LegacyEconomy.PORT_REGIONS[id]
			nation.owned_ports += 1
			nation.commerce += int(port.commerce)
			nation.industry += int(port.industry)
			commerce[region] += int(port.commerce)
			industry[region] += int(port.industry)
		var revenues := [0, 0, 0, 0, 0, 0, 0, 0]
		revenues[0] = int(commerce[0]) / int(LegacyEconomy.REGIONAL_DIVISORS[0])
		for region: int in [1, 2, 3]:
			if industry[region] >= 300 and (region != 3 or industry[2] >= 300 or industry[4] >= 300):
				revenues[region] = int(commerce[region]) / int(LegacyEconomy.REGIONAL_DIVISORS[region])
		for region in range(4, 8):
			if industry[region] < 300:
				break
			revenues[region] = int(commerce[region]) / int(LegacyEconomy.REGIONAL_DIVISORS[region])
		nation.regional_revenues = revenues
		nation.revenue = 0
		for amount: int in revenues:
			nation.revenue += amount
		nation.power = int(nation.commerce) + int(nation.industry)
