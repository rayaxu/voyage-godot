class_name UW2ServicesSession
extends "res://uw2_core/facilities/facility_session.gd"

const Economy := preload("res://uw2_core/economy_service.gd")
const Fleet := preload("res://uw2_core/fleet_service.gd")
const Outfitter := preload("res://outfitter.gd")
const Court := preload("res://court.gd")
const Discoveries := preload("res://adventure_fame.gd")
const Cartography := preload("res://cartography.gd")
const WHARF := 3
const INN := 4
const RESIDENCE := 7
const BANK := Economy.BANK_SLOT
const ITEM_SHOP := 9
const WORSHIP := 10
const FORTUNE := 11
const BANK_OPERATIONS := ["deposit", "withdraw", "borrow", "repay"]
const SUPPLY_NAMES := {"water": "淡水", "food": "粮食", "materials": "资材", "ammo": "炮弹"}
const RATION_PER_SAILOR := 2 # Tenths of a barrel of each kind, verified at MD departure.
const MAX_DOCKED := 5
const MOSQUE_PORTS := [2, 4, 5, 18, 19, 20, 21, 22, 25, 72, 73, 74, 75, 76, 77, 78, 79, 80]
const DIVINATION_FEE := 50


func bank_snapshot() -> Dictionary:
	if not _active([BANK]):
		return _inactive()
	var limits := {}
	for operation: String in BANK_OPERATIONS:
		limits[operation] = Economy.bank_limit(_state, operation)
	return _ok("bank", "请选择要办理的银行业务。", {"cash": _state.cash, "account": _state.bank_balance, "limits": limits})


func bank_transaction(operation: String, amount: int) -> Dictionary:
	if not _active([BANK]):
		return _inactive()
	if operation not in BANK_OPERATIONS:
		return _error("invalid_operation", "请选择存款、提款、借款或还款。")
	return _reply(Economy.bank_transaction(_state, operation, amount), {
		"deposit": "存款已入账。", "withdraw": "提款已交付。", "borrow": "借款已交付。",
		"repay": "还款已入账。", "limit": "金额超出该项业务的可办额度。",
	})


@warning_ignore("integer_division")
func _supply_price(kind: String) -> int:
	if kind == "water":
		return 0
	var prices: Dictionary = _state.ports.get(str(port_id), {})
	var base := {"food": 20, "materials": 90, "ammo": 120}
	if prices.is_empty():
		return int(Catalog.HARBORS.data[port_id].food) if kind == "food" else int(base[kind])
	return int(base[kind]) * int(prices.price_indices[9 if kind == "materials" else 2]) / 100


func wharf_snapshot() -> Dictionary:
	if not _active([WHARF]):
		return _inactive()
	var prices := {}
	for kind: String in State.SUPPLY_KINDS:
		prices[kind] = _supply_price(kind)
	return _ok("wharf", "本港可以补给并整编舰队。", {"cash": _state.cash,
		"prices": prices, "ships": Fleet.officer_snapshot(_state).ships, "stock": _state.ships.duplicate(true),
		"docked": _docked().duplicate(true), "can_dock": Court.issuer_at(port_id) >= 0, "readiness": departure_readiness()})


@warning_ignore("integer_division")
func quote_supply(kind: String, quantity: int, ship_id := "", buying := true) -> Dictionary:
	if not _active([WHARF]):
		return _inactive()
	var ship := _state.vessel(_state.flagship_id if ship_id.is_empty() else ship_id)
	if ship.is_empty() or kind not in State.SUPPLY_KINDS or quantity <= 0:
		return _error("invalid_supply", "请选择船只、补给种类和正整数桶数。")
	var price := _supply_price(kind)
	var limit: int
	if buying:
		limit = int(ship.hold) - State.occupied_hold(ship)
		if price > 0:
			limit = mini(limit, _state.cash / price)
	else:
		price /= 2
		limit = int(ship.supplies[kind]) / State.SUPPLY_SCALE
	if quantity > limit:
		return _error("supply_limit", "补给数量超出货舱、现款或船上存量。", {"unit_price": price, "limit": limit})
	return _ok("supply_quote", "补给已报价。", {"ship_id": ship.id, "kind": kind, "quantity": quantity,
		"unit_price": price, "gross": quantity * price, "limit": limit})


