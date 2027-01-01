class_name UW2HexBattleEngine
extends RefCounted
const Regional = preload("res://regional_ships.gd")

const Form := preload("res://jp_battle_formation.gd")
const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Fleet := preload("res://uw2_core/fleet_service.gd")
const Battery := preload("res://fleet_shipyard.gd")
const Duel := preload("res://uw2_core/combat/deck_duel_engine.gd")
const Contacts := preload("res://fleet_contacts_catalog.gd")
const Settlement := preload("res://uw2_core/combat/battle_settlement.gd")
const Bus := preload("res://uw2_core/story/event_bus.gd")

const Tactics := preload("res://jp_battle_ai.gd")
const Damage := preload("res://jp_battle_damage.gd")
const MAP_SIZE := Tactics.SIZE
const CUSTOM_MAX := Vector2i(52,48)
var _power := 0
const PLAYER := "player"
const ENEMY := "enemy"
const ESCORT_ORDERS := ["attack", "guard_flagship", "attack_flagship", "retreat", "manual"]
const PRIZE_ORDERS := ["recruit", "sell", "abandon"]
const AMMO_PER_SALVO := State.SUPPLY_SCALE

# Odd-column offset hexes. Directions run clockwise from north.
const EVEN_STEPS := [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(-1, -1)]
const ODD_STEPS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0)]
const HULL_ARMOR := {"teak": 0, "cedar": 0, "beech": 1, "oak": 2, "copper": 3, "iron": 5, "ironclad": 8}
const IMPACT_PARTS := [1, 1, 1, 1, 2, 2, 2, 2, 4, 4, 4, 4, 3, 3, 5, 5, 6, 6, 7]
const HEAVY_IMPACT_PARTS := [3, 3, 5, 5, 6, 6, 7]

var _id := ""
var _mission := ""
var _size := MAP_SIZE
var _land := {}
var _wind := 0
var _wind_force := 1
var _rng := 0
var _round := 1
var _round_limit := 28
var _objective := "flagship"
var _player_ids: Array[String] = []
var _enemy_ids: Array[String] = []
var _vessels := {}
var _enemy_nation := State.NEUTRAL
var _gold := 0
var _origin := {}
var _outcome := ""
var _reason := ""
var _orders_queue: Array[String] = []
var _ai_turn := false
var _enemy_duels := true
var _duel: Duel
var _duel_result := {}
var _duel_events: Array[Dictionary] = []
var _duel_attempts := 0
var _xp := {}
var _prizes := {}
var _settlement := {}
var _events: Bus


## With an empty opponent profile, use the encounter reserved by UW2FleetAI.
## A scenario can supply its own fleet and mission_id. Ship IDs are stable within
## the encounter, and formation overrides are keyed by those IDs.
static func start(state: State, opponent: Dictionary = {}, options: Dictionary = {}, events: Bus = null) -> UW2HexBattleEngine:
	if state == null or state.flagship_id.is_empty():
		return null
	var battle := new()
	battle._events = events
	return battle if battle._setup(state, opponent, options) else null


