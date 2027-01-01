extends RefCounted
## All positions are derived from the host street and shop tables. Drawing
## reads the collision mask, never the other way round.
const Art=preload("res://hd/bank.gd")
const Waves=preload("res://hd/ocean.gd")
const Terrain=preload("res://hd/roadstead.gdshader")
const Canopy=preload("res://hd/depth_groves.gdshader")
const Fronts=preload("res://hd/portico.gd")
var artwork
const Dressing=preload("res://hd/tidal_yards.gd")
var stock=Dressing.new()
var harbour=preload("res://hd/tideway.gd").new()
# Greenery, paving, deck boards and water are four independent coordinates.
# The eight base families have local exceptions for building traditions.
const HARBOR_PAINT={
	"ming":Vector4(0,.452,0,.27),"joseon":Vector4(0,.657,0,.514),
	"japan":Vector4(0,.697,3,.36),"ryukyu":Vector4(0,.388,3,.03),
	"iberia":Vector4(3,.166,0,.294),"adriatic":Vector4(3,.371,0,.191),"aegean":Vector4(3,.171,0,.085),"ottoman":Vector4(3,.212,0,.163),
	"channel":Vector4(2,.52,2,.532),"hanse":Vector4(2,.757,2,.74),"nordic":Vector4(2,.862,2,.97),
	"gulf":Vector4(3,.127,0,0),"maghreb":Vector4(3,.173,0,.144),
	"westafrica":Vector4(3,.263,3,.317),"swahili":Vector4(0,.137,0,.064),
	"caribbean":Vector4(0,.193,3,.0),"india":Vector4(0,.42,3,.16),"malay":Vector4(0,.489,3,.0),
	"california":Vector4(3,.73,2,.494)
}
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
var crown:Node2D
var light:Node2D
var surface:=ShaderMaterial.new()

var leaf:=ShaderMaterial.new()
var ui
const GARDENS=preload("res://hd/groves.json")
const Halls=preload("res://hd/transepts.json")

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
	_generous_roofs()
	artwork.pitch_roofs(self)
	_read_trees()
	stock.arrange(self)
	harbour.fit(self)
	_coast_barns()
	var rect:TextureRect=ui._town_map_rect
	background=_layer("Quayside",_draw_base,0)
	harbour.prepare(background)
	shadow_floor=_layer("Cast",_display_sun,1)
	sun.install(shadow_floor,board_size,_throw,Waves.grain())
	masonry=_layer("Houses",_draw_blocks,2)
	crown=_layer("CoatOfArms",_draw_upper)
	var lip=_layer("NorthOverhang",_empty)
	lip.reparent(crown,false)
	artwork.install(designs,masonry,lip)
	old_filter=ui._actor_layer.texture_filter
	ui._actor_layer.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	_cache_yards()
	low_branches=_layer("LowerGroves",_draw_back_row,3)
	low_branches.material=ShaderMaterial.new()
	low_branches.material.shader=preload("res://hd/below_groves.gdshader")
	feet_layer=_layer("BootShadows",_draw_steps,4)
	over=_layer("Canopy",_empty)
	leaf.shader=Canopy
	_install_street_front()
	light=_layer("Evening",_draw_glows)
	lamps.install(self)
	leaf.set_shader_parameter("embers",lamps.hearth)
	low_branches.material.set_shader_parameter("embers",lamps.hearth)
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
	surface.set_shader_parameter("date_ochre",1. if district=="gulf" or district=="maghreb" else .0)
	surface.set_shader_parameter("flecks",Waves.grain())
	surface.set_shader_parameter("map_cells",ground_texture)
	surface.set_shader_parameter("sea_paper",Art.load_sheet("harbour_swell"))
	surface.set_shader_parameter("plants_ground",Art.load_sheet("tidal_earth"))
	surface.set_shader_parameter("sun_grass",Art.load_sheet("ferry_sward"))
	surface.set_shader_parameter("stone_wood",Art.load_sheet("quay_stone"))
	surface.set_shader_parameter("quay",HARBOR_PAINT[district])
	surface.set_shader_parameter("blended",ground_texture)
	surface.set_shader_parameter("terrain",Art.load_sheet("terrain"))
	surface.set_shader_parameter("coast",Art.load_sheet("road_estuary"))
	surface.set_shader_parameter("materials",Vector2(paint[0],paint[1]))
	surface.set_shader_parameter("coast_seed",seed_value*.63)
	surface.set_shader_parameter("season",PASTURES[district])
	surface.set_shader_parameter("yards",_door_yards())
	surface.set_shader_parameter("trail",_wear_trail(pixels))
	surface.set_shader_parameter("original_soil",_soil_map())
	surface.set_shader_parameter("earth_mix",1. if int(info.tileset) in [2,3,5,6] else .0)
	ui._town_map_rect.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR


# A faint worn trail only on maps without drawn, paved streets. Costs
# derive from the unchanged street grid. An impassable wall, bush, doorway
# or closed private yard can never be turned into a shortcut by the artist.
func _soil_map()->ImageTexture:
	# 10..15 are ochre earth, 16..1A green, 20..2F small variations in
	# sward. Fill masked street areas from the nearest known piece of ground.
	var mt=Image.create(32,32,false,Image.FORMAT_R8)
	var sample=PackedInt32Array()
	sample.resize(1024)
	sample.fill(-1)
	var seeds=PackedInt32Array()
	for i in 1024:
		var t:int=ui._md_tiles[i]
		if t>=0x10 and t<=0x15 or t>=0x30 and t<=0x37:sample[i]=0
		elif t>=0x16 and t<=0x1a or t>=0x20 and t<=0x2f:sample[i]=1
		elif t>=0x71 and t<=0x7e:sample[i]=1
		if sample[i]!=-1:seeds.append(i)
	var head=0
	while head<seeds.size():
		var n=seeds[head]
		head+=1
		for j in [n-1,n+1,n-32,n+32]:
			if j<0 or j>=1024 or absi(j%32-n%32)>1 or sample[j]!=-1:continue
			sample[j]=sample[n]
			seeds.append(j)
	for i in 1024:mt.set_pixel(i%32,i/32,Color(float(sample[i]),0.,0.))
	return ImageTexture.create_from_image(mt)

