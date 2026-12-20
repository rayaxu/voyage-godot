extends "res://tests/merchant_fronts_qa.gd"
const Letters=Game.Letters
const MING=Game.Court.MING
const JAPAN=Game.Court.JAPAN

func palace(g,port:int):
	desk(g,port)
	assert(g._court_issuer() == -1)
	g.seville_slot=5

func office(captain:String,day:int):
	var g=Game.new()
	g.start_east(captain)
	g._advance_bank_calendar(day)
	g.economy.trade_fame=1200
	g.balance=50000
	var n=g.country_id
	palace(g,Game.Court.CAPITALS.find_key(n))
	g._announce_court_invitation(6)
	assert(g.last_receipt==Letters.summons(n) and g.court.invitation==n)
	assert("首都" not in g.last_receipt and "王宫" not in g.last_receipt)
	assert(g.act("court_register") and "帖子" in g.last_receipt)
	return g

func local_cargo(id:String,good:int):
	var found:=false
	var tried:={}
	for day in range(1,41,2):
		var g=office(id,day)
		assert(g.act("court_commission"))
		var job:Dictionary=g.court.commission
		assert(job.kind=="cargo")
		tried[int(job.good)]=true
		if job.good!=good:continue
		var name:String=g.MARKET_DATA.data.names[good]
		var count:=int(job.target)
		assert(name in g.last_receipt and str(count) in g.last_receipt)
		print("REQUEST ",g.last_receipt)
		g=resume(g)
		assert(g.act("court_register") and name in g.last_receipt and "已有 0 箱" in g.last_receipt)
		var view=View.new()
		view.game=g
		view.page="play"
		root.add_child(view)
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		view._render()
		await process_frame
		view._open_voyage_log()
		await process_frame
		var order=view.find_child("VoyageCourtOrder",true,false)
		assert(is_instance_valid(order) and name in order.text)
		view.queue_free()
		await process_frame
		g.seville_slot=0
		assert(g.trade(good,true,count-1,0),"trade "+str([good,g.trading_port(),g.trade_limit(good,true,0)]))
		palace(g,g.current_port_id())
		assert(not g.act("court_complete") and g.merchant_stock(good)==count-1)
		assert(g.act("court_register") and ("已有 %d 箱"%(count-1)) in g.last_receipt)
		g.seville_slot=0
		assert(g.trade(good,true,2,0))
		palace(g,g.current_port_id())
		g=resume(g)
		assert(g.act("court_complete") and g.court.rank==1 and g.merchant_stock(good)==1)
		assert(Letters.title(g.country_id) in g.last_receipt)
		print("SETTLED ",id," ",name," x",count," spare 1 ",g.last_receipt)
		assert(resume(g).court.commission.is_empty())
		found=true
		break
	assert(found,id+" never assigned "+str([good,tried.keys()]))
	return found

func diplomatic(id:String,other:int):
	var g=office(id,2)
	var n:int=g.country_id
	g.court.rank=1
	for kind in ["letter","treaty"]:
		g.court.invitation=n
		assert(g.court.begin_commission(n,n,g._court_fame(),0,0,false,{"envoy":kind,"adversary":other}))
		assert(Letters.office(other) in Letters.briefing(g))
		assert(("国书" if kind=="letter" else "条约") in Letters.journal(g))
		palace(g,Game.Court.CAPITALS.find_key(other))
		assert(g.act("court_deliver") and Letters.office(n) in g.last_receipt and "王室" not in g.last_receipt)
		assert(("国书" if kind=="letter" else "条约") in g.last_receipt)
		g=resume(g)
		palace(g,Game.Court.CAPITALS.find_key(n))
		assert(g.act("court_complete") and Letters.title(n) in g.last_receipt)
	g.court.invitation=n
	assert(g.court.begin_commission(n,n,{"piracy":5000},0,0,false,{"adversary":other}))
	assert("海军" in Letters.briefing(g) and "国书" not in Letters.briefing(g))
	assert("海军" in g._court_dialogue("naval","briefing"))
	assert("国书" not in g._court_dialogue("naval","assignment",{},other))
	g.court.record_naval_victory(other)
	assert(g.act("court_complete") and "王室" not in g.last_receipt)
	return true

func run():
	var passed:=0
	for row in [["ming",53,JAPAN],["urano",113,MING]]:
		if await local_cargo(row[0],row[1]):passed+=1
		if diplomatic(row[0],row[2]):passed+=1
	var legacy=voyage()
	assert("王宫" in Letters.summons(0) and Letters.title(0)=="爵位")
	assert("海军" in legacy._court_dialogue("naval","assignment",{},JAPAN))
	assert("条约" in legacy._court_dialogue("treaty","assignment",{},MING))
	assert(not legacy.court.restore({"commission":{"kind":"cargo","good":Game.MARKET_DATA.data.names.size(),"nation":0,"target":1}}))
	print("COURT_LETTERS ",passed,"/4")
	quit(0 if passed==4 else 1)