func _setup(state: State, opponent: Dictionary, options: Dictionary) -> bool:
	var fleet_id := str(opponent.get("fleet_id", state.pending_encounter.get("fleet_id", "") if opponent.is_empty() else ""))
	var world_fleet: Dictionary = state.ai_fleets.get(fleet_id, {})
	if not fleet_id.is_empty() and (world_fleet.is_empty() or not world_fleet.get("ships") is Array or world_fleet.ships.is_empty()):
		return false
	var fleet_profile := world_fleet if not fleet_id.is_empty() else opponent
	var opponents: Variant = fleet_profile.get("ships", [])
	var terrain: Variant = options.get("land", [])
	var placements: Variant = options.get("formation", {})
	if not opponents is Array or opponents.is_empty() or opponents.size() > State.FLEET_LIMIT \
		or not terrain is Array or not placements is Dictionary:
		return false
	_size = _cell(options.get("size", MAP_SIZE))
	var sequence: Variant = state.flags.get("battle_sequence", 0)
	if _size.x < 3 or _size.y < 3 or _size.x > CUSTOM_MAX.x or _size.y > CUSTOM_MAX.y \
		or not Catalog.integer(sequence, 0, State.MAX_SEQUENCE - 1):
		return false
	_id = "battle/%s/%d" % [state.captain_id, int(sequence) + 1]
	_mission = str(options.get("mission_id", opponent.get("mission_id", "")))
	_rng = int(options.get("seed", int(state.rng.get("ai", 0)) ^ int(sequence) ^ state.tick)) & 0xffffffff
	_wind_force = clampi(int(options.get("wind_force", 1 + _draw(8))), 1, 8)
	_wind = posmod(int(options.get("wind_direction", _draw(6))), 6)
	_round_limit = clampi(int(options.get("round_limit", maxi(1, 44 - state.tick))), 1, 120)
	_objective = str(options.get("objective", "flagship"))
	_enemy_duels = bool(options.get("enemy_duels", true))
	_enemy_nation = clampi(int(fleet_profile.get("nation", State.NEUTRAL)), 0, State.NEUTRAL)
	var purse := State.CASH_CAP if fleet_id.is_empty() else Contacts.victory_gold(int(world_fleet.get("treasury",0)))
	_gold = clampi(int(opponent.get("gold", 0 if fleet_id.is_empty() else purse)), 0, mini(purse, State.CASH_CAP))
	if _objective not in ["flagship", "fleet"]:
		return false
	for raw: Variant in terrain:
		var tile := _cell(raw)
		if not _on_map(tile):
			return false
		_land[tile] = true
	_origin = {"sequence": int(sequence), "captain_id": state.captain_id, "nation_id": state.nation_id,
		"flagship_id": state.flagship_id, "ships": state.ships.duplicate(true), "fleet_id": fleet_id,
		"enemy_fleet": world_fleet.duplicate(true), "pending": state.pending_encounter.duplicate(true),
	}
	_origin["loot_item"]=int(fleet_profile.get("loot_item",255))
	var admiral := Duel.fighter(state, state.admiral_id())
	for ship: Dictionary in state.ships:
		var captain := admiral if ship.id == state.flagship_id else _ship_captain(state, ship.id)
		if not _add_vessel(ship, PLAYER, captain, state.officers.get(captain.get("id", ""), {})):
			return false
		_player_ids.append(ship.id)
	_player_ids.erase(state.flagship_id)
	_player_ids.push_front(state.flagship_id)
	var aides:=[]
	for officer:Dictionary in state.officers.values():
		if officer.role in ["vice","surveyor"] and officer.get("vessel_id","")==state.flagship_id:
			aides.append(officer.duplicate(true))
	_vessels[state.flagship_id].aides=aides
	var commander_id := str(fleet_profile.get("commander_id", ""))
	var enemy_admiral: Variant = fleet_profile.get("admiral", Duel.fighter(state, commander_id, true))
	if not enemy_admiral is Dictionary:
		return false
	for index in opponents.size():
		if not opponents[index] is Dictionary:
			return false
		var raw: Dictionary = opponents[index]
		var captain: Variant = raw.get("captain", enemy_admiral)
		if not captain is Dictionary:
			return false
		var ship := _enemy_ship(raw, index)
		if ship.is_empty() or not _add_vessel(ship, ENEMY, captain, state.officers.get(commander_id, {})):
			return false
		_enemy_ids.append(ship.id)
	var enemy_flag := str(fleet_profile.get("flagship_id", ""))
	if enemy_flag.is_empty():
		enemy_flag = _enemy_ids[0]
		for id: String in _enemy_ids:
			if _vessels[id].hull_max > _vessels[enemy_flag].hull_max:
				enemy_flag = id
	if enemy_flag not in _enemy_ids:
		return false
	_enemy_ids.erase(enemy_flag)
	_enemy_ids.push_front(enemy_flag)
	if not _active(_vessels[state.flagship_id]) or not _active(_vessels[enemy_flag]):
		return false
	var formation: Dictionary = placements.duplicate(true)
	for index in opponents.size():
		var raw: Dictionary = opponents[index]
		var id := str(raw.get("id", "enemy-%d" % index))
		if raw.has("cell") and not formation.has(id):
			formation[id] = {"cell": raw.cell, "heading": raw.get("heading", 5)}
	var slot := int(fleet_profile.get("slot",0))
	for id in _enemy_ids:
		var foe:Dictionary=_vessels[id]
		if not _active(foe): continue
		_power+=int(foe.hull_max)
		var hull := Fleet.ship_model(foe.model_id)
		var order := Tactics.order(_rng,int(foe.stats.get("勇气",50)),slot,int(foe.supplies.ammo),not int(hull.native_index) in preload("res://sailing_weather.gd").OARED)
		foe.command=int(order[0])
		_rng=int(order[1])
	if _size==MAP_SIZE and formation.is_empty():
		var relative:Vector2i=options.get("relative_cell",Vector2i(-1,0))
		if not options.has("relative_cell") and fleet_profile.has("position"):
			var target:Variant=fleet_profile.position
			if not Catalog.sea_cell(target): return false
			var dx:=int(state.position[0])-int(target[0])
			relative=Vector2i(posmod(dx+(Catalog.WIDTH>>1),Catalog.WIDTH)-(Catalog.WIDTH>>1),int(state.position[1])-int(target[1]))
		var stream:=Damage.new(_rng)
		var occupied:=_land.duplicate()
		for ids:Array in [_player_ids,_enemy_ids]:
			var friendly:=ids==_player_ids
			var center:=Form.anchor(relative if friendly else Vector2i.ZERO)
			var points:=Form.place(stream,occupied,center,ids.size())
			if points.size()!=ids.size(): return false
			var face:=Form.facing(int(options.get("player_course",2) if friendly else fleet_profile.get("sea_course",6)))
			for i in ids.size():
				formation[ids[i]]={"cell":points[i],"heading":face}
		_rng=stream.state
	if not _place_fleets(formation): return false
	_refresh_movement()
	return true


static func _ship_captain(state: State, vessel_id: String) -> Dictionary:
	for officer: Dictionary in state.officers.values():
		if officer.role == "captain" and officer.vessel_id == vessel_id:
			return Duel.fighter(state, officer.id)
	return {"combat_level": 1, "navigation": 1, "swordsmanship": 30, "courage": 30}


static func _enemy_ship(raw: Dictionary, index: int) -> Dictionary:
	var model := str(raw.get("model_id", "caravela_latina"))
	var id := str(raw.get("id", "enemy-%d" % index))
	var specs := Fleet.ship_model(model)
	if specs.is_empty() or not raw.get("supplies", {}) is Dictionary or not raw.get("cargo", {}) is Dictionary:
		return {}
	var hull_max := clampi(int(raw.get("hull_max", maxi(raw.get("hull", 1), specs.hull))), 1, 10_000)
	var crew_max := clampi(int(raw.get("crew_max", maxi(raw.get("crew", 1), specs.crew))), int(specs.minimum_crew), 1000)
	var gunports := clampi(int(raw.get("gunports", maxi(raw.get("guns", 0), specs.guns))), 0, 1000)
	var ship := Fleet.make_ship(id, model, raw.merged({
		"hull_max": hull_max, "hull": clampi(int(raw.get("hull", hull_max)), 0, hull_max),
		"crew_max": crew_max, "crew": clampi(int(raw.get("crew", crew_max)), 0, crew_max), "gunports": gunports,
		"guns": clampi(int(raw.get("guns", gunports)), 0, gunports),
		"supplies": raw.get("supplies", {"ammo": int(raw.get("ammo", gunports)) * AMMO_PER_SALVO}),
	}, true))
	for key: String in ["watch", "morale", "rudder_wear", "propulsion_wear"]:
		if raw.has(key):
			ship[key] = Catalog.plain(raw[key])
	return ship


