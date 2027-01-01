extends RefCounted
## A company can leave the market only at the resolution of its own duel.
## Keep its historical cash account and home charter, never a fake idle boat.
static func acquired(b,id:String)->bool:
	return b.state.world.get("absorbed",{}).has(id)

static func district(b,z:int)->Array:
	var out:=[]
	for id in b.state.world.get("absorbed",{}):
		if b.state.world.absorbed[id].zone==z:out.append(id)
	return out

static func busy(b,id:String)->bool:
	for j in b.state.jobs:
		if j.firm==id or j.get("carrier",{}).get("firm","")==id:return true
	return false

static func _settle_accounts(b,id:String,stake:int)->int:
	var s:Dictionary=b.state
	var q:Dictionary=s.trade[id]
	for slot in b.owned_slots(id):
		var f:Dictionary=s.fleets[slot]
		if f.has("trade"):
			# Clear both the outstanding purchase and the purse exactly once.
			b.Books.write_off(b,f,int(f.freight.units))
			b.Books.credit(b,id,int(f.freight.purse),"")
			if not f.paid:q.aborted=int(q.aborted)+1
		s.recall.erase(slot)
		s.docks.erase(slot)
		if slot!=id:
			s.fleets.erase(slot)
			var who:String="branch_"+id+"_"+slot.get_slice("@",1)
			s.world.growth.service.erase(who)
			b.registry.erase(who)
	# The former owners liquidate equipment to cover a shortfall. This is
	# restricted working capital, never loot or cash in the admiral's purse.
	var missing:=maxi(0,stake+int(q.debt)-int(s.fleets[id].profit))
	if missing>0:b.Books.credit(b,id,missing,"adjustment")
	b.Books.debit(b,id,stake,"offices")
	var reserve:=int(s.fleets[id].profit)
	s.fleets.erase(id)
	return reserve

static func _withdraw(b,id:String)->void:
	var s:Dictionary=b.state
	var w:Dictionary=s.world
	for key in ["offices","branches","truce","rebuild_after"]:
		w.get(key,{}).erase(id)
	w.growth.rebuilding.erase(id)
	for key in ["coalition","rivalry","warning"]:
		var order:Dictionary=w.get(key,{})
		if id in order.get("members",[]) or order.get("target","")==id:
			if key=="warning":w.erase(key)
			else:w[key]={}
	var sea:Dictionary=w.living.fleets
	for k in sea.keys():
		if sea[k].kind=="reprisal" and sea[k].owner==id:sea.erase(k)
	for key in ["incidents","cycles"]:
		s.get(key,{}).erase(id)
	for route in s.routes.keys():
		if route.get_slice("/",1)==id:s.routes.erase(route)
	var rival:Dictionary=s.get("challenge",{})
	if rival.get("pursuit",{}).get("id")==id:rival.erase("pursuit")
	if rival.get("leader",{}).get("id")==id:
		rival.erase("leader")
		rival.erase("qualified")
	elif rival.has("qualified"):
		for zone in rival.qualified.keys():
			if rival.qualified[zone]==id:rival.qualified.erase(zone)
	for key in s.chairs:
		if s.chairs[key]==id:
			s.chairs[key]=""
			s.grace[key]=false
	for key in s.last:
		if not s.last[key].has(id):continue
		var vacated:Dictionary=s.get_or_add("previous_vacated",{})
		vacated[key]=int(vacated.get(key,0))+int(s.last[key][id])
		s.last[key].erase(id)
	b.remove_closed_offices()
	b.introductions.erase(id)

static func sign_over(b,id:String,home:int,vessel:String,stake:int)->void:
	var s:Dictionary=b.state
	var balance:=_settle_accounts(b,id,stake)
	var z:int=b.region(home)
	s.world.get_or_add("absorbed",{})[id]={"day":int(s.day),"port":home,"zone":z,
		"home":int(b.firms[id].home_id),"ship":vessel,"reserve":balance,"capital":stake}
	_withdraw(b,id)
	for who in b.people:
		if b.people[who].company==id and not s.hires.has(who):s.invitations[who]=true
	# Exclusive designs remain earnable by the normal "chair + contact" path.
	b._update_rights(z,id)
	b._note("%s商会撤旗，%s率旧部常驻%s。"%[b.label(id),b.president(id).name,b.Map.data[home].name])

static func valid_book(b,d:Dictionary)->bool:
	var w:Dictionary=d.world
	var rows:Variant=w.get("absorbed",{})
	if not rows is Dictionary or rows.size()>b.firms.size():return false
	if rows.is_empty():return true
	if not d.has("trade_version") or not d.has("station_version"):return false
	var ships:={}
	for id in rows:
		if not b.firms.has(id) or not rows[id] is Dictionary:return false
		var record:Dictionary=rows[id]
		if record.has("settlement"):
			if record.size()!=8 or not b._num(record.settlement,b.Books.MAX_BOOK) or record.settlement<100:return false
			record.settlement=int(record.settlement)
		elif record.size()!=7:return false
		if not b._num(record.get("day"),int(d.day)):return false
		if not b._num(record.get("port"),b.Map.data.size()-1) or not b._num(record.get("zone"),13):return false
		if not b._num(record.get("home"),b.Map.data.size()-1) or not b._num(record.get("reserve"),b.Books.MAX_BOOK):return false
		if not b._num(record.get("capital"),50000) or record.capital<500:return false
		if not record.get("ship") is String or not record.ship.begins_with("resident-"+id+"-") or ships.has(record.ship):return false
		ships[record.ship]=true
		for k in ["day","home","port","zone","reserve","capital"]:record[k]=int(record[k])
		if b.region(record.port)!=record.zone:return false
		if d.fleets.has(id) or d.jobs.any(func(j):return not j is Dictionary or j.get("firm")==id):return false
		for k in ["incidents"]:
			if d[k].has(id):return false
	return true

static func valid_links(b,d:Dictionary)->bool:
	var w:Dictionary=d.world
	for id in w.get("absorbed",{}):
		for k in ["offices","branches","truce","rebuild_after"]:
			if w.get(k,{}).has(id):return false
		for k in ["warning","rivalry","coalition"]:
			var order:Dictionary=w.get(k,{})
			if id in order.get("members",[]) or order.get("target")==id:return false
		for row in w.living.fleets.values():
			if row.kind=="reprisal" and row.owner==id:return false
		for j in d.jobs:
			if j.get("carrier",{}).get("firm")==id:return false
		if w.growth.rebuilding.has(id) or d.get("cycles",{}).has(id):return false
		for k in ["leader","pursuit"]:
			if d.get("challenge",{}).get(k,{}).get("id")==id:return false
		for who in b.people:
			if b.people[who].company==id and not d.invitations.has(who) and not d.hires.has(who):return false
		for estimates in d.last.values():
			if estimates.has(id):return false
	return true
