extends SceneTree

const Opening := preload("res://joao_opening.gd")
const Doors := preload("res://seville_facilities.gd")
const Outfitter := preload("res://outfitter.gd")
const Story := preload("res://story_player.gd")
const Portraits := preload("res://character_portraits.gd")

var failures := 0


func _initialize() -> void:
	_test_hours_and_slots()
	_test_equipment()
	_test_bank()
	_test_visit_save()
	_test_night_shop()
	_test_day_end()
	_test_greeting()
	_test_sell_all(2500)
	_test_sell_all(Opening.BANK_CASH_CAP - 1)
	_test_span_records()
	print("FAILURES: ", failures)
	quit(1 if failures > 0 else 0)


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _port(tick := 16, street := "square") -> Opening:
	var game := Opening.new()
	game.location = street
	game._commissioned = true
	game._ship = true
	game._enrico = true
	game._sailors = Opening.STARTING_SAILORS
	game.balance = 2500
	game.seville_tick = tick
	game._forced_entry_cost_ticks = 1
	return game


func _ids(options: Array[Dictionary]) -> Array:
	return options.map(func(row: Dictionary): return row.id)


func _test_hours_and_slots() -> void:
	var windows := [[[8, 40]], [[0, 8], [16, 48]], [[8, 40]], [[0, 48]], [[0, 48]], [[8, 40]],
		[[8, 40]], [[0, 48]], [[8, 40]], [[4, 6], [16, 40]], [[8, 48]], [[32, 48]]]
	for slot in windows.size():
		var hours_match := true
		for tick in 48:
			var expected: bool = windows[slot].any(func(window: Array): return tick >= window[0] and tick < window[1])
			hours_match = hours_match and Doors.is_open(slot, tick) == expected
		_check(hours_match, "hours agree at every half-hour for slot %d" % slot)

	var game := Opening.new()
	game._forced_entry_cost_ticks = 1
	_check(game.seville_tick == 16 and game.act("next") and game.location == "inn_intro" and game.seville_tick == 16,
		"the prologue starts at 08:00 with a frozen tavern visit")
	_check(game.act("next") and game.location == "street" and game.seville_tick == 17
		and game.act("go_home") and game.location == "manor" and game.act("accept") and game.seville_tick == 18,
		"both scripted exits settle their visit once")
	_check(game.facility_steps().get(4) == Vector2i(11, 16) and not game.facility_steps().has(11),
		"Lisbon has a distinct lodging door and no fortune door")

	game = _port(31, "seville")
	_check(game.act("fortune") and game.location == "seville" and game.seville_tick == 31 and not game.door_denied_notice.is_empty(),
		"the foreign fortune door rejects at 15:30")
	game.seville_tick = 32
	_check(game.act("fortune") and game.seville_slot == 11 and "fortune_life" in _ids(game.actions())
		and game.act("back") and game.facility_return_cell == Vector2i(3, 10), "the fortune door opens at 16:00 and returns to its own step")
	game = _port(16, "seville")
	_check(game.act("lodging") and game.seville_slot == 4 and "inn_stay" in _ids(game.actions()),
		"foreign lodging uses slot 4")
	game = _port()
	_check(game.act("inn") and game.location == "inn" and game._active_visit.get("slot") == 1,
		"the legacy inn action still enters the tavern")

	game = _port(44)
	_check(game.act("home") and game.location == "square" and game.seville_tick == 44,
		"the residence requires a story invitation")
	game._tavern_gift = true
	game.seville_tick = 43
	_check(game.act("home") and game.location == "square" and game.seville_tick == 43,
		"the invitation is unavailable at 21:30")
	game.seville_tick = 47
	_check(game.act("home") and game.location == "home" and game.act("night_visit") and game.seville_tick == 47,
		"the residence admits an invited visitor at 23:30")
	game = _port()
	game.diplomacy._standing[0] = 0
	game.diplomacy._guard_seed = 1
	_check(game.act("palace") and game.location == "square" and game.seville_tick == 16
		and game._active_visit.is_empty() and game.door_denied_notice.contains("卫兵"),
		"palace guards refuse from the street without committing a visit")


