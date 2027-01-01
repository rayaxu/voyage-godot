extends RefCounted

const DeckDuties := preload("res://deck_duties.gd")
const Battery := preload("res://fleet_shipyard.gd")
const VoyageMusic := preload("res://voyage_music.gd")

# Fleet mode supports escorts and selectable targets; the flagship mode retains
# the established encounter rules. Damage and enemy steering are shared rules.
const WIDTH := 32
const HEIGHT := 31
const DIRECTIONS := {
	"move_north": Vector2i(0, -1), "move_northeast": Vector2i(1, -1),
	"move_east": Vector2i(1, 0), "move_south": Vector2i(0, 1),
	"move_southwest": Vector2i(-1, 1), "move_west": Vector2i(-1, 0),
}
const MOVE_LABELS := {
	"move_north": "向北", "move_northeast": "向东北", "move_east": "向东南",
	"move_south": "向南", "move_southwest": "向西南", "move_west": "向西北",
}
const FIRE_RANGE := 3
const BOARD_RANGE := 1
const MAX_TRACKED := 10000
const SHIP_STORES := ["water_tenths", "food_tenths", "materials_tenths"]
const FLEET_LIMIT := 10
const MAX_PIRACY_FAME := 50000
const Duel = preload("res://joao_yard_duel.gd")
const Battlefield := preload("res://naval_battle_field.gd")

var _player: Dictionary
var _enemy: Dictionary
var _turn := 1
var _result := ""
var _log := "两舰已经列阵。"
var _choose_heading := false
var _heading := "move_north"
var _challenge := false
var _duel: Duel
var _duel_seed: int
var _duel_score := 100
var _weapon := ""
var _resolution := ""
var _fleet_mode := false
var _field: Battlefield
var _player_escorts: Array[Dictionary] = []
var _enemy_escorts: Array[Dictionary] = []
var _active_ship := 0
var _enemy_leads := false
var _follow_up := false
var _duel_variant := "hayreddin"
var _duel_attributes := {}
var _duel_enemy := {}
var _duel_rules := {}
var _win_by_flagship := false
var _piracy_fame := 0
var _gold := 0
var _loot_item := 255
var _settlement_claimed := false
var _battle_clock := -1
var turn_log := preload("res://naval_turn_log.gd").new()
# In a standard encounter the flagship closes our side. A directly ordered
# escort acts once before that, and is never sent out again on delegation.
var _ordered_escorts: Array[int] = []
var _sunset_clock := -1
var _clock_per_turn := 1
var _combat_experience := 0
var _attack_awards: Array[int] = []
var _opponent_level := 0
var _settlement_power := 0


func _init(profile: Dictionary = {}) -> void:
	_duel_seed = int(profile.duel_seed) if profile.has("duel_seed") else randi()
	_fleet_mode = profile.get("mode") == "fleet"
	var flagship: Dictionary = profile.get("player", {})
	_player = _ship_profile(flagship, Vector2i(7, 9), 100, 3, 0, 0, 3)
	var enemy_guns := 0 if _fleet_mode else 50
	var enemy_ammo := 0 if _fleet_mode else 16
	_enemy = _ship_profile(profile.get("enemy", {}), Vector2i(4, 5), 60, 320, enemy_guns, enemy_ammo, 3)
	_weapon = str(profile.get("equipped_weapon", ""))
	_duel_attributes = _validated_duel_attributes(profile.get("duel_attributes", {}))
	_duel_attributes.merge(_validated_duel_attributes(flagship.get("duel_attributes", {})), true)
	if profile.get("sunset_enabled", false):
		_battle_clock = clampi(int(profile.get("start_clock", 12)), 0, 47)
		_sunset_clock = clampi(int(profile.get("sunset_clock", 43)), 1, 47)
		_clock_per_turn = clampi(int(profile.get("clock_per_turn", 1)), 1, 12)
	if _fleet_mode:
		_duel_variant = str(profile.get("duel_variant", ""))
		if _duel_variant not in ["", "antonio", "catalina", "rudolf", "hayreddin", "generic"]:
			_duel_variant = ""
		_duel_enemy = _validated_duel_attributes(profile.get("duel_enemy", {}))
		_duel_rules = _validated_duel_rules(profile.get("duel_rules", {}))
		_win_by_flagship = profile.get("objective") == "flagship"
		_piracy_fame = clampi(int(profile.get("piracy_fame", 0)), 0, MAX_PIRACY_FAME)
		_gold = clampi(int(profile.get("gold", 0)), 0, 100000000)
		_loot_item=int(profile.get("loot_item",255))
		if _player.cell == _enemy.cell:
			_enemy.cell = Vector2i(4, 5) if _player.cell != Vector2i(4, 5) else Vector2i(7, 9)
		var occupied := {Vector2i(_player.cell): true, Vector2i(_enemy.cell): true}
		_player_escorts = _escort_profiles(profile.get("player_escorts", []), true, occupied)
		var field_config: Variant = profile.get("battlefield")
		var expanded: bool = field_config is Dictionary and field_config.get("theatre") in Battlefield.THEATRES
		var enemy_limit := Battlefield.ENEMY_LIMIT if expanded else FLEET_LIMIT
		_enemy_escorts = _escort_profiles(profile.get("enemy_escorts", []), false, occupied, enemy_limit)
		_log = "双方舰队已列阵。"
		if expanded:
			var pre_aid_count := _player_escorts.size()
			var aid_slots := Battlefield.PLAYER_LIMIT - pre_aid_count - 1
			var aid_sources: Array = profile.get("allied_escorts", []).slice(0, aid_slots)
			_player_escorts.append_array(_escort_profiles(aid_sources, true, occupied, aid_slots + 1))
			var allies := _player_escorts.size() - pre_aid_count
			var config: Dictionary = field_config.duplicate()
			config.allied_count = allies
			config.reserve_player = int(config.get("reserve_player", 0)) + allies
			_field = Battlefield.new(config, _player_escorts.size() + 1, _enemy_escorts.size() + 1)
			_field.deploy(_fleet(true), true)
			_field.deploy(_fleet(false), false)
			_log = "%s，双方舰队已列阵。" % Battlefield.THEATRES[_field.theatre]
			if allies > 0:
				_log += " %d 艘友军将于第 %d 轮入阵。" % [allies, _field.arrival_turn]
	var default_level := 32 if _duel_variant == "hayreddin" else 16 if _duel_variant == "rudolf" else 0
	_opponent_level = clampi(int(profile.get("duel_combat_level", default_level)), 0, 100)
	_settlement_power = clampi(int(profile.get("settlement_power", _enemy_hull_total())), 0, MAX_TRACKED)
	_deploy(profile)
	# The pursuer at Seville takes the first activation. With one ship
	# defending, each player menu is between the enemy flagship and its
	# escorts. Other encounters keep their existing order.
	if _field==null and _fleet_mode and _player_escorts.is_empty() and profile.get("berth_interception",false) and int(profile.get("world_slot",-1))==18:
		_enemy_leads=true
		_heading=DIRECTIONS.keys()[_station(_player).face]
		_enemy_slice(0,1)
		_update_result()
	if _field != null:
		for ship: Dictionary in _fleet(true):
			_station(ship).face = 2
		for ship: Dictionary in _fleet(false):
			_station(ship).face = 5


func _ship_profile(data: Dictionary, fallback: Vector2i, hull: int, crew: int, guns: int, ammo: int, movement: int) -> Dictionary:
	var position := fallback
	var raw: Variant = data.get("cell")
	if raw is Vector2i:
		position = raw
	elif raw is Array and raw.size() == 2 and _valid_integer(raw[0], 0, WIDTH - 1) and _valid_integer(raw[1], 0, HEIGHT - 1):
		position = Vector2i(int(raw[0]), int(raw[1]))
	var starting_hull := clampi(int(data.get("hull", hull)), 1, MAX_TRACKED)
	var hands := clampi(int(data.get("crew", crew)), 1, MAX_TRACKED)
	var ship := {
		"cell": position if _on_board(position) else fallback,
		"hull": starting_hull, "hull_max": clampi(int(data.get("hull_max", starting_hull)), starting_hull, MAX_TRACKED),
		"crew": hands, "crew_max": clampi(int(data.get("crew_max", hands)), hands, MAX_TRACKED),
		"guns": clampi(int(data.get("guns", guns)), 0, MAX_TRACKED),
		"ammo": clampi(int(data.get("ammo", ammo)), 0, MAX_TRACKED),
		"movement": clampi(int(data.get("movement", movement)), 1, 3),
		"id": str(data.get("id", "")), "name": str(data.get("name", "")), "type": str(data.get("type", "")),
		"cargo": _ship_cargo(data.get("cargo", {})),
		"gun_kind": str(data.get("gun_kind", "")),
	}
	if data.get("commander") is String and not data.commander.is_empty():
		ship.commander = data.commander
	for field in SHIP_STORES:
		if data.has(field) and _valid_store(field, data[field]):
			ship[field] = int(data[field])
	return ship


