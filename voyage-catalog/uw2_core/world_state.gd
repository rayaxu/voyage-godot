class_name UW2WorldState
extends RefCounted

const Catalog := preload("res://uw2_core/catalog.gd")
const Court := preload("res://court.gd")
const Outfitter := preload("res://outfitter.gd")
const EAST_ADMIRALS := {"ming":"east_captain_ming","urano":"east_captain_urano"}

const SCHEMA_VERSION := 1
const CASH_CAP := 600_000_000
# The original ceiling still bounds loans and the interest-bearing principal.
const BANK_CAP := 1_000_000
const SAVINGS_LIMIT := 9_007_199_254_740_991 # Largest safe JSON integer.
const FAME_CAP := 50_000
const TICKS_PER_DAY := 48
const START_MONTH := 1522 * 12 + 4
# A campaign has no end year. Reserve only the conversion headroom needed
# by Vector3i (year/month/day) and upcoming deadlines in the following year.
const MAX_SEQUENCE := 0x7fffffff
@warning_ignore("integer_division")
const MAX_DAYS := ((0x7fffffff - 1500) / 400) * 146003 - (22 * 365 + 1 + 136) - 1
const NATION_COUNT := 6
const NEUTRAL := 6
const FLEET_LIMIT := 10
const MANIFEST_SLOTS := 5
const SUPPLY_SCALE := 10
const SUPPLY_KINDS := ["water", "food", "materials", "ammo"]
const FAME_KINDS := ["adventure", "piracy", "trade"]
const PLAYER_ROLES := ["sailmaster", "helmsman", "watchman", "cook", "carpenter", "artillerist", "assault", "doctor", "admiral", "captain", "vice", "accountant", "surveyor", "reserve"]
const ROLE_SLOTS := ["sailmaster", "helmsman", "watchman", "cook", "carpenter", "artillerist", "assault", "doctor", "captain", "vice", "accountant", "surveyor"]
const RNG_STREAMS := {
	"visit": 0x00000000, "market": 0x6c8e9cf5, "haggle": 0xa511e9b3,
	"yard": 0x58f38ded, "ai": 0x438aaaa7, "tavern": 0x27d4eb2d, "officers": 0x79a23c4d,
}
const SNAPSHOT_FIELDS := [
	"elapsed_days", "tick", "last_closed_month", "captain_id", "nation_id", "port_id",
	"position", "fame", "rank", "cash", "bank_balance", "bank_counter_encoding", "inventory", "ports", "nations",
	"relations", "officers", "hosts", "ships", "flagship_id", "next_ship_id", "ship_orders",
	"used_yards", "ai_fleets", "pending_encounter", "visit_sequence", "flags", "guild_jobs",
	"discoveries", "gamble", "rng", "last_payroll",
]


class FacilityVisit extends RefCounted:
	var visit_id: int
	var port_id: int
	var slot: int
	var entry_day: int
	var entry_tick: int
	var entry_cost: int
	var return_cell: Array
	var clock_committed: bool
	var exit_mode: String
	var context: Dictionary

	func _init(data: Dictionary) -> void:
		visit_id = data.visit_id
		port_id = data.port_id
		slot = data.slot
		entry_day = data.entry_day
		entry_tick = data.entry_tick
		entry_cost = data.entry_cost
		return_cell = data.return_cell.duplicate()
		clock_committed = data.clock_committed
		exit_mode = data.exit_mode
		context = data.context.duplicate(true)

	func to_dict() -> Dictionary:
		return {
			"visit_id": visit_id, "port_id": port_id, "slot": slot, "entry_day": entry_day,
			"entry_tick": entry_tick, "entry_cost": entry_cost, "return_cell": return_cell.duplicate(),
			"clock_committed": clock_committed, "exit_mode": exit_mode, "context": context.duplicate(true),
		}


