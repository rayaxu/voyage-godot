extends "res://tests/merchant_raids_qa.gd"

func grant(g):
	var before = g.location
	g.location = "palace"
	g._set_piracy_fame(999)
	assert(not g._court_action("court_privateer"))
	g._set_piracy_fame(1000)
	assert(g._court_action("court_privateer") and g.has_privateer_permit(0))
	assert(not g._court_action("court_privateer"))
	g.location = before

func force_win(g):
	g.fleet_battle._enemy.crew=0
	g.fleet_battle._update_result()
	assert(g.act("fleet_finish"))
	assert(not g.act("fleet_finish"))

func battle_case(prefix: String,relation,war,kind,trade,home,foreign):
	var g=voyage(war)
	grant(g)
	var opponent:=Raids.FLAGS.find(prefix)
	if opponent!=0:g.diplomacy._change_relation(0,opponent,relation-g.diplomacy.relation(0,opponent))
	var row=find_target(g,prefix)
	assert(not row.is_empty(),prefix)
	var firm=row.id.trim_prefix("merchant/")
	var b=g.merchant_board
	var f=b.state.fleets[firm]
	b.state.partners[firm]=1
	var preview: String=Raids.describe(g,f).warning
	assert(preview.begins_with("持证·"+Raids.WRITS[kind].name),preview)
	assert(g.diplomacy.standing(0)==100 and g.economy.trade_fame==150)
	assert(g.contact_fleet(row.id,row.position))
	assert(b.state.engagement.writ==kind and b.state.partners[firm]==0 and Raids.heat(b,firm)==1)
	assert(g.diplomacy.standing(0)==100+mini(0,home) and g.economy.trade_fame==150-trade)
	if opponent!=0:assert(g.diplomacy.standing(opponent)==100-foreign)
	var amount=20+10*b.state.engagement.guards
	var altered=encode(g)
	altered.merchant_board.engagement.writ="war" if kind!="war" else "hostile"
	assert(not Game.new().restore(altered))
	g=resume(g)
	force_win(g)
	assert(g.diplomacy.standing(0)==100+home and g.economy.trade_fame==150-trade)
	assert(g.piracy_fame==1000+int(amount*(1.5 if home>0 else 1.0)))
	if war:
		assert(g.merchant_realm.state.contract.progress==10 and g.merchant_realm.shipping_points()==5)
		assert(g.merchant_realm._credit("shipping")!="" and g.merchant_realm.shipping_points()==0)
		assert(g.merchant_realm._credit("shipping")=="" and g.merchant_realm.state.contract.progress==15)
	g=resume(g)
	if prefix in ["ming","jp"]:
		assert(g.diplomacy.standing(opponent)==100-foreign)
		assert(g.merchant_board.state.overseas_standing.is_empty())
	print("PERMIT ",prefix," ",relation," ",kind," ",preview.replace("\n"," / ")," fame ",g.piracy_fame-1000)

func exceptions():
	for mode in ["foreign","pirate","defense","withdraw","legacy"]:
		var g=voyage()
		if mode=="foreign":g.inventory.append(Game.Outfitter.item(30).name)
		else: grant(g)
		if mode=="pirate":g.diplomacy.pirate_flag=true
		g.diplomacy._change_relation(0,1,-60)
		var row=find_target(g,"es")
		var id=row.id.trim_prefix("merchant/")
		if mode=="defense":g.merchant_board.state.incidents[id]={"heat":2,"until":90}
		assert(g.contact_fleet(row.id,row.position,8,0,mode=="defense"))
		var a=g.merchant_board.state.engagement
		var before=g.piracy_fame
		var amount=20+10*a.guards
		if mode=="legacy":
			var old=encode(g)
			old.merchant_board.erase("overseas_standing")
			old.merchant_board.engagement.erase("writ")
			var restored=Game.new()
			assert(restored.restore(old))
			g=restored
		else:
			assert(a.get("writ","")==("hostile" if mode=="withdraw" else ""))
			g=resume(g)
		if mode=="withdraw":
			g.fleet_battle._player.cell=Vector2i(0,12)
			assert(g.act("retreat") and g.act("fleet_finish"))
			assert(g.piracy_fame==before)
		else:
			force_win(g)
			assert(g.piracy_fame==before+amount)
		assert(g.economy.trade_fame==150 and g.diplomacy.standing(0)==100)
		assert(g.diplomacy.standing(1)==(100 if mode=="defense" else 92))
		print("EXCEPTION_OK ",mode)

func transitions():
	var g=voyage()
	grant(g)
	g.location="guild"
	g.seville_tick=20
	var r=g.merchant_realm
	assert(not r.hostile(1))
	assert(r.action(g,"war","atlantic")!="")
	assert(r.hostile(1) and Raids.policy(g,1,r.hostile(1)).writ=="war")
	assert(r.local_news(g)[0].contains("停火"))
	g._advance_bank_calendar(89)
	assert(r.hostile(1))
	g._advance_bank_calendar(1)
	assert(not r.hostile(1) and Raids.policy(g,1,false).writ=="friendly")
	assert(not r.can_accept(g,"atlantic"))
	g._advance_bank_calendar(90)
	assert(r.action(g,"aid","atlantic")!="" and not r.hostile(1))
	assert(r.action(g,"withdraw")!="")
	g._advance_bank_calendar(90)
	assert(r.action(g,"war","atlantic")!="")
	r.state.contract.progress=100
	assert(r.local_news(g)[0].contains("议和"))
	assert(r.action(g,"peace","funds")!="" and not r.hostile(1))
	assert(Raids.policy(g,1,false).writ=="friendly")
	print("WAR_AID_TRUCE_OK")

