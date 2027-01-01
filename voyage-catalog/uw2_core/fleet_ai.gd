class_name UW2FleetAI
extends RefCounted

const PortCall := preload("res://uw2_core/fleet_port_call.gd")
const Strategy := preload("res://uw2_core/fleet_strategy.gd")
const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Route := preload("res://fleet_route.gd")
const Terrain := preload("res://lisbon_terrain.gd")
const GRAPH := Catalog.FLEET_ROUTES
const PEERS := preload("res://data/otto_fleet_35.json")
const FLAG_NAMES := ["葡萄牙", "西班牙", "奥斯曼", "英格兰", "意大利", "荷兰", "海盗"]
const RESERVED_HOMES := [0, 1, 2, 29, 8, 33, -1]
const OBSERVED_ORDERS := [5, 6, 35, 36]
# The commander catalog mixes the initial register with later observations.
# Restore the corresponding opening waypoint only when building a new world.
const OPENING_NODES := {
	5:142, 6:124, 54:227, 55:116, 56:116, 57:15, 58:111, 59:459,
	61:721, 62:644, 63:161, 64:498, 65:106, 66:474, 67:561, 68:340, 69:650,
}
# The ROM already has the first hop queued for these three forks.
# A fresh route lookup picks a parallel channel. Node 0 is a real hop.
const OPENING_FORK := {6: 0, 47: 473, 66: 111}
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
			var opening: int = OPENING_NODES.get(slot, -1)
			if opening >= 0:
				var point := Route.node_cell(opening)
				entry.position = [point.x, point.y]
			if target < 0 or not _set_course(entry, target, opening, OPENING_FORK.get(slot, -1)):
				var choices := _regional_ports(_cell(entry.position), entry.home_port, 36.0)
				if choices.is_empty() or not _try_ports(entry, choices, slot % mini(ORDER_OPTIONS, choices.size())):
					_set_course(entry, entry.home_port)
			else:
				# The opening sea coordinates (+4) and docking order (+$1c)
				# are independent. $26ECC resolves the latter only on arrival.
				entry.opening_return = true
			_refresh_contact(entry, state.elapsed_days)
		state.ai_fleets[id] = entry


static func _initial_target(slot: int) -> int:
	# MD JP $0D3CE8 + $90 * slot, destination coordinates at +4.
	# Active records 1..41 share port numbers, then restart at Lisbon.
	# The pirate range resumes at port 18 (slot 60 is reserved).
	if slot<1 or slot>69 or slot%10==0: return -1
	if slot < 42: return slot
	return slot - (43 if slot >= 61 else 42)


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
static func _set_course(fleet: Dictionary, target: int, opening := -1, fork := -1) -> bool:
	var start := _cell(fleet.position)
	var origin := opening if opening >= 0 else Route.anchor_node(start)
	var destination: int = _port_nodes[target]
	if origin < 0 or _water_leg(start, Route.node_cell(origin)).is_empty() \
			or _water_leg(Route.node_cell(destination), _berth(target)).is_empty():
		return false
	var route := _charted_route(fork if fork >= 0 else origin, destination)
	if route.is_empty():
		return false
	if fork >= 0:
		if _water_leg(Route.node_cell(origin), Route.node_cell(fork)).is_empty():
			return false
		route.push_front(origin)
	if start == Route.node_cell(origin):
		route.pop_front()
	fleet.erase("opening_return")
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


## Re-evaluate at a month boundary. The original dispatch table only
## addresses countries 0..5 and pirates. Never interpret Ming/Japan as
## legacy fleet slots 70..89 or claim their ports belong to a pirate.
static func plan_month(state: State, income: Array, relations: Array, standing: Array, owners: Array, flag: int) -> void:
	var ratings := standing.duplicate()
	if flag < 0 or flag > 6:
		ratings.fill(100)
		flag = 0 # Player-specific orders cannot be selected at neutral standing.
	owners = owners.duplicate()
	for i in owners.size():
		if int(owners[i]) not in range(7):
			owners[i] = -1
	state.flags.fleet_orders = Strategy.plan(income, relations, ratings, owners, flag,
			func(n: int) -> int: return state.draw("ai", n))
	# Resolve the player-allegiance sentinel at dispatch, before a possible
	# change of colors or save/load between the plan and its execution.
	for order: Dictionary in state.flags.fleet_orders:
		if order.opponent == 7:
			order.opponent = flag


## Do not send an interceptor after a ship already too far ahead.
## One charted node per day, with an extra day to close on the pier.
static func _days_to_berth(fleet: Dictionary) -> int:
	var left: int = fleet.route.size() - int(fleet.route_step)
	if left <= 0: return 1
	return left + int(Route.node_cell(fleet.route[-1]) != _berth(fleet.target_port))