static func _valid_store(field: String, value: Variant) -> bool:
	return _valid_integer(value, 0, 65535) and (field != "materials_tenths" or int(value) % 10 == 0)


static func _ship_cargo(raw: Variant) -> Dictionary:
	var cargo := {}
	if raw is Dictionary:
		for key: Variant in raw:
			if (key is int or key is String) and _valid_integer(raw[key], 1, MAX_TRACKED):
				cargo[str(key)] = int(raw[key])
	return cargo


func _validated_duel_attributes(raw: Variant) -> Dictionary:
	var attributes := {}
	if raw is Dictionary:
		for field in ["strength", "fencing", "weapon", "family", "armor"]:
			if _valid_integer(raw.get(field), 0, 255):
				attributes[field] = int(raw[field])
	return attributes


func _validated_duel_rules(raw: Variant) -> Dictionary:
	var rules := {}
	if raw is Dictionary:
		for field in ["player_defends_first", "draw_at_limit"]:
			if raw.get(field) is bool:
				rules[field] = raw[field]
	return rules


func _escort_profiles(raw: Array, friendly: bool, occupied: Dictionary, fleet_limit := FLEET_LIMIT) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for index in mini(raw.size(), fleet_limit - 1):
		if not raw[index] is Dictionary:
			continue
		var wing_start := Vector2i(2, 8) if friendly else Vector2i(2, 3)
		var fallback := wing_start + Vector2i(index, 0)
		var ship := _ship_profile(raw[index], fallback, 50, 20, 0, 0, 2)
		if occupied.has(ship.cell):
			for offset in WIDTH:
				var candidate := Vector2i((fallback.x + offset) % WIDTH, fallback.y)
				if not occupied.has(candidate):
					ship.cell = candidate
					break
		if not occupied.has(ship.cell):
			occupied[ship.cell] = true
			result.append(ship)
	return result


func snapshot() -> Dictionary:
	var state := {
		"player": _player.duplicate(true), "enemy": _enemy.duplicate(true), "turn": _turn,
		"player_fleet": _fleet(true).duplicate(true), "enemy_fleet": _fleet(false).duplicate(true),
		"fleet_mode": _fleet_mode, "active_ship": _active_ship,
		"distance": _distance(_player.cell, _enemy.cell), "result": _result,
		"log": _log, "actions": actions(), "choose_heading": _choose_heading,
		"heading": _heading, "challenge": _challenge, "duel": _duel.snapshot() if _duel != null else {},
		"resolution": _resolution,
		"battle_clock": _battle_clock, "sunset_clock": _sunset_clock,
	}
	# Headings share the formation's order (friendly, then hostile).
	# Keep visual data separate from the persisted ship records.
	if not _combatants.is_empty():
		state.courses = _combatants.map(func(post): return int(post.face))
	if _enemy_leads:
		state.pursuit_helm=true
		state.follow_up=_follow_up
		state.gun_range=_fire_range(_fleet(true)[_active_ship])
	if _field != null:
		state.battlefield = _field.save_state()
		state.battlefield.title = Battlefield.THEATRES[_field.theatre]
		state.battlefield.reefs = _field.reefs()
		for friendly in [true, false]:
			var ships: Array = state.player_fleet if friendly else state.enemy_fleet
			for index in ships.size():
				ships[index].reserve = not _field.underway(index, ships.size(), friendly, _turn)
				if friendly and index > 0:
					ships[index].wing = _field.wing(index)
					ships[index].allied = index >= _field.owned_count
	return state


func _fleet(friendly: bool) -> Array[Dictionary]:
	var ships: Array[Dictionary] = [_player if friendly else _enemy]
	ships.append_array(_player_escorts if friendly else _enemy_escorts)
	return ships


func _alive(ship: Dictionary) -> bool:
	return ship.hull > 0 and ship.crew > 0 and not ship.get("escaped",false)


func _occupied_except(ship: Dictionary) -> Dictionary:
	var occupied := {}
	for other: Dictionary in _fleet(true) + _fleet(false):
		# Wrecks block neither maneuvering nor boardable adjacent prizes.
		if other.hull > 0 and (_field == null or other.crew > 0) and other.cell != ship.cell and not other.get("escaped", false):
			occupied[other.cell] = true
	if _field != null:
		for cell: Vector2i in _field.reefs():
			occupied[cell] = true
	return occupied


func _underway(index: int, size: int, friendly: bool) -> bool:
	return _field == null or _field.underway(index, size, friendly, _turn)


func _direct(index: int) -> bool:
	return _field == null or _field.orders[_field.wing(index)] == "direct"


func actions() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	if not _result.is_empty():
		return options
	if _duel != null:
		var cards: Array = _duel.snapshot().cards
		for index in cards.size():
			options.append({"id": "card_%d" % index, "label": "%s %d" % [cards[index].action, cards[index].value]})
		return options
	if _challenge:
		return [{"id": "accept_challenge", "label": "接受敌方提督的挑战"}, {"id": "decline_challenge", "label": "拒绝挑战"}]
	if _choose_heading:
		if _enemy_leads:
			for side in [-1,1]:
				var heading:String=DIRECTIONS.keys()[posmod(int(_station(_fleet(true)[_active_ship]).face)+side,6)]
				options.append({"id":"head_"+heading,"label":"舰艏"+MOVE_LABELS[heading]})
			options.append({"id":"cancel_pivot","label":"取消转向","chart_only":true})
			return options
		for action_id: String in DIRECTIONS:
			options.append({"id": "head_" + action_id, "label": "舰艏" + MOVE_LABELS[action_id]})
		return options
	if _fleet_mode:
		return _fleet_actions()
	_add_movement_orders(options, _player, {_enemy.cell: true})
	var range_to_enemy := _distance(_player.cell, _enemy.cell)
	if range_to_enemy <= _fire_range(_player) and _player.ammo > 0 and _player.guns > 0:
		options.append({"id": "fire", "label": "炮击旗舰"})
	if range_to_enemy == BOARD_RANGE:
		options.append({"id": "board", "label": "接舷夺旗"})
	if _at_edge(_player.cell):
		options.append({"id": "retreat", "label": "撤出战场"})
	options.append({"id": "hold", "label": "原地待命"})
	return options


func _broadside(ship: Dictionary, cell: Vector2i, target: Vector2i, face: int) -> bool:
	if ship.ammo <= 0 or ship.guns <= 0: return false
	if _enemy_leads: return Tactics.in_arc(cell, target, face, _fire_range(ship))
	return _distance(cell, target) <= _fire_range(ship)


# A preview cannot consume a turn, change the crew, or advance the RNG.
func _after_move_targets(ship: Dictionary, hostile: Array, cell: Vector2i, face: int) -> Dictionary:
	var targets := {}
	for index in hostile.size():
		var target: Dictionary = hostile[index]
		if not _alive(target) or not _underway(index, hostile.size(), false): continue
		if _distance(cell, target.cell) == BOARD_RANGE:
			targets[target.cell] = "board"
		elif _broadside(ship, cell, target.cell, face):
			targets[target.cell] = "fire"
	return targets


func _fleet_actions() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var friendly := _fleet(true)
	var hostile := _fleet(false)
	var ship: Dictionary = friendly[_active_ship]
	for index in friendly.size():
		if not _follow_up and index != _active_ship and index not in _ordered_escorts and _alive(friendly[index]) and _underway(index, friendly.size(), true) and _direct(index):
			options.append({"id": "ship_%d" % index, "label": "指挥" + _ship_name(friendly[index], index)})
	if _field != null:
		options.append_array(_wing_orders(friendly))
		if _active_ship in _field.spent or not _direct(_active_ship):
			if _at_edge(_player.cell):
				options.append({"id": "retreat", "label": "撤出战场"})
			return options
	if _enemy_leads:
		if not _follow_up:
			var helm:=Tactics.new()
			var routes:=helm.plot_helm(_unit(ship),_wind,_force,_occupied_except(ship))
			options.append({"id":"move_pivot","label":"原地转向","cell":ship.cell})
			for cell:Vector2i in routes:
				var path: Array = routes[cell]
				options.append({"id":"move_plot_%d"%Tactics.key(cell),"label":"驶向选定海格",
					"cell":cell, "path":path, "turning":helm.turning,
					"preview":_after_move_targets(ship, hostile, cell, path.back())})
	else:
		_add_movement_orders(options, ship, _occupied_except(ship))
	for index in hostile.size():
		var target: Dictionary = hostile[index]
		if not _alive(target) or not _underway(index, hostile.size(), false):
			continue
		var gap := _distance(ship.cell, target.cell)
		var name := _ship_name(target, index)
		if _broadside(ship, ship.cell, target.cell, _station(ship).get("face", 0)):
			options.append({"id": "fire_%d" % index, "label": "炮击" + name})
		if gap == BOARD_RANGE:
			options.append({"id": "board_%d" % index, "label": "接舷" + name})
			if index == 0 and _active_ship == 0 and not _duel_variant.is_empty():
				options.append({"id": "challenge_flagship", "label": "向敌方提督挑战"})
	if _active_ship == 0 and _at_edge(_player.cell) and not _follow_up:
		options.append({"id": "retreat", "label": "撤出战场"})
	options.append({"id": "hold", "label": "结束行动" if _follow_up else ("本舰待命" if _field != null else "原地待命")})
	return options


