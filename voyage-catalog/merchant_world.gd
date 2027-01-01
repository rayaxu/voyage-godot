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
static func home_crisis()->int:
	return preload("res://voyage_rules.gd").integer("商会/overseas/crisis",70)

const SAFE_ORIGIN := 50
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

# Keep the first office in its original save slot. Extra stations are indexed
# by region. The returned rows are live, including after an older save is loaded.
static func office_at(w:Dictionary,id:String,z:int)->Dictionary:
	var first:Dictionary=w.offices.get(id,{})
	if first.is_empty() or first.zone==z:return first
	return w.get("branches",{}).get(id,{}).get(str(z),{})

static func sites(w:Dictionary,id:String)->Array:
	if not w.offices.has(id):return []
	var rows:=[w.offices[id]]
	var extra:Dictionary=w.get("branches",{}).get(id,{})
	var keys:=extra.keys()
	keys.sort()
	for key in keys:rows.append(extra[key])
	return rows

static func _retire(w:Dictionary,id:String,z:int)->void:
	var extra:Dictionary=w.get("branches",{}).get(id,{})
	if w.offices[id].zone==z:
		if extra.is_empty():
			w.offices.erase(id)
			return
		# Keep existing dispatches and sales intact when the first office closes.
		var next_key:String=extra.keys().min()
		w.offices[id]=extra[next_key]
		extra.erase(next_key)
	else:extra.erase(str(z))
	if extra.is_empty():
		w.branches.erase(id)
		if w.branches.is_empty():w.erase("branches")

static func enters(b,id:String,z:int,world:Dictionary) -> bool:
	return b.firms.has(id) and not world.get("absorbed",{}).has(id) and (z in b.firms[id].regions or float(z) in b.firms[id].regions or not office_at(world,id,z).is_empty())

static func bonus(b,id:String,z:int) -> float:
	var w:Dictionary=b.state.world
	var bid:=0.0
	var office:=office_at(w,id,z)
	if not office.is_empty() and int(office.calls)<2:bid+=18.0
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
	var ids:=scores.keys().filter(func(id):return float(scores[id])>0.0)
	ids.sort_custom(func(a,c):return scores[a]>scores[c] if scores[a]!=scores[c] else a<c)
	return ids

static func contests(b) -> Array:
	var rows:=[]
	for z in NEIGHBORS.size():
		var ranking:Dictionary=b.ranking(z)
		var scores:Dictionary=ranking.scores
		var ids:=_rank(scores)
		if ids.size()<2:continue
		var total:int=ranking.total
		var occupied:=0
		for score in scores.values():occupied+=int(score)
		var left:=int(scores[ids[0]])
		var right:=int(scores[ids[1]])
		var report:="%s　本月%s以 %.0f%% 领先，%s占 %.0f%%。"%[region(b,z),firm(b,ids[0]),100.0*left/total,firm(b,ids[1]),100.0*right/total]
		if left==right:report="%s　本月%s与%s并列第一，各占 %.0f%%。"%[region(b,z),firm(b,ids[0]),firm(b,ids[1]),100.0*left/total]
		rows.append({"zone":z,"a":ids[0],"b":ids[1],"gap":100.0*(left-right)/total,"occupied":100.0*occupied/total,"top_two":100.0*(left+right)/total,
			"text":report})
	rows.sort_custom(func(a,c):return a.gap<c.gap if a.gap!=c.gap else a.occupied>c.occupied if a.occupied!=c.occupied else a.zone<c.zone)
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
	w.issues.push_front({"month":month,"news":[],"markets":lines,"league":b.publish_scores(game),"fronts":{},"digest":carry.slice(0,3)})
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

static func _review_site(b,id:String,office:Dictionary,notes:Array)->void:
	var z:=int(office.zone)
	var ranking:Dictionary=b.ranking(z)
	var held:bool=b.state.chairs.get(str(z),"")==id
	var required:=15 if b.home_pressure(id)>=home_crisis() else int({"开拓":5,"逐利":10,"争雄":9,"守成":12,"称霸":8}[b.policy(id)])
	var successful:bool=office.calls>=1 and ranking.total>0 and int(ranking.scores.get(id,0))*100>=required*ranking.total
	office.quiet=0 if successful or held else mini(2,int(office.quiet)+1)
	if successful and not office.established:
		office.established=true
		notes.append("%s在%s站稳了脚跟。"%[firm(b,id),region(b,z)])
	office.calls=0
	if office.quiet<2:return
	# Settle every outstanding contract and let all fleets return before closing.
	if b.state.jobs.any(func(j):return j.zone==z and j.firm==id) or b._route_count(z,id)>0:return
	if int(b.state.sales.get(str(z),{}).get(id,0))>0 or not b.pull_out(id,z):return
	_retire(b.state.world,id,z)
	b.state.world.get_or_add("rebuild_after",{})[id]=int(b.state.day)+270
	notes.append("%s连续两季经营不利，撤出%s。"%[firm(b,id),region(b,z)])

