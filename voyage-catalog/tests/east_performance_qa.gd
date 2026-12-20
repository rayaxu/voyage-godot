extends "res://tests/east_conflict_qa.gd"
## Runs the actual PC stage, decision, autosave, fight and ending controllers.
## Only transfers between story ports are shortened. No story cursor injection.
const Stage=preload("res://east_stage.gd")
var host
var active:String
var out:String
var motion_log:FileAccess
var frame_count:=0
var pages:=0
var warnings:={}
var gpu:=false
var hits:=0
# Optional fine sampling leaves the normal test duration and page order intact.
var check_motion:bool="--check-motion" in OS.get_cmdline_user_args()

func settle(n:=2)->void:
	for i in n:await process_frame

func key(code:Key)->void:
	for pressed in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=code
		e.pressed=pressed
		root.push_input(e,true)
	await settle()

func snap(tag:String)->void:
	if not gpu:return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(out+"/"+active+"_"+tag+".png")==OK)

func warn_once(msg:String)->void:
	if warnings.has(msg):return
	warnings[msg]=true
	print("REVIEW ",msg)

func bounds(panel,tag:String,tick:int)->void:
	if panel.place in Stage.SEAS:
		assert(panel.actors.is_empty())
		return
	if panel._shore_light():
		assert(panel.shade.visible and panel.shade.size==panel.room.get_size()*2)
		if tick==10 and panel.index-panel.entered>=4:
			assert(panel.lift==1.0 and panel.shade.get_rect().has_point(panel.spark))
	if panel.scene.get("bond_key","")=="urano_b12" and panel.chosen==1 and panel.index>=13 and tick==10:
		assert(panel.actors["阿澄"].pos.distance_to(panel.actors["浦野新八郎"].pos)<=34,tag+" hold")
		assert(panel.actors["伊内斯"].pos.x<401,tag+" port rail")
	if panel.place=="pier" and panel.scene.get("bond_key","") in ["ming_b4_return","ming_b12"]:
		assert(panel._bridge() and panel.room==Stage.Props.RIVER)
		var cast:Dictionary=panel.actors
		assert(cast.has("李光缙") and cast.has("沈棠"))
		for person in cast.values():
			var foot:Vector2=person.pos
			if foot.y>217 and foot.y<317:assert(absf(foot.x-480)<=18,tag+" river")
		if panel.index==3 and tick==12 and panel.scene.step==4:assert(cast["沈棠"].pos.y>300)
	if panel.index==panel.entered and tick==6:
		assert(panel.sheet.modulate.a==1.0 and panel.text.modulate.a==1.0,tag+" speech")
		if panel.glass and panel.shade.visible:assert(panel.stage.modulate.a==1.0,tag+" night")
	var names:Array=panel.actors.keys()
	for i in names.size():
		var p:Vector2=panel.actors[names[i]].pos
		if panel.deciding and p.y>=panel.choice_y and p.y-32<=panel.choice_y+81:warn_once(tag+" choice "+names[i])
		if panel._chart_desk():
			assert(not Rect2(p-Vector2(13,29),Vector2(26,28)).intersects(Rect2(448,243,64,34)),tag+" desk")
		var d:Vector2=panel.room.get_size()
		var local:Vector2=(p-Vector2(480,221)+d)/2
		if panel.place=="yingtian_hall" and names[i]=="杨辛":
			assert(p.x==496 and p.y>=155 and p.y<=159,tag+" official behind desk")
		if panel.place=="jorge_market":
			for furniture in [Rect2(88,32,16,132),Rect2(136,118,46,34)]:
				if furniture.has_point(local):warn_once(tag+" market "+names[i]+" "+str(local))
		if panel.place=="cayenne_inn" and Rect2(8,103,96,13).has_point(local):
			warn_once(tag+" inn "+names[i]+" "+str(local))
		if panel.scene.get("bond_key","") in ["ming_b6","ming_b8"] and panel.place!="tavern":
			if names[i]=="李光缙":assert(panel.actors[names[i]].seat==panel._seat(0),tag+" reader")
		if local.x<8 or local.y<16 or local.x>=d.x-8 or local.y>=d.y:warn_once(tag+" bounds "+names[i])
		for j in i:
			var gap:Vector2=(p-panel.actors[names[j]].pos).abs()
			if gap.x<24 and gap.y<26:warn_once(tag+" overlap "+names[j]+"/"+names[i])
	if tick==2 and panel.text.get_line_count()>2:warn_once(tag+" lines "+str(panel.text.get_line_count()))
	if tick==2 and panel.who.text=="航海手记":
		# Pixel-fitted portraits are children of face_origin and can have
		# local x=0. Receipts use the 28 px paper margin even in that case.
		assert(not panel.face.visible and panel.text.position.x==panel.sheet.position.x+28)
		assert(panel.text.position.x==panel.who.position.x)
		assert(panel.text.position.x+panel.text.size.x<=panel.buttons.position.x)
		if panel.scene.get("voyage_key","")=="ming12":
			assert(panel.text.get_line_count()==1,tag+" split stat")

