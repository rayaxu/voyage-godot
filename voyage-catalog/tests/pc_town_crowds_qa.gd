extends "res://tests/all_streets_qa.gd"

# Street collision regression. Holds one passing walker mid-stride on a real
# walkable crossing, then uses normal pad, free movement and click handlers.
# The crowd is released for the second half of each test.
const EAST := [130,131,132,133,134,135,136,137,138,139,140,143]
const CAST := preload("res://harbor_residents.gd")
const BANK := preload("res://rpg_stage/actor_sprite_bank.gd")
var checks := 0
var east_maps := 0
var crossings := 0
var body_tests := 0
var simulations := 0
var tested_doors := 0
var detours := 0
var count_sprites := 0
var step_count := 0
const EXPECTED := {
	"闽浙":{16:"street_scribe",17:"street_broker",18:"street_shipowner"},
	"东洋":{6:"sakai_shipwright",7:"nagasaki_clerk",19:"sakai_innkeeper"},
	"南洋":{8:"street_spices",30:"street_pilot",21:"street_ferry"},
	"朝鲜":{6:"street_wright",7:"street_gat",19:"street_hostess"},
	"琉球":{6:"street_wright",18:"street_shipowner",19:"street_island"}
}
const BY_PORT := {
	"闽浙":[94,95,97,130,135,136,137,140],"东洋":[98,99,131],"朝鲜":[132,139],"琉球":[138],
	"南洋":[84,86,87,88,89,90,91,93,96,133,134,143]
}

func verify(ok: bool, msg: String) -> void:
	checks += 1
	if not ok and faults < 15:
		check(false,msg)
	elif not ok:
		faults += 1

func crossing(u: PortUI) -> Vector2i:
	for y in range(1,u.map_h-1):
		for x in range(1,u.map_w-1):
			var v := Vector2i(x,y)
			var valid := true
			for h in [-1,0,1]:
				for k in [-1,0,1]:
					var a := v + Vector2i(h,k)
					if not u._is_npc_street_cell(a) or u._pedestrian_occupies(a):
						valid = false
						break
				if not valid: break
			if valid: return v
	return Vector2i(-1,-1)

func check_click(u: PortUI, label: String, c: Vector2i) -> void:
	var start := c + Vector2i.UP + Vector2i.LEFT
	var target := c + Vector2i.RIGHT
	for fraction in [0.0,0.5]:
		u._sync_npc_nodes()
		u.player_pos = u._cell_center(start)
		u._npc_cells[0]=c if fraction==0.0 else target
		u._npc_positions[0]=u._cell_center(c).lerp(u._cell_center(target),fraction)
		u._npc_dirs[0]="right"
		u._place_npc(0)
		var head := u._npc_nodes[0].position+Vector2(16,7)
		var at := u._world_root.get_global_transform_with_canvas() * head
		u._tap_walk(at)
		verify(u._greet_resident==0 and not u.walk_path.is_empty(),label+" select moving sprite "+str(fraction))
		for frame in 160:
			if u._speech_panel.visible:break
			u._process(1.0/60)
			verify(not u._actor_feet(u.player_pos).intersects(u._actor_feet(u._npc_positions[0])),label+" crossed clicked resident")
		verify(u._speech_panel.visible and u._speaking_resident==0 and u._speech_name.text==u.npcs[0].name,label+" speak on approach")
		verify(u._facing_pedestrian()==0 and u.player_cell().distance_squared_to(u._npc_cells[0])==1,label+" stop beside resident")
		verify(u._npc_positions[0]==u._cell_center(u._npc_cells[0]),label+" complete step before chat")
		u._close_speech()
		u.player_pos=u._cell_center(start)
		u._tap_walk(u._world_root.get_global_transform_with_canvas() * (u._npc_nodes[0].position+Vector2(16,19)))
		verify(u._greet_resident==0,label+" reselect resident")
		if fraction==0.0:
			u.gamepad_direction=Vector2.RIGHT
			u._step_pad(u.PAD_STEP_SECONDS)
			u.gamepad_direction=Vector2.ZERO
		else:
			u.bind_live_state({"clock_tick":40})
			u.bind_live_state({"clock_tick":18})
		verify(u._greet_resident<0 and u.walk_path.is_empty() and not u._speech_panel.visible,label+" no stale greeting")
		u._cancel_walk_path()
	u._sync_npc_nodes()

