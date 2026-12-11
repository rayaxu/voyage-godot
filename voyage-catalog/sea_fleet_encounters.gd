extends RefCounted

const Battle = preload("res://naval_battle.gd")
const FleetCatalog = preload("res://fleet_contacts_catalog.gd")
const RecruitRoster = preload("res://recruit_roster.gd")
const JoaoVoyage = preload("res://joao_fleet_voyage.gd")
const AI := preload("res://uw2_core/fleet_ai.gd")
const World := preload("res://uw2_core/world_state.gd")
const WorldCatalog := preload("res://uw2_core/catalog.gd")
const WORLD_WIDTH := 2160.0
const WORLD_HEIGHT := 1080.0
const CONTACT_RANGE := 2.5
const MAX_DAY := 1000000

var _fleets: Dictionary = {}
var _resolved: Dictionary = {}
var _available_day: Dictionary = {}
var _reformed: Dictionary = {}
var _unassigned_ships: Dictionary = {}
var _sunk: Dictionary = {}
var _enemy_hulls: Dictionary = {}
var _enemy_crews: Dictionary = {}
var _replacement_flagships: Dictionary = {}
var _active_id := ""
var _roster: RecruitRoster
var _joao_voyage: JoaoVoyage
var _companion_voyage: JoaoVoyage
var _local_current := -1
var _rebuild_seed := randi()
var _navigation: World
var _subtick := -1.0


func _rebuild_roll(limit: int) -> int:
	_rebuild_seed = (_rebuild_seed * 0x41c64e6d + 0x3039) & 0xffffffff
	return ((_rebuild_seed >> 16) & 0x7fff) % limit


func first_joao_departure(seed_value: int) -> void:
	if _joao_voyage == null:
		_joao_voyage = JoaoVoyage.new(seed_value & 0xffffffff)
		_companion_voyage = JoaoVoyage.new(seed_value & 0xffffffff,6)


func first_otto_departure(seed_value: int) -> void:
	if _joao_voyage == null:
		_joao_voyage = JoaoVoyage.new(seed_value & 0xffffffff,35)
		_companion_voyage = JoaoVoyage.new(seed_value & 0xffffffff,36)
		_local_current = int(JoaoVoyage.OttoOpening.data.initial_current)


func sail_ticks(first_clock: int, ticks: int, player_cell: Vector2i, wind: int) -> void:
	if _joao_voyage == null or ticks <= 0:
		return
	var window := JoaoVoyage.local_window(player_cell)
	var first_id := "md-%02d" % _joao_voyage.slot
	var second_id := "md-%02d" % _companion_voyage.slot
	var sector := JoaoVoyage.Weather.sector(Vector2(player_cell))
	for i in ticks:
		var clock := first_clock + i + 1
		if _local_current < 0 or (first_clock+i) % 8 == 0:
			_local_current = int(JoaoVoyage.Opening.data.current[sector])
		if not _resolved.has(first_id) and not _reformed.has(first_id):
			_tick_voyage(_joao_voyage,clock,window,wind,player_cell,_companion_voyage.in_port)
		if not _resolved.has(second_id) and not _reformed.has(second_id):
			_tick_voyage(_companion_voyage,clock,window,wind,player_cell,_joao_voyage.in_port)


@warning_ignore("integer_division")
func _tick_voyage(voyage: JoaoVoyage, clock: int, window: Rect2i, wind: int, player_cell: Vector2i, peer_in_port: bool) -> void:
	var day := clock / 48
	if voyage.tracking_slot >= 0:
		voyage.update_tracking(_tracking_position(voyage.tracking_slot,voyage,player_cell,day))
	var lookup := Callable()
	if voyage.in_port:
		lookup = _tracking_position.bind(voyage,player_cell,day)
	voyage.tick(clock,window,wind,_local_current,peer_in_port,lookup)


func _tracking_position(target_slot: int, voyage: JoaoVoyage, player_cell: Vector2i, day: int) -> Vector2i:
	if target_slot == int(voyage.group.get("player",{}).get("fleet",-1)):
		return player_cell
	var position := _fleet_position("md-%02d" % target_slot,day)
	return Vector2i(position) if position.is_finite() else Vector2i(-1,-1)


