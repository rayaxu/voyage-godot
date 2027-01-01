extends RefCounted

const REGIONAL_DIVISORS := [4,3,3,2,3,1,1,1]
const PORT_REGIONS := [
	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
	0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,2,2,2,
	2,2,2,2,2,2,3,3,3,3,3,3,4,4,4,4,4,4,4,4,
	4,5,5,5,6,5,6,6,6,6,6,6,5,6,7,7,7,7,7,7,
]

const OVERSEAS=preload("res://data/overseas.json")
static func fiscal_region(port:int) -> int:
	return PORT_REGIONS[int(OVERSEAS.data.ports[port-130].model) if port>=130 else port]

func open_overseas() -> void:
	for row in OVERSEAS.data.ports:
		var id := int(row.id)
		configure_port(id,int(EASTERN_PORTS.get(id,NEUTRAL)),int(row.commerce),int(row.industry),Court.CAPITALS.has(id))

const Court := preload("res://court.gd")
const NEUTRAL := 6
const NATION_COUNT := 6
const SHARE_SLOTS := Court.JAPAN + 1
const EASTERN_PORTS := {
	94:Court.MING, 95:Court.MING, 97:Court.MING,
	98:Court.JAPAN, 99:Court.JAPAN, 130:Court.MING, 131:Court.JAPAN,
	135:Court.MING, 136:Court.MING, 137:Court.MING, 140:Court.MING,
}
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
		var id := int(row.id)
		if EASTERN_PORTS.has(id):
			configure_port(id, EASTERN_PORTS[id], int(row.commerce), int(row.industry), Court.CAPITALS.has(id))
		else:
			configure_port(id, int(row.owner), int(row.commerce), int(row.industry), row.protected, row.shares)


func _valid_port_config(port: Dictionary) -> bool:
	return (
		_int_in(port.get("id"), 0, PORT_REGIONS.size() - 1) and _int_in(port.get("owner"), 0, NEUTRAL)
		and _int_in(port.get("commerce"), 1, MAX_DEVELOPMENT)
		and _int_in(port.get("industry"), 1, MAX_DEVELOPMENT)
		and port.get("protected") is bool and not _shares_from_data(port.get("shares")).is_empty()
	)


func configure_port(port_id: int, owner_id: int, commerce: int, industry: int, protected: bool = false, shares: Array = []) -> void:
	if port_id < 0 or (port_id >= PORT_REGIONS.size() and (port_id<130 or port_id>=146)) or not (owner_id == NEUTRAL or Court._nation_valid(owner_id)) or _ports.has(port_id):
		return
	var starting_shares := _shares_from_data(shares)
	if starting_shares.is_empty():
		starting_shares.resize(SHARE_SLOTS)
		starting_shares.fill(0)
		if Court._nation_valid(owner_id):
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
	if not Court._nation_valid(nation_id):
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
			result[fiscal_region(port_id)] += 1
	return result


@warning_ignore("integer_division")
func regional_revenues(nation_id: int) -> Array[int]:
	var commerce: Array[int] = [0,0,0,0,0,0,0,0]
	var industry: Array[int] = [0,0,0,0,0,0,0,0]
	for port_id: int in _ports:
		var port: Dictionary = _ports[port_id]
		if port.owner != nation_id: continue
		var region: int = fiscal_region(port_id)
		commerce[region] += int(port.commerce) * (2 if port.get("developing",false) else 1)
		industry[region] += port.industry
	return calculate_revenues(nation_id, commerce, industry)


@warning_ignore("integer_division")
static func calculate_revenues(nation_id: int, commerce: Array, industry: Array) -> Array[int]:
	var revenues: Array[int] = []
	for region in 8:
		revenues.append(commerce[region] / int(REGIONAL_DIVISORS[region]))
	# The six MD courts trace their trade network east from Europe.
	# The new capitals start in East Asia, at the same home rate.
	if nation_id in [Court.MING,Court.JAPAN]:
		var eastern:Array[int]=[0,0,0,0,0,0,0,commerce[7]/int(REGIONAL_DIVISORS[0])]
		for region in [6,5,4]:
			if industry[region]<300:break
			eastern[region]=revenues[region]
		if eastern[5]>0 and industry[3]>=300:
			eastern[3]=revenues[3]
			if industry[2]>=300:eastern[2]=revenues[2]
		if industry[1]>=300:eastern[1]=revenues[1]
		if (eastern[2]>0 or eastern[4]>0) and industry[0]>=300:eastern[0]=revenues[0]
		return eastern
	var result: Array[int] = [revenues[0],0,0,0,0,0,0,0]
	for region in [4,5,6,7]:
		if industry[region]<300: break
		result[region]=revenues[region]
	for region in [1,2]:
		if industry[region]>=300: result[region]=revenues[region]
	if (industry[2]>=300 or industry[4]>=300) and industry[3]>=300:
		result[3]=revenues[3]
	return result


static func allows_protected_investment(port_id: int, sector: String) -> bool:
	return port_id == 136 and sector == "industry"


func investment_limit(port_id: int, sector: String, available: int) -> int:
	if sector != "commerce" and sector != "industry":
		return 0
	var port: Dictionary = _ports.get(port_id, {})
	if port.is_empty() or (port.protected and not allows_protected_investment(port_id, sector)):
		return 0
	return clampi(available, 0, MAX_COMMITMENT - int(port[sector + "_pending"]))


