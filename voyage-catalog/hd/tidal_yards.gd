extends RefCounted
## The walking grid belongs to the MD street. Build a dressing list ONCE
## from the actual lots; nothing from this layer goes back into that grid.
const Art=preload("res://hd/bank.gd")
const Atlas=preload("res://hd/tide_atlas.json")
const TABLE={
	"ming":[0,1,3,2,9,11,0,3,1,0,11,3],
	"japan":[1,1,3,2,6,1,11,3,1,11,2,3],
	"joseon":[1,0,3,2,6,0,11,3,0,1,2,3],
	"ryukyu":[1,0,3,2,13,0,2,3,13,1,3,2],
	"channel":[8,8,3,11,8,9,9,11,9,10,10,3],
	"hanse":[9,11,3,2,8,9,9,11,11,10,10,3],
	"nordic":[2,9,3,11,8,9,11,2,11,10,10,3],
	"iberia":[8,9,3,11,8,9,10,11,9,10,10,3],
	"adriatic":[8,11,3,11,8,9,10,11,9,10,10,3],
	"aegean":[6,9,3,11,8,6,10,11,9,10,10,3],
	"ottoman":[4,5,3,11,6,7,7,5,7,6,6,3],
	"maghreb":[4,5,3,7,6,5,7,5,7,6,6,3],
	"gulf":[4,5,3,7,6,7,5,7,7,6,6,3],
	"swahili":[5,7,3,13,12,5,6,7,7,12,12,3],
	"westafrica":[12,6,3,13,12,5,7,12,6,13,6,3],
	"malay":[5,13,3,2,13,7,5,7,1,6,12,3],
	"india":[5,7,3,13,6,4,12,5,7,6,6,3],
	"caribbean":[13,11,3,2,13,9,7,11,11,13,6,3],
	"california":[15,14,14,15,15,14,14,15,15,15,14,15]
}
# Small flora is chosen separately: a wine barrel does not imply a field of
# identical grapes. California has only scrub, live oaks, yucca and dry oats.
const GARDEN={
	"ming":[8,9,10,10,11],"joseon":[8,10,9,10],"japan":[11,9,8,11,10],"ryukyu":[8,7,9,10],
	"iberia":[10,5,15,2,9],"adriatic":[10,9,15,5],"aegean":[2,10,5,15],
	"channel":[10,11,9,15,10],"hanse":[11,10,15,10],"nordic":[10,11,12,10],
	"gulf":[4,6,6,7,6],"maghreb":[4,7,2,6],"ottoman":[5,6,7,9],
	"westafrica":[7,6,2,14],"swahili":[7,6,4,14],
	"india":[7,9,10,7],"malay":[7,10,8,7],"caribbean":[7,10,9,14],
	"california":[2,3,6,1,2,14,1]
}
const DOCK={
	"ming":[0,1,3,2],"japan":[1,2,3,1],"joseon":[1,3,2,0],"ryukyu":[1,2,13],
	"channel":[8,9,11,3],"hanse":[11,3,2,9],"nordic":[3,11,2],
	"iberia":[8,11,3],"adriatic":[9,11,8],"aegean":[6,11,3],"ottoman":[7,6,11,5],
	"maghreb":[6,7,5],"gulf":[7,6,5,3],"swahili":[12,7,6],"westafrica":[12,13,6],
	"india":[5,7,12],"malay":[5,2,13],"caribbean":[13,11,3],"california":[15,14]
}
# Fine positioning on larger town plans. The workyard has a definite role
# on each side of the street. A failed clearance check simply leaves a gap.
const LANDINGS={
	"nagasaki":[
		[27,1.03,16.12,1.87],[2,.985,19.62,1.74],[1,3.974,20.56,1.81],
		[25,11.35,20.832,1.684],[26,19.4,20.71,1.64],[24,29.06,20.7,1.957],
		[3,30.762,20.73,1.48],[27,13.21,20.786,1.961]],
	"basra":[[7,21.87,8.25,1.47],[6,23.02,8.336,1.02],[25,23.17,13.93,1.35],
		[7,21.93,18.1,1.57],[5,21.85,19.19,1.306],[26,24.05,21.54,1.43]],
	"bordeaux":[[8,3.59,23.713,1.63],[11,5.144,23.72,1.34],[24,10.27,23.68,1.71],
		[9,18.29,23.74,1.79],[3,22.64,23.81,1.689],[26,25.41,23.81,1.57]],
	"port_122":[]
}
const SHOPS={
	"nagasaki":[[2,6.43,16.8,1.316,3],
		[1,22.48,8.93,1.513,8],[2,30.43,15.72,1.614,4],[11,28.301,4.907,.634,1]],
	"basra":[[5,10.975,7.93,1.882,0],[6,7.21,8.89,1.58,10],
		[7,20.562,11.9,1.277,3],
		[4,5.368,25.897,1.938,11],[3,21.913,28.9,1.623,2]],
	"bordeaux":[
		[3,22.427,19.861,1.64,2],[11,15.584,21.93,1.316,3]],
	"port_122":[[15,6.27,21.9,1.55,3],[14,17.78,23.91,1.66,2],[14,9.924,14.731,1.617,4],
		[15,16.64,7.889,1.31,-1],[15,14.561,20.786,1.28,-1]]
}
const PLANTING={
	"nagasaki":[[11,9.1,15.961,1.32],[9,6.85,8.98,1.34],[11,13.318,9.004,1.397],[23,2.221,6.47,2.24],
		[23,16.466,9.18,2.028],[9,29.72,16.39,1.344],[11,12.277,19.97,1.72],[9,25.92,5.276,1.1],
		[11,15.036,19.957,1.55],[10,18.336,19.635,1.028],[10,9.659,19.95,1.425]],
	"basra":[[22,8.79,17.932,1.879],[7,3.35,19.21,1.92],[2,6.077,19.851,1.56],[15,11.49,18.987,1.45],
		[15,11.641,25.861,1.589],[6,10.481,9.68,1.769],[21,14.154,24.987,2.309]],
	"bordeaux":[[11,3.699,9.926,1.241],[9,11.31,8.793,1.588],[15,11.162,18.128,1.826],[10,10.299,6.66,1.392],
		[9,14.46,14.084,1.496],[11,22.383,12.857,1.457],[10,16.006,5.188,1.563],[11,13.689,21.842,1.39],
		[11,3.722,22.787,1.606],[15,24.193,22.84,1.67]],
	"port_122":[[18,6.021,20.971,1.296],[18,17.584,15.942,1.294],[17,14.217,7.924,1.588],[1,22.361,20.43,1.168],
		[2,18.202,23.733,1.784],[2,9.29,7.861,1.37],[19,5.837,14.632,1.345],[3,23.97,8.779,1.138]]
}
# Each terrace is local to a shop. Evaluate its doorway and road
# footprint before adding any art. The same component is shared by
# similar plots; bespoke ports have their own spacing and use.
const ADJACENT={
	"basra":[[0,16.889,7.578,2.521,0],[2,8.947,8.884,2.432,10],
		[0,21.135,21.949,1.932,1],[1,7.696,25.849,2.109,6],[1,16.013,28.894,1.829,2],
		[2,8.998,18.921,1.824,4],[1,19.751,17.832,2.511,-1]],
	"nagasaki":[[6,16.137,8.98,1.798,8],[8,15.656,15.983,2.23,0],
		[6,23.248,4.915,1.449,1],[8,7.907,8.94,1.718,9]],
	"bordeaux":[[3,9.772,13.895,2.198,1],[4,10.777,8.886,1.795,0],
		[5,5.651,6.949,2.47,9],[3,28.322,8.931,2.91,7],
		[5,20.786,5.931,2.104,10],[5,22.235,12.83,2.871,8],
		[5,3.221,17.88,2.552,4],[5,18.066,19.93,1.577,2],
		[5,14.691,21.946,1.292,3]]
}
var hosted=[]
func artisan(st):
	for d in ADJACENT.get(st.port,[]):
		if _court(st,"ferry_courts",d[0],Vector2(d[1],d[2])*unit,d[3],d[4], "court"):
			hosted.append(d[4])
	if st.port=="port_122":
		# A community hearth, outside the door lanes and the shore exit.
		for row in [[6,15.413,14.548,2.007],[8,11.643,14.364,1.833],[7,11.81,11.923,1.789]]:
			var id:int=row[0]
			var fire_tex=Art.atlas("road_tule",id,st.artwork.RECT.data.tule)
			var area=_shape(fire_tex,Vector2(row[1],row[2])*unit,row[3]*unit)
			if not _accept(st,area,-1,"yard"):continue
			reserves.append(area.grow(.858))
			items.append({"tex":fire_tex,"box":area,"kind":"hearth","id":id,"owner":-1})
			if id==6:
				var tongue=area.get_center()
				st.surface.set_shader_parameter("hearth",tongue/unit)
				st.lamps.pool(tongue,Vector2(29.,35.),.338,.6)
				st.lamps.pool(tongue+Vector2(1.,14.),Vector2(159.,122.),.296)
				st.lamps.pool(tongue+Vector2(-1.,10.),Vector2(55.,38.),.093)
				st.lamps.hearth=tongue
	if st.port=="basra":hosted.assign([0,1,2,3,4,6,10,11])
	if st.port=="nagasaki":
		hosted.assign([0,1,2,3,4,6,8,9])
		for pick in [[6,8.315,15.88,1.95,0],[7,14.757,16.036,1.532,0],
					[8,22.754,16.06,1.942,2],[8,10.16,8.832,1.796,6],[7,14.468,8.896,1.19,6],
					[6,28.094,5.113,2.502,1],[8,29.899,16.03,1.559,4],[6,2.81,8.954,2.269,9]]:
			_court(st,"ferry_gardens",pick[0],Vector2(pick[1],pick[2])*unit,pick[3],pick[4])
	for d in SHOPS.get(st.port,[]):
		var foot=Vector2(d[1],d[2])*unit
		if add(st,d[0],foot,float(d[3]),"goods",d[4]):hosted.append(d[4])
	for d in LANDINGS.get(st.port,[]):
		add(st,d[0],Vector2(d[1],d[2])*unit,float(d[3]),"deck")
	for d in PLANTING.get(st.port,[]):
		add(st,d[0],Vector2(d[1],d[2])*unit,float(d[3]),"yard")
