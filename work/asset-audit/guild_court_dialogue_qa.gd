extends SceneTree

const Opening := preload("res://joao_opening.gd")
const Dialogue := preload("res://guild_court_dialogue.gd")
const Story := preload("res://story_zh.gd")
const PLAYER := ["测试船长", "测试姓氏"]
const VALUES := {
	"origin_port": "起运港", "destination_port": "目的港",
	"borrower_given": "债务人名", "borrower_family": "债务人姓",
	"finding_name": "新发现物", "relic_name": "王室秘宝",
	"days_left": 17, "term_months": 1, "pirates_required": 1, "reward": 2350,
	"cargo_shortfall": 7, "allies_to_add": 2, "allies_actual": 21, "allies_target": 19,
}

var failures := 0


func check(ok: bool, label: String) -> bool:
	if not ok:
		failures += 1
		printerr("FAIL  ", label)
	return ok


func clean(text: String) -> bool:
	return not text.strip_edges().is_empty() and not text.contains(" / ") and Story.pending_tokens(text).is_empty()


func contains(text: String, parts: Array, label: String) -> void:
	check(clean(text) and parts.all(func(part: String): return part in text), "%s | %s" % [label, text])


func source(id: int, numbers: Dictionary = {}, names: Dictionary = {}, player := "") -> String:
	var line := Story.line("guild", "%04d" % id)
	return Story.render(str(line.text), player, "", numbers, names).replace(" / ", "\n").strip_edges()


func verify_map() -> void:
	var map: Dictionary = Dialogue.MAP.data
	check(map.nation_order == Opening.Court.COUNTRY_NAMES, "Nation variants follow Court IDs")
	var mapped := {}
	var unavailable := {}
	var cases := 0
	for section in ["guild", "court"]:
		for kind: String in map[section]:
			for event: String in map[section][kind]:
				var entry: Dictionary = map[section][kind][event]
				var label := "%s.%s.%s" % [section, kind, event]
				var variants: Array = [entry.get("spans", [])]
				if entry.has("by_nation"):
					check(entry.by_nation.size() == 6, "%s covers six nations" % label)
					variants = entry.by_nation.map(func(span: Array): return [span])
				var bindings: Dictionary = entry.get("names", {}).merged(entry.get("numbers", {}))
				for nation in variants.size():
					cases += 1
					var shown := Dialogue.render(section, kind, event, PLAYER, VALUES, nation)
					check(clean(shown), "%s nation %d renders cleanly" % [label, nation])
					var used := {}
					var offset := 0
					for span: Array in variants[nation]:
						for id in range(int(span[0]), int(span[1]) + 1):
							mapped[id] = true
							var message := Story.line("guild", "%04d" % id)
							if not check(not message.is_empty(), "%s has message %04d" % [label, id]):
								continue
							var body := str(message.text)
							if span.size() == 4:
								body = " / ".join(body.split(" / ").slice(int(span[2]), int(span[3]) + 1))
							for token in Story.pending_tokens(body):
								if token != "玩家名": used[token] = true
							if body.is_empty():
								check(not str(message.plate).is_empty() and shown.contains(message.plate), "%04d nameplate" % id)
								continue
							var expected := body.replace("{玩家名}", PLAYER[0])
							for token: String in bindings:
								expected = expected.replace("{%s}" % token, str(VALUES[bindings[token]]))
							expected = expected.strip_edges().replace(" / ", "\n")
							var at := shown.find(expected, offset)
							check(at >= 0, "%s renders message %04d in sequence" % [label, id])
							offset = at + expected.length()
					check(used.size() == bindings.size() and used.keys().all(func(token: String): return bindings.has(token)),
						"%s binds every required slot" % label)
	for note: Dictionary in map.unavailable:
		check(not str(note.reason).is_empty(), "Unavailable messages have a reason")
		for span: Array in note.ids:
			for id in range(int(span[0]), int(span[1]) + 1):
				check(not unavailable.has(id) and not mapped.has(id), "%04d has one availability status" % id)
				unavailable[id] = true
	var lines := Story.lines("guild")
	check(lines.size() == 235 and mapped.size() + unavailable.size() == lines.size(), "235 messages are accounted for")
	for message: Dictionary in lines:
		var id := int(message.id)
		check(mapped.has(id) or unavailable.has(id), "Message %04d is accounted for" % id)
	print("Guild/court map: %d mapped, %d unavailable, %d render cases" % [mapped.size(), unavailable.size(), cases])


