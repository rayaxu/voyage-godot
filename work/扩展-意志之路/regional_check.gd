extends SceneTree
const Rules=preload("guild_rules.gd")
const JP=preload("jp_battle_damage.gd")

func verify_yards(pack: Dictionary) -> void:
	var count:=0
	var unique_hulls:={}
	var ids:={}
	for s in pack.variants:
		if s.unique:
			assert(not unique_hulls.has(s.base_id))
			unique_hulls[s.base_id]=true
			assert(s.teak_price>=50000)
		assert(s.build_level==mini(1000,int(s.initial)+int(s.steps)*50))
		if s.steps>0:
			assert(Rules.quote(s,{"licenses":[s.id]},s.yard_id,s.initial).is_empty())
	for h in pack.hulls:
		assert(not ids.has(h.id) and Rules.Yard.campaign_model(h.id).native_index==-1)
		ids[h.id]=true
		assert(h.minimum_crew<=h.crew and h.hold+h.crew+h.guns==h.volume)
		assert(h.yards.size()>0 and h.industry<=1000)
		assert(Rules.quote(h,{"settled":{"hunt":true},"sales":h.sales},-1,1000).is_empty())
		for y in h.yards:
			count+=1
			var port:=int(y.id)
			var level:=int(y.level)
			var owner:={"gold":int(h.price)*2,"settled":{"hunt":true},"sales":h.sales}
			assert(level==mini(1000,int(y.industry)+int(y.steps)*50))
			assert(Rules.quote(h,owner,port,h.industry-1).is_empty())
			if h.unique: assert(Rules.quote(h,{},port,level).is_empty())
			var q:=Rules.quote(h,owner,port,level)
			assert(not q.is_empty() and q.price==h.price and q.days>0 and q.hull>0)
			assert(Rules.quote(h,owner,port,level,"cedar").price>q.price)
			assert(Rules.refit(q,q.minimum_crew,0).hold==int(h.hold)+int(h.guns)+mini(int(h.crew-h.minimum_crew),int(h.get("convertible_berths",1000))))
			assert(Rules.knots(h,false,h.hold,3,0,1,75)>0)
			assert(Rules.knots(h,false,h.hold,0,0,1,75)>0 if h.rowing else Rules.knots(h,false,h.hold,0,0,1,75)==0)
			var uid:=Rules.order(h,owner,port,level,1)
			assert(uid!="" and Rules.deliver(owner,uid,1+int(q.days)))
			assert(Rules.assign(owner,uid,"main"))
			assert((Rules.order(h,owner,port,level,2+int(q.days))=="")==h.unique)
	assert(count==58 and unique_hulls.size()==8 and ids.size()==29)
	print("HULLS_OK 29 / ",count," yards")

func verify_guard(pack: Dictionary) -> void:
	var s:Dictionary=pack.variants.filter(func(x):return x.company=="it_2")[0]
	assert(s.perk=="guard" and s.guns==65 and s.base_guns==50)
	var owner:={"gold":100000,"licenses":[s.id]}
	var a:=Rules.order(s,owner,s.yard_id,s.build_level,1)
	assert(Rules.deliver(owner,a,s.initial_days+1) and Rules.assign(owner,a,"main"))
	for id in ["ally","second","away"]:
		owner.orders[id]={"status":"active","fleet":"aux" if id=="away" else "main","model":{"perk_id":""}}
	for id in [a,"ally","second"]:
		for t in [1,2,3]:
			assert(Rules.battle_damage(owner,"main",a,id,t,25)==20)
			assert(Rules.battle_damage(owner,"main",a,id,t,4)==4)
			assert(Rules.battle_damage(owner,"main",a,id,t,0)==0)
	assert(Rules.battle_damage(owner,"main",a,"away",1,25)==25)
	assert(Rules.battle_damage(owner,"main","ally",a,1,25)==25)
	var reduced:=0
	var source:={"leadership":95,"combat":54,"guns":80,"crew":180,"troops":70,"ratings":JP.ratings(35,5),"sword":80,"gunner":true}
	for t in [1,3,4]:
		for seed in 64:
			var ref=JP.new(seed)
			var ext=JP.new(seed)
			var b:={"hull":100,"hull_max":100,"stock":100,"speed":80,"rudder":72,"crew":120}
			var k:=b.duplicate()
			assert(ref.fire(source,b,2)==ext.fire(source,k,2,t<=3))
			assert(ref.state==ext.state)
			var saved:=floori((100-b.hull)/5.0) if t<=3 else 0
			if saved>0: reduced+=1
			b.hull+=saved
			assert(b==k)
	assert(reduced>0)
	assert(Rules.lost(owner,a) and Rules.battle_damage(owner,"main",a,"ally",2,25)==25)
	print("GUARD_OK 192 pairs, reduced ",reduced)

func _initialize():
	var pack=JSON.parse_string(FileAccess.get_file_as_string("res://八国商会.json"))
	verify_yards(pack)
	verify_guard(pack)
	print("REGIONAL_OK")
	quit()
