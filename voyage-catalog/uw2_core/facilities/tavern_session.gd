class_name UW2TavernSession
extends "res://uw2_core/facilities/facility_session.gd"

const Fleet := preload("res://uw2_core/fleet_service.gd")
const Economy := preload("res://uw2_core/economy_service.gd")
const Gamble := preload("res://uw2_core/tavern_gamble.gd")
const Population := preload("res://recruit_population.gd")
const Outfitter := preload("res://outfitter.gd")
const SLOT := Fleet.TAVERN_SLOT
const MAX_CUPS := 50
const MAX_BET := 500
const HOST_FEE := 10
const GAMBLE_MESSAGES := {
	"round_active": "请先结算当前这局。", "funds": "下注所需的金币不足。",
	"invalid_bet": "请选择赌局和有效的赌注。", "invalid_discard": "请选择最多三张不同的牌换掉。",
	"no_blackjack_turn": "当前没有可操作的二十一点牌局。",
	"no_poker_turn": "当前没有可操作的扑克局。", "no_dice_turn": "当前没有可操作的骰局。",
	"win": "这局你赢了。", "natural": "起手二十一点。", "push": "平局，退还赌注。",
	"loss": "这局庄家赢了。", "bust": "爆牌。", "forfeit": "你放弃了这局。",
}


func snapshot() -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	return _ok("tavern", "欢迎光临酒馆。", {
		"drink_price": _drink_price(), "max_cups": mini(MAX_CUPS, floori(float(_state.cash) / _drink_price())),
		"hiring": hiring_quote(), "barmaids": barmaids(), "officers": Fleet.officer_offers(_state),
		"gamble": gamble_snapshot(), "rumor": _visit.context.get("last_rumor", {}).duplicate(true),
	})


func _drink_price() -> int:
	return int(Population.DRINK_QUOTES[port_id])


func _charm() -> int:
	return clampi(int(_state.officers[_state.admiral_id()].stats.get("魅力", 0)), 0, 100)


@warning_ignore("integer_division")
func _heat() -> int:
	return int(_visit.context.get("tavern_heat", _charm() / 3))


@warning_ignore("integer_division")
func treat_room(cups: int) -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	if cups <= 0 or cups > MAX_CUPS:
		return _error("invalid_cups", "一次可请众人喝 1 到 50 杯酒。")
	var cost := cups * _drink_price()
	if cost > _state.cash:
		return _error("funds", "现款不足，付不起这轮酒钱。", {"cost": cost})
	var before := _heat()
	var commerce: int = _state.ports[str(port_id)].commerce
	var drink_heat := cups * 200 / commerce
	_visit.context.tavern_heat = mini(100, before + drink_heat * _charm() / 10)
	_state.cash -= cost
	var rumor := _rumor(drink_heat, commerce)
	_visit.context.last_rumor = rumor.duplicate(true)
	return _ok("treated_room", "众人举杯向你致谢。", {"cups": cups, "paid": cost,
		"drink_heat": drink_heat, "heat_before": before, "heat": _heat(), "applicants": hiring_quote().applicants, "rumor": rumor})


func _rumor(drink_heat: int, commerce: int) -> Dictionary:
	var job_ids := _state.guild_jobs.keys()
	job_ids.sort()
	for id: String in job_ids:
		var job: Dictionary = _state.guild_jobs[id]
		if job.phase == "active" and job.has("kind") and _state.draw("tavern", 3) == 0:
			var target := int(job.get("destination_port", -1))
			var clue := "去%s打听吧。" % Catalog.PORTS.data[target].name if target in range(Catalog.HARBOR_COUNT) else "到海盗出没的航道碰碰运气吧。"
			return {"kind": "job", "job_id": id, "port_id": target, "message": "说起你接下的那份委托，" + clue}
	var neighbors: Array[int] = []
	for candidate in range(maxi(0, port_id - 4), mini(Catalog.PORT_COUNT, port_id + 5)):
		if candidate != port_id and not Catalog.PORTS.data[candidate].locked:
			neighbors.append(candidate)
	if neighbors.is_empty():
		neighbors.append(port_id)
	var selected := neighbors[_state.draw("tavern", neighbors.size())]
	if _state.draw("tavern", maxi(1, 1300 - 12 * drink_heat)) <= commerce:
		var goods: Array[int] = []
		for ship: Dictionary in _state.ships:
			for key: String in ship.cargo:
				if int(key) not in goods:
					goods.append(int(key))
		var good := int(Catalog.MARKET_RULES.data.ports[port_id].special) if goods.is_empty() else goods[_state.draw("tavern", goods.size())]
		if good in range(Catalog.GOODS_COUNT):
			var best_price := 0
			for candidate: int in neighbors:
				var price := Economy.unit_price(_state, candidate, good, false)
				if price > best_price:
					selected = candidate
					best_price = price
			if best_price > 0:
				return {"kind": "market", "port_id": selected, "good": good, "price": best_price,
					"message": "听说%s的%s能卖到每箱 %d 金币。" % [Catalog.PORTS.data[selected].name, Catalog.MARKETS.data.names[good], best_price]}
	var port: Dictionary = Catalog.PORTS.data[selected]
	var specialty := int(Catalog.MARKET_RULES.data.ports[selected].special)
	return {"kind": "port", "port_id": selected, "position": [int(port.x), int(port.y)], "specialty": specialty,
		"message": "听说这一带有个港口叫%s。" % port.name}