func check_release(u: PortUI, label: String, c: Vector2i) -> void:
	var target := c + Vector2i.RIGHT
	var waiting := c + Vector2i.UP
	# With this seed the first resident continues east immediately.
	for hz: int in [30,60,120,240]:
		u._sync_npc_nodes()
		u._pedestrian_rng.seed = 6
		u._npc_cells[0] = c
		u._npc_dirs[0] = "right"
		u._npc_positions[0] = u._cell_center(c)
		u.player_pos = u._cell_center(waiting)
		u._cancel_walk_path()
		u.gamepad_direction = Vector2.DOWN
		var count := roundi(8.0*hz/60)
		for k in count:
			u._step_pad(1.0/hz)
			verify(u.player_cell()==waiting and not u._pad_goal.is_finite(),label+" early release "+str([hz,k]))
			u._update_npcs(1.0/hz)
			var expected:=u._cell_center(c).lerp(u._cell_center(target),float(k+1)/count)
			verify(u._npc_positions[0].distance_to(expected)<0.002,label+" stride timing "+str([hz,k]))
			verify(u._pedestrian_occupies(c)==(k+1<count) and u._pedestrian_occupies(target),label+" release "+str([hz,k]))
		u._step_pad(1.0/hz)
		verify(u._cell_at(u._pad_goal)==c and u.player_pos!=u._cell_center(waiting),label+" held direction resumes "+str(hz))
		u.gamepad_direction=Vector2.ZERO
		u._cancel_walk_path()
	u._sync_npc_nodes()

func try_contact(u: PortUI, label: String, c: Vector2i) -> void:
	var stride := Vector2i.RIGHT
	var target := c + stride
	var initial := u._npc_cells[0]
	for f in [0.0, 0.25, 0.5, 0.95]:
		u._npc_cells[0] = target
		u._npc_positions[0] = u._cell_center(c).lerp(u._cell_center(target), f)
		u._npc_dirs[0] = "right"
		u._place_npc(0)
		verify(u._pedestrian_occupies(c) and u._pedestrian_occupies(target),label+" stride "+str(f))
		for dir: Vector2i in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.UP,Vector2i.LEFT]:
			var end := c if dir != Vector2i.LEFT else target
			var a := end - dir
			if not u._is_player_street_cell(a) or u._pedestrian_occupies(a):
				if dir == Vector2i.LEFT:
					a = target + Vector2i.UP
					dir = Vector2i.DOWN
				else:
					verify(false,label+" setup "+str(a))
					continue
			u.player_pos = u._cell_center(a)
			u.gamepad_direction = Vector2(dir)
			u._step_pad(0.35)
			u.gamepad_direction = Vector2.ZERO
			verify(u.player_pos == u._cell_center(a) and not u._pad_goal.is_finite(),label+" pad toward "+str(dir))
			u.player_pos = u._cell_center(a)
			u._move_player_by(Vector2(dir)*u.tile_size*1.6)
			verify(u.player_cell() == a and u._is_world_pos_walkable(u.player_pos), label+" feet "+str(a))
			u.player_pos = u._cell_center(a)
			u.walk_path.assign([u._cell_center(end)])
			u._follow_walk_path(2*u.tile_size)
			verify(u.player_cell()==a and u.walk_path.size()==1,label+" no path waits")
			u._cancel_walk_path()
			body_tests += 1
		# Test the whole route and its end, not just a BFS prediction.
		u.player_pos = u._cell_center(c+Vector2i.UP)
		var finish := c + Vector2i.DOWN
		var click := u._world_root.get_global_transform_with_canvas() * u._cell_center(finish)
		u._tap_walk(click)
		verify(u.walk_path.size()>=4 and u._cell_center(c) not in u.walk_path and u._cell_center(target) not in u.walk_path,label+" click detour")
		for j in 48:
			if u.walk_path.is_empty(): break
			u._follow_walk_path(5.0)
			verify(u._is_world_pos_walkable(u.player_pos),label+" detour cuts walker")
		verify(u.player_cell()==finish and u.walk_path.is_empty(),label+" finish")
		detours += 1
		u._cancel_walk_path()
		if f==0.5: await record_contact(u,label)
	# A reserved cell must become free on arrival. A door return and the
	# next morning's spawn must not leave a walker under the player.
	u._npc_positions[0] = u._cell_center(target)
	verify(not u._pedestrian_occupies(c) and u._pedestrian_occupies(target),label+" release")
	u.player_pos = u._cell_center(c+Vector2i.UP)
	u.gamepad_direction = Vector2.DOWN
	u._step_pad(u.PAD_STEP_SECONDS)
	u.gamepad_direction = Vector2.ZERO
	verify(u.player_cell()==c,label+" after passing")
	u.bind_live_state({"clock_tick":42})
	verify(not u._pedestrian_occupies(target),label+" no ghosts")
	u.player_pos = u._cell_center(target)
	u.bind_live_state({"clock_tick":18})
	verify(not u._pedestrian_occupies(target),label+" dawn clear")
	u.bind_live_state({"spawn_cell":initial})
	verify(not u._pedestrian_occupies(initial),label+" return clear")
	crossings += 1

