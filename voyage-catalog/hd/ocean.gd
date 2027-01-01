extends ColorRect
## Shared HD water under chart routes and turn-based combat. The surface is a
## read-only projection. No sampling here feeds movement, discovery or RNG.
const Art=preload("res://hd/bank.gd")
const Ocean=preload("res://hd/pelagic.gdshader")
const Ships=preload("res://hd/flotilla.gd")
const DESC=["澄碧浅湾","蓝帆白浪","青绿铜版","北洋长涌","晴日群青","群青轻浪","静海远蓝","晴帆碧波","信风长浪"]
const WORLD=Vector2i(2160,1080)
const WATERLINE=Vector2(1.,.625)
var sea_cells:=PackedByteArray()
var flagship_offset:=Vector2.ZERO
# The MD stores a 2x2 ship by its top-left cell. Its fractional scroll may
# already have reached the next cell when the next helm update hits land.
# Keep one cell of visual draft at the waterline against nearby solid cells.
# All coordinates below are for drawing only, including the wake samples.
# Anchor A owns a 2x2 water square. Project the waterline into that
# square plus the strips of sea adjoining it. Only a single exposed
# corner needs a radial projection. Straight shores keep their tangent.
static func dry(cells:PackedByteArray,x:int,y:int)->bool:
	return y<0 or y>=WORLD.y or cells[3*(y*WORLD.x+posmod(x,WORLD.x))]>=128

static func pool(cells:PackedByteArray,x:int,y:int)->bool:
	return not (dry(cells,x,y) or dry(cells,x+1,y) or dry(cells,x,y+1) or dry(cells,x+1,y+1))

static func bank_clearance(cells:PackedByteArray,anchor:Vector2,origin:=Vector2i.MAX)->Vector2:
	if cells.size()<WORLD.x*WORLD.y*3 or not anchor.is_finite():return Vector2.ZERO
	var x:=floori(anchor.x) if origin==Vector2i.MAX else origin.x
	var y:=floori(anchor.y) if origin==Vector2i.MAX else origin.y
	if not pool(cells,x,y):
		# Camera snapping may round the final eighth-step onto a bank.
		if anchor.x==x and pool(cells,x-1,y):x-=1
		elif anchor.y==y and pool(cells,x,y-1):y-=1
		elif anchor.x==x and anchor.y==y and pool(cells,x-1,y-1):
			x-=1
			y-=1
		else:return Vector2.ZERO
	var dx:=anchor.x-x
	var dy:=anchor.y-y+WATERLINE.y-1.
	var sy:=-1 if dy<0. else 1
	var uy:=absf(dy)
	var top:=dry(cells,x+2,y)
	var bottom:=dry(cells,x+2,y+1)
	var horizontal:=top if sy<0 else bottom
	var other_h:=bottom if sy<0 else top
	var edge_y:=y+(-1 if sy<0 else 2)
	var vertical:=dry(cells,x+1,edge_y)
	var other_v:=dry(cells,x,edge_y)
	var corner:=dry(cells,x+2,edge_y)
	# On a single south-east cape just north of the ship the offset
	# waterline has only three pixels left before crossing a cell.
	# Ease onto the arc one pixel sooner, retaining all clear positions.
	if dy<.25 and bottom and not top and not (dry(cells,x,y-1) or dry(cells,x+1,y-1) or dry(cells,x+2,y-1)):
		var gap:=Vector2(1.-dx,maxf(-dy,0.))
		if gap.length_squared()>=1. and dy<0.:return Vector2.ZERO
		var bend:=smoothstep(.2,.8,dx)
		var arc:=atan2(.375,gap.x)
		var theta:=lerpf(gap.angle(),arc*(.125-dy)*2.,bend)
		var slide:=-sin(theta)
		if dy>=0.:
			var advance:=.125*bend
			theta=arc*maxf(0.,advance-dy)*2.
			slide=-sin(theta)
			if not (vertical or other_v):slide+=maxf(0.,dy-advance*(1.-smoothstep(.125,.25,dy)))
		return Vector2(gap.x-cos(theta),slide-dy)
	if horizontal or other_h:
		if vertical or other_v:return Vector2(-dx,-dy)
		if other_h and not horizontal and not corner:
			# A solitary exposed corner behind us is also the forward
			# corner of the neighbouring legal anchor. Match its arc.
			var gap:=Vector2(1.-dx,uy)
			if gap.length_squared()>=1.:return Vector2.ZERO
			var limit:=uy*(PI*.5)/WATERLINE.y
			var theta:=minf(limit,gap.angle())
			return Vector2(1.-cos(theta)-dx,(sin(theta)-uy)*sy)
		var permitted:=0. if horizontal else 1.-sqrt(maxf(0.,1.-uy*uy))
		if corner:permitted=minf(permitted,1.-sqrt(maxf(0.,1.-(1.-uy)*(1.-uy))))
		return Vector2(minf(0.,permitted-dx),0.)
	if vertical or other_v:
		var permitted:=0. if vertical else 1.-sqrt(maxf(0.,1.-dx*dx))
		if corner:permitted=minf(permitted,1.-sqrt(maxf(0.,1.-(1.-dx)*(1.-dx))))
		return Vector2(0.,minf(0.,permitted-uy)*sy)
	if corner:
		var outward:=Vector2(dx-1.,dy-sy)
		if outward.length_squared()<1.:return outward.normalized()-outward
	return Vector2.ZERO

