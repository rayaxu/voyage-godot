extends "res://tests/merchant_privileges_qa.gd"
const Bills=preload("res://merchant_ship_contract.gd")
const Letter=preload("res://merchant_correspondence.gd")

func place(g,distance:=4,waiver:=false):
	var r=g.merchant_realm
	at(g,1,2)
	g.shipyard_menu_snapshot()
	r.depart(1)
	r.dock(0,distance)
	at(g,0,2)
	r.state.discount=waiver
	var q=r.order_quote(g,1,"light_galley","teak")
	assert(q.total>0 and r.action(g,"order","light_galley",1)!="")
	assert(r.state.order.work_days==q.days and r.state.order.paid==q.total)
	return q

func whole():
	for free in [false,true]:
		var g=setup()
		g.balance=29000000
		g._set_bank_account(42123567,false)
		var money=g.balance
		var q=place(g,1100000,free)
		assert(q.total>60000000 and g.bank_account==0)
		g=reload_game(g)
		var c=Bills.cancellation(g)
		assert(c.total==q.total and c.bank==42123567 and c.waiver==free and c.retained==0)
		assert(Bills.cancel(g,c)!="" and Bills.cancel(g,c)=="")
		g=reload_game(g)
		assert(g.balance==money and g.bank_account==42123567 and g.merchant_realm.reserved()==0 and g.merchant_realm.state.discount==free)
		place(g,1100000,free)
		assert(Bills.cancel(g,c)=="" and g.merchant_realm.reserved()==1)
		print("FULL_BILL ",c)

func part():
	var g=setup()
	prepare_yard(g)
	var order=g.merchant_realm.state.order
	var c=Bills.cancellation(g)
	assert(c.finished==1 and c.retained==ceili(float(order.hull_paid)/c.days)+order.service_fee)
	g._advance_bank_calendar(12)
	assert(c==Bills.cancellation(g))
	var serial=c.serial
	var paid=c.paid
	var balance=g.balance
	Letter.yard(g,str(serial),0,1)
	assert(Bills.cancel(g,c)=="")
	var revised=Bills.cancellation(g)
	assert(revised.total==c.total and revised.paid+g.balance-balance==paid)
	at(g,0,6)
	assert(Bills.cancel(g,revised)=="" and Bills.cancellation(g).is_empty())
	at(g,0,2)
	g=reload_game(g)
	var move=Rights.yards(g)[0]
	g._set_bank_account(101,false)
	assert(Rights.transfer_ship(g,serial,move)!="" and Bills.cancel(g,revised)=="")
	var final=Bills.cancellation(g)
	assert(final.paid==revised.paid+move.charge and final.finished==1 and final.bank==101)
	var before=g.balance
	assert(Bills.cancel(g,final)!="")
	assert(g.balance+g.bank_account-before==final.total and Rights.wait_days(g)>0)
	print("PARTIAL_BILL ",final)

func overflow():
	for debt in [false,true]:
		var g=setup()
		var q=place(g)
		g.balance=Game.BANK_CASH_CAP-10
		g._set_bank_account(-200 if debt else Game.BANK_ACCOUNT_CAP-5,false)
		g.merchant_realm.state.remittance=Game.BANK_ACCOUNT_CAP
		var c=Bills.cancellation(g)
		assert(not c.can_settle and Bills.cancel(g,c)=="" and g.merchant_realm.reserved()==1)
		g.merchant_realm.state.remittance=0
		c=Bills.cancellation(g)
		assert(c.pending==q.total-10-(0 if debt else 5) and Bills.cancel(g,c)!="")
		g=reload_game(g)
		assert(g.balance==Game.BANK_CASH_CAP and g.bank_account==(-200 if debt else Game.BANK_ACCOUNT_CAP))
		at(g,0,6)
		g.balance-=q.total
		assert(g.merchant_realm.collect_remittance(g)==c.pending and g.merchant_realm.collect_remittance(g)==0)
		print("CAP_BILL ",c)

func launched():
	var g=setup()
	var q=place(g)
	var old=saved(g)
	for key in ["work_days","waiver_used","bank_paid"]:old.merchant_realm.order.erase(key)
	var legacy=Game.new()
	assert(legacy.restore(old) and Bills.cancellation(legacy).is_empty())
	for field in ["work_days","bank_paid","waiver_used"]:
		var bad=saved(g)
		bad.merchant_realm.order[field]=-1
		assert(not Game.new().restore(bad))
	var prior=Bills.cancellation(g)
	g._advance_bank_calendar(q.days)
	assert(Bills.cancellation(g).is_empty() and Bills.cancel(g,prior)=="")
	g._advance_bank_calendar(q.transit)
	assert(Bills.cancellation(g).is_empty() and g.merchant_realm.action(g,"collect")!="")
	legacy._advance_bank_calendar(q.transit+q.days)
	assert(legacy.merchant_realm.action(legacy,"collect")!="")
	print("NO_REFUND_IN_TRANSIT_OR_LEGACY")

func run():
	whole()
	part()
	overflow()
	launched()
	print("SHIP_REFUND_OK")
	quit()
