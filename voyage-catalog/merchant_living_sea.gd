extends RefCounted
## Independent formations share the surveyed merchant lanes and campaign calendar.
const Patrol = preload("res://eastern_patrol.gd")
const Court = preload("res://court.gd")
const Battle = preload("res://naval_battle.gd")
const Catalog = preload("res://fleet_contacts_catalog.gd")
const Tracks = preload("res://data/merchant_tracks.json")
const HARBOURS := preload("res://md_harbors.gd")
const PREFIX := "merchant/living/"
const LIMIT := 24

static func initial() -> Dictionary:
	return {"fleets": {}, "bases": {}, "reinforced": {}}

static func book(board) -> Dictionary:
	return board.state.world.living

static func _name(board, row: Dictionary) -> String:
	match row.kind:
		"navy": return "%s%s" % [Court.COUNTRY_NAMES[int(row.nation)], row.station]
		"expedition": return "%s远征舰队" % Court.COUNTRY_NAMES[int(row.nation)]
		"reprisal": return "%s商会寻仇舰队" % board.label(row.owner)
		"pirate": return "%s海盗据点巡袭舰队" % board.World.region(board, int(row.zone))
	return "漂流的遇难商船"

static func _track(row: Dictionary) -> String:
	return "%d-%d" % [int(row.source), int(row.to)]

static func _launch(board, game, kind: String, owner: String, nation: int, zone: int, lane: Dictionary,
		ships: int, days: int, wait := 0) -> void:
	var fleets: Dictionary = book(board).fleets
	var start: int = int(board.state.day) + wait
	var id := "living/%s/%s/%d" % [kind, owner, start]
	if fleets.size() >= LIMIT or fleets.has(id): return
	fleets[id] = {"kind": kind, "owner": owner, "nation": nation, "zone": zone,
		"source": int(lane.source), "to": int(lane.to), "departure": start,
		"due": start + days, "ready": start + days * 2, "ships": ships,
		"arrived": false, "cleared": false}
	var notice := "%s已从%s启航，驶向%s。" % [_name(board, fleets[id]), board.Map.data[int(lane.source)].name, board.Map.data[int(lane.to)].name]
	if kind == "rescue": notice = "%s航路发现商船遇险信号，幸存者正在等待救援。" % board.World.region(board, zone)
	if kind == "reprisal": notice = "%s商会已招募舰队，将沿遇袭航路搜索劫船者。" % board.label(owner)
	board.World.flash(board, game, int(board.state.start + board.state.day), notice)

static func has_reprisal(board, owner: String) -> bool:
	return book(board).fleets.values().any(func(row): return row.kind == "reprisal" and row.owner == owner and not row.cleared)

static func reprisal(game, fleet: Dictionary) -> void:
	var b = game.merchant_board
	var id: String = fleet.id
	if b.Raids.heat(b, id) < 2 or not Tracks.data.has(_track(fleet)): return
	if has_reprisal(b, id): return
	var strength := clampi(3 + b.Raids.escort_tier(fleet) * 2 + b.Raids.heat(b, id), 4, 12)
	_launch(b, game, "reprisal", id, b.Raids.FLAGS.find(b.firms[id].flag), int(fleet.zone), fleet, strength, 9, 2)

static func next_event(board, limit: int) -> int:
	var today: int = board.state.day
	var next := mini(limit, (floori(today / 30.0) + 1) * 30)
	for row in book(board).fleets.values():
		if row.due > today and not row.cleared: next = mini(next, int(row.due))
		if row.ready > today: next = mini(next, int(row.ready))
	return next

static func pressure(board, war: Dictionary, nation: int) -> int:
	var key := "%s/%d/%d" % [board.World.Wars.key(war.a, war.c), int(war.since), nation]
	var row: Dictionary = book(board).reinforced.get(key, {})
	return int(row.get("ships", 0)) if int(row.get("end", 0)) > int(board.state.day) else 0

static func _war(board, row: Dictionary) -> Dictionary:
	var war: Dictionary = board.state.world.wars.get(row.owner.get_slice("/", 0), {})
	return war if int(war.get("since", -1)) == row.owner.get_slice("/", 1).to_int() else {}

