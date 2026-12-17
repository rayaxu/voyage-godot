extends SceneTree
# Re-enter each branch from controlled game state. Only follow commands belonging
# to that event, without splicing separate playthroughs or searching by page.
const G:=preload("res://joao_opening.gd")
const View:=preload("res://opening_view.gd")
const Player:=preload("res://story_player.gd")
var failures:=0
var key:=""
var seen:=[]
var reloads:=0
func check(ok:bool, why:String)->void:
	if not ok:
		failures+=1
		print("FAIL ",key," ",why)

func span(part:Array)->void:
	if part.size()<2:
		check(false,"missing page mapping")
		return
	seen.append_array(range(int(part[0]),int(part[1])+1))

func resume(s)->void:
	var text:String=s.text()
	var saved=JSON.parse_string(JSON.stringify(s.save_state()))
	check(s.restore(saved) and s.text()==text and text!="","page restore "+s.scene)
	reloads+=1

func turns(view)->void:
	var scene:Dictionary=view._room_dialogue_scene()
	for turn in view._story_turns(scene):
		if turn.has("id") and str(turn.id).is_valid_int() and str(turn.text)!="":
			seen.append(int(turn.id))

func joao(g)->void:
	var view:=View.new()
	view.game=g
	g.seville_tick=24
	if key=="after_house":
		g.location="manor"
		turns(view)
	elif key=="after_talk":
		g.location="inn_intro"
		turns(view)
		check(g.act("next") and g.location=="street","street transition")
		check(g.narrative_text()==G.JoaoDialogue.text("opening","street",0,"",g.player_names),"street text")
	elif key=="j_store":
		g.location="shop"
		g._commissioned=true
		check(g.narrative_text()==G.JoaoDialogue.text("opening","shop_rapier",0,"",g.player_names),"rapier narrative")
		span(G.JoaoDialogue._page_span("opening","shop_rapier",0))
		check(g.act("get_rapier") and g.inventory.has("刺剑") and not g._may_claim_rapier(),"one rapier")
	elif key=="rom_church_dlg":
		g._commissioned=true
		g.location="church"
		turns(view)
	elif key=="rom_tavern_gift":
		g._commissioned=true
		g.location="inn"
		var cash:int=g.balance
		check(g.act("tavern_gift"),"begin farewell")
		for i in 36:
			if g.farewell_page<0:break
			turns(view)
			if not g.act("farewell_next"):break
		check(g._tavern_gift and g.balance==cash+1000,"farewell gift")
	else:
		g._commissioned=true
		g._visited_mother=true
		g._tavern_gift=true
		g._departed=true
		g.tavern_seen=true
		g.crown.stage=6
		g.pursuit.stage=14
		g.location="square"
		var manor:=key=="joao-0-7-3-6"
		g.massawa.stage=G.Massawa.RETURN_AUDIENCE if manor else G.Massawa.COMPLETE
		check(g.act("home" if manor else "tavern"),"door")
		var s=g.massawa if manor else g.nagasaki
		var stage:int=s.stage
		for i in 10:
			if s.scene=="":break
			resume(s)
			seen.append(int(s.script_message_id()))
			if not g.act(s.actions()[0].id):break
		check(s.scene=="" and s.stage==stage,"quiet return")
	if view.music is Node and not view.music.get_parent():view.music.free()
	view.free()

func otto(g)->void:
	g.start_otto()
	var o=g.otto
	if key=="otto-audience":
		var view:=View.new()
		view.game=g
		g.location+="_room"
		g.seville_slot=1
		turns(view)
		if view.music is Node and not view.music.get_parent():view.music.free()
		view.free()
		o.enter(29,5,g)
	elif key=="otto-27-1-5":
		o.stage=G.Otto.CHALLENGE
		o.enter(27,1,g)
	elif key=="otto-1-3-1":
		o.stage=G.Otto.PURSUER
		o.enter(1,3,g)
	else:
		check(false,"unexpected Otto case")
		return
	for i in 88:
		if o.scene=="":
			if o.stage==G.Otto.FIRST_BATTLE and o.battle==null:
				o.departure(1,g)
				check(o.engage(g,o.target,6),"contact")
			else:break
		resume(o)
		span(Player.page_span(o.STORY_MAP.data.scenes,o.scene,o.page))
		o.advance(o.actions(g.balance)[0].id,g)
	if key=="otto-audience":check(o.stage==G.Otto.YARD,"commission")
	if key=="otto-27-1-5":check(o.challenged and o.stage==G.Otto.APPOINTMENT,"appointment")
	if key=="otto-1-3-1":check(o.battle!=null and o.stage==G.Otto.FIRST_BATTLE,"pursuit")

