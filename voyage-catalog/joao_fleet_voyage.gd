extends "res://fleet_route.gd"

const Opening := preload("res://data/joao_fleet_05.json")
const Companion := preload("res://data/joao_fleet_06.json")
const OttoOpening := preload("res://data/otto_fleet_35.json")
const OttoCompanion := preload("res://data/otto_fleet_36.json")
const Weather := preload("res://sailing_weather.gd")
const Terrain := preload("res://lisbon_terrain.gd")
var destination_node: int
var destination_cell: Vector2i
var tracking_slot := -1
var _port: int
var _peers := []
var _ports := []
var _terrain := Terrain.new()
var _seed: int
var slot: int
var profile: Dictionary
var group: Dictionary

static func point(pair: Array) -> Vector2i:
	return Vector2i(int(pair[0]),int(pair[1]))

func _init(initial_seed: int, fleet_slot := 5) -> void:
	slot = fleet_slot
	group = OttoOpening.data if slot >= 35 else Opening.data
	match slot:
		5: profile = Opening.data
		6: profile = Companion.data
		35: profile = OttoOpening.data
		36: profile = OttoCompanion.data
	super(point(profile.position),point(profile.target),int(profile.error),profile.queue)
	if _next_nodes.is_empty():
		_next_nodes.append(anchor_node(position / SUBCELLS))
	if not _next_nodes.is_empty() and node_cell(int(_next_nodes[0])) == position / SUBCELLS:
		_active_node = int(_next_nodes.pop_front())
	destination_cell = point(profile.destination)
	destination_node = anchor_node(destination_cell)
	_seed = initial_seed
	_port = int(profile.port)
	for i in group.peer_flags.size():
		var peer := {"flags":int(group.peer_flags[i])}
		if group.has("peer_cells"):
			peer.cell = point(group.peer_cells[i])
			peer.captain = int(group.peer_captains[i])
		_peers.append(peer)
	for pair: Array in group.ports:
		_ports.append(point(pair))

func _roll(limit: int) -> int:
	_seed = (_seed * 0x41c64e6d + 0x3039) & 0xffffffff
	return ((_seed >> 16) & 32767) % limit

func _blocked(cell: Vector2i) -> bool:
	return not _terrain.is_water(cell)

@warning_ignore("integer_division")
func update_tracking(target_cell: Vector2i) -> void:
	if tracking_slot < 0:
		return
	if target_cell == Vector2i(-1,-1):
		tracking_slot = -1
		_port = int(profile.home)
		target_cell = _ports[_port]
	if target_cell == destination_cell:
		return
	var node := anchor_node(target_cell)
	if node == destination_node and target == destination_cell and _active_node == node:
		target = target_cell
		_reset_heading = true
	elif node != destination_node or target == destination_cell:
		_next_nodes.clear()
		_active_node = -1
		target = position / SUBCELLS
		var origin := anchor_node(target)
		if origin >= 0:
			if node_cell(origin) == target:
				_active_node = origin
			else:
				_next_nodes.append(origin)
		_reset_heading = true
	destination_cell = target_cell
	destination_node = node

