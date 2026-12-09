extends SceneTree

const Opening = preload("res://joao_opening.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(1)
		return
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var game := Opening.new()
	if not game.restore(record.game) or not game.fleet_prizes.is_empty():
		printerr("Expected a valid flagship-only save")
		quit(1)
		return
	var base_goods := game.merchant_stock(33)
	var base_water := game.fleet_supply("water")
	var base_ammo := game.fleet_supply("ammo")
	var vessel := {"id":"md-1-0", "hull":32, "hull_max":40, "movement":2, "cell":[2,3],
		"crew":12, "crew_max":32, "guns":4, "gun_kind":"culverin", "ammo":8}
	for i in 3:
		vessel.cargo = {"33":i + 1}
		vessel.water_tenths = 20 * (i + 1)
		if not game.receive_prize(vessel):
			quit(1)
			return
		if i != 1: game._set_escort_crew(game.fleet_prizes[i], 5)
	var escorts := game.campaign_escort_profiles()
	if escorts.size() != 2:
		quit(1)
		return
	var untouched := game.fleet_prizes[1].duplicate(true)
	var survivor := game.fleet_prizes[2].id as String
	escorts[0].hull = 0
	escorts[1].hull = 18
	escorts[1].crew = 3
	escorts[1].ammo = 2
	game.apply_campaign_ship_damage({"result":"win", "player_fleet":[game.campaign_flagship_profile(), escorts[1], escorts[0]]})
	var loaded := Opening.new()
	if not loaded.restore(JSON.parse_string(JSON.stringify(game.to_save()))):
		printerr("Could not restore battle damage")
		quit(1)
		return
	for state in [game, loaded]:
		if state.fleet_prizes.size() != 2 or state.fleet_prizes[0].id != untouched.id or state.fleet_prizes[1].id != survivor:
			printerr("Damage applied to wrong vessel")
			quit(1)
			return
		var active: Dictionary = state.fleet_prizes[1]
		if active.hull != 18 or active.crew != 3 or active.staff != 3 or state.ship_supply(1,"ammo") != 80 or state.ship_supply(1,"water") != 40 or state.fleet_prizes[0].staff != 0:
			printerr("Crew, provisions or damage changed after settlement")
			quit(1)
			return
		if state.merchant_stock(33) != base_goods + 5 or state.fleet_supply("water") != base_water + 60 or state.fleet_supply("ammo") != base_ammo + 20:
			printerr("Wrong inventory totals: ", state.merchant_stock(33), " / ", state.fleet_supply("water"), " / ", state.fleet_supply("ammo"))
			quit(1)
			return
	print("Settlement and reload agree: one escort sunk, one unstaffed, one damaged; 5 cargo retained, 6 barrels of staffed escort water, 2 active escort rounds.")
	var flagship := loaded.campaign_flagship_profile()
	flagship.cell = [0, 9]
	var wing := loaded.campaign_escort_profiles()
	wing[0].cell = [2, 8]
	var battle := Opening.NavalBattle.new({"mode":"fleet", "player":flagship, "player_escorts":wing,
		"enemy":{"cell":[4, 8], "hull":100, "crew":12}, "duel_seed":17})
	if not battle.act("ship_1") or not battle.act("fire_0"):
		printerr("Unable to fire the escort battery")
		quit(1)
		return
	var resumed := Opening.NavalBattle.new()
	if not resumed.restore_state(JSON.parse_string(JSON.stringify(battle.save_state()))) or not resumed.act("retreat"):
		printerr("Could not resume engagement and retreat")
		quit(1)
		return
	var outcome := resumed.claim_settlement()
	if outcome.get("result") != "retreat" or not resumed.claim_settlement().is_empty():
		printerr("Retreat did not settle exactly once")
		quit(1)
		return
	loaded.apply_campaign_ship_damage(outcome)
	var after := Opening.new()
	if not after.restore(JSON.parse_string(JSON.stringify(loaded.to_save()))) or after.fleet_prizes.size() != 2 or after.fleet_prizes[1].ammo != 1 or after.ship_supply(1,"ammo") != 80 or after.merchant_stock(33) != base_goods + 5:
		printerr("Retreat lost cargo or charged ammunition to the wrong escort")
		quit(1)
		return
	print("Escort fires once; mid-battle reload, edge retreat, settlement and campaign reload retain one active escort round.")
	var target := {"id":"md-2-0", "cell":[1, 9], "crew":1, "crew_max":20, "cargo":{"33":4},
		"water_tenths":57, "food_tenths":24, "materials_tenths":30}
	var boarding := Opening.NavalBattle.new({"mode":"fleet", "player":flagship, "enemy":target})
	resumed = Opening.NavalBattle.new()
	if not resumed.restore_state(JSON.parse_string(JSON.stringify(boarding.save_state()))) or not resumed.act("board_0"):
		printerr("Unable to board after battle reload")
		quit(1)
		return
	var prizes: Array = resumed.claim_settlement().get("captured_ships", [])
	if prizes.size() != 1 or not after.receive_prize(prizes[0]):
		printerr("Boarding failed to yield one vessel")
		quit(1)
		return
	var owned := Opening.new()
	if not owned.restore(JSON.parse_string(JSON.stringify(after.to_save()))):
		quit(1)
		return
	var index := owned.fleet_prizes.size()
	if owned.ship_supply(index,"water") != 57 or owned.ship_supply(index,"food") != 24 or owned.ship_supply(index,"materials") != 30 or owned.ship_manifest(index) != {"33":4}:
		printerr("Captured vessel lost its original stores")
		quit(1)
		return
	print("Boarded prize retains 5.7 water, 2.4 food, 3 materials and 4 cargo after tactical and campaign reloads.")
	for mutation: Dictionary in [{"water_tenths":-1}, {"food_tenths":65536}, {"materials_tenths":31}]:
		var invalid: Dictionary = prizes[0].merged(mutation, true)
		if owned.receive_prize(invalid) or owned.fleet_prizes.size() != index:
			printerr("Invalid prize stores changed the fleet")
			quit(1)
			return
	var legacy: Dictionary = prizes[0].duplicate()
	for field in Opening.NavalBattle.SHIP_STORES: legacy.erase(field)
	if not owned.receive_prize(legacy):
		printerr("A legacy prize without supply fields must remain valid")
		quit(1)
		return
	print("Three malformed inventories rejected; legacy prize accepted.")
	quit()