@warning_ignore("integer_division")
static func _depart(state: State, fleet: Dictionary) -> bool:
	var current: int = fleet.port_id
	var slot := int(fleet.slot)
	var side := slot / 10
	var home := int(fleet.home_port)
	# Release the destination when the captain has finished the home
	# stay. Other ports and other nations remain free to send ships.
	if current == home: fleet.erase("returning_from")
	if current != home and _set_course(fleet, home):
		return true
	# $57956 assigns mode 0 to captains away from their faction's
	# command port. Pirate stations outside Algiers sail out to their
	# offshore navigation node and back instead of choosing a trade port.
	if side == 6 and current == home and home != Strategy.HOME[6]:
		return _set_course(fleet, home)
	if side < 6 and state.flags.has("fleet_orders"):
		var policy: Dictionary = state.flags.fleet_orders[side]
		var order := Route.sailing_order(slot, current, home, policy,
				{"fleet":0, "nation":0, "campaign_byte_13":0},
				func(n: int) -> int: return state.draw("ai", n))
		var target := int(order.get("port", -1))
		# The player can be in a separate local voyage. Only take
		# destination snapshots from active, identified NPCs.
		var deadline := -1
		var peer := int(order.get("fleet", -1))
		if peer > 0:
			var other: Dictionary = state.ai_fleets.get("md-%02d" % peer, {})
			if other.get("mode") == "at_sea":
				target = int(other.target_port)
				if order.mode != 8:
					# A one-day margin includes the other ship's arrival day,
					# independently of which slot advances first.
					deadline = _days_to_berth(other) + 1
		# Same mission and destination, not a limit on visible fleets.
		if target >= 0 and target != current and not Catalog.PORTS.data[target].locked:
			for other: Dictionary in state.ai_fleets.values():
				if order.mode in [1, 2] and other.nation == fleet.nation \
						and (other.get("returning_from") == target or (other.has("port_order") and other.target_port == target)):
					target = -1
					break
				if other.mode == "at_sea" and other.nation == fleet.nation and other.target_port == target \
						and (int(other.slot) % 10 < 5) == (slot % 10 < 5):
					target = -1
					break
			if target >= 0:
				var course := fleet.duplicate()
				if _set_course(course, target) and (deadline < 0 or _days_to_berth(course) <= deadline):
					fleet.merge(course, true)
					if order.mode in [1, 2]: fleet.port_order = order.mode
					return true
		fleet.dock_days = 5
		return false
	var observed := OBSERVED_ORDERS.has(slot)
	var choices := _regional_ports(_cell(fleet.position), current, 0.0 if observed else 12.0)
	var options := 3 if not observed and int(fleet.slot) % 10 < 5 and fleet.nation != State.NEUTRAL else ORDER_OPTIONS
	return not choices.is_empty() and _try_ports(fleet, choices, state.draw("ai", mini(options, choices.size())))


# $57C18..$57C8A after the last day at dock. The first missed
# draw ends the chain. Occupied slots are retained. $218F2 only
# pays out slot zero. Keep all four to preserve subsequent draws.
@warning_ignore("integer_division")
static func stock_departure(state:State, fleet:Dictionary, revenue:int) -> void:
	# $57BFE..$57C16 restores hulls of the remaining NPC ships.
	# Do not reconstruct ships lost to combat or change the crew.
	for ship: Dictionary in fleet.get("ships", []):
		if ship.get("hull", 0) > 0 and ship.has("hull_max"):
			ship.hull = ship.hull_max
	var items:Array=fleet.get("dock_items",[255,255,255,255])
	for i in 4:
		if state.draw("ai",2+2*i)!=0:break
		if items[i]==255:items[i]=50+state.draw("ai",20)
	fleet.dock_items=items
	fleet.loot_item=int(items[0])
	fleet.treasury=clampi(revenue,0,32767)/10+1+state.draw("ai",3)
	fleet.erase("treasury_coins")


