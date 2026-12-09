extends SceneTree

const Opening := preload("res://joao_opening.gd")
var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr(label)


func room(game: Opening, port: int, facility: int) -> void:
	# Controlled harbor transition. The action, cargo and calendar paths below
	# are the production paths. The full letter playthrough sails both legs.
	game.location = str(Opening.TOWN_IDS.find_key(port)) + "_room"
	game.seville_slot = facility
	game.seville_tick = 24


func cold_load(game: Opening) -> Opening:
	var loaded := Opening.new()
	check(loaded.restore(JSON.parse_string(JSON.stringify(game.to_save()))), "Reopen ordinary contract save")
	return loaded


func fleet() -> Opening:
	var game := Opening.new()
	game.start_otto()
	game.act("door_5")
	while not game.otto.scene.is_empty(): game.act("otto_next")
	if game.location.ends_with("_room"): game.act("to_street")
	game.act("door_2")
	while not game.otto.scene.is_empty(): game.act("otto_next")
	game.voyage_experience.navigation_xp = 142 # London board reference checkpoint.
	return game


func check_daily_letters() -> void:
	var game := fleet()
	game._advance_bank_calendar(3 - game._bank_elapsed_days)
	room(game, 29, 6)
	check(not game.act("guild_job_list_letter"), "The May 20 board has no letters")
	game._advance_bank_calendar(1)
	for destination in [33, 28]:
		var id := "guild_job_list_letter" if destination == 33 else "guild_job_list_letter_2"
		check(game.act(id), "Pick the May 21 letter to port %d" % destination)
		game = cold_load(game)
		check(game.guild_jobs.job.get("destination") == destination, "Cold load retains the selected destination")
		room(game, 31, 6)
		check(not game.act("guild_job_deliver"), "Dublin cannot accept a letter addressed elsewhere")
		room(game, destination, 6)
		check(game.act("guild_job_deliver"), "Deliver to the named guild")
		room(game, 29, 6)
		var cash := game.balance
		check(game.act("guild_job_claim") and game.balance == cash + 700, "London pays the selected letter")
		check(not game.act("guild_job_claim"), "The same receipt cannot pay twice")


func enter_port_guild(game: Opening, port: int) -> bool:
	game.location = str(Opening.TOWN_IDS.find_key(port))
	game.seville_tick = 24
	return game.act("door_6") and game.current_port_id() == port


func check_port_letters() -> void:
	var completed := 0
	for origin in 100:
		var game := fleet()
		if not enter_port_guild(game, origin):
			check(false, "Enter issuing guild from street %d" % origin)
			continue
		for day in 40:
			if game.act("guild_job_list_letter"): break
			game._advance_bank_calendar(1)
		if game.guild_jobs.job.is_empty():
			check(false, "Find a letter at guild %d" % origin)
			continue
		var destination := int(game.guild_jobs.job.destination)
		if not enter_port_guild(game, destination) or not game.act("guild_job_deliver"):
			check(false, "Deliver letter %d -> %d" % [origin, destination])
			continue
		game = cold_load(game)
		game._advance_bank_calendar(int(game.guild_jobs.job.deadline) + 1 - game._bank_elapsed_days)
		var cash := game.balance
		var fame := game.economy.trade_fame
		if not enter_port_guild(game, origin) or not game.act("guild_job_claim"):
			check(false, "Claim letter reward at guild %d" % origin)
			continue
		check(game.balance == cash + 700 and game.economy.trade_fame == fame + 50 and
			not game.act("guild_job_claim"), "Settle letter once at guild %d" % origin)
		completed += 1
	print("Letters delivered and claimed from ", completed, " issuing ports")


