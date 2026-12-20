class_name UW2GuildPalaceSession
extends "res://uw2_core/facilities/facility_session.gd"

const Guild := preload("res://guild_jobs.gd")
const Court := preload("res://court.gd")
const Fleet := preload("res://uw2_core/fleet_service.gd")
const Outfitter := preload("res://outfitter.gd")
const Population := preload("res://recruit_population.gd")
const Diplomacy := preload("res://diplomacy.gd")
const PALACE_SLOT := 5
const GUILD_SLOT := 6
const GUILD_COUNTERS := [0, 1, 4, GUILD_SLOT, 8]
const ENEMY_RELATION := 20
const CHART_PRICE := 1000
const TREASURE_CONTACTS := [[31, 84], [23, 102]]


func available_jobs() -> Dictionary:
	if not _active([GUILD_SLOT]):
		return _inactive()
	var offers: Array[Dictionary] = []
	if not _live_job_id(_state).is_empty():
		return _ok("guild_board", "先结清手上的委托，公会才会介绍下一份工作。", {"offers": offers})
	var board := Guild.new().available_at(port_id, Clock.calendar_date(_state), _navigation_total())
	var treasure_available := false
	for key: String in board:
		var entry: Dictionary = board[key]
		var id := "%d/%d/%s" % [port_id, _visit.entry_day, key]
		var offer := _make_offer(id, entry)
		if not offer.is_empty() and not _state.guild_jobs.has(id):
			offers.append(offer)
		treasure_available = treasure_available or entry.kind == "procure"
	if treasure_available:
		var id := "%d/%d/treasure" % [port_id, _visit.entry_day]
		var item := _relic_for_commission(port_id + _visit.entry_day)
		var contact := _treasure_contact()
		if item >= 0 and not contact.is_empty() and not _state.guild_jobs.has(id):
			offers.append({"id": id, "kind": "treasure", "label": "寻宝采购", "board_port": port_id,
				"origin_port": port_id, "origin_slot": GUILD_SLOT, "destination_port": port_id, "delivery_slot": GUILD_SLOT,
				"item_id": item, "item_name": Outfitter.item(item).name, "seller": contact.record, "reward": 6000, "adventure": 250})
	return _ok("guild_board", "公会张贴了今天的委托。", {"offers": offers})


func _navigation_total() -> int:
	var admiral: Dictionary = _state.officers[_state.admiral_id()]
	return int(admiral.stats["航海等级"]) + int(admiral.get("navigation_xp", 0))


func _make_offer(id: String, entry: Dictionary) -> Dictionary:
	var kind: String = entry.kind
	var terms := Guild.terms_for(entry)
	var origin_slot := Guild.origin_slot(kind)
	var delivery_slot := Guild.delivery_slot(kind)
	var origin := port_id if kind in ["letter", "hunt"] else _eligible_counter(
		int(terms.origin), origin_slot, 42 if kind in ["transport", "procure"] else Catalog.PORT_COUNT)
	var destination := -1
	match kind:
		"letter": destination = _eligible_counter(int(entry.port), delivery_slot, Catalog.PORT_COUNT, port_id)
		"transport": destination = _eligible_counter(int(terms.destination), delivery_slot, Catalog.PORT_COUNT, origin)
		"procure": destination = origin
	if origin < 0 or (destination < 0 and kind in ["letter", "transport", "procure"]):
		return {}
	var offer := {"id": id, "kind": kind, "label": Guild.LABELS[kind], "board_port": port_id,
		"origin_port": origin, "origin_slot": origin_slot, "destination_port": destination, "delivery_slot": delivery_slot,
		"reward": terms.reward, "trade": terms.get("trade", 0), "piracy": terms.get("piracy", 0),
		"adventure": terms.get("adventure", 0)}
	if kind in ["transport", "procure"]:
		var quote := Guild.merchant_quote(kind, origin, Clock.calendar_date(_state), _navigation_total(), _freight_space())
		offer.merge({"good": quote[0], "quantity": quote[1], "good_name": Catalog.MARKETS.data.names[quote[0]],
			"advance": terms.get("advance", 0)})
	if kind == "debt":
		offer.principal = terms.principal
	return offer


