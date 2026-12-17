extends "res://tests/merchant_raids_qa.gd"

func begin_santa(registered:bool):
	var g=voyage() if registered else Game.new()
	if not registered:
		for action in ["next","next","go_home","accept","yard","take_ship","back","church","recruit","back","pier","sail","confirm_sail"]:
			assert(g.act(action),action)
	g._set_ship_supply(0,"water",20*g.SUPPLY_SCALE)
	g.balance=5000
	assert(g.dock_foreign(Game.Harbors.SANTA_TOWN))
	assert(g.location=="regional_pier" and g.current_port_id()==122)
	assert(g.can_name_harbor() and g.at_supply_pier())
	assert(g.resupply("water",1) and g.supply_price("food")>0)
	return g

func services(registered:bool):
	var g=begin_santa(registered)
	assert(g.act("enter_harbor_town") and g.location==Game.Harbors.SANTA_TOWN)
	assert(g.current_port_id()==122 and g.facility_steps().size()==3)
	assert(g.economy.port_state(122).is_empty() and g.trading_port().is_empty())
	g=resume(g)
	g.seville_tick=20
	assert(g.act("santa_current") and g.last_receipt.contains("沙嘴"))
	assert(g.act("door_4") and g.seville_slot==4 and g.actions().size()==3)
	assert(g.act("santa_water") and g.last_receipt.contains("木桶"))
	assert(g.act("to_street"))
	assert(g.act("door_2") and g.seville_slot==2)
	g.sailing_weather.rudder_wear=8
	var before:int=g.balance
	assert(g.act("fleet_yard_repair"))
	assert(g.sailing_weather.rudder_wear==0 and g.balance<before and g.shipyard_menu_snapshot().is_empty())
	assert(g.act("to_street") and g.act("door_3") and g.at_supply_pier())
	assert(g.resupply("water",1) and g.resupply("food",1))
	assert(g.act("to_street") and g.act("santa_return_shore"))
	assert(g.location=="regional_pier" and g.current_port_id()==122)
	assert(g.act("sail") and g.act("confirm_sail") and g.is_at_sea())

func follow_trail(view,where:String):
	var u=view.port_ui
	var home:Dictionary=u.buildings.filter(func(b):return b.id=="home").front()
	assert(not u._compute_bfs_path(home.approach_cell).is_empty())
	u.open_facility("home")
	for i in 480:
		await process_frame
		if view.game.location==where:return
	assert(false,"Could not walk the trail to "+where)

func walk():
	var g=begin_santa(true)
	var view:=View.new()
	view.game=g
	view.page="play"
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view._step_onto_quay()
	view._render()
	await process_frame
	assert(view.port_ui.port_id=="quay_122" and view.port_ui._md_mode)
	assert(view._town_facility_action("home")=="enter_harbor_town")
	assert(view.port_ui._is_tile_walkable(15,12))
	await follow_trail(view,Game.Harbors.SANTA_TOWN)
	await process_frame
	assert(view.port_ui.port_id==Game.Harbors.SANTA_TOWN and view.port_ui._md_mode)
	for cell in [Vector2i(15,24),Vector2i(4,22),Vector2i(7,15),Vector2i(8,15)]:
		assert(view.port_ui._is_tile_walkable(cell.x,cell.y))
	assert(view.port_ui.buildings.size()==4)
	assert(view.port_ui.state.port.status=="补给港")
	assert(view._town_facility_action("home")=="santa_return_shore")
	assert(view.port_ui._is_tile_walkable(8,28))
	await follow_trail(view,"regional_pier")
	await process_frame
	assert(view.port_ui.port_id=="quay_122" and g.location=="regional_pier")
	view.queue_free()
	await process_frame

func run():
	services(false)
	services(true)
	print("SANTA_REPAIR_WATER_SAVE_OK")
	await walk()
	print("SANTA_WALK_OK")
	quit()