func buy_supply(kind: String, quantity: int, ship_id := "") -> Dictionary:
	return _trade_supply(kind, quantity, ship_id, true)


func sell_supply(kind: String, quantity: int, ship_id := "") -> Dictionary:
	return _trade_supply(kind, quantity, ship_id, false)


func _trade_supply(kind: String, quantity: int, ship_id: String, buying: bool) -> Dictionary:
	var quote := quote_supply(kind, quantity, ship_id, buying)
	if not quote.ok:
		return quote
	var ship := _state.vessel(quote.ship_id)
	var change := quantity * State.SUPPLY_SCALE
	ship.supplies[kind] += change if buying else -change
	if buying:
		_state.cash -= int(quote.gross)
		quote.paid = quote.gross
	else:
		quote.paid = _state.credit_cash(quote.gross)
		_recheck_departure()
	quote.code = "supply_bought" if buying else "supply_sold"
	quote.message = "已装船 %d 桶%s。" % [quantity, SUPPLY_NAMES[kind]] if buying else "已卸售 %d 桶%s。" % [quantity, SUPPLY_NAMES[kind]]
	return quote


func discard_supply(kind: String, quantity: int, ship_id := "") -> Dictionary:
	var quote := quote_supply(kind, quantity, ship_id, false)
	if not quote.ok:
		return quote
	_state.vessel(quote.ship_id).supplies[kind] -= quantity * State.SUPPLY_SCALE
	_recheck_departure()
	return _ok("supply_discarded", "已卸下 %d 桶%s。" % [quantity, SUPPLY_NAMES[kind]],
		{"ship_id": quote.ship_id, "kind": kind, "quantity": quantity, "paid": 0})


## With no supply selected, balance water and food in existing hold space.
## A named supply fills the selected ship or fleet with that supply.
@warning_ignore("integer_division")
func fill_supplies(ship_id := "", kind := "") -> Dictionary:
	if not _active([WHARF]):
		return _inactive()
	if (not ship_id.is_empty() and _state.vessel(ship_id).is_empty()) or (not kind.is_empty() and kind not in State.SUPPLY_KINDS):
		return _error("invalid_supply", "请选择有效的船只和补给种类。")
	var budget := _state.cash
	var lots: Array[Dictionary] = []
	var price := _supply_price("food" if kind.is_empty() else kind)
	for ship: Dictionary in _state.ships:
		if not ship_id.is_empty() and ship.id != ship_id:
			continue
		var free := int(ship.hold) - State.occupied_hold(ship)
		var affordable := budget / price if price > 0 else free
		var additions := {}
		if kind.is_empty():
			additions = _balanced_fill(ship, free, affordable)
			budget -= int(additions.food) * price
		else:
			var units := mini(free, affordable)
			additions[kind] = units
			budget -= units * price
		for supply: String in additions:
			if int(additions[supply]) > 0:
				lots.append({"ship_id": ship.id, "kind": supply, "quantity": additions[supply]})
	if lots.is_empty():
		return _error("no_room_or_funds", "目前没有可装入的补给。")
	for lot: Dictionary in lots:
		_state.vessel(lot.ship_id).supplies[lot.kind] += int(lot.quantity) * State.SUPPLY_SCALE
	var paid := _state.cash - budget
	_state.cash = budget
	return _ok("supplies_filled", "已按现款和空余货舱批量补给。", {"lots": lots, "paid": paid})


@warning_ignore("integer_division")
func _balanced_fill(ship: Dictionary, free: int, affordable: int) -> Dictionary:
	var water := int(ship.supplies.water) / State.SUPPLY_SCALE
	var food := int(ship.supplies.food) / State.SUPPLY_SCALE
	var add_water := mini(maxi(0, food - water), free)
	free -= add_water
	var add_food := mini(maxi(0, water - food), mini(free, affordable))
	free -= add_food
	var pairs := mini(free / 2, affordable - add_food)
	add_water += pairs
	add_food += pairs
	free -= pairs * 2
	if free > 0 and water + add_water <= food + add_food:
		add_water += 1
	return {"water": add_water, "food": add_food}