func _add_movement_orders(options: Array[Dictionary], ship: Dictionary, blockers: Dictionary) -> void:
	for action_id: String in DIRECTIONS:
		var face := DIRECTIONS.keys().find(action_id)
		var cell: Vector2i = ship.cell
		var route: Array[Vector2i] = []
		for step in int(ship.movement):
			cell = Tactics.step(cell, face)
			if not _on_board(cell) or blockers.has(cell):
				break
			route.append(cell)
		if route.is_empty():
			continue
		var path := []
		path.resize(route.size())
		path.fill(face)
		options.append({"id": action_id, "label": MOVE_LABELS[action_id], "cell": route.back(), "path": path})
		for index in route.size() - 1:
			options.append({"id": "%s_%d" % [action_id, index + 1], "path": path.slice(0, index + 1),
				"label": MOVE_LABELS[action_id], "cell": route[index], "chart_only": true})
	# Keep the six straight orders and their existing IDs. For short tactical
	# moves (one to three hexes), also allow each legal bend. Paths with the
	# same endpoint remain distinct, so the chosen side of a reef is honoured.
	if ship.movement > 1:
		_bends(options, blockers, int(ship.movement), [ship.cell], [], "")


func _bends(options: Array[Dictionary], blockers: Dictionary, budget: int, visited: Array, path: Array, code: String) -> void:
	if path.size() == budget: return
	for face in 6:
		var next := Tactics.step(visited.back(), face)
		if not _on_board(next) or blockers.has(next) or next in visited: continue
		var legs := path + [face]
		var key := code + str(face)
		if legs.size() > 1 and legs.count(face) != legs.size():
			options.append({"id": "move_via_" + key, "label": "按航线前进", "cell": next,
				"path": legs, "chart_only": true})
		if legs.size() < budget:
			_bends(options, blockers, budget, visited + [next], legs, key)


func _wing_orders(friendly: Array[Dictionary]) -> Array[Dictionary]:
	var orders: Array[Dictionary] = [{"id": "end_round", "label": "结束本轮 · 执行委任"}]
	for wing in range(1, _field.orders.size()):
		var deployed := false
		for index in range(1, friendly.size()):
			if _field.wing(index) == wing and _alive(friendly[index]) and (_underway(index, friendly.size(), true) or wing == 3):
				deployed = true
				break
		if not deployed:
			continue
		for order: String in Battlefield.ORDERS:
			if _field.orders[wing] != order:
				orders.append({"id": "wing_%d_%s" % [wing, order], "label": Battlefield.WINGS[wing] + " · " + Battlefield.ORDERS[order]})
	return orders


func _ship_name(ship: Dictionary, index: int) -> String:
	return str(ship.name) if not str(ship.name).is_empty() else ("旗舰" if index == 0 else "%d号舰" % [index + 1])


func act(action_id: String) -> bool:
	var chosen: Dictionary = {}
	for option: Dictionary in actions():
		if option.id == action_id:
			chosen = option
			break
	if chosen.is_empty():
		return false
	if _duel != null:
		_choose_duel_card(int(action_id.get_slice("_", 1)))
		return true
	if _choose_heading:
		if action_id=="cancel_pivot":
			_choose_heading=false
			_log="取消转向。"
			return true
		_heading = action_id.trim_prefix("head_")
		_station(_fleet(true)[_active_ship]).face = DIRECTIONS.keys().find(_heading)
		_choose_heading = false
		if _enemy_leads:
			_station(_fleet(true)[_active_ship]).momentum=0
			_after_maneuver()
			return true
		_log = "%s调整航向。" % _ship_name(_fleet(true)[_active_ship], _active_ship) if _fleet_mode else "你的旗舰调整航向。"
		_finish_turn()
		return true
	if _field != null and action_id == "end_round":
		_finish_field_round()
		return true
	if _field != null and action_id.begins_with("wing_"):
		var wing := int(action_id.get_slice("_", 1))
		var order := action_id.get_slice("_", 2)
		_field.orders[wing] = order
		_log = "%s改为%s。" % [Battlefield.WINGS[wing], Battlefield.ORDERS[order]]
		if not _direct(_active_ship):
			_active_ship = 0
		return true
	if _fleet_mode and (action_id.begins_with("ship_") or action_id.begins_with("fire_") or action_id.begins_with("board_")):
		return _act_on_ship(action_id)
	match action_id:
		"accept_challenge", "challenge_flagship":
			_challenge = false
			_duel_seed = (_duel_seed * 0x41c64e6d + 0x3039) & 0xffffffff
			var attributes := _duel_attributes.duplicate()
			attributes.equipped_weapon = _weapon
			_duel = Duel.new(_duel_seed, attributes, _duel_variant, _duel_score, _duel_enemy, _duel_rules)
			return true
		"decline_challenge":
			_challenge = false
			_board(_enemy, _player)
			_log = "你拒绝了单挑，敌方水手发起接舷战。"
			_update_result()
			if _result.is_empty(): _tick_sunset()
			return true
		"fire":
			_fire(_player, _enemy)
			_award_attack_experience(_enemy)
			_log = "旗舰开炮，敌舰受损。"
		"board":
			_board(_player, _enemy)
			_award_attack_experience(_enemy)
			_log = "水手登上敌舰，双方在甲板上争夺旗舰。"
		"retreat":
			_result = "retreat"
			if _fleet_mode: _resolution = "escaped"
			_log = "旗舰已离开战场。"
			return true
		"hold":
			_log = "%s保持原位。" % _ship_name(_fleet(true)[_active_ship], _active_ship) if _fleet_mode else "你的旗舰保持原位。"
		_:
			if _enemy_leads:
				if action_id=="move_pivot":
					_choose_heading=true
					_log="选择转向，左右各一格。"
				else:
					var moving_ship := _fleet(true)[_active_ship]
					var actor:=_station(moving_ship)
					for face:int in chosen.path:
						actor.momentum=0 if face!=actor.face else mini(100,actor.momentum+int(chosen.turning))
						actor.face=face
					var origin: Vector2i = moving_ship.cell
					moving_ship.cell=chosen.cell
					turn_log.sail(moving_ship, origin, chosen.path)
					_heading=DIRECTIONS.keys()[actor.face]
					_dice.advance(Damage.STEP_DRAWS*chosen.path.size())
					_after_maneuver()
				return true
			var ship := _fleet(true)[_active_ship]
			var old_cell: Vector2i = ship.cell
			ship.cell = chosen.cell
			_station(ship).face = chosen.path.back()
			turn_log.sail(ship, old_cell, chosen.path)
			_choose_heading = true
			var name := _ship_name(ship, _active_ship)
			_log = "%s%s机动。选择舰艏朝向。" % [name, chosen.label]
			return true
	_finish_turn()
	return true


# MD: a change of course may put a ship in the broadside arc, or
# alongside a target. Only one attack is permitted after a maneuver.
func _after_maneuver()->void:
	_follow_up=true
	if _fleet_actions().any(func(a):return a.id.begins_with("fire_") or a.id.begins_with("board_")):
		_log="舰船已就位。可进攻或结束行动。"
	else:
		_log="转舵完毕。"
		_finish_turn()

