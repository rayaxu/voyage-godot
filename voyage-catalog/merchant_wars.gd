extends RefCounted
## State belongs to the registered merchant campaign. Diplomacy and port shares
## are the same records that the palace, tax permits and investments consult.
const Court=preload("res://court.gd")
const DECLARE_BELOW:=10
const PEACE:=50
const RECOVERY:=4
const FRICTION:=8
const TRADE_WAR:=12

static func key(a:int,c:int) -> String:
	return "%d:%d"%[mini(a,c),maxi(a,c)]

static func fighting(b,a:int,c:int) -> bool:
	return b.state.world.wars.has(key(a,c))

static func _region(b,z:int) -> String:
	return b.Data.data.regions[z].name

static func ports(b,z:int) -> Array[int]:
	var ids:Array[int]=[]
	for row in b.Data.data.regions[z].ports:
		var id:=int(row.id)
		if not Court.CAPITALS.has(id) and not b.economy.port_state(id).get("protected",true):
			ids.append(id)
	return ids

static func distribution(b,war:Dictionary) -> Array[int]:
	var n:Array[int]=[0,0,0]
	for id in ports(b,war.zone):
		var owner:int=b.economy.port_state(id).owner
		if owner==war.a:n[0]+=1
		if owner==war.c:n[1]+=1
		n[2]+=1
	return n

static func _commerce(b,z:int,nation:int) -> int:
	var score:=0
	var k:=str(z)
	for table in [b.state.scores,b.state.last]:
		var ledger:Dictionary=table.get(k,{})
		for id in ledger:
			if id!="self" and b.firms[id].flag==b.Raids.FLAGS[nation]:score+=int(ledger[id])
	return score

static func _target(b,a:int,c:int,preferred:int) -> int:
	var high:=-99999
	var picked:=-1
	for z in b.Data.data.regions.size():
		if b.state.world.wars.values().any(func(x):return x.zone==z):continue
		var n:=distribution(b,{"a":a,"c":c,"zone":z})
		if n[2]==0 or maxi(n[0],n[1])==n[2]:continue
		if n[0]+n[1]==0 and not ports(b,z).any(func(id):return b.economy.port_state(id).owner==b.economy.NEUTRAL):continue
		var left:=_commerce(b,z,a)
		var right:=_commerce(b,z,c)
		var value:=mini(left,right)*8+left+right+mini(n[0],n[1])*12+n[0]+n[1]
		if z==preferred:value+=500
		var eastern := a >= Court.MING or c >= Court.MING
		if eastern and z!=preferred and z!=13 and mini(left,right)==0 and mini(n[0],n[1])==0:continue
		if eastern and z==13:value+=25
		if value>high:
			high=value
			picked=z
	return picked

static func _holdings(w:Dictionary,n:Array[int]) -> String:
	var a:String=Court.COUNTRY_NAMES[w.a]
	var c:String=Court.COUNTRY_NAMES[w.c]
	if n[0]==0 and n[1]==0:return "双方都还没有在当地取得据点。"
	if n[0]==0 or n[1]==0:
		return "%s已控制当地 %d 座港口，%s尚无据点。"%[a if n[0] else c,maxi(n[0],n[1]),c if n[0] else a]
	return "%s控制 %d 座港口，%s控制 %d 座。"%[a,n[0],c,n[1]]

static func headline(b,game,w:Dictionary) -> String:
	var n:=distribution(b,w)
	return "%s与%s争夺%s。%s两国友好度 %d。"%[Court.COUNTRY_NAMES[w.a],Court.COUNTRY_NAMES[w.c],_region(b,w.zone),_holdings(w,n),game.diplomacy.relation(w.a,w.c)]

# One article per country pair per issue. A peace settlement supersedes the
# earlier title while retaining the port that actually changed hands.
static func _article(b,game,day:int,w:Dictionary,title:String,detail:String) -> void:
	b.World.open_issue(b,game,day)
	var issue:Dictionary=b.state.world.issues[0]
	var id:=key(w.a,w.c)
	var old:Dictionary=issue.fronts.get(id,{})
	var story:String=old.get("text","")
	if detail!="" and detail not in story:story+=detail
	issue.fronts[id]={"title":title,"text":story.left(270)}
	b.state.world.unread=true

static func _end_if_ready(b,game,day:int,w:Dictionary) -> bool:
	var n:=distribution(b,w)
	var winner:=-1
	if n[2]>0 and n[0]==n[2]:winner=w.a
	if n[2]>0 and n[1]==n[2]:winner=w.c
	var rel:int=game.diplomacy.relation(w.a,w.c)
	if rel<PEACE and winner<0:return false
	var reason:="双方友好度回升至 %d，和谈达成。"%rel
	if winner>=0:
		reason="%s控制了全区所有可争夺港口，双方议和。"%Court.COUNTRY_NAMES[winner]
		if rel<PEACE:game.diplomacy._change_relation(w.a,w.c,PEACE-rel)
	b.state.world.wars.erase(key(w.a,w.c))
	_article(b,game,day,w,"%s停战，%s与%s签署和约"%[_region(b,w.zone),Court.COUNTRY_NAMES[w.a],Court.COUNTRY_NAMES[w.c]],reason)
	game.merchant_realm.Fronts.refresh(game,day)
	return true