func _wear_trail(cells:Image)->ImageTexture:
	var mat=Image.create(32,32,false,Image.FORMAT_R8)
	mat.fill(Color.BLACK)
	var streets=0
	for j in 32:
		for i in 32:
			if cells.get_pixel(i,j).g>.5:streets+=1
	if streets>info.doors.size()+15 or district=="california":
		return ImageTexture.create_from_image(mat)
	var steps=AStarGrid2D.new()
	steps.region=Rect2i(0,0,32,32)
	steps.cell_size=Vector2.ONE
	steps.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	steps.update()
	var targets=[]
	var origin=Vector2i(-1,-1)
	for j in 32:
		for i in 32:
			var voxel=Vector2i(i,j)
			var a=cells.get_pixelv(voxel)
			if a.r>.5 or not ui._is_tile_walkable(i,j) or not ui._is_player_street_cell(voxel):
				steps.set_point_solid(voxel)
			elif a.b>.25:steps.set_point_weight_scale(voxel,2.31)
			else:steps.set_point_weight_scale(voxel,.992+.064*sin(.92*i+j*1.14))
	for node in ui.buildings:
		var pos:Vector2i=node.approach_cell
		if not steps.is_in_boundsv(pos) or steps.is_point_solid(pos):continue
		if int(node.rom_slot)==3:origin=pos
		targets.append(pos)
	while targets.size()>1:
		var best=99999
		var a=Vector2i.ZERO
		var b=Vector2i.ZERO
		for i:Vector2i in targets:
			var other=origin
			if origin.x<0:other=targets[0]
			if i==other:continue
			var d=i.distance_squared_to(other)
			if d<best:
				best=d
				a=other
				b=i
		if best==99999:break
		for step:Vector2i in steps.get_id_path(a,b):
			if cells.get_pixelv(step).b<.5:
				mat.set_pixelv(step,Color(1.,0.,0.))
				steps.set_point_weight_scale(step,.515)
		targets.erase(b)
		if origin.x<0:origin=a
	return ImageTexture.create_from_image(mat)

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

func _generous_roofs():
	# Larger illustrated overhangs, anchored on the existing door pivot. No
	# wall, sign, corridor, lot, mask cutline or walking cell is redefined.
	for house in designs:
		if house.parts.size()!=1 or house.has("castle") or house.has("timber") or not house.platform.get("steps",[]).is_empty():continue
		var piece=house.parts[0]
		if piece.has("cells"):continue
		var ref:Rect2=piece.dest
		var sill:Vector2=house.axis
		var tall=district=="japan" and house.slot in [0,1,4] and piece.name in ["dejima","hirado"]
		var high=1. if not tall else 1.325
		var beyond=.162 if ref.size.x<unit*3.6 else .207
		if district=="japan":beyond=.246
		if district=="california":beyond=.101
		var scale_factor=minf(1.16,1.+beyond*unit*2./ref.size.x)
		if tall and port=="nagasaki":
			scale_factor=1.153 if house.slot==1 else (1.233 if house.slot==0 else 1.167)
			high=clampf((house.lot.size.y*1.337)/ref.size.y,1.,1.34)
		else:
			# The abutment and doorway stay fixed. Keep the ridge low
			# where another lot or a public way runs immediately behind it.
			high=maxf(scale_factor,minf(high,1.21))
		if district in ["channel","hanse"] and house.slot in [4,8]:
			scale_factor=maxf(1.193,scale_factor)
			high=maxf(1.174,high)
		if piece.name=="gironde":
			scale_factor=1.239 if house.slot!=0 else 1.312
			high=1.244 if house.slot!=3 else 1.155
		if piece.name=="shatt":
			high=1.207 if house.slot!=3 else 1.063
			scale_factor=1.154
		for room in [1.,.66,.333]:
			var factor=Vector2.ONE.lerp(Vector2(scale_factor,high),room)
			var generous=Rect2(sill-(sill-ref.position)*factor,ref.size*factor)
			if generous.position.x<.0 or generous.position.y<.0 or generous.end.x>board_size.x:continue
			var clear=true
			for other in designs:
				if other.key==house.key:continue
				if other.lot.grow(.063*unit).intersects(generous):clear=false
				for part in other.parts:
					if generous.grow(.065*unit).intersects(part.dest):clear=false
				if generous.grow(3.).intersects(sign_rect(other)):clear=false
				if generous.intersects(Rect2(other.gate-.58*unit,other.y-.24*unit,1.16*unit,unit*1.24)):clear=false
			if not clear:continue
			piece.dest=generous
			house.area=generous
			house.roof=house.line-generous.position.y
			house.axis=piece.dest.position+piece.dest.size*piece.pivot
			break

func _read_doors():
	artwork=Fronts.new(info,port,district,unit,log_warnings)
	door_count=0
	for slot:String in info.houses:
		designs.append(artwork.add_lot(slot))
		door_count+=1
	if port=="port_122":door_count+=1
	designs.sort_custom(func(a,b):return a.y<b.y)

# Root checks use the same tile IDs as the shore. A crown can cover the
# captain, but the foot of a trunk never grows out of a wall or a landing.
const BIOMES={
	"iberia":[0,1,0,2,3,5,3,7],"adriatic":[0,1,2,2,5,7,0,3],
	"aegean":[0,0,1,2,7,3],"channel":[4,5,7,4,7,5],
	"hanse":[4,6,7,4,5,6,5],"nordic":[6,6,5,6,7,4],
	"ming":[8,8,11,10,9,8,11],"japan":[9,9,10,8,11],
	"joseon":[9,10,11,8,9,6],"ryukyu":[8,11,9,11],
	"ottoman":[0,1,2,0,2,3],"california":[0,0,5,5],
	"gulf":[12,12,13,12],"maghreb":[12,0,12,13,3,2],
	"caribbean":[16,17,19,20,18,23,16,21],"westafrica":[14,12,15,16,13,14],
	"swahili":[16,17,14,12,18,22],"india":[19,22,20,16,17,20],
	"malay":[17,18,19,23,22,16,18]
}
var gates=[]
var sites=[]
var roots_conflict=0
func _nag_tree(id:int,x:float,y:float,span:float):
	var t=harbour.piece("ferry_gardens",id)
	var p=Vector2(x,y)*unit
	var size=Vector2(1.,t.get_height()/float(t.get_width()))*span*unit
	if not _on_land(p):return
	var box=Rect2(p-Vector2(size.x*.50,size.y),size)
	for b in designs:
		if box.intersects(sign_rect(b).grow(2.5)):return
		if box.intersects(Rect2(b.gate-.66*unit,b.y-unit*.93,1.32*unit,2.08*unit)):return
		if b.area.grow(-8.).has_point(p):return
	trees.append([t,box,p,"ferry_gardens",id])
func _nagasaki_courts():
	# Old stands of bamboo behind the sake tavern; separate the lanes
	# with narrow clumps instead of a repeated line of miniature pines.
	for v in [[1,1.97,3.81,5.69],[2,5.1,3.05,3.78],[5,10.07,2.187,5.048],[4,13.65,3.09,4.07],
			[3,17.32,3.43,4.091],[2,20.331,3.692,4.48],[3,23.403,2.054,3.724],[0,29.44,3.155,4.287],
			[4,31.44,6.317,4.643],[2,29.607,8.67,4.068],[5,31.67,11.183,4.874],
			[2,1.926,8.728,3.671],[0,8.947,8.554,4.051],[4,15.441,8.637,2.753],
			[1,23.539,9.61,3.176],[2,3.351,12.97,3.828],[1,1.294,14.3,4.512],
			[4,15.649,14.242,3.041],[2,22.941,15.068,2.289],[3,30.852,14.519,2.756],
			[0,21.942,19.873,3.275],[4,9.624,19.768,2.58],[2,27.479,19.931,2.488]]:
		_nag_tree(v[0],v[1],v[2],v[3])
