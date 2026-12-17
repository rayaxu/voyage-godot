extends SceneTree
const Hex:=preload("res://uw2_core/combat/hex_battle_engine.gd")
const Battle:=preload("res://naval_battle.gd")

func _initialize() -> void:
	var cases:Array=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var failures:=0
	for trace:Dictionary in cases: failures+=_run(trace)+_alternate(trace)
	print("completed ",cases.size()," enemy turns, errors ",failures)
	quit(int(cases.size()!=24 or failures!=0))

func _run(trace:Dictionary) -> int:
	var units:Array=trace.start
	var battle:=Battle.new({"mode":"fleet","duel_seed":int(trace.seed),"player":units[0],"enemy":units[1],"enemy_escorts":units.slice(2)})
	battle._wind=int(trace.wind)
	battle._force=int(trace.force)
	battle._dice.state=int(trace.seed)
	var ships:=battle._fleet(true)+battle._fleet(false)
	var errors:=0
	if ships.size()!=8:
		return 1
	for i in 8:
		var profile:=battle._unit(ships[i])
		if profile.contact!=units[i].contact or str(profile.ratings)!=str(units[i].ratings.map(func(x):return int(x))):
			print("setup diff ",i," ",profile.contact," ",units[i].contact," ",profile.ratings," ",units[i].ratings)
			errors+=1
	battle._enemy_fleet_turn()
	for i in 8:
		var now:=battle._unit(ships[i])
		var expected:Dictionary=trace.end[i]
		if now.cell!=Vector2i(expected.cell[0],expected.cell[1]) or now.face!=expected.tactics.face or now.momentum!=expected.tactics.momentum:
			print("pose diff ",i," ",[now.cell,now.face,now.momentum]," expected ",[expected.cell,expected.tactics.face,expected.tactics.momentum])
			errors+=1
		for k in ["speed","rudder"]:
			if now[k]!=expected.tactics[k]:
				print("wear diff ",i," ",k," ",now[k]," expected ",expected.tactics[k])
				errors+=1
		for k in ["hull","hull_max","crew","ammo"]:
			if now[k]!=expected[k]:
				print("result diff ",i," ",k," ",now[k]," expected ",expected[k])
				errors+=1
	print("enemy ships ",ships.size()-1," turn ",trace.timing," errors ",errors)
	if battle._dice.state!=int(trace.end_seed):
		print("rng divergence ",battle._dice.state," ",int(trace.end_seed))
		errors+=1
	return errors

func _alternate(trace:Dictionary) -> int:
	var engine:=Hex.new()
	engine._wind=int(trace.wind)
	engine._wind_force=int(trace.force)
	engine._rng=int(trace.seed)
	engine._enemy_duels=false
	for i in trace.start.size():
		var src:Dictionary=trace.start[i]
		var a:Dictionary=src.tactics
		var ship:Dictionary=src.duplicate(true)
		ship.merge({"side":Hex.PLAYER if i==0 else Hex.ENEMY,"status":"afloat","order":"manual",
			"captain":{"navigation":int(a.level),"combat_level":int(a.combat),"swordsmanship":int(a.sword)},
			"stats":{"统率力":int(a.leadership),"航海术":int(a.skill)},"skills":int(a.gunner)*4,
			"watch":[50,50-int(a.troops),int(a.troops)],"morale":100,"command":int(a.mode),
			"base_rudder":int(a.rudder),"base_propulsion":int(a.speed),"rudder_wear":0,"propulsion_wear":0,
			"hull_floor":floori(a.stock/4.0),"material":"oak","minimum_crew":1,"heading":int(a.face),
			"cell":Vector2i(src.cell[0],src.cell[1]),"momentum":int(a.momentum),
			"supplies":{"ammo":int(src.ammo)*Hex.AMMO_PER_SALVO}},true)
		for k in ["crew","crew_max","guns","hull","hull_max"]: ship[k]=int(ship[k])
		engine._vessels[src.id]=ship
		if i==0: engine._player_ids.append(src.id)
		else: engine._enemy_ids.append(src.id)
	engine._refresh_movement()
	if not engine.end_turn().ok:return 1
	var errors:=0
	for e:Dictionary in trace.end:
		var ship:Dictionary=engine._vessels[e.id]
		var now:=engine._jp_unit(ship)
		var observed:=[now.cell,now.face,now.momentum,now.speed,now.rudder,now.hull,now.hull_max,now.crew,int(ship.supplies.ammo/Hex.AMMO_PER_SALVO)]
		var expected:=[Vector2i(e.cell[0],e.cell[1]),e.tactics.face,e.tactics.momentum,e.tactics.speed,e.tactics.rudder,e.hull,e.hull_max,e.crew,e.ammo]
		for k in expected.size():
			if observed[k]!=expected[k]:
				print("hex ",e.id," ",observed," vs ",expected)
				errors+=1
				break
	if engine._rng!=int(trace.end_seed):
		print("hex rng ",engine._rng," vs ",trace.end_seed)
		errors+=1
	return errors