@warning_ignore("integer_division")
func hiring_quote(ship_id := "") -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	if not ship_id.is_empty() and _state.vessel(ship_id).is_empty():
		return _error("unknown_ship", "未找到指定船只。")
	var commerce: int = _state.ports[str(port_id)].commerce
	var applicants := mini((_state.rank + 1) * _heat(), _heat() * commerce / 500)
	var wage := commerce / 20 + 5
	var hired := int(_state.flags.get("tavern_hire_day", -1)) == _visit.entry_day
	var room := 0
	for ship: Dictionary in _state.ships:
		if ship_id.is_empty() or ship.id == ship_id:
			room += int(ship.crew_max) - int(ship.crew)
	var limit := 0 if hired or _state.cash < 10 else mini(room, mini(applicants, _state.cash / wage))
	return _ok("hiring_quote", "酒馆已清点应募水手。", {"heat": _heat(), "applicants": applicants,
		"wage": wage, "limit": limit, "hired_today": hired})


func hire_sailors(ship_id: String, count: int) -> Dictionary:
	return hire_crew({ship_id: count})


## One recruiting transaction can distribute the day's applicants across ships.
func hire_crew(allocations: Dictionary) -> Dictionary:
	var quote := hiring_quote()
	if not quote.ok:
		return quote
	if quote.hired_today:
		return _error("hired_today", "今天已经雇用过水手，明天再来吧。")
	var total := 0
	for id: Variant in allocations:
		var ship := _state.vessel(str(id))
		if not id is String or ship.is_empty() or not Catalog.integer(allocations[id], 1, int(ship.crew_max) - int(ship.crew)):
			return _error("invalid_allocation", "指定船只或水手人数无效。")
		total += int(allocations[id])
	if total <= 0 or total > quote.limit:
		return _error("limit", "空余铺位、应募人数或现款不足。", {"limit": quote.limit, "wage": quote.wage})
	for id: String in allocations:
		Fleet.hire_sailors(_state, port_id, id, int(allocations[id]))
	_state.flags.tavern_hire_day = _visit.entry_day
	return _ok("hired_sailors", "水手已经按分配登船。", {"count": total, "paid": total * int(quote.wage), "allocations": Catalog.plain(allocations)})


func officer_offers() -> Array[Dictionary]:
	return Fleet.officer_offers(_state) if _active([SLOT]) else []


func treat_officer(officer_id: String) -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	return _officer_reply(Fleet.treat_officer(_state, officer_id))


func invite_officer(officer_id: String) -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	return _officer_reply(Fleet.recruit_officer(_state, officer_id))


func _officer_reply(reply: Dictionary) -> Dictionary:
	reply.code = reply.outcome
	reply.portrait_key = reply.portrait_id
	return reply


func barmaids() -> Array[Dictionary]:
	var local: Array[Dictionary] = []
	if _active([SLOT]):
		for host: Dictionary in _state.hosts.values():
			if _host_available(host):
				var row := host.duplicate(true)
				row.portrait_key = host.id
				row.admission_paid = _visit.context.get("host_admissions", {}).has(host.id)
				row.investigation_minimum = _investigation_minimum(host)
				local.append(row)
	return local