var items=[]
var reserves=[]
var clearance=[]
var badges=[]
var unit=32.
var family=""
var edges=[]
var shingle:Array=[]
var arid=false
static func get_art(key:String,index:int)->Texture2D:
	return Art.atlas(key,index,Atlas.data[key])
func _shape(tex:Texture2D,p:Vector2,width:float)->Rect2:
	var size=Vector2(width,width*tex.get_height()/float(tex.get_width()))
	return Rect2(p-Vector2(width*.5,size.y),size)
func _accept(st,rect:Rect2,skip:int,mode:String)->bool:
	if rect.position.x<.04*unit or rect.position.y<0. or rect.end.x>31.96*unit or rect.end.y>32.*unit:return false
	for entry in clearance:
		if rect.intersects(entry):return false
	for post in badges:
		if rect.intersects(post):return false
	for box in reserves:
		if rect.intersects(box):return false
	for h in st.designs:
		if h.slot==skip:continue
		for part in h.parts:
			if part.dest.grow(1.).intersects(rect):return false
	var root=Vector2(rect.get_center().x,rect.end.y-1.)
	var solid=mode=="goods" or mode=="deck" or mode=="front"
	if solid:
		for t in st.trees:
			if t[1].grow(-.12*minf(t[1].size.x,t[1].size.y)).intersects(rect):return false
	var footing=root/unit
	for side in [-.385,.0,.385]:
		var pos=footing+Vector2(side*rect.size.x/unit,0.)
		var k=st._bank_id(floori(pos.x),floori(pos.y))
		if k<0 or k in [0x40,0x41,0x45,0x46,0x47,0x4a,0x4b,0x48,0x49]:return false
		if mode=="deck":
			if k<0x38 or k>=0x3e:return false
			continue
		if k>=0x38 and k<0x3e:return false
		if (k>=0x1b and k<=0x1f) or (k>=0x89 and k<=0x8b):return false
		if mode=="yard" and not st._on_land(pos*unit):return false
	return true
