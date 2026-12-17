class_name UW2NewGame
extends RefCounted

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")
const Economy := preload("res://uw2_core/economy_service.gd")
const Fleet := preload("res://uw2_core/fleet_service.gd")
const AI := preload("res://uw2_core/fleet_ai.gd")
const Diplomacy := preload("res://diplomacy.gd")
const Experience := preload("res://voyage_experience.gd")
const Population := preload("res://recruit_population.gd")

# First delivered flagship and initial party, before optional cash gifts.
# Story-triggered resources already represented here are marked for the future
# campaign adapter so that importing the intro cannot pay them twice.
const STARTS := {
	"joao": {"port": 0, "nation": 0, "cash": 0, "name": "赫尔墨斯二号", "crew": 20, "supplies": 100, "vice": 69},
	"catalina": {"port": 1, "nation": 1, "cash": 0, "name": "反叛号", "crew": 120, "supplies": 750, "vice": 72},
	"otto": {"port": 29, "nation": 3, "cash": 300, "name": "辛普尔顿号", "crew": 20, "supplies": 200, "vice": 75},
	"ernst": {"port": 33, "nation": 5, "cash": 5000, "name": "墨卡托号", "crew": 20, "supplies": 400, "vice": 77},
	"pietro": {"port": 8, "nation": 4, "cash": 0, "name": "猎鹰号", "crew": 20, "supplies": 200, "vice": 76},
	"ali": {"port": 2, "nation": 2, "cash": 4000, "name": "萨瓦尼号", "crew": 0, "supplies": 0, "vice": 78},
}
const NATIONS := ["葡萄牙", "西班牙", "奥斯曼", "英格兰", "意大利", "荷兰"]
const CAPTAIN_AGES := [18, 18, 25, 23, 33, 19]
const PLAYER_NAMES := {"pietro": "皮耶特罗·康迪", "ali": "阿里·维赞"}


static func create(captain_id: String, seed_val: int = 0) -> State:
	if not STARTS.has(captain_id):
		return null
	var state := State.new()
	var start: Dictionary = STARTS[captain_id]
	state.captain_id = captain_id
	state.nation_id = start.nation
	state.port_id = start.port
	state.position = Catalog.plain(Catalog.HARBORS.data[state.port_id].berth)
	state.cash = start.cash
	state.flags = {"opening_provisioned": true, "departed": false, "pirate_colors": captain_id == "catalina"}
	state.seed_streams(seed_val)
	_initialize_economy(state)
	_initialize_people(state, start)
	_initialize_flagship(state, start)
	_initialize_exploration(state)
	AI.initialize(state)
	return state


static func _initialize_economy(state: State) -> void:
	for entry: Dictionary in Catalog.ECONOMY.data:
		var port: Dictionary = Catalog.plain(entry)
		port.commerce_pending = 0
		port.industry_pending = 0
		port.price_indices = []
		for rate: Variant in Catalog.MARKET_RULES.data.ports[int(entry.id)].rates:
			port.price_indices.append(50 + int(rate))
		state.ports[str(port.id)] = port
	for index in State.NATION_COUNT:
		state.nations.append({"id": index, "name": NATIONS[index], "standing": Diplomacy.INITIAL_STANDING})
	state.relations = Diplomacy.INITIAL_RELATIONS.slice(0,State.NATION_COUNT+1)
	for id in state.relations.size():
		state.relations[id] = state.relations[id].slice(0,State.NATION_COUNT+1)
	Economy.recompute_nations(state)


static func _set_abilities(stats: Dictionary, abilities: Array) -> void:
	for index in abilities.size():
		stats[Population.ABILITIES[index]] = int(abilities[index])