static var _maps:Dictionary={}
static var _noise:ImageTexture
static var _port_ids={}
static var _locations={}
static var _villages={}
const Survey=preload("res://adventure_fame.gd")
var shader_mat=ShaderMaterial.new()
var clock:=0.
var freeze:=false
var gale:=0
var climate:=1
var enabled:=false
var board:=false
var mask:=-1
const Trail=preload("res://hd/keelwater.gd")
var trail
var wind_index=-1
var power=0
var wind_axis=Vector2.RIGHT
var prior_force=-2
var last_cues=-1
var brass:Texture2D
var _drawing_logo=false
func _gauge(canvas:CanvasItem):
	if board or not canvas.md_interface or Art.cues==0 or not enabled:return
	if brass==null:brass=Art.load_sheet("road_rose")
	if brass==null:return
	var radius=clampf(minf(extent.size.x*.032,extent.size.y*.055),19.,51.)
	var at=(extent.position+Vector2(radius+11.,radius+10.)).round()
	# Outer leather shadow and dial. A bright vermilion point faces where
	# the moving air goes, i.e. the same convention as the steering model.
	canvas.draw_circle(at+Vector2(.9,1.6),radius*.949,Color(.02,.038,.055,.581),true,-1.,true)
	canvas.draw_texture_rect(brass,Rect2(at-Vector2(.499,.495)*radius*2.,Vector2.ONE*radius*2.),false)
	var r=radius*.894
	var pin=Color("402118")
	var light=Color("fff1b5")
	if power>0:
		var to=wind_axis
		var ortho=to.orthogonal()
		var pts=PackedVector2Array([at-to*r*.49,at+ortho*r*.137,at+to*r*.926,at-ortho*r*.137])
		var rim=pts.duplicate()
		rim.append(pts[0])
		canvas.draw_colored_polygon(pts,Color("f2d393"))
		canvas.draw_colored_polygon(PackedVector2Array([pts[1],at,pts[2]]),Color("ff5331"))
		canvas.draw_colored_polygon(PackedVector2Array([pts[2],at,pts[3]]),Color("a21413"))
		canvas.draw_polyline(rim,pin,maxf(.9,r*.04),true)
		canvas.draw_line(pts[1],pts[2],Color("ffd9a0"),r*.023,true)
		var point=at+to*(1.221*r+.42*sin(clock*4.14))
		var pennon=PackedVector2Array([point,at+to*r*1.044-ortho*r*.136,at+to*r*1.044+ortho*r*.136])
		canvas.draw_colored_polygon(pennon,Color("e23c18"))
		pennon.append(point)
		canvas.draw_polyline(pennon,light,.91,true)
	canvas.draw_circle(at,r*.103,pin,true,-1.,true)
	canvas.draw_circle(at-Vector2(.42,.29),r*.064,light,true,-1.,true)
	# Seven brass settings indicate wind force without another text box.
	for i in 7:
		var stud=at+Vector2.DOWN.rotated((i-3)*.171)*r*1.383
		canvas.draw_circle(stud,.082*r,Color(.064,.065,.086,.788),true,-1.,true)
		canvas.draw_circle(stud,.051*r,light if i<power else Color(.269,.336,.332,.72),true,-1.,true)
func observe_weather(climate0):
	var value=clampi(int(climate0.strength),0,7) if int(climate0.period)>=0 else 0
	var bearing=posmod(int(climate0.direction),8)
	if bearing!=wind_index or value!=power or last_cues!=Art.cues:
		wind_index=bearing
		power=value
		last_cues=Art.cues
		wind_axis=Vector2.UP.rotated(float(bearing)*PI*.25)
		shader_mat.set_shader_parameter("axis_to",wind_axis)
		shader_mat.set_shader_parameter("wind_force",float(value))
		shader_mat.set_shader_parameter("traces",Art.cues==2)
		shader_mat.set_shader_parameter("changed_at",clock-.44 if prior_force==-2 else clock)
		prior_force=value

var previous:Vector2=Vector2.INF
var approach:=Vector2.UP
var speed:=0.
var pulse:=0.
var crest:=[]
var _touched:=false
var strength:=1.
var outline:={}
var extent:=Rect2()
var window:=Rect2()
var last_style:=-1
# Negative bathymetry is entirely graphical. Keep original chart access for
# gameplay, coast clearance, fog of war and all route selection.
static var _shelves:Dictionary={}
static func water_range(canal:int)->Texture2D:
	if _shelves.has(canal):return _shelves[canal]
	var file="res://hd/media/hydro_range_%s.bin"%canal
	if not FileAccess.file_exists(file):return null
	var bytes=FileAccess.get_file_as_bytes(file)
	if bytes.size()!=2160*1080:return null
	var view=Image.create_from_data(2160,1080,false,Image.FORMAT_R8,bytes)
	_shelves[canal]=ImageTexture.create_from_image(view)
	return _shelves[canal]