func _read_trees():
	for d in info.doors.values():
		gates.append(Vector2((d[0]+.5)*unit,d[1]*unit))
	for h in designs:
		for piece in h.parts:sites.append(piece.dest)
	if port=="nagasaki":
		_nagasaki_courts()
		trees.sort_custom(func(a,b):return a[2].y<b[2].y)
		return
	for data in info.plants:
		var key=absi(int(data[4])*937+int(data[0])*22+int(seed_value)*121+int(data[1])*89)
		var poly=Vector2(data[0]+.5*data[2],data[1]+data[3]-.046)*unit
		var w=float(data[2])
		var h=float(data[3])
		var hedge=h<1.01 and w>=2.
		if hedge:
			var pieces=2 if w==2. else 3
			for i in pieces:
				var xx=unit*(i-(pieces-1.)*.5)*.923
				var a=poly+Vector2(xx,sin(i*4.3)*3.)
				_plant(a,1.256,key+19*i,true,false)
		else:
			var span=clampf(maxf(w*.986,h*.955),1.341,3.3)
			_plant(poly,span,key,false,false)
	for g in GARDENS.data.get(port,{}).get("trees",[]):
		var key=absi(roundi(float(g[0])*359.4+float(g[1])*620.5)+int(seed_value)*3+int(g[2]))
		_plant(Vector2(g[0],g[1])*unit,float(g[3])*1.255,key,false,true)
	# Larger trees grow by the yards rather than over the approach
	# to a building. _plant also checks the actual distribution of roads.
	var perimeter={
		"nagasaki":[[1.84,7.6,2.37],[11.18,4.89,2.46],[20.6,2.79,2.61],[16.14,15.04,1.85],[31.2,17.83,2.246],[3.44,11.85,1.96]],
		"basra":[[10.9,3.47,2.8],[2.64,11.13,2.42],[13.47,13.39,2.11],[5.86,22.2,2.64],[22.25,16.72,2.19],[29.1,29.18,2.195],[2.21,30.19,3.08]],
		"bordeaux":[[1.57,12.4,2.18],[25.37,3.47,2.69],[8.14,3.26,2.16],[17.,7.8,1.83],[28.6,21.26,2.39],[2.73,18.,2.36]],
		"port_122":[[6.08,3.89,2.6],[17.21,3.2,2.69],[25.5,5.6,2.63],[1.65,18.79,2.216],[16.04,18.13,2.15],[29.72,17.48,2.48]]
	}
	for v in perimeter.get(port,[]):
		var id=absi(roundi(float(v[0])*218.43+float(v[1])*741.31)+int(seed_value)*113)
		_plant(Vector2(v[0],v[1])*unit,float(v[2]),id,false,true)
	_bastion_flowers()
	_churchyards()
	trees.sort_custom(func(a,b):return a[2].y<b[2].y)
func _churchyards():
	# Shallow flowering verge at the stone plinth only. Keep church doors,
	# walkable lanes and all badge posts clear.
	for b in designs:
		if not b.has("crossbar") or b.slot!=10:continue
		var r:Rect2=b.crossbar
		for left in [true,false]:
			var length=b.area.position.x-r.position.x if left else r.end.x-b.area.end.x
			if length<.96*unit:continue
			var key=int(seed_value)*173+int(b.y)+int(left)*167
			var center=(b.area.position.x+r.position.x)*.5 if left else (b.area.end.x+r.end.x)*.5
			var root=Vector2(center+float(key%5)-2.+(.12 if left else -.129)*length,r.end.y+unit*.24)
			if not _on_land(root):continue
			var size=minf(length*.89,unit*(.649+.082*(key%4)))
			var slot=[7,5,7,7,10,7,7,5,7][int(key*3+seed_value*7.+int(left)*2)%9]
			var family="arbor"
			var tex=Art.atlas("road_arbor",slot,Fronts.RECT.data.arbor)
			var h=size*tex.get_height()/tex.get_width()*.87
			if district in ["gulf","swahili","ottoman","maghreb","india"]:
				family="orchard"
				slot=1
				tex=Art.atlas("road_orchard",slot,Fronts.RECT.data.orchard)
				h=size*tex.get_height()/tex.get_width()*.805
			var ok=true
			for tree in trees:
				if root.distance_to(tree[2])<.38*(tree[1].size.x+size):ok=false;break
			if ok:trees.append([tex,Rect2(root-Vector2(size*.5,h),Vector2(size,h)),root,family,slot])

func _bastion_flowers():
	if port not in ["seville","port_08","port_29","port_33","istanbul","port_136"]:return
	var y=int(info.doors["5"][1])
	var center=info.doors["5"][0]+.5
	var n=0
	for x in 32:
		var separation=absf(x+.5-center)
		if separation<1.65 or separation>9.56 or not _wall_tile(x,y):continue
		var pt=Vector2(x+.5,y+.975)*unit
		var id=([7,5,7,7,10,5] if region!="ming" else [11,11,8,10,8,11])[n%6]
		var tex=Art.atlas("road_arbor",id,Fronts.RECT.data.arbor)
		var w=unit*(1.27+sin(n*2.31)*.089)
		var h=w*float(tex.get_height())/tex.get_width()
		trees.append([tex,Rect2(pt-Vector2(w*.5,h),Vector2(w,h)),pt,"arbor",id])
		n+=1
func _on_land(p:Vector2)->bool:
	var cell=Vector2i((p/unit).floor())
	var t=_bank_id(cell.x,cell.y)
	if t<0 or (t>=0x38 and t<=0x4b and t not in [0x3e,0x3f]):return false
	if t in [0x1b,0x1c,0x1d,0x1e,0x1f,0x89,0x8a,0x8b]:return false
	if t>=0x50 and t<0x89 and not ui._is_tile_walkable(cell.x,cell.y):return false
	if port=="port_122":
		for b in [[12,5,3],[18,6,4],[17,13,3],[10,18,3],[23,17,3]]:
			if Rect2(b[0]*unit,b[1]*unit,b[2]*unit,3.*unit).has_point(p):return false
	return true

