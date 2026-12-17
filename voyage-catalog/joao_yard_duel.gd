extends RefCounted

const Outfitter := preload("res://outfitter.gd")
const VoyageMusic := preload("res://voyage_music.gd")

const ATTACK_NAMES := ["突刺", "劈砍", "重击"]
const DEFENSE_NAMES := ["招架", "格挡", "闪避"]
# The Japanese MD duel uses weapon and defense tables at ROM offsets 0x90e64 and 0x90e8e.
const WEAPON_POWER := [[2, 2, 2], [4, 2, 1], [1, 4, 2], [2, 1, 4], [4, 2, 1], [2, 4, 2], [1, 2, 4]]
const DEFENSE_EFFECT := [[4, 1, 2], [2, 4, 1], [1, 2, 4]]
const NPC_ATTACK := [[3, 6], [6, 7], [2, 7], [2, 3]]
const NPC_DEFENSE := [[2, 3], [2, 7], [2, 7], [6, 7]]
const JOAO := {"strength": 82, "fencing": 1, "weapon": 0, "family": 0, "armor": 0}
const ANTONIO := {"strength": 80, "fencing": 16, "weapon": 25, "family": 0, "armor": 20}
const CATALINA := {"strength": 92, "fencing": 10, "weapon": 20, "family": 2, "armor": 30}
const HAYREDDIN := {"strength": 93, "fencing": 32, "weapon": 25, "family": 1, "armor": 40}
const EXCHANGES := 20

# The MD hit flash lasts eight frames and advances the shared generator
# twice per frame. A blocked blow skips the flash. Keep this independent
# of rendering speed, including when combat animations are skipped.
const HIT_RANDOM_DRAWS := 16
var _advance_hit_rng := true
var _player: Array = []
var _opponent: Array = []
var _opponent_card: Array = []
var _opponent_name := "antonio"
var _player_defends_first := false
var _draw_at_limit := false
var _enemy: Dictionary
var _joao: Dictionary
var _weapon_name := ""
var _step := 0
var _score := 100
var _result := ""
var _last_exchange: Dictionary = {}
var _rng := 0


func _init(seed_value: int = -1, joao_attributes: Dictionary = {}, opponent_name := "antonio", initial_score := 100,
		enemy_attributes: Dictionary = {}, rules: Dictionary = {}) -> void:
	if opponent_name in ["catalina", "rudolf", "hayreddin", "generic", "matthew"]:
		_opponent_name = opponent_name
	_player_defends_first = bool(rules.get("player_defends_first", _opponent_name in ["catalina", "hayreddin"]))
	_draw_at_limit = bool(rules.get("draw_at_limit", _player_defends_first))
	_score = clampi(initial_score, 1, 199) if _player_defends_first or _draw_at_limit else 100
	# Rudolf's native duel also uses captain record 60.
	var enemy_profile: Dictionary = {"catalina": CATALINA, "hayreddin": HAYREDDIN}.get(_opponent_name, ANTONIO)
	_enemy = enemy_profile.duplicate()
	for key in _enemy:
		_enemy[key] = clampi(int(enemy_attributes.get(key, _enemy[key])), 0, 255)
	_enemy.family = clampi(_enemy.family, 0, WEAPON_POWER.size() - 1)
	_rng = (randi() if seed_value == -1 else seed_value) & 0xffffffff
	_joao = JOAO.duplicate()
	for key in _joao:
		_joao[key] = clampi(int(joao_attributes.get(key, _joao[key])), 0, 255)
	_joao["family"] = clampi(_joao["family"], 0, WEAPON_POWER.size() - 1)
	var equipped_weapon: Variant = joao_attributes.get("equipped_weapon")
	if equipped_weapon == null and joao_attributes.get("rapier_equipped", false) == true:
		equipped_weapon = "刺剑"
	if equipped_weapon is String:
		var weapon := Outfitter.identify(equipped_weapon)
		if Outfitter.is_weapon(weapon):
			_joao["weapon"] = weapon.detail
			_joao["family"] = weapon.kind
			_weapon_name = str(weapon.name)
	for index in 12:
		var card := _draw_card()
		if index < 6:
			_player.append(card)
		else:
			_opponent.append(card)
	_opponent_card = _choose_enemy_card(not _player_defends_first)


func snapshot() -> Dictionary:
	var attack := (_step % 2 == 0) != _player_defends_first
	var cards: Array[Dictionary] = []
	if _result.is_empty():
		for card in _player:
			cards.append(_visible_card(card, attack))
	return {
		"round": mini(_divide(_step, 2) + 1, 10),
		"phase": "attack" if attack else "defense",
		"joao_score": _score,
		"antonio_score": 200 - _score,
		"opponent_name": _opponent_name,
		"joao_weapon": _equipped_weapon_name(),
		"cards": cards,
		"result": _result,
		"last_exchange": _last_exchange.duplicate(true),
	}