func _ming_entry_frame(panel: Stage) -> bool:
	var actor: Dictionary = panel.actors["李光缙"]
	var tavern := panel.place == "tavern"
	var door := Vector2(400, 425) if tavern else Vector2(480, 409)
	var turn := Vector2(400, 389) if tavern else Vector2(480, 373)
	var seat := Vector2(432, 359) if tavern else Vector2(438, 343)
	var age := panel.age
	if actor.origin != door or actor.get("turn") != turn or actor.dest != seat:
		return false
	# The first rendered frame may arrive before watch() takes over the clock.
	# Check the two legs and the final mark against the stage's elapsed time.
	var expected := seat
	if age < 0.48:
		expected = door.lerp(turn, age / 0.48)
	elif age < 1.15:
		expected = turn.lerp(seat, (age - 0.48) / 0.67)
	return expected.distance_to(actor.pos) < 0.02


func watch(panel,label:String,pick:int)->void:
	var keytag:=active+"_"+label
	print("PLAY ",keytag," ",panel.scene.title)
	var cursor:=0
	panel.set_process(false)
	while is_instance_valid(panel) and host._east_page==panel:
		var tag:=label+"_%02d"%cursor
		var is_answer:bool=panel.deciding
		var sub:=str(panel.who.text)
		var dialogue:=str(panel.text.text)
		assert(not dialogue.is_empty() and not dialogue.begins_with("#"),tag)
		var ticks:=clampi(10+int(dialogue.length()*.55),18,32)
		var intro:bool=panel.scene.get("voyage_key","") in ["ming0","ming_tavern"] and panel.index==0
		if intro:
			assert(panel.face.visible)
			ticks=24
		if panel.speaker == "李美华":
			assert(panel.face.texture == Game.OfficerPortraits.for_person("李美华"), tag + " officer portrait")
		var moving:=false
		if check_motion:
			var paths:Dictionary={}
			for person in panel.actors:
				var actor:Dictionary=panel.actors[person]
				if actor.pos.distance_to(actor.dest)>0.5:
					paths[person]=[actor.pos.x,actor.pos.y,actor.dest.x,actor.dest.y,actor.duration,panel.age]
			moving=not paths.is_empty()
			if panel.index==panel.entered and not panel.place in Stage.SEAS:
				var walk:=0.0
				for a in panel.actors.values():walk=maxf(walk,a.origin.distance_to(a.dest))
				if panel.scene.get("voyage_key","")!="" and panel.place!="sakai_entry" and walk<22:
					warn_once(tag+" no entrance "+panel.place)
				print("ARRIVAL ",active+"_"+tag," ",panel.place," ",int(walk)," ",panel.speaker)
			if moving:print("WALK_CUT ",active+"_"+tag," ",JSON.stringify(paths))
			if gpu and moving:await snap(tag+"_start")
		for tick in ticks:
			var frames := 6 if check_motion and tick < 12 else 1
			for frame in frames:
				panel._process(0.1 / frames)
				bounds(panel, active + "_" + tag, tick if frame == frames - 1 else -1)
				if intro and not _ming_entry_frame(panel):
					push_error("%s entrance left its path at %.3f seconds" % [tag, panel.age])
					quit(5)
					return
			frame_count+=1
			if gpu:
				await process_frame
				if check_motion and moving and tick in [0,2]:
					await snap(tag+("_step" if tick==0 else "_stride"))
				if tick==7 or (tick==ticks-1 and (panel.cue in ["交","牵","举","避","返","拍","停"] or is_answer or moving)):
					await snap(tag+("_late" if tick>7 else ""))
			elif tick==1:await process_frame
		motion_log.store_line("%s\t%s\t%s\t%s\t%s\t%s"%[active,tag,panel.place,panel.cue,sub,dialogue])
		pages+=1
		if is_answer and pick==1:await key(KEY_RIGHT)
		await key(KEY_ENTER)
		if is_answer and panel.chosen!=pick:
			push_error("Unexpected selection %s, wanted %d got %d"%[keytag,pick,panel.chosen])
			motion_log.flush()
			quit(4)
			return
		cursor+=1
		assert(cursor<58,keytag+" stuck at "+dialogue)
	motion_log.flush()

