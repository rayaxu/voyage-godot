extends "res://tests/gamepad_qa.gd"
# Use a port entry only as a fixture. From the quay onwards use viewport
# events, without repositioning the captain or holding residents still.
func input_kind() -> String:
	return "PAD"

const DIRECTION = {Vector2i.UP:JOY_BUTTON_DPAD_UP,Vector2i.RIGHT:JOY_BUTTON_DPAD_RIGHT,Vector2i.DOWN:JOY_BUTTON_DPAD_DOWN,Vector2i.LEFT:JOY_BUTTON_DPAD_LEFT}
const TOWNS = [135,132,131,138,143,130,133,134,136,137,139,140]
var sampled_frames := 0
var sampled_seconds := 0.0
var contact_count := 0
var observed := {}

func observe(u, label: String) -> bool:
	sampled_frames+=1
	if not is_instance_valid(u) or u!=_view.port_ui or not u.is_visible_in_tree():
		_check(false,label+" left the street unexpectedly")
		return false
	sampled_seconds+=u.get_process_delta_time()
	var feet:Rect2=u._actor_feet(u.player_pos)
	for i in u._npc_positions.size():
		if u._npc_nodes[i].visible and feet.intersects(u._actor_feet(u._npc_positions[i])):
			_check(false,label+" overlapped "+str([u.player_cell(),i,u._npc_cells[i]]))
			return false
	return true

func next_to(u:PortUI) -> Array:
	var start:=u.player_cell()
	var best:=[]
	var price:=99999
	for i in u.npcs.size():
		if not u._npc_nodes[i].visible:continue
		var c:=u._npc_cells[i]
		for d in DIRECTION:
			var goal:Vector2i=c-d
			if not u._is_player_street_cell(goal) or u._pedestrian_occupies(goal):continue
			if start==goal and u._npc_positions[i].is_equal_approx(u._cell_center(c)):return [d,i,true]
			if start==goal:
				best=[d,i,false]
				price=0
				continue
			if price==0:continue
			var plan:=u._compute_bfs_path(goal,true)
			if plan.is_empty() or plan.size()>=price:continue
			var stride:=u._cell_at(plan[0])-start
			if not stride in DIRECTION:continue
			price=plan.size()
			best=[stride,i,false]
	return best

func mount_street(pid:int) -> PortUI:
	var s:=str(pid)
	var g:=_fixture(str(Game.TOWN_IDS.find_key(pid)),18)
	g.economy.open_overseas()
	g.market_rates.open_overseas()
	g.discoveries.overseas_enabled=true
	g.merchant_board.bind_market(g.economy,g.market_rates)
	g.discoveries.japan_unlocked=true
	g.discoveries.changan_locked=false
	_view._pending_town_scene=""
	_view._completed_replays.clear()
	_view.game=g
	_view.street_cell=g.facility_steps()[3]
	_view.page="play"
	_view._render()
	await _settle()
	var u:=_view.port_ui
	if not _check(is_instance_valid(u) and u.is_visible_in_tree(),s+" mount street"):return null
	if not _check(u._street_pedestrians_visible() and u._npc_nodes.size()>0,s+" daytime"):return null
	print("PAD_START ",s," ",u.player_cell()," ",u._npc_cells," door ",u.buildings.filter(func(b): return b.id=="pier")[0].get("door_cell"))
	return u