func _test_equipment() -> void:
	var game := _port()
	var weapon := "刺剑"
	var armor := str(Outfitter.item(16).name)
	game.inventory.assign([weapon, armor, "望远镜"])
	_check("equip_" + weapon in _ids(game.equipment_options()) and game.act("equip_" + weapon)
		and game.act("equip_" + armor) and game.equipment_summary().weapon == weapon
		and game.equipment_summary().armor == armor and game.equipment_summary().items.size() == 2,
		"equipment queries list the pack and both equipped slots")
	for id in ["market", "bank", "inn", "yard", "palace", "pier", "guild", "shop", "church", "lodging"]:
		game.seville_tick = 16
		var entered := game.act(id)
		var leaks := _ids(game.actions()).any(func(action: String):
			return action.begins_with("equip_") or action.begins_with("unequip"))
		_check(entered and game.location != "square" and not leaks and game.act("back"),
			"the %s room exposes no equipment action" % id)
	_check(game.act("unequip") and game.act("unequip_armor") and game.equipped_weapon.is_empty()
		and game.equipped_armor.is_empty() and not game.act("equip_望远镜"),
		"the dedicated equipment actions validate the pack and remove both items")


func _test_bank() -> void:
	for street in ["square", "seville"]:
		var door := "bank" if street == "square" else "door_8"
		for tick in [7, 40]:
			var game := _port(tick, street)
			_check(game.act(door) and game.location == street and game.seville_slot == -1
				and game._active_visit.is_empty() and game.seville_tick == tick and game._bank_elapsed_days == 0
				and game.door_denied_notice.contains(Doors.clock_text(tick)),
				"%s bank refuses at %s with no visit or elapsed time" % [street, Doors.clock_text(tick)])
		for cost in [1, 2, 3]:
			var game := _port(8, street)
			game._forced_entry_cost_ticks = cost
			var entered := game.act(door) and game.at_bank() and game.seville_tick == 8
			var exited: bool = game.act("back") and game.location == street and game.seville_tick == 8 + cost
			var step := Vector2i(22, 19) if street == "square" else Vector2i(22, 11)
			_check(entered and exited and game.facility_return_cell == step and not game.act("back")
				and game._bank_elapsed_days == 0 and game.seville_tick == 8 + cost,
				"%s bank visit consumes %d ticks once at exit" % [street, cost])

	var game := _port(7)
	_check(game.act("bank") and game.act("wait_open") and game.at_bank() and game.seville_tick == 8,
		"explicitly waiting on the street rechecks the bank door at 04:00")
	var dialogue := game.narrative_text()
	_check(game.bank_transaction("deposit", 1200) and game.bank_account == 1200 and game.seville_tick == 8
		and game.narrative_text() == dialogue and game.last_action_notice.contains("1200")
		and game.consume_notice().contains("1200") and game.consume_notice().is_empty(),
		"the bank receipt is consumed separately from the room dialogue")


func _test_visit_save() -> void:
	var game := _port(8)
	game._forced_entry_cost_ticks = 3
	_check(game.act("bank"), "open the bank for an indoor save")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(game.to_save()))
	var visit: Dictionary = saved.active_visit
	_check(visit.entry_day == 0 and visit.entry_tick == 8 and visit.entry_cost == 3
		and visit.port_id == 0 and visit.slot == 8 and Vector2i(visit.return_cell[0], visit.return_cell[1]) == Vector2i(22, 19)
		and not visit.clock_committed, "the save includes the pending cost and the return anchor")
	var restored := Opening.new()
	_check(restored.restore(saved) and restored._active_visit.visit_id == visit.visit_id
		and restored.seville_tick == 8 and restored.act("back") and restored.seville_tick == 11
		and restored.facility_return_cell == Vector2i(22, 19), "a cold indoor restore settles the original cost on exit")

	for key in ["active_visit", "visit_sequence", "daily_visits"]:
		saved.erase(key)
	_check(restored.restore(saved) and restored.at_bank() and restored._active_visit.clock_committed
		and restored.act("back") and restored.seville_tick == 8, "an old indoor save exits without a retroactive charge")