func room(game: Opening, port: int, slot: int) -> void:
	game.location = str(Opening.TOWN_IDS.find_key(port)) + "_room"
	game.seville_slot = slot
	game.seville_tick = 24


func fleet() -> Opening:
	var game := Opening.new()
	game._ship = true
	game._commissioned = true
	game.balance = 100000
	game._sailors = Opening.STARTING_SAILORS
	game.recruit_roster.population.seed = 314159
	room(game, 29, 6)
	return game


func listing(kind: String) -> Opening:
	var game := fleet()
	for day in 60:
		var listings := game._guild_listings(29)
		if listings.has(kind):
			var entry: Dictionary = listings[kind]
			var terms: Dictionary = Opening.GuildJobs.terms_for(entry)
			var ports: Array = game.discoveries.PORTS.data
			match kind:
				"letter": contains(game.narrative_text(), [source(5, {"数值20": 1}, {"名称32": ports[int(entry.port)].name}),
					source(7, {"数值21": int(terms.reward)})], "Letter offer")
				"hunt": contains(game.narrative_text(), [source(9, {"数值20": 1, "数值19": 1}),
					source(11, {"数值21": int(terms.reward)})], "Pirate offer")
				"transport": contains(game.narrative_text(), [source(1, {},
					{"名称32": ports[int(terms.origin)].name, "名称33": ports[int(terms.destination)].name})], "Freight offer")
				"procure": contains(game.narrative_text(), [source(3, {}, {"名称32": ports[int(terms.origin)].name})], "Procurement offer")
				"debt": contains(game.narrative_text(), [source(13, {}, {"名称32": ports[int(terms.origin)].name})], "Debt referral")
			if check(game.act("guild_job_list_" + kind) and clean(game.last_receipt), "Accept " + kind):
				return game
			break
		game._advance_bank_calendar(1)
	check(false, "Find a guild listing for " + kind)
	return null


func check_guild_direct() -> void:
	for kind in ["letter", "hunt"]:
		for outcome in ["complete", "cancel", "expired", "late"]:
			if kind == "hunt" and outcome == "late": continue
			var game := listing(kind)
			if game == null: continue
			var job := game.guild_jobs.job
			var terms: Dictionary = Opening.GuildJobs.terms_for(job)
			game._advance_bank_calendar(3)
			var destination: String = game.discoveries.PORTS.data[int(terms.destination)].name if kind == "letter" else ""
			var origin: String = game.discoveries.PORTS.data[int(terms.origin)].name
			var days := {"数值12": game._guild_days_left(job)}
			contains(game.narrative_text(), [source(57 if kind == "letter" else 71, days)], kind + " reminder")
			if kind == "letter":
				contains(game.narrative_text(), [source(55, {}, {"名称32": destination})], "Letter reminder destination")
			if outcome == "cancel":
				check(game.act("guild_job_cancel_hunt" if kind == "hunt" else "guild_job_cancel"), kind + " cancellation")
				contains(game.last_receipt, ["已放弃委托"], kind + " cancel receipt")
				continue
			if outcome in ["expired", "late"]:
				game._advance_bank_calendar(int(job.deadline) + 1 - game._bank_elapsed_days)
			if outcome == "expired":
				var deadline := source(59 if kind == "letter" else 75)
				contains(game.narrative_text(), [deadline], kind + " expiry notice")
				check(game.act("guild_job_expired"), kind + " expiry")
				contains(game.last_receipt, [deadline], kind + " expiry receipt")
				continue
			if kind == "letter":
				room(game, int(terms.destination), 6)
				check(game.act("guild_job_deliver"), "Deliver letter")
				var names := {"名称33": origin}
				contains(game.last_receipt, [source(65, {}, names)] if outcome == "late" else
					[source(61, {}, names), source(63, {}, names)], "Letter delivered")
			else:
				check(game.guild_jobs.record_pirate_victory(game._bank_elapsed_days), "Record one pirate victory")
			room(game, int(terms.origin), 6)
			check(game.act("guild_job_claim"), kind + " claim")
			var id := 69 if kind == "hunt" else (53 if outcome == "late" else 51)
			contains(game.last_receipt, [source(id)], kind + " settlement")


