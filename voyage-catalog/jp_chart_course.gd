extends RefCounted
# Native chart orders use integer headings, carrying the error across pulses.
# Keep the player's 1/60-cell position separate from the next graph node.
const Route = preload("res://fleet_route.gd")
const AI = preload("res://uw2_core/fleet_ai.gd")
const Motion = preload("res://jp_sea_motion.gd")
var nodes: Array[Vector2i] = []
var origin := -1
var cursor := 0
var error := 0
var fresh := true
var best := 2147483647
var stalled := 0
var heading := 8
var via := Vector2i(-1,-1)

func plan(cell: Vector2i, port: int, berth: Vector2i, saved := {}) -> bool:
	if port<0 or port>=AI._port_nodes.size(): return false
	origin = int(saved.get("origin",Route.anchor_node(cell)))
	if origin<0 or origin>=AI.GRAPH.data.nodes.size(): return false
	nodes = Route.course(origin,AI._port_nodes[port])
	if nodes.is_empty():return false
	if nodes[-1]!=berth:nodes.append(berth)
	if not saved.is_empty():
		cursor = int(saved.cursor)
		if cursor>=nodes.size():return false
		fresh = bool(saved.fresh)
		error = int(saved.error)
		best = int(saved.best)
		stalled = int(saved.stalled)
		via=Vector2i(int(saved.get("via_x",-1)),int(saved.get("via_y",-1)))
	return true

func save() -> Dictionary:
	return {"via_x":via.x,"via_y":via.y,"origin":origin,"cursor":cursor,"fresh":fresh,"error":error,"best":best,"stalled":stalled}

static func valid(state: Variant) -> bool:
	if not state is Dictionary or typeof(state.get("fresh"))!=TYPE_BOOL:return false
	for axis in ["via_x","via_y"]:
		var n:Variant=state.get(axis,-1)
		if not (n is int or n is float) or not is_finite(n) or n< -1 or n>= (2160 if axis=="via_x" else 1080) or n!=int(n):return false
	if (state.get("via_x",-1)==-1)!=(state.get("via_y",-1)==-1):return false
	for entry in [["origin",0,AI.GRAPH.data.nodes.size()-1],["cursor",0,AI.GRAPH.data.nodes.size()],["error",-32768,32767],["best",0,2147483647],["stalled",0,32]]:
		var n: Variant = state.get(entry[0])
		if not (n is int or n is float) or not is_finite(n) or n<int(entry[1]) or n>int(entry[2]) or n!=int(n):return false
	return true

func step(at: Vector4i, score: Callable, water: Callable, half_sail: bool) -> Vector4i:
	var cell := Vector2i(at.x,at.y)
	while cursor<nodes.size() and nodes[cursor]==cell:
		cursor+=1
		fresh=true
		best=2147483647
		stalled=0
	if cursor>=nodes.size():return at
	# Only reaching a full graph node resets the heading accumulator.
	if fresh or via.x<0 or via==cell:
		via=waypoint(cell,nodes[cursor],water)
		via.x=posmod(via.x,2160)
		if via==cell:return Motion.BLOCKED
		stalled=0
		best=2147483647
	var target:=via
	target.x = cell.x + posmod(target.x-cell.x+1080,2160)-1080
	var turn := Route.course_heading(cell,target,error,fresh)
	var units := int(score.call(turn.x))*3 >> 1
	if half_sail: units=roundi(units*0.5)
	if units<=0:return at
	heading=turn.x
	error=turn.y
	fresh=false
	var result := Motion.steer(at,heading,units,water)
	if result==Motion.BLOCKED:return result
	var moved := Vector2i(posmod(result.x-cell.x+1080,2160)-1080,result.y-cell.y)
	var gap := (target-cell-moved)*60-Vector2i(result.z,result.w)
	var distance := maxi(absi(gap.x),absi(gap.y))
	if distance<best:
		best=distance
		stalled=0
	else:
		stalled+=1
		if stalled>32:return Motion.BLOCKED
	return result

# $3D19C traces a line from the destination first. A blocked line uses
# an eight-neighbour flood with unit costs (including diagonals).
static func waypoint(cell: Vector2i, goal: Vector2i, water: Callable) -> Vector2i:
	var window := Route.local_window(cell)
	if not window.has_point(goal):
		return Route.chart_waypoint(cell,goal,window)
	var d := cell-goal
	var horizontal := absi(d.x)>=absi(d.y)
	var major := absi(d.x if horizontal else d.y)
	var minor := d.y if horizontal else d.x
	var forward := Vector2i(signi(d.x),0) if horizontal else Vector2i(0,signi(d.y))
	var side := Vector2i(0,signi(minor)) if horizontal else Vector2i(signi(minor),0)
	var offset := 0
	var at := goal
	for i in major:
		at+=forward
		offset+=2*minor
		if signi(minor)*offset>major:
			at+=side
			offset-=2*signi(minor)*major
		if at==cell or water.call(at):continue
		if offset==major and water.call(at+side):
			at+=side
			offset-=2*signi(minor)*major
			continue
		return _detour(cell,goal,window,water)
	return goal

static func _detour(cell: Vector2i, goal: Vector2i, window: Rect2i, water: Callable) -> Vector2i:
	var queue: Array[Vector2i]=[goal]
	var cost: Dictionary={goal:0}
	var head:=0
	while head<queue.size() and not cost.has(cell):
		var at:=queue[head]
		head+=1
		for step:Vector2i in Motion.DIR:
			var p:=at+step
			if not window.has_point(p) or cost.has(p):continue
			if p==cell:
				cost[p]=int(cost[at])+1
				break
			if water.call(p):
				cost[p]=int(cost[at])+1
				queue.append(p)
			else:
				cost[p]=65535
	if not cost.has(cell):return goal
	# $3D4E4 compresses the first straight and at most one 45-degree bend.
	var point:=cell
	var first:=-1
	var bent:=false
	for i in mini(int(cost[cell]),256):
		var direction:=-1
		for j in 8:
			if int(cost.get(point+Motion.DIR[j],65535))==int(cost[point])-1:
				direction=j
				break
		if direction<0:break
		if i==0:
			first=direction
		elif direction!=first:
			if bent or posmod(direction-first,8) not in [1,7]:break
			bent=true
			first=direction
		point+=Motion.DIR[direction]
	return point if point!=cell else goal
