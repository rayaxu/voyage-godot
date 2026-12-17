class_name UW2DeckDuelEngine
extends RefCounted

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Outfitter := preload("res://outfitter.gd")
const Experience := preload("res://voyage_experience.gd")
const Bus := preload("res://uw2_core/story/event_bus.gd")

const HAND_SIZE := 6
const MAX_EXCHANGES := 20
const MAX_BALANCE := 200
const ATTACKS := [&"thrust", &"swing", &"heavy"]
const DEFENSES := [&"counter", &"block", &"dodge"]
# Deck and story battles show the same six cards. Keep the command IDs
# stable and use the story names already stored by the classic duel saves.
const StoryDuel := preload("res://joao_yard_duel.gd")
const ATTACK_NAMES := StoryDuel.ATTACK_NAMES
const DEFENSE_NAMES := StoryDuel.DEFENSE_NAMES
# MD order is thrust / slash / heavy against parry / block / dodge.
const DEFENSE_EFFECT := [[4, 1, 2], [2, 4, 1], [1, 2, 4]]
const WEAPON_POWER := [[2, 2, 2], [4, 2, 1], [1, 4, 2], [2, 1, 4]]
const CPU_ATTACK := [[3, 6], [6, 7], [2, 7], [2, 3]]
const CPU_DEFENSE := [[2, 3], [2, 7], [2, 7], [6, 7]]
const CPU_WEAPONS := [15, 7, 13, 12, 14, 11]
const CPU_ARMOR := [17, 18, 19, 19]

var _player: Dictionary
var _enemy: Dictionary
var _hand: Array = []
var _enemy_hand: Array = []
var _enemy_card: Array = []
var _rng := 0
var _step := 0
var _balance := 100
var _stamina: Array[int] = [100, 100]
var _player_attacks := true
var _allow_flee := true
var _draw_at_limit := true
var _last_exchange := {}
var _outcome := ""
var _duel_id := ""
var _continuation_id := ""
var _world_sequence := -1
var _world_captain := ""
var _events: Bus


static func start(state: State, opponent_id: String, seed_val := 0, rules: Dictionary = {}, events: Bus = null) -> UW2DeckDuelEngine:
	if state == null or opponent_id == state.admiral_id() or not state.officers.has(opponent_id):
		return null
	var sequence: Variant = state.flags.get("duel_sequence", 0)
	if not Catalog.integer(sequence, 0, State.MAX_SEQUENCE - 1):
		return null
	var duel := from_fighters(fighter(state, state.admiral_id()), fighter(state, opponent_id, true), seed_val,
		rules.merged({"duel_id": "duel/%s/%d" % [state.captain_id, int(sequence) + 1]}, true))
	duel._world_sequence = int(sequence)
	duel._world_captain = state.captain_id
	duel._events = events
	return duel


static func from_fighters(player: Dictionary, enemy: Dictionary, seed_val := 0, rules: Dictionary = {}) -> UW2DeckDuelEngine:
	var duel := new()
	duel._player = _normalize(player)
	duel._enemy = _normalize(enemy)
	duel._rng = seed_val & 0xffffffff
	duel._player_attacks = not bool(rules.get("player_defends_first", false))
	duel._allow_flee = bool(rules.get("allow_flee", true))
	duel._draw_at_limit = bool(rules.get("draw_at_limit", true))
	duel._balance = clampi(int(rules.get("initial_balance", 100)), 1, MAX_BALANCE - 1)
	duel._stamina.assign([duel._player.stamina, duel._enemy.stamina])
	duel._duel_id = str(rules.get("duel_id", ""))
	duel._continuation_id = str(rules.get("continuation_id", ""))
	for index in HAND_SIZE:
		duel._hand.append(duel._draw_card())
	for index in HAND_SIZE:
		duel._enemy_hand.append(duel._draw_card())
	duel._enemy_card = duel._pick_enemy_card()
	return duel


