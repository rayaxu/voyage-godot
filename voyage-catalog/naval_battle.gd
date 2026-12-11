extends RefCounted

const Battery := preload("res://fleet_shipyard.gd")
const VoyageMusic := preload("res://voyage_music.gd")

# Fleet mode supports escorts and selectable targets; the flagship mode retains
# the established encounter rules. Damage and enemy steering are shared rules.
const WIDTH := 15
const HEIGHT := 13
const DIRECTIONS := {
	"move_north": Vector2i(0, -1), "move_northeast": Vector2i(1, -1),
	"move_east": Vector2i(1, 0), "move_south": Vector2i(0, 1),
	"move_southwest": Vector2i(-1, 1), "move_west": Vector2i(-1, 0),
}
const MOVE_LABELS := {
	"move_north": "向北", "move_northeast": "向东北", "move_east": "向东",
	"move_south": "向南", "move_southwest": "向西南", "move_west": "向西",
}
const FIRE_RANGE := 3
const BOARD_RANGE := 1
const MAX_TRACKED := 10000
const SHIP_STORES := ["water_tenths", "food_tenths", "materials_tenths"]
const FLEET_LIMIT := 10
const MAX_PIRACY_FAME := 50000
const Duel = preload("res://joao_yard_duel.gd")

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
var _player_escorts: Array[Dictionary] = []
var _enemy_escorts: Array[Dictionary] = []
var _active_ship := 0
var _duel_variant := "hayreddin"
var _duel_attributes := {}
var _duel_enemy := {}
var _duel_rules := {}
var _win_by_flagship := false
var _piracy_fame := 0
var _gold := 0
var _settlement_claimed := false
var _battle_clock := -1
var _sunset_clock := -1
var _clock_per_turn := 1
var _combat_experience := 0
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
		if _player.cell == _enemy.cell:
			_enemy.cell = Vector2i(4, 5) if _player.cell != Vector2i(4, 5) else Vector2i(7, 9)
		var occupied := {Vector2i(_player.cell): true, Vector2i(_enemy.cell): true}
		_player_escorts = _escort_profiles(profile.get("player_escorts", []), true, occupied)
		_enemy_escorts = _escort_profiles(profile.get("enemy_escorts", []), false, occupied)
		_log = "双方舰队已列阵。"
	var default_level := 32 if _duel_variant == "hayreddin" else 16 if _duel_variant == "rudolf" else 0
	_opponent_level = clampi(int(profile.get("duel_combat_level", default_level)), 0, 100)
	_settlement_power = clampi(int(profile.get("settlement_power", _enemy_hull_total())), 0, MAX_TRACKED)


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