func choose(index: int) -> bool:
	if not _result.is_empty() or index < 0 or index >= _player.size():
		return false
	var player_attacks := (_step % 2 == 0) != _player_defends_first
	var opponent_card := _opponent_card
	var player_card: Array = _player[index]
	_player[index] = _draw_card()
	var attacker := _joao if player_attacks else _enemy
	var defender := _enemy if player_attacks else _joao
	var attack_card := player_card if player_attacks else opponent_card
	var defense_card := opponent_card if player_attacks else player_card
	var damage := _damage(attacker, defender, attack_card, defense_card)
	var before := _score
	_score = clampi(_score + (damage if player_attacks else -damage), 0, 200)
	_last_exchange = {
		"player_card": _visible_card(player_card, player_attacks),
		"opponent_card": _visible_card(opponent_card, not player_attacks),
		"score_change": _score - before,
	}
	_step += 1
	VoyageMusic.sfx("duel_evade" if damage <= 0 else "duel_hit")
	if _score == 0 or _score == 200 or _step == EXCHANGES:
		_result = _outcome(_score)
	else:
		if damage > 0 and _advance_hit_rng:
			for draw in HIT_RANDOM_DRAWS:
				_random_below(1)
		_opponent_card = _choose_enemy_card(not player_attacks)
	return true


func save_state() -> Dictionary:
	return {
		"advance_hit_rng": _advance_hit_rng,
		"player": _player.duplicate(true), "opponent": _opponent.duplicate(true),
		"opponent_card": _opponent_card.duplicate(),
		"joao": _joao.duplicate(), "step": _step, "score": _score, "rng": _rng,
		"result": _result, "last_exchange": _last_exchange.duplicate(true), "weapon_name": _weapon_name,
	}


func restore_state(data: Dictionary) -> bool:
	var player: Variant = data.get("player")
	var opponent: Variant = data.get("opponent")
	var opponent_card: Variant = data.get("opponent_card")
	var joao: Variant = data.get("joao")
	var exchange: Variant = data.get("last_exchange")
	if not _valid_hand(player) or not _valid_hand(opponent) or not _valid_card(opponent_card) or not joao is Dictionary or not exchange is Dictionary:
		return false
	for key in JOAO:
		if not key in joao or not _valid_number(joao[key], 0, 255):
			return false
	if not _valid_number(joao["family"], 0, WEAPON_POWER.size() - 1):
		return false
	var weapon_name: Variant = data.get("weapon_name", "")
	if not weapon_name is String:
		return false
	if not weapon_name.is_empty():
		var weapon := Outfitter.identify(weapon_name)
		if not Outfitter.is_weapon(weapon) or int(weapon.detail) != int(joao.weapon) or int(weapon.kind) != int(joao.family):
			return false
	if not _valid_number(data.get("step"), 0, EXCHANGES) or not _valid_number(data.get("score"), 0, 200) or not _valid_number(data.get("rng"), 0, 0xffffffff):
		return false
	var step := int(data["step"])
	var score := int(data["score"])
	if not _valid_exchange(exchange, step, score):
		return false
	var result := ""
	if score == 0 or score == 200 or step == EXCHANGES:
		result = _outcome(score)
	if data.get("result") != result:
		return false
	# A duel saved before this change must finish on its old card sequence.
	if not data.get("advance_hit_rng", false) is bool:
		return false
	_advance_hit_rng = data.get("advance_hit_rng", false)
	_player = player.map(func(card): return [int(card[0]), int(card[1])])
	_opponent = opponent.map(func(card): return [int(card[0]), int(card[1])])
	_opponent_card = [int(opponent_card[0]), int(opponent_card[1])]
	_joao = JOAO.duplicate()
	for key in JOAO:
		_joao[key] = int(joao[key])
	_weapon_name = weapon_name
	_step = step
	_score = score
	_rng = int(data["rng"])
	_result = result
	_last_exchange = {}
	if step > 0:
		_last_exchange = {
			"player_card": {"action": exchange.player_card.action, "value": int(exchange.player_card.value)},
			"opponent_card": {"action": exchange.opponent_card.action, "value": int(exchange.opponent_card.value)},
			"score_change": int(exchange.score_change),
		}
	return true


func _outcome(score: int) -> String:
	if _opponent_name=="matthew" and score==100:return "draw"
	if _draw_at_limit and score > 0 and score < 200: return "draw"
	return "win" if score > 100 else "loss"

