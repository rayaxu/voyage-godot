extends RefCounted

const REGIONAL_DIVISORS := [4,3,3,2,3,1,1,1]
const PORT_REGIONS := [
	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,2,2,2,
	2,2,2,2,2,2,3,3,3,3,3,3,4,4,4,4,4,4,4,4,
	4,5,5,5,6,5,6,6,6,6,6,6,5,6,7,7,7,7,7,7,
]

const NEUTRAL := 6
const NATION_COUNT := 6
const MAX_COMMITMENT := 50000
const MAX_FAME := 50000
const MAJORITY := 75
const DEVELOPMENT_COST := 300
const MAX_DEVELOPMENT := 1000
const CONFIG_PATH := "res://data/md_economy.json"

var trade_fame := 0
var _ports: Dictionary = {}
var _baseline: Dictionary = {}


func _init() -> void:
	var source: Variant
	if ResourceLoader.exists(CONFIG_PATH, "JSON"):
		var configuration := ResourceLoader.load(CONFIG_PATH, "JSON") as JSON
		if configuration != null:
			source = configuration.data
	elif FileAccess.file_exists(CONFIG_PATH):
		source = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
	else:
		return
	if source is Dictionary:
		source = source.get("ports")
	if not source is Array:
		push_error("Invalid economy port configuration")
		return
	for row: Variant in source:
		if not row is Dictionary or not _valid_port_config(row):
			push_error("Invalid entry in economy port configuration")
			continue
		configure_port(int(row.id), int(row.owner), int(row.commerce), int(row.industry), row.protected, row.shares)


func _valid_port_config(port: Dictionary) -> bool:
	return (
		_int_in(port.get("id"), 0, PORT_REGIONS.size() - 1) and _int_in(port.get("owner"), 0, NEUTRAL)
		and _int_in(port.get("commerce"), 1, MAX_DEVELOPMENT)
		and _int_in(port.get("industry"), 1, MAX_DEVELOPMENT)
		and port.get("protected") is bool and not _shares_from_data(port.get("shares")).is_empty()
	)


func configure_port(port_id: int, owner_id: int, commerce: int, industry: int, protected: bool = false, shares: Array = []) -> void:
	if port_id < 0 or port_id >= PORT_REGIONS.size() or owner_id < 0 or owner_id > NEUTRAL or _ports.has(port_id):
		return
	var starting_shares := _shares_from_data(shares)
	if starting_shares.is_empty():
		starting_shares.resize(NATION_COUNT)
		starting_shares.fill(0)
		if owner_id < NATION_COUNT:
			starting_shares[owner_id] = 100
	_ports[port_id] = {
		"owner": owner_id, "commerce": clampi(commerce, 1, MAX_DEVELOPMENT),
		"industry": clampi(industry, 1, MAX_DEVELOPMENT),
		"protected": protected, "shares": starting_shares,
		"commerce_pending": 0, "industry_pending": 0,
	}
	_baseline[port_id] = port_state(port_id)


func port_state(port_id: int) -> Dictionary:
	return _ports.get(port_id, {}).duplicate(true)


func allied_port_count(nation_id: int) -> int:
	if nation_id < 0 or nation_id >= NATION_COUNT:
		return 0
	var count := 0
	for port: Dictionary in _ports.values():
		if int(port.owner) == nation_id:
			count += 1
	return count


func regional_alliances(nation_id: int) -> Array[int]:
	var result: Array[int] = [0,0,0,0,0,0,0,0]
	for port_id: int in _ports:
		if _ports[port_id].owner == nation_id:
			result[PORT_REGIONS[port_id]] += 1
	return result


@warning_ignore("integer_division")
func regional_revenues(nation_id: int) -> Array[int]:
	var commerce: Array[int] = [0,0,0,0,0,0,0,0]
	var industry: Array[int] = [0,0,0,0,0,0,0,0]
	for port_id: int in _ports:
		var port: Dictionary = _ports[port_id]
		if port.owner != nation_id: continue
		var region: int = PORT_REGIONS[port_id]
		commerce[region] += port.commerce
		industry[region] += port.industry
	var revenues: Array[int] = []
	for region in 8:
		revenues.append(commerce[region] / int(REGIONAL_DIVISORS[region]))
	var result: Array[int] = [revenues[0],0,0,0,0,0,0,0]
	for region in [4,5,6,7]:
		if industry[region]<300: break
		result[region]=revenues[region]
	for region in [1,2]:
		if industry[region]>=300: result[region]=revenues[region]
	if (industry[2]>=300 or industry[4]>=300) and industry[3]>=300:
		result[3]=revenues[3]
	return result


func investment_limit(port_id: int, sector: String, available: int) -> int:
	if sector != "commerce" and sector != "industry":
		return 0
	var port: Dictionary = _ports.get(port_id, {})
	if port.is_empty() or port.protected:
		return 0
	return clampi(available, 0, MAX_COMMITMENT - int(port[sector + "_pending"]))