func _plant(root:Vector2,span:float,key:int,low:bool,free:bool):
	var choices=BIOMES[district]
	var n=choices[key%choices.size()]
	if low:
		if district in ["adriatic","iberia","aegean","channel","hanse","nordic","ottoman","california"]:n=[7,7,5,10][key%4]
		if district in ["japan","ming","ryukyu","joseon"]:n=[8,11,11,10][key%4]
		if n>=12:n=13 if district in ["gulf","maghreb","westafrica"] else 21
	var name="arbor" if n<12 else "orchard"
	if not Fronts.RECT.data.has(name):
		name="arbor"
		n=[0,3,4,11][key%4]
	var tex=Art.atlas("road_"+name,n%12,Fronts.RECT.data[name])
	# Restrict tropical, dry and Pacific districts to local trees. A low
	# patch still uses the local ground plants and never grows into a fir.
	var outer=-1
	var on_shore=-1
	if district=="california":
		on_shore=([1,2,3,1][key%4] if low else [-1,1,-1,3,-1,0,-1][key%7])
		if on_shore<0:outer=[0,1,2,1,3,0,1][(key/7)%7]
	elif district=="gulf":
		on_shore=([6,7,6,7][key%4] if low else [4,-1,7,-1,4,-1][key%6])
		if on_shore<0:outer=[4,5,6][(key/6)%3]
	elif district=="maghreb" and n==12:outer=4 if key%2==0 else 5
	elif district in ["ming","japan","joseon","ryukyu"] and n in [8,11] and key%3!=2:outer=7
	elif district=="channel" and n==5 and not low and key%3==0:on_shore=0
	var sheet=name
	var index=n%12
	if outer>=0:
		tex=Dressing.get_art("tide_pile",outer)
		sheet="tide_pile"
		index=outer
	if on_shore>=0:
		tex=Dressing.get_art("coastal_garden",on_shore)
		sheet="coastal_garden"
		index=on_shore
	if not low:
		var special=-1
		if district=="japan":
			special=[0,1,4,3,1,2,2][key%7]
		elif district in ["ming","joseon"] and n in [8,9,10,11]:
			special=[1,4,2,2,3,4][key%6]
		elif district in ["channel","hanse","iberia","adriatic","aegean"] and key%3==0:
			special=5
		if special>=0:
			index=special
			sheet="ferry_gardens"
			tex=harbour.piece(sheet,index)
	var ratio=float(tex.get_height())/tex.get_width()
	var wide=span*unit*(1.08 if low else 1.38)
	if on_shore in [1,2,3,6] and not low:wide*=.758
	if on_shore==4:wide*=1.115
	if on_shore==0:wide*=1.067
	if not low and district!="california":wide*=1.201 if district!="gulf" else 1.257
	var sz=Vector2(1.,ratio)*wide
	if ratio>1.18:sz*=minf(1.,1.315/ratio)
	if not _on_land(root):
		var ok=false
		for off in [Vector2(0,-.54),Vector2(-.354,-.213),Vector2(.354,-.213),Vector2(0,-.86)]:
			var candidate=root+off*unit
			if _on_land(candidate):
				root=candidate
				ok=true
				break
		if not ok:
			roots_conflict+=1
			return
	for b:Rect2 in sites:
		if b.grow(.035*unit).has_point(root):
			roots_conflict+=1
			return
		if root.y<=b.end.y and root.y>b.position.y:
			var room=absf(root.x-b.get_center().x)-b.size.x*.5
			if room<sz.x*.44:sz*=clampf(2.08*room/sz.x,.0,1.)
	# Cap the crown beside a pier so that a tree on the bank does not
	# read as one planted through the boards. The bank still has its roots.
	var near_cell:=Vector2i((root/unit).floor())
	if _timbers(near_cell.x,near_cell.y-1):
		sz*=minf(1.,unit*1.09/sz.y)
	if _timbers(near_cell.x-1,near_cell.y) or _timbers(near_cell.x+1,near_cell.y):
		sz*=minf(1.,unit*1.245/sz.x)
	for location in gates:
		var gap=root.y-location.y
		var side=absf(root.x-location.x)
		if gap<-.455*unit or gap>sz.y+unit*1.3:continue
		var clear=side-13.
		if clear>=.5*sz.x:continue
		var keep=maxf(clear*2./sz.x,(gap-1.04*unit)/sz.y)
		sz*=clampf(keep,.0,1.)
	if sz.y<.55*unit or sz.x<.48*unit:return
	if free:
		for t in trees:
			if root.distance_to(t[2])<.35*minf(t[1].size.x,sz.x):return
	var area=Rect2(root-Vector2(sz.x*.5,sz.y),sz)
	if outer==4:
		var proposed=area
		proposed.position.x+=sz.x*.194
		var ok=true
		for b:Rect2 in sites:
			if proposed.intersects(b):ok=false
		if ok:area=proposed
	trees.append([tex,area,root,sheet,index])

# Street lights remain in map coordinates. No input,
# collision or drawing order depends on where a shadow falls.
var shadow_floor:Node2D
var lamps=preload("res://hd/lamplighter.gd").new()
var sun=preload("res://hd/street_sun.gd").new()
var granaries:Array=[]
func _display_sun():
	shadow_floor.draw_texture_rect(sun.mask.get_texture(),Rect2(Vector2.ZERO,board_size),false)
func _throw():
	sun.reset()
	sun.architecture(designs)
	for shed in granaries:
		if shed[2]:
			sun.prop(shed[0],shed[1],.78)
		else:sun.shed(shed[1])
	sun.yard(stock)
	for obj in harbour.gear:sun.prop(obj.tex,obj.area,.784,.062)
	for tree in trees:sun.plant(tree[0],tree[1],tree[3],tree[4])
func _draw_sheds():
	for shed in granaries:masonry.draw_texture_rect(shed[0],shed[1],false,Art.tint(time))
func _draw_base():
	_low_plants()
	_draw_castle()
	_draw_banks()
	stock.revetments(self,background)
	harbour.draw_inlets(background)
	_draw_aprons()
	_draw_jetty()
	harbour.in_water(self,background)
	_draw_wings()
	_stairs()
	for b in designs:
		var a:Rect2=b.area
		if b.has("timber"):continue
		# Real narrow stone sill at the historical approach.
		var pos:=Vector2(b.gate,b.y)
		var timber=int(info.tileset) in [2,3,5]
		var extent=10.8 if timber else 15.
		background.draw_rect(Rect2(pos-Vector2(extent,3.9),Vector2(2.*extent,6.)),Color("4b321b" if timber else "70614b"))
		background.draw_rect(Rect2(pos-Vector2(extent,3.9),Vector2(2.*extent,3.8)),Color("af7447" if timber else "cbbda0"))

