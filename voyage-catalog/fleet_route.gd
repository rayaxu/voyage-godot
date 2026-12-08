extends RefCounted

static var _data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/md_fleet_routes.json"))
static var _directions: Dictionary = {}
var position: Vector2i
var target: Vector2i
var course_error: int
var port_timer := 0
var in_port := false
var _next_nodes: Array
var _active_node := -1
var _reset_heading := false


func _init(initial: Vector2i, first_target: Vector2i, error: int, next_nodes: Array) -> void:
	position = initial
	target = first_target
	course_error = error
	_next_nodes = next_nodes.duplicate()


## Advance one near-sea clock tick. A false result requests a queue refill,
## offshore update, or new course after all three attempted headings failed.
func advance_local(window: Rect2i, wind: int, current: int, level: int, seamanship: int, ships: Array, blocked: Callable) -> bool:
	var cell := position / SUBCELLS
	if in_port or not window.has_point(cell):
		return false
	var reset := _reset_heading
	_reset_heading = false
	if cell == target:
		if _active_node == -1 or cell == node_cell(_active_node):
			if _next_nodes.is_empty():
				return false
			_active_node = int(_next_nodes.pop_front())
			reset = true
		target = chart_waypoint(cell, node_cell(_active_node), window)
	var direction := course_heading(cell, target, course_error, reset)
	course_error = direction.y
	if direction.x == 8:
		return true
	var speed := local_speed(direction.x, wind, current, level, seamanship, ships)
	var next := steer_local(position, direction.x, speed, window, blocked)
	if next == Vector2i(-1,-1):
		return false
	position = next
	return true


## $26F3A intersects the incoming leg with the edge of the player's chart.
## It searches along that edge for water if the crossing lies on the coast.
@warning_ignore("integer_division")
static func chart_entry(origin: Vector2i, waypoint: Vector2i, window: Rect2i, blocked: Callable) -> Vector2i:
	var entry := origin
	if absi(entry.x - waypoint.x) >= WORLD_SIZE.x / 2:
		entry.x += WORLD_SIZE.x if entry.x < waypoint.x else -WORLD_SIZE.x
	if entry.x < window.position.x or entry.x >= window.end.x:
		var edge_x := window.position.x if entry.x < window.position.x else window.end.x - 2
		entry.y += (waypoint.y - entry.y) * (edge_x - entry.x) / (waypoint.x - entry.x)
		entry.x = edge_x
		if blocked.call(entry):
			entry.y = window.position.y
			while entry.y < window.end.y - 1 and blocked.call(entry):
				entry.y += 1
	if entry.y < window.position.y or entry.y >= window.end.y:
		var edge_y := window.position.y if entry.y < window.position.y else window.end.y - 2
		entry.x += (waypoint.x - entry.x) * (edge_y - entry.y) / (waypoint.y - entry.y)
		entry.y = edge_y
		if blocked.call(entry):
			entry.x = window.position.x
			while entry.x < window.end.x - 1 and blocked.call(entry):
				entry.x += 1
	return entry


## A scheduled offshore update completes the current waypoint, preserving
## the fractions and steering error for a later return to local navigation.
func advance_offshore(destination_node: int) -> bool:
	if in_port:
		return false
	if _active_node < 0 or position / SUBCELLS == node_cell(_active_node):
		if not _next_nodes.is_empty():
			_active_node = int(_next_nodes.pop_front())
		elif _active_node >= 0 and _active_node != destination_node:
			var following := next_node(_active_node, destination_node)
			if following < 0:
				return false
			_active_node = following
		else:
			return false
	target = node_cell(_active_node)
	position = target * SUBCELLS + position % SUBCELLS
	return true


## $26E92 uses the port in the fleet order. Its sea coordinate can differ
## from both the last route waypoint and the player's departure berth.
func enter_ordered_port(port_cell: Vector2i, random_roll: int) -> void:
	in_port = true
	position = port_cell * SUBCELLS + position % SUBCELLS
	target = port_cell
	_active_node = -1
	_next_nodes.clear()
	port_timer = 8 + random_roll
	service_port_timer()


## $57B56. Expiry invokes order-specific handling (trade, repair, or sailing).
func service_port_timer() -> bool:
	if not in_port:
		return false
	port_timer = maxi(port_timer - 1, 0)
	return port_timer == 0


