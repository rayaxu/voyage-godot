extends "res://tests/east_streets_qa.gd"
func _run()->void:
	preload("res://tests/replay_input.gd").isolate_helm()
	active="ming"
	out="user://firstship_"+str(OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	record=FileAccess.open(out+"/walk.tsv",FileAccess.WRITE)
	host=preload("res://opening.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	host.music.set_muted(true)
	host.slots.directory=out+"/slots"
	DirAccess.make_dir_recursive_absolute(host.slots.directory)
	await settle()
	host.md_ui.switch(true)
	host._start_game("ming")
	await settle()
	var g=host.game
	assert(not g._ship and g._sailors==0 and host._east_page.place=="tavern")
	assert(g._food_tenths==0 and g._water_tenths==0)
	assert(host._east_page.who.text=="老水手")
	for i in 96:
		if not is_instance_valid(host._east_page):break
		await press_button(JOY_BUTTON_A)
	assert(not g._ship and not is_instance_valid(host._east_page))
	assert(host._save("manual"))
	host._load_slot("manual")
	await settle(5)
	g=host.game
	assert(not g._ship and g.east.first_choice==0 and not g.act("sail"))
	assert(host.port_ui.player_cell()==g.facility_steps()[1])
	if not await enter(2):return
	assert(strides>0 and host._east_page.place=="shipyard" and not g._ship)
	for i in 160:
		if not is_instance_valid(host._east_page):break
		await press_button(JOY_BUTTON_A)
	assert(g._ship and g._sailors==30 and g._food_tenths==360 and g._water_tenths==360)
	assert(g.crew_officer("flagship","accountant")=="yuxi")
	assert(g.notes.ships.has("haicang") and g._fleet_class=="haicang")
	assert(g.east.step==1 and host.port_ui.player_cell()==g.facility_steps()[2])
	assert(not g.east.finish(g,0))
	assert(host._save("manual"))
	host._load_slot("manual")
	await settle(5)
	g=host.game
	assert(g._ship and g._sailors==30 and g.east.step==1)
	if not await enter(3):return
	assert(g.act("sail") and g.act("confirm_sail"))
	print("MING_FIRST_SHIP_OK ",strides," steps ",g.ship_name," ",g._fleet_class)
	record.close()
	await close_campaign()
	quit()