func _stairs():
	if not Art.RECTS.data.has("porch_parts"):return
	for house in designs:
		if house.has("timber"):continue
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
func _coast_barns():
	if not Art.RECTS.data.has("cali_granary"):return
	var c=Art.RECTS.data.cali_granary
	var homes=[]
	if district=="california":
		homes=[[12,5,3,0],[18,6,4,1],[17,13,3,2],[10,18,3,3],[23,17,3,4]]
	for hut in homes:
		var loc=Vector2(hut[0]*unit+1.,(hut[1]-.5)*unit)
		var size=Vector2(hut[2]*unit-2.,3.5*unit-2.)
		var tile=Art.atlas("cali_granary",hut[3],c)
		if hut[3] in [0,1,2,4]:
			var art_id=[3,4,3,4,5][hut[3]]
			tile=Art.atlas("road_tule",art_id,Fronts.RECT.data.tule)
			if hut[3]==2:
				size+=Vector2(5.,-9.)
				loc+=Vector2(-2.5,9.)
		granaries.append([tile,Rect2(loc,size),false])
	if int(info.tileset)==2:
		var cactus=Art.atlas("cali_granary",5,c)
		for y in 32:
			for x in 32:
				if _bank_id(x,y)!=0x72 or _bank_id(x,y-1)!=0x71:continue
				var foot:=Vector2((x+.5)*unit,(y+.98)*unit)
				var span:=Vector2(unit*1.10,unit*1.88)
				granaries.append([cactus,Rect2(foot-Vector2(span.x*.5,span.y),span),true])

func _empty():pass
func _draw_blocks():_draw_sheds()
func _draw_upper():
	for house in designs:_gate_arms(house)
# The same rectangle drives rendering and the port visibility checks.
# Clearance surveyed against the painted leaves at these actual doorways.
# x = side and jamb-to-inner-edge gap at 32 units per cell. y = setback
# on a deep raised landing. Only the painted post moves, never the gate.
const JAMB_GAPS={
	"istanbul":{5:Vector2(-22,0)},
	"port_03":{10:Vector2(19,0), 6:Vector2(24,0)},
	"port_05":{0:Vector2(-27,0)},
	"port_08":{0:Vector2(-28,0)},
	"port_11":{9:Vector2(-26,0)},
	"port_12":{1:Vector2(-46.5,0)},
	"port_13":{8:Vector2(-20,4)},
	"bordeaux":{10:Vector2(15.5,0)},
	"port_34":{8:Vector2(-15.5,0)},
	"port_54":{0:Vector2(-27,0), 2:Vector2(-39,0)},
	"port_58":{10:Vector2(-31,0), 4:Vector2(-31,-12), 11:Vector2(16,0)},
	"port_63":{6:Vector2(-20,-12), 11:Vector2(14.5,-13)},
	"port_64":{9:Vector2(-24,-12)},
	"port_69":{9:Vector2(19,0)},
	"massawa":{10:Vector2(-26,0), 4:Vector2(-27,0), 9:Vector2(-24,0)},
	"basra":{10:Vector2(-13.5,0)},
	"port_83":{2:Vector2(-21,0)},
	"port_141":{6:Vector2(-19,0)},
	"port_143":{4:Vector2(-15.5,-18)},
}
func sign_rect(b:Dictionary, fitted:=true)->Rect2:
	var a:Rect2=b.area
	var side:=clampf(a.size.x*.219,21.,26.)
	var x:float=a.position.x-4.
	if not b.has("castle") and not b.has("cross"):x=b.lot.position.x-.6
	if b.has("castle"):x=b.gate-1.55*unit-side*.57
	if b.gate-x<side+6.:x=a.end.x-side-.04*side
	var foot:=Vector2(x+side*.5,b.y+1.)
	var fixed_point:Array=b.platform.get("post",[])
	if not fixed_point.is_empty():
		foot=Vector2(float(fixed_point[0])+.5,float(fixed_point[1])+.73)*unit
		side=unit*.758
	if fitted and JAMB_GAPS.has(port) and JAMB_GAPS[port].has(b.slot):
		var gap:Vector2=JAMB_GAPS[port][b.slot]*(unit/32.)
		foot.x=b.gate+gap.x+signf(gap.x)*side*.5
		foot.y+=gap.y
	foot.x=clampf(foot.x,side*.55,board_size.x-side*.55)
	return Rect2(foot-Vector2(side*.5,side+7.5),Vector2.ONE*side)
# Santa Barbara has a second path back to the supply beach. It faces
# south, unlike the buildings. Stand the pointer just beside the exit.
func shore_rect()->Rect2:
	var approach:Array=info.doors["7"]
	var centre:=Vector2(float(approach[0])+1.22,float(approach[1])+1.03)*unit
	var span:=Vector2.ONE*unit*.65
	return Rect2(centre-span*.5,span)

func _shore_post(sign:Node2D):
	var plate:=shore_rect()
	var foot:=plate.get_center()+Vector2(0.,19.5)
	sign.draw_set_transform(foot+Vector2(1.2,.7),0.,Vector2(1.,.26))
	sign.draw_circle(Vector2.ZERO,10.3,Color(.105,.07,.04,.39),true,-1.,true)
	sign.draw_set_transform(Vector2.ZERO)
	sign.draw_line(foot-Vector2(0.,14.),foot,Color("52341e"),5.5,true)
	sign.draw_line(foot-Vector2(1.,13.),foot-Vector2(1.,1.),Color("b58146"),1.65,true)
	var p:=plate.get_center()
	sign.draw_colored_polygon(PackedVector2Array([p+Vector2(-21.5,1.),p+Vector2(-10.,-8.5),p+Vector2(-7.,8.5)]),Color("593821"))
	sign.draw_colored_polygon(PackedVector2Array([p+Vector2(-18.8,.7),p+Vector2(-10.,-5.9),p+Vector2(-10.,5.8)]),Color("e8ac50"))
	sign.draw_texture_rect(Art.atlas("signs",3,Art.RECTS.data.signs),plate,false)
	sign.draw_line(foot-Vector2(2.8,1.),foot+Vector2(2.8,-1.),Color("382419"),1.7,true)

# The badge keeps its measured size and x/y, regardless of the frame.
# These are inner apertures in the painted supports. A hanging bracket
# must touch the side of the house. Rustic posts must reach the ground.
const SLOTS=[[230.,292.,269.],[190.,339.,273.],[223.,314.,286.],[220.,297.,291.]]
func post_type(b,panel:Rect2)->int:
	# The stairs of a raised house are not the facade. A plaque on the
	# apron has its own wooden standard, as it does on the other islands.
	if not b.platform.get("post",[]).is_empty() and b.area.end.y-b.y>unit*.5:return 3
	# A sign lifted above the plinth needs a bracket, not a floating foot.
	if b.platform.get("post",[]).is_empty() and panel.end.y+unit*.38<b.y:return 1
	if district in ["japan","ming","joseon","ryukyu"]:return 0
	if district in ["gulf","ottoman","maghreb"]:return 2
	if district in ["channel","hanse","nordic","iberia","aegean","adriatic"]:
		var bolt=panel.get_center()+Vector2(.941 if panel.get_center().x<b.gate else -.941,-.773)*panel.size.x
		if b.area.grow(2.).has_point(bolt) and absf(bolt.x-b.gate)>.153*unit:return 1
	return 3