# All mutable domain values live here. Catalog resources are shared read-only.
var elapsed_days := 0
var tick := 16
var last_closed_month := START_MONTH - 1
var captain_id := ""
var nation_id := 0
var port_id := -1 # -1 means at sea.
var position: Array = [0, 0]
var fame: Dictionary = {"adventure": 0, "piracy": 0, "trade": 0}
var rank := 0
var cash := 0
var bank_balance := 0
var bank_counter_encoding := false
var inventory: Array = [] # Native outfitter item IDs, with duplicates for stackable items.
var ports: Dictionary = {}
var nations: Array = []
var relations: Array = []
var officers: Dictionary = {}
var hosts: Dictionary = {}
var ships: Array = []
var flagship_id := ""
var next_ship_id := 1
var ship_orders: Dictionary = {}
var used_yards: Array = []
var ai_fleets: Dictionary = {}
var pending_encounter: Dictionary = {}
var visit_sequence := 0
var facility_visit: FacilityVisit
var flags: Dictionary = {}
var guild_jobs: Dictionary = {}
var discoveries: Dictionary = {}
var gamble: Dictionary = {}
var rng: Dictionary = {}
var last_payroll: Dictionary = {}


func seed_streams(seed_val: int) -> void:
	for stream: String in RNG_STREAMS:
		rng[stream] = (seed_val ^ int(RNG_STREAMS[stream])) & 0xffffffff


func draw(stream: String, limit: int) -> int:
	assert(limit > 0 and rng.has(stream))
	var next := (int(rng[stream]) * 0x41c64e6d + 0x3039) & 0xffffffff
	rng[stream] = next
	return ((next >> 16) & 0x7fff) % limit


@warning_ignore("integer_division")
static func balance_after_interest(account:int) -> int:
	if account<0:return maxi(-BANK_CAP,account+account*10/100)
	return mini(SAVINGS_LIMIT,account+mini(account,BANK_CAP)*3/100)


func credit_cash(amount: int) -> int:
	var credited := clampi(amount, 0, CASH_CAP - cash)
	cash += credited
	return credited


func has_active_visit() -> bool:
	return facility_visit != null and not facility_visit.clock_committed


func at_facility(port: int, slot: int) -> bool:
	return has_active_visit() and port == port_id and facility_visit.port_id == port and facility_visit.slot == slot


func vessel(id: String) -> Dictionary:
	for ship: Dictionary in ships:
		if ship.id == id:
			return ship
	return {}


func stateless() -> bool:
	return nation_id == Court.STATELESS


func fleet_flag() -> int:
	return NEUTRAL if not stateless() and flags.get("pirate_colors", false) else nation_id


func flag_relation(first: int, second: int) -> int:
	if first not in range(relations.size()) or second not in range(relations.size()):
		return 50
	return int(relations[first][second])


func adjust_flag_relation(first: int, second: int, delta: int) -> int:
	var current := flag_relation(first, second)
	if first not in range(relations.size()) or second not in range(relations.size()):
		return current
	var value := clampi(current + delta, 0, 100)
	relations[first][second] = value
	relations[second][first] = value
	return value


func has_permit(nation: int, tax: bool) -> bool:
	var permit := Outfitter.permit(nation,tax)
	if permit.is_empty():
		return false
	if int(permit.id) in inventory:
		return true
	for entry in flags.get("legacy_inventory",[]):
		if entry.name == permit.name:
			return true
	return false


func admiral_id() -> String:
	return _admiral_for(captain_id)


static func _admiral_for(captain: String) -> String:
	return EAST_ADMIRALS.get(captain,"md_crew_%03d" % Catalog.CAPTAINS.find(captain))


@warning_ignore("integer_division")
static func occupied_hold(ship: Dictionary) -> int:
	var used := 0
	for quantity: int in ship.cargo.values():
		used += quantity
	for quantity: int in ship.supplies.values():
		used += quantity / SUPPLY_SCALE
	return used


func to_dict() -> Dictionary:
	var result := {"schema_version": SCHEMA_VERSION}
	for field: String in SNAPSHOT_FIELDS:
		result[field] = get(field)
	result.facility_visit = null if facility_visit == null else facility_visit.to_dict()
	return Catalog.plain(result)