func unlicensed_cases():
	for args in [["pt",false,110,85,100],["es",false,150,100,92],["es",true,150,100,100],["ming",false,150,100,100],["jp",false,150,100,100]]:
		var g=voyage(args[1])
		var row=find_target(g,args[0])
		var f=g.merchant_board.state.fleets[row.id.trim_prefix("merchant/")]
		assert(Raids.describe(g,f).warning.begins_with("无证"))
		assert(g.contact_fleet(row.id,row.position))
		var base=20+10*g.merchant_board.state.engagement.guards
		g=resume(g)
		force_win(g)
		assert(g.economy.trade_fame==args[2] and g.diplomacy.standing(0)==args[3] and g.diplomacy.standing(1)==args[4])
		assert(g.piracy_fame==base)
		if args[0] in ["ming","jp"]:assert(g.diplomacy.standing(Raids.FLAGS.find(args[0]))==92)
		if args[1]:assert(g.merchant_realm.state.contract.progress==10)
		print("UNLICENSED ",args[0]," war=",args[1]," fame=",g.piracy_fame)

func flags_and_caps():
	var g=voyage()
	for country in range(6):
		g.diplomacy.allegiance=country
		g.inventory.clear()
		g.inventory.append(Game.Outfitter.item(29+(country+1)%6).name)
		assert(Raids.policy(g,country,false).writ=="")
		g.inventory.append(Game.Outfitter.item(29+country).name)
		assert(Raids.policy(g,country,false).writ=="home")
		assert(Raids.policy(g,(country+1)%6,true).writ=="war")
	g=voyage(true)
	grant(g)
	g.diplomacy.adjust_merchant_standing(0,99)
	g.diplomacy.adjust_merchant_standing(1,-98)
	g.merchant_realm.state.contract.progress=98
	assert(g.merchant_realm.shipping_points()==2)
	var row=find_target(g,"es")
	assert(g.contact_fleet(row.id,row.position))
	force_win(g)
	assert(g.diplomacy.standing(0)==200 and g.diplomacy.standing(1)==0)
	assert(g.merchant_realm.state.contract.progress==100 and g.merchant_realm.shipping_points()==0)
	assert(g.merchant_realm.has_peace())
	print("SIX_FLAGS_AND_CAPS_OK")

func panel_check():
	var g=voyage(true)
	grant(g)
	var row=find_target(g,"es")
	var view:=View.new()
	view.game=g
	view.page="play"
	var screen:=SubViewport.new()
	screen.size=Vector2i(960,540)
	screen.gui_embed_subwindows=true
	root.add_child(screen)
	screen.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	var sea=view.sea
	sea.set_physics_process(false)
	sea._ship=row.position
	sea._anchor_seconds=0.0
	sea.dialogue_paused=false
	sea.set_regular_fleet_day(g._sea_days,true)
	view._begin_regular_encounter(row.id)
	await process_frame
	await process_frame
	var text=view.find_child("MerchantConsequences",true,false)
	assert(text!=null and text.text.contains("持证·交战") and text.text.contains("战果+10"))
	print("PERMIT_UI ",view.size," parchment ",view.find_child("MDSeaOrders",true,false).size," text ",text.size," lines ",text.get_line_count())
	assert(text.get_line_count()<=2)
	var f=g.merchant_board.state.fleets[row.id.trim_prefix("merchant/")]
	for rel in [40,41,60]:
		g.merchant_realm.state.contract={}
		g.diplomacy._change_relation(0,1,rel-g.diplomacy.relation(0,1))
		g.merchant_board.state.incidents[f.id]={"heat":2,"until":90}
		text.text=Raids.describe(g,f).warning
		await process_frame
		assert(text.get_line_count()<=2 and text.text.contains("有追兵"))
	view._close_sea_commands()
	await process_frame
	view.game=voyage(true)
	grant(view.game)
	view._open_nation_info()
	await process_frame
	var info=view.find_child("Nation1",true,false)
	assert(info!=null and info.text.contains("西班牙·交战"))
	view._close_port_popup()
	screen.queue_free()
	await process_frame
	print("PERMIT_UI_OK")

func run():
	var sample=voyage()
	grant(sample)
	sample.diplomacy._change_relation(0,1,-60)
	play_to_settlement(sample,"es")
	assert(sample.diplomacy.standing(0)==103 and sample.piracy_fame==1030 and sample.economy.trade_fame==150)
	print("PLAYED_LICENSED_OK ",sample.last_receipt)
	battle_case("pt",100,false,"home",50,-20,0)
	battle_case("es",40,false,"hostile",0,3,8)
	battle_case("es",41,false,"neutral",10,-3,10)
	battle_case("es",59,false,"neutral",10,-3,10)
	battle_case("es",60,false,"friendly",30,-10,15)
	battle_case("es",85,true,"war",0,5,10)
	battle_case("ming",40,false,"hostile",0,3,8)
	battle_case("jp",60,false,"friendly",30,-10,15)
	exceptions()
	transitions()
	unlicensed_cases()
	flags_and_caps()
	await panel_check()
	print("MERCHANT_PERMIT_OK")
	quit()
