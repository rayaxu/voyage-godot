extends "ernst_run_playthrough.gd"

const FleetBattle := preload("res://naval_battle.gd")


func _run() -> void:
	save_directory = OS.get_environment("VOYAGE_TEST_SLOT_DIR")
	if save_directory.is_empty():
		quit(1)
		return
	var path: String = get_script().resource_path.get_base_dir().path_join("ernst_run_helm.json")
	passages = JSON.parse_string(FileAccess.get_file_as_string(path))
	passages["to-lisbon"] = passages["atlas-pier"].slice(0, 2)
	_open()
	play_naval_voyage()
	print("Normal fleet interface: ", errors, " check failures")
	_close()
	quit(1 if errors else 0)


func play_naval_voyage() -> void:
	start_ernst_expedition()
	if errors or not follow_ernst_passage("to-lisbon"):
		return
	if not view.game.at_supply_pier():
		_click("去出港所")
	provision()
	depart()
	var coast := Vector2(118, 358)
	var contact: Dictionary = view.game.fleet_contacts.nearest(coast, view.game._sea_days, 20.0)
	_check(not contact.is_empty() and contact.id == "md-05", "Identify the observed local fleet outside Lisbon")
	if errors:
		return
	var path: String = get_script().resource_path.get_base_dir().path_join("fleet_contact_helm.json")
	var approaches: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var key := "%d,%d" % [contact.position.x, contact.position.y]
	if not sail_trade_waters(approaches[key]):
		return
	var baseline_gold: int = view.game.balance
	_check(view.game.piracy_fame == 0, "Start with no piracy fame")
	_click("与葡萄牙舰队接战")
	_check(view.game.fleet_battle != null and view.game.fleet_contacts.active_id() == "md-05",
		"The enabled world-chart button opens the real battle scene")
	if errors:
		return
	save_and_reload()
	var opening: Dictionary = view.game.fleet_battle.save_state()
	_check(opening.enemy.type == "flanders_galley" and opening.enemy.hull == 80 and opening.enemy.crew == 180
		and opening.enemy.guns == 30 and opening.enemy_escorts[5].type == "light_galley"
		and opening.enemy_escorts[5].hull == 40 and opening.enemy_escorts[5].crew == 30
		and opening.enemy_escorts[5].guns == 10, "Lisbon encounter retains the two native profiles after loading")
	press_battle_button("move_west")
	press_battle_button("head_move_north")
	press_battle_button("accept_challenge")
	_check(not view.game.fleet_battle.snapshot().duel.is_empty(), "The enemy captain challenges during maneuver")
	if errors:
		return
	print("Real commander challenge seed ", view.game.fleet_battle.save_state().duel_seed)
	save_and_reload()
	play_commander_hand()
	var result: String = view.game.fleet_battle.snapshot().result
	_check(result == "win", "The normal battle concludes with a victory")
	if errors:
		return
	save_and_reload()
	_click("确认海战结算")
	_check(view.game.fleet_battle == null and view.game.piracy_fame == 425
		and view.game.balance == baseline_gold + 4100 and view.game.fleet_prizes.size() == 7,
		"Claim world prizes and piracy fame exactly once through the visible settlement button")
	var released: Dictionary = view.game.recruit_roster.contact_details(10)
	_check(not released.is_empty(), "The named Portuguese commander joins the recruitment pool after defeat")
	save_and_reload()
	_check(view.game.recruit_roster.contact_details(10) == released, "Cold load preserves the released commander")
	for index in view.game.fleet_prizes.size():
		var prize: Dictionary = view.game.fleet_prizes[index]
		var original: Dictionary = opening.enemy if index == 0 else opening.enemy_escorts[index - 1]
		_check(prize.type == original.type and prize.hull_max == original.hull_max and prize.crew_max == original.crew_max
			and prize.guns == original.guns, "Captured vessel retains its original specifications " + str(prize.id))
	_check(view.game.fleet_battle == null and view.game.is_at_sea() and view.game.piracy_fame == 425
		and view.game.balance == baseline_gold + 4100 and view.game.fleet_prizes.size() == 7
		and view.game.fleet_contacts.nearest(view.sea._ship, view.game._sea_days).is_empty(),
		"Cold load after settlement keeps the captured ships and removed encounter")
	print("Real interception: ", view.game.piracy_fame, " piracy fame; ",
		view.game.balance - baseline_gold, " gold; ", view.game.fleet_prizes.size(), " ships")
	if not errors:
		equip_and_fire(approaches)