func _init(profiles: Array = [], roster: RecruitRoster = null) -> void:
	_roster = roster if roster != null else RecruitRoster.new()
	for profile: Dictionary in profiles:
		add_fleet(profile)


## The chart and bridge advance the same orders, using the calendar even when
## the player spends time ashore. The clock fraction only samples those orders.
func navigation_at(day: int, tick: int, seed_value: int) -> World:
	if _navigation == null or day < _navigation.elapsed_days:
		_navigation = World.new()
		_navigation.elapsed_days = day
		_navigation.seed_streams(seed_value)
		AI.initialize(_navigation)
		for id: String in _resolved:
			if _navigation.ai_fleets.has(id):
				AI.deactivate(_navigation.ai_fleets[id])
	if day != _navigation.elapsed_days or tick != _navigation.tick:
		if _subtick >= 0.0:
			_subtick = 0.0
	while _navigation.elapsed_days < day:
		_navigation.elapsed_days += 1
		AI.advance_day(_navigation)
	_navigation.tick = tick
	_relaunch_fleets()
	return _navigation


func set_live_clock(day: int, tick: int, seed_value: int, subtick: float) -> void:
	navigation_at(day, tick, seed_value)
	_subtick = clampf(subtick, 0.0, 1.0)


func has_live_clock() -> bool:
	return _subtick >= 0.0


func commit_navigation(state: World, fleets: Dictionary) -> void:
	if state.elapsed_days != _navigation.elapsed_days or state.tick != _navigation.tick:
		if has_live_clock():
			_subtick = 0.0
	_navigation.elapsed_days = state.elapsed_days
	_navigation.tick = state.tick
	_navigation.rng.ai = state.rng.ai
	_navigation.ai_fleets = fleets.duplicate(true)


func _relaunch_fleets() -> void:
	for id: String in _reformed:
		var renewal: Dictionary = _reformed[id]
		var fleet: Dictionary = _navigation.ai_fleets.get(id, {})
		if fleet.is_empty() or _resolved.has(id) or fleet.get("generation", 0) >= renewal.generation:
			continue
		var original: Dictionary = _fleets[id]
		var ships: Array = [original.enemy] + original.get("enemy_escorts", [])
		var models: Array = renewal.get("models", [])
		fleet.ships = []
		for index in int(renewal.ships):
			var model: String = models[index] if not models.is_empty() else ships[index % ships.size()].type
			var ship := FleetCatalog.encounter_specs(model).duplicate(true)
			ship.merge({"id": "%s-r%d-%d" % [id, renewal.generation, index], "model_id": model, "ammo": ship.guns})
			fleet.ships.append(ship)
		fleet.generation = renewal.generation
		fleet.commander_id = renewal.get("commander", fleet.commander_id)
		fleet.treasury = renewal.get("treasury", fleet.treasury)
		fleet.cooldown_until = 0
		for field in ["sea_supplies", "tribute_day", "withdraw_tick", "treasury_coins"]:
			fleet.erase(field)
		AI.relaunch(_navigation, fleet)


func reformed_commander(id: String) -> Dictionary:
	var commander: String = _reformed.get(id, {}).get("commander", "")
	return _roster._details(commander) if _roster._catalog.has(commander) and not _resolved.has(id) else {}


func add_fleet(profile: Dictionary) -> bool:
	var id := str(profile.get("id", ""))
	if id.is_empty() or _fleets.has(id) or not profile.get("enemy") is Dictionary:
		return false
	var route_cells: Variant = profile.get("route", [profile.get("position")])
	if not route_cells is Array or route_cells.is_empty():
		return false
	var route: Array[Vector2] = []
	for cell: Variant in route_cells:
		var point := _coordinate(cell)
		if not point.is_finite():
			return false
		route.append(point)
	var start: Variant = profile.get("start_day", 0)
	var end: Variant = profile.get("end_day", MAX_DAY)
	var days_per_stop: Variant = profile.get("days_per_stop", 1)
	if not _valid_day(start, 0) or not _valid_day(end, int(start)) or not _valid_day(days_per_stop, 1):
		return false
	var stored := profile.duplicate(true)
	stored.id = id
	stored.route = route
	stored.start_day = int(start)
	stored.end_day = int(end)
	stored.days_per_stop = int(days_per_stop)
	_fleets[id] = stored
	return true