## Load M1 officer stats and outfitter item ratings. NPC equipment can be specified
## on the officer record, otherwise it is selected by the reference level table.
@warning_ignore("integer_division")
static func fighter(state: State, officer_id: String, npc := false) -> Dictionary:
	var officer: Dictionary = state.officers.get(officer_id, {})
	var stats: Dictionary = officer.get("stats", {})
	var level := clampi(int(stats.get("战斗等级", 1)), 1, 100)
	var navigation := clampi(int(stats.get("航海等级", 1)), 1, 100)
	var weapon_id := -1
	var armor_id := -1
	if npc:
		var weapon_slot := mini(level, 24) / 8 if level < 24 else 3 + navigation % 3
		weapon_id = int(officer.get("equipped_weapon", CPU_WEAPONS[weapon_slot]))
		armor_id = int(officer.get("equipped_armor", CPU_ARMOR[mini(navigation, 24) / 8]))
	elif officer_id == state.admiral_id():
		var weapon: Variant = state.flags.get("equipped_weapon", -1)
		var armor: Variant = state.flags.get("equipped_armor", -1)
		weapon_id = int(weapon) if weapon in state.inventory else -1
		armor_id = int(armor) if armor in state.inventory else -1
	return {
		"id": officer_id, "name": officer.get("name", ""), "weapon_id": weapon_id, "armor_id": armor_id,
		"combat_level": level, "navigation": navigation, "swordsmanship": int(stats.get("剑术", 50)),
		"courage": int(stats.get("勇气", 50)), "stamina": int(stats.get("体力", 100)), "luck": int(stats.get("运气", 50)),
	}


@warning_ignore("integer_division")
static func _normalize(data: Dictionary) -> Dictionary:
	var weapon := Outfitter.item(int(data.get("weapon_id", -1)))
	var armor := Outfitter.item(int(data.get("armor_id", -1)))
	var swordsmanship := clampi(int(data.get("swordsmanship", 50)), 0, 100)
	var level := clampi(int(data.get("combat_level", 1)), 1, 100)
	var armed := Outfitter.is_weapon(weapon)
	var armored := Outfitter.is_armor(armor)
	return {"id": str(data.get("id", "")), "name": str(data.get("name", "")),
		"weapon_id": int(weapon.id) if armed else -1, "armor_id": int(armor.id) if armored else -1,
		"weapon": int(weapon.detail) if armed else 0, "family": int(weapon.kind) if armed else 0,
		"armor": int(armor.detail) if armored else 0,
		"stamina": clampi(int(data.get("stamina", 100)), 1, MAX_BALANCE),
		"swordsmanship": swordsmanship, "combat_level": level,
		"fencing": clampi(int(data.get("fencing", (level * swordsmanship + 50) / 100)), 0, 100),
		"courage": clampi(int(data.get("courage", 50)), 0, 100),
		"navigation": clampi(int(data.get("navigation", 1)), 1, 100), "luck": clampi(int(data.get("luck", 50)), 0, 100),
	}


static func matchup(attack_type: int, defense_type: int) -> int:
	if attack_type not in range(3) or defense_type not in range(3):
		return -1
	return int(DEFENSE_EFFECT[attack_type][defense_type])


func select_card(idx: int) -> Dictionary:
	if not _outcome.is_empty() or _hand.is_empty() or idx < 0 or idx >= HAND_SIZE:
		return {"ok": false, "code": "invalid_card"}
	return _exchange(idx)


@warning_ignore("integer_division")
func attempt_flee() -> Dictionary:
	if not _allow_flee or not _outcome.is_empty() or _hand.is_empty():
		return {"ok": false, "code": "flee_unavailable"}
	var chance := clampi(20 + (int(_player.courage) - int(_enemy.courage)) / 2 \
		+ (int(_player.luck) + int(_player.navigation)) / 4 + (_balance - 100) / 4, 5, 90)
	var roll := _draw(100)
	if roll < chance:
		_outcome = "fled"
		return {"ok": true, "code": "escaped", "chance": chance, "roll": roll, "outcome": _outcome}
	# A failed escape uses the weakest card to defend against the pursuit.
	if _player_attacks:
		_player_attacks = false
		_enemy_card = _pick_enemy_card()
	var weakest := 0
	for idx in range(1, HAND_SIZE):
		if int(_hand[idx][1]) < int(_hand[weakest][1]):
			weakest = idx
	var played := _exchange(weakest)
	played.merge({"code": "flee_blocked", "chance": chance, "roll": roll}, true)
	return played


