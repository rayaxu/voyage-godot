extends RefCounted

# An old hull uses one slot in a real trade company, never an extra encounter.
# The hull is unique. Crew, fittings and cargo changed hands at the first sale.
const Yard=preload("res://shipyard.gd")
const AGE:=180

static func sold(game,price:int)->void:
	var b=game.merchant_board
	if not b.active() or game.isthmus.hired():return
	var book:Dictionary=b.state.world.voyage
	if book.has("keel") or b.region(game.current_port_id())<0:return
	var model:String=game._fleet_class
	if model.is_empty():model="md_ship_10" if game.captain_id=="catalina" else "caravela_latina"
	var spec:=Yard.native_shipyard_model(model)
	# Only common hulls are resold by a rival. Unique ships remain under the
	# separate shipyard / commission ownership rules.
	if not spec.has("native_index"):return
	var day:=int(b.state.day)
	var serial:=("old/%s/%d/%d/%s"%[game.captain_id,game.current_port_id(),day,game.ship_name]).sha256_text().left(12)
	book.keel={"name":game.ship_name,"model":spec.id,"sale":price,"port":game.current_port_id(),
		"number":serial,"day":day,"history":[],"phase":"away","trip":{}}
	b._note("%s已易主。%s。"%[game.ship_name,seal(book.keel)])

static func seal(row:Dictionary)->String:
	return "旧船契第 %04d 号"%(1+row.number.left(6).hex_to_int()%9999)

static func logbook(b)->Dictionary:
	return b.state.world.voyage.get("keel",{})

static func back(b,game)->void:
	var row:=logbook(b)
	if row.is_empty() or row.phase!="away":return
	if not row.trip.is_empty():
		if int(row.trip.back)>int(b.state.day):return
		row.trip={}
	if row.history.size()<3 or b.state.day-row.day<AGE:return
	row.phase="sale"
	if game!=null:b.World.flash(b,game,int(b.state.start+b.state.day),notice(b))
	b._note("%s几经转手，回到%s。可在当地的商会来信里查旧契。"%[row.name,b.Map.data[row.port].name])

static func assign(b,fleet:Dictionary)->void:
	var row:=logbook(b)
	if row.is_empty() or row.phase!="away" or not row.trip.is_empty():return
	if b.region(row.port)!=fleet.zone or int(b.state.day)<=row.day:return
	if not row.history.is_empty() and row.history.back().firm==fleet.id:return
	if row.history.size()>=3:return
	row.history.append({"firm":fleet.id,"day":int(fleet.departure)})
	row.trip={"firm":fleet.id,"start":int(fleet.departure),"back":int(fleet.ready)}

static func on_voyage(b,fleet:Dictionary)->bool:
	var row:=logbook(b)
	return not row.is_empty() and row.phase=="away" and row.trip.get("firm","")==fleet.id \
		and row.trip.start==fleet.departure and b.state.day<row.trip.back

static func mark(b,fleet:Dictionary,ship:Dictionary)->void:
	if not on_voyage(b,fleet):return
	var row:=logbook(b)
	var spec:=Yard.campaign_model(row.model)
	ship.type=row.model
	ship.name=row.name
	ship.hull=spec.hull
	ship.hull_max=spec.hull
	ship.crew=clampi(int(ship.crew),int(spec.minimum_crew),int(spec.crew))
	ship.guns=mini(ship.guns,spec.guns)
	ship.ammo=ship.guns

static func after_battle(b,fleet:Dictionary,s:Dictionary,prize_id:String,first:String)->void:
	if not on_voyage(b,fleet):return
	var row:=logbook(b)
	if prize_id==first:
		row.phase="recovered"
		row.trip={}
		b._note("船工认出了%s的旧契号。船已随队，不再另行寄售。"%row.name)
	elif not s.enemy_hulls.is_empty() and int(s.enemy_hulls[0])<=0:
		row.phase="wreck"
		row.trip={}
		b._note("%s沉没。%s的船工捞回旧钟，托人带回%s。"%[row.name,b.label(fleet.id),b.Map.data[row.port].name])
	elif s.result=="win" and s.resolution!="enemy_escaped":
		row.trip={}

static func price(row:Dictionary)->int:
	return int(row.sale)+maxi(150,ceili(int(row.sale)*0.32))

static func notice(b)->String:
	var row:=logbook(b)
	if row.is_empty() or row.phase not in ["sale","wreck"]:return ""
	var place:String=b.Map.data[row.port].name
	if row.phase=="wreck":return "%s的旧钟送回了%s。船已经沉了。"%[row.name,place]
	return "%s有艘船在等买主。船尾的漆换了三回，龙骨上还刻着「%s」。"%[place,row.name]