func record_contact(_u: PortUI, _label: String) -> void:
	pass

func inspect_sprites(u:PortUI, pid:int, label:String) -> void:
	var ids := {}
	var style := ""
	for area in BY_PORT:
		if pid in BY_PORT[area]:style=area
	verify(style == CAST.region(pid),label+" region")
	for i in u.npcs.size():
		var who:Dictionary = u.npcs[i]
		var ident:String = who.walker
		ids[ident] = true
		var person := str(who.portrait).get_file().get_basename().trim_prefix("resident_").to_int()
		verify(EXPECTED[style].get(person,"")==ident,label+" mismatch "+str([who.name,person,ident]))
		verify(BANK.has_actor(ident),label+" actor "+ident)
		verify(u._npc_nodes[i].visible and u._npc_nodes[i].texture!=null,label+" visible")
		for facing in BANK.DIRECTIONS:
			u._npc_dirs[i] = facing
			var samples := {}
			for pose in [-1,1,3]:
				u._npc_anim_times[i] = 0.0 if pose<0 else (pose+0.1)/BANK.get_fps(ident)
				u._place_npc(i)
				var shown:Texture2D = u._npc_nodes[i].texture
				verify(shown==BANK.get_frame(ident,facing,pose),label+" selected "+ident+"/"+facing)
				if shown:
					var img := shown.get_image()
					verify(img.get_used_rect().end.y==16,label+" feet on ground "+ident)
					samples[hash(img.get_data())]=true
			verify(samples.size()==(3 if ident.begins_with("street_") else 2),label+" gait "+ident+"/"+facing)
		count_sprites+=1
	verify(ids.size()==3,label+" distinct")
	print("WALKERS ",pid," ",label," ",ids.keys())