static func _eligible_counter(target: int, room: int, end: int, exclude := -1) -> int:
	for distance in end:
		for port: int in [target - distance, target + distance]:
			if port < 0 or port >= end or port == exclude or Catalog.PORTS.data[port].locked:
				continue
			if not Catalog.door_approach(port, room).is_empty():
				return port
	return -1


func active_jobs() -> Dictionary:
	if not _active(GUILD_COUNTERS):
		return _inactive()
	var jobs: Array[Dictionary] = []
	for job: Dictionary in _state.guild_jobs.values():
		if job.get("facility_job", false) and job.phase != "settled":
			var current := job.duplicate(true)
			var debtor: Dictionary = _state.officers.get(job.get("debtor_id", ""), {})
			if not debtor.is_empty():
				current.destination_port = debtor.port
				current.delivery_slot = debtor.facility
			jobs.append(current)
	return _ok("guild_jobs", "这是尚未结清的委托。", {"jobs": jobs})


static func _live_job_id(state: State) -> String:
	for id: String in state.guild_jobs:
		var job: Dictionary = state.guild_jobs[id]
		if job.get("facility_job", false) and job.phase != "settled":
			return id
	return ""


func accept_job(id: String) -> Dictionary:
	var board := available_jobs()
	if not board.ok:
		return board
	for offer: Dictionary in board.offers:
		if offer.id != id:
			continue
		if not Clock.start_guild_deadline(_state, id, Guild.TERM_MONTHS):
			break
		var job: Dictionary = _state.guild_jobs[id]
		var referral: bool = offer.kind in ["transport", "procure", "debt"]
		job.merge(offer.merged({"facility_job": true, "stage": "referral" if referral else "delivery", "units": 0,
			"accepted_day": _visit.entry_day, "advance_paid": 0}))
		var line := "请先到委托人所在的柜台确认细节。" if referral else "委托已受理，请在约定期限内交付。"
		return _ok("job_accepted", line, {"job": job.duplicate(true)})
	return _error("offer_unavailable", "当前公会没有这份可领取的委托。")


func _at_job_counter(job: Dictionary, step: String) -> bool:
	return _state.at_facility(int(job[step + "_port"]), int(job[step + "_slot"]))


func start_job(id: String) -> Dictionary:
	if not _active(GUILD_COUNTERS):
		return _inactive()
	var job: Dictionary = _state.guild_jobs.get(id, {})
	if not job.get("facility_job", false) or job.phase != "active" or job.stage != "referral":
		return _error("no_referral", "当前没有这份待确认的委托。")
	if not _at_job_counter(job, "origin"):
		return _error("wrong_counter", "请到委托人所在港口的指定柜台确认。", {"port_id": job.origin_port, "slot": job.origin_slot})
	match job.kind:
		"transport", "procure":
			var quote := Guild.merchant_quote(job.kind, port_id, Clock.calendar_date(_state), _navigation_total(), _freight_space())
			var good: int = quote[0]
			var quantity: int = quote[1]
			if job.kind == "transport":
				quantity = mini(quantity, _freight_space(good))
				if quantity <= 0:
					return _error("no_cargo_space", "需要腾出货舱和货位才能装运货物。")
				_load_freight(good, quantity)
			job.merge({"good": good, "good_name": Catalog.MARKETS.data.names[good], "quantity": quantity}, true)
		"debt":
			var person := _find_debtor()
			if person.is_empty():
				return _error("debtor_unavailable", "银行暂时查不到债务人。")
			job.merge({"debtor_id": person.id, "debtor_name": person.name, "destination_port": person.port,
				"delivery_slot": person.facility}, true)
	job.days_left = Clock.GUILD_MONTH_DAYS * Guild.TERM_MONTHS
	job.deadline = Clock.guild_day(_state) + int(job.days_left)
	job.stage = "delivery"
	job.advance_paid = _state.credit_cash(int(job.get("advance", 0)))
	return _ok("job_started", "委托已确认。", {"job": job.duplicate(true), "paid": job.advance_paid})


func _find_debtor() -> Dictionary:
	var eligible := {}
	for record in range(79, Catalog.OFFICER_RECORDS):
		var id := "md_crew_%03d" % record
		var person: Dictionary = _state.officers[id]
		if person.role == "candidate" and int(person.port) in range(42) and not Catalog.door_approach(person.port, person.facility).is_empty():
			eligible[record] = true
	var admiral: Dictionary = _state.officers[_state.admiral_id()]
	var record := Guild.draw_borrower(Clock.calendar_date(_state), int(admiral.stats["航海等级"]), int(admiral.get("navigation_xp", 0)), eligible)
	return _state.officers.get("md_crew_%03d" % record, {})