func _initialize() -> void:
	check_port_letters()
	check_daily_letters()
	var board := Opening.GuildJobs.new()
	var kinds := ["transport", "procure", "letter", "hunt", "debt"]
	var board_samples: Array = JSON.parse_string(FileAccess.get_file_as_string(get_script().resource_path.get_base_dir().path_join("native_guild_boards_report.json")))
	check(board_samples.size() == 100, "Reference covers all original city guilds")
	for row: Array in board_samples:
		var port := int(row[0])
		var date := Vector3i(int(row[1]), 5, int(row[2]))
		var listings := board.available_at(port, date, int(row[3]))
		var offers := listings.values()
		check(offers.size() == 3, "Three offers at port %d" % row[0])
		for i in offers.size():
			var native: Array = row[4][i]
			var entry: Dictionary = offers[i]
			var picked := Opening.GuildJobs.new()
			var reopened := Opening.GuildJobs.new()
			check(picked.accept_listing(listings.keys()[i], port, date, 20, 50, int(row[3])), "Accept board slot %d/%d" % [port, i])
			var saved: Dictionary = JSON.parse_string(JSON.stringify(picked.save_state()))
			check(reopened.restore(saved) and reopened.job == saved.job,
				"Cold load preserves selected board slot %d/%d" % [port, i])
			var dest: int = int(native[2]) if native[0] == 2 else int(native[1])
			check(entry.kind == kinds[int(native[0])] and entry.port == dest, "Native listing %d/%d" % [row[0], i])
			if entry.kind == "transport":
				check(entry.order[1] == native[2], "Freight discharges at the original port %d/%d" % [row[0],i])
	var frequencies := [0, 0, 0, 0, 0]
	for month in range(1, 13):
		var days: Array = Opening.GuildJobs.LONDON_BOARD.data[month-1]
		for day in days.size():
			var entries := board.available_at(29, Vector3i(1522, month, day+1), 152).values()
			var counts := [0, 0, 0]
			check(entries.size() == 3, "London has exactly three native offers per date")
			for i in entries.size():
				var slot := int(days[day][i])
				check(entries[i].kind == kinds[slot], "London preserves the ROM's slot order")
				if slot == 2:
					check(entries[i].port == Opening.GuildJobs.LONDON_LETTERS.data[month-1][day][counts[slot]], "Native letter destination")
				elif slot < 2:
					var calendar := Opening.GuildJobs.LONDON_FREIGHT if slot == 0 else Opening.GuildJobs.LONDON_PROCUREMENT
					var native_order: Array = calendar.data[month-1][day][counts[slot]]
					for field in native_order.size():
						check(entries[i].order[field] == native_order[field], "Original London referral field")
				if slot < 3: counts[slot] += 1
				frequencies[slot] += 1
	check(frequencies == [217, 215, 223, 225, 218], "Native frequencies across all 1098 slots")
	for kind: String in ["transport", "procure"]:
		var ports: Dictionary = Opening.GuildJobs.MERCHANT_CALENDAR.data[kind]
		for port: String in ports:
			var months: Array = ports[port]
			for m in months.size():
				for d in months[m].size():
					var quote := Opening.GuildJobs.merchant_quote(kind, int(port), Vector3i(1522,m+1,d+1), 1, 66)
					var native: Array = months[m][d]
					check(quote[0] == native[0] and quote[1] == native[1], "Native counter %s %s %d/%d" % [kind,port,m+1,d+1])
	for sample in [[66,52], [132,105], [198,140]]:
		check(Opening.GuildJobs.merchant_quote("transport", 31, Vector3i(1522,5,1), 1, sample[0])[1] == sample[1],
			"Native one-, two- and three-ship load limits")
	var boundary := fleet()
	boundary._advance_bank_calendar(14 - boundary._bank_elapsed_days)
	check(boundary.calendar_date(boundary._bank_elapsed_days) == Vector3i(1522,5,31), "Set up the May 31 port visit")
	room(boundary,29,6)
	check(boundary.act("guild_job_list_letter"), "Accept the May 31 letter")
	check(boundary._guild_clock(boundary._bank_elapsed_days) + 30 == 7740, "Original May 31 deadline word")
	boundary._advance_bank_calendar(1)
	check(boundary.guild_job_status().contains("尚余 30 天"), "June 1 shares the May 31 guild tick")
	boundary = cold_load(boundary)
	boundary._advance_bank_calendar(30)
	check(boundary.calendar_date(boundary._bank_elapsed_days) == Vector3i(1522,7,1)
		and boundary.guild_job_status().contains("尚余 0 天"), "July 1 is still a valid delivery day")
	room(boundary,24,6)
	var past_due := cold_load(boundary)
	past_due._advance_bank_calendar(1)
	check(past_due.act("guild_job_deliver") and past_due.guild_jobs.job.late, "July 2 delivery is late")
	check(boundary.act("guild_job_deliver") and not boundary.guild_jobs.job.late, "July 1 delivery is punctual")
	room(boundary,29,6)
	var boundary_cash := boundary.balance
	check(boundary.act("guild_job_claim") and boundary.balance == boundary_cash + 700, "Month-end letter pays in full")
	var late := fleet()
	late._advance_bank_calendar(1 - late._bank_elapsed_days)
	room(late, 29, 6)
	check(late.act("guild_job_list_letter"), "London offers letter to Dublin")
	late._advance_bank_calendar(int(late.guild_jobs.job.deadline) - late._bank_elapsed_days + 1)
	room(late, 31, 6)
	check(late.act("guild_job_deliver"), "Dublin accepts a one-day-late letter")
	room(late, 29, 6)
	var before := late.balance
	check(late.act("guild_job_claim") and late.balance == before + 350, "Late letter pays exactly half")

	var purchase := fleet()
	purchase._advance_bank_calendar(1 - purchase._bank_elapsed_days)
	room(purchase, 29, 6)
	check(purchase.act("guild_job_list_procure"), "London refers the procurement to Dublin's market")
	purchase.voyage_experience.navigation = 1
	purchase.voyage_experience.navigation_xp = 0 # Original Dublin counter checkpoint.
	var sailing := cold_load(purchase)
	sailing._advance_bank_calendar(12)
	room(sailing, 31, 0)
	check(sailing.act("guild_job_start"), "The merchant accepts the same referral on May 30")
	var later_quote := sailing.guild_jobs.terms_for(sailing.guild_jobs.job)
	check(later_quote.good == 35 and later_quote.quantity == 14, "A delayed arrival gets the native May 30 quote")
	room(purchase, 31, 0)
	var rich_buyer := cold_load(purchase)
	rich_buyer.balance = 599999999
	check(rich_buyer.act("guild_job_start") and rich_buyer.balance == 600000000 and rich_buyer.guild_jobs.job.phase == "active",
		"Original procurement advance caps the purse without refusing the order")
	check(rich_buyer.last_receipt.contains("实收 1 金币"), "Capped advance receipt")
	before = purchase.balance
	check(purchase.act("guild_job_start") and purchase.balance == before + 1000, "Dublin pays the native procurement advance")
	var dublin_quote := purchase.guild_jobs.terms_for(purchase.guild_jobs.job)
	check(dublin_quote.good == 33 and dublin_quote.quantity == 5, "The May 18 counter quotes the verified five-crate order")
	var older := purchase.guild_jobs.save_state()
	older.job.erase("counter_date")
	older.job.erase("accepted_cargo")
	older.job.erase("slot_seed")
	var previous := Opening.GuildJobs.new()
	check(previous.restore(JSON.parse_string(JSON.stringify(older))) and previous.terms_for(previous.job).good == 32 and previous.terms_for(previous.job).quantity == 3,
		"Accepted silver orders from before dated quotations retain their cargo")
	var corrupted := purchase.guild_jobs.save_state()
	corrupted.job.counter_date = 631
	check(not previous.restore(corrupted), "An impossible merchant date is rejected on load")
	room(purchase, 2, 0)
	check(purchase.trade(33, true, 5) and purchase.trade(33, false, 3), "Buy the order and sell three crates en route")
	room(purchase, 31, 0)
	check(purchase.act("guild_job_deliver") and purchase.merchant_stock(33) == 0, "Procurement consumes partial cargo")
	check(purchase.last_receipt.contains("本次交付 2 箱") and purchase.last_receipt.contains("尚缺 3 箱"), "Part-delivery receipt")
	purchase = cold_load(purchase)
	check(purchase.guild_jobs.job.get("units") == 2, "Partial delivery stays credited after a cold load")
	var split := cold_load(purchase)
	var escort := {"id":"test-cargo","type":"nao","cell":[1,1],"hull":30,"hull_max":30,
		"crew":8,"crew_max":20,"guns":0,"ammo":0,"movement":2,"cargo":{"33":4,"34":2}}
	check(split.receive_prize(escort),"Receive a prize carrying copper and tin")
	room(split, 2, 0)
	check(split.trade(33,true,1,0),"Buy one additional crate for the flagship")
	room(split, 31, 0)
	var split_cash := split.balance
	check(split.act("guild_job_deliver") and split.balance==split_cash+2000,"Pay for the three outstanding crates once")
	check(split.ship_manifest(0).get("33",0)==0 and split.fleet_prizes.back().cargo=={"33":2,"34":2},
		"Unload one flagship crate and two prize crates while retaining the surplus and unrelated tin")
	split = cold_load(split)
	check(split.guild_jobs.job.is_empty() and split.merchant_stock(33)==2 and split.merchant_stock(34)==2 and not split.act("guild_job_deliver"),
		"A restored completed split delivery cannot pay again")
	purchase._advance_bank_calendar(1)
	var abandoned := cold_load(purchase)
	abandoned.balance = 333
	check(abandoned.act("guild_job_cancel") and abandoned.balance == 0 and abandoned.last_receipt.contains("退还预付款 333 金币"),
		"Cancel a part-delivered order with less cash than the advance")
	var expired_purchase := cold_load(purchase)
	expired_purchase._advance_bank_calendar(int(expired_purchase.guild_jobs.job.deadline) + 1 - expired_purchase._bank_elapsed_days)
	room(expired_purchase, 31, 0)
	var expired_cash := expired_purchase.balance
	check(expired_purchase.act("guild_job_expired") and expired_purchase.balance == expired_cash and expired_purchase.guild_jobs.job.is_empty(),
		"Expired part-delivery leaves the purse untouched")
	room(purchase, 2, 0)
	check(purchase.trade(33, true, 3), "Buy the outstanding cargo at the exchange")
	room(purchase, 31, 0)
	before = purchase.balance
	check(purchase.act("guild_job_deliver") and purchase.balance == before + 2000, "The next day still accepts the original goods and pays the full balance")
	purchase.voyage_experience.navigation = 10
	purchase.voyage_experience.navigation_xp = 142
	room(purchase,29,6)
	purchase._advance_bank_calendar(1)
	check(not purchase.act("guild_job_list_procure"), "London has no purchase order on May 20")
	purchase._advance_bank_calendar(1)
	check(purchase.act("guild_job_list_procure"), "London offers a fresh order on May 21 after the previous settlement")
	purchase = cold_load(purchase)
	room(purchase,31,0)
	check(not purchase.act("guild_job_start"), "The Dublin merchant cannot accept Amsterdam's referral")
	room(purchase,33,0)
	check(purchase.act("guild_job_start"), "The Amsterdam merchant accepts its own referral")

	# A save made before the introduction of rotating orders still describes
	# the original three-crate Dublin contract.
	var legacy := purchase.guild_jobs.save_state()
	legacy.job.erase("accepted_cargo")
	legacy.job.erase("slot_seed")
	legacy.job.erase("order")
	legacy.job.erase("counter_date")
	legacy.settled.erase("procure")
	check(purchase.guild_jobs.restore(legacy) and purchase.guild_jobs.terms_for(purchase.guild_jobs.job).origin == 31,
		"Existing fixed-order saves retain Dublin as the receiving market")

	var cargo := fleet()
	var old_freight := {"kind":"transport", "phase":"referral","day":0,"deadline":-1,"units":0,"late":false}
	check(cargo.guild_jobs.restore({"job":old_freight,"settled":{}}), "Resume fixed Dublin freight from an older save")
	room(cargo, 29, 0)
	check_split_freight(cold_load(cargo))
	check(cargo.act("guild_job_start") and cargo.merchant_stock(18) == 40, "London loads 40 cotton onto the actual fleet")
	check_freight_installments(cold_load(cargo))
	check_board_freight()
	cargo._advance_bank_calendar(int(cargo.guild_jobs.job.deadline) - cargo._bank_elapsed_days + 1)
	cargo.economy.trade_fame = 2345
	var shipper := cold_load(cargo)
	room(shipper, 29, 0)
	check(shipper.act("guild_job_expired") and shipper.economy.trade_fame == 2345, "Overdue freight at the shipper preserves trade fame")
	room(cargo, 45, 0)
	before = cargo.balance
	check(cargo.act("guild_job_deliver") and cargo.balance == before and cargo.merchant_stock(18) == 40, "Late freight is unremunerated and the refused cargo stays aboard")
	check(cargo.economy.trade_fame == 1870, "Consignee applies the native overdue penalty")

	var debt := fleet()
	debt._advance_bank_calendar(1 - debt._bank_elapsed_days)
	room(debt, 29, 6)
	check(debt.act("guild_job_list_debt"), "London points to Venice's bank")
	room(debt, 13, 8)
	check(debt.act("guild_job_start"), "Venice assigns the borrower")
	var cancelled := cold_load(debt)
	cancelled.economy.trade_fame = 2345
	cancelled.credit_piracy_fame(2345)
	room(cancelled, 13, 8)
	var expired := cold_load(cancelled)
	check(cancelled.act("guild_job_cancel") and cancelled.economy.trade_fame == 2100 and cancelled.piracy_fame == 2100,
		"Before the deadline Venice reduces both reputations to the native rounded value")
	expired._advance_bank_calendar(int(expired.guild_jobs.job.deadline) - expired._bank_elapsed_days + 1)
	room(expired,13,8)
	check(expired.act("guild_job_expired") and expired.economy.trade_fame == 1870 and expired.piracy_fame == 1870,
		"An overdue uncollected debt reduces both reputations")
	var target := debt._guild_terms(debt.guild_jobs.job)
	check_debtor_at_sea(cold_load(debt), target)
	debt = cold_load(debt)
	check(debt.guild_jobs.job.borrower == target.debtor, "Accepted borrower survives load")
	room(debt, int(target.destination), int(target.facility))
	var capped_debt := cold_load(debt)
	capped_debt.balance = Opening.BANK_CASH_CAP - 1
	check(capped_debt.act("guild_job_deliver") and capped_debt.balance == Opening.BANK_CASH_CAP, "Borrower repays into a nearly full purse")
	check(capped_debt.last_receipt.contains("已收回欠款 %d 金币" % (1 + int(target.drink)))
		and capped_debt.last_receipt.contains("归还 50000 金币本金"), "Distinguish the amount credited from the principal due")
	capped_debt = cold_load(capped_debt)
	room(capped_debt, 13, 8)
	check(capped_debt.act("guild_job_claim") and capped_debt.balance == Opening.BANK_CASH_CAP - 45000, "Bank collects the full principal after capped recovery and cold reload")
	before = debt.balance
	check(debt.act("guild_job_deliver") and debt.balance == before - int(target.drink) + 50000, "Receive the principal from the named borrower at their venue")
	debt = cold_load(debt)
	room(debt, 13, 8)
	var insufficient := cold_load(debt)
	var overdue := cold_load(debt)
	overdue._advance_bank_calendar(int(overdue.guild_jobs.job.deadline) + 1 - overdue._bank_elapsed_days)
	room(overdue, 13, 8)
	var overdue_cash := overdue.balance
	check(overdue.act("guild_job_claim") and overdue.balance == overdue_cash - 47500
		and overdue.last_receipt.contains("收到报酬 2500 金币") and overdue.last_receipt.contains("逾期报酬减半"),
		"Venice takes the principal and explains the halved fee at late settlement")
	insufficient.balance = 49999
	insufficient.economy.trade_fame = 2345
	check(insufficient.act("guild_job_claim") and insufficient.balance == 49999 and insufficient.economy.trade_fame == 1170,
		"Venice leaves the purse intact and halves rounded trade fame when principal is short")
	before = debt.balance
	check(debt.act("guild_job_claim") and debt.balance == before - 50000 + 5000, "Venice takes the principal and then pays the 5,000 gold fee")
	check(debt.piracy_fame == 150 and debt.guild_jobs.adventure_bonus == 300, "Native mixed fame for timely debt collection")
	check(cold_load(debt).guild_jobs.adventure_bonus == 300, "The earned guild adventure fame survives cold load")
	room(debt, 29, 6)
	check(debt.act("guild_job_list_debt") and cold_load(debt).guild_jobs.job.phase == "referral", "Repeat referral survives reload")
	var observed: Array = JSON.parse_string(FileAccess.get_file_as_string(get_script().resource_path.get_base_dir().path_join("native_venice_debt_report.json")))
	var eligible := {}
	for i in range(79,120):
		var person := debt.recruit_roster.contact_details(i)
		if not person.is_empty() and person.port < 42: eligible[i] = true
	for m in observed.size():
		for d in observed[m].size():
			check(Opening.GuildJobs.draw_borrower(Vector3i(1522,m+1,d+1),1,0,eligible) == observed[m][d], "Native Venice monthly roster %d/%d" % [m+1,d+1])
	check(Opening.GuildJobs.draw_borrower(Vector3i(1522,5,17),11,120,eligible) == 102, "Second original captain gets Ramusio on May 17")
	eligible.erase(103)
	check(Opening.GuildJobs.draw_borrower(Vector3i(1522,5,17),1,0,eligible) == 87, "Native fallback when the intended borrower is at sea")

	var hunt := fleet()
	hunt._advance_bank_calendar(1 - hunt._bank_elapsed_days)
	room(hunt, 29, 6)
	check(not hunt.act("guild_job_list_hunt"), "May 18 has no bounty")
	hunt._advance_bank_calendar(2)
	check(hunt.act("guild_job_list_hunt_2"), "May 20 offers two independent bounty slots")
	check(hunt.act("guild_job_cancel_hunt") and hunt.piracy_fame == 0, "An abandoned bounty cannot reduce fame below zero")
	check(hunt.act("guild_job_list_hunt"), "London offers a one-captain bounty")
	check(hunt.guild_jobs.record_pirate_victory(hunt._bank_elapsed_days), "The real fleet settlement can credit the outstanding bounty")
	before = hunt.balance
	hunt = cold_load(hunt)
	check(hunt.act("guild_job_claim") and hunt.balance == before + 10000 and hunt.piracy_fame == 300, "The original bounty pays 10,000 plus 300 piracy fame after cold load")
	check(not hunt.act("guild_job_claim"), "A paid bounty cannot pay twice")
	for _repeat in 3:
		check(hunt.act("guild_job_list_hunt") and hunt.act("guild_job_cancel_hunt"), "Repeat and abandon another bounty")
		hunt = cold_load(hunt)
	check(hunt.piracy_fame == 210, "All three penalties survived cold reload")
	hunt.credit_piracy_fame(50000)
	check(hunt.act("guild_job_list_hunt"), "Accept another bounty while at the fame cap")
	hunt._advance_bank_calendar(int(hunt.guild_jobs.job.deadline) - hunt._bank_elapsed_days + 1)
	check(not hunt.guild_jobs.record_pirate_victory(hunt._bank_elapsed_days), "Expired bounty rejects a late victory")
	check(hunt.act("guild_job_expired") and hunt.piracy_fame == 40000, "An overdue bounty retains eight tenths of capped fame")
	check(hunt.credit_piracy_fame(12000) == 10000 and cold_load(hunt).piracy_fame == 50000, "Later earnings can recover to the original fame cap")
	print("Ordinary guild contracts: ", failures, " failures")
	quit(1 if failures else 0)


