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
const MAX_DAY := World.MAX_DAYS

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

# Joao's first departure. $17D2 + 144*slot, route word $00F0 at +12,
# four untouched node indices at +16. Track only the initial offshore
# legs for scroll workload, not the combat location or the player's course.
# Slot 48 already advanced one node (route word $0371, cursor 1).
# Its approach to node 460 can coincide with slot 59 on a southward scroll.
const OFFSHORE_ORDERS := {
	48: [459, 460, 656],
	59: [459, 460, 656, 469],
	61: [721, 310, 709, 708],
	62: [644, 397, 398, 313],
	63: [161, 217, 45, 494],
	64: [498, 43, 42, 41],
	65: [106, 107, 474, 11],
	66: [474, 111, 110, 499],
	67: [561, 560, 227, 234],
	68: [340, 334, 651, 333],
	69: [650, 331, 641, 399],
}
var _pending_routes := {}
var scroll_route_count:=0
var scheduled_arrival:=false
var coast_entry:=false

var _rebuild_seed := randi()
var _navigation: World
var _dock_revenues:Array[int]=[]
var _subtick := -1.0


@warning_ignore("integer_division")
func _new_local_route(clock: int, window: Rect2i) -> int:
	var requested := 0
	for slot: int in _pending_routes.keys():
		var cursor: int = _pending_routes[slot]
		var id := "md-%02d" % slot
		var route: Array = OFFSHORE_ORDERS[slot]
		if _resolved.has(id) or _reformed.has(id):
			_pending_routes.erase(slot)
		elif window.has_point(JoaoVoyage.node_cell(int(route[cursor]))):
			# An offshore fleet entering the 72-cell window recalculates
			# a local waypoint. Subsequent local turns need a full voyage.
			_pending_routes.erase(slot)
			requested += 1
		elif posmod(clock, 48) == 1 + slot / 2:
			if cursor + 1 >= route.size():
				_pending_routes.erase(slot)
			else:
				# Offshore movement consumes the scheduled update. If the
				# new node is already local, no second expansion next tick.
				if window.has_point(JoaoVoyage.node_cell(int(route[cursor+1]))):
					scheduled_arrival=true
					_pending_routes.erase(slot)
				else:
					_pending_routes[slot] = cursor + 1
	return requested


# A fleet sitting on a local waypoint will expand its next leg before
# the first held helm input can be polled. No speculative tick or RNG.
@warning_ignore("integer_division")
func route_due_at_anchor(player:Vector2i) -> bool:
	if _joao_voyage==null:return false
	var window:=JoaoVoyage.local_window(player)
	for voyage:JoaoVoyage in [_joao_voyage,_companion_voyage]:
		var id:="md-%02d"%voyage.slot
		if voyage.in_port or _resolved.has(id) or _reformed.has(id):continue
		if voyage.needs_local_path(window):
			return true
	return false


# Initial Lisbon observation only. The opening profile has one local
# outbound fleet, a contact moored at Seville and offshore node orders.
# Stop estimating density when those initial orders expire.
@warning_ignore("integer_division")
func scroll_contacts(player:Vector2i) -> int:
	if _joao_voyage==null or _joao_voyage.slot!=5 or _pending_routes.is_empty():return -1
	var window:=JoaoVoyage.local_window(player)
	var count:=0
	for voyage:JoaoVoyage in [_joao_voyage,_companion_voyage]:
		if not voyage.in_port and window.has_point(voyage.position/JoaoVoyage.SUBCELLS):
			count+=1
	if not _resolved.has("md-10") and window.has_point(JoaoVoyage.point(FleetCatalog.HARBORS.data[1].berth)):
		count+=1
	for slot:int in OFFSHORE_ORDERS:
		if _pending_routes.has(slot) or _resolved.has("md-%02d"%slot):continue
		for node:int in OFFSHORE_ORDERS[slot]:
			if window.has_point(JoaoVoyage.node_cell(node)):
				count+=1
				break
	return count


# $17D2 + 144*n + 12 in the first departure snapshot. Two $4100
# records in one scheduled pair run the fill loop at $72D8 across a
# VBlank. Restrict this estimate to the initial, unreplaced profiles.
const OPENING_SERVICE_SLOTS:=[10,20,30,32,33,34,35,36,37,40,50]
func paired_service(clock:int)->bool:
	if _joao_voyage==null or _joao_voyage.slot!=5 or _pending_routes.is_empty():return false
	for slot in [2*(clock-1),2*(clock-1)+1]:
		var id:="md-%02d"%slot
		if not slot in OPENING_SERVICE_SLOTS or _resolved.has(id) or _reformed.has(id):return false
	return true


