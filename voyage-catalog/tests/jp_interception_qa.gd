extends SceneTree
## JP MD, Otto at the Seville berth. One player ship vs. six Spanish ships.
## The first setup and weather draws were read separately from the JP run.
const Battle=preload("res://naval_battle.gd")
const Fleet=preload("res://jp_story_fleet.gd")
var errors:=0
var checks:=0

func check(ok:bool,msg:String)->void:
	checks+=1
	if ok:return
	if errors<8:push_error(msg)
	errors+=1

static func make_battle()->Battle:
	var profile={"mode":"fleet","objective":"flagship","player":{
		"id":"flagship","name":"巴克斯号","type":"盖伦帆船","crew":150,"crew_max":180,"hull":100,"hull_max":100,
		"guns":70,"ammo":50,"gun_kind":"culverin","movement":3,
		"tactics":{"face":5,"momentum":0,"level":10,"skill":72,"leadership":92,"combat":12,"sword":86,"gunner":1,"rudder":60,"speed":65,"stock":100,"troops":25,"base_contact":53}},
		"enemy":{"name":"贝尔纳多·洛约拉的舰队","hull":100,"guns":60,"ammo":70,"crew":150},
		"duel_variant":"generic","duel_seed":1,"berth_interception":true,"setup_seed":3999975986,"wind_seed":4018438695}
	Fleet.prepare(profile,18,[0,0,8],true)
	profile.admiral={"courage":51,"level":11,"combat":11,"skill":67,"leadership":65,"sword":86,"gunner":1}
	return Battle.new(profile)

func clone(b:Battle)->Battle:
	var fresh:=Battle.new()
	check(fresh.restore_state(JSON.parse_string(JSON.stringify(b.save_state()))),"restore combat state")
	check(fresh.save_state()==b.save_state(),"round trip identical")
	return fresh

func _initialize()->void:
	var b:=make_battle()
	var s:=b.snapshot()
	print("MENU ",s.player.cell," vs ",s.enemy.cell," ",b._wind,"/",b._force," ",b._station(b._enemy))
	check(s.player.cell==Vector2i(13,14) and s.enemy.cell==Vector2i(12,12),"initial cells")
	check(b._station(b._enemy).face==1 and b._station(b._enemy).momentum==34,"pursuer has turned before first menu")
	var cells:=[]
	for a in s.actions:
		if a.has("path"):cells.append(a.cell)
	var expected:=[Vector2i(12,14),Vector2i(11,14),Vector2i(10,15),Vector2i(9,15),Vector2i(9,14),Vector2i(12,13)]
	print("REACH ",cells)
	# JP plane A, $2ec sword / $2f4 sight. Slots from the live encounter.
	var marks := {
		Vector2i(12,14):[[1],[0]], Vector2i(11,14):[[1],[3,4,5]],
		Vector2i(10,15):[[],[3,5]], Vector2i(9,15):[[],[3,5]],
		Vector2i(9,14):[[3],[0,1,4]], Vector2i(12,13):[[0,1],[3,5]]
	}
	for a in s.actions:
		if not a.has("path"):continue
		var want:Dictionary={}
		for i in marks[a.cell][0]:want[s.enemy_fleet[i].cell]="board"
		for i in marks[a.cell][1]:want[s.enemy_fleet[i].cell]="fire"
		check(want==a.preview,"JP preview "+str(a.cell)+" "+str(a.preview))
		var trial=clone(b)
		check(trial.act(a.id) and trial.snapshot().follow_up,"complete movement")
		var actual:Dictionary={}
		for cmd in trial.snapshot().actions:
			var kind:=str(cmd.id).get_slice("_",0)
			if kind in ["board","fire"]:
				actual[s.enemy_fleet[int(str(cmd.id).get_slice("_",1))].cell]=kind
		check(want==actual,"actual contacts match preview "+str(a.cell))

	check(cells.size()==expected.size() and expected.all(func(cell):return cells.has(cell)),"JP first six plotted cells")
	check(not b.act("fire_0") and not b.act("move_plot_15"),"cannot fire through bow or choose remote tile")
	b=clone(b)
	check(b.act("move_pivot") and not b.act("head_move_east"),"no half-turn in place")
	check(b.act("cancel_pivot") and b.snapshot().turn==1,"cancel turning")
	var pivot:=clone(b)
	check(pivot.act("move_pivot") and pivot.act("head_move_north"),"turn one face")
	check(pivot._station(pivot._player).face==0 and pivot._station(pivot._player).momentum==0,"heading and pivot momentum")
	check(pivot.snapshot().turn==1 and pivot.snapshot().follow_up,"attack follows a pivot")
	var cross:=clone(b)
	check(cross.act("move_plot_428"),"two-step hook")
	check(cross.snapshot().player.cell==Vector2i(12,13) and cross._station(cross._player).face==0 and cross._station(cross._player).momentum==0,"heading at new position")
	check(not cross.act("move_plot_459") and not cross.act("move_pivot"),"no second move")
	check(cross.snapshot().actions.any(func(a):return a.id=="board_0") and not cross.act("fire_0"),"adjacent target boarding only")
	var saved:=clone(cross)
	check(saved.act("fire_3") and cross.act("fire_3"),"long range salvo")
	check(saved.save_state()==cross.save_state() and cross.snapshot().player.ammo==49,"no extra shot or RNG draw on resume")
	var single:=clone(b)
	check(single.act("move_plot_460") and single._station(single._player).momentum==35,"one step builds momentum")
	check(single.act("board_1") and single.snapshot().turn==2 and single.snapshot().player.ammo==50,"move then board")
	check(not single.snapshot().follow_up,"follow-up expires")
	var invalid:=b.save_state()
	invalid.erase("enemy_leads")
	invalid.follow_up=true
	check(not Battle.new().restore_state(invalid),"no unsolicited follow-up in older saves")
	invalid.erase("follow_up")
	check(Battle.new().restore_state(invalid),"old orders remain valid")
	# Fixed MD draw just before the first escort activation after choosing B, C.
	b._dice.state=4137110803
	check(b.act("hold"),"wait")
	check(b.snapshot().player.crew==141 and b.snapshot().player.hull==91,"four broadsides")
	check(b.snapshot().enemy.cell==Vector2i(15,13) and b._station(b._enemy).momentum==68,"next Spanish flagship activation")
	check(b._dice.state==2015188389,"RNG at second player menu")
	print("INTERCEPTION ",checks," FAILURES: ",errors)
	quit(0 if not errors else 1)
