extends SceneTree
const Game=preload("res://joao_opening.gd")
const View=preload("res://opening_view.gd")
const Traffic=preload("res://merchant_traffic.gd")
const Raids=preload("res://merchant_raids.gd")
var traffic:=Traffic.new()

func _initialize():
	run.call_deferred()

func voyage(war:=false):
	var game:=Game.new()
	game.sailing_weather.seed=1
	for action in ["next","next","go_home","accept","yard","take_ship","back","church","recruit","back","pier","sail","confirm_sail"]:
		assert(game.act(action),action)
	game.seville_tick=18
	game.economy.open_overseas()
	game.market_rates.open_overseas()
	game.discoveries.overseas_enabled=true
	game.merchant_board.bind_market(game.economy,game.market_rates)
	game.merchant_board.start(game._bank_elapsed_days)
	if war:
		var day:=game._bank_elapsed_days
		game.merchant_realm.state.contract={"id":"atlantic","mode":"war","day":day,"deadline":day+90,"progress":0,"trust":0,"counts":{},"victories":[],"task":""}
	game.economy.trade_fame=150
	return game

func find_target(g,prefix):
	for row in traffic.movements(g):
		if row.id.begins_with("merchant/"+prefix) and row.encounterable:return row
	return {}

func encode(game):
	return JSON.parse_string(JSON.stringify(game.to_save()))

func resume(game):
	var other:=Game.new()
	assert(other.restore(encode(game)),"save round trip")
	return other

func play_to_settlement(game=null, prefix: String="pt"):
	if game==null: game=voyage()
	game._fleet_class="md_ship_10"
	game._sailors=160
	game._fleet_guns=45
	game._fleet_ammo=40
	var target=find_target(game,prefix)
	assert(game.contact_fleet(target.id,target.position))
	var moves:=0
	var battle=game.fleet_battle
	while battle.snapshot().result=="" and moves<120:
		var actions=battle.actions()
		var action: String=actions[0].id
		var distance:=INF
		for option in actions:
			if option.id in ["board_0","decline_challenge"]:
				action=option.id
				break
			if option.has("cell"):
				var gap:float=Vector2(option.cell).distance_to(Vector2(battle.snapshot().enemy.cell))
				if gap<distance:
					action=option.id
					distance=gap
		assert(game.act(action),action)
		moves+=1
	print("PLAYED ",moves," inputs ",battle.snapshot().result)
	assert(battle.snapshot().result=="win")
	assert(game.act("fleet_finish"))
	assert(game.fleet_battle==null and game.merchant_board.state.engagement.is_empty())
	assert(not game.act("fleet_finish"))

