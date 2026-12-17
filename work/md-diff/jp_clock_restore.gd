extends SceneTree
const Scroll=preload("res://jp_scroll_clock.gd")
const Contacts=preload("res://sea_fleet_encounters.gd")
var checks:=0
var bad:=0
func test(ok:bool,context:String)->void:
	checks+=1
	if not ok:
		print("FAIL ",context)
		bad+=1

func _initialize()->void:
	var rim:=preload("res://joao_fleet_voyage.gd").new(1)
	var chart:=rim.local_window(Vector2i(118,358))
	rim._active_node=469
	rim.target=Vector2i(142,382)
	rim.position=rim.target*rim.SUBCELLS
	test(not rim.needs_local_path(chart),"continue outward across east edge")
	rim.target=Vector2i(132,382)
	rim.position=rim.target*rim.SUBCELLS
	test(rim.needs_local_path(chart),"route from inside old chart")
	rim.position.x-=rim.SUBCELLS
	test(not rim.needs_local_path(chart),"still moving to waypoint")
	var contacts:=Contacts.new()
	var place:=Vector2i(118,358)
	contacts.first_joao_departure(1)
	contacts.sail_ticks(28,30,place,13)
	test(not contacts.route_due_at_anchor(place),"before waypoint")
	test(contacts.sail_ticks(58,1,place,13),"charge arrival")
	test(contacts.route_due_at_anchor(place),"waiting for route")
	var snapshot=JSON.parse_string(JSON.stringify(contacts.save_state()))
	var loaded:=Contacts.new()
	test(loaded.restore_state(snapshot) and loaded.route_due_at_anchor(place),"pending after reload")
	test(not loaded.sail_ticks(59,1,place,13) and not loaded.route_due_at_anchor(place),"consume once")
	for phase in [0,1,4,7]:
		var pending:=Scroll.new()
		pending.start(phase,15,true)
		var resumed:=Scroll.new()
		test(resumed.restore(JSON.parse_string(JSON.stringify(pending.save()))),"initial poll")
		for item in [pending,resumed]:
			item.schedule(place,place)
			item.finish_fleets(false,2,true)
		test(pending.save()==resumed.save() and resumed.tick==16,"consume initial poll")
	for phase in 8:
		for row_only in [true,false]:
			for next_service in [true,false]:
				var first:=Scroll.new()
				first.start(phase,17,true)
				var restored:=Scroll.new()
				test(restored.restore(JSON.parse_string(JSON.stringify(first.save()))),"service restore")
				for pulse in [first,restored]:
					pulse.schedule(place,place)
					pulse.finish_fleets(false,2,true,false,0,false,false,false,next_service,row_only)
				var deferred:bool=phase in [1,7] and row_only and next_service
				test(first.save()==restored.save() and restored.remaining==2 and restored.delay==int(not deferred),"counter boundary")
	for hour in 48:
		var boundary:=Scroll.new()
		boundary.start(0.0,hour,true)
		var open:=hour in [1,10,18,26,34,42]
		test(boundary.remaining==(8.0 if open else 16.0) and boundary.tick==hour-int(open),"idle rollover")
	var early:=Scroll.new()
	early.start(2.0,10,true)
	early.schedule(place,place+Vector2i.LEFT)
	early.finish_fleets(false,2,false,false,0,false,false,true)
	test(early.delay==2 and early.remaining==2.0,"overlap local route with first reload")
	var source:=Scroll.new()
	source.start(0.0,11,true)
	source.remaining+=4.0
	var copy:=Scroll.new()
	test(copy.restore(JSON.parse_string(JSON.stringify(source.save()))) and copy.remaining==20.0,"launch wait")
	for i in 96:
		source.schedule(place,place+Vector2i.ONE)
		source.finish_fleets(false,2)
		copy.schedule(place,place+Vector2i.ONE)
		copy.finish_fleets(false,2)
		test(copy.save()==source.save(),"resume pulse "+str(i))
		copy=Scroll.new()
		test(copy.restore(JSON.parse_string(JSON.stringify(source.save()))),"restore pulse "+str(i))
	var old:=source.save()
	old.erase("first_scroll")
	test(copy.restore(old) and not copy.first_scroll,"legacy")
	old.first_scroll="false"
	test(not copy.restore(old),"malformed flag")
	old.first_scroll=false
	old.remaining=17
	test(not copy.restore(old),"non-launch timer overflow")
	old.launching=true
	old.remaining=21
	test(not copy.restore(old),"launch timer overflow")
	# A diagonal entry on the refresh boundary can exhaust both
	# eight-frame windows. All reachable counters must round-trip.
	for phase in 48:
		for prior in 9:
			var edge:=Scroll.new()
			edge.tick=phase
			edge.delay=prior
			edge.schedule(Vector2i(119,359),Vector2i(120,360))
			edge.finish_fleets(false,3,false,true)
			test(Scroll.new().restore(edge.save()),"entry %d/%d"%[phase,prior])
	var full:=source.save()
	full.delay=8
	full.launching=false
	full.remaining=21
	test(not Scroll.new().restore(full),"outgoing timer overflow")
	var inbound:=Scroll.new()
	inbound.schedule(Vector2i(116,383),Vector2i(116,384))
	inbound.finish_fleets(true,4,false,false,2)
	test(inbound.remaining==18.0 and Scroll.new().restore(inbound.save()),"dual route overflow")
	for profile in [[true,2,true,false,0,false],[false,0,true,false,0,true],
			[true,4,false,false,2,false],[true,3,false,false,1,true],[true,3,false,true,0,false],\
			[false,4,false,true,0,false,true],[false,4,false,false,0,false,true],\
			[false,3,false,false,0,false,false,false,false,false,true],\
			[false,1,true,false,0,false,false,false,false,false,true]]:
		var max_counter:=0.0
		var errors:=0
		for phase in 48:
			for prior in 9:
				for moved in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.ONE]:
					var c:=Scroll.new()
					c.tick=phase
					c.delay=prior
					c.schedule(Vector2i(119,359),Vector2i(119,359)+moved)
					c.callv("finish_fleets",profile)
					max_counter=maxf(max_counter,c.remaining)
					if not Scroll.new().restore(c.save()):errors+=1
		print("profile ",profile," max ",max_counter," invalid ",errors)
		test(errors==0,"round trip for "+str(profile))
	print("Scroll restore checks ",checks," failures ",bad)
	quit(int(bad!=0))
