extends RefCounted
## All positions are derived from the host street and shop tables. Drawing
## reads the collision mask, never the other way round.
const Art=preload("res://hd/bank.gd")
const Waves=preload("res://hd/ocean.gd")
const Terrain=preload("res://hd/terrain.gdshader")
const Canopy=preload("res://hd/linden.gdshader")
const Glazing=preload("res://hd/windows.gd")
const Facade=preload("res://hd/masonry.gdshader")
const PAINT={
 "iberia":[0,8,4,6,5,7],"adriatic":[0,10,4,5,7,6],"aegean":[2,10,4,5,7,4],
 "channel":[0,9,12,14,15,12],"hanse":[1,11,14,12,13,15],"nordic":[1,9,13,14,13,12],
 "ottoman":[2,8,5,9,4,6],"maghreb":[4,10,9,9,4,9],"caribbean":[3,8,8,10,9,8],
 "westafrica":[5,6,11,8,9,11],"gulf":[4,10,9,9,9,4],"swahili":[4,8,9,8,11,9],"india":[2,11,8,10,8,12],
 "malay":[3,6,10,8,8,10],"ming":[0,8,0,1,2,0],"japan":[0,9,2,3,1,2],"joseon":[1,8,2,1,3,2]
}
# Subtle variations in the shore and local paving. The alpha component
# sets the amount of worn, dry soil in the sward. Nothing here is a wall.
const PASTURES={
    "iberia":Vector4(1.055,0.987,0.893,0.19),
    "adriatic":Vector4(1.06,0.997,0.92,0.183),
    "aegean":Vector4(1.027,1.045,0.927,0.22),
    "channel":Vector4(0.917,1.025,1.073,0.086),
    "hanse":Vector4(0.986,1.008,1.049,0.101),
    "nordic":Vector4(0.945,1.021,1.12,0.087),
    "maghreb":Vector4(1,1,0.97,0.27),
    "ottoman":Vector4(1.03,1,0.91,0.202),
    "gulf":Vector4(1.03,0.982,0.968,0.24),
    "ming":Vector4(0.98,1.028,0.977,0.091),
    "japan":Vector4(0.96,1.036,1.008,0.075),
    "joseon":Vector4(1.026,1.05,0.989,0.072),
    "ryukyu":Vector4(0.943,1.048,0.91,0.115),
    "westafrica":Vector4(1.025,1.017,0.96,0.321),
    "swahili":Vector4(1,1.035,0.95,0.243),
    "india":Vector4(1,1.01,0.94,0.22),
    "malay":Vector4(0.998,1.032,0.9,0.141),
    "caribbean":Vector4(1.026,1.035,0.979,0.195),
    "california":Vector4(1.033,1,0.907,0.245)
}
var background:Node2D
var masonry:Node2D
var over:Node2D
var sign:Node2D
var crown:Node2D
var light:Node2D
var surface:=ShaderMaterial.new()
var shutters:=ShaderMaterial.new()
var leaf:=ShaderMaterial.new()
var ui
const GARDENS=preload("res://hd/groves.json")
const Halls=preload("res://hd/transepts.json")
var chapels:Dictionary={}
var district:String
var region:String
var port:String
var info:Dictionary
var paint:Array
var time:int=-1
var ground_texture:ImageTexture
var designs:Array=[]
var trees:Array=[]
var ornaments:Array=[]
var log_warnings:Array=[]
var player:=Vector2.INF
var seed_value:float=0.
var relief:Texture2D
var ramp:Texture2D
var door_count:int=0
var unit:=32.
var view_scale := Vector2.ONE
var board_size:=Vector2(1024.,1024.)

func init(t, key: String, phase:int, map_override:Dictionary={}) -> void:
	ui=t
	port=key
	info=Art.town(port) if map_override.is_empty() else map_override
	region=info.get("region","iberia")
	district={"port_122":"california","port_138":"ryukyu"}.get(port,region)
	unit=float(ui.tile_size)
	board_size=Vector2(ui._town_map_rect.size)
	paint=PAINT[region].duplicate()
	if district=="california":paint=[2,6,11,15,8,12]
	if district=="ryukyu":paint=[0,10,1,0,10,14]
	seed_value=float(info.get("id",0))
	designs.clear()
	trees.clear()
	ornaments.clear()
	_configure_land()
	_read_doors()
	_read_trees()
	var rect:TextureRect=ui._town_map_rect
	background=_layer("Quayside",_draw_base,0)
	masonry=_layer("Houses",_draw_blocks,1)
	shutters.shader=Facade
	masonry.material=shutters
	Glazing.install(shutters,district,Art.load_sheet("town_"+district),seed_value)
	chapels.clear()
	for house in designs:
		if not house.has("hall"):continue
		var book:String=house.hall.sheet
		if chapels.has(book):continue
		var pier=Node2D.new()
		pier.name=book
		masonry.add_child(pier)
		var fill=ShaderMaterial.new()
		fill.shader=Facade
		pier.material=fill
		Glazing.install(fill,book,Art.load_sheet(book),seed_value)
		pier.draw.connect(_draw_chapel.bind(book,pier))
		chapels[book]=pier
	crown=_layer("CrownOfRoof",_draw_upper)
	over=_layer("Canopy",_draw_trees)
	leaf.shader=Canopy
	over.material=leaf
	sign=_layer("TradeSigns",_draw_icons)
	light=_layer("Evening",_draw_glows)
	light.material=CanvasItemMaterial.new()
	light.material.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD
	clock(phase)
	refresh()

func _layer(title:String, paint_fn:Callable, before:int=-1) -> Node2D:
	var node:=Node2D.new()
	node.name=title
	node.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ui._town_map_rect.add_child(node)
	if before>=0:ui._town_map_rect.move_child(node,before)
	node.draw.connect(paint_fn)
	return node