func play_commander_hand(current_battle := Callable()) -> void:
	for exchange in 42:
		var model: FleetBattle = current_battle.call() if current_battle.is_valid() else view.game.fleet_battle
		var state := model.snapshot()
		if state.duel.is_empty():
			break
		var best := 0
		var strongest := -1
		for index in state.duel.cards.size():
			var copy := FleetBattle.new()
			if not copy.restore_state(model.save_state()):
				_check(false, "Reopen the current card exchange")
				return
			copy.act("card_%d" % index)
			var after := copy.snapshot()
			var score: int = 200 if after.result == "win" else 0 if after.result == "loss" else int(after.duel.get("joao_score", 100))
			if score > strongest:
				best = index
				strongest = score
		press_battle_button("Card%d" % (best + 1))
		print("Card ", exchange + 1, " ", state.duel.cards[best], " score ", strongest)
		if errors:
			return


func equip_and_fire(approaches: Dictionary) -> void:
	if not sail_trade_waters([[116, 358], [118, 358]]):
		return
	_click("停靠里斯本")
	_click("去造船厂")
	if not view.game.facility_open(2):
		_click("等到开门")
	var price_check: int = view.game.balance
	_click("订购巴尔沙帆船 · 960 金币 · 25 天")
	_check(view.game.balance == price_check - 960 and view.game.fleet_prizes.size() == 7
		and view.game.to_save().fleet_yard_contracts.has("0"), "The shipyard charges the native teak quote and records an order")
	save_and_reload()
	_check(view.game.fleet_prizes.size() == 7, "Cold loading cannot skip construction")
	_click("等待造船 · 25 天")
	_click("领取订造船")
	_check(view.game.fleet_prizes.size() == 8 and view.game.fleet_prizes[7].type == "barcha"
		and view.game.fleet_prizes[7].crew_max == 20, "The completed hull joins the fleet with its actual class and berths")
	var before_guns: int = view.game.balance
	_click("维修与改装")
	var fitting = view.find_child("FleetFitWindow", true, false)
	if not is_instance_valid(fitting):
		_check(false, "The normal yard opens the refit counter")
		return
	fitting._service.select(1)
	fitting._service.item_selected.emit(1)
	fitting._first.value = 10
	fitting._commit.pressed.emit()
	_check(view.game.balance == before_guns - 800, "The actual counter outfits ten demi-cannons at the native 80 per gun")
	_click("回到里斯本街头")
	_click("去出港所")
	var counter = view.find_child("SupplyCounter", true, false)
	if counter == null:
		_check(false, "The normal pier opens the provision counter")
		return
	counter.operation.select(1)
	counter.operation.item_selected.emit(1)
	counter.quantity.value = 12
	counter.water_button.pressed.emit()
	counter = view.find_child("SupplyCounter", true, false)
	counter.food_button.pressed.emit()
	counter = view.find_child("SupplyCounter", true, false)
	counter.operation.select(0)
	counter.operation.item_selected.emit(0)
	var hold: int = view.game.ship_hold_space(0)
	var before_supply: int = view.game.balance
	var ammo_price: int = view.game.supply_price("ammo")
	var timber_price: int = view.game.supply_price("materials")
	counter.quantity.value = 12
	counter.ammo_button.pressed.emit()
	counter = view.find_child("SupplyCounter", true, false)
	counter.quantity.value = 3
	counter.materials_button.pressed.emit()
	counter = view.find_child("SupplyCounter", true, false)
	counter.operation.select(1)
	counter.operation.item_selected.emit(1)
	counter.quantity.value = 2
	counter.ammo_button.pressed.emit()
	_check(view.game.to_save().fleet_guns == 10 and view.game.to_save().fleet_ammo == 10
		and view.game.ship_supply(0, "materials") == 30 and view.game.ship_hold_space(0) == hold - 13
		and view.game.balance == before_supply - 12 * ammo_price - 3 * timber_price,
		"The pier stocks over gun count, then discards two rounds without refund and counts both resources")
	counter = view.find_child("SupplyCounter", true, false)
	counter.vessel.select(8)
	counter.vessel.item_selected.emit(8)
	counter.operation.select(0)
	counter.operation.item_selected.emit(0)
	counter.quantity.value = 1
	counter.materials_button.pressed.emit()
	_check(view.game.ship_supply(8, "materials") == 10 and view.game.ship_supply(0, "materials") == 30,
		"Selecting the purchased escort stocks its own hold")
	if errors:
		return
	_click("调派 10 名水手至葡萄牙舰队旗舰")
	_check(view.game.sailors == 10 and view.game.fleet_prizes[0].staff == 10,
		"The departure counter transfers existing crew to a captured hull")
	_click("召回葡萄牙舰队旗舰的水手")
	_click("调派 10 名水手至巴尔沙帆船")
	_check(view.game.sailors == 10 and view.game.fleet_prizes[7].staff == 10,
		"A purchased hull can also be crewed without creating extra sailors")
	save_and_reload()
	_check(view.game.ship_supply(0, "ammo") == 100 and view.game.ship_supply(0, "materials") == 30
		and view.game.ship_supply(8, "materials") == 10, "All paid stores survive a cold load before sailing")
	if errors:
		return
	depart()
	if not sail_trade_waters(approaches["146,295"]):
		return
	_click("与葡萄牙舰队接战")
	if errors:
		return
	var initial: Dictionary = view.game.fleet_battle.snapshot()
	_check(initial.player_fleet.size() == 2 and initial.player_fleet[1].crew == 10
		and initial.player_fleet[1].type == "barcha"
		and initial.player.ammo == 10 and initial.player.guns == 10,
		"Purchases and the crewed prize are active in the next real battle")
	if errors:
		return
	var firing_plan := find_firing_maneuver(view.game.fleet_battle)
	_check(firing_plan.size() == 3, "An actual tactical maneuver opens a cannon shot")
	if errors:
		return
	press_battle_button(firing_plan[0])
	press_battle_button(firing_plan[1])
	var target := int(firing_plan[2].get_slice("_", 1))
	var before: Dictionary = view.game.fleet_battle.snapshot()
	press_battle_button(firing_plan[2])
	var after: Dictionary = view.game.fleet_battle.snapshot()
	_check(after.player.ammo == 9 and after.enemy_fleet[target].hull < before.enemy_fleet[target].hull,
		"The installed cannon consumes a round and damages a selected enemy")
	save_and_reload()
	_check(view.game.fleet_battle.snapshot() == after, "The battle preserves multiple real ships and gunnery damage after cold load")
	print("Paid gunnery test: ", before.enemy_fleet[target].hull, " to ", after.enemy_fleet[target].hull,
		" enemy hull; ", after.player.ammo, " rounds; ", after.player_fleet.size(), " friendly ships")
	var escort_id: String = after.player_fleet[1].id
	for step in range(4):
		if view.game.fleet_battle.actions().any(func(action): return action.id == "retreat"):
			break
		press_battle_button("move_east")
		press_battle_button("head_move_east")
		if errors:
			return
	press_battle_button("retreat")
	var before_settlement: Dictionary = view.game.fleet_battle.snapshot()
	var escort_survived: bool = before_settlement.player_fleet[1].hull > 0
	_click("确认海战结算")
	save_and_reload()
	var escort: Dictionary = {}
	for ship: Dictionary in view.game.fleet_prizes:
		if ship.id == escort_id: escort = ship
	_check(view.game.is_at_sea() and view.game.fleet_battle == null and view.game.ship_supply(0, "ammo") == 90
		and view.game.ship_supply(0, "materials") == 30, "Settling brings nine rounds and flagship materials back to the world chart")
	_check((escort.get("materials_tenths", 0) == 10) if escort_survived else escort.is_empty(),
		"Settlement preserves the purchased escort's own cargo if afloat, and removes the escort if sunk")


func find_firing_maneuver(battle: FleetBattle) -> Array[String]:
	for heading: String in FleetBattle.DIRECTIONS:
		for move: Dictionary in battle.actions():
			if not move.id.begins_with("move_"):
				continue
			var clone := FleetBattle.new()
			clone.restore_state(battle.save_state())
			clone.act(move.id)
			clone.act("head_" + heading)
			for shot: Dictionary in clone.actions():
				if shot.id.begins_with("fire_"):
					return [move.id, "head_" + heading, shot.id]
	return []


func press_battle_button(id: String) -> void:
	var matchers: Array[Node] = view.find_children(id, "Button", true, false)
	_check(matchers.size() == 1 and not matchers[0].disabled, "An enabled tactical button exists for " + id)
	if not errors:
		matchers[0].pressed.emit()