func _test_night_shop() -> void:
	for row: Array in [["square", "shop", 0], ["seville", "door_9", 1]]:
		var port: int = row[2]
		var secret := int(Outfitter.DATA.data.towns[port][3])
		var day_stock := Outfitter.stock(port, 16)
		for tick in [3, 4, 5, 6]:
			var game := _port(tick, row[0])
			game._forced_entry_cost_ticks = 3
			var label := "%s %s" % [row[0], Doors.clock_text(tick)]
			var handled := game.act(row[1])
			if tick in [4, 5]:
				var stock := day_stock.duplicate()
				if secret >= 0:
					stock.append(secret)
				var expected := stock.map(func(id: int): return "outfit_buy_%d" % id)
				_check(handled and game.location != row[0] and game.seville_tick == tick
					and _ids(game.actions()).filter(func(id: String): return id.begins_with("outfit_buy_")) == expected,
					"%s offers the night stock, including the fourth slot when stocked" % label)
				game.seville_tick = 6
				_check(game.facility_open(9) and _ids(game.actions()).has(expected.back()),
					"%s reads the admitted clock snapshot" % label)
				game.seville_tick = tick
				_check(game.act("back") and game.seville_tick == tick + 3, "%s charges on exit" % label)
			else:
				_check(handled and game.location == row[0] and game.seville_tick == tick and not game.door_denied_notice.is_empty(),
					"%s denies entry on the street" % label)


func _test_day_end() -> void:
	var game := _port(47)
	game._forced_entry_cost_ticks = 3
	game._bank_elapsed_days = 14
	game._set_bank_account(1000, false)
	game.sailing_weather.oil_days = 2
	_check(game.act("pier") and game.seville_tick == 47 and game.bank_account == 1000
		and game.act("back") and game.seville_tick == 0 and game._bank_elapsed_days == 15
		and game.calendar_date(15) == Vector3i(1522, 6, 1) and game.bank_account == 1030
		and game.sailing_weather.oil_days == 1, "an ordinary midnight exit settles one day and one month")
	game.seville_tick = 16
	_check(game.act("pier"), "open the supply counter")
	var dialogue := game.narrative_text()
	_check(game.resupply("food", 2) and game.last_action_notice.contains("2 桶")
		and game.narrative_text() == dialogue and game.seville_tick == 16,
		"resupply writes a receipt independently of the dialogue and clock")

	game = _port(46)
	game._forced_entry_cost_ticks = 3
	game._bank_elapsed_days = 14
	game._set_bank_account(-1000, true)
	_check(game.act("lodging") and game.location == "lisbon_room" and game.seville_slot == 4
		and game.seville_tick == 46, "Lisbon lodging opens at 23:00")
	var restored := Opening.new()
	_check(restored.restore(JSON.parse_string(JSON.stringify(game.to_save()))) and restored.act("inn_sleep")
		and restored._bank_elapsed_days == 15 and restored.seville_tick == 16 and restored.bank_account == -1100
		and restored._active_visit.is_empty() and restored.location == "square"
		and restored.facility_return_cell == Vector2i(11, 16) and not restored.act("back"),
		"lodging wakes at 08:00 after one month-end and cancels the pending cost")
	game = _port(4, "seville")
	_check(game.act("lodging") and not game.act("inn_sleep", 24) and game.act("inn_stay", 22)
		and game.location == "seville" and game._bank_elapsed_days == 1 and game.seville_tick == 44,
		"the legacy lodging action accepts a valid custom wake hour")