func _freight_space(good := -1) -> int:
	var free := 0
	for ship: Dictionary in _state.ships:
		if (ship.id != _state.flagship_id and ship.crew == 0) or (good >= 0 and ship.cargo.size() >= State.MANIFEST_SLOTS and not ship.cargo.has(str(good))):
			continue
		free += int(ship.hold) - State.occupied_hold(ship)
	return free


func _load_freight(good: int, units: int) -> void:
	var key := str(good)
	var remaining := units
	for ship: Dictionary in _state.ships:
		if (ship.id != _state.flagship_id and ship.crew == 0) or (ship.cargo.size() >= State.MANIFEST_SLOTS and not ship.cargo.has(key)):
			continue
		var amount := mini(remaining, int(ship.hold) - State.occupied_hold(ship))
		if amount > 0:
			ship.cargo[key] = int(ship.cargo.get(key, 0)) + amount
			remaining -= amount
		if remaining == 0:
			return


func _cargo_units(good: int) -> int:
	var total := 0
	for ship: Dictionary in _state.ships:
		total += int(ship.cargo.get(str(good), 0))
	return total


func _take_cargo(good: int, units: int) -> void:
	var remaining := units
	var key := str(good)
	for ship: Dictionary in _state.ships:
		var aboard := int(ship.cargo.get(key, 0))
		var unloaded := mini(aboard, remaining)
		if unloaded > 0:
			if unloaded == aboard:
				ship.cargo.erase(key)
			else:
				ship.cargo[key] = aboard - unloaded
			remaining -= unloaded
		if remaining == 0:
			return


func deliver_job(id: String) -> Dictionary:
	if not _active(GUILD_COUNTERS):
		return _inactive()
	var job: Dictionary = _state.guild_jobs.get(id, {})
	if not job.get("facility_job", false) or job.phase != "active" or job.stage != "delivery":
		return _error("job_unavailable", "当前没有这份可交付的委托。")
	if job.kind == "hunt":
		return _error("victory_required", "取得讨伐海盗的战果后再回来。")
	if job.kind == "debt":
		var collection := _collect_debt(job)
		if not collection.ok:
			return collection
	elif not _state.at_facility(job.destination_port, job.delivery_slot):
		return _error("wrong_counter", "请到委托指定的港口和柜台交付。", {"port_id": job.destination_port, "slot": job.delivery_slot})
	elif job.kind in ["procure", "transport"]:
		var needed := int(job.quantity) - int(job.units)
		var delivered := mini(needed, _cargo_units(job.good))
		if delivered == 0:
			return _error("cargo_shortfall", "货舱没有所需货品。", {"remaining": needed})
		_take_cargo(job.good, delivered)
		job.units += delivered
		if delivered < needed:
			return _ok("partial_delivery", "已验收一批货物，仍有欠交数量。", {"delivered": delivered, "remaining": needed - delivered})
	elif job.kind == "treasure":
		if job.item_id not in _state.inventory:
			return _error("treasure_required", "请带着委托指定的宝物来公会。")
		_state.inventory.erase(job.item_id)
	_mark_delivered(_state, job)
	return _ok("job_delivered", "交付已验收，可以领取报酬。", {"job": job.duplicate(true)})


func _collect_debt(job: Dictionary) -> Dictionary:
	var debtor: Dictionary = _state.officers.get(job.get("debtor_id", ""), {})
	var present := Fleet.officer_offers(_state).any(func(candidate: Dictionary) -> bool: return candidate.id == job.debtor_id)
	if not present or debtor.is_empty():
		return _error("debtor_absent", "债务人此刻没在场。", {"port_id": debtor.get("port", -1), "slot": debtor.get("facility", -1)})
	var cost := int(Population.DRINK_QUOTES[port_id]) if slot == 1 else 0
	if cost > _state.cash:
		return _error("funds", "没有足够的钱请债务人喝一杯。", {"cost": cost})
	_state.cash -= cost
	job.principal_paid = _state.credit_cash(int(job.principal))
	return _ok("debt_collected", "债款已经收回。")


