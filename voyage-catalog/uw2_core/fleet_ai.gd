class_name UW2FleetAI
extends RefCounted

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Route := preload("res://fleet_route.gd")
const Terrain := preload("res://lisbon_terrain.gd")
const GRAPH := Catalog.FLEET_ROUTES
const PEERS := preload("res://data/otto_fleet_35.json")
const FLAG_NAMES := ["葡萄牙", "西班牙", "奥斯曼", "英格兰", "意大利", "荷兰", "海盗"]
const RESERVED_HOMES := [0, 1, 2, 29, 8, 33, -1]
const OBSERVED_ORDERS := [5, 6, 35, 36]
# Valencia, Palma, Venice, Genoa and the approaches to Ceuta.
const REGIONAL_ORDERS := {15: 6, 16: 12, 45: 13, 46: 8, 48: 26, 59: 26}
const CONTACT_RANGE := 2.5
const CONTACT_ORIGIN := &"_fleet_contact_origin"
const ORDER_OPTIONS := 5
const WATER_PATH_MARGINS := [4, 16, 48]
const CELL_CENTER := Vector2(0.5, 0.5)

static var _terrain := Terrain.new()
static var _water_legs: Dictionary = {}
static var _port_nodes: Array = _build_port_index()


static func initialize(state: State) -> void:
	var commanders := {}
	for row: Dictionary in Catalog.COMMANDERS.data:
		commanders[int(row.fleet)] = row
	for slot in Catalog.FLEET_SLOTS:
		var id := "md-%02d" % slot
		var officer: Dictionary = commanders.get(slot, {})
		var entry := {
			"id": id, "slot": slot, "commander_id": "", "nation": State.NEUTRAL, "name": "",
			"position": Catalog.plain(PEERS.data.peer_cells[slot]), "home_port": -1,
			"target_port": -1, "port_id": -1, "route": [], "route_step": 0, "mode": "reserved",
			"dock_days": 0, "cooldown_until": 0, "encounterable": false, "ships": [], "treasury": 0,
		}
		if officer.is_empty():
			@warning_ignore("integer_division")
			entry.home_port = RESERVED_HOMES[slot / 10]
		else:
			entry.commander_id = "md_crew_%03d" % int(officer.record)
			entry.nation = int(officer.flags) & 15
			entry.name = FLAG_NAMES[entry.nation] + "舰队"
			entry.position = Catalog.plain(officer.position)
			entry.home_port = int(officer.home)
			entry.treasury = int(officer.treasury)
			entry.ships = _ship_profiles(slot)
			var target := _initial_target(slot)
			if target < 0 or not _set_course(entry, target):
				var choices := _regional_ports(_cell(entry.position), entry.home_port, 36.0)
				if choices.is_empty() or not _try_ports(entry, choices, slot % mini(ORDER_OPTIONS, choices.size())):
					_set_course(entry, entry.home_port)
			_refresh_contact(entry, state.elapsed_days)
		state.ai_fleets[id] = entry


static func _initial_target(slot: int) -> int:
	if not OBSERVED_ORDERS.has(slot):
		return REGIONAL_ORDERS.get(slot, -1)
	var filename := "joao" if slot < 10 else "otto"
	var sample := load("res://data/%s_fleet_%02d.json" % [filename, slot]) as JSON
	var destination: Array = sample.data.destination
	for port: Dictionary in Catalog.PORTS.data:
		if port.x == destination[0] and port.y == destination[1]:
			return int(port.id)
	return -1


static func _ship_profiles(slot: int) -> Array:
	var ships: Array = []
	for model: String in Catalog.ENCOUNTER_SHIPS.data.fleets[str(slot)]:
		var specs: Dictionary = Catalog.plain(Catalog.ENCOUNTER_SHIPS.data.profiles[model])
		specs.model_id = model
		specs.id = "md-%02d-%d" % [slot, ships.size()]
		specs.ammo = int(specs.guns)
		ships.append(specs)
	return ships


static func _cell(pair: Array) -> Vector2i:
	return Vector2i(int(pair[0]), int(pair[1]))


static func _berth(port: int) -> Vector2i:
	return _cell(Catalog.HARBORS.data[port].berth)


static func _delta(first: Vector2, second: Vector2) -> Vector2:
	return Vector2(wrapf(second.x - first.x, -Catalog.WIDTH * 0.5, Catalog.WIDTH * 0.5), second.y - first.y)


