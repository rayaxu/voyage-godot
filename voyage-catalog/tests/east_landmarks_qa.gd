extends "res://tests/east_performance_qa.gd"

func _run()->void:
	gpu=DisplayServer.get_name()!="headless"
	out=OS.get_environment("APPDATA")
	host=preload("res://opening.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	host.slots.directory="user://faced_%s"%OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(host.slots.directory)
	host.music.set_muted(true)
	await settle(4)
	host._start_game("urano")
	var g=host.game
	g._departed=true
	g.east.step=8
	g.east.choices="0".repeat(8)
	for spec in [[131,2],[135,6],[136,6],[136,5],[136,8],[98,5],[98,6],[99,8],[94,8],[122,4],[122,2]]:
		g.location=str(Game.TOWN_IDS.find_key(spec[0]))
		active=str(spec[0])+"_"+str(spec[1])
		var step:Vector2i=g.facility_steps()[spec[1]]
		var label:String=g.facility_name(spec[1])
		assert(not label.is_empty())
		if spec[0]==122:
			var layout:=preload("res://port_ui_bridge.gd").settlement_layout(g)
			for at in preload("res://east_landmarks.gd").HOMES:
				assert(layout.tiles[at.y].substr(at.x*2,2)=="5b")
				assert(layout.tiles[at.y]!=preload("res://data/panama_tiles.json").data[at.y])
		for hour in [13,20,37,43]:
			g.seville_tick=hour
			host.street_cell=g.facility_steps()[spec[1]]
			host._render()
			await settle(24)
			assert(host.port_ui.port_id==g.location and host.port_ui._md_mode)
			assert(host.port_ui.player_cell()==host.street_cell)
			assert(host.port_ui._is_tile_walkable(step.x,step.y))
			await snap(str(hour))
			print("LANDMARK ",g.location," ",host.street_cell," ",g.facility_name(spec[1])," ",hour)
		g.seville_tick=20
		assert(g.act("door_"+str(spec[1])))
		assert(g.seville_slot==spec[1])
		assert(Game.new().restore(JSON.parse_string(JSON.stringify(g.to_save()))))
		assert(g.act("to_street"))
	host.music.stop()
	host.music.stream=null
	host.queue_free()
	await create_timer(0.15).timeout
	print("EAST_LANDMARK_OK")
	quit()