func set_crew_watch(ship_id: String, navigation: int, lookout: int, battle: int) -> Dictionary:
	if not _active([WHARF]):
		return _inactive()
	if not Fleet.set_crew_watch(_state, ship_id, navigation, lookout, battle):
		return _error("invalid_watch", "驾驶、瞭望和战斗的分配比例须合计 100%。")
	_recheck_departure()
	return _ok("watch_changed", "船员分工已更新。", {"allocation": Fleet.crew_allocation(_state, ship_id)})


func transfer_sailors(source_id: String, destination_id: String, count: int) -> Dictionary:
	if not _active([WHARF]):
		return _inactive()
	if not Fleet.transfer_sailors(_state, source_id, destination_id, count):
		return _error("invalid_transfer", "请检查两艘船的水手人数与空余铺位。")
	_recheck_departure()
	return _ok("sailors_transferred", "水手已换船。", {"count": count})


func change_flagship(ship_id: String) -> Dictionary:
	if not _active([WHARF]):
		return _inactive()
	var ship := _state.vessel(ship_id)
	if ship.is_empty() or ship.hull <= 0 or ship_id == _state.flagship_id:
		return _error("invalid_flagship", "请选择一艘状况完好的伴舰作为旗舰。")
	var previous := _state.flagship_id
	_state.flagship_id = ship_id
	_state.officers[_state.admiral_id()].vessel_id = ship_id
	for officer: Dictionary in _state.officers.values():
		if officer.vessel_id == ship_id and officer.role == "captain":
			Fleet.assign_officer(_state, officer.id, "captain", previous)
			break
	_state.ships.erase(ship)
	_state.ships.push_front(ship)
	return _ok("flagship_changed", "舰队已经更换旗舰。", {"flagship_id": ship_id})


func reorder_fleet(ids: Array) -> Dictionary:
	if not _active([WHARF]):
		return _inactive()
	if ids.is_empty() or ids.size() != _state.ships.size() or ids[0] != _state.flagship_id:
		return _error("invalid_formation", "请为整个舰队排序，并将旗舰置于首位。")
	var reordered: Array[Dictionary] = []
	for id: Variant in ids:
		var ship := _state.vessel(str(id))
		if not id is String or ship.is_empty() or ship in reordered:
			return _error("invalid_formation", "队列中有重复或无效的船只。")
		reordered.append(ship)
	_state.ships = reordered
	return _ok("formation_changed", "舰队编队已更新。", {"ship_ids": ids.duplicate()})


func _docked() -> Array:
	return _state.flags.get("dockyards", {}).get(str(port_id), [])


func dock_ship(ship_id: String) -> Dictionary:
	if not _active([WHARF]):
		return _inactive()
	if Court.issuer_at(port_id) < 0:
		return _error("no_dockyard", "只有首都的出港所设有保管船坞。")
	var ship := _state.vessel(ship_id)
	var docked := _docked()
	if ship.is_empty() or ship_id == _state.flagship_id or docked.size() >= MAX_DOCKED:
		return _error("cannot_dock", "请选一艘伴舰并确认船坞还有空位。")
	for officer: Dictionary in _state.officers.values():
		if officer.vessel_id == ship_id:
			Fleet.assign_officer(_state, officer.id, "reserve")
	docked.append(ship)
	var dockyards: Dictionary = _state.flags.get("dockyards", {})
	dockyards[str(port_id)] = docked
	_state.flags.dockyards = dockyards
	_state.ships.erase(ship)
	_recheck_departure()
	return _ok("docked", "船只已交船坞保管。", {"ship_id": ship_id})


