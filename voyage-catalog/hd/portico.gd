extends RefCounted
## Coordinates of the painted pieces are derived from the MD entrance and
## the exact bounds of that lot. The navigation grid remains the host's.
const Art=preload("res://hd/bank.gd")
const RECT=preload("res://hd/quays.json")
const LIST=preload("res://hd/streets.json")
const HALLS=preload("res://hd/transepts.json")
# Four window panes and a pair of lanterns. Keep in sync with quay_brush.
const LIGHTS_PER_FACADE:=6
const Paint=preload("res://hd/quay_brush.gdshader")
var unit=32.
var book:={}
var plan:={}
var region:String
var map:String
var port_data:Dictionary
var period:int=-1
var city_id:int
var bounds:Array
var piece_cache:={}
var notes:Array

func _init(i:Dictionary,port:String,area:String,step:float,log:Array):
	unit=step
	port_data=i
	region=area
	map=port
	city_id=i.id
	notes=log
	plan=LIST.data.get(port,{})
func _brush(name:String, shared:Texture2D=null, strips:Array=[])->ShaderMaterial:
	if book.has(name):return book[name]
	var mat=ShaderMaterial.new()
	mat.shader=Paint
	var atlas=shared if shared!=null else Art.load_sheet("road_"+name)
	var dims=Vector2(atlas.get_size())
	var frames=PackedVector4Array()
	var lamps=PackedVector4Array()
	frames.resize(12)
	lamps.resize(12 * LIGHTS_PER_FACADE)
	var any=false
	var i=0
	for item in (strips if not strips.is_empty() else RECT.data[name]):
		frames[i]=Vector4(item[0]/dims.x,item[1]/dims.y,item[2]/dims.x,item[3]/dims.y)
		for j in mini(LIGHTS_PER_FACADE,item[6].size()):
			var p=item[6][j]
			lamps[i*LIGHTS_PER_FACADE+j]=Vector4(p[0],p[1],p[2],p[3])
			any=true
		i+=1
	mat.set_shader_parameter("frames",frames)
	mat.set_shader_parameter("panes",lamps)
	mat.set_shader_parameter("lights",any)
	mat.set_shader_parameter("latitude",float(city_id))
	mat.set_shader_parameter("wood_door",name in ["costa","sunda","bohio","bahia","zanj","tule"])
	mat.set_shader_parameter("paper",region in ["ming","japan","joseon","ryukyu"])
	mat.set_shader_parameter("phase",float(period if period>=0 else 1))
	var ox=sin(float(city_id)*4.27)*.022
	var salinity=cos(float(city_id)*2.38)*.026
	mat.set_shader_parameter("bias",Vector3(.986+ox,1.+salinity,1.027-ox))
	book[name]=mat
	return mat
func set_period(p:int):
	if p==period:return
	period=p
	for mat in book.values():mat.set_shader_parameter("phase",float(p))

func _part(sheet:Array)->Dictionary:
	var id=sheet[0]+"/"+str(sheet[1])
	if not piece_cache.has(id):
		var name:String=sheet[0]
		var index:int=sheet[1]
		var r:Array=RECT.data[name][index]
		var a=Art.load_sheet("road_"+name)
		piece_cache[id]={"name":name,"idx":index,"pivot":Vector2(r[4],r[5]),"texture":a,
			"mat":_brush(name),"rect":Rect2(r[0],r[1],r[2],r[3])}
	return piece_cache[id]