var ripple_offset:=Vector2.ZERO
var ripple_drift:=Vector2.ZERO
var swell_weight:=0.0
func apply_surface(index:int):
	shader_mat.set_shader_parameter("palette",Art.palette_for(index))
	shader_mat.set_shader_parameter("passage",maxi(index-Art.CLEAR_SEA,0))
	# A negative weight selects the original shader, including E's sun glitter.
	shader_mat.set_shader_parameter("easesea",swell_weight if Art.is_open_water(index) else -1.0)
var last_period:=-4
var target:=Vector2(.44,.898)
var breeze:=Vector2(.44,.898)
var label_seconds:=0.
var draw_count:=0
var sites:={}
const Cliffs=preload("res://hd/chartmarks.json")
const AREAS={"iberia":0,"adriatic":1,"channel":2,"hanse":3,"nordic":4,"ottoman":5,"maghreb":6,"gulf":5,"aegean":7,"westafrica":8,"swahili":9,"india":10,"malay":11,"ming":12,"japan":13,"joseon":14,"caribbean":15}
var _scatter_rect=Rect2i()
var _scatter_mask=-1
var _landscape=[]
var _local_paints={}
func tile(sheet:String,i:int):
	var name=sheet+":"+str(i)
	if not _local_paints.has(name):
		_local_paints[name]=Art.atlas("chart_"+sheet,i,Cliffs.data.get(sheet,[]))
	return _local_paints[name]
# The original chart has long runs of two-cell mountain heads in a row.
# Keep the geographical footprint. Vary the silhouette across a ridge rather
# than printing the same summit in a two-cell grid. Longitude offsets wrap.
var _scatter_cell=Vector2.ZERO
const SUMMITS={144:0,150:4,156:8,162:8,204:12,206:12}
static func relief_code(i:int,j:int)->int:
	var mixed=(posmod(i,2160)*1442695041)^((j+1100)*1337+1103515245)
	mixed=((mixed^(mixed>>13))*1274126177)&0x7fffffff
	mixed=((mixed^(mixed>>16))*1597334677)&0x7fffffff
	return mixed^(mixed>>14)
static func head(raw:PackedByteArray,x:int,y:int)->int:
	if y<0 or y>=1080:return 0
	return int(raw[(y*2160+posmod(x,2160))*3])
func leading_relief(raw:PackedByteArray,x:int,y:int)->bool:
	# A little space around each high peak. A regular run breaks into a
	# chain of visually connected crests, rounded passes and lower spurs.
	var value=relief_code(x,y)
	if (value&3)==0:return false
	for off in [Vector2i(2,0),Vector2i(0,2),Vector2i(-2,0),Vector2i(0,-2)]:
		var a=x+off.x
		var b=y+off.y
		if SUMMITS.has(head(raw,a,b)) and relief_code(a,b)>value:return false
	return true
# Use the atlas geography as well as the tile family. R35 reuses a
# number of the forest heads both sides of the tropics. Never place a
# date palm in an arctic or North Sea grove because a tile index matches.
static func local_tree(x:int,y:int,kind:int,seed_value:int)->int:
	var i=posmod(x,2160)
	var choice=kind%4
	if y<188 or y>=920:return choice
	if y<326 or y>=824:
		return choice if (seed_value%4<3 or y<247 or y>=864) else 4+choice
	if y<456:
		if i>=775 and i<1032 and y>=378:
			if seed_value%5==0 and y>=401:return 12 # bamboo
			if seed_value%43==0 and y<425:return 13 # maple
		if kind>=8:return 4+choice
		return kind
	if y>785:return 4+choice if kind>=8 else kind
	# Warm trade-wind shores, including the Red Sea and the archipelagos.
	if ((i>=72 and i<594 and y<536) or (i>1700 and i<1934 and y>703)) and kind>=8 and seed_value%2==0:return 14+(choice%2)
	if (i>722 and i<1120 and y<710) or (i>=1522 and i<2062 and y<737) or y<702:
		return 8+choice if seed_value%5!=0 else 4+choice
	return 4+choice if kind<8 else kind
func _place_detail(group:String,kind:int,p:Vector2,size:Vector2,tint:Color):
	if group=="grove":kind=local_tree(floori(p.x),floori(p.y),kind,relief_code(floori(p.x),floori(p.y)))
	var tex=tile(group,kind)
	if tex:_landscape.append([p,size,tex,tint])