func _configure_land():
	var pixels:=Image.create(32,32,false,Image.FORMAT_RGBA8)
	var tile_ids:PackedByteArray=ui._md_tiles
	for y in 32:
		for x in 32:
			var k:int=tile_ids[y*32+x]
			# 48/49 are escarpments. 3e/3f are grassy shoulders, not a wharf.
			var water:=k in [0x40,0x41,0x45,0x46,0x47,0x4a,0x4b]
			var deck:=k in [0x38,0x39,0x3a,0x3b,0x3c,0x3d]
			var path:=k in [0x1b,0x1c,0x1d,0x1e,0x1f] or (k>=0x89 and k<=0x8b)
			if k in [0x10,0x11,0x12] and not region in ["ming","japan","joseon"]:path=false
			pixels.set_pixel(x,y,Color(1. if water else 0.,1. if path else 0.,1. if deck else 0.,k/255.))
	for b in info.doors.values():
		var pos:=Vector2i(b[0],b[1])
		var here=pixels.get_pixelv(pos)
		if here.b<.5 and here.r<.5:pixels.set_pixelv(pos,Color(0,1,0,here.a))
	ground_texture=ImageTexture.create_from_image(pixels)
	surface.shader=Terrain
	surface.set_shader_parameter("flecks",Waves.grain())
	surface.set_shader_parameter("map_cells",ground_texture)
	surface.set_shader_parameter("blended",ground_texture)
	surface.set_shader_parameter("terrain",Art.load_sheet("terrain"))
	surface.set_shader_parameter("materials",Vector2(paint[0],paint[1]))
	surface.set_shader_parameter("coast_seed",seed_value*.63)
	surface.set_shader_parameter("season",PASTURES[district])
	surface.set_shader_parameter("yards",_door_yards())
	ui._town_map_rect.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR

func _door_yards()->ImageTexture:
	# Only one texel per tile. Protect the step and the space outside
	# double doors from wet sand, but allow the old paths to wear away.
	var pixels:=Image.create(32,32,false,Image.FORMAT_RGB8)
	pixels.fill(Color.BLACK)
	for slot in info.houses:
		var h:Array=info.houses[slot]
		var b:Array=info.doors[slot]
		for y in range(h[1],h[1]+h[3]):
			if y<0 or y>=32:continue
			for x in range(h[0],h[0]+h[2]):
				if x<0 or x>=32:continue
				pixels.set_pixel(x,y,Color(1.0,.0,.0))
	for b in info.doors.values():
		var p:=Vector2i(b[0],b[1])
		for x in range(maxi(0,p.x-1),mini(32,p.x+2)):
			var col=pixels.get_pixel(x,p.y)
			col.g=1. if x==p.x else .55
			pixels.set_pixel(x,p.y,col)
	for h in info.plants:
		for x in range(maxi(0,h[0]),mini(32,h[0]+h[2])):
			for y in range(maxi(0,h[1]),mini(32,h[1]+h[3])):
				var col=pixels.get_pixel(x,y)
				col.b=1.
				pixels.set_pixel(x,y,col)
	return ImageTexture.create_from_image(pixels)

