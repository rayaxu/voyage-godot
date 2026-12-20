extends "res://tests/pc_street_contact_qa.gd"
const ACTORS=preload("res://rpg_stage/actor_sprite_bank.gd")
var stage:PortUI
var gpu:=false
var err_count:=0
var frames_out:=0

func check(condition:bool,label:String)->void:
	if not condition:
		push_error("PIXEL_FAIL "+label)
		err_count+=1

func shoot(tag:String)->void:
	await _settle()
	if not gpu:return
	await RenderingServer.frame_post_draw
	var pic:=_viewport.get_texture().get_image()
	var err:=pic.save_png(OS.get_cmdline_user_args()[0].path_join(tag+".png"))
	check(err==OK,"save "+tag)
	frames_out+=1

func select_mode(n:int)->void:
	_view._select_display(n)
	await _settle()
	check(_view._pixels.visible==(n>=2),"MD veil "+str(n))
	for mask in get_nodes_in_group("voyage_crt_masks"):
		if _view.is_ancestor_of(mask):
			check(mask.visible==(n==0),"legacy mask "+str(n))
	for art in get_nodes_in_group("voyage_display_art"):
		if _view.is_ancestor_of(art):
			check((art.material==_view._hd_material)==(n==1),"Scale4x material "+str(n))

func _run() -> void:
	gpu=DisplayServer.get_name()!="headless"
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport=SubViewport.new()
	_viewport.size=Vector2i(960,540)
	_viewport.gui_embed_subwindows=true
	_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view=OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory="user://test-portrait"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	await _settle()
	_view.md_ui.switch(true)
	var g:=_fixture("square",17)
	_view._pending_town_scene=""
	_view._completed_replays.clear()
	_view.game=g
	_view.street_cell=Vector2i(27,19)
	_view.page="play"
	_view._render()
	await _settle()
	stage=_view.port_ui
	if not is_instance_valid(stage):
		quit(2)
		return
	stage.set_process(false)
	stage.bind_live_state({"clock_tick":17,"spawn_cell":Vector2i(27,19)})
	stage.player_dir="down"
	stage.walk_anim_t=0
	stage._update_player_sprite()
	stage._update_world_camera(true)
	stage._conversation_markers.visible=false
	for i in stage._npc_nodes.size():
		stage._npc_nodes[i].visible=i==0
	for mode in [2,3,1,0]:
		await select_mode(mode)
		pose()
		await shoot("street_%d"%mode)
		print("STREET ",mode," ",stage._world_frame.size," ",stage._world_root.scale," ",stage._world_root.position)
		if mode>=2:check(stage._world_root.scale==Vector2(1.5,1.5),"3x town")
	await select_mode(2)
	for dims:Vector2i in [Vector2i(1280,720),Vector2i(1600,900),Vector2i(1920,1080),Vector2i(960,540)]:
		_viewport.size=dims
		await _settle()
		pose()
		var pitch:float=stage._world_root.scale.y*2.0
		check(pitch==roundf(pitch),"whole street pitch "+str(dims))
		print("SCALE ",dims," ",pitch," ",stage._world_root.position)
		await shoot("wide_%d"%dims.x)
	# Put the native source-capture window over the same two actors.
	for n in [2,3]:
		await select_mode(n)
		_viewport.size=Vector2i(1024,896)
		await _settle()
		pose()
		stage._safe_root.hide()
		stage._world_root.position=Vector2(-264,-192)*4.0
		await shoot("compare_%d"%n)
	_viewport.size=Vector2i(960,540)
	stage._safe_root.show()
	stage._update_world_camera(true)
	await _settle()
	_view._pc_options()
	await shoot("settings")
	var picker:=_view._port_popup.find_child("PixelStyle",true,false) as OptionButton
	if picker:
		check(picker.item_count==4 and picker.selected==3,"settings reflects previous selection")
		picker.select(2)
		picker.item_selected.emit(2)
		check(_view.display_style=="native","option changes live")
		await shoot("settings_native")
	else:check(false,"pixel settings picker")
	_view._close_port_popup()
	await _settle()
	_view._show_officer_roster()
	await shoot("roster")
	_view._close_port_popup()
	await _settle()
	_view._open_voyage_chart()
	await shoot("atlas")
	_view._close_port_popup()
	await _settle()
	_view._open_sail_ship_info()
	await shoot("ship")
	_view._close_port_popup()
	await _settle()
	_more.call_deferred()