func nearest(position: Vector2, sea_day: int, radius := CONTACT_RANGE) -> Dictionary:
	if not position.is_finite() or radius < 0 or not _active_id.is_empty():
		return {}
	var nearest_fleet := {}
	var nearest_distance := radius
	for id: String in _fleets:
		var fleet := _contact(id, position, sea_day, nearest_distance)
		if not fleet.is_empty():
			nearest_fleet = fleet
			nearest_distance = fleet.distance
	return nearest_fleet


func nearby(position: Vector2, sea_day: int, radius: float, include_unavailable := false) -> Array[Dictionary]:
	var fleets: Array[Dictionary] = []
	if radius < 0 or not _active_id.is_empty():
		return fleets
	for id: String in _fleets:
		var fleet := _contact(id, position, sea_day, radius, include_unavailable)
		if not fleet.is_empty():
			fleets.append(fleet)
	return fleets


func begin(id: String, position: Vector2, sea_day: int, player: Dictionary,
		player_escorts: Array = [], equipped_weapon := "", duel_attributes: Dictionary = {}) -> Battle:
	if not _active_id.is_empty() or _contact(id, position, sea_day, CONTACT_RANGE).is_empty():
		return null
	if int(player.get("hull", 0)) <= 0 or int(player.get("crew", 0)) <= 0:
		return null
	var config: Dictionary = _fleets[id].duplicate(true)
	if _reformed.has(id):
		var renewal: Dictionary = _reformed[id]
		config.duel_combat_level=renewal.level
		if renewal.has("treasury"):
			config.gold = FleetCatalog.victory_gold(renewal.treasury)
		if config.has("duel_enemy"):
			config.duel_enemy.fencing = renewal.level
			if renewal.has("strength"): config.duel_enemy.strength = renewal.strength
			if config.has("navigation_level"):
				config.duel_enemy.merge(FleetCatalog.duel_equipment(renewal.level, int(renewal.get("navigation", config.navigation_level))), true)
		config.piracy_fame=FleetCatalog.piracy_fame_for_level(renewal.level)
		config.enemy.id+="-r%d"%renewal.generation
		var hulls: Array = config.enemy_escorts
		if hulls.is_empty(): hulls=[config.enemy]
		config.enemy_escorts=[]
		for index in int(renewal.ships)-1:
			var hull: Dictionary = hulls[index%hulls.size()].duplicate(true)
			hull.id="%s-r%d-%d"%[id,renewal.generation,index+1]
			config.enemy_escorts.append(hull)
		if renewal.has("models"):
			var ships: Array = [config.enemy] + config.enemy_escorts
			for index in ships.size():
				var ship: Dictionary = ships[index]
				ship.type = renewal.models[index]
				ship.merge(FleetCatalog.encounter_specs(ship.type), true)
				ship.ammo = ship.guns
				if index > 0: ship.name = "%d号舰" % (index + 1)
	if _replacement_flagships.has(id):
		config.enemy.type = _replacement_flagships[id]
		config.enemy.merge(FleetCatalog.encounter_specs(config.enemy.type), true)
		config.enemy.ammo = config.enemy.guns
	config.mode = "fleet"
	# Re-entering a contact from the same sea save must replay the battle's draws.
	config.duel_seed = ("%d/%d/%s" % [_rebuild_seed, sea_day, id]).hash()
	config.player = player
	config.player_escorts = player_escorts
	config.equipped_weapon = equipped_weapon
	if not duel_attributes.is_empty():
		config.duel_attributes = duel_attributes
	var battle := Battle.new(config)
	if _enemy_hulls.has(id):
		battle.resume_enemy_ships(_enemy_hulls[id], _enemy_crews.get(id, []))
	_active_id = id
	return battle