# Three order codes per national strategy, packed by fleet group in $965D2.
const STRATEGY_ORDERS := [0x198,0x198,0x298,0x166,0x156,0x156,0x156,0x696,0x646]
const PORT_EXITS := [Vector2i(0,-2), Vector2i(0,2), Vector2i(2,0), Vector2i(-2,0),
	Vector2i(-1,-2), Vector2i(1,-2), Vector2i(2,-1), Vector2i(2,1),
	Vector2i(-1,2), Vector2i(1,2), Vector2i(-2,-1), Vector2i(-2,1)]


## $57626 counts the port flag alone, including records with no active captain.
@warning_ignore("integer_division")
static func group_at_limit(slot: int, records: Array) -> bool:
	var member := slot % 10
	var nation_start := slot / 10 * 10
	var first := 1 if member in [1,2,3,4] else (5 if member < 7 else 7)
	var end := 5 if first == 1 else (7 if first == 5 else 10)
	var at_sea := 0
	for i in range(first, end):
		if (int(records[nation_start + i].flags) & 0x10) == 0:
			at_sea += 1
	return at_sea >= (2 if first == 1 else 1)


## Apply $5772C / $577EC to a dispatched $FF order. The separate destination
## is the port or fleet's current cell, not the next waypoint in the sea chart.
func issue_order(order: Dictionary, slot: int, home: int, ports: Array, records: Array, window: Rect2i, blocked: Callable, lookup := Callable()) -> Dictionary:
	if in_port and port_timer > 0:
		return {}
	var flags := int(records[slot].flags)
	var wait_order := {"mode":0, "port":home}
	if (flags & 0x40) == 0 and group_at_limit(slot, records):
		port_timer = 5
		return wait_order
	var result := order.duplicate()
	var destination: Vector2i
	if order.has("fleet"):
		var other: Dictionary = records[int(order.fleet)]
		destination = Vector2i(-1,-1)
		if lookup.is_valid():
			destination = lookup.call(int(order.fleet))
		elif (int(other.flags) & 1) != 0 and other.has("captain") and other.has("cell"):
			destination = other.cell
		if destination == Vector2i(-1,-1):
			result = wait_order.duplicate()
			destination = ports[home]
		elif other.has("captain"):
			result.captain = int(other.captain)
	else:
		destination = ports[int(order.port)]
	var cell := position / SUBCELLS
	if in_port and window.has_point(cell):
		var found := false
		for offset: Vector2i in PORT_EXITS:
			var exit_cell := cell + offset
			if window.has_point(exit_cell) and not blocked.call(exit_cell):
				position = exit_cell * SUBCELLS + position % SUBCELLS
				found = true
				break
		if not found:
			port_timer = 5
			return wait_order
	in_port = false
	_next_nodes.clear()
	_active_node = -1
	target = position / SUBCELLS
	var origin := anchor_node(target)
	if origin >= 0:
		_next_nodes.append(origin)
	result.destination = destination
	return result


@warning_ignore("integer_division")
static func anchor_node(cell: Vector2i) -> int:
	if not Rect2i(Vector2i.ZERO, WORLD_SIZE).has_point(cell):
		return -1
	var candidates: Array = _data.anchor_blocks[(cell.y / 64) * 34 + cell.x / 64]
	var nearest := -1
	var best := 65535
	for index in candidates:
		var delta := (node_cell(int(index)) - cell).abs()
		var distance := maxi(mini(delta.x, WORLD_SIZE.x - delta.x), delta.y)
		if distance < best:
			best = distance
			nearest = int(index)
	return nearest


## $57ABC / $57956. The result is an intended target; assigning a fleet
## target still depends on that fleet being available when the order is issued.
@warning_ignore("integer_division")
static func sailing_order(slot: int, port: int, home: int, nation: Dictionary, player: Dictionary, roll: Callable) -> Dictionary:
	var mode := 0
	var strategy := int(nation.strategy)
	if port == int(nation.base_port):
		var member := slot % 10
		var shift := 8 if member >= 1 and member <= 4 else (4 if member < 7 else 0)
		mode = (int(STRATEGY_ORDERS[strategy]) >> shift) & 15
	match mode:
		0, 9:
			return {"mode": mode, "port": home}
		1, 2:
			return {"mode": mode, "port": int(nation.target_port)}
		4:
			return {"mode": mode, "fleet": int(player.fleet)}
		8:
			return {"mode": mode, "fleet": (slot / 10) * 10 + 1 + int(roll.call(4))}
	var opponent := int(nation.opponent)
	if opponent == 7:
		opponent = int(player.nation)
	match strategy:
		3, 7:
			return {"mode": mode, "fleet": int(player.fleet)}
		4, 8:
			if int(player.campaign_byte_13) > 2:
				return {"mode": mode, "fleet": opponent * 10 + int(roll.call(5))}
			return {"mode": mode, "fleet": opponent * 10 + 1 + int(roll.call(4))}
		5:
			return {"mode": mode, "fleet": opponent * 10 + 5 + int(roll.call(2))}
		6:
			return {"mode": mode, "fleet": 61 + int(roll.call(9))}
	return {"mode": mode}


