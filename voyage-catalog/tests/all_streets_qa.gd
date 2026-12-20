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
	inspect_signs(ui,id)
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


# Reverse check the rendered tile plane. A clean list of registered doors
# alone misses decorative clones, floating signs and taps on the paving.
const SIGN_TILES := [[8], [3], [12], [1], [2], [14], [9], [10,13], [11], [5], [6,7], [4]]
var sign_checks := 0


func inspect_signs(ui, id: String) -> void:
	var tiles: PackedByteArray = ui._md_cached_town.tiles
	var entrances := {}
	var pins := {}
	var threshold := -1
	var facades: Dictionary = PortUIBridge.town_style(id).get("facades", {})
	var covered := {}
	for b in ui.buildings:
		if facades.is_empty(): break
		var rect: Array = facades[str(b.rom_slot)]
		for y in range(rect[1], rect[1] + rect[3]):
			for x in range(rect[0], rect[0] + rect[2]):
				covered[y * 32 + x] = true
	for b in ui.buildings:
		entrances[b.door_cell] = true
		if b.rom_slot == 3: threshold = tiles[32 * b.door_cell.y + b.door_cell.x]
	for i in tiles.size():
		var xy := Vector2i(i % 32, i >> 5)
		# A facade without any door tile cannot be found by scanning thresholds.
		if not facades.is_empty() and tiles[i] >= 0x50:
			check(covered.has(i), id + " orphan facade " + str(xy))
		if tiles[i] > 0 and tiles[i] < 16:
			check(not pins.has(int(tiles[i])), id + " duplicate sign " + str(xy))
			pins[int(tiles[i])] = xy
		if tiles[i] == threshold and not entrances.has(xy):
			# On the unconnected southeast islet this original JP tile
			# is a reed wall, not a building (map 68, offset 26+29*32).
			check(id == "port_68" and xy == Vector2i(26,29), id + " unsigned door at " + str(xy))
	for b in ui.buildings:
		if id in ["port_122", "quay_122"] and b.rom_slot == 7: continue # Footpath
		var xy := Vector2i(-1,-1)
		for marker in SIGN_TILES[b.rom_slot]:
			if pins.has(marker):
				xy = pins[marker]
				pins.erase(marker)
		check(xy.x >= 0 and (xy - b.door_cell).length_squared() <= 16, id + " lost sign " + b.id)
		if xy.x < 0: continue
		ui._cancel_walk_path()
		var at: Vector2 = ui._world_root.get_global_transform_with_canvas() * ui._cell_center(xy)
		ui._tap_walk(at)
		check(ui.auto_enter_target == b.id, id + " tap " + str(xy) + " expected " + b.id)
		ui._cancel_walk_path()
		sign_checks += 1
	check(pins.is_empty(), id + " signs left without buildings " + str(pins))
	if id == "port_141":
		# The right side of the office is a shadow, not an extra slice of a wall.
		for dy in 4:
			check(tiles[(16 + dy) * 32 + 12] == [0x16,0x18,0x18,0x17][dy], "Plymouth office edge")
	if id == "port_142":
		for y in range(24,28):
			for x in range(16,23):
				check(tiles[y * 32 + x] == 0x38, "La Rochelle wharf " + str(Vector2i(x,y)))
	if id == "port_143":
		var source: Array = load("res://data/port_85_tiles.json").data
		for dy in 6:
			var goa: PackedByteArray = source[12 + dy].hex_decode()
			for dx in 7:
				var tile := goa[6 + dx]
				if tile >= 0x50 or tile < 16:
					check(tiles[(8 + dy) * 32 + 12 + dx] == tile, "Manila market facade " + str(Vector2i(dx,dy)))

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
	check(maps==147 and walked==989 and sign_checks==987,"coverage")
	print("STREET_SIGNS ",sign_checks)
	print("STREET_ROUTES maps ",maps," doors ",walked," faults ",faults)
	quit(1 if faults else 0)