func finish(id: String, settlement: Dictionary, sea_day: int) -> bool:
	if id.is_empty() or id != _active_id or not _valid_day(sea_day, 0):
		return false
	var result: Variant = settlement.get("result")
	match result:
		"win":
			_replacement_flagships.erase(id)
			_enemy_hulls.erase(id)
			_enemy_crews.erase(id)
			_roster.release_appointed_commander(_reformed.get(id, {}).get("commander", ""))
			_resolved[id] = true
			if _navigation != null and _navigation.ai_fleets.has(id):
				AI.deactivate(_navigation.ai_fleets[id])
			_available_day.erase(id)
			var defeated: Array = settlement.get("defeated_fleet",[])
			if not defeated.is_empty() and int(defeated[0].hull)==0:
				_sunk[id]=true
		"loss", "retreat", "draw":
			if settlement.has("enemy_hulls") or settlement.has("enemy_crews"):
				var count := _ship_count(id, _reformed)
				if not _valid_ship_values(settlement.get("enemy_hulls"), count):
					return false
				if settlement.has("enemy_crews"):
					if not _valid_ship_values(settlement.enemy_crews, count):
						return false
					_enemy_crews[id] = settlement.enemy_crews.duplicate()
				_enemy_hulls[id] = settlement.enemy_hulls.duplicate()
			_available_day[id] = mini(sea_day + 1, MAX_DAY)
		_:
			return false
	_active_id = ""
	return true


func active_id() -> String:
	return _active_id


func is_reformed(id: String) -> bool:
	return _reformed.has(id)


@warning_ignore("integer_division")
func advance_month(sea_day: int, revenues: Array[int]) -> void:
	var budgets: Dictionary = {}
	for nation in revenues.size():
		# All three Japanese construction loops retain the country-zero revenue pointer.
		budgets[Vector2i(nation, 0)] = revenues[0] / 75 + 5
		budgets[Vector2i(nation, 2)] = revenues[0] / 50 + 5
	# The native monthly scan visits fleet slots in order ($2FDA4).
	# Production profiles are registered in that order, independently of when defeated.
	for id: String in _fleets:
		var fleet: Dictionary = _fleets[id]
		if not fleet.has("rebuild_home"): continue
		var pool := Vector2i(fleet.rebuild_nation,fleet.rebuild_group)
		if pool.x >= revenues.size(): continue
		# Slots ending in 7..9 fill all ten positions per vacant fleet ($2F8FC).
		var remaining: int = 10 if pool.y == 1 else budgets.get(pool, 0)
		if not _resolved.has(id):
			# An active fleet's construction loop visits only the flagship position.
			if id != _active_id and remaining > 0 and _enemy_hulls.has(id) and _enemy_hulls[id][0] == 0:
				var model: String = FleetCatalog.rebuild_models(pool.x, pool.y, revenues[0], 1, _rebuild_roll)[0]
				var specs := FleetCatalog.encounter_specs(model)
				_replacement_flagships[id] = model
				_enemy_hulls[id][0] = specs.hull
				if _enemy_crews.has(id):
					_enemy_crews[id][0] = specs.crew
				if pool.y != 1:
					budgets[pool] = remaining - 1
			continue
		var models: Array = _unassigned_ships.get(id, [])
		var produced := mini(10 - models.size(), remaining)
		if produced > 0:
			models.append_array(FleetCatalog.rebuild_models(pool.x, pool.y, revenues[0], produced, _rebuild_roll))
			_unassigned_ships[id] = models
			if pool.y != 1:
				budgets[pool] = remaining - produced
		if models.is_empty(): continue
		var officer := _roster.appoint_commander(int(fleet.rebuild_nation))
		if officer.is_empty(): continue
		_sunk.erase(id)
		var generation: int = _reformed.get(id,{}).get("generation",0)+1
		_reformed[id]=officer.merged({"day":sea_day,"generation":generation,"ships":models.size(),"models":models})
		_unassigned_ships.erase(id)
		# The MD rebuild routine at $2FB90 assigns funds using the owner's revenue.
		_reformed[id].treasury = revenues[pool.x] / 10 + 1 + _rebuild_roll(3)
		_resolved.erase(id)


