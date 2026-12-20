extends "res://tests/pc_street_contact_qa.gd"

## Use a fresh game data directory. Optional argument is the capture folder.
var _issues := 0
var _capture_dir := ""

func _error(reason: String) -> void:
	_issues += 1
	push_error(reason)

func _run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	if DisplayServer.get_name()=="headless":
		quit(0)
		return
	_view = OpeningScene.instantiate() as View
	root.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory="user://pcpixelcheck"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	if not OS.get_cmdline_user_args().is_empty(): _capture_dir = OS.get_cmdline_user_args()[0]
	await _settle()
	_view.md_ui.switch(true)
	_view._select_display(2)
	await _mount(_fixture("square",17))
	var u:=_view.port_ui
	u.set_process(false)
	u.bind_live_state({"clock_tick":17,"spawn_cell":Vector2i(27,19)})
	u.player_dir="down"
	u.walk_anim_t=0
	u._update_player_sprite()
	u._update_world_camera(true)
	u._conversation_markers.visible=false
	for i in u._npc_nodes.size():u._npc_nodes[i].visible=i==0
	u._npc_nodes[0].texture=preload("res://rpg_stage/actor_sprite_bank.gd").get_frame("townsfolk","right",-1)
	# The profile change refreshes sprites from simulation data. Set both the
	# test character's cell and current pose before taking either photograph.
	u._npc_cells[0] = Vector2i(26,19)
	u._npc_positions[0] = u._cell_center(u._npc_cells[0])
	u._position_actor(u._npc_nodes[0],u._npc_positions[0])
	var still := u._npc_nodes[0].position
	u._sort_actors()
	await _settle()
	for mode in [2,3]:
		_view._select_display(mode)
		await _settle()
		await RenderingServer.frame_post_draw
		var transform:=u._world_root.get_viewport_transform()*u._world_root.get_global_transform()
		var rawscale:=transform.get_scale().y*2.0
		var img:=root.get_texture().get_image()
		var expected:=preload("res://md_pixel_display.gd").street_step(img.get_height())
		print("GRID real_",mode," ",_view._pixels._grid)
		if mode==3:
			if not is_equal_approx(rawscale,_view._pixels._grid.x):_error("street grid")
		print("ACTUAL ",mode," logical ",_view.size," frame ",u._world_frame.size," target ",img.get_size()," pitch ",rawscale," expect ",expected," transform ",transform)
		if not is_equal_approx(expected,rawscale):_error("physical pitch")
		if u._npc_nodes[0].position != still: _error("pose changed during mode switch")
		if not _capture_dir.is_empty() and img.save_png(_capture_dir.path_join("real_%d.png"%mode)) != OK:
			_error("save street")
	var initial:Vector2=_view._pixels._grid
	var start:Vector2=u.player_pos
	var pos:Vector2=u._world_root.position
	var distinct:={}
	for tick in 18:
		u.player_pos=start+Vector2(0,-tick*1.5)
		u._update_player_sprite()
		u._update_world_camera(false,1.0/60.0)
		await RenderingServer.frame_post_draw
		distinct[u._world_root.position]=true
		if initial!=_view._pixels._grid:_error("camera driven phase")
	print("STEPS ",distinct.size()," ",pos," ",u._world_root.position)
	_view._select_display(2)
	await _mount(_fixture())
	_view._act("lodging")
	await _finish_entry()
	var room:=_view._live_stage
	await create_timer(.93).timeout
	room.set_process(false)
	var rtx:=room._room_layer.get_viewport_transform()*room._room_layer.get_global_transform()
	print("ROOM ",rtx.get_scale()," size ",room.size)
	await capture_pair("room")
	var pitch := rtx.get_scale().y
	var expect := pitch if absf(pitch-roundf(pitch)) < .001 else 1.0
	if not is_equal_approx(_view._pixels._grid.x,expect):_error("room grid")
	_view._select_display(2)
	_view._start_game("ming")
	await _settle()
	var story=_view._east_page
	story.set_process(false)
	story._process(2.0)
	await create_timer(.5).timeout
	await capture_pair("ming")
	print("FACE ",story.face.texture.get_size()," ",story.face.size," ",story.face.position)
	print("STORY ",story.paint_ratio*story.stage.scale.x*2.0*preload("res://md_pixel_display.gd").target_scale(story))
	_view.queue_free()
	await _settle()
	await create_timer(.25).timeout
	print("PHYSICAL_END ",_issues," faults")
	quit(0 if _issues == 0 else 1)


func capture_pair(label:String)->void:
	for n in [2,3]:
		_view._select_display(n)
		await _settle()
		await RenderingServer.frame_post_draw
		var pic:=root.get_texture().get_image()
		if not _capture_dir.is_empty() and pic.save_png(_capture_dir.path_join(label+"_"+str(n)+".png"))!=OK:
			_error("Could not capture "+label)
		if n==3:
			var fx=_view._pixels
			print("GRID ",label,"_3 ",fx._grid)
			print("PROTECT ",label,"_3 ",fx._count," ",fx._sent.slice(0,fx._count))
