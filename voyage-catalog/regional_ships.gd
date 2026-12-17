extends RefCounted
## Expansion catalogue. Never extend the arrays indexed by MD ship numbers.
const DATA = preload("res://data/regional_hulls.json")
const NATIVE = preload("res://data/native_shipyard.json")
const MODES := ["原版船型", "地区船型", "图纸试航"]
# Temporary ordering offices for towns with no campaign interior yet. Trial or earned commission.
const OFFICES := {130:94,131:99,132:98,133:86,134:87,135:94,136:94,137:94,139:98,140:95,141:30,143:86,144:69}
static var entries := _index()

static func _index() -> Dictionary:
	var result := {}
	for h in DATA.data.hulls:
		var spec: Dictionary = h.duplicate(true)
		spec.art_id=h.id
		spec.production="特订" if h.unique else "地区"
		result[h.id]=spec
	for h in DATA.data.variants:
		var spec: Dictionary = h.duplicate(true)
		var base: Dictionary = result[h.base_id] if h.base_index<0 else NATIVE.data.models[int(h.base_index)]
		spec.duration=base.duration
		spec.minimum_crew=h.min_crew
		spec.price=h.teak_price
		spec.art_id=h.base_id
		spec.yards=[{"id":h.yard_id,"name":h.yard}]
		result[h.id]=spec
	return result

static func art_id(id: String) -> String:
	return str(entries[id].art_id) if entries.has(id) else id

static func eligible(id: String, port: int, level: int, mode: int, held: Dictionary, jobs := {}) -> bool:
	if mode==0 or not entries.has(id):return false
	var h: Dictionary=entries[id]
	if h.industry>level or (h.unique and held.has(id)):return false
	if h.has("job") and not jobs.get(h.job,false):return false
	if mode==1 and h.has("company") and not jobs.get("licenses",{}).has(id):return false
	if mode==1:
		for key in h.get("sales",{}):
			if int(jobs.get("exports",{}).get(key,0))<int(h.sales[key]):return false
	for y in h.yards:
		if int(y.id)==port or (mode==2 and OFFICES.get(int(y.id),-1)==port):return true
	return false

static func build(id: String, material: String, grade: int) -> Dictionary:
	if not entries.has(id) or grade<0 or grade>5:return {}
	var h: Dictionary=entries[id]
	var spec:=h.duplicate()
	spec.regional=true
	spec.native_index=-1
	spec.material=material
	spec.price=ceili(float(h.price)*(8+grade)/8.0)
	spec.hull=mini(100,floori(float(h.duration)*(8+grade)/10.0))
	spec.base_price_unit=roundi(float(h.price)/8.0)
	spec.movement=3 if h.crew<=60 else 2
	spec.sails=h.rudder
	spec.oars=h.propulsion
	return spec

static func fittings(id: String) -> Dictionary:
	var h: Dictionary=entries[id]
	return {"regional":true,"stock_hull":int(h.duration),"rudder":int(h.rudder),"propulsion":int(h.propulsion),
		"crew":int(h.minimum_crew),"berth_capacity":int(h.base_volume),"wind_class":int(h.rig),
		"oared":bool(h.rowing),"seaworthy":int(h.duration)>=40}

static func hold(id: String, capacity: int, berths: int, ports: int) -> int:
	if not entries.has(id):return capacity-berths-ports
	var h: Dictionary=entries[id]
	return int(h.hold)+mini(int(h.get("convertible_berths",1000)),maxi(0,int(h.base_crew)-berths))+maxi(0,int(h.base_guns)-ports)

# Only the lead ship sets a sailing bonus. A homeward leg may tack by
# one octant on either side of the direct bearing. Handle the chart seam.
static func returning(port:int, at:Vector2, course:int)->bool:
	var ports:Array=preload("res://overseas_registry.gd").ports.data
	if not at.is_finite() or port<0 or port>=ports.size() or course not in range(8):return false
	var offset:=Vector2(ports[port].x,ports[port].y)-at
	offset.x=wrapf(offset.x,-1080.0,1080.0)
	if offset.is_zero_approx():return false
	var bearing:=roundi(Vector2.UP.angle_to(offset)/(PI/4.0))
	return posmod(course-bearing,8) in [0,1,7]

static func speed_multiplier(lead:String,angle:int,homeward_empty:=false)->float:
	if lead=="variant_pt_1" and angle in [3,4,5]:return 1.12
	if lead=="variant_ming_1" and angle in [1,2,6,7]:return 1.10
	if lead=="variant_jp_3" and homeward_empty:return 1.15
	return 1.0

static func label(id: String, port: int) -> String:
	if not entries.has(id):return ""
	var h: Dictionary=entries[id]
	var title:=str(h.production)
	if not h.yards.any(func(y):return int(y.id)==port):
		title+=" · 代造"
	if h.has("company"):
		title+=" · "+str(h.base)
		if not h.perk.is_empty() or h.id=="variant_pt_2":
			title+="\n旗舰 · "+str(h.ability)
		elif h.ability!="":
			title+="\n本船 · "+str(h.ability)
	else:
		title+=" · "+str(h.role)
		if h.has("job"):title+="\n旗舰 · "+str(h.ability)
	return title