func _test_greeting() -> void:
	var game := _port()
	_check(game.act("tavern"), "enter the tavern through its explicit action")
	var first := game.visit_greeting()
	var visits := game.daily_visits.duplicate()
	var stable: bool = not first.is_empty() and first.get("visit_id") == game._active_visit.visit_id
	for read in 5:
		game.note_daily_visit(game.daily_place())
		game.narrative_text()
		stable = stable and game.visit_greeting() == first and game.daily_visits == visits
	_check(stable and int(visits.get("tavern", 0)) == 1,
		"only the successful door entry selects and counts a greeting")
	var restored := Opening.new()
	_check(restored.restore(JSON.parse_string(JSON.stringify(game.to_save()))) and restored.visit_greeting() == first
		and restored.daily_visits == visits, "cold restore retains the same speaker and greeting without a new count")
	_check(game.act("tavern_gift") and game.farewell_page == 0 and game.visit_greeting().is_empty()
		and game.daily_greeting().is_empty() and game.daily_speaker().is_empty() and game.daily_visits == visits,
		"the farewell scene owns its dialogue and suppresses the visit greeting")
	while game.farewell_page >= 0 and game.act("farewell_next"):
		pass
	_check(game.visit_greeting() == first and game.act("back") and game.act("tavern")
		and game.visit_greeting().get("visit_id") != first.get("visit_id") and game.daily_visits.get("tavern") == 2,
		"the next tavern visit gets a fresh identity and one additional count")


func _market(cash: int) -> Opening:
	var game := _port()
	game.balance = cash
	game.cargo = {"16": 20, "42": 10}
	game.fleet_prizes.append({"cargo": {"42": 15}, "staff": 0})
	game.act("market")
	return game


func _test_sell_all(cash: int) -> void:
	var game := _market(cash)
	var single := _market(cash)
	var before := game.to_save()
	var preview := game.sell_all_cargo_preview()
	var sells := game.market_sell_rows()
	_check(not game.market_buy_rows().is_empty() and sells.size() == 2 and preview.total_boxes == 45
		and preview.items.size() == 2 and preview.items[1].lots.size() == 2 and game.to_save() == before,
		"market rows and the fleet sale preview leave the state untouched")
	var all_sold := true
	for id in [16, 42]:
		all_sold = single.trade(id, false, single.merchant_stock(id)) and all_sold
	var quote := game.narrative_text()
	_check(all_sold and game.act("sell_all_cargo") and game.balance == single.balance
		and game.balance - cash == preview.total_gold and game.market_rates._indices == single.market_rates._indices
		and game.economy.trade_fame == single.economy.trade_fame and game.ship_manifest(0).is_empty()
		and game.ship_manifest(1).is_empty() and game.seville_tick == 16,
		"the batch matches sequential cash, prices, fame and manifests at starting cash %d" % cash)
	_check(game.narrative_text() == quote and game.consume_notice().contains(str(preview.total_gold))
		and game.consume_notice().is_empty() and not game.act("sell_all_cargo")
		and game.sell_all_cargo_preview().total_boxes == 0, "the summary is independent and the cleared fleet cannot sell twice")
	if cash == Opening.BANK_CASH_CAP - 1:
		_check(preview.total_gold == 1, "the purse cap only limits the credited gold")


func _test_span_records() -> void:
	var rows := Story.span_records("joao", [61, 67])
	var speakers := {}
	var consistent := rows.size() == 7
	for row: Dictionary in rows:
		var original := Story.record("joao", row.id)
		consistent = consistent and row.speaker == original.speaker and row.plate == original.plate
		consistent = consistent and row.rom == original.rom and row.text == original.text
		consistent = consistent and Portraits.is_portrait(row.portrait) and row.portrait == original.portrait
		speakers[row.speaker] = row.portrait
	var faces := {}
	for portrait: Texture2D in speakers.values():
		faces[portrait] = true
	_check(consistent and speakers.size() >= 3 and faces.size() == speakers.size(),
		"the multi-speaker span preserves each message and resolves distinct 40×48 portraits")
	_check(not Story.span_narrative("joao", [61, 67], "", "").is_empty()
		and Story.span_records("joao", [61, 67, 0, 1]).is_empty(), "legacy span rendering and invalid segment handling still work")