func _host_available(host: Dictionary) -> bool:
	if host.is_empty() or host.port != port_id or (int(host.flags) & 8) == 0:
		return false
	return _state.captain_id != "catalina" or (int(host.flags) & 0x41) == 1


func _host_speech(host: Dictionary) -> Dictionary:
	return {"host_id": host.id, "speaker": host.name, "portrait_key": host.id, "affection": host.affection}


func _host_issue(host: Dictionary, requires_admission := true) -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	if not _host_available(host):
		return _error("barmaid_unavailable", "这位女招待眼下不在这里接客。")
	if requires_admission and _visit.context.get("host_conversation", "") != host.id:
		return _error("greeting_required", "请先同这位女招待打个招呼。", _host_speech(host))
	return {}


func greet_barmaid(host_id: String) -> Dictionary:
	var host: Dictionary = _state.hosts.get(host_id, {})
	var issue := _host_issue(host, false)
	if not issue.is_empty():
		return issue
	var admissions: Dictionary = _visit.context.get("host_admissions", {})
	var paid := 0 if admissions.has(host_id) else HOST_FEE
	if paid > _state.cash:
		return _error("funds", "这次会面需要 10 金币。", _host_speech(host))
	_state.cash -= paid
	admissions[host_id] = true
	_visit.context.host_admissions = admissions
	_visit.context.host_conversation = host_id
	var greeting := "你回来了，调查报告已经备好了。" if host.investigation.status == "ready" else "来坐一会儿吧，有什么消息想打听？"
	return _ok("greeted", greeting, _host_speech(host).merged({"paid": paid, "investigation": host.investigation.duplicate(true)}))


func end_barmaid_conversation() -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	_visit.context.erase("host_conversation")
	return _ok("conversation_ended", "你回到了酒馆大厅。")


func give_gift(host_id: String, item_id: int) -> Dictionary:
	var host: Dictionary = _state.hosts.get(host_id, {})
	var issue := _host_issue(host)
	if not issue.is_empty():
		return issue
	var item := Outfitter.item(item_id)
	if _state.captain_id == "catalina" or item.get("kind") not in [10, 11] or item_id == 44 or item_id not in _state.inventory:
		return _error("invalid_gift", "这次会面无法赠送该道具。", _host_speech(host))
	var preference := (int(host.flags) >> 4) & 3
	var gain := mini(int(item.detail), 10)
	if preference == 3 or preference == int(item.kind) - 10:
		gain *= 2
	var before: int = host.affection
	host.affection = mini(100, before + gain)
	_state.inventory.erase(item_id)
	return _ok("gift_given", "我很喜欢这份%s，谢谢你。" % item.name, _host_speech(host).merged({"gain": int(host.affection) - before, "item_id": item_id}))


@warning_ignore("integer_division")
func share_discovery(host_id: String, site_id: int) -> Dictionary:
	var host: Dictionary = _state.hosts.get(host_id, {})
	var issue := _host_issue(host)
	if not issue.is_empty():
		return issue
	var index := site_id - Catalog.HARBOR_COUNT
	if _state.captain_id == "catalina" or index < 0 or index >= Catalog.VILLAGES.data.size() or not _state.discoveries.get("findings", {}).has(str(site_id)):
		return _error("unknown_finding", "没有可在这次会面中讲述的这项发现。", _host_speech(host))
	var site: Dictionary = Catalog.VILLAGES.data[index]
	var keen := ((int(host.flags) >> 4) & 3) >= 2
	var gain := 0
	if keen or int(_state.flags.get("tavern_story_day", -1)) != _visit.entry_day:
		var before: int = host.affection
		host.affection = mini(100, before + (int(site.importance) / 10 + 1) * (2 if keen else 1))
		gain = int(host.affection) - before
		if not keen:
			_state.flags.tavern_story_day = _visit.entry_day
	return _ok("shared_discovery", "原来你见过%s，真想听听那天的经过。" % site.finding, _host_speech(host).merged({"gain": gain}))


func _investigation_minimum(host: Dictionary) -> int:
	if _state.captain_id == "catalina":
		return 0
	return 40 if int(host.flags) & 1 else 80