func _read_doors():
	var dims:Dictionary=Art.RECTS.data
	var mode:=district
	if not dims.has(mode):
		log_warnings.append(mode)
		mode="iberia"
	var houses:Texture2D=Art.load_sheet("town_"+mode)
	for slot:String in info.houses:
		var p:Array=info.houses[slot]
		var b:Array=info.doors[slot]
		var n:=int(slot)
		var draw_id:= n
		if mode=="ming" and n==6:draw_id=7
		var bounds:Array=dims[mode][draw_id]
		var src:=Rect2(bounds[0],bounds[1],bounds[2],bounds[3])
		var gate:=(float(b[0])+.5)*unit
		var sill:=float(b[1])*unit-2.
		var y0:=float(p[1])*unit
		var x0:=float(p[0])*unit+1.
		var w:=float(p[2])*unit-2.
		var h:=float(p[3])*unit-2.
		var tower:=h>w*1.19
		var shape:Array=Halls.data.sites.get(port+":"+slot,[])
		if tower and not shape.is_empty():
			# The arms use their own UV quadrants. Keep the original
			# central doorway box for the sign, shadows, and foot light.
			h=(int(p[3])-3)*unit-2.
			y0=sill-h
		elif tower:
			# A projecting narrow door belongs to a broader hall behind it.
			var upper_width:float=w
			var upper_left:float=x0
			for row in range(int(p[1]),int(p[1]+p[3])-1):
				var start:int=int(b[0])
				var finish:=start
				while start>0 and int(b[0])-start<3 and _part_of_house(start-1,row): start-=1
				while finish<31 and finish-int(b[0])<3 and _part_of_house(finish+1,row): finish+=1
				if finish-start+1>int(p[2]):
					upper_width=maxf(upper_width,(finish-start+1)*unit-3.)
					upper_left=minf(upper_left,start*unit+2.)
			if upper_width>w:ornaments.append([Rect2(upper_left,y0-minf(11.,y0),upper_width,h*.60+minf(11.,y0)),n])
			h=minf(h,w*1.16)
			y0=sill-h
		var cap:=float(p[4])*unit
		var overhang:=minf(maxf(w*.917-h,0.),cap) if not tower else 0.
		var upper:=y0-overhang
		var lower:=sill
		var shift:=clampf(gate-x0,.24*w,.76*w)
		var tex_offset:=src.size.x*float(bounds[4])
		if w>unit*8:
			var old:=Rect2(x0,upper,w,lower-upper)
			if n!=5:ornaments.append([old,5])
			w=minf(6.65*unit,w)
			x0=gate-w*.5
			shift=w*.5
		# Split the facade at the true centre of the drawn doorway so both
		# sides fit the exact historical footprint, even on an even width.
		var block:=Rect2(x0,upper,w,lower-upper)
		var entry={"slot":n,"key":slot,"area":block,"left":shift,"offset":tex_offset,"roof":overhang,"gate":gate,
			"y":sill,"source":src,"texture":houses,"badge":Art.atlas("signs",n,dims.signs)}
		if not shape.is_empty():
			var book:String=shape[0]
			var index:int=shape[1]
			var breaks:Array=Halls.data.plans[book][index]
			var r:Array=dims[book][index]
			var xx:=float(p[0])*unit
			var yy:=float(p[1])*unit
			var edge:=xx+float(p[2])*unit
			var middle:=float(shape[2])*unit+1.
			var top:=maxf(0.,yy-minf(11.,cap))
			var outside:=float(shape[3])*unit-1.
			var far:=yy+3.*unit-1.
			var east:=edge-1.
			var west:=xx+1.
			# For L plans the wall is flush with one side of the entrance.
			# Let the corresponding wing taper to a narrow end gable, never
			# extending onto the neighbouring lane.
			if middle>=west-.5:west=middle+minf(16.,unit*.52)
			if outside<=east+.5:east=outside-minf(16.,unit*.52)
			var columns=[middle,west,gate,east,outside]
			var rows=[top,far,sill]
			var u=[0.,breaks[0],breaks[1],breaks[2],1.]
			var v=[0.,breaks[3],1.]
			var parts=[]
			for line in 2:
				for col in 4:
					if columns[col+1]-columns[col]<.25:continue
					if book=="cross_trade" and index==4 and line==1 and col in [0,3]:continue
					var target:=Rect2(columns[col],rows[line],columns[col+1]-columns[col],rows[line+1]-rows[line])
					var sample:=Rect2(r[0]+u[col]*r[2],r[1]+v[line]*r[3],(u[col+1]-u[col])*r[2],(v[line+1]-v[line])*r[3])
					parts.append([target,sample])
			entry["hall"]={"sheet":book,"parts":parts,"index":index}
			entry.texture=Art.load_sheet(book)
		if port=="port_13" and n==8 and dims.has("bank_palazzo"):
			var book:="bank_palazzo"
			var breaks:Array=Halls.data.plans[book][0]
			var r:Array=dims[book][0]
			# This single facade wraps round a three-cell Venetian courtyard.
			# Its door is recessed two paces behind the front of each wing.
			var columns=[14.*unit+1.,17.*unit,gate,20.*unit,23.*unit-1.]
			var rows=[1.28*unit,sill,7.*unit-2.]
			var u=[0.,breaks[0],breaks[1],breaks[2],1.]
			var v=[0.,breaks[3],1.]
			var parts=[]
			for line in 2:
				for col in 4:
					if line==1 and col in [1,2]:continue
					var target:=Rect2(columns[col],rows[line],columns[col+1]-columns[col],rows[line+1]-rows[line])
					var sample:=Rect2(r[0]+u[col]*r[2],r[1]+v[line]*r[3],(u[col+1]-u[col])*r[2],(v[line+1]-v[line])*r[3])
					parts.append([target,sample])
			entry["hall"]={"sheet":book,"parts":parts,"index":0}
			entry.roof=0.
			entry.texture=Art.load_sheet(book)
			entry.area=Rect2(17.*unit,2.*unit,3.*unit,3.*unit-2.)
		entry["platform"]=Halls.data.get("terraces",{}).get(port+":"+slot,{})
		designs.append(entry)
		door_count+=1
	# The settlement uses three buildings and a walk back down to shore.
	if port=="port_122":door_count+=1
	designs.sort_custom(func(a,b):return a.y<b.y)

func _part_of_house(x:int, y:int) -> bool:
	var k:int=ui._md_tiles[y*32+x]
	return k>=0x50 and k<0x89 and not ui._is_tile_walkable(x,y)

func _read_trees():
	_read_gardens()
	for data in info.plants:
		var r:=Rect2(float(data[0])*unit,float(data[1])*unit,float(data[2])*unit,float(data[3])*unit)
		var idx:int=paint[2+int(data[4])%4]
		var dice=absi(int(data[4])*937+int(r.position.x*.6875)+int(seed_value)*121+int(data[1])*89)
		var hedge= (data[2]>=2 and data[3]==1 and dice%3!=2)
		var tex:=_tree_figure(idx,dice,hedge)
		var w:=clampf(r.size.x*1.06,unit*1.10,unit*3.0)
		var h:=clampf(w*tex.get_height()/tex.get_width(),unit*1.16,unit*3.2)
		h=maxf(h,r.size.y*1.08)
		var center:=Vector2(r.get_center().x,r.end.y-unit*.035)
		var dst:=_trim_plant(center,Rect2(center-Vector2(.5*w,h),Vector2(w,h)))
		if dst.size.y<h*.69 and dst.size.x>dst.size.y*1.23 and data[2]>=2:tex=_tree_figure(idx,dice,true)
		trees.append([tex,dst,center])
	trees.sort_custom(func(a,b):return a[2].y<b[2].y)