func check_cargo() -> void:
	for kind in ["transport", "procure"]:
		var freight: bool = kind == "transport"
		for outcome in ["complete", "cancel", "expired_origin", "expired_destination"]:
			if not freight and outcome == "expired_destination": continue
			var game := listing(kind)
			if game == null: continue
			var job := game.guild_jobs.job
			var order: Dictionary = Opening.GuildJobs.terms_for(job)
			room(game, int(order.origin), 0)
			var quote := game._guild_terms(job)
			contains(game.narrative_text(), [source(17 if freight else 37, {"数值21": int(quote.reward)})], kind + " counter")
			if freight and outcome == "complete":
				game.cargo = {"0": game.hold_capacity()}
				contains(game.narrative_text(), [source(15)], "No freight room")
				check(game.act("guild_job_start") and job.phase == Opening.GuildJobs.REFERRAL, "No room retains referral")
				contains(game.last_receipt, [source(15)], "No room receipt")
				game.cargo.clear()
			if not check(game.act("guild_job_start") and job.phase == Opening.GuildJobs.ACTIVE, kind + " start"):
				continue
			contains(game.last_receipt, [source(21 if freight else 41)], kind + " accepted")
			var terms := game._guild_terms(job)
			game._advance_bank_calendar(2)
			var days := {"数值12": game._guild_days_left(job)}
			contains(game.narrative_text(), [source(25 if freight else 45, days)], kind + " origin reminder")
			var good := int(terms.good)
			var units := int(terms.quantity)
			var good_name: String = Opening.MARKET_DATA.data.names[good]
			if outcome.begins_with("expired"):
				game._advance_bank_calendar(int(job.deadline) + 1 - game._bank_elapsed_days)
				if outcome == "expired_destination":
					room(game, int(terms.destination), 0)
				var id := 49 if not freight else (35 if outcome == "expired_destination" else 27)
				contains(game.narrative_text(), [source(id)], kind + " " + outcome)
				check(game.act("guild_job_deliver" if outcome == "expired_destination" else "guild_job_expired"), kind + " close expired cargo")
				contains(game.last_receipt, [source(id)], kind + " expiry receipt")
				continue
			room(game, int(terms.destination), 0)
			if freight:
				contains(game.narrative_text(), [source(31, days)], "Freight destination reminder")
			check(units > 1, kind + " partial-delivery fixture")
			game.cargo = {str(good): 1}
			check(game.act("guild_job_deliver"), kind + " partial delivery")
			contains(game.last_receipt, [source(33 if freight else 47, days.merged({"数值19": units - 1})), good_name],
				kind + " partial receipt")
			if outcome == "cancel":
				check(game.act("guild_job_cancel"), kind + " cancellation")
				contains(game.last_receipt, ["已放弃委托"], kind + " cancel receipt")
				continue
			game.cargo = {str(good): units - 1}
			check(game.act("guild_job_deliver"), kind + " finish delivery")
			if freight:
				var origin: String = game.discoveries.PORTS.data[int(terms.origin)].name
				contains(game.last_receipt, [source(29, {}, {"名称33": origin})], "Freight directs settlement to loading port")
				room(game, int(terms.origin), 0)
				check(game.act("guild_job_claim"), "Freight claim")
			contains(game.last_receipt, [source(23 if freight else 43)], kind + " settled")


