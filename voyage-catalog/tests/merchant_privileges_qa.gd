extends "res://tests/merchant_board_qa.gd"
const Rights=preload("res://merchant_privileges.gd")
const Realm=preload("res://merchant_realm.gd")

func at(g,p,slot):
	if p==0 and slot==2:
		g._active_visit={}
		g.seville_slot=-1
		g.seville_tick=18
		g.location="yard"
	else:visit(g,p,slot)

func setup():
	var g=Game.new()
	g.location="square"
	g._commissioned=true
	g._ship=true
	g._enrico=true
	g._tavern_gift=true
	g._visited_mother=true
	g._sailors=20
	g._water_tenths=100
	g._food_tenths=100
	g.balance=300000
	g.economy.trade_fame=350
	at(g,0,6)
	assert(g.company_action("register"))
	assert(Rights.wait_days(g)==-1)
	at(g,0,2)
	assert(g.merchant_realm.action(g,"charter")!="")
	assert(Rights.wait_days(g)==0)
	return g

func saved(g):
	return JSON.parse_string(JSON.stringify(g.to_save()))

func reload_game(g):
	var copy=Game.new()
	assert(copy.restore(saved(g)),"campaign save")
	return copy

func load_order(g,partner=true):
	at(g,0,6)
	var b=g.merchant_board
	var offer=b.offers(g)[0]
	assert(g.company_action("partner" if partner else "solo",offer.id))
	var j=b.state.jobs[0]
	assert(Rights.quote_job(g,j).is_empty())
	at(g,0,0)
	assert(g.trade(j.good,true,j.qty))
	at(g,0,6)
	assert(j.to==1 and j.bought==j.qty)
	return j

func freight():
	var g=setup()
	var j=load_order(g)
	var q=Rights.quote_job(g,j)
	assert(q.units==j.qty and q.net==q.price*j.qty+q.freight-q.fee)
	var net=q.net
	var cash=g.balance
	var units=j.qty
	var wrong=q.duplicate()
	wrong.net+=1
	assert(not Rights.consign(g,j.id,wrong) and g.merchant_stock(j.good)==units)
	assert(Rights.consign(g,j.id,q))
	assert(not g.company_action("cancel",j.id) and not Rights.consign(g,j.id,q))
	assert(g.merchant_stock(j.good)==0 and g.balance==cash and Rights.wait_days(g)==90)
	var bad=saved(g)
	assert(Rights.valid_carrier(g.merchant_board,bad.merchant_board.jobs[0],0),str(bad.merchant_board.jobs))
	assert(Realm.new().restore(bad.merchant_realm,0))
	assert(Game.MerchantBoard.new().restore(bad.merchant_board,0))
	bad.merchant_board.jobs[0].carrier.due=0
	assert(not Game.new().restore(bad))
	bad=saved(g)
	bad.merchant_realm.charter_day=-1
	assert(not Game.new().restore(bad))
	var h=reload_game(g)
	var b=h.merchant_board
	var r=h.merchant_realm
	assert(r.action(h,"war","atlantic")!="")
	var due=b.state.jobs[0].carrier.due
	h._advance_bank_calendar(3)
	assert(b.state.jobs[0].carrier.due==due+3 and h.balance==cash)
	assert(r.action(h,"withdraw")!="")
	h._advance_bank_calendar(q.days-1)
	assert(b.state.jobs.size()==1 and h.balance==cash)
	h=reload_game(h)
	h._advance_bank_calendar(1)
	assert(h.balance==cash+net and h.merchant_board.state.jobs.is_empty())
	assert(h.merchant_board.state.partners[j.firm]==1)
	h=reload_game(h)
	h._advance_bank_calendar(1)
	assert(h.balance==cash+net and h.merchant_board.state.partners[j.firm]==1)
	h._advance_bank_calendar(89-int(h.merchant_board.state.day))
	assert(Rights.wait_days(h)==1)
	h._advance_bank_calendar(1)
	assert(Rights.wait_days(h)==0)
	print("CONSIGN_OK ",units," boxes fee ",q.fee," net ",net)