func check_debtor_at_sea(game: Opening, target: Dictionary) -> void:
	var id := "md_crew_%03d" % int(target.debtor)
	var person := game.recruit_roster.contact_details(int(target.debtor))
	var at_sea := {"day":0,"generation":1,"ships":5,"commander":id,
		"navigation":int(person.stats["航海等级"]), "level":int(person.stats["战斗等级"]), "strength":int(person.stats["剑术"])}
	check(game.fleet_contacts.restore_state({"reformed":{"md-15":at_sea}}), "Assign the active debtor to a fleet")
	game = cold_load(game)
	var status := game.guild_job_status()
	check(target.name in status and "不在港内" in status, "Cold-loaded ledger identifies the absent borrower")
	room(game, int(target.destination), int(target.facility))
	var cash := game.balance
	check(not game.act("guild_job_deliver") and cash == game.balance, "The absent borrower cannot pay at the former lodging")
	room(game, 13, 8)
	check(game.actions().any(func(a): return a.id == "guild_job_cancel"), "The issuing bank still accepts a cancellation")
	check(game.fleet_contacts.restore_state({}), "Release controlled fleet assignment")
	room(game, int(target.destination), int(target.facility))
	check(game.act("guild_job_deliver") and game.balance == cash + 50000 - int(target.drink), "The same borrower can pay again upon return")


