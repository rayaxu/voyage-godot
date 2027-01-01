extends RefCounted
## National dispatch, MD JP $2F200. Port owners are the 100 original ports.
## Countries 0..5 use the same index as the six groups of ten fleet slots.
const HOME := [0, 1, 2, 29, 8, 33, 4]
const INITIATIVE := [60, 70, 80, 90, 50, 85, 100]
const FALLBACK := [1, 2, 2, 0, 0, 0, 1]


## $2EDBE. The country's choice uses the low unsigned word of the score.
## The pirate group instead chooses the largest hostility-weighted revenue.
@warning_ignore("integer_division")
static func _opponent(side: int, income: Array, relations: Array, standing: int, roll: Callable) -> int:
	var pirate := side == 6
	var best := 0 if pirate else 65535
	var target := 0 if pirate else 7
	for peer in 7:
		if peer == side:
			continue
		var relation := int(relations[peer])
		var score := (100 - relation) * int(income[peer]) if pirate else relation * int(income[peer]) / 100
		score &= 0xffff
		if (pirate and score > best) or (not pirate and score < best):
			best = score
			target = peer
	var spread := 50 if pirate else 180 - int(INITIATIVE[side])
	return 7 if absi(200 - standing) > 100 + int(roll.call(spread)) else target


## $2EF68. $2EF12 finishes by comparing income even for targets 6 and 7.
static func _strategy(side: int, peer: int, income: Array, player: int, roll: Callable) -> int:
	if side == 6:
		return 7 if peer == 7 else 8
	var enemy := player if peer == 7 else peer
	var funds := int(income[side])
	var other := int(income[enemy])
	if int(roll.call(90 if funds > other else 120)) < int(INITIATIVE[side]):
		return 4 if other > funds else 5
	return int(roll.call(3))


## The jump table at $9355E classifies eligible harbors in port index order.
static func _eligible(kind: int, side: int, peer: int, player: int, port: int, owner: int) -> bool:
	match kind:
		0, 6: return owner == 6
		1: return owner == side and port != HOME[side]
		2: return port >= 75 and port <= 92
		3: return owner == player and port != HOME[player]
		4, 5:
			var other := player if peer == 7 else peer
			return owner == other and port != HOME[other]
	return false


static func _select(kind: int, side: int, peer: int, player: int, owners: Array, roll: Callable) -> int:
	var filter := kind
	var choices: Array[int] = []
	while choices.is_empty():
		for port in 100:
			if _eligible(filter, side, peer, player, port, int(owners[port])):
				choices.append(port)
		# The fallback always reaches 2, which has 18 eligible ports.
		filter = FALLBACK[filter]
	# $2F132 repeats the same scan until the first successful draw.
	for pass_index in 1024:
		for port in choices:
			if int(roll.call(5)) == 0:
				return port
	# A non-random test callback must not lock the main loop.
	return choices.front()


static func plan(income: Array, relations: Array, standing: Array, owners: Array, player: int, roll: Callable) -> Array:
	var orders: Array = []
	for side in 7:
		var peer := _opponent(side, income, relations[side], standing[side], roll)
		orders.append({"opponent":peer, "base_port":HOME[side], "strategy":0, "target_port":-1})
	for side in 7:
		orders[side].strategy = _strategy(side, orders[side].opponent, income, player, roll)
	for side in 6:
		var order: Dictionary = orders[side]
		order.target_port = _select(order.strategy, side, order.opponent, player, owners, roll)
	return orders


static func valid(orders: Variant) -> bool:
	if not orders is Array or orders.size() != 7:
		return false
	for i in 7:
		var order: Variant = orders[i]
		if not order is Dictionary or order.size() != 4:
			return false
		for field in ["opponent", "base_port", "strategy", "target_port"]:
			if not order.get(field) is int:
				return false
		if order.opponent not in range(8) or order.base_port != HOME[i]:
			return false
		if i == 6:
			if order.strategy not in [7, 8] or order.target_port != -1:
				return false
		elif order.strategy not in range(7) or order.target_port not in range(100):
			return false
	return true
