extends RefCounted
const Court = preload("res://court.gd")
## Merchant competition is local to the expanded campaign. Never draw from story RNG.
const NEIGHBORS = [
	[1,2,4,6,7,8], [0,2,3], [0,1,3,8], [1,2,10], [0,5,6], [4],
	[0,4,7], [0,6,8], [0,2,7,9], [8,10,11], [3,9,11], [9,10,12], [11,13], [12]
]
const Voyage=preload("res://merchant_voyage_events.gd")
const Wars=preload("res://merchant_wars.gd")
const Living=preload("res://merchant_living_sea.gd")
const Growth=preload("res://merchant_fleet_growth.gd")
const ENTRY_COST := 150
const KEEP := 12

static func initial() -> Dictionary:
	return {"offices":{},"coalition":{},"wars":{},"rivalry":{},"issues":[],"unread":false,"voyage":Voyage.initial(),"living":Living.initial(),"growth":Growth.initial()}

static func region(b,z:int) -> String:
	return b.Data.data.regions[z].name

static func firm(b,id:String) -> String:
	return b.label(id) if id in ["self",""] else b.label(id)+"商会"

static func linked(b,id:String,z:int) -> bool:
	if not b.firms.has(id) or z not in range(NEIGHBORS.size()): return false
	for base in b.firms[id].regions:
		if z in NEIGHBORS[int(base)]: return true
	return false

static func enters(b,id:String,z:int,world:Dictionary) -> bool:
	return b.firms.has(id) and (z in b.firms[id].regions or float(z) in b.firms[id].regions or world.offices.get(id,{}).get("zone",-1)==z)

static func bonus(b,id:String,z:int) -> float:
	var w:Dictionary=b.state.world
	var bid:=0.0
	var office:Dictionary=w.offices.get(id,{})
	if office.get("zone",-1)==z and int(office.calls)<2: bid+=18.0
	if w.rivalry.get("zone",-1)==z and id in w.rivalry.members: bid+=8.0
	if not w.coalition.is_empty() and z in w.coalition.zones and id in w.coalition.members: bid+=16.0
	return bid

static func guards(b,id:String,z:int) -> int:
	var w:Dictionary=b.state.world
	for war in w.wars.values():
		if war.zone==z and b.Raids.FLAGS.find(b.firms[id].flag) in [war.a,war.c]:return 1
	if w.rivalry.get("zone",-1)==z and id in w.rivalry.members: return 1
	if not w.coalition.is_empty() and z in w.coalition.zones and id in w.coalition.members:return 1
	return 0

static func _rank(scores:Dictionary) -> Array:
	var ids:=scores.keys().filter(func(id):return int(scores[id])>0)
	ids.sort_custom(func(a,c):return scores[a]>scores[c] if scores[a]!=scores[c] else a<c)
	return ids

static func _total(scores:Dictionary) -> int:
	var n:=0
	for value in scores.values():n+=int(value)
	return n

static func _score(b,z:int) -> Dictionary:
	var key:=str(z)
	var scores:Dictionary=b.state.scores.get(key,{})
	if _total(scores)==0:return b.state.last.get(key,{})
	return scores

static func contests(b) -> Array:
	var rows:=[]
	for z in NEIGHBORS.size():
		var scores:=_score(b,z)
		var ids:=_rank(scores)
		if ids.size()<2:continue
		var total:=_total(scores)
		var left:=int(scores[ids[0]])
		var right:=int(scores[ids[1]])
		var scope: String="本季" if _total(b.state.scores.get(str(z),{}))>0 else "上季"
		var report:="%s　%s%s以 %.0f%% 领先，%s占 %.0f%%。"%[region(b,z),scope,firm(b,ids[0]),100.0*left/total,firm(b,ids[1]),100.0*right/total]
		if left==right:report="%s　%s%s与%s并列第一，各占 %.0f%%。"%[region(b,z),scope,firm(b,ids[0]),firm(b,ids[1]),100.0*left/total]
		rows.append({"zone":z,"a":ids[0],"b":ids[1],"gap":left-right,"total":total,
			"text":report})
	rows.sort_custom(func(a,c):return a.gap<c.gap if a.gap!=c.gap else a.total>c.total if a.total!=c.total else a.zone<c.zone)
	return rows