func _add_vessel(ship: Dictionary, side: String, captain: Dictionary, officer: Dictionary) -> bool:
	if not State._valid_ship(ship) or _vessels.has(ship.id):
		return false
	var model := Fleet.ship_model(ship.model_id)
	var fittings: Dictionary = Regional.fittings(ship.model_id) if model.native_index<0 else Catalog.WEATHER.data.fittings[int(model.native_index)]
	var vessel := ship.duplicate(true)
	vessel.merge({"side": side, "captain": captain.duplicate(true), "stats": officer.get("stats", {}).duplicate(true),
		"skills": int(officer.get("skills", 0)), "base_rudder": int(fittings.rudder), "base_propulsion": int(fittings.propulsion),
		"morale": clampi(int(ship.get("morale", 100)), 0, 100), "hull_floor": mini(int(ship.hull_max), maxi(1, int(model.hull) >> 2)),
		"order": "guard_flagship" if side == PLAYER else "attack", "acted": false, "movement_left": 0, "momentum": 0,
		"status": "sunk" if ship.hull == 0 else ("disabled" if ship.crew == 0 else "afloat"),
	}, true)
	_vessels[ship.id] = vessel
	return true


@warning_ignore("integer_division")
func _place_fleets(formation: Dictionary) -> bool:
	var used := _land.duplicate()
	for id: String in formation:
		if not _vessels.has(id) or not formation[id] is Dictionary:
			return false
		var point := _cell(formation[id].get("cell"))
		var heading: Variant = formation[id].get("heading", 2 if id in _player_ids else 5)
		if not _on_map(point) or used.has(point) or not Catalog.integer(heading, 0, 5):
			return false
		_vessels[id].merge({"cell": point, "heading": int(heading)}, true)
		used[point] = true
	for side: Array in [_player_ids, _enemy_ids]:
		var friendly := side == _player_ids
		for index in side.size():
			var ship: Dictionary = _vessels[side[index]]
			if ship.has("cell"):
				continue
			var spread := 1 + (index - 1) / 2 if index > 0 else 0
			var stagger := 1 if index % 2 != 0 else -1
			var anchor := Vector2i(clampi(_size.x / 2 + (-3 if friendly else 3), 0, _size.x - 1),
				clampi(_size.y / 2 + spread * stagger, 0, _size.y - 1))
			var point := _free_cell(anchor, used)
			if point.x < 0:
				return false
			ship.merge({"cell": point, "heading": 2 if friendly else 5}, true)
			used[point] = true
	return true


func _free_cell(anchor: Vector2i, used: Dictionary) -> Vector2i:
	if not used.has(anchor):
		return anchor
	var best := Vector2i(-1, -1)
	var distance := _size.x + _size.y
	for y in _size.y:
		for x in _size.x:
			var point := Vector2i(x, y)
			var range_to_anchor := hex_distance(anchor, point)
			if not used.has(point) and range_to_anchor < distance:
				best = point
				distance = range_to_anchor
	return best


static func neighbor(point: Vector2i, direction: int) -> Vector2i:
	return point + (EVEN_STEPS if (point.x & 1) == 0 else ODD_STEPS)[posmod(direction, 6)]


static func hex_distance(first: Vector2i, second: Vector2i) -> int:
	var dx := absi(first.x - second.x)
	var dy := absi(_double_row(first) - _double_row(second))
	return (maxi(dx, dy) + dx) >> 1


static func _double_row(point: Vector2i) -> int:
	return 2 * point.y + (point.x & 1)


static func _cell(raw: Variant) -> Vector2i:
	if raw is Vector2i:
		return raw
	if Catalog.integer_row(raw, 2, 0, 1000):
		return Vector2i(raw[0], raw[1])
	return Vector2i(-1, -1)


func _on_map(point: Vector2i) -> bool:
	return point.x >= 0 and point.y >= 0 and point.x < _size.x and point.y < _size.y


func _edge_distance(point: Vector2i) -> int:
	return mini(mini(point.x, _size.x - 1 - point.x), mini(point.y, _size.y - 1 - point.y))


static func _active(ship: Dictionary) -> bool:
	return ship.get("status") == "afloat"


static func _direction_delta(first: int, second: int) -> int:
	var clockwise := posmod(first - second, 6)
	return mini(clockwise, 6 - clockwise)


func _occupied(except_id: String) -> Dictionary:
	var blocked := _land.duplicate()
	for ship: Dictionary in _vessels.values():
		if ship.id != except_id and ship.status in ["afloat", "disabled"]:
			blocked[ship.cell] = true
	return blocked


@warning_ignore("integer_division")
func _refresh_movement() -> void:
	for ship: Dictionary in _vessels.values():
		if not _active(ship):
			continue
		var seamanship := clampi(int(ship.stats.get("航海术", 50)), 0, 100)
		var sail_power := (20 + 8 * _propulsion(ship) * _wind_force / 150) * seamanship / 100
		ship.movement_left = clampi(sail_power + int(ship.captain.get("navigation", 1)) * sail_power / 15, 10, 25)
		if int(ship.crew) < int(ship.minimum_crew) or int(ship.watch[0]) == 0:
			ship.movement_left = mini(int(ship.movement_left), 10)
		ship.acted = false