static func advance(board, game) -> void:
	var state: Dictionary = book(board)
	var day: int = board.state.day
	for key in state.reinforced.keys():
		if int(state.reinforced[key].end) <= day: state.reinforced.erase(key)
	var ids: Array = state.fleets.keys()
	ids.sort()
	for id in ids:
		var row: Dictionary = state.fleets[id]
		if row.ready <= day or (row.kind == "expedition" and _war(board, row).is_empty()):
			if board.state.engagement.get("id") != id: state.fleets.erase(id)
			continue
		if row.arrived or row.cleared or row.due > day: continue
		row.arrived = true
		if row.kind == "expedition":
			state.reinforced[row.owner] = {"ships": row.ships, "end": day + 30}
			board.World.flash(board, game, int(board.state.start + day), "%s已在%s集结，补充了当地的战区兵力。" % [_name(board, row), board.Map.data[int(row.to)].name])
		elif row.kind == "pirate": _pirate_raid(board, game, row)
	if day > 0 and day % 30 == 0:
		_dispatch_expeditions(board, game)
		_dispatch_pirates(board, game)

static func _lanes(board, game, zone: int) -> Array:
	return board.Data.data.lanes[zone].filter(func(lane):
		return Tracks.data.has(_track(lane)) and board.Voyage._port_open(game, int(lane.source)) and board.Voyage._port_open(game, int(lane.to)))

# The trade graph is stored as spokes from one hub per region. Expedition
# fleets may use either end of the surveyed route as a departure harbour.
static func _expedition_route(board, lanes: Array, nation: int, enemy: int, owner: String) -> Dictionary:
	var occupied := {}
	for fleet in book(board).fleets.values():
		if fleet.kind == "expedition" and not fleet.cleared and fleet.departure == board.state.day:
			occupied[int(fleet.source)] = true
	var best := -1
	var routes := []
	for lane in lanes:
		var reverse := {"source": lane.to, "to": lane.source, "distance": lane.distance}
		for leg in [lane, reverse]:
			var flag := int(board.economy.port_state(int(leg.source)).owner)
			var score := 4 if flag == nation else 0 if flag == enemy else 2
			if not occupied.has(int(leg.source)): score += 1
			if score > best:
				routes.clear()
				best = score
			if score == best: routes.append(leg)
	return routes[("%s/%d" % [owner, int(board.state.day)]).hash() % routes.size()]

static func _dispatch_expeditions(board, game) -> void:
	var wars: Dictionary = board.state.world.wars
	var pairs: Array = wars.keys()
	pairs.sort()
	for pair in pairs:
		var war: Dictionary = wars[pair]
		var zone := int(war.zone)
		var lanes := _lanes(board, game, zone)
		if lanes.is_empty(): continue
		for nation in [int(war.a), int(war.c)]:
			var owner := "%s/%d/%d" % [pair, int(war.since), nation]
			if book(board).fleets.values().any(func(row): return row.kind == "expedition" and row.owner == owner and not row.cleared): continue
			var enemy := int(war.c) if nation == int(war.a) else int(war.a)
			var lane := _expedition_route(board, lanes, nation, enemy, owner)
			var commerce: int = int(board.economy.port_state(int(lane.source)).commerce) + int(board.economy.port_state(int(lane.to)).commerce)
			var war_days := int(board.state.start + board.state.day) - int(war.since)
			var ships := clampi(12 + floori(commerce / 250.0) + floori(war_days / 25.0), 15, 20)
			_launch(board, game, "expedition", owner, nation, zone, lane, ships, clampi(4 + ceili(float(lane.distance) / 12.0), 5, 18))

static func _dispatch_pirates(board, game) -> void:
	var state: Dictionary = book(board)
	var day: int = board.state.day
	var cycle := floori(day / 30.0)
	var active: Array = state.bases.values().filter(func(base): return int(base.blocked) <= day)
	if active.size() < 3:
		var zone := posmod(cycle * 5 + int(board.state.start), board.Data.data.regions.size())
		var lanes := _lanes(board, game, zone)
		if not state.bases.has(str(zone)) and not lanes.is_empty():
			var lane: Dictionary = lanes[cycle % lanes.size()]
			state.bases[str(zone)] = {"source": int(lane.source), "to": int(lane.to), "strength": 5, "blocked": 0}
			board.World.flash(board, game, int(board.state.start + day), "海盗已在%s的商船航道设立据点，往来船只开始添置护航。" % board.World.region(board, zone))
	var bases: Array = state.bases.keys()
	bases.sort()
	for key in bases:
		var row: Dictionary = state.bases[key]
		if int(row.blocked) > day or (int(key) + cycle) % 3 != 0: continue
		if board.state.world.wars.values().any(func(war): return int(war.zone) == int(key)): continue
		_launch(board, game, "pirate", key, 6, int(key), row, int(row.strength), 8)