func undock_ship(ship_id: String) -> Dictionary:
	if not _active([WHARF]):
		return _inactive()
	if _state.ships.size() >= State.FLEET_LIMIT:
		return _error("fleet_full", "舰队没有空余船位。")
	var docked := _docked()
	var index := docked.find_custom(func(ship: Dictionary) -> bool: return ship.id == ship_id)
	if index < 0:
		return _error("not_docked_here", "本港船坞没有保管指定船只。")
	var ship: Dictionary = docked.pop_at(index)
	_state.ships.append(ship)
	if _state.flagship_id.is_empty():
		_state.flagship_id = ship.id
		_state.officers[_state.admiral_id()].vessel_id = ship.id
	_recheck_departure()
	return _ok("undocked", "船只已重新加入舰队。", {"ship": ship.duplicate(true)})


@warning_ignore("integer_division")
func departure_readiness() -> Dictionary:
	if not _active([WHARF]):
		return _inactive()
	if not _state.pending_encounter.is_empty():
		return _error("encounter_pending", "请先结清尚未处理的舰队遭遇。")
	if _state.vessel(_state.flagship_id).is_empty():
		return _error("no_flagship", "舰队需要一艘旗舰才能出海。")
	var crew := 0
	var water := 0
	var food := 0
	for ship: Dictionary in _state.ships:
		if ship.hull <= 0:
			return _error("unseaworthy", "请先修理%s的船体。" % ship.name, {"ship_id": ship.id})
		if Fleet.crew_allocation(_state, ship.id).navigation < 1:
			return _error("no_navigation_watch", "%s至少要有一人负责操船。" % ship.name, {"ship_id": ship.id, "required": 1})
		crew += int(ship.crew)
		water += int(ship.supplies.water)
		food += int(ship.supplies.food)
	var required := crew * RATION_PER_SAILOR
	var days := mini(water, food) / crew
	var supplies := {"crew": crew, "water": water, "food": food, "required": required, "supply_days": days}
	if mini(water, food) < required:
		var top_up := PackedStringArray()
		if water < required: top_up.append("淡水 %d 桶" % ceili(float(required-water) / State.SUPPLY_SCALE))
		if food < required: top_up.append("粮食 %d 桶" % ceili(float(required-food) / State.SUPPLY_SCALE))
		return _error("insufficient_provisions", "出港前还需补充%s。" % "、".join(top_up), supplies)
	var line := "补给不多，但可以出航。" if days < 10 else "按当前存量估计，补给可用 %d 天。" % days
	return _ok("ready", line, supplies)


func request_departure() -> Dictionary:
	var result := departure_readiness()
	if result.ok:
		_visit.context.departure_pending = true
	return result


func _recheck_departure() -> void:
	if _visit.context.get("departure_pending", false) and not departure_readiness().ok:
		_visit.context.erase("departure_pending")


func confirm_departure() -> Dictionary:
	if not _active([WHARF]):
		return _inactive()
	if not _visit.context.get("departure_pending", false):
		return _error("confirmation_required", "请先办理出航检查。")
	var result := departure_readiness()
	if not result.ok:
		_visit.context.erase("departure_pending")
		return result
	var settlement := Clock.commit_facility_visit(_state, visit_id)
	if not settlement.ok:
		return _reply(settlement, {"calendar_limit": "日期达到上限，暂时无法完成出港。"})
	_visit.context.erase("departure_pending")
	for kind: String in ["water", "food"]:
		var remaining: int = result.required
		for ship: Dictionary in _state.ships:
			var used := mini(remaining, int(ship.supplies[kind]))
			ship.supplies[kind] -= used
			remaining -= used
			if remaining == 0:
				break
	_state.port_id = -1
	_state.position = Catalog.plain(Catalog.HARBORS.data[port_id].berth)
	_state.flags.departed = true
	_state.discoveries.erase("landing")
	var voyage: Dictionary = _state.flags.get("sea", {})
	voyage.merge({"heading": 0.0, "sail_level": 0, "offset": [0, 0], "cell": _state.position.duplicate(),
		"days_at_sea": 0, "weather": {}, "health": {}}, true)
	voyage.erase("nearby_ids")
	_state.flags.sea = voyage
	return _ok("departed", "舰队已经出航。", {"port_id": port_id, "position": _state.position.duplicate(),
		"location": "sea", "ticks": settlement.ticks, "day_end": settlement.day_end, "rations_used": result.required,
		"visit": _visit.to_dict()})


