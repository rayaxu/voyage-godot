extends SceneTree

const Game := preload("res://joao_opening.gd")
const Fame := preload("res://adventure_fame.gd")
const Sea := preload("res://lisbon_sea.gd")
const Motion := preload("res://jp_sea_motion.gd")
const Bridge := preload("res://uw2_core/runtime_bridge.gd")
const Hex := preload("res://uw2_core/combat/hex_battle_engine.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok:bool,label:String) -> bool:
	if not ok:
		failures+=1
		if failures<=5: print("FAIL ",label)
	return ok

func _run() -> void:
	var file := OS.get_cmdline_user_args()[0]
	var samples:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(file))
	var count := 0
	for site:Dictionary in Fame.VILLAGES.data:
		var id := int(site.id)
		var model := Fame.new()
		var active:=PackedByteArray()
		var layout:=""
		for profile in Fame.STARTS.data:
			if not Fame._inactive_villages(profile,active).has(id):
				layout=profile
				break
		if layout.is_empty():
			print("explicit active mask for site ",id)
			layout="joao"
			active.resize(Fame.VILLAGES.data.size())
			active[id-Fame.FIRST_VILLAGE_ID]=1
		if not check(model.restore_state({"layout":layout,"sightings":[id],"findings":[id]},active),"site %d"%id): continue
		for patron in Fame.COLLECTORS:
			var ref:Array=samples.report[(int(Fame.COLLECTORS[patron])*101+int(site.importance))*2][1]
			var quote := model.report_quote(id,patron)
			if not check(quote.finding==site.finding and int(quote.gold)==int(ref[0])-1000 and int(quote.fame)==int(ref[1]),"quote %d/%d"%[id,patron]): continue
			count+=1
		check(model.report(id,-1).is_empty(),"invalid collector")
		var receipt := model.report(id,27)
		var fresh := Fame.new()
		fresh.japan_unlocked=true
		check(not receipt.is_empty() and fresh.restore_state(JSON.parse_string(JSON.stringify(model.export_state())),active) and fresh.pending_reports().is_empty() and fresh.report(id,0).is_empty(),"duplicate %d"%id)
	print("report quotes ",count," duplicate checks ",Fame.VILLAGES.data.size())
	var g:=Game.new()
	g._ship=true
	g._commissioned=true
	g.configure_campaign_flagship("coastal_caravel")
	g._sailors=20
	g._water_tenths=58
	g._food_tenths=58
	var sea := Sea.new()
	sea.voyage_model=g
	root.add_child(sea)
	sea.set_physics_process(false)
	var tested := 0
	for i in 128:
		var row:Array=samples.voyage[i]
		var input:Array=row[0]
		var expected:Array=row[1]
		var before := Vector4i(1000,512,0,0)
		if i>0:
			var previous:Array=samples.voyage[i-1][1]
			before=Vector4i(previous[0],previous[1],previous[2],previous[3])
		# Translate the native origin to a clear part of the Atlantic.
		var shift := Vector2(-940,-70)
		var start := Motion.position(before)+shift
		if int(input[3])!=0 or not sea._terrain.is_water_at(start): continue
		var goal:=Motion.position(Vector4i(expected[0],expected[1],expected[2],expected[3]))+shift
		if not sea._terrain.is_water_at(goal): continue
		sea._ship=start
		sea._anchor_seconds=0.0
		sea.sail_level=2
		g.sailing_weather.direction=int(input[1])>>3
		g.sailing_weather.strength=int(input[1])&7
		g.sailing_weather.current=int(input[2])
		var axis:=Vector2(Motion.DIR[int(input[0])])
		for frame in 8:
			sea._step_helm(axis,1.0/60)
			var wanted:=start if frame<7 else goal
			check(sea.ship_position().distance_to(wanted)<0.001,"frame %d/%d got %s expected %s"%[i,frame,sea.ship_position(),wanted])
			tested+=1
		var saved:=sea.ship_state()
		check(sea.restore_ship(JSON.parse_string(JSON.stringify(saved))) and sea.ship_position().distance_to(goal)<0.001,"motion reload")
	check(tested>=400,"open water coverage")
	print("physics frames ",tested)
	sea.free()
	_negotiated()
	check(_wear_reload()==true,"wear coverage")
	print("integration errors ",failures)
	quit(int(failures!=0))