static func _propulsion(ship: Dictionary) -> int:
	return maxi(0, int(ship.base_propulsion) - int(ship.propulsion_wear))


static func _rudder(ship: Dictionary) -> int:
	return maxi(0, int(ship.base_rudder) - int(ship.rudder_wear))


@warning_ignore("integer_division")
static func _inertia(ship: Dictionary) -> int:
	var base := _rudder(ship) * clampi(int(ship.stats.get("航海术", 50)), 0, 100) / 200
	return mini(100, base + int(ship.captain.get("navigation", 1)) * base / 15)


## The MD/DOS wind cost table is symmetric around the downwind heading.
@warning_ignore("integer_division")
func movement_cost(ship_id: String, direction: int, from_heading := -1) -> int:
	if not _vessels.has(ship_id) or direction < 0 or direction > 5 or from_heading < -1 or from_heading > 5:
		return -1
	var ship: Dictionary = _vessels[ship_id]
	var facing: int = ship.heading if from_heading == -1 else from_heading
	var wind_offset := _direction_delta(direction, _wind)
	if direction == facing:
		return 5 + _propulsion(ship) * (wind_offset + 1) / 100
	if _direction_delta(direction, facing) > 1:
		return -1
	return 5 if wind_offset < 2 else 10 - 5 * _rudder(ship) / 100


func _step(ship: Dictionary, pose: Dictionary, direction: int, blocked: Dictionary) -> Dictionary:
	var cost := movement_cost(ship.id, direction, pose.heading)
	var momentum := mini(100, _inertia(ship) + int(pose.momentum))
	if cost < 0 or cost > pose.movement_left or (direction != pose.heading and momentum < 50):
		return {}
	var destination := neighbor(pose.cell, direction)
	if not _on_map(destination) or blocked.has(destination):
		return {}
	return {"cell": destination, "heading": direction, "movement_left": int(pose.movement_left) - cost,
		"momentum": momentum if direction == pose.heading else 0}


func move(ship_id: String, direction: int) -> Dictionary:
	return move_path(ship_id, [direction])


func move_path(ship_id: String, directions: Array) -> Dictionary:
	var ship := _command_ship(ship_id)
	if ship.is_empty() or directions.is_empty() or not Catalog.integer_row(directions, directions.size(), 0, 5):
		return _error("invalid_move")
	return _move_path(ship, directions)


func _move_path(ship: Dictionary, directions: Array) -> Dictionary:
	var pose := _pose(ship)
	var blocked := _occupied(ship.id)
	var previous: int = ship.movement_left
	for direction: int in directions:
		pose = _step(ship, pose, direction, blocked)
		if pose.is_empty():
			return _error("impassable_move")
	var origin: Vector2i = ship.cell
	ship.merge(pose, true)
	turn_log.sail(ship, origin, directions)
	return {"ok": true, "code": "moved", "ship_id": ship.id, "cell": ship.cell, "cost": previous - int(ship.movement_left)}


func turn(ship_id: String, heading: int) -> Dictionary:
	var ship := _command_ship(ship_id)
	if ship.is_empty() or ship.heading == heading:
		return _error("invalid_turn")
	return _turn(ship, heading)


func _turn(ship: Dictionary, heading: int) -> Dictionary:
	var cost := movement_cost(ship.id, heading)
	if cost < 0 or ship.movement_left < cost:
		return _error("invalid_turn")
	ship.heading = heading
	ship.momentum = 0
	ship.movement_left -= cost
	return {"ok": true, "code": "turned", "cost": cost, "heading": heading}


static func _pose(ship: Dictionary) -> Dictionary:
	return {"cell": ship.cell, "heading": ship.heading, "movement_left": ship.movement_left, "momentum": ship.momentum}


func reachable(ship_id: String) -> Array[Dictionary]:
	var ship: Dictionary = _vessels.get(ship_id, {})
	var positions: Array[Dictionary] = []
	if not _active(ship) or ship.acted:
		return positions
	var blocked := _occupied(ship_id)
	var visited := {}
	positions.append(_pose(ship).merged({"path": []}))
	var index := 0
	while index < positions.size():
		var pose: Dictionary = positions[index]
		index += 1
		for turn_offset in [-1, 0, 1]:
			var direction := posmod(int(pose.heading) + turn_offset, 6)
			var next := _step(ship, pose, direction, blocked)
			if next.is_empty():
				continue
			var key := Vector4i(next.cell.x, next.cell.y, next.heading, next.momentum)
			if int(visited.get(key, -1)) >= int(next.movement_left):
				continue
			visited[key] = next.movement_left
			next.path = pose.path + [direction]
			positions.append(next)
	return positions


static func in_firing_arc(point: Vector2i, target: Vector2i, heading: int, maximum_range: int) -> bool:
	var distance := hex_distance(point, target)
	if distance < 2 or distance > maximum_range:
		return false
	var dx := target.x - point.x
	var dy := _double_row(target) - _double_row(point)
	match posmod(heading, 3):
		0: return absi(dy) <= absi(dx)
		1: return absi(dy) >= absi(dx) and dx * dy >= 0
		2: return absi(dy) >= absi(dx) and dx * dy <= 0
	return false


func cannon(ship_id: String, target_id: String) -> Dictionary:
	var ship := _command_ship(ship_id)
	var target := _target(ship, target_id)
	if target.is_empty():
		return _error("invalid_target")
	return _cannon(ship, target)


@warning_ignore("integer_division")
static func _fighting_crew(ship: Dictionary) -> int:
	# The M1 watch allocator gives the battle watch the rounding remainder.
	return int(ship.crew) - int(ship.crew) * (int(ship.watch[0]) + int(ship.watch[1])) / 100


