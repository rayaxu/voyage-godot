extends RefCounted

const HULL := "zhenghe_treasure"
const YARD_PORT := 136
const PLANS_DELIVERED_STEP := 10
const SAMPLE_SENT_STEP := 8
const PREPARED_DAYS := 15
const START := "fleet_yard_ming_keel"
const WAIT := "fleet_yard_ming_wait"
const COLLECT := "fleet_yard_ming_collect"
const Yard := preload("res://shipyard.gd")
const Regional := preload("res://regional_ships.gd")


static func at_yard(game) -> bool:
	return game.captain_id == "ming" and game.current_port_id() == YARD_PORT and game._at_fleet_shipyard()


static func handover_ready(game) -> bool:
	return game.captain_id == "ming" and game.east.step >= PLANS_DELIVERED_STEP


static func prepared(game) -> bool:
	return handover_ready(game) and game.east.choices[SAMPLE_SENT_STEP] == "0"


static func project_order(captain: String, port: int, pending: Dictionary) -> bool:
	return captain == "ming" and port == YARD_PORT and pending.get("id", "") == HULL


static func quote(game) -> Dictionary:
	var industry: int = game.economy.port_state(YARD_PORT).get("industry", 0)
	var build := Yard.campaign_build(HULL, "teak")
	build.days = maxi(1, Yard.delivery_days(int(build.duration), industry) - (PREPARED_DAYS if prepared(game) else 0))
	return build


static func requirement_rows(game) -> String:
	var industry: int = game.economy.port_state(YARD_PORT).get("industry", 0)
	var target: Dictionary = Regional.entries[HULL]
	var supplies: Dictionary = game.merchant_board.state.exports
	return "应天工业 %d/%d　外港销售闽杉 %d/%d、蒂多雷丁香 %d/%d。" % [
		industry, target.industry, supplies.get("min_fir", 0), target.sales.min_fir,
		supplies.get("tidore_cloves", 0), target.sales.tidore_cloves]


static func start_reason(game, build: Dictionary) -> String:
	if not handover_ready(game):
		return "在伦敦取得西洋战船图后才能立项。"
	if game.ming_treasure_delivered or game._held_hulls().has(HULL):
		return "本航程的郑和宝船已有领造登记。"
	if not game.merchant_board.active():
		return "等待商会登记供料。"
	if game.merchant_realm.yard_busy(YARD_PORT) or not game._fleet_yard.contract(str(YARD_PORT)).is_empty():
		return "应天船台仍有订单，请先处理。"
	var industry: int = game.economy.port_state(YARD_PORT).get("industry", 0)
	if not Regional.eligible(HULL, YARD_PORT, industry, 1, {}, {"exports":game.merchant_board.state.exports}):
		return "工业或商会供料记录未达要求。"
	if game.balance < int(build.price):
		return "携金不足。"
	if game._bank_elapsed_days + int(build.days) > game.CalendarState.MAX_DAYS:
		return "剩余航程不足以完成建造。"
	return ""


static func card(game) -> Dictionary:
	if not at_yard(game):
		return {}
	var pending: Dictionary = game._fleet_yard.contract(str(YARD_PORT))
	var ordered := project_order(game.captain_id, YARD_PORT, pending)
	var build := Yard.ordered_ship(pending) if ordered else quote(game)
	var row: Dictionary = game._shipyard_hull_card(build)
	row["ship_note"] = "复造专案 · 每航程一次"
	row["status"] = "待开工" if handover_ready(game) else "待取船图"
	row["progress"] = requirement_rows(game)
	row["reason"] = ""
	row["confirm"] = "签单开工"
	row["action"] = START
	if ordered:
		var remaining := maxi(0, int(pending.ready_day) - int(game._bank_elapsed_days))
		var date: Vector3i = game.calendar_date(int(pending.ready_day))
		row["status"] = "建造中 · 余 %d 天" % remaining if remaining > 0 else "已完工 · 待领取"
		row["progress"] = "交付日 %d 年 %d 月 %d 日。领取时须在应天船厂，舰队须留有空位。" % [date.x,date.y,date.z]
		row["price"] = 0
		row["days"] = remaining
		row["action"] = WAIT if remaining > 0 else COLLECT
		row["confirm"] = "等待交付日" if remaining > 0 else "领取郑和宝船"
		if remaining == 0 and not game.realm_ship_room():
			row["reason"] = "舰队船位已满。请在出港所系留护航船，或在船厂卖出护航船。"
	elif game.ming_treasure_delivered:
		row["status"] = "已领取"
		row["action"] = ""
		row["price"] = 0
		row["confirm"] = "已完成"
		row["progress"] = "复造已经结算。去向由船队、系留或贸易分舰队账簿记录。"
	else:
		row["reason"] = start_reason(game, build)
		if handover_ready(game):
			var preparation := "寄回的船样已备料，工期缩短 %d 天。" % PREPARED_DAYS if prepared(game) else "船样随浅道图送达，工期按标准核定。"
			row["progress"] += "\n%s　造船 %d 天。" % [preparation, build.days]
	return row


static func fleet_copies(flagship: String, escorts: Array, docks: Dictionary, convoys: Array) -> int:
	var copies := int(flagship == HULL)
	for ship: Dictionary in escorts:
		copies += int(ship.get("type") == HULL)
	for dock: Array in docks.values():
		for ship: Dictionary in dock:
			copies += int(ship.get("type") == HULL)
	for fleet: Dictionary in convoys:
		copies += int(fleet.ship.get("type") == HULL)
		copies += int(fleet.get("guard", {}).get("ship", {}).get("type") == HULL)
		for extra: Dictionary in fleet.get("branch", {}).get("extra", []):
			copies += int(extra.ship.get("type") == HULL)
	return copies
