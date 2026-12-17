extends "res://tests/merchant_ship_contract_qa.gd"
func hold():
	var g=setup()
	prepare_yard(g)
	var r=g.merchant_realm
	var origin=r.state.order.days_left
	assert(Bills.store(g,1,true)!="" and Bills.store(g,1,true)=="")
	assert(Rights.yards(g).is_empty() and Bills.neutral_ports(g).is_empty())
	g=reload_game(g)
	g._advance_bank_calendar(97)
	r=g.merchant_realm
	assert(r.state.order.days_left==origin and r.state.order.stored and r.state.contract.is_empty())
	assert(Bills.store(g,1,false)!="" and Bills.store(g,1,true)=="")
	g._advance_bank_calendar(origin)
	assert(r.action(g,"collect")!="" and r.action(g,"collect")=="")
	print("STORAGE_OK 97 days ")

func setup_route(g,afloat:bool):
	var r=g.merchant_realm
	for p in [27,28,7,1,29]:
		at(g,p,2)
		g.shipyard_menu_snapshot()
	for trip in [[27,28,4],[28,1,5],[1,0,3],[28,7,13],[28,29,2]]:
		r.depart(trip[0])
		r.dock(trip[1],trip[2])
	at(g,0,2)
	var q=r.order_quote(g,27,"light_galley","teak")
	assert(q.transit==12 and q.route==[[27,12],[28,8],[1,3],[0,0]])
	assert(r.action(g,"order","light_galley",27)!="")
	var days=int(q.days)
	if afloat:g._advance_bank_calendar(days+5)
	assert(Bills.station(r)==(28 if afloat else 27))
	at(g,0,6)
	assert(r.action(g,"war","atlantic")!="")
	at(g,0,2)
	var left=r.state.order.days_left
	g._advance_bank_calendar(3)
	assert(Bills.blockade(g)==1 and left==r.state.order.days_left)
	assert(not g.realm_port_blocked(27) and not g.realm_port_blocked(0))

func route(afloat:bool):
	var g=setup()
	setup_route(g,afloat)
	if afloat:
		assert(Bills.store(g,1,true)=="" and Bills.cancellation(g).is_empty())
	var no_change=reload_game(g)
	var r=no_change.merchant_realm
	var left=r.state.order.days_left
	at(no_change,0,6)
	assert(r.action(no_change,"withdraw")!="")
	no_change._advance_bank_calendar(1)
	assert(r.state.order.days_left==left-1)
	g=reload_game(g)
	r=g.merchant_realm
	var options=Bills.neutral_ports(g)
	assert(not options.is_empty() and not options.any(func(k):return k.port in [0,1,29]))
	var q=options.filter(func(k):return k.port==7)[0]
	assert(q.origin==(28 if afloat else 27) and q.days==(13 if afloat else 17))
	assert(q.extra==(360 if afloat else 300))
	var money=g.balance
	g.balance=0
	assert(Bills.redirect(g,q)=="" and r.state.order.days_left==left)
	g.balance=money
	var false_q=q.duplicate(true)
	false_q.extra-=1
	assert(Bills.redirect(g,false_q)=="")
	assert(Bills.redirect(g,q)!="" and g.balance==money-q.extra and Bills.redirect(g,q)=="")
	g=reload_game(g)
	r=g.merchant_realm
	assert(Bills.destination(r)==7 and Bills.blockade(g)==-1 and r.reserved()==1)
	assert(r.state.order.days_left==q.work+q.days)
	var bad=saved(g)
	bad.merchant_realm.order.route[-1][0]=29
	assert(not Game.new().restore(bad))
	bad=saved(g)
	bad.merchant_realm.order.route[0][1]+=1
	assert(not Game.new().restore(bad))
	g._advance_bank_calendar(q.work+q.days)
	assert(r.action(g,"collect")=="" and r.reserved()==1)
	at(g,7,2)
	assert(r.action(g,"collect")!="" and r.action(g,"collect")=="")
	at(g,0,2)
	g=reload_game(g)
	assert(g.merchant_realm.action(g,"collect")=="" and g.fleet_prizes.size()==1)
	print("DIVERT_OK ",q)

func run():
	hold()
	route(false)
	route(true)
	print("NEUTRAL_YARD_OK")
	quit()