func _act_on_ship(action_id: String) -> bool:
	var command := action_id.get_slice("_", 0)
	var index := int(action_id.get_slice("_", 1))
	if command == "ship":
		_active_ship = index
		return true
	var player := _fleet(true)[_active_ship]
	var enemy := _fleet(false)[index]
	if command == "fire":
		_fire(player, enemy)
		_log = "%s开炮，%s受损。" % [_ship_name(player, _active_ship), _ship_name(enemy, index)]
	else:
		_board(player, enemy)
		_log = "%s的船员登上%s。" % [_ship_name(player, _active_ship), _ship_name(enemy, index)]
	if _enemy_leads:
		_dice.advance(Damage.salvo_end(player.cell,enemy.cell) if command=="fire" else Damage.BOARD_END)
	_award_fleet_attack(player, enemy)
	_finish_turn()
	return true


func _award_fleet_attack(player: Dictionary, enemy: Dictionary) -> void:
	if is_same(player, _player):
		_award_attack_experience(enemy)
	elif not player.id.is_empty() and not player.id.begins_with(Battlefield.ALLIED_PREFIX):
		if not _escort_awards.has(player.id):
			_escort_awards[player.id] = []
		_escort_awards[player.id].append(20 if _alive(enemy) else mini(65535, 20 * int(enemy.hull_max)))


func _finish_turn() -> void:
	_follow_up=false
	_update_result()
	if _field != null:
		_field.spent.append(_active_ship)
		if not _alive(_fleet(true)[_active_ship]):
			_active_ship = 0
		return
	if _fleet_mode and _active_ship != 0:
		_ordered_escorts.append(_active_ship)
		_active_ship = 0
		if _result.is_empty():
			_log += " 旗舰听令。"
		return
	if _fleet_mode and not _player_escorts.is_empty() and _result.is_empty():
		_assist_flagship()
	_ordered_escorts.clear()
	if _result.is_empty() and _enemy_leads:
		_enemy_slice(1)
		_update_result()
	if _result.is_empty():
		_turn = mini(_turn + 1, MAX_TRACKED)
		if _tick_sunset(): return
		if _fleet_mode:
			_enemy_fleet_turn()
		else:
			_enemy_turn()
		_update_result()
	if _fleet_mode and not _alive(_fleet(true)[_active_ship]):
		_active_ship = 0


func _can_assist(_ship: Dictionary) -> bool:
	return true


func _assist_flagship() -> void:
	var reports: Array[String] = []
	var hostiles := _fleet(false)
	for index in _player_escorts.size():
		var ship := _player_escorts[index]
		if index + 1 in _ordered_escorts or not _alive(ship) or not _can_assist(ship):
			continue
		_automated_order(ship, hostiles, true, false, reports)
		_update_result()
		if not _result.is_empty(): return
	if not reports.is_empty(): _log += " " + _round_report(reports)


func _finish_field_round() -> void:
	var reports: Array[String] = []
	var friendly := _fleet(true)
	var hostile := _fleet(false)
	for index in range(1, friendly.size()):
		if _field.orders[_field.wing(index)] == "direct" or index in _field.spent or not _underway(index, friendly.size(), true) or not _alive(friendly[index]):
			continue
		_automated_order(friendly[index], hostile, true, _field.orders[_field.wing(index)] == "screen", reports)
		_update_result()
		if not _result.is_empty():
			_log = _round_report(reports)
			return
	for index in hostile.size():
		if not _underway(index, hostile.size(), false) or not _alive(hostile[index]):
			continue
		_automated_order(hostile[index], friendly, false, false, reports)
		_update_result()
		if not _result.is_empty() or _challenge:
			break
	_log = _round_report(reports)
	if not _alive(friendly[_active_ship]):
		_active_ship = 0
	if not _result.is_empty():
		return
	_field.spent.clear()
	_turn = mini(_turn + 1, MAX_TRACKED)
	if _tick_sunset():
		return
	if _turn == _field.arrival_turn:
		if _field.reserve_player > 0:
			_log += " 我方增援入阵。"
		if _field.reserve_enemy > 0:
			_log += " 敌方增援入阵。"


func _round_report(reports: Array[String]) -> String:
	if reports.is_empty():
		return "双方舰队调整阵位。"
	if reports.size() <= 3:
		return " ".join(reports)
	return "%s 本轮共发生 %d 次交锋。" % [" ".join(reports.slice(-2)), reports.size()]


func _automated_order(ship: Dictionary, foes: Array[Dictionary], friendly: bool, screen: bool, reports: Array[String]) -> void:
	var target: Dictionary = {}
	var nearest := WIDTH + HEIGHT
	var target_index := 0
	var reach := _fire_range(ship) if ship.guns > 0 and ship.ammo > 0 else 1
	for index in foes.size():
		if not _alive(foes[index]) or not _underway(index, foes.size(), not friendly):
			continue
		if screen and _distance(_player.cell, foes[index].cell) > 4:
			continue
		var gap := _distance(ship.cell, foes[index].cell)
		if gap < nearest:
			nearest = gap
			target = foes[index]
			target_index = index
	var label := ("我方" if friendly else "敌方") + _ship_name(ship, _fleet(friendly).find(ship))
	if not target.is_empty() and nearest <= reach:
		if nearest == 1 and not friendly and is_same(ship, _enemy) and target_index == 0 and not _duel_variant.is_empty():
			_challenge = true
			turn_log.action("challenge", ship, target)
			reports.append("敌方提督提出单挑。")
		elif nearest == 1:
			_board(ship, target)
			reports.append(label + "接舷。")
			if friendly:
				_award_fleet_attack(ship, target)
		else:
			_fire(ship, target)
			reports.append(label + "开炮。")
			if friendly:
				_award_fleet_attack(ship, target)
		return
	var origin: Vector2i = ship.cell
	var path: Array = []
	if not target.is_empty():
		ship.cell = Battlefield.route(ship.cell, target.cell, ship.movement, reach, _occupied_except(ship), path)
	elif screen:
		ship.cell = Battlefield.route(ship.cell, _player.cell, ship.movement, 2, _occupied_except(ship), path)
	if not path.is_empty():
		_station(ship).face = path.back()
		turn_log.sail(ship, origin, path)
	else:
		turn_log.action("wait", ship)


func _tick_sunset() -> bool:
	if _sunset_clock < 0:
		return false
	_battle_clock = mini(47, _battle_clock + _clock_per_turn)
	if _battle_clock < _sunset_clock:
		return false
	_duel = null
	_challenge = false
	_choose_heading = false
	_result = "draw"
	_resolution = "sunset"
	_log = "日落后中止交战，双方舰队脱离。"
	return true


func _update_result() -> void:
	if not _result.is_empty():
		return
	var enemy_defeated := not _alive(_enemy)
	if _field != null and not _win_by_flagship:
		enemy_defeated = not _fleet(false).any(_alive)
	var outcome := Tactics.outcome(int(not _alive(_player)), int(enemy_defeated), 0, false)
	if outcome==5:
		_result = "loss"
		if _fleet_mode: _resolution = "flagship_sunk" if _player.hull <= 0 else "flagship_boarded"
	elif outcome==4:
		_result = "win"
		if _fleet_mode: _resolution = "surrender" if _win_by_flagship else "fleet_defeated"


func _choose_duel_card(card: int) -> void:
	_duel.choose(card)
	var state: Dictionary = _duel.snapshot()
	if state.result.is_empty():
		return
	_duel = null
	var points := 10 * mini(_opponent_level * _opponent_level, 1000) if state.result == "win" else 6 * _opponent_level
	_combat_experience = mini(65535, _combat_experience + points)
	match state.result:
		"win":
			_result = "win"
			_resolution = "surrender"
			_log = "敌方提督落败，其旗舰停止抵抗。"
		"loss":
			_result = "loss"
			_resolution = "duel_loss"
			_log = "你的指挥官在决斗中落败。"
		"draw":
			_duel_score = state.joao_score
			_log = "单挑未分胜负，两艘旗舰仍在对峙。"
	_update_result()
	if _result.is_empty(): _tick_sunset()


func _enemy_turn() -> void:
	var gap := _distance(_enemy.cell, _player.cell)
	if gap <= BOARD_RANGE:
		_offer_challenge()
	elif gap <= _fire_range(_enemy) and _enemy.ammo > 0 and _enemy.guns > 0:
		_fire(_enemy, _player)
		_log += " 敌方旗舰还击。"
	else:
		var best: Vector2i = _enemy.cell
		var heading := -1
		for direction: Vector2i in DIRECTIONS.values():
			var candidate := _sail(_enemy.cell, direction, _enemy.movement, _player.cell)
			if _distance(candidate, _player.cell) < _distance(best, _player.cell):
				best = candidate
				heading = DIRECTIONS.values().find(direction)
		if _enemy.cell != best:
			var origin: Vector2i = _enemy.cell
			_enemy.cell = best
			turn_log.straight(_enemy, origin, heading)
			_log += " 敌舰改变了阵位。"
		if _distance(_enemy.cell, _player.cell) <= BOARD_RANGE:
			_offer_challenge()