## Validate a detached candidate before replacing the live world.
func from_dict(data: Dictionary) -> bool:
	if not Catalog.integer(data.get("schema_version"), SCHEMA_VERSION, SCHEMA_VERSION):
		return false
	if not Catalog.json_value(data):
		return false
	for field: String in SNAPSHOT_FIELDS:
		if not data.has(field):
			return false
	if not data.has("facility_visit"):
		return false
	var next: Dictionary = Catalog.plain(data)
	if not _valid_header(next) or not _valid_ports(next) or not _valid_ships(next) or not _valid_people(next):
		return false
	if not _valid_ai(next) or not _valid_visit(next) or not _valid_progress(next):
		return false
	for field: String in SNAPSHOT_FIELDS:
		set(field, next[field])
	facility_visit = null if next.facility_visit == null else FacilityVisit.new(next.facility_visit)
	return true


static func _valid_header(data: Dictionary) -> bool:
	if not (data.captain_id in Catalog.CAPTAINS or EAST_ADMIRALS.has(data.captain_id)):
		return false
	if not Catalog.integer(data.nation_id, 0, Court.STATELESS):
		return false
	if data.nation_id == Court.STATELESS:
		if data.captain_id != "urano" or not data.flags is Dictionary or data.flags.get("pirate_colors", false):
			return false
	elif not Court._nation_valid(int(data.nation_id)):
		return false
	var nations: Variant = data.get("nations",[])
	var last_harbor := 145 if nations is Array and nations.size() == Court.JAPAN + 1 else Catalog.HARBOR_COUNT - 1
	if not Catalog.integer(data.port_id, -1, last_harbor) or not Catalog.sea_cell(data.position):
		return false
	if not Catalog.integer(data.elapsed_days, 0, MAX_DAYS) or not Catalog.integer(data.tick, 0, TICKS_PER_DAY - 1):
		return false
	if not Catalog.integer(data.last_closed_month, START_MONTH - 1, MAX_DAYS):
		return false
	if not Catalog.integer(data.cash, 0, CASH_CAP) or not Catalog.integer(data.bank_balance, -BANK_CAP, SAVINGS_LIMIT):
		return false
	if not data.bank_counter_encoding is bool or (data.bank_counter_encoding and data.bank_balance >= 0):
		return false
	if not Catalog.integer(data.rank, 0, 9) or not data.fame is Dictionary or not data.inventory is Array:
		return false
	for kind: String in FAME_KINDS:
		if not Catalog.integer(data.fame.get(kind), 0, FAME_CAP):
			return false
	for item: Variant in data.inventory:
		if not Catalog.integer(item, 0, Catalog.OUTFITTER.data.items.size() - 1):
			return false
	if not data.rng is Dictionary or data.rng.size() != RNG_STREAMS.size():
		return false
	for stream: String in RNG_STREAMS:
		if not Catalog.integer(data.rng.get(stream), 0, 0xffffffff):
			return false
	return true


static func _valid_ports(data: Dictionary) -> bool:
	if not data.ports is Dictionary or data.ports.size() != Catalog.PORT_COUNT:
		return false
	var expanded: bool = data.nations is Array and data.nations.size() == Court.JAPAN + 1
	var shares_size := Court.JAPAN + 1 if expanded else NATION_COUNT
	for id in Catalog.PORT_COUNT:
		var entry: Variant = data.ports.get(str(id))
		if not entry is Dictionary or not Catalog.integer(entry.get("owner"), 0, Court.JAPAN if expanded else NEUTRAL):
			return false
		var protected: bool = Catalog.ECONOMY.data[id].protected or (expanded and id == 98)
		if entry.has("developing") and (id <= 41 or id >= 100 or protected or entry.owner == NEUTRAL \
				or not entry.developing is bool or not entry.developing):
			return false
		if entry.get("protected") != protected:
			return false
		if not Catalog.integer_row(entry.get("shares"), shares_size, 0, 100) or (expanded and entry.shares[NEUTRAL] != 0):
			return false
		var support := 0
		for share: int in entry.shares:
			support += share
		if support > 100 or not Catalog.integer_row(entry.get("price_indices"), 10, 50, 150):
			return false
		for sector: String in ["commerce", "industry"]:
			if not Catalog.integer(entry.get(sector), 1, 1000):
				return false
			if not Catalog.integer(entry.get(sector + "_pending"), 0, 0 if entry.protected else 50_000):
				return false
	if not data.nations is Array or data.nations.size() != shares_size:
		return false
	for id in shares_size:
		var nation: Variant = data.nations[id]
		if not nation is Dictionary or nation.get("id") != id or not nation.get("name") is String:
			return false
		for field: String in ["owned_ports", "commerce", "industry", "revenue", "power"]:
			if not Catalog.integer(nation.get(field), 0, 200_000):
				return false
		if not Catalog.integer(nation.get("standing"), 0, 200) or not Catalog.integer_row(nation.get("regional_revenues"), 8, 0, 100_000):
			return false
	var relation_size := shares_size if expanded else NATION_COUNT + 1
	if not data.relations is Array or data.relations.size() != relation_size:
		return false
	for row: Variant in data.relations:
		if not Catalog.integer_row(row, relation_size, 0, 100):
			return false
	for id in data.relations.size():
		for peer in id:
			if data.relations[id][peer] != data.relations[peer][id]:
				return false
	return true


