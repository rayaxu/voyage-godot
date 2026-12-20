extends "res://tests/resident_trade_qa.gd"
const Wars=preload("res://merchant_wars.gd")
func run():
	var g=make_game()
	var m=g.trade_convoys
	var board=g.merchant_board
	var officer:String=g.recruit_roster.officers()[0].id
	g.diplomacy._change_relation(0,1,9-g.diplomacy.relation(0,1))
	Wars.sync(g,g._bank_elapsed_days,{"0:1":0})
	assert(board.state.world.wars.has("0:1"))
	for p in Wars.ports(board,0):g.economy.wartime_transfer(p,0)
	assert(m.station(g,"old-hauler",officer,10000,"old-guard",false,"wartime").is_empty())
	var f=m._find("old-hauler")
	if f.state!="sailing":m._depart(g,f)
	if not f.branch.has("front"):
		print("Unexpected voyage ",f.event," ",f.target)
		quit(2)
		return
	assert(f.branch.front=="0:1" and g.realm_port_nation(f.target)==0)
	var same=Game.new()
	var record=JSON.parse_string(JSON.stringify(g.to_save()))
	assert(same.restore(record))
	var invalid=record.duplicate(true)
	invalid.trade_convoys.fleets[0].branch.front="1:1"
	assert(not Game.new().restore(invalid))
	var other=same.trade_convoys._find("old-hauler")
	same.merchant_board.state.world.wars.clear()
	m._arrive(g,f)
	same.trade_convoys._arrive(same,other)
	assert(f.net>other.net and f.net-other.net<=60)
	assert(not f.branch.has("front") and not other.branch.has("front"))
	print("RELIEF_OK same shipment bonus ",f.net-other.net," peace pays normal rates")
	quit()