func _can_fire(ship: Dictionary, target: Dictionary, pose: Dictionary) -> bool:
	var gun: Dictionary = Battery.CANNONS.get(ship.gun_kind, {})
	return not gun.is_empty() and ship.guns > 0 and _fighting_crew(ship) > 0 and ship.supplies.ammo >= AMMO_PER_SALVO \
		and in_firing_arc(pose.cell, target.cell, pose.heading, gun.range)


@warning_ignore("integer_division")
func _cannon(ship: Dictionary, target: Dictionary) -> Dictionary:
	if not _can_fire(ship, target, ship):
		return _error("cannon_unavailable")
	var gun: Dictionary = Battery.CANNONS[ship.gun_kind]
	var distance := hex_distance(ship.cell, target.cell)
	var gunners := mini(int(ship.guns), _fighting_crew(ship))
	var damage := Damage.new(_rng)
	var before := _jp_unit(target)
	var after := before.duplicate()
	var lead: Dictionary=_vessels[_player_ids[0]]
	var protected: bool = _round<=3 and target.side==PLAYER and lead.get("model_id","")=="variant_it_2" and _active(lead)
	var wear := damage.fire(_jp_unit(ship),after,distance,protected)
	_rng=damage.state
	var casualties := int(target.crew)-int(after.crew)
	var hull_before := int(target.hull)
	target.hull=after.hull
	target.hull_max=after.hull_max
	target.crew=after.crew
	target.rudder_wear=mini(100,int(target.rudder_wear)+int(before.rudder)-int(after.rudder))
	target.propulsion_wear=mini(100,int(target.propulsion_wear)+int(before.speed)-int(after.speed))
	var penetration := maxi(0,int(gun.power)/3-int(HULL_ARMOR.get(target.material,0)))
	ship.supplies.ammo -= AMMO_PER_SALVO
	ship.acted = true
	_update_damage(target)
	_award_attack(ship, target)
	_check_finished()
	turn_log.action("fire", ship, target)
	return {"ok": true, "code": "fired", "gun_kind": ship.gun_kind, "distance": distance, "gunners": gunners,
		"ammo_used": AMMO_PER_SALVO, "hull_damage": hull_before - int(target.hull), "casualties": casualties,
		"penetration": penetration, "damage_parts": wear, "outcome": _outcome}


func board(ship_id: String, target_id: String) -> Dictionary:
	var ship := _command_ship(ship_id)
	var target := _target(ship, target_id)
	if target.is_empty() or hex_distance(ship.cell, target.cell) != 1 or _fighting_crew(ship) == 0:
		return _error("boarding_unavailable")
	return _board(ship, target)


func _board(ship: Dictionary, target: Dictionary) -> Dictionary:
	var damage := Damage.new(_rng)
	var a := _jp_unit(ship)
	var b := _jp_unit(target)
	var lead: Dictionary=_vessels[_player_ids[0]]
	var guarded:bool=lead.get("model_id","")=="golden_horn" and _active(lead)
	damage.board(a,b,guarded and ship.side==PLAYER,guarded and target.side==PLAYER)
	_rng=damage.state
	var enemy_losses := int(target.crew)-int(b.crew)
	var own_losses := int(ship.crew)-int(a.crew)
	ship.crew=a.crew
	target.crew=b.crew
	ship.acted = true
	_update_damage(target)
	_update_damage(ship)
	_award_attack(ship, target)
	_check_finished()
	turn_log.action("board", ship, target)
	return {"ok": true, "code": "boarded", "casualties": enemy_losses, "counter_casualties": own_losses,
		"target_morale": target.morale, "outcome": _outcome}


static func _update_damage(ship: Dictionary) -> void:
	if ship.hull == 0:
		ship.status = "sunk"
	elif ship.crew == 0:
		ship.status = "disabled"


func _award_attack(ship: Dictionary, target: Dictionary) -> void:
	var id := str(ship.captain.get("id", ""))
	if ship.side == PLAYER and not id.is_empty():
		_xp[id] = int(_xp.get(id, 0)) + (20 if _active(target) else 20 * int(target.hull_max))


func _command_ship(ship_id: String) -> Dictionary:
	var ship: Dictionary = _vessels.get(ship_id, {})
	if _duel != null or _ai_turn or not _outcome.is_empty() or not _active(ship) or ship.side != PLAYER or ship.acted:
		return {}
	return ship


func _target(ship: Dictionary, target_id: String) -> Dictionary:
	var target: Dictionary = _vessels.get(target_id, {})
	return target if not ship.is_empty() and _active(target) and ship.side != target.side else {}


func challenge_duel(ship_id: String, target_id: String) -> Dictionary:
	var ship := _command_ship(ship_id)
	var target := _target(ship, target_id)
	if target.is_empty() or ship_id != _player_ids[0] or target_id != _enemy_ids[0] or hex_distance(ship.cell, target.cell) != 1:
		return _error("duel_unavailable")
	if int(ship.crew) + _draw(int(ship.captain.get("luck", 50))) < int(target.crew):
		return {"ok": false, "code": "duel_refused"}
	return _start_duel(false)


func _start_duel(enemy_attacked: bool) -> Dictionary:
	_duel_attempts += 1
	var flagship: Dictionary = _vessels[_player_ids[0]]
	var enemy: Dictionary = _vessels[_enemy_ids[0]]
	var initiator := enemy if enemy_attacked else flagship
	initiator.acted = true
	if enemy_attacked: turn_log.action("challenge", initiator)
	var balance := int(_duel_result.get("player_balance", 100))
	_duel = Duel.from_fighters(flagship.captain, enemy.captain, _draw(32768),
		{"continuation_id": _id, "duel_id": "%s/duel/%d" % [_id, _duel_attempts],
		"player_defends_first": enemy_attacked, "initial_balance": balance})
	return {"ok": true, "code": "duel_started", "duel": _duel, "duel_id": _duel.snapshot().duel_id}