func save_state() -> Dictionary:
	var saved := {"active_id": _active_id, "rebuild_seed": _rebuild_seed, "resolved": _resolved.keys(), "available_day": _available_day.duplicate(),
		"reformed":_reformed.duplicate(true),"sunk":_sunk.keys(), "enemy_hulls": _enemy_hulls.duplicate(true),
		"enemy_crews": _enemy_crews.duplicate(true), "unassigned_ships": _unassigned_ships.duplicate(true),
		"replacement_flagships": _replacement_flagships.duplicate(),
		"joao_voyage": [_joao_voyage.snapshot(),_companion_voyage.snapshot()] if _joao_voyage != null else null,
		"first_fleet_slot":_joao_voyage.slot if _joao_voyage != null else 5,
		"fleet_current":_local_current}
	if has_live_clock():
		saved.navigation = {"day": _navigation.elapsed_days, "tick": _navigation.tick, "subtick": _subtick,
			"seed": _navigation.rng.ai, "fleets": _navigation.ai_fleets.duplicate(true)}
	return saved


func restore_state(state: Dictionary) -> bool:
	var active: Variant = state.get("active_id", "")
	var done: Variant = state.get("resolved", [])
	var available: Variant = state.get("available_day", {})
	var reformed: Variant = state.get("reformed",{})
	var sunk: Variant = state.get("sunk",[])
	if not active is String or (not active.is_empty() and not _fleets.has(active)) or not done is Array or not available is Dictionary:
		return false
	if not reformed is Dictionary or not sunk is Array:
		return false
	var resolved := {}
	var resumed := {}
	for id: Variant in done:
		if not id is String or not _fleets.has(id) or id == active or resolved.has(id):
			return false
		resolved[id] = true
	for id: Variant in available:
		if not id is String or not _fleets.has(id) or resolved.has(id) or not _valid_day(available[id], 0):
			return false
		resumed[id] = int(available[id])
	var rebuilt: Dictionary = {}
	var appointed := {}
	for id in reformed:
		var renewal: Variant = reformed[id]
		if not _fleets.has(id) or not _fleets[id].has("rebuild_home") or not renewal is Dictionary:
			return false
		if not _valid_day(renewal.get("day"),0) or not _valid_day(renewal.get("generation"),1) or not _valid_day(renewal.get("level"),0) or renewal.level>100 or not _valid_day(renewal.get("ships",6),1) or int(renewal.get("ships",6))>10:
			return false
		rebuilt[id]={"day":int(renewal.day),"generation":int(renewal.generation),"level":int(renewal.level),"ships":int(renewal.get("ships",6))}
		if renewal.has("treasury"):
			if not _valid_day(renewal.treasury, 0) or renewal.treasury > 65535:
				return false
			rebuilt[id].treasury = int(renewal.treasury)
		if renewal.has("models"):
			if not renewal.models is Array or renewal.models.size() != rebuilt[id].ships: return false
			for model: Variant in renewal.models:
				if not model is String or FleetCatalog.encounter_specs(model).is_empty(): return false
			rebuilt[id].models = renewal.models.duplicate()
		if renewal.has("commander"):
			var person: Variant = renewal.commander
			if not person is String or person.is_empty(): return false
			if not _roster._catalog.has(person) and not (resolved.has(id) and _roster.population.vacancies.has(person)): return false
			if not _valid_day(renewal.get("navigation"),0) or renewal.navigation>100 or not _valid_day(renewal.get("strength"),0) or renewal.strength>100: return false
			if not resolved.has(id):
				if appointed.has(person) or _roster.is_hired(person): return false
				appointed[person]=true
			rebuilt[id].merge({"commander":person,"navigation":int(renewal.navigation),"strength":int(renewal.strength)})
	var broken: Dictionary = {}
	var pending: Variant = state.get("unassigned_ships", {})
	if not pending is Dictionary: return false
	for id in pending:
		if not resolved.has(id) or not _fleets[id].has("rebuild_home"): return false
		if not pending[id] is Array or pending[id].is_empty() or pending[id].size() > 10: return false
		for model: Variant in pending[id]:
			if not model is String or FleetCatalog.encounter_specs(model).is_empty(): return false
	var hulls: Variant = state.get("enemy_hulls", {})
	var crews: Variant = state.get("enemy_crews", {})
	if not hulls is Dictionary or not crews is Dictionary:
		return false
	for id in hulls:
		if not resumed.has(id) or not _valid_ship_values(hulls[id], _ship_count(id, rebuilt)):
			return false
	for id in crews:
		if not hulls.has(id) or not _valid_ship_values(crews[id], hulls[id].size()):
			return false
	var replacements: Variant = state.get("replacement_flagships", {})
	if not replacements is Dictionary: return false
	for id in replacements:
		if not hulls.has(id) or not _fleets[id].has("rebuild_home"): return false
		if not replacements[id] is String or FleetCatalog.encounter_specs(replacements[id]).is_empty(): return false
	for id in sunk:
		if not resolved.has(id) or broken.has(id): return false
		broken[id]=true
	var voyage: JoaoVoyage
	var companion: JoaoVoyage
	if state.get("joao_voyage") != null:
		if not state.joao_voyage is Array or state.joao_voyage.size()!=2: return false
		for record in state.joao_voyage:
			if not record is Dictionary: return false
		var first_slot: Variant = state.get("first_fleet_slot",5)
		if not JoaoVoyage._integer(first_slot,5,35) or int(first_slot) not in [5,35]: return false
		voyage = JoaoVoyage.new(0,int(first_slot))
		companion = JoaoVoyage.new(0,int(first_slot)+1)
		if not voyage.resume(state.joao_voyage[0]) or not companion.resume(state.joao_voyage[1]): return false
	if not JoaoVoyage._integer(state.get("fleet_current",-1),-1,63): return false
	var rebuild_seed: Variant = state.get("rebuild_seed", _roster.population.seed)
	if not JoaoVoyage._integer(rebuild_seed, 0, 0xffffffff): return false
	var navigation: World
	var subtick := -1.0
	if state.has("navigation"):
		navigation = _restore_navigation(state.navigation, rebuilt)
		if navigation == null:
			return false
		subtick = float(state.navigation.get("subtick", -1.0))
	_navigation = navigation
	_subtick = subtick
	_rebuild_seed = int(rebuild_seed)
	_local_current = int(state.get("fleet_current",-1))
	_joao_voyage = voyage
	_companion_voyage = companion
	_active_id = active
	_resolved = resolved
	_available_day = resumed
	_reformed = rebuilt
	_unassigned_ships = pending.duplicate(true)
	_sunk = broken
	_enemy_hulls = hulls.duplicate(true)
	_enemy_crews = crews.duplicate(true)
	_replacement_flagships = replacements.duplicate()
	_roster.commanding = appointed
	return true


