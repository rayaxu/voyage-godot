extends RefCounted

const Court := preload("res://court.gd")
const PIRATE_FLAG := 6
const FLAG_COUNT := Court.JAPAN + 1
const LEGACY_NATION_COUNT := 6
const INITIAL_STANDING := 100
const COURAGE := {"joao":82, "catalina":92, "otto":86, "ernst":53, "pietro":61, "ali":42}
const RIVALS := [2, 6, 4, 1, 2, 0, 1, Court.JAPAN, Court.MING]
const INITIAL_RELATIONS := [
	[100,85,30,50,70,50,40,42,55], [85,100,35,45,65,50,20,50,52],
	[30,35,100,55,25,50,70,50,50], [50,45,55,100,50,60,60,50,50],
	[70,65,25,50,100,50,30,50,50], [50,50,50,60,50,100,60,48,52],
	[40,20,70,60,30,60,100,30,30],
	[42,50,50,50,50,48,30,100,32],
	[55,52,50,50,50,52,30,32,100],
]
const POLICIES := [
	[0,37,0,0,1,0,0,0,0], [33,0,0,0,1,0,0,0,0], [0,0,0,0,18,1,0,0,0],
	[1,1,0,0,1,1,0,0,0], [0,1,18,0,0,0,0,0,0], [0,0,0,1,1,0,0,0,0],
	[0,0,0,0,0,0,0,0,0], [0,0,0,0,0,0,0,0,0], [0,0,0,0,0,0,0,0,0],
]

var pirate_flag := false
var allegiance := -1
var asylum_stage := 0
var requested_asylum := -1
var _guard_seed := randi()
var _royal_gold: Array = [0,0,0,0,0,0,0,0,0]
var _royal_ship_stock: Array = [0,0,0,0,0,0,0,0,0]
var _royal_ship_models: Array = [0,0,0,0,0,0,0,0,0]
var _standing: Array = [100,100,100,100,100,100,100,100,100]
var _relations: Array = INITIAL_RELATIONS.duplicate(true)


func adjust_merchant_standing(nation: int, delta: int) -> int:
	if not Court._nation_valid(nation): return 0
	var previous := standing(nation)
	_standing[nation] = clampi(previous + delta, 0, 200)
	return standing(nation) - previous


func standing(nation: int) -> int:
	return int(_standing[nation]) if Court._nation_valid(nation) else INITIAL_STANDING


func request_asylum(issuer: int, current_flag: int) -> bool:
	if not Court._nation_valid(issuer) or issuer == current_flag: return false
	requested_asylum = issuer
	asylum_stage = 1
	return true


func cancel_asylum() -> void:
	requested_asylum = -1
	asylum_stage = 0


func confirm_asylum(issuer: int, previous := -1) -> bool:
	if requested_asylum < 0 or requested_asylum != issuer: return false
	if Court._nation_valid(previous) and previous != issuer and standing(previous) >= 30:
		_standing[previous] -= 30
	_standing[issuer] = clampi(standing(issuer) + 10, 100, 200)
	allegiance = issuer
	pirate_flag = false
	cancel_asylum()
	_royal_gold[issuer]=0
	_royal_ship_stock[issuer]=0
	_royal_ship_models[issuer]=0
	return true


func relation(first: int, second: int) -> int:
	if first == Court.STATELESS or second == Court.STATELESS: return 50
	return int(_relations[first][second]) if _country_valid(first) and _country_valid(second) else 0


func _change_relation(first: int, second: int, adjustment: int) -> void:
	if not _country_valid(first) or not _country_valid(second): return
	var current := clampi(relation(first, second) + adjustment, 0, 100)
	_relations[first][second] = current
	_relations[second][first] = current


func deliver_envoy(first: int, second: int, treaty: bool) -> void:
	if _country_valid(first) and _country_valid(second) and first != second:
		_change_relation(first, second, 10 if treaty else 5)


func switch_alliance(previous: int, current: int) -> void:
	if Court._nation_valid(previous):
		_standing[previous] = maxi(0, standing(previous) - 5)
	if Court._nation_valid(current):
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
	if not Court._nation_valid(nation): return ""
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


# $21F96–$2204C. The 200 points are added after both multipliers.
static func battle_fame(base:int, flag:int, category:int, withdrew:bool) -> int:
	var multiplier:int = 3 if flag==PIRATE_FLAG else [1,1,2,3,4,1,1][category]
	return 200+(base-200)*multiplier*(1 if withdrew else 3)


func victory_fame(base: int, flag: int, opponent: int, licensed: bool, withdrew := false) -> int:
	if base <= 200 or not _country_valid(flag) or not _country_valid(opponent): return base
	return battle_fame(base,flag,_privateer_class(flag,opponent,licensed),withdrew)