func mounting(b:Dictionary):
	var panel=sign_rect(b)
	var origin=panel.get_center()
	var side=panel.size.x
	var id=post_type(b,panel)
	var values=SLOTS[id]
	var tex=harbour.piece("ferry_posts",id)
	var scale2=side/values[2]
	var point=Vector2(values[0],values[1])
	var flip=(origin.x>b.gate and id==1) or (origin.x<b.gate and id==3)
	var target=Rect2(-point*scale2,tex.get_size()*scale2)
	var reach=target
	if flip:reach.position.x=-target.end.x
	reach.position+=origin
	# A bolt/rope can extend beyond its painted panel. Shorten only the
	# outer rails near a door or the map margin. Panel size stays fixed.
	var limit=Rect2(.5,.0,board_size.x-1.,board_size.y)
	for gate in gates:
		var corridor=Rect2(gate-Vector2(11.6,30.),Vector2(23.2,46.))
		if not reach.intersects(corridor):continue
		if origin.x<gate.x:
			limit.end.x=minf(limit.end.x,corridor.position.x)
		else:
			var end=limit.end.x
			limit.position.x=maxf(limit.position.x,corridor.end.x)
			limit.end.x=end
	var fixed=limit.intersection(reach)
	fixed=fixed.merge(panel)
	var use_rect=fixed
	use_rect.position-=origin
	if flip:use_rect.position.x=-use_rect.end.x
	return [tex,target,origin,flip,id,fixed,use_rect]
func _hang(sign:Node2D,frame,dy:float,tint:Color):
	var r:Rect2=frame[1]
	var use_box:Rect2=frame[6]
	var tex:AtlasTexture=frame[0]
	if r.is_equal_approx(use_box):
		sign.draw_texture_rect(tex,Rect2(r.position+Vector2(0.,dy),r.size),false,tint)
		return
	# Three slices retain the full-size square badge and the top bar.
	# Only the two edges need adapting to the actual available space.
	var d=SLOTS[frame[4]]
	var cap=r.size.x*d[2]/float(tex.get_width())*.47
	var from=[r.position.x,-cap,cap,r.end.x]
	var to=[use_box.position.x,-cap,cap,use_box.end.x]
	var scale_x=tex.get_width()/r.size.x
	for i in 3:
		var len0=to[i+1]-to[i]
		if len0<=.01:continue
		var fragment=Rect2(tex.region.position.x+(from[i]-r.position.x)*scale_x,tex.region.position.y,(from[i+1]-from[i])*scale_x,tex.region.size.y)
		var area=Rect2(to[i],use_box.position.y+dy,len0,use_box.size.y)
		sign.draw_texture_rect_region(tex.atlas,area,fragment,tint,false,false)
func _draw_icons(sign:Node2D,items:Array):
	for fixture in items:
		var b=fixture[0]
		if b==null:
			_shore_post(sign)
			continue
		var panel:Rect2=sign_rect(b)
		var side:float=panel.size.x
		var frame=fixture[1]
		var bounds:Rect2=frame[5]
		if frame[4]!=1:
			var foot=Vector2(bounds.get_center().x,bounds.end.y-1.15)
			sign.draw_set_transform(foot+Vector2(1.21,.43),0.,Vector2(1.,.261))
			sign.draw_circle(Vector2.ZERO,side*.583,Color(.154,.077,.033,.328),true,-1.,true)
		sign.draw_set_transform(frame[2],0.,Vector2(-1. if frame[3] else 1.,1.))
		_hang(sign,frame,1.46,Color(.072,.042,.033,.467))
		_hang(sign,frame,0.,Color.WHITE)
		sign.draw_set_transform_matrix(Transform2D.IDENTITY)
		sign.draw_texture_rect(b.badge,panel,false)
# Keep plants on both sides of the walkers. The front pass interleaves
# fixtures at their ground contact, not at the top of the painted icon.
# Draw runs are built once on entry and share the same foliage material.
var floor_order=[]
var low_branches:Node2D
var sign_runs:Array[Node2D]=[]
func _cache_yards():
	for prop in harbour.gear:floor_order.append([prop.tex,prop.area,prop.area.end.y])
	for prop in stock.items:floor_order.append([prop.tex,prop.box,prop.box.end.y])
	for tree in trees:floor_order.append([tree[0],tree[1],tree[2].y])
	floor_order.sort_custom(func(a,b):return a[2]<b[2])

func _install_street_front():
	var fixtures=[]
	for b in designs:
		var frame=mounting(b)
		# A wall bracket is fixed to the facade. A free post stands on
		# its own base, including in ports with an off-centre entrance.
		var foot:float=b.y+1. if frame[4]==1 else frame[5].end.y-1.15
		fixtures.append([b,frame,foot])
	if port=="port_122":
		fixtures.append([null,null,shore_rect().get_center().y+19.5])
	fixtures.sort_custom(func(a,b):return a[2]<b[2])
	var props:=0
	var plates:=0
	while props<floor_order.size() or plates<fixtures.size():
		var start:=props
		while props<floor_order.size() and (plates==fixtures.size() or floor_order[props][2]<fixtures[plates][2]):
			props+=1
		if props>start:_add_run(false,floor_order.slice(start,props))
		start=plates
		while plates<fixtures.size() and fixtures[plates][2]==fixtures[start][2] and (props==floor_order.size() or fixtures[plates][2]<=floor_order[props][2]):
			plates+=1
		if plates>start:_add_run(true,fixtures.slice(start,plates))

func _add_run(is_sign:bool,items:Array):
	var canvas:=Node2D.new()
	canvas.name=("Signs" if is_sign else "Groves")+str(over.get_child_count())
	over.add_child(canvas)
	if is_sign:
		sign_runs.append(canvas)
		for post in items:
			var area:Rect2=post[1][5] if post[0]!=null else shore_rect().grow_individual(12.,0.,0.,10.)
			frontages.append([post[2],area.grow(2.),canvas])
		canvas.draw.connect(_draw_icons.bind(canvas,items))
	else:
		canvas.material=leaf
		canvas.draw.connect(_draw_trees.bind(canvas,items))