@warning_ignore("integer_division")
func commission_investigation(host_id: String, kind: String, target_id: Variant) -> Dictionary:
	var host: Dictionary = _state.hosts.get(host_id, {})
	var issue := _host_issue(host)
	if not issue.is_empty():
		return issue
	if host.investigation.status not in ["unassigned", "claimed"]:
		return _error("investigation_open", "上一项调查还没有领取报告。", _host_speech(host))
	var minimum := _investigation_minimum(host)
	if int(host.affection) < minimum:
		return _error("affection", "我们还不够熟悉，恐怕我现在帮不了你。", _host_speech(host).merged({"required": minimum}))
	var target := {}
	if kind == "port" and Catalog.integer(target_id, 0, Catalog.HARBOR_COUNT - 1):
		target = {"kind": kind, "port_id": int(target_id)}
	elif kind == "person" and target_id is String and _state.officers.has(target_id):
		target = {"kind": kind, "officer_id": target_id}
	if target.is_empty():
		return _error("invalid_target", "请选择要调查的港口或人物。", _host_speech(host))
	var baseline := (110 - int(host.affection)) / (85 if _state.captain_id == "catalina" else 5)
	var days := maxi(1, baseline + _state.draw("tavern", 3))
	if not Clock.schedule_investigation(_state, host_id, target, days):
		return _error("investigation_unavailable", "目前无法安排这项调查。", _host_speech(host))
	return _ok("investigation_started", "请过 %d 天回来取报告。" % days, _host_speech(host).merged({
		"target": target, "days_left": days, "due_day": host.investigation.due_day,
	}))


func claim_investigation(host_id: String) -> Dictionary:
	var host: Dictionary = _state.hosts.get(host_id, {})
	var issue := _host_issue(host)
	if not issue.is_empty():
		return issue
	if host.investigation.status != "ready":
		return _error("report_unavailable", "现在没有可以领取的调查报告。", _host_speech(host).merged({"days_left": host.investigation.days_left}))
	var target := Clock.claim_investigation(_state, host_id)
	var report := target.duplicate(true)
	var line := "这是我替你打听到的消息。"
	if target.get("kind") == "port":
		var port: int = target.port_id
		var info: Dictionary = Catalog.PORTS.data[port]
		report.merge({"name": info.name, "position": [int(info.x), int(info.y)],
			"owner": _state.ports.get(str(port), {}).get("owner", State.NEUTRAL)})
		line = "我打听到了%s的位置。" % info.name
	elif target.get("kind") == "person":
		var officer: Dictionary = _state.officers[target.officer_id]
		var fleet: Dictionary = _state.ai_fleets.get(officer.get("ai_fleet_id", ""), {})
		var port: int = fleet.get("port_id", officer.port)
		report.merge({"name": officer.name, "portrait_key": officer.portrait_id, "port_id": port,
			"fleet_id": fleet.get("id", ""), "position": fleet.get("position", []).duplicate()})
		line = "这是%s的行踪。" % officer.name
	return _ok("report_claimed", line, _host_speech(host).merged({"report": report}))


func start_gamble(game: String, stake: int) -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	if stake < 1 or stake > MAX_BET:
		return _error("invalid_bet", "每局赌注为 1 到 500 金币。")
	return _gamble_reply(Gamble.start(_state, game, stake))


func gamble_snapshot() -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	if _state.gamble.get("visit_id") != visit_id:
		return _error("no_round", "这趟访问还没有开局。")
	return _gamble_reply(Gamble.snapshot(_state))


func gamble_action(action: String, discard: Array = []) -> Dictionary:
	if not _active([SLOT]):
		return _inactive()
	match action:
		"hit": return _gamble_reply(Gamble.hit(_state))
		"stand": return _gamble_reply(Gamble.stand(_state))
		"draw_poker": return _gamble_reply(Gamble.draw_poker(_state, discard))
		"roll_dice": return _gamble_reply(Gamble.roll_dice(_state))
		"forfeit": return _gamble_reply(Gamble.forfeit(_state))
	return _error("invalid_action", "当前牌桌没有这个动作。")


func _gamble_reply(result: Dictionary) -> Dictionary:
	result.message = GAMBLE_MESSAGES.get(result.get("code", result.get("outcome", "")),
		"轮到你了。" if result.ok else "当前没有可操作的赌局。")
	if result.ok:
		result.code = "gamble_settled" if result.phase == "settled" else "gamble_in_progress"
	return result