func quote_investment(port_id: int, nation_id: int, sector: String, amount: int, available: int) -> Dictionary:
	var port := port_state(port_id)
	var limit := investment_limit(port_id, sector, available)
	if amount <= 0 or amount > limit or not (nation_id in [NEUTRAL, Court.STATELESS] or Court._nation_valid(nation_id)):
		return {"ok": false, "cost": 0, "limit": limit, "owner": port.get("owner", NEUTRAL), "trade_fame_gain": 0}
	var previous_owner: int = port.owner
	if nation_id == Court.STATELESS and not port.protected:
		port[sector + "_pending"] += amount
		return {"ok": true, "cost": amount, "limit": limit, "owner": previous_owner, "trade_fame_gain": 0, "port": port}
	if port.protected:
		# Workshop funding at the capital does not buy political influence.
		port.industry_pending += amount
		return {"ok": true, "cost": amount, "limit": limit, "owner": previous_owner, "trade_fame_gain": 0, "port": port}
	var shares: Array = port.shares
	@warning_ignore("integer_division")
	var influence := amount / int(port[sector])
	if Court._nation_valid(nation_id):
		influence = mini(influence, 100 - int(shares[nation_id]))
		shares[nation_id] += influence
	_reduce_rivals(shares, nation_id, mini(100, influence))
	reconcile_owner(port_id, port)
	port[sector + "_pending"] += amount
	var reward := 0
	if Court._nation_valid(nation_id) and port.owner == nation_id and previous_owner != nation_id:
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
	for candidate in Court.COUNTRY_IDS:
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


# A change of flag does not create a player investment, development or fame.
func wartime_transfer(port_id:int, nation:int) -> bool:
	var port:Dictionary=_ports.get(port_id,{})
	if port.is_empty() or port.protected or not Court._nation_valid(nation) or port.owner==nation:return false
	var shares:Array=port.shares
	var gain:=maxi(0,MAJORITY-int(shares[nation]))
	shares[nation]+=gain
	_reduce_rivals(shares,nation,gain)
	reconcile_owner(port_id, port)
	return true


## Daily support scan at $30E46. A remote harbor that changes hands below
## 150 commerce temporarily doubles its tax base ($30DB0, $2EC74).
## The owner scan does not award the player fame or diplomatic standing.
static func reconcile_owner(id: int, port: Dictionary) -> void:
	if port.protected: return
	var winner := NEUTRAL
	for side in port.shares.size():
		if side != NEUTRAL and int(port.shares[side]) >= MAJORITY:
			winner = side
	if winner == port.owner: return
	# $30DDE clears bit 3 if the previous owner is visited before the
	# new one. A direct transfer in the opposite order preserves the bit.
	if winner == NEUTRAL or int(port.owner) < winner:
		port.erase("developing")
	port.owner = winner
	if winner != NEUTRAL and id > 41 and id < 100 and port.commerce < 150:
		port.developing = true


static func market_opens(port: Dictionary) -> bool:
	return port.commerce >= 150 and port.erase("developing")


func settle_support(rates: RefCounted) -> void:
	for id in PORT_REGIONS.size():
		var port: Dictionary = _ports[id]
		reconcile_owner(id, port)
		if market_opens(port):
			rates.open_market(id)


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
		var owner = port.get("owner")
		if not _int_in(owner, 0, Court.JAPAN) or not port.get("protected") is bool:
			return false
		var new_capital := id in [98,136]
		var legacy_capital: bool = new_capital and port.get("shares") is Array and port.shares.size() == NATION_COUNT
		if port.protected != _baseline[id].protected and not legacy_capital:
			return false
		if new_capital and not legacy_capital and owner != Court.CAPITALS[id]:
			return false
		for sector: String in ["commerce", "industry"]:
			if not _int_in(port.get(sector), 1, MAX_DEVELOPMENT) or not _int_in(port.get(sector + "_pending"), 0, MAX_COMMITMENT):
				return false
			if port.protected and not allows_protected_investment(id, sector) and int(port[sector + "_pending"]) != 0:
				return false
		var shares := _shares_from_data(port.get("shares"))
		if shares.is_empty():
			return false
		if legacy_capital:
			owner = int(Court.CAPITALS[id])
			shares = _baseline[id].shares.duplicate()
		restored_ports[id] = {
			"owner": int(owner), "protected": _baseline[id].protected, "shares": shares,
			"commerce": int(port.commerce), "industry": int(port.industry),
			"commerce_pending": 0 if legacy_capital else int(port.commerce_pending),
			"industry_pending": 0 if legacy_capital else int(port.industry_pending),
		}
		if port.has("developing"):
			if id <= 41 or id >= 100 or not port.developing is bool or not port.developing or owner == NEUTRAL or port.protected:
				return false
			restored_ports[id].developing = true
	_ports = restored_ports
	trade_fame = int(fame)
	return true


func _shares_from_data(source: Variant) -> Array[int]:
	var shares: Array[int] = []
	if not source is Array or source.size() not in [NATION_COUNT,SHARE_SLOTS]:
		return shares
	var total := 0
	for value in source:
		if not _int_in(value, 0, 100):
			return []
		shares.append(int(value))
		total += int(value)
	if total > 100:
		return []
	if shares.size() == NATION_COUNT:
		shares.append_array([0,0,0])
	return shares if shares[NEUTRAL] == 0 else []


func _int_in(value: Variant, lower: int, upper: int) -> bool:
	return (value is int or value is float) and value >= lower and value <= upper and int(value) == value
