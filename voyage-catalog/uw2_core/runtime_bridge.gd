class_name UW2RuntimeBridge
extends RefCounted

const World := preload("res://uw2_core/world_state.gd")
const NewGame := preload("res://uw2_core/new_game.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Clock := preload("res://uw2_core/world_clock.gd")
const Economy := preload("res://uw2_core/economy_service.gd")
const Fleet := preload("res://uw2_core/fleet_service.gd")
const AI := preload("res://uw2_core/fleet_ai.gd")
const Market := preload("res://uw2_core/facilities/market_session.gd")
const Tavern := preload("res://uw2_core/facilities/tavern_session.gd")
const Voyage := preload("res://uw2_core/sea/sea_voyage.gd")
const Commands := preload("res://uw2_core/sea/sea_commands.gd")
const Negotiation := preload("res://uw2_core/sea/fleet_negotiation.gd")
const HexBattle := preload("res://uw2_core/combat/hex_battle_engine.gd")
const Opening := preload("res://joao_opening.gd")
const SeaMap := preload("res://lisbon_sea.gd")
const Ledger := preload("res://adventure_fame.gd")

const SESSION_META := &"_uw2_bridge_session"
const SOURCE_META := &"_uw2_bridge_source"
const DeckDuties := preload("res://deck_duties.gd")
const POSTS := {"sailmaster":"sailmaster", "helmsman":"helmsman", "watchman":"watchman", "cook":"cook", "carpenter":"carpenter", "artillerist":"artillerist", "assault":"assault", "doctor":"doctor", "vice": "vice", "navigator": "surveyor", "accountant": "accountant", "captain": "captain"}
const WARNINGS := {"warning": "storm", "calm_warning": "calm", "fog_warning": "fog"}
const COMMAND_ALIASES := {"transfer_between_ships": "transfer", "jettison_cargo": "jettison",
	"greet": "negotiate_greet", "trade_supply": "negotiate_supply", "demand_tribute": "negotiate_tribute",
	"engage_battle": "negotiate_battle", "withdraw": "negotiate_withdraw"}
const SEA_MESSAGES := {
	"at_sea_required": "请在海上使用这项指令。", "sea_busy": "请先结束当前的海上事件。",
	"voyage_lost": "船队已经无法继续航行。", "encounter_active": "请先结束当前的接战。",
	"invalid_ration": "粮食和淡水的配给须在 10% 到 100% 之间。",
	"invalid_ship": "请选择有效的船只。", "invalid_payload": "请检查调配项目和数量。",
	"invalid_cargo": "请检查货品和数量。", "insufficient_cargo": "调出船的货物不足。",
	"invalid_supply": "请选择有效的补给和数量。", "insufficient_supply": "调出船的补给不足。",
	"empty_transfer": "请填写要调配的货物、补给或水手。", "crew_capacity": "调出船水手不足或调入船舱位不足。",
	"hold_capacity": "目的船的货舱空间或货品栏不足。", "transferred": "已完成舰队调配。",
	"unknown_item": "没有找到这件海上道具。", "item_not_held": "随身物品中没有这件道具。",
	"item_unusable_at_sea": "这件道具不能在海上使用。", "no_effect": "道具已使用，当前状况无需处理。",
	"storm_calmed": "暴风雨平息了。", "storm_protected": "船队暂时获得了防风暴保护。",
	"rats_cleared": "船上的老鼠消失了。", "rat_immunity": "猫正在船上捕鼠。", "scurvy_cured": "船员的坏血病痊愈了。",
	"no_ship_doctor": "船上没有在任的船医。", "plague_treated": "船医已控制疫病。",
	"clock_blocked": "当前无法推进航海时钟。", "out_of_range": "这支舰队已不在可接触范围内。",
	"return_from_shore": "请先回到船上再与舰队交涉。", "fleet_unwilling": "对方舰队不愿和平交涉。",
	"invalid_request": "请填写有效的补给采购数量和接收船只。", "fleet_supply_limit": "对方舰队没有这么多补给。",
	"funds": "现款不足。", "tribute_already_demanded": "今天已向这支舰队索贡。", "tribute_refused": "对方拒绝进贡，双方关系恶化。",
	"flagship_uncrewed": "旗舰没有水手，无法接战。", "opponent_unseaworthy": "对方旗舰已失去战斗能力。",
	"flagship_watch_required": "请至少留一名水手在旗舰上。", "battle_unavailable": "当前无法布置双方战舰。",
	"battle_ready": "已进入接战，请选择战斗指令。", "withdrew": "已与对方舰队脱离接触。",
	"withdrawal_blocked": "对方舰队阻拦撤离。", "withdraw_already_attempted": "本刻已经尝试过撤离。",
	"surveyed": "已完成星盘测量。", "no_instrument": "没有测量仪器，已记下风向和预报。",
	"lookout": "已完成海上瞭望。", "inspected": "已查明对方舰队的编制和去向。",
	"chart_read": "已展开藏宝地图。", "time_read": "已查看船上时钟。",
	"watch_set": "已调整船员分工。", "invalid_watch": "请选择有效船只，三项分工须合计 100%。",
	"officer_assigned": "已更新航海士任命。", "invalid_post": "这名航海士无法担任所选船只的职务。",
	"invalid_command": "请选择有效的海上指令。", "whole_barrels": "资材和炮弹须按整桶调配，每桶 10 份。",
	"sync_failed": "航海状态已改变，或结果超出了当前存档能表示的范围，请重新操作。",
}


class LiveSession extends RefCounted:
	var weather_model: WeakRef
	var captain_id: String
	var sea_node: WeakRef
	var world: World
	var revision := 0
	var position := Vector2.INF
	var visit_key: Array = []
	var visit_context: Dictionary = {}
	var table: World


## Keep the chart positions available to bridge callers and serialize the
## integer anchors used by the world clock and tactical battle snapshots.
class LiveWorld extends World:
	var fleet_cells: Dictionary = {}
	var sampled_day := -1

	func to_dict() -> Dictionary:
		var saved := super.to_dict()
		_restore_cells(saved.ai_fleets)
		return saved

	func clear_fleet_poses() -> void:
		_restore_cells(ai_fleets)
		fleet_cells.clear()
		if has_meta(AI.CONTACT_ORIGIN):
			remove_meta(AI.CONTACT_ORIGIN)

	func _restore_cells(fleets: Dictionary) -> void:
		if elapsed_days != sampled_day:
			return
		for id: String in fleet_cells:
			var fleet: Dictionary = fleets.get(id, {})
			if fleet.is_empty():
				continue
			var sample: Dictionary = fleet_cells[id]
			if ai_fleets[id].position == sample.projected:
				fleet.position = sample.cell.duplicate()
			if sample.hidden and fleet.mode == "inactive":
				fleet.mode = "at_sea"
			fleet.encounterable = fleet.mode == "at_sea" and fleet.cooldown_until <= elapsed_days


var _market_game: WeakRef


## The sea scene owns position in the legacy save. Supplying it also binds it for later reads.
func sync_from_legacy(game: Opening, sea_node: SeaMap = null) -> LiveWorld:
	var live := _session(game)
	if sea_node != null:
		live.sea_node = weakref(sea_node)
	var navigation := _fleet_navigation(game, live)
	var saved := game.to_save().duplicate(true)
	var state := LiveWorld.new()
	state.captain_id = game.captain_id
	state.nation_id = game.country_id
	state.port_id = -1 if game.is_at_sea() else game.current_port_id()
	state.elapsed_days = game._bank_elapsed_days
	state.tick = game.seville_tick
	var date := Clock.calendar_date(state)
	state.last_closed_month = date.x * 12 + date.y - 2
	state.cash = game.balance
	state.bank_balance = game.bank_account
	state.bank_counter_encoding = game._bank_coins == 100
	state.fame = game._court_fame()
	state.rank = game._court_rank()
	state.flags = live.world.flags.duplicate(true)
	state.flags.battle_sequence = game.battle_sequence
	var names := game._dialogue_player()
	state.flags.merge({"pirate_colors": state.nation_id != World.Court.STATELESS and game.fleet_flag() == World.NEUTRAL,
		"japan_warrant": game.japan_warrant(), "fleet_home_port": _legacy_home_port(game),
		"departed": game._departed,
		"player_name": names[0], "player_surname": names[1],
		"opening_provisioned": game._ship, "cartography_trained": game.chart.trained,
		"cartography_contract_port": game.chart.client, "equipped_weapon": Voyage.item_id(game.equipped_weapon),
		"equipped_armor": Voyage.item_id(game.equipped_armor)}, true)
	if state.stateless():
		state.flags.erase("royal_invitation")
		state.flags.erase("royal_commission")
	if game.fleet_defeated and not state.flags.has("combat_defeat"):
		state.flags.combat_defeat = "fleet_defeated"
	state.rng = live.world.rng.duplicate()
	state.rng.market = game.market_rates.rng_state
	state.rng.ai = navigation.rng.ai
	if navigation.flags.has("fleet_orders"):
		state.flags.fleet_orders = navigation.flags.fleet_orders.duplicate(true)
	else:
		state.flags.erase("fleet_orders")
	state.ai_fleets = navigation.ai_fleets.duplicate(true)
	state.pending_encounter = live.world.pending_encounter.duplicate(true)
	state.ship_orders = live.world.ship_orders.duplicate(true)
	state.used_yards = live.world.used_yards.duplicate(true)
	state.next_ship_id = live.world.next_ship_id
	state.hosts = live.world.hosts.duplicate(true)
	state.guild_jobs = live.world.guild_jobs.duplicate(true)
	state.last_payroll = live.world.last_payroll.duplicate(true)
	_read_economy(game, state)
	_read_inventory(game, state)
	_read_ships(game, state)
	_read_officers(game, state, live.world.officers)
	_read_sea(game, state, live)
	_read_discoveries(game, state, live.world.discoveries, saved.discovered_ports)
	_read_visit(state, live, saved.active_visit)
	if state.at_facility(state.port_id, Market.SLOT):
		_market_game = weakref(game)
	state.set_meta(SOURCE_META, {"game_id": game.get_instance_id(), "revision": live.revision,
		"weather_id": game.sailing_weather.get_instance_id(), "save": saved, "port_id": state.port_id,
		"ships": state.ships.duplicate(true), "sea": Voyage.voyage_data(state).duplicate(true),
		"position": Voyage.position(state)})
	if state.pending_encounter.is_empty():
		_project_fleet_contacts(game, state)
	return state


func _session(game: Opening) -> LiveSession:
	var live: LiveSession = game.get_meta(SESSION_META, null) if game.has_meta(SESSION_META) else null
	if live == null or live.weather_model.get_ref() != game.sailing_weather or live.captain_id != game.captain_id \
			or live.world.elapsed_days > game._bank_elapsed_days:
		live = LiveSession.new()
		live.weather_model = weakref(game.sailing_weather)
		live.captain_id = game.captain_id
		var template := game.captain_id if NewGame.STARTS.has(game.captain_id) else "joao"
		live.world = NewGame.create(template, int(game.sailing_weather.seed))
		live.world.elapsed_days = game._bank_elapsed_days
		game.set_meta(SESSION_META, live)
	live.world.elapsed_days = game._bank_elapsed_days
	return live


static func _fleet_navigation(game: Opening, live: LiveSession) -> World:
	var helm: SeaMap = live.sea_node.get_ref() if live.sea_node != null else null
	if helm != null and helm.regular_fleets == game.fleet_contacts:
		helm.sync_fleet_navigation()
	return game.fleet_contacts.navigation_at(game._bank_elapsed_days, game.seville_tick, game.sailing_weather.seed)


static func _read_economy(game: Opening, state: World) -> void:
	var indices: PackedByteArray = game.market_rates._indices
	for port_id in Catalog.PORT_COUNT:
		var port := game.economy.port_state(port_id)
		port.id = port_id
		port.price_indices = []
		for group in 10:
			port.price_indices.append(50 + indices[10 * port_id + group])
		state.ports[str(port_id)] = port
	state.relations = game.diplomacy._relations.duplicate(true)
	for nation in state.relations.size():
		state.nations.append({"id": nation, "name": Opening.Court.country_name(nation), "standing": game.diplomacy.standing(nation)})
	Economy.recompute_nations(state)


static func _read_inventory(game: Opening, state: World) -> void:
	var extra: Array[Dictionary] = []
	for index in game.inventory.size():
		var name := game.inventory[index]
		var id := Voyage.item_id(name)
		if id >= 0:
			state.inventory.append(id)
		else:
			extra.append({"index": index, "name": name})
	state.flags.legacy_inventory = extra


static func _read_ships(game: Opening, state: World) -> void:
	for row: Dictionary in game.fleet_yard_roster():
		var model := Fleet.ship_model(str(row.type))
		var model_id: String = model.get("id", "md_ship_10" if row.id == "flagship" and game.captain_id == "catalina" else "caravela_latina")
		var index := state.ships.size()
		var gear: Dictionary = game._yard_fittings.get(row.id, {})
		var supplies := {}
		for kind: String in World.SUPPLY_KINDS:
			supplies[kind] = game.ship_supply(index, kind)
		var profile := row.merged({"cargo": game.ship_manifest(index), "supplies": supplies,
			"rig": gear.get("rig", "original")}, true)
		var ship := Fleet.make_ship(row.id, model_id, profile)
		ship.minimum_crew = mini(ship.minimum_crew, ship.crew_max)
		ship.watch = game.crew_watch(row.id)
		ship.figurehead = int(gear.get("figure", -1))
		ship.rudder_wear = game.sailing_weather.rudder_wear if index == 0 else int(gear.get("rudder_wear", 0))
		ship.propulsion_wear = game.sailing_weather.propulsion_wear if index == 0 else int(gear.get("propulsion_wear", 0))
		state.ships.append(ship)
	state.flagship_id = "" if state.ships.is_empty() else "flagship"


static func _read_officers(game: Opening, state: World, template: Dictionary) -> void:
	state.officers = template.duplicate(true)
	_read_reformed_commanders(game, state)
	for officer: Dictionary in state.officers.values():
		if officer.role in World.PLAYER_ROLES:
			officer.role = "story"
			officer.vessel_id = ""
	var admiral := Voyage.admiral(state)
	if admiral.is_empty():
		admiral = template["md_crew_000"].duplicate(true)
		admiral.id = state.admiral_id()
		state.officers[admiral.id] = admiral
	admiral.merge({"name": game.captain_name, "role": "admiral", "vessel_id": state.flagship_id,
		"skills": Opening.ADMIRAL_SKILLS[game.captain_id], "nation": state.nation_id, "wage": 0,
		"navigation_xp": game.voyage_experience.navigation_xp, "combat_xp": game.voyage_experience.combat_xp}, true)
	var abilities: Array = Opening.RecruitRoster.Population.ABILITIES
	for index in abilities.size():
		admiral.stats[abilities[index]] = game.captain_attribute(index)
	admiral.stats["航海等级"] = game.voyage_experience.navigation
	admiral.stats["战斗等级"] = game.voyage_experience.combat
	for member: Dictionary in game.fleet_officers():
		var previous: Dictionary = state.officers.get(member.id, {})
		if previous.get("role") == "ai_commander":
			var fleet: Dictionary = state.ai_fleets[previous.ai_fleet_id]
			if fleet.commander_id == member.id:
				AI.deactivate(fleet)
		var person: Dictionary = previous.merged(Catalog.plain(member), true)
		person.merge({"role": "reserve", "vessel_id": "", "wage": int(member.get("wage", 0)),
			"port": int(member.get("port", -1)), "portrait_id": member.get("portrait_id", member.id)}, true)
		state.officers[member.id] = person
	for ship: Dictionary in state.ships:
		var posts := ["vice", "navigator", "accountant"] + DeckDuties.SLOTS if ship.id == state.flagship_id else ["captain"]
		for post: String in posts:
			var id := game.crew_officer(ship.id, post)
			if state.officers.has(id) and state.officers[id].role == "reserve":
				state.officers[id].role = POSTS[post]
				state.officers[id].vessel_id = ship.id


static func _read_reformed_commanders(game: Opening, state: World) -> void:
	for fleet: Dictionary in state.ai_fleets.values():
		if not fleet.has("generation"):
			continue
		var person := game.fleet_contacts.reformed_commander(fleet.id)
		if person.get("id") == fleet.commander_id:
			state.officers[person.id] = Catalog.plain(person.merged({"role": "ai_commander", "vessel_id": "",
				"ai_fleet_id": fleet.id, "port": -1}, true))


static func _legacy_home_port(game: Opening) -> int:
	if game.stateless():
		return -1
	var capital: Variant = Opening.Court.CAPITALS.find_key(game.country_id)
	if game.diplomacy.allegiance >= 0:
		return int(capital) if capital != null else -1
	return int(NewGame.STARTS.get(game.captain_id, {}).get("port", capital if capital != null else -1))


static func _read_sea(game: Opening, state: World, live: LiveSession) -> void:
	var sea := Voyage.voyage_data(state, true)
	var helm: SeaMap = live.sea_node.get_ref() if live.sea_node != null else null
	var departure := int(game.merchant_realm.state.departure)
	var return_port := int(game.merchant_realm.state.get("return_port", -1))
	var anchor := state.port_id
	if anchor < 0:
		anchor = int(state.flags.fleet_home_port)
	if anchor < 0:
		anchor = departure if departure >= 0 else return_port
	var at := Opening.Harbors.berth(anchor) if anchor >= 0 else SeaMap.SPAWN
	if state.port_id == -1:
		if helm != null:
			live.position = helm.ship_position()
			var heading := helm.ship_heading()
			sea.heading = fposmod(rad_to_deg(atan2(heading.x, -heading.y)), 360.0)
			sea.sail_level = helm.sail_level
		if live.position.is_finite():
			at = live.position
	else:
		live.position = at
		sea.sail_level = Voyage.ANCHORED
	_set_position(state, at)
	sea.days_at_sea = maxi(1, game._sea_days - game._departure_day + 1)
	sea.departure_port = departure
	sea.return_port = return_port
	var health: Dictionary = sea.get("health", {})
	health.merge(game.sea_health.save_state(), true)
	sea.health = health
	var crew: Dictionary = sea.get("crew", {})
	for vessel: Dictionary in state.ships:
		var condition: Dictionary = crew.get(vessel.id, {})
		condition.morale = int(game.crew_morale.get(vessel.id, 100))
		crew[vessel.id] = condition
	if not state.flagship_id.is_empty():
		var flagship: Dictionary = crew.get(state.flagship_id, {})
		flagship.shortage = game._shortage_progress
		crew[state.flagship_id] = flagship
	sea.crew = crew
	var weather := game.sailing_weather
	var warning: String = WARNINGS.get(game.pending_forecast, "")
	if warning.is_empty():
		if weather.calm == Opening.SailingWeather.CALM_FORECAST:
			warning = "calm"
		elif weather.fog == Opening.SailingWeather.FOG_FORECAST:
			warning = "fog"
	var condition := "clear"
	if weather.storm and warning != "storm":
		condition = "storm"
	elif weather.calm == Opening.SailingWeather.BECALMED:
		condition = "calm"
	elif weather.fog == Opening.SailingWeather.FOG_ACTIVE:
		condition = "fog"
	sea.weather = {"sector": Opening.SailingWeather.sector(at), "month": Clock.calendar_date(state).y,
		"direction": weather.direction, "strength": weather.strength, "condition": condition, "warning": warning}
	if weather.signal_ready and condition=="storm":sea.weather.signal_ready=true
	if weather.period >= 0:
		sea.weather.period = weather.period
	var rng: Dictionary = sea.get("rng", {})
	rng.weather = weather.seed
	sea.rng = rng
	sea.storm_protected_until = state.elapsed_days + weather.oil_days


static func _set_position(state: World, at: Vector2) -> void:
	var x := fposmod(at.x, Catalog.WIDTH)
	var y := clampf(at.y, 0.0, Catalog.HEIGHT - 0.001)
	state.position = [floori(x), floori(y)]
	var sea := Voyage.voyage_data(state, true)
	sea.cell = state.position.duplicate()
	sea.offset = [x - state.position[0], y - state.position[1]]


static func _read_discoveries(game: Opening, state: World, template: Dictionary, saved: Dictionary) -> void:
	state.discoveries = template.duplicate(true)
	var data := state.discoveries
	data.merge({"layout": saved.layout, "japan_unlocked": game.discoveries.japan_unlocked,
		"changan_locked": game.discoveries.changan_locked, "known_ports": [], "findings": {}, "reported": {}}, true)
	for site: Dictionary in Catalog.PORTS.data:
		if site.known or int(site.id) in saved.sightings:
			data.known_ports.append(int(site.id))
	for site: Dictionary in Catalog.VILLAGES.data:
		var id := int(site.id)
		var key := str(id)
		data.villages[key] = {"available": not game.discoveries.site_locked(site), "sighted": id in saved.sightings,
			"hospitality": int(saved.hospitality) if id == saved.village else 0}
		if id in saved.findings:
			data.findings[key] = template.findings.get(key, {"id": id, "name": site.finding, "kind": int(site.kind),
				"importance": int(site.importance), "position": [int(site.x), int(site.y)]}).duplicate(true)
		if id in saved.reports:
			data.reported[key] = true
	data.erase("landing")
	var core_village: bool = saved.village >= 0 and not Ledger.Expedition.VILLAGE_ROWS.has(int(saved.village))
	if state.port_id == -1 and (game.camp_cell != Opening.NO_CAMP or core_village):
		var cell := game.camp_cell
		if core_village:
			var site := Voyage.village(int(saved.village))
			cell = Vector2i(int(site.x), int(site.y))
		data.landing = {"origin": state.position.duplicate(), "position": [cell.x, cell.y],
			"kind": "village" if saved.village >= 0 else Voyage.shore_kind(cell), "village_id": saved.village, "spring": game.camp_spring}


static func _read_visit(state: World, live: LiveSession, visit: Dictionary) -> void:
	var key: Array = []
	if not visit.is_empty():
		key = [visit.visit_id, visit.port_id, visit.slot, visit.entry_day, visit.entry_tick]
	if live.visit_key != key:
		if live.table != null:
			live.world.rng.tavern = live.table.rng.tavern
			live.table.facility_visit = null
		live.table = null
		live.visit_context = {}
		live.visit_key = key
	state.rng.tavern = live.world.rng.tavern
	if visit.is_empty():
		return
	state.visit_sequence = int(visit.visit_id)
	# Old saves can reopen a facility with its entry time already paid.
	var committed: bool = visit.clock_committed and int(visit.entry_cost) > 0
	state.facility_visit = World.FacilityVisit.new({"visit_id": visit.visit_id, "port_id": visit.port_id,
		"slot": visit.slot, "entry_day": state.elapsed_days, "entry_tick": state.tick,
		"entry_cost": maxi(1, int(visit.entry_cost)), "return_cell": [] if visit.return_cell == [-1, -1] else visit.return_cell,
		"clock_committed": committed, "exit_mode": "exit" if committed else "", "context": live.visit_context})
	if live.table != null:
		state.gamble = live.table.gamble.duplicate(true)
		state.rng.tavern = live.table.rng.tavern


## Validate the entire projection before publishing it to the existing legacy objects.
func sync_back_to_legacy(game: Opening, state: World) -> bool:
	var live := _session(game)
	var source: Dictionary = state.get_meta(SOURCE_META, {}) if state.has_meta(SOURCE_META) else {}
	if source.get("game_id") != game.get_instance_id() or source.get("revision") != live.revision \
			or source.get("weather_id") != game.sailing_weather.get_instance_id() or source.get("save") != game.to_save():
		return false
	var before: Dictionary = source.save
	var next_battle: Variant = state.flags.get("battle_sequence", 0)
	if not Catalog.integer(next_battle, game.battle_sequence, World.MAX_SEQUENCE):
		return false
	var days := state.elapsed_days - game._bank_elapsed_days
	var ticks := days * World.TICKS_PER_DAY + state.tick - game.seville_tick
	var validation := state.to_dict()
	if state.captain_id != game.captain_id or state.port_id != source.port_id or ticks < 0 \
			or not World._valid_header(validation) or not World._valid_people(validation) or not World._valid_ai(validation):
		return false
	var changed_nation := _changed_nationality(game, state)
	if (changed_nation < -1 or state.relations.size() != before.diplomacy.relations.size()
			or state.nations.size() != game.diplomacy._standing.size()):
		return false
	var admiral := Voyage.admiral(state)
	if not Catalog.integer(admiral.get("navigation_xp"), 0, 65535) or not Catalog.integer(admiral.get("combat_xp"), 0, 65535):
		return false
	var helm: SeaMap = live.sea_node.get_ref() if live.sea_node != null else null
	var source_position: Vector2 = source.position
	if helm != null and state.port_id == -1 and not helm.ship_position().is_equal_approx(source_position):
		return false
	var fleet := _stage_fleet(game, state, source.ships)
	if fleet.is_empty():
		return false
	var ledger := _stage_ledger(game, state)
	if ledger == null:
		return false
	var inventory := _legacy_inventory(state)
	if inventory.size() > Opening.Outfitter.PACK_LIMIT:
		return false
	var economy := _stage_economy(state)
	if economy.is_empty():
		return false

	var adventure_before := game.adventure_fame
	var sea := Voyage.voyage_data(state)
	var passage := maxi(0, int(sea.get("days_at_sea", 0)) - int(source.sea.get("days_at_sea", 0)))
	game._advance_bank_calendar(days)
	game.seville_tick = state.tick
	if state.facility_visit != null and not before.active_visit.is_empty() \
			and state.facility_visit.visit_id == int(before.active_visit.visit_id) and state.facility_visit.clock_committed:
		game._active_visit.clock_committed = true
	game.balance = state.cash
	if game.bank_account != state.bank_balance or (game._bank_coins == 100) != state.bank_counter_encoding:
		game._set_bank_account(state.bank_balance, state.bank_counter_encoding)
	game.inventory = inventory
	var previous_ports: Dictionary = before.economy.get("ports",{})
	for id in economy.ports:
		var old: Dictionary = previous_ports.get(str(id),game.economy._baseline[id])
		var current: Dictionary = game.economy._ports[id]
		var projected: Dictionary = economy.ports[id]
		if current.owner != old.owner:
			projected.owner = current.owner
			projected.shares = current.shares
		game.economy._ports[id] = projected
	game.economy.trade_fame = state.fame.trade
	var expansion_rates := game.market_rates._indices.slice(economy.rates.size())
	game.market_rates._indices = economy.rates
	game.market_rates._indices.append_array(expansion_rates)
	game.market_rates.rng_state = state.rng.market
	for first in state.relations.size():
		for second in first:
			var delta := int(state.relations[first][second])-int(before.diplomacy.relations[first][second])
			if delta != 0:
				game.diplomacy._change_relation(first,second,delta)
	for nation in Opening.Court.COUNTRY_IDS:
		var delta := int(economy.standing[nation])-int(before.diplomacy.standing[nation])
		if delta != 0:
			game.diplomacy.adjust_merchant_standing(nation,delta)
	if changed_nation >= 0:
		# The detached court has already applied both standings adjustments.
		game.diplomacy.allegiance = changed_nation
		game.diplomacy.pirate_flag = false
		game.diplomacy.cancel_asylum()
		game.diplomacy._royal_gold[changed_nation] = 0
		game.diplomacy._royal_ship_stock[changed_nation] = 0
		game.diplomacy._royal_ship_models[changed_nation] = 0
		game.court.invitation = -1
		Opening.MerchantRealm.Fronts.refresh(game, game._bank_elapsed_days)
	elif bool(state.flags.get("pirate_colors", false)) != (game.fleet_flag() == World.NEUTRAL):
		game.diplomacy.pirate_flag = bool(state.flags.pirate_colors)
	if state.rank != game._court_rank():
		game.court.rank = state.rank
		if game.captain_id == "ali":
			game.ali.noble_rank = state.rank
	game.voyage_experience.navigation = int(admiral.stats["航海等级"])
	game.voyage_experience.combat = int(admiral.stats["战斗等级"])
	game.voyage_experience.navigation_xp = int(admiral.navigation_xp)
	game.voyage_experience.combat_xp = int(admiral.combat_xp)
	if state.fame.piracy != game.piracy_fame:
		game._set_piracy_fame(state.fame.piracy)
	game.discoveries.japan_unlocked = ledger.japan_unlocked
	game.discoveries.changan_locked = ledger.changan_locked
	game.discoveries._layout = ledger._layout
	game.discoveries._inactive = ledger._inactive
	game.discoveries._discovered = ledger._discovered
	game.discoveries._findings = ledger._findings
	game.discoveries._reported = ledger._reported
	game.discoveries.village_id = ledger.village_id
	game.discoveries.hospitality = ledger.hospitality
	for id: int in ledger._findings:
		if id not in before.discovered_ports.findings:
			game.court.record_discovery(id)
	if state.fame.adventure != adventure_before:
		game.chart.fame = clampi(game.chart.fame + int(state.fame.adventure) - game.adventure_fame, 0, World.FAME_CAP)
	_write_fleet(game, state, fleet, source.ships)
	_write_sea(game, state, source.sea)
	if state.port_id == -1 and (passage > 0 or ticks > 0):
		_advance_sea_story(game, passage, ticks)

	live.world.elapsed_days = state.elapsed_days
	live.world.rng = state.rng.duplicate()
	game.fleet_contacts.commit_navigation(state, validation.ai_fleets)
	live.world.pending_encounter = state.pending_encounter.duplicate(true)
	live.world.discoveries = state.discoveries.duplicate(true)
	live.world.flags = state.flags.duplicate(true)
	game.battle_sequence = int(next_battle)
	live.world.last_payroll = state.last_payroll.duplicate(true)
	live.world.next_ship_id = state.next_ship_id
	if state.has_active_visit() and not live.visit_key.is_empty() and state.facility_visit.visit_id == live.visit_key[0]:
		live.visit_context = state.facility_visit.context.duplicate(true)
	live.position = Voyage.position(state)
	live.revision += 1
	if helm != null and state.port_id == -1:
		var coast := Voyage.landing(state)
		if not helm.ship_position().is_equal_approx(live.position) or Voyage.heading(state) != source.sea.get("heading", 0.0):
			var angle := deg_to_rad(Voyage.heading(state))
			helm.apply_ship_state({"position": live.position, "heading": Vector2(sin(angle), -cos(angle)),
				"targeted": false, "remainder": 0.0})
		if not coast.is_empty() or Voyage.sail_level(state) != int(source.sea.get("sail_level", Voyage.FULL_SAIL)):
			helm.sail_level = Voyage.sail_level(state)
	return true


static func _changed_nationality(game: Opening, state: World) -> int:
	var visit := state.facility_visit
	var adopted := int(visit.context.get("nationality_changed", -1)) if visit != null else -1
	var changed := state.nation_id != game.country_id
	var reclaimed := adopted >= 0 and game.fleet_flag() == World.NEUTRAL and state.fleet_flag() == adopted
	if not changed and not reclaimed:
		return -1
	if not World.Court._nation_valid(adopted) or adopted != state.nation_id or state.fleet_flag() != adopted:
		return -2
	if (not state.at_facility(state.port_id, Catalog.palace_slot(state.port_id))
			or game._court_issuer() != adopted or int(state.flags.get("fleet_home_port", -1)) != state.port_id):
		return -2
	if not game._court_can_request_asylum(adopted):
		return -2
	return adopted


static func _legacy_inventory(state: World) -> Array[String]:
	var items: Array[String] = []
	for id: int in state.inventory:
		items.append(Catalog.OUTFITTER.data.items[id][0])
	for entry: Dictionary in state.flags.get("legacy_inventory", []):
		items.insert(mini(items.size(), int(entry.index)), str(entry.name))
	return items


static func _stage_economy(state: World) -> Dictionary:
	if not World._valid_ports({"ports": state.ports, "nations": state.nations, "relations": state.relations}):
		return {}
	var ports := {}
	var rates := PackedByteArray()
	for id in Catalog.PORT_COUNT:
		var port: Dictionary = state.ports[str(id)].duplicate(true)
		for rate: int in port.price_indices:
			rates.append(rate - 50)
		port.erase("id")
		port.erase("price_indices")
		ports[id] = port
	var standing: Array = []
	for nation: Dictionary in state.nations:
		standing.append(int(nation.standing))
	return {"ports": ports, "rates": rates, "standing": standing}


static func _stage_ledger(game: Opening, state: World) -> Ledger:
	var data := state.discoveries
	var sightings: Array[int] = []
	var findings: Array[int] = []
	var reports: Array[int] = []
	for site: Dictionary in Catalog.PORTS.data:
		if not site.known and int(site.id) in data.known_ports:
			sightings.append(int(site.id))
	for site: Dictionary in Catalog.VILLAGES.data:
		var id := int(site.id)
		var key := str(id)
		if data.villages.get(key, {}).get("sighted", false) or data.findings.has(key):
			sightings.append(id)
		if data.findings.has(key):
			findings.append(id)
		if data.reported.has(key):
			reports.append(id)
	var village := int(Voyage.landing(state).get("village_id", -1))
	var hospitality := int(data.villages.get(str(village), {}).get("hospitality", 0))
	var before := game.discoveries.export_state()
	var first_new_port := Ledger.FIRST_VILLAGE_ID + Ledger.VILLAGES.data.size()
	for id: int in before.sightings:
		if id >= first_new_port:
			sightings.append(id)
	for id: int in before.findings:
		if Ledger.Expedition.VILLAGE_ROWS.has(id):
			findings.append(id)
	for id: int in before.reports:
		if Ledger.Expedition.VILLAGE_ROWS.has(id):
			reports.append(id)
	if state.port_id == -1 and village < 0 and Ledger.Expedition.VILLAGE_ROWS.has(int(before.village)):
		village = int(before.village)
		hospitality = int(before.hospitality)
	var ledger := Ledger.new()
	ledger.overseas_enabled = game.discoveries.overseas_enabled
	ledger.japan_unlocked = data.japan_unlocked
	ledger.changan_locked = data.changan_locked
	var active := PackedByteArray()
	if game.treasure_seed >= 0:
		active = Opening.TreasureCharts.native_layout(game.treasure_seed).active
	var next := {"layout": data.layout, "sightings": sightings, "findings": findings, "reports": reports,
		"village": village, "hospitality": hospitality}
	return ledger if ledger.restore_state(next, active) else null


static func _stage_fleet(game: Opening, state: World, originals: Array) -> Dictionary:
	var vessels := state.ships.duplicate()
	var defeated := state.port_id == -1 and state.flags.has("combat_defeat")
	var flagship_id := "flagship" if game._ship else ""
	if defeated and game._ship and state.vessel(flagship_id).is_empty():
		# The legacy loss screen keeps the original flagship record even when it sank or was captured.
		vessels.push_front(originals[0].merged({"hull": 0, "crew": 0, "cargo": {},
			"supplies": {"water": 0, "food": 0, "materials": 0, "ammo": 0}}, true))
	elif state.flagship_id != flagship_id or (game._ship and (vessels.is_empty() or vessels[0].id != flagship_id)):
		return {}
	if vessels.size() > World.FLEET_LIMIT or (not game._ship and not vessels.is_empty()):
		return {}
	var known := {}
	for ship: Dictionary in originals:
		known[ship.id] = ship
	var legacy := {}
	for ship: Dictionary in game.fleet_prizes:
		legacy[ship.id] = ship
	var escorts: Array[Dictionary] = []
	var fittings := {}
	var seen := {}
	var posts := {}
	for officer: Dictionary in state.officers.values():
		if officer.role in POSTS.values():
			var crew_posts: Dictionary = posts.get(officer.vessel_id, {})
			crew_posts[POSTS.find_key(officer.role)] = officer.id
			posts[officer.vessel_id] = crew_posts
	for ship: Dictionary in vessels:
		var id: String = ship.id
		var old: Dictionary = known.get(id, {})
		if seen.has(id) or (ship != old and not World._valid_ship(ship)):
			return {}
		for field: String in ["model_id", "hold", "crew_max", "gunports"]:
			if not old.is_empty() and ship[field] != old[field]:
				return {}
		seen[id] = true
		for kind: String in ["materials", "ammo"]:
			if int(ship.supplies[kind]) % World.SUPPLY_SCALE != 0:
				return {}
		var gear: Dictionary = game._yard_fittings.get(id, {}).duplicate(true)
		if ship.watch != old.get("watch"):
			gear.watch = ship.watch.duplicate()
		var appointments: Dictionary = gear.get("officers", {})
		for post: String in POSTS:
			var assigned: String = posts.get(id, {}).get(post, "")
			if assigned == game.crew_officer(id, post):
				continue
			if not assigned.is_empty() and not game._officer_aboard(assigned):
				return {}
			if assigned.is_empty() and post != "vice":
				appointments.erase(post)
			else:
				appointments[post] = assigned
		if not appointments.is_empty() or gear.has("officers"):
			gear.officers = appointments
		if id != flagship_id:
			if ship.hull <= 0:
				return {}
			var escort: Dictionary = legacy.get(id, {}).duplicate(true)
			if escort.is_empty():
				var model := Fleet.ship_model(ship.model_id)
				escort = {"id": id, "type": ship.model_id, "movement": model.movement, "cell": [0, 0]}
				gear.layout = {"hold": ship.hold, "gunports": ship.gunports, "crew": ship.crew_max}
			escort.merge({"name": ship.name, "hull": ship.hull, "hull_max": ship.hull_max,
				"staff": ship.crew, "crew": ship.crew, "crew_max": ship.crew_max, "guns": ship.guns,
				"cargo": ship.cargo.duplicate(true)}, true)
			@warning_ignore("integer_division")
			escort.ammo = int(ship.supplies.ammo) / World.SUPPLY_SCALE
			for kind: String in ["water", "food", "materials"]:
				var field := kind + "_tenths"
				if int(ship.supplies[kind]) > 0 or escort.has(field):
					escort[field] = int(ship.supplies[kind])
			for field: String in ["rudder_wear", "propulsion_wear"]:
				if ship[field] != old.get(field, 0):
					gear[field] = ship[field]
			escorts.append(escort)
		if not gear.is_empty():
			fittings[id] = gear
	return {"flagship": vessels[0] if game._ship else {}, "escorts": escorts, "fittings": fittings, "defeated": defeated}


static func _write_fleet(game: Opening, state: World, fleet: Dictionary, originals: Array) -> void:
	game.fleet_prizes = fleet.escorts
	game._yard_fittings = fleet.fittings
	var ship: Dictionary = fleet.flagship
	if ship.is_empty():
		return
	var old: Dictionary = originals[0]
	if ship.hull != old.hull:
		game._fleet_hull = ship.hull
	if ship.hull_max != old.hull_max:
		game.sailing_weather.hull_wear = maxi(0, int(game._flagship_class().hull) - int(ship.hull_max))
	if ship.guns != old.guns:
		game._fleet_guns = ship.guns
	game.sailing_weather.rudder_wear = ship.rudder_wear
	game.sailing_weather.propulsion_wear = ship.propulsion_wear
	game._sailors = ship.crew
	game.cargo = ship.cargo.duplicate(true)
	for kind: String in World.SUPPLY_KINDS:
		if ship.supplies[kind] != old.supplies[kind]:
			game._set_ship_supply(0, kind, ship.supplies[kind])
	game._shortage_progress = int(Voyage.crew_condition(state, ship.id).shortage)
	game.crew_morale.clear()
	for vessel: Dictionary in state.ships:
		game.crew_morale[vessel.id] = int(Voyage.crew_condition(state, vessel.id).morale)
	if fleet.defeated:
		game.fleet_defeated = true
	elif state.port_id == -1 and ship.crew == 0:
		game._voyage_lost = true
		# The old save validates distinct zero-crew endings by their cause.
		if ship.hull == 0:
			game.sailing_weather.hull_wear = maxi(1, game.sailing_weather.hull_wear)
		elif not game.sea_health.scurvy and not Voyage.voyage_data(state).get("health", {}).get("scurvy", false):
			game._shortage_progress = maxi(Opening.SHORTAGE_GRACE, game._shortage_progress)


static func _write_sea(game: Opening, state: World, before: Dictionary) -> void:
	if state.port_id != -1:
		return
	var sea := Voyage.voyage_data(state)
	var health: Dictionary = sea.health
	game.sea_health.rats = bool(health.rats)
	game.sea_health.scurvy = bool(health.scurvy)
	var weather := game.sailing_weather
	var condition: String = sea.weather.get("condition", "clear")
	var warning: String = sea.weather.get("warning", "")
	if sea.weather != before.weather:
		var wind := Voyage.wind_at(state)
		weather.direction = wind.direction
		weather.strength = wind.strength
		weather.period = int(sea.weather.get("period", -1))
		weather.storm = condition == "storm" or warning == "storm"
		weather.storm_pending = warning == "storm"
		weather.signal_ready=condition=="storm" and sea.weather.get("signal_ready",false)
		weather.calm = Opening.SailingWeather.BECALMED if condition == "calm" else int(warning == "calm")
		weather.fog = Opening.SailingWeather.FOG_ACTIVE if condition == "fog" else int(warning == "fog")
		if warning != before.weather.get("warning", ""):
			game.pending_forecast = str(WARNINGS.find_key(warning)) if warning in WARNINGS.values() else ""
	weather.oil_days = clampi(int(sea.storm_protected_until) - state.elapsed_days, 0, 15)
	weather.seed = int(sea.rng.weather)
	var camp := Voyage.landing(state)
	if camp.is_empty() or camp.get("kind") == "village":
		game.camp_cell = Opening.NO_CAMP
		game.camp_spring = false
	else:
		game.camp_cell = Vector2i(camp.position[0], camp.position[1])
		game.camp_spring = bool(camp.spring)


static func _advance_sea_story(game: Opening, days: int, ticks: int) -> void:
	game._sea_days += days
	if game.voyage_lost:
		return
	if game.captain_id == "ali":
		game.ali.sea_time(ticks, days)
	if days == 0:
		return
	if game.captain_id == "catalina":
		game.campaign.sea_day(game._sea_days - game._departure_day, game.piracy_fame)
	if game.captain_id == "otto":
		game.otto.sea_day(game._sea_days - game._departure_day, game.piracy_fame, game)
	if game.captain_id == "joao" and game._stowaway_step == Opening.STOWAWAY_NOT_STARTED:
		game._continuous_sea_days += days
		if game._continuous_sea_days == Opening.STOWAWAY_TRIGGER_DAYS:
			game._stowaway_step = 0
			game._sea_distance = 0.0
			Opening.VoyageMusic.sfx("sea_event")


## Bind this world to the tavern panel. Forward each balance_delta_requested
## signal to apply_gamble_delta, including the stake and any later payout.
func create_gamble_session(game: Opening) -> World:
	var state := sync_from_legacy(game)
	if not state.at_facility(state.port_id, Tavern.SLOT) or not game._port_interaction_available():
		return null
	var live := _session(game)
	if live.table == null:
		live.table = state
	elif live.table.gamble.get("phase") != "player":
		live.table.cash = state.cash
	return live.table


func apply_gamble_delta(game: Opening, delta: int, summary: String) -> String:
	var wallet := World.new()
	wallet.cash = clampi(game.balance, 0, World.CASH_CAP)
	var before := wallet.cash
	if delta >= 0:
		wallet.credit_cash(delta)
	else:
		wallet.cash += maxi(delta, -wallet.cash)
	game.balance = wallet.cash
	var notice := summary if not summary.is_empty() else "赌局已结算，现款变动 %+d 金币。" % (wallet.cash - before)
	if wallet.cash - before != delta:
		notice += " 现款已达上限。" if delta > 0 else " 现款已用尽。"
	game.last_action_notice = notice
	var live := _session(game)
	if live.table != null:
		live.table.cash = wallet.cash
	return notice


## Drawing a ledger, including after a load, must not run the fleet simulation.
func market_visit_context(game: Opening) -> Dictionary:
	if not game._visit_is_current() or not game.has_meta(SESSION_META):
		return {}
	var live: LiveSession = game.get_meta(SESSION_META)
	var visit := game._active_visit
	if live.weather_model.get_ref() != game.sailing_weather or live.captain_id != game.captain_id \
			or visit.slot != Market.SLOT or live.visit_key != [visit.visit_id, visit.port_id, visit.slot, visit.entry_day, visit.entry_tick]:
		return {}
	return live.visit_context.duplicate(true)


func attempt_market_haggle(game: Opening, is_buy: bool, good_id: int) -> Dictionary:
	_market_game = weakref(game)
	var state := sync_from_legacy(game)
	var live := _session(game)
	if game.trading_port().is_empty() or not state.at_facility(state.port_id, Market.SLOT):
		return {"ok": false, "modifier_pct": 0, "locked": false, "message": "请先进入交易所。", "visit_id": 0}
	var market := Market.new(state)
	var reply := market.haggle(good_id, is_buy)
	var context: Dictionary = state.facility_visit.context
	var side := "buy" if is_buy else "sell"
	var record: Dictionary = context.get("haggles", {}).get("%d/%s" % [good_id, side], {})
	if not record.is_empty():
		context[side + "_good"] = good_id
	live.visit_context = context.duplicate(true)
	live.world.rng.haggle = state.rng.haggle
	live.revision += 1
	return reply.merged({"modifier_pct": int(record.get("adjustment", 0)),
		"locked": bool(context.get("trade_blocked", false)), "visit_id": market.visit_id})


## The three-argument form prices the latest negotiated good on that side. Pass
## good_id when pricing a full list so each record only affects its own good.
@warning_ignore("integer_division")
func haggle_price(base_price: int, is_buy: bool, visit_id: int, good_id := -1) -> int:
	var game: Opening = _market_game.get_ref() if _market_game != null else null
	if base_price <= 0:
		return 0
	if game == null or not game._visit_is_current() or game._active_visit.visit_id != visit_id:
		return base_price
	var visit := game._active_visit
	var live := _session(game)
	if live.visit_key != [visit.visit_id, visit.port_id, visit.slot, visit.entry_day, visit.entry_tick] \
			or visit.slot != Market.SLOT or live.visit_context.get("trade_blocked", false):
		return base_price
	var side := "buy" if is_buy else "sell"
	var selected := good_id if good_id >= 0 else int(live.visit_context.get(side + "_good", -1))
	var record: Dictionary = live.visit_context.get("haggles", {}).get("%d/%s" % [selected, side], {})
	var modifier := int(record.get("adjustment", 0))
	return maxi(1, base_price * (100 + modifier) / 100)


func sea_commands_snapshot(game: Opening, sea_node: SeaMap = null) -> Dictionary:
	var state := sync_from_legacy(game, sea_node)
	var lookout := Commands.lookout(state)
	var survey := Commands.survey(state)
	var status := Voyage.status(state)
	var ships: Array[Dictionary] = []
	var cargo_names := {}
	for index in state.ships.size():
		var ship: Dictionary = state.ships[index]
		ships.append(ship.merged({"index": index, "hold_used": World.occupied_hold(ship),
			"hold_free": maxi(0, int(ship.hold) - World.occupied_hold(ship)), "watch_crew": Fleet.crew_allocation(state, ship.id)}))
		for good: String in ship.cargo:
			cargo_names[good] = Catalog.cargo_names[int(good)]
	var approaches := {}
	if game.can_contact_fleets():
		for contact: Dictionary in AI.nearby(state):
			var options := Negotiation.options(state, contact.id)
			if options.ok:
				approaches[contact.id] = contact.merged(options.contact, true).merged(options, true)
	var fleets: Array[Dictionary] = []
	for sighting: Dictionary in lookout.get("contacts", []):
		if sighting.kind == "fleet":
			sighting.merge(Commands.inspect_fleet(state, sighting.id), true)
			var fleet := sighting.merged({"fleet_id": sighting.id, "actions": []})
			fleet.merge(approaches.get(sighting.id, {}), true)
			fleets.append(fleet)
			approaches.erase(sighting.id)
	fleets.append_array(approaches.values())
	return {"ok": lookout.ok, "lookout": lookout, "survey": survey, "status": status,
		"rations": status.endurance, "endurance": status.endurance, "ships": ships, "cargo_names": cargo_names,
		"flagship_id": state.flagship_id, "ship_name": game.ship_name, "officers": Fleet._player_officers(state),
		"items": _sea_items(state), "fleets": fleets, "world_fleet_count": state.ai_fleets.size(),
		"pending_encounter": state.pending_encounter, "message": game.last_action_notice if lookout.ok else SEA_MESSAGES.at_sea_required}


static func _sea_items(state: World) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	var usable := Commands.INSTRUMENTS + Voyage.SPYGLASS_IDS + Commands.STORM_OILS \
		+ [23, Voyage.CAT_ID, Commands.RAT_POISON, Commands.LIME_JUICE, Commands.TALISMAN] + range(80, 90)
	for id: int in usable:
		var quantity := state.inventory.count(id)
		if quantity > 0:
			var item := Opening.Outfitter.item(id)
			items.append(item.merged({"count": quantity, "quantity": quantity, "description": item.summary}))
	if not Voyage.doctor(state).is_empty():
		items.append({"id": "船医", "name": "船医", "count": 1, "quantity": 1})
	return items


## Ship indices are zero-based. Supplies use tenths of a barrel.
## set_rations takes food_ratio and water_ratio. transfer takes from_idx, to_idx,
## cargo, supplies and crew. jettison takes ship_idx, good_id and quantity.
## use_sea_item takes item, and anchor_rest takes ticks. Negotiations take fleet_id,
## with optional supplies and ship_idx for a purchase. A battle returns battle_engine;
## settle it into a fresh sync_from_legacy snapshot and pass that to sync_back_to_legacy.
func execute_sea_command(game: Opening, cmd_id: String, payload: Dictionary, sea_node: SeaMap = null) -> Dictionary:
	cmd_id = COMMAND_ALIASES.get(cmd_id, cmd_id)
	var state := sync_from_legacy(game, sea_node)
	var result: Dictionary
	if state.port_id != -1:
		result = {"ok": false, "code": "at_sea_required"}
	elif game.voyage_lost:
		result = {"ok": false, "code": "voyage_lost"}
	elif game.sea_event_active or not game._port_interaction_available():
		result = {"ok": false, "code": "sea_busy"}
	elif cmd_id.begins_with("negotiate_") and not game.can_contact_fleets() and Voyage.landing(state).is_empty():
		result = {"ok": false, "code": "sea_busy"}
	else:
		if cmd_id not in ["lookout", "inspect_fleet"] and not cmd_id.begins_with("negotiate_"):
			state.clear_fleet_poses()
		result = _sea_command(game, state, cmd_id, payload)
		state.clear_fleet_poses()
		if result.get("code") == "battle_ready":
			var wind: Dictionary = result.battle.wind
			var battle := HexBattle.start(state, {"fleet_id": result.fleet_id, "gold": result.battle.gold},
				{"wind_direction": roundi(float(wind.direction) * 0.75), "wind_force": wind.strength})
			if battle == null:
				result = {"ok": false, "code": "battle_unavailable"}
			else:
				result.battle_engine = battle
		if result.ok and cmd_id not in ["lookout", "survey", "inspect_fleet", "negotiate_greet"] \
				and not sync_back_to_legacy(game, state):
			result = {"ok": false, "code": "sync_failed"}
	result.message = _sea_message(result)
	game.last_action_notice = result.message
	if result.ok and cmd_id == "use_sea_item":
		game.sea_item_notice = result.message
		if result.code in ["storm_calmed", "storm_protected"]:
			game.weather_notice = result.message
	return result


static func _project_fleet_contacts(game: Opening, state: LiveWorld) -> void:
	if state.port_id != -1 or not game.fleet_contacts.has_live_clock():
		return
	state.sampled_day = state.elapsed_days
	state.set_meta(AI.CONTACT_ORIGIN, Voyage.position(state))
	for fleet: Dictionary in state.ai_fleets.values():
		if fleet.mode != "at_sea":
			continue
		var cell: Array = fleet.position
		var pose := game.fleet_contacts.fleet_pose(fleet.id, game._sea_days)
		if pose.is_empty():
			fleet.mode = "inactive"
			fleet.encounterable = false
		else:
			var at: Vector2 = pose.position
			fleet.position = [at.x, at.y]
			fleet.encounterable = fleet.encounterable and pose.encounterable
		state.fleet_cells[fleet.id] = {"cell": cell, "projected": fleet.position, "hidden": pose.is_empty()}


static func _sea_command(game: Opening, state: World, cmd_id: String, payload: Dictionary) -> Dictionary:
	var fleet_id := str(payload.get("fleet_id", ""))
	var ship_idx := _whole(payload.get("ship_idx", 0), -1, World.FLEET_LIMIT - 1, -2)
	match cmd_id:
		"lookout": return Commands.lookout(state)
		"survey": return Commands.survey(state)
		"inspect_fleet": return Commands.inspect_fleet(state, fleet_id)
		"set_rations":
			return Commands.set_rations(state, _ratio(payload.get("food_ratio", payload.get("food", 0))),
				_ratio(payload.get("water_ratio", payload.get("water", 0))))
		"transfer":
			var from_idx := _whole(payload.get("from_idx", payload.get("from")), 0, World.FLEET_LIMIT - 1, -1)
			var to_idx := _whole(payload.get("to_idx", payload.get("to")), 0, World.FLEET_LIMIT - 1, -1)
			var amounts: Variant = payload.get("payload", payload)
			if not amounts is Dictionary:
				return {"ok": false, "code": "invalid_payload"}
			var transfer: Dictionary = {}
			for key: String in ["cargo", "supplies", "crew"]:
				if amounts.has(key):
					transfer[key] = amounts[key]
			if not _whole_barrels(transfer.get("supplies", {})):
				return {"ok": false, "code": "whole_barrels"}
			var moved := Commands.transfer_between_ships(state, from_idx, to_idx, transfer)
			if moved.ok and from_idx == 0 and state.ships[0].crew == 0:
				return {"ok": false, "code": "flagship_watch_required"}
			return moved
		"jettison":
			return Commands.jettison_cargo(state, ship_idx, _whole(payload.get("good_id"), 0, Catalog.cargo_names.size() - 1, -1),
				_whole(payload.get("quantity", payload.get("qty")), 1, 2000, 0))
		"use_sea_item":
			var item: Variant = payload.get("item", payload.get("item_name", payload.get("item_id", "")))
			var result := Commands.use_sea_item(state, item)
			if result.code == "storm_calmed":
				# A force-7 sample taken during a storm is no longer current.
				Voyage.voyage_data(state).weather.erase("sector")
				result.status = Voyage.status(state)
			elif result.code == "chart_read":
				var site := game.treasure_site(result.item_id)
				if site != Opening.NO_CAMP:
					result.position = [site.x, site.y]
			return result
		"anchor_rest":
			var ticks := _whole(payload.get("ticks", 1), 0, World.MAX_DAYS * World.TICKS_PER_DAY, -1)
			if game.captain_id == "joao" and game._stowaway_step == Opening.STOWAWAY_NOT_STARTED:
				var until_event := (Opening.STOWAWAY_TRIGGER_DAYS - game._continuous_sea_days) * World.TICKS_PER_DAY - state.tick
				ticks = mini(ticks, until_event)
			return Commands.anchor_rest(state, ticks)
		"set_crew_watch", "assign_officer":
			var issue := Voyage.action_issue(state)
			if not issue.is_empty():
				return {"ok": false, "code": issue}
			var vessel := str(payload.get("ship_id", ""))
			if cmd_id == "set_crew_watch":
				var arranged := Fleet.set_crew_watch(state, vessel, _whole(payload.get("navigation"), 0, 100, -1),
					_whole(payload.get("lookout"), 0, 100, -1), _whole(payload.get("battle"), 0, 100, -1))
				return {"ok": arranged, "code": "watch_set" if arranged else "invalid_watch"}
			var appointed := Fleet.assign_officer(state, str(payload.get("officer_id", "")), str(payload.get("role", "")), vessel)
			return {"ok": appointed, "code": "officer_assigned" if appointed else "invalid_post"}
		"negotiate_greet": return Negotiation.greet(state, fleet_id)
		"negotiate_supply":
			var request: Variant = payload.get("supplies", payload.get("request", {"water": 20, "food": 20}))
			if not request is Dictionary:
				return {"ok": false, "code": "invalid_request"}
			if not _whole_barrels(request):
				return {"ok": false, "code": "whole_barrels"}
			var target := ship_idx if payload.has("ship_idx") else -1
			return Negotiation.trade_supply(state, fleet_id, request, target)
		"negotiate_tribute": return Negotiation.demand_tribute(state, fleet_id)
		"negotiate_battle": return Negotiation.engage_battle(state, fleet_id)
		"negotiate_withdraw": return Negotiation.withdraw(state, fleet_id)
	return {"ok": false, "code": "invalid_command"}


static func _whole_barrels(supplies: Variant) -> bool:
	if supplies is Dictionary:
		for kind: String in ["materials", "ammo"]:
			var amount: Variant = supplies.get(kind, 0)
			if Catalog.integer(amount, 0, 200_000) and int(amount) % World.SUPPLY_SCALE != 0:
				return false
	return true


static func _whole(value: Variant, minimum: int, maximum: int, fallback: int) -> int:
	return int(value) if Catalog.integer(value, minimum, maximum) else fallback


static func _ratio(value: Variant) -> float:
	return float(value) if value is float or value is int else 0.0


static func _sea_message(result: Dictionary) -> String:
	match result.code:
		"rations_set":
			return "配给已调整，粮食 %.0f%%、淡水 %.0f%%，可续航 %d 天。" % [result.endurance.food.percent,
				result.endurance.water.percent, result.endurance.days]
		"jettisoned":
			return "已抛弃 %d 单位%s。" % [result.quantity, Catalog.cargo_names[result.good_id]]
		"rested": return "已下锚休整 %d 刻。" % result.ticks
		"greeted": return "与%s交谈，得知舰队正驶往%s。" % [result.commander_name, result.target_port_name]
		"supplies_traded": return "已支付 %d 金币，补给已装船。" % result.paid
		"tribute_paid": return "收取贡金 %d 金币，海盗声望增加 %d。" % [result.tribute, result.piracy_fame_gained]
	return SEA_MESSAGES.get(result.code, "指令已执行。" if result.ok else "当前无法执行这项海上指令。")


func world_fleets_near(game: Opening, ship_pos: Vector2, radius := 18.0) -> Array[Dictionary]:
	var contacts: Array[Dictionary] = []
	if not ship_pos.is_finite() or not is_finite(radius) or radius < 0.0:
		return contacts
	var live := _session(game)
	var navigation := _fleet_navigation(game, live)
	var at := Vector2(fposmod(ship_pos.x, Catalog.WIDTH), ship_pos.y)
	var query := LiveWorld.new()
	_set_position(query, at)
	query.ai_fleets = navigation.ai_fleets.duplicate(true)
	query.officers = live.world.officers.duplicate()
	_read_reformed_commanders(game, query)
	_project_fleet_contacts(game, query)
	query.set_meta(AI.CONTACT_ORIGIN, at)
	for contact: Dictionary in AI.nearby(query, radius):
		if game.recruit_roster.is_hired(contact.commander_id):
			continue
		var report := Voyage.location_report(at, Voyage.point(contact.position))
		contacts.append(contact.merged(report).merged({"nation_name": AI.FLAG_NAMES[contact.nation], "encounterable": true}))
	return contacts