func battle(control:Conflict)->void:
	var scene_id:=control._scene_id
	assert(control.find_child("EastConflictBriefing",true,false)!=null)
	await snap(scene_id+"_brief")
	control._start()
	await settle()
	var model:Conflict.Encounter=control._model
	var count:=0
	while model._result.is_empty():
		var action:=_play(model,scene_id)
		assert(not action.is_empty())
		control._chart.selected.emit(action)
		while is_instance_valid(control._chart) and control._chart.presenting(): await process_frame
		count+=1
		assert(count<105)
		await settle(2 if gpu else 1)
		if count==1:await snap(scene_id+"_fight")
	assert(model._result=="win",scene_id+" "+model._log)
	print("FIGHT ",scene_id," ",count," moves ",model._result)
	await snap(scene_id+"_won")
	control._finish()
	await settle()
	hits+=1

func jump(g,s:Dictionary)->void:
	var port:=int(s.port)
	if g.location.ends_with("_room"):assert(g.act("back") or g.act("to_street"))
	if g.current_port_id()!=port:
		g.seville_tick=18
		if not g.at_supply_pier():assert(g.act("door_3"),"pier "+g.location)
		g._water_tenths=160
		g._food_tenths=160
		assert(g.act("sail") and g.act("confirm_sail"))
		var docked:bool=g.dock_regional(port) if port in Game.REGIONAL_PIERS else g.dock_foreign(str(Game.TOWN_IDS.find_key(port)))
		assert(docked,"dock "+str(port))
	if s.has("slot"):
		if g.location=="regional_pier":assert(g.act("enter_harbor_town"))
		g.seville_tick=20
		assert(g.act("door_"+str(int(s.slot))),"enter "+s.hint)
	if s.get("battle", "") == "ming1":
		g.balance=Game.East.MING_FIRST_BATTLE_GOLD
		host._render()
		await settle()
		await watch(host._east_page,"muster",0)
		assert(g.east.ming_briefed and not g.east.ready(g))
		assert(g.east.begin_escort(g))
	assert(g.east.ready(g),"cannot trigger "+s.hint+" "+g.location)
	host._render()
	await settle()