static func _valid_ships(data: Dictionary) -> bool:
	if not data.ships is Array or data.ships.size() > FLEET_LIMIT or not data.flagship_id is String:
		return false
	if not Catalog.integer(data.next_ship_id, 1, MAX_SEQUENCE):
		return false
	var ids := {}
	for ship: Variant in data.ships:
		if not _valid_ship(ship) or not _unique_ship_id(ship.id, ids, data.next_ship_id):
			return false
	if data.ships.is_empty() != data.flagship_id.is_empty() or (not data.flagship_id.is_empty() and not ids.has(data.flagship_id)):
		return false
	if not data.ship_orders is Dictionary or not data.used_yards is Array or data.used_yards.size() > 3:
		return false
	for key: String in data.ship_orders:
		if not data.ports.has(key):
			return false
		var order: Variant = data.ship_orders[key]
		if not order is Dictionary or order.get("port_id") != int(key):
			return false
		if not Catalog.integer(order.get("days_left"), 0, 1000) or not _valid_ship(order.get("ship")):
			return false
		if not _unique_ship_id(order.ship.id, ids, data.next_ship_id):
			return false
		if not Catalog.integer(order.get("ordered_day"), 0, data.elapsed_days) or not Catalog.integer(order.get("ready_day"), order.ordered_day, MAX_DAYS):
			return false
		if order.days_left != maxi(0, int(order.ready_day) - int(data.elapsed_days)):
			return false
	var yards := {}
	for yard: Variant in data.used_yards:
		if not yard is Dictionary or not Catalog.integer(yard.get("port_id"), 0, Catalog.PORT_COUNT - 1):
			return false
		if yards.has(yard.port_id) or not Catalog.integer_row(yard.get("lots"), 5, -1, Catalog.SHIPYARD.data.models.size() - 1):
			return false
		yards[yard.port_id] = true
	return true


static func _unique_ship_id(id: String, ids: Dictionary, next_id: int) -> bool:
	if ids.has(id):
		return false
	if id.begins_with("vessel-"):
		var index := id.trim_prefix("vessel-")
		if not index.is_valid_int() or str(index.to_int()) != index or not Catalog.integer(index.to_int(), 1, next_id - 1):
			return false
	ids[id] = true
	return true


static func _valid_ship(ship: Variant) -> bool:
	if not ship is Dictionary or not ship.get("id") is String or ship.id.is_empty():
		return false
	if not ship.get("name") is String or ship.name.is_empty() or not ship.get("model_id") is String or not Catalog.has_ship_model(ship.model_id):
		return false
	if not Catalog.integer(ship.get("hull_max"), 1, 10_000) or not Catalog.integer(ship.get("hull"), 0, ship.hull_max):
		return false
	if not Catalog.integer(ship.get("crew_max"), 1, 1000) or not Catalog.integer(ship.get("crew"), 0, ship.crew_max):
		return false
	if not Catalog.integer(ship.get("minimum_crew"), 1, ship.crew_max):
		return false
	if not Catalog.integer(ship.get("gunports"), 0, 1000) or not Catalog.integer(ship.get("guns"), 0, ship.gunports):
		return false
	if not Catalog.integer(ship.get("hold"), 0, 2000) or not Catalog.integer(ship.get("figurehead"), -1, 7):
		return false
	if not Catalog.integer(ship.get("rudder_wear"), 0, 100) or not Catalog.integer(ship.get("propulsion_wear"), 0, 100):
		return false
	if not Catalog.integer_row(ship.get("watch"), 3, 0, 100) or ship.watch[0] + ship.watch[1] + ship.watch[2] != 100:
		return false
	for field: String in ["rig", "material", "gun_kind"]:
		if not ship.get(field) is String:
			return false
	if not ship.get("cargo") is Dictionary or ship.cargo.size() > MANIFEST_SLOTS or not ship.get("supplies") is Dictionary:
		return false
	for good: String in ship.cargo:
		if not good.is_valid_int() or str(int(good)) != good or not Catalog.integer(int(good), 0, Catalog.cargo_names.size() - 1):
			return false
		if not Catalog.integer(ship.cargo[good], 1, ship.hold):
			return false
	if ship.supplies.size() != SUPPLY_KINDS.size():
		return false
	for kind: String in SUPPLY_KINDS:
		if not Catalog.integer(ship.supplies.get(kind), 0, ship.hold * SUPPLY_SCALE + SUPPLY_SCALE - 1):
			return false
	return occupied_hold(ship) <= ship.hold


