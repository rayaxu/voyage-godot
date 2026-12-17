extends "res://tests/east_performance_qa.gd"
func see(label:String)->void:
	await settle(12)
	await snap(label)

func _run()->void:
	gpu=DisplayServer.get_name()!="headless"
	out=OS.get_environment("APPDATA")
	host=preload("res://opening.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	host.slots.directory="user://isthmus_%s"%OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(host.slots.directory)
	host.music.set_muted(true)
	await settle(4)
	host._start_game("urano")
	var g=host.game
	g._departed=true
	g.east.step=12
	g.east.choices="0".repeat(12)
	g.location="port_47"
	g.cargo={"0":2,"5":4}
	g._append_yard_vessel("spare","caravela_latina",{"name":"早潮","hull":27,"crew":30,"guns":10,"movement":3,"hold":80})
	g._set_escort_crew(g.fleet_prizes[0],8)
	g.fleet_prizes[0].cargo={"1":4}
	for returning in [false,true]:
		active="return" if returning else "outbound"
		assert(g.act("door_3"))
		host._render()
		await settle(5)
		for tick in 160:
			if host._facility_arrived:break
			await process_frame
		assert(host._facility_arrived)
		var room=host._live_stage
		var occupied:Dictionary=room._occupied_cells("captain")
		assert(not occupied.is_empty())
		var tap:Vector2=room._room_layer.get_global_transform_with_canvas()*room._foot_at(occupied.keys()[0])
		room._tap_walk(tap)
		for tick in 180:
			await process_frame
			if host.md_ui.menu_open:break
		await see("greet")
		assert(host.md_ui.menu_open)
		await key(KEY_ENTER)
		await see("desk")
		var service:Button
		for b in host.md_ui.counter.actions.get_children():
			if b.text in ["还船取契","陆路换海"]:service=b
		assert(service and service.is_visible_in_tree())
		service.grab_focus()
		await key(KEY_ENTER)
		await see("deed")
		var button=host._port_popup.find_child("SignIsthmus",true,false)
		assert(button and button.is_visible_in_tree())
		await key(KEY_ESCAPE)
		assert(not is_instance_valid(host._port_popup))
		assert(g.at_supply_pier())
		host._open_isthmus()
		await settle(8)
		button=host._port_popup.find_child("SignIsthmus",true,false)
		button.grab_focus()
		await key(KEY_ENTER)
		await see("town")
		assert(g.current_port_id()==(47 if returning else 46))
		assert(g.isthmus.hired()!=returning)
		assert(Game.new().restore(JSON.parse_string(JSON.stringify(g.to_save()))))
		if not returning:
			host._open_voyage_log()
			await see("journal")
			assert(host._port_popup.find_child("IsthmusDeed",true,false))
			host._close_port_popup()
			await settle()
	host.music.stop()
	host.music.stream=null
	host.queue_free()
	await create_timer(0.15).timeout
	await settle()
	print("ISTHMUS_VIEW_OK")
	quit()