func route(id:String,pick:int)->void:
	active=id+str(pick)
	host._start_game(id)
	await settle()
	var g=host.game
	var count:=0
	var fights:=hits
	while not g.has_reached_ending():
		if g.east.deferred:
			g.seville_tick=18
			assert(g.act("door_3") if not g.at_supply_pier() else true)
			assert(g.act("sail") and g.act("confirm_sail") and g.dock_regional(50))
			host._render()
			await settle()
		if not g.east.ready(g):await jump(g,g.east.current(g))
		assert(is_instance_valid(host._east_page))
		var st:int=g.east.step
		if host._east_page is Stage and host._east_page.scene.has("approach"):
			await watch(host._east_page,g.east.encounter(g)+"_before",0)
			assert(host._east_page is Conflict)
		if host._east_page is Conflict:await battle(host._east_page)
		var stage:Stage=host._east_page
		var personal:bool=stage.scene.has("bond_index")
		var channel:=stage.scene.has("armada")
		var crossing:=stage.scene.has("continuation")
		var chosen:=0 if id=="urano" and st==13 and not personal and reasked else pick
		var label:=("b" if personal else "m")+str(st)
		if g.east.first_choice>=0:label+="_return"
		elif reasked and st==13:label+="_again"
		await watch(stage,"armada" if channel else label,chosen)
		if g.east.deferred:reasked=true
		assert(g.east.step==st+int(not crossing and not personal and not g.east.deferred))
		if channel:assert(g.east.armada and g.east.step==10)
		count+=1
		assert(count<32)
		var restored:=Game.new()
		assert(restored.restore(JSON.parse_string(JSON.stringify(g.to_save()))),active+" save "+str(st))
		assert(restored.east.bonds.path==g.east.bonds.path and restored.east.step==g.east.step)
	assert(hits-fights==5)
	assert(count==(22 if id=="ming" else 22+pick))
	assert(is_instance_valid(host._epilogue))
	await key(KEY_ENTER)
	await key(KEY_ENTER)
	host._epilogue.advance(5)
	await settle()
	assert(host._epilogue.portrait.visible)
	await snap("closing")
	for i in 3:await key(KEY_ENTER)
	assert(host.page=="title")
	print("ROUTE_OK ",active," ",count," acts, ",hits-fights," fights")
	reasked=false

var reasked:=false
func _run()->void:
	# The overnight reel injects keyboard events. Keep live gamepads out of
	# this test process just as in the title-to-ending controller runs.
	preload("res://tests/replay_input.gd").isolate_helm()
	gpu=DisplayServer.get_name()!="headless"
	out=OS.get_environment("APPDATA")+"/playback27"
	if gpu:
		root.unfocusable=true
		DirAccess.make_dir_recursive_absolute(out)
	motion_log=FileAccess.open(out+"/captions.tsv" if gpu else "user://east_performance.tsv",FileAccess.WRITE)
	host=preload("res://opening.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	host.slots.directory="user://performance_%s"%OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(host.slots.directory)
	host.music.set_muted(true)
	await settle(4)
	for pick in (0 if "--legacy-only" in OS.get_cmdline_user_args() else 2):
		for id in ["ming","urano"]:
			await route(id,pick)
	# A late legacy save can have earlier personal scenes and the battle
	# both ready. No battle should start until the journal is up to date.
	host._start_game("ming")
	var g=host.game
	g.receive_longwind()
	g._departed=true
	g.location="regional_pier"
	g.regional_id=86
	g.east.step=10
	g.east.armada=true
	g.east.choices="0".repeat(10)
	var prior:Dictionary=g.to_save()
	prior.east.erase("bonds")
	var restored:=Game.new()
	assert(restored.restore(JSON.parse_string(JSON.stringify(prior))))
	host.game=restored
	host._render()
	await settle()
	active="legacy"
	for n in 4:
		assert(host._east_page is Stage and host._east_page.scene.bond_index==n)
		assert(host._east_page.scene.flashback)
		await watch(host._east_page,"old"+str(n),0)
	await watch(host._east_page,"old10_before",0)
	assert(host._east_page is Conflict)
	await battle(host._east_page)
	assert(host._east_page is Stage and not host._east_page.scene.has("bond_index"))
	await watch(host._east_page,"old10",0)
	assert(host.game.east.step==11)
	print("LEGACY_BATTLE_OK")
	motion_log.close()
	await close_campaign()
	print("EAST_MOTION_OK ",pages," pages, ",frame_count," ticks, ",hits," fights, ",warnings.size()," review")
	quit(0 if warnings.is_empty() else 3)

func close_campaign()->void:
	host.music.set_muted(false)
	host.music.stop()
	host.music.stream=null
	host.queue_free()
	# The dummy driver consumes a final buffer in wall time under --fixed-fps.
	if gpu:OS.delay_msec(180)
	await settle(10)