static func _pirate_raid(board, game, row: Dictionary) -> void:
	var fleet: Dictionary = {}
	var weakest := 1000
	var ids: Array = board.state.fleets.keys()
	ids.sort()
	for id in ids:
		var candidate: Dictionary = board.state.fleets[id]
		if int(candidate.get("zone", -1)) != int(row.zone) or candidate.ready <= board.state.day or candidate.engaged: continue
		var guard_count: int = board.Raids.strength(game, candidate).guards
		var resistance := guard_count * 150 - int(candidate.freight.units)
		if resistance >= weakest: continue
		fleet = candidate
		weakest = resistance
	if fleet.is_empty(): return
	var defense: Dictionary = board.Raids.strength(game, fleet)
	var base: Dictionary = book(board).bases[row.owner]
	if int(defense.guards) * 2 >= int(row.ships):
		base.strength = maxi(3, int(base.strength) - 1)
		board.World.flash(board, game, int(board.state.start + board.state.day), "%s的护航击退了海盗，货船继续航行。" % board.label(fleet.id))
		return
	base.strength = mini(8, int(base.strength) + 1)
	var lost := mini(int(fleet.freight.units),12+int(row.ships)*2) if not fleet.paid or fleet.has("trade") else 0
	if fleet.has("trade"):
		board.Books.write_off(board,fleet,lost)
		fleet.trade.result-=40*int(row.ships)
		fleet.trade.loss+=40*int(row.ships)
	else:
		fleet.freight.units-=lost
		if fleet.freight.units==0:fleet.freight.good=-1
	board.Books.debit(board,fleet.id,40*int(row.ships),"damage")
	board.World.Growth.record_loss(board,str(fleet.id),40*int(row.ships))
	var port := int(fleet.to if not fleet.paid else fleet.source)
	var absolute: int = board.state.start + board.state.day
	game.market_rates.expire_bulletins(absolute)
	var key: String = game.market_rates.bulletin_key(port, 13)
	if not game.market_rates.bulletins.has(key) and game.market_rates.bulletins.size() < 40:
		game.market_rates.publish_bulletin(port, 13, 14 + int(row.ships), absolute + 18, "海盗袭扰，粮仓征购补足船队损耗")
	board.World.flash(board, game, int(board.state.start + board.state.day), "%s遇袭，失货 %d 箱，%s开始补充物资。" % [board.label(fleet.id), lost, board.Map.data[port].name])
	# Loaded JSON numbers may be floats. Fleet IDs always use integer region keys.
	_launch(board, game, "rescue", str(int(row.zone)), board.Raids.FLAGS.find(board.firms[fleet.id].flag), int(row.zone), row, 0, 6)

static func crisis_guard(board, zone: int) -> int:
	var base: Dictionary = book(board).bases.get(str(zone), {})
	return int(not base.is_empty() and int(base.blocked) <= int(board.state.day))

static func contact_pose(game, traffic, row: Dictionary, now: float) -> Dictionary:
	if row.cleared or now < float(row.departure) or now >= float(row.ready): return {}
	if row.kind == "expedition" and _war(game.merchant_board, row).is_empty(): return {}
	if row.kind != "rescue": return traffic._pose(row, now)
	var path: Array = Tracks.data[_track(row)]
	return {"position": traffic._point(path[floori(path.size() * 0.48)]), "heading": Vector2.DOWN}

static func ship_model(row:Dictionary,index:int) -> String:
	if row.kind == "navy":return Patrol.model(row,index)
	return "md_ship_10" if index == 0 and row.kind == "expedition" else "brigantine" if index % 3 == 0 else "caravela_latina"

static func chart_model(board,id:String) -> String:
	var row:=_find(board.state,id)
	if row.is_empty() or row.kind=="rescue":return ""
	return ship_model(row,0)

static func _find(data:Dictionary,id:String) -> Dictionary:
	if id.begins_with(Patrol.PREFIX):return Patrol.lookup(data,id)
	return data.world.living.fleets.get(id,{})