func _choose_enemy_card(player_attacks: bool) -> Array:
	var thresholds: Array
	# The CPU's defense is weighted by its armor, and its attacks by weapon family.
	if player_attacks:
		thresholds = NPC_DEFENSE[mini(_divide(_enemy["armor"], 20), 3)]
	else:
		var family := int(_enemy.family)
		thresholds = NPC_ATTACK[family if family < NPC_ATTACK.size() else 0]
	var roll := _random_below(10)
	var desired := 0
	if roll > int(thresholds[1]):
		desired = 2
	elif roll >= int(thresholds[0]):
		desired = 1
	# The ROM partially sorts Antonio's hand, then chooses the first matching type.
	for index in 4:
		var strongest := index
		for candidate in range(index + 1, 6):
			if int(_opponent[candidate][1]) > int(_opponent[strongest][1]):
				strongest = candidate
		if strongest != index:
			var swap: Array = _opponent[index]
			_opponent[index] = _opponent[strongest]
			_opponent[strongest] = swap
	var chosen := 0
	for index in 6:
		if int(_opponent[index][0]) == desired:
			chosen = index
			break
	var card: Array = _opponent[chosen]
	_opponent[chosen] = _draw_card()
	return card


func _damage(attacker: Dictionary, defender: Dictionary, attack: Array, defense: Array) -> int:
	var attack_type := int(attack[0])
	var defense_type := int(defense[0])
	var effect: int = DEFENSE_EFFECT[attack_type][defense_type]
	if effect == 4:
		return 0
	var attack_skill := mini(_divide(3 * int(attacker["fencing"]) + int(attacker["strength"]), 4), 100)
	var weapon_bonus := mini(_divide(int(WEAPON_POWER[int(attacker["family"])][attack_type]) * int(attacker["weapon"]), 2), 80)
	var attack_power := mini(_divide(attack_skill * (20 + weapon_bonus), 100), 100)
	var defense_skill := mini(_divide(3 * mini(int(defender["fencing"]), 20) + int(defender["strength"]), 4), 40)
	var armor_bonus := mini(int(defender["armor"]), 70)
	var defense_power := mini(_divide(defense_skill * (30 + armor_bonus), 100), 40)
	attack_power = _vary_power(attack_power)
	defense_power = _vary_power(defense_power)
	var damage := _divide(attack_power * 100, 1 + effect * (attack_power + defense_power)) + _random_below(int(attacker["fencing"]))
	return _divide(damage * (8 + int(attack[1])), 8 + int(defense[1]))


func _vary_power(power: int) -> int:
	return _divide(4 * power, 5) + _random_below(_divide(power, 5)) + 1


func _equipped_weapon_name() -> String:
	if not _weapon_name.is_empty():
		return _weapon_name
	# Older saves can have the rating and family without the item name.
	for id in Outfitter.DATA.data.items.size():
		var candidate := Outfitter.item(id)
		if Outfitter.is_weapon(candidate) and _joao.weapon == candidate.detail and _joao.family == candidate.kind:
			return candidate.name
	return ""


func _draw_card() -> Array:
	return [_random_below(3), _random_below(9)]


func _visible_card(card: Array, attack: bool) -> Dictionary:
	var names := ATTACK_NAMES if attack else DEFENSE_NAMES
	return {"action": names[int(card[0])], "value": 1 + int(card[1])}


func _random_below(limit: int) -> int:
	if limit == 0:
		return 0
	# Use the original generator with a saved duel seed so loading reproduces the next exchange.
	_rng = (_rng * 0x41c64e6d + 0x3039) & 0xffffffff
	return ((_rng >> 16) & 0x7fff) % limit


func _valid_hand(hand: Variant) -> bool:
	if not hand is Array or hand.size() != 6:
		return false
	for card in hand:
		if not _valid_card(card):
			return false
	return true


func _valid_card(card: Variant) -> bool:
	return card is Array and card.size() == 2 and _valid_number(card[0], 0, 2) and _valid_number(card[1], 0, 8)


func _valid_exchange(exchange: Dictionary, step: int, score: int) -> bool:
	if step == 0:
		return exchange.is_empty()
	var player_attacked := (step % 2 == 1) != _player_defends_first
	var player_names := ATTACK_NAMES if player_attacked else DEFENSE_NAMES
	var opponent_names := DEFENSE_NAMES if player_attacked else ATTACK_NAMES
	if not _valid_visible_card(exchange.get("player_card"), player_names) or not _valid_visible_card(exchange.get("opponent_card"), opponent_names):
		return false
	var change: Variant = exchange.get("score_change")
	if player_attacked:
		return _valid_number(change, 0, score)
	return _valid_number(change, score - 200, 0)


func _valid_visible_card(card: Variant, names: Array) -> bool:
	return card is Dictionary and card.get("action") in names and _valid_number(card.get("value"), 1, 9)


func _valid_number(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and value >= minimum and value <= maximum and int(value) == value


@warning_ignore("integer_division")
func _divide(numerator: int, denominator: int) -> int:
	return numerator / denominator
