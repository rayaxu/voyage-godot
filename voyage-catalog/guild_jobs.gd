extends RefCounted
const Mail=preload("res://regional_letters.gd")
const CalendarState=preload("res://uw2_core/world_state.gd")

# Terms and facilities verified in the Japanese MD game's ordinary guild jobs.
# A referral goes to the lender or merchant before the actual job starts.
const TEMPLATES := {
	"letter": {"board": 29, "origin": 29, "destination": 31, "reward": 700, "trade": 50},
	"procure": {"board": 29, "origin": 31, "destination": 31, "good": 32, "quantity": 3, "advance": 1000, "reward": 2000, "trade": 200},
	"transport": {"board": 31, "origin": 29, "destination": 45, "good": 18, "quantity": 40, "reward": 1000, "trade": 200},
	"debt": {"board": 29, "origin": 13, "destination": 9, "debtor": 102, "drink": 4, "principal": 50000,
		"reward": 5000, "piracy": 150, "adventure": 300},
	"hunt": {"board": 29, "origin": 29, "destination": -1, "reward": 10000, "piracy": 300},
}
const LABELS := {"letter": "投递书信", "procure": "采购货物", "transport": "运输货物", "debt": "催收债款", "hunt": "讨伐海盗"}
const REFERRAL := "referral"
const ACTIVE := "active"
const CLAIM := "claim"
const TERM_MONTHS := 1
const MONTH_TICKS := 30
const HUNT_TARGET := 1
const LONDON_BOARD := preload("res://data/md_london_board.json")
const BOARD_KINDS := ["transport", "procure", "letter", "hunt", "debt"]
const LONDON_LETTERS := preload("res://data/md_london_letters.json")
const LONDON_PROCUREMENT := preload("res://data/md_london_procurement.json")
const LONDON_FREIGHT := preload("res://data/md_london_freight.json")
const MERCHANT_CALENDAR := preload("res://data/md_merchant_calendar.json")
const MERCHANT_GOODS := preload("res://data/md_guild_merchant_goods.json")

var job: Dictionary = {}
var settled: Dictionary = {}
var dublin_freight_settled := false
var adventure_bonus := 0
var piracy_loss := 0


static func origin_slot(kind: String) -> int:
	if kind in ["letter", "hunt"]: return 6
	if kind == "debt": return 8
	return 0


static func delivery_slot(kind: String) -> int:
	if kind == "letter": return 6
	if kind == "debt": return 1
	return 0


static func _event_seed(date: Vector3i, navigation_total: int) -> int:
	return (((date.x - 1501) * (date.y - 1) * navigation_total + date.z - 1) << 8) & 0xffffffff


static func _advance_rng(seed: int) -> int:
	return (seed * 0x5d588b65 + 1) & 0xffffffff


static func _draw(seed: int, limit: int) -> int:
	return ((seed >> 8) & 0x7fff) % limit


@warning_ignore("integer_division")
static func reduced_fame(score: int, retained_tenths: int) -> int:
	return ((score / 10) * retained_tenths / 10) * 10


static func _board_entry(port: int, kind: String, slot_seed: int) -> Dictionary:
	var seed := _advance_rng(slot_seed << 8)
	var direction := 1 if _draw(seed, 2) == 0 else -1
	if port < 5: direction = 1
	elif port >= 37: direction = -1
	seed = _advance_rng(seed)
	var origin := port
	if kind in ["procure", "transport"]: origin += direction * (1 + _draw(seed, 5))
	elif kind == "debt": origin = int(TEMPLATES.debt.origin)
	seed = _advance_rng(seed)
	direction = 1 if _draw(seed, 2) == 0 else -1
	if origin < 20: direction = 1
	elif origin >= 80: direction = -1
	var destination := origin + direction * (1 + _draw(_advance_rng(seed), 20))
	var entry := {"kind": kind, "port": destination if kind == "letter" else origin}
	if kind in ["procure", "transport"]:
		# Keep the previous order representation for old saves. The merchant
		# supplies the actual quantity when the captain visits the counter.
		var quote := merchant_quote(kind, origin, Vector3i(1522,5,17), 1, 66)
		entry.order = [origin, destination, quote[0], quote[1], 1000, 200] if kind == "transport" else [origin, quote[0], quote[1], 1000, 2000, 200]
		entry.slot_seed = slot_seed
	return entry


func available_at(port: int, date: Vector3i, navigation_total: int = 152) -> Dictionary:
	var result := {}
	if not job.is_empty():
		return result
	# Preserve the original board sequences. Expansion guilds use the
	# overseas three-letter board with distinct, sailable destinations.
	if Mail.LETTERS.has(port):
		var routes: Array = Mail.LETTERS[port].keys()
		var postal_seed := _event_seed(date, navigation_total)
		for id in ["letter","letter_2","letter_3"]:
			postal_seed = _advance_rng(postal_seed)
			result[id] = {"kind":"letter","port":routes.pop_at(_draw(postal_seed,routes.size()))}
		return result
	if port < 0 or port >= 100:
		return result
	var seen := {}
	var seed := _event_seed(date, navigation_total)
	var kinds: Array[String] = []
	for i in 3:
		if port < 42:
			seed = _advance_rng(seed)
			kinds.append(BOARD_KINDS[_draw(seed, 5)])
		else:
			kinds.append("letter")
	for kind in kinds:
		var i := int(seen.get(kind, 0))
		seen[kind] = i + 1
		var id := kind if i == 0 else "%s_%d" % [kind, i+1]
		result[id] = _board_entry(port, kind, (seed >> 8) & 0xffff)
		seed = _advance_rng(seed)
	return result