@warning_ignore("integer_division")
func tick(clock: int, window: Rect2i, wind: int, current: int, peer_in_port: bool, lookup := Callable()) -> void:
	var cell := position / SUBCELLS
	var local := window.has_point(cell)
	var phase := posmod(clock,48)
	var due := phase == 1 + slot / 2
	_peers[slot + (1 if slot % 10 == 5 else -1)].flags = 49 if peer_in_port else 1
	if in_port:
		if phase != 1 and (local or not due):
			return
		if not service_port_timer():
			return
		var home := int(profile.home)
		var order := sailing_order(slot,_port,home,group.nation,group.get("player",{}),_roll)
		var issued := issue_order(order,slot,home,_ports,_peers,window,_blocked,lookup)
		if issued.has("port"):
			_port = int(issued.port)
		if not issued.has("destination"):
			return
		tracking_slot = int(issued.get("fleet",-1))
		destination_cell = issued.destination
		destination_node = anchor_node(destination_cell)
		_peers[slot].flags = 1
		if not due or local:
			return
	if tracking_slot >= 0 and cell == destination_cell:
		return
	if local:
		if cell == destination_cell:
			enter_ordered_port(_ports[_port],_roll(8))
		else:
			if cell == target and _next_nodes.is_empty() and _active_node >= 0:
				if _active_node == destination_node and cell == node_cell(destination_node):
					target = destination_cell
				elif _active_node != destination_node:
					var following := next_node(_active_node,destination_node)
					if following >= 0:
						_next_nodes.append(following)
			advance_local(window,wind,current,profile.level,profile.skill,profile.ships,_blocked)
	elif due:
		if not advance_offshore(destination_node):
			if tracking_slot < 0:
				enter_ordered_port(_ports[_port],_roll(8))
			else:
				position = destination_cell * SUBCELLS + position % SUBCELLS
				target = destination_cell
		elif window.has_point(target):
			var entry := chart_entry(cell,target,window,_blocked)
			position = entry * SUBCELLS + position % SUBCELLS
			_reset_heading = true
	if in_port:
		_peers[slot].flags = 49

# $3DA8A/$3D962 can extend an outbound leg past the edge without
# expanding the path again. The target can still be inside the window
# while the actual route node lies on the other side of the edge.
@warning_ignore("integer_division")
func needs_local_path(window:Rect2i) -> bool:
	if in_port or target==destination_cell or position/SUBCELLS!=target or not window.has_point(target):
		return false
	if _active_node>=0:
		var node:=node_cell(_active_node)
		if not window.has_point(node) and not window.has_point(chart_waypoint(target,node,window)):
			return false
	return true


func snapshot() -> Dictionary:
	return {"position":[position.x,position.y],"target":[target.x,target.y],"error":course_error,
		"queue":_next_nodes.duplicate(),"active":_active_node,"destination":destination_node,"port":_port,
		"in_port":in_port,"timer":port_timer,"seed":_seed,"destination_cell":[destination_cell.x,destination_cell.y],
		"reset_heading":_reset_heading,"tracking_slot":tracking_slot}

func resume(data: Dictionary) -> bool:
	for key in ["position","target","destination_cell"]:
		if not data.get(key) is Array or data[key].size() != 2: return false
		for number in data[key]:
			if not _integer(number,-2160,2160*60): return false
	for spec in [["active",-1,726],["destination",0,726],["port",0,99],["error",-32768,32767],["timer",0,255],["seed",0,4294967295]]:
		if not _integer(data.get(spec[0]),spec[1],spec[2]): return false
	if not data.get("in_port") is bool or not data.get("queue") is Array or data.queue.size() > 4: return false
	if not data.get("reset_heading",false) is bool: return false
	var tracked: Variant = data.get("tracking_slot",-1)
	if not _integer(tracked,-1,_peers.size()-1) or int(tracked) == slot or (int(tracked) >= 0 and data.in_port): return false
	for node in data.queue:
		if not _integer(node,0,726): return false
	if not Rect2i(Vector2i.ZERO,WORLD_SIZE*SUBCELLS).has_point(point(data.position)): return false
	if not Rect2i(Vector2i.ZERO,WORLD_SIZE).has_point(point(data.destination_cell)): return false
	position = point(data.position)
	target = point(data.target)
	course_error = int(data.error)
	_next_nodes.clear()
	for node in data.queue:
		_next_nodes.append(int(node))
	_active_node = int(data.active)
	destination_node = int(data.destination)
	destination_cell = point(data.destination_cell)
	_port = int(data.port)
	tracking_slot = int(tracked)
	in_port = data.in_port
	_reset_heading = data.get("reset_heading",false)
	port_timer = int(data.timer)
	_seed = int(data.seed)
	_peers[slot].flags = 49 if in_port else 1
	return true

static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value >= low and value <= high and value == floor(value)
