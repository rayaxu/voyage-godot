extends RefCounted
## A shore is described by the actual unbroken runs of deck above open
## water. No rectangle extends the walkable timber or supplies navigation.
const Atlas=preload("res://hd/estuary.json")
const Art=preload("res://hd/bank.gd")
const Rock=preload("res://hd/moorings.gdshader")
const WATER=[0x45,0x46,0x47,0x4a,0x4b]
const FIRST={
	# End in cells from the west edge, motif, thickness. No mirrored half.
	"nagasaki:0":[[4.8,4,1.30],[9.4,0,1.57],[13.1,1,1.17],[17.6,3,1.52],[23.9,2,1.46],[27.6,5,1.21],[32.,6,1.17]],
	"bordeaux:2":[[4.,4,1.11]],
	"bordeaux:6":[[4.,1,1.20]],
	"bordeaux:10":[[3.2,3,1.046],[8.34,2,1.39],[12.,5,1.18]],
	"bordeaux:22":[[4.,2,1.22]],
	"bordeaux:26":[[3.74,5,1.16],[6.,6,.89]],
	"basra:21":[[4.,0,1.396]],
	"port_122:9":[[3.1,2,1.07],[5.93,5,.99],[8.,6,.729]]
}
const NATURE=[.477,.363,.499,.567,.39,.562,.339,.52]
var unit=32.
var strips:={}
var boats:=[]
var gear:=[]
var slipways:=[]
var lamps:=[]
var skiff:Node2D
var silt=[]
static func piece(page:String,index:int)->Texture2D:
	return Art.atlas(page,index,Atlas.data[page])
func _frame(tex:Texture2D,foot:Vector2,width:float)->Rect2:
	var h=width*tex.get_height()/float(tex.get_width())
	return Rect2(foot-Vector2(width*.5,h),Vector2(width,h))

func _safe(st,area:Rect2)->bool:
	if not Rect2(Vector2.ZERO,st.board_size).encloses(area):return false
	for box in st.stock.clearance:
		if box.intersects(area):return false
	for b in st.stock.badges:
		if b.intersects(area):return false
	for b in st.sites:
		if b.intersects(area):return false
	for it in st.stock.items:
		if it.box.grow(-2.).intersects(area):return false
	for other in gear+boats:
		if other.area.grow(2.6).intersects(area):return false
	return true
func _furnish(st,id:int,px:float,py:float,w:float,normal=Vector2.DOWN)->bool:
	var tex=piece("ferry_boats",id)
	var foot=Vector2(px,py)*unit
	var box=_frame(tex,foot,w*unit)
	if not _safe(st,box):return false
	gear.append({"id":id,"tex":tex,"area":box,"normal":normal})
	if id==5:
		var centre=box.position+box.size*Vector2(.712,.216)
		var wet=foot+normal*4.6
		lamps.append(centre)
		st.lamps.on_pier(centre,foot-Vector2(0.,12.),wet,normal.y!=0.)
	return true

func _launch(st,id:int,px:float,py:float,w:float,angle:float,cleat:Vector2)->bool:
	var tex=piece("ferry_boats",id)
	var box=_frame(tex,Vector2(px,py)*unit,w*unit)
	if not _safe(st,box.grow(2.)):return false
	# A mast may project above the water, the hull may not sit on a
	# navigable inlet, a beach or the head of a pier.
	var centre=box.get_center()
	var twist=Transform2D(angle,centre)
	var corners=_guard_water(st,box,angle,id==1)
	if corners.is_empty():return false
	var side=1. if cleat.x*unit>centre.x else -1.
	var ring=Vector2(side*.423,-.152 if id!=1 else .138)
	var hook=twist*(box.size*ring)
	boats.append({"id":id,"tex":tex,"area":box,"angle":angle,"cleat":cleat*unit,"hook":hook,"corners":corners})
	return true

# Returning to a vertical shore needs a view over the stern. Turning a
# broadside hull by 90 degrees also turns the visible side and the shadow.
const LOWER={
	"japan":0,"joseon":5,"ming":5,"ryukyu":0,"malay":3,
	"westafrica":4,"swahili":2,"india":3,"caribbean":4,
	"gulf":2,"maghreb":2,"ottoman":2
}
func _guard_water(st,box:Rect2,angle:float,mast:bool)->PackedVector2Array:
	var test=Transform2D(angle,box.get_center())
	var sweep=PackedVector2Array()
	# Check against every intersecting tile with a margin for the animated
	# waterline. A triangular sail can overhang the waves, not a building.
	var half=box.size*.5
	var min_y=(.076 if mast else -.87)*half.y
	for offset in [Vector2(-.94*half.x,min_y),Vector2(.94*half.x,min_y),
		Vector2(.94*half.x,half.y*.925),Vector2(-.94*half.x,half.y*.925)]:
		sweep.append(test*offset)
	var ext=Rect2(sweep[0],Vector2.ZERO)
	for p in sweep:ext=ext.expand(p)
	for j in range(floori(ext.position.y/unit),floori(ext.end.y/unit)+1):
		for i in range(floori(ext.position.x/unit),floori(ext.end.x/unit)+1):
			if st._bank_id(i,j) in WATER:continue
			var corner=Vector2(i,j)*unit
			var shape=PackedVector2Array([corner,corner+Vector2(unit,0.),corner+Vector2.ONE*unit,corner+Vector2(0.,unit)])
			if not Geometry2D.intersect_polygons(sweep,shape).is_empty():return PackedVector2Array()
	return sweep