func partial():
	var g=setup()
	var j=load_order(g,false)
	at(g,j.to,0)
	assert(g.trade(j.good,false,3))
	at(g,0,6)
	var q=Rights.quote_job(g,j)
	assert(q.units==j.qty-3 and Rights.consign(g,j.id,q))
	assert(g.merchant_stock(j.good)==0)
	g.balance=Game.BANK_CASH_CAP-10
	g._advance_bank_calendar(q.days)
	assert(g.merchant_board.state.routes.is_empty() and g.merchant_board.state.partners.is_empty())
	assert(g.merchant_realm.state.remittance==q.net-10)
	g=reload_game(g)
	assert(g.merchant_realm.collect_remittance(g)==0)
	g.balance-=100000
	assert(g.merchant_realm.collect_remittance(g)==q.net-10 and g.merchant_realm.collect_remittance(g)==0)
	print("PARTIAL_AND_CAP_OK")

func prepare_yard(g):
	var r=g.merchant_realm
	for p in [1,27,29,33,57,58,3,6,12]:
		at(g,p,2)
		g.shipyard_menu_snapshot()
		r.depart(p)
		r.dock(0,3 if p==1 else 6)
	at(g,0,2)
	var model:=""
	for id in Realm.Yard.campaign_models(1,int(g.economy.port_state(1).industry)):
		if r.order_quote(g,1,id,"teak").is_empty():continue
		for key in r.state.yards:
			var p=int(key)
			if g.realm_port_nation(p)==1 or r.order_quote(g,p,id,"teak").is_empty():continue
			model=id
			break
		if model!="":break
	assert(model!="","second yard")
	assert(r.action(g,"order",model,1)!="")
	g._advance_bank_calendar(1)
	assert(Rights.yards(g).is_empty())
	at(g,0,6)
	assert(r.action(g,"war","atlantic")!="")
	at(g,0,2)
	assert(Rights.yards(g).is_empty())
	for z in [0,4]:
		var firm=g.merchant_board.entrants(z)[0]
		g.merchant_board.state.partners[firm]=1
	assert(not Rights.yards(g).is_empty())

func rescue():
	var g=setup()
	prepare_yard(g)
	var r=g.merchant_realm
	var q=Rights.yards(g)[0]
	var original=r.state.order.duplicate()
	var work=maxi(0,original.days_left-original.transit)
	var serial=int(r.state.serial)
	assert(q.charge==180 and q.work==work and q.transit==6)
	var old=saved(g)
	old.merchant_realm.order.erase("hull_paid")
	old.merchant_realm.erase("charter_day")
	old.merchant_realm.erase("remittance")
	var legacy=Game.new()
	assert(legacy.restore(old) and not Rights.yards(legacy).is_empty())
	g.balance=0
	assert(Rights.transfer_ship(g,serial,q)=="" and r.state.order==original)
	g._set_bank_account(100,false)
	g.balance=200
	assert(Rights.transfer_ship(g,serial,q)!="")
	assert(g.balance==120 and g.bank_account==0 and r.state.serial==serial)
	assert(r.state.order.days_left==work+6 and r.state.order.id==original.id and r.state.order.material==original.material)
	assert(r.state.order.source==q.port and r.reserved()==1)
	assert(Rights.transfer_ship(g,serial,q)=="" and Rights.wait_days(g)==89)
	g=reload_game(g)
	g._advance_bank_calendar(work+6)
	at(g,0,2)
	assert(g.merchant_realm.action(g,"collect")!="" and g.merchant_realm.action(g,"collect")=="")
	assert(g.fleet_prizes.size()==1 and g.fleet_prizes[0].type==original.id)
	print("TRANSFER_OK ",original.id," port ",q.port," days ",work+6)

