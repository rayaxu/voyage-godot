extends SceneTree

const Opening = preload("res://joao_opening.gd")
var errors := 0
var split_orders := 0

func check(ok: bool, context: String) -> void:
	if not ok:
		errors += 1
		printerr(context)

func snapshot(game: Opening) -> Array:
	return [game.balance, game.cargo.duplicate(true), game.hold_free(), game.market_rates.save_state()]

func fleet_counter(town: String) -> Opening:
	var game := Opening.new()
	game._ship = true
	game.location = "market" if town == "lisbon" else town + "_room"
	game.seville_slot = 0
	game.seville_tick = 24
	game.balance = 1000000
	game.market_rates.rng_state = 1
	game.fleet_prizes.append({"id":"escort","staff":5,"cargo":{},"ammo":0,"guns":0})
	game._yard_fittings["escort"] = {"layout":{"hold":40,"gunports":0}}
	return game

func compare_fleet_orders(town: String) -> int:
	var combined := fleet_counter(town)
	var separate := fleet_counter(town)
	var changed_prices := 0
	for good: Dictionary in combined.market_goods():
		var id := int(good.id)
		var first := combined.hold_free()
		var extra := 3
		if combined.trade_limit(id,true) < first+extra: continue
		for buying: bool in [true,false]:
			var label := "%s / %d / buying=%s" % [town,id,buying]
			var over_limit := combined.trade_limit(id,buying)+1
			check(combined.settle_trade(id,buying,over_limit).is_empty(),label+" oversized fleet order")
			check(snapshot(combined)==snapshot(separate) and combined.fleet_prizes==separate.fleet_prizes,label+" rejected order mutated fleet or market")
			var one := separate.settle_trade(id,buying,first,0)
			var two := separate.settle_trade(id,buying,extra,1)
			var together := combined.settle_trade(id,buying,first+extra)
			if one.is_empty() or two.is_empty() or together.is_empty():
				check(false,label+" expected executable order")
				return changed_prices
			check(together.lots == one.lots + two.lots,label+" per-ship prices and quantities")
			check(together.paid == one.paid + two.paid,label+" cash settlement")
			check(snapshot(combined)==snapshot(separate) and combined.fleet_prizes==separate.fleet_prizes,label+" final fleet and market")
			split_orders += 1
			if one.lots[0].price != two.lots[0].price: changed_prices += 1
	return changed_prices

func check_istanbul_copper() -> void:
	# Japanese reference: ali-research/copper-buy-7.png and verify-market-pressure.log.
	var cases := [
		[10,28760,[48,52,52,47,51,55,49,55,48,47]],
		[40,25040,[50,54,54,49,53,57,51,60,50,49]],
		[20,27520,[49,53,53,48,52,56,50,57,49,48]],
	]
	for row: Array in cases:
		var game := fleet_counter("istanbul")
		game.balance = 30000
		game._yard_fittings["flagship"] = {"layout":{"hold":80,"crew":20,"gunports":0}}
		game._water_tenths = 100
		game._food_tenths = 100
		var port := game.current_port_id()
		var start := PackedByteArray([47,51,51,46,50,54,48,54,47,46])
		var before := str(game.market_rates.save_state().rates).hex_decode()
		check(port==2 and game.economy.port_state(port).commerce==810 and before.slice(20,30)==start,"Copper reference starting market")
		check(game.hold_free()==60 and game.market_price(33,true)==124,"Copper reference hold and price")
		var receipt := game.settle_trade(33,true,int(row[0]),0)
		var after := str(game.market_rates.save_state().rates).hex_decode()
		check(not receipt.is_empty() and game.balance==row[1] and after.slice(20,30)==PackedByteArray(row[2]),"Copper reference lot %d" % row[0])

func check_seville_dairy_sale() -> void:
	# Japanese checkpoints jp/market_live_sell3.state and jp/market_live_sell6.state.
	var game := fleet_counter("seville")
	game.balance = 1160
	game.cargo["11"] = 10
	var indices := PackedByteArray([54,54,49,51,52,53,54,50,54,45])
	var port := game.current_port_id()
	var before := str(game.market_rates.save_state().rates).hex_decode()
	check(port==1 and game.economy.port_state(port).commerce==770 and before.slice(10,20)==indices,"Seville reference starting market")
	var receipt := game.settle_trade(11,false,1,0)
	check(receipt.get("paid")==19 and game.balance==1179 and game.merchant_stock(11)==9,"Seville reference sale settlement")
	var after := str(game.market_rates.save_state().rates).hex_decode()
	check(after.slice(10,20)==indices and game.market_price(11,false)==19,"Seville reference market after unloading")

func _initialize() -> void:
	check_seville_dairy_sale()
	check_istanbul_copper()
	var pairs := 0
	var ports := 0
	var repriced := 0
	for town: String in Opening.TOWN_IDS:
		repriced += compare_fleet_orders(town)
		var game := Opening.new()
		game._ship = true
		game.location = "market" if town == "lisbon" else town + "_room"
		game.seville_slot = 0
		game.seville_tick = 24
		game.balance = 100000
		check(game.trading_port() == town, town + " counter unavailable")
		var tested := 0
		for good: Dictionary in game.market_goods():
			if good.buy <= 0: continue
			var id := int(good.id)
			var context := "%s / %d" % [town, id]
			var cash := game.balance
			game.balance = game.market_price(id, true)-1
			var short_cash := snapshot(game)
			check(game.settle_trade(id, true, 1, 0).is_empty() and snapshot(game)==short_cash, context + " insufficient cash")
			game.balance = cash
			var before := snapshot(game)
			check(game.settle_trade(id, true, game.hold_free()+1, 0).is_empty() and snapshot(game)==before, context + " rejected purchase")
			var price := game.market_price(id, true)
			check(game.trade(id, true, 1, 0) and game.balance==int(before[0])-price and game.hold_free()==int(before[2])-1, context + " purchase")
			var loaded := snapshot(game)
			check(game.settle_trade(id, false, game.merchant_stock(id)+1, 0).is_empty() and snapshot(game)==loaded, context + " rejected sale")
			price = game.market_price(id, false)
			check(game.trade(id, false, 1, 0) and game.balance==int(loaded[0])+price and game.cargo==before[1] and game.hold_free()==before[2], context + " sale")
			tested += 1
		check(tested>0,town+" empty market")
		pairs += tested
		ports += 1
	print("Ports %d, port/good pairs %d, failures %d" % [ports,pairs,errors])
	check(repriced>0,"No second ship price changed")
	print("Split orders checked: %d, different second-ship price: %d" % [split_orders,repriced])
	quit(int(errors>0))