func active_duel() -> Duel:
	return _duel


func resolve_duel() -> Dictionary:
	if _duel == null or _duel.result().is_empty():
		return _error("duel_pending")
	_duel_result = _duel.result()
	_duel = null
	var summary := _duel_result.duplicate(true).merged({"mission_id": _mission, "fleet_id": _origin.fleet_id})
	_duel_events.append(summary.duplicate(true))
	var admiral: String = _vessels[_player_ids[0]].captain.id
	_xp[admiral] = int(_xp.get(admiral, 0)) + int(summary.combat_xp)
	match summary.outcome:
		"win": _finish("win", "admiral_duel", true)
		"loss": _finish("loss", "admiral_duel", true)
		_:
			if _ai_turn:
				_run_orders()
	return summary.merged({"ok": true, "code": "duel_resolved", "battle_outcome": _outcome})


func select_duel_card(index: int) -> Dictionary:
	if _duel == null:
		return _error("duel_unavailable")
	var played := _duel.select_card(index)
	if played.ok and not str(played.outcome).is_empty():
		played.battle = resolve_duel()
	return played


func attempt_duel_flee() -> Dictionary:
	if _duel == null:
		return _error("duel_unavailable")
	var played := _duel.attempt_flee()
	if played.ok and not str(played.outcome).is_empty():
		played.battle = resolve_duel()
	return played


func escort_order(ship_id: String, order: String) -> Dictionary:
	var ship: Dictionary = _vessels.get(ship_id, {})
	if _outcome != "" or _duel != null or _ai_turn or not _active(ship) or ship_id not in _player_ids \
		or ship_id == _player_ids[0] or order not in ESCORT_ORDERS:
		return _error("invalid_escort_order")
	ship.order = order
	return {"ok": true, "code": "escort_ordered", "ship_id": ship_id, "order": order}


func retreat(ship_id := "") -> Dictionary:
	if _player_ids.is_empty():
		return _error("retreat_unavailable")
	var ship := _command_ship(_player_ids[0] if ship_id.is_empty() else ship_id)
	if ship.is_empty() or _edge_distance(ship.cell) != 0:
		return _error("retreat_unavailable")
	_leave(ship)
	return {"ok": true, "code": "retreated", "ship_id": ship.id, "outcome": _outcome}


func _leave(ship: Dictionary) -> void:
	turn_log.action("leave", ship)
	ship.status = "escaped"
	if ship.id == _player_ids[0]:
		_finish("retreat", "edge")
	elif ship.id == _enemy_ids[0] and _objective == "flagship":
		_finish("win", "enemy_withdrew")
	else:
		_check_finished()


func surrender() -> Dictionary:
	if _player_ids.is_empty() or _command_ship(_player_ids[0]).is_empty():
		return _error("surrender_unavailable")
	_finish("loss", "surrender", true)
	return {"ok": true, "code": "surrendered", "outcome": _outcome}


var turn_log := preload("res://naval_turn_log.gd").new()


func watch_turn() -> void:
	turn_log.begin(_player_ids.map(func(id): return _vessels[id]), _enemy_ids.map(func(id): return _vessels[id]))


func end_turn() -> Dictionary:
	if _ai_turn or _duel != null or not _outcome.is_empty() or _player_ids.is_empty():
		return _error("turn_unavailable")
	_ai_turn = true
	for id: String in _player_ids.slice(1):
		if _vessels[id].order != "manual":
			_orders_queue.append(id)
	_orders_queue.append_array(_enemy_ids)
	_run_orders()
	return {"ok": true, "code": "turn_ended", "round": _round, "outcome": _outcome, "duel_pending": _duel != null}


func _run_orders() -> void:
	while _outcome.is_empty() and _duel == null and not _orders_queue.is_empty():
		var ship: Dictionary = _vessels[_orders_queue.pop_front()]
		if _active(ship) and not ship.acted:
			var start := turn_log.events.size()
			_order(ship)
			if start == turn_log.events.size(): turn_log.action("wait", ship)
	if _duel != null:
		return
	_ai_turn = false
	if not _outcome.is_empty():
		return
	if _round >= _round_limit:
		_finish("draw", "sunset")
		return
	_round += 1
	_refresh_movement()


func _jp_unit(ship:Dictionary) -> Dictionary:
	var gun:Dictionary = Battery.CANNONS.get(ship.gun_kind,{})
	var power := int(gun.get("power",0))
	var sword := clampi(int(ship.captain.get("swordsmanship",50)),0,100)
	var level := int(ship.captain.get("combat_level",1))
	var full_contact:bool = ship.id==_enemy_ids[0] or ship.side==PLAYER
	var mode := int(ship.get("command",3))
	if ship.side==PLAYER:
		mode = {"attack":3,"guard_flagship":7,"attack_flagship":3,"retreat":8}.get(ship.order,0)
	var stats:={"cell":ship.cell,"face":ship.heading,"crew":ship.crew,"hull":ship.hull,"hull_max":ship.hull_max,
		"stock":int(ship.hull_floor)*4,"cap":ship.crew_max,"troops":ship.watch[2],"guns":ship.guns,
		"mode":mode,"momentum":ship.momentum,"combat":level,"sword":sword,
		"contact":Damage.contact(sword,level,full_contact),"gunner":int(ship.skills)&4,
		"leadership":clampi(int(ship.stats.get("统率力",50)),0,100),
		"reach":int(gun.get("range",0)) if ship.guns>0 else 0,
		"ratings":Damage.ratings(power,int(gun.get("range",0)) if ship.guns>0 else 0),"ammo":int(ship.supplies.ammo>=AMMO_PER_SALVO and ship.guns>0),
		"level":int(ship.captain.get("navigation",1)),"skill":clampi(int(ship.stats.get("航海术",50)),0,100),
		"rudder":_rudder(ship),"speed":_propulsion(ship),"budget":int(ship.movement_left)}
	Damage.assist(stats,ship.get("aides",[]))
	return stats


