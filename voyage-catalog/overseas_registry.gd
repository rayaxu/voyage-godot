extends RefCounted
# Append-only campaign overlays. Keep ROM-indexed tables untouched for the
# original world simulation, especially the village records starting at 130.
const EXTRA = preload("res://data/overseas.json")
const NATIVE = preload("res://data/md_market_rules.json")
const LABELS = preload("res://data/md_markets.json")
const BASE_PORTS = preload("res://data/adventure_ports.json")
const BASE_HARBORS = preload("res://data/md_harbors.json")
static var ports := {"data":BASE_PORTS.data+EXTRA.data.ports}
static var harbors := _harbors()
static var rules := _rules()
static var markets := _markets()

static func model(id:int) -> int:
	return int(EXTRA.data.ports[id-130].model) if id>=130 and id<ports.data.size() else id

static func _harbors() -> Dictionary:
	var result:Array=BASE_HARBORS.data.duplicate()
	for p in EXTRA.data.ports:
		var sample:Dictionary=result[int(p.model)]
		result.append({"id":int(p.id),"berth":p.berth,"food":sample.food,"hire":sample.hire,"town":p.town,
			"exterior_doors":[],"mansion_open":false,"berth_source":"expansion"})
	return {"data":result}

static func _rules() -> Dictionary:
	var result:Dictionary=NATIVE.data.duplicate(true)
	# 100..129 are provisioning piers, never trading ports.
	for id in range(100,130):result.ports.append({"rates":[50,50,50,50,50,50,50,50,50,50]})
	for p in EXTRA.data.ports:
		var row:Dictionary=result.ports[int(p.model)].duplicate(true)
		row.offers.erase(str(int(row.special)))
		row.special=-1
		result.ports.append(row)
	for good in EXTRA.data.goods:
		result.groups.append(int(good.group))
		var origin:=int(good.origin)
		var source:Dictionary=result.ports[origin]
		source.offers[str(int(good.id))]=[0,roundi(good.base/1.2)]
		if origin>=130 and source.special==-1:
			source.special=int(good.id)
			source.special_base=roundi(good.base/1.2)
		for id in result.ports.size():
			if id>=100 and id<130:continue
			var a:Dictionary=ports.data[origin]
			var b:Dictionary=ports.data[id]
			var dx:=wrapf(float(a.x-b.x),-1080,1080)
			var distance:=Vector2(dx,a.y-b.y).length()
			var bid:=roundi(good.base*(1.12+minf(distance/1200.0,0.65)))
			if good.has("buyers"):
				# Ordinary local demand barely covers taxes. Preferred destinations pay a premium.
				var premium:=minf(0.42,distance/1750.0)
				var preferred:bool=good.buyers.has(float(id)) or good.buyers.has(id)
				bid=roundi(good.base*(1.05+premium)+(clampf(good.base*0.34,19,48) if preferred else 0.0))
			if id==99:bid=int({"hakata_brocade":116,"joseon_cotton":61,"tidore_cloves":147,"banda_nutmeg":134,"banda_mace":259}.get(good.key,bid))
			result.ports[id].sales.append(bid if id!=origin else roundi(good.base*0.5))
	return {"data":result}

static func _markets() -> Dictionary:
	var result:Dictionary=LABELS.data.duplicate(true)
	for id in range(100,130):result.ports.append({})
	for p in EXTRA.data.ports:
		var row:Dictionary=result.ports[int(p.model)].duplicate(true)
		var old:=int(NATIVE.data.ports[int(p.model)].special)
		if old<row.buy.size():row.buy[old]=0
		result.ports.append(row)
	for good in EXTRA.data.goods:
		result.names.append(str(good.name))
		for id in result.ports.size():
			if id>=100 and id<130:continue
			result.ports[id].buy.append(int(good.base) if good.origin==id else 0)
			result.ports[id].sell.append(int(rules.data.ports[id].sales[int(good.id)]))
	return {"data":result}