func item_shop_snapshot() -> Dictionary:
	if not _active([ITEM_SHOP]):
		return _inactive()
	var night := Outfitter.is_night(_visit.entry_tick)
	var stock: Array[Dictionary] = []
	var row: Array = Catalog.OUTFITTER.data.towns[port_id]
	for index in (4 if night else 3):
		var item := Outfitter.item(int(row[index]))
		if not item.is_empty():
			item.slot = index
			item.secret = index == 3
			stock.append(item)
	var items: Array[Dictionary] = []
	for id: int in _state.inventory:
		var item := Outfitter.item(id)
		item.equipped = _equipped(id)
		item.sell_price = Outfitter.resale(item) if int(item.detail) > 0 else 0
		items.append(item)
	return _ok("item_shop", "夜柜已经开张。" if night else "欢迎光临道具店。", {
		"night_market": night, "has_secret": night and int(row[3]) >= 0, "stock": stock, "inventory": items,
		"cash": _state.cash, "limit": Outfitter.PACK_LIMIT,
	})


func buy_item(id: int) -> Dictionary:
	if not _active([ITEM_SHOP]):
		return _inactive()
	if id not in Outfitter.stock(port_id, _visit.entry_tick):
		return _error("out_of_stock", "这件道具不在当前柜台的库存里。")
	var item := Outfitter.item(id)
	if _state.inventory.size() >= Outfitter.PACK_LIMIT:
		return _error("inventory_full", "随身道具已满。")
	if id in _state.inventory and (Outfitter.is_weapon(item) or Outfitter.is_armor(item)):
		return _error("already_owned", "这种武器或护甲已经有一件了。")
	if _state.cash < int(item.price):
		return _error("funds", "现款不足，买不起这件道具。", {"price": item.price})
	_state.cash -= int(item.price)
	_state.inventory.append(id)
	return _ok("item_bought", "已购得%s。" % item.name, {"item": item, "paid": item.price})


func _equipped(id: int) -> bool:
	return id == int(_state.flags.get("equipped_weapon", -1)) or id == int(_state.flags.get("equipped_armor", -1))


func sell_item(id: int) -> Dictionary:
	if not _active([ITEM_SHOP]):
		return _inactive()
	var item := Outfitter.item(id)
	if id not in _state.inventory or item.is_empty() or int(item.detail) <= 0 or int(item.price) <= 0:
		return _error("item_not_sellable", "店里无法收购这件道具。")
	if _equipped(id):
		return _error("equipped_item", "请先卸下这件装备。")
	var price := Outfitter.resale(item)
	if price > State.CASH_CAP - _state.cash:
		return _error("cash_cap", "钱包已没有足够空间收下全部货款。", {"price": price})
	_state.inventory.erase(id)
	return _ok("item_sold", "已经卖出%s。" % item.name, {"item": item, "paid": _state.credit_cash(price)})


func equip_item(id: int) -> Dictionary:
	if not _active([ITEM_SHOP]):
		return _inactive()
	var item := Outfitter.item(id)
	var key := "equipped_weapon" if Outfitter.is_weapon(item) else ("equipped_armor" if Outfitter.is_armor(item) else "")
	if key.is_empty() or id not in _state.inventory:
		return _error("invalid_equipment", "你需要持有可装备的武器或护甲。")
	var previous := int(_state.flags.get(key, -1))
	_state.flags[key] = id
	return _ok("equipped", "已装备%s。" % item.name, {"item_id": id, "previous": previous, "slot": key})


func unequip_item(id: int) -> Dictionary:
	if not _active([ITEM_SHOP]):
		return _inactive()
	if id < 0 or not _equipped(id):
		return _error("not_equipped", "当前没有装备这件物品。")
	var key := "equipped_weapon" if id == _state.flags.get("equipped_weapon") else "equipped_armor"
	_state.flags.erase(key)
	return _ok("unequipped", "装备已卸下。", {"item_id": id, "slot": key})