static func _build_port_index() -> Array:
	var candidates: Array[int] = []
	for index in GRAPH.data.rows.size():
		if int(GRAPH.data.rows[index]) >= 0:
			candidates.append(index)
	var closest: Array[int] = []
	for port in Catalog.HARBOR_COUNT:
		var berth := _berth(port)
		var best := -1
		var best_distance := INF
		for index in candidates:
			var distance := _delta(Vector2(berth), Vector2(Route.node_cell(index))).length_squared()
			if distance < best_distance:
				best_distance = distance
				best = index
		closest.append(best)
	return closest


## One offshore waypoint per day, followed by a separate arrival at the ordered berth.
static func _set_course(fleet: Dictionary, target: int) -> bool:
	var start := _cell(fleet.position)
	var origin := Route.anchor_node(start)
	var destination: int = _port_nodes[target]
	if origin < 0 or _water_leg(start, Route.node_cell(origin)).is_empty() \
			or _water_leg(Route.node_cell(destination), _berth(target)).is_empty():
		return false
	var route := _charted_route(origin, destination)
	if route.is_empty():
		return false
	if start == Route.node_cell(origin):
		route.pop_front()
	fleet.merge({"route": route, "route_step": 0, "mode": "at_sea", "target_port": target,
		"port_id": -1, "dock_days": 0}, true)
	return true


static func _charted_route(origin: int, destination: int) -> Array[int]:
	var route: Array[int] = [origin]
	var node := origin
	while node != destination:
		var next := Route.next_node(node, destination)
		if next < 0 or next >= GRAPH.data.nodes.size() or next in route \
				or _water_leg(Route.node_cell(node), Route.node_cell(next)).is_empty():
			return _connected_route(origin, destination)
		route.append(next)
		node = next
	return route


## The preset directions can use shortcuts through land. Find another charted
## connection when a coastal detour between those two nodes is impossible.
static func _connected_route(origin: int, destination: int) -> Array[int]:
	var queue: Array[int] = [origin]
	var parent := {origin: -1}
	var cursor := 0
	while cursor < queue.size() and not parent.has(destination):
		var node := queue[cursor]
		cursor += 1
		for link in range(2, 6):
			var next := int(GRAPH.data.nodes[node][link])
			if next >= GRAPH.data.nodes.size() or parent.has(next) \
					or _water_leg(Route.node_cell(node), Route.node_cell(next)).is_empty():
				continue
			parent[next] = node
			queue.append(next)
	var route: Array[int] = []
	if parent.has(destination):
		var node := destination
		while node != -1:
			route.append(node)
			node = parent[node]
		route.reverse()
	return route


static func _regional_ports(position: Vector2i, exclude: int, spacing: float) -> Array[int]:
	var choices: Array[Dictionary] = []
	for id in Catalog.PORT_COUNT:
		if id == exclude or Catalog.PORTS.data[id].locked:
			continue
		var distance := _delta(Vector2(position), Vector2(_berth(id))).length()
		if distance >= spacing:
			choices.append({"id": id, "distance": distance})
	choices.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		return first.id < second.id if first.distance == second.distance else first.distance < second.distance
	)
	var ports: Array[int] = []
	for choice: Dictionary in choices:
		ports.append(choice.id)
	return ports


static func _try_ports(fleet: Dictionary, choices: Array[int], first: int) -> bool:
	for offset in choices.size():
		if _set_course(fleet, choices[(first + offset) % choices.size()]):
			return true
	return false


static func _depart(state: State, fleet: Dictionary) -> bool:
	var current: int = fleet.port_id
	var observed := OBSERVED_ORDERS.has(int(fleet.slot))
	if observed and current != fleet.home_port and _set_course(fleet, fleet.home_port):
		return true
	var choices := _regional_ports(_cell(fleet.position), current, 0.0 if observed else 12.0)
	var options := 3 if not observed and int(fleet.slot) % 10 < 5 and fleet.nation != State.NEUTRAL else ORDER_OPTIONS
	return not choices.is_empty() and _try_ports(fleet, choices, state.draw("ai", mini(options, choices.size())))