static func _valid_people(data: Dictionary) -> bool:
	if not data.officers is Dictionary or not data.hosts is Dictionary or data.hosts.size() != Catalog.HOSTS.data.size():
		return false
	for record in Catalog.OFFICER_RECORDS:
		if not data.officers.has("md_crew_%03d" % record):
			return false
	var admiral := _admiral_for(data.captain_id)
	var vessels := {}
	var posts := {}
	for ship: Dictionary in data.ships:
		vessels[ship.id] = true
	for id: String in data.officers:
		var person: Variant = data.officers[id]
		if not person is Dictionary or person.get("id") != id or not person.get("name") is String or not person.get("stats") is Dictionary:
			return false
		if not Catalog.integer(person.get("loyalty"), 0, 100) or not Catalog.integer(person.get("wage"), 0, 200):
			return false
		if not Catalog.integer(person.get("port"), -1, Catalog.HARBOR_COUNT - 1) or not person.get("vessel_id") is String:
			return false
		var role: Variant = person.get("role")
		if role not in PLAYER_ROLES and role not in ["candidate", "story", "protagonist", "ai_commander"]:
			return false
		if (id == admiral) != (role == "admiral"):
			return false
		if role == "admiral":
			for level: String in ["航海等级", "战斗等级"]:
				if not Catalog.integer(person.stats.get(level), 1, 100):
					return false
		if role == "candidate" and (not Catalog.integer(person.get("flags"), 0, 255) or person.get("facility") not in [1, 4]):
			return false
		var vessel_id: String = person.vessel_id
		if role in ROLE_SLOTS:
			var post := "%s/%s" % [vessel_id, role]
			if not vessels.has(vessel_id) or posts.has(post) or (role == "captain") == (vessel_id == data.flagship_id):
				return false
			posts[post] = true
		elif vessel_id != (data.flagship_id if role == "admiral" else ""):
			return false
	if not data.officers.has(admiral):
		return false
	for index in Catalog.HOSTS.data.size():
		var host: Variant = data.hosts.get("md_host_%02d" % index)
		if not host is Dictionary or host.get("port") != Catalog.HOSTS.data[index].port:
			return false
		if not Catalog.integer(host.get("affection"), 0, 100) or not host.get("investigation") is Dictionary:
			return false
		var inquiry: Dictionary = host.investigation
		if inquiry.get("status") not in ["unassigned", "pending", "ready", "claimed"]:
			return false
		if not Catalog.integer(inquiry.get("days_left"), 0, MAX_DAYS) or (inquiry.status == "pending") != (inquiry.days_left > 0):
			return false
	return true