func _advance_presentation(draws:int) -> void:
	var stream:=Damage.new(_rng)
	stream.advance(draws)
	_rng=stream.state


func _order(ship: Dictionary) -> void:
	# Keep a separate branch for custom scenarios with non-MD dimensions.
	if _size!=Tactics.SIZE:
		_custom_order(ship)
		return
	var ally_ids := _player_ids if ship.side==PLAYER else _enemy_ids
	var foe_ids := _enemy_ids if ship.side==PLAYER else _player_ids
	var allies := ally_ids.map(func(id): return _vessels[id]).filter(_active)
	var rivals := foe_ids.map(func(id): return _vessels[id]).filter(_active)
	if allies.is_empty() or rivals.is_empty(): return
	_advance_presentation(Damage.SELECT_DRAWS)
	var own := allies.map(_jp_unit)
	var enemy := rivals.map(_jp_unit)
	var index := allies.find(ship)
	var actor:Dictionary = own[index]
	var lead:Dictionary = own[0]
	if ship.side==ENEMY and (lead.crew*10<=lead.cap*4 or lead.hull*10<=lead.hull_max*4):
		actor.mode|=8
		ship.command=actor.mode
	var ai := Tactics.new()
	var choice := ai.plan(own,enemy,index,_wind,_wind_force,_occupied(ship.id))
	if choice[0]==-1:
		_leave(ship)
		return
	var path:Array=choice[1]
	if not path.is_empty() and choice[0]!=Tactics.key(ship.cell):
		if not _move_path(ship,path).ok: return
		_advance_presentation(Damage.STEP_DRAWS*path.size())
	elif not path.is_empty():
		if ship.heading != path[0]: turn_log.action("turn", ship, {}, path[0])
		ship.heading=path[0]
		ship.momentum=mini(100,ship.momentum+ai.turning)
	if not (int(ai.mask.get(Tactics.key(ship.cell),0))&128): return
	var pick := Tactics.choose(_jp_unit(ship),enemy,0 if ship.order=="attack_flagship" else -1)
	if pick[0]==0: return
	if pick[0]==1: _advance_presentation(Damage.SALVO_START)
	if _ai_attack(ship,rivals[pick[1]]) and _duel==null:
		_advance_presentation(Damage.salvo_end(ship.cell,rivals[pick[1]].cell) if pick[0]==1 else Damage.BOARD_END)


func _custom_order(ship: Dictionary) -> void:
	var goal := _ai_target(ship)
	var leaving: bool = ship.order == "retreat" or (ship.side == ENEMY and int(ship.morale) <= 20)
	if leaving and _edge_distance(ship.cell) == 0:
		_leave(ship)
		return
	if goal.is_empty() and not leaving:
		return
	var best := _pose(ship).merged({"path": []})
	var best_score := _position_score(ship, goal, best, leaving)
	for pose: Dictionary in reachable(ship.id):
		var score := _position_score(ship, goal, pose, leaving)
		if score > best_score:
			best = pose
			best_score = score
	if not best.path.is_empty():
		_move_path(ship, best.path)
	if leaving or not _ai_attack(ship, goal):
		if leaving and _edge_distance(ship.cell) == 0:
			_leave(ship)
		else:
			_ai_turn_towards(ship, goal, leaving)


func _ai_target(ship: Dictionary) -> Dictionary:
	var opponents := _enemy_ids if ship.side == PLAYER else _player_ids
	var flag: Dictionary = _vessels[opponents[0]]
	if ship.order == "attack_flagship" and _active(flag):
		return flag
	var result := {}
	var best := 1_000_000
	var guard: bool = ship.order == "guard_flagship"
	var home: Vector2i = _vessels[_player_ids[0]].cell if guard else ship.cell
	for id: String in opponents:
		var target: Dictionary = _vessels[id]
		if not _active(target):
			continue
		var score := hex_distance(ship.cell, target.cell) + (3 * hex_distance(home, target.cell) if guard else 0)
		if score < best:
			result = target
			best = score
	return result


func _position_score(ship: Dictionary, goal: Dictionary, pose: Dictionary, leaving: bool) -> int:
	if leaving:
		return -20 * _edge_distance(pose.cell) + int(pose.movement_left)
	var gap := hex_distance(pose.cell, goal.cell)
	var attacking := (_fighting_crew(ship) > 0 and gap == 1) or _can_fire(ship, goal, pose)
	var score := -20 * gap + int(pose.movement_left)
	if attacking:
		score += 40
	if ship.order == "guard_flagship":
		var home: Vector2i = _vessels[_player_ids[0]].cell
		score -= 10 * hex_distance(pose.cell, home)
	return score


func _ai_turn_towards(ship: Dictionary, goal: Dictionary, leaving: bool) -> void:
	var heading: int = ship.heading
	var score := -1_000_000
	var blocked := _occupied(ship.id)
	for offset in [0, -1, 1]:
		var direction := posmod(int(ship.heading) + offset, 6)
		var next := neighbor(ship.cell, direction)
		if not _on_map(next) or blocked.has(next):
			continue
		var rank := -_edge_distance(next) if leaving else -hex_distance(next, goal.cell)
		if rank > score:
			score = rank
			heading = direction
	if heading != ship.heading:
		_turn(ship, heading)
	elif score == -1_000_000:
		_turn(ship, posmod(int(ship.heading) + 1, 6))