func inspect_town(g, pid:int) -> void:
	var state:Dictionary = PortUIBridge.live_state(g)
	var label:String = state.port.id
	var u:PortUI = Scene.instantiate()
	u.port_id = label
	u.quay_layout = PortUIBridge.supply_quay(g)
	if u.quay_layout.is_empty(): u.quay_layout = PortUIBridge.settlement_layout(g)
	root.add_child(u)
	u.set_process(false)
	u._pedestrian_rng.seed = 70001+pid
	u.bind_live_state(state)
	u.bind_live_state({"clock_tick":18})
	maps+=1
	if not u._npc_nodes.is_empty():
		for b in u.buildings:
			verify(not u._is_npc_street_cell(b.approach_cell) and not u._is_npc_street_cell(b.door_cell),label+" door "+str(b.id))
			tested_doors+=1
		for i in u._npc_cells.size():
			var street:Vector2i = u._npc_cells[i]
			verify(not u._compute_bfs_path(street).is_empty(),label+" inaccessible walker "+str(i)+" at "+str(street))
			var alternatives := 0
			for step:Vector2i in u.STREET_STEPS:
				if u._is_npc_street_cell(street+step):
					alternatives += 1
			var head:int = u.TownWalk.HEADINGS.find(u._npc_dirs[i])
			verify(head>=0 and u._is_npc_street_cell(street+u.TownWalk.DELTAS[head]),label+" facing wall "+str(i))
			verify(u.TownWalk.within_street(street.x,street.y),label+" on map border "+str(street))
			verify(alternatives > 0,label+" isolated walker "+str(i)+" at "+str(street))
		if pid in EAST:east_maps+=1
		for coverage in BY_PORT.values():
			if pid in coverage: inspect_sprites(u,pid,label)
		u._sync_npc_nodes() # Restore the poses changed by inspect_sprites.
		# Leave the captain at the pier and observe one long idle interval.
		var initial := u._npc_cells.duplicate()
		var moved := {}
		for tick in 144:
			u._update_npcs(1.0/12)
			for index in u._npc_cells.size():
				if u._npc_cells[index] != initial[index]:moved[index]=true
		for index in initial.size():
			verify(moved.has(index),label+" stationary for twelve seconds "+str(index)+" at "+str(initial[index]))
		u._sync_npc_nodes()
		u.bind_live_state({"spawn_cell":state.spawn_cell,"clock_tick":18})
		var c:=crossing(u)
		if c.x>=0:
			check_release(u,label,c)
			check_click(u,label,c)
			await try_contact(u,label,c)
		elif pid in EAST: verify(false,label+" no usable crossing")
		u._sync_npc_nodes()
		u.bind_live_state({"spawn_cell":state.spawn_cell,"clock_tick":18})
		if pid in EAST: await record_town(u,pid)
		# Advance at 30 Hz to include mid-step movement and simultaneous decisions.
		# Keep the player's feet close to the crowd, alternate claimed goals.
		var total := 420 if pid in EAST else 100
		var old := u._npc_cells.duplicate()
		for j in total:
			if j%20==0:
				for step:Vector2i in u.STREET_STEPS:
					var next := u._npc_cells[0]+step
					if not u._is_npc_street_cell(next) or u._pedestrian_occupies(next):continue
					u.player_pos = u._cell_center(next)
					break
				u._pad_goal=Vector2.INF
				u.walk_path.clear()
				for step:Vector2i in u.STREET_STEPS:
					var next := u.player_cell()+step
					if not u._is_npc_street_cell(next) or u._pedestrian_occupies(next):continue
					if j%40==0: u._pad_goal=u._cell_center(next)
					else: u.walk_path.assign([u._cell_center(next)])
					break
			u._update_npcs(1.0/30)
			verify(not u._pedestrian_occupies(u.player_cell()),label+" crowd walks into player")
			if u._pad_goal.is_finite():verify(not u._pedestrian_occupies(u._cell_at(u._pad_goal)),label+" stole pad goal")
			if not u.walk_path.is_empty():verify(not u._pedestrian_occupies(u._cell_at(u.walk_path[0])),label+" stole path step")
			var taken := {}
			for i in u._npc_nodes.size():
				var a := u._npc_cells[i]
				var b := u._npc_origin_cell(i)
				verify(not taken.has(a) and not taken.has(b),label+" crowd overlaps")
				taken[a]=true
				taken[b]=true
				if a != old[i]:step_count+=1
			old=u._npc_cells.duplicate()
			simulations+=1
	u.free()

func record_town(_u:PortUI, _pid:int) -> void:
	pass

func run():
	root.size = Vector2i(960,540)
	var g=voyage()
	g.discoveries.japan_unlocked=true
	g.discoveries.changan_locked=false
	for id in 146:
		g.location="regional_pier" if id>=100 and id<130 else ("square" if id==0 else str(Game.TOWN_IDS.find_key(id)))
		g.regional_id=id if g.location=="regional_pier" else -1
		await inspect_town(g,id)
		if id==Game.Harbors.SANTA_BARBARA:
			g.location=Game.Harbors.SANTA_TOWN
			await inspect_town(g,id)
		if id%5==0:await process_frame
	verify(maps==147 and east_maps==12 and count_sprites==78 and crossings>=12 and step_count>1000,"coverage")
	print("TRAFFIC maps ",maps," east ",east_maps," actors ",count_sprites," crossings ",crossings," contacts ",body_tests," detours ",detours," doors ",tested_doors," frames ",simulations," strides ",step_count," checks ",checks," faults ",faults)
	quit(1 if faults else 0)
