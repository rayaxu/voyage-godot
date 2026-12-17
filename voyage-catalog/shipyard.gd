extends RefCounted
const Regional = preload("res://regional_ships.gd")

const INDUSTRY_CAP := 1000
const INVESTMENT_STEP := 50
const INVESTMENT_PRICE := 100

const CAMPAIGN_MATERIALS := {
	"teak": "柚木", "cedar": "杉木", "beech": "山毛榉", "oak": "橡木",
	"copper": "铜包板", "iron": "铁包板", "ironclad": "铁甲"
}

const PORTS := {
	"yingtian": {"industry": 650, "models": ["eight_oar_ship", "shachuan", "daming_treasure", "zhenghe_treasure"]},
	"suzhou": {"industry": 550, "models": ["eight_oar_ship", "shachuan"]},
	"quanzhou": {"industry": 500, "models": ["shuiju_ship", "haicang", "fuchuan", "guangchuan"]},
	"fuzhou": {"industry": 400, "models": ["eight_oar_ship", "shuiju_ship", "haicang", "fuchuan"]},
	"hakata": {"industry": 450, "models": ["eight_oar_ship", "ocean_warship"]},
	"jepo": {"industry": 300, "models": ["eight_oar_ship", "turtle_ship"]},
	"cebu": {"industry": 200, "models": ["hainan_ship", "nan_yang_cutter"]},
	"tidore": {"industry": 300, "models": ["hainan_ship", "nan_yang_cutter", "night_tide"]},
	"banda": {"industry": 250, "models": ["hainan_ship", "nan_yang_cutter", "fog_lantern"]},
}

const MODELS := {
	"hainan_ship": {"industry": 200, "price": 1200, "days": 2, "capacity": 14},
	"eight_oar_ship": {"industry": 250, "price": 1400, "days": 3, "capacity": 16},
	"shuiju_ship": {"industry": 400, "price": 30000, "days": 4, "capacity": 18},
	"nan_yang_cutter": {"industry": 450, "price": 6000, "days": 4, "capacity": 18},
	"turtle_ship": {"industry": 450, "price": 34000, "days": 5, "capacity": 18},
	"haicang": {"industry": 550, "price": 30000, "days": 5, "capacity": 20},
	"fuchuan": {"industry": 650, "price": 60000, "days": 6, "capacity": 24},
	"guangchuan": {"industry": 650, "price": 40000, "days": 6, "capacity": 24},
	"shachuan": {"industry": 700, "price": 40000, "days": 6, "capacity": 26},
	"night_tide": {"industry": 500, "price": 16000, "days": 5, "capacity": 23, "sales": {"cebu_palm_wine": 15}},
	"fog_lantern": {"industry": 550, "price": 20000, "days": 6, "capacity": 25, "sales": {"banda_nutmeg": 16}},
	"ocean_warship": {"industry": 850, "price": 60000, "days": 7, "capacity": 27},
	"daming_treasure": {"industry": 900, "price": 300000, "days": 8, "capacity": 30},
	"zhenghe_treasure": {"industry": 900, "price": 320000, "days": 8, "capacity": 34,
		"sales": {"min_fir": 18, "tidore_cloves": 18}},
}

# Original port regions and hull construction parameters, CRC E040F0DA.
static var _native: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/native_shipyard.json"))
static var _campaign_models: Dictionary = _read_campaign_models()


@warning_ignore("integer_division")
static func _read_campaign_models() -> Dictionary:
	var models := {}
	for index in _native.models.size():
		var row: Dictionary = _native.models[index]
		var model := row.duplicate()
		model.native_index = index
		model.price = _construction_price(int(row.base_price_unit), 0)
		# Combat uses a 2-3 tile movement allowance rather than sailing ratings.
		model.movement = 3 if int(row.crew) <= 60 else 2
		for field in ["hull", "crew", "guns", "hold", "sails", "oars"]:
			model[field] = int(row[field])
		models[row.id] = model
	return models


