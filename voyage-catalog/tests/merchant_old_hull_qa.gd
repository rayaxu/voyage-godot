extends "res://tests/merchant_permit_qa.gd"
const Old=preload("res://merchant_old_hull.gd")

func sale():
	var g=voyage()
	assert(g.dock_lisbon())
	g._active_visit={}
	g.location="yard"
	g.seville_tick=18
	g.balance=60000
	var model:=Old.Yard.campaign_model("caravela_latina")
	g._append_yard_vessel("next",model.id,model)
	g._set_escort_crew(g.fleet_prizes[0],18)
	g.fleet_prizes[0].water_tenths=150
	g.fleet_prizes[0].food_tenths=150
	g.cargo={"2":4}
	var name:String=g.ship_name
	assert(g.act("fleet_yard_successor_next"))
	assert(not history(g).has("keel"))
	assert(g.act("fleet_yard_handover_next"))
	assert(history(g).keel.name==name and g.merchant_stock(2)==0)
	assert(g.fleet_prizes.is_empty())
	return resume(g)

func history(g)->Dictionary:
	return g.merchant_board.state.world.voyage

func contact(g):
	var trip:Dictionary=history(g).keel.trip
	g.location="sea"
	var id:String=trip.firm
	for row in traffic.movements(g):
		if row.id!="merchant/"+id:continue
		assert(row.encounterable)
		assert(g.contact_fleet(row.id,row.position))
		assert(g.fleet_battle._enemy.name==history(g).keel.name)
		return resume(g)
	assert(false,"not at sea")
	return g

func route()->bool:
	var g=sale()
	for n in 80:
		g._advance_bank_calendar(3)
		if not history(g).keel.trip.is_empty():break
	assert(not history(g).keel.trip.is_empty())
	var back=resume(g)
	var cur=history(back).keel
	var number:String=cur.number
	assert(Old.act(g,number,0).is_empty())
	var captured=contact(resume(g))
	force_win(captured)
	assert(history(captured).keel.phase=="recovered" and captured.fleet_prizes.size()==1)
	assert(captured.fleet_prizes[0].name==cur.name)
	resume(captured)
	var sunk=contact(resume(g))
	sunk.fleet_battle._enemy.hull=0
	force_win(sunk)
	assert(history(sunk).keel.phase=="wreck")
	assert(sunk.dock_lisbon())
	assert(Old.act(sunk,number,0).is_empty())
	assert(not Old.act(sunk,number,1).is_empty())
	assert(Old.act(sunk,number,1).is_empty())
	resume(sunk)
	for n in 45:
		g._advance_bank_calendar(12)
		g=resume(g)
		if history(g).keel.phase=="sale":break
	var keel:Dictionary=history(g).keel
	assert(keel.phase=="sale" and keel.history.size()==3)
	assert(keel.history[0].firm!=keel.history[1].firm and keel.history[1].firm!=keel.history[2].firm)
	assert(g.merchant_board.state.day-keel.day>=180)
	var price:=Old.price(keel)
	var corrupted=encode(g)
	corrupted.merchant_board.world.voyage.keel.sale=1
	assert(not Game.new().restore(corrupted))
	for option in 3:
		var h=resume(g)
		h.balance=price-1
		assert(Old.act(h,number,0).is_empty())
		assert(Old.act(h,number+"x",option).is_empty())
		h.balance=price
		h.crew_morale.flagship=88
		assert(not Old.act(h,number,option).is_empty())
		assert(Old.act(h,number,option).is_empty())
		h=resume(h)
		if option==0:
			assert(h.balance==0 and h.fleet_prizes.size()==1)
			var ship=h.fleet_prizes[0]
			assert(ship.id=="keel-"+number and ship.name==keel.name and ship.staff==0 and ship.cargo.is_empty())
		else:
			assert(h.balance==price and h.fleet_prizes.is_empty())
			assert(h.crew_morale.flagship==(96 if option==1 else 88))
	print("OLD_SHIP_OK ",keel.name," ",keel.history," sale=",keel.sale," return=",price)
	return true

func run():
	quit(0 if route() else 1)