static func _offices(b,notes:Array)->void:
	var w:Dictionary=b.state.world
	var ids:Array=w.offices.keys()
	ids.sort()
	for id in ids:
		for office in sites(w,id):_review_site(b,id,office,notes)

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
			var market:Dictionary=b.ranking(int(strong[id][0]))
			if int(market.scores.get(id,0))*100<60*market.total:continue
		var rivals:={}
		for z in strong[id]:
			var market:Dictionary=b.ranking(z)
			var scores:Dictionary=market.scores
			for other in _rank(scores):
				if other in [id,"self"] or not enters(b,other,z,w):continue
				rivals[other]=float(rivals.get(other,0.0))+100.0*int(scores[other])/int(market.total)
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

# Rivalries share the same contest slot. A bid for dominance is announced
# twelve days before the vote. Both fleets remain subject to ordinary travel.
static func war_candidate(b)->Dictionary:
	var w:Dictionary=b.state.world
	if w.rivalry.get("initiated",false):return {}
	var best:={}
	var score:=-INF
	for id in b.firms:
		if b.absorbed(id):continue
		if b.policy(id)!="称霸" or int(w.get("truce",{}).get(id,0))>int(b.state.day):continue
		if Growth.rebuilding(b,id)>=Growth.EXPANSION_LIMIT:continue
		if id in w.rivalry.get("members",[]):continue
		var home_danger:int=b.home_pressure(id)
		for z in NEIGHBORS.size():
			if not enters(b,id,z,w) or z==w.rivalry.get("zone",-1):continue
			var home:bool=z in b.firms[id].regions or float(z) in b.firms[id].regions
			if not home and home_danger>=home_crisis():continue
			var r:Dictionary=b.ranking(z)
			var strength:=100.0*int(r.scores.get(id,0))/int(r.total)
			if strength<12.0:continue
			for rival in r.ids:
				if rival==id or int(w.get("truce",{}).get(rival,0))>int(b.state.day):continue
				if rival in w.rivalry.get("members",[]):continue
				var share:=100.0*int(r.scores[rival])/int(r.total)
				if share<15.0:continue
				var weight:float=share+minf(strength,32.0)+(12.0 if home else 0.0)
				if r.first==rival:weight+=8.0
				if weight<=score:continue
				score=weight
				best={"zone":z,"members":[id,rival],"due":int(b.state.day)+12}
	return best

static func warning_line(b)->String:
	var plan:Dictionary=b.state.world.get("warning",{})
	if plan.is_empty():return ""
	return "%s正向%s增派商船，准备向%s发起商战。"%[firm(b,plan.members[0]),region(b,plan.zone),firm(b,plan.members[1])]

static func announce(b,g)->void:
	var plan:=war_candidate(b)
	if plan.is_empty():return
	b.state.world.warning=plan
	var line:=warning_line(b)
	b._note(line)
	flash(b,g,int(b.state.start+b.state.day),line)

static func declare(b,notes:Array)->void:
	var w:Dictionary=b.state.world
	var plan:Dictionary=w.get("warning",{})
	if plan.is_empty():return
	w.erase("warning")
	var z:=int(plan.zone)
	var a:String=plan.members[0]
	var target:String=plan.members[1]
	var market:Dictionary=b.ranking(z)
	if (not enters(b,a,z,w) or (target!="self" and not enters(b,target,z,w))
		or Growth.rebuilding(b,a)>=Growth.EXPANSION_LIMIT or int(market.scores.get(a,0))<=0
		or int(market.scores.get(target,0))<=0):
		notes.append("%s撤回了在%s发起商战的计划。"%[firm(b,a),region(b,z)])
		return
	w.rivalry={"zone":z,"members":[a,target],"flags":[b.firms[a].flag,"self" if target=="self" else b.firms[target].flag],"initiated":true}
	notes.append(front(b,"rivalry"))

