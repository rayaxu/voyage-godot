extends "res://tests/gamepad_qa.gd"

func _run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(960,540)
	_viewport.gui_embed_subwindows = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view = OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory = "user://transfer-qa"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.md_ui.switch(true)
	_view.get_node("VoyageGamepad").circle_accept = true
	print("Connected pads ",Input.get_connected_joypads())
	await _settle()
	await _limits()
	await _alternate(false)
	await _alternate(true)
	await _edge_cases(false)
	await _edge_cases(true)
	for sea in [false,true]:
		for pad in [false,true]:
			await _exercise(sea,pad)
	await _finish()


func _fleet(sea: bool) -> Game:
	var game := _fixture("pier" if sea else "square")
	game._departed = true
	game.sailing_lesson_seen = true
	game.sailing_weather.seed = 1
	var model := Game.FleetYard.Shipyard.native_shipyard_model("caravela_latina")
	game._append_yard_vessel("qa-escort","caravela_latina",model.merged({"name":"晨星号"},true))
	game._set_escort_crew(game.fleet_prizes[0],8)
	if sea: _check(game.act("sail") and game.act("confirm_sail") and game.is_at_sea(),"depart")
	return game


func _limits() -> void:
	var g := _fleet(false)
	var cap := g.sailor_capacity(1)
	var initial := g.to_save()
	for args in [[0,0,1],[-1,0,1],[0,2,1],[0,1,0],[1,0,-1],[0,1,20],[1,0,9]]:
		_check(not g.transfer_town_sailors(args[0],args[1],args[2]) and g.to_save()==initial,"refused %s"%str(args))
	g._set_escort_crew(g.fleet_prizes[0],cap-1)
	_check(g.sailor_transfer_limit(0,1)==1 and not g.transfer_town_sailors(0,1,2),"one berth left")
	_check(g.transfer_town_sailors(0,1,1) and g.sailor_transfer_limit(0,1)==0,"full")
	await _mount(g)
	_view._open_sailor_transfer(_view._close_port_popup)
	await _settle()
	_check(_view._port_popup.find_child("ConfirmSailors",true,false).disabled,"full disables confirmation")
	await _shot("full")
	_view._close_port_popup()
	g._set_escort_crew(g.fleet_prizes[0],0)
	_check(g.transfer_town_sailors(0,1,3) and g.transfer_town_sailors(1,0,3) and g.fleet_prizes[0].staff==0,"outfit and empty escort")
	var a := _fleet(true)
	_check(not a.transfer_town_sailors(0,1,1) and a.sailor_transfer_limit(1,0)==7,"no port command at sea")


func _tap(code: Key) -> void:
	_key(code)
	await _settle()


func _mouse(item: Control) -> void:
	var point := item.get_global_transform_with_canvas() * (item.size * 0.5)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	_viewport.push_input(motion,true)
	await process_frame
	_click(point,MOUSE_BUTTON_LEFT)
	await _settle()


func _by_text(caption: String) -> Button:
	for b in _view.find_children("*","Button",true,false):
		if b.is_visible_in_tree() and b.text==caption: return b
	return null


func _open(sea: bool,pad: bool) -> bool:
	if pad: await _press_pad(JOY_BUTTON_X)
	else: await _tap(KEY_B)
	if not _check(is_instance_valid(_view._command_overlay),"command menu"): return false
	var tile := _view._command_overlay.find_child("sail" if sea else "crew",true,false)
	if pad:
		await _press_pad(JOY_BUTTON_DPAD_UP if sea else JOY_BUTTON_DPAD_LEFT)
		await _press_pad(JOY_BUTTON_B)
	else: await _mouse(tile)
	await _shot("orders_sea" if sea else "orders_town")
	var choice := _by_text("调配水手")
	if not _check(choice!=null,"sailor menu entry"):return false
	if pad:
		if sea: await _press_pad(JOY_BUTTON_DPAD_RIGHT)
		for i in 8:
			if choice.has_focus():break
			await _press_pad(JOY_BUTTON_DPAD_DOWN)
		if not _check(choice.has_focus(),"dpad reaches transfer"):return false
		await _press_pad(JOY_BUTTON_B)
	else: await _mouse(choice)
	return _check(is_instance_valid(_view._port_popup) and _view._port_popup.name=="SailorTransferPanel","transfer is visible")


func _exercise(sea: bool,pad: bool) -> void:
	var tag:=("sea" if sea else "port")+("_pad" if pad else "_mouse")
	print("ROUTE ",tag)
	_view._close_port_popup()
	var game := _fleet(sea)
	await _mount(game)
	if sea: _view.sea._application_suspended=true
	if not await _open(sea,pad): return
	var sheet = _view._port_popup.find_child("SailorCount",true,false).get_parent().get_parent()
	var total := game._fleet_crew_count()
	var gold := game.balance
	var old := game._sailors
	var from := 0
	var amount := 3
	if pad:
		await _press_pad(JOY_BUTTON_DPAD_RIGHT)
		_check(sheet.origin==1 and sheet.destination==0,"swap ships")
		from=1
		await _press_pad(JOY_BUTTON_DPAD_DOWN)
		await _press_pad(JOY_BUTTON_DPAD_DOWN)
		_check(sheet.labels[2].has_focus(),"count focus")
		for i in 2: await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	else:
		await _mouse(sheet.labels[2].get_parent().get_child(3))
		_check(sheet.amount==2,"plus once")
		await _tap(KEY_RIGHT)
	_check(sheet.amount==amount and game._sailors==old,"draft only")
	await _shot(tag+"_before")
	if pad:
		await _press_pad(JOY_BUTTON_B)
		_check(sheet.apply.has_focus(),"confirm focus")
		await _press_pad(JOY_BUTTON_B)
	else:
		await _mouse(sheet.apply)
	print("RECEIPT ",sheet.status.text)
	_check(sheet.apply.disabled and sheet.amount==0,"no repeated transfer on double press")
	await _shot(tag+"_after")
	var expected := old+amount if from==1 else old-amount
	var escort: Dictionary = game.fleet_prizes[0]
	_check(game._sailors==expected and escort.staff==total-expected and escort.crew==escort.staff,"both ships changed once")
	_check(game._fleet_crew_count()==total and game.balance==gold,"crew and cash conserved")
	var autos:=_view.slots.candidates("auto")
	var restored:=Game.new()
	_check(not autos.is_empty() and restored.restore(autos[0].game) and restored.is_at_sea()==sea and restored._sailors==expected and restored.fleet_prizes[0].staff==total-expected,"autosave reload")
	if pad:
		await _press_pad(JOY_BUTTON_DPAD_LEFT)
		await _press_pad(JOY_BUTTON_A)
	else:
		await _mouse(sheet.maximum)
		await _tap(KEY_ESCAPE)
	_check(game._sailors==expected and is_instance_valid(_by_text("调配水手")),"cancel back without second transfer")
	_view._close_port_popup()
	await _settle()