func accept_listing(id: String, port: int, date: Vector3i, day: int, deadline: int, navigation_total: int = 152) -> bool:
	var entry: Dictionary = available_at(port, date, navigation_total).get(id, {})
	if entry.is_empty():
		return false
	job = preview(entry, port, day, deadline)
	return true


static func preview(entry: Dictionary, port: int, day: int, deadline: int) -> Dictionary:
	var kind: String = entry.kind
	var direct := kind in ["letter", "hunt"]
	var pending := {"kind": kind, "phase": ACTIVE if direct else REFERRAL,
		"day": day, "deadline": deadline if direct else -1, "units": 0, "late": false}
	if direct:
		pending.issued = day
	pending.board = port
	if kind == "letter":
		pending.destination = entry.port
	if kind == "debt":
		pending.borrower = -1
	if entry.has("order"):
		pending.order = entry.order.duplicate()
		pending.slot_seed = entry.slot_seed
		pending.counter_date = 0
	return pending


static func draw_borrower(date: Vector3i, navigation: int, xp: int, eligible: Dictionary) -> int:
	if eligible.is_empty(): return -1
	# MD event interpreter at $572AA seeds its separate random stream.
	var seed := _event_seed(date, navigation + xp)
	while true:
		seed = _advance_rng(seed)
		var record := 79 + _draw(seed, 41)
		if eligible.has(record): return record
	return -1


static func terms_for(pending: Dictionary, date := Vector3i.ZERO) -> Dictionary:
	var terms: Dictionary = TEMPLATES[pending.kind]
	if not pending.has("order"):
		if pending.kind == "letter":
			return terms.merged({
				"origin": int(pending.get("board", terms.origin)),
				"destination": int(pending.get("destination", terms.destination)),
			}, true)
		if pending.has("board") and pending.kind == "hunt":
			return terms.merged({"origin": int(pending.board)}, true)
		return terms
	var order: Array = pending.order
	var item_index := 2 if pending.kind == "transport" else 1
	var good := int(order[item_index])
	var quantity := int(order[item_index + 1])
	if pending.has("accepted_cargo"):
		good = int(pending.accepted_cargo[0])
		quantity = int(pending.accepted_cargo[1])
	elif pending.has("counter_date") and int(pending.get("board",29)) == 29:
		var stamp := int(pending.counter_date)
		if stamp == 0: stamp = date.y * 100 + date.z
		if stamp > 0:
			var months: Array = MERCHANT_CALENDAR.data[pending.kind][str(int(order[0]))]
			var quote: Array = months[stamp / 100 - 1][stamp % 100 - 1]
			good = int(quote[0])
			quantity = int(quote[1])
	if pending.kind == "transport":
		return terms.merged({"origin": int(order[0]), "destination": int(order[1]), "good": good,
			"quantity": quantity, "reward": int(order[4]), "trade": int(order[5])}, true)
	return terms.merged({"origin": int(order[0]), "destination": int(order[0]), "good": good,
		"quantity": quantity, "advance": int(order[3]), "reward": int(order[4]), "trade": int(order[5])}, true)


static func merchant_quote(kind: String, origin: int, date: Vector3i, navigation_total: int, free_hold: int) -> Array:
	var seed := _advance_rng(_event_seed(date, navigation_total))
	var choices: Array = MERCHANT_GOODS.data[kind][str(origin)]
	var choice: Array = choices[_draw(seed, 6)]
	if kind == "procure": return [int(choice[0]), int(choice[1])]
	var requested := 50 + 10 * _draw(_advance_rng(seed), 10)
	return [int(choice[0]), mini(requested, free_hold * 4 / 5)]


func start(day: int, deadline: int, date: Vector3i) -> void:
	if job.has("counter_date"):
		job.counter_date = date.y * 100 + date.z
	job.phase = ACTIVE
	job.issued = day
	job.deadline = deadline


func finish() -> void:
	if job.kind == "transport" and not job.has("order"):
		dublin_freight_settled = true
	settled[job.kind] = true
	job.clear()


func record_pirate_victory(day: int) -> bool:
	if job.is_empty() or job.kind != "hunt" or job.phase != ACTIVE or day > int(job.deadline):
		return false
	job.phase = CLAIM
	return true


func save_state() -> Dictionary:
	return {"job": job.duplicate(true), "settled": settled.duplicate(),
		"dublin_freight_settled": dublin_freight_settled,
		"adventure_bonus": adventure_bonus, "piracy_loss": piracy_loss}