func ali(g)->void:
	g.start_ali()
	var a=g.ali
	if key.begins_with("inn-"):
		a.stage=G.Ali.SUBSCRIPTIONS
		g.balance=0
		a.enter(2,4,g)
	elif key.begins_with("opening-"):
		a.enter(2,1,g)
	elif key.begins_with("pietro-"):
		a.stage=G.Ali.REPAY
		g.balance=20000
		a.enter(2,3,g)
	else:
		g.balance=int(key.split("-")[-1])
		a.stage=G.Ali.RAISE_FUNDS if g.balance==5020000 else G.Ali.QUOTE
		if a.stage==G.Ali.RAISE_FUNDS:a.quotation=502
		a.enter(13,8,g)
	for i in 52:
		if a.scene=="":break
		resume(a)
		span(a._message_span())
		a.advance(a.actions()[0].id,g)
	check(a.scene=="","scene end")
	if key.begins_with("inn-"):check(a.lodging_gift and g.balance==500 and not g.inventory.has("猫"),"inn reward")
	elif key.begins_with("opening-"):check(a.stage==G.Ali.REPAIRS,"opening")
	elif key.begins_with("pietro-"):check(a.pietro_invested and g.balance==0 and a.debts==2,"investment")
	elif g.balance==5020000:check(a.stage==G.Ali.HOMECOMING,"gift")
	else:check(a.stage==G.Ali.RAISE_FUNDS and a.quotation==mini(10000,500+int(g.balance/10000)),"quote")

func ernst(g,initial:Array,final_phase:Array)->void:
	var e=g.ernst
	var args:=key.split("-")
	var river:=key.contains("-94-")
	if river:
		e.stage=G.Ernst.ASK_YELLOW_SEA
		e.voyage_rng=0
		e.enter(94,3,40000)
	else:
		e.stage=G.Ernst.WITH_PAULA+int(initial[0])-2
		var tick:=24 if args[1]=="53" else int(args[2])
		e.enter(53,3,int(args[-1]),true,G.Ernst.event_seed(Vector3i(1522,5,17),tick,11,120))
	var before:int=e.stage
	for i in 40:
		if e.scene=="":break
		resume(e)
		span(e.page_span())
		e.advance("ernst_next")
	check(e.scene=="" and e.stage==(G.Ernst.FIND_HOME if river else before+int(initial!=final_phase)),"pier transition")

func pietro(g)->void:
	g.start_pietro()
	g.balance=10000
	var p=g.pietro
	p.stage=G.Pietro.MEDAL_OFFER
	p.enter(42,1,g)
	for i in 42:
		if p.scene=="":break
		resume(p)
		span(p._message_span())
		if not g.act(p.actions()[0].id):break
	check(p.stage==G.Pietro.FIND_MEDAL and g.balance==8000 and g.inventory.has(G.Pietro.MEDAL_MAP),"map sale")

func _initialize()->void:
	var rows=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var passed:=0
	for row in rows:
		key=row.key
		seen=[]
		var prev:=failures
		var g:=G.new()
		match row.hero:
			"ali":ali(g)
			"otto":otto(g)
			"joao":joao(g)
			"pietro":pietro(g)
			"ernst":ernst(g,row.start,row.finish)
		var cursor:=0
		for m in row.expected:
			var pos:=seen.find(int(m),cursor)
			if pos<0:
				check(false,"missing %d in "%m+str(seen))
				break
			cursor=pos+1
		passed+=int(prev==failures)
		print("GAP ",JSON.stringify([row.hero,key,prev==failures,seen]))
	print("Matched ",passed,"/",rows.size()," reloads ",reloads," failures ",failures)
	quit(int(failures>0 or rows.size()!=57))