@warning_ignore("integer_division")
func local_entry(before:Vector2i, after:Vector2i)->bool:
	if _joao_voyage==null or before/24==after/24:return false
	var old:=JoaoVoyage.local_window(before)
	var window:=JoaoVoyage.local_window(after)
	for voyage:JoaoVoyage in [_joao_voyage,_companion_voyage]:
		var cell:=voyage.position/JoaoVoyage.SUBCELLS
		var id:="md-%02d"%voyage.slot
		if not voyage.in_port and not _resolved.has(id) and not _reformed.has(id) and not old.has_point(cell) and window.has_point(cell):
			return true
	return false


# At $7080 the pair already being processed sees the old map window.
# If its next node is lost in the swap, the old path still costs time.
@warning_ignore("integer_division")
func outgoing_route(before:Vector2i,after:Vector2i,clock:int)->bool:
	if _pending_routes.is_empty() or before/24==after/24:return false
	var old:=JoaoVoyage.local_window(before)
	var window:=JoaoVoyage.local_window(after)
	for slot:int in [2*(clock-1),2*(clock-1)+1]:
		if not _pending_routes.has(slot):continue
		var id:="md-%02d"%slot
		if _resolved.has(id) or _reformed.has(id):continue
		var index:=int(_pending_routes[slot])+1
		if index>=OFFSHORE_ORDERS[slot].size():continue
		var cell:=JoaoVoyage.node_cell(int(OFFSHORE_ORDERS[slot][index]))
		if old.has_point(cell) and not window.has_point(cell):return true
	return false


func _rebuild_roll(limit: int) -> int:
	_rebuild_seed = (_rebuild_seed * 0x41c64e6d + 0x3039) & 0xffffffff
	return ((_rebuild_seed >> 16) & 0x7fff) % limit


func first_joao_departure(seed_value: int) -> void:
	if _joao_voyage == null:
		_joao_voyage = JoaoVoyage.new(seed_value & 0xffffffff)
		# $FF1AA2 before the first half-hour. The route profile was
		# sampled *after* that movement, when y was already 361 + 10/60.
		_joao_voyage.position=Vector2i(115,360)*JoaoVoyage.SUBCELLS+Vector2i(0,40)
		_companion_voyage = JoaoVoyage.new(seed_value & 0xffffffff,6)
		for slot in OFFSHORE_ORDERS: _pending_routes[slot] = 0


func first_otto_departure(seed_value: int) -> void:
	if _joao_voyage == null:
		_joao_voyage = JoaoVoyage.new(seed_value & 0xffffffff,35)
		_companion_voyage = JoaoVoyage.new(seed_value & 0xffffffff,36)
		_local_current = int(JoaoVoyage.OttoOpening.data.initial_current)


# Return whether a local waypoint required rebuilding the nearby route grid.
func sail_ticks(first_clock: int, ticks: int, player_cell: Vector2i, wind: int) -> bool:
	scheduled_arrival=false
	coast_entry=false
	scroll_route_count=0
	if _joao_voyage == null or ticks <= 0:
		return false
	var path_requested := false
	var window := JoaoVoyage.local_window(player_cell)
	var first_id := "md-%02d" % _joao_voyage.slot
	var second_id := "md-%02d" % _companion_voyage.slot
	var sector := JoaoVoyage.Weather.sector(Vector2(player_cell))
	for i in ticks:
		var clock := first_clock + i + 1
		scheduled_arrival=false
		coast_entry=false
		scroll_route_count=_new_local_route(clock,window) if not _pending_routes.is_empty() else 0
		if scroll_route_count>0:path_requested=true
		if _local_current < 0 or (first_clock+i) % 8 == 0:
			_local_current = int(JoaoVoyage.Opening.data.current[sector])
		if not _resolved.has(first_id) and not _reformed.has(first_id):
			if _tick_voyage(_joao_voyage,clock,window,wind,player_cell,_companion_voyage.in_port): path_requested=true
		if not _resolved.has(second_id) and not _reformed.has(second_id):
			if _tick_voyage(_companion_voyage,clock,window,wind,player_cell,_joao_voyage.in_port): path_requested=true
	return path_requested


@warning_ignore("integer_division")
func _tick_voyage(voyage: JoaoVoyage, clock: int, window: Rect2i, wind: int, player_cell: Vector2i, peer_in_port: bool) -> bool:
	var day := clock / 48
	if voyage.tracking_slot >= 0:
		voyage.update_tracking(_tracking_position(voyage.tracking_slot,voyage,player_cell,day))
	var lookup := Callable()
	if voyage.in_port:
		lookup = _tracking_position.bind(voyage,player_cell,day)
	var prior_cell:=voyage.position / JoaoVoyage.SUBCELLS
	voyage.tick(clock,window,wind,_local_current,peer_in_port,lookup)
	if not voyage.in_port and not window.has_point(prior_cell) and window.has_point(voyage.position/JoaoVoyage.SUBCELLS):
		coast_entry=true
	# The path search occupies the scroll in which the ship reaches
	# the waypoint, before the first step on its next leg.
	return prior_cell!=voyage.target and voyage.needs_local_path(window)