func _negotiated() -> void:
	var game:=Game.new()
	for action in ["next","next","go_home","accept","yard","take_ship","back","church","recruit","back","pier","sail","confirm_sail"]:
		if not check(game.act(action),action):return
	var bridge:=Bridge.new()
	var state:=bridge.sync_from_legacy(game)
	for fleet in [28,29,30,31,32,60,61,62,63,64,65,66,67,68,69]:
		game.finale.encounter_group=fleet
		var team:=game.massawa.defense_opponent(fleet-28) if fleet<60 else game.finale.amazon_opponent()
		var setup:={"seed":13,"enemy_duels":false}
		setup["relative_cell"]=Vector2i(1,0) if fleet>=60 else Vector2i(-1,0)
		var match_engine:=Hex.start(state,team,setup)
		if not check(match_engine!=null,"scenario setup %d"%fleet):continue
		var battle:=match_engine.snapshot()
		check(battle.get("size")==Vector2i(32,31) and team.slot==fleet,"MD board %d"%fleet)
		if fleet==28:check(battle.enemy_ids[0]=="massawa-0-5","Red Sea flagship")
		if fleet==60:check(battle.enemy_ids[0]=="amazon-60-4","Amazon flagship")
		check(match_engine.end_turn().ok,"scenario round %d"%fleet)
		var occupied:={}
		for id in battle.enemy_ids:
			var cell:Vector2i=match_engine.ship(id).cell
			check(Rect2i(Vector2i.ZERO,Vector2i(32,31)).has_point(cell) and not occupied.has(cell),"scenario ship position")
			occupied[cell]=true
	game.finale.encounter_group=-1
	var enemy:Dictionary={"id":"enemy","crew":25,"crew_max":40,"guns":10,"ammo":30,"gun_kind":"cannon","cell":[17,15],"heading":0}
	var options:Dictionary={"seed":13,"enemy_duels":false,"formation":{state.flagship_id:{"cell":[15,15],"heading":0}}}
	var engine:=Hex.start(state,{"ships":[enemy]},options)
	if not check(engine!=null,"hex setup"):return
	for i in 6:
		if not engine.result().is_empty(): break
		if not check(engine.end_turn().ok,"enemy round"):return
		var now:=engine.ship("enemy")
		if not check(Rect2i(Vector2i.ZERO,Vector2i(32,31)).has_point(now.cell),"hex position"):return
	if engine.result().is_empty(): engine.surrender()
	var report:=engine.apply_result(state)
	check(report.ok and not engine.apply_result(state).ok,"hex single settlement "+str(report.get("code")))
	print("negotiated ",report.get("code"))

func _wear_reload() -> bool:
	var g:=Game.new()
	for action in ["next","next","go_home","accept","yard","take_ship","back","church","recruit","back","pier","sail","confirm_sail"]:
		if not check(g.act(action),action):return false
	var flagship:=g.campaign_flagship_profile()
	flagship.cell=[0,9]
	var seen:=0
	for seed in 512:
		var battle:=Game.NavalBattle.new({"mode":"fleet","duel_seed":seed,"player":flagship,"enemy":{"cell":[1,9],"guns":10,"ammo":1,"crew":5}})
		battle._fire(battle._enemy,battle._player)
		var snapshot:Dictionary=JSON.parse_string(JSON.stringify(battle.save_state()))
		var row:Dictionary=snapshot.formation.ships[0]
		var flags:=int(row.hull_loss>0)+2*int(row.rudder_loss>0)+4*int(row.speed_loss>0)
		if (flags&~seen)==0:continue
		seen|=flags
		var again:=Game.NavalBattle.new()
		if not check(again.restore_state(snapshot),"roundtrip wear"):return false
		if not check(again.act("retreat"),"withdraw after hit"):return false
		var receipt:=again.claim_settlement()
		var game:=Game.new()
		if not check(game.restore(g.to_save()),"load voyage"):return false
		game.apply_campaign_ship_damage(receipt)
		var updated:=game.campaign_flagship_profile()
		check(updated.hull_max==int(flagship.hull_max)-int(row.hull_loss) and updated.tactics.rudder==row.rudder and updated.tactics.speed==row.speed,"wear carried")
		var saved:=Game.new()
		check(saved.restore(JSON.parse_string(JSON.stringify(game.to_save()))) and saved.campaign_flagship_profile().tactics==updated.tactics and saved._flagship_hull_max()==updated.hull_max,"wear reload")
		row.rudder_loss=-1
		check(not again.restore_state(snapshot),"reject invalid wear")
		if seen==7:break
	check(seen==7,"three types of wear")
	print("wear mask ",seen)
	return seen==7