func _massif(raw:PackedByteArray,i:int,j:int,id:int,stock:int,cell:Vector2):
	var band:int=SUMMITS[id]
	var roll:int=(stock>>2)%4
	var high=leading_relief(raw,i,j)
	var near_coast=(head(raw,i-1,j)<128 or head(raw,i+2,j)<128 or head(raw,i,j-1)<128 or head(raw,i,j+2)<128)
	var wav=.5+.5*sin(TAU*float(posmod(i,2160))*147./2160.+.277*j+.7*sin(.924*j))
	var xw=float((stock>>8)&255)/255.-.5
	var yw=float((stock>>16)&255)/255.-.5
	var pp=Vector2(i+1.,j+1.78)
	var factor=.844+float(stock%37)/84.
	var pale=Color(1.,.983,.921).lerp(Color(.868,.953,1.),float(stock%17)/17.)
	var wide=2.76+1.18*wav+.49*yw
	var tall=2.08+.55*wav+.52*xw
	if high:
		wide+=.94
		tall+=.71
		pale=pale.lightened(.02)
	else:
		if band==8 and stock%11<2:
			var pasture=Vector2(i+.67+.53*xw,j+1.749+.54*yw)
			var canopy=4+roll if abs(j-540)<245 else roll
			_place_detail("grove",canopy,pasture,cell*Vector2(1.44,1.36)*factor,pale)
			_place_detail("grove",(canopy&12)+((roll+1)%4),pasture+Vector2(.879,.226),cell*Vector2(1.45,1.27),pale)
			return
		wide-=.32
		tall*=.639+.25*xw
		pale=pale.darkened(.023*float((stock>>5)%4))
	# Small islands keep ample water around the same land footprint.
	if near_coast:
		wide=minf(2.135,wide)
		tall=minf(2.137,tall)
		pp.x+=.192*xw
		pp.y+=.162*yw
	else:
		pp+=Vector2(1.47*xw,1.03*yw+.303*wav)
	var kind=roll+band
	var dims=cell*Vector2(wide,tall)
	_place_detail("relief",kind,pp,dims,pale)
	if not near_coast and band==8 and (stock%3==1 or high):
		var forest=roll if abs(j-540)>214 else 4+roll
		var o=Vector2(-wide*(.13+.35*absf(xw)),.298+.24*yw)
		_place_detail("grove",forest,pp+o,cell*Vector2(1.17,.90)*factor,pale)
func detail(node:CanvasItem,projection:Rect2,indices,cell:Vector2):
	# Enumerate the actual MD tile heads for hills, tree pairs and dunes.
	# Cache objects between pixel scrolls and draw over the blended shore.
	if Cliffs.data.has("relief") and Cliffs.data.has("grove"):
		var cursor=Vector2i((window.position*.25).floor())
		var block=Rect2i(cursor*4-Vector2i(6,6),Vector2i(window.size.ceil())+Vector2i(17,17))
		if block!=_scatter_rect or indices.canal_mask!=_scatter_mask or cell!=_scatter_cell:
			_scatter_cell=cell
			_scatter_mask=indices.canal_mask
			_scatter_rect=block
			_landscape=[]
			var raw:PackedByteArray=indices._chart_indices
			for j in range(maxi(0,block.position.y),mini(block.end.y,WORLD.y)):
				for i in range(block.position.x,block.end.x):
					var id=int(raw[(j*2160+posmod(i,2160))*3])
					# A stable hash, including when the seam repeats a longitude.
					var stock=relief_code(i,j)
					var group="grove"
					var kind=-1
					var size=Vector2(1.37,1.78)
					var base=Vector2(i+.5,j+1.)
					var roll=(stock>>2)%4
					if SUMMITS.has(id):
						_massif(raw,i,j,id,stock,cell)
						continue
					elif id in [168,169,170,179,178,171,175]:
						kind=roll+int({168:0,169:0,170:0,171:4,175:8,179:8,178:8}[id])
						if id in [171,175]:base.y+=.72
						else:size=Vector2(1.21,1.16)
					elif id>=228 and id<=235:
						group="relief"
						kind=roll+4;size=Vector2(1.45,1.27)
					elif id in [240,241,242,243]:
						kind=roll+4;size=Vector2(1.1,1.09)
					elif (id==130 or id==131) and stock%11==0:
						kind=4+roll;size=Vector2(.77,.66)
					if kind<0:continue
					if group=="grove" and id in [171,175]:
						# Thin the densest tropical stands with occasional breaks.
						if stock%16==1:continue
						if abs(j-540)>71:
							kind=roll if stock%5!=0 else roll+8
						elif stock%7==0:kind=roll
						size*=Vector2(1.149,1.055)
					elif group=="grove" and id in [168,169,170] and stock%7==1:continue
					var shift=.797 if group=="grove" else .326
					base+=Vector2(float(stock%11)/11.-.5,float(stock%7)/7.-.5)*shift
					var dims=cell*size*(.856+float(stock%103)*.00277)
					if group=="grove":kind=local_tree(i,j,kind,stock)
					var tex=tile(group,kind)
					var tint=Color(1.,.983,.918).lerp(Color(.864,.933,1.),(stock%17)/17.).darkened(.015*((stock>>1)%5))
					if tex:_landscape.append([base,dims,tex,tint])
			_landscape.sort_custom(func(a,b):return a[0].y<b[0].y)
		var shade=celestial
		if gale==1:shade*=Color(.76,.86,.91,.68)
		if gale==2:shade=shade.lerp(Color(.489,.563,.632,.95),.77)
		for data in _landscape:
			var xy=project(data[0])
			var rect=Rect2(xy-data[1]*Vector2(.5,.9),data[1])
			if rect.intersects(projection):
				node.draw_texture_rect(data[2],rect,false,shade*data[3])

