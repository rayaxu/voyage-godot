extends "res://tests/gamepad_qa.gd"

func foreign_palace() -> Game:
	var g := _fixture("seville_room",18)
	g.seville_slot=5
	g._departed=true
	g.court.rank=1
	return g

func _run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport=SubViewport.new()
	_viewport.size=Vector2i(960,540)
	_viewport.gui_embed_subwindows=true
	_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view=OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory="user://oath"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.md_ui.switch(true)
	await _settle()
	var g := foreign_palace()
	g.court.invitation=0
	_check(not g.act("court_asylum"),"summons blocks oath before accepting a commission")
	await _mount(g)
	await _finish_entry()
	var locked:=_view.find_child("PendingRoyalOrder",true,false) as Button
	_check(locked!=null and locked.disabled,"locked asylum is still on the menu")
	g.court.invitation=-1
	for kind in ["cargo","letter","treaty","alliance","naval","treasure","discovery"]:
		g.court.commission={"kind":kind,"nation":0}
		_check(not g._court_can_request_asylum(1),kind+" pending")
	g.court.commission={}
	_check(g._court_can_request_asylum(1),"petition opens after reporting")
	g=foreign_palace()
	g.court.rank=0
	_check(not g.act("court_asylum"),"commoner refused")
	g.diplomacy.pirate_flag=true
	_check(g.act("court_asylum"),"pirate admitted")
	for pair in [[29,20],[30,80],[31,90],[100,100],[200,199]]:
		g = foreign_palace()
		g.diplomacy._standing[0] = pair[0]
		g.diplomacy._standing[1] = pair[1]
		g.diplomacy._royal_gold[1] = 10
		g.diplomacy._royal_ship_stock[1] = 1
		g.diplomacy._royal_ship_models[1] = 1
		for nation in [0,1]:
			for tax in [true,false]:g.inventory.append(g.Outfitter.permit(nation,tax).name)
		var held = g.inventory.duplicate()
		# Low standing affects the door guard. The fixture is already past him.
		for action in ["court_asylum","court_asylum_oath","court_asylum_warning","court_asylum_confirm"]:
			_check(g.act(action) and g.country_id==0,"no early commit "+action)
			var d:=Game.Diplomacy.new()
			_check(d.restore(g.diplomacy.save_state()) and d.asylum_stage==g.diplomacy.asylum_stage,"resume "+action)
		_check(g.act("court_asylum_enter") and g.country_id==1 and g.fleet_flag()==1,"new allegiance")
		_check(g.inventory==held and g.court.rank==1,"existing rank and papers")
		_check(g.diplomacy.standing(0)==(pair[0]-30 if pair[0]>=30 else pair[0]) and g.diplomacy.standing(1)==clampi(pair[1]+10,100,200),"standing "+str(pair))
		_check(g.diplomacy._royal_gold[1]==0 and g.diplomacy._royal_ship_stock[1]==0 and g.diplomacy._royal_ship_models[1]==0,"royal aid cleared")
		_check(not g.act("court_asylum_enter") and not g.act("court_asylum"),"no duplicate pledge")
	g=foreign_palace()
	await _mount(g)
	await _finish_entry()
	for stop in [1,3,4]:
		_view._act("court_asylum")
		await _settle()
		if g.diplomacy.asylum_stage!=1:
			_check(false,"oath not opened")
			break
		await _shot("oath")
		for i in range(1,stop):
			await _press_pad(JOY_BUTTON_B)
			if i==1:await _shot("warning")
			if i==2:await _shot("recheck")
			if i==3:await _shot("approval")
		_check(g.country_id==0 and g.diplomacy.asylum_stage==stop,"before page "+str(stop))
		if stop<4:
			await _press_pad(JOY_BUTTON_A)
			_check(g.country_id==0 and g.diplomacy.asylum_stage==0 and g.diplomacy.standing(0)==100,"cancel page "+str(stop))
		else:
			await _press_pad(JOY_BUTTON_B)
			_check(g.country_id==1 and g.diplomacy.asylum_stage==0,"confirm by pad")
	var u:=Game.new()
	u.start_east("urano")
	_check(u.country_id==Game.Court.JAPAN,"Japanese start")
	u.east.step=6
	u.leave_japanese_service()
	_check(u.stateless() and u.japan_warrant() and u.fleet_flag()!=Game.Diplomacy.PIRATE_FLAG,"stateless not pirate")
	_check(u.admiral_status().allegiance=="无国籍" and u.diplomacy.relation(u.fleet_flag(),1)==50,"neutral dossier")
	_check(not u._court_can_enter(8) and u._court_can_enter(1),"warrant blocks return only")
	u.location="seville_room"
	u.seville_slot=5
	u.seville_tick=18
	for action in ["court_asylum","court_asylum_oath","court_asylum_warning","court_asylum_confirm","court_asylum_enter"]:
		_check(u.act(action),"Urano "+action)
	_check(u.japan_warrant() and not u.stateless() and u.country_id==1,"adoption preserves pursuit")
	await _finish()