static func _valid_ai(data: Dictionary) -> bool:
	if not data.ai_fleets is Dictionary or data.ai_fleets.size() != Catalog.FLEET_SLOTS or not data.pending_encounter is Dictionary:
		return false
	for slot in Catalog.FLEET_SLOTS:
		var id := "md-%02d" % slot
		var fleet: Variant = data.ai_fleets.get(id)
		if not fleet is Dictionary or fleet.get("slot") != slot or fleet.get("id") != id or not Catalog.sea_cell(fleet.get("position")):
			return false
		if fleet.has("dock_items"):
			if not fleet.dock_items is Array or fleet.dock_items.size()!=4:return false
			for item:Variant in fleet.dock_items:
				if not Catalog.integer(item,50,69) and item!=255:return false
			if fleet.get("loot_item")!=fleet.dock_items[0]:return false
		if not Catalog.integer(fleet.get("dock_revenue",0),0,800000):return false
		if not Catalog.integer(fleet.get("loot_item",255),0,255):return false
		if fleet.get("mode") not in ["reserved", "at_sea", "docked", "inactive"] or not fleet.get("ships") is Array:
			return false
		if not Catalog.integer(fleet.get("home_port"), -1, Catalog.HARBOR_COUNT - 1) or not Catalog.integer(fleet.get("target_port"), -1, Catalog.HARBOR_COUNT - 1):
			return false
		if fleet.has("returning_from"):
			if slot >= 60 or slot % 10 not in [1, 2, 3, 4] or fleet.mode not in ["at_sea", "docked"] \
					or not Catalog.integer(fleet.returning_from, 0, Catalog.PORT_COUNT - 1) \
					or fleet.target_port != fleet.home_port or fleet.returning_from == fleet.home_port:
				return false
		if fleet.has("port_order") or fleet.has("freight_good") or fleet.has("freight_quantity"):
			if slot >= 60 or slot % 10 not in [1, 2, 3, 4] or fleet.mode not in ["at_sea", "docked"]:
				return false
			if not Catalog.integer(fleet.get("treasury"), 0, CASH_CAP) or not Catalog.integer(fleet.target_port, 0, Catalog.PORT_COUNT - 1):
				return false
			if fleet.has("port_order"):
				if not Catalog.integer(fleet.port_order, 1, 2) or fleet.target_port == fleet.home_port \
						or fleet.has("freight_good") or fleet.has("freight_quantity"):
					return false
			elif fleet.target_port != fleet.home_port or not Catalog.integer(fleet.get("freight_good"), 10, 25) \
					or not Catalog.integer(fleet.get("freight_quantity"), 0, 1000):
				# $57FF2 records the category even when $756C yields zero units.
				return false
		if fleet.has("opening_return") and (not fleet.opening_return is bool or not fleet.opening_return or fleet.mode != "at_sea" or fleet.home_port < 0):
			return false
		if not Catalog.integer(fleet.get("port_id"), -1, Catalog.HARBOR_COUNT - 1) or not Catalog.integer(fleet.get("dock_days"), 0, MAX_DAYS):
			return false
		if not Catalog.integer(fleet.get("cooldown_until"), 0, MAX_DAYS) or not fleet.get("encounterable") is bool:
			return false
		if fleet.encounterable != (fleet.mode == "at_sea" and fleet.cooldown_until <= data.elapsed_days):
			return false
		if not fleet.get("route") is Array or not Catalog.integer(fleet.get("route_step"), 0, fleet.route.size()):
			return false
		for node: Variant in fleet.route:
			if not Catalog.integer(node, 0, Catalog.FLEET_ROUTES.data.nodes.size() - 1):
				return false
		if fleet.mode in ["at_sea", "docked"]:
			var person: Variant = data.officers.get(fleet.get("commander_id"))
			if not person is Dictionary or person.role != "ai_commander" or person.get("ai_fleet_id") != id:
				return false
			if fleet.ships.is_empty() or fleet.target_port < 0:
				return false
		for ship: Variant in fleet.ships:
			if not ship is Dictionary or not ship.get("model_id") is String or not Catalog.has_ship_model(ship.model_id):
				return false
		if fleet.mode == "docked":
			if fleet.port_id < 0 or fleet.dock_days == 0 or fleet.position != Catalog.plain(Catalog.HARBORS.data[fleet.port_id].berth):
				return false
		elif fleet.port_id != -1 or fleet.dock_days != 0:
			return false
	if not data.pending_encounter.is_empty() and not data.ai_fleets.has(data.pending_encounter.get("fleet_id")):
		return false
	return true


