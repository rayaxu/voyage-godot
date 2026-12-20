extends "res://tests/east_continuous_qa.gd"
## Short fixture to exercise all ten combat UIs, not a campaign run.
func _run()->void:
	preload("res://tests/replay_input.gd").isolate_helm()
	pad_mode=true
	gpu=DisplayServer.get_name()!="headless"
	out="user://combat_pad_"+str(OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	record=FileAccess.open(out+"/combat.log",FileAccess.WRITE)
	host=preload("res://opening.tscn").instantiate()
	root.add_child(host)
	if pad_mode: host.get_node("VoyageGamepad").circle_accept=false
	current_scene=host
	host.slots.directory=out+"/slots"
	DirAccess.make_dir_recursive_absolute(host.slots.directory)
	host.music.set_muted(true)
	await settle()
	for scene_id in Conflict.SCENES:
		active="urano" if scene_id.begins_with("urano") else "ming"
		host._start_game(active)
		var g=host.game
		if active=="ming":g.receive_longwind()
		for i in g.east.BOOK.data[active].size():
			var chapter:Dictionary=g.east.BOOK.data[active][i]
			if chapter.get("battle","")==scene_id or chapter.get("continuation",{}).get("battle","")==scene_id:
				g.east.step=i
				if chapter.has("continuation"):g.east.first_choice=0
				break
		g.east.armada=active=="ming" and g.east.step>=10
		g.east.choices="0".repeat(g.east.step)
		assert(g.east.encounter(g)==scene_id)
		var event=g.east.current(g)
		g._departed=true
		g.location="regional_pier"
		g.regional_id=int(event.port)
		if scene_id=="ming1":
			g.balance=Game.East.MING_FIRST_BATTLE_GOLD
			host._render()
			await settle(4)
			assert(host._east_page.scene.voyage_key=="ming_muster")
			for cue in host._east_page.scene.lines.size():await press_button(JOY_BUTTON_A)
			assert(not is_instance_valid(host._east_page))
			host._act("sail")
			await settle(4)
			assert(host._port_popup.name=="EscortOrders")
			await press_button(JOY_BUTTON_B)
			assert(not g.east.ready(g) and not is_instance_valid(host._port_popup))
			host._act("sail")
			await settle(4)
			await press_button(JOY_BUTTON_DPAD_DOWN)
			await press_button(JOY_BUTTON_A)
			assert(g.east.ready(g))
		if event.has("slot"):
			assert(g.act("enter_harbor_town"))
			assert(g.act("door_"+str(int(event.slot))))
			if g._denied_facility_slot>=0:assert(g.act("wait_open"))
		while g.east.bonds.pending(g):
			var data=g.east.bonds.scene_data(g)
			assert(g.east.bonds.finish(g,data.bond_index,0))
		host.crt=scene_id in ["ming1","urano9"]
		host._render()
		await settle(4)
		assert(host._east_page.scene.approach)
		for cue in host._east_page.scene.lines.size():await press_button(JOY_BUTTON_A)
		assert(host._east_page is Conflict)
		await battle(host._east_page)
		var live=host._east_page
		await press_button(JOY_BUTTON_B)
		assert(live==host._east_page and g.east.ready(g))
	assert(hits==10)
	print("EAST_COMBAT_PAD_OK ",hits," battles, ",pad_presses," button pairs")
	host.music.set_muted(false)
	host.music.stop()
	host.music.stream=null
	host.queue_free()
	if gpu:OS.delay_msec(160)
	await settle(10)
	quit()
