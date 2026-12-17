extends SceneTree
const Game = preload("res://joao_opening.gd")
const View = preload("res://opening_view.gd")
func _initialize():
	run.call_deferred()

func visit(game,p:int,slot:int):
	game._active_visit={}
	game.seville_tick=18
	game.seville_slot=slot if p else -1
	game.location=str(Game.TOWN_IDS.find_key(p))+"_room" if p else {6:"guild",1:"inn",0:"market",2:"yard"}[slot]
	assert(game.current_port_id()==p and game._open_facility_slot()==slot,"port "+str(p))

func run():
	var game=Game.new()
	game.location="square"
	game.seville_tick=18
	game._forced_entry_cost_ticks=1
	game._commissioned=true
	game._ship=true
	game._enrico=true
	game._tavern_gift=true
	game._visited_mother=true
	game._sailors=20
	game._water_tenths=100
	game._food_tenths=100
	game.balance=150000
	assert(game.act("guild"))
	var legacy=game.to_save()
	legacy.erase("merchant_board")
	assert(Game.new().restore(legacy))
	assert(game.company_action("register"))
	game._departed=true
	game.discoveries.japan_unlocked=true
	game.discoveries.changan_locked=false
	var convoy=game.trade_convoys
	var possible=0
	for port in range(130,146):
		visit(game,port,6)
		var routes=convoy.routes(game)
		assert(not routes.is_empty(),"no routes "+str(port))
		possible+=routes.size()
	print("CONVOY_LINKS ",possible)
	visit(game,130,6)
	var board=game.merchant_board
	var who="guild_ming_1_1"
	board.state.invitations[who]=true
	board.state.fleets.clear()
	visit(game,130,1)
	assert(game.company_action("hire",who))
	visit(game,130,6)
	assert(game.receive_prize({"id": "escort", "type": "caravela_latina", "name": "远星号", "cell": [1, 1],
		"hull": 22, "hull_max": 24, "crew": 5, "crew_max": 40, "guns": 2, "ammo": 3, "movement": 3,
		"cargo": {}, "water_tenths": 100, "food_tenths": 100}))
	game._set_escort_crew(game.fleet_prizes[0],5)
	var id=game.fleet_prizes[0].id
	var target=-1
	for proposal in convoy.routes(game):
		if proposal.port>=130 and not convoy.preview(game,id,proposal.port,6000).is_empty():
			target=proposal.port
			break
	assert(target>=130,"no profitable partner")
	assert(convoy.dispatch(game,id,who,target,6000).is_empty())
	game._advance_bank_calendar(2)
	assert(not convoy.movements().is_empty())
	var restored=Game.new()
	assert(restored.restore(JSON.parse_string(JSON.stringify(game.to_save()))),"company commander restore")
	assert(restored.trade_convoys.owns_officer(who))
	var realm=restored.merchant_realm
	restored.economy.trade_fame=300
	visit(restored,130,2)
	assert(realm.action(restored,"charter")!="")
	visit(restored,136,2)
	restored.shipyard_menu_snapshot()
	assert(realm.state.yards.has("136"))
	realm.depart(136)
	restored.location="sea"
	restored.seville_slot=-1
	assert(restored.dock_foreign("port_130"))
	visit(restored,130,2)
	var model=realm.Yard.campaign_models(136)[0]
	assert(realm.action(restored,"order",model,136)!="","order")
	var next=Game.new()
	assert(next.restore(JSON.parse_string(JSON.stringify(restored.to_save()))))
	next._advance_bank_calendar(100)
	assert(next.merchant_realm.action(next,"collect")!="")
	assert(next.trade_convoys.snapshot()[0].voyages>0)
	print("JOINT_OK ",target," ",model," ",next.trade_convoys.snapshot()[0].voyages)
	quit()
