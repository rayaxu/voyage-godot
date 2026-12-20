extends SceneTree

const Game=preload("res://joao_opening.gd")
const Conflict=preload("res://east_conflict.gd")
const Tactics=preload("res://jp_battle_ai.gd")

func _initialize() -> void:
	call_deferred("_run")

func _game(id:String) -> Game:
	var game:=Game.new()
	game.captain_id=id
	game._ship=true
	game._sailors=28
	return game

func _run() -> void:
	for kind in Conflict.SCENES.keys()+Conflict.Pursuit.PLANS.keys():
		var game := _game("urano" if kind.begins_with("urano") or Conflict.Pursuit.PLANS.has(kind) else "ming")
		if kind=="ming_xudong":
			game.east.step=11
			game.east.choices="0".repeat(11)
			game.east.armada=true
		var before := game.to_save()
		var control := Conflict.new()
		control.size=Vector2(1280,720)
		control.setup(game,kind)
		root.add_child(control)
		assert(control.find_child("EastConflictBriefing",true,false)!=null)
		var awards := [0]
		control.finished.connect(func():awards[0]+=1)
		control._start()
		var battle: Conflict.Encounter = control._model
		while battle._result.is_empty():
			assert(battle.act("hold"))
		print("INACTIVE ",kind," ",battle._result," ",battle._log)
		if kind in Conflict.PROBES:
			assert(battle._result=="win" and battle.closing_turn==3 and battle._resolution=="parley")
			assert(battle._alive(battle._player) and battle._alive(battle._enemy))
			assert(not battle.fx_events.any(func(e):return e.kind=="sinking"))
			control._start()
			battle=control._model
			battle._enemy.cell=battle._player.cell+Vector2i.RIGHT
			assert(battle.act("board_0") and battle.boarded and battle._result=="win")
			assert(battle._alive(battle._player) and battle._alive(battle._enemy))
			control._start()
			battle=control._model
			battle._player.cell.x=0
			assert(battle.act("retreat"))
		else:assert(battle._result=="loss")
		control._show_result()
		control._finish()
		assert(awards[0]==0,kind+" loss has no completion")
		control._start()
		battle = control._model
		assert(battle.closing_turn==0 and battle._result.is_empty(),kind+" fresh retry")
		assert(control.find_child("EastConflictChart",true,false)!=null)
		var seen := []
		while battle._result.is_empty():
			var action := _play(battle,kind)
			assert(not action.is_empty() and battle.act(action),"%s action %s"%[kind,action])
			seen.append(action)
			if seen.size()>100: break
		print(kind," ",battle._result," t=",battle.closing_turn," guards ",battle._fleet(false).map(func(ship):return "%s=%d/%d"%[ship.name,ship.crew,ship.hull])," transports ",battle.cleared," hooks ",battle.enemy_attention," ",seen)
		assert(battle._result=="win",kind+" "+battle._log)
		control._show_result()
		assert(awards[0]==0)
		control._finish()
		control._finish()
		assert(awards[0]==1,kind+" single completion")
		assert(game.to_save()==before,kind+" no durable effects")
		control.queue_free()
	var host := preload("res://opening.tscn").instantiate()
	root.add_child(host)
	var game := _game("ming")
	game.location = "regional_pier"
	game.regional_id = 130
	game.east.step = 1
	game.east.choices = "0"
	var target := Game.East.MING_FIRST_BATTLE_GOLD
	assert(not game.east.ready(game) and str(target) in game.east.hint(game))
	game.balance = target - 1
	assert(not game.east.ready(game) and not game.east.finish(game, 0))
	assert(target==30000 and not game.east.needs_muster(game))
	game.balance = target
	game._water_tenths=360
	game._food_tenths=360
	game._departed=true
	game.regional_id=94
	assert(not game.east.needs_muster(game))
	game.regional_id=130
	assert(game.east.needs_muster(game) and not game.east.ready(game))
	host.game = game
	host.page = "play"
	host._render()
	assert(host._east_page.scene.voyage_key=="ming_muster")
	var arrival=host._east_page
	while host._east_page==arrival:arrival.next()
	assert(game.east.ming_briefed and game.east.step==1 and not game.east.ready(game))
	game.balance-=25000
	host._render()
	assert(not is_instance_valid(host._east_page))
	host._act("sail")
	assert(host._port_popup.name=="EscortOrders")
	host._close_port_popup()
	assert(not game.east.ready(game))
	host._act("sail")
	host._port_popup.find_child("OrdinaryDeparture",true,false).pressed.emit()
	assert(game._departure_confirmation and not game.east.ready(game))
	host._act("cancel_sail")
	host._act("sail")
	host._port_popup.find_child("EscortSortie",true,false).pressed.emit()
	assert(game.east.ready(game) and host._east_page.scene.approach)
	assert(not host._status.visible,"no stale pier banner on the battle approach")
	var entry=host._east_page
	while host._east_page==entry:entry.next()
	var control: Conflict = host._east_page
	assert(control != null and control.find_child("EastConflictBriefing",true,false) != null)
	control._start()
	var battle: Conflict.Encounter = control._model
	while battle._result.is_empty():
		var action := _play(battle,"ming1")
		control._chart.selected.emit(action)
		while is_instance_valid(control._chart) and control._chart.presenting(): await process_frame
	assert(battle._result == "win")
	control._finish()
	assert(host._east_page != control and game.east.step == 1,"returns to scripted scene before advancing plot")
	assert(game.notes.battle_count==1)
	assert(game.notes.sunk==control.final_enemy_hulls().count(0))
	control._finish()
	assert(game.notes.battle_count==1)
	print("EAST_CONFLICT_PASS")
	quit()

func _play(b:Conflict.Encounter, kind:String) -> String:
	var options:=b.actions()
	if b._choose_heading:return "head_move_west" if kind in ["wake","witness"] else "head_move_east"
	if kind in ["wake","witness"]:
		if b._player.cell.x==0:return "retreat"
		if options.any(func(x):return x.id=="move_west"):return "move_west"
	var own:Vector2i=b._player.cell
	if kind=="urano9":
		if own.x==31:
			return "retreat" if b.enemy_attention>=4 else "hold"
		if b.enemy_attention<4 and own.x>=28: return "hold"
		if options.any(func(x):return x.id=="move_east"): return "move_east"
	var target:Vector2i=b._enemy.cell
	var i:=0
	if kind not in ["ming5","urano_nagasaki","urano10","ming_xudong","urano_vargas"]:
		var found := 1000
		for index in b._fleet(false).size():
			var ship:Dictionary=b._fleet(false)[index]
			var gap:=Tactics.distance(own,ship.cell)
			if b._alive(ship) and gap < found:
				found=gap
				target=ship.cell
				i=index
	for mode in (["board"] if (kind in Conflict.NAGASAKI or kind=="ming_xudong") and b.closing_turn<9 else ["board","fire"]):
		var cmd: String = "%s_%d"%[mode,i]
		if options.any(func(option):return option.id==cmd):return cmd
	if not b._fleet(false).any(b._alive):return "hold"
	var best := "hold"
	var distance:=Tactics.distance(own,target)
	for row in options:
		if row.has("cell") and Tactics.distance(row.cell,target)<distance:
			best=row.id
			distance=Tactics.distance(row.cell,target)
	if best=="hold" and options.any(func(row):return row.id=="fire_0"):return "fire_0"
	return best
