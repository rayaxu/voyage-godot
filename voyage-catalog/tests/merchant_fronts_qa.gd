extends "res://tests/merchant_war_qa.gd"

func desk(g,p:int):
	g._active_visit={}
	g.seville_tick=20
	g.seville_slot=6 if p else -1
	g.location=str(Game.TOWN_IDS.find_key(p))+"_room" if p else "guild"
	assert(g.current_port_id()==p and g._can_use_merchant_counter(6),"no guild at "+str(p))

func start_war(g,issuer:=0,enemy:=1,z:=0):
	relation(g,issuer,enemy,9)
	W.sync(g,g._bank_elapsed_days,{W.key(issuer,enemy):z})
	return g.merchant_realm.Fronts.key(issuer,g.merchant_board.state.world.wars[W.key(issuer,enemy)])

func orders():
	var g=voyage()
	var r=g.merchant_realm
	desk(g,0)
	var id=start_war(g)
	assert(r.offers(g).size()==4 and r.can_accept(g,id))
	assert(r.action(g,"aid",id)!="" and not r.hostile(1))
	assert(r.action(g,"war","atlantic")=="")
	var a=r.state.contract
	assert(r.action(g,"task","escort")!="")
	g=resume(g)
	r=g.merchant_realm
	var old=int(a.station)
	assert(g.economy.wartime_transfer(old,1))
	W.sync(g,g._bank_elapsed_days)
	var port=int(r.state.contract.station)
	assert(port!=old and not g.realm_port_blocked(port))
	desk(g,old)
	assert(r.action(g,"deliver")=="")
	g.balance=10000
	g._set_ship_supply(0,"food",40*g.SUPPLY_SCALE)
	for i in 2:
		desk(g,port)
		var before=Vector2i(r.state.contract.progress,r.state.contract.trust)
		var estimate=r.reward_preview("escort")
		assert(estimate==[Vector2i(20,10),Vector2i(10,5)][i])
		assert(r.action(g,"deliver")!="")
		assert(Vector2i(r.state.contract.progress,r.state.contract.trust)==before+estimate)
		assert(r.action(g,"deliver")=="")
		assert(r.action(g,"task","docket")!="")
		desk(g,0)
		assert(r.action(g,"deliver")!="")
		if i==0:assert(r.action(g,"task","escort")!="")
	assert(not r.has_peace())
	for i in 2:
		desk(g,port)
		assert(r.action(g,"task","exchange")!="")
		desk(g,0)
		assert(r.action(g,"deliver")!="")
	assert(not r.has_peace() and r.state.contract.progress==67)
	assert(g.balance==6400)
	assert(r.action(g,"task","grain")!="")
	desk(g,port)
	assert(r.action(g,"deliver")=="")
	g._change_manifest(g.ship_manifest(0),r.GRAIN,12)
	assert(r.action(g,"deliver")!="" and r.has_peace() and g.merchant_stock(r.GRAIN)==0)
	assert(r.action(g,"peace","funds")=="")
	relation(g,0,1,49)
	var pay=g.monthly_wages()
	tick(g)
	assert(r.state.contract.is_empty() and r.state.discount and g.balance==6400-pay)
	print("AID_ROUTING_OK")

func treaty():
	var g=voyage()
	var r=g.merchant_realm
	var id=start_war(g)
	desk(g,0)
	assert(r.action(g,"war",id)!="" and r.hostile(1))
	assert(g.realm_port_blocked(1) and r.military_enemy("md-10"))
	assert(r.victory("md-10")!="" and r.victory("md-10")=="")
	assert(r._credit("shipping")!="")
	assert(r.action(g,"task","escort")!="")
	g._set_ship_supply(0,"food",40*g.SUPPLY_SCALE)
	desk(g,r.state.contract.station)
	assert(r.action(g,"deliver")!="")
	assert(r.action(g,"task","docket")!="")
	desk(g,0)
	assert(r.action(g,"deliver")!="")
	assert(r.has_peace())
	g=resume(g)
	r=g.merchant_realm
	var before=g.balance
	assert(r.action(g,"peace","funds")!="")
	assert(g.balance==before+3000 and not g.realm_port_blocked(1))
	assert(not W.fighting(g.merchant_board,0,1) and g.diplomacy.relation(0,1)==50)
	assert(r.action(g,"peace","funds")=="" and r.state.contract.is_empty())
	assert(not r.can_accept(g,id) and not r.can_accept(g,"atlantic"))
	g=resume(g)
	assert(not W.fighting(g.merchant_board,0,1))
	print("PLAYER_TREATY_OK")