func add(st,n:int,foot:Vector2,w:float,kind:String,belongs:int=-1)->bool:
	var tex=get_art("tide_pile",n-16) if n>=16 else get_art("port_bazaar" if kind in ["goods","deck"] else "coastal_garden",n)
	var r=_shape(tex,foot,w*unit)
	if not _accept(st,r,belongs,kind):return false
	reserves.append(r.grow(.061*unit))
	items.append({"tex":tex,"box":r,"kind":kind,"id":n,"owner":belongs})
	return true
func _court(st,palette:String,id:int,p:Vector2,width:float,owner:int,mode:String="yard")->bool:
	var t=st.harbour.piece(palette,id)
	var r=_shape(t,p,width*unit)
	if not _accept(st,r,owner,mode):return false
	reserves.append(r.grow(1.4))
	items.append({"tex":t,"box":r,"kind":"terrace","id":id,"owner":owner,"page":palette})
	if palette=="ferry_courts" and id==6:
		for node in [Vector2(.379,.362),Vector2(.671,.521)]:
			var center=r.position+node*r.size
			st.lamps.pool(center,Vector2(17.,21.),.429,.6)
		st.lamps.pool(p,Vector2(43.,37.),.185)
	if palette=="ferry_gardens" and id==7:
		var wick=r.position+r.size*Vector2(.626,.362)
		st.lamps.pool(wick,Vector2(23.,23.),.637,.6)
		st.lamps.pool(p,Vector2(34.,26.),.248)
	return true