# Every placement is a single, continuous rectangle. No splitting at the door
# or mirroring half a facade. An entrance with a real off-centre pivot uses
# a side storehouse to take up any free, non-walkable space beside the door.
func _fit(item:Dictionary,asset:Array,rect:Rect2,edge:float,elevation:float,role:String)->Dictionary:
	var p:Dictionary=_part(asset).duplicate(false)
	var pivot:Vector2=p.pivot
	if role=="entry":
		rect.position.x=edge-rect.size.x*pivot.x
		rect.position.y=elevation-rect.size.y*pivot.y
		item.area=rect
		item.left=edge-rect.position.x
		item.offset=pivot.x*p.rect.size.x
		item.source=p.rect
		item.texture=p.texture
		item.book=p.name
		item.art=p.idx
		item.roof=maxf(0.,item.line-rect.position.y)
		item.axis=rect.position+rect.size*pivot
	# Prevent punctuation-fine antialiasing outside a painted edge leaving
	# hairlines on a neighbour. Rectangles are kept on the same pixel lattice.
	p.dest=rect
	if p.name=="gates" and p.idx==3:
		# The gap above the east finial contains a detached bright fleck.
		# Omit only that empty patch, keeping the gate's pivot, UV scale,
		# lamp placement and roof-pass clipping identical.
		var whole:Vector2=p.rect.size
		var ratio=rect.size/whole
		p.cells=[]
		for local in [Rect2(0,0,398,65),Rect2(436,0,whole.x-436,65),Rect2(0,65,whole.x,whole.y-65)]:
			p.cells.append([Rect2(rect.position+local.position*ratio,local.size*ratio),Rect2(p.rect.position+local.position,local.size)])
	p.role=role
	p.line=minf(rect.end.y,item.line)
	item.parts.append(p)
	return p

func _side(item:Dictionary,ref:Array,x:float,end:float,depth:float,left:bool,wide:bool):
	var gap=absf(end-x)
	if gap<unit*.31:return
	var front=item.y-minf(.239*unit,.082*depth)
	var h=minf(depth-.06*unit,maxf(gap*1.20,depth*.809))
	var width=maxf(gap+5.,minf(h*.993,gap+.745*unit))
	var r=Rect2(x if left else end-width,front-h,width,h)
	if wide and gap>1.42*unit:r.size.y=minf(depth+1.,width*1.246)
	r.position.y=front-r.size.y
	_fit(item,ref,r,0.,0.,"annex")

# One painted outline with a continuous roof ridge. Vertical knots keep the
# side-wall bases on the rear footprint while the entrance projects south.
# Only plain wall between the central nave and each side window changes width.
func _whole(item:Dictionary,m:Dictionary,b:Array):
	var shape:Array=HALLS.data.sites[map+":"+item.key]
	var west=float(shape[2])*unit+.63
	var east=float(m.get("end",shape[3]))*unit-.63
	var axis:float=item.gate
	var north:float=item.line
	var step:float=item.y
	var block=_part(m.main)
	var uv:Vector2=block.pivot
	var shoulder=north+unit*3.-1.1
	var top=north-minf(north,unit*minf(float(b[4]),float(m.get("crest",.168))))
	var cross:float=m.get("joint",.59)
	var half:float=m.get("throat",.214)
	var a:float=axis-unit*1.464
	var z:float=axis+unit*(2.458 if int(b[2])==4 else 1.464)
	var cx=[Vector2(0.,west)]
	if a-west>unit*.23:
		var u=uv.x-half
		if u>.14:
			# Preserve the proportions of the window, even on a narrow west return.
			var stretch=a-west
			var glass=minf(stretch*.676,unit*.61)
			cx.append(Vector2(u*.40,(west+a-glass)*.5))
			cx.append(Vector2(u*.697,(west+a+glass)*.5))
		cx.append(Vector2(u,a))
	cx.append(Vector2(uv.x,axis))
	if east-z>unit*.23:
		cx.append(Vector2(uv.x+float(m.get("east_half",half)),z))
	cx.append(Vector2(1.,east))
	var cy=[Vector2(0.,top),Vector2(cross,shoulder),Vector2(uv.y,step),Vector2(1.,step+(1.-uv.y)*(step-shoulder)/(uv.y-cross))]
	var region_box=Rect2(west,top,east-west,cy[-1].y-top)
	var p=_fit(item,m.main,region_box,0.,0.,"outline")
	item.area=Rect2(a,top,z-a,step-top)
	item.cross=true
	item.return_y=shoulder
	item.crossbar=Rect2(west,top,east-west,shoulder-top)
	item.book=p.name
	item.art=p.idx
	item.left=axis-a
	item.texture=p.texture
	item.source=p.rect
	item.roof=north-top
	p.cells=[]
	for i in range(cx.size()-1):
		var start:Vector2=cx[i]
		var end:Vector2=cx[i+1]
		for j in range(cy.size()-1):
			var u:Vector2=cy[j]
			var v:Vector2=cy[j+1]
			if end.x-start.x<.00001 or v.x-u.x<.00001:continue
			if end.y<=start.y or v.y<=u.y:
				notes.append("folded facade "+map+":"+item.key)
				continue
			var area=Rect2(start.y,u.y,end.y-start.y,v.y-u.y)
			var src=Rect2(p.rect.position+Vector2(start.x,u.x)*p.rect.size,Vector2(end.x-start.x,v.x-u.x)*p.rect.size)
			if start.x==uv.x and v.x==uv.y:item.axis=area.position+area.size*Vector2(0.,1.)
			p.cells.append([area,src])