# Per-ship battle values are separate from prize/cargo dictionaries.
const Tactics := preload("res://jp_battle_ai.gd")
const Damage := preload("res://jp_battle_damage.gd")
const Form := preload("res://jp_battle_formation.gd")
const Weather := preload("res://sailing_weather.gd")
const LIMITS := {"face":5,"mode":255,"momentum":100,"level":100,"skill":100,
	"rudder":100,"speed":100,"combat":100,"leadership":100,"sword":100,
	"gunner":1,"troops":100,"stock":10000,"lock":10}
const WEAR := {"hull_loss":10000,"rudder_loss":100,"speed_loss":100}
var _escort_awards := {}
var _combatants := []
var _wind := 0
var _force := 1
var _dice := Damage.new(0)

func _deploy(profile:Dictionary) -> void:
	_dice = Damage.new(_duel_seed)
	var berth_interception:=bool(profile.get("berth_interception",false))
	var pursuit:=berth_interception and int(profile.get("world_slot",-1))==18
	var orders: Array[int]=[]
	if pursuit:
		# JP $1FF2A..$1FFE6. Pursuit group 18 has the stock models
		# 10 and 9. Each NPC draws its stores before its order.
		if profile.has("setup_seed"):_dice.state=int(profile.setup_seed)
		for enemy in _fleet(false):
			var base:=14 if enemy.type=="md_ship_10" else 10
			enemy.ammo=base+_dice.roll(base)
			var command:=Tactics.order(_dice.state,profile.admiral.courage,18,enemy.ammo,true)
			orders.append(int(command[0]))
			_dice.state=int(command[1])
	if not berth_interception:
		_force = 1+_dice.roll(8)
		_wind = _dice.roll(6)
	_combatants = []
	for friendly in [true,false]:
		var fleet := _fleet(friendly)
		var entries: Array = [profile.get("player" if friendly else "enemy", {})] + profile.get("player_escorts" if friendly else "enemy_escorts", [])
		if friendly and _field != null and _field.allied_count > 0:
			entries = entries.slice(0, _field.owned_count) + profile.get("allied_escorts", [])
		for i in fleet.size():
			var source: Dictionary = entries[i] if i<entries.size() and entries[i] is Dictionary else {}
			var ship: Dictionary = fleet[i]
			var fit := Weather.fittings(ship.type,Battery.flagship(ship.type,""))
			var info: Dictionary = source.get("tactics",{}).duplicate()
			var admiral: Dictionary = {} if friendly else profile.get("admiral",{})
			var order := Tactics.order(_dice.state,admiral.get("courage",70),profile.get("world_slot",0) if not friendly else 0,ship.ammo,not fit.oared)
			if not pursuit or friendly:
				_dice.state = int(order[1])
			else:
				order[0]=orders[i]
			# JP $1FE68 sets each side's flagship mode after the orders.
			if pursuit and i==0:order[0]=0x22
			info.merge(admiral)
			info.merge({"face":0 if friendly else 3,"momentum":0,"mode":order[0],
				"skill":70,"level":1,"leadership":70,"sword":70,"combat":1 if friendly else maxi(1,_opponent_level),
				"gunner":0,"troops":50 if fit.oared else 25,"rudder":fit.rudder,"speed":fit.propulsion,
				"stock":mini(int(ship.hull_max),int(fit.stock_hull)),"lock":0})
			if pursuit:info.stock=int(ship.hull_max)
			var row := {}
			for k in LIMITS: row[k]=clampi(int(info[k]),0,LIMITS[k])
			for k in WEAR: row[k]=0
			row.base_contact=clampi(int(info.get("base_contact",-1)),-1,150)
			if friendly and i==0:
				for key in DeckDuties.COMBAT:
					if int(info.get(key,0))>0:row[key]=clampi(int(info[key]),0,25)
			_combatants.append(row)
	if berth_interception:
		# JP pursuit has populated the orders before drawing weather.
		# No per-ship rolls intervene between the wind and deployment.
		if profile.has("wind_seed"):_dice.state=int(profile.wind_seed)
		_force=1+_dice.roll(8)
		_wind=_dice.roll(6)
	if profile.has("relative_cell") and _field == null:
		var used:={}
		var enemy_first:=bool(profile.get("enemy_first",false))
		for friendly in [not enemy_first,enemy_first]:
			var slot:=0 if friendly else _fleet(true).size()
			var fleet:=_fleet(friendly)
			var delta:Vector2i=-profile.relative_cell if enemy_first else profile.relative_cell
			var center:=Form.anchor(delta if friendly!=enemy_first else Vector2i.ZERO)
			var cells:=Form.place(_dice,used,center,fleet.size())
			if cells.size()!=fleet.size(): return
			var face:=Form.facing(profile.player_course if friendly else profile.enemy_course)
			for i in fleet.size():
				fleet[i].cell=cells[i]
				_combatants[slot].face=face
				slot+=1

func _restore_formation(data:Dictionary,count:int) -> bool:
	if not _valid_integer(data.get("wind"),0,5) or not _valid_integer(data.get("force"),1,8): return false
	if not _valid_integer(data.get("rng"),0,0xffffffff): return false
	if not data.get("ships") is Array or data.ships.size()!=count: return false
	var rows := []
	for ship in data.ships:
		if not ship is Dictionary: return false
		var row := {}
		for k in LIMITS:
			if not _valid_integer(ship.get(k),0,LIMITS[k]): return false
			row[k]=int(ship[k])
		for k in WEAR:
			if not _valid_integer(ship.get(k,0),0,WEAR[k]): return false
			row[k]=int(ship.get(k,0))
		if not _valid_integer(ship.get("base_contact",-1),-1,150):return false
		row.base_contact=int(ship.get("base_contact",-1))
		for key in DeckDuties.COMBAT:
			var carry:String=key+"_carry"
			if ship.has(carry):
				if not ship.has(key) or not _valid_integer(ship[carry],0,99):return false
				row[carry]=int(ship[carry])
			if not ship.has(key):continue
			if not rows.is_empty() or not _valid_integer(ship[key],1,25):return false
			row[key]=int(ship[key])
		rows.append(row)
	_combatants=rows
	_wind=int(data.wind)
	_force=int(data.force)
	_dice=Damage.new(data.rng)
	return true

func _station(ship:Dictionary) -> Dictionary:
	var all := _fleet(true)+_fleet(false)
	for i in all.size():
		if is_same(ship,all[i]): return _combatants[i]
	return {}

func _unit(ship:Dictionary) -> Dictionary:
	var stats := _station(ship).duplicate()
	stats.merge(ship)
	stats.cap=ship.crew_max
	stats.contact=stats.base_contact if stats.base_contact>=0 else Damage.contact(stats.sword,stats.combat,_fleet(true).has(ship) or is_same(ship,_enemy))
	stats.reach=_fire_range(ship) if ship.guns>0 else 0
	if ship.guns<=0: stats.ammo=0
	var power := int(Battery.CANNONS.get(ship.gun_kind,{}).get("power",14))
	stats.ratings=Damage.ratings(power,stats.reach)
	return stats

func _enemy_fleet_turn() -> void:
	_enemy_slice(0,1 if _enemy_leads else -1)