func _worship_issue() -> Dictionary:
	if not _active([WORSHIP]):
		return _inactive()
	var mosque := port_id in MOSQUE_PORTS
	if mosque != (_state.nation_id == 2):
		return _error("worship_ineligible", "本地清真寺接待奥斯曼信众。" if mosque else "本地教堂没有供你行礼的仪式。")
	return {}


func _admiral_stats() -> Dictionary:
	return _state.officers[_state.admiral_id()].stats


func _increase_luck(gain: int) -> void:
	var stats := _admiral_stats()
	stats["运气"] = mini(100, int(stats.get("运气", 0)) + gain)


func pray() -> Dictionary:
	var issue := _worship_issue()
	if not issue.is_empty():
		return issue
	var first := int(_state.flags.get("prayer_day", -1)) != _visit.entry_day
	if first:
		_state.flags.prayer_day = _visit.entry_day
		_increase_luck(_state.draw("tavern", 2))
	return _ok("prayed", "让我们祈祷吧。", {"first_today": first, "paid": 0})


@warning_ignore("integer_division")
func donate_at_worship(amount: int) -> Dictionary:
	var issue := _worship_issue()
	if not issue.is_empty():
		return issue
	if amount <= 0 or amount > _state.cash:
		return _error("invalid_amount", "请选择现款能够支付的善款。")
	var ratio := _state.cash / amount
	if ratio <= 10 and amount >= 100 * (1 + _state.draw("tavern", 5)):
		_increase_luck(11 - ratio)
	_state.cash -= amount
	return _ok("donated", "感谢你的善意，这笔钱会用来帮助需要的人。", {"paid": amount})


func sleep_at_inn(wake_hour := 8) -> Dictionary:
	if not _active([INN]):
		return _inactive()
	var result := Clock.sleep_at_inn(_state, wake_hour)
	if not result.ok:
		return _reply(result, {"invalid_stay": "请选择 0 到 23 之间的整点起床。", "calendar_limit": "日期已达上限。"})
	result.merge({"message": "你在旅馆歇息了一晚。", "wake_hour": wake_hour,
		"location": "street", "return_cell": _visit.return_cell.duplicate(),
		"transition": {"kind": "fade_black", "sfx": "inn_sleep"}})
	return result


func inn_officer_offers() -> Array[Dictionary]:
	return Fleet.officer_offers(_state) if _active([INN]) else []


func invite_inn_officer(officer_id: String) -> Dictionary:
	if not _active([INN]):
		return _inactive()
	var reply := Fleet.recruit_officer(_state, officer_id)
	reply.code = reply.outcome
	reply.portrait_key = reply.portrait_id
	return reply


@warning_ignore("integer_division")
func fortune(kind: String, target: Variant = null) -> Dictionary:
	if not _active([FORTUNE]):
		return _inactive()
	var result := {}
	match kind:
		"luck":
			var level := clampi(int(_admiral_stats().get("运气", 0)) / 25, 0, 4)
			var lines := ["近日需提防凶兆。", "旅途中要格外谨慎。", "运势平平，稳步前行。", "这段旅途大致顺遂。", "如今正是扬帆远行的好时候。"]
			result = _ok("fortune_luck", lines[level], {"level": level})
		"loyalty":
			var person: Dictionary = _state.officers.get(str(target), {})
			if person.get("role") not in State.PLAYER_ROLES or person.get("role") == "admiral":
				return _error("invalid_companion", "请选择舰队中的一位同伴。")
			var level := int(person.loyalty) / 25
			var lines := ["随时可能离开你的舰队。", "对舰队仍有疑虑。", "愿意与你共事。", "值得你信赖。", "会坚定地追随你。"]
			result = _ok("fortune_loyalty", "%s%s" % [person.name, lines[level]], {"officer_id": person.id,
				"portrait_key": person.portrait_id, "level": level})
		"sea":
			var target_port: Variant = port_id if target == null else target
			if not Catalog.integer(target_port, 0, Catalog.HARBOR_COUNT - 1):
				return _error("invalid_port", "请选择要询问的海域附近港口。")
			result = _sea_fortune(int(target_port))
		"fleet":
			var fleet: Dictionary = _state.ai_fleets.get(str(target), {})
			if fleet.get("mode") not in ["at_sea", "docked"]:
				return _error("unknown_fleet", "请指定要打听的在航或停泊舰队。")
			var name: String = _state.officers[fleet.commander_id].name
			var target_port: int = fleet.port_id if fleet.mode == "docked" else fleet.target_port
			result = _ok("fortune_fleet", "我看见%s的舰队与%s有关。" % [name, Catalog.PORTS.data[target_port].name], {
				"fleet_id": fleet.id, "commander": name, "port_id": target_port, "mode": fleet.mode,
				"position": fleet.position.duplicate(),
			})
		_:
			return _error("invalid_fortune", "请选择运势、同伴忠诚、海域或舰队占卜。")
	if _state.cash < DIVINATION_FEE:
		return _error("funds", "占卜每次需要 50 金币。", {"cost": DIVINATION_FEE})
	_state.cash -= DIVINATION_FEE
	result.paid = DIVINATION_FEE
	return result


