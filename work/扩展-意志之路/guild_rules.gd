extends RefCounted

# Standalone expansion calculations. All progress belongs to the caller's save.
const Yard = preload("res://shipyard.gd")

static func can_introduce(p: Dictionary, ctx: Dictionary) -> bool:
	if not p.transfer or ctx.get("company", "") != p.company:
		return false
	if not ctx.get("free_to_leave", false) or ctx.get("protected", true) or not ctx.get("has_replacement", false):
		return false
	if ctx.get("cooldown_days_left", 0) > 0 or ctx.get("already_hired", true):
		return false
	var lead := int(ctx.get("own", 0))
	var rival := int(ctx.get("rival", 100))
	var pressure := lead >= 35 and lead <= 100 and rival >= 0 and rival <= 15 and lead - rival >= 20 and lead + rival <= 100 and bool(ctx.get("first", false))
	var routes := int(ctx.get("distinct_routes", 0))
	var partner := int(ctx.get("partner_jobs", 0)) >= int(p.backup_referrals)
	return partner or (pressure and routes >= maxi(2, int(p.proof)))

static func missing(ship: Dictionary, record: Dictionary) -> Array[String]:
	var reasons: Array[String] = []
	if ship.id in record.get("licenses", []):
		return reasons
	if not int(ship.yard_id) in record.get("visited", []):
		reasons.append("亲访" + str(ship.yard) + "船厂")
	var firms: Dictionary = record.get("firms", {})
	var ties: Dictionary = firms.get(ship.company, {})
	if not (ties.get("cooperation", false) or ties.get("wartime_delivery", false) or ties.get("senior_joined", false)):
		reasons.append(ship.contract + "，或完成本会战时委托，或正式聘任本会资深航海士")
	if not int(ship.home_region) in record.get("chairs", []):
		var done := int(record.get("achievements", {}).get(ship.id, 0))
		if done < int(ship.qty):
			reasons.append(ship.other + " × " + str(int(ship.qty) - done))
	return reasons

# Regional hulls are keyed by their own IDs and never occupy a JP ship index.
static var regional: Dictionary = _read_hulls()

static func _read_hulls() -> Dictionary:
	var result := {}
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://八国商会.json"))
	for hull in catalog.hulls:
		result[hull.id]=hull
	return result

static func hull_quote(key: String, record: Dictionary, port: int, industry: int, material := "teak") -> Dictionary:
	if not regional.has(key):
		return Yard.campaign_quote(port,key,industry,material)
	var h: Dictionary = regional[key]
	if industry < h.industry or industry > 1000 or material not in Yard.campaign_materials(industry):
		return {}
	if not h.yards.any(func(y):return int(y.id)==port):
		return {}
	if h.has("job") and not record.get("settled",{}).get(h.job,false):return {}
	for good in h.sales:
		if record.get("sales",{}).get(good,0)<h.sales[good]:
			return {}
	if h.unique:
		for entry in record.get("orders",{}).values():
			if entry.id==key and entry.status!="lost":
				return {}
	var m := h.duplicate(true)
	var grade := Yard.CAMPAIGN_MATERIALS.keys().find(material)
	m.material=material
	m.price=ceili(float(h.price)*(8+grade)/8.0)
	m.days=Yard.delivery_days(int(h.duration),industry)
	m.hull=mini(100,floori(float(h.duration)*(8+grade)/10.0))
	m.movement=3 if h.crew<=60 else 2
	m.sails=m.rudder
	m.oars=m.propulsion
	m.default_hold=m.hold
	m.limit_crew=m.crew
	m.limit_guns=m.guns
	m.standard_crew=m.crew
	m.standard_guns=m.guns
	m.perk_id=""
	return m

# Feed the already rolled hull loss into this step before applying the sinking check.
# The turn counter is shared by the battle, never by an individual ship or flagship.
static func battle_damage(record: Dictionary, fleet: String, lead: String, target: String, turn: int, raw_loss: int) -> int:
	var loss := maxi(raw_loss,0)
	if turn < 1 or turn > 3 or fleet.is_empty() or flagship(record,lead,fleet)!="guard":
		return loss
	var vessel: Dictionary = record.get("orders",{}).get(target,{})
	if vessel.get("status","")!="active" or vessel.get("fleet","")!=fleet:
		return loss
	return loss-floori(loss/5.0)