func _blit(canvas:Node2D, house:Dictionary, height_fraction:float=1., shift:Vector2=Vector2.ZERO, color:Color=Color.WHITE) -> void:
	if house.has("hall"):
		if height_fraction<=0.:return
		for pair in house.hall.parts:
			var part:Rect2=pair[0]
			part.position+=shift
			canvas.draw_texture_rect_region(house.texture,part,pair[1],color)
		return
	var rect:Rect2=house.area
	var src:Rect2=house.source
	var h:float=rect.size.y*height_fraction
	var source_h:float=src.size.y*height_fraction
	if h<.05:return
	var left:float=house.left
	var edge:float=house.offset
	canvas.draw_texture_rect_region(house.texture,Rect2(rect.position+shift,Vector2(left,h)),Rect2(src.position,Vector2(edge,source_h)),color)
	canvas.draw_texture_rect_region(house.texture,Rect2(rect.position+shift+Vector2(left,0),Vector2(rect.size.x-left,h)),
		Rect2(src.position+Vector2(edge,0),Vector2(src.size.x-edge,source_h)),color)

func _draw_base():
	var axis:float=[-1.,.74,1.,.07][time]
	var dist:float=[.59,.306,.541,.05][time]
	var shade:=Color(.08,.102,.205,.19 if time!=3 else .09)
	_low_plants()
	_draw_castle()
	_draw_banks()
	_draw_aprons()
	_draw_jetty()
	_draw_wings()
	_coast_barns(axis,dist)
	_stairs()
	for b in designs:
		var a:Rect2=b.area
		# Ground-projected silhouette shares the alpha of the real roof,
		# including chimneys, bells and stepped gables, with soft penumbra.
		for n in range(4):
			var spread:float=.73+.09*n
			var skew:float=axis*dist*.82*spread
			var projection:=Transform2D(Vector2(1.,0.),Vector2(-skew,.92),Vector2(skew*(a.end.y+8.),.08*a.end.y+3.))
			background.draw_set_transform_matrix(projection)
			_blit(background,b,1.,Vector2(.56*n,0.),Color(.024,.058,.116,.149 if time!=3 else .056))
		background.draw_set_transform_matrix(Transform2D.IDENTITY)
		for i in 5:
			var y:=float(i)
			background.draw_rect(Rect2(a.position.x+2.+y,b.y-6.+y,a.size.x-4.,6.+y),Color(.095,.068,.036,.079))
		# Real narrow stone sill at the historical approach.
		var pos:=Vector2(b.gate,b.y)
		background.draw_rect(Rect2(pos-Vector2(15.,4.),Vector2(30.,6.)),Color("70614b"))
		background.draw_rect(Rect2(pos-Vector2(15.,4.),Vector2(30.,4.)),Color("cbbda0"))
	for tree in trees:
		var p:Vector2=tree[2]
		var area:Rect2=tree[1]
		var dim:=Vector2(area.size.x*.996,area.size.y*.77)
		var top:=p+Vector2(axis*dist*dim.y-dim.x*.5,-.68*dim.y)
		background.draw_texture_rect(tree[0],Rect2(top,dim),false,Color(.08,.163,.28,.37))
		background.draw_texture_rect(tree[0],Rect2(top+Vector2(3.,1.),dim),false,Color(.08,.163,.28,.21))

func _stairs():
	if not Art.RECTS.data.has("porch_parts"):return
	for house in designs:
		for detail in house.platform.get("steps",[]):
			var z:int=detail[2]
			var lift:bool=z<4
			var foot=Vector2(detail[0],detail[1])
			var area=Rect2(foot*unit+Vector2(-.56,-5.),Vector2(unit+1.12,unit+5. if lift else unit*.70))
			var piece=Art.atlas("porch_parts",z,Art.RECTS.data.porch_parts)
			var offset:Vector2=Vector2(1.25,3.5) if lift else Vector2(0.,1.8)
			background.draw_texture_rect(piece,Rect2(area.position+offset,area.size),false,Color(.052,.035,.036,.33))
			background.draw_texture_rect(piece,area,false)
	# The storage huts in the north of the California settlement were
	# never public doors. Their closed silhouettes mark the original walls.
func _coast_barns(sun:float,extent:float):
	if not Art.RECTS.data.has("cali_granary"):return
	var c=Art.RECTS.data.cali_granary
	var homes=[]
	if district=="california":
		homes=[[12,5,3,0],[18,6,4,1],[17,13,3,2],[10,18,3,3],[23,17,3,4]]
	for hut in homes:
		var loc=Vector2(hut[0]*unit+1.,(hut[1]-.5)*unit)
		var size=Vector2(hut[2]*unit-2.,3.5*unit-2.)
		var tile=Art.atlas("cali_granary",hut[3],c)
		var edge=loc.y+size.y
		var skew=sun*extent*.62
		background.draw_set_transform_matrix(Transform2D(Vector2.RIGHT,Vector2(-skew,.948),Vector2(skew*edge,edge*.052+3.)))
		background.draw_texture_rect(tile,Rect2(loc,size),false,Color(.06,.058,.17,.40))
		background.draw_set_transform_matrix(Transform2D.IDENTITY)
		background.draw_texture_rect(tile,Rect2(loc,size),false)
	if int(info.tileset)==2:
		var cactus=Art.atlas("cali_granary",5,c)
		for y in 32:
			for x in 32:
				if _bank_id(x,y)!=0x72 or _bank_id(x,y-1)!=0x71:continue
				var foot:=Vector2((x+.5)*unit,(y+.98)*unit)
				var span:=Vector2(unit*1.10,unit*1.88)
				background.draw_texture_rect(cactus,Rect2(foot-Vector2(span.x*.5-sun*extent*unit*.51,span.y*.43),span*Vector2(1.04,.51)),false,Color(.115,.155,.235,.42))
				background.draw_texture_rect(cactus,Rect2(foot-Vector2(span.x*.5,span.y),span),false)

func _draw_blocks():
	for house in designs:
		if not house.has("hall"):_blit(masonry,house)