static func _initialize_people(state: State, start: Dictionary) -> void:
	for row: Dictionary in Catalog.OFFICER_NAMES.data.entries.crew:
		if not row.has("md_record"):
			continue
		var person: Dictionary = Catalog.plain(row)
		person.merge({"stats": {}, "role": "story", "port": -1, "vessel_id": "", "loyalty": 0, "wage": 0,
			"portrait_id": person.id})
		state.officers[person.id] = person
	for id in Catalog.CAPTAINS.size():
		var key: String = Catalog.CAPTAINS[id]
		var captain: Dictionary = state.officers["md_crew_%03d" % id]
		var experience: Array = Experience.START[key]
		captain.stats = {"年龄": CAPTAIN_AGES[id], "航海等级": experience[0], "战斗等级": experience[1]}
		_set_abilities(captain.stats, Catalog.CAPTAIN_ATTRIBUTES.data[key].attributes)
		captain.navigation_xp = experience[2]
		captain.combat_xp = experience[3]
		captain.name = PLAYER_NAMES.get(key, captain.name)
		captain.nation = STARTS[key].nation
		captain.port = STARTS[key].port
		captain.role = "protagonist"
		captain.loyalty = 100
		captain.captain_key = key
	for entry: Dictionary in Catalog.COMMANDERS.data:
		var person: Dictionary = state.officers["md_crew_%03d" % int(entry.record)]
		person.stats = {"年龄": int(entry.age), "航海等级": int(entry.navigation), "战斗等级": int(entry.combat)}
		_set_abilities(person.stats, entry.abilities)
		person.merge({"role": "ai_commander", "ai_fleet_id": "md-%02d" % int(entry.fleet),
			"generated": entry.generated, "flags": int(entry.flags), "skills": int(entry.skills),
			"facility": int(entry.facility), "home_port": int(entry.home), "nation": int(entry.flags) & 15}, true)
		person.wage = Fleet.officer_wage(person)
	for entry: Dictionary in Catalog.CANDIDATES.data:
		var candidate: Dictionary = state.officers[entry.id]
		candidate.merge(Catalog.plain(entry), true)
		_set_abilities(candidate.stats, candidate.ability_bytes)
		candidate.role = "candidate"
		candidate.nation = int(candidate.flags) & 15
		candidate.wage = Fleet.officer_wage(candidate)
	for entry: Dictionary in Catalog.STORY_OFFICERS.data.values():
		var person: Dictionary = state.officers.get_or_add(entry.id,{"id":entry.id,"stats":{},"role":"story","port":-1,"vessel_id":"","loyalty":0,"wage":0,"portrait_id":entry.id})
		person.merge(Catalog.plain(entry), true)

	var officer: Dictionary = state.officers[state.admiral_id()]
	officer.role = "admiral"
	officer.port = -1
	officer.vessel_id = "flagship"
	var vice: Dictionary = state.officers["md_crew_%03d" % int(start.vice)]
	vice.role = "vice"
	vice.vessel_id = "flagship"
	if state.captain_id == "joao":
		state.officers["md_crew_070"].role = "reserve"
	for index in Catalog.HOSTS.data.size():
		var host: Dictionary = Catalog.plain(Catalog.HOSTS.data[index])
		host.id = "md_host_%02d" % index
		host.affection = 0
		host.investigation = {"status": "unassigned", "target": {}, "days_left": 0}
		state.hosts[host.id] = host


static func _initialize_flagship(state: State, start: Dictionary) -> void:
	var supplies := {"water": start.supplies, "food": start.supplies}
	var profile := {"name": start.name, "hull": 27, "crew": start.crew, "crew_max": 30,
		"hold": 80, "gunports": 10, "supplies": supplies}
	var model := "caravela_latina"
	match state.captain_id:
		"catalina":
			model = "md_ship_10"
			profile.merge({"hull": 72, "crew_max": 180, "hold": 550, "gunports": 70, "guns": 50, "cargo": {"31": 10}}, true)
			supplies.ammo = 500
		"otto":
			state.rank = 1
			state.inventory = [1, 16, 32]
			state.flags.equipped_weapon = 1
			state.flags.equipped_armor = 16
		"pietro":
			state.bank_balance = -1000
		"ernst":
			state.flags.cartography_trained = true
			state.flags.cartography_contract_port = start.port
	state.flagship_id = "flagship"
	state.ships = [Fleet.make_ship(state.flagship_id, model, profile)]


static func _initialize_exploration(state: State) -> void:
	var setup: Dictionary = Catalog.plain(Catalog.DISCOVERIES.data[state.captain_id])
	setup.layout = state.captain_id
	setup.known_ports = setup.ports
	setup.erase("ports")
	setup.findings = {}
	setup.reported = {}
	setup.villages = {}
	for site: Dictionary in Catalog.VILLAGES.data:
		setup.villages[str(int(site.id))] = {"available": int(site.id) not in setup.unavailable_villages, "hospitality": 0}
	setup.japan_unlocked = state.captain_id in ["ali", "otto", "catalina", "pietro"]
	setup.changan_locked = state.captain_id == "ernst"
	state.discoveries = setup
