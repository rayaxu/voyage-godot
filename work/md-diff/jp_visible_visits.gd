extends SceneTree
# Isolated preconditions only. Each visit enters the normal facility and
# uses its visible story buttons. No save joins, no page or scene writes.
const G=preload("res://joao_opening.gd")
const Player=preload("res://story_player.gd")
class Probe extends "res://opening_view.gd":
	var turn:={}
	var shown:=0
	func _show_story_turn(interior: Interior, turns: Array[Dictionary], index: int, introduction := "") -> void:
		super._show_story_turn(interior,turns,index,introduction)

		turn=turns[index]
		shown+=1

var failed:=0
func _initialize()->void:
	call_deferred("_run")

func setup(g:G,r:Dictionary)->bool:
	var k:String=r.key
	var p:=k.split("-")
	var port:=2
	var slot:=1
	if r.hero!="joao":g.call("start_"+r.hero)
	g.seville_tick=24
	match r.hero:
		"joao":
			if k=="after_house":
				g.location="street"
				return g.act("go_home")
			if k=="after_talk":
				g.location="summons"
				return g.act("next")
			g.location="square"
			g._commissioned=true
			if k=="rom_church_dlg":return g.act("church")
			if k=="rom_tavern_gift":return g.act("inn") and g.act("tavern_gift")
			g._visited_mother=true
			g._tavern_gift=true
			g._departed=true
			g.tavern_seen=true
			g.crown.stage=6
			g.pursuit.stage=14
			var manor:=k=="joao-0-7-3-6"
			g.massawa.stage=G.Massawa.RETURN_AUDIENCE if manor else G.Massawa.COMPLETE
			return g.act("home" if manor else "tavern")
		"ernst":
			slot=3
			port=53
			g.chart.client=G.Ernst.AMSTERDAM
			g.voyage_experience.navigation=11
			g.voyage_experience.navigation_xp=120
			g.chart.fame=int(p[-1])
			g.ernst.stage=G.Ernst.WITH_PAULA+int(r.start[0])-2
			if k.contains("-94-"):
				port=94
				g.balance=5000
				g.chart.fame=40000
				g.ernst.stage=G.Ernst.ASK_YELLOW_SEA
				g.ernst.voyage_rng=0
			elif p[1]!="53":g.seville_tick=int(p[2])
		"otto":
			port=29
			if k!="otto-audience":g.balance=300
			if k=="otto-27-1-5":
				port=27
				g.otto.stage=G.Otto.CHALLENGE
			elif k=="otto-1-3-1":
				port=1
				slot=3
				g.otto.stage=G.Otto.PURSUER
		"ali":
			if k.begins_with("debt-"):
				slot=int(p[1])
				g.ali.stage=G.Ali.REPAY
				g.balance=int(p[2])
			elif k.begins_with("inn-"):
				slot=4
				g.ali.stage=G.Ali.SUBSCRIPTIONS
				g.balance=0
			elif k.begins_with("pietro-"):
				slot=3
				g.ali.stage=G.Ali.REPAY
				g.balance=20000
			elif k.begins_with("ali-"):
				port=13
				slot=8
				g.balance=int(p[-1])
				g.ali.stage=G.Ali.RAISE_FUNDS if g.balance in [5019999,5020000] else G.Ali.QUOTE
				if g.ali.stage==G.Ali.RAISE_FUNDS:g.ali.quotation=502
		"pietro":
			port=42
			g.balance=10000
			g.pietro.stage=G.Pietro.MEDAL_OFFER
	g.location=str(G.TOWN_IDS.find_key(port))
	return g.act("door_%d"%slot)

