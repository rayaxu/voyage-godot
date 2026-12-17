extends "res://tests/merchant_old_hull_qa.gd"

func frames(n:=4)->void:
	for i in n:await process_frame

func screenshot(title:String)->void:
	await frames()
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(OS.get_environment("APPDATA")+"/"+title+".png")==OK)

func run():
	var host=preload("res://opening.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	host.slots.directory="user://old_ship_%s"%OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(host.slots.directory)
	host.music.set_muted(true)
	await frames()
	host._start_game("joao")
	var g=sale()
	g._advance_bank_calendar(200)
	assert(history(g).keel.phase=="sale")
	assert(g.merchant_board.state.world.issues.any(func(item):return str(item.news).contains(history(g).keel.name)))
	var labels:=["赎回空船","取回船钟","道别"]
	for i in 3:
		host.game=resume(g)
		host.page="play"
		host._render()
		await frames()
		host.MerchantRealmView.show_voyage_events(host)
		await frames()
		var action:Button
		for button in host._port_popup.find_children("*","Button",true,false):
			if button.text.begins_with(labels[i]):action=button
		assert(action and action.is_visible_in_tree() and not action.disabled)
		action.grab_focus()
		if i==0:await screenshot("old")
		for pressed in [true,false]:
			var k:=InputEventKey.new()
			k.keycode=KEY_ENTER
			k.pressed=pressed
			Input.parse_input_event(k)
			await frames(2)
		await screenshot("old%d"%i)
		assert(history(host.game).keel.phase==["bought","bell","left"][i])
		assert(is_instance_valid(host._port_popup))
		resume(host.game)
		host._close_port_popup()
		await frames()
	host.music.stop()
	host.music.stream=null
	host.queue_free()
	await create_timer(0.15).timeout
	print("OLD_SHIP_VIEW_OK all 3 choices")
	quit()
