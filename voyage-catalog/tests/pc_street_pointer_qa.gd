extends "res://tests/pc_street_contact_qa.gd"
# Start from a normal pier and click the sprite bound to this viewport.

func input_kind() -> String:
	return "MOUSE"

func patrol(pid:int) -> void:
	var s:=str(pid)
	var u:=await mount_street(pid)
	if not is_instance_valid(u):return
	# Use the rendered head/torso, not a world cell or a direct action callback.
	var order:= range(u._npc_nodes.size())
	var idx:=-1
	var point:=Vector2.ZERO
	for i:int in order:
		var actor:=u._npc_nodes[i]
		var p:=actor.get_global_transform_with_canvas()*Vector2(16,8)
		if u._can_tap_world(p) and _viewport.get_visible_rect().has_point(p):
			idx=i
			point=p
			break
	if not _check(idx>=0,s+" resident is visible from pier"):return
	for pressed in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=pressed
		e.position=point
		e.global_position=point
		_viewport.push_input(e,true)
	var before:=u.player_cell()
	var who:Dictionary=u.npcs[idx]
	if not _check(u._greet_resident==idx,s+" pointer hit "+str([idx,point,u._greet_resident,u.walk_path.size()])):return
	var elapsed:=0.0
	while not u._speech_panel.visible and elapsed < 15.0:
		await process_frame
		elapsed+=u.get_process_delta_time()
		if not observe(u,s):return
	if not _check(u._speech_panel.visible and u._speaking_resident==idx and u._speech_name.text==who.name,s+" greet "+str([idx,u._npc_cells[idx],u.player_cell(),u._greet_resident])):return
	_check(u._facing_pedestrian()==idx and u.player_cell().distance_squared_to(u._npc_cells[idx])==1,s+" stop and face")
	_check(u._npc_dirs[idx]==u._movement_facing(u.player_pos-u._npc_positions[idx]),s+" turn and listen")
	await _shot(s+"_mouse")
	await _press_pad(JOY_BUTTON_A)
	_check(not u._speech_panel.visible and u._speaking_resident==-1,s+" close")
	observed[s]=[idx,before,u.player_cell(),u._npc_cells[idx],who.name,point,elapsed]
	contact_count+=1