static func _mark_delivered(state: State, job: Dictionary) -> void:
	job.phase = "claim"
	job.stage = "delivered"
	job.days_left = 0
	job.delivered_day = state.elapsed_days


func claim_job(id: String) -> Dictionary:
	if not _active(GUILD_COUNTERS):
		return _inactive()
	var job: Dictionary = _state.guild_jobs.get(id, {})
	if not job.get("facility_job", false) or job.phase != "claim":
		return _error("job_unavailable", "这份委托还不能结算报酬。")
	if not _at_job_counter(job, "origin"):
		return _error("wrong_counter", "请到委托的签发柜台结算报酬。", {"port_id": job.origin_port, "slot": job.origin_slot})
	var late: bool = job.kind == "debt" and Clock.guild_day(_state) > int(job.deadline)
	if job.kind == "debt":
		var principal: int = job.principal
		if _state.cash < principal:
			var trade: int = _state.fame.trade
			_state.fame.trade = Guild.reduced_fame(trade, 5)
			_close_job(job, "defaulted")
			return _ok("principal_default", "本金不足，银行已按违约结算。", {
				"paid": 0, "principal": principal, "trade_lost": trade - int(_state.fame.trade),
			})
		_state.cash -= principal
	var fame_awarded := {}
	if not late:
		for kind: String in State.FAME_KINDS:
			var before: int = _state.fame[kind]
			_state.fame[kind] = mini(State.FAME_CAP, before + int(job.get(kind, 0)))
			fame_awarded[kind] = int(_state.fame[kind]) - before
	var reward := int(job.reward) >> int(late)
	var paid := _state.credit_cash(reward)
	_close_job(job, "completed")
	return _ok("job_settled", "已领取逾期减半的报酬。" if late else "公会委托已结清。", {"reward": reward, "paid": paid, "fame": fame_awarded})


func settle_job(id: String, cancel := false) -> Dictionary:
	if not _active(GUILD_COUNTERS):
		return _inactive()
	var job: Dictionary = _state.guild_jobs.get(id, {})
	if not job.get("facility_job", false) or job.phase not in ["active", "expired"] or (not cancel and job.phase != "expired"):
		return _error("job_unavailable", "没有这份可按违约或逾期结算的委托。")
	if not _at_job_counter(job, "origin") and not _state.at_facility(int(job.board_port), GUILD_SLOT):
		return _error("wrong_counter", "请返回介绍委托的公会或签发柜台办理。")
	var expired: bool = job.phase == "expired"
	var retained := 8 if expired else 9
	var refunded := mini(_state.cash, int(job.advance_paid))
	var before := _state.fame.duplicate()
	_state.cash -= refunded
	if job.kind != "hunt" and not (job.kind == "transport" and expired and _at_job_counter(job, "origin")):
		_state.fame.trade = Guild.reduced_fame(_state.fame.trade, retained)
	if job.kind in ["hunt", "debt"]:
		_state.fame.piracy = Guild.reduced_fame(_state.fame.piracy, retained)
	var code := "expired" if expired else "cancelled"
	_close_job(job, code)
	return _ok(code, "逾期委托已结清。" if expired else "已放弃委托。", {"refunded": refunded,
		"trade_lost": int(before.trade) - int(_state.fame.trade), "piracy_lost": int(before.piracy) - int(_state.fame.piracy)})


func _close_job(job: Dictionary, outcome: String) -> void:
	job.phase = "settled"
	job.stage = outcome
	job.days_left = 0
	job.settled_day = _visit.entry_day


func _relic_for_commission(offset: int) -> int:
	var profile: Dictionary = Catalog.CAPTAIN_ATTRIBUTES.data[_state.captain_id]
	var order: Array = profile.royal_order
	var royal: Dictionary = _state.flags.get("royal_commission", {})
	var guild: Dictionary = _state.guild_jobs.get(_live_job_id(_state), {})
	var excavated: Dictionary = _state.discoveries.get("treasures", {})
	for step in order.size():
		var relic := int(order[(offset + step) % order.size()])
		if relic != royal.get("treasure") and relic != guild.get("item_id") and (not excavated.has(str(relic)) or relic in _state.inventory):
			return relic
	return -1


