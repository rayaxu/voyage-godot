extends "res://tests/merchant_canals_qa.gd"

func wait_frames(n:=4)->void:
	for i in n:await process_frame

func snap(title:String)->void:
	await wait_frames()
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(OS.get_environment("APPDATA")+"/"+title+".png")==OK)

func key(code:Key)->void:
	for pressed in [true,false]:
		var k:=InputEventKey.new()
		k.keycode=code
		k.pressed=pressed
		Input.parse_input_event(k)
		await wait_frames(3)

func _run()->void:
	var host=preload("res://opening.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	host.slots.directory="user://gate_%s"%OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(host.slots.directory)
	host.music.set_muted(true)
	await wait_frames()
	host._start_game("joao")
	var base:=ready_game()
	base._advance_bank_calendar(120)
	for p in [75,47]:
		var g:=resume(base)
		visit(g,p)
		host.game=g
		host.page="play"
		host._render()
		await wait_frames()
		host._open_trade_convoys()
		await wait_frames()
		var panel=host._port_popup.find_child("TradeConvoyLedger",true,false)
		assert(is_instance_valid(panel) and panel._resident)
		if p==75:
			assert(panel._route.get_item_text(1).contains("苏伊士"))
			panel._route.select(1)
			panel._route.item_selected.emit(1)
		panel._capital.value=40000
		panel._dispatch.grab_focus()
		await snap(str(p)+"_quote")
		assert(panel._quote.text.contains("去程") and panel._quote.text.contains("换货"))
		assert(panel._quote.text.contains("回程") or panel._quote.text.contains("回货"))
		assert(panel._quote.get_global_rect().end.y<=panel._dispatch.get_global_rect().position.y)
		assert(panel._dispatch.is_visible_in_tree() and not panel._dispatch.disabled)
		assert(host.get_viewport_rect().encloses(panel._dispatch.get_global_rect()))
		await key(KEY_ENTER)
		assert(g.trade_convoys.snapshot().size()==1)
		assert(g.trade_convoys.snapshot()[0].branch.wide==(p==75))
		host._close_port_popup()
		g._advance_bank_calendar(1)
		host._open_trade_convoys()
		await snap(str(p)+"_depart")
		resume(g)
		host._close_port_popup()
		await wait_frames()
	host.music.stop()
	host.music.stream=null
	host.queue_free()
	await create_timer(0.2).timeout
	print("CANAL_DISPATCH_UI_OK")
	quit()