func _along(st,edge:Vector2,side:int,type:int,len0:float,tilt:float,jetty:bool)->bool:
	var tex=piece("ferry_lighters",type)
	var hh=len0*unit
	var width=hh*tex.get_width()/float(tex.get_height())
	var soft=.358*unit if jetty else .648*unit
	var mid=edge+Vector2((width*.5+soft)*side,0.)
	var ang=tilt*side
	var box=Rect2(mid-Vector2(.5*width,.5*hh),Vector2(width,hh))
	if not _safe(st,box.grow(2.11)):return false
	var safe=_guard_water(st,box,ang,false)
	if safe.is_empty():return false
	var cleat=edge+Vector2(-side*.065*unit,-.228*hh)
	var land=Vector2i((cleat/unit).floor())
	if not st._timbers(land.x,land.y):return false
	var pick=Transform2D(ang,mid)
	var hitch=pick*Vector2((-side*.361-.165*(1. if type==3 else .0))*width,-hh*.181)
	var id=10+type
	var good_marker=false
	if not jetty and lamps.is_empty():
		good_marker=_furnish(st,5,cleat.x/unit,cleat.y/unit+.143,.579,Vector2(side,0.))
	if not good_marker:
		_furnish(st,8,cleat.x/unit,cleat.y/unit+.105,.31 if jetty else .392,Vector2(side,0.))
	boats.append({"id":id,"tex":tex,"area":box,"angle":ang,"cleat":cleat,"hook":hitch,"corners":safe})
	return true

func _side_launch(st):
	var sites=[]
	for side in [1,-1]:
		for x in 32:
			var top=-1
			for y in 33:
				if st._timbers(x,y) and st._bank_id(x+side,y) in WATER:
					if top<0:top=y
					continue
				if top>=0 and y-top>=2:
					var type=int(LOWER.get(st.district,1))
					var length=y-top
					var narrow=st._bridge(x,(y+top)/2)
					var tilt=.019+.035*absf(sin(.403*st.seed_value+.99*top))
					var tie_x=x+maxi(0,side)
					var score=mini(length,10)*.9-absf(.5*(y+top)-16.)*.09
					if narrow:score+=.64
					if type==3 and side>0:score+=.63
					sites.append([score,tie_x,top,length,side,type,tilt,narrow])
				top=-1
	sites.sort_custom(func(a,b):return a[0]>b[0])
	for landing in sites:
		var span=landing[3]
		var kind=landing[5]
		var length=clampf(span*.713,2.45,3.763)
		for size0 in [length,maxf(length*.743,2.21)]:
			for portion in [.475,.646,.343,.831,.189]:
				var align=Vector2(landing[1],landing[2]+span*portion)*unit
				if _along(st,align,landing[4],kind,size0,landing[6],landing[7]):return

func _install_special(st):
	match st.port:
		"nagasaki":
			_furnish(st,3,11.64,23.91,2.47)
			_furnish(st,5,4.72,24.43,.817)
			_furnish(st,5,21.73,24.54,.755)
			_furnish(st,8,18.,24.41,.531)
			_furnish(st,8,27.83,24.49,.686)
			_launch(st,0,8.875,26.02,3.63,-.101,Vector2(10.74,24.13))
			_launch(st,2,24.24,25.97,2.615,.148,Vector2(21.8,24.17))
		"bordeaux":
			_furnish(st,4,7.969,25.78,2.245)
			_furnish(st,6,23.854,25.573,2.284)
			_furnish(st,5,5.46,25.27,.745)
			_furnish(st,5,21.39,25.41,.713)
			_furnish(st,8,16.997,25.59,.504)
			_launch(st,2,25.58,27.979,3.089,-.121,Vector2(24.74,26.21))
		"basra":
			_furnish(st,5,24.03,10.33,.873,Vector2.RIGHT)
			_furnish(st,5,25.05,20.117,.821,Vector2.RIGHT)
			_furnish(st,8,24.075,15.741,.52,Vector2.RIGHT)
			_launch(st,1,26.862,13.24,3.932,.028,Vector2(24.,10.1))
		"port_122":
			_furnish(st,8,16.63,29.43,.571)
			_launch(st,7,15.17,30.98,3.37,-.161,Vector2(16.615,29.16))
			silt.append([piece("ferry_quays",7),Rect2(7.671*unit,25.496*unit,1.709*unit,.734*unit)])