func check_split_freight(game: Opening) -> void:
	var escort := {"id":"freight-escort","type":"nao","cell":[1,1],"hull":30,"hull_max":30,
		"crew":8,"crew_max":20,"guns":0,"ammo":0,"movement":2,"cargo":{}}
	check(game.receive_prize(escort), "Add a second hold for freight")
	game.fleet_prizes[0].staff = 1
	game.cargo["34"] = game.ship_hold_space(0) - 10
	var hold := game.ship_manifest(1)
	hold["34"] = game.ship_hold_space(1) - 29
	check(game.ship_hold_space(0) == 10 and game.ship_hold_space(1) == 29, "Stage 39 free slots")
	var initial_job := game.guild_jobs.job.duplicate(true)
	var flagship := game.cargo.duplicate()
	var escort_load := hold.duplicate()
	check(game.act("guild_job_start") and game.guild_jobs.job == initial_job
		and game.cargo == flagship and hold == escort_load, "Reject 40 crates without modifying either manifest or contract")
	hold["34"] -= 1
	check(game.act("guild_job_start") and game.guild_jobs.job.phase == Opening.GuildJobs.ACTIVE,
		"Retry successfully with exactly 40 free slots")
	game = cold_load(game)
	check(game.ship_manifest(0).get("18") == 10 and game.ship_manifest(1).get("18") == 30,
		"Cold reload preserves the 10/30 split")