static func movements(game, traffic, now: float) -> Array[Dictionary]:
	var board = game.merchant_board
	var result: Array[Dictionary] = []
	for key in Patrol.ROSTER:
		var patrol:=Patrol.current(board.state,key)
		if patrol.is_empty():continue
		var patrol_id:String=Patrol.PREFIX+key
		var marker:=contact_pose(game,traffic,patrol,now)
		if not marker.is_empty():
			result.append(marker.merged({"id":"merchant/"+patrol_id,"name":_name(board,patrol),
				"encounterable":board.state.engagement.get("id")!=patrol_id,"rescue":false}))
	for id in book(board).fleets:
		var row: Dictionary = book(board).fleets[id]
		var pose := contact_pose(game, traffic, row, now)
		if pose.is_empty(): continue
		result.append(pose.merged({"id": "merchant/" + id, "name": _name(board, row),
			"encounterable": board.state.engagement.get("id") != id, "rescue": row.kind == "rescue"}))
	return result

static func describe(game, id: String) -> Dictionary:
	var b = game.merchant_board
	var row: Dictionary = _find(b.state,id.trim_prefix("merchant/"))
	if row.is_empty(): return {}
	var rescuable: bool = row.kind == "rescue"
	var nation := int(row.nation)
	var warning := "靠近后可救起幸存者。" if rescuable else "远征舰队，攻打将影响所属国好感。" if row.kind == "expedition" else "备战舰队，靠近后可交战。"
	if row.kind == "navy":
		warning = "本国水师，擅自开战将受本国追究。" if game.fleet_flag()==nation else "常驻水师。战果按国籍、交战状态与私掠证结算。"
	if row.kind == "expedition" and int(row.ships) >= 15:
		warning += " 附近的盟军和合作商会可派舰增援。"
	var captain := {"name":row.get("commander",_name(b,row)), "id":Patrol.PREFIX+row.owner if row.kind=="navy" else ""}
	var detail := {"name": _name(b, row), "kind": "fleet", "rescue": rescuable, "merchant": false,
		"warning": warning,
		"freight": "遇险幸存者" if rescuable else "战舰 %d 艘" % int(row.ships), "ship_count": maxi(1, int(row.ships)),
		"captain": captain, "nation_name": Court.COUNTRY_NAMES[nation] if nation in Court.COUNTRY_IDS else "无国籍",
		"commander_name": captain.name, "target_port_name": b.Map.data[int(row.source if b.state.day>=row.due else row.to)].name}
	if row.kind=="navy": detail.commander_id=captain.id
	return detail

static func _within(game, row: Dictionary, position: Vector2, fraction: float, reach: float) -> Dictionary:
	if not position.is_finite() or row.is_empty(): return {}
	var board = game.merchant_board
	var now: float = float(board.state.day) + (float(game.seville_tick) + clampf(fraction, 0.0, 1.0)) / 48.0
	var pose := contact_pose(game, board.Raids.Traffic.new(), row, now)
	if pose.is_empty(): return {}
	var delta: Vector2 = pose.position - position
	delta.x = wrapf(delta.x, -1080.0, 1080.0)
	return pose.merged({"offset": delta}) if delta.length() <= reach else {}

static func rescue(game, id: String, position: Vector2, fraction := 0.0) -> bool:
	var b = game.merchant_board
	var row: Dictionary = book(b).fleets.get(id.trim_prefix("merchant/"), {})
	if row.get("kind") != "rescue" or not game.can_contact_fleets() or _within(game, row, position, fraction, 2.5).is_empty(): return false
	row.cleared = true
	var fame: int = game.economy.grant_trade_fame(30)
	var nation := int(row.nation)
	var favor: int = game.diplomacy.adjust_merchant_standing(nation, 3) if nation in Court.COUNTRY_IDS else 0
	game.last_receipt = "已救起遇险船员。贸易声望 +%d，所属国好感 +%d。" % [fame, favor]
	b.World.flash(b, game, int(b.state.start + b.state.day), "%s航路上的遇难商船船员已获救。" % b.World.region(b, int(row.zone)))
	return true

static func _ship_id(id: String, index: int) -> String:
	return "%s/hull/%d" % [id, index]

static func _distance(first: Vector2, second: Vector2) -> float:
	var delta := second - first
	delta.x = wrapf(delta.x, -1080.0, 1080.0)
	return delta.length()


static func _theatre(position: Vector2, terrain) -> String:
	var cell := Vector2i(position.floor())
	for step in [3, 6, 9]:
		for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT,
			Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
			var sample: Vector2i = cell + direction * step
			if sample.y >= 0 and sample.y < terrain.WORLD.y and not terrain.raw_water(sample):
				return "reef_passage"
	return "open_sea"