func _escort_profiles(raw: Array, friendly: bool, occupied: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for index in mini(raw.size(), FLEET_LIMIT - 1):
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
	return {
		"player": _player.duplicate(true), "enemy": _enemy.duplicate(true), "turn": _turn,
		"player_fleet": _fleet(true).duplicate(true), "enemy_fleet": _fleet(false).duplicate(true),
		"fleet_mode": _fleet_mode, "active_ship": _active_ship,
		"distance": _distance(_player.cell, _enemy.cell), "result": _result,
		"log": _log, "actions": actions(), "choose_heading": _choose_heading,
		"heading": _heading, "challenge": _challenge, "duel": _duel.snapshot() if _duel != null else {},
		"resolution": _resolution,
		"battle_clock": _battle_clock, "sunset_clock": _sunset_clock,
	}


func _fleet(friendly: bool) -> Array[Dictionary]:
	var ships: Array[Dictionary] = [_player if friendly else _enemy]
	ships.append_array(_player_escorts if friendly else _enemy_escorts)
	return ships


func _alive(ship: Dictionary) -> bool:
	return ship.hull > 0 and ship.crew > 0


func _occupied_except(ship: Dictionary) -> Dictionary:
	var occupied := {}
	for other: Dictionary in _fleet(true) + _fleet(false):
		# Wrecks block neither maneuvering nor boardable adjacent prizes.
		if other.hull > 0 and other.cell != ship.cell:
			occupied[other.cell] = true
	return occupied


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
		for action_id: String in DIRECTIONS:
			options.append({"id": "head_" + action_id, "label": "舰艏" + MOVE_LABELS[action_id]})
		return options
	if _fleet_mode:
		return _fleet_actions()
	for action_id: String in DIRECTIONS:
		var destination := _sail(_player.cell, DIRECTIONS[action_id], _player.movement, _enemy.cell)
		if destination != _player.cell:
			options.append({"id": action_id, "label": MOVE_LABELS[action_id], "cell": destination})
	var range_to_enemy := _distance(_player.cell, _enemy.cell)
	if range_to_enemy <= _fire_range(_player) and _player.ammo > 0 and _player.guns > 0:
		options.append({"id": "fire", "label": "炮击旗舰"})
	if range_to_enemy <= BOARD_RANGE:
		options.append({"id": "board", "label": "接舷夺旗"})
	if _at_edge(_player.cell):
		options.append({"id": "retreat", "label": "撤出战场"})
	options.append({"id": "hold", "label": "原地待命"})
	return options


func _fleet_actions() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var friendly := _fleet(true)
	var hostile := _fleet(false)
	var ship: Dictionary = friendly[_active_ship]
	for index in friendly.size():
		if index != _active_ship and _alive(friendly[index]):
			options.append({"id": "ship_%d" % index, "label": "指挥" + _ship_name(friendly[index], index)})
	var blockers := _occupied_except(ship)
	for action_id: String in DIRECTIONS:
		var destination := _sail_around(ship.cell, DIRECTIONS[action_id], ship.movement, blockers)
		if destination != ship.cell:
			options.append({"id": action_id, "label": MOVE_LABELS[action_id], "cell": destination})
	for index in hostile.size():
		var target: Dictionary = hostile[index]
		if not _alive(target):
			continue
		var gap := _distance(ship.cell, target.cell)
		var name := _ship_name(target, index)
		if gap <= _fire_range(ship) and ship.ammo > 0 and ship.guns > 0:
			options.append({"id": "fire_%d" % index, "label": "炮击" + name})
		if gap <= BOARD_RANGE:
			options.append({"id": "board_%d" % index, "label": "接舷" + name})
			if index == 0 and _active_ship == 0 and not _duel_variant.is_empty():
				options.append({"id": "challenge_flagship", "label": "向敌方提督挑战"})
	if _at_edge(_player.cell):
		options.append({"id": "retreat", "label": "撤出战场"})
	options.append({"id": "hold", "label": "原地待命"})
	return options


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
		_heading = action_id.trim_prefix("head_")
		_choose_heading = false
		_log = "你的旗舰调整航向。"
		_finish_turn()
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
			_log = "你的旗舰保持原位。"
		_:
			_fleet(true)[_active_ship].cell = chosen.cell
			_choose_heading = true
			_log = "你的旗舰%s机动。选择舰艏朝向。" % chosen.label
			return true
	_finish_turn()
	return true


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
	if _active_ship == 0:
		_award_attack_experience(enemy)
	_finish_turn()
	return true


func _finish_turn() -> void:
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
	if _player.hull <= 0 or _player.crew <= 0:
		_result = "loss"
		if _fleet_mode: _resolution = "flagship_sunk" if _player.hull <= 0 else "flagship_boarded"
	elif (_win_by_flagship and not _alive(_enemy)) or not _fleet(false).any(_alive):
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
		for direction: Vector2i in DIRECTIONS.values():
			var candidate := _sail(_enemy.cell, direction, _enemy.movement, _player.cell)
			if _distance(candidate, _player.cell) < _distance(best, _player.cell):
				best = candidate
		if _enemy.cell != best:
			_enemy.cell = best
			_log += " 敌舰改变了阵位。"
		if _distance(_enemy.cell, _player.cell) <= BOARD_RANGE:
			_offer_challenge()


func _enemy_fleet_turn() -> void:
	var friendly := _fleet(true)
	for ship: Dictionary in _fleet(false):
		if not _alive(ship):
			continue
		var target := _player
		for candidate in friendly:
			if _alive(candidate) and _distance(ship.cell, candidate.cell) < _distance(ship.cell, target.cell):
				target = candidate
		var gap := _distance(ship.cell, target.cell)
		if gap > BOARD_RANGE and (gap > _fire_range(ship) or ship.ammo <= 0 or ship.guns <= 0):
			var occupied := _occupied_except(ship)
			var best: Vector2i = ship.cell
			for direction: Vector2i in DIRECTIONS.values():
				var candidate := _sail_around(ship.cell, direction, ship.movement, occupied)
				if _distance(candidate, target.cell) < _distance(best, target.cell):
					best = candidate
			ship.cell = best
			gap = _distance(ship.cell, target.cell)
		if gap <= BOARD_RANGE:
			if ship == _enemy and target == _player and not _duel_variant.is_empty():
				_offer_challenge()
				return
			_board(ship, target)
			_log += " 敌舰发起接舷。"
		elif gap <= _fire_range(ship) and ship.ammo > 0 and ship.guns > 0:
			_fire(ship, target)
			_log += " 敌舰开火。"
		if not _alive(_player):
			return


func _offer_challenge() -> void:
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


func _fire(attacker: Dictionary, defender: Dictionary) -> void:
	attacker.ammo -= 1
	VoyageMusic.sfx("cannon")
	@warning_ignore("integer_division")
	var power := int(Battery.CANNONS.get(attacker.get("gun_kind", ""), {}).get("power", 14))
	var damage := maxi(1, mini(attacker.guns, attacker.crew) * power / 56)
	defender.hull = maxi(0, defender.hull - damage)
	if attacker.has("cell"):
		fx_events.append({"kind": "muzzle", "cell": attacker.cell})
	if defender.has("cell"):
		fx_events.append({"kind": "sinking" if defender.hull <= 0 else "splash", "cell": defender.cell})
	# The battery damages hulls. Crew casualties are resolved during boarding.


@warning_ignore("integer_division")
func _board(attacker: Dictionary, defender: Dictionary) -> void:
	var strength := maxi(1, attacker.crew / 2)
	defender.crew = maxi(0, defender.crew - strength)
	if defender.crew > 0:
		attacker.crew = maxi(0, attacker.crew - maxi(1, defender.crew / 4))


func claim_settlement(accept := Callable()) -> Dictionary:
	if _result.is_empty() or _settlement_claimed:
		return {}
	var defeated := _fleet(false).duplicate(true) if _result == "win" else []
	var captures: Array[Dictionary] = []
	for ship: Dictionary in defeated:
		if ship.hull > 0 and (ship.crew == 0 or _resolution == "surrender"):
			captures.append(_serialize_ship(ship))
	@warning_ignore("integer_division")
	var settlement_experience := _settlement_power / 5 if _result == "win" else 0
	var settlement := {
		"result": _result, "resolution": _resolution,
		"enemy_hulls": _fleet(false).map(func(ship): return int(ship.hull)),
		"enemy_crews": _fleet(false).map(func(ship): return int(ship.crew)),
		"player_fleet": _serialize_fleet(_fleet(true)), "defeated_fleet": _serialize_fleet(defeated),
		"captured_ships": captures, "gold": _gold if _result == "win" else 0,
		"piracy_fame": _piracy_fame if _result == "win" else 0,
		"combat_experience": _combat_experience + settlement_experience,
	}
	if _result == "win" and _fleet_mode:
		var rng := RandomNumberGenerator.new()
		rng.seed = _duel_seed
		settlement.diplomacy_rolls = Vector3i(rng.randi_range(0, 4), rng.randi_range(0, 4), rng.randi_range(0, 4))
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
	_combat_experience = mini(65535, _combat_experience + points)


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
		"combat_experience": _combat_experience, "duel_combat_level": _opponent_level,
		"settlement_power": _settlement_power,
	}
	if _fleet_mode:
		state.merge({"mode": "fleet", "player_escorts": _serialize_fleet(_player_escorts),
			"enemy_escorts": _serialize_fleet(_enemy_escorts), "active_ship": _active_ship,
			"duel_variant": _duel_variant, "duel_attributes": _duel_attributes.duplicate(),
			"duel_enemy": _duel_enemy.duplicate(), "duel_rules": _duel_rules.duplicate(), "win_by_flagship": _win_by_flagship,
			"piracy_fame": _piracy_fame, "gold": _gold})
	elif not _duel_attributes.is_empty():
		state.duel_attributes = _duel_attributes.duplicate()
	if _sunset_clock >= 0:
		state.merge({"battle_clock": _battle_clock, "sunset_clock": _sunset_clock, "clock_per_turn": _clock_per_turn})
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
	if fleet_mode and (not _restore_escorts(data.get("player_escorts"), player_escorts)
			or not _restore_escorts(data.get("enemy_escorts"), enemy_escorts)):
		return false
	var occupied := {}
	for ship: Dictionary in [player, enemy] + player_escorts + enemy_escorts:
		if not fleet_mode or ship.hull > 0:
			if occupied.has(ship.cell): return false
			occupied[ship.cell] = true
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
		reasons.append_array(["escaped", "fleet_defeated", "flagship_sunk", "flagship_boarded"])
	if reason not in reasons or not _valid_integer(duel_seed, -1, 0xffffffff):
		return false
	if (result == "draw") != (reason == "sunset") or (result == "draw" and clock < sunset):
		return false
	var player_lost: bool = player.hull <= 0 or player.crew <= 0 or reason == "duel_loss"
	var enemy_lost: bool = not ([enemy] + enemy_escorts).any(_alive) or reason == "surrender"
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
	var variant: Variant = data.get("duel_variant") if fleet_mode else "hayreddin"
	var attributes: Variant = data.get("duel_attributes", {})
	var enemy_attributes: Variant = data.get("duel_enemy", {}) if fleet_mode else {}
	var duel_rules: Variant = data.get("duel_rules", {}) if fleet_mode else {}
	var win_by_flagship: Variant = data.get("win_by_flagship", false) if fleet_mode else false
	var piracy_fame: Variant = data.get("piracy_fame") if fleet_mode else 0
	var gold: Variant = data.get("gold") if fleet_mode else 0
	if not _valid_integer(active_ship, 0, player_escorts.size()) or variant not in ["", "antonio", "catalina", "rudolf", "hayreddin", "generic"]:
		return false
	if (challenged or data.has("duel")) and variant == "":
		return false
	if result.is_empty() and not _alive(([player] + player_escorts)[int(active_ship)]):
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
	var restored_duel: Duel
	if data.has("duel"):
		if pending or challenged or not data.duel is Dictionary:
			return false
		restored_duel = Duel.new(0, {}, variant, 100, enemy_attributes, duel_rules)
		if not restored_duel.restore_state(data.duel) or not restored_duel.snapshot().result.is_empty() or restored_duel.snapshot().opponent_name != variant:
			return false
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
	_player_escorts = player_escorts
	_enemy_escorts = enemy_escorts
	_active_ship = int(active_ship)
	_duel_variant = variant
	_opponent_level = int(opponent_level)
	_combat_experience = int(combat_experience)
	_settlement_power = int(settlement_power) if settlement_power >= 0 else mini(MAX_TRACKED, _enemy_hull_total())
	_duel_attributes = _validated_duel_attributes(attributes)
	_duel_enemy = _validated_duel_attributes(enemy_attributes)
	_duel_rules = _validated_duel_rules(duel_rules)
	_win_by_flagship = win_by_flagship
	_piracy_fame = int(piracy_fame)
	_gold = int(gold)
	_settlement_claimed = data.get("settlement_claimed", false)
	_battle_clock = int(clock)
	_sunset_clock = int(sunset)
	_clock_per_turn = int(clock_step)
	return true


func _expected_fleet_resolution(result: String, reason: String, player: Dictionary) -> String:
	match result:
		"win":
			return "surrender" if reason == "surrender" else "fleet_defeated"
		"loss":
			if reason == "duel_loss":
				return reason
			return "flagship_sunk" if player.hull == 0 else "flagship_boarded"
		"retreat":
			return "escaped"
		"draw":
			return "sunset"
	return ""


func _restore_escorts(raw: Variant, output: Array[Dictionary]) -> bool:
	if not raw is Array or raw.size() >= FLEET_LIMIT:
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
		var next := destination + direction
		if not _on_board(next) or occupied.has(next):
			break
		destination = next
	return destination


func _distance(a: Vector2i, b: Vector2i) -> int:
	var delta := a - b
	return maxi(maxi(absi(delta.x), absi(delta.y)), absi(delta.x + delta.y))


func _on_board(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < WIDTH and cell.y >= 0 and cell.y < HEIGHT


func _at_edge(cell: Vector2i) -> bool:
	return cell.x in [0, WIDTH - 1] or cell.y in [0, HEIGHT - 1]