func _draw_chapel(book:String,pier:Node2D):
	for house in designs:
		if house.has("hall") and house.hall.sheet==book:_blit(pier,house)
func _draw_upper():
	for house in designs:
		var dst:Rect2=house.area
		_blit(crown,house,float(house.roof)/dst.size.y)
		_gate_arms(house)
func _draw_icons():
	if port=="port_122":
		sign.draw_texture_rect(Art.atlas("signs",3,Art.RECTS.data.signs),Rect2(10.18*unit,25.*unit,.69*unit,.69*unit),false)
	for b in designs:
		var a:Rect2=b.area
		var side:=clampf(a.size.x*.219,21.,26.)
		var x:float=a.position.x+side*.04
		if b.gate-x<side+6.:x=a.end.x-side-.04*side
		var foot:=Vector2(x+side*.5,b.y+1.)
		var fixed_point:Array=b.platform.get("post",[])
		if not fixed_point.is_empty():
			foot=Vector2(float(fixed_point[0])+.5,float(fixed_point[1])+.85)*unit
			side=unit*.84
			if Art.RECTS.data.has("porch_parts") and int(info.tileset) in [7,8]:
				var footing=Art.atlas("porch_parts",15,Art.RECTS.data.porch_parts)
				sign.draw_texture_rect(footing,Rect2(foot-Vector2(10.,10.),Vector2(20.,13.)),false)
		var pos:=foot-Vector2(side*.5,side+9.)
		sign.draw_rect(Rect2(foot-Vector2(2.4,13.),Vector2(4.8,14.)),Color("603d24"))
		sign.draw_line(foot-Vector2(1.,9.),foot-Vector2(1.,0.),Color("b48c5b"),1.5)
		sign.draw_rect(Rect2(pos+Vector2(1.,2.),Vector2.ONE*side),Color(.09,.066,.04,.53))
		sign.draw_texture_rect(b.badge,Rect2(pos,Vector2.ONE*side),false)
func _draw_trees():
	for tree in trees:over.draw_texture_rect(tree[0],tree[1],false)

func _draw_glows():
	# The shutters themselves glow through the painted openings. Only a
	# dim falloff reaches the sill, never an unmasked square over the wall.
	if time<2:return
	for b in designs:
		var n:float=1.0 if time==3 else .32
		var floor_light=Transform2D(Vector2(1.,0.),Vector2(.114,.40),Vector2(b.gate,b.y+1.))
		light.draw_set_transform_matrix(floor_light)
		for i in 14:
			light.draw_circle(Vector2(0.,-.8),25.-i*1.55,Color(1.,.514,.162,(.0032+.00041*i)*n),true,-1.,true)
		light.draw_set_transform_matrix(Transform2D.IDENTITY)
func clock(p:int):
	if p==time:return
	time=p
	surface.set_shader_parameter("light_period",float(time))
	shutters.set_shader_parameter("phase",float(time))
	for bay in chapels.values():bay.material.set_shader_parameter("phase",float(time))
	for item in [sign,over,crown]:
		item.modulate=Art.tint(p)
	background.modulate=Art.tint(p)
	background.queue_redraw()
	light.queue_redraw()
var peeks:=PackedVector2Array()
var peak_count=0
func _read_silhouette(point:Vector2):
	if player==point:return
	player=point
	leaf.set_shader_parameter("captain",point)
	var layers:=0.
	for tree in trees:
		var box:Rect2=tree[1]
		var pad:Vector2=box.size*.5
		var delta:Vector2=(box.get_center()-point).abs()-pad
		layers+=1.-smoothstep(-9.,10.,maxf(delta.x,delta.y))
	leaf.set_shader_parameter("crowding",maxf(1.,layers))

func refresh():
	ui._town_map_rect.texture=ground_texture
	ui._town_map_rect.material=surface
	ui._roof_overlay.texture=null
	ui._roof_overlay.material=null
	_read_silhouette(ui.player_pos-Vector2(0,20.5))
	var walkers=PackedVector2Array()
	for id in mini(ui._npc_positions.size(),ui._npc_nodes.size()):
		if not ui._npc_nodes[id].visible:continue
		walkers.append(ui._npc_positions[id]-Vector2(0,21.))
		if walkers.size()==6:break
	if walkers!=peeks:
		peeks=walkers
		var count=peeks.size()
		if count!=peak_count:
			peak_count=count
			leaf.set_shader_parameter("walker_count",count)
		if count>0:
			var coords=peeks.duplicate()
			coords.resize(6)
			leaf.set_shader_parameter("walkers",coords)
func dispose():
	for item in [masonry,background,sign,over,crown,light]:
		if is_instance_valid(item):
			item.hide()
			item.queue_free()
	ui=null

func _pier(x:int,y:int)->bool:
	return x>=0 and y>=0 and x<32 and y<32 and ui._md_tiles[x+32*y]>=0x38 and ui._md_tiles[x+32*y]<0x3e

func _fitting(id:int,foot:Vector2,width:float):
	var tex:=Art.atlas("wharf_clean",id,Art.RECTS.data.wharf_clean)
	var height:float=width*float(tex.get_height())/tex.get_width()
	var area:=Rect2(foot-Vector2(width*.5,height),Vector2(width,height))
	background.draw_set_transform(foot+Vector2(.92,0.),0.,Vector2(1.,.29))
	for i in range(3):
		background.draw_circle(Vector2.ZERO,width*(.47+.052*i),Color(.067,.042,.03,.145),true,-1.,true)
	background.draw_set_transform(foot+Vector2(1.,1.),0.,Vector2(1.,.64))
	background.draw_texture_rect(tex,Rect2(Vector2(-width*.26,-height),area.size),false,Color(.037,.069,.09,.29))
	background.draw_set_transform( Vector2.ZERO )
	background.draw_texture_rect(tex,area,false)

