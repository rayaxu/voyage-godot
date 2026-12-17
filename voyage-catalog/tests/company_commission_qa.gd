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
	game.discoveries.japan_unlocked=true
	game.discoveries.changan_locked=false
	var board=game.merchant_board
	var table=board.Commissions
	var n=0
	for id in table.RUNS:
		var firm=board.firms[id]
		var h=board.Ships.entries[firm.ship]
		var home=int(board.Data.data.regions[firm.regions[0]].ports[0].id)
		visit(game,home,6)
		assert(game.company_action("commission",id),id)
		assert(not game.company_action("commission",id))
		var reload=Game.new()
		if home!=0:
			game._departed=true
			assert(reload.restore(JSON.parse_string(JSON.stringify(game.to_save()))),id+" pending")
			assert(reload.merchant_board.state.expeditions.has(id))
		for step in table.RUNS[id]:
			if step.size()==4:
				if step[2] is int:
					var good=step[2]
					var source=7 if good==13 else int(table.Registry.EXTRA.data.goods[good-46].origin)
					visit(game,source,0)
					assert(game.trade(good,true,step[3]),id+" load")
				elif step[2]!="cash":
					game._set_ship_supply(0,step[2],step[3]*game.SUPPLY_SCALE)
			visit(game,step[0],6)
			assert(game.company_action("handover",id),id+" "+table.text(step))
			assert(not game.company_action("handover",id))
			n+=1
		assert(board.state.licenses.has(h.id))
		assert(game._local_plans(h.yard_id,1000).has(h.id),id+" yard")
	print("CHARTERS_OK ",board.state.licenses.size()," ships / ",n," stops")
	for model in ["zhenghe_treasure","fog_lantern","night_tide"]:
		var h=board.Ships.entries[model]
		var yard=h.yards[0].id
		assert(not game._local_plans(yard,1000).has(h.id))
		for item in table.Registry.EXTRA.data.goods:
			if not h.sales.has(item.key):continue
			var units=int(h.sales[item.key])
			game._materials_tenths=0
			visit(game,item.origin,0)
			assert(game.trade(item.id,true,units),item.key)
			visit(game,94,0)
			assert(game.trade(item.id,false,units))
		assert(game._local_plans(yard,1000).has(h.id))
		print("SPECIAL_OK ",h.name)
	assert(Game.new().restore(JSON.parse_string(JSON.stringify(game.to_save()))))
	quit()