static func grain()->Texture2D:
	if _noise==null:
		# A separate stream prevents the texture from influencing world rolls.
		var stream=RandomNumberGenerator.new()
		stream.seed=528009186
		var pixels=PackedByteArray()
		pixels.resize(256*256*4)
		for i in 65536:pixels.encode_u32(i*4,stream.randi())
		var img:=Image.create_from_data(256,256,false,Image.FORMAT_RGBA8,pixels)
		img.generate_mipmaps()
		_noise=ImageTexture.create_from_image(img)
	return _noise

static func layer(terrain)->Texture2D:
	var canal:int=terrain.canal_mask
	if _maps.has(canal):return _maps[canal]
	# Field coordinates match the terrain exactly. The two paid canals replace a
	# few cells at their own construction date without touching other maps.
	var path="res://hd/media/hydro_"+str(canal)+".bin"
	var chart:=Image.new()
	if FileAccess.file_exists(path) and chart.load_png_from_buffer(FileAccess.get_file_as_bytes(path))==OK:
		chart.generate_mipmaps()
		var tex:=ImageTexture.create_from_image(chart)
		_maps[canal]=tex
		return tex
	var base=make_field(terrain)
	base.generate_mipmaps()
	var field:=ImageTexture.create_from_image(base)
	_maps[canal]=field
	return field

static func make_field(terrain)->Image:
	var palettes=PackedByteArray()
	palettes.resize(1024)
	for id in 256:
		var slot=id*4
		if id<128:continue
		palettes[slot]=255
		palettes[slot+1]=237 if (id>=144 and id<=167) or id in range(232,240) else 110 if id in [178,179,180,181,182,183] else 28
		palettes[slot+2]=244 if (id>=168 and id<=177) or id>=240 else 102 if id==128 else 21
		palettes[slot+3]=245 if id in [134,180,181,182,183,184,185,186,187,200,201,202,203,204,205,206,207] else 16
	var src:PackedByteArray=terrain._chart_indices
	var data=PackedByteArray()
	var bytes:PackedInt32Array=palettes.to_int32_array()
	var table=PackedInt32Array()
	var cells=WORLD.x*WORLD.y
	table.resize(cells)
	for i in cells:
		table[i]=bytes[src[i*3]]
	return Image.create_from_data(WORLD.x,WORLD.y,false,Image.FORMAT_RGBA8,table.to_byte_array())
static func note_ports(all):
	if not _port_ids.is_empty():return
	for key:String in Art.TOWNS.data:
		var item=Art.town(key)
		_locations[item.name]="california" if key=="port_122" else ("ryukyu" if key=="port_138" else item.region)
	for hamlet:Dictionary in Survey.village_records():
		_villages[Vector2i(int(hamlet.x),int(hamlet.y))]=int(hamlet.id)
	for item in all:
		_port_ids[Vector2i(int(item.x),int(item.y))]=item

func mount(node:Control,tactical:bool=false):
	name="ChartSurface"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	board=tactical
	if board:texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	show_behind_parent=true
	material=shader_mat
	shader_mat.shader=Ocean
	apply_surface(Art.ocean)
	shader_mat.set_shader_parameter("flecks",grain())
	shader_mat.set_shader_parameter("coast",not board)
	if not board:shader_mat.set_shader_parameter("sea_paper",Art.load_sheet("harbour_swell"))
	shader_mat.set_shader_parameter("combat",board)
	node.add_child(self)
	enabled=Art.on
	if not board:
		note_ports(node.PORTS.data)
		trail=Trail.new()
		trail.setup(grain())
		add_child(trail)
		crest=trail.samples
	visible=enabled
# One day is only a few real seconds under full sail. Interpolate solar
# weights between half-hour ticks and keep the default change restrained.
const STILL=Vector4(0.,1.,0.,0.)
const EVE=Vector4(0.,0.,1.,0.)
const AURORA=Vector4(1.,0.,0.,0.)
const DARK=Vector4(0.,0.,0.,1.)
const PLATE=[AURORA,STILL,EVE,DARK]
var sky_weights:=STILL
var latent:=STILL
var landed:=false
var celestial:=Color.WHITE
var course_time:int=-1
var current_cycle:=-1
static func light_weights(tick:int)->Vector4:
	var sun=posmod(tick,48)
	if sun<6 or sun>=43:return DARK
	if sun<12:return DARK.lerp(AURORA,smoothstep(6.,12.,sun))
	if sun<19:return AURORA.lerp(STILL,smoothstep(12.,19.,sun))
	if sun<30:return STILL
	if sun<37:return STILL.lerp(EVE,smoothstep(30.,37.,sun))
	return EVE.lerp(DARK,smoothstep(37.,43.,sun))