@warning_ignore("integer_division")
func _sea_fortune(target_port: int) -> Dictionary:
	var cell: Array = Catalog.HARBORS.data[target_port].berth
	var sector := 30 * (int(cell[1]) / 72) + int(cell[0]) / 72
	var date := Clock.calendar_date(_state)
	var weather: Dictionary = Catalog.WEATHER.data
	var wind := int(weather.warm[sector] if date.y in range(4, 10) else weather.cool[sector])
	var risks: Array[String] = []
	if wind & 128:
		for hazard: String in ["storm", "fog", "calm"]:
			if float(sector) in weather[hazard + "_sectors"]:
				risks.append(hazard)
	return _ok("fortune_sea", "我看见%s附近的风向和海况。" % Catalog.PORTS.data[target_port].name, {
		"port_id": target_port, "sector": sector, "wind_direction": (wind >> 3) & 7, "wind_force": wind & 7, "risks": risks,
	})


func residence_snapshot() -> Dictionary:
	if not _active([RESIDENCE]):
		return _inactive()
	var collector := Discoveries.COLLECTORS.has(port_id)
	var cartographer := Cartography.MASTERS.has(port_id)
	var chart := _chart(_state)
	var pending: Array[Dictionary] = []
	if collector:
		for site: Dictionary in Catalog.VILLAGES.data:
			var id := str(int(site.id))
			if _state.discoveries.get("findings", {}).has(id) and not _state.discoveries.get("reported", {}).has(id):
				pending.append({"id": int(site.id), "name": site.finding, "importance": int(site.importance)})
	return _ok("residence", "这里可以拜访本港的住民或专家。", {
		"collector": collector, "collector_contract_port": int(_state.flags.get("collector_contract_port", -1)),
		"findings": pending, "cartographer": Cartography.MASTERS.get(port_id, ""),
		"chart": {"trained": chart.trained, "contract_port": chart.client, "pending": chart.pending, "surveyed": chart.surveyed,
			"tuition": Cartography.tuition(_cartography_aptitudes()) if cartographer and not chart.trained else 0},
	})


func sign_collector() -> Dictionary:
	if not _active([RESIDENCE]):
		return _inactive()
	if not Discoveries.COLLECTORS.has(port_id):
		return _error("no_collector", "这座宅邸没有收购发现物的收藏家。")
	if _state.flags.get("collector_contract_port") == port_id:
		return _error("already_contracted", "你已经与这位收藏家签约。")
	_state.flags.collector_contract_port = port_id
	return _ok("collector_signed", "收藏家已与你签约，今后可在这里汇报发现。", {"port_id": port_id})


