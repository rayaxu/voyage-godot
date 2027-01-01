extends RefCounted
## Quarterly distinction, based on the quarter that just closed. There is
## no extra ship, market share, war or cash for winning the distinction.
const Rules=preload("res://voyage_rules.gd")

static func leader(b)->Dictionary:
	return b.state.get("challenge",{}).get("leader",{})

static func view(b,known:Dictionary,field:="leader")->Dictionary:
	var data:Dictionary=b.state.get("challenge",{})
	var mark:Dictionary=data.get(field,{})
	if not mark.is_empty() and known.firms.has(mark.id) and known.zones.has(int(mark.zone)):return mark
	if field!="leader" or not data.has("qualified"):return {}
	# The world leader may be far beyond the chart. Only nominate a
	# local contender that passed the same tests on the last quarter.
	var table:Dictionary=b.strength_table(known)
	var best:={}
	var high:=-1
	for zone in b.Data.data.regions.size():
		if not known.zones.has(zone):continue
		var id:String=data.qualified.get(str(zone),"")
		if id.is_empty() or not table.has(id):continue
		if int(table[id].score)<=high:continue
		high=int(table[id].score)
		best={"id":id,"zone":zone,"day":int(mark.day)}
	return best

# Other holders can also be tracked from their own detail page. This is
# a local seat, distinct from the quarterly distinction. A retained chair
# still has a territory the player can challenge, never a bonus nomination.
static func target_for(b,known:Dictionary,id:String)->Dictionary:
	if not b.firms.has(id) or not known.firms.has(id) or int(b.state.day)<b.PERIOD:return {}
	var best:=view(b,known)
	if best.get("id","")==id:return best
	var lead:=-1.0
	var selected:={}
	for z in b.Data.data.regions.size():
		if not known.zones.has(z) or b.state.chairs.get(str(z),"")!=id:continue
		var r:Dictionary=b.ranking(z)
		var share:=100.0*int(r.scores.get(id,0))/maxi(int(r.total),1)
		if share>lead:
			lead=share
			selected={"id":id,"zone":z,"day":int(b.state.day),"district":true}
	return selected

# Compute a threshold at the next monthly close. This must use the same
# aged receipts and nearest-integer rounding as close_sales_month. No
# deposits, forecast profits or purchases are credited as counter sales.
static func estimate(b,g,z:int)->Dictionary:
	var current:=int(b.state.day+b.state.start)
	var next_month:=int(b._next_month(g,current))-current
	var days:=int(b.PERIOD)-int(b.state.day)%int(b.PERIOD)
	var zone:=str(z)
	var met:=int(b.state.get("sales",{}).get(zone,{}).get("self",0))
	var incoming:Dictionary=b.state.get("sales",{}).get(zone,{}).duplicate()
	var history:Array=b.state.get("months",[])
	for n in mini(history.size(),int(b.LEDGER_MONTHS)-1):
		var sales:Dictionary=history[n].get(zone,{})
		if sales.is_empty():continue
		var weight:=float(b.vintage_weight(n+1))
		for id in sales:
			incoming[id]=float(incoming.get(id,0.0))+int(sales[id])*weight
	var mine:=float(incoming.get("self",0))
	var other:=0
	var pool:=int(b.local_market(z))
	for rival in incoming:
		if rival=="self":continue
		var points:=roundi(incoming[rival])
		pool+=points
		other=maxi(other,points)
	var low:=int(b.chair_minimum(true))
	var gap:=int(b.chair_gap(true))
	var info:={"days":next_month,"locked":next_month>days,"sales":met,"needed":-1}
	# 100% cannot be reached while positive independent demand remains.
	if low>=100 or gap>=100:return info
	var target:=maxi(other+1,maxi(ceili(float(low*pool)/(100-low)),ceili(float(100*other+gap*pool)/(100-gap))))
	var need:=maxi(0,target-roundi(mine))
	if need+met<=b.MAX_MONTH_GOLD:info.needed=need
	return info

static func guidance(b,g,z:int)->String:
	var info:=estimate(b,g,z)
	if info.locked:return "本季评选早于下次结账，新销售计入下季。"
	if info.needed<0:return "按当前首席条件，下次结账无法达标。"
	if info.needed==0:return "若各家不再售货，月初结账后可达标。"
	return "预计还需售货 %d 金　距结账 %d 天"%[info.needed,info.days]

# A divided market can have several large firms and no elected chair.
# Offer a race without appointing a holder or awarding the world title.
static func local_seat(b,known:Dictionary,z:int)->Dictionary:
	if z<0 or z>=b.Data.data.regions.size() or not known.zones.has(z) or not b.active() or int(b.state.day)<b.PERIOD:return {}
	var held:String=b.state.chairs.get(str(z),"")
	var empty:=held.is_empty()
	if empty:
		var market:Dictionary=b.ranking(z)
		var threshold:=Rules.integer("商会/rival/area",15)
		var teams:=Rules.integer("商会/rival/fleets",5)
		for id in market.ids:
			var sales:=int(market.scores[id])
			if sales<=0 or sales*100<threshold*int(market.total):break
			if not b.firms.has(id) or not known.firms.has(id):continue
			if b.owned_slots(id).size()<teams:continue
			held=id
			break
	if not b.firms.has(held) or not known.firms.has(held):return {}
	return {"id":held,"zone":z,"day":int(b.state.day),"district":true,"vacant":empty}

static func follow(b,known:Dictionary,id:String,local_zone:=-1)->bool:
	var mark:=local_seat(b,known,local_zone) if local_zone>=0 else target_for(b,known,id)
	if mark.get("id","")!=id or id.is_empty() or b.state.challenge.has("pursuit"):return false
	b.state.challenge.pursuit={"id":id,"zone":int(mark.zone),"day":int(b.state.day)}
	return true

