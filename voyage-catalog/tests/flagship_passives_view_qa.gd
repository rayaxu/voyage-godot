extends "res://tests/flagship_passives_qa.gd"

func wait_frames():
	for i in 5:await process_frame

func run():
	var host=preload("res://opening.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	host.slots.directory="user://perk_test_%s"%OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(host.slots.directory)
	host.music.set_muted(true)
	await wait_frames()
	host._start_game("joao")
	for model in ["variant_jp_3","variant_ot_2","variant_en_2"]:
		var g:=lead(model)
		g._yard_fittings["flagship"]={"name":Registry.entries[model].name}
		g.location="sea"
		g.merchant_realm.depart(0)
		g.merchant_realm.dock(2,10)
		g.merchant_realm.depart(2)
		host.game=g
		host.page="play"
		host._render()
		await wait_frames()
		host._open_sail_ship_info()
		await wait_frames()
		var seen:=false
		for line in host._port_popup.find_children("*","Label",true,false):
			if line.text.contains(Registry.entries[model].ability):
				assert(line.is_visible_in_tree() and host.get_viewport_rect().encloses(line.get_global_rect()))
				if model=="variant_jp_3":assert(line.text.contains("里斯本"))
				seen=true
		assert(seen)
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			assert(root.get_texture().get_image().save_png(OS.get_environment("APPDATA")+"/"+model+".png")==OK)
		var book=host._port_popup.find_child("FleetBook",true,false)
		assert(book.index==0 and book.picture.texture!=null)
		for pressed in [true,false]:
			var key:=InputEventKey.new()
			key.keycode=KEY_RIGHT
			key.pressed=pressed
			root.push_input(key,true)
		await wait_frames()
		assert(book.index==1 and book.title.text=="远星")
		for pressed in [true,false]:
			var joy:=InputEventJoypadButton.new()
			joy.button_index=JOY_BUTTON_RIGHT_SHOULDER
			joy.device=7
			joy.pressed=pressed
			root.push_input(joy,true)
		await wait_frames()
		assert(book.index==2 and book.title.text=="海鸥")
		host._close_port_popup()
		await wait_frames()
	host.music.stop()
	host.music.stream=null
	host.queue_free()
	await create_timer(0.2).timeout
	print("FLAGSHIP_PANEL_OK")
	quit()