func panel():
	var g=setup()
	var j=load_order(g)
	var view=View.new()
	view.game=g
	view.page="play"
	root.add_child(view)
	view._open_company()
	await process_frame
	view._port_popup.find_child("CharterFreightQuote",true,false).pressed.emit()
	await process_frame
	view._port_popup.find_child("CharterFreightConfirm",true,false).pressed.emit()
	await process_frame
	assert(j.has("carrier") and view._port_popup.find_child("CharterFreightQuote",true,false)==null)
	view._close_port_popup()
	g=setup()
	prepare_yard(g)
	view.game=g
	view._open_realm_yard()
	await process_frame
	view._port_popup.find_child("OpenCharterTransfer",true,false).pressed.emit()
	await process_frame
	var buttons=view._port_popup.find_children("CharterTransfer*","Button",true,false)
	assert(buttons.size()>0)
	buttons[0].pressed.emit()
	await process_frame
	assert(g.merchant_realm.state.order.source!=1)
	view._close_port_popup()
	view._open_voyage_log()
	await process_frame
	assert(view._port_popup.find_child("VoyageCharterOrder",true,false).text.contains("里斯本"))
	view._close_port_popup()
	view.queue_free()
	await process_frame
	print("CHARTER_PANELS_OK")

func savings():
	var g=setup()
	g.location="bank"
	g.seville_slot=-1
	g.seville_tick=20
	g.balance=3000000
	assert(g.at_bank() and g.bank_limit("deposit")==3000000)
	assert(g.bank_transaction("deposit",2500001))
	assert(g.balance==499999 and g.bank_account==2500001)
	g=reload_game(g)
	g._advance_bank_calendar(16)
	assert(g.bank_account==2530001)
	assert(g.bank_transaction("withdraw",2000000) and g.bank_account==530001)
	assert(g.bank_transaction("deposit",2000000))
	g=reload_game(g)
	assert(g.bank_account==2530001)
	var state=preload("res://uw2_core/new_game.gd").create("joao",1)
	var econ=preload("res://uw2_core/economy_service.gd")
	state.cash=3000000
	state.tick=20
	var clock=preload("res://uw2_core/world_clock.gd")
	assert(clock.begin_facility_visit(state,state.port_id,8,1).ok)
	assert(econ.bank_transaction(state,"deposit",2500001).ok)
	assert(econ.settle_month(state).interest==30000 and state.bank_balance==g.bank_account)
	g._set_bank_account(600000123,false)
	g.balance=500
	g=reload_game(g)
	assert(g.bank_limit("withdraw")==Game.BANK_CASH_CAP-500)
	assert(not g.bank_transaction("withdraw",Game.BANK_CASH_CAP))
	assert(g.bank_transaction("withdraw",Game.BANK_CASH_CAP-500) and g.bank_account==623)
	g._set_bank_account(Game.BANK_ACCOUNT_CAP-1,false)
	assert(g.bank_limit("deposit")==1)
	assert(g.bank_transaction("deposit",1))
	g=reload_game(g)
	assert(g.bank_account==Game.BANK_ACCOUNT_CAP and g.bank_limit("deposit")==0)
	assert(Game.CalendarState.balance_after_interest(-1000)==-1100)
	assert(Game.CalendarState.balance_after_interest(-999999)==-1000000)
	assert(Game.CalendarState.balance_after_interest(1000000)==1030000)
	assert(Game.CalendarState.balance_after_interest(999)==1028)
	print("SAVINGS_OK")

func shared_quota():
	var g=setup()
	prepare_yard(g)
	var r=g.merchant_realm
	var q=Rights.yards(g)[0]
	assert(Rights.transfer_ship(g,r.state.serial,q)!="")
	at(g,0,6)
	assert(r.action(g,"withdraw")!="")
	var j=load_order(g)
	assert(Rights.quote_job(g,j).is_empty())
	var h=setup()
	var second=load_order(h)
	assert(Rights.consign(h,second.id,Rights.quote_job(h,second)))
	at(h,0,2)
	h.merchant_realm.state.order=r.state.order.duplicate(true)
	h.merchant_realm.state.order.source=1
	h.merchant_realm.state.yards=r.state.yards.duplicate()
	h.merchant_realm.state.lanes=r.state.lanes.duplicate()
	assert(not h.merchant_realm.hostile(1))
	at(h,0,6)
	assert(h.merchant_realm.action(h,"war","atlantic")!="")
	at(h,0,2)
	h.merchant_board.state.partners=g.merchant_board.state.partners.duplicate()
	assert(Rights.yards(h).is_empty())
	print("QUOTA_OK")

func run():
	savings()
	shared_quota()
	freight()
	partial()
	rescue()
	await panel()
	print("PRIVILEGES_OK")
	quit()