func boundaries():
	for issuer in 6:
		var g=voyage()
		g.diplomacy.allegiance=issuer
		var enemy=(issuer+1)%6
		var r=g.merchant_realm
		var id=start_war(g,issuer,enemy,issuer)
		var port=r.Court.CAPITALS.find_key(issuer)
		desk(g,port)
		assert(r.action(g,"war",id)!="" and r.hostile(enemy))
		var bad=encode(g)
		bad.merchant_realm.contract.station=port
		assert(not Game.new().restore(bad))
		bad=encode(g)
		bad.merchant_realm.contract.id=id+"1"
		assert(not Game.new().restore(bad))
		g=resume(g)
		r=g.merchant_realm
		if issuer%2==0:
			relation(g,issuer,enemy,49)
			tick(g)
			assert(not W.fighting(g.merchant_board,issuer,enemy))
		else:
			assert(r.action(g,"withdraw")!="" and W.fighting(g.merchant_board,issuer,enemy))
		assert(r.state.contract.is_empty() and not r.hostile(enemy))
		assert(resume(g).merchant_realm.state.cooldown.has(str(enemy)))
	print("SIX_NATIONS_AND_SAVES_OK")

func shipping():
	var g=voyage()
	var r=g.merchant_realm
	var id=start_war(g)
	desk(g,0)
	assert(r.action(g,"war",id)!="")
	r.state.charter=0
	r.state.order={"source":1,"days_left":60}
	relation(g,0,1,49)
	var until=g.merchant_board._next_month(g,g._bank_elapsed_days)-g._bank_elapsed_days
	g._advance_bank_calendar(until+3)
	assert(r.state.order.days_left==57 and not r.hostile(1),"no retroactive construction during blockade")
	var h=voyage()
	var s=h.merchant_realm
	var other=start_war(h)
	desk(h,s.offers(h)[other].ports[1])
	assert(s.action(h,"aid",other)!="")
	h.diplomacy.allegiance=1
	s.Fronts.refresh(h,h._bank_elapsed_days)
	assert(s.state.contract.is_empty() and W.fighting(h.merchant_board,0,1))
	print("BLOCKADE_AND_ALLEGIANCE_OK")

func panel():
	var g=voyage()
	var id=start_war(g)
	desk(g,0)
	var view:=View.new()
	view.game=g
	view.page="play"
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view._open_realm_commissions()
	await process_frame
	# One front is shown at a time. Check every target before signing.
	var offers=g.merchant_realm.offers(g)
	var eligible:=0
	for key in offers:
		var tabs=view._port_popup.find_child("ReadingTabs",true,false)
		assert(tabs.get_child_count()==offers.size())
		tabs.get_child(offers.keys().find(key)).pressed.emit()
		await process_frame
		var nation=Game.Court.COUNTRY_NAMES[int(offers[key].enemy)]
		var labels=view._port_popup.find_children("*","Label",true,false)
		assert(labels.any(func(x):return x.text.contains("交战目标 · "+nation)))
		if not g.merchant_realm.can_accept(g,key):continue
		var choices=view._port_popup.find_children("*","Button",true,false)
		assert(choices.any(func(x):return x.text=="参战对抗"+nation+" · 预览影响"))
		eligible+=1
	assert(eligible>=2)
	view._port_popup.find_child("ReadingTabs",true,false).get_child(offers.keys().find(id)).pressed.emit()
	await process_frame
	var enemy=Game.Court.COUNTRY_NAMES[int(offers[id].enemy)]
	var buttons=view._port_popup.find_children("*","Button",true,false)
	var preview=buttons.filter(func(x):return x.text=="参战对抗"+enemy+" · 预览影响")
	assert(preview.size()==1 and g.merchant_realm.state.contract.is_empty())
	preview[0].pressed.emit()
	await process_frame
	assert(view._port_popup.name=="MerchantRealmWarPreview")
	buttons=view._port_popup.find_children("*","Button",true,false)
	assert(g.merchant_realm.state.contract.is_empty())
	buttons.filter(func(x):return x.text=="确认参战 · 对抗"+enemy)[0].pressed.emit()
	await process_frame
	assert(g.merchant_realm.state.contract.id==id)
	view._close_port_popup()
	view.queue_free()
	await process_frame
	print("WAR_PANEL_OK")

func cycle():
	var g=voyage()
	var signed=0
	var closed=0
	var monthly=0
	for i in 60:
		var r=g.merchant_realm
		if r.state.contract.is_empty():
			for id in r.Fronts.offers(g):
				desk(g,0)
				if not r.can_accept(g,id):continue
				assert(r.action(g,"aid" if signed%2==0 else "war",id)!="")
				signed+=1
				break
		var on=not r.state.contract.is_empty()
		if on:monthly+=1
		tick(g)
		if on and r.state.contract.is_empty():closed+=1
		var other=resume(g)
		assert(other.merchant_realm.state==g.merchant_realm.state,"monthly contract state "+str(i))
		g=other
	print("NATURAL_FRONT_CYCLE_60 signed=",signed," ended=",closed," participating_months=",monthly)
	assert(signed>0 and closed>0)

func run():
	orders()
	treaty()
	boundaries()
	shipping()
	cycle()
	await panel()
	print("FRONTS_OK")
	quit()