func _dress(st,b):
	var i:int=b.slot
	var dog=absi((i+421)*113+int(st.seed_value)*89)
	var which=TABLE[family][i%12]
	var plants=GARDEN[family]
	var n=plants[dog%plants.size()]
	# Keep doors, badges and roof returns visible. Raised houses keep
	# their open undercroft, with cargo instead on the landing.
	if b.has("timber") or b.has("castle") or not b.platform.is_empty() or st.port=="nagasaki":return
	var base=b.y
	var left=b.lot.position.x
	var right=b.lot.end.x
	var sign_left=st.sign_rect(b,false).get_center().x<b.gate
	var side=1. if sign_left else -1.
	var free_edge=right if sign_left else left
	var other=left if sign_left else right
	var focus=i in [0,2,3,4,6]
	var w=1.093+float(dog%5)*.065
	if which in [4,14,2,9]:w+=.38
	if which==4:w=2.42
	if which==10:w=1.31
	var goods_ok=i in hosted
	if not goods_ok and i in [0,1,4,6,9] and dog%6!=2 and not SHOPS.has(st.port):
		var m=-1
		match family:
			"ming","joseon","ryukyu","japan":m=6 if i==6 or i==9 else 8
			"gulf","ottoman","maghreb":m=[1,0,2][posmod(dog,3)]
			"iberia","adriatic","aegean":m=2 if i==4 else (3 if i==1 else 5)
			"channel":m=4 if i==0 else (5 if i==6 or i==9 else 3)
			"hanse","nordic":m=4 if i==0 else 5
			"swahili","india":m=0 if i==0 else -1
		if m>=0:
			var width=2.136 if m in [0,1,2,3,8] else 1.795
			for edge in [free_edge+side*unit*.633,other-side*unit*.795]:
				if _court(st,"ferry_courts",m,Vector2(edge,base+.34),width,i,"front"):
					goods_ok=true
					break
	# Deliberately set wares half a pace off the main doorway. Low racks
	# tuck into the gable end. Long rugs and nets need a little more room.
	if not goods_ok and (focus or dog%3==0 or family=="california"):
		for pos in ([.76,.56,.35] if which in [4,14,2,10] else [.21,.41,-.09,.69]):
			var foot=Vector2(free_edge+pos*side*unit,base-1.)
			if add(st,which,foot,w,"goods",i):
				goods_ok=true
				break
		if not goods_ok and focus:
			for dir0 in [side,-side]:
				var x=right if dir0>0 else left
				if add(st,which,Vector2(x+.52*dir0*unit,base-.08*unit),w*.803,"goods",i):
					goods_ok=true
					break
	var sides=[-side] if goods_ok else [side,-side]
	for hand in sides:
		if goods_ok and dog%5==1:continue
		var x=right if hand>0 else left
		var pick=n
		if i==10 and family not in ["gulf","maghreb","westafrica","california","swahili"]:pick=9
		if pick in [4,5,8] and (dog%3>0 or goods_ok):pick=plants[(dog+1)%plants.size()]
		for slot in [0,1]:
			var wide=(1.17+.22*slot+.074*(dog%4)) if pick not in [4,5,8] else 1.814
			var root=Vector2(x+hand*unit*(.60+slot*.235),base-(.104+.388*slot)*unit)
			if add(st,pick,root,wide,"yard",i):break