func patrol(pid:int) -> void:
	var s:=str(pid)
	var u:=await mount_street(pid)
	if not is_instance_valid(u):return
	var pier:Dictionary=u.buildings.filter(func(b): return b.id=="pier")[0]
	var ahead:=u.player_cell()+(u.player_cell()-u._door_cell(pier)).sign()
	_check(not u._pedestrian_occupies(ahead) and not u._is_npc_street_cell(ahead),s+" pier first step clear")
	var history:=[u.player_cell()]
	var spawn:=u.player_cell()
	var moved:=0
	var began := sampled_frames
	var start_time:=sampled_seconds
	while sampled_seconds-start_time<30.0 and sampled_frames-began<20000:
		if not observe(u,s):return
		var plan:=next_to(u)
		if plan.is_empty() or (not plan[2] and u.player_cell()+plan[0]==u._npc_cells[plan[1]]):
			# Let the current stride finish before the next route search.
			var wait_step := 0.0
			while wait_step < 0.04:
				await process_frame
				if not observe(u,s):return
				wait_step+=u.get_process_delta_time()
			continue
		var code:JoyButton=DIRECTION[plan[0]]
		var previous:=u.player_pos
		var i:int=plan[1]
		var anchor:=u._npc_positions[i]
		if plan[2]:
			var target:Dictionary=u.npcs[i]
			_button(code,true)
			var contact:=true
			var used:=0.0
			for z in 600:
				await process_frame
				if not observe(u,s):
					_button(code,false)
					return
				if u._npc_positions[i]!=anchor:
					contact=false
					break
				if u.player_pos!=previous or u._pad_goal.is_finite():
					_button(code,false)
					_check(false,s+" walked through "+str(target.name))
					return
				used+=u.get_process_delta_time()
				if used>0.175:break
			_button(code,false)
			if not contact:
				await _settle()
				continue
			if not _check(used>=0.13 and u.player_pos==previous and not u._pad_goal.is_finite(),s+" held against occupied cell"):return
			_check(moved>0 and u._facing_pedestrian()==i,s+" contact after walking by pad")
			contact_count+=1
			var details:=[spawn,u.player_cell(),u._npc_cells[i],target.name,target.walker,u.nearby_npc.get("name",""),u.nearby_building.get("id",""),u._nearby_street_action(),moved]
			print("PAD_CONTACT ",s," ",details)
			await _press_pad(JOY_BUTTON_B)
			if not observe(u,s):return
			if not _check(u._speech_panel.is_visible_in_tree() and u._speech_name.text==target.name,s+" circle talk to facing resident "+str([details,u._speech_name.text])):return
			_check(u._speech_portrait.is_visible_in_tree() and not u._speech_text.text.is_empty(),s+" resident face and reply")
			_check(u._npc_dirs[i]==u._movement_facing(u.player_pos-u._npc_positions[i]),s+" turns to face captain")
			if pid==135:
				var wait:=0.0
				while wait<3.15:
					await process_frame
					if not observe(u,s):return
					wait+=u.get_process_delta_time()
				_check(u._npc_positions[i]==anchor and u._speech_panel.is_visible_in_tree() and u._speaking_resident==i,s+" listener stays throughout conversation")
			await _shot(s+"_talk")
			await _press_pad(JOY_BUTTON_A)
			_check(not u._speech_panel.visible and u._speaking_resident==-1,s+" cross closes dialogue")
			observed[s]=[details,history]
			if pid==135:
				var waited:=0.0
				while waited<18.0 and u._npc_positions[i]==anchor:
					await process_frame
					waited+=u.get_process_delta_time()
				_check(u._npc_positions[i]!=anchor,s+" walking resumes after close")
				await _shot(s+"_resume")
			return
		_button(code,true)
		await process_frame
		_button(code,false)
		if not observe(u,s):return
		for frame in 600:
			if not u._pad_goal.is_finite():break
			await process_frame
			if not observe(u,s):return
		if not _check(not u._pad_goal.is_finite(),s+" step finishes"):return
		if previous!=u.player_pos:
			moved+=1
			history.append(u.player_cell())
		else:
			await process_frame
	_check(false,s+" never met a walker "+str([spawn,u.player_cell(),u.gamepad_direction,u._npc_cells,history.slice(0,6)]))

func _run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport=SubViewport.new()
	_viewport.size=Vector2i(960,540)
	_viewport.gui_embed_subwindows=true
	_viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view=OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory="user://test-street/%d-%d"%[OS.get_process_id(),Time.get_unix_time_from_system()*1000000]
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	await _settle()
	_view.get_node("VoyageGamepad").circle_accept=true
	_view.md_ui.switch(true)
	await _settle()
	for pid in TOWNS:
		await patrol(pid)
	_check(observed.size()==TOWNS.size(),"all 12 towns")
	if not OS.get_cmdline_user_args().is_empty():
		var f=FileAccess.open(OS.get_cmdline_user_args()[0].path_join("walked.json" if input_kind()=="PAD" else "clicked.json"),FileAccess.WRITE)
		if f!=null:
			f.store_string(JSON.stringify(observed))
			f.close()
	print(input_kind(),"_STREET walks ",observed.size()," frames ",sampled_frames," contacts ",contact_count," checks ",_checks," faults ",_failures)
	quit(1 if _failures else 0)
