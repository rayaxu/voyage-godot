extends SceneTree

const Opening = preload("res://joao_opening.gd")
const Battle = preload("res://naval_battle.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(1)
		return
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var game := Opening.new()
	if not game.restore(record.game) or not game.fleet_prizes.is_empty():
		quit(1)
		return
	for index in 2:
		var vessel := {"id":"escort-%d"%index,"type":"nao","hull":1 if index==0 else 40,
			"hull_max":40,"movement":2,"cell":[2,3],"crew":8,"crew_max":32,
			"guns":4,"ammo":5,"gun_kind":"culverin","cargo":{"33":index+1}}
		if not game.receive_prize(vessel):
			quit(1)
			return
		game._set_escort_crew(game.fleet_prizes[index],8)
	var flagship := game.campaign_flagship_profile()
	flagship.cell = [0,0]
	var escorts := game.campaign_escort_profiles()
	escorts[0].cell = [4,5]
	escorts[1].cell = [8,5]
	var enemy := {"cell":[6,5],"hull":50,"crew":40,"guns":20,"ammo":4,"gun_kind":"culverin"}
	var battle := Battle.new({"mode":"fleet","player":flagship,"player_escorts":escorts,"enemy":enemy})
	if not battle.act("ship_2") or not battle.act("fire_0") or not battle.act("retreat"):
		printerr("Could not execute the combat sequence")
		quit(1)
		return
	var resumed := Battle.new()
	if not resumed.restore_state(JSON.parse_string(JSON.stringify(battle.save_state()))):
		printerr("Failed to restore the retreat")
		quit(1)
		return
	var result := resumed.claim_settlement()
	if result.is_empty() or not resumed.claim_settlement().is_empty():
		printerr("Settlement must be claimed once")
		quit(1)
		return
	game.apply_campaign_ship_damage(result)
	var after := Opening.new()
	if not after.restore(JSON.parse_string(JSON.stringify(game.to_save()))) or after.fleet_prizes.size()!=1:
		printerr("Expected one surviving escort after restore")
		quit(1)
		return
	var survivor := after.fleet_prizes[0]
	if survivor.id!="escort-1" or survivor.ammo!=4 or survivor.hull!=40 or survivor.staff!=8 or survivor.cargo!={"33":2}:
		printerr("Surviving escort diverged: ",survivor)
		quit(1)
		return
	print("Retreat restored; surviving escort ",survivor.id,", hull ",survivor.hull,", hands ",survivor.staff,", ammo ",survivor.ammo,", cargo ",survivor.cargo)
	quit()