# Pilings (against water), a stone coping and small broken clumps of dune
# grass (against land). Every entrance and every crosswalk has a clear cut.
func _waterfront(st):
	var choices=DOCK[family]
	var seed0=int(st.seed_value)
	var cargo=seed0
	var prior=-1
	for y in 32:
		for x in 32:
			if not st._pier(x,y):continue
			var directions=[Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN]
			for step in directions:
				var other=Vector2i(x,y)+step
				var k=st._bank_id(other.x,other.y)
				if k<0 or st._timbers(other.x,other.y):continue
				var water=k in [0x45,0x46,0x47,0x4a,0x4b]
				var south=step.y>0
				var at=Vector2(x+.5,y+.5)+Vector2(step)*.5
				var value=absi(x*497+y*883+seed0*311+step.x*17)
				var ornamental=absi((x*97+y*353+seed0*263)*7919+x*x*53+y*y*23)
				var road=k in [0x1b,0x1c,0x1d,0x1e,0x1f,0x89,0x8a,0x8b]
				var segment={"at":at*unit,"step":Vector2(step),"water":water,"walk":road,"seq":value}
				if not south or not water:edges.append(segment)
				if road:continue
				# Keep single boardwalks clear. Only a broad landing can
				# carry a crate, and never at the head of a footbridge.
				var inner=Vector2i(x,y)-step
				var span=st._pier(inner.x,inner.y)
				if span and not water and value%4==0 and not LANDINGS.has(st.port):
					var aisle=false
					for n in [-1,0,1]:
						var gap=other+Vector2i(-step.y,step.x)*n
						var v=st._bank_id(gap.x,gap.y)
						if v in [0x40,0x41,0x1b,0x1c,0x1d,0x1e,0x1f,0x89,0x8a,0x8b]:aisle=true
					if not aisle:
						var pick=(ornamental/67+cargo)%choices.size()
						var m=choices[pick]
						cargo+=1
						if family=="japan":m=[27,2,3,24,26,1][(x+y+int(x/3.))%6]
						elif family!="california" and ornamental%5==1:m=[24,25,26][(ornamental/7)%3]
						if m==prior:m=choices[(pick+1)%choices.size()]
						if m==prior:m=choices[(pick+2)%choices.size()]
						var origin=Vector2(x+.5,y+.76)
						for w in [1.36+.121*((ornamental/333)%5),1.048]:
							if add(st,m,origin*unit,w,"deck"):
								prior=m
								break
						if prior==m:continue
				if water or value%7 in [1,6]:continue
				var offset=Vector2(step)*(.22 if step.x==0 else .34)
				var root=(at+offset+Vector2(0,.086))*unit
				var kind=2 if arid else 10
				if value%5 in [0,2,3]:kind=13 if arid else 12
				if value%17==4:kind=14
				add(st,kind,root,.68+.106*(value%6),"bank")
