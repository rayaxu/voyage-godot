extends "res://tests/trade_convoy_qa.gd"

const Routes=preload("res://merchant_canal_routes.gd")
const Traffic=preload("res://merchant_traffic.gd")
const Terrain=preload("res://lisbon_terrain.gd")

func ready_game()->Game:
	var g:=_fixture()
	assert(g.company_action("register"))
	g._departed=true
	g.balance=6500000
	for id in ["suez","panama"]:
		var p:int=Routes.Canals.PROJECTS[id].port
		var z:=g.merchant_board.region(p)
		g.merchant_board._add(z,"self",2)
		g.merchant_board._add(z,g.merchant_board.entrants(z)[0],2)
		visit(g,p)
		assert(g.canal_projects.start(id,g))
	assert(g.balance==500000)
	return resume(g)

func visit(g:Game,p:int)->void:
	g.location="regional_pier"
	g.regional_id=p
	g._active_visit={}
	g.seville_slot=-1
	g.seville_tick=18

func resume(g:Game)->Game:
	var other:=Game.new()
	assert(other.restore(JSON.parse_string(JSON.stringify(g.to_save()))),"reload day "+str(g._bank_elapsed_days))
	return other

func water(a:int,b:int)->bool:
	var course:=Routes.path(a,b)
	var flag:=Routes.passage(a,b)
	var coast:=Terrain.new()
	var closed:=Terrain.new()
	coast.sync_canals(flag)
	assert(course.size()>=2)
	assert(course.front()==Vector2i(Routes.Harbors.berth(a)))
	assert(course.back()==Vector2i(Routes.Harbors.berth(b)))
	var crossed:=false
	for i in 241:
		var pose:=Routes.pose(a,b,i/240.0)
		assert(coast.is_water_at(pose.position),str([a,b,pose]))
		if not closed.is_water_at(pose.position):crossed=true
		assert(pose.position.is_equal_approx(Routes.pose(b,a,1.0-i/240.0).position))
	assert(crossed)
	print("CANAL_WATER ",a,"→",b," path ",course.size()-1)
	return true

func public_lane()->bool:
	var g:=ready_game()
	var traffic:=Traffic.new()
	var launched:={}
	var first:={}
	var meetings:=0
	for n in 361:
		var b=g.merchant_board
		for f in b.state.fleets.values():
			if not f.has("passage") or f.ready<=b.state.day:continue
			var flag:=int(f.passage)
			assert((flag & g.canal_mask())==flag)
			assert(f.departure>=(120 if flag==1 else 90))
			var key:="%s/%d"%[f.id,f.departure]
			var visible:=traffic.movements(g).filter(func(row):return row.id=="merchant/"+f.id)
			assert(visible.size()==1 and visible[0].encounterable)
			assert(traffic.terrain.is_water_at(visible[0].position))
			meetings+=1
			if launched.has(key):continue
			launched[key]=flag
			if first.has(flag):continue
			first[flag]=f.departure
			var loaded:=resume(g)
			var reloaded:=traffic.movements(loaded).filter(func(row):return row.id=="merchant/"+f.id)
			assert(reloaded.size()==1 and reloaded[0].position.is_equal_approx(visible[0].position))
			var bad:Dictionary=JSON.parse_string(JSON.stringify(g.to_save()))
			bad.canals.erase("suez" if flag==1 else "panama")
			assert(not Game.new().restore(bad))
			print("FIRST ",f.source,"→",f.to," day ",f.departure," duration ",f.due-f.departure," freight ",f.freight.good)
		if n<360:g._advance_bank_calendar(1)
	assert(first.size()==2,str(first))
	var batched:=ready_game()
	batched._advance_bank_calendar(89)
	assert(not str(batched.merchant_board.state.world.issues).contains("运河通航"))
	batched._advance_bank_calendar(1)
	assert(str(batched.merchant_board.state.world.issues).contains("巴拿马运河通航"))
	batched._advance_bank_calendar(30)
	assert(str(batched.merchant_board.state.world.issues).contains("苏伊士运河通航"))
	batched=ready_game()
	batched._advance_bank_calendar(360)
	for id in g.merchant_board.state.fleets:
		var one:Dictionary=g.merchant_board.state.fleets[id]
		var all:Dictionary=batched.merchant_board.state.fleets[id]
		assert(one.ready==all.ready and one.trips==all.trips and one.profit==all.profit)
	print("NPC_CANALS ",launched.size()," passages, ",meetings," vessel-days")
	return true

