extends SceneTree
const G:=preload("res://joao_opening.gd")
var failures:=0
func check(ok:bool,label:String) -> void:
	if not ok:
		print("FAIL ",label)
		failures+=1

func _initialize() -> void:
	var input := OS.get_cmdline_user_args()[0]
	for path in [input,input.get_basename()+".cash.json",input.get_basename()+".armada.json"]:
		if not FileAccess.file_exists(path):
			push_error("Missing mission fixture: "+path)
			quit(2)
			return
	var rows:Array=JSON.parse_string(FileAccess.get_file_as_string(input))
	var count:=0
	var deltas:=0
	var evidence_path:=OS.get_cmdline_user_args()[0].get_basename()+".cash.json"
	var evidence:Array=JSON.parse_string(FileAccess.get_file_as_string(evidence_path))
	check(evidence.size()==6,"expected six controlled JP awards")
	for row:Array in rows:
		var g:=G.new()
		var slot:=int(row[1])
		if row[0]:g.start_otto()
		else:g.start_catalina()
		var s:Variant=g.otto if row[0] else g.campaign
		s.stage={15:s.ARMADA_ONE,16:s.ARMADA_TWO,18:s.FIRST_BATTLE,60:s.LAST_BATTLE}[slot] if row[0] else {15:s.CHASE_ONE,16:s.CHASE_TWO,25:s.OTTOMANS,60:s.PEROT_FIGHT,65:s.MARTINEZ}[slot]
		s.scene=""
		s.target=Vector2(120,358)
		var label:="%s %d "%[g.captain_id,slot]
		# Two cells put the second flagship outside the first side's
		# [-4,3] escort scatter. Blocked anchors are covered by jp_formation.
		check(s.engage(g,Vector2(118,358),6),label+"contact")
		if not s.battle:
			s.scene=""
			s._start_battle(g)
		var b:Variant=s.battle
		var fleet:Array=b._fleet(false)
		check(fleet.size()==row[2].size(),label+"count")
		for i in mini(fleet.size(),row[2].size()):
			var ship:Dictionary=fleet[i]
			var expected:Array=row[2][i]
			check([ship.crew,ship.hull,ship.hull_max,ship.guns]==expected.slice(0,4).map(func(x):return int(x)),label+"ship "+str(i))
			if expected.size()>4:
				check(G.SAILING_GUN_IDS.get(ship.gun_kind,-1)==int(expected[4]),label+"equipment "+str(i))
			count+=1
		var board:=b.snapshot() as Dictionary
		var enemy_first:bool=row[0] or slot==16
		check(board.enemy.cell==(Vector2i(20,12) if enemy_first else Vector2i(12,12)),label+"enemy")
		check(board.player.cell==(Vector2i(12,12) if enemy_first else Vector2i(4,12)),label+"player")
		var copy:=G.NavalBattle.new()
		check(copy.restore_state(JSON.parse_string(JSON.stringify(b.save_state()))),label+"load")
		check(copy._gold==int(row[3]),label+"reward")
		if row[5]:
			deltas+=1
		else:
			var awards:=evidence.filter(func(item):return item.otto==row[0] and int(item.slot)==slot)
			check(awards.size()==1,label+"native evidence")
			if awards.size()==1:
				var actual:=int(awards[0].after)-int(awards[0].before)
				check(actual==int(row[3]) and actual==copy._gold,label+"native surrender cash")
				deltas+=1
		var start:=g.balance
		# Controlled surrender checks the caller and the one-time payout.
		b._result="win"
		b._resolution="surrender"
		check(s.finish_battle(g) and g.balance==start+int(row[3]),label+"payout")
		check(not s.finish_battle(g) and g.balance==start+int(row[3]),label+"single settlement")
	var path:=OS.get_cmdline_user_args()[0].get_basename()+".armada.json"
	var probes:Array=JSON.parse_string(FileAccess.get_file_as_string(path))
	var unique := {}
	for probe in probes:
		unique[str([probe[0],probe[1],probe[2]])] = true
	var exhaustive := "--all" in OS.get_cmdline_user_args()
	check(probes.size()==(64 if exhaustive else 14) and unique.size()==probes.size(),"missing or repeated JP contacts")
	print("JP contact cases ", unique.size())
	for probe in probes:
		var excluded:Array=probe[1].map(func(n):return int(n))
		check(G.Otto.StoryFleet.armada_contact(excluded)==int(probe[4][0]) and probe[4][1]==30,"Armada contact "+str(probe))
	# Direct departure from Seville. This is a separate recording
	# from the non-overlapping, two-cell geometry above.
	var game:=G.new()
	game.start_otto()
	var pursuit:=game.otto
	pursuit.stage=pursuit.FIRST_BATTLE
	pursuit.target=pursuit.Harbors.berth(1)
	pursuit.pursuit_wind_seed=4018438695
	check(pursuit.engage(game,pursuit.target+Vector2.LEFT,6),"berth interception")
	pursuit.scene=""
	pursuit._start_battle(game)
	var deployment:Dictionary=pursuit.battle.save_state()
	var positions:Array=[]
	for unit in [deployment.enemy]+deployment.enemy_escorts+[deployment.player]:positions.append(unit.cell)
	check(positions==[[12,12],[11,13],[15,8],[9,13],[11,10],[8,13],[13,14]],"JP 85188 occupied center")
	check(deployment.formation.force==6 and deployment.formation.wind==0 and deployment.formation.rng==2085018289,"JP 85188 draw order")
	print("Mission cases ",rows.size()," ships ",count," JP cash deltas ",deltas," failures ",failures)
	quit(int(failures>0 or rows.size()!=9 or count!=66 or deltas!=9))