func _enemy_slice(begin:int, end:=-1) -> void:
	var fleet := _fleet(false)
	for slot in range(begin, fleet.size() if end<0 else mini(fleet.size(),end)):
		var ship:Dictionary=fleet[slot]
		if not _alive(ship): continue
		_dice.advance(Damage.SELECT_DRAWS) # select the acting ship
		var own := fleet.filter(_alive)
		var foes := _fleet(true).filter(_alive)
		var actor := _station(ship)
		# $14512 checks the flagship before dispatching on the low nibble.
		if _enemy.crew*10<=_enemy.crew_max*4 or _enemy.hull*10<=_enemy.hull_max*4:
			actor.mode |= 8
		var ai := Tactics.new()
		var index := own.find(ship)
		var units := own.map(_unit)
		var targets := foes.map(_unit)
		var move := ai.plan(units,targets,index,_wind,_force,_occupied_except(ship))
		if move[0]==-1:
			turn_log.action("leave", ship)
			if is_same(ship,_enemy):
				_result="win"
				_resolution="enemy_escaped"
				_log="敌方旗舰已撤出战场。"
				return
			ship.escaped=true
			continue
		var moving:bool = not move[1].is_empty() and move[0]!=Tactics.key(ship.cell)
		var dest:Vector2i = ship.cell
		for f in move[1]:
			if moving: dest=Tactics.step(dest,f)
		if moving and (Tactics.key(dest)!=move[0] or _occupied_except(ship).has(dest)): continue
		for f in move[1]:
			actor.momentum=0 if moving and f!=actor.face else mini(100,actor.momentum+ai.turning)
			actor.face=f
		if moving: _dice.advance(Damage.STEP_DRAWS*move[1].size())
		var origin: Vector2i = ship.cell
		ship.cell=dest
		if moving: turn_log.sail(ship, origin, move[1])
		elif not move[1].is_empty(): turn_log.action("turn", ship, {}, actor.face)
		if not (int(ai.mask.get(Tactics.key(ship.cell),0))&128):
			if move[1].is_empty(): turn_log.action("wait", ship)
			continue
		var attack := Tactics.choose(_unit(ship),targets,int(actor.lock)-1)
		if attack[0]==0:
			if move[1].is_empty(): turn_log.action("wait", ship)
			continue
		var target:Dictionary = foes[attack[1]]
		if attack[0]==2:
			if is_same(ship,_enemy) and is_same(target,_player) and not _duel_variant.is_empty():
				_offer_challenge()
				return
			_board(ship,target)
			_dice.advance(Damage.BOARD_END)
			_log+=" 敌舰发起接舷。"
		else:
			_dice.advance(Damage.SALVO_START)
			_fire(ship,target)
			_dice.advance(Damage.salvo_end(ship.cell,target.cell))
			_log+=" 敌舰开火。"
		if not _alive(_player) or not _alive(_enemy): return


func _offer_challenge() -> void:
	turn_log.action("challenge", _enemy, _player)
	_challenge = true
	_log += " 敌方提督提出单挑。"


func _fire_range(ship: Dictionary) -> int:
	return int(Battery.CANNONS.get(ship.get("gun_kind", ""), {}).get("range", FIRE_RANGE))


## Effect requests raised by the rules layer. The view drains this each frame,
## so the battle model stays free of rendering concerns.
var fx_events: Array[Dictionary] = []


func take_fx_events() -> Array[Dictionary]:
	var out := fx_events.duplicate()
	fx_events.clear()
	return out


# The player has one specialist per office, on the admiral's ship.
# Apply the flagship order once per exchange, never to visiting allies.
# Carry fractional points between hits. A 10% improvement on ten
# one-point shots should be worth one point, not ten points or nothing.
func _watch_damage(ship:Dictionary,from_value:int,to_value:int,role:String)->int:
	var percent:=_watch_bonus(ship,role)
	if percent==0 or to_value<=0 or from_value<=to_value:return to_value
	var carry:String=role+"_carry"
	var points:=int(_combatants[0].get(carry,50))+(from_value-to_value)*percent
	_combatants[0][carry]=points%100
	return clampi(to_value+floori(points/100.0)*(1 if role=="doctor" else -1),0,from_value)

func _watch_bonus(ship:Dictionary,role:String)->int:
	if _combatants.is_empty() or not _alive(_player) or not _combatants[0].has(role):return 0
	var side:=_fleet(true)
	var i:=side.find(ship)
	if i<0 or (_field!=null and i>=_field.owned_count):return 0
	return int(_combatants[0][role])

func _fire(attacker: Dictionary, defender: Dictionary) -> void:
	attacker.ammo -= 1
	if turn_log.ships.is_empty(): VoyageMusic.sfx("cannon")
	var target := _unit(defender)
	# Pursuit escorts act before the increment. The lead ship then opens the next round.
	var round_number:=_turn if _enemy_leads else _turn-1
	var guard := round_number in [1,2,3] and str(_player.type)=="variant_it_2" and _alive(_player) and _fleet(true).has(defender)
	_dice.fire(_unit(attacker),target,_distance(attacker.cell,defender.cell),guard)
	target.hull=_watch_damage(attacker,defender.hull,target.hull,"artillerist")
	var damaged := _station(defender)
	damaged.hull_loss+=maxi(0,int(defender.hull_max)-int(target.hull_max))
	damaged.rudder_loss+=maxi(0,int(damaged.rudder)-int(target.rudder))
	damaged.speed_loss+=maxi(0,int(damaged.speed)-int(target.speed))
	defender.hull=target.hull
	defender.hull_max=target.hull_max
	defender.crew=target.crew
	var station := _station(defender)
	station.rudder=target.rudder
	station.speed=target.speed
	turn_log.action("fire", attacker, defender)
	if attacker.has("cell"):
		fx_events.append({"kind": "muzzle", "cell": attacker.cell})
	if defender.has("cell"):
		fx_events.append({"kind": "sinking" if defender.hull <= 0 else "splash", "cell": defender.cell})


func _board(attacker: Dictionary, defender: Dictionary) -> void:
	var first := _unit(attacker)
	var second := _unit(defender)
	var guarded:bool=_player.type=="golden_horn" and _alive(_player)
	_dice.board(first,second,guarded and _fleet(true).has(attacker),guarded and _fleet(true).has(defender))
	first.crew=_watch_damage(attacker,attacker.crew,first.crew,"doctor")
	second.crew=_watch_damage(attacker,defender.crew,second.crew,"assault")
	second.crew=_watch_damage(defender,defender.crew,second.crew,"doctor")
	attacker.crew=first.crew
	defender.crew=second.crew
	turn_log.action("board", attacker, defender)


func claim_settlement(accept := Callable()) -> Dictionary:
	if _result.is_empty() or _settlement_claimed:
		return {}
	var taken := _result=="win" and _resolution!="enemy_escaped"
	var defeated: Array[Dictionary] = []
	if taken:
		var hostile := _fleet(false)
		for index in hostile.size():
			if _underway(index, hostile.size(), false):
				defeated.append(hostile[index].duplicate(true))
	var captures: Array[Dictionary] = []
	for ship: Dictionary in defeated:
		if ship.hull > 0 and not ship.get("escaped",false) and (ship.crew == 0 or _resolution == "surrender"):
			captures.append(_serialize_ship(ship))
	@warning_ignore("integer_division")
	var settlement_experience := _settlement_power / 5 if _result == "win" else 0
	var wear := {}
	var owned := _fleet(true)
	if _field != null and _field.allied_count > 0:
		owned = owned.slice(0, _field.owned_count)
	for vessel in owned:
		var row:=_station(vessel)
		var loss:={}
		for k in WEAR: loss[k]=row[k]
		wear[vessel.get("id","flagship")]=loss
	var settlement := {
		"wear":wear,
		"result": _result, "resolution": _resolution,
		"enemy_hulls": _fleet(false).map(func(ship): return int(ship.hull)),
		"enemy_crews": _fleet(false).map(func(ship): return int(ship.crew)),
		"player_fleet": _serialize_fleet(owned), "defeated_fleet": _serialize_fleet(defeated),
		"captured_ships": captures, "gold": _gold if taken else 0,
		"loot_item":_loot_item if taken and _enemy.hull>0 else 255,
		"piracy_fame": _piracy_fame if _result=="win" else 0,
		"attack_awards": _attack_awards.duplicate(), "escort_awards":_escort_awards.duplicate(true),
		"combat_experience": _combat_experience + settlement_experience,
		"settlement_experience": settlement_experience,
	}
	if _field != null and _field.allied_count > 0:
		var losses: Array[String] = []
		var friendly := _fleet(true)
		for index in range(_field.owned_count, friendly.size()):
			if _underway(index, friendly.size(), true) and not _alive(friendly[index]):
				losses.append(friendly[index].id)
		settlement.allied_losses = losses
	if _result == "win" and _fleet_mode:
		var rng := Damage.new(_dice.state)
		settlement.diplomacy_rolls = Vector3i(rng.roll(5),rng.roll(5),rng.roll(5))
	if not accept.is_null() and not accept.call(settlement):
		return {}
	_settlement_claimed = true
	return settlement


func resume_enemy_ships(hulls: Array, crews: Array) -> void:
	var ships := _fleet(false)
	if hulls.size() != ships.size():
		return
	for index in ships.size():
		ships[index].hull = mini(int(hulls[index]), int(ships[index].hull_max))
		if not crews.is_empty():
			ships[index].crew = mini(int(crews[index]), int(ships[index].crew_max))


func _award_attack_experience(target: Dictionary) -> void:
	var points := 20 if _alive(target) else 20 * int(target.hull_max)
	var credited := mini(points,65535 - _combat_experience)
	if credited <= 0: return
	_attack_awards.append(credited)
	_combat_experience += credited


func _enemy_hull_total() -> int:
	var total := 0
	for ship: Dictionary in _fleet(false):
		total += int(ship.hull_max)
	return total