func check_freight_installments(game: Opening) -> void:
	check(game.trade(18, false, 2), "Sell two of the forty cotton crates in London")
	room(game, 45, 0)
	check(game.act("guild_job_deliver") and game.guild_jobs.job.units == 38 and game.merchant_stock(18) == 0,
		"The consignee takes exactly the 38 crates aboard")
	game = cold_load(game)
	check(game.guild_job_status().contains("2 箱") and game.guild_jobs.job.phase == "active", "Two crates still due after reload")
	room(game, 29, 0)
	check(game.trade(18, true, 2), "Buy replacement cotton through the London exchange")
	room(game, 45, 0)
	check(game.act("guild_job_deliver") and game.guild_jobs.job.units == 40 and game.merchant_stock(18) == 0,
		"Two replacement crates finish the order")
	game = cold_load(game)
	var valid_claim := game.guild_jobs.save_state()
	for invalid_count in [0, 39, 41]:
		var invalid := valid_claim.duplicate(true)
		invalid.job.units = invalid_count
		check(not game.guild_jobs.restore(invalid) and game.guild_jobs.save_state() == valid_claim,
			"Reject inconsistent fixed freight claim with %d crates without replacing the valid claim" % invalid_count)
	room(game, 29, 0)
	for purse in [5000, 599998999, 599999000, 599999001, 599999999, 600000000]:
		var claim := cold_load(game)
		claim.balance = purse
		var fame := claim.economy.trade_fame
		check(claim.act("guild_job_claim") and claim.balance == mini(purse + 1000, 600000000)
			and claim.economy.trade_fame == fame + 200, "Native freight settlement at purse %d" % purse)
		if purse > 599999000:
			check(claim.last_receipt.contains("实收 %d 金币" % (600000000 - purse)), "Receipt reports the actual credited amount")
		claim = cold_load(claim)
		check(claim.guild_jobs.job.is_empty() and not claim.act("guild_job_claim"), "Settled freight cannot pay again after reload")

