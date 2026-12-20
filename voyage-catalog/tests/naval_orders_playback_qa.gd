extends SceneTree
## Run in an isolated user directory, either with --headless --fixed-fps 60
## or against the exported .pck with an off-screen viewport.
const Opening := preload("res://opening.tscn")
const Battle := preload("res://naval_battle.gd")
const Game := preload("res://joao_opening.gd")
const Conflict := preload("res://east_conflict.gd")
const Hex := preload("res://uw2_core/combat/hex_battle_engine.gd")
const Chart := preload("res://naval_battle_view.gd")
var host
var checks := 0
var failures := 0
var output := ""
var photos := {}


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
	return ok


func settle(ticks := 4) -> void:
	for i in ticks: await process_frame


func send_button(button: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 42
		event.button_index = button
		event.pressed = down
		root.push_input(event, true)


func pad(button: JoyButton) -> void:
	send_button(button)
	await settle(3)


func capture(filename: String) -> void:
	if output.is_empty() or photos.has(filename) or DisplayServer.get_name() == "headless": return
	photos[filename] = true
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null: img.save_png(output.path_join(filename + ".png"))


func trace(view: Chart, label: String, interrupt := false) -> Array:
	var seen := []
	if not check(view.presenting(), label + " has a visible playback"): return seen
	var t := view._presentation
	var frame := 0
	var previous := -1
	var now := Time.get_ticks_usec()
	var start := now
	var initial := t.events.duplicate(true)
	var rendered := {}
	var sampled := {}
	var names := []
	var positions := {}
	for ship in t.ships: names.append(ship.name)
	var taps := {6: JOY_BUTTON_RIGHT_SHOULDER, 9: JOY_BUTTON_B, 12: JOY_BUTTON_A}
	var frozen := {}
	var checked_lock := false
	while is_instance_valid(view) and view.presenting() and frame < 6000:
		var a: Dictionary = t.current
		if previous != t.cursor:
			if previous >= 0:
				seen[-1].frames = frame - seen[-1].frame
				seen[-1].seconds = (Time.get_ticks_usec() - now) / 1000000.0
			previous = t.cursor
			now = Time.get_ticks_usec()
			seen.append({"n":previous, "actor":a.actor, "ship":names[a.actor], "key":a.kind, "frame":frame,
				"duration":t.duration, "target":a.get("target",-1),"legs":a.get("faces",[]),"text":t.summary})
			check(root.has_meta("naval_playback") and not view._accepting_actions and not view._cursor_active,"no early input")
			if view._md_orders != null:
				check(not view._md_orders.panel.visible and not view._md_orders.prompt.visible, "chart unobscured")
			check(t.duration >= 0.71, "orders have a readable minimum")
			if a.kind == "move":
				check(a.cells.size() == a.faces.size()+1 and a.cells.size()>1, "nonempty trajectory")
				for i in a.faces.size():
					check(Battle.Tactics.step(a.cells[i],a.faces[i]) == a.cells[i+1],"adjacent steps")
				positions[previous] = {}
			elif a.kind in ["fire","board"]:
				check(a.actor != a.target and t.duration >= 1.4,"distinct target and hit pause")
		if a.kind == "move":
			positions[previous][t.actor_point().round()] = true
			if t.fraction > 0.22 and t.fraction < 0.8:
				rendered[previous] = true
				if label.begins_with("nagasaki"): await capture(label+"_sail_"+str(a.actor))
		elif a.kind in ["fire","board"]:
			if t.launched and not t.struck:
				rendered[previous] = true
				if label.begins_with("nagasaki") and t.elapsed>0.43: await capture(label+"_launch_"+str(a.actor))
			if t.struck:
				if not sampled.has(previous):
					check(t.figures.size()>=1 and t.figures[0].cell==a.aim and t.figures[0].value>=0, "target damage number stays on the hit hex")
					seen[-1].figures=t.figures.duplicate(true)
					seen[-1].loss_frames = 0
				if not t.figures.is_empty(): seen[-1].loss_frames += 1
				sampled[previous] = true
				if t.elapsed>0.96 and label in ["targets","negotiated_attack","nagasaki"]: await capture(label+"_loss_"+str(a.actor))
				if label.begins_with("nagasaki") and t.elapsed>0.8: await capture(label+"_strike_"+str(a.actor))
		# Keep the three-frame gaps between taps without suspending the observer.
		# Waiting for all three here misses the entire firing phase at 20 fps.
		if interrupt and frame == 6:
			frozen = view._battle.save_state()
		if interrupt and taps.has(frame):
			send_button(taps[frame])
		if interrupt and frame == 15:
			checked_lock = true
			check(view._battle.save_state()==frozen and not view._accepting_actions, "no queued commands or overlapping attacks")
		frame += 1
		await process_frame
	if interrupt: check(checked_lock, label+" sampled all three blocked inputs")
	check(frame<6000 and not root.has_meta("naval_playback"), "viewport unlocked")
	seen[-1].frames = frame-seen[-1].frame
	seen[-1].seconds = (Time.get_ticks_usec() - now)/1000000.0
	check(initial.size()==seen.size(), label+" every recorded action is displayed")
	for rec in seen:
		if rec.key == "move":
			check(positions[rec.n].size() >= 4 and rendered.has(rec.n),"intermediate hull positions visible "+label)
		if rec.key in ["fire","board"]:
			check(rendered.has(rec.n) and sampled.has(rec.n),"attack start and damage rendered "+label)
			check(rec.get("loss_frames",0) >= 6, label+" sustained hit readout")
		check(rec.frames>=6, "no action skipped even when global speed is raised")
	print("TIMELINE ", label," ",JSON.stringify(seen), " wall ",(Time.get_ticks_usec()-start)/1000000.0)
	await settle()
	return seen


func mount(model: Battle) -> Chart:
	host.game.fleet_battle = model
	host._render()
	await settle(5)
	return host.find_child("FleetBattle", true, false) as Chart


func fleet() -> Dictionary:
	return {"mode":"fleet","duel_seed":188,"duel_variant":"",
		"player":{"cell":[12,10],"name":"旗舰","type":"nao","crew":80,"hull":110,"guns":24,"ammo":30,"movement":3},
		"player_escorts":[{"id":"wing-a","cell":[8,11],"name":"二号","type":"nao","crew":64,"hull":82,"guns":12,"ammo":20,"movement":3},
			{"id":"wing-b","cell":[11,7],"name":"三号","type":"nao","crew":42,"hull":78,"guns":8,"ammo":20,"movement":2}],
		"enemy":{"cell":[14,8],"name":"敌旗舰","type":"nao","crew":75,"hull":115,"guns":14,"ammo":14,"movement":2},
		"enemy_escorts":[{"cell":[16,11],"name":"敌二号","type":"nao","crew":46,"hull":90,"guns":10,"ammo":10,"movement":2}]}


func test_route() -> void:
	var b := Battle.new(fleet())
	var view := await mount(b)
	var before := b.save_state()
	await capture("helm")
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(view._cursor_cell==Vector2i(12,11), "first step due south")
	await pad(JOY_BUTTON_DPAD_LEFT)
	var corner := view._cursor_cell
	var path: Array = view._cursor_orders.get(corner,{}).get("path",[])
	check(corner.x==11 and path.size()==2 and path.front()==3 and int(path.back()) in [4,5],"south then west on staggered columns")
	check(b.save_state()==before, "plotting does not consume a move")
	await capture("bend")
	await pad(JOY_BUTTON_A)
	check(view.is_cursor_active() and view._cursor_cell==Vector2i(12,11) and before==b.save_state(),"cancel rolls back one step")
	await pad(JOY_BUTTON_DPAD_LEFT)
	await pad(JOY_BUTTON_B)
	var steps := await trace(view,"bend")
	check(steps.size()==1 and steps[0].legs==path and b.snapshot().player.cell==corner and b._choose_heading,"animation follows the actual bend")
	view=host.find_child("FleetBattle",true,false)
	await pad(JOY_BUTTON_DPAD_UP)
	await pad(JOY_BUTTON_B)
	await trace(view,"bend_end")
	check(b._turn==2,"one movement plus heading consumes exactly one turn")
	for row in [0,1]:
		var data := fleet()
		data.player.cell=[12+row,10]
		data.enemy.cell=[12+row,11]
		var blocked := Battle.new(data)
		for action:Dictionary in blocked.actions():
			if not action.has("path"):continue
			var cell:Vector2i=blocked._player.cell
			for f in action.path:
				cell=Battle.Tactics.step(cell,f)
				check(cell!=blocked._enemy.cell,"no intermediate collision")
			check(cell==action.cell and action.path.size()<=3,"final destination and movement budget")
		check(not blocked.act("move_via_34") and not blocked.act("move_via_0444"), "reject blocked or overlong routes")


func test_escorts() -> void:
	var data := fleet()
	var b := Battle.new(data)
	var view := await mount(b)
	var turn := b._turn
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(b._active_ship==1 and b._turn==turn, "R1 selects the second ship at no cost")
	view=host.find_child("FleetBattle",true,false)
	await capture("second")
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	check(b._active_ship==0 and b._turn==turn,"L1 returns to the flagship")
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	view=host.find_child("FleetBattle",true,false)
	var old_flagship: Vector2i = b._player.cell
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_B)
	var manual := await trace(view,"manual")
	check(manual.size()==1 and manual[0].actor==1 and b._player.cell==old_flagship and b._player_escorts[0].cell==Vector2i(8,12),"only commanded escort moved")
	view=host.find_child("FleetBattle",true,false)
	await pad(JOY_BUTTON_DPAD_UP)
	await pad(JOY_BUTTON_B)
	await settle()
	check(b._active_ship==0 and b._turn==turn and not b.act("ship_1"),"manual ship spent, no early enemy turn")
	var old:=b.save_state()
	var copy:=Battle.new()
	check(copy.restore_state(old) and not copy.act("ship_1") and copy.act("ship_2"),"spent escort survives save and reload")
	var original:=Battle.new()
	var legacy:=Battle.new(data).save_state()
	legacy.erase("ordered_escorts")
	check(original.restore_state(legacy),"legacy save still readable")
	var reference:=Battle.new()
	check(reference.restore_state(old) and reference.act("hold"), "non-rendered comparison")
	view=host.find_child("FleetBattle",true,false)
	Engine.time_scale = 2.0
	view._select("hold")
	var seen:=await trace(view,"support",true)
	Engine.time_scale = 1.0
	check(seen.any(func(a):return a.actor==2) and not seen.any(func(a):return a.actor==1),"other escort supports, no duplicate action")
	check(seen.any(func(a):return a.actor>=3) and b._turn==turn+1,"enemy phase occurred")
	check(b.save_state()==reference.save_state(),"presentation does not change combat or RNG")
	data.player_escorts[0].crew=0
	var killed := Battle.new(data)
	killed._player_escorts[0].crew=0
	check(not killed.act("ship_1"), "disabled ships cannot be selected")


