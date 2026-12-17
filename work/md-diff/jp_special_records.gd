extends SceneTree
const G=preload("res://joao_opening.gd")
func _initialize()->void:
	var data:Array=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var g:=G.new()
	var total:=0
	var bad:=0
	for row in data:
		var slot:=int(row[0])
		g.finale.encounter_group=slot if slot>=60 else -1
		var fleet:=g.finale.amazon_opponent() if slot>=60 else g.massawa.defense_opponent(slot-25)
		# Treasury changes with time and deployments. Compare both the live
		# purse and the static fallback, reporting any difference explicitly.
		var purse:={"treasury":int(row[3])}
		var live:=g.finale.amazon_opponent(purse) if slot>=60 else g.massawa.defense_opponent(slot-25,purse)
		if live.gold!=fleet.gold:print("Static award differs ",slot," default ",fleet.gold," live ",live.gold)
		if fleet.ships.size()!=row[2].size() or fleet.flagship_id!=fleet.ships[int(row[1])].id or live.gold!=(int(row[3])+1)*100 or fleet.loot_item!=int(row[4]):
			print("PROFILE ",slot," ",fleet.flagship_id," ",row[1]," ",fleet.gold," ",fleet.loot_item)
			bad+=1
		for i in mini(fleet.ships.size(),row[2].size()):
			var ship:Dictionary=fleet.ships[i]
			var got:=[ship.crew,ship.hull,ship.hull_max,ship.guns]
			var want:=Array(row[2][i]).map(func(n):return int(n))
			if got.map(func(n):return int(n))!=want:
				print("MISMATCH ",slot," ",i," ",got," vs ",want)
				bad+=1
			total+=1
	print("Special fleet groups ",data.size()," ships ",total," errors ",bad)
	quit(int(bad>0 or data.size()!=15 or total!=100))