func save_state() -> Dictionary:
	var state := {
		"player": _serialize_ship(_player), "enemy": _serialize_ship(_enemy), "turn": _turn,
		"result": _result, "log": _log, "choose_heading": _choose_heading, "heading": _heading,
		"challenge": _challenge, "duel_score": _duel_score, "weapon": _weapon,
		"duel_seed": _duel_seed, "resolution": _resolution,
		"settlement_claimed": _settlement_claimed,
		"attack_awards": _attack_awards.duplicate(), "escort_awards":_escort_awards.duplicate(true),
		"combat_experience": _combat_experience, "duel_combat_level": _opponent_level,
		"settlement_power": _settlement_power,
		"formation":{"ships":_combatants.duplicate(true),"wind":_wind,"force":_force,"rng":_dice.state},
	}
	if _fleet_mode:
		state.merge({"mode": "fleet", "player_escorts": _serialize_fleet(_player_escorts),
			"enemy_escorts": _serialize_fleet(_enemy_escorts), "active_ship": _active_ship,
			"duel_variant": _duel_variant, "duel_attributes": _duel_attributes.duplicate(),
			"duel_enemy": _duel_enemy.duplicate(), "duel_rules": _duel_rules.duplicate(), "win_by_flagship": _win_by_flagship,
			"piracy_fame": _piracy_fame, "gold": _gold, "loot_item":_loot_item})
	elif not _duel_attributes.is_empty():
		state.duel_attributes = _duel_attributes.duplicate()
	if not _ordered_escorts.is_empty(): state.ordered_escorts = _ordered_escorts.duplicate()
	if _enemy_leads:state.enemy_leads=true
	if _follow_up:state.follow_up=true
	if _sunset_clock >= 0:
		state.merge({"battle_clock": _battle_clock, "sunset_clock": _sunset_clock, "clock_per_turn": _clock_per_turn})
	if _field != null:
		state.battlefield = _field.save_state()
	if _duel != null:
		state.duel = _duel.save_state()
	return state


static func _serialize_ship(ship: Dictionary) -> Dictionary:
	var data := ship.duplicate(true)
	data.cell = [ship.cell.x, ship.cell.y]
	return data