static func open_issue(b,game,day:int) -> void:
	var w:Dictionary=b.state.world
	var month:int=game._bank_month_index(day)
	if not w.issues.is_empty() and int(w.issues[0].month)>=month:return
	var lines:=[]
	for row in contests(b).slice(0,3):lines.append(row.text)
	if lines.is_empty():
		var fleets:Array=b.state.fleets.keys()
		fleets.sort()
		for id in fleets:
			var f:Dictionary=b.state.fleets[id]
			if f.has("zone") and not f.paid:
				lines.append("%s从%s驶往%s，正经营%s航线。"%[firm(b,f.id),b.Map.data[f.source].name,b.Map.data[f.to].name,region(b,f.zone)])
			if lines.size()>=2:break
	var carry:=[]
	if w.unread and not w.issues.is_empty():
		var prior:Dictionary=w.issues[0]
		for story in prior.news:
			if story.contains("拓展") or story.contains("撤出") or story.contains("结束") or story.contains("停火") or story.contains("解散") or story.contains("运河通航"):
				carry.append(story)
		carry.append_array(prior.digest)
	w.issues.push_front({"month":month,"news":[],"markets":lines,"fronts":{},"digest":carry.slice(0,3)})
	if w.issues.size()>KEEP:w.issues.pop_back()
	w.unread=true

static func flash(b,game,day:int,message:String) -> void:
	if not b.active():return
	open_issue(b,game,day)
	var w:Dictionary=b.state.world
	var month:int=game._bank_month_index(day)
	var idx:int=w.issues.find_custom(func(issue):return int(issue.month)==month)
	if idx<0:return
	var news:Array=w.issues[idx].news
	if message not in news:news.push_front(message)
	if news.size()>18:news.pop_back()
	w.unread=true

static func _offices(b,notes:Array) -> void:
	var w:Dictionary=b.state.world
	var offices:Dictionary=w.offices
	var closed:=[]
	var ids:=offices.keys()
	ids.sort()
	for id in ids:
		var office:Dictionary=offices[id]
		var z:=int(office.zone)
		var s:Dictionary=b.state.last[str(z)]
		var held:bool=b.state.chairs[str(z)]==id
		var successful:bool=office.calls>=1 and int(s.get(id,0))*100>=15*maxi(1,_total(s))
		office.quiet=0 if successful or held else mini(2,int(office.quiet)+1)
		if successful and not office.established:
			office.established=true
			notes.append("%s在%s站稳了脚跟。"%[firm(b,id),region(b,z)])
		office.calls=0
		if office.quiet<2: continue
		var f:Dictionary=b.state.fleets[id]
		# No withdrawal can invalidate a voyage, a current bill or recent route evidence.
		if f.get("zone",-1)==z and f.ready>b.state.day:continue
		if b.state.jobs.any(func(j):return j.zone==z and j.firm==id) or b._route_count(z,id)>0:continue
		if f.get("zone",-1)==z:b.state.fleets[id]={"ready":f.ready,"profit":f.profit,"trips":f.trips}
		offices.erase(id)
		closed.append(id)
		notes.append("%s连续两季经营不利，撤出%s。"%[firm(b,id),region(b,z)])
	var proposals:=[]
	for id in b.firms:
		var f:Dictionary=b.state.fleets.get(id,{})
		if offices.has(id) or id in closed or f.get("profit",0)<ENTRY_COST or f.get("trips",0)<3:continue
		if Growth.rebuilding(b,id)>=Growth.EXPANSION_LIMIT:continue
		for base in b.firms[id].regions:
			var source:=int(base)
			var weight:=int(b.state.last[str(source)].get(id,0))
			if weight<2:continue
			for z in NEIGHBORS[source]:
				if enters(b,id,z,w):continue
				var scores:Dictionary=b.state.last[str(z)]
				var top:=0
				for n in scores.values():top=maxi(top,int(n))
				# Prefer busy markets whose incumbent does not dominate the region.
				var demand:=_total(scores)-top
				var value:=weight*3+mini(6,demand)*2-top+int(b.state.chairs[str(source)]==id)*3
				proposals.append({"id":id,"from":source,"zone":z,"value":value})
	proposals.sort_custom(func(a,c):return a.value>c.value if a.value!=c.value else a.id<c.id if a.id!=c.id else a.zone<c.zone)
	var visited:=[]
	for p in proposals:
		if visited.size()>=2:break
		if offices.has(p.id) or p.zone in visited or offices.values().filter(func(x):return x.zone==p.zone).size()>=2:continue
		visited.append(p.zone)
		b.state.fleets[p.id].profit-=ENTRY_COST
		offices[p.id]={"zone":p.zone,"origin":p.from,"quiet":0,"calls":0,"established":false}
		notes.append("%s从%s拓展至%s。"%[firm(b,p.id),region(b,p.from),region(b,p.zone)])