const HEADINGS := [Vector2i.UP, Vector2i(1,-1), Vector2i.RIGHT, Vector2i.ONE,
	Vector2i.DOWN, Vector2i(-1,1), Vector2i.LEFT, Vector2i(-1,-1)]
const SUBCELLS := 60
const WORLD_SIZE := Vector2i(2160, 1080)


static func node_cell(node: int) -> Vector2i:
	var record: Array = _data.nodes[node]
	return Vector2i(int(record[0]), int(record[1]))


## $3DA8A and $3D962 choose an intermediate target where an outbound
## course meets the current 72-cell sea chart.
@warning_ignore("integer_division")
static func chart_waypoint(cell: Vector2i, target: Vector2i, window: Rect2i) -> Vector2i:
	if window.has_point(target):
		return target
	var local := cell - window.position
	var aim := target
	if cell.x < 720 and aim.x >= 1440:
		aim.x -= WORLD_SIZE.x
	elif cell.x >= 1440 and aim.x < 720:
		aim.x += WORLD_SIZE.x
	if local.x == 0 and aim.x < cell.x:
		return Vector2i(cell.x - 2, target.y)
	if local.x == 70 and aim.x > cell.x:
		return Vector2i(cell.x + 2, target.y)
	if local.y == 0 and aim.y < cell.y:
		return Vector2i(target.x, cell.y - 2)
	if local.y == 70 and aim.y > cell.y:
		return Vector2i(target.x, cell.y + 2)
	if aim.x < window.position.x or aim.x >= window.end.x:
		var x := window.position.x if aim.x < window.position.x else window.end.x - 2
		aim.y += (x - aim.x) * (cell.y - aim.y) / (cell.x - aim.x)
		aim.x = x
	if aim.y < window.position.y or aim.y >= window.end.y:
		var y := window.position.y if aim.y < window.position.y else window.end.y - 2
		aim.x += (y - aim.y) * (cell.x - aim.x) / (cell.y - aim.y)
		aim.y = y
	return aim


## $51FA8 returns an eight-way heading. Its signed error word persists
## between updates, even when a slow ship remains in the same map cell.
## The two return values are the heading and the updated error word.
@warning_ignore("integer_division")
static func course_heading(cell: Vector2i, target: Vector2i, error: int, new_leg: bool) -> Vector2i:
	var delta := target - cell
	if delta == Vector2i.ZERO:
		return Vector2i(8, error)
	var extent := delta.abs()
	var major := maxi(extent.x, extent.y)
	if new_leg:
		error = -(major / 2)
	error += mini(extent.x, extent.y)
	var direction := delta.sign()
	if error >= 0:
		error -= major
	elif extent.x > extent.y:
		direction.y = 0
	else:
		direction.x = 0
	return Vector2i(HEADINGS.find(direction), error)


const WIND_FACTORS := [
	[10,8,10,9,9,8,10,10], [10,9,10,10,10,10,10,10],
	[8,9,10,10,10,10,10,10], [6,7,8,9,9,10,9,10],
	[4,6,6,7,7,8,9,10], [6,7,8,9,9,10,9,10],
	[8,9,10,10,10,10,10,10], [10,9,10,10,10,10,10,10]]


## $27D7C takes the minimum speed of the occupied ship records. The wind
## and current bytes encode direction in bits 3..5 and strength in bits 0..2.
@warning_ignore("integer_division")
static func local_speed(heading: int, wind: int, current: int, navigation_level: int, seamanship: int, ships: Array) -> int:
	var difference := absi((wind >> 3 & 7) - heading)
	var strength := wind & 7
	var slowest := 255
	var can_row := false
	for ship: Dictionary in ships:
		var factor: int = WIND_FACTORS[difference][int(ship.rig)]
		var speed := factor * strength * int(ship.drive) / 150
		speed = mini(30, speed + speed * navigation_level / 10)
		speed = mini(40, speed * seamanship / 75)
		if difference >= 3 and difference <= 5:
			speed = speed * int(ship.upwind) / 100
		slowest = mini(slowest, speed)
		can_row = can_row or bool(ship.can_row)
	if strength == 0 and not can_row:
		return 0
	slowest = maxi(2, slowest)
	var angle := absi((current >> 3 & 7) - heading)
	if angle >= 3 and angle <= 5:
		slowest -= mini(slowest - 1, current & 7)
	elif angle <= 1 or angle == 7:
		slowest += mini((40 - slowest) & 65535, current & 7)
	return slowest * 3 / 2