static func _allied_flag(diplomacy, country: int, nation: int) -> bool:
	return nation in Court.COUNTRY_IDS and diplomacy.standing(nation) >= 80 and (
		nation == country or diplomacy.relation(country, nation) >= 70)


static func _opposes(board, realm, nation: int, country: int, row: Dictionary) -> bool:
	var enemy := int(row.nation)
	return enemy != nation and (row.kind == "pirate" or board.World.Wars.fighting(board, nation, enemy)
		or nation == country and realm.hostile(enemy))


static func _support(board, realm, diplomacy, country: int, row: Dictionary, position: Vector2,
		now: float, own_count: int, traffic) -> Array[Dictionary]:
	var support: Array[Dictionary] = []
	var target := mini(Battle.Battlefield.PLAYER_LIMIT, int(row.ships))
	if target < 15 or country not in Court.COUNTRY_IDS or diplomacy.pirate_flag or country == int(row.nation):
		return support
	var room := target - own_count
	var ids: Array = book(board).fleets.keys()
	ids.sort()
	for id: String in ids:
		var fleet: Dictionary = book(board).fleets[id]
		var nation := int(fleet.nation)
		if room <= 0 or fleet.kind != "expedition" or not _allied_flag(diplomacy, country, nation) or not _opposes(board, realm, nation, country, row):
			continue
		if fleet.cleared or now < float(fleet.departure) or now >= float(fleet.ready) or _war(board, fleet).is_empty():
			continue
		var pose: Dictionary = traffic._pose(fleet, now)
		if pose.is_empty() or _distance(position, pose.position) > 24.0:
			continue
		var count := mini(room, int(fleet.ships))
		support.append({"source": id, "name": _name(board, fleet), "count": count, "trade": false})
		room -= count
	if room > 0:
		var harbour := -1
		var nearest := 36.0
		for harbour_row: Dictionary in HARBOURS.HARBORS.data:
			var port := int(harbour_row.id)
			var state: Dictionary = board.economy.port_state(port)
			var nation := int(state.get("owner", -1))
			if not _allied_flag(diplomacy, country, nation) or not _opposes(board, realm, nation, country, row):
				continue
			var gap := _distance(position, HARBOURS.berth(port))
			if gap < nearest:
				harbour = port
				nearest = gap
		if harbour >= 0:
			var industry: int = board.economy.port_state(harbour).industry
			var count := mini(room, clampi(8 + floori(industry / 75.0), 9, 16))
			support.append({"source": "port/%d" % harbour, "name": "%s港防舰队" % board.Map.data[harbour].name, "count": count, "trade": false})
			room -= count
	ids = board.state.partners.keys()
	ids.sort()
	for id: String in ids:
		if room <= 0:
			break
		var convoy: Dictionary = board.state.fleets.get(id, {})
		var nation: int = board.Raids.FLAGS.find(board.firms[id].flag)
		if not convoy.has("zone") or convoy.engaged or not _allied_flag(diplomacy, country, nation) or nation == int(row.nation):
			continue
		if board.Agreement.goodwill(board,id) <= 0 or board.Raids.heat(board, id) > 0 or now < float(convoy.departure) or now >= float(convoy.ready):
			continue
		var pose: Dictionary = traffic._pose(convoy, now)
		if pose.is_empty() or _distance(position, pose.position) > 16.0:
			continue
		var count := mini(room, mini(1 + int(board.state.partners[id]), 1 + board.Raids.escort_tier(convoy)))
		support.append({"source": "company/" + id, "name": board.label(id) + "商会护航", "count": count, "trade": true})
		room -= count
	return support


static func _ally_id(source: String, index: int) -> String:
	return Battle.Battlefield.ALLIED_PREFIX + "%s/%d" % [source, index]


static func _ally_profile(source: Dictionary, index: int) -> Dictionary:
	var model := "brigantine" if source.trade or index % 3 != 0 else "caravela_latina"
	var spec := Catalog.encounter_specs(model).duplicate()
	spec.crew = maxi(14, roundi(spec.crew * 0.65))
	spec.guns = maxi(3, roundi(spec.guns * 0.65))
	spec.merge({"id": _ally_id(source.source, index), "type": model, "ammo": maxi(8, spec.guns),
		"name": "%s %d" % [source.name, index + 1], "tactics": {"combat": 15, "leadership": 74}})
	return spec