static func cancel(b,id:String)->bool:
	var data:Dictionary=b.state.get("challenge",{})
	if id.is_empty() or data.get("pursuit",{}).get("id","")!=id:return false
	return data.erase("pursuit")

static func race(b,zone:int)->Dictionary:
	var r:Dictionary=b.ranking(zone)
	var best:=0
	for rival in r.scores:
		if rival!="self":best=maxi(best,int(r.scores[rival]))
	var me:=int(r.scores.self)
	var total:=int(r.total)
	var low:=int(b.chair_minimum(true))
	var lead:=int(b.chair_gap(true))
	return {"own":100.0*me/total,"other":100.0*best/total,"gap":100.0*(me-best)/total,"share":low,"lead":lead,
		"days":int(b.PERIOD)-int(b.state.day)%int(b.PERIOD),"winning":r.chair=="self"}

static func assess(b,qualified:Dictionary)->Dictionary:
	var fleet_min:=Rules.integer("商会/rival/fleets",5)
	var percent:=Rules.integer("商会/rival/area",15)
	var reach:=Rules.integer("商会/rival/breadth",2)
	var minimum:=Rules.integer("商会/rival/service",45)
	var ranked:=[]
	var candidate:={}
	for zone in b.Data.data.regions.size():ranked.append(b.ranking(zone))
	# Use the same formula as the league, comparing actual market shares
	# across the entire world. A carried-over title does not qualify.
	for id in b.firms:
		if b.absorbed(id):continue
		var count:=int(b.owned_slots(id).size())
		var days:=int(b.state.trade[id].service)
		if count<fleet_min or days<=0 or days*100<minimum*b.PERIOD*count:continue
		var areas:=0
		var top:=0.0
		var total:=0.0
		var seat:=-1
		var high:=0.0
		for z in ranked.size():
			var market:Dictionary=ranked[z]
			var fraction:=100.0*int(market.scores.get(id,0))/int(market.total)
			if fraction>=percent:areas+=1
			top=maxf(top,fraction)
			total+=fraction
			if market.chair==id and fraction>high:
				seat=z
				high=fraction
		if seat<0 or areas<reach:continue
		for z in ranked.size():
			if ranked[z].chair==id:qualified[str(z)]=id
		var score:=roundi(5.0*(top+total))
		if not candidate.is_empty() and (score<candidate.score or score==candidate.score and id>=candidate.id):continue
		candidate={"id":id,"zone":seat,"day":int(b.state.day),"ships":count,"areas":areas,"service":days,"score":score}
	return candidate

static func review(b,notes:Array)->void:
	var data:Dictionary=b.state.get_or_add("challenge",{})
	var target:Dictionary=data.get("pursuit",{})
	if not target.is_empty() and b.ranking(int(target.zone)).chair=="self" and b.state.chairs.get(str(int(target.zone)),"")=="self":
		data.victory={"id":target.id,"zone":int(target.zone),"day":int(b.state.day),"since":int(target.day)}
		data.erase("pursuit")
		notes.append("本会夺得%s首席，完成对%s商会的挑战。"%[b.World.region(b,target.zone),b.label(target.id)])
	var old:Dictionary=data.get("leader",{})
	var selected:={}
	var champion:=assess(b,selected)
	if selected.is_empty():data.erase("qualified")
	else:data.qualified=selected
	if champion.is_empty():
		data.erase("leader")
	else:
		data.leader=champion
		if old.get("id","")!=champion.id or int(old.get("zone",-1))!=champion.zone:
			notes.append("%s商会以 %d 支舰队领衔%s，获评本季商海劲敌。"%[b.label(champion.id),champion.ships,b.World.region(b,champion.zone)])

static func valid(b,d:Dictionary)->bool:
	var data:Variant=d.get("challenge",{})
	if not data is Dictionary or data.size()>4:return false
	if data.has("qualified"):
		var group:Variant=data.qualified
		if not group is Dictionary or not data.get("leader") is Dictionary or group.is_empty():return false
		for zone in group:
			if not b._zone(zone) or not b.firms.has(group[zone]) or d.chairs.get(zone,"")!=group[zone]:return false
		if not b._num(data.leader.get("zone"),b.Data.data.regions.size()-1) or group.get(str(int(data.leader.zone)),"")!=data.leader.get("id"):return false
	for k in data:
		if k=="qualified":continue
		if k not in ["leader","pursuit","victory"]:return false
		var row:Variant=data[k]
		if not row is Dictionary or not b.firms.has(row.get("id","")):return false
		if not b._num(row.get("zone"),b.Data.data.regions.size()-1) or not b._num(row.get("day"),int(d.day)):return false
		row.zone=int(row.zone)
		row.day=int(row.day)
		if k=="leader":
			if not data.has("qualified") or row.size()!=7 or row.day<=0 or row.day!=int(d.day)-int(d.day)%b.PERIOD:return false
			if not b._num(row.get("ships"),b.FLEET_CAPACITY) or row.ships<1:return false
			if not b._num(row.get("areas"),b.Data.data.regions.size()) or row.areas<1:return false
			if not b._num(row.get("score"),7500) or row.score<1:return false
			if not b._num(row.get("service"),int(row.ships)*b.PERIOD) or row.service<1:return false
			if d.chairs.get(str(row.zone),"")!=row.id:return false
			for name in ["ships","areas","score","service"]:row[name]=int(row[name])
		elif k=="pursuit":
			if row.size()!=3 or row.day<int(b.PERIOD):return false
		else:
			if row.size()!=4 or row.day%b.PERIOD!=0 or not b._num(row.get("since"),row.day-1):return false
			row.since=int(row.since)
	return true
