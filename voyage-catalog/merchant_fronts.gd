extends RefCounted
## A mandate refers to one particular war, including its start date. It cannot
## carry over to a later war between the same countries.
const Court=preload("res://court.gd")
const Wars=preload("res://merchant_wars.gd")
const Data=preload("res://data/merchant_companies.json")

static func key(issuer:int,w:Dictionary) -> String:
	var enemy:int=w.c if w.a==issuer else w.a
	return "front/%d/%d/%d/%d"%[issuer,enemy,w.zone,w.since]

static func match_war(b,id:String,issuer:int) -> Dictionary:
	if b.active():
		for w in b.state.world.wars.values():
			if issuer in [w.a,w.c] and id==key(issuer,w):return w
	return {}

static func terms(id:String,station:int) -> Dictionary:
	var issuer:=id.get_slice("/",1).to_int()
	var enemy:=id.get_slice("/",2).to_int()
	var zone:=id.get_slice("/",3).to_int()
	var home:int=Court.CAPITALS.find_key(issuer)
	return {"name":Data.data.regions[zone].name+"战时联署","enemy":enemy,"issuer":issuer,
		"zone":zone,"ports":[home,station,home]}

static func sponsors(b,issuer:int) -> String:
	var names:=PackedStringArray()
	for firm in b.firms.values():
		if b.absorbed(firm.id):continue
		if firm.flag==b.Raids.FLAGS[issuer]:names.append(firm.name+"商会")
	return "、".join(names)

static func eligible(b,zone:int,enemy:int,port:int) -> bool:
	# Never send a player to an unopened story location, or to an enemy port.
	return port not in [97,98,99] and port in Wars.ports(b,zone) and b.economy.port_state(port).owner!=enemy

static func station(b,zone:int,issuer:int,enemy:int) -> int:
	var best:=-1
	var score:=-1
	for port in Wars.ports(b,zone):
		if not eligible(b,zone,enemy,port):continue
		var p:Dictionary=b.economy.port_state(port)
		var rank:=int(p.commerce)+(3000 if p.owner==issuer else 1500 if p.owner==b.economy.NEUTRAL else 0)
		if rank>score:
			score=rank
			best=port
	return best

static func offers(game) -> Dictionary:
	var b=game.merchant_board
	var result:={}
	if not b.active():return result
	var issuer:int=game.country_id
	for war in b.state.world.wars.values():
		if issuer not in [war.a,war.c]:continue
		var id:=key(issuer,war)
		var offer:=terms(id,-1)
		var port:=station(b,war.zone,issuer,offer.enemy)
		if port<0:continue
		offer.ports[1]=port
		result[id]=offer
	return result

static func valid(active:Dictionary,b,issuer:int) -> bool:
	if not active.get("id","").begins_with("front/"):return not active.has("station")
	var war:=match_war(b,active.id,issuer)
	if war.is_empty() or war.since>active.day:return false
	var port=active.get("station")
	if not (port is int or port is float) or not is_finite(port) or port!=floor(port) or port<0 or port>145:return false
	return eligible(b,war.zone,terms(active.id,int(port)).enemy,int(port))

static func refresh(game,day:int) -> void:
	var r=game.merchant_realm
	var a:Dictionary=r.state.contract
	if not a.get("id","").begins_with("front/"):return
	var b=game.merchant_board
	var info:Dictionary=r.terms(a.id)
	if game.country_id!=info.issuer:
		r._end(game,day,"国籍已变更，原战区联署解除。")
	elif match_war(b,a.id,info.issuer).is_empty():
		var earned:bool=r.has_peace() and not r.state.discount
		if earned:r.state.discount=true
		r._end(game,day,"两国已议和，联署到期前结束。"+("下次异地订造免代办费。" if earned else ""))
	elif not eligible(b,info.zone,info.enemy,a.station):
		var next:=station(b,info.zone,info.issuer,info.enemy)
		if next<0:
			r._end(game,day,"战区已无可用接应港，联署解除。")
			return
		a.station=next
		b.World.flash(b,game,day,"%s的接应港改为%s，已领差遣随之转移。"%[info.name,r.port_name(next)])

static func sign(game,day:int,info:Dictionary) -> void:
	var issuer:int=info.issuer
	var enemy:int=info.enemy
	var delta:=Wars.PEACE-int(game.diplomacy.relation(issuer,enemy))
	if delta>0:game.diplomacy._change_relation(issuer,enemy,delta)
	Wars.sync(game,day)