static func valid_engagement(data: Dictionary, engagement: Dictionary) -> bool:
	var row: Dictionary = _find(data,engagement.id)
	if row.is_empty() or row.kind == "rescue" or row.cleared or data.day < row.departure or data.day >= row.ready:
		return false
	if engagement.size() == 1:
		return true
	var watch: Variant = engagement.get("watch")
	return engagement.size() == 2 and (watch is float or watch is int) and watch >= 0.0 and watch <= 1.0


static func begin(game, id: String, position: Vector2, course: int, fraction: float, defense: bool) -> Battle:
	var board = game.merchant_board
	var row: Dictionary = _find(board.state,id)
	if not board.state.engagement.is_empty() or not game.can_contact_fleets(): return null
	if row.get("kind", "rescue") == "rescue" or (defense and row.kind not in ["reprisal", "pirate"]): return null
	var pose := _within(game, row, position, fraction, 1.4 if defense else 2.5)
	if pose.is_empty(): return null
	var ships: Array = []
	for index in int(row.ships):
		var model := ship_model(row,index)
		var spec := Patrol.spec(model) if row.kind=="navy" else Catalog.encounter_specs(model).duplicate()
		if index > 0:
			spec.crew = maxi(10, roundi(spec.crew * 0.6))
			spec.guns = maxi(2, roundi(spec.guns * 0.5))
		if int(row.ships) >= 15:
			spec.tactics = {"combat": 35, "leadership": 80} if index == 0 else {
				"combat": 12 + index % 5, "leadership": 68 + index % 3}
		spec.merge({"id": _ship_id(id, index), "type": model, "ammo": spec.guns,
			"name": _name(board, row) if index == 0 else "僚舰 %d" % (index + 1)})
		ships.append(spec)
	var level := 52 if row.kind == "expedition" else 40
	var profile := {"mode": "fleet", "objective": "flagship", "enemy": ships[0], "enemy_escorts": ships.slice(1),
		"player": game.campaign_flagship_profile(), "player_escorts": game.campaign_escort_profiles(),
		"equipped_weapon": game.equipped_weapon, "duel_variant": "generic", "duel_combat_level": level,
		"duel_enemy": Catalog.duel_equipment(level, level).merged({"strength": level, "fencing": level}),
		"duel_seed": id.hash(), "gold": 40 * int(row.ships), "piracy_fame": 15 + 5 * int(row.ships),
		"relative_cell": Vector2i(roundi(pose.offset.x), -roundi(pose.offset.y)), "player_course": course,
		"enemy_course": 8 if pose.heading == Vector2.ZERO else Battle.Weather.heading(pose.heading)}
	var traffic = board.Raids.Traffic.new()
	var watch := (float(game.seville_tick) + clampf(fraction, 0.0, 1.0)) / 48.0
	if ships.size() >= 8:
		var allies: Array[Dictionary] = []
		var country: int = game.fleet_flag()
		for source: Dictionary in _support(board, game.merchant_realm, game.diplomacy, country,
				row, pose.position, float(board.state.day) + watch, profile.player_escorts.size() + 1, traffic):
			for index in int(source.count):
				allies.append(_ally_profile(source, index))
		profile.allied_escorts = allies
		profile.battlefield = {"theatre": _theatre(pose.position, traffic.terrain),
			"reserve_enemy": mini(5, floori(ships.size() / 3.0)), "reserve_player": 0, "arrival_turn": 3}
	var battle := Battle.new(profile)
	board.state.engagement = {"id": id, "watch": watch}
	if row.kind == "expedition": game.diplomacy.adjust_merchant_standing(int(row.nation), -6)
	return battle

