extends RefCounted
# Only observations made by this captain, never a live remote market query.
const Registry=preload("res://overseas_registry.gd")
const MAX_TRACE=768
var retained:=false
var target:=-1
var destination_site:=-1
var trail:Array[int]=[]
var prices:={}
var ships:={}
var visits:={}
var high_sale:=0
var sunk:=0
var encounters:={}
var findings:={}
var yards:={}
var battle_count:=0
var last_port:=-1
var circuits:=0
var longitude:=0

static func known(g,site:Dictionary)->bool:
	var id:=int(site.id)
	var found=g.discoveries
	return not found.site_locked(site) and (site.known or id in found.STARTS.data[g.captain_id].ports or found.port_seen(id) or (not g.is_at_sea() and id==g.current_port_id()))

func plot(point:Vector2)->void:
	if not point.is_finite() or point.y<0 or point.y>=1080:return
	var x:=posmod(floori(point.x/6),360)
	var cell:=floori(point.y/6)*360+x
	if not trail.is_empty():
		var prev:=trail.back() as int
		if prev==cell:return
		var dx:=posmod(x-prev%360+180,360)-180
		if absi(dx)<=3 and absi(cell/360-prev/360)<=3:
			longitude+=dx
			if absi(longitude)>=360:
				circuits+=1
				longitude=0
	trail.append(cell)
	if trail.size()>MAX_TRACE:trail.pop_front()

static func position(site:Dictionary)->Vector2:
	if site.get("expansion",false) and site.has("berth"):
		return Vector2(site.berth[0],site.berth[1])
	return Vector2(site.x,site.y)

func destination(g)->Dictionary:
	if target>=0:return g.discoveries.PORTS.data[target]
	if destination_site>=0:return g.discoveries.village_data(destination_site)
	return {}

func visit(g,arrival:=false)->void:
	if g.is_at_sea():return
	var p:int=g.current_port_id()
	if p<0 or p>=Registry.ports.data.size():return
	if target==p:target=-1
	if arrival or last_port!=p:
		visits[str(p)]=int(g._bank_elapsed_days)
		last_port=p

func quote(g)->void:
	if g.trading_port().is_empty():return
	var p:int=g.current_port_id()
	var rules:Dictionary=g.market_rates.RULES.data.ports[p]
	var special:=int(rules.special)
	if special<0 or special>=g.MARKET_DATA.data.names.size():return
	var price:int=g.market_price(special,true)
	if price<=0:return
	prices[str(p)]=[special,price,g._bank_elapsed_days]

func active()->bool:
	return retained or destination_site>=0 or target>=0 or not trail.is_empty() or not prices.is_empty() or not ships.is_empty() or not visits.is_empty() or not findings.is_empty() or not encounters.is_empty() or not yards.is_empty() or high_sale>0 or battle_count>0

func save()->Dictionary:
	var result:={"mark":target,"trace":trail.duplicate(),"prices":prices.duplicate(true),"ships":ships.duplicate(),
		"visits":visits.duplicate(),"profit":high_sale,"sunk":sunk,"battles":battle_count,"findings":findings.duplicate(),"encounters":encounters.duplicate(true),"yards":yards.duplicate(true),"last":last_port,"loops":circuits,"delta":longitude}
	if destination_site>=0:result.site=destination_site
	return result

static func number(v:Variant,lo:int,hi:int)->bool:
	return (v is int or v is float) and is_finite(v) and v==floor(v) and v>=lo and v<=hi

func read(data:Variant)->bool:
	if not data is Dictionary:return false
	retained=not data.is_empty()
	var last:int=Registry.ports.data.size()-1
	for k in ["last","mark"]:
		if not number(data.get(k,-1),-1,last):return false
	for k in ["loops","profit","sunk","battles"]:
		if not number(data.get(k,0),0,2147483647):return false
	if not number(data.get("delta",0),-359,359):return false
	var path:Variant=data.get("trace",[])
	if not path is Array or path.size()>MAX_TRACE:return false
	for cell in path:
		if not number(cell,0,64799):return false
		trail.append(int(cell))
	for k in ["visits","prices","ships"]:
		var entries:Variant=data.get(k,{})
		if not entries is Dictionary or entries.size()>256:return false
		for key in entries:
			if not key is String or key.length()>60:return false
			if k!="ships" and (not key.is_valid_int() or int(key)<0 or int(key)>last):return false
			var val:Variant=entries[key]
			if k=="prices":
				if not val is Array or val.size()!=3 or not number(val[0],0,Registry.markets.data.names.size()-1) or not number(val[1],1,2147483647) or not number(val[2],0,2147483647):return false
			elif not number(val,0,2147483647):return false
		set(k,entries.duplicate(true))
	for k in ["findings","encounters","yards"]:
		var rows:Variant=data.get(k,{})
		if not rows is Dictionary or rows.size()>512:return false
		for id in rows:
			if not id is String or id.length()>64:return false
			var row:Variant=rows[id]
			if k=="findings":
				if not id.is_valid_int() or not number(row,0,2147483647):return false
			elif k=="encounters":
				if not row is Array or row.size()!=3 or not row[0] is String or row[0].length()>64 or not number(row[1],-1,last) or not number(row[2],0,2147483647):return false
			else:
				if not id.is_valid_int() or not number(int(id),0,last) or not row is Array or row.size()>128:return false
				for model in row:
					if not model is String or model.length()>60:return false
		set(k,rows.duplicate(true))
	if not number(data.get("site",-1),-1,65535):return false
	destination_site=int(data.get("site",-1))
	target=int(data.get("mark",-1))
	if destination_site>=0 and target>=0:return false
	last_port=int(data.get("last",-1))
	circuits=int(data.get("loops",0))
	high_sale=int(data.get("profit",0))
	battle_count=int(data.get("battles",0))
	sunk=int(data.get("sunk",0))
	longitude=int(data.get("delta",0))
	return true

func remember_crew(g,officers:Array)->void:
	for officer in officers:
		if not officer.has("id") or str(officer.id).is_empty():continue
		if not encounters.has(officer.id) and encounters.size()>=512:continue
		encounters[str(officer.id)]=[str(officer.name),g.current_port_id(),g._bank_elapsed_days]

# Map legacy flagship labels to catalog rows for display only. The shipyard
# still uses the original IDs for prerequisites and unique hull ownership.
static func hull_id(g,model:String)->String:
	return str(g.FleetYard.Shipyard.native_shipyard_model(model).get("id",model))

static func held_catalog(g)->Dictionary:
	var raw:Dictionary=g._held_hulls()
	if raw.has(""):
		raw.erase("")
		if g._ship and g._fleet_class.is_empty():
			raw["md_ship_10" if g.captain_id=="catalina" else "caravela_latina"]=true
	var result:={}
	for key in raw:result[hull_id(g,key)]=true
	return result

func log_hulls(g)->void:
	for model in held_catalog(g):
		if model!="" and not ships.has(model):ships[model]=g._bank_elapsed_days

func record_yard(g,p:int,plans:Array)->void:
	yards[str(p)]=plans.duplicate()
	visits[str(p)]=g._bank_elapsed_days

func battle(result:Dictionary)->void:
	battle_count+=1
	for hp in result.get("enemy_hulls",[]):
		if hp==0:sunk+=1

func day_text(g,day:int)->String:
	var d:Vector3i=g.calendar_date(day)
	return "%d年%d月%d日"%[d.x,d.y,d.z]