static func _restore_navigation(saved: Variant, rebuilt: Dictionary) -> World:
	if not saved is Dictionary or not WorldCatalog.integer(saved.get("day"), 0, World.MAX_DAYS) \
			or not WorldCatalog.integer(saved.get("tick"), 0, World.TICKS_PER_DAY - 1) \
			or not WorldCatalog.integer(saved.get("seed"), 0, 0xffffffff):
		return null
	var subtick: Variant = saved.get("subtick", -1.0)
	if not (subtick is float or subtick is int) or not is_finite(subtick) \
			or (subtick != -1.0 and (subtick < 0.0 or subtick > 1.0)):
		return null
	var commanders := {}
	for row: Dictionary in WorldCatalog.COMMANDERS.data:
		commanders["md_crew_%03d" % int(row.record)] = {"role": "ai_commander", "ai_fleet_id": "md-%02d" % int(row.fleet)}
	for id: String in rebuilt:
		if rebuilt[id].has("commander"):
			commanders[rebuilt[id].commander] = {"role": "ai_commander", "ai_fleet_id": id}
	var fleets: Variant = WorldCatalog.plain(saved.get("fleets"))
	if not World._valid_ai({"ai_fleets": fleets, "officers": commanders, "elapsed_days": saved.day, "pending_encounter": {}}):
		return null
	for fleet: Dictionary in fleets.values():
		if not WorldCatalog.integer(fleet.get("nation"), 0, World.NEUTRAL) or not fleet.get("name") is String \
				or not WorldCatalog.integer(fleet.get("treasury"), 0, World.CASH_CAP):
			return null
	var navigation := World.new()
	navigation.elapsed_days = int(saved.day)
	navigation.tick = int(saved.tick)
	navigation.rng.ai = int(saved.seed)
	navigation.ai_fleets = fleets
	return navigation