func _scheme(st,x:int,y:int,n:int,series:int)->Array:
	var id=st.port+":"+str(x)
	if FIRST.has(id):
		var spec=FIRST[id]
		if absf(float(spec[-1][0])-float(n))<.01:return spec
	var timber=st.HARBOR_PAINT[st.district].z>1.5
	var choice=[2,5,2,3,0,4,3,6] if timber else [4,1,0,1,4,3,1,6]
	var seed0=int(st.seed_value)*97+863*x+y*31+series*11
	var length=float(n)
	var m=maxi(1,roundi(length/4.64))
	var groups=[]
	var last_piece=-1
	var prior=.0
	var steps=false
	for i in m:
		var type=choice[(i+seed0)%choice.size()]
		if n<=3:type=2 if timber else 1
		if type==6 and (i<m-1 or n<5):type=2 if timber else 4
		if type==0 and steps:type=1
		if type==last_piece:type=3 if timber else 1
		if type==0:steps=true
		var end=(i+1.)*length/m
		if i<m-1:end+=.51*sin(.62*seed0+1.115*i)
		var thick=clampf((end-prior)*.298,.767,1.411)
		if type==0:thick*=1.139
		groups.append([end,type,thick])
		prior=end
		last_piece=type
	return groups
# Side landings use true north/south paving, not a rotated front wall.
var banks=[]
var side_joins={}
func _border(st,post:int,top:int,bottom:int,direction:int):
	var pier=post+maxi(0,direction)
	var rise=float(bottom-top)
	var east=direction>0
	var stone=st.HARBOR_PAINT[st.district].z<1.5
	var courses=[]
	var r=posmod(st.seed_value+top+post*7,3)
	if st.port=="basra" and east:
		if post==23 and top==7 and bottom==17:courses=[[10.18,1,1.19],[14.91,0,1.361],[17.,1,.868]]
		if post==24 and top==17 and bottom==23:courses=[[19.835,2,1.096],[23.,1,1.11]]
	if courses.is_empty():
		var count=maxi(1,roundi(rise/4.689))
		for i in count:
			var t=top+(i+1.)*rise/count
			var style=[1,0,2][(r+i)%3] if stone else [3,1,3,2][(r+i)%4]
			if t<bottom:t+=.295*sin(i+post+top)
			if style==0 and rise<3.72:style=2
			courses.append([t,style,clampf(rise/(count*4.24),.658,1.229)])
	for y in range(top,bottom):side_joins[Vector3i(post,y,direction)]=true
	var previous=float(top)
	for course in courses:
		var span=course[0]-previous
		var wide=unit*course[2]
		var p=Vector2(pier*unit,(previous-.028)*unit)
		var area=Rect2(-.586*wide,0.,wide,span*unit+1.38)
		banks.append([p,direction,piece("ferry_landing",course[1]),area,course[1]])
		previous=course[0]
func _inlets(st):
	for dx in [-1,1]:
		for x in 32:
			var high=-1
			for y in 33:
				if st._pier(x,y) and st._bank_id(x+dx,y) in WATER:
					if high==-1:high=y
					continue
				if high!=-1 and y-high>=3:_border(st,x,high,y,dx)
				high=-1
func draw_inlets(c):
	for landing in banks:
		var area:Rect2=landing[3]
		c.draw_set_transform(landing[0],0.,Vector2(landing[1],1.))
		c.draw_texture_rect(landing[2],Rect2(area.position+Vector2(3.31,1.1),area.size),false,Color(.041,.133,.155,.691))
		c.draw_texture_rect(landing[2],area,false,Color(.961,.951,.977))
	c.draw_set_transform_matrix(Transform2D.IDENTITY)