func _tracking_position(target_slot: int, voyage: JoaoVoyage, player_cell: Vector2i, day: int) -> Vector2i:
	if target_slot == int(voyage.group.get("player",{}).get("fleet",-1)):
		return player_cell
	var position := _fleet_position("md-%02d" % target_slot,day)
	return Vector2i(position) if position.is_finite() else Vector2i(-1,-1)


static func country_revenues(economy:RefCounted) -> Array[int]:
	var values:Array[int]=[]
	var total:=0
	for nation in World.NATION_COUNT:
		var revenue:=0
		for amount in economy.regional_revenues(nation):
			revenue+=int(amount)
		values.append(revenue)
		total+=revenue
	@warning_ignore("integer_division")
	values.append(total/World.NATION_COUNT)
	return values


func _apply_revenues(only_missing:=false) -> void:
	if _navigation==null:return
	for entry:Dictionary in _navigation.ai_fleets.values():
		if only_missing and entry.has("dock_revenue"):continue
		var nation:=int(entry.nation)
		if nation>=0 and nation<_dock_revenues.size():
			entry.dock_revenue=_dock_revenues[nation]


func _init(profiles: Array = [], roster: RecruitRoster = null, economy:RefCounted=null) -> void:
	if economy!=null:_dock_revenues=country_revenues(economy)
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
		_apply_revenues()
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
	if state.flags.has("fleet_orders"):
		_navigation.flags.fleet_orders = state.flags.fleet_orders.duplicate(true)
	_navigation.ai_fleets = fleets.duplicate(true)
	_apply_revenues(true)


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
		fleet.erase("loot_item")
		fleet.erase("dock_items")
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
		player_escorts: Array = [], equipped_weapon := "", duel_attributes: Dictionary = {}, player_course:=8) -> Battle:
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
	if config.has("world_slot"):
		if _navigation!=null:
			var live:Dictionary=_navigation.ai_fleets.get(id,{})
			if live.has("dock_items"):
				config.loot_item=live.loot_item
				config.gold=FleetCatalog.victory_gold(int(live.treasury))
		var pose:=fleet_pose(id,sea_day)
		var other:Vector2=pose.position
		config.relative_cell=Vector2i(roundi(_longitude_delta(floor(other.x),floor(position.x))),floori(position.y)-floori(other.y))
		config.player_course=player_course
		config.enemy_course=8 if pose.heading==Vector2.ZERO else Battle.Weather.heading(pose.heading)
		var line: Array=[config.enemy]+config.enemy_escorts
		var hulls: Array=[]
		for vessel:Dictionary in line: hulls.append(vessel.get("hull_max",vessel.hull))
		var lead:=Battle.Form.flagship(hulls)
		if lead!=0:
			var label:String=config.enemy.name
			config.enemy.name=line[lead].name
			config.enemy=line.pop_at(lead)
			config.enemy.name=label
			config.enemy_escorts=line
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
	if settlement.get("resolution")=="enemy_escaped": result="draw"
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
## Settle port business on elapsed days, never when a menu samples the map.
## Older saves can have a lagging navigation snapshot. Catch that up without
## back-charging the saved economy or changing the saved day.
func service_offshore(game: RefCounted, cell: Vector2i, start: int, end: int) -> void:
	if _navigation == null or not has_live_clock() or _navigation.elapsed_days != game._bank_elapsed_days: return
	AI.service_offshore(_navigation, cell, start, end, game.economy._ports, game.market_rates)


func settle_days(game: RefCounted, start: int, until: int) -> void:
	if until <= start: return
	if _navigation == null or not has_live_clock():
		game.economy.settle_support(game.market_rates)
		return
	if _navigation.elapsed_days < start:
		navigation_at(start, 0, game.sailing_weather.seed)
	if _navigation.elapsed_days >= until:
		game.economy.settle_support(game.market_rates)
		return
	_subtick = 0.0
	_navigation.tick = 0
	while _navigation.elapsed_days < until:
		game.economy.settle_support(game.market_rates)
		_navigation.elapsed_days += 1
		AI.advance_day(_navigation, game.economy._ports, game.market_rates)
	_relaunch_fleets()


func plan_month(game: RefCounted, elapsed: int, revenues: Array[int]) -> void:
	if _navigation == null or _navigation.elapsed_days > elapsed:
		return
	# Settle any unobserved days under the old orders first.
	if _navigation.elapsed_days < elapsed:
		navigation_at(elapsed, 0, game.sailing_weather.seed)
	var owners := []
	for id in WorldCatalog.PORT_COUNT:
		owners.append(int(game.economy.port_state(id).owner))
	var standing := []
	for i in 7:
		standing.append(game.diplomacy.standing(i))
	AI.plan_month(_navigation, revenues, game.diplomacy._relations, standing, owners, game.fleet_flag())