# Only the ink of a passing walker changes draw planes. The actor, input
# target, foot position, collisions and the walk cycle stay on the MD layer.
# Each sign canvas ends immediately before the next foreground plants.
var frontages=[]
func sort_walkers(rendered:Dictionary):
	var in_front=[]
	var slot_count={}
	for actor in ui._actor_layer.get_children():
		if not rendered.has(actor):continue
		var body=rendered[actor].sprite
		var transform=ui._actor_layer.get_transform()*actor.get_transform()
		var footprint:Vector2=transform*body.footing
		var bounds:Rect2=transform*body.art_rect
		var plane=null
		if actor.visible and ui._actor_layer.visible:
			for post in frontages:
				if post[0]>footprint.y:break
				if post[1].intersects(bounds):plane=post[2]
			# Preserve the original order of two pedestrians that overlap
			# while one of them is still crossing the edge of a plaque.
			for earlier in in_front:
				if earlier[0].intersects(bounds) and (plane==null or plane.get_index()<earlier[1].get_index()):
					plane=earlier[1]
		var target=actor if plane==null else plane
		if plane==null and body.get_parent()==actor:continue
		if body.get_parent()!=target:
			body.get_parent().remove_child(body)
			target.add_child(body,false,Node.INTERNAL_MODE_BACK)
		if plane==null:
			body.transform=Transform2D.IDENTITY
			body.modulate=Color.WHITE
			body.use_parent_material=true
			continue
		in_front.append([bounds,plane])
		body.transform=transform
		body.modulate=ui._actor_layer.modulate*actor.modulate
		body.use_parent_material=false
		var at=slot_count.get(plane,0)
		if body.get_index(true)!=at:plane.move_child(body,at)
		slot_count[plane]=at+1

func _draw_back_row():
	for item in floor_order:low_branches.draw_texture_rect(item[0],item[1],false)
func _draw_trees(canvas:Node2D,items:Array):
	for item in items:
		var foot=clampi(roundi(item[2]),0,1024)
		canvas.draw_texture_rect(item[0],item[1],false,Color8(foot>>4,foot&15,255))

func _draw_glows():
	lamps.paint(light,time)
func clock(p:int):
	if p==time:return
	time=p
	surface.set_shader_parameter("light_period",float(time))
	artwork.set_period(time)
	lamps.set_period(time)
	feet_layer.queue_redraw()
	for canvas in sign_runs:canvas.self_modulate=Art.sign_tint(p)
	crown.modulate=Color.WHITE
	var green=Art.tint(p) if p!=3 else Color(.32,.37,.668)
	low_branches.modulate=green
	leaf.set_shader_parameter("light_colour",Vector3(green.r,green.g,green.b))
	background.modulate=Art.tint(p) if p!=3 else Color(.308,.382,.652)
	background.queue_redraw()
	sun.update(p)
	masonry.queue_redraw()
	shadow_floor.queue_redraw()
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

var feet_layer:Node2D
var old_filter
var footsteps:={}
func _contacts():
	var markers={}
	for a in ui._actor_layer.get_children():
		if not (a is TextureRect) or not a.visible or not a.texture:continue
		markers[a.get_instance_id()]=a.position+a.size*Vector2(.5,.985)
	if markers!=footsteps:
		footsteps=markers
		feet_layer.queue_redraw()
func _draw_steps():
	for f in footsteps.values():
		var reach=sun.cast_vector(19.4)
		for i in 5:
			var v=i*.222
			var at=f+reach*v
			feet_layer.draw_set_transform(at,0.,Vector2(1.,.378))
			feet_layer.draw_circle(Vector2.ZERO,9.2-i*.592,Color(.044,.078,.119,.154-i*.018),true,-1.,true)
		feet_layer.draw_set_transform(Vector2.ZERO)

func refresh():
	_contacts()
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
	if is_instance_valid(ui) and is_instance_valid(ui._actor_layer):ui._actor_layer.texture_filter=old_filter
	for item in [masonry,background,over,crown,light,shadow_floor,feet_layer,low_branches]:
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
	background.draw_set_transform(foot,0.,Vector2(1.,.29))
	for i in range(3):
		background.draw_circle(Vector2.ZERO,width*(.47+.052*i),Color(.067,.042,.03,.145),true,-1.,true)
	if time!=3:
		var delta=sun.cast_vector(height*.664)
		background.draw_set_transform_matrix(Transform2D(Vector2.RIGHT,-delta/maxf(1.,height),foot))
		background.draw_texture_rect(tex,Rect2(Vector2(-width*.5,-height),area.size),false,Color(.039,.09,.125,.416))
	background.draw_set_transform_matrix(Transform2D.IDENTITY)
	background.draw_texture_rect(tex,area,false)

func _draw_jetty():
	if not harbour.strips.is_empty():return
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
					if (x+y+int(seed_value))%3==1:
						_fitting(12,foot+Vector2(0,-2.4),23.)
					else:_fitting(8,foot+Vector2(0,-1.),20.)
				elif value%7==3:_fitting(15,foot+Vector2(0,10.),16.)
				elif value%5==2:_fitting(11,foot+Vector2(0,-12.),17.)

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
# Finish a free wall end inside its last occupied tiles. Each profile is
# in local gate-atlas texels. It uses the corresponding handed tower, so
# the highlights stay on the same side as the entrance and the curtain.
func _watch_end(style:int,side:int,edge:float,high:float):
	var hull:PackedVector2Array
	if style==1 and side<0:
		hull=PackedVector2Array([Vector2(0,0),Vector2(147,0),Vector2(156,37),Vector2(164,58),Vector2(164,82),Vector2(155,112),Vector2(155,282),Vector2(136,313),Vector2(0,313)])
	elif style==1:
		hull=PackedVector2Array([Vector2(464,0),Vector2(613,0),Vector2(613,313),Vector2(471,313),Vector2(456,281),Vector2(456,111),Vector2(447,85),Vector2(447,54)])
	elif style==3:
		hull=PackedVector2Array([Vector2(478,0),Vector2(602,0),Vector2(602,333),Vector2(429,333),Vector2(413,297),Vector2(413,185),Vector2(411,151),Vector2(409,128),Vector2(434,67),Vector2(469,40)])
	elif style==4:
		hull=PackedVector2Array([Vector2(428,0),Vector2(597,0),Vector2(597,331),Vector2(439,331),Vector2(431,287),Vector2(430,147),Vector2(422,130),Vector2(424,108),Vector2(437,86)])
	else:return
	var frame=Fronts.RECT.data.gates[style]
	var skin=Art.load_sheet("road_gates")
	var origin=Vector2(frame[0],frame[1])
	var width=float(frame[2])
	var height=float(frame[3])
	var factor=(high+3.)/height
	var at=Vector2(edge-(width*factor if side>0 else 0.),0.)
	var uv=PackedVector2Array()
	var verts=PackedVector2Array()
	var shade=PackedVector2Array()
	for pt in hull:
		var dst=at+pt*factor
		uv.append((origin+pt)/Vector2(skin.get_size()))
		verts.append(dst)
		shade.append(dst+Vector2(3.,3.))
	background.draw_polygon(shade,PackedColorArray([Color(.04,.032,.053,.33)]),uv,skin)
	background.draw_polygon(verts,PackedColorArray([Color(.946,.942,.96)]),uv,skin)