# The three supplied rolls correspond to the national, foreign personal and home personal updates.
@warning_ignore("integer_division")
func record_victory(flag: int, opponent: int, licensed: bool, rolls: Vector3i) -> int:
	if flag == Court.STATELESS and Court._nation_valid(opponent):
		adjust_merchant_standing(opponent, -10 - clampi(rolls.y,0,4))
		return 0
	if not _country_valid(flag) or not _country_valid(opponent): return 0
	_change_relation(flag, opponent, -3 - clampi(rolls.x, 0, 4))
	var classification := _privateer_class(flag, opponent, licensed)
	var foreign_weight: int = [30,30,10,6,3,90,60][classification]
	var home_weight: int = [1,1,2,3,4,-1,-1][classification]
	if Court._nation_valid(opponent):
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
	return {"pirate_flag":pirate_flag, "allegiance":allegiance, "requested_asylum":requested_asylum,"asylum_stage":asylum_stage,
		"guard_seed":_guard_seed, "standing":_standing.duplicate(), "relations":_relations.duplicate(true),
		"royal_gold":_royal_gold.duplicate(), "royal_ship_stock":_royal_ship_stock.duplicate(),
		"royal_ship_models":_royal_ship_models.duplicate()}


func restore(data: Dictionary) -> bool:
	var wanted_flag: Variant = data.get("pirate_flag")
	var wanted_allegiance: Variant = data.get("allegiance",-1)
	var wanted_asylum: Variant = data.get("requested_asylum",-1)
	var stage: Variant = data.get("asylum_stage",0 if wanted_asylum == -1 else 1)
	if not _integer_range(stage,0,4) or (wanted_asylum == -1) != (stage == 0): return false
	var wanted_standing: Variant = data.get("standing")
	var guard_seed: Variant = data.get("guard_seed", 0)
	if not _integer_range(guard_seed, 0, 0xffffffff): return false
	var wanted_relations: Variant = data.get("relations")
	var wanted_gold: Variant = data.get("royal_gold",[0,0,0,0,0,0])
	var wanted_stock: Variant = data.get("royal_ship_stock",[0,0,0,0,0,0])
	var wanted_models: Variant = data.get("royal_ship_models",[0,0,0,0,0,0])
	var matrix_size := FLAG_COUNT
	if wanted_relations is Array and wanted_relations.size() == PIRATE_FLAG + 1:
		matrix_size = PIRATE_FLAG + 1
	var row_size := LEGACY_NATION_COUNT if matrix_size != FLAG_COUNT else FLAG_COUNT
	if not wanted_flag is bool or not _valid_row(wanted_standing, row_size, 200):
		return false
	if not _valid_allegiance(wanted_allegiance,matrix_size) or not _valid_allegiance(wanted_asylum,matrix_size):
		return false
	if not _valid_royal_row(wanted_gold,row_size,100) or not _valid_royal_row(wanted_stock,row_size,255) or not _valid_royal_row(wanted_models,row_size,7):
		return false
	if not wanted_relations is Array or wanted_relations.size() != matrix_size:
		return false
	for row in wanted_relations:
		if not _valid_row(row, matrix_size, 100): return false
	for first in wanted_relations.size():
		for second in first:
			if wanted_relations[first][second] != wanted_relations[second][first]: return false
	pirate_flag = wanted_flag
	_guard_seed = int(guard_seed)
	allegiance = int(wanted_allegiance)
	requested_asylum = int(wanted_asylum)
	asylum_stage = int(stage)
	_standing = _expanded_row(wanted_standing,INITIAL_STANDING)
	_royal_gold = _expanded_row(wanted_gold,0)
	_royal_ship_stock = _expanded_row(wanted_stock,0)
	_royal_ship_models = _expanded_row(wanted_models,0)
	_relations = INITIAL_RELATIONS.duplicate(true)
	for first in matrix_size:
		for second in matrix_size:
			_relations[first][second] = int(wanted_relations[first][second])
	return true


static func _expanded_row(row: Array, fill: int) -> Array:
	var values: Array[int] = []
	values.resize(FLAG_COUNT)
	values.fill(fill)
	for index in row.size():
		values[index] = int(row[index])
	return values


static func _valid_allegiance(value: Variant, matrix_size: int) -> bool:
	return _integer_range(value,-1,matrix_size-1) and (int(value) == -1 or Court._nation_valid(int(value)))


static func _valid_royal_row(row: Variant, length: int, maximum: int) -> bool:
	return _valid_row(row,length,maximum) or _valid_row(row,LEGACY_NATION_COUNT,maximum)


static func _country_valid(nation: int) -> bool:
	return nation >= 0 and nation < FLAG_COUNT


static func _valid_row(row: Variant, length: int, maximum: int) -> bool:
	if not row is Array or row.size() != length: return false
	for entry in row:
		if not _integer_range(entry,0,maximum):
			return false
	return true


static func _integer_range(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= minimum and value <= maximum and value == int(value)