static func quote(ship: Dictionary, record: Dictionary, port: int, industry: int, material := "teak") -> Dictionary:
	if regional.has(ship.id):
		return hull_quote(ship.id,record,port,industry,material)
	if port != int(ship.yard_id) or not missing(ship, record).is_empty():
		return {}
	if industry < int(ship.industry) or industry > 1000 or material not in Yard.campaign_materials(industry):
		return {}
	if ship.unique:
		for entry in record.get("orders",{}).values():
			if entry.id == ship.id and entry.status != "lost":
				return {}
	var model := hull_quote(ship.base_id, record, port, industry, material)
	if model.is_empty() or int(ship.base_index) != int(model.native_index):
		return {}
	model.base_id = ship.base_id
	model.id = ship.id
	model.name = ship.name
	model.price = ceili(int(model.price) * 1.25)
	model.days = int(model.days) + 10
	for k in ["hold", "guns", "crew", "volume", "propulsion", "rudder", "gross_volume", "rig"]:
		model[k] = int(ship[k])
	if model.volume != model.hold + model.crew + model.guns or model.gross_volume != model.volume + int(ship.reserved):
		return {}
	model.sails = model.rudder
	model.oars = model.propulsion
	model.reserved = int(ship.reserved)
	model.perk_id = ship.perk
	model.default_hold = model.hold
	model.limit_crew = model.crew
	model.limit_guns = model.guns
	model.standard_crew = int(ship.base_crew)
	model.standard_guns = int(ship.base_guns)
	return model

static func legacy_available(ship: Dictionary, yard: String, industry: int, sales: Dictionary) -> bool:
	if not Yard.PORTS.has(yard) or not Yard.MODELS.has(ship.id) or ship.id not in Yard.PORTS[yard].models:
		return false
	var spec: Dictionary = Yard.MODELS[ship.id]
	if industry < int(spec.industry) or industry > Yard.INDUSTRY_CAP:
		return false
	for item in spec.get("sales", {}):
		if sales.get(item, 0) < spec.sales[item]:
			return false
	return true

static var weather: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/native_weather.json"))

static func refit(m: Dictionary, crew: int, guns: int) -> Dictionary:
	if m.is_empty() or crew < m.minimum_crew or crew > m.limit_crew or guns < 0 or guns > m.limit_guns:
		return {}
	var spec := m.duplicate()
	spec.crew = crew
	spec.guns = guns
	# Extra berths and gun slots cannot be converted into bonus freight space.
	spec.hold = int(m.default_hold) + mini(int(m.get("convertible_berths",1000)),maxi(0,int(m.standard_crew)-crew)) + maxi(0,int(m.standard_guns)-guns)
	spec.unused = int(m.volume) - crew - guns - spec.hold
	return spec

# Mirrors sea_voyage._ship_speed for the extension's default layout, full sail.
static func knots(s: Dictionary, variant: bool, cargo: int, strength: int, wind: int, level: int, skill: int, fatigue := 0, watch := 1.0) -> float:
	var pre := "" if variant else "base_"
	if cargo < 0 or cargo > s[pre+"hold"] or strength not in range(8) or wind not in range(8):
		return 0.0
	var force := maxi(3,strength) if s.rowing else strength
	# Dedicated expansion space changes capacity only. Above base payload, keep full-load drag.
	var load := minf(1.0,float(cargo + int(s.base_crew) + int(s.base_guns)) / float(s.base_volume))
	var efficiency := int(weather.sail_efficiency[wind][int(s.rig)])
	var speed := float(force * efficiency * int(s[pre+"propulsion"])) / 150.0
	speed *= clampf(watch,0,1) * clampf(1.8-load,0.0,1.5)
	speed = minf(30.0, speed*(1.0+level/10.0))
	speed = minf(40.0, speed*skill/75.0)
	if wind in [3,4,5]:
		speed *= float(s[pre+"rudder"])/100.0
	return speed * (1.0-clampi(fatigue,0,100)/250.0) * 0.5