func _draw_jetty():
	# Only the outer lip of the timber pier carries the bollards. Bales and
	# baskets sit on the back rail; the port path and all approaches stay free.
	for y in 32:
		for x in 32:
			if not _pier(x,y):continue
			var foot:=Vector2((x+.5)*unit,(y+1.)*unit)
			var west:=not _pier(x-1,y)
			var east:=not _pier(x+1,y)
			var value:int=(x*113+y*327+int(seed_value)*43)%19
			if not _timbers(x,y+1):
				if west or east or (x+int(seed_value))%4==0:
					_fitting(8,foot+Vector2(0,2.),16.)
				elif value%7==3:_fitting(15,foot+Vector2(0,10.),16.)
				elif value%5==2:_fitting(11,foot+Vector2(0,-12.),17.)
			if _pier(x,y+1) and not _pier(x,y-1) and (west or east or value==7):
				var near:=false
				for id in info.doors:
					var pt:Array=info.doors[id]
					if absf(pt[0]-x)<1.4 and absf(pt[1]-y)<1.95:near=true
				if not near:_fitting([9,10,12,13,14][value%5],foot-Vector2(0,7.),28.+float(value%5))

func _draw_wings():
	var key:int={"iberia":0,"adriatic":0,"aegean":0,"channel":1,"hanse":2,"nordic":3,"ottoman":4,"maghreb":4,"gulf":4,"swahili":4,"india":5,"malay":5,"ming":6,"joseon":6,"japan":6,"westafrica":7,"caribbean":5}[region]
	var view:=Art.atlas("wharf_clean",key,Art.RECTS.data.wharf_clean)
	for entry in ornaments:
		var old:Rect2=entry[0]
		var pieces:=maxi(1,roundi(old.size.x/old.size.y/1.82))
		for part in range(pieces):
			var sz:=Vector2(old.size.x/pieces,old.size.y)
			var corner:=old.position+Vector2(sz.x*part,0)
			var dest:=Rect2(corner,sz+Vector2(.73,0.))
			background.draw_texture_rect(view,Rect2(corner+Vector2(.04*sz.y,5.),sz),false,Color(.035,.069,.114,.34))
			background.draw_texture_rect(view,dest,false,Color(.91,.91,.938))
			background.draw_line(Vector2(corner.x+3.,dest.end.y),Vector2(dest.end.x-2.,dest.end.y),Color(.118,.079,.025,.41),2.)

func _wall_tile(x:int,y:int)->bool:
	if x<0 or x>=32 or y<0 or y>=32:return false
	var t:int=ui._md_tiles[x+y*32]
	if (t>=0x38 and t<=0x4b) or t in [0x10,0x13,0x16,0x19,0x1a] or (t>=0x28 and t<=0x2f):return false
	return not ui._is_tile_walkable(x,y)
func _draw_castle():
	# Lengths of waterfront walls and towers follow the original castle mask.
	var style:int={"iberia":0,"adriatic":0,"channel":4,"hanse":2,"ming":8,"ottoman":6,"gulf":10}.get(region,0)
	var entrance:Array=info.doors.get("5",[])
	if int(seed_value) not in [0,1,2,8,29,33,77,136]:return
	if not Art.RECTS.data.has("curtain"):return
	var panel=Art.atlas("curtain",style,Art.RECTS.data.curtain)
	var tower_slot:=style+1 if int(seed_value) not in [1,8] else 5
	var turret=Art.atlas("curtain",tower_slot,Art.RECTS.data.curtain)

	var spans:=[]
	var depth:int=7 if region=="channel" else 5
	var cursor:=0
	# Measure only the wall's own depth. Adjacent facilities can touch the
	# battlement feet; they must not split a turret into one-tile slices.
	while cursor<32:
		if not _wall_tile(cursor,depth-1):
			cursor+=1
			continue
		var last:=cursor
		while last<31 and _wall_tile(last+1,depth-1):last+=1
		spans.append([cursor,last,depth])
		cursor=last+1
	for part in spans:
		var len_px:float=(part[1]-part[0]+1)*unit
		var start:float=part[0]*unit
		var high:float=part[2]*unit
		var pieces:=maxi(1,roundi(len_px/high*.63))
		var span:=len_px/pieces
		for i in pieces:
			var lap:=maxf(6.,span*.083)
			var r:=Rect2(start+span*i-lap,0.,span+lap*2.,high)
			background.draw_texture_rect(panel,Rect2(r.position+Vector2(2.,5.),r.size),false,Color(.072,.055,.095,.37))
			background.draw_texture_rect(panel,r,false,Color(.945,.935,.895))
		var cursor2:int=part[0]
		while cursor2<=int(part[1]):
			if not _wall_tile(cursor2,depth):
				cursor2+=1
				continue
			var end:=cursor2
			while end<part[1] and _wall_tile(end+1,depth):end+=1
			var width:float=minf(3.95*unit,unit*(end-cursor2+1))
			if width>unit*1.4:
				var x:float=(end+cursor2+1.)*unit*.5-width*.5
				var piece:=Rect2(x,-3.,width,high+unit+3.)
				background.draw_texture_rect(turret,Rect2(piece.position+Vector2(5.,2.),piece.size),false,Color(.054,.063,.080,.45))
				background.draw_texture_rect(turret,piece,false)
			cursor2=end+1

func _bank_id(x:int,y:int)->int:
	return ui._md_tiles[x+32*y] if x>=0 and y>=0 and x<32 and y<32 else -1