func _exchange(idx: int) -> Dictionary:
	var player_card: Array = _hand[idx]
	_hand[idx] = _draw_card()
	var attack: Array = player_card if _player_attacks else _enemy_card
	var defense: Array = _enemy_card if _player_attacks else player_card
	var attacker := _player if _player_attacks else _enemy
	var defender := _enemy if _player_attacks else _player
	var defender_index := int(_player_attacks)
	var damage := _damage(attacker, defender, attack, defense)
	var old_balance := _balance
	_stamina[defender_index] = maxi(0, _stamina[defender_index] - damage)
	_balance = clampi(_balance + (damage if _player_attacks else -damage), 0, MAX_BALANCE)
	_last_exchange = {"player_card": _visible(player_card, _player_attacks), "opponent_card": _visible(_enemy_card, not _player_attacks),
		"attacker": "player" if _player_attacks else "enemy", "matchup": matchup(attack[0], defense[0]),
		"damage": damage, "balance_change": _balance - old_balance, "stamina_after": _stamina.duplicate(),
	}
	_step += 1
	if _balance == 0 or _stamina[0] == 0:
		_outcome = "loss"
	elif _balance == MAX_BALANCE or _stamina[1] == 0:
		_outcome = "win"
	elif _step == MAX_EXCHANGES:
		_outcome = "draw" if _draw_at_limit or _balance == 100 else ("win" if _balance > 100 else "loss")
	else:
		_player_attacks = not _player_attacks
		if damage > 0:
			for draw in StoryDuel.HIT_RANDOM_DRAWS:
				_draw(1)
		_enemy_card = _pick_enemy_card()
	return {"ok": true, "code": "exchanged", "outcome": _outcome, "exchange": _last_exchange.duplicate(true)}


@warning_ignore("integer_division")
func _damage(attacker: Dictionary, defender: Dictionary, attack: Array, defense: Array) -> int:
	var effect := matchup(attack[0], defense[0])
	if effect == 4:
		return 0
	var attack_skill := mini((3 * int(attacker.fencing) + int(attacker.courage)) / 4, 100)
	var bonus := mini(int(WEAPON_POWER[attacker.family][attack[0]]) * int(attacker.weapon) / 2, 80)
	var attack_power := _vary(mini(attack_skill * (20 + bonus) / 100, 100))
	var defense_skill := mini((3 * mini(defender.fencing, 20) + int(defender.courage)) / 4, 40)
	var defense_power := _vary(mini(defense_skill * (30 + mini(defender.armor, 70)) / 100, 40))
	var damage := attack_power * 100 / (1 + effect * (attack_power + defense_power)) + _draw(attacker.fencing)
	return damage * (8 + int(attack[1])) / (8 + int(defense[1]))


@warning_ignore("integer_division")
func _vary(power: int) -> int:
	return 4 * power / 5 + _draw(power / 5) + 1


@warning_ignore("integer_division")
func _pick_enemy_card() -> Array:
	var thresholds: Array = CPU_DEFENSE[mini(int(_enemy.armor) / 20, 3)] if _player_attacks else CPU_ATTACK[_enemy.family]
	var roll := _draw(10)
	var desired := 0 if roll < int(thresholds[0]) else (2 if roll > int(thresholds[1]) else 1)
	# Selection-sort the four leading cards so ties keep the original hand order.
	for idx in 4:
		var strongest := idx
		for other in range(idx + 1, HAND_SIZE):
			if _enemy_hand[other][1] > _enemy_hand[strongest][1]:
				strongest = other
		if strongest != idx:
			var swap: Array = _enemy_hand[strongest]
			_enemy_hand[strongest] = _enemy_hand[idx]
			_enemy_hand[idx] = swap
	var chosen := 0
	for idx in HAND_SIZE:
		if int(_enemy_hand[idx][0]) == desired:
			chosen = idx
			break
	var card: Array = _enemy_hand[chosen]
	_enemy_hand[chosen] = _draw_card()
	return card


