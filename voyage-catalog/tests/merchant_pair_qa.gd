extends "res://tests/merchant_year_qa.gd"
# Controlled counter tests. No ship motion, elapsed days, wage or supply costs.
# Match the same single ship, lot cap and cash for every route.
func counter(g:Game,p:int)->void:
	anchor(g,p)
	g.seville_slot=0
	assert(not g.trading_port().is_empty(),"counter closed at %d"%p)

func cycle(g:Game,p:int,dest:int,a:int,b:int,cap:int,cash:int)->Dictionary:
	g.balance=cash
	var record:={"home":p,"away":dest,"cash":cash,"hold":cap,"goods":[]}
	for trip in [[p,dest,a],[dest,p,b]]:
		counter(g,trip[0])
		var buy:=g.trade_quote(trip[2],true,cap,1)
		assert(buy.units>0,"nothing for sale at %d"%trip[0])
		assert(g.trade(trip[2],true,buy.units,1))
		counter(g,trip[1])
		var sale:=g.trade_quote(trip[2],false,buy.units,1)
		assert(sale.units==buy.units)
		assert(g.trade(trip[2],false,buy.units,1))
		assert(g.ship_manifest(1).is_empty())
		record.goods.append([g.MARKET_DATA.data.names[trip[2]],buy.units,buy.total,sale.total])
	record.net=g.balance-cash
	assert(record.net==record.goods[0][3]-record.goods[0][2]+record.goods[1][3]-record.goods[1][2])
	return record

func run():
	var names:Array=Game.MARKET_DATA.data.names
	for capital in [10000,50000]:
		for duty_free in [false,true]:
			var g:Game=make_game()
			counter(g,16)
			if duty_free:
				var deal:=g.invest(48000)
				assert(deal.ok and deal.owner==g.country_id)
				for port in [16,2]:
					g.inventory.append(g.Outfitter.permit(g.economy.port_state(port).owner,true).name)
					assert(g.has_tax_permit(g.economy.port_state(port).owner))
			var mark:=cycle(g,16,2,names.find("美术品"),names.find("地毯"),HOLD,capital)
			assert(mark.net>0)
			print("ATHENS ",duty_free," ",JSON.stringify(mark))
		for home in [94,98,86]+range(130,146):
			var g:Game=make_game()
			var best:={}
			var best_rate:={}
			var region:=g.merchant_board.region(home)
			var initial:=g.market_rates.save_state()
			for dest in g.merchant_board.region_of:
				if dest==home:continue
				var there:=g.merchant_board.region(dest)
				if there!=region and not (region in [12,13] and there in [12,13]):continue
				var days:=g.trade_convoys.days_at_sea(g,home,dest)+g.trade_convoys.days_at_sea(g,dest,home)
				if days<2:continue
				for a in g.market_rates.RULES.data.ports[home].offers:
					if int(a)==44:continue
					for b in g.market_rates.RULES.data.ports[dest].offers:
						if int(b)==44 or int(a)==int(b):continue
						assert(g.market_rates.restore(initial.duplicate(true)))
						counter(g,home)
						if g.market_price(int(a),true)<=0:continue
						counter(g,dest)
						if g.market_price(int(b),true)<=0:continue
						var deal:=cycle(g,home,dest,int(a),int(b),HOLD,capital)
						if deal.goods[0][3]<=deal.goods[0][2] or deal.goods[1][3]<=deal.goods[1][2]:continue
						deal["to"]=g.merchant_board.Map.data[dest].name
						deal["days"]=days
						deal["ratio"]=float(deal.net)/days
						if deal.net>best.get("net",0):best=deal
						if deal.ratio>best_rate.get("ratio",0):best_rate=deal
			assert(not best.is_empty(),"%d has no matching trade"%home)
			print("PLAYER ",JSON.stringify({"name":g.merchant_board.Map.data[home].name,"best":best,"short":best_rate}))
	print("MARKET_PAIR_OK")
	quit()