func pulse_sky(delta:float,immediate:bool=false):
	var phase=STILL
	if Art.period>=0:
		phase=PLATE[clampi(Art.period,0,3)]
	elif not board and Art.sea_light>0 and course_time>=0:
		phase=STILL.lerp(light_weights(course_time),.234 if Art.sea_light==1 else 1.)
	immediate=immediate or current_cycle!=Art.sea_light or not landed
	current_cycle=Art.sea_light
	landed=true
	if not immediate and latent.is_equal_approx(phase) and sky_weights.is_equal_approx(phase):return
	latent=phase
	if immediate or sky_weights.distance_squared_to(phase)<.0000005:sky_weights=phase
	else:sky_weights=sky_weights.lerp(phase,1.-exp(-maxf(0.,delta)*8.0))
	var shade=Art.tint(0)*sky_weights.x+Art.tint(1)*sky_weights.y+Art.tint(2)*sky_weights.z+Art.tint(3)*sky_weights.w
	celestial=Color(shade,1.)
	shader_mat.set_shader_parameter("time_bands",sky_weights)
func _process(delta):
	var parent=get_parent()
	if not is_instance_valid(parent):return
	if Art.on!=enabled or Art.ocean!=last_style or Art.period!=last_period:
		if enabled!=Art.on and is_instance_valid(trail):
			trail.clear_path()
			previous=Vector2.INF
			speed=0.
		enabled=Art.on
		visible=enabled
		parent.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if enabled and not (board and Art.paint_battle) else CanvasItem.TEXTURE_FILTER_NEAREST
		if last_style!=-1 and Art.ocean!=last_style:
			label_seconds=1.86
		last_style=Art.ocean
		last_period=Art.period
		apply_surface(last_style)
		pulse_sky(delta,true)
		parent.queue_redraw()
	if board and enabled:
		var desired:=CanvasItem.TEXTURE_FILTER_NEAREST if Art.paint_battle else CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if parent.texture_filter!=desired:
			parent.texture_filter=desired
			parent.queue_redraw()
	if not enabled or not is_visible_in_tree():return
	if not board and parent.voyage_model!=null:
		var tick:int=parent.voyage_model.seville_tick
		var first=course_time<0
		course_time=tick
		pulse_sky(delta,first)
	if not freeze:
		clock+=minf(.09,delta)
		label_seconds=maxf(0.,label_seconds-delta)
		breeze=breeze.normalized().slerp(target.normalized(),minf(.13,delta*.83))
	shader_mat.set_shader_parameter("sea_clock",clock)
	shader_mat.set_shader_parameter("wind",breeze)
	if not board:
		if not freeze:
			if "_ship" in parent and "sail_level" in parent:
				follow(parent._chart_anchor,delta,parent._ship,int(parent.sail_level)>0 and not parent.dialogue_paused)
			else:
				follow(parent._chart_anchor,delta)
		pulse+=delta
		if pulse>=1./30.:
			pulse=fmod(pulse,1./30.)
			parent.queue_redraw()
func dsq(p:Vector2,q:Vector2)->float:
	var d=p-q
	d.x=wrapf(d.x,-1080.,1080.)
	return d.length_squared()
func follow(position_:Vector2,delta:float,hull:=Vector2.INF,under_sail:=true):
	if not is_instance_valid(trail):return
	if Art.is_open_water(Art.ocean):
		# Same fade at any frame rate as the 60 Hz E2 sailing study.
		var amount:=1.0-pow(1.0-.0845,60.0*maxf(0.0,delta))
		swell_weight=lerpf(swell_weight,smoothstep(2.2,6.85,float(power)),amount)
		shader_mat.set_shader_parameter("easesea",swell_weight)
		# Integrate, don't multiply global time by current wind. A change of
		# bearing does not jump the pen strokes already on the water.
		var travel=wind_axis*(.047+.263*swell_weight)*minf(1.,float(power)*.5)
		ripple_drift=ripple_drift.lerp(travel,1.-exp(-maxf(0.,delta)*2.38))
		ripple_offset+=ripple_drift*minf(delta,.09)
		shader_mat.set_shader_parameter("ripple_offset",ripple_offset)
	# Store each offset with its own sample so an old wake never follows
	# the flagship sideways when it approaches a beach.
	if hull.is_finite():
		var water:=hull+bank_clearance(sea_cells,hull)
		trail.drive(hull,water,under_sail,delta,clock)
	else:
		var wake_point:=position_+bank_clearance(sea_cells,position_)
		trail.trace(wake_point,delta,clock)
	previous=position_
	speed=trail.speed
	approach=trail.heading