# The owner's register spans fleets, laid-up hulls and work in progress.
static func order(ship: Dictionary, record: Dictionary, port: int, industry: int, day: int, material := "teak") -> String:
	var model := quote(ship,record,port,industry,material)
	if model.is_empty() or day < 0 or record.get("gold",0) < model.price:
		return ""
	var book: Dictionary = record.get_or_add("orders",{})
	var serial := int(record.get("serial",0))+1
	var uid := "yard-"+str(serial)
	if book.has(uid):
		return ""
	var licenses: Array = record.get_or_add("licenses",[])
	if ship.has("company") and ship.id not in licenses:
		licenses.append(ship.id)
	record.serial = serial
	record.gold -= model.price
	book[uid] = {"id":ship.id,"ready":day+int(model.days),"status":"building","model":model}
	return uid

static func deliver(record: Dictionary, uid: String, day: int) -> bool:
	var entry: Dictionary = record.get("orders",{}).get(uid,{})
	if entry.get("status","") != "building" or day < int(entry.ready):
		return false
	entry.status = "reserve"
	return true

static func assign(record: Dictionary, uid: String, fleet: String) -> bool:
	var entry: Dictionary = record.get("orders",{}).get(uid,{})
	if entry.get("status","") not in ["active","reserve"]:
		return false
	entry.status = "reserve" if fleet.is_empty() else "active"
	entry.fleet = fleet
	return true

static func lost(record: Dictionary, uid: String) -> bool:
	var entry: Dictionary = record.get("orders",{}).get(uid,{})
	if entry.get("status","") != "active":
		return false
	entry.status = "lost"
	return true

static func flagship(record: Dictionary, uid: String, fleet: String) -> String:
	var entry: Dictionary = record.get("orders",{}).get(uid,{})
	if entry.get("status","") != "active" or entry.fleet != fleet:
		return ""
	return entry.model.perk_id

# Apply the selected flagship once to a convoy. Wind is relative to heading.
static func convoy(perk: String, speeds: Array, wind: int, empty_return := false) -> float:
	if speeds.is_empty() or wind not in range(8):
		return 0.0
	var speed := maxf(0.0,float(speeds.min()))
	if perk == "wind" and wind in [3,4,5]: return speed * 1.12
	if perk == "reach" and wind in [1,2,6,7]: return speed * 1.10
	if perk == "home" and empty_return: return speed * 1.15
	return speed

# Quote each participating ship with the same flagship, even when its hull is ordinary.
static func fleet_terms(perk: String, reserve: int, mileage: int, fee: int, storm: int) -> Dictionary:
	return {
		"reserve":ceili(reserve*0.8) if perk=="reserve" else reserve,
		"mileage":ceili(mileage*0.8) if perk=="toll" else mileage,
		"bonus":floori(fee*0.1) if perk=="fee" else 0,
		"storm":ceili(storm*0.5) if perk=="storm" else storm,
		"loading":1
	}

# One designated flagship per convoy. A member supplies its own base speed and expenses.
static func sailing_party(record: Dictionary, fleet: String, lead: String, members: Dictionary, wind: int, returning := false) -> Dictionary:
	if fleet.is_empty() or not members.has(lead) or wind not in range(8):
		return {}
	var perk := flagship(record,lead,fleet)
	var terms := {}
	var speeds := []
	for uid in members:
		var entry: Dictionary = record.get("orders",{}).get(uid,{})
		if entry.get("status","") != "active" or entry.fleet != fleet:
			return {}
		var row: Dictionary = members[uid]
		terms[uid] = fleet_terms(perk,int(row.reserve),int(row.mileage),int(row.fee),int(row.storm))
		speeds.append(float(row.knots))
	return {"knots":convoy(perk,speeds,wind,returning),"perk":perk,"ships":terms}