func _treasure_contact() -> Dictionary:
	for pair: Array in TREASURE_CONTACTS:
		var record := int(pair[1])
		var person: Dictionary = _state.officers["md_crew_%03d" % record]
		if person.role == "candidate" and person.port >= 0 and not Catalog.door_approach(person.port, person.facility).is_empty():
			return {"guild": int(pair[0]), "record": record}
	return {}


func _treasure_order(id: String) -> Dictionary:
	if id.is_empty():
		var royal: Dictionary = _state.flags.get("royal_commission", {})
		return royal if royal.get("kind") == "treasure" else {}
	var job: Dictionary = _state.guild_jobs.get(id, {})
	return job if job.get("kind") == "treasure" and job.get("phase") == "active" else {}


## An empty ID selects the royal commission. Guild procurements use their job ID.
func treasure_clue(id := "") -> Dictionary:
	if not _active([GUILD_SLOT]):
		return _inactive()
	var order := _treasure_order(id)
	if order.is_empty():
		return _error("no_treasure_order", "你手上没有需要打听的寻宝委托。")
	var guild: int = order.get("guild", order.get("board_port", -1))
	if guild != port_id:
		return _ok("treasure_referral", "请去%s的公会打听藏宝图。" % Catalog.PORTS.data[guild].name, {"port_id": guild})
	var item: int = order.get("item_id", order.get("treasure", -1))
	var chart := item - 10
	if item in _state.inventory or chart in _state.inventory:
		return _ok("treasure_lead_acquired", "你的行囊里已经有宝物或对应的藏宝图。", {"item_id": item, "chart_id": chart})
	var contact := _treasure_contact()
	if contact.is_empty():
		return _error("seller_unavailable", "公会目前联系不上卖图的航海士。")
	var record: int = order.get("seller", contact.record)
	var seller: Dictionary = _state.officers["md_crew_%03d" % record]
	if seller.role != "candidate" or seller.port < 0 or Catalog.door_approach(seller.port, seller.facility).is_empty():
		record = contact.record
		seller = _state.officers["md_crew_%03d" % record]
	order.seller = record
	order.chart_lead = true
	return _ok("treasure_clue", "%s手里有一张图。请到%s找这位航海士。" % [seller.name, Catalog.PORTS.data[seller.port].name],
		{"officer_id": seller.id, "port_id": seller.port, "slot": seller.facility, "chart_id": chart, "price": CHART_PRICE})


func buy_treasure_chart(officer_id: String, id := "") -> Dictionary:
	if not _active([Fleet.TAVERN_SLOT, Fleet.INN_SLOT]):
		return _inactive()
	var order := _treasure_order(id)
	if order.is_empty() or not order.get("chart_lead", false) or officer_id != "md_crew_%03d" % int(order.seller):
		return _error("no_treasure_lead", "请先向公会打听这张藏宝图。")
	if not Fleet.officer_offers(_state).any(func(person: Dictionary) -> bool: return person.id == officer_id):
		return _error("seller_unavailable", "持图的航海士现在不在这里。")
	var item: int = order.get("item_id", order.get("treasure", -1))
	var chart := item - 10
	if chart in _state.inventory or item in _state.inventory or _state.discoveries.get("treasures", {}).has(str(item)):
		return _error("treasure_lead_acquired", "这张藏宝图已经入手或发掘。")
	if _state.inventory.size() >= Outfitter.PACK_LIMIT or _state.cash < CHART_PRICE:
		return _error("chart_purchase_limit", "请备齐 1000 金币和一个道具空位。")
	_state.cash -= CHART_PRICE
	_state.inventory.append(chart)
	var person: Dictionary = _state.officers[officer_id]
	return _ok("treasure_chart_bought", "这张藏宝图交给你了，愿你找到图上的宝物。", {
		"chart_id": chart, "paid": CHART_PRICE, "speaker": person.name, "portrait_key": person.portrait_id,
	})