func test_targets() -> void:
	var data:=fleet()
	data.enemy.cell=[12,9]
	data.enemy_escorts[0].cell=[14,10]
	var b:=Battle.new(data)
	var board:=await mount(b)
	var saved:=b.save_state()
	await pad(JOY_BUTTON_A)
	await pad(JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_B)
	check(board._aiming and board.is_cursor_active() and not board._md_orders.panel.visible and board._attacks.size()==2,"Attack opens chart with two valid targets")
	check(board.find_child("fire_1",true,false)==null and board._cursor_cell==Vector2i(12,9),"no named target list")
	await capture("chart_targets")
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(board._cursor_orders[board._cursor_cell].id=="fire_0" and "炮击" in board._cursor_status.text and b._active_ship==0,"alternate action, not ship switch")
	await pad(JOY_BUTTON_DPAD_RIGHT)
	check(board._cursor_cell==Vector2i(14,10),"direction selects the other target")
	await pad(JOY_BUTTON_A)
	check(b.save_state()==saved and root.gui_get_focus_owner().name=="AttackTab","cancel returns to Attack without an action")
	await pad(JOY_BUTTON_B)
	await pad(JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_B)
	var actions:=await trace(board,"targets")
	check(not actions.is_empty() and actions.front().key=="fire" and actions.front().target==4,"gun hits selected escort")


