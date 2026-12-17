extends "res://tests/merchant_ship_contract_qa.gd"
var host

func frames(n:=6):
	for i in n:await process_frame

func snapshot(tag:String):
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(OS.get_environment("APPDATA")+"/"+tag+".png")==OK)

func pick(btn):
	assert(btn!=null and btn.is_visible_in_tree() and not btn.disabled,str(btn))
	btn.grab_focus()
	await frames(3)
	for pressed in [true,false]:
		var key:=InputEventKey.new()
		key.pressed=pressed
		key.keycode=KEY_ENTER
		root.push_input(key,true)
		await process_frame
	await frames()

func choose(parent,caption:String):
	var options:=[]
	for b in parent.find_children("*","Button",true,false):
		options.append(b.text)
		if b.text==caption:
			await pick(b)
			return
	assert(false,str(options))

func run():
	host=preload("res://opening.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	host.slots.directory="user://bill_test_%s"%OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(host.slots.directory)
	host.music.set_muted(true)
	await frames()
	host._start_game("joao")
	var g=setup()
	prepare_yard(g)
	g.yard_lesson_seen=true
	g._departed=true
	host.game=g
	host.page="play"
	host._render()
	await frames()
	for tick in 160:
		if host._facility_arrived:break
		await process_frame
	var room=host._live_stage
	var occupied:Dictionary=room._occupied_cells("captain")
	print("ACTORS ",occupied)
	var actor=occupied.keys()[0]
	for pos in occupied:
		if pos.y<actor.y:actor=pos
	room._tap_walk(room._room_layer.get_global_transform_with_canvas()*room._foot_at(actor))
	for tick in 180:
		await process_frame
		if host.md_ui.menu_open:break
	await frames(8)
	if host.md_ui.menu_open and host.md_ui.counter.actions.get_child(0).text=="继续":
		await pick(host.md_ui.counter.actions.get_child(0))
	print("COUNTER ",host.md_ui.counter," ",host.md_ui.menu_open)
	await snapshot("ship_counter")
	assert(host.md_ui.counter!=null)
	await choose(host.md_ui.counter,"异地船务")
	assert(host._port_popup!=null)
	await snapshot("war_order")
	await pick(host._port_popup.find_child("OpenCharterTransfer",true,false))
	await snapshot("alternate")
	await choose(host._port_popup,"返回")
	await pick(host._port_popup.find_child("ReviewShipRefund",true,false))
	await snapshot("refund")
	var back=root.gui_get_focus_owner()
	assert(back is Button and back.text=="返回",str(back))
	await pick(back)
	assert(g.merchant_realm.reserved()==1)
	await pick(host._port_popup.find_child("ReviewShipRefund",true,false))
	var cash=g.balance
	var q=Bills.cancellation(g)
	await pick(host._port_popup.find_child("ConfirmShipRefund",true,false))
	assert(g.merchant_realm.reserved()==0 and g.balance==cash+q.cash)
	await snapshot("after")
	at(g,0,6)
	assert(g.merchant_realm.action(g,"withdraw")!="")
	at(g,0,2)
	var sources=host._port_popup.find_child("ShipSources",true,false)
	sources.item_selected.emit(1)
	await frames()
	for order in [1,0]:
		var sort_box=host._port_popup.find_child("YardSort",true,false)
		sort_box.item_selected.emit(order)
		await frames()
		var choices=host._port_popup.find_child("YardModels",true,false)
		assert(choices.item_count>2)
		var previous=0
		for i in range(1,choices.item_count):
			var quote=g.merchant_realm.order_quote(g,1,choices.get_item_metadata(i),"teak")
			var number=quote.total if order==0 else quote.transit+quote.days
			assert(number>=previous)
			previous=number
		choices.item_selected.emit(1)
		await frames()
	await snapshot("new_order")
	var order_btn=host._port_popup.find_child("PlaceShipOrder",true,false)
	g.merchant_realm.state.discount=true
	await pick(order_btn)
	assert(g.merchant_realm.reserved()==0)
	await pick(host._port_popup.find_child("PlaceShipOrder",true,false))
	assert(g.merchant_realm.reserved()==1 and g.merchant_realm.state.order.service_fee==0)
	await snapshot("ordered")
	await choose(host._port_popup,"返回")
	assert(not is_instance_valid(host._port_popup) and host.md_ui.counter.is_visible_in_tree())
	host.music.stop()
	host.music.stream=null
	host.queue_free()
	await create_timer(0.2).timeout
	print("SHIP_REFUND_VIEW_OK")
	quit()