func quote_investment(port_id: int, nation_id: int, sector: String, amount: int, available: int) -> Dictionary:
	var port := port_state(port_id)
	var limit := investment_limit(port_id, sector, available)
	if amount <= 0 or amount > limit or nation_id < 0 or nation_id > NEUTRAL:
		return {"ok": false, "cost": 0, "limit": limit, "owner": port.get("owner", NEUTRAL), "trade_fame_gain": 0}
	var previous_owner: int = port.owner
	var shares: Array = port.shares
	@warning_ignore("integer_division")
	var influence := amount / int(port[sector])
	if nation_id < NATION_COUNT:
		influence = mini(influence, 100 - int(shares[nation_id]))
		shares[nation_id] += influence
	_reduce_rivals(shares, nation_id, mini(100, influence))
	port.owner = NEUTRAL
	for claimant in NATION_COUNT:
		if int(shares[claimant]) >= MAJORITY:
			port.owner = claimant
			break
	port[sector + "_pending"] += amount
	var reward := 0
	if nation_id < NATION_COUNT and port.owner == nation_id and previous_owner != nation_id:
		reward = mini(int(port.commerce) + int(port.industry), MAX_FAME - trade_fame)
	return {"ok": true, "cost": amount, "limit": limit, "owner": port.owner, "trade_fame_gain": reward, "port": port}


func invest(port_id: int, nation_id: int, sector: String, amount: int, available: int) -> Dictionary:
	var result := quote_investment(port_id, nation_id, sector, amount, available)
	if result.ok:
		_ports[port_id] = result.port.duplicate(true)
		grant_trade_fame(result.trade_fame_gain)
	return result


func _reduce_rivals(shares: Array, nation_id: int, influence: int) -> void:
	var rivals: Array[int] = []
	for candidate in NATION_COUNT:
		if candidate != nation_id and int(shares[candidate]) > 0:
			rivals.append(candidate)
	if rivals.is_empty():
		return
	@warning_ignore("integer_division")
	var equal_share := influence / rivals.size()
	for rival in rivals:
		var transferred := mini(int(shares[rival]), equal_share)
		shares[rival] -= transferred
		influence -= transferred
	while influence > 0:
		var remaining := influence
		for rival in rivals:
			if shares[rival] > 0:
				shares[rival] -= 1
				influence -= 1
				if influence == 0:
					return
		if influence == remaining:
			return


func settle_month() -> void:
	for port: Dictionary in _ports.values():
		for sector: String in ["commerce", "industry"]:
			var committed := sector + "_pending"
			@warning_ignore("integer_division")
			var growth := int(port[committed]) / DEVELOPMENT_COST
			port[sector] = mini(MAX_DEVELOPMENT, int(port[sector]) + growth)
			port[committed] = 0


func grant_trade_fame(points: int) -> int:
	var gained := clampi(points, 0, MAX_FAME - trade_fame)
	trade_fame += gained
	return gained


func save_state() -> Dictionary:
	var ports := {}
	for id: int in _ports:
		if _ports[id] != _baseline[id]:
			ports[str(id)] = port_state(id)
	return {"trade_fame": trade_fame, "ports": ports}


func restore(data: Dictionary) -> bool:
	var ports: Variant = data.get("ports", {})
	var fame: Variant = data.get("trade_fame", 0)
	if not ports is Dictionary or not _int_in(fame, 0, MAX_FAME):
		return false
	var restored_ports := _baseline.duplicate(true)
	var seen_ids := {}
	for key: Variant in ports:
		if not str(key).is_valid_int() or int(key) < 0 or not ports[key] is Dictionary:
			return false
		var id := int(key)
		if not _baseline.has(id) or seen_ids.has(id):
			return false
		seen_ids[id] = true
		var port: Dictionary = ports[key]
		if not _int_in(port.get("owner"), 0, NEUTRAL) or not port.get("protected") is bool or port.protected != _baseline[id].protected:
			return false
		for sector: String in ["commerce", "industry"]:
			if not _int_in(port.get(sector), 1, MAX_DEVELOPMENT) or not _int_in(port.get(sector + "_pending"), 0, MAX_COMMITMENT):
				return false
			if port.protected and int(port[sector + "_pending"]) != 0:
				return false
		var shares := _shares_from_data(port.get("shares"))
		if shares.is_empty():
			return false
		restored_ports[id] = {
			"owner": int(port.owner), "protected": port.protected, "shares": shares,
			"commerce": int(port.commerce), "industry": int(port.industry),
			"commerce_pending": int(port.commerce_pending), "industry_pending": int(port.industry_pending),
		}
	_ports = restored_ports
	trade_fame = int(fame)
	return true


func _shares_from_data(source: Variant) -> Array[int]:
	var shares: Array[int] = []
	if not source is Array or source.size() != NATION_COUNT:
		return shares
	var total := 0
	for value in source:
		if not _int_in(value, 0, 100):
			return []
		shares.append(int(value))
		total += int(value)
	return shares if total <= 100 else []


func _int_in(value: Variant, lower: int, upper: int) -> bool:
	return (value is int or value is float) and value >= lower and value <= upper and int(value) == value