## The combat domain sends the defeated fleet's ID after victory is committed.
static func record_naval_victory(state: State, fleet_id: String) -> Dictionary:
	var fleet: Dictionary = state.ai_fleets.get(fleet_id, {})
	if fleet.is_empty() or fleet.get("commander_id", "").is_empty():
		return _error("unknown_fleet", "找不到这支有提督的舰队。")
	var credited: Array[String] = []
	var id := _live_job_id(state)
	var job: Dictionary = state.guild_jobs.get(id, {})
	if fleet.nation == State.NEUTRAL and job.get("kind") == "hunt" and job.phase == "active" and Clock.guild_day(state) <= int(job.deadline):
		_mark_delivered(state, job)
		credited.append(id)
	var commission: Dictionary = state.flags.get("royal_commission", {})
	if commission.get("kind") == "naval" and commission.adversary == fleet.nation and commission.victories == 0:
		commission.victories = 1
		credited.append("royal_commission")
	if credited.is_empty():
		return _error("no_matching_commission", "这支舰队不属于当前委托目标。")
	return _ok("victory_recorded", "战果已计入委托。", {"jobs": credited})


static func _has_invitation(state: State, issuer: int) -> bool:
	if issuer != state.nation_id or state.flags.get("pirate_colors", false):
		return false
	if int(state.flags.get("royal_invitation", -1)) == issuer or state.flags.get("royal_commission", {}).get("nation") == issuer:
		return true
	var needed := Court.next_rank_fame(state.rank)
	return needed > 0 and int(state.fame[Court.leading_career(state.fame)]) >= needed


func _active_palace() -> bool:
	var issuer := Court.issuer_at(port_id)
	if issuer == Court.JAPAN and _state.flags.get("japan_warrant", false):
		return false
	return (issuer in range(_state.nations.size()) and _active([Catalog.palace_slot(port_id)])
		and not _visit.context.has("palace_denied"))


static func palace_gate(state: State, port: int) -> Dictionary:
	var issuer := Court.issuer_at(port)
	if issuer not in range(state.nations.size()):
		return _error("no_court", "本港没有受理晋见的王室柜台。")
	if issuer == Court.JAPAN and state.flags.get("japan_warrant", false):
		return _error("japan_warrant", "幕府追牒尚未撤销。")
	var flag := state.fleet_flag()
	if issuer != flag and state.flag_relation(issuer, flag) <= ENEMY_RELATION:
		return _error("enemy_guard", "敌国卫兵拦住去路，王宫拒绝入内。")
	if state.rank == 0 and flag != State.NEUTRAL and not state.stateless() and not _has_invitation(state, issuer):
		return _error("audience_credentials", "卫兵要求出示本国召见通知或爵位凭证。")
	var standing: int = state.nations[issuer].standing
	if standing <= 80 and state.draw("visit", 100) > standing:
		return _error("enemy_guard", "卫兵认出了你的旗号，拒绝你入宫。")
	return _ok("palace_admitted", "卫兵准许你进宫。")


func palace_status() -> Dictionary:
	if not _active_palace():
		return _inactive()
	var issuer := Court.issuer_at(port_id)
	var nation: Dictionary = _state.nations[issuer]
	return _ok("palace", "侍从在前厅等候。", {"nation": issuer, "name": nation.name,
		"home_court": _state.nation_id == issuer and not _state.flags.get("pirate_colors", false),
		"standing": nation.standing, "rank": _state.rank, "invited": _has_invitation(_state, issuer),
		"audience": _visit.context.get("audience", false), "commission": {} if _state.stateless() else _state.flags.get("royal_commission", {}).duplicate(true),
		"tax_permit": _state.has_permit(issuer, true), "privateer_permit": _state.has_permit(issuer, false),
		"nationality_pending": _visit.context.get("nationality_pending", -1) == issuer})


func request_audience() -> Dictionary:
	var status := palace_status()
	if not status.ok:
		return status
	var issuer: int = status.nation
	if status.invited and status.commission.is_empty():
		_state.flags.royal_invitation = issuer
	_visit.context.audience = true
	var title := "总督" if issuer in [4, 5] else ("苏丹" if issuer == 2 else "国王")
	var greeting := "你来得正好，王室有事相托。" if status.invited and status.commission.is_empty() else "免礼，你今日有何来意？"
	return _ok("audience", greeting, {"nation": issuer, "speaker": str(status.name) + title, "title": title,
		"home_court": status.home_court, "commission": status.commission})


func _audience_issue() -> Dictionary:
	if not _active_palace():
		return _inactive()
	if _state.stateless():
		return _error("no_royal_affiliation", "无国籍时不能办理本国敕命。")
	if not _visit.context.get("audience", false):
		return _error("audience_required", "请先通过侍从请求晋见。")
	return {}