func run():
	play_to_settlement()
	var g=voyage()
	var b=g.merchant_board
	var old=encode(g)
	old.merchant_board.erase("incidents")
	old.merchant_board.erase("engagement")
	for x in old.merchant_board.fleets.values():
		x.erase("freight")
		x.erase("engaged")
	var legacy=Game.new()
	assert(legacy.restore(old))
	assert(not find_target(legacy,"pt").is_empty())
	var pools={}
	for row in traffic.movements(g):
		var f=b.state.fleets[row.id.trim_prefix("merchant/")]
		var goods=f.freight.good
		if goods>=0:assert(g.market_rates.price(f.source,goods,true,g.economy.port_state(f.source).commerce,false)>0)
		pools[f.id]=true
	print("MANIFEST_OK ",pools.size())
	var target=find_target(g,"pt")
	var id=target.id.trim_prefix("merchant/")
	var voyage_data=b.state.fleets[id].duplicate(true)
	assert(not g.contact_fleet(target.id,target.position+Vector2(3,0)))
	assert(not g.contact_fleet("convoy/fake",target.position))
	assert(not g.contact_fleet(target.id,target.position,8,0,true))
	assert(g.contact_fleet(target.id,target.position))
	assert(g.diplomacy.standing(0)==85 and g.economy.trade_fame==110)
	var forged=encode(g)
	forged.fleet_battle.enemy.id="wrong"
	assert(not Game.new().restore(forged))
	g=resume(g)
	var old_cash=g.balance
	g.fleet_battle._enemy.crew=0
	g.fleet_battle._update_result()
	g=resume(g)
	assert(g.act("fleet_finish"))
	assert(g.balance==old_cash+voyage_data.freight.purse and g.fleet_prizes.size()==1)
	assert(g.cargo_count()<=24 and not g.contact_fleet(target.id,target.position))
	assert(g.fleet_battle==null and g.merchant_board.state.engagement.is_empty())
	print("CAPTURE_OK ",g.last_receipt)
	g=resume(g)
	g._advance_bank_calendar(int(voyage_data.due))
	assert(g.merchant_board.state.fleets[id].trips==0)
	assert(not g.merchant_board.state.fleets[id].has("zone"))
	print("CANCEL_DELIVERY_OK")
	var war=voyage(true)
	var enemy=find_target(war,"es")
	assert(not enemy.is_empty())
	assert(war.contact_fleet(enemy.id,enemy.position))
	assert(war.merchant_board.state.engagement.guards>0)
	war.fleet_battle._enemy.hull=0
	war.fleet_battle._update_result()
	assert(war.act("fleet_finish"))
	assert(war.diplomacy.standing(1)==100 and war.merchant_realm.state.contract.progress==10)
	war=resume(war)
	assert(war.merchant_realm._credit("shipping")!="")
	assert(war.merchant_realm._credit("shipping")=="" and war.merchant_realm.state.contract.progress==15)
	print("WAR_OK ",war.merchant_realm.state.contract.progress)
	var back=voyage()
	var outbound=find_target(back,"es")
	var firm=outbound.id.trim_prefix("merchant/")
	var f=back.merchant_board.state.fleets[firm]
	back._advance_bank_calendar(f.due)
	var inbound=find_target(back,firm)
	assert(f.paid and f.trips==1 and back.contact_fleet(inbound.id,inbound.position))
	back.fleet_battle._enemy.crew=0
	back.fleet_battle._update_result()
	assert(back.act("fleet_finish"))
	assert(back.cargo_count()==0 and back.merchant_board.state.fleets[firm].trips==1)
	assert(back.diplomacy.standing(1)==92)
	print("RETURN_LEG_OK")
	var defender=voyage()
	defender.merchant_board.state.incidents[id]={"heat":2,"until":90}
	assert(defender.contact_fleet(target.id,target.position,8,0,true))
	assert(defender.diplomacy.standing(0)==100 and defender.economy.trade_fame==150)
	assert(Raids.heat(defender.merchant_board,id)==0)
	defender=resume(defender)
	defender.fleet_battle._player.cell=Vector2i(0,12)
	assert(defender.act("retreat"))
	assert(defender.act("fleet_finish"))
	assert(not defender.contact_fleet(target.id,target.position))
	assert(not find_target(resume(defender),id).has("id"))
	print("REPRISAL_RETREAT_OK")
	var late=voyage()
	late.merchant_board.state.incidents[id]={"heat":3,"until":90}
	var established=late.merchant_board.state.fleets[id]
	established.trips=14
	var force:=Raids.strength(late,established)
	assert(force.guards==3 and force.traders>=5)
	var victim=late.merchant_board.state.fleets[id]
	assert(late.contact_fleet(target.id,target.position))
	late=resume(late)
	late.fleet_battle._player.crew=0
	late.fleet_battle._update_result()
	assert(late.act("fleet_finish") and late.fleet_defeated)
	assert(late.merchant_board.state.fleets[id].trips==victim.trips and late.fleet_prizes.is_empty())
	print("ARMED_ESCORTS_AND_DEFEAT_OK")
	var ui=voyage()
	var item_id:int=ui.MARKET_DATA.data.names.size()-1
	assert(ui._load_goods(item_id,1))
	var view:=View.new()
	view.game=ui
	view.page="play"
	root.add_child(view)
	await process_frame
	var sea=view.sea
	sea.set_physics_process(false)
	sea._ship=target.position
	sea._anchor_seconds=0.0
	sea.dialogue_paused=false
	sea.set_regular_fleet_day(ui._sea_days,true)
	assert(sea.merchant_targets().any(func(r):return r.id==target.id and not r.actions.is_empty()))
	assert(view._sea_command_snapshot().cargo_names[str(item_id)]==ui.MARKET_DATA.data.names[item_id])
	assert(view._open_command_overlay())
	await process_frame
	var fight=view._command_overlay.find_child("fight",true,false)
	assert(fight!=null)
	fight.pressed.emit()
	await process_frame
	var attack=view._command_grid.get_child(0)
	assert(attack.text=="攻击")
	attack.pressed.emit()
	await process_frame
	assert(view.find_child("MDSeaOrders",true,false)!=null and view.find_child("SeaCommandGrid",true,false)==null)
	view._close_sea_commands()
	await process_frame
	assert(not sea.dialogue_paused)
	for page in ["lookout","survey","signal","fleets","port_travel","formation","items","rest","rations"]:
		view._open_sea_commands(page)
		await process_frame
		assert(view._sea_commands_panel.classic)
		view._close_sea_commands()
		await process_frame
	print("MD_CROSS_AND_ORDERS_OK")
	view._begin_regular_encounter(target.id)
	await process_frame
	var button=view.find_child("AttackFleet",true,false)
	assert(button!=null and button.text=="确认攻击商船")
	assert(view.find_child("MerchantConsequences",true,false).size.y>=40)
	button.pressed.emit()
	await process_frame
	assert(ui.fleet_battle!=null and not ui.merchant_board.state.engagement.is_empty())
	assert(view.find_child("FleetBattle",true,false)!=null)
	view.queue_free()
	await process_frame
	print("ATTACK_PANEL_OK")
	quit()
