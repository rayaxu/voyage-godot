extends SceneTree

const Main = preload("res://opening.tscn")
const Sea = preload("res://lisbon_sea.gd")
const CAPE := Vector2(116.5, 376.5)
const ESTUARY_ENTRANCE := Vector2(138.5, 376.5)
const ESTUARY_BEND := Vector2(138.5, 374.5)
const STEP := 1.0 / 60.0
var view
var save_directory: String
var errors := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool, message: String) -> void:
	if not value:
		printerr(message)
		errors += 1

func _click(label: String) -> void:
	for candidate in view.find_children("*", "Button", true, false):
		if candidate.text == label and candidate.is_visible_in_tree() and not candidate.disabled:
			candidate.pressed.emit()
			for i in 120:
				if not is_instance_valid(view.street) or view.street._route.is_empty():
					break
				view.street._physics_process(0.13)
			return
	_check(false, "Missing enabled button: " + label)

func _trade(id: int, count: int, buying: bool) -> void:
	var menu = view.find_child("TradeCounter", true, false)
	if menu == null:
		_check(false, "Trading post missing")
		return
	menu.chooser.select(menu.chooser.get_item_index(id))
	menu.chooser.item_selected.emit(menu.chooser.selected)
	menu.quantity.value = count
	var button: Button = menu.buy if buying else menu.sell
	_check(not button.disabled, "Trade button disabled for %d" % id)
	if not button.disabled:
		button.pressed.emit()


func _supply(kind: String, count: int, unloading := false) -> void:
	var counter = view.find_child("SupplyCounter", true, false)
	if counter == null:
		_check(false, "Missing pier supply counter")
		return
	counter.operation.select(int(unloading))
	counter.operation.item_selected.emit(int(unloading))
	counter.quantity.value = count
	var button: Button = counter.water_button if kind == "water" else counter.food_button
	_check(not button.disabled, "Supply operation disabled")
	if not button.disabled:
		button.pressed.emit()


func _bank(op: String, amount: int) -> void:
	var menu = view.find_child("BankCounter", true, false)
	if menu == null:
		_check(false, "Missing bank counter")
		return
	var index: int = menu.OPERATIONS.keys().find(op)
	menu.operation.select(index)
	menu.operation.item_selected.emit(index)
	menu.quantity.value = amount
	_check(not menu.submit.disabled and menu.quantity.value == amount, "Unexpected bank limit: " + op)
	if not menu.submit.disabled:
		menu.submit.pressed.emit()


func _penniless_voyage() -> void:
	view._start_game()
	for step in ["继续","继续","回家见父亲","领命，与洛克同行","去造船厂","接收赫尔墨斯二号","回到港区","去教堂","邀请神父同行","回到港区","去出港所","出港","确认出港"]:
		_click(step)
	_check(view.game.balance == 0 and view.game.cargo.is_empty(), "Alternate departure is not penniless")
	await process_frame
	_touch_sail(Vector2(118, 360), Vector2(118, 360))
	_touch_sail(CAPE, CAPE)
	_touch_sail(ESTUARY_ENTRANCE, ESTUARY_ENTRANCE)
	_touch_sail(ESTUARY_BEND, ESTUARY_BEND)
	_touch_sail(Sea.SEVILLE, Sea.SEVILLE_ANCHORAGE)
	_click("停靠塞维利亚")
	_click("去银行")
	if not view.game.at_bank(): _click("等到开门")
	_bank("borrow", 500)
	_click("回到塞维利亚街头")
	_click("去酒馆")
	if not view.game.Seville.is_open(1, view.game.seville_tick): _click("等到开门")
	var wage: int = view.game.hire_price()
	_click("雇用水手 · %d 金币" % wage)
	_check(view.game.sailors == 21 and view.game.balance == 500 - wage, "Tavern recruit was not assigned")
	_click("回到塞维利亚街头")
	_click("去交易所")
	if not view.game.facility_open(0): _click("等到开门")
	_trade(42, 2, true)
	_click("回到塞维利亚街头")
	_click("去出港所")
	_supply("water", 7)
	_supply("food", 7)
	_check(view.game.balance == 96 and view.game.bank_account == -500, "Relief expenses")
	_click("回标题")
	_close()
	_open()
	_click("继续自动存档")
	_check(view.game.bank_account == -500 and view.game.sailors == 21, "Lost debt or hired sailor")
	_click("离开塞维利亚")
	if not view.game.is_at_sea(): _click("确认出港")
	await process_frame
	_touch_sail(ESTUARY_BEND, ESTUARY_BEND)
	_touch_sail(ESTUARY_ENTRANCE, ESTUARY_ENTRANCE)
	_touch_sail(CAPE, CAPE)
	_touch_sail(Sea.PORT, Sea.ANCHORAGE)
	_click("停靠里斯本")
	_click("回到港区")
	_click("去交易所")
	if not view.game.facility_open(0): _click("等到开门")
	_trade(42, 2, false)
	_click("回到港区")
	_click("去银行")
	if not view.game.at_bank(): _click("等到开门")
	_bank("repay", 338)
	_check(view.game.balance == 0 and view.game.bank_account == -162, "Cross-port repayment")


