extends RefCounted

const Terrain = preload("res://lisbon_terrain.gd")
const DIRECTIONS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
var terrain := Terrain.new()
var route: Array[Vector2i] = []
var destination := Vector2i(-1,-1)

func distance(a: Vector2i, b: Vector2i) -> int:
	var dx := absi(a.x-b.x)
	return mini(dx, Terrain.WORLD.x-dx) + absi(a.y-b.y)

func advance(start: Vector2i, goal: Vector2i, steps: int) -> Vector2i:
	if steps <= 0 or start == goal: return start
	if route.is_empty() or destination != goal:
		route = _find_route(start,goal)
		destination = goal
	for i in mini(steps,route.size()):
		start = route.pop_back()
	return start

# Integer A* scores allow equal-priority cells to share a bucket. Keep the
# reverse route so an anchored ship does not trigger another map search.
func _find_route(start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not terrain.is_water(start) or not terrain.is_water(goal): return result
	var score := distance(start,goal)
	var pending := {score:[start]}
	var cost := {start:0}
	var parent := {}
	while not pending.is_empty():
		if not pending.has(score):
			score += 1
			continue
		var bucket: Array = pending[score]
		var cell:Vector2i = bucket.pop_back()
		if bucket.is_empty(): pending.erase(score)
		if cell == goal:
			while cell != start:
				result.append(cell)
				cell = parent[cell]
			break
		var next_cost:int = cost[cell]+1
		if next_cost-1 + distance(cell,goal) != score: continue
		for direction:Vector2i in DIRECTIONS:
			var neighbor := cell+direction
			neighbor.x = posmod(neighbor.x,Terrain.WORLD.x)
			if next_cost >= cost.get(neighbor,2147483647) or not terrain.is_water(neighbor): continue
			cost[neighbor] = next_cost
			parent[neighbor] = cell
			var priority := next_cost + distance(neighbor,goal)
			if not pending.has(priority): pending[priority] = []
			pending[priority].append(neighbor)
	return result
