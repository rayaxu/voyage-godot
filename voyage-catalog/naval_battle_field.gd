extends RefCounted

const Grid := preload("res://jp_battle_ai.gd")
const ENEMY_LIMIT := 20
const ALLIED_PREFIX := "allied:"
const PLAYER_LIMIT := 20
const THEATRES := {"open_sea": "外海舰队会战", "reef_passage": "礁峡舰队会战"}
const ORDERS := {"direct": "直辖", "advance": "委任进攻", "screen": "委任护卫"}
const WINGS := ["舰队旗舰", "第一分队", "第二分队", "友军分队"]
const REEFS := [
	Vector2i(15, 10), Vector2i(16, 10), Vector2i(16, 11), Vector2i(17, 11),
	Vector2i(17, 12), Vector2i(18, 12), Vector2i(18, 13),
	Vector2i(14, 17), Vector2i(15, 17), Vector2i(15, 18), Vector2i(16, 18),
	Vector2i(16, 19), Vector2i(17, 19), Vector2i(17, 20),
]

var theatre: String
var arrival_turn: int
var reserve_player: int
var reserve_enemy: int
var owned_count: int
var allied_count: int
var orders: Array[String] = ["direct", "direct", "direct"]
var spent: Array[int] = []


func _init(config: Dictionary, player_count: int, enemy_count: int) -> void:
	theatre = config.get("theatre", "open_sea")
	arrival_turn = clampi(int(config.get("arrival_turn", 3)), 2, 12)
	reserve_player = clampi(int(config.get("reserve_player", 0)), 0, player_count - 1)
	reserve_enemy = clampi(int(config.get("reserve_enemy", 0)), 0, enemy_count - 1)
	allied_count = clampi(int(config.get("allied_count", 0)), 0, reserve_player)
	owned_count = player_count - allied_count
	if allied_count > 0:
		orders.append("advance")


func reefs() -> Array:
	return REEFS.duplicate() if theatre == "reef_passage" else []


func wing(ship_index: int) -> int:
	if ship_index >= owned_count:
		return WINGS.size() - 1
	return 0 if ship_index == 0 else 1 + (ship_index - 1) % 2


func underway(index: int, size: int, friendly: bool, turn: int) -> bool:
	return turn >= arrival_turn or index < size - (reserve_player if friendly else reserve_enemy)


func deploy(fleet: Array[Dictionary], friendly: bool) -> void:
	for index in fleet.size():
		if friendly and index >= owned_count:
			var flank := index - owned_count
			@warning_ignore("integer_division")
			var column := flank / 8
			@warning_ignore("integer_division")
			var offset := (flank % 8) / 2
			var row := 7 - offset if flank % 2 == 0 else 22 + offset
			fleet[index].cell = Vector2i(11 + column, row)
			continue
		var reserve := not underway(index, fleet.size(), friendly, 1)
		var lane := index % 8
		@warning_ignore("integer_division")
		var line := index / 8
		var front := 10 - line if friendly else 20 + line
		var rear := 6 - line if friendly else 25 + line
		fleet[index].cell = Vector2i(rear if reserve else front, 14 + ((lane + 1) / 2) * (1 if lane % 2 == 0 else -1))


func save_state() -> Dictionary:
	var state := {"theatre": theatre, "arrival_turn": arrival_turn, "reserve_player": reserve_player,
		"reserve_enemy": reserve_enemy, "orders": orders.duplicate(), "spent": spent.duplicate()}
	if allied_count > 0:
		state.allied_count = allied_count
	return state


static func restore(data: Dictionary, player_count: int, enemy_count: int, turn: int) -> RefCounted:
	if data.get("theatre") not in THEATRES:
		return null
	if not _whole(data.get("arrival_turn"), 2, 12) or not _whole(data.get("reserve_player"), 0, player_count - 1) or not _whole(data.get("reserve_enemy"), 0, enemy_count - 1):
		return null
	var allies: Variant = data.get("allied_count", 0)
	if not _whole(allies, 0, int(data.reserve_player)):
		return null
	var order_count := 4 if int(allies) > 0 else 3
	var order_data: Variant = data.get("orders")
	var spent_data: Variant = data.get("spent")
	if not order_data is Array or order_data.size() != order_count or order_data[0] != "direct" or not spent_data is Array or spent_data.size() > player_count:
		return null
	var field := new(data, player_count, enemy_count)
	for index in order_data.size():
		if order_data[index] not in ORDERS:
			return null
		field.orders[index] = order_data[index]
	for index in spent_data:
		if not _whole(index, 0, player_count - 1) or int(index) in field.spent or not field.underway(int(index), player_count, true, turn):
			return null
		field.spent.append(int(index))
	return field


static func _whole(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value >= low and value <= high and int(value) == value


static func route(start: Vector2i, goal: Vector2i, steps: int, reach: int, blockers: Dictionary, course := []) -> Vector2i:
	course.clear()
	var area := Rect2i(Vector2i.ZERO, Grid.SIZE)
	var queue: Array[Vector2i] = [start]
	var visited := {start: {"steps": 0, "waypoint": start}}
	var best := start
	var best_gap := Grid.distance(start, goal)
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var entry: Dictionary = visited[cell]
		var gap := Grid.distance(cell, goal)
		if gap < best_gap:
			best = entry.waypoint
			best_gap = gap
		if gap <= reach:
			best = entry.waypoint
			break
		if entry.steps >= 12:
			continue
		for face in 6:
			var next := Grid.step(cell, face)
			if not area.has_point(next) or blockers.has(next) or visited.has(next):
				continue
			var used: int = entry.steps + 1
			visited[next] = {"steps": used, "waypoint": next if used <= steps else entry.waypoint,
				"from": cell, "face": face}
			queue.append(next)
	var cursor := best
	while cursor != start:
		course.push_front(visited[cursor].face)
		cursor = visited[cursor].from
	return best