func advance_month(sea_day: int, revenues: Array[int]) -> void:
	# Shore time may cross several months before the chart is first opened.
	_dock_revenues=revenues.duplicate()
	_apply_revenues()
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
		"offshore_cursors": _pending_routes.duplicate(),
		"fleet_current":_local_current}
	if not _dock_revenues.is_empty():saved.dock_revenues=_dock_revenues.duplicate()
	if has_live_clock():
		saved.navigation = {"day": _navigation.elapsed_days, "tick": _navigation.tick, "subtick": _subtick,
			"seed": _navigation.rng.ai, "fleets": _navigation.ai_fleets.duplicate(true)}
		if _navigation.flags.has("fleet_orders"):
			saved.navigation.orders = _navigation.flags.fleet_orders.duplicate(true)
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
	var restored_routes := {}
	if state.get("joao_voyage") != null:
		if not state.joao_voyage is Array or state.joao_voyage.size()!=2: return false
		for record in state.joao_voyage:
			if not record is Dictionary: return false
		var first_slot: Variant = state.get("first_fleet_slot",5)
		if not JoaoVoyage._integer(first_slot,5,35) or int(first_slot) not in [5,35]: return false
		voyage = JoaoVoyage.new(0,int(first_slot))
		companion = JoaoVoyage.new(0,int(first_slot)+1)
		if not voyage.resume(state.joao_voyage[0]) or not companion.resume(state.joao_voyage[1]): return false
	# Older saves do not replay pending rebuilds from departure.
	var cursors: Variant = state.get("offshore_cursors", {})
	if not cursors is Dictionary or cursors.size() > OFFSHORE_ORDERS.size(): return false
	for key in cursors:
		if voyage == null or voyage.slot != 5: return false
		if not (key is String or key is int) or not str(key).is_valid_int(): return false
		var slot := int(key)
		if not OFFSHORE_ORDERS.has(slot) or restored_routes.has(slot): return false
		if not JoaoVoyage._integer(cursors[key], 0, OFFSHORE_ORDERS[slot].size()-1): return false
		restored_routes[slot] = int(cursors[key])
	if not JoaoVoyage._integer(state.get("fleet_current",-1),-1,63): return false
	var rebuild_seed: Variant = state.get("rebuild_seed", _roster.population.seed)
	if not JoaoVoyage._integer(rebuild_seed, 0, 0xffffffff): return false
	var navigation: World
	var subtick := -1.0
	if state.has("navigation"):
		navigation = _restore_navigation(state.navigation, rebuilt, resolved)
		if navigation == null:
			return false
		subtick = float(state.navigation.get("subtick", -1.0))
	if state.has("dock_revenues"):
		var values:Variant=state.dock_revenues
		if not values is Array or values.size() not in [World.NATION_COUNT,World.NATION_COUNT+1]:return false
		var restored:Array[int]=[]
		for amount:Variant in values:
			if not JoaoVoyage._integer(amount,0,800000):return false
			restored.append(int(amount))
		_dock_revenues=restored
	_navigation = navigation
	_apply_revenues(not state.has("dock_revenues"))
	_subtick = subtick
	_rebuild_seed = int(rebuild_seed)
	_local_current = int(state.get("fleet_current",-1))
	_joao_voyage = voyage
	_companion_voyage = companion
	_pending_routes = restored_routes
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


static func _restore_navigation(saved: Variant, rebuilt: Dictionary, resolved: Dictionary) -> World:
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
		# A defeated fleet keeps its history after releasing its commander.
		# Only current appointments may claim a commander on load.
		if not resolved.has(id) and rebuilt[id].has("commander"):
			commanders[rebuilt[id].commander] = {"role": "ai_commander", "ai_fleet_id": id}
	var fleets: Variant = WorldCatalog.plain(saved.get("fleets"))
	# This is a deep copy. Only move a docked fleet at the pre-correction
	# berth of its own port. All normal validation still applies below.
	if fleets is Dictionary:
		for entry: Variant in fleets.values():
			if not entry is Dictionary or entry.get("mode") != "docked":
				continue
			var port: Variant = entry.get("port_id")
			if not port is int or not WorldCatalog.ExpandedHarbors.PREVIOUS_BERTHS.has(port):
				continue
			if entry.get("position") is Array and entry.position == WorldCatalog.ExpandedHarbors.PREVIOUS_BERTHS[port]:
				entry.position = WorldCatalog.plain(WorldCatalog.HARBORS.data[port].berth)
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
	if saved.has("orders"):
		var orders: Variant = WorldCatalog.plain(saved.orders)
		if not AI.Strategy.valid(orders):
			return null
		navigation.flags.fleet_orders = orders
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