func pose()->void:
	stage._npc_nodes[0].texture=ACTORS.get_frame("townsfolk","right",-1)
	stage._position_actor(stage._npc_nodes[0],stage._cell_center(Vector2i(26,19)))
	stage._sort_actors()

func _more()->void:
	await _mount(_fixture())
	_view._act("lodging")
	await _finish_entry()
	if not is_instance_valid(_view._live_stage):
		push_error("Missing room")
		quit(5)
		return
	for n in [2,3,0,1,2]:
		await select_mode(n)
		var r:=_view._live_stage
		var density:=r._room_layer.scale.y
		if n>=2:check(density==2.0 and r._backdrop.texture.get_height()*density<=r.size.y,"2x full room")
		await shoot("room_%d"%n)
	await _mount(_fixture())
	_view._act("market")
	await _finish_entry()
	var shop:=_view._live_stage
	if is_instance_valid(shop):
		var spot:=_view._interior._counter_cell(shop)
		shop.move_actor_cell("captain",Vector2(spot))
		shop.set_actor_facing("captain","up")
		await _settle()
		_view.md_ui._market_choices()
		await shoot("market")
		_view.md_ui._market_stock()
		await shoot("trade")
		check(is_instance_valid(_view.md_ui.market_order),"trade sheet")
		_view._close_port_popup()
	else:check(false,"market room missing")
	var g:=_fixture("pier")
	g.sailing_weather.seed=1
	g.sailing_lesson_seen=true
	check(g.act("sail") and g.act("confirm_sail") and g.is_at_sea(),"sea setup")
	await _mount(g)
	var sea:=_view.sea
	if not is_instance_valid(sea):
		quit(6)
		return
	sea.set_physics_process(false)
	var pos:=sea.ship_position()
	for n in [2,3,0,1]:
		await select_mode(n)
		var bounds:=sea._visible_chart()
		var box:=sea._map_rect()
		var pitch:=box.size.y/bounds.size.y/8.0
		if n>=2:
			check(is_equal_approx(roundf(pitch),pitch),"integer terrain")
			var candidate:=bounds.get_center()+Vector2(1.25,-.5)
			var screen:=sea._project_chart_position(candidate,box,bounds)
			var projected:=bounds.position+(screen-box.position)*bounds.size/box.size
			check(projected.distance_to(candidate)<.001,"chart click inverse")
		check(sea.ship_position()==pos,"no movement on mode switch")
		await shoot("sea_%d"%n)
	await select_mode(2)
	await _test_fleet_contact()
	if is_instance_valid(_view._negotiated_battle):
		for n in [2,3]:
			await select_mode(n)
			await shoot("battle_%d"%n)
		_view._close_negotiated_battle()
	else:check(false,"battle missing")
	await select_mode(2)
	_view._start_game("ming")
	await _settle()
	if is_instance_valid(_view._east_page):
		var story=_view._east_page
		story.set_process(false)
		story._process(2.0)
		await create_timer(.45).timeout
		for n in [2,3]:
			await select_mode(n)
			await shoot("story_%d"%n)
	else:check(false,"no Ming opening")
	err_count+=_failures
	_view.queue_free()
	await _settle()
	_view=OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	await _settle()
	check(_view.display_style=="scan" and _view._pixels.visible,"reload scan style")
	await shoot("reload")
	await select_mode(2)
	var cfg:=ConfigFile.new()
	check(cfg.load("user://display.cfg")==OK and cfg.get_value("display","style","")=="native","saved MD style")
	_view.queue_free()
	await _settle()
	for old_crt in [true,false]:
		var old:=ConfigFile.new()
		old.set_value("display","crt",old_crt)
		var rc:=old.save("user://display.cfg")
		check(rc==OK,"legacy fixture")
		_view=OpeningScene.instantiate() as View
		_viewport.add_child(_view)
		await _settle()
		check(_view.display_style==("crt" if old_crt else "4x") and not _view._pixels.visible,"legacy read "+str(old_crt))
		_view.queue_free()
		await _settle()

	print("MD_PX_END ",frames_out," screens ",err_count," errors")
	quit(1 if err_count>0 else 0)