func _run()->void:
	var rows=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var ui:=Probe.new()
	root.add_child(ui)
	for r in rows:
		ui._completed_replays.clear()
		ui._pending_town_scene=""
		ui.turn={}
		ui.shown=0

		ui.game=G.new()
		var g:=ui.game
		var ok:=setup(g,r)
		ui._navigate("play")
		var cash:=[g.balance]
		var seen:=[]
		var scenes:=[]
		var last:=-1
		var last_page:=[]
		var audience:=false
		var idle:=0
		var pressed:=0
		for frame in 4200:
			await process_frame
			if cash[-1]!=g.balance:cash.append(g.balance)
			idle+=1
			if idle>1200:
				print("TIMEOUT ",r.key," ",ui.turn.get("id","")," ",ui.shown," ",last," ",ui._live_stage.current_beat if is_instance_valid(ui._live_stage) else "no stage")
				break
			if is_instance_valid(ui.port_ui) and ui.port_ui.is_cutscene_active():
				if ui.port_ui.is_cutscene_motion_busy():
					for down in [true,false]:
						var event:=InputEventKey.new()
						event.keycode=KEY_ENTER
						event.physical_keycode=KEY_ENTER
						event.pressed=down
						root.push_input(event,true)
					await process_frame
				elif is_instance_valid(ui._town_next) and ui._town_next.is_visible_in_tree() and not ui.port_ui.is_cutscene_motion_busy():
					ui._town_next.pressed.emit()
				continue
			var panel=ui._interior
			if not is_instance_valid(panel) or panel.view_mode!=ui.Interior.Mode.STORY:
				if frame>=8 and r.key=="otto-audience" and not audience and not seen.is_empty():
					audience=true
					ui._act("back")
					await process_frame
					ui._act("door_5")
					await process_frame
					continue
				if frame>=8:break
				continue
			if is_instance_valid(ui._live_stage) and ui._live_stage.is_motion_busy():
				ui._live_stage.skip_active_walk()
				continue
			if ui.shown==last or not panel._story_dialogue.is_visible_in_tree():continue
			var next=panel._story_page_next
			if is_instance_valid(next) and next.is_visible_in_tree() and not next.disabled:
				next.pressed.emit()
				continue
			var buttons:=panel.story_actions().find_children("*","BaseButton",true,false)
			var action:BaseButton
			for b in buttons:
				if b.is_visible_in_tree() and not b.disabled:
					action=b
					break
			if action==null:continue
			last=ui.shown
			idle=0
			var turn:=ui.turn
			var story=g.get(r.hero) if r.hero!="joao" else (g.massawa if g.massawa.scene!="" else g.nagasaki)
			var scene:String=story.scene if story.scene!="" else g.location
			if scenes.is_empty() or scenes[-1][0]!=scene:scenes.append([scene,[]])
			var ids:=[]
			if str(turn.get("id","")).is_valid_int():ids.append(int(turn.id))
			elif story.scene!="" and str(turn.get("text",""))!="" and last_page!=[scene,story.page]:
				last_page=[scene,story.page]
				var span:=[]
				match r.hero:
					"ernst":span=story.page_span()
					"otto":span=Player.page_span(story.STORY_MAP.data.scenes,story.scene,story.page)
					"joao":span=[int(story.script_message_id()),int(story.script_message_id())]
					_:span=story._message_span()
				if span.size()>=2:ids=range(int(span[0]),int(span[1])+1)
			if str(turn.get("text",""))!="":
				scenes[-1][1].append_array(ids)
				seen.append_array(ids)
			if r.hero=="joao" and r.key in ["after_house","after_talk","rom_church_dlg"] and action.text!="继续":break
			pressed+=1

			action.pressed.emit()
			for i in 3:await process_frame
		var cursor:=0
		# The contact pages come from the uninterrupted departure log.
		var expected:Array=r.expected
		if r.key=="otto-1-3-1":expected=expected.filter(func(id):return id<185)
		for m in expected:
			var pos:=seen.find(int(m),cursor)
			if pos<0:
				ok=false
				break
			cursor=pos+1
		ok=ok and idle<=1200 and pressed>0
		if r.key=="otto-audience":ok=ok and g.otto.stage==G.Otto.YARD
		if r.key=="otto-27-1-5":ok=ok and g.otto.challenged and g.otto.stage==G.Otto.APPOINTMENT
		if r.key=="otto-1-3-1":ok=ok and g.otto.stage==G.Otto.FIRST_BATTLE
		if r.key=="rom_tavern_gift":ok=ok and g.balance==1000
		if r.hero=="pietro":ok=ok and g.balance==8000 and g.inventory.has(G.Pietro.MEDAL_MAP)
		if r.key.begins_with("inn-"):ok=ok and g.ali.lodging_gift and g.balance==500
		if r.key.begins_with("pietro-offer"):ok=ok and g.ali.pietro_invested and g.balance==0
		if cash[-1]!=g.balance:cash.append(g.balance)
		if r.key=="otto-audience":ok=ok and g.balance==300
		if r.key=="otto-27-1-5":ok=ok and g.otto.due==g.otto.appointment_day(g)
		if r.hero=="ernst" and r.key.contains("-94-"):
			ok=ok and g.ernst.stage==G.Ernst.FIND_HOME and g.ernst.scene==""
		if r.hero=="ali":
			if r.key.begins_with("inn-"):ok=ok and g.ali.stage==G.Ali.SUBSCRIPTIONS
			if r.key.begins_with("pietro-offer"):ok=ok and (g.ali.debts&2)==2 and g.ali.stage==G.Ali.REPAY
			if r.key.ends_with("-5020000"):ok=ok and g.ali.stage==G.Ali.HOMECOMING and g.ali.quotation==502
			elif r.key=="ali-5019999":
				ok=ok and g.ali.stage==G.Ali.RAISE_FUNDS and g.ali.quotation==502
			elif r.key.begins_with("ali-"):
				ok=ok and g.ali.stage==G.Ali.RAISE_FUNDS and g.ali.quotation==mini(10000,500+floori(g.balance/10000.0))
		if r.hero=="pietro":ok=ok and g.pietro.stage==G.Pietro.FIND_MEDAL
		if r.key in ["ali-5019999","ali-5020000"]:
			ok=ok and cash==[int(r.key.split("-")[-1])] and g.ali.scene==""
			if r.get("exact",false):ok=ok and seen.size()==expected.size()
		if r.key.begins_with("debt-"):
			ok=ok and g.ali.scene=="" and g.ali.debts==int(r.debts) and g.ali.stage==G.Ali.REPAY
			ok=ok and g.ali.pietro_invested==(int(r.debts)==2)
			if cash.size()!=r.cash.size():ok=false
			else:
				for i in cash.size():
					if cash[i]!=int(r.cash[i]):ok=false
			ok=ok and seen.size()==expected.size()
		print("VISIT_CASH ",JSON.stringify([r.key,cash]))
		print("VISIT ",JSON.stringify([r.key,ok,pressed,g.location,g.balance,scenes,idle]))
		if not ok:failed+=1
		ui._navigate("title")
		await process_frame
	print("VISITS ",rows.size()," failed ",failed)
	quit(int(failed>0))