func report_finding(site_id: int) -> Dictionary:
	if not _active([RESIDENCE]):
		return _inactive()
	if not Discoveries.COLLECTORS.has(port_id) or _state.flags.get("collector_contract_port") != port_id:
		return _error("collector_contract_required", "请先同本地收藏家签约。")
	var index := site_id - Catalog.HARBOR_COUNT
	var key := str(site_id)
	if index < 0 or index >= Catalog.VILLAGES.data.size() or not _state.discoveries.get("findings", {}).has(key) or _state.discoveries.get("reported", {}).has(key):
		return _error("finding_unavailable", "这项发现还未获得，或已经向收藏家汇报过。")
	var site: Dictionary = Catalog.VILLAGES.data[index]
	var importance: int = site.importance
	var reward := (5 - int(Discoveries.COLLECTORS[port_id])) * 50 * importance * (4 if importance == 100 else 1)
	var fame := _adventure_fame(1500 if importance == 100 else importance * 8)
	var reported: Dictionary = _state.discoveries.get("reported", {})
	reported[key] = true
	_state.discoveries.reported = reported
	return _ok("finding_reported", "收藏家验收了%s的报告。" % site.finding,
		{"site_id": site_id, "reward": reward, "paid": _state.credit_cash(reward), "fame": fame})


func _adventure_fame(gain: int) -> int:
	var before: int = _state.fame.adventure
	_state.fame.adventure = mini(State.FAME_CAP, before + gain)
	return int(_state.fame.adventure) - before


static func _chart(state: State) -> Cartography:
	var chart := Cartography.new()
	chart.trained = bool(state.flags.get("cartography_trained", false))
	chart.client = int(state.flags.get("cartography_contract_port", -1))
	chart.restore(state.discoveries.get("cartography", {}))
	return chart


static func _store_chart(state: State, chart: Cartography) -> void:
	state.flags.cartography_trained = chart.trained
	state.flags.cartography_contract_port = chart.client
	state.discoveries.cartography = chart.save_state()


func _cartography_aptitudes() -> Array:
	var stats := _admiral_stats()
	return [int(stats["航海术"]), int(stats["知识"]), int(stats["直觉"]), int(stats["魅力"])]


func learn_cartography() -> Dictionary:
	if not _active([RESIDENCE]):
		return _inactive()
	if not Cartography.MASTERS.has(port_id):
		return _error("no_cartographer", "这座宅邸没有传授制图的专家。")
	var chart := _chart(_state)
	if chart.trained:
		return _error("already_trained", "你已掌握制图术。")
	var cost := Cartography.tuition(_cartography_aptitudes())
	if cost == 0:
		return _error("training_ineligible", "学习制图要求航海术、知识和直觉均达到 75。")
	if cost > _state.cash:
		return _error("funds", "现款不足以支付制图学费。", {"cost": cost})
	_state.cash -= cost
	chart.trained = true
	_store_chart(_state, chart)
	return _ok("cartography_learned", "你已经学会制图术。", {"paid": cost})


func sign_cartographer() -> Dictionary:
	if not _active([RESIDENCE]):
		return _inactive()
	var chart := _chart(_state)
	if not chart.sign(port_id):
		return _error("cannot_sign_chart", "需要先学会制图，并且本地有可以签约的制图师。")
	_store_chart(_state, chart)
	return _ok("cartographer_signed", "制图师已同你签约。", {"port_id": port_id, "cartographer": Cartography.MASTERS[port_id]})


## Called by navigation after a committed sea step.
static func observe_chart(state: State, cell: Array) -> Dictionary:
	if state.port_id != -1 or not Catalog.sea_cell(cell) or Catalog.plain(cell) != state.position:
		return _error("invalid_survey", "请在航行途中记录有效的海图坐标。")
	var chart := _chart(state)
	if not chart.trained or chart.client < 0:
		return _error("cartography_contract_required", "需要先同制图师签约。")
	var before := chart.pending
	chart.observe(Vector2(float(cell[0]), float(cell[1])))
	if chart.pending != before:
		_store_chart(state, chart)
	return _ok("charted", "海图已记录。", {"new_cells": chart.pending - before, "pending": chart.pending})


func report_chart() -> Dictionary:
	if not _active([RESIDENCE]):
		return _inactive()
	var chart := _chart(_state)
	var report := chart.report(port_id)
	if report.is_empty():
		return _error("no_chart_report", "需要向签约的制图师提交新的测绘成果。")
	_store_chart(_state, chart)
	return _ok("chart_reported", "制图师已经收下新海图。", {
		"cells": report.cells, "reward": report.gold, "paid": _state.credit_cash(report.gold),
		"fame": _adventure_fame(report.fame),
	})