static func valid_bid(b,d:Dictionary)->bool:
	var w:Dictionary=d.world
	var truce:Variant=w.get("truce",{})
	if not truce is Dictionary:return false
	for id in truce:
		if (id!="self" and not b.firms.has(id)) or not b._num(truce[id],int(d.day)+90):return false
	if not w.has("warning"):return true
	var plan:Variant=w.warning
	if not plan is Dictionary or not b._num(plan.get("zone"),13) or not plan.get("members") is Array or plan.members.size()!=2:return false
	if not b._num(plan.get("due"),int(d.day)+12) or int(plan.due)<=int(d.day) or int(plan.due)%90!=0:return false
	var a:Variant=plan.members[0]
	var c:Variant=plan.members[1]
	if not b.firms.has(a) or not c is String or c==a or b.policy(a)!="称霸":return false
	plan.zone=int(plan.zone)
	return enters(b,a,plan.zone,w) and (c=="self" or enters(b,c,plan.zone,w))

static func front(b,kind:String) -> String:
	var item:Dictionary=b.state.world[kind]
	if item.is_empty():return ""
	var a:=firm(b,item.members[0])
	var c:=firm(b,item.members[1])
	if item.get("initiated",false):return "%s在%s向%s发起商战，增派商船和护航。"%[a,region(b,item.zone),c]
	return "%s和%s在%s打响商战，争抢货单并增加护航。"%[a,c,region(b,item.zone)]

static func _conflicts(b,game,notes:Array) -> void:
	var w:Dictionary=b.state.world
	var old:Dictionary=w.rivalry
	if not old.is_empty():
		var a:String=old.members[0]
		var c:String=old.members[1]
		var scores:Dictionary=b.ranking(int(old.zone)).scores
		var diff:=int(scores.get(a,0))-int(scores.get(c,0))
		var result:="双方势均力敌" if diff==0 else "%s占了上风"%firm(b,a if diff>0 else c)
		notes.append("%s的商战告一段落，%s。"%[region(b,old.zone),result])
		if old.get("initiated",false):
			for id in old.members:w.get_or_add("truce",{})[id]=int(b.state.day)+90
	w.rivalry={}
	declare(b,notes)
	var candidates:=contests(b)
	for pair in candidates:
		if not w.rivalry.is_empty():break
		var z:=int(pair.zone)
		if int(w.get("truce",{}).get(pair.a,0))>b.state.day or int(w.get("truce",{}).get(pair.b,0))>b.state.day:continue
		if pair.gap>7.5 or pair.top_two<35.0 or "self" in [pair.a,pair.b]:continue
		if not b.state.months.is_empty():
			var latest:Dictionary=b.state.months[0].get(str(z),{})
			if not latest.has(pair.a) and not latest.has(pair.b):continue
		if not enters(b,pair.a,z,w) or not enters(b,pair.b,z,w):continue
		# Similar market shares alone are a peaceful equilibrium. Escalation
		# needs a change of leader or a challenger visibly closing the gap.
		var previous_gap:float=b.prior_share(z,pair.a)-b.prior_share(z,pair.b)
		var live:Dictionary=b.ranking(z)
		var challenger:float=100.0*int(live.scores.get(pair.b,0))/live.total
		var catching:bool=previous_gap-pair.gap>=2.0 and challenger-b.prior_share(z,pair.b)>=1.0
		var foothold:=office_at(w,pair.b,z)
		var entering:bool=foothold.get("zone",-1)==z and not foothold.established and challenger>=12.0
		if previous_gap>=0.0 and not catching and not entering:continue
		# Cautious presidents resist large risks. A regional challenger
		# will contest a wider margin than two incumbent keepers.
		var room:=6.0
		if b.policy(pair.b)=="争雄":room=7.5
		elif b.policy(pair.b)=="守成":room=3.0
		if pair.gap>room:continue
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
	b.Rival.review(b,notes)
	_offices(b,notes)
	b.invest_in_fleets(notes)
	_conflicts(b,game,notes)
	_coalition(b,previous,notes)
	for text in notes:flash(b,game,int(b.state.start+b.state.day),text)