func personal(a:int,b:int)->bool:
	var g:=ready_game()
	var flag:=Routes.passage(a,b)
	visit(g,a)
	var opening:=120 if flag==1 else 90
	g._advance_bank_calendar(opening-1)
	var original:=g.trade_convoys._duration(a,b)
	assert(Routes.active(g,a,b)==0)
	if flag==1:assert(not g.trade_convoys.routes(g).any(func(r):return r.port==b))
	g._advance_bank_calendar(1)
	var current:=g.trade_convoys.days_at_sea(g,a,b)
	var routes:=g.trade_convoys.routes(g).filter(func(r):return r.port==b)
	assert(routes.size()==1 and routes[0].passage==flag and routes[0].days==current*2)
	print("CANAL_ROUTE ",a,"→",b," reference days ",original," -> ",current)
	assert(current<original or original==0)
	var officer:String=g.recruit_roster.officers()[0].id
	var quote:=g.trade_convoys.preview(g,"escort",b,40000,officer)
	if quote.is_empty():return false
	assert(g.trade_convoys.dispatch(g,"escort",officer,b,40000).is_empty())
	g._advance_bank_calendar(1)
	var f:=g.trade_convoys._find("escort")
	assert(f.state=="sailing" and f.duration==quote.days and f.passage==flag)
	var castoff:=int(f.gate_day)
	g._advance_bank_calendar(1)
	var at:Vector2=g.trade_convoys.movements()[0].position
	g=resume(g)
	assert(g.trade_convoys.movements()[0].position.is_equal_approx(at))
	var forged:Dictionary=JSON.parse_string(JSON.stringify(g.to_save()))
	forged.trade_convoys.fleets[0].gate_day=opening-1
	assert(not Game.new().restore(forged))
	f=g.trade_convoys._find("escort")
	g._advance_bank_calendar(f.duration-f.elapsed)
	assert(f.port==b and not f.has("passage"))
	g=resume(g)
	g._advance_bank_calendar(1)
	f=g.trade_convoys._find("escort")
	assert(f.passage==flag and f.source==b)
	g._advance_bank_calendar(f.duration)
	assert(f.port==a and f.voyages==1)
	resume(g)
	print("CONVOY_CANAL ",flag," from day ",castoff," to ",g._bank_elapsed_days," profit ",f.net)
	return true

func underway()->bool:
	var g:=ready_game()
	g._advance_bank_calendar(87)
	visit(g,47)
	var officer:String=g.recruit_roster.officers()[0].id
	assert(g.trade_convoys.dispatch(g,"escort",officer,46,40000).is_empty())
	g._advance_bank_calendar(1)
	var original:=g.trade_convoys._find("escort")
	assert(original.state=="sailing" and not original.has("passage"))
	g._advance_bank_calendar(2)
	assert(g.canal_mask()==2 and not original.has("passage"))
	var copy:=resume(g)
	assert(copy.trade_convoys._find("escort").duration==original.duration)
	var before:Vector2=g.trade_convoys.movements()[0].position
	assert(before.is_equal_approx(copy.trade_convoys.movements()[0].position))
	g._advance_bank_calendar(original.duration-original.elapsed+1)
	assert(original.passage==2 and original.to==47)
	print("LEG_UNCHANGED return via Panama")
	return true

func office(a:int,wide:bool)->bool:
	var g:=ready_game()
	visit(g,a)
	g._advance_bank_calendar(120)
	var officer:String=g.recruit_roster.officers()[0].id
	assert(g.trade_convoys.station(g,"escort",officer,40000,"",wide).is_empty())
	var crossings:=0
	var visits:={}
	for day in 180:
		g._advance_bank_calendar(1)
		var f:=g.trade_convoys._find("escort")
		if f.state=="sailing" and f.elapsed==0:
			visits[f.to]=int(visits.get(f.to,0))+1
			if f.has("passage"):
				crossings+=1
				if crossings<=2:g=resume(g)
		if not wide:assert(g.merchant_board.region(f.target)==f.branch.zone)
	resume(g)
	print("RESIDENT_CANAL ",a," wide=",wide," crossings=",crossings," calls=",visits)
	if not wide and a==18:assert(crossings==0)
	return crossings>0

func _run()->void:
	var ok:=water(18,75) and water(47,46) and public_lane()
	if ok:ok=personal(47,46) and personal(18,75) and underway()
	if ok:
		var through:=office(18,true)
		var reverse:=office(75,true)
		var panama:=office(47,false)
		var pacific:=office(46,false)
		assert(not office(18,false))
		ok=(through or reverse) and (panama or pacific)
	if ok:print("CANAL_MERCHANT_OK")
	quit(0 if ok else 1)