func _bank_touch(x:int,y:int,dx:int)->int:
	# Follow a ridge into the next column. Edges must be mutual, so
	# neighboring terraces never jump into an unrelated row.
	if _bank_id(x+dx,y) in [0x48,0x49]:return 0
	for dy in [-1,1]:
		if _bank_id(x+dx,y+dy) in [0x48,0x49] and _bank_id(x,y+dy) not in [0x48,0x49]:
			return dy
	return 0

func _draw_banks():
	if not Art.RECTS.data.has("cliff_faces"):return
	var cells:Array=Art.RECTS.data.cliff_faces
	var palette=0
	if region in ["maghreb","westafrica","gulf"]:palette=4
	elif region in ["ottoman","aegean","adriatic"]:palette=3
	elif region in ["nordic","hanse"]:palette=5
	elif region in ["caribbean","malay","india","swahili"]:palette=7
	var r:Array=cells[palette]
	var sheet=Art.load_sheet("cliff_faces")
	var dims=Vector2(sheet.get_size())
	var offset=Vector2(r[0],r[1])/dims
	var crop=Vector2(r[2],r[3])/dims
	# A continuous strip along the exact escarpment indices. Three
	# columns form one span of the painting. Reverse direction on
	# alternating spans to keep the rock vein and grass line unbroken.
	var high:float=unit*(1.61 if palette==5 else (1.368 if palette in [4,7] else 1.171))
	var drop:float=unit*1.034
	var shade=PackedColorArray([Color(.073,.095,.118,.326)])
	var lit=PackedColorArray([Color(.974,.98,.973)])
	var edge=Vector2(1.6,3.8)
	for y in 32:
		for x in 32:
			if _bank_id(x,y) not in [0x48,0x49]:continue
			var a:float=_bank_touch(x,y,-1)
			var b:float=_bank_touch(x,y,1)
			var height=[a*.5,(a+b)*.125,b*.5]
			for half in 2:
				var u=x*2+half
				var l=Vector2(u*.5*unit,(y+height[half])*unit+drop)
				var t=Vector2((u+1)*.5*unit,(y+height[half+1])*unit+drop)
				var left_top=l-Vector2(0,high)
				var right_top=t-Vector2(0,high)
				var s0=.077+.845*(1.-absf(1.-float(u%12)/6.))
				var s1=.077+.845*(1.-absf(1.-float((u+1)%12)/6.))
				var uv=PackedVector2Array([offset+crop*Vector2(s0,.005),offset+crop*Vector2(s1,.005),offset+crop*Vector2(s1,.995),offset+crop*Vector2(s0,.995)])
				background.draw_polygon(PackedVector2Array([left_top+edge,right_top+edge,t+edge,l+edge]),shade,uv,sheet)
				background.draw_polygon(PackedVector2Array([left_top,right_top,t,l]),lit,uv,sheet)

# Keep the gate's own stone relief, except for the shield. Seville shares a
# building atlas with Lisbon but the arms above its portal are Castilian.
const Bearings=preload("res://hd/artbook.gd")
const COATS={
	"seville":["spain",.501,.418,.127,.240],
	"port_33":["netherlands",.499,.479,.126,.180],
	"port_29":["england",.501,.480,.152,.250],
}
func _gate_arms(item):
	if int(item.slot)!=5 or not COATS.has(port):return
	var details=COATS[port]
	var shield:Texture2D=Bearings.sample("crest/"+details[0])
	if not shield:return
	var box:Rect2=item.area
	var offset=Vector2(float(details[1]),float(details[2]))
	var dimension=box.size*Vector2(float(details[3]),float(details[4]))
	var center=box.position+box.size*offset
	var dest=Rect2((center-dimension*.5).round(),dimension)
	crown.draw_texture_rect(shield,Rect2(dest.position+Vector2(.4,1.25),dimension),false,Color(.24,.109,.047,.46))
	crown.draw_texture_rect(shield,dest,false,Color(.985,.934,.874))

func _read_gardens():
	var reg:Dictionary=GARDENS.data.get(port,{})
	var notes:Array=reg.get("trees",[])
	for t in notes:
		var idx=int(t[2])
		var dice=absi(roundi(float(t[0])*359.4+float(t[1])*620.5)+int(seed_value)*3+idx)
		var art=_tree_figure(idx,dice,false)
		var size=float(t[3])*unit*1.298
		var center=Vector2(t[0],t[1])*unit
		var height=clampf(size*art.get_height()/art.get_width(),.731*size,1.111*size)
		var width=clampf(height*art.get_width()/art.get_height(),size*.644,size)
		var area=Rect2(center-Vector2(width*.5,height),Vector2(width,height))
		trees.append([art,area,center])

func _trim_plant(center:Vector2,area:Rect2)->Rect2:
	# On streets with one tile between the door and an ornamental hedge,
	# give the hedge a low silhouette, and keep tall foliage to the sides.
	# Trim from its bottom edge so the planting stays in the original bed.
	var height=area.size.y
	var width=area.size.x
	for p in info.doors.values():
		var entry=Vector2(p[0]+.5,p[1]+.5)*unit
		if center.y<=entry.y-42. or absf(entry.x-center.x)>width*.5+11.:continue
		if center.y>entry.y:
			var keep=center.y-entry.y-4.
			if keep>=height:continue
			if keep>=unit*.642:
				height=minf(keep,height)
			else:
				width=minf(width,maxf(absf(entry.x-center.x)-10.,4.)*2.)
		elif entry.y<=center.y+unit*1.3125:
			width=minf(width,maxf(absf(entry.x-center.x)-10.,4.)*2.)
	width=minf(width,2.33*height)
	if width<area.size.x*.66:height=minf(height,2.21*width)
	return Rect2(center-Vector2(.5*width,height),Vector2(width,height))