func frame(rect:Rect2,view:Rect2,status:int):
	if extent!=rect:
		extent=rect
		position=rect.position
		size=rect.size
	if window!=view:
		window=view
		shader_mat.set_shader_parameter("corner",view.position)
		shader_mat.set_shader_parameter("span",view.size)
	if status!=gale:
		gale=status
		shader_mat.set_shader_parameter("weather",gale)
	shader_mat.set_shader_parameter("strength",strength)
	if freeze:
		shader_mat.set_shader_parameter("sea_clock",clock)
		shader_mat.set_shader_parameter("wind",breeze)
	draw_count+=1
# Shared by chart navigation and story shots. Selecting a surface does
# not imply a playable voyage. Both views need the same sea-depth field.
func bind_chart(terrain):
	if mask!=terrain.canal_mask:
		sea_cells=terrain._chart_indices
		var hydro=layer(terrain)
		shader_mat.set_shader_parameter("chart_field",hydro)
		var bathymetry=water_range(terrain.canal_mask)
		shader_mat.set_shader_parameter("has_range",bathymetry!=null)
		if bathymetry:shader_mat.set_shader_parameter("soundings",bathymetry)
		if is_instance_valid(trail):trail.data.set_shader_parameter("sea_map",hydro)
		mask=terrain.canal_mask
func survey(terrain,game,rect:Rect2,view:Rect2):
	bind_chart(terrain)
	if game!=null:
		var climate0=game.sailing_weather
		observe_weather(climate0)
		strength=clampf(float(climate0.strength)*.216,.30,1.71)
		# Actual wind influences the small ripples. Main swell is deliberately
		# steady as fast in-game weather changes would spin a whole screen.
		var aspect=Vector2.UP.rotated(.25*PI*int(climate0.direction))
		target=(Vector2(.237,.976)+aspect*.156).normalized()
	var parent=get_parent()
	# Rounding a fractional pixel can hit a new cell before the keel does.
	flagship_offset=bank_clearance(sea_cells,parent._camera_anchor(),Vector2i(parent._chart_anchor.floor()))
	frame(rect,view,2 if terrain.storm_active else (1 if terrain.fog_active else 0))
	landmarks(terrain)
func tactics(rect:Rect2,offset:Vector2,unit:float,weather:String):
	frame(rect,Rect2(-offset/unit,rect.size/unit*2.71),2 if weather=="storm" else 0)
func ship_center(pin:Vector2,cell:Vector2,own:bool=false) -> Vector2:
	var anchor:Vector2=window.position+(pin-extent.position)/cell
	var shift:Vector2=flagship_offset if own else bank_clearance(sea_cells,anchor)
	return pin+cell*(WATERLINE+shift)
func ship(model:String,pin:Vector2,cell:Vector2,bearing:Vector2,own:=false,pennant:=Color.TRANSPARENT,propelled:=true,art_scale:=1.):
	var layer_=get_parent()
	var mid:=ship_center(pin,cell,own)
	if own and is_instance_valid(trail):
		trail.prepare(mid-extent.position,cell,window,bearing,Ships.size_class(Ships.resolve(model)),wind_axis*power*.25,celestial,Art.palette_for(Art.ocean),gale,Art.is_open_water(Art.ocean))
	var sail_on:=speed>.027 if own else propelled and not bearing.is_zero_approx()
	var strength_oar:=1. if sail_on else 0.
	if own and is_instance_valid(trail) and trail.last_sample:
		strength_oar=trail.row_weight
		sail_on=strength_oar>.001
	Ships.chart(layer_,model,mid,cell*art_scale,bearing,clock,own,gale,sail_on,celestial,sky_weights.w,pennant,wind_axis*clampf(float(power)/4.,0.,1.),strength_oar)
	if own:_gauge(layer_)
func project(anchor:Vector2):
	var off=anchor-window.position
	off.x=wrapf(off.x,-1080.,1080.)
	return extent.position+extent.size*off/window.size
func landmarks(terrain):
	sites.clear()
	var visible=terrain._visible_landmarks if not terrain._landmark_state.is_empty() else _port_ids
	var padding=maxf(2.,extent.size.x/window.size.x*2.)
	var cell=extent.size/window.size
	detail(get_parent(),extent,terrain,cell)
	for code:Vector2i in visible:
		var p=project(Vector2(code)+Vector2(1.,1.))
		if not extent.grow(padding).has_point(p):continue
		var tile=terrain._new_quays.get(code,terrain.shore_tile(code))
		var port:Dictionary=_port_ids.get(code,{})
		var camp=(tile>=196 and tile<=199) or (_villages.has(code) and port.is_empty())
		var supply=not camp and ((tile>=192 and tile<=195) or port.get("supply",false))
		if port.is_empty() and not camp and not supply:continue
		var region:String=_locations.get(port.get("name",""),"iberia")
		var tag:int=site_number(code,camp)
		sites[code]=[p,tile,region,tag,camp,supply]
		draw_post(get_parent(),p,cell,region,camp,supply,tag)

# The random settlement list and the port list both use IDs 130-145.
# Look up each map only after checking the game's current sighted mask.
static func site_number(at:Vector2i,camp:bool)->int:
	if camp:return int(_villages.get(at,-1))
	return int(_port_ids.get(at,{}).get("id",-1))
