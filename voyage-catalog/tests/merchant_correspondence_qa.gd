extends "res://tests/merchant_privileges_qa.gd"
const V=preload("res://merchant_voyage_events.gd")

func enter_port(g,p:int)->void:
	g._active_visit={}
	g._departed=true
	g.seville_tick=18
	g.seville_slot=-1
	if p==0:
		g.location="market"
	elif Game.TOWN_IDS.find_key(p)!=null:
		g.location=Game.TOWN_IDS.find_key(p)
	else:
		g.location="regional_pier"
		g.regional_id=p
	assert(g.current_port_id()==p)

func pending(g,id:String)->String:
	var event:Dictionary=V._entry(id)
	enter_port(g,int(event.at))
	var lead:=V._lead(g,id)
	assert(not lead.is_empty() and V._eligible(g,event,3),id)
	var s:Dictionary=V._state(g)
	s.seen[id]=g._bank_elapsed_days
	s.pending={"id":id,"day":g._bank_elapsed_days,"lead":lead}
	return lead

func yard_case(discount:bool,legacy:bool)->bool:
	var game=setup()
	game.merchant_realm.state.discount=discount
	prepare_yard(game)
	if legacy:
		var data=saved(game)
		data.merchant_realm.order.erase("hull_paid")
		game=Game.new()
		assert(game.restore(data))
		assert(not game.merchant_realm.state.order.has("service_fee"))
	var key:=pending(game,"E07")
	var initial:Dictionary=game.merchant_realm.state.order
	var fee:=int(initial.get("service_fee",0))
	assert((fee==0)==(legacy or discount))
	for branch in 2:
		var g=reload_game(game)
		assert(not V.choose(g,"E07",branch,false).is_empty())
		enter_port(g,0)
		g._advance_bank_calendar(31)
		assert(g.merchant_realm.state.order.days_left==initial.days_left)
		var stale=reload_game(g)
		stale.merchant_realm.state.serial+=1
		var cash:int=stale.balance
		var mail:=V.inbox(stale)
		assert(mail[0].ready and mail[0].scene.at==(95 if branch==0 else 94))
		assert(not V.choose(stale,"E07",1,true).is_empty() and stale.balance==cash)
		for option in 2:
			var h=reload_game(g)
			var order:Dictionary=h.merchant_realm.state.order
			var reply:=V.choose(h,"E07",option,true)
			assert(not reply.is_empty() and V.choose(h,"E07",option,true).is_empty())
			var delta:=mini(fee,120) if branch==0 and option==1 else 0
			assert(h.balance-cash==delta and int(order.paid)==int(initial.paid)-delta)
			var saved_days:=(3 if branch==0 else 5) if option==0 else 0
			assert(order.days_left==initial.days_left-saved_days)
			h=reload_game(h)
			h._advance_bank_calendar(3)
			assert(h.merchant_realm.state.order.days_left==order.days_left)
			if branch==0 and option==1:print("YARD_RECEIPT #",key," legacy=",legacy," fee=",fee," actual=",delta)
	return true

func crew_case()->bool:
	var g=setup()
	at(g,0,6)
	assert(g.receive_prize({"id":"courier","type":"caravela_latina","name":"北风号","cell":[1,1],
		"hull":22,"hull_max":24,"crew":5,"crew_max":40,"guns":2,"ammo":3,"movement":3,
		"cargo":{},"water_tenths":100,"food_tenths":100}))
	g._set_escort_crew(g.fleet_prizes.back(),5)
	var officer:String=g.recruit_roster._catalog.keys()[0]
	g.recruit_roster.hire(g.recruit_roster._details(officer))
	g.crew_morale.courier=67
	for route in g.trade_convoys.routes(g):
		if g.trade_convoys.preview(g,"courier",route.port,5000,officer).is_empty():continue
		assert(g.trade_convoys.dispatch(g,"courier",officer,route.port,5000).is_empty())
		break
	for n in 25:
		if not V._lead(g,"E06").is_empty():break
		g._advance_bank_calendar(12)
	var key:=pending(g,"E06")
	assert(V.Letters.caption(g,"E06",key).contains("北风号"))
	for branch in 2:
		var h=reload_game(g)
		var price:int=h.balance
		assert(not V.choose(h,"E06",branch,false).is_empty())
		assert(price-h.balance==V.cost("E06",branch))
		h._advance_bank_calendar(31)
		var swapped=reload_game(h)
		var other:Dictionary=swapped.trade_convoys._find("courier")
		other.officer="other"
		var before:int=other.cash
		assert(not V.choose(swapped,"E06",0,true).is_empty() and other.cash==before)
		for choice in 2:
			var result=reload_game(h)
			var f:Dictionary=result.trade_convoys._find("courier")
			before=int(f.cash)
			price=int(result.balance)
			var reply:=V.choose(result,"E06",choice,true)
			assert(not reply.is_empty() and V.choose(result,"E06",choice,true).is_empty())
			assert(f.cash-before==(100 if choice==0 else 0))
			assert(result.balance-price==(100 if choice==1 and branch==1 else 0))
			assert(f.morale==(79 if branch==1 and choice==0 else 67))
			reload_game(result)
			print("WAGES ",reply)
	return true