const HERBARIUM=preload("res://hd/bloom.json")
const LANDRACE={
 "channel":4,"hanse":4,"nordic":4,"california":4,
 "ming":8,"joseon":8,"japan":8,"ryukyu":8,
 "caribbean":12,"india":12,"malay":12,"westafrica":12,"swahili":12,"gulf":12,"maghreb":12
}
const PERENNIALS={
 "iberia":[0,1,2,3],"adriatic":[2,3,0,2],"aegean":[2,2,3,1],"ottoman":[2,2,3,13],
 "channel":[4,5,6,7],"hanse":[4,4,6,7],"nordic":[7,5,7,4],"california":[2,3,4,3],
 "ming":[8,9,10,11],"japan":[10,10,11,9],"joseon":[8,10,10,11],"ryukyu":[9,10,12,14],
 "gulf":[13,13,13,12],"maghreb":[13,13,12,2],"india":[15,14,14,12],"malay":[14,15,14,15],
 "westafrica":[12,12,15,13],"swahili":[12,14,12,15],"caribbean":[14,14,15,12]
}
func _tree_figure(old:int,coin:int,hedge:bool)->Texture2D:
	if hedge:
		var tile=int(LANDRACE.get(district,0))+(coin%4)
		if district in ["gulf","maghreb"]:tile=12 if coin%4 else 15
		return Art.atlas("harbour_hedge",tile,HERBARIUM.data.harbour_hedge)
	if coin%5<=1:
		var alternative=int(PERENNIALS[district][coin%4])
		return Art.atlas("orchard_canopy",alternative,HERBARIUM.data.orchard_canopy)
	return Art.atlas("plants",old,Art.RECTS.data.plants)

func _low_plants():
	# Low ground cover is underneath people, with gaps around entrances.
	for entry in GARDENS.data.get(port,{}).get("patches",[]):
		var idx=int(entry[2])
		var src="meadow_spots" if idx<16 else "shore_tufts"
		var tex=Art.atlas(src,idx%16,HERBARIUM.data[src])
		var p=Vector2(entry[0],entry[1])*unit
		var size=unit*float(entry[3])
		var h=clampf(size*tex.get_height()/tex.get_width(),size*.345,size*.814)
		var rect=Rect2(p-Vector2(.5*size,h),Vector2(size,h))
		var proj=Vector2(1.5,h*.36)
		background.draw_texture_rect(tex,Rect2(rect.position+proj,Vector2(size,h*.775)),false,Color(.057,.111,.083,.42))
		background.draw_texture_rect(tex,rect,false,Color(.975,.993,.953,.968))

func _bridge(x:int,y:int)->bool:
	return _bank_id(x,y) in [0x40,0x41]
func _timbers(x:int,y:int)->bool:
	return _pier(x,y) or _bridge(x,y)
func _quay_style()->int:
	if district in ["ryukyu","ming","joseon"]:return 7
	if district in ["japan","malay"]:return 3
	if district in ["nordic","hanse"]:return 2
	if district in ["adriatic","aegean","ottoman"]:return 4
	if district in ["gulf","maghreb","swahili"]:return 5
	if district=="channel" and int(seed_value)%2==0:return 6
	if district in ["iberia","channel"]:return 0
	return 1
func _draw_aprons():
	var cells=HERBARIUM.data.quay_returns
	var pick=_quay_style()
	# Stand the beam on the boundary between the original plank and the first
	# water tile. The apron and foam rest on the water, not on the walking path.
	for y in 32:
		var x=0
		while x<32:
			if not _timbers(x,y) or _bank_id(x,y+1) not in [0x45,0x46,0x47,0x4a,0x4b]:
				x+=1
				continue
			var first=x
			while _timbers(x+1,y) and _bank_id(x+1,y+1) in [0x45,0x46,0x47,0x4a,0x4b]:x+=1
			var count=x-first+1
			var at=Vector2(unit*first,unit*(y+1))
			var length=count*unit
			var parts=ceili(length/(unit*2.9))
			var each=length/parts
			var code=pick if count>1 else (3 if pick==7 else mini(pick,2))
			var timber=Art.atlas("quay_returns",code,cells)
			var height=clampf(each*timber.get_height()/timber.get_width(),unit*.37,unit*.72)
			for j in parts:
				var pos=at+Vector2(j*each,-unit*.155)
				var area=Rect2(pos,Vector2(each+.8,height))
				var water=area.position+Vector2(0.,height*.81)
				background.draw_texture_rect(timber,Rect2(area.position+Vector2(.84,4.4),area.size),false,Color(.044,.101,.135,.643))
				background.draw_texture_rect(timber,area,false,Color(.912,.932,.964))
				var foam=Art.atlas("quay_returns",8+(first+3*y+j)%4,cells)
				background.draw_texture_rect(foam,Rect2(water-Vector2(2.,2.),Vector2(each+4.,unit*.451)),false,Color(.75,.915,1.,.687))
			if _bridge(first,y):
				_fitting(8,Vector2(first*unit+2.5,at.y+1.),unit*.301)
				_fitting(8,Vector2((x+1)*unit-2.5,at.y+1.),unit*.301)
			x+=1
	for y in 32:
		for x in 32:
			if not _bridge(x,y) or not _timbers(x,y+1) or (x+y)%2==0:continue
			if not _timbers(x-1,y):_fitting(8,Vector2(x*unit+2.,(y+.82)*unit),unit*.261)
			if not _timbers(x+1,y):_fitting(8,Vector2((x+1)*unit-2.,(y+.82)*unit),unit*.261)