func check_bank() -> void:
	for outcome in ["complete", "late", "missing", "cancel", "expired"]:
		var game := listing("debt")
		if game == null: continue
		var origin: int = int(Opening.GuildJobs.TEMPLATES.debt.origin)
		room(game, origin, 8)
		var quote := game._guild_terms(game.guild_jobs.job)
		if not check(int(quote.debtor) >= 79, "Bank chooses an eligible borrower"): continue
		var names: PackedStringArray = str(quote.name).split("·", true, 1)
		var borrower := {"名称33": names[0], "名称34": names[1]}
		contains(game.narrative_text(), [source(77, {}, borrower),
			source(79, {"数值20": 1, "数值21": int(quote.reward)}), source(81)], "Bank offer")
		if not check(game.act("guild_job_start"), "Bank start"): continue
		var job := game.guild_jobs.job
		game._advance_bank_calendar(3)
		contains(game.narrative_text(), [source(95, {}, borrower),
			source(97, {"数值12": game._guild_days_left(job)})], "Bank reminder")
		if outcome in ["expired", "late"]:
			game._advance_bank_calendar(int(job.deadline) + 1 - game._bank_elapsed_days)
		if outcome in ["cancel", "expired"]:
			check(game.act("guild_job_expired" if outcome == "expired" else "guild_job_cancel"), "Bank " + outcome)
			contains(game.last_receipt, [source(99), source(101)] if outcome == "expired" else ["已放弃委托"], "Bank " + outcome + " receipt")
			continue
		var debtor := game.recruit_roster.officer_whereabouts(int(job.borrower))
		room(game, int(debtor.port), int(debtor.facility))
		for tick in 48:
			game.seville_tick = tick
			if game.act("guild_job_deliver"): break
		contains(game.last_receipt, ["归还 %d 金币本金" % int(quote.principal)], "Collected principal")
		room(game, origin, 8)
		if outcome == "missing": game.balance = int(quote.principal) - 1
		check(game.act("guild_job_claim"), "Bank claim " + outcome)
		var lines := [source(91), source(93)] if outcome == "missing" else [source(85), source(87)]
		if outcome == "late": lines.append(source(89))
		contains(game.last_receipt, lines, "Bank claim receipt " + outcome)


func palace(game: Opening, nation: int) -> void:
	room(game, int(Opening.Court.CAPITALS.find_key(nation)), 5)


func royal_order(kind: String, day: int, nation := 0, rank := 0) -> Opening:
	var game := fleet()
	game.player_names = PLAYER.duplicate()
	game.diplomacy.allegiance = nation
	game.court.rank = rank
	game.court.invitation = nation
	game._advance_bank_calendar(day)
	palace(game, nation)
	match kind:
		"treasure", "discovery": game.chart.fame = 2000
		"naval": game.credit_piracy_fame(2000)
		_: game.economy.grant_trade_fame(2000)
	if check(game.act("court_commission") and game.court.commission.get("kind") == kind,
			"Receive royal %s at nation %d" % [kind, nation]):
		return game
	return null


func check_envoys() -> void:
	for nation in 6:
		for kind in ["letter", "treaty"]:
			var treaty: bool = kind == "treaty"
			var game := royal_order(kind, 2 if treaty else 1, nation, 1)
			if game == null: continue
			var target := int(game.court.commission.adversary)
			contains(game.last_receipt, [source(143 if treaty else 112, {}, {}, PLAYER[0]),
				source((145 if treaty else 114) + target), source(153 if treaty else 122)], "Envoy order")
			contains(game.narrative_text(), [source((155 if treaty else 124) + target)], "Home envoy reminder")
			palace(game, target)
			check(game.act("court_deliver"), "Deliver envoy to target nation")
			contains(game.last_receipt, [source((162 if treaty else 131) + nation)], "Foreign response refers to home nation")
			contains(game.narrative_text(), [source((168 if treaty else 137) + nation)], "Foreign reminder refers to home nation")
			palace(game, nation)
			check(game.act("court_complete"), "Complete envoy order")
			contains(game.last_receipt, [source(154 if treaty else 123), "第 2 级爵位"], "Envoy promotion")


