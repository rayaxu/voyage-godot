extends SceneTree
const Rules = preload("guild_rules.gd")
const Faces = preload("guild_portraits.gd")

func verify_orders(pack: Dictionary) -> void:
	var nations := {}
	var repeatable := 0
	for s in pack.variants:
		var delta := 0
		for k in ["hold","guns","crew","propulsion","rudder"]:
			assert(s[k]>=s["base_"+k])
			if s[k]>s["base_"+k]: delta+=1
		assert(delta in [1,2])
		if s.propulsion==s.base_propulsion and s.rudder==s.base_rudder:
			for angle in range(8):
				for cargo in [0,100 if s.base_hold>=100 else 30,int(s.base_hold)]:
					assert(Rules.knots(s,true,cargo,3,angle,1,75)==Rules.knots(s,false,cargo,3,angle,1,75))
		var port := int(s.yard_id)
		var ind := int(s.build_level)
		var owner := {"visited":[int(s.yard_id)],"chairs":[int(s.home_region)],"firms":{s.company:{"cooperation":true}},"gold":0}
		assert(Rules.order(s,owner,port,ind,3)=="")
		owner.gold=int(s.teak_price)*2
		var a := Rules.order(s,owner,port,ind,3)
		assert(a!="" and owner.gold==s.teak_price)
		owner.chairs=[]
		owner.firms={}
		assert(s.id in owner.licenses)
		var m: Dictionary=owner.orders[a].model
		var stripped:=Rules.refit(m,m.minimum_crew,0)
		assert(stripped.hold==s.hold+s.base_crew+s.base_guns-m.minimum_crew)
		assert(Rules.refit(stripped,m.crew,m.guns).hold==m.hold)
		if not s.unique:
			assert(Rules.order(s,owner,port,ind,3)!="" and owner.gold==0 and s.perk=="")
			repeatable+=1
			continue
		assert(not nations.has(s.nation))
		nations[s.nation]=s.id
		var day:=int(s.initial_days)+3
		assert(not Rules.deliver(owner,a,day-1) and not Rules.lost(owner,a))
		assert(Rules.order(s,owner,port,ind,day)=="")
		assert(Rules.deliver(owner,a,day))
		assert(Rules.order(s,owner,port,ind,day)=="")
		assert(Rules.assign(owner,a,"main"))
		assert(Rules.order(s,owner,port,ind,day)=="")
		assert(Rules.assign(owner,a,"detached"))
		owner=JSON.parse_string(JSON.stringify(owner))
		assert(Rules.flagship(owner,a,"main")=="")
		assert(Rules.order(s,owner,port,ind,day)=="")
		assert(Rules.flagship(owner,a,"detached")==s.perk)
		owner.orders.b={"status":"active","fleet":"detached","model":{"perk_id":""},"id":"ordinary"}
		owner.orders.c={"status":"active","fleet":"detached","model":{"perk_id":"toll"},"id":"other"}
		var row:={"knots":9.0,"reserve":50,"mileage":100,"fee":200,"storm":5}
		var party:={a:row,"b":row.duplicate(),"c":row}
		party.b.knots=5.0
		var r:=Rules.sailing_party(owner,"detached",a,party,1 if s.perk=="reach" else 4,true)
		assert(is_equal_approx(r.knots,{"wind":5.6,"reach":5.5,"home":5.75}.get(s.perk,5.0)))
		for t in r.ships.values():
			assert(t.reserve==(40 if s.perk=="reserve" else 50))
			assert(t.mileage==(80 if s.perk=="toll" else 100))
			assert(t.bonus==(20 if s.perk=="fee" else 0))
			assert(t.loading==1)
			assert(t.storm==(3 if s.perk=="storm" else 5))
		assert(Rules.sailing_party(owner,"detached","b",party,4).perk=="")
		assert(Rules.convoy(s.perk,[5.0,9.0],0,false)==5.0)
		assert(Rules.assign(owner,a,""))
		assert(Rules.sailing_party(owner,"detached",a,party,4).is_empty())
		assert(Rules.assign(owner,a,"main") and Rules.lost(owner,a))
		assert(Rules.flagship(owner,a,"main")=="")
		assert(Rules.order(s,owner,port,ind,day)!="" and owner.gold==0)
	assert(nations.size()==8 and repeatable==12)
	print("ORDERS_OK 12 repeatable 8 unique / 3 ships")

func _initialize():
	var pack=JSON.parse_string(FileAccess.get_file_as_string("res://八国商会.json"))
	verify_orders(pack)
	var seen: Array=[]
	for officer in pack.officers:
		var pic=Faces.get_face(officer)
		if not officer.has("portrait_slot"):
			assert(pic==null)
			continue
		assert(pic.get_size()==Vector2(40,48))
		var signature=pic.get_image().get_data().hex_encode().sha256_text()
		assert(signature not in seen)
		seen.append(signature)
	assert(seen.size()==28)
	print("PORTRAITS_OK ",seen.size())
	quit()