static func sync(game,day:int,origins:Dictionary={}) -> void:
	var b=game.merchant_board
	if not b.active():return
	var wars:Dictionary=b.state.world.wars
	var ids:=wars.keys()
	ids.sort()
	for id in ids:_end_if_ready(b,game,day,wars[id])
	for a in Court.COUNTRY_IDS:
		for c in Court.COUNTRY_IDS:
			if c<=a:continue
			var id:=key(a,c)
			var rel:int=game.diplomacy.relation(a,c)
			if rel>=DECLARE_BELOW or wars.has(id):continue
			var z:=_target(b,a,c,int(origins.get(id,-1)))
			if z<0:continue
			var w:={"a":a,"c":c,"zone":z,"since":day}
			wars[id]=w
			var cause:="当地商会争端升级，" if origins.has(id) else ""
			_article(b,game,day,w,"%s与%s开战，争夺%s"%[Court.COUNTRY_NAMES[a],Court.COUNTRY_NAMES[c],_region(b,z)],
				cause+"两国友好度降至 %d。双方已派出护航舰队，争夺当地港口。"%rel)
	game.merchant_realm.Fronts.refresh(game,day)

static func friction(b,game,candidates:Array,notes:Array) -> void:
	var origins:={}
	var losses:={}
	var w:Dictionary=b.state.world
	for pair in candidates:
		if pair.gap>1 or pair.total<3 or "self" in [pair.a,pair.b]:continue
		var a:int=b.Raids.FLAGS.find(b.firms[pair.a].flag)
		var c:int=b.Raids.FLAGS.find(b.firms[pair.b].flag)
		if not Court._nation_valid(a) or not Court._nation_valid(c) or a==c or fighting(b,a,c):continue
		var id:=key(a,c)
		var penalty:=TRADE_WAR if w.rivalry.get("zone",-1)==pair.zone else FRICTION
		if penalty<=int(losses.get(id,0)):continue
		origins[id]=pair.zone
		losses[id]=penalty
	for id in losses:
		var a:=int(id.get_slice(":",0))
		var c:=int(id.get_slice(":",1))
		game.diplomacy._change_relation(a,c,-int(losses[id]))
		var rel:int=game.diplomacy.relation(a,c)
		if rel>=DECLARE_BELOW and rel<=25:
			notes.append("%s的商路纠纷使%s与%s关系紧张，友好度降至 %d。"%[_region(b,origins[id]),Court.COUNTRY_NAMES[a],Court.COUNTRY_NAMES[c],rel])
	sync(game,int(b.state.start+b.state.day),origins)

static func month(b,game,day:int) -> void:
	sync(game,day)
	var keys:Array=b.state.world.wars.keys()
	keys.sort()
	for id in keys:
		var w:Dictionary=b.state.world.wars[id]
		if w.since>=day:continue
		var rel:int=game.diplomacy.relation(w.a,w.c)
		game.diplomacy._change_relation(w.a,w.c,mini(RECOVERY,PEACE-rel))
		if _end_if_ready(b,game,day,w):continue
		_contest(b,game,day,w)
		if not _end_if_ready(b,game,day,w):game.merchant_realm.Fronts.refresh(game,day)

static func _contest(b,game,day:int,w:Dictionary) -> void:
	var n:=distribution(b,w)
	var delta:=(_commerce(b,w.zone,w.a)-_commerce(b,w.zone,w.c))*4+(n[0]-n[1])*5
	delta+=2*(b.World.Living.pressure(b,w,int(w.a))-b.World.Living.pressure(b,w,int(w.c)))
	var favor:=clampi(50+delta,20,80)
	# Deterministic by war and calendar month; loading a save cannot reroll it.
	var roll:=("%d/%d/%d/%d/%d"%[w.a,w.c,w.zone,w.since,day]).hash()%100
	var winner:=int(w.a if roll<favor else w.c)
	var loser:=int(w.c if winner==w.a else w.a)
	var target:=-1
	var high:=-1
	for id in ports(b,w.zone):
		var p:Dictionary=b.economy.port_state(id)
		# Only the opposing belligerent or an unaligned port can change hands.
		if p.owner not in [loser,game.Economy.NEUTRAL]:continue
		var score:=int(p.shares[winner])*2+int(p.commerce/25)
		# Prioritize a rival's ports, then unaligned harbors.
		if p.owner==loser:score+=500
		elif p.owner==game.Economy.NEUTRAL:score+=250
		if score>high:
			high=score
			target=id
	if target<0:return
	var previous:int=b.economy.port_state(target).owner
	if not b.economy.wartime_transfer(target,winner):return
	var origin:String="结束中立" if previous==game.Economy.NEUTRAL else "脱离"+str(Court.COUNTRY_NAMES[previous])+"的控制"
	var now:=distribution(b,w)
	_article(b,game,day,w,"%s战况　%s转投%s"%[_region(b,w.zone),b.Map.data[target].name,Court.COUNTRY_NAMES[winner]],
		"%s%s，加入%s同盟。"%[b.Map.data[target].name,origin,Court.COUNTRY_NAMES[winner]]+_holdings(w,now))

static func valid(b,d:Dictionary) -> bool:
	var w:Dictionary=d.world
	# Legacy one-season escort alerts did not represent declared wars.
	w.erase("war")
	w.get_or_add("wars",{})
	if not w.wars is Dictionary:return false
	var occupied:={}
	for id in w.wars:
		var war=w.wars[id]
		if not war is Dictionary:return false
		for field in ["a","c","zone","since"]:
			if not b._num(war.get(field),int(d.start+d.day) if field=="since" else b.Data.data.regions.size()-1 if field=="zone" else Court.JAPAN):return false
			war[field]=int(war[field])
		if not Court._nation_valid(war.a) or not Court._nation_valid(war.c):return false
		if war.a>=war.c or key(war.a,war.c)!=id or occupied.has(war.zone) or war.since<d.start:return false
		occupied[war.zone]=true
	return true
