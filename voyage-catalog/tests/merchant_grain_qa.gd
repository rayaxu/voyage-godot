extends "res://tests/merchant_voyage_events_qa.gd"

func _run() -> void:
	for branch in 2:
		var at := 88 if branch == 0 else 86
		var key := "%d/13" % at
		var g := _game()
		_at(g,at)
		var before := g.market_rates.base_percent(at,13)
		var receipt := Events._finish_letter(g,"E05",branch,1,"")
		var orders:Dictionary=g.merchant_board.state.world.voyage.orders
		assert(orders.has(key) and orders.size()==1)
		var bill:Dictionary=orders[key]
		assert(bill.price==30 and bill.left==18 and bill.end==g._bank_elapsed_days+16)
		assert(receipt.contains("每箱 30 金") and receipt.contains("十六日"))
		assert(g.market_rates.base_percent(at,13)==before)
		assert(not Events._order(g,at,13,18,16,"重复",500))
		assert(Events.order_quote(g,at,13,20).gold==540)
		g.cargo["13"]=6
		var wallet:=g.balance
		assert(not Events.deliver_order(g,at,13).is_empty())
		assert(g.balance==wallet+180 and bill.left==12 and g.merchant_stock(13)==0)
		# Return to a complete town fixture for the save round-trip.
		_at(g,0)
		var old:Dictionary=JSON.parse_string(JSON.stringify(g.to_save()))
		old.merchant_board.world.voyage.orders[key].price=5
		var restored:=Game.new()
		assert(restored.restore(old))
		assert(Events.order_quote(restored,at,13,21).gold==60,"previously signed price")
		restored._advance_bank_calendar(16)
		assert(Events.order_quote(restored,at,13,21).is_empty())
		var other:=_game()
		_at(other,at)
		Events._finish_letter(other,"E05",branch,0,"")
		assert(Events.order_quote(other,at,13,20).is_empty(),"ordinary market only")
		print("GRAIN ",at," ",receipt," remaining ",bill.left," old agreement 60 expired")
	print("GRAIN TERMS PASS")
	quit()