func _draw_castle():
	const FORTS={"seville":0,"port_08":1,"port_29":2,"port_33":3,"istanbul":4,"port_136":5}
	if port not in FORTS:return
	var style=FORTS[port]
	var depth=int(info.doors["5"][1])
	var skin=Art.load_sheet("road_ramparts")
	var src=Fronts.RECT.data.ramparts[style]
	var slab=Rect2(src[0]+5.,src[1]+1.,src[2]-10.,src[3]-3.)
	var h=depth*unit-3.
	var pos=0
	while pos<32:
		if not _wall_tile(pos,depth-1):
			pos+=1
			continue
		var last=pos
		while last<31 and _wall_tile(last+1,depth-1):last+=1
		var at=pos
		var total=float(last+1-pos)*unit
		var amount=maxi(1,roundi(total/(h*2.48)))
		var span=total/amount
		var first=pos*unit
		var west=style==1 and pos>0 and pos+6<int(info.doors["5"][0])
		var east=style in [1,3,4] and last<31 and last-6>int(info.doors["5"][0])
		var inset=unit*(1.735 if style!=1 else 1.35)
		if west:first+=inset
		span=(total-(inset if west else 0.)-(inset if east else 0.))/amount
		var tower=Art.atlas("curtain",1,Art.RECTS.data.curtain)
		for i in amount:
			var width=clampf(span/(h*2.5),.05,1.)
			var rect=Rect2(first+i*span-.5,0.,span+1.,h)
			var clip=Rect2(slab.position,slab.size*Vector2(width,1.))
			background.draw_texture_rect_region(skin,Rect2(rect.position+Vector2(3.,4.),rect.size),clip,Color(.02,.035,.065,.36))
			background.draw_texture_rect_region(skin,rect,clip,Color(.94,.938,.955))
		# Only a genuine outlying watchtower has a foundation beyond the
		# back wall. Main gate towers are part of the unique painting.
		while at<=last:
			if not _wall_tile(at,depth):
				at+=1
				continue
			var edge=at+1
			while edge<=last and _wall_tile(edge,depth):edge+=1
			var delta=absf((at+edge)*.5-(info.doors["5"][0]+.5))
			var base=Rect2(at*unit+1.,h-unit*.49,(edge-at)*unit-2.,unit*1.56)
			if delta>6.91 and edge-at>=2 and style!=1:
				var high=Rect2(at*unit+1.,-2.,(edge-at)*unit-2.,(depth+1)*unit)
				background.draw_texture_rect(tower,Rect2(high.position+Vector2(4.,2.),high.size),false,Color(.076,.077,.104,.45))
				background.draw_texture_rect(tower,high,false,Color(.92,.947,.983))
			elif delta>1.65 and style in [1,3,4]:
				# The strip here is a low stone planter below the wall, not
				# a second slice of the entire curtain. Keep its plants in
				# front and its footprint inside the same blocked cells.
				var bed=stock.get_art("tide_pile",13) if edge-at>1 else stock.get_art("coastal_garden",15)
				var height=minf(unit*.99,base.size.x*float(bed.get_height())/bed.get_width())
				var bed_area=Rect2(base.position.x,base.end.y-height-3.,base.size.x,height)
				background.draw_texture_rect(bed,Rect2(bed_area.position+Vector2(2.,3.),bed_area.size),false,Color(.04,.036,.027,.39))
				background.draw_texture_rect(bed,bed_area,false,Color(.89,.91,.94))
			elif delta>1.65:
				# A low foundation with planted shrubs sits on the original
				# blocking row. It never extends across the open archway.
				var clipped=Rect2(slab.position+slab.size*Vector2(.035,.536),Vector2(slab.size.x*.32,slab.size.y*.267))
				base=Rect2(base.position+Vector2(1.,4.),base.size-Vector2(2.,10.))
				background.draw_texture_rect_region(skin,Rect2(base.position+Vector2(2.,3.),base.size),clipped,Color(.065,.037,.021,.37))
				background.draw_texture_rect_region(skin,base,clipped,Color(.647,.651,.687))
			at=edge
		if west:_watch_end(style,-1,float(pos)*unit,h)
		if east:_watch_end(style,1,float(last+1)*unit,h)
		pos=last+1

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
				var begin=(a==0. and x>0 and _bank_id(x-1,y) not in [0x48,0x49])
				var end=(b==0. and x<31 and _bank_id(x+1,y) not in [0x48,0x49])
				if begin and half==0:l.y-=high*.183
				if end and half==1:t.y-=high*.183
				var left_top=l-Vector2(0,high*(.416 if begin and half==0 else 1.))
				var right_top=t-Vector2(0,high*(.416 if end and half==1 else 1.))
				var s0=.077+.845*(1.-absf(1.-float(u%12)/6.))
				var s1=.077+.845*(1.-absf(1.-float((u+1)%12)/6.))
				var uv=PackedVector2Array([offset+crop*Vector2(s0,.005),offset+crop*Vector2(s1,.005),offset+crop*Vector2(s1,.995),offset+crop*Vector2(s0,.995)])
				background.draw_polygon(PackedVector2Array([left_top+edge,right_top+edge,t+edge,l+edge]),shade,uv,sheet)
				background.draw_polygon(PackedVector2Array([left_top,right_top,t,l]),lit,uv,sheet)

# Keep the gate's own stone relief, except for the shield. Seville shares a
# building atlas with Lisbon but the arms above its portal are Castilian.
const Bearings=preload("res://hd/artbook.gd")
const COATS={
	"seville":["spain",.501,.397,.094,.25],
	"port_33":["netherlands",.499,.457,.084,.188],
	"port_29":["england",.501,.520,.117,.236],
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

const HERBARIUM=preload("res://hd/bloom.json")
func _low_plants():
	# Low ground cover is underneath people, with gaps around entrances.
	for entry in GARDENS.data.get(port,{}).get("patches",[]):
		var idx=int(entry[2])
		# The footboard now rests on the shore. Do not draw shoreline
		# stones over its dry end. The terrain and collision stay intact.
		if idx>=16:
			var col:=floori(float(entry[0]))
			var row:=floori(float(entry[1]))
			if _bank_id(col,row)==0x10 and _bridge(col,row+1) and fposmod(float(entry[1]),1.)>.46:
				continue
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
			if harbour.draw_section(self,first,y+1,count):
				x+=1
				continue
			var at=Vector2(unit*first,unit*(y+1))
			var length=count*unit
			var parts=ceili(length/(unit*2.9))
			var each=length/parts
			var code=pick if count>1 else (3 if pick==7 else mini(pick,2))
			var timber=Art.atlas("quay_returns",code,cells)
			if count>=3 and code<=3 and not _bridge(first,y):
				timber=Dressing.get_art("tide_pile",12)
			if count>=3 and code>=4:timber=Dressing.get_art("tide_pile",13)
			var height=clampf(each*timber.get_height()/timber.get_width(),unit*.42,unit*.941)
			for j in parts:
				var pos=at+Vector2(j*each,-unit*.181)
				var area=Rect2(pos,Vector2(each+.8,height))
				var water=area.position+Vector2(0.,height*.831)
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
