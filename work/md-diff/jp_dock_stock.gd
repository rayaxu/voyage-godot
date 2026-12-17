extends SceneTree
const World:=preload("res://uw2_core/world_state.gd")
const AI:=preload("res://uw2_core/fleet_ai.gd")
const Battle:=preload("res://naval_battle.gd")
func _initialize() -> void:
	var cases:Array=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var world:=World.new()
	var errors:=0
	for row:Array in cases:
		var fleet:={"dock_items":row[0][2]}
		world.rng.ai=int(row[0][1])
		AI.stock_departure(world,fleet,int(row[0][0]))
		if fleet.treasury!=int(row[1][0]) or world.rng.ai!=int(row[1][1]) or fleet.loot_item!=int(row[1][2][0]):errors+=1
		for i in 4:
			if int(fleet.dock_items[i])!=int(row[1][2][i]):errors+=1
	for item in [50,69,255]:
		var battle:=Battle.new({"mode":"fleet","loot_item":item,"gold":100})
		var loaded:=Battle.new()
		if not loaded.restore_state(JSON.parse_string(JSON.stringify(battle.save_state()))) or loaded._loot_item!=item:
			errors+=1
	print("JP resupply cases=",cases.size()," errors=",errors)
	quit(int(cases.size()!=720 or errors>0))