func _open() -> void:
	view = Main.instantiate()
	view.slots.directory = save_directory
	root.add_child(view)

func _close() -> void:
	root.remove_child(view)
	view.free()

func _same_sea_state(expected: Dictionary) -> bool:
	var actual: Dictionary = view.sea.ship_state()
	if expected.size() != actual.size(): return false
	for key in expected:
		if not actual.has(key) or not is_equal_approx(float(actual[key]), float(expected[key])): return false
	return true

func _touch_sail(waypoint: Vector2, target: Vector2) -> void:
	var sea: Sea = view.sea
	if not is_instance_valid(sea):
		_check(false, "Sea screen unavailable for waypoint %s" % waypoint)
		return
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = sea._project(waypoint, sea._map_rect())
	sea._gui_input(touch)
	if not sea._sailing_to_point:
		_check(false, "Touch rejected voyage waypoint %s" % waypoint)
		return
	var frame_limit := ceili(sea._ship.distance_to(target) / STEP) * 8 + 120
	for frame in frame_limit:
		var before := sea._ship
		sea._physics_process(STEP)
		var delta := (sea._ship - before).abs()
		# Native speed tops out at 40 knots, or 60 eighth-cells per second on each axis.
		if not sea._is_water(sea._ship) or maxf(delta.x,delta.y) > 7.5 * STEP + 0.001:
			_check(false, "Ship crossed land or moved discontinuously near %s" % before)
			return
		if not sea._sailing_to_point:
			break
	_check(sea._ship.distance_to(target) < 0.012, "Ship stopped at %s en route to %s" % [sea._ship, target])