static func matches(board, saved: Dictionary, realm, diplomacy, country: int) -> bool:
	var id: String = board.state.engagement.id
	var row: Dictionary = _find(board.state,id)
	if row.is_empty():return false
	if saved.get("gold") != 40 * int(row.ships) or saved.get("piracy_fame") != 15 + 5 * int(row.ships): return false
	if saved.get("win_by_flagship") != true or not saved.get("enemy") is Dictionary or saved.enemy.get("id") != _ship_id(id, 0): return false
	if not saved.get("enemy_escorts") is Array or saved.enemy_escorts.size() != int(row.ships) - 1: return false
	for i in saved.enemy_escorts.size():
		if not saved.enemy_escorts[i] is Dictionary or saved.enemy_escorts[i].get("id") != _ship_id(id, i + 1): return false
	var field: Variant = saved.get("battlefield", {})
	if not field is Dictionary or not board._num(field.get("allied_count", 0), Battle.Battlefield.PLAYER_LIMIT - 1):
		return false
	var ally_count := int(field.get("allied_count", 0))
	var engagement: Dictionary = board.state.engagement
	if not engagement.has("watch"):
		return ally_count == 0
	if int(row.ships) < 8:
		return field.is_empty()
	var traffic = board.Raids.Traffic.new()
	var now := float(board.state.day) + float(engagement.watch)
	var pose: Dictionary = traffic._pose(row, now)
	if now < float(row.departure) or now >= float(row.ready) or pose.is_empty() or field.get("theatre") != _theatre(pose.position, traffic.terrain):
		return false
	if field.get("reserve_enemy") != mini(5, floori(int(row.ships) / 3.0)) or field.get("arrival_turn") != 3 or field.get("reserve_player") != ally_count:
		return false
	var roster: Variant = saved.get("player_escorts")
	if not roster is Array or roster.size() < ally_count or roster.size() - ally_count >= Battle.FLEET_LIMIT:
		return false
	var start: int = roster.size() - ally_count
	var expected := _support(board, realm, diplomacy, country, row, pose.position, now, start + 1, traffic)
	var index := start
	for source: Dictionary in expected:
		for slot in int(source.count):
			if index >= roster.size() or not roster[index] is Dictionary:
				return false
			var spec := _ally_profile(source, slot)
			var ship: Dictionary = roster[index]
			if ship.get("id") != spec.id or ship.get("type") != spec.type or ship.get("name") != spec.name:
				return false
			if not board._num(ship.get("crew_max"), spec.crew) or not board._num(ship.get("hull_max"), spec.hull) or ship.get("guns") != spec.guns or not board._num(ship.get("ammo"), spec.ammo):
				return false
			index += 1
	return index == roster.size()

static func settle(game) -> bool:
	var b = game.merchant_board
	var id: String = b.state.engagement.id
	var row: Dictionary = _find(b.state,id)
	if row.is_empty():return false
	var result: Dictionary = game.fleet_battle.claim_settlement(func(_settlement): return true)
	if result.is_empty(): return false
	game.apply_campaign_ship_damage(result)
	var allied_losses: Array = result.get("allied_losses", [])
	for loss: String in allied_losses:
		var source := loss.trim_prefix(Battle.Battlefield.ALLIED_PREFIX).rsplit("/", true, 1)[0]
		if source.begins_with("company/"):
			b.World.Growth.record_loss(b, source.trim_prefix("company/"), 40)
		elif source.begins_with("living/"):
			var fleet: Dictionary = book(b).fleets[source]
			if fleet.ships > 8:
				fleet.ships -= 1
				if book(b).reinforced.has(fleet.owner):
					book(b).reinforced[fleet.owner].ships = mini(int(book(b).reinforced[fleet.owner].ships), int(fleet.ships))
			else:
				fleet.cleared = true
				book(b).reinforced.erase(fleet.owner)
	b.state.engagement = {}
	game.fleet_battle = null
	if row.kind == "navy":
		Patrol.leave(b.state,row.owner,result.result=="win" and result.resolution!="enemy_escaped")
	if result.result != "win" or result.resolution == "enemy_escaped":
		row.cleared = true
		game.last_receipt = "双方舰队已脱离，未获得战利品。"
		if not allied_losses.is_empty():
			game.last_receipt += "友军损失 %d 艘。" % allied_losses.size()
		return true
	row.cleared = true
	var gold: int = game.credit_cash(int(result.gold))
	var earned:int=result.piracy_fame
	var sanction:=0
	if row.kind=="navy":
		var flag:int=game.fleet_flag()
		var licensed:bool=game.has_privateer_permit(flag)
		game.court.record_naval_victory(row.nation)
		earned=game.diplomacy.victory_fame(earned,flag,row.nation,licensed)
		if not game.merchant_realm.hostile(row.nation):
			sanction=game.diplomacy.record_victory(flag,row.nation,licensed,result.diplomacy_rolls)
			b.World.Wars.sync(game,game._bank_elapsed_days)
			if sanction==1 and game._court_rank()==0:sanction=0
			if sanction>0:
				game.court.rank=0
				if game.captain_id=="ali":game.ali.noble_rank=0
				game.court.commission.clear()
				game.court.invitation=-1
	var fame: int = game.credit_piracy_fame(earned)
	var reward := "击败%s，获得 %d 金和 %d 海盗声望。" % [_name(b, row), gold, fame]
	if row.kind=="navy":
		if sanction>0:reward+=" 本国已褫夺你的官爵。"
		if game.merchant_realm.hostile(row.nation):
			var war_credit:String=game.merchant_realm._credit("battle")
			if not war_credit.is_empty():reward+=" "+war_credit
	elif row.kind == "pirate":
		var base: Dictionary = book(b).bases[row.owner]
		base.blocked = int(b.state.day) + 120
		base.strength = 3
		reward += "海盗据点补给被切断，一百二十日内无法再派巡袭舰队。"
		if game.guild_jobs.record_pirate_victory(game._bank_elapsed_days): reward += "讨伐委托已完成。"
	elif row.kind == "expedition":
		book(b).reinforced.erase(row.owner)
		if game.merchant_realm.hostile(int(row.nation)):
			var credit: String = game.merchant_realm._credit("shipping")
			if not credit.is_empty(): reward += " " + credit
	else:
		b.state.incidents.erase(row.owner)
	if not allied_losses.is_empty():
		reward += "友军损失 %d 艘。" % allied_losses.size()
	game.last_receipt = reward
	b.World.flash(b, game, int(b.state.start + b.state.day), reward)
	return true

