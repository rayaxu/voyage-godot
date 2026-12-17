extends "res://tests/east_streets_qa.gd"
## --streets uses D-pad walks for enter(slot). Other transactions still use
## game actions. Steering and docking run on the live sea view. Verify each
## checkpoint in a separate Game so the voyage never continues from a save.
var g:Game
var checkpoint_count:=0
var options:=OS.get_cmdline_user_args()
var stage_seen:={}
var script_points:={}
var session:=""

func note(line:String):
	var tag="%s d%d.%02d %s #%d %dG %dstaff %dhull %d:%d %s"%[active,g._bank_elapsed_days,g.seville_tick,g.location,g.current_port_id(),g.balance,g._sailors,g._flagship_hull(),g._water_tenths,g._food_tenths,line]
	if record:
		record.store_line(tag)
		record.flush()
	if not line.begins_with("SAIL ") and not line.begins_with("NOTICE ") and not line.begins_with("ROUTE "):print(tag)

func action_keys()->Array:
	return g.actions().map(func(a):return a.id)

func fail(text:String)->bool:
	note("STOP "+text+" options "+str(action_keys()).left(370))
	return false

# The enclosing route always runs finish(), including on a bad input.
# An early SceneTree.quit() can abandon the cleanup coroutine.
func failure(reason:String)->bool:
	return fail(reason)

func begin(id:String,sample:=129174)->bool:
	preload("res://tests/replay_input.gd").isolate_helm()
	active=id
	if "--streets" in options and not "--pad" in options:push_error("use --pad --streets")
	start_ms=Time.get_ticks_msec()
	gpu=DisplayServer.get_name()!="headless"
	if gpu:root.unfocusable=true
	pad_mode="--pad" in options
	session=id+"_"+str(OS.get_process_id())
	out="user://captain_"+session
	DirAccess.make_dir_recursive_absolute(out)
	record=FileAccess.open(out+"/walk.tsv",FileAccess.WRITE)
	motion_log=FileAccess.open(out+"/events.tsv",FileAccess.WRITE)
	host=preload("res://opening.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	host.slots.directory=out+"/slots"
	DirAccess.make_dir_recursive_absolute(host.slots.directory)
	host.music.set_muted(true)
	await settle(3)
	for a in options:
		if a.begins_with("--sample="):sample=int(a.get_slice("=",1))
	if "--hd" in options:
		host.crt=false
		host._update_display()
	seed(sample)
	print("SESSION ",ProjectSettings.globalize_path(out)," sample ",sample)
	if not await start_route(id):return false
	g=host.game
	await settle(3)
	note("START "+g.captain_id+" "+g.captain_name)
	return g.captain_id==id and host.page=="play"

func checkpoint(tag:String)->bool:
	var slot=JSON.parse_string(JSON.stringify(g.to_save()))
	var restored=Game.new()
	var file=FileAccess.open(out+"/%03d_"%checkpoint_count+tag+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(slot))
	file.close()
	if not restored.restore(slot):return fail("restore "+tag)
	if restored.captain_id!=active or restored.balance!=g.balance or restored._bank_elapsed_days!=g._bank_elapsed_days or restored.location!=g.location:return fail("drift "+tag)
	if not keep_bank("%03d_"%checkpoint_count+tag):return false
	checkpoint_count+=1
	note("SAVE "+tag)
	return true

func finish(success:bool):
	if "--streets" in options:note("STREETS %s doors %d waits %d strides %d"%[active,entered,waits,strides])
	note("INPUT %d button pairs, %d heading changes"%[pad_presses,stick_changes])
	if success:
		note("QA_DONE "+str(checkpoint_count)+" snapshots, "+str(calls)+" arrivals, "+str(helm_frames)+" helm frames, "+str(pages)+" pages")
	record.close()
	motion_log.close()
	host.music.set_muted(false)
	host.music.stop()
	host.music.stream=null
	host.queue_free()
	if gpu:OS.delay_msec(160)
	await settle(10)
	quit(0 if success else 2)

func walk_intro()->bool:
	await settle(5)
	for beat in 175:
		if not is_instance_valid(host.port_ui) or not host.port_ui.is_cutscene_active():break
		if beat%5==0:await snap("intro_"+str(beat))
		await key(KEY_ENTER)
	note("STREET "+str(host._completed_replays.keys()))
	if is_instance_valid(host.port_ui) and host.port_ui.is_cutscene_active():return fail("street motion")
	return true

const Duel=preload("res://joao_yard_duel.gd")

func best_card(state:Dictionary)->int:
	var item := Game.Outfitter.identify(g.equipped_weapon)
	var family := int(item.get("kind", 0))
	var opponent: Dictionary = {"catalina": Duel.CATALINA, "hayreddin": Duel.HAYREDDIN}.get(state.opponent_name, Duel.ANTONIO)
	var attacks: bool = state.phase == "attack"
	var thresholds: Array = Duel.NPC_DEFENSE[int(opponent.armor) / 20] if attacks else Duel.NPC_ATTACK[int(opponent.family)]
	var odds := [float(thresholds[0]), float(thresholds[1] - thresholds[0] + 1), float(9 - thresholds[1])]
	var best := -INF
	var choice := -1
	for index in state.cards.size():
		var card: Dictionary = state.cards[index]
		var score := 0.0
		var type := (Duel.ATTACK_NAMES if attacks else Duel.DEFENSE_NAMES).find(card.action)
		for enemy_type in odds.size():
			var effect: int = Duel.DEFENSE_EFFECT[type][enemy_type] if attacks else Duel.DEFENSE_EFFECT[enemy_type][type]
			if effect == 4:
				continue
			if attacks:
				var power: int = Duel.WEAPON_POWER[family][type]
				score += odds[enemy_type] * (8.0 + float(card.value)) * (3.0 + power) / effect
			else:
				var power: int = Duel.WEAPON_POWER[int(opponent.family)][enemy_type]
				score -= odds[enemy_type] * (3.0 + power) / (effect * (8.0 + float(card.value)))
		if active=="joao" and state.opponent_name=="catalina" and state.cards.filter(func(c):return c.action==card.action).size()==1:
			if attacks and type==1:score-=455.0
			if not attacks and type==0:score-=2.34
		if score > best:
			best = score
			choice = index
	return choice

func credits()->bool:
	if not g.has_reached_ending():return fail("not completed")
	var expected=int({"ali":25,"ernst":14,"pietro":17,"otto":27,"catalina":45}.get(active,0))
	for step in expected:
		if not stage_seen.has(step):return fail("missing stage "+str(step))
	host._render()
	await settle(4)
	if not is_instance_valid(host._epilogue):return fail("missing ending")
	if host.music.current!="ending" or (gpu and not host.music.stream):return fail("music")
	var reel=host._epilogue
	reel.set_process(false)
	for frame in 6482:
		if host.page=="title":break
		reel.advance(1.0/60.0)
		if frame%60==0:
			await process_frame
			if frame in [540,2700,3720,5280,6180]:
				if not reel.picture.texture or not reel.picture.is_visible_in_tree():return fail("missing image")
				await snap("ending_"+str(frame))
	await settle(3)
	if host.page!="title" or host.music.current!="title" or (gpu and not host.music.stream):return fail("return to title")
	await snap("return_title")
	note("TITLE_OK "+active)
	return true