func fit(st):
	unit=st.unit
	_inlets(st)
	var reaches=[]
	for y in 31:
		var x=0
		while x<32:
			if not st._pier(x,y) or st._bank_id(x,y+1) not in WATER:
				x+=1
				continue
			var start=x
			while x<32 and st._pier(x,y) and st._bank_id(x,y+1) in WATER:x+=1
			if x-start<3:continue
			var dims=Vector3i(start,y+1,x-start)
			strips[dims]=_scheme(st,start,y+1,x-start,strips.size())
			reaches.append(dims)
	_install_special(st)
	if st.port in ["basra","bordeaux","port_122","nagasaki"]:return
	reaches.sort_custom(func(a,b):return a.z>b.z)
	var hull=0 if st.district in ["japan","ming","joseon","ryukyu","malay"] else 2
	if st.region in ["gulf","swahili","ottoman","maghreb","india"]:hull=1
	if st.region in ["caribbean","westafrica"]:hull=7
	for span in reaches:
		var y=span.y
		var desired=span.x+.297*span.z
		var b=span.x+span.z-.611
		if lamps.is_empty() and span.z>=4:
			for u in [b,span.x+.525,span.x+span.z*.608]:
				if _furnish(st,5,u,y+.368,.674):break
		if boats.is_empty() and y<=29 and span.z>=4:
			var width=3.04 if hull!=1 else 3.36
			for u in [clampf(desired,span.x+1.68,b-1.34),span.x+span.z-1.81,span.x+.543*span.z]:
				var gap=[2.15,2.819,2.237,0.,0.,0.,0.,1.786][hull]
				if _launch(st,hull,u,y+gap,width,.108*sin(st.seed_value*1.539),Vector2(u-.998,y+.185)):break
		if lamps.size()>0 and not boats.is_empty():break
	if boats.is_empty():_side_launch(st)

func prepare(stage:Node2D):
	if boats.is_empty():return
	skiff=Node2D.new()
	skiff.name="Tenders"
	stage.add_child(skiff)
	skiff.material=ShaderMaterial.new()
	skiff.material.shader=Rock
	skiff.draw.connect(_rocking)

func _rocking():
	for boat in boats:
		var c:Rect2=boat.area
		var dims=c.size
		var region=Rect2(-dims*.5,dims)
		skiff.draw_set_transform(c.get_center(),boat.angle)
		skiff.draw_texture_rect(boat.tex,Rect2(region.position+Vector2(.7,3.6),dims),false,Color(.08,.166,.241,.786))
		skiff.draw_texture_rect(boat.tex,region,false)
	skiff.draw_set_transform_matrix(Transform2D.IDENTITY)

func in_water(st,c):
	for s in silt:c.draw_texture_rect(s[0],s[1],false)
	for boat in boats:
		var r:Rect2=boat.area
		var foam=Art.atlas("quay_returns",8+boat.id%4,st.HERBARIUM.data.quay_returns)
		c.draw_set_transform(r.get_center(),boat.angle)
		if boat.id>=10:
			c.draw_texture_rect(foam,Rect2(Vector2(-.615*r.size.x,r.size.y*.396),Vector2(r.size.x*1.214,10.3)),false,Color(.67,.935,.978,.704))
		else:
			c.draw_texture_rect(foam,Rect2(Vector2(-.459*r.size.x,r.size.y*.29),Vector2(r.size.x*.917,12.4)),false,Color(.67,.936,.991,.72))
		c.draw_set_transform_matrix(Transform2D.IDENTITY)
		var from:Vector2=boat.cleat
		var to:Vector2=boat.hook
		var points=PackedVector2Array()
		for i in 11:
			var t=i*.1
			points.append(from.lerp(to,t)+Vector2(1.51 if from.x<to.x else -1.51,4.6)*sin(t*PI))
		c.draw_polyline(points,Color(.127,.084,.054,.87),2.41,true)
		c.draw_polyline(points,Color(.876,.743,.453,.94),1.082,true)
func draw_section(st,x:int,y:int,n:int)->bool:
	var id=Vector3i(x,y,n)
	if not strips.has(id):return false
	var c=st.background
	var w=.0
	var m=0
	for spec in strips[id]:
		var tex=piece("ferry_quays",spec[1])
		var h=unit*spec[2]
		var start=(w+x)*unit
		var overlap=1.12 if w==0. else 3.46
		var len0=(spec[0]-w)*unit
		var box=Rect2(start-overlap,y*unit-h*NATURE[spec[1]],len0+overlap+1.62,h)
		var bottom=Vector2(start,box.end.y-2.)
		c.draw_texture_rect(tex,Rect2(box.position+Vector2(.33,4.58),box.size),false,Color(.042,.138,.182,.739))
		c.draw_texture_rect(tex,box,false,Color(.923,.946,.982))
		var foam=Art.atlas("quay_returns",8+(m+x+y)%4,st.HERBARIUM.data.quay_returns)
		c.draw_texture_rect(foam,Rect2(bottom-Vector2(2.,2.),Vector2(len0+4.,unit*.318)),false,Color(.721,.903,.968,.549))
		w=spec[0]
		m+=1
	return true