func _ai_attack(ship: Dictionary, target: Dictionary) -> bool:
	var distance := hex_distance(ship.cell, target.cell)
	if distance == 1 and _fighting_crew(ship) > 0:
		if _enemy_duels and ship.id == _enemy_ids[0] and target.id == _player_ids[0] and _ai_challenges(ship, target):
			_start_duel(true)
		else:
			_board(ship, target)
		return true
	if _can_fire(ship, target, ship):
		_cannon(ship, target)
		return true
	return false


func _ai_challenges(ship: Dictionary, target: Dictionary) -> bool:
	return int(ship.captain.get("swordsmanship", 50)) + _draw(15) >= int(target.captain.get("swordsmanship", 50)) \
		and int(ship.captain.get("luck", 50)) >= _draw(target.crew)


func _check_finished() -> void:
	var flagship: Dictionary = _vessels[_player_ids[0]]
	var enemy_flag: Dictionary = _vessels[_enemy_ids[0]]
	if not _active(flagship):
		_finish("loss", "flagship_disabled" if flagship.hull > 0 else "flagship_sunk")
	elif _active(enemy_flag) and int(enemy_flag.morale) == 0:
		_finish("win", "enemy_surrendered", true)
	elif _objective == "flagship" and not _active(enemy_flag):
		_finish("win", "enemy_surrendered" if enemy_flag.status == "disabled" else "flagship_sunk", true)
	elif not _enemy_ids.any(func(id: String) -> bool: return _active(_vessels[id])):
		_finish("win", "fleet_defeated")


func _finish(outcome: String, reason: String, surrendering := false) -> void:
	if outcome=="win":
		for id in _player_ids:
			var vessel:Dictionary=_vessels[id]
			var captain := str(vessel.captain.get("id",""))
			if _active(vessel) and not captain.is_empty():
				_xp[captain]=int(_xp.get(captain,0))+floori(_power/5.0)
	_outcome = outcome
	_reason = reason
	_orders_queue.clear()
	var losing := _enemy_ids if outcome == "win" else _player_ids
	if outcome != "win" and not surrendering:
		return
	for id: String in losing:
		var ship: Dictionary = _vessels[id]
		if ship.status == "disabled" or (surrendering and ship.status == "afloat"):
			ship.status = "captured"


func prize_gold() -> int:
	return _gold if _outcome == "win" and _reason!="enemy_withdrew" else 0


func choose_prize(ship_id: String, action: String, captain_id := "", ship_name := "") -> Dictionary:
	if _outcome != "win" or not _settlement.is_empty() or ship_id not in _enemy_ids \
		or _vessels[ship_id].status != "captured" or action not in PRIZE_ORDERS:
		return _error("invalid_prize")
	var name := ship_name.strip_edges()
	if name.length() > 24 or name.contains("\n") or name.contains("\r") or (action != "recruit" and (captain_id != "" or name != "")):
		return _error("invalid_prize_details")
	_prizes[ship_id] = {"action": action, "captain_id": captain_id, "name": name}
	return {"ok": true, "code": "prize_selected", "ship_id": ship_id, "action": action}


func ship(ship_id: String) -> Dictionary:
	return _vessels.get(ship_id, {}).duplicate(true)


func snapshot() -> Dictionary:
	return {"battle_id": _id, "mission_id": _mission, "round": _round, "round_limit": _round_limit,
		"size": _size, "land": _land.keys(), "wind_direction": _wind, "wind_force": _wind_force,
		"player_ids": _player_ids.duplicate(), "enemy_ids": _enemy_ids.duplicate(), "ships": _vessels.duplicate(true),
		"outcome": _outcome, "reason": _reason, "duel": _duel.snapshot() if _duel != null else {},
		"prize_orders": _prizes.duplicate(true), "settlement": _settlement.duplicate(true)}


func result() -> Dictionary:
	if _outcome.is_empty():
		return {}
	var captured: Array[String] = []
	for id: String in _enemy_ids:
		if _vessels[id].status == "captured":
			captured.append(id)
	return {"battle_id": _id, "mission_id": _mission, "fleet_id": _origin.fleet_id,
		"outcome": _outcome, "reason": _reason, "captured_ids": captured, "duel": _duel_result.duplicate(true)}


## The settlement validates a detached world snapshot and publishes only after commit.
func apply_result(state: State) -> Dictionary:
	if _events != null and _events.is_dispatching():
		return _error("reentrant_dispatch")
	if _outcome.is_empty() or state == null:
		return _error("battle_pending")
	if not _settlement.is_empty():
		return _error("already_applied")
	var rolls := Vector3i.ZERO
	if _outcome == "win":
		var checkpoint := _rng
		rolls = Vector3i(_draw(5), _draw(5), _draw(5))
		_rng = checkpoint
	var reward := _gold if _outcome == "win" and _reason != "enemy_withdrew" else 0
	var report := Settlement.apply(state, _origin, result(), _vessels, _player_ids, _enemy_ids, _prizes,
		_enemy_nation, reward, _xp, rolls)
	if not report.ok:
		return report
	_settlement = report.duplicate(true)
	if _events != null:
		for duel_event: Dictionary in _duel_events:
			_events.emit_event(Bus.DUEL_FINISHED, duel_event.duel_id, duel_event)
		_events.emit_event(Bus.BATTLE_FINISHED, _id, report)
	return report


func _draw(limit: int) -> int:
	if limit <= 0:
		return 0
	_rng = (_rng * 0x41c64e6d + 0x3039) & 0xffffffff
	return ((_rng >> 16) & 0x7fff) % limit


static func _error(code: String) -> Dictionary:
	return {"ok": false, "code": code}
