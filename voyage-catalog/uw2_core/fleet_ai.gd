class_name UW2FleetAI
extends RefCounted

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Route := preload("res://fleet_route.gd")
const GRAPH := Catalog.FLEET_ROUTES
const PEERS := preload("res://data/otto_fleet_35.json")
const FLAG_NAMES := ["葡萄牙", "西班牙", "奥斯曼", "英格兰", "意大利", "荷兰", "海盗"]
const RESERVED_HOMES := [0, 1, 2, 29, 8, 33, -1]
const OBSERVED_ORDERS := [5, 6, 35, 36]
const CONTACT_RANGE := 2.5
const ORDER_OPTIONS := 5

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
			var target := _initial_target(slot, entry.home_port)
			if not _set_course(entry, target):
				_set_course(entry, entry.home_port)
			_refresh_contact(entry, state.elapsed_days)
		state.ai_fleets[id] = entry


static func _initial_target(slot: int, home: int) -> int:
	if not OBSERVED_ORDERS.has(slot):
		return home
	var filename := "joao" if slot < 10 else "otto"
	var sample := load("res://data/%s_fleet_%02d.json" % [filename, slot]) as JSON
	var destination: Array = sample.data.destination
	for port: Dictionary in Catalog.PORTS.data:
		if port.x == destination[0] and port.y == destination[1]:
			return int(port.id)
	return home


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


static func _distance(first: Vector2, second: Vector2) -> float:
	var longitude := fposmod(second.x - first.x + Catalog.WIDTH * 0.5, Catalog.WIDTH) - Catalog.WIDTH * 0.5
	return Vector2(longitude, second.y - first.y).length()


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
			var distance := _distance(Vector2(berth), Vector2(Route.node_cell(index)))
			if distance < best_distance:
				best_distance = distance
				best = index
		closest.append(best)
	return closest


## One offshore waypoint per day, followed by a separate arrival at the ordered berth.
static func _set_course(fleet: Dictionary, target: int) -> bool:
	var start := _cell(fleet.position)
	var node := Route.anchor_node(start)
	var destination: int = _port_nodes[target]
	var route: Array = []
	var visited := {}
	while node >= 0 and node < GRAPH.data.nodes.size() and not visited.has(node):
		visited[node] = true
		if start != Route.node_cell(node) or not route.is_empty():
			route.append(node)
		if node == destination:
			fleet.merge({"route": route, "route_step": 0, "mode": "at_sea", "target_port": target,
				"port_id": -1, "dock_days": 0}, true)
			return true
		node = Route.next_node(node, destination)
	return false


static func _next_port(state: State, fleet: Dictionary) -> int:
	var current: int = fleet.port_id
	if current != fleet.home_port:
		return int(fleet.home_port)
	var position := Vector2(_berth(current))
	var choices: Array[Dictionary] = []
	for id in Catalog.PORT_COUNT:
		if id == current or Catalog.PORTS.data[id].locked:
			continue
		var distance := _distance(position, Vector2(_berth(id)))
		choices.append({"id": id, "distance": distance})
	choices.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		return first.id < second.id if first.distance == second.distance else first.distance < second.distance
	)
	return int(choices[state.draw("ai", ORDER_OPTIONS)].id)


static func advance_day(state: State) -> void:
	for slot in Catalog.FLEET_SLOTS:
		var fleet: Dictionary = state.ai_fleets["md-%02d" % slot]
		match fleet.mode:
			"docked":
				fleet.dock_days -= 1
				if fleet.dock_days == 0 and not _set_course(fleet, _next_port(state, fleet)):
					fleet.dock_days = 1
			"at_sea":
				var step: int = fleet.route_step
				if step < fleet.route.size():
					var next := Route.node_cell(fleet.route[step])
					fleet.position = [next.x, next.y]
					fleet.route_step += 1
				else:
					var berth := _berth(fleet.target_port)
					fleet.position = [berth.x, berth.y]
					fleet.port_id = fleet.target_port
					fleet.mode = "docked"
					fleet.dock_days = 7 + state.draw("ai", 8)
		_refresh_contact(fleet, state.elapsed_days)


static func _refresh_contact(fleet: Dictionary, day: int) -> void:
	fleet.encounterable = fleet.mode == "at_sea" and int(fleet.cooldown_until) <= day


static func nearby(state: State, radius := CONTACT_RANGE) -> Array[Dictionary]:
	var contacts: Array[Dictionary] = []
	if state.port_id != -1 or radius < 0.0 or not is_finite(radius):
		return contacts
	var origin := Vector2(_cell(state.position))
	for fleet: Dictionary in state.ai_fleets.values():
		if not fleet.encounterable:
			continue
		var distance := _distance(origin, Vector2(_cell(fleet.position)))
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