func _draw_card() -> Array:
	return [_draw(3), _draw(9)]


func _draw(limit: int) -> int:
	if limit <= 0:
		return 0
	_rng = (_rng * 0x41c64e6d + 0x3039) & 0xffffffff
	return ((_rng >> 16) & 0x7fff) % limit


static func _visible(card: Array, attacks: bool) -> Dictionary:
	var kind: int = card[0]
	return {"id": str((ATTACKS if attacks else DEFENSES)[kind]), "type": kind,
		"action": (ATTACK_NAMES if attacks else DEFENSE_NAMES)[kind], "value": 1 + int(card[1])}


@warning_ignore("integer_division")
func snapshot() -> Dictionary:
	var cards: Array[Dictionary] = []
	if _outcome.is_empty():
		for card: Array in _hand:
			cards.append(_visible(card, _player_attacks))
	return {"duel_id": _duel_id, "continuation_id": _continuation_id, "phase": "attack" if _player_attacks else "defense",
		"round": mini(1 + _step / 2, MAX_EXCHANGES / 2), "exchange_count": _step, "cards": cards,
		"player": _player.duplicate(true), "enemy": _enemy.duplicate(true), "outcome": _outcome,
		"player_balance": _balance, "enemy_balance": MAX_BALANCE - _balance,
		"stamina": _stamina.duplicate(), "last_exchange": _last_exchange.duplicate(true)}


func result() -> Dictionary:
	if _outcome.is_empty():
		return {}
	var xp := 0 if _outcome == "fled" else int(_enemy.combat_level) * (10 if _outcome == "win" else 3)
	return {"duel_id": _duel_id, "continuation_id": _continuation_id,
		"opponent_id": _enemy.id, "outcome": _outcome, "exchange_count": _step,
		"stamina": _stamina.duplicate(), "player_balance": _balance, "combat_xp": xp}


## Standalone/story duels can commit once. Naval duels are owned by the battle.
func apply_result(state: State) -> Dictionary:
	if _events != null and _events.is_dispatching():
		return {"ok": false, "code": "reentrant_dispatch"}
	var summary := result()
	if summary.is_empty() or state == null or _world_sequence < 0 or state.captain_id != _world_captain:
		return {"ok": false, "code": "unsettled_duel"}
	if state.flags.get("duel_sequence", 0) != _world_sequence or _world_sequence >= State.MAX_SEQUENCE:
		return {"ok": false, "code": "stale_duel"}
	var candidate := State.new()
	if not candidate.from_dict(state.to_dict()):
		return {"ok": false, "code": "invalid_world"}
	award_experience(candidate, candidate.admiral_id(), summary.combat_xp)
	candidate.flags.duel_sequence = _world_sequence + 1
	candidate.flags.last_duel = summary
	if not state.from_dict(candidate.to_dict()):
		return {"ok": false, "code": "invalid_result"}
	if _events != null:
		_events.emit_event(Bus.DUEL_FINISHED, _duel_id, summary)
	return summary.merged({"ok": true, "code": "applied"})


static func award_experience(state: State, officer_id: String, points: int) -> void:
	if points <= 0 or not state.officers.has(officer_id):
		return
	var officer: Dictionary = state.officers[officer_id]
	var advancement := Experience.new(state.captain_id)
	advancement.combat = clampi(int(officer.stats.get("战斗等级", 1)), 1, Experience.MAX_LEVEL)
	advancement.combat_xp = int(officer.get("combat_xp", 0))
	advancement.gain_combat(points)
	officer.stats["战斗等级"] = advancement.combat
	officer.combat_xp = advancement.combat_xp
