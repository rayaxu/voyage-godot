extends "res://tests/pc_street_contact_qa.gd"
## Physical-window checks for the chart and the naval encounter.
var gpu:=false
var err_count:=0
var frames_out:=0

func check(condition:bool,label:String)->void:
	if not condition:
		push_error("PIXEL_FAIL "+label)
		err_count+=1

func shoot(tag:String)->void:
	await _settle()
	if not gpu or OS.get_cmdline_user_args().is_empty():return
	await RenderingServer.frame_post_draw
	var pic:=root.get_texture().get_image()
	var err:=pic.save_png(OS.get_cmdline_user_args()[0].path_join(tag+".png"))
	check(err==OK,"save "+tag)
	frames_out+=1
	if _view.display_style=="scan":print("GRID ",tag," ",_view._pixels._grid);print("PROTECT ",tag," ",_view._pixels._count," ",_view._pixels._sent.slice(0,_view._pixels._count))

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

func _click(point: Vector2, button_index: MouseButton) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button_index
		event.position = point
		event.global_position = point
		event.pressed = pressed
		root.push_input(event, true)


func _key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		root.push_input(event, true)


func _run() -> void:
	gpu=DisplayServer.get_name()!="headless"
	if not gpu:
		print("SKIP requires a rendering device")
		quit(0)
		return
	preload("res://tests/replay_input.gd").isolate_helm()
	_view=OpeningScene.instantiate() as View
	root.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory="user://ship23"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	await _settle()
	_view.md_ui.switch(true)
	# Exercise the MD sprites explicitly. The default HD hulls are painted
	# at native density and cannot be used to check a 16-pixel plate pitch.
	var art=preload("res://hd/bank.gd")
	art.on=false
	await _settle()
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
	for n in [2,3]:
		await select_mode(n)
		var bounds:=sea._visible_chart()
		var box:=sea._map_rect()
		if n>=2:
			var tx:Transform2D=sea.get_viewport_transform()*sea.get_global_transform()
			var dim=tx.get_scale()*box.size/bounds.size/8.0
			var ship=sea._ship_draw_rect(sea._project_chart_position(pos,box,bounds),box.size/bounds.size)
			var phys_pos:Vector2=tx*ship.position
			print("OCEAN logical ",sea.size," density ",tx.get_scale()," px ",dim," box ",box," start ",tx*box.position," hull ",phys_pos," extent ",tx.get_scale()*ship.size," grid ",_view._pixels._grid)
			check(is_equal_approx(roundf(dim.y),dim.y),"integer terrain height")
			check(absf(dim.x-dim.y)<.001,"square sea texture pixels")
			check(is_equal_approx((tx.get_scale()*ship.size).x,(tx.get_scale()*ship.size).y),"square hull")
			if n==3:check(is_equal_approx(_view._pixels._grid.x,dim.y),"water pitch")
			check((phys_pos.round()-phys_pos).length()<.01,"hull origin")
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
			var b=_view._negotiated_battle
			var t=b._map.get_viewport_transform()*b._map.get_global_transform()
			var step:=0.0
			var visible:=0
			var pointed:=0
			check(b._classic_chart(), "MD formation expected")
			check(is_equal_approx(b._column_pitch(),1.0), "16 pixel columns")
			for fleet_key in ["player_fleet","enemy_fleet"]:
				for unit:Dictionary in b._state[fleet_key]:
					if not b._draws_as_ship(unit):continue
					var loc:Vector2i=unit.cell
					if b._direct_commands and (absi(loc.x-b._view_center.x)>b.VIEW_RADIUS+1 or absi(loc.y-b._view_center.y)>b.VIEW_RADIUS+1):continue
					# Classic hull sprites are 16px wide. The generic 32px
					# models are not the plates drawn by this formation.
					var extent:float=maxf(1.0,b._hull_pitch(b._view_scale*t.get_scale().y,16.0))
					if step==0.0 or extent<step:step=extent
					var center:Vector2=b._project_cell(loc,b._view_origin,b._view_scale)
					var local:Vector2=(center-b._view_origin)/b._view_scale
					var col:=roundi(local.x)
					check(Vector2i(col,roundi(local.y-0.5*(col&1)))==loc,"ship targeting")
					if Rect2(Vector2.ZERO,b._map.size).has_point(center) and b._can_point_at(loc) and b.is_cursor_active():
						var hover:=InputEventMouseMotion.new()
						hover.position=center
						b._chart_input(hover)
						check(b._cursor_cell==loc,"hover on visible ship "+str(loc))
						pointed+=1
					visible+=1
			check(pointed>0, "no active hover targets")
			check(visible>0 and step==b._ship_pixel_step,"drawn plate sizes")
			if n==3:check(is_equal_approx(step,_view._pixels._grid.x),"naval beam")
			print("VISIBLE ",visible," HOVER ",pointed)
			print("BATTLE ",b._map.size," origin ",t.origin," axis ",t.get_scale()," cell ",b._view_scale," pitch ",step," grid ",_view._pixels._grid)
			await shoot("battle_%d"%n)
		_view._close_negotiated_battle()
	else:check(false,"battle missing")
	await select_mode(2)
	_view.queue_free()
	await _settle()
	await create_timer(.36).timeout
	print("FINAL_NAV ",err_count," ",_failures)
	quit(0 if err_count+_failures==0 else 1)
