extends RefCounted

const MAX_OFFICERS := 30
const CANDIDATES := preload("res://data/recruit_candidates.json")
const Population := preload("res://recruit_population.gd")

var _catalog: Dictionary = {}
var _officers: Array[String] = []
var _loyalty: Dictionary = {}
var population := Population.new()
var commanding := {}
# Original officer records whose disposition qualifies them to lead pirate fleets.
const PIRATE_DISPOSITION := [60,61,62,63,64,65,67,68,73,74,95,110,111,112,113,114,115,117,119]


func _init(candidates = null) -> void:
	if candidates == null:
		candidates = CANDIDATES.data
	if not candidates is Array:
		return
	for entry in candidates:
		if not entry is Dictionary or not entry.get("id") is String or entry.id.is_empty():
			continue
		if not entry.get("name") is String or entry.name.is_empty() or not entry.get("stats", {}) is Dictionary:
			continue
		if not _integer_in(entry.get("port"), 0, 127) or int(entry.get("facility", -1)) not in [1, 4]:
			continue
		if not _integer_in(entry.get("opens_tick", 0), 0, 47) or not _integer_in(entry.get("closes_tick", 48), 0, 48):
			continue
		if _catalog.has(entry.id):
			continue
		var person: Dictionary = entry.duplicate(true)
		var abilities: Array = person.get("ability_bytes",[])
		if abilities.size()==Population.ABILITIES.size():
			for index in abilities.size():
				person.stats[Population.ABILITIES[index]]=int(abilities[index])
		_catalog[entry.id] = person


func contact_details(record: int) -> Dictionary:
	var id:="md_crew_%03d"%record
	return _details(id) if _catalog.has(id) and not commanding.has(id) else {}


func officer_whereabouts(record: int) -> Dictionary:
	var id := "md_crew_%03d" % record
	if not _catalog.has(id): return {}
	var person := _details(id)
	if commanding.has(id) or is_hired(id): person.port = -1
	return person

func is_hired(id: String) -> bool:
	return id in _officers

func count() -> int:
	return _officers.size()


func officers() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in _officers:
		var member: Dictionary = _details(id)
		result.append(member)
	return result


func offers(port: int, facility: int, day: int, tick: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id: String in _catalog:
		var entry := offer(id, port, facility, day, tick)
		if not entry.is_empty():
			result.append(entry)
	return result


func offer(id: String, port: int, facility: int, day: int, tick: int) -> Dictionary:
	if not _catalog.has(id) or _officers.has(id) or commanding.has(id):
		return {}
	var entry: Dictionary = _catalog[id]
	if population.port_for(entry) != port or int(entry.facility) != facility:
		return {}
	if day < entry.get("first_day", 0) or day > entry.get("last_day", 0x7fffffff):
		return {}
	var opens := int(entry.get("opens_tick", 0))
	var closes := int(entry.get("closes_tick", 48))
	var present := tick >= opens and tick < closes if opens <= closes else tick >= opens or tick < closes
	return _details(id) if present else {}


func _details(id: String) -> Dictionary:
	var entry: Dictionary = _catalog[id].duplicate(true)
	entry.port = population.port_for(entry)
	entry.loyalty = int(_loyalty.get(id, 0))
	entry.rank = int(entry.stats.get("航海等级", 1)) + int(entry.stats.get("战斗等级", 1))
	@warning_ignore("integer_division")
	entry.wage = mini(200, 20 + 10 * (entry.rank * 17 / 80))
	entry.drink_cost = Population.DRINK_QUOTES[int(entry.port)] if int(entry.port) < Population.DRINK_QUOTES.size() else int(entry.get("drink_cost", 3))
	return entry


func buy_drink(entry: Dictionary, captain: String) -> void:
	var modifiers: Dictionary = entry.get("drink_bonus", {})
	var increment := int(modifiers.get(captain, 6))
	_loyalty[entry.id] = mini(100, int(entry.loyalty) + increment)


func hire(entry: Dictionary) -> void:
	_officers.append(entry.id)
	_loyalty[entry.id] = mini(100, int(entry.loyalty) + 10)


func monthly_wages() -> int:
	var wages := 0
	for id in _officers:
		wages += int(_details(id).wage)
	return wages


func advance_month() -> void:
	var unavailable := _officers.duplicate()
	for id: String in commanding: unavailable.append(id)
	population.advance_month(_catalog, unavailable)


func appoint_commander(nation: int) -> Dictionary:
	var chosen := {}
	if population._roll(2) == 0:
		for person: Dictionary in _catalog.values():
			var record := int(person.get("md_record", -1))
			if record < 6 or record >= 120 or _officers.has(person.id) or commanding.has(person.id): continue
			var flags := int(person.get("flags", 0))
			if not (flags & 32): continue
			if nation == 6:
				if int(person.get("temperament", 2 if record in PIRATE_DISPOSITION else 0)) < 2: continue
			elif (flags & 31) != nation: continue
			if chosen.is_empty() or record < int(chosen.md_record): chosen = person
	elif not population.vacancies.is_empty():
		var slot: int = population.vacancies.values().min()
		var group := population._roll(6) if nation == 6 else nation
		var temperament := 2 if nation == 6 else population._roll(2)
		chosen = population._generate(Population.profile_for(slot), _catalog, group, temperament)
		if not chosen.is_empty():
			population.vacancies.erase(chosen.id)
			population.officers[chosen.id] = chosen
			_catalog[chosen.id] = chosen
	if chosen.is_empty(): return {}
	commanding[chosen.id] = true
	return {"commander": chosen.id, "level": int(chosen.stats["战斗等级"]),
		"navigation": int(chosen.stats["航海等级"]), "strength": int(chosen.stats["剑术"])}


func release_fleet_commander(id: String) -> void:
	var person := population.register_fleet_loss(id)
	if not person.is_empty():
		_catalog[person.id]=person


func release_appointed_commander(id: String) -> void:
	if not commanding.erase(id): return
	if population.officers.has(id):
		population.vacancies[id] = int(population.officers[id].md_record)
		population.officers.erase(id)
		population.current_ports.erase(id)
		_catalog.erase(id)
		_loyalty.erase(id)
	else:
		population.current_ports[id] = population._roll(42)


func save_state() -> Dictionary:
	return {"officers": _officers.duplicate(), "loyalty": _loyalty.duplicate(), "population": population.save_state()}


func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("officers") is Array or not data.get("loyalty", {}) is Dictionary:
		return false
	var officers_next: Array[String] = []
	var loyalty_next: Dictionary = {}
	var catalog_next := _catalog.duplicate(true)
	for id in population.officers:
		catalog_next.erase(id)
	for id in population.released:
		catalog_next.erase(id)
	var next_population := Population.new()
	if data.has("population") and not next_population.restore(data.population, catalog_next):
		return false
	catalog_next.merge(next_population.officers, true)
	catalog_next.merge(next_population.released_officers(), true)
	if data.officers.size() > MAX_OFFICERS:
		return false
	for id in data.officers:
		if not id is String or not catalog_next.has(id) or officers_next.has(id):
			return false
		officers_next.append(id)
	var saved_loyalty: Dictionary = data.get("loyalty", {})
	for id in saved_loyalty:
		if not catalog_next.has(id) or not _integer_in(saved_loyalty[id], 0, 100):
			return false
		loyalty_next[id] = int(saved_loyalty[id])
	_officers = officers_next
	_loyalty = loyalty_next
	_catalog = catalog_next
	population = next_population
	return true


static func _integer_in(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floor(value) and value >= low and value <= high