func _serialize_fleet(ships: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for ship: Dictionary in ships:
		result.append(_serialize_ship(ship))
	return result


func restore_state(data: Dictionary) -> bool:
	if not _valid_integer(data.get("turn"), 1, MAX_TRACKED) or not data.get("log") is String:
		return false
	var player := _restore_ship(data.get("player"))
	var enemy := _restore_ship(data.get("enemy"))
	var result: Variant = data.get("result")
	var fleet_mode: bool = data.get("mode", "") == "fleet"
	if data.get("mode", "") not in ["", "fleet"] or player.is_empty() or enemy.is_empty() or result not in ["", "win", "loss", "retreat", "draw"]:
		return false
	var player_escorts: Array[Dictionary] = []
	var enemy_escorts: Array[Dictionary] = []
	var expanded := data.has("battlefield")
	if expanded and (not fleet_mode or not data.battlefield is Dictionary or not data.has("formation")):
		return false
	var enemy_limit := Battlefield.ENEMY_LIMIT if expanded else FLEET_LIMIT
	var player_limit := Battlefield.PLAYER_LIMIT if expanded else FLEET_LIMIT
	if fleet_mode and (not _restore_escorts(data.get("player_escorts"), player_escorts, player_limit)
			or not _restore_escorts(data.get("enemy_escorts"), enemy_escorts, enemy_limit)):
		return false
	var field: Battlefield
	if expanded:
		field = Battlefield.restore(data.battlefield, player_escorts.size() + 1, enemy_escorts.size() + 1, int(data.turn))
		if field == null or field.owned_count > FLEET_LIMIT:
			return false
		var vessel_ids := {}
		for index in player_escorts.size():
			var vessel_id: String = player_escorts[index].id
			var allied: bool = index + 1 >= field.owned_count
			if vessel_id.begins_with(Battlefield.ALLIED_PREFIX) != allied:
				return false
			if allied and (vessel_ids.has(vessel_id) or not player_escorts[index].cargo.is_empty()):
				return false
			vessel_ids[vessel_id] = true
	var occupied := {}
	if field != null:
		for reef: Vector2i in field.reefs():
			occupied[reef] = true
	for ship: Dictionary in [player, enemy] + player_escorts + enemy_escorts:
		if not fleet_mode or (ship.hull > 0 and (field == null or ship.crew > 0) and not ship.get("escaped", false)):
			if occupied.has(ship.cell): return false
			occupied[ship.cell] = true
	if player.has("escaped") or enemy.has("escaped") or player_escorts.any(func(unit):return unit.has("escaped")): return false
	var reason: Variant = data.get("resolution", "")
	var clock: Variant = data.get("battle_clock", -1)
	var sunset: Variant = data.get("sunset_clock", -1)
	var clock_step: Variant = data.get("clock_per_turn", 1)
	if not _valid_integer(clock, -1, 47) or not _valid_integer(sunset, -1, 47) or not _valid_integer(clock_step, 1, 12):
		return false
	if (clock == -1) != (sunset == -1) or sunset == 0:
		return false
	var duel_seed: Variant = data.get("duel_seed", -1)
	var reasons := ["", "surrender", "duel_loss"]
	if sunset >= 0: reasons.append("sunset")
	if fleet_mode:
		reasons.append_array(["escaped", "enemy_escaped", "fleet_defeated", "flagship_sunk", "flagship_boarded"])
	if reason not in reasons or not _valid_integer(duel_seed, -1, 0xffffffff):
		return false
	if (result == "draw") != (reason == "sunset") or (result == "draw" and clock < sunset):
		return false
	var player_lost: bool = player.hull <= 0 or player.crew <= 0 or reason == "duel_loss"
	if reason=="enemy_escaped" and not _at_edge(enemy.cell): return false
	var hostile_defeated := not _alive(enemy)
	if expanded and data.get("win_by_flagship", false) == false:
		hostile_defeated = not ([enemy] + enemy_escorts).any(_alive)
	var enemy_lost: bool = not player_lost and (hostile_defeated or reason in ["surrender", "enemy_escaped"])
	if (result == "loss") != player_lost or (result == "win") != enemy_lost:
		return false
	if result == "retreat" and not _at_edge(player.cell):
		return false
	if not data.get("choose_heading", false) is bool or not data.get("challenge", false) is bool:
		return false
	if not data.get("settlement_claimed", false) is bool or (result.is_empty() and data.get("settlement_claimed", false)):
		return false
	if fleet_mode and reason != _expected_fleet_resolution(result, reason, player):
		return false
	var heading: Variant = data.get("heading", "move_north")
	var score: Variant = data.get("duel_score", 100)
	var weapon: Variant = data.get("weapon", "")
	var pending: bool = data.get("choose_heading", false)
	var challenged: bool = data.get("challenge", false)
	if not heading in DIRECTIONS or not _valid_integer(score, 1, 199) or not weapon is String:
		return false
	if pending and challenged or (pending or challenged or data.has("duel")) and result != "":
		return false
	if (challenged or data.has("duel")) and _distance(player.cell, enemy.cell) != BOARD_RANGE:
		return false
	var active_ship: Variant = data.get("active_ship", 0) if fleet_mode else 0
	var ordered: Array[int] = []
	if not data.get("ordered_escorts", []) is Array: return false
	for index in data.get("ordered_escorts", []):
		if not fleet_mode or expanded or not _valid_integer(index, 1, player_escorts.size()): return false
		if int(index) in ordered or int(index) == active_ship: return false
		ordered.append(int(index))
	var variant: Variant = data.get("duel_variant") if fleet_mode else "hayreddin"
	var attributes: Variant = data.get("duel_attributes", {})
	var enemy_attributes: Variant = data.get("duel_enemy", {}) if fleet_mode else {}
	var duel_rules: Variant = data.get("duel_rules", {}) if fleet_mode else {}
	var win_by_flagship: Variant = data.get("win_by_flagship", false) if fleet_mode else false
	var piracy_fame: Variant = data.get("piracy_fame") if fleet_mode else 0
	var gold: Variant = data.get("gold") if fleet_mode else 0
	var loot:Variant=data.get("loot_item",255)
	if loot!=255 and not _valid_integer(loot,50,69):return false
	if not _valid_integer(active_ship, 0, player_escorts.size()) or variant not in ["", "antonio", "catalina", "rudolf", "hayreddin", "generic"]:
		return false
	if (challenged or data.has("duel")) and variant == "":
		return false
	if result.is_empty() and not _alive(([player] + player_escorts)[int(active_ship)]):
		return false
	if field != null and result.is_empty():
		if not field.underway(int(active_ship), player_escorts.size() + 1, true, int(data.turn)) or field.orders[field.wing(int(active_ship))] != "direct":
			return false
		if pending and int(active_ship) in field.spent:
			return false
	if not _valid_integer(piracy_fame, 0, MAX_PIRACY_FAME) or not _valid_integer(gold, 0, 100000000):
		return false
	if not attributes is Dictionary or _validated_duel_attributes(attributes).size() != attributes.size():
		return false
	if not enemy_attributes is Dictionary or _validated_duel_attributes(enemy_attributes).size() != enemy_attributes.size() or not win_by_flagship is bool:
		return false
	if not duel_rules is Dictionary or _validated_duel_rules(duel_rules).size() != duel_rules.size():
		return false
	var default_level := 32 if variant == "hayreddin" else 16 if variant == "rudolf" else 0
	var opponent_level = data.get("duel_combat_level", default_level)
	var combat_experience = data.get("combat_experience", 0)
	var settlement_power = data.get("settlement_power", -1)
	if not _valid_integer(opponent_level, 0, 100) or not _valid_integer(combat_experience, 0, 65535) or not _valid_integer(settlement_power, -1, MAX_TRACKED):
		return false
	var awards: Variant = data.get("attack_awards", [])
	if not awards is Array or awards.size() > 3277: return false
	var checked: Array[int] = []
	var total := 0
	for award in awards:
		if not _valid_integer(award,1,65535): return false
		total += int(award)
		if total > int(combat_experience): return false
		checked.append(int(award))
	var restored_duel: Duel
	if data.has("duel"):
		if pending or challenged or not data.duel is Dictionary:
			return false
		restored_duel = Duel.new(0, {}, variant, 100, enemy_attributes, duel_rules)
		if not restored_duel.restore_state(data.duel) or not restored_duel.snapshot().result.is_empty() or restored_duel.snapshot().opponent_name != variant:
			return false
	var wing_xp:Variant=data.get("escort_awards",{})
	if not wing_xp is Dictionary or wing_xp.size()>player_escorts.size(): return false
	var escort_ids := player_escorts.map(func(ship): return ship.id)
	for id in wing_xp:
		if not id in escort_ids or id.begins_with(Battlefield.ALLIED_PREFIX) or not wing_xp[id] is Array or wing_xp[id].size()>MAX_TRACKED: return false
		for points in wing_xp[id]:
			if not _valid_integer(points,1,65535): return false
	if not data.get("enemy_leads",false) is bool or not data.get("follow_up",false) is bool:return false
	if data.get("follow_up",false) and (not data.get("enemy_leads",false) or pending or challenged or data.has("duel") or result!=""):return false
	if data.get("enemy_leads",false) and (not fleet_mode or field!=null or not player_escorts.is_empty() or not data.has("formation")):return false
	if data.has("formation"):
		if not data.formation is Dictionary or not _restore_formation(data.formation,2+player_escorts.size()+enemy_escorts.size()): return false
	_escort_awards=wing_xp.duplicate(true)
	_player = player
	_enemy = enemy
	_turn = int(data.turn)
	_result = result
	_log = data.log
	_choose_heading = pending
	_heading = heading
	_challenge = challenged
	_duel_score = int(score)
	_duel = restored_duel
	# Older battles first chose a seed when the player accepted a challenge.
	_duel_seed = int(duel_seed) if duel_seed >= 0 else JSON.stringify(data).hash()
	_weapon = weapon
	_resolution = reason
	_fleet_mode = fleet_mode
	_enemy_leads=data.get("enemy_leads",false)
	_follow_up=data.get("follow_up",false)
	_field = field
	_player_escorts = player_escorts
	_enemy_escorts = enemy_escorts
	_active_ship = int(active_ship)
	_ordered_escorts = ordered
	turn_log.take()
	_duel_variant = variant
	_opponent_level = int(opponent_level)
	_combat_experience = int(combat_experience)
	_attack_awards = checked
	_settlement_power = int(settlement_power) if settlement_power >= 0 else mini(MAX_TRACKED, _enemy_hull_total())
	_duel_attributes = _validated_duel_attributes(attributes)
	_duel_enemy = _validated_duel_attributes(enemy_attributes)
	_duel_rules = _validated_duel_rules(duel_rules)
	_win_by_flagship = win_by_flagship
	_piracy_fame = int(piracy_fame)
	_gold = int(gold)
	_loot_item=int(loot)
	_settlement_claimed = data.get("settlement_claimed", false)
	_battle_clock = int(clock)
	_sunset_clock = int(sunset)
	_clock_per_turn = int(clock_step)
	if not data.has("formation"): _deploy(data)
	return true


func _expected_fleet_resolution(result: String, reason: String, player: Dictionary) -> String:
	match result:
		"win":
			return reason if reason in ["surrender","enemy_escaped"] else "fleet_defeated"
		"loss":
			if reason == "duel_loss":
				return reason
			return "flagship_sunk" if player.hull == 0 else "flagship_boarded"
		"retreat":
			return "escaped"
		"draw":
			return "sunset"
	return ""


func _restore_escorts(raw: Variant, output: Array[Dictionary], fleet_limit := FLEET_LIMIT) -> bool:
	if not raw is Array or raw.size() >= fleet_limit:
		return false
	for data: Variant in raw:
		var ship := _restore_ship(data)
		if ship.is_empty():
			return false
		output.append(ship)
	return true


static func _restore_ship(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {}
	var cell: Variant = data.get("cell")
	if not cell is Array or cell.size() != 2 or not _valid_integer(cell[0], 0, WIDTH - 1) or not _valid_integer(cell[1], 0, HEIGHT - 1):
		return {}
	if not _valid_integer(data.get("hull_max"), 1, MAX_TRACKED) or not _valid_integer(data.get("hull"), 0, int(data.hull_max)):
		return {}
	if not _valid_integer(data.get("movement"), 1, 3):
		return {}
	var ship := {"cell": Vector2i(int(cell[0]), int(cell[1]))}
	for field in ["hull", "hull_max", "crew", "guns", "ammo", "movement"]:
		if not _valid_integer(data.get(field), 0, MAX_TRACKED):
			return {}
		ship[field] = int(data[field])
	if data.has("escaped"):
		if data.escaped!=true or not (ship.cell.x in [0,31] or ship.cell.y in [0,30]): return {}
		ship.escaped=true
	var crew_max: Variant = data.get("crew_max", maxi(1, ship.crew))
	if not _valid_integer(crew_max, maxi(1, ship.crew), MAX_TRACKED):
		return {}
	ship.crew_max = int(crew_max)
	for field in ["id", "name", "type"]:
		if not data.get(field, "") is String:
			return {}
		ship[field] = data.get(field, "")
	if data.has("commander"):
		if not data.commander is String:
			return {}
		ship.commander = data.commander
	var cargo: Variant = data.get("cargo", {})
	if not cargo is Dictionary:
		return {}
	var gun_kind: Variant = data.get("gun_kind", "")
	if not gun_kind is String or (gun_kind != "" and not Battery.CANNONS.has(gun_kind)):
		return {}
	ship.gun_kind = gun_kind
	ship.cargo = _ship_cargo(cargo)
	if ship.cargo.size() != cargo.size():
		return {}
	for field in SHIP_STORES:
		if data.has(field):
			if not _valid_store(field, data[field]): return {}
			ship[field] = int(data[field])
	return ship


static func restore_captured_ship(data: Variant) -> Dictionary:
	var ship := _restore_ship(data)
	if ship.is_empty() or ship.hull <= 0 or ship.id.is_empty():
		return {}
	var owned: Dictionary = data.duplicate(true)
	owned.merge(_serialize_ship(ship), true)
	return owned


static func _valid_integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floor(value) and value >= minimum and value <= maximum


func _sail(start: Vector2i, direction: Vector2i, steps: int, occupied: Vector2i) -> Vector2i:
	return _sail_around(start, direction, steps, {occupied: true})


func _sail_around(start: Vector2i, direction: Vector2i, steps: int, occupied: Dictionary) -> Vector2i:
	var destination := start
	for step in steps:
		var next := Tactics.step(destination,DIRECTIONS.values().find(direction))
		if not _on_board(next) or occupied.has(next):
			break
		destination = next
	return destination


func _distance(a: Vector2i, b: Vector2i) -> int:
	return Tactics.distance(a,b)


func _on_board(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < WIDTH and cell.y >= 0 and cell.y < HEIGHT


func _at_edge(cell: Vector2i) -> bool:
	return cell.x in [0, WIDTH - 1] or cell.y in [0, HEIGHT - 1]
