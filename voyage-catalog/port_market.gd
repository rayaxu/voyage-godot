extends RefCounted

const TavernRoster = preload("res://tavern_roster.gd")
const Shipyard = preload("res://shipyard.gd")
const CAPACITY := 12
const WAIT_FEE := 12
const DAYS_PER_WEEK := 7
const CREW_CAPACITY := 8

var day := 1
var balance := 1600
var berth_id := ""
var _berth_region := ""
var _bought_this_week: Dictionary = {}
var _sold_this_week: Dictionary = {}
var _cargo: Dictionary = {}
var _tavern := TavernRoster.new()
var _crew: Dictionary = {}
var _shipyard := Shipyard.new()
var _sales_total: Dictionary = {}


func remaining(port_id: String, offer: Dictionary) -> int:
	return int(offer.stock) - _bought_this_week.get(port_id, {}).get(offer.good, 0)


func demand_left(port_id: String, offer: Dictionary) -> int:
	return int(offer.quota) - _sold_this_week.get(port_id, {}).get(offer.good, 0)


func sell_price(port_id: String, offer: Dictionary) -> int:
	var sold: int = _sold_this_week.get(port_id, {}).get(offer.good, 0)
	return int(offer.price if sold < int(offer.full_price_units) else offer.floor_price)


func owned(good_id: String) -> int:
	return _cargo.get(good_id, 0)


func cargo_count() -> int:
	var total := 0
	for quantity in _cargo.values():
		total += quantity
	return total


func cargo_capacity() -> int:
	return _shipyard.cargo_capacity(CAPACITY)


func industrial_value(port_id: String) -> int:
	return _shipyard.industry(port_id)


func fleet() -> Dictionary:
	return _shipyard.fleet()


func sales_total(good_id: String) -> int:
	return _sales_total.get(good_id, 0)


func port_contract(port_id: String) -> Dictionary:
	return _shipyard.contract(port_id)


func can_invest(port_id: String) -> bool:
	return (
		Shipyard.PORTS.has(port_id) and berth_id == port_id
		and industrial_value(port_id) < Shipyard.INDUSTRY_CAP and balance >= Shipyard.INVESTMENT_PRICE
	)


func invest_industry(port_id: String) -> bool:
	if not can_invest(port_id):
		return false
	balance -= Shipyard.INVESTMENT_PRICE
	_shipyard.invest(port_id)
	return true


func order_issue(port_id: String, ship_id: String) -> String:
	if not Shipyard.PORTS.has(port_id) or ship_id not in Shipyard.PORTS[port_id].models:
		return "本港船厂无法建造该船型"
	if berth_id != port_id:
		return "请先靠港"
	if not port_contract(port_id).is_empty():
		return "请先领取本港上一艘船"
	var model: Dictionary = Shipyard.MODELS[ship_id]
	if industrial_value(port_id) < model.industry:
		return "工业值须达到 %d" % model.industry
	for good_id in model.get("sales", {}):
		if sales_total(good_id) < int(model.sales[good_id]):
			return "请先完成下方交货要求"
	if model.has("sales") and (_shipyard.owns(ship_id) or _shipyard.has_order_for(ship_id)):
		return "特殊船只能取得一艘"
	if balance < int(model.price):
		return "资金不足"
	return ""


func order_ship(port_id: String, ship_id: String) -> bool:
	if not order_issue(port_id, ship_id).is_empty():
		return false
	balance -= int(Shipyard.MODELS[ship_id].price)
	_shipyard.order(port_id, ship_id, day)
	return true


func can_collect_ship(port_id: String) -> bool:
	var pending := port_contract(port_id)
	return berth_id == port_id and not pending.is_empty() and day >= int(pending.ready_day)


func wait_for_construction(port_id: String) -> bool:
	var pending := port_contract(port_id)
	if berth_id != port_id or pending.is_empty() or day >= int(pending.ready_day):
		return false
	_advance_days(int(pending.ready_day) - day)
	return true


func collect_ship(port_id: String) -> bool:
	if not can_collect_ship(port_id):
		return false
	_shipyard.collect(port_id)
	return true


func hired_crew() -> Array:
	return _crew.values().duplicate(true)


func tavern_offers(port_id: String, catalog: RefCounted) -> Array[Dictionary]:
	return _tavern.offers(port_id, day, catalog, _crew)


func can_hire_at(port_id: String, fee: int) -> bool:
	return berth_id == port_id and _crew.size() < CREW_CAPACITY and balance >= fee


func hire(port_id: String, id: String, catalog: RefCounted) -> bool:
	for offer in tavern_offers(port_id, catalog):
		if offer.id == id and can_hire_at(port_id, offer.fee):
			balance -= int(offer.fee)
			_crew[id] = offer
			return true
	return false


func voyage(port: Dictionary) -> Vector2i:
	if berth_id.is_empty() or berth_id == port.id:
		return Vector2i.ZERO
	if _berth_region == port.trade_region:
		return Vector2i(2, 18)
	return Vector2i(4, 38)


func dock(port: Dictionary) -> bool:
	var trip := voyage(port)
	if balance < trip.y:
		return false
	balance -= trip.y
	berth_id = port.id
	_berth_region = port.trade_region
	_advance_days(trip.x)
	return true


func can_buy(port_id: String, offer: Dictionary) -> bool:
	return berth_id == port_id and remaining(port_id, offer) > 0 and balance >= int(offer.price) and cargo_count() < cargo_capacity()


func buy(port_id: String, offer: Dictionary) -> bool:
	if not can_buy(port_id, offer):
		return false
	_count(_bought_this_week, port_id, offer.good)
	_cargo[offer.good] = owned(offer.good) + 1
	balance -= int(offer.price)
	return true


func can_sell(port_id: String, offer: Dictionary) -> bool:
	return berth_id == port_id and demand_left(port_id, offer) > 0 and owned(offer.good) > 0


func sell(port_id: String, offer: Dictionary) -> bool:
	if not can_sell(port_id, offer):
		return false
	balance += sell_price(port_id, offer)
	_count(_sold_this_week, port_id, offer.good)
	_cargo[offer.good] = owned(offer.good) - 1
	_sales_total[offer.good] = sales_total(offer.good) + 1
	return true


func wait_for_market(port_id: String) -> bool:
	if berth_id != port_id or balance < WAIT_FEE:
		return false
	balance -= WAIT_FEE
	_advance_days(DAYS_PER_WEEK - ((day - 1) % DAYS_PER_WEEK))
	return true


func _advance_days(days: int) -> void:
	var previous_week := floori(float(day - 1) / DAYS_PER_WEEK)
	day += days
	if floori(float(day - 1) / DAYS_PER_WEEK) != previous_week:
		_bought_this_week.clear()
		_sold_this_week.clear()


func _count(orders: Dictionary, port_id: String, good_id: String) -> void:
	var market: Dictionary = orders.get_or_add(port_id, {})
	market[good_id] = market.get(good_id, 0) + 1
