extends "res://tests/merchant_rare_events_qa.gd"
const Calls=Events.Calls
const Risk=preload("res://convoy_risk.gd")
const Convoys=preload("res://trade_convoys.gd")

func port_return(id:String,i:int)->bool:
	var g:=Game.new()
	g.start_east("ming")
	g._fleet_hull=12
	g.crew_morale.flagship=61
	var spec:Array=Calls.CALLS[id][i]
	var port:=int(spec[0])
	var book:=state(g)
	var offer:=Calls.leave(g,id,i)
	assert(offer.contains(spec[1]))
	assert(book.pending.is_empty() and book.letters.is_empty())
	assert(not Calls.lines(g).is_empty())
	var data:Dictionary=JSON.parse_string(JSON.stringify(g.to_save()))
	data.merchant_board.world.voyage.calls[id].index=99
	assert(not Game.new().restore(data))
	var expired:=clone(g,id+" before expire")
	expired._advance_bank_calendar(180)
	assert(not state(expired).has("calls"))
	var again:=clone(g,id+" same harbour")
	state(again).voyage_origin=port
	arrive(again,port,4)
	assert(state(again).calls.has(id))
	g=clone(g,id+" before")
	book=state(g)
	book.voyage_origin=0
	var fame:=int(g.economy.trade_fame)
	g._advance_bank_calendar(4)
	arrive(g,port,4)
	assert(not book.get("calls",{}).has(id))
	var logbook:Array=book.archive.filter(func(row):return row.title.contains(spec[1]))
	assert(logbook.size()==1,id+" no arrival "+str(book))
	match spec[3]:
		"watch":assert(Calls.watch(g,67,69)==spec[4] or Calls.watch(g,57,0)==spec[4])
		"morale":assert(g.crew_morale.flagship==61+int(spec[4]))
		"repair":assert(g._flagship_hull()==mini(12+spec[4],g._flagship_hull_max()))
		"order":assert(Events.order_quote(g,port,spec[4],80).get("units")==spec[5],logbook[0].text)
		"fame":assert(g.economy.trade_fame==fame+int(spec[4]))
	var restored:=clone(g,id+" after "+str(port))
	Calls.dock(restored,state(restored),port)
	assert(state(restored).archive.size()==book.archive.size())
	print("RETURN ",id," ",i," ",logbook[0].title," ",spec[3])
	return true

func guard_case()->bool:
	var g:=game_fixture()
	var ship:={"staff":5,"guns":0,"ammo":0,"hull":30,"hull_max":30}
	var first:=Risk.exposure(g,ship,"",0,57,7)
	var next:=Risk.exposure(g,ship,"",0,86,7)
	Events._finish_short(g,"E10",0)
	assert(g._bank_elapsed_days==2 and Calls.watch(g,0,57)==3)
	assert(Risk.exposure(g,ship,"",0,57,7).chance==first.chance-3)
	assert(Risk.exposure(g,ship,"",0,86,7)==next)
	g=clone(g,"watch")
	g._advance_bank_calendar(60)
	assert(Calls.watch(g,0,57)==0 and not state(g).has("watch"))
	print("LEAD ",first.chance," -> ",first.chance-3," for 60 days")
	return true

func prices()->bool:
	var g:=game_fixture()
	var rates=g.market_rates
	var pairs:=Events.trends().duplicate(true)
	pairs.append_array([[86,2,-18],[85,2,22],[86,5,24],[85,5,24],[88,13,22],[86,13,22],[130,7,26],[1,42,23],[0,43,23],[28,45,22]])
	var count:=0
	var reached:={}
	var zones:={}
	for spec in pairs:
		reached[int(spec[0])]=true
		zones[g.merchant_board.region(int(spec[0]))]=true
		var p:=int(spec[0])
		var good:=int(spec[1])
		var shift:=int(spec[2])
		rates.publish_bulletin(p,good,shift,24,"试价")
		for base in range(50,151):
			var baseline_bid:=int(rates.price_at(p,good,false,1000,false,base))
			var bid:=int(rates.quoted_at(p,good,false,1000,false,base))
			for tax in [false,true]:
				var ask:=int(rates.quoted_at(p,good,true,1000,tax,base))
				var baseline_ask:=int(rates.price_at(p,good,true,1000,tax,base))
				if baseline_ask>0 and baseline_bid<=baseline_ask and ask>0:
					assert(bid<=ask,"same-port arbitrage "+str([p,good,base,baseline_bid,baseline_ask,bid,ask,tax]))
				if baseline_ask>0 and shift<0:assert(ask>0)
				if p==86 and good==2 and baseline_ask>=2:assert(ask<baseline_ask)
				if p==85 and good==2:assert(bid>baseline_bid)
				count+=1
		rates.expire_bulletins(24)
		for base in range(50,151):
			assert(rates.quoted_at(p,good,false,1000,false,base)==rates.price_at(p,good,false,1000,false,base))
	for port in g.merchant_board.region_of:assert(reached.has(port),str(port))
	for zone in 14:assert(zones.has(zone),str(zone))
	print("TREND_PORTS ",reached.size()," regions ",zones.size())
	# Check the troublesome two-gold case through the actual transaction.
	g._departed=true
	g.location=str(Game.TOWN_IDS.find_key(86))+"_room"
	g.seville_slot=0
	g._active_visit={}
	var idx:int=860+int(rates.RULES.data.groups[2])
	rates._indices[idx]=45
	var before:Dictionary=g.trade_quote(2,true,4)
	assert(before.units==4 and before.total==8,str(before))
	Events.publish(g,86,2,-18,24,"仓满")
	var quote:Dictionary=g.trade_quote(2,true,4)
	assert(quote.total==4)
	g=clone(g,"discount")
	var cash:int=g.balance
	var receipt:Dictionary=g.settle_trade(2,true,4)
	assert(receipt.paid==4 and g.balance==cash-4 and g.merchant_stock(2)==4)
	Events.publish(g,85,2,22,24,"收货")
	var commerce:=int(g.economy.port_state(85).commerce)
	var unit:=g.market_rates.price(85,2,false,commerce,false)
	assert(Convoys._sale_unit(g.market_rates,85,2,4,unit,commerce)==unit)
	print("PRICE_GRID ",count," taxed/exempt quotes, 4 crates ",before.total," -> ",receipt.paid," convoy unit ",unit)
	return true

func run()->void:
	var count:=0
	for id in Calls.CALLS:
		for i in Calls.CALLS[id].size():
			if port_return(id,i):count+=1
			else:failures+=1
	if not guard_case():failures+=1
	if not prices():failures+=1
	print("HARBOR_CALLS ",count," failures=",failures)
	quit(failures)