static func valid(board, world: Dictionary, today: int) -> bool:
	world.get_or_add("living", initial())
	var state: Variant = world.living
	if not state is Dictionary: return false
	for key in initial():
		if not state.get(key) is Dictionary: return false
	if state.fleets.size() > LIMIT or state.bases.size() > 14 or state.reinforced.size() > 56: return false
	for zone in state.bases:
		var base: Variant = state.bases[zone]
		if not board._zone(zone) or not _valid_track(board, base, int(zone)): return false
		if not board._num(base.get("strength"), 8) or int(base.strength) < 3: return false
		if not board._num(base.get("blocked"), today + 120): return false
	for id in state.fleets:
		var row: Variant = state.fleets[id]
		if not row is Dictionary or not board._num(row.get("zone"), 13) or not _valid_track(board, row, int(row.zone), row.get("kind") == "expedition"): return false
		if row.get("kind") not in ["reprisal", "pirate", "expedition", "rescue"] or not row.get("owner") is String: return false
		if not row.get("arrived") is bool or not row.get("cleared") is bool: return false
		if not board._num(row.get("nation"), 8) or not board._num(row.get("ships"), 20): return false
		for field in ["departure", "due", "ready"]:
			if not board._num(row.get(field), today + 38): return false
		if id != "living/%s/%s/%d" % [row.kind, row.owner, int(row.departure)]: return false
		if int(row.departure) > today + 2 or row.due <= row.departure or row.ready - row.due != row.due - row.departure: return false
		match row.kind:
			"pirate":
				if row.owner != str(int(row.zone)) or not state.bases.has(row.owner) or row.nation != 6 or row.ships < 3 or row.ships > 8: return false
			"rescue":
				if row.owner != str(int(row.zone)) or row.ships != 0: return false
			"reprisal":
				if not board.firms.has(row.owner) or row.nation != board.Raids.FLAGS.find(board.firms[row.owner].flag) or row.ships < 4 or row.ships > 12: return false
			"expedition":
				if not _expedition_owner(row.owner) or row.nation != row.owner.get_slice("/", 2).to_int() or row.ships < 8: return false
	for key in state.reinforced:
		var support: Variant = state.reinforced[key]
		if not key is String or not _expedition_owner(key) or not support is Dictionary: return false
		if not board._num(support.get("end"), today + 30) or not board._num(support.get("ships"), 20) or support.ships < 8: return false
	return true

static func _expedition_owner(owner: String) -> bool:
	var parts := owner.split("/")
	if parts.size() != 3 or not parts[1].is_valid_int() or not parts[2].is_valid_int(): return false
	var pair := parts[0].split(":")
	if pair.size() != 2 or not pair[0].is_valid_int() or not pair[1].is_valid_int(): return false
	var a := int(pair[0])
	var c := int(pair[1])
	return a in Court.COUNTRY_IDS and c in Court.COUNTRY_IDS and a < c and int(parts[1]) >= 0 and int(parts[2]) in [a, c]

static func _valid_track(board, row: Variant, zone: int, allow_reverse := false) -> bool:
	return row is Dictionary and board._num(row.get("source"), board.Map.data.size() - 1) \
		and board._num(row.get("to"), board.Map.data.size() - 1) and board.region(int(row.source)) == zone \
		and (Tracks.data.has(_track(row)) or (allow_reverse and Tracks.data.has("%d-%d" % [int(row.to), int(row.source)])))