func _ship_count(id: String, rebuilt: Dictionary) -> int:
	return rebuilt[id].ships if rebuilt.has(id) else 1 + _fleets[id].get("enemy_escorts", []).size()


func _valid_ship_values(values: Variant, expected: int) -> bool:
	if not values is Array or values.size() != expected or expected < 1 or expected > Battle.FLEET_LIMIT:
		return false
	for value: Variant in values:
		if not _valid_day(value, 0) or value > Battle.MAX_TRACKED:
			return false
	return true


func _fleet_position(id: String, sea_day: int) -> Vector2:
	return fleet_pose(id, sea_day).get("position", Vector2.INF)


func fleet_pose(id: String, sea_day: int) -> Dictionary:
	if not _fleets.has(id) or _resolved.has(id):
		return {}
	var fleet: Dictionary = _fleets[id]
	if sea_day < fleet.start_day or sea_day > fleet.end_day:
		return {}
	if _reformed.has(id) and sea_day < int(_reformed[id].day):
		return {}
	var available := sea_day >= int(_available_day.get(id, 0))
	if has_live_clock() and fleet.has("world_slot"):
		var order: Dictionary = _navigation.ai_fleets[id]
		if order.mode != "at_sea" or _roster.is_hired(order.commander_id):
			return {}
		var fraction := (_navigation.tick + _subtick) / World.TICKS_PER_DAY
		return AI.sailing_pose(order, fraction).merged({"encounterable": available and order.encounterable})
	@warning_ignore("integer_division")
	var route_step := (sea_day - int(fleet.start_day)) / int(fleet.days_per_stop)
	var position: Vector2 = fleet.route[route_step % fleet.route.size()]
	var target: Vector2 = fleet.route[(route_step + 1) % fleet.route.size()]
	if _reformed.has(id):
		position=_coordinate(fleet.rebuild_home)
		target = position
	elif _joao_voyage != null and id in ["md-%02d" % _joao_voyage.slot,"md-%02d" % _companion_voyage.slot]:
		var voyage := _joao_voyage if id == "md-%02d" % _joao_voyage.slot else _companion_voyage
		if voyage.in_port:
			return {}
		position = Vector2(voyage.position / JoaoVoyage.SUBCELLS)
		target = Vector2(voyage.target)
	var heading := Vector2(_longitude_delta(position.x, target.x), target.y - position.y).normalized()
	return {"position": position, "heading": heading, "encounterable": available}


func _contact(id: String, player_position: Vector2, sea_day: int, radius: float, include_unavailable := false) -> Dictionary:
	if not player_position.is_finite():
		return {}
	var pose := fleet_pose(id, sea_day)
	if pose.is_empty() or (not include_unavailable and not pose.encounterable):
		return {}
	var position: Vector2 = pose.position
	var fleet: Dictionary = _fleets[id]
	var distance := Vector2(_longitude_delta(player_position.x, position.x), position.y - player_position.y).length()
	if distance > radius:
		return {}
	return pose.merged({"id": id, "name": str(fleet.get("name", id)), "distance": distance,
		"affiliation": str(fleet.get("affiliation", ""))})


func _coordinate(cell: Variant) -> Vector2:
	if cell is Array and cell.size() == 2 and (cell[0] is float or cell[0] is int) and (cell[1] is float or cell[1] is int):
		cell = Vector2(cell[0], cell[1])
	if cell is Vector2i:
		cell = Vector2(cell)
	if not cell is Vector2 or not cell.is_finite() or cell.x < 0 or cell.x >= WORLD_WIDTH or cell.y < 0 or cell.y >= WORLD_HEIGHT:
		return Vector2(INF, INF)
	return cell


func _longitude_delta(from: float, to: float) -> float:
	return fposmod(to - from + WORLD_WIDTH * 0.5, WORLD_WIDTH) - WORLD_WIDTH * 0.5


func _valid_day(value: Variant, minimum: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floor(value) and value >= minimum and value <= MAX_DAY