static func _whole(value: Variant, min_value: int, max_value: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floor(value) and value >= min_value and value <= max_value


func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		return true
	var pending: Variant = data.get("job")
	var history: Variant = data.get("settled")
	var bonus: Variant = data.get("adventure_bonus", 0)
	var loss: Variant = data.get("piracy_loss", 0)
	if not pending is Dictionary or not history is Dictionary:
		return false
	var dublin: Variant = data.get("dublin_freight_settled", history.has("transport"))
	if not dublin is bool or (dublin and not history.has("transport")):
		return false
	if not _whole(bonus, 0, 50000) or (bonus != 0 and (not history.has("debt") or (int(bonus) != 50000 and int(bonus) % 300 != 0))):
		return false
	if not _whole(loss, 0, 1500) or (loss > 0 and not (history.has("hunt") or history.has("debt"))):
		return false
	for kind: Variant in history:
		if not TEMPLATES.has(kind) or history[kind] != true:
			return false
	if not pending.is_empty():
		var kind: Variant = pending.get("kind")
		var phase: Variant = pending.get("phase")
		var regional := false
		if pending.has("board"):
			if not _whole(pending.board, 0, 99):
				if not _whole(pending.board, 130, 65535) or not Mail.LETTERS.has(int(pending.board)): return false
				regional = true
			if pending.board >= 42 and kind != "letter": return false
		if not TEMPLATES.has(kind) or phase not in [REFERRAL, ACTIVE, CLAIM]:
			return false
		if pending.has("borrower") and (kind != "debt" or not _whole(pending.borrower, -1, 119) or (phase == REFERRAL and pending.borrower != -1) or (phase != REFERRAL and pending.borrower < 79)):
			return false
		if pending.has("order"):
			if kind not in ["procure", "transport"] or not pending.order is Array:
				return false
			if pending.has("slot_seed"):
				if not _whole(pending.slot_seed, 0, 65535): return false
				var expected: Array = _board_entry(int(pending.get("board",29)), kind, int(pending.slot_seed)).order
				if pending.order.size() != expected.size():
					return false
				for index in expected.size():
					if not _whole(pending.order[index], int(expected[index]), int(expected[index])): return false
			else:
				var known := false
				var calendar := LONDON_PROCUREMENT if kind == "procure" else LONDON_FREIGHT
				for month: Array in calendar.data:
					if month.any(func(orders: Array): return orders.has(pending.order)):
						known = true
						break
				if not known: return false
		elif pending.has("slot_seed"):
			return false
		if pending.has("accepted_cargo"):
			if not pending.has("slot_seed") or phase == REFERRAL or not pending.accepted_cargo is Array or pending.accepted_cargo.size() != 2:
				return false
			var cargo: Array = pending.accepted_cargo
			if not _whole(cargo[0], 0, 45) or not _whole(cargo[1], 1, 140): return false
			var choices: Array = MERCHANT_GOODS.data[kind][str(int(pending.order[0]))]
			if not choices.any(func(choice: Array): return choice[0] == cargo[0] and (kind == "transport" or choice[1] == cargo[1])):
				return false
		if pending.has("counter_date"):
			if not pending.has("order") or not _whole(pending.counter_date, 0, 1231):
				return false
			var stamp := int(pending.counter_date)
			if phase == REFERRAL:
				if stamp != 0: return false
			else:
				var months: Array = LONDON_BOARD.data
				var month := stamp / 100
				if month < 1 or month > 12 or stamp % 100 < 1 or stamp % 100 > months[month-1].size():
					return false
		if regional:
			if not _whole(pending.get("destination"), 0, 65535) or Mail.note(int(pending.board),int(pending.destination)).is_empty():
				return false
		elif pending.has("destination") and (kind != "letter" or not _whole(pending.destination, 0, 99)):
			return false
		if (phase == REFERRAL and kind in ["letter", "hunt"]) or (phase == CLAIM and kind == "procure"):
			return false
		if not _whole(pending.get("day"), 0, CalendarState.MAX_DAYS) or not _whole(pending.get("deadline"), -1, CalendarState.MAX_DAYS+(TERM_MONTHS+1)*31) or not pending.get("late") is bool:
			return false
		if (phase == REFERRAL and pending.deadline != -1) or (phase != REFERRAL and pending.deadline < pending.day):
			return false
		if pending.has("issued") and (phase == REFERRAL or not _whole(pending.issued, int(pending.day), int(pending.deadline))):
			return false
		var terms := terms_for(pending)
		if pending.has("advance_paid") and (kind != "procure" or phase != ACTIVE or not _whole(pending.advance_paid, 0, int(terms.get("advance", 0)))):
			return false
		if not _whole(pending.get("units"), 0, terms.get("quantity", 0)):
			return false
		if phase == REFERRAL and pending.units != 0:
			return false
		if kind == "transport" and phase == CLAIM and pending.units != terms.quantity:
			return false
	job = pending.duplicate(true)
	settled = history.duplicate()
	dublin_freight_settled = dublin
	adventure_bonus = int(bonus)
	piracy_loss = int(loss)
	return true
