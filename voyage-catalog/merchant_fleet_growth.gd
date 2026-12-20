extends RefCounted
## Track NPC voyage experience and rebuilding separately from officer templates and player progress.
const MAX_SERVICE := 1200
const MAX_REBUILDING := 3600
const EXPANSION_LIMIT := 450

static func initial() -> Dictionary:
	return {"service": {}, "rebuilding": {}}

static func records(board) -> Dictionary:
	return board.state.world.growth

static func navigation(board, officer: Dictionary) -> int:
	return int(officer.navigation) + navigation_bonus(board, str(officer.id))

static func navigation_bonus(board, id: String) -> int:
	var days: int = records(board).service.get(id, 0)
	return mini(8, floori(days / 45.0))

static func rebuilding(board, id: String) -> int:
	return int(records(board).rebuilding.get(id, 0))

static func record_loss(board, id: String, amount: int) -> void:
	var accounts: Dictionary = records(board).rebuilding
	accounts[id] = mini(MAX_REBUILDING, rebuilding(board, id) + amount)

static func arrive(board, fleet: Dictionary) -> void:
	var state := records(board)
	var id: String = fleet.captain
	var days := clampi(int(fleet.due) - int(fleet.departure), 1, 45)
	state.service[id] = mini(MAX_SERVICE, int(state.service.get(id, 0)) + days)
	var owner: String = fleet.id
	var remainder := maxi(0, rebuilding(board, owner) - maxi(25, floori(float(fleet.net) / 2.0)))
	if remainder == 0:
		state.rebuilding.erase(owner)
	else:
		state.rebuilding[owner] = remainder

static func valid(board, world: Dictionary) -> bool:
	world.get_or_add("growth", initial())
	var state: Variant = world.growth
	if not state is Dictionary: return false
	if not state.get("service") is Dictionary or state.service.size() > board.registry.size(): return false
	if not state.get("rebuilding") is Dictionary or state.rebuilding.size() > board.firms.size(): return false
	for id in state.service:
		if not board.registry.has(id) or not board._num(state.service[id], MAX_SERVICE): return false
		state.service[id] = int(state.service[id])
	for id in state.rebuilding:
		if not board.firms.has(id) or not board._num(state.rebuilding[id], MAX_REBUILDING): return false
		state.rebuilding[id] = int(state.rebuilding[id])
	return true