func check_court() -> void:
	check_envoys()
	for assignment in [[0, 0], [3, 1]]:
		var alliance := royal_order("alliance", int(assignment[0]), 0, int(assignment[1]))
		if alliance == null: continue
		var goal := int(alliance.court.commission.target)
		contains(alliance.last_receipt, [source(174, {}, {}, PLAYER[0]), source(176, {"数值14": 2}),
			source(179 if assignment[1] == 0 else 180)], "Alliance briefing")
		contains(alliance.narrative_text(), [source(183, {"数值19": goal})], "Alliance target")
		for port in [15, 17, 24]:
			var state := alliance.economy.port_state(port)
			check(alliance.economy.invest(port, 0, "commerce", 75 * int(state.commerce), alliance.balance).ok,
				"Exercise alliance investment")
		var allies := alliance.economy.allied_port_count(0)
		check(allies > goal and alliance.act("court_complete"), "Alliance report uses actual count above target")
		contains(alliance.last_receipt, [source(181 if assignment[1] == 0 else 182, {"数值13": allies})], "Alliance awarded")
	var cargo := royal_order("cargo", 1)
	if cargo != null:
		var terms := cargo.court.commission
		var commodity: String = Opening.MARKET_DATA.data.names[int(terms.good)]
		contains(cargo.last_receipt, [source(102, {}, {}, PLAYER[0]), source(106)], "Tribute order")
		cargo.cargo[str(int(terms.good))] = int(terms.target) - 3
		contains(cargo.narrative_text(), [source(110, {"数值19": 3}), commodity], "Tribute remainder")
		cargo.cargo[str(int(terms.good))] = terms.target
		check(cargo.act("court_complete"), "Deliver tribute")
		contains(cargo.last_receipt, [source(108), "第 1 级爵位"], "Tribute awarded")
	var navy := royal_order("naval", 0)
	if navy != null:
		var enemy := int(navy.court.commission.adversary)
		contains(navy.last_receipt, [source(207, {}, {}, PLAYER[0]), source(209 + enemy * 2),
			source(210 + enemy * 2), source(224)], "Enemy navy briefing")
		contains(navy.narrative_text(), [source(226 + enemy)], "Enemy navy reminder")
		navy.court.record_naval_victory(enemy)
		check(navy.act("court_complete"), "Report naval victory")
		contains(navy.last_receipt, [source(234)], "Navy awarded")
	var treasure := royal_order("treasure", 2)
	if treasure != null:
		var name := treasure.royal_relic_name()
		contains(treasure.last_receipt, [source(197, {}, {}, PLAYER[0]), source(199, {}, {"名称14": name}), source(202)],
			"Named relic briefing")
		contains(treasure.narrative_text(), [source(205, {}, {"名称13": name})], "Named relic reminder")
		treasure.court.commission.phase = 5
		treasure.inventory.append(name)
		var balance := treasure.balance
		check(treasure.act("court_complete") and treasure.balance == balance + 100000 and name not in treasure.inventory,
			"Present relic and receive ten gold blocks' value")
		contains(treasure.last_receipt, [source(204, {}, {"名称13": name}), "实收 100000 金币"], "Named relic awarded")
	check_discovery()


func check_discovery() -> void:
	var game := royal_order("discovery", 0)
	if game == null: return
	contains(game.last_receipt, [source(185, {}, {}, PLAYER[0]), source(188), source(190)], "Discovery briefing")
	contains(game.narrative_text(), [source(195)], "Discovery reminder")
	var site: Dictionary = game.discoveries.VILLAGES.data[0]
	game.discoveries.scan(Vector2(site.x, site.y))
	if not check(game.discoveries.enter_village(int(site.id)), "Enter the actual discovery site"): return
	game.discoveries.entertain(20)
	if not check(game.explore_village().status == "found", "Explore the actual discovery site"): return
	game.discoveries.leave_village()
	var restored := Opening.Court.new()
	check(restored.restore(JSON.parse_string(JSON.stringify(game.court.save_state()))) and
		int(restored.commission.get("finding_id", -1)) == int(site.id), "Restore the actual finding ID")
	var prior := game.court.save_state()
	check(game.act("court_complete"), "Present discovery")
	contains(game.last_receipt, [source(192, {}, {"名称14": site.finding})], "Discovery awarded for the actual finding")
	# A save from before finding IDs can contain both earlier and commissioned finds.
	game.discoveries._findings[int(site.id) + 1] = true
	prior.commission.erase("finding_id")
	prior.commission.target = 2
	check(game.court.restore(prior) and game.act("court_complete"), "Complete a legacy discovery order")
	var award := source(192, {}, {"名称14": site.finding}).split("\n")
	contains(game.last_receipt, ["\n".join(award.slice(2)), "第 1 级爵位"], "Legacy discovery shows the award")
	check(not game.last_receipt.contains(site.finding), "Legacy discovery does not guess a finding name")


func _initialize() -> void:
	verify_map()
	check_guild_direct()
	check_cargo()
	check_bank()
	check_court()
	print("Guild/court dialogue QA failures: ", failures)
	quit(1 if failures > 0 else 0)