static func _valid_visit(data: Dictionary) -> bool:
	if not Catalog.integer(data.visit_sequence, 0, MAX_SEQUENCE):
		return false
	var visit: Variant = data.facility_visit
	if visit == null:
		return data.visit_sequence == 0
	if not visit is Dictionary or not Catalog.integer(visit.get("visit_id"), 1, data.visit_sequence) or visit.visit_id != data.visit_sequence:
		return false
	if not Catalog.integer(visit.get("port_id"), 0, 145) or not Catalog.integer(visit.get("slot"), 0, 11):
		return false
	if not Catalog.facility_port_valid(int(visit.port_id), int(visit.slot)):
		return false
	if not Catalog.integer(visit.get("entry_day"), 0, data.elapsed_days) or not Catalog.integer(visit.get("entry_tick"), 0, TICKS_PER_DAY - 1):
		return false
	if not Catalog.integer(visit.get("entry_cost"), 1, 3) or not visit.get("clock_committed") is bool or not visit.get("context") is Dictionary:
		return false
	if not visit.get("return_cell") is Array or (not visit.return_cell.is_empty() and not Catalog.integer_row(visit.return_cell, 2, 0, 31)):
		return false
	if visit.clock_committed:
		return visit.get("exit_mode") in ["exit", "sleep"]
	return visit.get("exit_mode") == "" and visit.port_id == data.port_id and visit.entry_day == data.elapsed_days and visit.entry_tick == data.tick


static func _valid_progress(data: Dictionary) -> bool:
	for field: String in ["flags", "guild_jobs", "discoveries", "gamble", "last_payroll"]:
		if not data[field] is Dictionary:
			return false
	if data.flags.has("fleet_orders") and not preload("res://uw2_core/fleet_strategy.gd").valid(data.flags.fleet_orders):
		return false
	if (not data.flags.get("japan_warrant", false) is bool
			or not Catalog.integer(data.flags.get("fleet_home_port", -1), -1, 145)):
		return false
	for job: Variant in data.guild_jobs.values():
		if not job is Dictionary or not Catalog.integer(job.get("deadline"), 0, MAX_DAYS):
			return false
		if job.get("phase") not in ["active", "expired", "claim", "settled"] or not Catalog.integer(job.get("days_left"), 0, MAX_DAYS):
			return false
	return _valid_gamble(data)


static func _valid_gamble(data: Dictionary) -> bool:
	var round_data: Dictionary = data.gamble
	if round_data.is_empty():
		return true
	if not Catalog.integer(round_data.get("visit_id"), 1, data.visit_sequence) or not Catalog.integer(round_data.get("stake"), 1, CASH_CAP):
		return false
	if round_data.get("game") not in ["blackjack", "poker", "dice"] or round_data.get("phase") not in ["player", "settled"]:
		return false
	if not Catalog.integer(round_data.get("gross_payout"), 0, CASH_CAP * 3) or not Catalog.integer(round_data.get("payout"), 0, mini(round_data.gross_payout, CASH_CAP)):
		return false
	var cards := {}
	for key: String in ["player", "dealer", "deck", "discarded"]:
		if not round_data.get(key) is Array:
			return false
		var minimum := 1 if round_data.game == "dice" else 0
		var maximum := 6 if round_data.game == "dice" else 51
		if not Catalog.integer_row(round_data[key], round_data[key].size(), minimum, maximum):
			return false
		if round_data.game != "dice":
			for card: int in round_data[key]:
				if cards.has(card):
					return false
				cards[card] = true
	if round_data.game != "dice" and cards.size() != 52:
		return false
	if round_data.phase == "settled":
		return round_data.get("outcome") in ["win", "natural", "push", "loss", "bust", "forfeit"]
	if round_data.get("outcome") != "" or round_data.gross_payout != 0 or not round_data.discarded.is_empty():
		return false
	var visit: Variant = data.facility_visit
	if not visit is Dictionary or visit.clock_committed or visit.slot != 1 or visit.visit_id != round_data.visit_id:
		return false
	match round_data.game:
		"blackjack":
			return round_data.player.size() >= 2 and round_data.dealer.size() == 2 and not round_data.deck.is_empty()
		"poker":
			return round_data.player.size() == 5 and round_data.dealer.size() == 5 and round_data.deck.size() >= 6
		"dice":
			return round_data.player.is_empty() and round_data.dealer.is_empty() and round_data.deck.is_empty()
	return false