# The camera looks down on one level street. The artwork has a different
# ratio of visible roof to wall on each sheet, especially on two-storey
# houses. Add depth only to roof planes; keep the sill and jambs registered.
# Y knots are the eaves measured on the original, uncropped regional sheets.
const EAVES={
	"dejima":[.308,.322,.289,.421],"hirado":[.437,.255,.426,.421],
	"japan":[.408],"sakai":[.397],"ming":[.384,.415,.414,.416,.418,.418,.425,.422,.422],
	"minjiang":[.381],"haedong":[.415],"joseon":[.411],
	"shatt":[.392,.368,.226,.391,.362,.364],"ormuz":[.454,.486,.478,.486,.482,.464,.486,.432,.46,.481,.499,.444],
	"gironde":[.405,.412,.438,.45],"channel":[.461,.476,.475,.474,.46,.438,.488,.504,.481,.457,.457,.47],
	"hanse":[.516,0.,.517,.496,.509,.514,.517,0.,.515,.494,.497,0.],
	"costa":[.443],"bohio":[.495],"sunda":[.447],"konkan":[.395],
	"baltic":[.455],"adriatic":[.431],"morea":[.418],"iberia":[.416],
	"ottoman":[.43],"aegean":[.423],"nordic":[.44],"souk":[.398],"gulf":[.42],
	"maghreb":[.405],"bahia":[.46],"zanj":[.475],"swahili":[.465],
	"tule":[.454,.524,.493]
}
func pitch_roofs(st):
	for house in st.designs:
		for piece in house.parts:
			if not EAVES.has(piece.name) or piece.role not in ["entry","bays","timber"]:continue
			var knots=EAVES[piece.name]
			var ratio:float=knots[piece.idx%knots.size()]
			if ratio<.1:continue
			var shape:Rect2=piece.dest
			var high=piece.name in ["gironde","dejima","shatt","hirado"]
			var shallow=piece.name in ["bohio","sunda","costa","tule","zanj"]
			var mark=shape.position.y+shape.size.y*ratio
			var vary=house.y-mark
			var goal=.385 if ratio<.365 else (.512 if shallow else .478)
			if high and piece.name=="shatt" and ratio<.32:goal=.344
			if piece.name=="gironde" and piece.idx in [2,3]:goal=.472
			var add=clampf((goal-ratio)*shape.size.y,.0,minf(mark-shape.position.y,shape.size.y)*.46)
			if add<.48 or vary<=8.:continue
			# Extra space for the ridge comes from the far verge, never
			# through a neighbouring roof, a door, the shore or a hanging sign.
			var lift=minf(shape.position.y,minf(.63*add,.296*unit))
			if piece.role=="timber":lift=.0
			for other in st.designs:
				if lift<.001:break
				if other.key==house.key:continue
				var blockers=[st.sign_rect(other),Rect2(other.gate-.59*unit,other.y-unit*.21,unit*1.18,unit*1.27)]
				for wing in other.parts:blockers.append(wing.dest)
				for b:Rect2 in blockers:
					if b.end.x+1.<shape.position.x or b.position.x-1.>shape.end.x:continue
					if b.position.y>shape.position.y:continue
					lift=clampf(shape.position.y-b.end.y-4.6,0.,lift)
			var shift=minf(add-.39*lift,vary*(.126 if high else .086))
			var bends=[]
			for band in piece.get("cells",[[shape,piece.rect]]):
				var dst:Rect2=band[0]
				var src:Rect2=band[1]
				var last=dst.position.y
				for stop in [mark,house.y,dst.end.y]:
					var end=minf(stop,dst.end.y)
					if end<=last+.0001:continue
					var uv=Rect2(src.position+Vector2(0.,(last-dst.position.y)/dst.size.y*src.size.y),Vector2(src.size.x,(end-last)/dst.size.y*src.size.y))
					var top=_plane(last,shape.position.y,mark,house.y,lift,shift)
					var bottom=_plane(end,shape.position.y,mark,house.y,lift,shift)
					var surface=Rect2(dst.position.x,top,dst.size.x,bottom-top)
					bends.append([surface,uv])
					last=end
			piece.layers=bends
			piece.pitch=Vector4(mark,lift,shift,house.y)

