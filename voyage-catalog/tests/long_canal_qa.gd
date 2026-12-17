extends "res://tests/merchant_canals_qa.gd"

const Sea=preload("res://lisbon_sea.gd")
const Chart=preload("res://canal_chart.gd")
var prompted:=-1
var saved:=0
var named:=0
var wrapped:=0

func navigator()->Game:
	var game:=ready_game()
	game._advance_bank_calendar(120)
	assert(game.assign_crew_officer("flagship","vice","md_crew_069"))
	game.location="sea"
	game.regional_id=-1
	game.sailing_weather.strength=4
	assert(game.can_navigate_to_port())
	return game

func new_ship(game:Game)->Sea:
	var sea:=Sea.new()
	root.add_child(sea)
	sea.voyage_model=game
	sea.md_interface=true
	sea.sail_level=2
	sea.port_dock_prompt_requested.connect(func(id,_name):prompted=id)
	return sea

func reload_legs(sea:Sea)->Sea:
	var data:Dictionary=JSON.parse_string(JSON.stringify(sea.ship_state()))
	assert(data.has("canal_legs"))
	var other:=new_ship(sea.voyage_model)
	assert(other.restore_ship(data),str([sea._ship,data.canal_legs.size(),data.canal_legs[-1]]))
	assert(other._ship==sea._ship and other._route==sea._route and other._canal_order)
	assert(other._chart_course==null and other._sailing_to_point)
	var bad:=data.duplicate(true)
	bad.canal_legs[0]=[3000,40]
	assert(not other.restore_ship(bad))
	bad=data.duplicate(true)
	bad.canal_legs.push_back([391,415])
	assert(not other.restore_ship(bad))
	bad=data.duplicate(true)
	bad.canal_legs=[null]
	assert(not other.restore_ship(bad))
	sea.free()
	saved+=1
	return other

func arrive(a:int,b:int,via:int)->bool:
	var game:=navigator()
	var sea:=new_ship(game)
	var start:=Game.Harbors.berth(a)
	var target:=Game.Harbors.berth(b)
	prompted=-1
	sea._ship=start
	sea._sail_to_port(b)
	assert(sea._sailing_to_point and sea._canal_order and sea._chart_course==null,str([a,b]))
	var sw:=0
	var init:=sea._route.size()
	var cost:=0.0
	var previous:=start
	for i in range(init-1,-1,-1):
		var offset:=sea._longitude_delta(previous,sea._route[i])
		assert(sea._terrain.water_step(previous,previous+offset)==previous+offset)
		cost+=offset.length()
		previous=sea._route[i]
	assert(is_equal_approx(cost,Chart.distance(a,b,via)),str([a,b,cost,Chart.distance(a,b,via)]))
	var begun:=false
	var finished:=false
	var steps:=0
	var clock:=Time.get_ticks_msec()
	var dry:=Terrain.new()
	var wraps:=0
	for frame in 85000:
		if not sea._sailing_to_point:break
		if frame%61==0:game.sailing_weather.direction=(game.sailing_weather.direction+3)%8
		previous=sea._ship
		sea._follow_destination(1.0/12.0)
		steps+=1
		assert(sea._terrain.is_water_at(sea._ship),str([frame,a,b,previous,sea._ship]))
		if absf(sea._ship.x-previous.x)>1080:
			wraps+=1
			if sea._sailing_to_point:sea=reload_legs(sea)
		if not sea._sailing_to_point:break
		if not begun and sea._ship!=start:
			sea=reload_legs(sea)
			begun=true
		if not dry.is_water_at(sea._ship):
			var flag:=1 if sea._ship.x<1000 else 2
			if not (sw&flag):
				sw|=flag
				sea=reload_legs(sea)
		if sw==via and not finished and dry.is_water_at(sea._ship) and sea._ship!=target:
			sea=reload_legs(sea)
			finished=true
	assert(sea._ship==target and prompted==b and sw==via,str([a,b,sea._ship,prompted,sw,steps,sea._hint.text]))
	print("DOCKED ",a," -> ",b," mask ",sw," steps ",steps," distance ",cost," waypoints ",init," wraps ",wraps," ms ",Time.get_ticks_msec()-clock)
	wrapped+=wraps
	sea.free()
	return true

func commission()->bool:
	var game:=navigator()
	game.canal_projects.deadlines.suez=121
	var sea:=new_ship(game)
	sea._ship=Game.Harbors.berth(0)
	sea._sail_to_port(85)
	assert(not sea._canal_order and sea._sailing_to_point)
	game._advance_bank_calendar(1)
	sea.sync_canals()
	assert(sea._canal_order and sea._sailing_to_point and sea._chart_course==null)
	sea._step_helm(Vector2.RIGHT,1.0/60)
	assert(not sea._sailing_to_point and not sea._canal_order)
	sea._ship=Game.Harbors.berth(0)
	sea._sail_to_port(1)
	assert(not sea._canal_order and sea._sailing_to_point and sea._chart_course!=null)
	assert(not sea.ship_state().has("canal_legs"))
	sea.free()
	print("COMMISSION_OK old route, commissioning, manual override, domestic route")
	return true

func districts()->bool:
	var g:=ready_game()
	var manager:=g.trade_convoys
	assert(not manager.allowed(0,94,3))
	assert(not manager.allowed(0,72,3))
	assert(not manager.allowed(46,75,3))
	assert(not manager.allowed(16,72,2))
	assert(manager.allowed(16,72,1) and manager.allowed(72,16,1))
	assert(manager.allowed(51,44,0) and manager.allowed(51,44,2))
	for z in Routes.SERVICE:
		for pair in Routes.SERVICE[z]:
			assert(g.merchant_board.region(pair[0])==z)
			assert(Routes.passage(pair[0],pair[1])!=0)
			assert(manager.allowed(pair[0],pair[1],3))
			assert(water(pair[0],pair[1]))
			named+=1
	return true

func _run():
	var ok:=districts() and commission()
	for pair in [[0,85,1],[18,74,1],[44,122,2],[0,122,2],[46,75,3],[0,94,1]]:
		if not ok:break
		ok=arrive(pair[0],pair[1],pair[2]) and arrive(pair[1],pair[0],pair[2])
	if ok:ok=personal(18,72) and personal(44,51)
	if ok and wrapped>=4:print("LONG_CANAL_OK ",saved," saves ",named," lines ",wrapped," date line crossings")
	quit(0 if ok and wrapped>=4 else 1)
