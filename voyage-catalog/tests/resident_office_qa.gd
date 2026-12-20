extends "res://tests/resident_trade_qa.gd"

func run():
	var g=make_game()
	g.market_rates.rng_state=184197
	var m=g.trade_convoys
	var office=m.Office
	var officer:String=g.recruit_roster.officers()[0].id
	assert(office.POLICIES.size()==6)
	var hazard:={"chance":16,"hostile":false}
	var calm:={"chance":8,"hostile":false}
	assert(office.accepts("auto",hazard,calm))
	assert(office.accepts("safe",hazard,calm))
	assert(not office.accepts("wartime",hazard,calm))
	assert(office.accepts("wartime",calm,calm))
	assert(not office.accepts("wartime",calm,{"chance":8,"hostile":true}))
	assert(not m.station(g,"old-hauler",officer,10000,"old-guard",false,"invalid").is_empty())
	assert(m.snapshot().is_empty())
	assert(m.station(g,"old-hauler",officer,10000,"old-guard",false,"build").is_empty())
	assert(m.snapshot()[0].branch.policy=="build")
	g._advance_bank_calendar(280)
	var fleet:Dictionary=m.snapshot()[0]
	assert(fleet.branch.years.has("1522") and fleet.branch.years.has("1523"))
	assert(not fleet.branch.routes.is_empty() and fleet.branch.routes.size()<=office.ROUTE_HISTORY)
	var net:=0
	var investments:=0
	var voyages:=0
	for annual in fleet.branch.years.values():
		net+=int(annual.net)
		investments+=int(annual.investment)
		voyages+=int(annual.voyages)
	assert(net==fleet.net and investments==fleet.branch.spent and voyages==fleet.voyages)
	assert(m.set_office_policy(g,"old-hauler","safe").is_empty())
	var saved:Dictionary=JSON.parse_string(JSON.stringify(g.to_save()))
	var copy=Game.new()
	assert(copy.restore(saved))
	assert(copy.trade_convoys.snapshot()[0].branch.policy=="safe")
	assert(copy.trade_convoys.snapshot()[0].branch.years==fleet.branch.years)
	assert(copy.trade_convoys.snapshot()[0].branch.routes==fleet.branch.routes)
	var old:Dictionary=saved.duplicate(true)
	for key in ["policy","years","routes"]:old.trade_convoys.fleets[0].branch.erase(key)
	assert(Game.new().restore(old))
	saved.trade_convoys.fleets[0].branch.routes[0].day=g._bank_elapsed_days+1
	assert(not Game.new().restore(saved))
	print("RESIDENT_OFFICE_OK ",voyages," voyages, ",net," net, ",investments," invested")
	quit()