static func _coalition(b,previous:Dictionary,notes:Array) -> void:
	var w:Dictionary=b.state.world
	var old:Dictionary=w.coalition
	w.coalition={}
	var strong:={}
	for district in NEIGHBORS.size():
		var key:=str(district)
		if not b.state.chairs.has(key):continue
		var id:String=b.state.chairs[key]
		if id=="" or previous.get(key,"")!=id or b.state.grace.get(key,false):continue
		strong.get_or_add(id,[]).append(int(key))
	var ids:=strong.keys()
	ids.sort_custom(func(a,c):return strong[a].size()>strong[c].size() if strong[a].size()!=strong[c].size() else a<c)
	for id in ids:
		if strong[id].size()<2:
			# One well-established regional monopoly can also provoke a local response.
			var origin:=str(strong[id][0])
			var ledger:Dictionary=b.state.last[origin]
			var total:=_total(ledger)
			if total<5 or int(ledger[id])*100<60*total:continue
		var rivals:={}
		for z in strong[id]:
			var scores:Dictionary=b.state.last[str(z)]
			for other in _rank(scores):
				if other in [id,"self"] or not enters(b,other,z,w):continue
				rivals[other]=int(rivals.get(other,0))+int(scores[other])
		var members:=_rank(rivals).slice(0,3)
		if members.size()<2:continue
		w.coalition={"target":id,"members":members,"zones":strong[id]}
		break
	var target:String=w.coalition.get("target","")
	if not old.is_empty() and old.target!=target:notes.append("针对%s的包围网已经解散。"%firm(b,old.target))
	if target!="" and (old.get("target","")!=target or old.members!=w.coalition.members):
		notes.append(coalition_line(b))

static func coalition_line(b) -> String:
	var c:Dictionary=b.state.world.coalition
	if c.is_empty():return ""
	var names:=PackedStringArray()
	for id in c.members:names.append(b.label(id))
	var zones:=PackedStringArray()
	for z in c.zones:zones.append(region(b,z))
	return "%s等结成包围网，在%s联合竞标，牵制%s。"%["、".join(names),"、".join(zones),firm(b,c.target)]

static func front(b,kind:String) -> String:
	var item:Dictionary=b.state.world[kind]
	if item.is_empty():return ""
	var a:Dictionary=b.firms[item.members[0]]
	var c:Dictionary=b.firms[item.members[1]]
	return "%s和%s在%s打响商战，争抢货单并增加护航。"%[firm(b,a.id),firm(b,c.id),region(b,item.zone)]

static func _conflicts(b,game,notes:Array) -> void:
	var w:Dictionary=b.state.world
	var old:Dictionary=w.rivalry
	if not old.is_empty():
		var a:Dictionary=b.firms[old.members[0]]
		var c:Dictionary=b.firms[old.members[1]]
		var scores:Dictionary=b.state.last[str(int(old.zone))]
		var diff:=int(scores.get(a.id,0))-int(scores.get(c.id,0))
		var result:="双方势均力敌" if diff==0 else "%s商会占了上风"%(a.name if diff>0 else c.name)
		notes.append("%s的商战告一段落，%s。"%[region(b,old.zone),result])
	w.rivalry={}
	var candidates:=contests(b)
	for pair in candidates:
		var z:=int(pair.zone)
		if pair.gap>1 or pair.total<3 or "self" in [pair.a,pair.b]:continue
		if not enters(b,pair.a,z,w) or not enters(b,pair.b,z,w):continue
		if old.get("zone",-1)==z or (pair.a in old.get("members",[]) and pair.b in old.members):continue
		var flags:=[b.firms[pair.a].flag,b.firms[pair.b].flag]
		w.rivalry={"zone":z,"members":[pair.a,pair.b],"flags":flags}
		notes.append(front(b,"rivalry"))
		break
	Wars.friction(b,game,candidates,notes)

