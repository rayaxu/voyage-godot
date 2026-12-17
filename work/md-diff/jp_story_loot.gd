extends SceneTree
const Game:=preload("res://joao_opening.gd")
const Bridge:=preload("res://uw2_core/runtime_bridge.gd")
const Hex:=preload("res://uw2_core/combat/hex_battle_engine.gd")
var failed:=0

func check(ok:bool,label:String) -> void:
	if ok: return
	if failed<6: print(label)
	failed+=1

func _initialize() -> void:
	var cases:Array=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var game:=Game.new()
	for action in ["next","next","go_home","accept","yard","take_ship","back","church","recruit","back","pier","sail","confirm_sail"]:
		check(game.act(action),action)
	var bridge:=Bridge.new()
	for row:Array in cases:
		var state:=bridge.sync_from_legacy(game)
		state.cash=1000
		state.inventory.clear()
		state.flags.legacy_inventory=[]
		var slot:=int(row[0])
		var used:=int(row[1])
		for i in used:state.inventory.append(3)
		var tag:="%d slots=%d flag=%d "%[slot,used,row[2]]
		game.finale.encounter_group=slot if slot>=60 else -1
		var group:=game.finale.amazon_opponent() if slot>=60 else game.massawa.defense_opponent(slot-25)
		check(group.ships.size()==row[5].size(),tag+"ship count")
		for i in mini(group.ships.size(),row[5].size()):
			check(group.ships[i].hull_max==int(row[5][i]),tag+"hull")
		var battle:=Hex.start(state,group,{"relative_cell":Vector2i(-1,0),"seed":13,"player_course":2})
		if battle==null:
			check(false,tag+"start")
			continue
		var snap:=battle.snapshot()
		check(battle.ship(snap.player_ids[0]).cell==Vector2i(8,12),tag+"player anchor")
		check(battle.ship(snap.enemy_ids[0]).cell==Vector2i(12,12),tag+"enemy anchor")
		# Controlled settlement boundary. This does not test playing the encounter.
		if int(row[2])==128:
			battle._vessels[snap.enemy_ids[0]].hull=0
			battle._vessels[snap.enemy_ids[0]].status="sunk"
		else:
			battle._vessels[snap.enemy_ids[0]].morale=0
		battle._check_finished()
		var receipt:=battle.apply_result(state)
		check(receipt.ok and receipt.get("outcome")=="win",tag+str(receipt.get("code")))
		check(state.cash==1000+int(row[6]),tag+"coin balance "+str(state.cash))
		var expected:=int(row[7])
		check(state.inventory.size()==used+int(expected!=255) and (expected==255 or state.inventory.back()==expected),tag+"inventory")
		check(not battle.apply_result(state).ok,tag+"paid twice")
	game.inventory.append("白鼬皮长袍")
	game.inventory.append("白鼬皮长袍")
	var loaded:=Game.new()
	check(loaded.restore(JSON.parse_string(JSON.stringify(game.to_save()))) and loaded.inventory.count("白鼬皮长袍")==2,"duplicate clothing reload")
	for slot in [25,60]:
		game.finale.encounter_group=60
		var live:={"treasury":395,"loot_item":58}
		var group:=game.massawa.defense_opponent(0,live) if slot==25 else game.finale.amazon_opponent(live)
		check(group.gold==39600 and group.loot_item==58,"live overrides")
	print("JP special settlement samples=",cases.size()," errors=",failed)
	quit(int(failed!=0 or cases.size()!=60))