func test_numbers() -> void:
	for hit in [false, true]:
		var data:=fleet()
		data.enemy.cell=[14,10]
		data.enemy.hull=13
		var model:=Battle.new(data)
		var board:=await mount(model)
		board.watch_turn()
		# Forced boundary values isolate the presentation from the dice roll.
		if hit: model._enemy.hull=0
		model.turn_log.action("fire",model._player,model._enemy)
		check(board.play_turn(model.turn_log), "damage boundary playback")
		var showing = board._presentation
		while not showing.struck: await process_frame
		check(showing.figures.size()==1 and showing.figures[0].value==(13 if hit else 0), "zero or lethal damage is exact")
		check(("沉没" in showing.summary)==hit, "sinking status")
		await settle(9)
		await capture("lethal" if hit else "zero")
		while board.presenting(): await process_frame


func test_east() -> void:
	var g:=Game.new()
	g.captain_id="ming"
	g._ship=true
	g._sailors=28
	var c:=Conflict.new()
	c.setup(g,"ming5")
	root.add_child(c)
	c._start()
	var board:Chart=c._chart
	await settle(4)
	var b:Battle=c._model
	var own:Vector2i=b._player.cell
	var friend:Vector2i=b._player_escorts[0].cell
	check(b._player_escorts[0].id=="east-friend","Nagasaki ally deployed")
	board._select("hold")
	var seen:=await trace(board,"nagasaki",true)
	check(seen.any(func(a):return a.actor==1) and b._player.cell==own and (b._player_escorts[0].cell!=friend or b._player_escorts[0].ammo<10),"Nagasaki ally actively supports")
	check(seen.any(func(a):return a.actor==2) and seen.any(func(a):return a.actor==3),"both enemy ships acted")
	c.free()
	for i in 9:
		g.fleet_prizes.append({"id":"qa%d"%i,"type":"nao","name":"船%d"%i,"staff":20,"hull":62,"guns":8,"ammo":12})
	g.fleet_prizes.append({"id":"empty","type":"nao","staff":0,"hull":55})
	for scene_id in Conflict.SCENES.keys()+Conflict.Pursuit.PLANS.keys():
		c=Conflict.new()
		c.setup(g,scene_id)
		var scene:Dictionary=c._plan()
		var setup:=c._profile(scene)
		var model:=Conflict.Encounter.new(scene_id,scene,setup)
		var deployed:=model._fleet(true)
		var occupied:={}
		for ship in deployed+model._fleet(false):
			check(not occupied.has(ship.cell),"unique initial positions "+scene_id)
			occupied[ship.cell]=true
		var n:=deployed.filter(func(ship):return str(ship.id).begins_with("qa")).size()
		check(n==(0 if scene_id in Conflict.PROBES else 9) and not deployed.any(func(ship):return ship.id=="empty"),"all staffed ships "+scene_id)
		check(deployed.size()==1+setup.player_escorts.size(),"preserve allies and transport slots "+scene_id)
		if scene_id=="ming5": check(model.act("ship_9") and model._active_ship==9 and model.act("ship_10"),"last owned ship and ally selectable")
		c.free()