func _woodland(st):
	# Loose little mixed drifts, concentrated in empty margins and at the
	# foot of larger trees. Never put a trunk or stock inside the path.
	var greens=GARDEN[family]
	var seed0=int(st.seed_value)
	for tree in st.trees:
		var root=tree[2]
		var key=abs(int(root.x+root.y*17.+seed0*83))
		if key%4==1:continue
		var side=1. if key%2==1 else -1.
		var n=greens[key%greens.size()]
		if n in [4,5,8]:n=2 if arid else 10
		add(st,n,root+Vector2(side*tree[1].size.x*.274,.141*unit),.85+.103*(key%8),"yard")
	for i in 72:
		var r=absi((i+27+seed0)*15485863+(seed0*541+23)*i*i)
		var x=1.21+fposmod(r*.000036543,29.5)
		var y=1.16+fposmod(r*.000159381,29.4)
		if i>26 and x>2.9 and x<29.1 and y>3.26:continue
		var idx=greens[(r/7)%greens.size()]
		if idx in [4,5,8]:continue
		if family=="gulf" and idx==7 and i%2==0:idx=6
		var width=.723+.091*(r%8)
		if x<3. or x>29. or y<3.3:width*=1.36
		var root=Vector2(x,y)*unit
		var near=false
		for tree in st.trees:
			if tree[2].distance_to(root)<unit*.891:near=true
		if near:continue
		if add(st,idx,root,width,"yard") and i%3==1:
			var m=2 if arid else 10
			add(st,m,root+Vector2(width*.86,.219)*unit,width*.539,"yard")
func arrange(st):
	unit=st.unit
	family=st.district
	arid=family in ["maghreb","gulf","california","westafrica"]
	for gate in st.gates:
		clearance.append(Rect2(gate-Vector2(.728,1.671)*unit,Vector2(1.456,2.756)*unit))
	# Leave the original shop frontage clear when re-hanging a sign.
	# Otherwise each move seeds a new shrub in the gap or flips the stall.
	for b in st.designs:
		var frontage=st.sign_rect(b,false)
		var panel=st.sign_rect(b)
		badges.append(frontage.grow(2.))
		if panel!=frontage:badges.append(panel.grow(2.))
	if family=="california":
		badges.append(st.shore_rect().grow(2.))
		for a in [[12,5,3],[18,6,4],[17,13,3],[10,18,3],[23,17,3]]:
			reserves.append(Rect2(a[0]*unit,(a[1]-.5)*unit,a[2]*unit,3.5*unit))
	artisan(st)
	for b in st.designs:_dress(st,b)
	_waterfront(st)
	_collect_shingle(st)
	_woodland(st)
	items.sort_custom(func(a,b):return a.box.end.y<b.box.end.y)