static func _plane(y:float, top:float, eave:float, base:float, lift:float, shift:float)->float:
	if y<=eave:return remap(y,top,eave,top-lift,eave+shift)
	if y>=base:return y
	return remap(y,eave,base,eave+shift,base)

# Map a point painted on a door or a window into the very same facet
# that draws it. This includes stretched wings and the taller roof band.
static func project_detail(piece:Dictionary,uv:Vector2)->Vector2:
	var dst:Rect2=piece.dest
	var src:Rect2=piece.rect
	var q=src.position+src.size*uv
	for facet in piece.get("layers",piece.get("cells",[])):
		var box:Rect2=facet[1]
		if not box.grow(.0005).has_point(q):continue
		return facet[0].position+facet[0].size*((q-box.position)/box.size)
	return dst.position+dst.size*uv

static func draw_image(canvas:Node2D,p:Dictionary,shift:Vector2,color:Color,mask:bool):
	if p.has("layers") or p.has("cells"):
		for cell in p.get("layers",p.get("cells",[])):
			_piece(canvas,p,cell[0],cell[1],shift,color,mask)
	else:
		_piece(canvas,p,p.dest,p.rect,shift,color,mask)

static func _piece(canvas:Node2D,p:Dictionary,rect:Rect2,src:Rect2,shift:Vector2,color:Color,mask:bool):
	if mask:
		var depth=clampf((p.line-rect.position.y)/rect.size.y,0.,1.)
		if depth<.001:return
		rect.size.y*=depth
		src.size.y*=depth
	rect.position+=shift
	canvas.draw_texture_rect_region(p.texture,rect,src,color,false,false)

func _on_piles(house:Dictionary,m:Dictionary,b:Array):
	# One intact painted thatch, verandah, posts and stair. The stair/dark
	# interior share a centreline, even on a 5-cell store with a side deck.
	var lot:Rect2=house.lot
	var door:float=house.gate
	var sill:float=house.y
	var art=_part(m.main)
	var join:Vector2=art.pivot
	var extra=minf(lot.position.y,minf(float(b[4])*unit,maxf(0.,unit*2.89-lot.size.y)))
	var has_apron=not house.platform.get("steps",[]).is_empty()
	var apron=unit*(.974 if has_apron else .412)
	var full=Rect2(lot.position-Vector2(0.,extra),lot.size+Vector2(0.,extra+apron))
	var p=_fit(house,m.main,full,0.,0.,"timber")
	var hwidth:float=unit*.494
	var margin:float=m.get("jamb",.11)
	var us=[0.,join.x-margin,join.x+margin,1.]
	var xs=[full.position.x,door-hwidth,door+hwidth,full.end.x]
	var vs=[0.,join.y,1.]
	var ys=[full.position.y,sill,full.end.y]
	p.cells=[]
	for j in 2:
		for i in 3:
			var src=Rect2(Vector2(us[i],vs[j])*p.rect.size+p.rect.position,Vector2(us[i+1]-us[i],vs[j+1]-vs[j])*p.rect.size)
			var dst=Rect2(Vector2(xs[i],ys[j]),Vector2(xs[i+1]-xs[i],ys[j+1]-ys[j]))
			if dst.size.x<=0. or src.size.x<=0. or dst.size.y<=0. or src.size.y<=0.:
				notes.append("invalid stair "+map+":"+house.key)
				continue
			p.cells.append([dst,src])
	house.area=full
	house.axis=Vector2((xs[1]+xs[2])*.5,ys[1])
	house.book=p.name
	house.art=p.idx
	house.texture=p.texture
	house.source=p.rect
	house.left=door-full.position.x
	house.roof=extra
	house.timber=true