static func campaign_model(ship_id: String) -> Dictionary:
	if Regional.entries.has(ship_id):return Regional.build(ship_id,"teak",0)
	return _campaign_models.get(ship_id, {})


static func native_shipyard_model(ship_id: String) -> Dictionary:
	match ship_id:
		"coastal_caravel", "caravel": return campaign_model("caravela_latina")
		"rebellion", "bacchus", "galleon": return campaign_model("md_ship_10")
		"cutter": return campaign_model("md_ship_12")
		_: return campaign_model(ship_id)


static func used_pool(port: int, industry: int, commerce: int) -> Dictionary:
	if campaign_industry(port) < 0:
		return {"local": [], "common": []}
	var regional: Array = _native.used_regions[int(_native.towns[preload("res://overseas_registry.gd").model(port)][1])]
	var regional_count := 0
	for model in regional:
		if int(_native.models[int(model)].industry) <= industry:
			regional_count += 1
	# $052E20 first counts matches, then $052E9E samples the unfiltered prefix.
	var local: Array[int] = []
	for index in regional_count:
		local.append(int(regional[index]))
	@warning_ignore("integer_division")
	var common_count := clampi(commerce, 0, 680) / 40 + 1
	var common: Array[int] = []
	for index in common_count:
		common.append(int(_native.used_common[index]))
	return {"local": local, "common": common}


static func used_offer(model_id: int) -> Dictionary:
	if model_id < 0 or model_id >= _native.models.size():
		return {}
	var row: Dictionary = _native.models[model_id]
	var offer := campaign_model(row.id).duplicate()
	offer.price = int(row.base_price_unit) * 10
	offer.hull = roundi(float(row.duration) * 0.75)
	offer.hold = int(row.used_hold)
	offer.crew = int(row.used_crew)
	offer.guns = int(row.used_guns)
	return offer


@warning_ignore("integer_division")
static func _construction_price(base: int, material_grade: int) -> int:
	return (base * 4 / 5 + base * material_grade / 10) * 10


@warning_ignore("integer_division")
static func campaign_build(ship_id: String, material := "teak") -> Dictionary:
	if Regional.entries.has(ship_id):return Regional.build(ship_id,material,CAMPAIGN_MATERIALS.keys().find(material))
	var model := campaign_model(ship_id).duplicate()
	if ship_id == "md_ship_22":
		material = "ironclad"
	var grade := CAMPAIGN_MATERIALS.keys().find(material)
	if model.is_empty() or grade < 0:
		return {}
	model.price = _construction_price(int(model.base_price_unit), grade)
	# JP $4943C–$49466 clamps the completed hull after the material bonus.
	model.hull = mini(100, int(model.duration) * (8 + grade) / 10)
	model.material = material
	return model


static func campaign_industry(port_id: int) -> int:
	if port_id>=130 and port_id<146:return int(preload("res://data/overseas.json").data.ports[port_id-130].industry)
	if port_id < 0 or port_id >= _native.towns.size():
		return -1
	return int(_native.towns[port_id][0])


static func campaign_models(port_id: int, industry_level := -1) -> Array[String]:
	var result: Array[String] = []
	if campaign_industry(port_id) < 0:
		return result
	var industry := campaign_industry(port_id) if industry_level < 0 else clampi(industry_level, 0, INDUSTRY_CAP)
	for index: float in _native.regions[int(_native.towns[preload("res://overseas_registry.gd").model(port_id)][1])]:
		var model: Dictionary = _native.models[int(index)]
		if int(model.industry) <= industry:
			result.append(model.id)
	return result


@warning_ignore("integer_division")
static func campaign_materials(industry: int) -> Array:
	# The native construction counter starts with three woods and adds a
	# material per 200 industrial points above 500.
	var count := 3 + maxi(industry - 500, 0) / 200
	return CAMPAIGN_MATERIALS.keys().slice(0, mini(count, 6))