func _run() -> void:
	save_directory = OS.get_environment("VOYAGE_TEST_SLOT_DIR")
	if save_directory.is_empty() or not DirAccess.dir_exists_absolute(save_directory):
		printerr("Set VOYAGE_TEST_SLOT_DIR to an empty scratch directory.")
		quit(1)
		return
	if not DirAccess.get_files_at(save_directory).is_empty():
		printerr("Test slot directory is not empty")
		quit(1)
		return
	_open()
	_click("航海资料库")
	_check(view.page == "catalog", "Catalog must remain reachable")
	_click("回标题")
	_click("新游戏")
	_click("选择约翰")
	for step in ["继续", "继续", "回家见父亲", "领命，与洛克同行", "去出港所"]:
		_click(step)
	_check(not view.game.act("sail") and view.game.balance == 0, "Departure gate or opening money is wrong")
	for step in ["回到港区","去道具店","领取赠礼 · 刺剑","回到港区","去造船厂","接收赫尔墨斯二号","回到港区","去教堂","邀请神父同行","回到港区","去红鲸亭","向酒馆的朋友道别","回到港区","去交易所"]:
		_click(step)
		if step == "向酒馆的朋友道别":
			for page in view.game.FAREWELL_LINES.size(): _click("继续")
	_check(view.game.balance == 1000 and not view.game.trade(16, true, 23), "Unaffordable purchase")
	_trade(16, 10, true)
	_check(view.game.balance == 550 and view.game.cargo_count() == 10, "Lisbon salt purchase")
	for step in ["回到港区","去出港所","出港","取消出港","出港","确认出港"]:
		_click(step)
	_check(not view.game.trade(16, false, 1), "Trade at sea")
	_check(is_instance_valid(view.sea), "Sea did not open")
	if not is_instance_valid(view.sea):
		quit(1)
		return
	await process_frame
	_check(view.sea._ship == Sea.SPAWN, "First departure did not start at Lisbon")
	_touch_sail(Vector2(118, 360), Vector2(118, 360))
	var underway: Dictionary = view.sea.ship_state()
	var stores: Dictionary = view.game.to_save()
	_click("即时存档")
	_click("回标题")
	_close()
	_open()
	_click("继续自动存档")
	_check(view.game.is_at_sea() and _same_sea_state(underway) and
		is_equal_approx(float(view.game.to_save().sea_distance), float(stores.sea_distance)) and view.game.to_save().water_tenths == stores.water_tenths, "Cold resume did not restore current sea position")
	_check(view.game.inventory.has("刺剑") and view.game.crew_names.size() == 3, "Lost item or crew on cold resume")
	await process_frame
	_touch_sail(CAPE, CAPE)
	_touch_sail(ESTUARY_ENTRANCE, ESTUARY_ENTRANCE)
	_touch_sail(ESTUARY_BEND, ESTUARY_BEND)
	_touch_sail(Sea.SEVILLE, Sea.SEVILLE_ANCHORAGE)
	_click("停靠塞维利亚")
	_check(view.game.location == "seville", "Seville arrival failed")
	_click("回标题")
	_close()
	_open()
	_click("继续自动存档")
	_check(view.game.location == "seville", "Seville autosave failed")
	if not is_instance_valid(view.street):
		printerr("Arrival screen: ", view.game.location)
		quit(1)
		return
	_check(view.street.cell == view.street.SEVILLE_PIER, "Wrong Seville arrival cell")
	var dawn: Dictionary = view.game.to_save()
	dawn.erase("seville_slot")
	dawn.erase("seville_tick")
	dawn.erase("cargo")
	dawn.version = 1
	for field in ["water", "food", "water_tenths", "food_tenths", "sea_distance"]:
		dawn.erase(field)
	var legacy = view.game.get_script().new()
	_check(legacy.restore(dawn) and legacy.seville_tick == 11 and legacy.cargo.is_empty(), "Legacy Seville save is incompatible")
	for slot in [0, 7, 5, 2, 6, 8, 10, 9, 1, 11, 4, 3]:
		var label: String = view.game.Seville.NAMES[slot]
		_click("去" + label)
		_check(view.game.location == "seville_room" and view.game.seville_slot == slot, "Wrong door: " + label)
		if view.game.location != "seville_room": break
		if not view.game.Seville.is_open(slot, view.game.seville_tick) and slot != 7:
			_click("等到开门")
		if slot == 0:
			_check(view.game.cargo.get("16") == 10 and view.game.balance == 550, "Cargo lost in transit or load")
			_check(not view.game.trade(16, false, 11) and not view.game.trade(16, true, 1), "Invalid quantity or absent local supply")
			_trade(16, 10, false)
			_trade(42, 8, true)
			_check(view.game.balance == 278 and view.game.cargo == {"42": 8}, "Seville prices or cargo")
			var bad: Dictionary = view.game.to_save()
			for manifest in [{"42": 81}, {"42": -1}, {"42": 0.5}, {"999": 1}, {"42": 55, "16": 26}]:
				bad.cargo = manifest
				_check(not view.game.restore(bad) and view.game.cargo == {"42": 8}, "Damaged cargo save accepted")
		if slot == 7:
			_check(view.game.narrative_text().contains("锁") and not view.game.act("wait_open"), "Mansion lock")
		elif not view.game.Seville.is_open(slot, view.game.seville_tick):
			_click("等到开门")
			_check(view.game.Seville.is_open(slot, view.game.seville_tick), "Door did not open: " + label)
		if slot == 9:
			var shop_time: int = view.game.seville_tick
			_click("回标题")
			_close()
			_open()
			_click("继续自动存档")
			_check(view.game.seville_slot == 9 and view.game.seville_tick == shop_time, "Room/time lost on cold restart")
		if slot == 3:
			_check(view.game.water == 3 and view.game.food == 3 and not view.game.act("sail"), "Reference arrival or departure gate differs")
			_check(not view.game.resupply("food", 80), "Unaffordable or overflowing load accepted")
			_supply("water", 8)
			_supply("water", 1, true)
			_supply("food", 7)
			_check(view.game.balance == 145 and view.game.water == 10 and view.game.food == 10, "Pier prices or supplies")
			_click("回标题")
			_close()
			_open()
			_click("继续自动存档")
			_check(view.game.balance == 145 and view.game.water == 10 and view.game.food == 10, "Resupply not saved")
		_click("回到塞维利亚街头")
		_check(view.street.cell == view.game.Seville.STEPS[slot], "Lost exterior doorway: " + label)
	_click("离开塞维利亚")
	if not view.game.is_at_sea(): _click("确认出港")
	_check(view.game.is_at_sea() and view.sea._ship == Sea.SEVILLE_ANCHORAGE, "Departure did not return to Seville anchorage")
	await process_frame
	_touch_sail(ESTUARY_BEND, ESTUARY_BEND)
	_touch_sail(ESTUARY_ENTRANCE, ESTUARY_ENTRANCE)
	_touch_sail(CAPE, CAPE)
	_touch_sail(Sea.PORT, Sea.ANCHORAGE)
	_click("停靠里斯本")
	_check(view.game.location == "pier", "Dock did not lead back to port")
	_click("回到港区")
	_click("去交易所")
	if not view.game.facility_open(0): _click("等到开门")
	_trade(42, 8, false)
	_check(view.game.balance == 1113 and view.game.cargo.is_empty(), "Return sale and voyage income")
	_click("回标题")
	_click("读取即时存档")
	_check(view.game.is_at_sea() and _same_sea_state(underway), "Manual sea save was overwritten by port autosave")
	_click("即时存档")
	var latest: Dictionary = view.slots.candidates("manual")[0]
	var path := save_directory.path_join("joao-manual-%d.json" % int(latest.bank))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{")
	file.close()
	_click("回标题")
	_click("读取即时存档")
	_check(view.game.is_at_sea(), "Truncated latest save did not recover from the previous bank")
	# Sail offshore until the third uninterrupted midnight, without setting time or position.
	await process_frame
	for waypoint in [Vector2(103,360), Vector2(103,385), Vector2(110,385), Vector2(110,354), Vector2(103,354)]:
		if view.game.sea_event_active: break
		var touch := InputEventScreenTouch.new()
		touch.pressed = true
		touch.position = view.sea._project(waypoint, view.sea._map_rect())
		view.sea._gui_input(touch)
		for tick in 1200:
			view.sea._physics_process(STEP)
			if view.game.sea_event_active or not view.sea._sailing_to_point: break
	_check(view.game.sea_event_active and view.game.crew_names.size() == 3, "Third-midnight dialogue failed to start offshore")
	if not view.game.sea_event_active:
		quit(1)
		return
	var paused_ship: Dictionary = view.sea.ship_state()
	for tick in 120: view.sea._physics_process(STEP)
	_check(view.sea.ship_state() == paused_ship, "Ship moved during dialogue")
	for page_index in 21:
		_check(view.game.sea_event_active and view._sea_dialogue.line.text == view.game.sea_event_text(), "Dialogue view page mismatch")
		if page_index == 6 or page_index == 17:
			var words: String = view.game.sea_event_text()
			_click("回标题")
			_close()
			_open()
			_click("继续自动存档")
			_check(view.game.sea_event_text() == words and _same_sea_state(paused_ship), "Interrupted dialogue was not restored")
		_click("继续")
	_check(not view.game.sea_event_active and view.game.crew_names.size() == 4 and view.game.sailors == 20, "Named mate/crew distinction or dialogue completion failed")
	# Inject elapsed sailing distance for the shortage branch after the real round trip.
	view._on_sailing(2000.0)
	_check(view.game.voyage_lost and not is_instance_valid(view.sea), "Long-depleted crew did not end voyage")
	_close()
	_open()
	_click("继续自动存档")
	_check(view.game.voyage_lost, "Defeat did not survive cold resume")
	_click("读取出港前存档")
	_check(view.game.location == "pier" and view.game.balance == 550 and view.game.cargo.get("16") == 10 and view.game.water == 10 and view.game.food == 10, "Wrong voyage recovered")

	await _penniless_voyage()
	_close()
	print("Opening, equipment, continuous Lisbon–Seville round trip, save banks and cold resume: %d errors" % errors)
	quit(1 if errors else 0)