func _court() -> Court:
	var court := Court.new()
	court.rank = _state.rank
	court.invitation = int(_state.flags.get("royal_invitation", -1))
	court.commission = _state.flags.get("royal_commission", {}).duplicate(true)
	return court


func _store_court(court: Court) -> void:
	_state.rank = court.rank
	_state.flags.royal_invitation = court.invitation
	_state.flags.royal_commission = court.commission.duplicate(true)


func accept_commission() -> Dictionary:
	var issue := _audience_issue()
	if not issue.is_empty():
		return issue
	var issuer := Court.issuer_at(port_id)
	var court := _court()
	var date_choice := _visit.entry_day + _state.rank
	var good := int(Catalog.MARKET_RULES.data.ports[port_id].special) if port_id < Catalog.PORT_COUNT else -1
	var allies: int = _state.nations[issuer].owned_ports
	var enemy := int(Diplomacy.RIVALS[issuer])
	if enemy >= State.NATION_COUNT:
		enemy = (issuer + 1) % State.NATION_COUNT
	var objective := {"adversary": enemy, "discoveries": _state.discoveries.get("findings", {}).size(),
		"cargo_units": 10 + (_visit.entry_day + _state.rank * 7) % 11}
	var assignment := date_choice % 4
	var career := Court.leading_career(_state.fame)
	if career == "trade" and _state.rank > 0 and assignment >= 2:
		objective.envoy = "letter" if assignment == 2 else "treaty"
	elif career == "adventure" and assignment >= 2:
		var relic := _relic_for_commission(date_choice)
		var contact := _treasure_contact()
		if relic >= 0 and not contact.is_empty():
			objective.treasure = {"treasure": relic, "guild": contact.guild, "seller": contact.record}
	var flag := _state.fleet_flag()
	if not court.begin_commission(issuer, flag, _state.fame, allies, good, date_choice % 2 == 0 or good < 0, objective):
		return _error("no_commission", "目前没有适合由你领取的本国敕命。")
	_store_court(court)
	return _ok("commission_accepted", "王室敕命已领受。", {"commission": court.commission.duplicate(true)})


func deliver_envoy() -> Dictionary:
	var issue := _audience_issue()
	if not issue.is_empty():
		return issue
	var issuer := Court.issuer_at(port_id)
	var court := _court()
	if not court.deliver(issuer):
		return _error("no_envoy", "没有要呈交给本国君主的国书或条约。")
	var home: int = court.commission.nation
	var relation := mini(100, int(_state.relations[home][issuer]) + (10 if court.commission.kind == "treaty" else 5))
	_state.relations[home][issuer] = relation
	_state.relations[issuer][home] = relation
	_store_court(court)
	return _ok("envoy_delivered", "已收到答复，请返回派遣你的王室复命。", {"relation": relation})


func report_commission() -> Dictionary:
	var issue := _audience_issue()
	if not issue.is_empty():
		return issue
	var issuer := Court.issuer_at(port_id)
	var court := _court()
	var commission: Dictionary = court.commission.duplicate(true)
	if commission.get("nation") != issuer:
		return _error("no_commission", "这里没有等候你复命的敕命。")
	var good: int = commission.good
	var relic := int(commission.get("treasure", -1))
	if commission.kind == "treasure":
		if relic not in _state.inventory:
			return _error("commission_incomplete", "请带回敕命指定的宝物。", {"commission": commission})
		court.commission.phase = 5
	var allies: int = _state.nations[issuer].owned_ports
	if not court.complete_commission(issuer, _state.fame, allies, _cargo_units(good), _state.discoveries.get("findings", {}).size()):
		return _error("commission_incomplete", "敕命尚未达成，请备齐所需成果后再来。", {"commission": commission})
	if good >= 0:
		_take_cargo(good, commission.target)
	if relic >= 0:
		_state.inventory.erase(relic)
	_store_court(court)
	return _ok("promoted", "王室已验收成果，并晋升了你的爵位。", {"rank": _state.rank, "commission": commission})