@warning_ignore("integer_division")
static func delivery_days(duration: int, industry: int) -> int:
	return (100 - industry / 50) * duration / 100


static func campaign_quote(port_id: int, ship_id: String, industry_level := -1, material := "teak") -> Dictionary:
	if ship_id not in campaign_models(port_id, industry_level):
		return {}
	var industry := campaign_industry(port_id) if industry_level < 0 else clampi(industry_level, 0, INDUSTRY_CAP)
	if material not in campaign_materials(industry):
		material = "teak"
	var quote := campaign_build(ship_id, material)
	if quote.is_empty():
		return quote
	quote.days = delivery_days(int(quote.duration), industry)
	return quote


var _industry: Dictionary = {}
var _contracts: Dictionary = {}
var _fleet: Dictionary = {}
var campaign_material := "teak"
var _used_stock: Array[Dictionary] = []
var _used_rng := randi()


func arrive_used_yard(port: int, industry: int, commerce: int, opening_lisbon := false) -> void:
	if campaign_industry(port) < 0:
		return
	var index := _stock_index(port)
	if index >= 0:
		var row := _used_stock.pop_at(index) as Dictionary
		_used_stock.push_front(row)
		return
	var pool := used_pool(port, industry, commerce)
	var lots: Array[int] = []
	if opening_lisbon and port == 0 and industry == campaign_industry(0):
		lots.assign([7, 18, 19, 13, 2])
	else:
		if not pool.local.is_empty():
			for draw in 3:
				lots.append(pool.local[_used_roll(pool.local.size())])
		for draw in 2:
			lots.append(pool.common[_used_roll(pool.common.size())])
		while lots.size() < 5:
			lots.append(-1)
	_used_stock.push_front({"port": port, "lots": lots})
	if _used_stock.size() > 3:
		_used_stock.pop_back()


func cached_used_offer(port: int, slot: int) -> Dictionary:
	var index := _stock_index(port)
	if index < 0 or slot < 0 or slot >= 5:
		return {}
	return used_offer(_used_stock[index].lots[slot])


func remove_used_lot(port: int, slot: int) -> void:
	var index := _stock_index(port)
	if index >= 0 and slot >= 0 and slot < 5:
		_used_stock[index].lots[slot] = -1


func has_used_yard(port: int) -> bool:
	return _stock_index(port) >= 0


func save_used_yards() -> Dictionary:
	return {"seed": _used_rng, "stock": _used_stock.duplicate(true)}


func restore_used_yards(data: Variant) -> bool:
	if not data is Dictionary or not data.get("stock") is Array or data.stock.size() > 3:
		return false
	if not _yard_integer(data.get("seed"), 0, 0xffffffff):
		return false
	var visited := {}
	var stock: Array[Dictionary] = []
	for row: Variant in data.stock:
		if not row is Dictionary or not _yard_integer(row.get("port"), 0, 145) or campaign_industry(int(row.port))<0:
			return false
		var port := int(row.port)
		if visited.has(port) or not row.get("lots") is Array or row.lots.size() != 5:
			return false
		var lots: Array[int] = []
		for lot: Variant in row.lots:
			if not _yard_integer(lot, -1, _native.models.size() - 1):
				return false
			lots.append(int(lot))
		visited[port] = true
		stock.append({"port": port, "lots": lots})
	_used_stock = stock
	_used_rng = int(data.seed)
	return true


static func _yard_integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value == floor(value) and value >= low and value <= high


func _stock_index(port: int) -> int:
	return _used_stock.find_custom(func(row: Dictionary): return row.port == port)


func _used_roll(limit: int) -> int:
	# $007636: the MD's 32-bit LCG and high-word bounded draw.
	_used_rng = (_used_rng * 0x41c64e6d + 0x3039) & 0xffffffff
	return ((_used_rng >> 16) & 0x7fff) % limit


func industry(port_id: String) -> int:
	return _industry.get(port_id, PORTS[port_id].industry)