## Original sea simulation window. At a map edge the entire window shifts
## inward, including at the east/west seam.
static func local_window(player_cell: Vector2i) -> Rect2i:
	var sector := player_cell / 24
	var first := (sector - Vector2i.ONE).clamp(Vector2i.ZERO, Vector2i(87, 42))
	return Rect2i(first * 24, Vector2i(72, 72))


## Japanese MD $27FAE. Position uses sixtieths of a sea cell. A blocked
## course returns (-1,-1) so the caller can try another heading.
static func steer_local(position: Vector2i, heading: int, speed: int, window: Rect2i, blocked: Callable) -> Vector2i:
	# $28346 retries clockwise and then counterclockwise at the original speed.
	for turn: int in [0, 1, -1]:
		var next := local_step(position, (heading + turn) & 7, speed, window, blocked)
		if next != Vector2i(-1, -1):
			return next
	return Vector2i(-1, -1)


static func local_step(position: Vector2i, heading: int, speed: int, window: Rect2i, blocked: Callable) -> Vector2i:
	var cell := position / SUBCELLS
	var direction: Vector2i = HEADINGS[heading]
	var fraction := position - cell * SUBCELLS + direction * speed
	var crossing := Vector2i(int(fraction.x >= SUBCELLS) - int(fraction.x < 0),
		int(fraction.y >= SUBCELLS) - int(fraction.y < 0))
	var next := cell + crossing
	var outside := false
	if next.x < window.position.x or next.x >= window.end.x:
		next = Vector2i(next.x + signi(direction.x * speed), cell.y)
		outside = true
	if next.y < window.position.y or next.y >= window.end.y:
		next = Vector2i(cell.x, next.y + signi(direction.y * speed))
		outside = true
	if not outside and blocked.call(next):
		if blocked.call(cell + direction):
			return Vector2i(-1, -1)
		return cell * SUBCELLS + fraction.clampi(0, SUBCELLS - 1)
	next = Vector2i(posmod(next.x, WORLD_SIZE.x), posmod(next.y, WORLD_SIZE.y))
	# The ROM subtracts one carry per axis and clamps the remaining unsigned byte.
	var remainder := fraction - crossing * SUBCELLS
	remainder = Vector2i(remainder.x & 255, remainder.y & 255).mini(SUBCELLS - 1)
	return next * SUBCELLS + remainder


## Number of daily offshore updates in (start, end]. Clocks are absolute
## half-hours so a single sailing action may cross midnight or several days.
static func offshore_updates(slot: int, start: int, end: int) -> int:
	if end <= start or start < 0 or slot < 1 or slot > 69 or slot % 10 == 0:
		return 0
	@warning_ignore("integer_division")
	var phase := 1 + slot / 2
	@warning_ignore("integer_division")
	return (end + 48 - phase) / 48 - (start + 48 - phase) / 48


@warning_ignore("integer_division")
static func next_node(origin: int, destination: int) -> int:
	var nodes: Array = _data.nodes
	if origin < 0 or origin >= nodes.size() or destination < 0 or destination >= nodes.size():
		return -1
	var row := int(_data.rows[destination])
	if row < 0 or origin == destination:
		return -1
	if not _directions.has(row):
		_directions[row] = str(_data.directions[row]).hex_decode()
	var directions: PackedByteArray = _directions[row]
	var direction := (directions[origin / 4] >> (6 - 2 * (origin % 4))) & 3
	return int(nodes[origin][2 + direction])


## Ordered sea waypoints for one Japanese MD preset destination.
static func course(origin: int, destination: int) -> Array[Vector2i]:
	var points: Array[Vector2i] = []
	var nodes: Array = _data.nodes
	if origin < 0 or origin >= nodes.size() or destination < 0 or destination >= nodes.size() or int(_data.rows[destination]) < 0:
		return points
	var current := origin
	while points.size() < nodes.size():
		var node: Array = nodes[current]
		points.append(Vector2i(int(node[0]), int(node[1])))
		if current == destination:
			return points
		current = next_node(current, destination)
		if current < 0 or current >= nodes.size():
			break
	points.clear()
	return points