# An origin is a historical route, not an ongoing dependency on earlier
# offices. A predecessor may already have withdrawn. Lowering live expansion
# limits must never destroy such a route or invalidate a saved voyage.
static func _valid_site(b,id:String,row:Variant)->bool:
	if not row is Dictionary:return false
	if not b._num(row.get("origin"),13) or not b._num(row.get("zone"),13):return false
	row.zone=int(row.zone)
	row.origin=int(row.origin)
	var bases:Array=b.firms[id].regions
	if row.has("link"):
		if not row.link is String or not b.Ocean.TRACKS.has(row.link) or row.has("path") or not row.has("port"):return false
		var pair:Array=b.Ocean.TRACKS[row.link]
		if b.region(int(pair[0]))!=row.origin or b.region(int(pair[1]))!=row.zone:return false
	elif row.zone in bases or float(row.zone) in bases:
		if not row.has("port") or row.zone==row.origin or row.has("path"):return false
	elif row.zone not in NEIGHBORS[row.origin]:return false
	var path:Variant=row.get("path",[row.origin])
	if not path is Array or path.is_empty() or path.size()>=NEIGHBORS.size():return false
	for i in path.size():
		if not b._num(path[i],13):return false
		path[i]=int(path[i])
		if path[i]==row.zone or path.count(path[i])!=1:return false
		if i>0 and path[i] not in NEIGHBORS[path[i-1]]:return false
	if path[0] not in bases and float(path[0]) not in bases:return false
	if path.back()!=row.origin:return false
	if not b._num(row.get("calls"),90) or not b._num(row.get("quiet"),2) or not row.get("established") is bool:return false
	row.calls=int(row.calls)
	row.quiet=int(row.quiet)
	return true

static func valid(b,d:Dictionary,month:int) -> bool:
	var w:Dictionary=d.world
	w.get_or_add("voyage",Voyage.initial())
	if not Voyage.valid(w.voyage,int(d.start+d.day)):return false
	if not Wars.valid(b,d):return false
	if not Living.Patrol.valid(b,d):return false
	if not Living.valid(b,w,int(d.day)) or not Growth.valid(b,w):return false
	for key in ["offices","coalition","rivalry"]:
		if not w.get(key) is Dictionary:return false
	if not w.get("unread") is bool or not w.get("issues") is Array or w.issues.size()>KEEP:return false
	if w.unread and w.issues.is_empty():return false
	var limit:=month+1
	for issue in w.issues:
		if not issue is Dictionary or not b._num(issue.get("month"),limit-1):return false
		limit=int(issue.month)
		if issue.has("league"):
			if not issue.league is Dictionary or issue.league.size()>b.firms.size()+1:return false
			for id in issue.league:
				if id!="self" and not b.firms.has(id):return false
				if not b._num(issue.league[id],7500) or int(issue.league[id])<=0:return false
		issue.get_or_add("fronts",{})
		if not issue.fronts is Dictionary or issue.fronts.size()>Court.COUNTRY_IDS.size() * (Court.COUNTRY_IDS.size()-1) / 2:return false
		for article in issue.fronts.values():
			if not article is Dictionary or not article.get("title") is String or not article.get("text") is String:return false
			if article.title.length()>120 or article.text.length()>270:return false
		for key in ["news","markets","digest"]:
			if not issue.get(key) is Array or issue[key].size()>(18 if key=="news" else 3):return false
			for text in issue[key]:
				if not text is String or text.length()>220:return false
	if w.has("rebuild_after"):
		if not w.rebuild_after is Dictionary:return false
		for id in w.rebuild_after:
			if not b.firms.has(id) or not b._num(w.rebuild_after[id],int(d.day)+270):return false
	for id in w.offices:
		if not b.firms.has(id) or not d.fleets.has(id) or not _valid_site(b,id,w.offices[id]):return false
	var branches:Variant=w.get("branches",{})
	if not branches is Dictionary:return false
	for id in branches:
		if not w.offices.has(id) or not branches[id] is Dictionary:return false
		for key in branches[id]:
			if not b._zone(key) or int(key)==w.offices[id].zone:return false
			var row:Variant=branches[id][key]
			if not _valid_site(b,id,row) or int(key)!=row.zone:return false
	for key in ["rivalry","coalition"]:
		var item:Dictionary=w[key]
		if item.is_empty():continue
		if not item.get("members") is Array or item.members.size()<2 or item.members.size()>3:return false
		for id in item.members:
			if item.members.count(id)!=1:return false
			if id=="self" and key=="rivalry" and item.get("initiated",false)==true and item.members[1]=="self":continue
			if not b.firms.has(id):return false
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
			if not item.get("initiated",false) is bool:return false
			if item.get("initiated",false) and b.policy(item.members[0])!="称霸":return false
			item.zone=int(item.zone)
			for i in 2:
				var id:String=item.members[i]
				if id=="self" and item.flags[i]=="self":continue
				if id=="self" or not enters(b,id,item.zone,w) or item.flags[i]!=b.firms[id].flag:return false
	return valid_bid(b,d)
