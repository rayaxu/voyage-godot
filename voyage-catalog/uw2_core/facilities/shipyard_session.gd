class_name UW2ShipyardSession
extends "res://uw2_core/facilities/facility_session.gd"

const Fleet := preload("res://uw2_core/fleet_service.gd")
const Economy := preload("res://uw2_core/economy_service.gd")
const Yard := preload("res://shipyard.gd")
const Fittings := preload("res://fleet_shipyard.gd")
const SLOT := Fleet.YARD_SLOT
const MENUS := [
	{"id": "new_build", "label": "新造船", "operations": ["construction_catalog", "quote_construction", "order_ship", "collect_ship"]},
	{"id": "used_ships", "label": "二手船", "operations": ["used_ships", "buy_used_ship"]},
	{"id": "sell_ship", "label": "卖船", "operations": ["sell_ship"]},
	{"id": "refit", "label": "改造", "operations": ["layout", "arm", "figurehead", "rig", "rename"]},
	{"id": "repair", "label": "修理", "operations": ["quote_repair", "repair"]},
	{"id": "invest", "label": "工业投资", "operations": ["invest"]},
]
const REFITS := {
	"layout": {"label": "调整水手铺位、炮门与货舱", "parameters": ["crew_max", "gunports"]},
	"arm": {"label": "更换火炮", "parameters": ["guns", "gun_kind"]},
	"figurehead": {"label": "更换船首像", "parameters": ["figurehead_id"]},
	"rig": {"label": "更换帆装", "parameters": ["rig"]},
	"rename": {"label": "改船名", "parameters": ["name"]},
}
const MESSAGES := {
	"order_pending": "本港已经有一艘待领取的船。", "invalid_order": "此船型、材料或船名无法提交订单。",
	"funds": "现款不足，无法办理。", "no_ready_ship": "本港没有可以领取的完工船只。",
	"fleet_full": "舰队已满，腾出船位后再来。", "unavailable": "这艘二手船已经售出，或船名无效。",
	"unknown_ship": "未找到指定船只。", "loaded_ship": "船上仍有货物或补给，请先卸载或确认连同船只出售。",
	"successor_required": "出售旗舰前请指定一艘状况完好的继任旗舰。",
	"protected_port": "首都不接受工业投资。", "limit": "金额超出当月可投资额度或现款。",
	"invalid_refit": "这项配置不适用于该船，或会挤占现有水手、火炮或货舱。",
	"ordered": "船厂已接单，完工后可在本港取船。", "collected": "新船已交付。",
	"bought_used": "二手船已加入舰队。", "sold_ship": "船只已售出。", "invested": "工业投资已登记，支持度已更新。",
	"layout": "舱容配比已调整。", "arm": "火炮已更换。", "figurehead": "船首像已更换。",
	"rig": "帆装已更换。", "rename": "船名已更改。", "repair": "船体、舵与推进装置已修复。",
}


func menu() -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	var port: Dictionary = _state.ports[str(port_id)]
	return _ok("shipyard", "这里可以造船、修整舰队和投资。", {
		"menus": MENUS.duplicate(true), "refits": REFITS.duplicate(true),
		"ships": _state.ships.duplicate(true), "flagship_id": _state.flagship_id,
		"industry": port.industry, "investment_pending": port.industry_pending,
		"investment_limit": 0 if port.protected else mini(_state.cash, Economy.MAX_INVESTMENT - int(port.industry_pending)),
		"order": _state.ship_orders.get(str(port_id), {}).duplicate(true), "cash": _state.cash,
	})


func construction_catalog() -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	var available := Fleet.construction_models(_state, port_id)
	var models: Array[Dictionary] = []
	for entry: Dictionary in Catalog.SHIPYARD.data.models:
		var model := Fleet.ship_model(entry.id)
		model.available = model.id in available
		model.materials = _materials(model.id) if model.available else []
		models.append(model)
	return _ok("construction_catalog", "船型与材料取决于本港的造船行和工业度。", {
		"models": models, "available": available, "order": _state.ship_orders.get(str(port_id), {}).duplicate(true),
	})


func _materials(model_id: String) -> Array[Dictionary]:
	var industry: int = _state.ports[str(port_id)].industry
	var grades: Array = ["ironclad"] if model_id == "md_ship_22" else Yard.campaign_materials(industry)
	var materials: Array[Dictionary] = []
	for grade: String in grades:
		materials.append({"id": grade, "name": Yard.CAMPAIGN_MATERIALS[grade]})
	return materials


