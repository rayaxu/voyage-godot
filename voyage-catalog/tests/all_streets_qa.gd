extends "res://tests/merchant_raids_qa.gd"
## Check collision, clickable route and facing in the bound street scene.
## This is a geometry test. Time locks, story gates and transactions are
## covered by the campaign tests and are deliberately not activated here.
const Scene=preload("res://port_ui/scenes/port_ui.tscn")
var faults:=0
var walked:=0
var maps:=0
var wandering:=0

func check(ok:bool,context:String):
	if not ok:
		faults+=1
		push_error(context)

func inspect(g):
	var state=PortUIBridge.live_state(g)
	var id:String=state.port.id
	var ui=Scene.instantiate()
	ui.port_id=id
	ui.quay_layout=PortUIBridge.supply_quay(g)
	if ui.quay_layout.is_empty():ui.quay_layout=PortUIBridge.settlement_layout(g)
	root.add_child(ui)
	ui.set_process(false)
	ui.bind_live_state(state)
	var spawn:Vector2i=state.spawn_cell
	check(ui._md_mode and ui.player_cell()==spawn,id+" spawn "+str([spawn,ui.player_cell()]))
	for period in ["dawn","day","dusk","night"]:
		check(ui._md_cached_town.periods.has(period),id+" "+period)
	check(not state.doors.is_empty() and state.doors.size()==ui.buildings.size(),id+" count")
	for b in ui.buildings:
		var mark:=id+" "+str(b.id)+" "+str(b.approach_cell)
		ui.player_pos=ui._cell_center(spawn)
		var route:Array=ui._compute_bfs_path(b.approach_cell)
		check(not route.is_empty(),mark+" route from "+str(spawn))
		check(not ui._is_player_street_cell(b.door_cell),mark+" door")
		ui.player_pos=ui._cell_center(b.approach_cell)
		var dir=Vector2(b.door_cell-b.approach_cell)
		check(ui._door_ahead(dir).get("id","")==b.id,mark+" face")
		check(not ui._compute_bfs_path(spawn).is_empty(),mark+" return")
		walked+=1
	# Advancing the street animation must not change either of the next
	# facility draws, including when the town is rebound after a visit.
	var key:=10970+maps
	seed(key)
	var expected:=[randi(),randi()]
	seed(key)
	ui._pedestrian_rng.seed=key
	ui._sync_npc_nodes()
	var origin=ui._npc_cells.duplicate()
	var moved:=false
	for frame in 180:
		ui._update_npcs(1.0/60)
		if origin!=ui._npc_cells:moved=true
	if moved:wandering+=1
	check([randi(),randi()]==expected,id+" pedestrian RNG leak")
	ui.free()
	maps+=1

func run():
	var g=voyage()
	g.discoveries.japan_unlocked=true
	g.discoveries.changan_locked=false
	for id in 146:
		g.location="regional_pier" if id>=100 and id<130 else ("square" if id==0 else str(Game.TOWN_IDS.find_key(id)))
		g.regional_id=id if g.location=="regional_pier" else -1
		inspect(g)
		if id==Game.Harbors.SANTA_BARBARA:
			g.location=Game.Harbors.SANTA_TOWN
			inspect(g)
		if id%5==0:await process_frame
	check(wandering>0,"no active pedestrians")
	print("PEDESTRIAN_RNG maps ",maps," moved ",wandering)
	check(maps==147 and walked>600,"coverage")
	print("STREET_ROUTES maps ",maps," doors ",walked," faults ",faults)
	quit(1 if faults else 0)