func request_permit(kind: String) -> Dictionary:
	if not _active_palace():
		return _inactive()
	var issuer := Court.issuer_at(port_id)
	var flag := _state.fleet_flag()
	var permit := Outfitter.permit(issuer, kind == "tax")
	var cost := 0
	var expiry := 0
	match kind:
		"tax":
			cost = Court.tax_permit_cost(issuer, flag, _state.rank)
			expiry = Court.expiry(Clock.calendar_date(_state))
		"privateer":
			if not Court.eligible_for_privateer(issuer, flag, _state.fame):
				return _error("permit_ineligible", "私掠证由本国颁发，要求海盗声望至少 1000 且为最高声望。")
		_:
			return _error("invalid_permit", "请选择免税证或私掠证。")
	if permit.is_empty():
		return _error("permit_ineligible", "此地不能签发这份许可证。")
	if _state.has_permit(issuer, kind == "tax"):
		return _error("already_owned", "你已经持有这份许可证。")
	var extra: Array = _state.flags.get("legacy_inventory", [])
	if _state.inventory.size() + extra.size() >= Outfitter.PACK_LIMIT:
		return _error("inventory_full", "随身道具已满。")
	if cost > _state.cash:
		return _error("funds", "现款不足以支付办证费用。", {"cost": cost})
	_state.cash -= cost
	var item := int(permit.id)
	if item < Catalog.OUTFITTER.data.items.size():
		_state.inventory.append(item)
	else:
		extra.append({"index": _state.inventory.size() + extra.size(), "name": permit.name})
		_state.flags.legacy_inventory = extra
	return _ok("permit_issued", "许可证已经签发。", {"item_id": item, "cost": cost, "expiry": expiry})


@warning_ignore("integer_division")
func donate(amount: int) -> Dictionary:
	if not _active_palace():
		return _inactive()
	if amount <= 0 or amount > _state.cash:
		return _error("invalid_amount", "请选择现款能够支付的捐助金额。")
	var issuer := Court.issuer_at(port_id)
	var nation: Dictionary = _state.nations[issuer]
	var standing := mini(200, int(nation.standing) + maxi(1, amount / 1000))
	var gain := standing - int(nation.standing)
	var home := _state.nation_id
	if home != issuer:
		_state.adjust_flag_relation(home, issuer, gain / 2)
	_state.cash -= amount
	nation.standing = standing
	return _ok("donated", "王室已收下这份捐助。", {"paid": amount, "standing": standing, "gain": gain})


func request_nationality() -> Dictionary:
	if not _active_palace():
		return _inactive()
	var issuer := Court.issuer_at(port_id)
	if not _can_change_nationality(issuer):
		return _error("nationality_unavailable", "已有此国国籍，或尚有王室召见和敕命需要处理。")
	_visit.context.nationality_pending = issuer
	return _ok("nationality_offered", "请确认是否改投此国。", {"nation": issuer})


func _can_change_nationality(issuer: int) -> bool:
	if issuer == _state.fleet_flag() or (issuer == Court.JAPAN and _state.flags.get("japan_warrant", false)):
		return false
	if _state.stateless():
		return true
	return _state.flags.get("royal_commission", {}).is_empty() and int(_state.flags.get("royal_invitation", -1)) < 0


func change_nationality(confirm: bool) -> Dictionary:
	if not _active_palace():
		return _inactive()
	var issuer := Court.issuer_at(port_id)
	if int(_visit.context.get("nationality_pending", -1)) != issuer:
		return _error("no_nationality_request", "请先提交归化申请。")
	_visit.context.erase("nationality_pending")
	if not confirm:
		return _ok("nationality_cancelled", "归化申请已取消。")
	if not _can_change_nationality(issuer):
		return _error("nationality_unavailable", "请先处理仍在等待的王室事务。")
	var previous := _state.fleet_flag()
	if _state.stateless():
		_state.flags.erase("royal_invitation")
		_state.flags.erase("royal_commission")
	_state.nation_id = issuer
	_state.flags.pirate_colors = false
	_state.officers[_state.admiral_id()].nation = issuer
	_state.flags.fleet_home_port = port_id
	_visit.context.nationality_changed = issuer
	if (Court._nation_valid(previous) and previous in range(_state.nations.size())
			and int(_state.nations[previous].standing) >= 30):
		_state.nations[previous].standing -= 30
	_state.nations[issuer].standing = clampi(int(_state.nations[issuer].standing) + 10, 100, 200)
	return _ok("nationality_changed", "你已加入%s，舰队改悬该国旗帜。" % _state.nations[issuer].name,
		{"previous_nation": previous, "nation": issuer})
