extends RefCounted

const PRICE := 3000000
const SHARE := 50
const SUEZ := 1
const PANAMA := 2
const PROJECTS := {
	"suez": {
		"name": "苏伊士运河", "port": 75, "other_port": 18, "days": 120, "flag": SUEZ,
		"waters": "地中海和红海",
		"bounds": Rect2i(316, 390, 135, 157),
		"cuts": [Rect2i(378, 418, 2, 10)],
		"line": [Vector2i(378, 416), Vector2i(378, 428)],
	},
	"panama": {
		"name": "巴拿马运河", "port": 46, "other_port": 47, "days": 90, "flag": PANAMA,
		"waters": "加勒比海和太平洋",
		"bounds": Rect2i(1770, 552, 127, 100),
		"cuts": [Rect2i(1824, 598, 2, 7), Rect2i(1825, 603, 3, 2)],
		"line": [Vector2i(1824, 596), Vector2i(1824, 603), Vector2i(1828, 603), Vector2i(1828, 602)],
	},
}
const SHORE_NEIGHBORS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

# A paid project has one commissioning deadline. The voyage calendar determines its status.
var deadlines := {}


func save_state() -> Dictionary:
	return deadlines.duplicate()


func restore(raw: Variant, day: int) -> bool:
	if not raw is Dictionary:
		return false
	for id in raw:
		if not PROJECTS.has(id):
			return false
		var due: Variant = raw[id]
		var duration: int = PROJECTS[id].days
		if not (due is int or due is float) or not is_finite(float(due)) \
				or due != floor(due) or due < duration or due > day + duration:
			return false
	deadlines = raw.duplicate()
	return true


func project_at_port(port: int) -> String:
	for id: String in PROJECTS:
		var project: Dictionary = PROJECTS[id]
		if port in [project.port, project.other_port]:
			return id
	return ""


func active_mask(day: int) -> int:
	var mask := 0
	for id: String in deadlines:
		if day >= int(deadlines[id]):
			mask |= int(PROJECTS[id].flag)
	return mask


func requirements(id: String, board: RefCounted) -> Dictionary:
	var region: int = board.region(PROJECTS[id].port)
	var ranking: Dictionary = board.ranking(region)
	var total: int = ranking.total
	var own := int(ranking.scores.get("self", 0))
	# Match the merchant report while a new season has no recorded deliveries.
	if total <= 0:
		var prior: Dictionary = board.state.last.get(str(region), {})
		own = int(prior.get("self", 0))
		for value in prior.values():
			total += int(value)
	return {
		"region": board.Data.data.regions[region].name,
		"share": 100.0 * own / total if total > 0 else 0.0,
		"qualified": board.active() and total > 0 and 100 * own >= SHARE * total,
	}


func can_start(id: String, game: RefCounted) -> bool:
	if not PROJECTS.has(id) or deadlines.has(id) or not game.at_supply_pier() or not game._story_quiet():
		return false
	var project: Dictionary = PROJECTS[id]
	return game.current_port_id() == project.port and game.balance >= PRICE \
		and game._bank_elapsed_days + project.days <= game.CalendarState.MAX_DAYS \
		and requirements(id, game.merchant_board).qualified


func start(id: String, game: RefCounted) -> bool:
	if not can_start(id, game):
		return false
	game.balance -= PRICE
	deadlines[id] = game._bank_elapsed_days + int(PROJECTS[id].days)
	return true


static func water_cells(mask: int) -> Dictionary:
	var cells := {}
	for project: Dictionary in PROJECTS.values():
		if (mask & int(project.flag)) == 0:
			continue
		for rect: Rect2i in project.cuts:
			for y in range(rect.position.y, rect.end.y):
				for x in range(rect.position.x, rect.end.x):
					cells[Vector2i(x, y)] = true
	return cells
