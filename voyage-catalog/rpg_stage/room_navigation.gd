extends RefCounted

const DIRECTIONS: Array[Vector2i] = [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]
const COUNTER_REACH := 3

var _floor: Dictionary[Vector2i, bool] = {}


func load_rows(rows: Array) -> void:
	_floor.clear()
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] == ".":
				_floor[Vector2i(x, y)] = true


func has_floor(cell: Vector2i) -> bool:
	return _floor.has(cell)


func clamp_to_floor(point: Vector2) -> Vector2:
	if has_floor(Vector2i(point.round())):
		return point
	var best := Vector2.INF
	var distance := INF
	for cell: Vector2i in _floor:
		var next := Vector2(cell).distance_squared_to(point)
		if next < distance:
			best = Vector2(cell)
			distance = next
	return best


func search(start: Vector2i, occupied: Dictionary[Vector2i, String]) -> Dictionary[Vector2i, Vector2i]:
	var parents: Dictionary[Vector2i, Vector2i] = {start: start}
	var queue: Array[Vector2i] = [start]
	var index := 0
	while index < queue.size():
		var cell := queue[index]
		index += 1
		for direction: Vector2i in DIRECTIONS:
			var next := cell + direction
			if has_floor(next) and not parents.has(next) and not occupied.has(next):
				parents[next] = cell
				queue.append(next)
	return parents


func path_to(cell: Vector2i, parents: Dictionary[Vector2i, Vector2i]) -> Array[Vector2]:
	var path: Array[Vector2] = []
	if not parents.has(cell):
		return path
	while parents[cell] != cell:
		path.append(Vector2(cell))
		cell = parents[cell]
	path.reverse()
	return path


## Prefer adjacent floor. A counter can separate the patron and the clerk by a few tiles.
func npc_stand(npc: Vector2i, parents: Dictionary[Vector2i, Vector2i],
		occupied: Dictionary[Vector2i, String]) -> Vector2:
	for distance in range(1, COUNTER_REACH + 1):
		var best := Vector2.INF
		var length := parents.size()
		for direction: Vector2i in DIRECTIONS:
			var cell := npc + direction * distance
			if not parents.has(cell):
				continue
			var clear := true
			for offset in range(1, distance):
				if occupied.has(npc + direction * offset):
					clear = false
					break
			if clear:
				var route := path_to(cell, parents)
				if route.size() < length:
					best = Vector2(cell)
					length = route.size()
		if best.is_finite():
			return best
	return Vector2.INF