func signature()->bool:
	var g=setup()
	at(g,0,6)
	assert(not g.merchant_realm.action(g,"aid","atlantic").is_empty())
	var key:=pending(g,"E04")
	assert(not V.choose(g,"E04",0,false).is_empty())
	g._advance_bank_calendar(31)
	var copy=reload_game(g)
	assert(not V.choose(copy,"E04",0,true).is_empty() and copy.merchant_realm.state.contract.trust==5)
	at(g,0,6)
	assert(not g.merchant_realm.action(g,"withdraw").is_empty())
	g._advance_bank_calendar(91)
	assert(not g.merchant_realm.action(g,"aid","atlantic").is_empty())
	assert(key!=V._lead(g,"E04"))
	assert(not V.choose(g,"E04",0,true).is_empty() and g.merchant_realm.state.contract.trust==0)
	print("TRUST ",key," not inherited by ",V._lead(g,"E04"))
	return true

func clock_case()->bool:
	var g=setup()
	var b=g.merchant_board
	var z:int=b.region(29)
	var source:=int(b.region_of.find_key(z))
	if source==29:source=33
	for i in 2:
		b.state.jobs.append({"id":"clock%d"%i,"origin":source,"to":29,"firm":b.entrants(z)[0],
			"good":2+i,"bought":3,"sold":0,"qty":8,"mileage":40,"pay":200,"deadline":20,
			"zone":z,"partner":true,"paired":true})
	assert(pending(g,"E14")=="clock0")
	var stale=reload_game(g)
	stale.merchant_board.state.jobs.remove_at(0)
	assert(V.choose(stale,"E14",1,false).is_empty())
	assert(not V.choose(stale,"E14",2,false).is_empty())
	assert(not V.choose(g,"E14",1,false).is_empty())
	g=reload_game(g)
	var bills:Array=g.merchant_board.state.jobs
	assert(g.merchant_board.state.day==1 and bills[0].deadline==24 and bills[1].deadline==20)
	print("CLOCK ",bills[0].deadline," second ",bills[1].deadline)
	return true

func blocked()->bool:
	var g=setup()
	prepare_yard(g)
	var book:=V._state(g)
	var day:int=g._bank_elapsed_days
	book.seen.E02=day
	book.letters.append({"id":"E02","branch":0,"announced":false,"lead":"","due":day+2})
	assert(g.realm_port_blocked(1))
	assert(V.choose(g,"E02",2,true).is_empty())
	g._advance_bank_calendar(2)
	assert(not V.inbox(g)[0].ready)
	assert(V.choose(g,"E02",0,true).is_empty())
	assert(not V.choose(g,"E02",2,true).is_empty())
	assert(V.inbox(g).is_empty() and g.market_rates.bulletins.is_empty())
	reload_game(g)
	print("BLOCKED_MAIL_OK")
	return true

func run():
	var ok:=yard_case(false,false) and yard_case(true,false) and yard_case(false,true)
	ok=ok and crew_case() and signature() and clock_case() and blocked()
	if ok:print("SIGNED_LETTERS_OK")
	quit(0 if ok else 1)