static func review(b,game,previous:Dictionary) -> void:
	var notes:=[]
	var changes:=[]
	for district in NEIGHBORS.size():
		var key:=str(district)
		if not b.state.chairs.has(key):continue
		var old:String=previous.get(key,"")
		var seat:String=b.state.chairs[key]
		if old==seat:continue
		var text:="%s取代%s，出任%s首席。"%[firm(b,seat),firm(b,old),region(b,district)]
		if old=="":text="%s取得%s首席席位。"%[firm(b,seat),region(b,district)]
		elif seat=="":text="%s失去首席席位，%s恢复共同经营。"%[firm(b,old),region(b,district)]
		if "self" in [old,seat]:changes.push_front(text)
		else:changes.append(text)
	notes.append_array(changes.slice(0,2))
	_offices(b,notes)
	_conflicts(b,game,notes)
	_coalition(b,previous,notes)
	for text in notes:flash(b,game,int(b.state.start+b.state.day),text)

static func valid(b,d:Dictionary,month:int) -> bool:
	var w:Dictionary=d.world
	w.get_or_add("voyage",Voyage.initial())
	if not Voyage.valid(w.voyage,int(d.start+d.day)):return false
	if not Wars.valid(b,d):return false
	if not Living.valid(b,w,int(d.day)) or not Growth.valid(b,w):return false
	for key in ["offices","coalition","rivalry"]:
		if not w.get(key) is Dictionary:return false
	if not w.get("unread") is bool or not w.get("issues") is Array or w.issues.size()>KEEP:return false
	if w.unread and w.issues.is_empty():return false
	var limit:=month+1
	for issue in w.issues:
		if not issue is Dictionary or not b._num(issue.get("month"),limit-1):return false
		limit=int(issue.month)
		issue.get_or_add("fronts",{})
		if not issue.fronts is Dictionary or issue.fronts.size()>Court.COUNTRY_IDS.size() * (Court.COUNTRY_IDS.size()-1) / 2:return false
		for article in issue.fronts.values():
			if not article is Dictionary or not article.get("title") is String or not article.get("text") is String:return false
			if article.title.length()>120 or article.text.length()>270:return false
		for key in ["news","markets","digest"]:
			if not issue.get(key) is Array or issue[key].size()>(18 if key=="news" else 3):return false
			for text in issue[key]:
				if not text is String or text.length()>220:return false
	var counts:={}
	for id in w.offices:
		var row=w.offices[id]
		if not b.firms.has(id) or not row is Dictionary or not d.fleets.has(id):return false
		if not b._num(row.get("origin"),13) or not b._num(row.get("zone"),13):return false
		row.zone=int(row.zone)
		row.origin=int(row.origin)
		var bases:Array=b.firms[id].regions
		if row.origin not in bases and float(row.origin) not in bases:return false
		if row.zone in bases or float(row.zone) in bases or row.zone not in NEIGHBORS[row.origin]:return false
		if not b._num(row.get("calls"),90) or not b._num(row.get("quiet"),2) or not row.get("established") is bool:return false
		counts[row.zone]=int(counts.get(row.zone,0))+1
		if counts[row.zone]>2:return false
	for key in ["rivalry","coalition"]:
		var item:Dictionary=w[key]
		if item.is_empty():continue
		if not item.get("members") is Array or item.members.size()<2 or item.members.size()>3:return false
		for id in item.members:
			if not b.firms.has(id) or item.members.count(id)!=1:return false
		if key=="coalition":
			if not item.get("zones") is Array or item.zones.size()<1 or item.zones.size()>14:return false
			if item.get("target") in item.members or (item.get("target")!="self" and not b.firms.has(item.get("target"))):return false
			for i in item.zones.size():
				var z=item.zones[i]
				if not b._num(z,13) or d.chairs.get(str(int(z)))!=item.target:return false
				item.zones[i]=int(z)
				if item.zones.count(int(z))!=1:return false
			for id in item.members:
				if not item.zones.any(func(z):return enters(b,id,z,w)):return false
		else:
			if not b._num(item.get("zone"),13) or item.members.size()!=2 or not item.get("flags") is Array or item.flags.size()!=2:return false
			item.zone=int(item.zone)
			for i in 2:
				var id:String=item.members[i]
				if not enters(b,id,item.zone,w) or item.flags[i]!=b.firms[id].flag:return false
	return true