func _alternate(sea: bool) -> void:
	_view._close_port_popup()
	var game := _fleet(sea)
	await _mount(game)
	if sea: _view.sea._application_suspended=true
	var tag := "atsea" if sea else "ashore"
	_view._open_cargo_menu()
	await _settle()
	await _mouse(_by_text("积货编成"))
	await _settle()
	await _shot(tag+"_formation")
	var button := _by_text("调配水手")
	if not _check(is_instance_valid(button),tag+" formation link"):return
	await _mouse(button)
	if not _check(is_instance_valid(_view._port_popup) and _view._port_popup.name=="SailorTransferPanel",tag+" formation opens transfer"):
		_view._close_sea_commands()
		return
	var sheet = _view._port_popup.find_child("SailorCount",true,false).get_parent().get_parent()
	await _mouse(sheet.labels[2])
	_check(sheet.labels[2].has_focus(), "click count to type")
	for digit in "12".to_ascii_buffer():
		for down in [true,false]:
			var event := InputEventKey.new()
			event.keycode=digit
			event.unicode=digit
			event.pressed=down
			_viewport.push_input(event,true)
		await _settle()
	_check(sheet.amount==12,"type 12")
	var total := game._fleet_crew_count()
	await _tap(KEY_ENTER)
	await _tap(KEY_ENTER)
	_check(game.fleet_prizes[0].staff==20 and game._fleet_crew_count()==total,tag+" keyboard confirm")
	await _tap(KEY_ESCAPE)
	await _settle()
	if sea:
		_check(is_instance_valid(_view._sea_commands_panel) and _view.sea.dialogue_paused,"return to paused formation")
		_view._close_sea_commands()
	else:
		_check(is_instance_valid(_view._port_popup) and _view._port_popup.name=="CargoFormationPanel","return to cargo")
		_view._close_port_popup()
	_view._open_crew_allocation()
	await _settle()
	await _shot(tag+"_crew")
	if _check(is_instance_valid(_by_text("调配水手")),"roster shortcut"):
		await _mouse(_by_text("调配水手"))
		await _tap(KEY_ESCAPE)
		_check(is_instance_valid(_view._port_popup) and _view._port_popup.name=="CrewCommandsPanel","return to roster")
	_view._close_port_popup()



func _edge_cases(sea: bool) -> void:
	var game := _fleet(sea)
	var model := Game.FleetYard.Shipyard.native_shipyard_model("caravela_latina")
	for i in range(2,10):
		game._append_yard_vessel("ship%d"%i,"caravela_latina",model.merged({"name":"护航船第%d艘"%i},true))
		game._set_escort_crew(game.fleet_prizes[i-1],i)
	var before := game._fleet_crew_count()
	var gold := game.balance
	var stock := game.ship_supply(0,"water")
	game.fleet_prizes[8].cargo["3"]=2
	await _mount(game)
	if sea: _view.sea._application_suspended=true
	_view._open_sailor_transfer(_view._close_port_popup)
	await _settle()
	var sheet = _view._port_popup.find_child("SailorCount",true,false).get_parent().get_parent()
	await _press_pad(JOY_BUTTON_DPAD_LEFT)
	_check(sheet.origin==9 and sheet.destination==1,"tenth ship to second ship")
	await _press_pad(JOY_BUTTON_DPAD_DOWN)
	await _press_pad(JOY_BUTTON_DPAD_DOWN)
	await _press_pad(JOY_BUTTON_DPAD_LEFT)
	var max_count:=8 if sea else 9
	_check(sheet.amount==max_count,"maximum respects last sailor")
	await _press_pad(JOY_BUTTON_B)
	await _press_pad(JOY_BUTTON_B)
	_check(game.fleet_prizes[8].staff==9-max_count and game.fleet_prizes[0].staff==8+max_count and game._sailors==20,"maximum applied between escorts")
	_check(game.balance==gold and game.ship_supply(0,"water")==stock and game._fleet_crew_count()==before and game.fleet_prizes[8].cargo.get("3")==2,"cargo, supplies, gold and crew unchanged")
	await _shot("last_sea" if sea else "last_port")
	_view._close_port_popup()
	await _settle()
	var solo := _fixture()
	await _mount(solo)
	_view._open_sailor_transfer(_view._close_port_popup)
	await _settle()
	_check(not is_instance_valid(_by_text("确认调配")),"single vessel cannot transfer")
	await _press_pad(JOY_BUTTON_A)
	_check(not is_instance_valid(_view._port_popup),"single vessel can cancel")