static func act(g,number:String,choice:int)->String:
	var b=g.merchant_board
	if not b.active() or g.is_at_sea() or not g._port_interaction_available():return ""
	var row:=logbook(b)
	if row.is_empty() or row.number!=number or row.phase not in ["sale","wreck"] or row.port!=g.current_port_id() or g.realm_port_blocked(row.port):return ""
	var text:=""
	match choice:
		0:
			if g._reserved_vessel_ids().has("keel-"+number):return ""
			if row.phase!="sale" or not g.realm_ship_room() or g.balance<price(row):return ""
			var spec:=Yard.campaign_model(row.model).duplicate()
			spec.name=row.name
			g._append_yard_vessel("keel-"+number,row.model,spec)
			g.balance-=price(row)
			row.phase="bought"
			text="赎回了%s。货舱已清空，请另派水手。"%row.name
		1:
			var gain:=0
			for ship in g.fleet_yard_roster():
				var morale:=int(g.crew_morale.get(ship.id,100))
				var extra:=mini(8,100-morale)
				if extra>0:
					g.crew_morale[ship.id]=morale+extra
					gain+=extra
			row.phase="bell"
			text="旧钟又挂上了桅杆。船员们认出了钟声。全队士气共回升 %d 点。"%gain
		2:
			text="你把钟留给了港口的船工。" if row.phase=="wreck" else "你在岸上听了一遍钟声，让老船随新主人去了。"
			row.phase="left"
		_:return ""
	b._note(text)
	return text

static func show(view,rows:Control,from_log:bool)->void:
	var g=view.game
	var b=g.merchant_board
	var text:=notice(b)
	if text.is_empty():return
	var row:=logbook(b)
	view._ledger_text(rows,"旧船的钟声",18,view.InteriorTheme.COL_CRIMSON)
	view._ledger_text(rows,text)
	var people:=PackedStringArray()
	for entry in row.history:people.append(b.label(entry.firm)+"商会")
	view._ledger_text(rows,"%s　%s"%[seal(row),Yard.campaign_model(row.model).name])
	view._company_text(rows," → ".join(people))
	if g.is_at_sea() or not g._port_interaction_available() or g.current_port_id()!=row.port or g.realm_port_blocked(row.port):return
	if row.phase=="sale":
		var button:Button=view._button(rows,"赎回空船　%d 金"%price(row),_choose.bind(view,row.number,0,from_log))
		button.disabled=g.balance<price(row) or not g.realm_ship_room()
		if not g.realm_ship_room():view._ledger_text(rows,"请先腾出一处随船位置。")
	view._button(rows,"取回船钟　各船士气最多回升 8 点",_choose.bind(view,row.number,1,from_log))
	view._button(rows,"道别",_choose.bind(view,row.number,2,from_log))

static func _choose(view,number:String,option:int,from_log:bool)->void:
	var result:=act(view.game,number,option)
	if not result.is_empty():view._save_receipt("",false)
	view.MerchantRealmView.show_voyage_events(view,result,from_log)

static func valid(b,d:Dictionary)->bool:
	var book:Dictionary=d.world.voyage
	if not book.has("keel"):return true
	var r:Variant=book.keel
	if not r is Dictionary or r.size()!=9 or not r.get("name") is String or r.name.strip_edges()=="" or r.name.length()>24:return false
	if not r.get("model") is String or not Yard.campaign_model(r.model).has("native_index"):return false
	if not b._num(r.get("day"),d.day) or not b._num(r.get("port"),145) or b.region(int(r.port))<0:return false
	if not b._num(r.get("sale"),50000000) or r.sale!=int(Yard.campaign_model(r.model).base_price_unit)*5:return false
	if not r.get("number") is String or r.number.length()!=12 or not r.number.is_valid_hex_number(false):return false
	if r.get("phase") not in ["away","sale","wreck","recovered","bought","bell","left"]:return false
	if not r.get("history") is Array or r.history.size()>3 or not r.get("trip") is Dictionary:return false
	if r.phase!="away" and r.history.is_empty():return false
	if r.phase in ["sale","bought"] and (r.history.size()!=3 or d.day-r.day<AGE):return false
	var prev:=""
	var when:=int(r.day)
	for entry in r.history:
		if not entry is Dictionary or entry.size()!=2 or not b.firms.has(entry.get("firm")) or entry.firm==prev:return false
		if not b._num(entry.get("day"),d.day) or entry.day<=when:return false
		entry.day=int(entry.day)
		prev=entry.firm
		when=entry.day
	if not r.trip.is_empty():
		if r.phase!="away" or r.trip.size()!=3 or prev=="" or r.trip.get("firm")!=prev:return false
		var f:Dictionary=d.fleets.get(prev,{})
		if not f.has("departure") or r.trip.get("start")!=f.departure or r.trip.get("back")!=f.ready or f.departure!=when or f.ready<=d.day:return false
		r.trip.start=int(r.trip.start)
		r.trip.back=int(r.trip.back)
	for k in ["sale","day","port"]:r[k]=int(r[k])
	return true