func test_negotiated(adjacent: bool, sunset := false) -> void:
	host.game.fleet_battle=null
	host._render()
	await settle()
	var world=host._runtime_bridge.sync_from_legacy(host.game,host.sea)
	# The voyage clock runs behind earlier playback tests. Set each encounter's
	# start explicitly so a slow renderer cannot turn a daytime test into dusk.
	world.tick = 43 if sunset else 24
	var opponent:={"id":"qa_enemy","model_id":"md_ship_02","ammo":15,"crew":45,"cell":[13,13] if adjacent else [15,15],"command":3}
	var engine:=Hex.start(world,{"ships":[opponent]},{"formation":{world.flagship_id:{"cell":[12,13],"heading":0}},"seed":368,"enemy_duels":false})
	if not check(engine!=null,"negotiated encounter"):return
	host._start_negotiated_battle(engine,1)
	await settle()
	var chart:Chart=host._negotiated_battle
	chart._select("end_turn")
	var label := "negotiated_attack" if adjacent else "negotiated"
	var seen:=await trace(chart,"sunset_attack" if sunset else label)
	var state := engine.snapshot()
	check(seen.any(func(a):return a.actor==1), "negotiated AI acts even on the last turn")
	if sunset:
		check(state.round_limit==1 and state.round==1 and state.outcome=="draw" and state.reason=="sunset", "last action before sunset draw")
	else:
		check(state.round==2 and state.outcome.is_empty(), "negotiated battle continues in daylight")
	if adjacent: check(seen.any(func(a):return a.key=="board" and a.target==0),"negotiated enemy grapples at one hex")
	host._close_negotiated_battle()
	host._render()
	await settle()


func _run() -> void:
	Input.set_meta(&"voyage_replay",true)
	output=OS.get_environment("VOY_TEST")
	root.size=Vector2i(960,540)
	host=Opening.instantiate()
	var g:=Game.new()
	g.location="pier"
	g._ship=true
	g._enrico=true
	g._sailors=28
	g.configure_campaign_flagship("coastal_caravel")
	g._set_ship_supply(0,"food",100)
	g._set_ship_supply(0,"water",100)
	check(g.act("sail") and g.act("confirm_sail"),"fleet at sea")
	host.game=g
	host.page="play"
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.get_node("VoyageGamepad").circle_accept=true
	host.music.set_muted(true)
	await settle()
	host.md_ui.switch(true)
	await test_route()
	await test_escorts()
	await test_targets()
	await test_numbers()
	await test_east()
	await test_negotiated(false)
	await test_negotiated(true)
	await test_negotiated(true,true)
	host.free()
	await settle()
	print("NAVAL_ORDERS_PLAYBACK ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