func check_board_freight() -> void:
	var game := fleet()
	room(game, 29, 6)
	for day in 30:
		if game.act("guild_job_list_transport"): break
		game._advance_bank_calendar(1)
	if game.guild_jobs.job.is_empty():
		check(false, "London board offered no freight in 30 days")
		return
	var terms := game._guild_terms(game.guild_jobs.job)
	room(game, terms.origin, 0)
	var packed := cold_load(game)
	packed.cargo.clear()
	var freight_good := int(terms.good)
	for offset in 5: packed.cargo[str((freight_good + offset + 1) % 46)] = 1
	var before := packed.cargo.duplicate()
	check(packed.act("guild_job_start") and packed.guild_jobs.job.phase == Opening.GuildJobs.REFERRAL
		and packed.cargo == before, "Five unrelated goods leave the consignment at the counter")
	packed.cargo.erase(str((freight_good + 1) % 46))
	packed.cargo[str(freight_good)] = 1
	var expected := int(packed._guild_terms(packed.guild_jobs.job).quantity)
	check(packed.room_for_goods(0, freight_good) == 0 and packed.act("guild_job_start")
		and packed.guild_jobs.job.phase == Opening.GuildJobs.ACTIVE
		and packed.cargo.size() == 5 and packed.merchant_stock(freight_good) == expected + 1,
		"Guild freight tops up an existing fifth-slot manifest")
	packed = cold_load(packed)
	check(packed.merchant_stock(freight_good) == expected + 1, "Full-manifest guild consignment survives reload")
	if not game.act("guild_job_start"):
		check(false, "Accept this board's freight from the merchant")
		return
	terms = game._guild_terms(game.guild_jobs.job)
	var good := int(terms.good)
	var quantity := int(terms.quantity)
	var name_of_goods: String = game.MARKET_DATA.data.names[good]
	check(quantity > 1 and game.merchant_stock(good) >= quantity, "Merchant loaded the quoted freight")
	check(game.trade(good, false, 1), "Sell one crate before visiting the consignee")
	room(game, terms.destination, 0)
	check(game.act("guild_job_deliver") and game.guild_jobs.job.units == quantity - 1, "Partial consignment recorded against the board order")
	game._advance_bank_calendar(1)
	game = cold_load(game)
	check(game.guild_job_status().contains("1 箱" + name_of_goods), "Tomorrow's counter draw preserves the accepted good and outstanding crate")
	var source_port := -1
	for port in 100:
		room(game, port, 0)
		if game.trade(good, true, 1):
			source_port = port
			break
	check(source_port >= 0, "Source the outstanding crate through an original exchange")
	room(game, terms.destination, 0)
	check(game.act("guild_job_deliver") and game.guild_jobs.job.phase == Opening.GuildJobs.CLAIM, "Consignee signs off the completed order")
	game._advance_bank_calendar(180)
	game = cold_load(game)
	room(game, terms.origin, 0)
	var cash := game.balance
	var fame := game.economy.trade_fame
	check(game.act("guild_job_claim") and game.balance == cash + int(terms.reward) and game.economy.trade_fame == fame + int(terms.trade), "A punctual freight delivery still earns the full reward six months later")
	game = cold_load(game)
	check(not game.act("guild_job_claim"), "Completed board freight cannot be redeemed twice")
	print("Board freight ", terms.origin, " -> ", terms.destination, ": ", quantity, " ", name_of_goods, ", replacement bought at ", source_port, ", delayed claim ", game.balance - cash)
