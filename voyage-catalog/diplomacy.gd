extends RefCounted

const PIRATE_FLAG := 6
const INITIAL_STANDING := 100
const COURAGE := {"joao":82, "catalina":92, "otto":86, "ernst":53, "pietro":61, "ali":42}
const RIVALS := [2, 6, 4, 1, 2, 0, 1]
const INITIAL_RELATIONS := [
	[100,85,30,50,70,50,40], [85,100,35,45,65,50,20],
	[30,35,100,55,25,50,70], [50,45,55,100,50,60,60],
	[70,65,25,50,100,50,30], [50,50,50,60,50,100,60],
	[40,20,70,60,30,60,100],
]
const POLICIES := [
	[0,37,0,0,1,0,0], [33,0,0,0,1,0,0], [0,0,0,0,18,1,0],
	[1,1,0,0,1,1,0], [0,1,18,0,0,0,0], [0,0,0,1,1,0,0],
	[0,0,0,0,0,0,0],
]

var pirate_flag := false
var allegiance := -1
var requested_asylum := -1
var _guard_seed := randi()
var _royal_gold: Array = [0,0,0,0,0,0]
var _royal_ship_stock: Array = [0,0,0,0,0,0]
var _royal_ship_models: Array = [0,0,0,0,0,0]
var _standing: Array = [100,100,100,100,100,100]
var _relations: Array = INITIAL_RELATIONS.duplicate(true)


func standing(nation: int) -> int:
	return int(_standing[nation]) if nation >= 0 and nation < PIRATE_FLAG else INITIAL_STANDING


func request_asylum(issuer: int, current_flag: int) -> bool:
	if issuer < 0 or issuer >= PIRATE_FLAG or issuer == current_flag: return false
	requested_asylum = issuer
	return true


func confirm_asylum(issuer: int) -> bool:
	if requested_asylum < 0 or requested_asylum != issuer: return false
	allegiance = issuer
	pirate_flag = false
	requested_asylum = -1
	_royal_gold[issuer]=0
	_royal_ship_models[issuer]=0
	return true


func relation(first: int, second: int) -> int:
	return int(_relations[first][second]) if _country_valid(first) and _country_valid(second) else 0


func _change_relation(first: int, second: int, adjustment: int) -> void:
	var current := clampi(relation(first, second) + adjustment, 0, 100)
	_relations[first][second] = current
	_relations[second][first] = current


func deliver_envoy(first: int, second: int, treaty: bool) -> void:
	if _country_valid(first) and _country_valid(second) and first != second:
		_change_relation(first, second, 10 if treaty else 5)


func switch_alliance(previous: int, current: int) -> void:
	if previous >= 0 and previous < PIRATE_FLAG:
		_standing[previous] = maxi(0, standing(previous) - 5)
	if current >= 0 and current < PIRATE_FLAG:
		_standing[current] = mini(200, standing(current) + 5)


@warning_ignore("integer_division")
func accrue_royal_aid(nation: int, revenue: int, rank: int) -> void:
	var personal := standing(nation)
	if personal < 70:
		_royal_gold[nation] = 0
		_royal_ship_stock[nation] = 0
		_royal_ship_models[nation] = 0
	elif personal >= 130:
		var assistance := revenue * rank
		_royal_gold[nation] = mini(100, int(_royal_gold[nation]) + assistance / 3000)
		var ship_grant := assistance / 4000
		_royal_ship_models[nation] = mini(7, ship_grant)
		_royal_ship_stock[nation] = mini(255, int(_royal_ship_stock[nation]) + mini(10, ship_grant))


func royal_gold(nation: int) -> int:
	return int(_royal_gold[nation]) * 1000


func royal_ship(nation: int) -> int:
	return int(_royal_ship_models[nation]) if int(_royal_ship_stock[nation]) > 0 else -1


func claim_royal_gold(nation: int) -> void:
	_royal_gold[nation] = 0


func claim_royal_ship(nation: int) -> void:
	_royal_ship_stock[nation] -= 1