# $57C18..$57C8A after the last day at dock. The first missed
# draw ends the chain. Occupied slots are retained. $218F2 only
# pays out slot zero. Keep all four to preserve subsequent draws.
@warning_ignore("integer_division")
static func stock_departure(state:State, fleet:Dictionary, revenue:int) -> void:
	var items:Array=fleet.get("dock_items",[255,255,255,255])
	for i in 4:
		if state.draw("ai",2+2*i)!=0:break
		if items[i]==255:items[i]=50+state.draw("ai",20)
	fleet.dock_items=items
	fleet.loot_item=int(items[0])
	fleet.treasury=clampi(revenue,0,32767)/10+1+state.draw("ai",3)
	fleet.erase("treasury_coins")


static func advance_day(state: State) -> void:
	for slot in Catalog.FLEET_SLOTS:
		var fleet: Dictionary = state.ai_fleets["md-%02d" % slot]
		match fleet.mode:
			"docked":
				fleet.dock_days -= 1
				if fleet.dock_days == 0:
					if not _depart(state, fleet):
						fleet.dock_days = 1
					else:
						var revenue:=int(fleet.get("dock_revenue",0))
						if state.nations.size()==State.NATION_COUNT:
							if fleet.nation==State.NEUTRAL:
								var total:=0
								for nation:Dictionary in state.nations:total+=int(nation.revenue)
								revenue=floori(total/float(State.NATION_COUNT))
							else:revenue=int(state.nations[fleet.nation].revenue)
						stock_departure(state,fleet,revenue)
			"at_sea":
				var step: int = fleet.route_step
				if step < fleet.route.size():
					var next := Route.node_cell(fleet.route[step])
					fleet.position = [next.x, next.y]
					fleet.route_step += 1
				var berth := _berth(fleet.target_port)
				if step == fleet.route.size() or (fleet.route_step == fleet.route.size() and _cell(fleet.position) == berth):
					fleet.position = [berth.x, berth.y]
					fleet.port_id = fleet.target_port
					fleet.mode = "docked"
					fleet.dock_days = 7 + state.draw("ai", 8)
		if fleet.mode == "docked":
			fleet.erase("sea_supplies")
		_refresh_contact(fleet, state.elapsed_days)


static func relaunch(state: State, fleet: Dictionary) -> void:
	var home := _berth(fleet.home_port)
	fleet.merge({"position": [home.x, home.y], "target_port": fleet.home_port, "port_id": fleet.home_port,
		"route": [], "route_step": 0, "mode": "docked", "dock_days": 1}, true)
	_depart(state, fleet)
	_refresh_contact(fleet, state.elapsed_days)


static func deactivate(fleet: Dictionary) -> void:
	fleet.merge({"mode": "inactive", "port_id": -1, "dock_days": 0, "encounterable": false,
		"route": [], "route_step": 0}, true)


## The stored cell marks the start of today's leg. Sample the water route by
## distance so a half-hour covers the same distance through coastal turns.
static func sailing_pose(fleet: Dictionary, fraction: float) -> Dictionary:
	var start := _cell(fleet.position)
	var step: int = fleet.route_step
	var next := Route.node_cell(fleet.route[step]) if step < fleet.route.size() else _berth(fleet.target_port)
	var leg := _water_leg(start, next)
	if leg.is_empty() or start == next:
		return {"position": Vector2(start) + CELL_CENTER, "heading": Vector2.ZERO}
	var points: PackedVector2Array = leg.points
	var distances: PackedFloat32Array = leg.distances
	var distance := distances[-1] * clampf(fraction, 0.0, 1.0)
	var index := clampi(distances.bsearch(distance, false), 1, points.size() - 1)
	var direction := (points[index] - points[index - 1]).normalized()
	var position := points[index - 1] + direction * (distance - distances[index - 1])
	position.x = fposmod(position.x, Catalog.WIDTH)
	return {"position": position, "heading": direction}


static func _water_leg(from: Vector2i, to: Vector2i) -> Dictionary:
	var key := Vector4i(from.x, from.y, to.x, to.y)
	if _water_legs.has(key):
		return _water_legs[key]
	var end := from + Vector2i(_delta(Vector2(from), Vector2(to)))
	var cells: Array[Vector2i] = [from, end]
	if not _clear_water(from, end):
		cells = _coastal_path(from, end)
	var leg := {}
	if not cells.is_empty():
		var points := PackedVector2Array([Vector2(cells[0]) + CELL_CENTER])
		var distances := PackedFloat32Array([0.0])
		var previous_course := Vector2i.ZERO
		for index in range(1, cells.size()):
			var course := cells[index] - cells[index - 1]
			if index > 1 and course != previous_course:
				var corner := Vector2(cells[index - 1]) + CELL_CENTER
				distances.append(distances[-1] + points[-1].distance_to(corner))
				points.append(corner)
			previous_course = course
		var finish := Vector2(end) + CELL_CENTER
		distances.append(distances[-1] + points[-1].distance_to(finish))
		points.append(finish)
		leg = {"points": points, "distances": distances}
	_water_legs[key] = leg
	return leg


