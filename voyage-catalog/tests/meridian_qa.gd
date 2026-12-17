extends "res://tests/merchant_raids_qa.gd"
const Sea=preload("res://lisbon_sea.gd")
var landed:=-1
func run():
	var g=voyage()
	g.assign_crew_officer("flagship","vice","md_crew_069")
	assert(g.can_navigate_to_port())
	for pair in [[57,48],[48,57],[0,44],[44,0],[52,59],[59,52]]:
		var sea=Sea.new()
		sea.md_interface=true
		sea.voyage_model=g
		sea.discoveries=g.discoveries
		root.add_child(sea)
		sea.set_physics_process(false)
		sea.depart_from("pier_"+str(pair[0]))
		landed=-1
		sea.port_dock_prompt_requested.connect(func(id,_title):landed=id)
		sea._sail_to_port(pair[1])
		var initial=sea._chart_course!=null
		var fallback=0
		var seam=0
		var f=0
		var last_x=sea._ship.x
		for i in 45000:
			if landed>=0 or not sea._sailing_to_point:break
			sea._step_helm(Vector2.ZERO,1.0/60.0)
			if absf(last_x-sea._ship.x)>1800:seam+=1
			last_x=sea._ship.x
			if fallback==0 and initial and sea._chart_course==null and landed<0:fallback=i+1
			f+=1
		print(pair," -> ",landed," frames ",f," seam ",seam," initial ",initial," fallback ",fallback," ",sea._ship)
		assert(landed==pair[1] and initial and fallback==0 and seam==1)
		sea.queue_free()
		await process_frame
	print("MERIDIAN_OK six automatic crossings, fixed weather")
	quit()