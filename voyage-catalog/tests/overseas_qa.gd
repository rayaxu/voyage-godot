extends SceneTree
const Game = preload("res://joao_opening.gd")
const View = preload("res://opening_view.gd")
func _initialize():
	run.call_deferred()

func visit(game,p:int,slot:int):
	game._active_visit={}
	game.seville_tick=18
	game.seville_slot=slot if p else -1
	game.location=str(Game.TOWN_IDS.find_key(p))+"_room" if p else {6:"guild",1:"inn",0:"market"}[slot]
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
	var sea=preload("res://lisbon_sea.gd").new()
	sea.discoveries=game.discoveries
	sea.voyage_model=game
	sea.md_interface=true
	var b=game.merchant_board
	game._active_visit.clear()
	game._departed=true
	game.location="sea"
	game.seville_slot=-1
	game._water_tenths=200
	game._food_tenths=200
	for p in range(130,146):
		game._water_tenths=200
		game._food_tenths=200
		var berth=Game.Harbors.berth(p)
		sea._ship=berth
		assert(sea._terrain.is_water_at(berth),str(p))
		assert(sea._nearby_port()==p,str(p))
		var port=game.discoveries.PORTS.data[p]
		game.discoveries.scan(berth)
		assert(game.discoveries.port_seen(p) and not game.discoveries.has_sighted(p),"sighting "+str(p))
		sea._terrain.sync_landmarks(game.discoveries)
		assert(sea._terrain._new_quays.has(Vector2i(port.x,port.y)))
		assert(game.dock_regional(p),"dock "+str(p))
		assert(game.act("enter_harbor_town"),"street "+str(p))
		assert(game.port_display_name()==port.name)
		for slot in [0,1,2,4,6,3]:
			game.seville_tick=19
			assert(game.act("door_"+str(slot)),"door "+str(slot))
			assert(game._open_facility_slot()==slot,str(p)+" / "+str(slot))
			assert(game.current_port_id()==p)
			if slot==0:
				var good=int(Game.MarketRates.RULES.data.ports[p].special)
				assert(good>=46 and game.trade(good,true,1),"buy "+str(p))
				var replay=Game.new()
				assert(replay.restore(JSON.parse_string(JSON.stringify(game.to_save()))),"restore "+str(p))
				assert(replay.merchant_stock(good)==1 and replay.discoveries.port_seen(p))
				assert(game.trade(good,false,1))
			if slot==1:game.officer_roster_snapshot()
			if slot==2:assert(game.shipyard_menu_snapshot().available)
			if slot==6:assert(not b.offers(game).is_empty())
			if slot!=3:
				assert(game.act("back") or game.act("to_street"),str(game.actions()))
		assert(game.act("sail"),str(game.actions()))
		assert(game.act("confirm_sail") and game.is_at_sea(),str(p))
		print("PORT_OK ",p,port.name)
	var traffic=sea.commerce_traffic
	var peak=0
	for day in range(1,181):
		game._advance_bank_calendar(1)
		var boats=traffic.movements(game)
		peak=maxi(peak,boats.size())
		for boat in boats:
			assert(traffic.terrain.is_water_at(boat.position),str(boat))
	assert(peak>5)
	print("TRAFFIC_OK ",peak)
	sea.free()
	quit()