func invest(port_id: String) -> void:
	_industry[port_id] = mini(INDUSTRY_CAP, industry(port_id) + INVESTMENT_STEP)


func contract(port_id: String) -> Dictionary:
	return _contracts.get(port_id, {}).duplicate()


static func valid_design(ship_id: String, design: Variant) -> bool:
	if not design is Dictionary: return false
	if design.is_empty(): return true
	var model := campaign_model(ship_id)
	if model.is_empty(): return false
	for key in ["crew", "gunports"]:
		var number: Variant = design.get(key)
		if not (number is int or number is float) or not is_finite(number) or number != floor(number): return false
	var ship_name: Variant = design.get("name", "")
	if not ship_name is String or ship_name.length() > 24 or "\n" in ship_name or "\r" in ship_name: return false
	return design.crew >= model.minimum_crew and design.crew <= model.crew and design.gunports >= 0 \
		and design.gunports <= model.guns and design.crew + design.gunports <= model.volume


static func ordered_ship(pending: Dictionary) -> Dictionary:
	var spec := campaign_build(pending.id, pending.get("material", "teak"))
	var design: Dictionary = pending.get("design", {})
	if spec.is_empty() or not valid_design(pending.id, design): return {}
	if not design.is_empty():
		spec.crew = int(design.crew)
		spec.guns = int(design.gunports)
		spec.hold = Regional.hold(pending.id,spec.volume,spec.crew,spec.guns)
		if not str(design.get("name", "")).strip_edges().is_empty():
			spec.name = str(design.name).strip_edges()
	return spec


func order(port_id: String, ship_id: String, day: int, days := -1, material := "teak", design := {}) -> bool:
	if not valid_design(ship_id, design): return false
	if _contracts.has(port_id) or (days < 0 and not MODELS.has(ship_id)):
		return false
	var duration := int(MODELS[ship_id].days) if days < 0 else days
	_contracts[port_id] = {"id": ship_id, "ready_day": day + duration}
	if not design.is_empty(): _contracts[port_id].design = design.duplicate()
	if material != "teak":
		_contracts[port_id].material = material
	return true


func save_campaign_contracts() -> Dictionary:
	return _contracts.duplicate(true)


func restore_campaign_contracts(data: Variant) -> bool:
	if not data is Dictionary: return false
	var contracts := {}
	for port: Variant in data:
		var pending: Variant = data[port]
		if not port is String or not port.is_valid_int() or port != str(port.to_int()) or not pending is Dictionary:
			return false
		var ship: Variant = pending.get("id")
		var ready: Variant = pending.get("ready_day")
		if not ship is String or campaign_industry(port.to_int()) < 0 or campaign_model(ship).is_empty():
			return false
		if not (ready is int or ready is float) or not is_finite(ready) or ready != floor(ready) or ready < 1 or ready > 10000000:
			return false
		contracts[port] = {"id": ship, "ready_day": int(ready)}
		if not valid_design(ship, pending.get("design", {})): return false
		if pending.has("design"): contracts[port].design = pending.design.duplicate()
		var material: Variant = pending.get("material", "teak")
		if not material is String or not CAMPAIGN_MATERIALS.has(material):
			return false
		if material != "teak":
			contracts[port].material = material
	_contracts = contracts
	return true


func collect(port_id: String) -> bool:
	if not _contracts.has(port_id): return false
	var ship_id: String = _contracts[port_id].id
	_fleet[ship_id] = _fleet.get(ship_id, 0) + 1
	_contracts.erase(port_id)
	return true


func owns(ship_id: String) -> bool:
	return _fleet.has(ship_id)


func fleet() -> Dictionary:
	return _fleet.duplicate()


func cargo_capacity(starter_capacity: int) -> int:
	var capacity := starter_capacity
	for ship_id in _fleet:
		capacity = maxi(capacity, MODELS[ship_id].capacity)
	return capacity


func has_order_for(ship_id: String) -> bool:
	for pending in _contracts.values():
		if pending.id == ship_id:
			return true
	return false
