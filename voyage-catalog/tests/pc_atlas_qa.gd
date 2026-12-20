extends SceneTree
const Title=preload("res://opening.tscn")
func _initialize():run.call_deferred()
func run():
	var h=Title.instantiate()
	root.add_child(h)
	h.slots.directory="user://atlas"
	DirAccess.make_dir_recursive_absolute(h.slots.directory)
	await process_frame
	for id in h.Profiles.ROWS:
		h._start_game(id)
		await process_frame
		var g=h.game
		if id in ["ming","urano"]:
			var local_hull := "haicang" if id=="ming" else "red_seal"
			assert(g._fleet_class==local_hull)
			# Quanzhou only records the hull after the player signs at the yard.
			assert(g._ship==(id=="urano") and g.notes.ships.has(local_hull)==g._ship)
			assert(g.chart.known(37,18) and not g.chart.known(4,8))
			assert(g.chart.surveyed==130 and g.chart.pending==0)
			var legacy:Dictionary=g.to_save()
			legacy.chart=g.Cartography.new().save_state()
			var migrated=h.Opening.new()
			assert(migrated.restore(legacy) and migrated.chart.known(4,8))
		else:
			assert(g.chart.known(4,8))
		for j in 5:
			h._open_voyage_log(j)
			await process_frame
			assert(h._port_popup.has_node(h._port_popup.get_path_to(h._port_popup.find_child("JournalTab%d"%j,true,false))))
			preload("res://voyage_folio.gd").open(h,j)
			await process_frame
			assert(h._port_popup.name=="VoyageFolio")
		h._close_port_popup()
		h._open_voyage_chart()
		await process_frame
		var map=h._port_popup.find_child("ChartAtlas",true,false)
		assert(map!=null and not map.points.is_empty())
		if id in ["ming","urano"]:
			assert(map.points[map.index].id==g.current_port_id())
			assert(map.scale_level==3 and map.center.distance_to(map.actual)<1.0)
		map.move(1)
		map.zoom()
		map.mark()
		var dest:int=g.notes.target
		assert(dest>=0)
		for i in 6:
			map.switch(i,dest)
			map.move(1)
			await process_frame
		map.switch(0,dest)
		assert(map.points[map.index].id==dest)
		var data:Dictionary=JSON.parse_string(JSON.stringify(g.to_save()))
		var copy=h.Opening.new()
		assert(copy.restore(data))
		assert(copy.notes.target==dest)
		data.erase("pilot")
		assert(copy.restore(data) and copy.notes.target==-1)
		data.pilot={"mark":10000}
		assert(not copy.restore(data))
		# Port IDs and village IDs overlap. Never interpret a village as an expansion port.
		var seen:=false
		for village in g.discoveries.village_records():
			if g.discoveries.site_locked(village):continue
			var site:=int(village.id)
			g.discoveries.scan(Vector2(village.x,village.y))
			if not g.discoveries.has_sighted(site):continue
			map.switch(5,site)
			assert(map.points[map.index].id==site)
			map.mark()
			assert(g.notes.target==-1 and g.notes.destination_site==site)
			map.switch(0,-1)
			assert(map.current_mark()==-1)
			map.home()
			assert(map.layer==5 and map.points[map.index].id==site)
			var tagged:Dictionary=JSON.parse_string(JSON.stringify(g.to_save()))
			assert(copy.restore(tagged))
			assert(copy.notes.destination(copy).id==site)
			tagged.pilot.mark=5
			assert(not copy.restore(tagged))
			tagged.pilot.mark=-1
			tagged.pilot.site=60000
			assert(not copy.restore(tagged))
			map.mark()
			assert(g.notes.destination_site==-1)
			seen=true
			break
		assert(seen)
		h._close_port_popup()
		print("CHART ",id," ",dest)
	h.queue_free()
	await process_frame
	print("PC_ATLAS_OK")
	quit()