func _stretch(store:Dictionary,m:Dictionary):
	# A continuous facade with a genuine side door, e.g. a shipwright's.
	# Constrain the two ends to the plot without shifting the actual door.
	var lot:Rect2=store.lot
	var design=_part(m.main)
	var axis:float=store.gate
	var src:Rect2=design.rect
	var x:float=design.pivot.x
	var growth=float(m.get("awning",.092))
	var extra=minf(lot.position.y,unit*growth)
	var dims=Vector2(lot.size.x,(lot.size.y+extra)/design.pivot.y)
	var rect=Rect2(lot.position-Vector2(0.,extra),dims)
	# Split the continuous frontage on the shut doorjambs. Preserve
	# the door leaf's proportions, move the surplus into the wings.
	var cut=(axis-rect.position.x)/dims.x
	var p=_fit(store,m.main,rect,0.,0.,"bays")
	p.cells=[
		[Rect2(rect.position,dims*Vector2(cut,1.)),Rect2(src.position,src.size*Vector2(x,1.))],
		[Rect2(rect.position+Vector2(dims.x*cut,0.),dims*Vector2(1.-cut,1.)),Rect2(src.position+Vector2(src.size.x*x,0.),src.size*Vector2(1.-x,1.))]
	]
	if m.has("awning"):
		var half=.081
		var w=minf(.109,minf(cut,1.-cut)*.45)
		var cuts=[Vector2(0.,0.),Vector2(x-half,cut-w),Vector2(x+half,cut+w),Vector2.ONE]
		p.cells.clear()
		for j in 3:
			var u=cuts[j]
			var v=cuts[j+1]
			p.cells.append([Rect2(rect.position+Vector2(u.y*dims.x,0.),Vector2((v.y-u.y)*dims.x,dims.y)),Rect2(src.position+Vector2(u.x*src.size.x,0.),Vector2((v.x-u.x)*src.size.x,src.size.y))])
	store.area=rect
	store.axis=rect.position+dims*Vector2(cut,design.pivot.y)
	store.book=p.name
	store.art=p.idx
	store.texture=p.texture
	store.source=p.rect
	store.left=axis-rect.position.x
	store.roof=extra

# The Rialto bank is a single painting with an open, three-cell courtyard.
# Draw adjacent UV strips, keeping the original grid and casting each
# wing's shadow from its own sill. The arcade tiles all share one roofline.
func _palazzo(h:Dictionary):
	var tex=Art.load_sheet("bank_palazzo")
	var plan_uv:Array=HALLS.data.plans.bank_palazzo[0]
	var cut=Art.RECTS.data.bank_palazzo[0]
	var x=[0.,float(plan_uv[0]),float(plan_uv[2]),1.]
	var gate:float=h.gate
	var edges=[gate-4.5*unit+1.,gate-1.5*unit,gate+1.5*unit,gate+4.5*unit-1.]
	var top=h.line-.72*unit
	var windows=[
		[[.269,.58,.146,.195],[.492,.58,.146,.195],[.706,.58,.146,.195]],
		[[.105,.454,.094,.185],[.277,.454,.094,.185],[.716,.454,.094,.185],[.888,.454,.094,.185],[.497,.452,.112,.189]],
		[[.292,.58,.146,.195],[.504,.58,.146,.195],[.727,.58,.146,.195]]
	]
	var frames=[]
	for i in 3:
		frames.append([cut[0]+x[i]*cut[2],cut[1],(x[i+1]-x[i])*cut[2],
			cut[3]*(plan_uv[3] if i==1 else 1.),.5,1.,windows[i]])
	var brush=_brush("bank_palazzo",tex,frames)
	for i in 3:
		var r=frames[i]
		var src=Rect2(r[0],r[1],r[2],r[3])
		var ground=h.y if i==1 else h.y+2.*unit
		var target=Rect2(edges[i],top,edges[i+1]-edges[i],ground-top)
		var p={"name":"bank_palazzo","idx":i,"texture":tex,"rect":src,
			"dest":target,"role":"arcade","line":h.line,"mat":brush,"pivot":Vector2(.5,1.)}
		# Keep the shared cornice continuous. The extra depth starts
		# below the roof, along the two wings above the courtyard.
		if i!=1:
			var ridge=.354
			var cap=(h.y-top)*ridge/float(plan_uv[3])
			p.cells=[
				[Rect2(target.position,Vector2(target.size.x,cap)), Rect2(src.position,src.size*Vector2(1.,ridge))],
				[Rect2(target.position+Vector2(0,cap),Vector2(target.size.x,target.size.y-cap)), Rect2(src.position+Vector2(0,src.size.y*ridge),src.size*Vector2(1.,1.-ridge))]
			]
		h.parts.append(p)
		if i==1:
			h.book=p.name
			h.art=i
			h.source=src
			h.texture=tex
			h.area=target
			h.left=gate-target.position.x
			h.roof=h.line-top
			h.offset=src.size.x*.5
			h.axis=target.position+target.size*p.pivot

