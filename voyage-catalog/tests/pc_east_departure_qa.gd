extends "res://tests/r10_menus_rooms_qa.gd"

var folder: String

func _run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	folder = "" if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(960,540)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view = OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory = "user://east11-campaign"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.md_ui.switch(true)
	await _settle()
	await opening("urano")
	await opening("ming")
	_finish()

func shot(label: String) -> void:
	if folder.is_empty() or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	_check(image.save_png(folder+"/"+label+".png")==OK,"captured "+label)

func finish_dialogue() -> void:
	for line in 110:
		var scene := _view._east_page
		if not is_instance_valid(scene):
			break
		_key(KEY_ENTER)
		await _settle()

func opening(id: String) -> void:
	_view._return_to_title()
	await _settle()
	_view._start_game(id)
	await _settle()
	var g := _view.game
	await shot(id+"-start")
	var local_hull := "haicang" if id=="ming" else "red_seal"
	_check(g._fleet_class==local_hull and g._ship==(id=="urano") and g.chart.surveyed==130
		and g.chart.pending==0 and g.chart.known(37,18) and not g.chart.known(4,8),id+" initial hull and chart")
	await finish_dialogue()
	if id=="ming":
		_check(not g._ship, "Ming owns no vessel during Quanzhou opening")
		_view._act("door_2")
		await _settle()
		await finish_dialogue()
		_check(g._ship and g._fleet_class=="haicang" and g.east.step==1,"Ming claimed local ship at yard")
	await chart(id)
	if g._open_facility_slot()!=3:
		_view._act("door_3")
		await _finish_entry()
	_view._act("sail")
	await _settle()
	_view._act("confirm_sail")
	await _settle()
	_check(g.is_at_sea(),id+" left the home port")
	if g.is_at_sea():
		var sea = _view.sea
		var actual: Texture2D = sea._flagship_sheet()
		_check(actual!=sea.SHIP_SPRITES and actual==sea.RegionalHelm.for_model(local_hull,sea.SHIP_SPRITES),id+" regional silhouette on chart")
		_check(sea.RegionalHelm.for_model("caravela_latina",sea.SHIP_SPRITES)==sea.SHIP_SPRITES,"unmodified native sprite")
		var pixels:=actual.get_image()
		var seen:={}
		for dir in 8:
			for frame in 2:
				var tile:=pixels.get_region(Rect2i(16*dir,16*frame,16,16))
				_check(tile.get_used_rect().size.y>=14 and tile.get_used_rect().size.x>=10,"%s visible hull %d/%d"%[id,dir,frame])
				seen[tile.get_data()]=true
		_check(seen.size()==16,"eight headings, two sail frames")
		await shot(id+"-home-sea")
		_view._open_sail_ship_info()
		await _settle()
		await shot(id+"-home-flagship")
		_view._close_port_popup()
		await _settle()
		if id=="ming":
			await test_escort(g)

func chart(id: String) -> void:
	_view._open_voyage_chart()
	await _settle()
	var atlas := _view._port_popup.find_child("ChartAtlas",true,false)
	_check(atlas!=null and atlas.scale_level==3 and atlas.points[atlas.index].id==_view.game.current_port_id(),
		id+" chart is regional and focused on the home port")
	print("CHART ",id," center ",atlas.center," actual ",atlas.actual," current ",_view.game.current_port_id())
	await shot(id+"-chart-east")
	atlas.zoom()
	await _settle()
	await shot(id+"-chart-world")
	_view._close_port_popup()
	await _settle()

func test_escort(g: Game) -> void:
	g.balance=29999
	_check(g.dock_foreign("port_130"),"Fuzhou first entry with 29999")
	_view._render()
	await _settle()
	_check(not is_instance_valid(_view._east_page),"29999 does not trigger the first-battle briefing")
	_view._act("door_3")
	await _finish_entry()
	_view._act("sail")
	await _settle()
	_view._act("confirm_sail")
	await _settle()
	_check(g.is_at_sea(),"depart Fuzhou before cash threshold")
	g.balance=30000
	_check(g.dock_foreign("port_130"),"Fuzhou returns with 30000")
	_view._render()
	await _settle()
	if not _check(is_instance_valid(_view._east_page) and _view._east_page.scene.voyage_key=="ming_muster",
			"exactly 30000 on reentry triggers 李美华"):
		return
	await shot("fuzhou-30000-briefing")
	await finish_dialogue()
	_check(g.east.ming_briefed and not g.east.ready(g),"briefing leaves the flotilla free to refit")
	_view._act("door_2")
	await _finish_entry()
	_check(g._open_facility_slot()==2,"shipyard remains accessible")
	await shot("fuzhou-after-briefing-yard")
	g.balance=4900
	_check(_view._save("manual"),"save after spending")
	_view._load_slot("manual")
	await _settle()
	g=_view.game
	_check(g.east.ming_briefed and g.balance==4900,"briefing retained after spending and reloading")
	if g._open_facility_slot()==2:
		_view._port_dock_command("context")
		await _settle()
	_view._act("door_3")
	await _finish_entry()
	_view._act("sail")
	await _settle()
	print("PIER ",g.location," slot ",g._open_facility_slot()," allowed ",g.east.can_escort(g)," popup ",_view._port_popup)
	if not _check(is_instance_valid(_view._port_popup) and _view._port_popup.name=="EscortOrders","escort choice at pier"):
		return
	await shot("fuzhou-escort-choice")
	await _press(_button_text(_view._port_popup,"留港整备"),"choose to stay and refit")
	_check(not g.east.ready(g) and not g.is_at_sea(),"stay returns to pier")
	_view._act("sail")
	await _settle()
	await _press(_button_text(_view._port_popup,"出港护粮（海战）"),"choose escort")
	_check(g.east.ready(g) and is_instance_valid(_view._east_page),"escort triggers the first-battle approach")
	await shot("fuzhou-escort-approach")
	for advance in 16:
		if is_instance_valid(_view._east_page) and _view._east_page.find_child("EastConflictBriefing",true,false)!=null: break
		_key(KEY_ENTER)
		await _settle()
	_check(is_instance_valid(_view._east_page) and _view._east_page.find_child("EastConflictBriefing",true,false)!=null,"first naval battle briefing is reachable after refit")
	await shot("fuzhou-first-battle-briefing")
