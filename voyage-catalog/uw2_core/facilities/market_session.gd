class_name UW2MarketSession
extends "res://uw2_core/facilities/facility_session.gd"

const Economy := preload("res://uw2_core/economy_service.gd")
const SLOT := Economy.MARKET_SLOT
const TRADE_MESSAGES := {
	"invalid_order": "请选择有效的货品、船只和数量。",
	"limit": "可交易数量不足，请检查货舱、库存或现款。",
	"empty_hold": "船队没有可出售的商品。",
	"cannot_quote_all": "有商品无法报价，整批交易未成交。",
	"quoted": "已取得报价。", "bought": "货物已装船。",
	"sold": "货款已入账。", "sold_all": "全船队的商品已售出。",
}


func snapshot() -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	var port: Dictionary = _state.ports[str(port_id)]
	var bids: Array[Dictionary] = []
	var asks: Array[Dictionary] = []
	var prices: Array[Dictionary] = []
	var cargo := {}
	for ship: Dictionary in _state.ships:
		for key: String in ship.cargo:
			cargo[key] = int(cargo.get(key, 0)) + int(ship.cargo[key])
	for good in Catalog.GOODS_COUNT:
		var row := Economy.market_definition(port_id, good)
		row.buy = Economy.unit_price(_state, port_id, good, true)
		row.sell = Economy.unit_price(_state, port_id, good, false)
		row.index = port.price_indices[row.group]
		row.owned = int(cargo.get(str(good), 0))
		prices.append(row)
		if row.buy > 0:
			asks.append(row.duplicate())
		if row.owned > 0:
			bids.append(row.duplicate())
	return _ok("market", "这是本港的货单与行情。", {
		"buy": asks, "sell": bids, "prices": prices, "cash": _state.cash,
		"price_indices": port.price_indices.duplicate(), "commerce": port.commerce,
		"tax_exempt": port.owner < State.NATION_COUNT and 35 + int(port.owner) in _state.inventory,
		"trade_blocked": bool(_visit.context.get("trade_blocked", false)),
		"haggle_attempts": int(_visit.context.get("haggle_attempts", 0)),
		"investment_pending": port.commerce_pending, "investment_limit": 0 if port.protected else mini(_state.cash, Economy.MAX_INVESTMENT - int(port.commerce_pending)),
		"shares": port.shares.duplicate(),
	})


func _trade_issue() -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	if _visit.context.get("trade_blocked", false):
		return _error("trade_blocked", "掌柜拒绝在这趟访问中继续买卖。")
	return {}


func quote_trade(good: int, buying: bool, quantity: int, ship_id := "") -> Dictionary:
	var issue := _trade_issue()
	if not issue.is_empty():
		return issue
	return _reply(Economy.quote_trade(_state, port_id, good, buying, quantity, ship_id), TRADE_MESSAGES)


func buy(good: int, quantity: int, ship_id := "") -> Dictionary:
	var issue := _trade_issue()
	if not issue.is_empty():
		return issue
	return _reply(Economy.buy(_state, port_id, good, quantity, ship_id), TRADE_MESSAGES)


func sell(good: int, quantity: int, ship_id := "") -> Dictionary:
	var issue := _trade_issue()
	if not issue.is_empty():
		return issue
	return _reply(Economy.sell(_state, port_id, good, quantity, ship_id), TRADE_MESSAGES)


func quote_sell_all() -> Dictionary:
	var issue := _trade_issue()
	if not issue.is_empty():
		return issue
	return _reply(Economy.quote_sell_all(_state, port_id), TRADE_MESSAGES)


func sell_all_cargo() -> Dictionary:
	var issue := _trade_issue()
	if not issue.is_empty():
		return issue
	return _reply(Economy.sell_all_cargo(_state, port_id), TRADE_MESSAGES)


## Record a concession in the visit's M1 price overrides. Further offers in
## the same visit reduce the merchant's patience, including across goods.
@warning_ignore("integer_division")
func haggle(good: int, buying: bool, percent := 10) -> Dictionary:
	var issue := _trade_issue()
	if not issue.is_empty():
		return issue
	var price := Economy.unit_price(_state, port_id, good, buying)
	if price <= 0 or percent < 1 or percent > Economy.MAX_HAGGLE:
		return _error("invalid_offer", "这项货品没有有效报价，或出价幅度超出范围。")
	var key := "%d/%s" % [good, "buy" if buying else "sell"]
	var offers: Variant = _visit.context.get("haggles", {})
	var records: Dictionary = offers if offers is Dictionary else {}
	if records.has(key):
		return _error("already_negotiated", "这一项商品的价格已经谈过了。", {"price": price})
	var admiral: Dictionary = _state.officers[_state.admiral_id()]
	var charm := clampi(int(admiral.stats.get("魅力", 0)), 0, 100)
	var knowledge := int(admiral.stats.get("知识", 0))
	var negotiator: String = admiral.id
	for officer: Dictionary in _state.officers.values():
		if officer.role == "accountant":
			var ability := int(officer.stats.get("知识", 0)) + (15 if int(officer.get("skills", 0)) & 2 else 0)
			if ability > knowledge:
				knowledge = ability
				negotiator = officer.id
	var attempts := int(_visit.context.get("haggle_attempts", 0)) + 1
	var patience := attempts - 1
	var owner: int = _state.ports[str(port_id)].owner
	var rank_bonus := _state.rank if owner == _state.nation_id else 0
	var concession := clampi(5 + charm / 12 + knowledge / 18 + rank_bonus - 2 * patience, 1, Economy.MAX_HAGGLE)
	var chance := clampi(25 + (charm + knowledge) / 2 - 3 * percent - 8 * patience, 5, 95)
	var accepted := _state.draw("haggle", 100) < chance
	var adjustment := mini(percent, concession) * (-1 if buying else 1) if accepted else 0
	records[key] = {"adjustment": adjustment, "accepted": accepted, "officer_id": negotiator}
	_visit.context.haggles = records
	_visit.context.haggle_attempts = attempts
	_visit.context.trade_blocked = not accepted
	var terms := {"before": price, "price": Economy.unit_price(_state, port_id, good, buying),
		"adjustment": adjustment, "officer_id": negotiator, "attempts": attempts,
		"chance": chance, "concession": concession, "trade_blocked": not accepted}
	if not accepted:
		return _error("declined", "掌柜被这次出价惹恼了，本趟买卖到此为止。", terms)
	return _ok("accepted", "掌柜接受了议价。", terms)


func invest(amount: int) -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	return _reply(Economy.invest(_state, port_id, "commerce", amount), {
		"protected_port": "首都不接受商业投资。", "limit": "金额超出当月可投资额度或现款。",
		"invested": "商业投资已登记，支持度已更新。",
	})