func _arcade(item:Dictionary,m:Dictionary):
	if map=="port_13" and item.slot==8:
		_palazzo(item)
		return
	# There is an open court three cells wide between the two Venetian wings.
	for x in [14.,20.]:
		var dst=Rect2(x*unit+1.,2.*unit,3.*unit-2.,5.*unit-2.)
		_fit(item,m.court,dst,0.,0.,"arcade")
	_fit(item,m.main,Rect2(0.,0.,3.0*unit,3.2*unit),item.gate,item.y,"entry")

func add_lot(slot:String)->Dictionary:
	var s:=int(slot)
	var m:Dictionary=plan[slot]
	var b:Array=port_data.houses[slot]
	var d:Array=port_data.doors[slot]
	var gate=(float(d[0])+.5)*unit
	var left=float(b[0])*unit+1.
	var right=(b[0]+b[2])*unit-1.
	var sill=d[1]*unit-1.65
	var row=b[1]*unit
	var house={"slot":s,"key":slot,"gate":gate,"y":sill,"line":row,"badge":Art.atlas("signs",s,Art.RECTS.data.signs),
		"parts":[],"platform":HALLS.data.get("terraces",{}).get(map+":"+slot,{}),"lot":Rect2(left,row,right-left,sill-row)}
	if m.has("joint"):
		_whole(house,m,b)
	elif m.has("raised"):
		_on_piles(house,m,b)
	elif m.has("frontage"):
		_stretch(house,m)
	elif m.has("court"):
		_arcade(house,m)
	else:
		var cap=minf(row,float(b[4])*unit)
		var dep=sill-row
		var art=_part(m.main)
		var width=(minf(gate-left,right-gate)*2.)
		var height=width*art.rect.size.y/art.rect.size.x
		var h=clampf(maxf(height,minf(dep,maxf(1.01*width,unit*2.80))),dep,dep+cap*.91)
		if m.has("castle"):
			width=unit*[10.88,10.94,11.04,12.25,12.66,12.44][int(m.main[1])]
			h=(dep+.7)/art.pivot.y
			house.castle=true
		elif width<1.5*unit:
			width=unit*1.80
			h=minf(2.54*unit,dep)
		elif m.has("annex"):
			_side(house,m.annex,left,gate-width*.5,dep,true,true)
			_side(house,m.annex,gate+width*.5,right,dep,false,true)
		_fit(house,m.main,Rect2(0.,0.,width,h),gate,sill,"entry")
	if absf(house.axis.x-gate)>.005 or absf(house.axis.y-sill)>.005:notes.append("threshold "+map+":"+slot)
	return house

func _paint(canvas:Node2D,p:Dictionary,mask:bool):
	draw_image(canvas,p,Vector2.ZERO,Color(p.idx/16.,1.,1.,1.),mask)
func install(houses:Array,body:Node2D,roof:Node2D):
	for h in houses:
		for p in h.parts:
			for mask in [false,true]:
				if mask and p.line<=p.dest.position.y+.2:continue
				var dest=Node2D.new()
				dest.material=p.mat
				dest.name="Paint"+str(h.slot)+p.role
				dest.draw.connect(_paint.bind(dest,p,mask))
				if mask:roof.add_child(dest)
				else:body.add_child(dest)