@warning_ignore("integer_division")
func roll_guard_response(nation: int, captain: String, combat: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = _guard_seed
	var suspicion := rng.randi_range(0, 99)
	var escape := rng.randi_range(0, 149)
	_guard_seed = rng.randi()
	return guard_response(nation, captain, combat, suspicion, escape)


func guard_response(nation: int, captain: String, combat: int, suspicion_roll: int, escape_roll: int) -> String:
	if nation < 0 or nation >= PIRATE_FLAG: return ""
	var personal_attitude := standing(nation)
	if personal_attitude > 80 or suspicion_roll <= personal_attitude: return ""
	var courage: int = COURAGE.get(captain, 50)
	var resistance := courage + courage * combat / 100
	if escape_roll <= resistance: return "escape"
	_standing[nation] = INITIAL_STANDING
	return "fine"


func _privateer_class(flag: int, opponent: int, licensed: bool) -> int:
	if not licensed: return 0
	var classification := 1
	if relation(flag, opponent) <= 40: classification = 2
	if int(POLICIES[opponent][flag]) & 16: classification = 3
	if opponent == int(RIVALS[flag]): classification = 4
	if relation(flag, opponent) >= 60: classification = 5
	if int(POLICIES[flag][opponent]) & 32: classification = 6
	return classification


func victory_fame(base: int, flag: int, opponent: int, licensed: bool) -> int:
	if base <= 200 or not _country_valid(flag) or not _country_valid(opponent): return base
	var multiplier := 3 if flag == PIRATE_FLAG else 1
	if flag != PIRATE_FLAG:
		multiplier = [1,1,2,3,4,1,1][_privateer_class(flag, opponent, licensed)]
	return 200 + (base - 200) * multiplier


# The three supplied rolls correspond to the national, foreign personal and home personal updates.
@warning_ignore("integer_division")
func record_victory(flag: int, opponent: int, licensed: bool, rolls: Vector3i) -> int:
	if not _country_valid(flag) or not _country_valid(opponent): return 0
	_change_relation(flag, opponent, -3 - clampi(rolls.x, 0, 4))
	var classification := _privateer_class(flag, opponent, licensed)
	var foreign_weight: int = [30,30,10,6,3,90,60][classification]
	var home_weight: int = [1,1,2,3,4,-1,-1][classification]
	if opponent < PIRATE_FLAG:
		var foreign_loss := (10 + clampi(rolls.y, 0, 4)) * foreign_weight / 30
		_standing[opponent] = maxi(0, standing(opponent) - foreign_loss)
	if flag == PIRATE_FLAG: return 0
	var home_roll := clampi(rolls.z, 0, 4)
	if flag != opponent:
		_standing[flag] = clampi(standing(flag) + (5 + home_roll) * home_weight, 0, 200)
		return 0
	_standing[flag] = maxi(0, standing(flag) - 10 - home_roll)
	if standing(flag) <= 40:
		pirate_flag = true
		return 2
	return int(standing(flag) <= 70)


func save_state() -> Dictionary:
	return {"pirate_flag":pirate_flag, "allegiance":allegiance, "requested_asylum":requested_asylum,
		"guard_seed":_guard_seed, "standing":_standing.duplicate(), "relations":_relations.duplicate(true),
		"royal_gold":_royal_gold.duplicate(), "royal_ship_stock":_royal_ship_stock.duplicate(),
		"royal_ship_models":_royal_ship_models.duplicate()}


func restore(data: Dictionary) -> bool:
	var wanted_flag: Variant = data.get("pirate_flag")
	var wanted_allegiance: Variant = data.get("allegiance",-1)
	var wanted_asylum: Variant = data.get("requested_asylum",-1)
	var wanted_standing: Variant = data.get("standing")
	var guard_seed: Variant = data.get("guard_seed", 0)
	if not _integer_range(guard_seed, 0, 0xffffffff): return false
	var wanted_relations: Variant = data.get("relations")
	var wanted_gold: Variant = data.get("royal_gold",[0,0,0,0,0,0])
	var wanted_stock: Variant = data.get("royal_ship_stock",[0,0,0,0,0,0])
	var wanted_models: Variant = data.get("royal_ship_models",[0,0,0,0,0,0])
	if not wanted_flag is bool or not _valid_row(wanted_standing, PIRATE_FLAG, 200):
		return false
	if not _integer_range(wanted_allegiance,-1,PIRATE_FLAG-1) or not _integer_range(wanted_asylum,-1,PIRATE_FLAG-1):
		return false
	if not _valid_row(wanted_gold,6,100) or not _valid_row(wanted_stock,6,255) or not _valid_row(wanted_models,6,7):
		return false
	if not wanted_relations is Array or wanted_relations.size() != PIRATE_FLAG + 1:
		return false
	for row in wanted_relations:
		if not _valid_row(row, PIRATE_FLAG + 1, 100): return false
	for first in wanted_relations.size():
		for second in first:
			if wanted_relations[first][second] != wanted_relations[second][first]: return false
	pirate_flag = wanted_flag
	_guard_seed = int(guard_seed)
	allegiance = int(wanted_allegiance)
	requested_asylum = int(wanted_asylum)
	_standing = _integer_values(wanted_standing)
	_royal_gold = _integer_values(wanted_gold)
	_royal_ship_stock = _integer_values(wanted_stock)
	_royal_ship_models = _integer_values(wanted_models)
	_relations = []
	for row in wanted_relations:
		_relations.append(_integer_values(row))
	return true


static func _integer_values(row: Array) -> Array:
	var values: Array[int] = []
	for value in row:
		values.append(int(value))
	return values


static func _country_valid(nation: int) -> bool:
	return nation >= 0 and nation <= PIRATE_FLAG


static func _valid_row(row: Variant, length: int, maximum: int) -> bool:
	if not row is Array or row.size() != length: return false
	for entry in row:
		if not _integer_range(entry,0,maximum):
			return false
	return true


static func _integer_range(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= minimum and value <= maximum and value == int(value)