static func _clear_water(from: Vector2i, to: Vector2i) -> bool:
	if not _terrain.is_water(from):
		return false
	var step := (to - from).sign()
	var span := (to - from).abs()
	var cell := from
	var crossing := Vector2i(span.y, span.x)
	while cell != to:
		if cell.x != to.x and cell.y != to.y and crossing.x == crossing.y:
			if not _terrain.is_water(cell + Vector2i(step.x, 0)) or not _terrain.is_water(cell + Vector2i(0, step.y)):
				return false
			cell += step
			crossing += 2 * Vector2i(span.y, span.x)
		elif cell.y == to.y or (cell.x != to.x and crossing.x < crossing.y):
			cell.x += step.x
			crossing.x += 2 * span.y
		else:
			cell.y += step.y
			crossing.y += 2 * span.x
		if not _terrain.is_water(cell):
			return false
	return true


static func _coastal_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var grid := AStarGrid2D.new()
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	var endpoints := Rect2i(from, Vector2i.ONE).merge(Rect2i(to, Vector2i.ONE))
	for margin: int in WATER_PATH_MARGINS:
		var area := endpoints.grow(margin)
		var top := maxi(0, area.position.y)
		var bottom := mini(Catalog.HEIGHT - 1, area.end.y)
		grid.region = Rect2i(area.position.x, top, area.size.x, bottom - top)
		grid.update()
		for y in range(top, bottom):
			for x in range(area.position.x, area.end.x):
				var cell := Vector2i(x, y)
				if not _terrain.is_water(cell):
					grid.set_point_solid(cell)
		var cells := grid.get_id_path(from, to)
		if not cells.is_empty():
			return cells
	return []


static func _refresh_contact(fleet: Dictionary, day: int) -> void:
	fleet.encounterable = fleet.mode == "at_sea" and int(fleet.cooldown_until) <= day


static func nearby(state: State, radius := CONTACT_RANGE) -> Array[Dictionary]:
	var contacts: Array[Dictionary] = []
	if state.port_id != -1 or radius < 0.0 or not is_finite(radius):
		return contacts
	var origin: Vector2 = state.get_meta(CONTACT_ORIGIN) if state.has_meta(CONTACT_ORIGIN) else Vector2(_cell(state.position))
	for fleet: Dictionary in state.ai_fleets.values():
		if not fleet.encounterable:
			continue
		var distance := _delta(origin, Vector2(fleet.position[0], fleet.position[1])).length()
		if distance > radius:
			continue
		var commander: Dictionary = state.officers[fleet.commander_id]
		contacts.append({
			"id": fleet.id, "name": fleet.name, "nation": fleet.nation,
			"position": fleet.position.duplicate(), "distance": distance,
			"commander_id": commander.id, "commander_name": commander.name,
			"ship_count": fleet.ships.size(), "target_port": fleet.target_port,
		})
	contacts.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		return first.id < second.id if first.distance == second.distance else first.distance < second.distance
	)
	return contacts


static func interact(state: State, fleet_id: String, action := "hail") -> Dictionary:
	if action not in ["hail", "inspect", "engage"]:
		return {"ok": false, "code": "invalid_action"}
	for contact: Dictionary in nearby(state):
		if contact.id != fleet_id:
			continue
		if action == "engage":
			if not state.pending_encounter.is_empty():
				return {"ok": false, "code": "encounter_active"}
			state.pending_encounter = {"fleet_id": fleet_id, "day": state.elapsed_days, "tick": state.tick}
		return {"ok": true, "code": action, "contact": contact}
	return {"ok": false, "code": "out_of_range"}


static func release_encounter(state: State, fleet_id: String) -> bool:
	if state.pending_encounter.get("fleet_id") != fleet_id:
		return false
	var fleet: Dictionary = state.ai_fleets[fleet_id]
	fleet.cooldown_until = mini(state.elapsed_days + 1, State.MAX_DAYS)
	_refresh_contact(fleet, state.elapsed_days)
	state.pending_encounter.clear()
	return true