func emblem(camp:bool,tag:int):
	if tag<0:return null
	var table:Dictionary=Cliffs.data.get("villages" if camp else "locations",{})
	var pair:Array=table.get(str(tag),[])
	return tile(str(pair[0]),int(pair[1])) if pair.size()==2 else null
func draw_post(canvas:CanvasItem,at:Vector2,cell:Vector2,region:String,camp:bool,supply:bool,tag:int=-1):
	var tone=celestial
	var shift=cell*Vector2(.04,.051)
	var unit=cell.min_axis_index()
	var size_=minf(cell.x,cell.y)
	var index=AREAS.get(region,0)

	var variant=2 if region in ["ming","joseon","japan"] else 1 if region in ["gulf","ottoman","maghreb","india"] else 3 if region in ["hanse","nordic","channel"] else 0
	var draw=emblem(camp,tag)
	if not draw:draw=tile("shore",4+variant if camp else variant) if supply or camp else tile("gables",index)
	if draw:
		if gale==1:tone*=Color(.89,.948,.954)
		elif gale==2:tone*=Color(.733,.805,.849)
		var tx=size_*(1.98 if camp else (2.20 if supply else 2.49))
		var dims=draw.get_size()
		dims*=tx/maxf(dims.x,dims.y)
		var box=Rect2(at-dims*Vector2(.5,.624),dims)
		canvas.draw_texture_rect(draw,Rect2(box.position+shift*1.5,dims),false,Color(.021,.124,.196,.62))
		canvas.draw_texture_rect(draw,box,false,tone)
		if sky_weights.w>.06:
			var lantern=at+Vector2(.097,.124)*size_
			var glow=sky_weights.w*(.705+.086*sin(clock*2.2+at.x*.001))
			if camp:glow*=.73
			canvas.draw_circle(lantern,size_*.127,Color(1.,.614,.207,glow*.29),true,-1.,true)
			canvas.draw_circle(lantern,maxf(.58,size_*.045),Color(1.,.86,.489,glow),true,-1.,true)
		if not camp:
			var color=Color("ffde59") if supply else Color("ef3727")
			var point=at+Vector2(-.33,-1.007)*size_
			canvas.draw_line(point,point+Vector2.DOWN*.416*size_,Color("30201a"),maxf(.8,.058*size_),true)
			var top=point+Vector2(.44,.11)*size_
			var base=point+Vector2.DOWN*.24*size_
			canvas.draw_colored_polygon(PackedVector2Array([point,top,base]),color)
			canvas.draw_line(top,point,Color("ffe79e"),maxf(.68,.042*size_),true)
		return
	var brick=Color("c15025")
	if region in ["hanse","nordic","channel"]:brick=Color("544242")
	if region in ["ming","joseon","japan"]:brick=Color("303c50")
	if region in ["maghreb","gulf","ottoman"]:brick=Color("287f83")
	if camp:brick=Color("81542c")
	canvas.draw_set_transform(at,0.,Vector2.ONE*size_)
	var plots=[Vector2(.0,-.34),Vector2(-.461,-.08),Vector2(.492,-.03),Vector2(-.176,.244),Vector2(.30,.38)]
	if supply:plots=plots.slice(1,4)
	if camp:plots=plots.slice(1,3)
	canvas.draw_set_transform(at+shift,0.,Vector2(size_,size_*.60))
	canvas.draw_circle(Vector2.ZERO,1.05,Color(.08,.13,.11,.44),true,-1,true)
	canvas.draw_set_transform(at,0.,Vector2.ONE*size_)
	for c in plots:
		var p=c+Vector2.DOWN*.31
		var top=Vector2.UP*(.731 if c.x==0. else .359)
		var left=Vector2.LEFT*.248
		canvas.draw_rect(Rect2(p+left+top,Vector2(.52,-top.y)),Color("ffe0a2")*tone)
		canvas.draw_rect(Rect2(p+left+top,Vector2(.52,-top.y)),Color("472d25")*tone,false,.052)
		canvas.draw_rect(Rect2(p+Vector2(-.068,-.197),Vector2(.138,.195)),Color("342522"))
		var roof=PackedVector2Array([p+left*1.31+top,p-left*1.31+top,p+top+Vector2(0,-.284)])
		canvas.draw_colored_polygon(roof,brick*tone)
		canvas.draw_polyline(PackedVector2Array([roof[0],roof[2],roof[1],roof[0]]),Color("462325"),.056,true)
		canvas.draw_line(roof[0],roof[2],Color("eed596"),.041,true)
	if not camp:
		canvas.draw_line(Vector2(-.65,-.42),Vector2(-.65,-1.10),Color("36261c"),.052,true)
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(-.65,-1.1),Vector2(-.234,-.998),Vector2(-.65,-.84)]),Color("ffdf5a") if supply else Color("e83828"))
	canvas.draw_set_transform(Vector2.ZERO)