func quote_construction(model_id: String, material := "teak") -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	var quote := Fleet.quote_construction(_state, port_id, model_id, material)
	if quote.is_empty():
		return _error("invalid_order", MESSAGES.invalid_order)
	return _ok("construction_quote", "这是船期与造价。", {"quote": quote, "ready_day": _visit.entry_day + int(quote.days)})


func order_ship(model_id: String, material := "teak", ship_name := "") -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	if _state.next_ship_id >= State.MAX_SEQUENCE:
		return _error("ship_id_limit", "船籍编号已用尽。")
	return _reply(Fleet.order_ship(_state, port_id, model_id, material, ship_name), MESSAGES)


func collect_ship() -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	return _reply(Fleet.collect_ship(_state, port_id), MESSAGES)


func used_ships() -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	var lots: Array[Dictionary] = []
	for index in 5:
		var offer := Fleet.used_offer(_state, port_id, index)
		if not offer.is_empty():
			offer.lot = index
			lots.append(offer)
	return _ok("used_ships", "这是本港当前有售的旧船。", {"lots": lots})


func buy_used_ship(lot: int, ship_name := "") -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	if _state.next_ship_id >= State.MAX_SEQUENCE:
		return _error("ship_id_limit", "船籍编号已用尽。")
	return _reply(Fleet.buy_used_ship(_state, port_id, lot, ship_name), MESSAGES)


func sell_ship(ship_id: String, allow_loaded := false, successor_id := "") -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	if _state.vessel(ship_id).is_empty():
		return _error("unknown_ship", MESSAGES.unknown_ship)
	if _state.ships.size() <= 1:
		return _error("last_flagship", "舰队必须保留至少一艘旗舰。")
	return _reply(Fleet.sell_ship(_state, port_id, ship_id, allow_loaded, successor_id), MESSAGES)


@warning_ignore("integer_division")
func refit_options(ship_id: String) -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	var ship := _state.vessel(ship_id)
	if ship.is_empty():
		return _error("unknown_ship", MESSAGES.unknown_ship)
	var port: Dictionary = _state.ports[str(port_id)]
	var guns: Array[Dictionary] = []
	var gun_count := mini((int(port.commerce) + int(port.industry)) / 200 + 1, Fittings.CANNONS.size())
	for gun: String in Fittings.CANNONS.keys().slice(0, gun_count):
		guns.append({"id": gun}.merged(Fittings.CANNONS[gun]))
	var figures: Array[Dictionary] = []
	for index in mini(int(port.commerce) / 100 + 1, Fittings.FIGUREHEADS.size()):
		figures.append({"id": index, "name": Fittings.FIGUREHEADS[index], "price": Fittings.figurehead_price(index)})
	var rigs: Array[Dictionary] = []
	for rig: String in Fleet.RIGS:
		var quote := Fleet.quote_refit(_state, port_id, ship_id, "rig", 0, 0, rig)
		if not quote.is_empty():
			rigs.append({"id": rig, "price": quote.price})
	return _ok("refit_options", "请按本船规格挑选改装。", {"ship": ship.duplicate(true),
		"model": Fleet.ship_model(ship.model_id), "hold_used": State.occupied_hold(ship),
		"operations": REFITS.duplicate(true), "cannons": guns, "figureheads": figures, "rigs": rigs})


func quote_refit(ship_id: String, service: String, first := 0, second := 0, detail := "") -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	var options := refit_options(ship_id)
	if not options.ok:
		return options
	if service == "arm" and not options.cannons.any(func(gun: Dictionary) -> bool: return gun.id == detail):
		return _error("unavailable_fitting", "本港没有这种火炮。")
	if service == "figurehead" and (first < 0 or first >= options.figureheads.size()):
		return _error("unavailable_fitting", "本港没有这种船首像。")
	var quote := Fleet.quote_refit(_state, port_id, ship_id, service, first, second, detail)
	if quote.is_empty():
		return _error("invalid_refit", MESSAGES.invalid_refit)
	return _ok("refit_quote", "这是工费与完工后的配置。", {"quote": quote})


func refit(ship_id: String, service: String, first := 0, second := 0, detail := "") -> Dictionary:
	var quote := quote_refit(ship_id, service, first, second, detail)
	if not quote.ok:
		return quote
	return _reply(Fleet.refit(_state, port_id, ship_id, service, first, second, detail), MESSAGES)


func quote_repair(ship_id: String) -> Dictionary:
	return quote_refit(ship_id, "repair")


func repair(ship_id: String) -> Dictionary:
	return refit(ship_id, "repair")


func invest(amount: int) -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	return _reply(Economy.invest(_state, port_id, "industry", amount), MESSAGES)
