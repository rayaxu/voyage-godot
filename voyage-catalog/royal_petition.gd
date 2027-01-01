extends RefCounted
## A proposal expires when the player leaves the audience or circumstances
## change. Only a ratified state war is serialized, using the normal war record.
const Rules=preload("res://voyage_rules.gd")
const Court=preload("res://court.gd")
const Letters=preload("res://court_letters.gd")
const Wars=preload("res://merchant_wars.gd")

static func rank_needed()->int:
	return Rules.integer("商会/petition/rank",7)

static func limit()->int:
	return Rules.integer("商会/petition/relation",40)

static func eligible(g)->bool:
	var home:int=g.country_id
	return Court._nation_valid(home) and g._court_issuer()==home and g.fleet_flag()==home \
		and g._court_rank()>=rank_needed() and g._court_open() and g._court_can_enter(home) \
		and g.diplomacy.requested_asylum<0 and g.merchant_board.active() and g._uses_shared_court()

static func estimate(g,nation:int)->Dictionary:
	var home:int=g.country_id
	if not eligible(g) or not Court._nation_valid(nation) or nation==home:return {}
	var b=g.merchant_board
	var relation:int=g.diplomacy.relation(home,nation)
	var left:=mini(home,nation)
	var right:=maxi(home,nation)
	var a_busy:=false
	for w in b.state.world.wars.values():
		if home in [w.a,w.c]:a_busy=true
	var current:Dictionary=b.state.world.wars.get(Wars.key(home,nation),{})
	var envoy:Dictionary=g.court.commission
	var area:=-1
	var issue:=""
	var label:="可请战"
	if not current.is_empty():
		issue="双方已经交战。"
		area=int(current.zone)
		label="交战中"
	elif a_busy:
		issue="本国尚有战事，不能再开一处战场。"
		label="另有战事"
	elif envoy.get("kind","") in ["letter","treaty"] and envoy.get("adversary",-1)==nation:
		issue="出使该国的差事尚未交回。"
		label="尚有使节"
	elif relation>limit():
		issue="两国友好度须降至 %d 或以下。"%limit()
		label="关系尚可"
	elif not g._story_quiet() or g.fleet_battle!=null or not b.state.engagement.is_empty():
		issue="请先了结眼前的事务。"
		label="暂缓"
	else:
		area=Wars._target(b,left,right,-1)
		if area<0:
			issue="眼下没有双方能争夺的港口。"
			label="无战区"
	var port:int=g.current_port_id()
	return {"home":home,"nation":nation,"port":port,"rank":g._court_rank(),"day":int(b.state.start+b.state.day),
		"rel":relation,"new_rel":mini(relation,Wars.DECLARE_BELOW-1),"zone":area,"issue":issue,"label":label,
		"permit":g.has_privateer_permit(home)}

static func ratify(g,q:Dictionary)->bool:
	if q.is_empty() or q.get("issue","")!="" or not q.get("nation") is int:return false
	var target:int=q.nation
	if not eligible(g) or not g.actions().any(func(v):return v.id=="court_petition"):return false
	if estimate(g,target)!=q:return false
	var home:int=q.home
	var b=g.merchant_board
	var a:=mini(home,target)
	var c:=maxi(home,target)
	var place:String=b.World.region(b,q.zone)
	g.diplomacy._change_relation(home,target,int(q.new_rel)-int(q.rel))
	var reason:="%s采纳提督的请战之议，两国友好度由 %d 降至 %d。"%[Letters.authority(home),q.rel,q.new_rel]
	Wars.begin(b,g,q.day,a,c,q.zone,reason)
	g.merchant_realm.Fronts.refresh(g,q.day)
	var assent:="兵部准了你的奏请。" if home==Court.MING else "奉行准了。" if home==Court.JAPAN else "王室准了你的请战书。"
	g.last_receipt="%s%s向%s宣战，争夺%s。"%[assent,Court.country_name(home),Court.country_name(target),place]
	if not q.permit:g.last_receipt+="\n私掠证仍须另行申领。"
	return true