## An order travels with the fleet, even if the nation changes policy
## during the voyage. Do not charge a fleet for an aborted departure.
static func _business(state: State, fleet: Dictionary, berth: int, order: int, ports: Dictionary, market: RefCounted) -> void:
	var port: Dictionary = ports.get(berth, state.ports.get(str(berth), {}))
	var good := int(fleet.get("freight_good", -1))
	if order > 0:
		fleet.erase("port_order")
		fleet.returning_from = berth
	if good >= 0:
		fleet.erase("freight_good")
		fleet.erase("freight_quantity")
	if port.is_empty() or berth < 0 or berth >= Catalog.PORT_COUNT: return
	if order == 1:
		fleet.treasury = PortCall.invest(port, fleet.nation, int(fleet.treasury))
		return
	var indices: Array = port.get("price_indices", [])
	if market != null:
		for i in 10: indices.append(50 + market._indices[10 * berth + i])
	if indices.size() != 10: return
	var draw := func(n: int) -> int: return state.draw("ai", n)
	if good >= 0:
		PortCall.unload(good, indices, draw)
	elif order == 2:
		var shipment := PortCall.buy(berth, indices, int(fleet.treasury), draw)
		if not shipment.is_empty():
			fleet.freight_good = shipment.good
			fleet.freight_quantity = shipment.quantity
			fleet.treasury -= shipment.cost
	if market != null:
		for i in 10: market._indices[10 * berth + i] = indices[i] - 50


# Shared by the daily pass and the staggered offshore pass. Release the cargo
# and spend the national budget only on an actual departure.
static func _service_berth(state: State, fleet: Dictionary, ports: Dictionary, market: RefCounted) -> void:
	fleet.dock_days -= 1
	if fleet.dock_days == 0:
		var berth := int(fleet.port_id)
		var service := int(fleet.get("port_order", 0))
		if not _depart(state, fleet):
			fleet.dock_days = maxi(1, fleet.dock_days)
		elif service != 0:
			_business(state, fleet, berth, service, ports, market)
		else:
			if fleet.has("freight_good"):
				_business(state, fleet, berth, 0, ports, market)
			var revenue:=int(fleet.get("dock_revenue",0))
			if state.nations.size()==State.NATION_COUNT:
				if fleet.nation==State.NEUTRAL:
					var total:=0
					for nation:Dictionary in state.nations:total+=int(nation.revenue)
					revenue=floori(total/float(State.NATION_COUNT))
				else:revenue=int(state.nations[fleet.nation].revenue)
			stock_departure(state,fleet,revenue)


# MD $284C6 calls $27C94 for a pair of slots per half-hour. In the
# 72-by-72 local window $3C9BE excludes the ship from this extra pass.
# Midnight is handled separately by advance_day. Times are (start, end].
static func service_offshore(state: State, cell: Vector2i, start: int, end: int,
		ports: Dictionary = {}, market: RefCounted = null) -> void:
	if start >= end or start >= 35 or cell.x < 0 or cell.y < 0: return
	var window := Route.local_window(cell)
	for slot in range(maxi(1,start*2),mini(70,end*2)):
		if slot % 10 == 0: continue
		var fleet: Dictionary = state.ai_fleets["md-%02d" % slot]
		if fleet.mode != "docked" or window.has_point(_cell(fleet.position)): continue
		_service_berth(state, fleet, ports, market)
		_refresh_contact(fleet, state.elapsed_days)


static func advance_day(state: State, ports: Dictionary = {}, market: RefCounted = null) -> void:
	for slot in Catalog.FLEET_SLOTS:
		var fleet: Dictionary = state.ai_fleets["md-%02d" % slot]
		match fleet.mode:
			"docked":
				_service_berth(state, fleet, ports, market)
			"at_sea":
				var step: int = fleet.route_step
				if step < fleet.route.size():
					var next := Route.node_cell(fleet.route[step])
					fleet.position = [next.x, next.y]
					fleet.route_step += 1
				var berth := _berth(fleet.target_port)
				if step == fleet.route.size() or (fleet.route_step == fleet.route.size() and _cell(fleet.position) == berth):
					_enter_port(state, fleet)
		if fleet.mode == "docked":
			fleet.erase("sea_supplies")
		_refresh_contact(fleet, state.elapsed_days)


static func _enter_port(state: State, fleet: Dictionary) -> void:
	if fleet.erase("opening_return"):
		fleet.target_port = fleet.home_port
	var berth := _berth(fleet.target_port)
	fleet.position = [berth.x, berth.y]
	fleet.port_id = fleet.target_port
	fleet.mode = "docked"
	fleet.dock_days = 7 + state.draw("ai", 8)


static func relaunch(state: State, fleet: Dictionary) -> void:
	var home := _berth(fleet.home_port)
	fleet.merge({"position": [home.x, home.y], "target_port": fleet.home_port, "port_id": fleet.home_port,
		"route": [], "route_step": 0, "mode": "docked", "dock_days": 1}, true)
	_depart(state, fleet)
	_refresh_contact(fleet, state.elapsed_days)


static func deactivate(fleet: Dictionary) -> void:
	for key in ["opening_return", "port_order", "returning_from", "freight_good", "freight_quantity"]:
		fleet.erase(key)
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