func revetments(st,c:Node2D):
	var earth_color=Color(.319,.212,.129,.77)
	var shade=Color(.033,.094,.143,.608)
	var light=Color(.949,.803,.625,.6)
	for side in edges:
		var a=side.at
		var norm=side.step
		var delta=norm.orthogonal()
		var start=a-delta*unit*.521
		var end=a+delta*unit*.521
		var n=side.seq
		if side.water:
			if norm.x!=0. and st.harbour.side_joins.has(Vector3i(floori(a.x/unit-norm.x*.5),floori(a.y/unit),roundi(norm.x))):continue
			c.draw_line(start+norm*1.56,end+norm*1.56,shade,.18*unit,true)
			c.draw_line(start,end,earth_color,.122*unit,true)
			c.draw_line(start-norm*1.34,end-norm*1.34,light,.046*unit,true)
			if n%3==0:
				var post=Art.atlas("quay_returns",12 if n%2==0 else 13,st.HERBARIUM.data.quay_returns)
				var foot=a+Vector2(0.,unit*.18)-norm*.063*unit
				c.draw_texture_rect(post,_shape(post,foot,.397*unit),false)
			continue
		if side.walk:continue
		c.draw_line(start,end,Color(.262,.191,.118,.356),unit*.098,true)
		c.draw_line(start,end,light,unit*.037,true)

	for stone in shingle:
		var dest:Rect2=stone[1]
		c.draw_texture_rect(stone[0],Rect2(dest.position+Vector2(1.,2.),dest.size),false,Color(.021,.073,.128,.49))
		c.draw_texture_rect(stone[0],dest,false)

func _collect_shingle(st):
	shingle.clear()
	# A broken sill ties the aprons into both shores. The shingle is
	# painted over water, below the walking surface. Never bridge two tiles
	# of a navigable inlet or place a rock at a bridge abutment.
	for y in 32:
		for x in 32:
			if st._bank_id(x,y) not in [0x45,0x46,0x47,0x4a,0x4b]:continue
			if st._bridge(x,y-1) or st._bridge(x-1,y) or st._bridge(x+1,y) or st._bridge(x,y+1):continue
			var value=absi(97*x+193*y+int(st.seed_value)*89)
			var deck=st._pier(x,y-1)
			var west=st._pier(x-1,y)
			var east=st._pier(x+1,y)
			var corner=deck and (not st._pier(x-1,y-1) or not st._pier(x+1,y-1))
			var where=Vector2(x+.5,y+.635)
			var hill=st._bank_id(x,y-1)
			var from_beach=hill>=0 and not deck and hill not in [0x40,0x41,0x45,0x46,0x47,0x4a,0x4b]
			var side=(west or east) and (x>0 and x<31)
			# A diagonal beach has constant x+y. Using that linear sum for
			# placement, width AND type used to stamp the same stone on each
			# step. Hash by coordinate without consuming the gameplay RNG.
			var salt=hash(Vector3i(x,y,int(st.seed_value)))
			var natural=from_beach and not side
			var rolled=natural and (salt&255)<77
			if not (corner or (side and value%4==0) or rolled):continue
			if not (from_beach or corner) and side:
				where.x=x+.5+(.493 if east else -.493)
			var type=15 if arid or value%3==0 else 14
			var width=unit*(1.54+.177*(value%5)) if corner else unit*(.87+.218*(value%4))
			if natural:
				type=15 if arid or (salt&256)!=0 else 14
				width=unit*(.62+.73*float((salt>>9)&255)/255.)
				where.x+=float((salt>>17)&127)/424.-.15
				# Keep each group's landward edge on the sand, even on a
				# diagonal where the water mask crosses the tile obliquely.
				var curve=int(st._bank_id(x-1,y-1) in [0x45,0x46,0x47,0x4a,0x4b])-int(st._bank_id(x+1,y-1) in [0x45,0x46,0x47,0x4a,0x4b])
				where.y=y+.193*width/unit+.014+(where.x-x-.5)*curve*.63-.128*absi(curve)
				where.x=clampf(where.x,width*.5/unit,32.-width*.5/unit)
			elif from_beach:where.y-=.262
			if corner:where.y+=.098
			var piece=get_art("tide_pile",type)
			var dest=_shape(piece,where*unit,width)
			var free=true
			for aperture in clearance:
				if aperture.intersects(dest):free=false
			for sign in badges:
				if sign.intersects(dest):free=false
			if natural and free:
				# Avoid an apparent staircase of identical silhouettes. Stay
				# well away from the water space reserved for small boats.
				for other in shingle:
					if other[1].get_center().distance_squared_to(dest.get_center())<5.29*unit*unit:
						free=false
						break
			if free:shingle.append([piece,dest])
