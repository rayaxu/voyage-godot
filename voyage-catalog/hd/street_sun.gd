extends RefCounted
## Parallel light above a 2D harbour. All points are on the same ground
## plane as the pedestrian's foot. Heights are lengths on the drawing.
## An elevation projects in one direction, never towards the camera twice.
const Stencil = preload("res://hd/cast_sun.gdshader")
const Wash = preload("res://hd/ground_shade.gdshader")
const THROW = [Vector2(-1.044,.424), Vector2(.674,.292), Vector2(1.106,.449), Vector2.ZERO]
const COLOUR = [Color(.107,.176,.298),Color(.052,.168,.225),Color(.15,.135,.246),Color(.027,.048,.118)]
const STRENGTH = [.723,.794,.731,.51]

var axis := Vector2.ZERO
var phase := -1
var paper: Node2D
var mask: SubViewport
var wash: ShaderMaterial
var marks: Array = []
var footprint: Array = []

# Render this pass only when the town or the sun changes. An offscreen mask
# caps overlaps (especially in a grove) before applying a single wash.
func install(layer:Node2D, map_size:Vector2, cast:Callable, grain:Texture2D):
	mask=SubViewport.new()
	mask.name="GroundLight"
	mask.disable_3d=true
	mask.transparent_bg=true
	mask.size=Vector2i(map_size)
	mask.render_target_update_mode=SubViewport.UPDATE_DISABLED
	layer.add_child(mask)
	paper=Node2D.new()
	paper.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mask.add_child(paper)
	paper.material=ShaderMaterial.new()
	paper.material.shader=Stencil
	paper.draw.connect(cast)
	wash=ShaderMaterial.new()
	wash.shader=Wash
	wash.set_shader_parameter("grain",grain)
	layer.material=wash

func update(p:int):
	phase=p
	axis=THROW[p]
	wash.set_shader_parameter("ink",Vector3(COLOUR[p].r,COLOUR[p].g,COLOUR[p].b))
	wash.set_shader_parameter("strength",STRENGTH[p])
	mask.render_target_update_mode=SubViewport.UPDATE_ONCE
	paper.queue_redraw()

func reset():
	marks.clear()
	footprint.clear()
	paper.draw_set_transform_matrix(Transform2D.IDENTITY)

func cast_vector(height:float,cap:float=122.) -> Vector2:
	return axis*minf(height,cap/maxf(absf(axis.x),.01))

func _pin(p:Vector2,rx:float,ry:float,amount:float):
	paper.draw_set_transform(p,0.,Vector2(maxf(1.,rx),maxf(1.,ry)))
	paper.draw_circle(Vector2.ZERO,1.,Color(0.,0.,0.,amount*.48),true,-1.,true)
	paper.draw_circle(Vector2.ZERO,.70,Color(0.,0.,0.,amount*.56),true,-1.,true)
	paper.draw_set_transform_matrix(Transform2D.IDENTITY)

func _ink(density:float,foliage:float=0.) -> Color:
	return Color(foliage,0.,0.,density)

func _hull(points:PackedVector2Array, tint:Color):
	var poly=Geometry2D.convex_hull(points)
	if poly.size()<4:return
	poly.resize(poly.size()-1)
	paper.draw_colored_polygon(poly,tint)

# Roof, rear wall and street facade have different Y coordinates. Render
# the footprint swept by the eaves and ridge, including the near setback.
func _block(box:Rect2, top:float, width_factor:float=1., hip:bool=false,round_roof:bool=false):
	if minf(box.size.x,box.size.y)<1.:return
	var h=clampf(top-box.position.y,4.,box.size.y)
	var w=box.size.x*width_factor
	var pos=Vector2(box.get_center().x,top)
	var rim=Vector2(w*(.43 if hip else .466),0.)
	var front=pos-Vector2(0.,1.07+h*.122)
	var reach=clampf(.592*h,5.,91.)
	var depth=clampf((.656 if hip else .673)*h,6.,137.)
	var eave=cast_vector(reach,92.)
	var rear=front-Vector2(0.,depth)
	var ridge=rear.lerp(front,.477)+cast_vector(reach*1.232,105.)
	footprint.append([pos,reach,eave])
	_pin(pos-Vector2(0.,1.04),.511*w,clampf(.091*h,2.2,10.),.853)
	if phase==3:return
	if round_roof:
		var chain=PackedVector2Array()
		for k in 14:
			var angle=k*TAU/14.
			var disk=Vector2(.433*w*cos(angle),.357*h*sin(angle))
			chain.append(front-Vector2(0.,.335*h)+disk)
			chain.append(front-Vector2(0.,.335*h)+disk*.89+eave)
		chain.append(ridge)
		_hull(chain,_ink(.695))
		return
	var lip=rim*(1.042 if hip else .997)
	var apex=rim*(.822 if hip else .93)
	var points=PackedVector2Array([front-rim,front+rim,rear-rim,rear+rim,
		front-lip+eave,front+lip+eave,rear-lip+eave,rear+lip+eave,ridge-apex,ridge+apex])
	_hull(points,_ink(.787))

func unit_rise(rect:Rect2)->float:
	return clampf(rect.size.y*.104,3.,10.)

# A gate stands against the curtain wall. Only the distance between
# their two vertical faces contributes to the shadow on the stone.
func _portal(piece:Dictionary, threshold:float):
	var rect:Rect2=piece.dest
	var start=Vector2(rect.get_center().x,threshold)
	var radius=rect.size.x*.469
	_pin(start,radius,5.,.769)
	var projection=clampf(rect.size.y*.131,11.,25.)
	var d=cast_vector(projection)
	footprint.append([start,projection,d])
	if phase==3:return
	var side=signf(d.x)
	var edge=start+Vector2(side*radius,0.)
	# Contact along the abutment and the outline of the overhanging tower.
	paper.draw_texture_rect_region(piece.texture,Rect2(rect.position+d*.32,rect.size),piece.rect,_ink(.29),false,false)
	paper.draw_texture_rect_region(piece.texture,Rect2(rect.position+d,rect.size),piece.rect,_ink(.452),false,false)
	_hull(PackedVector2Array([edge-Vector2(side*24.,5.),edge-Vector2(.0,6.),edge+d,edge-Vector2(side*25.,0.)+d]),_ink(.489))

# Thatch on posts. The roof is broader than the floor and the ridge is
# much higher than the eaves. The landing is near ground level.
func _thatch(rect:Rect2,deck:float):
	var h=deck-rect.position.y
	var w=rect.size.x
	var foot=Vector2(rect.get_center().x,deck-1.)
	var front=foot-Vector2(0.,h*.131)
	var rear=front-Vector2(0.,h*.46)
	var sill=Vector2(w*.349,0.)
	var lip=Vector2(w*.49,0.)
	var high=cast_vector(h*.765,113.)
	var low=cast_vector(h*.387,74.)
	footprint.append([foot,h*.765,high])
	_pin(foot,.432*w,clampf(.094*h,3.,11.),.84)
	if phase==3:return
	var ridge=front.lerp(rear,.58)+high
	var edge=Vector2(w*.349,0.)
	var rear_lip=lip*.938
	var patch=PackedVector2Array([front-sill,front+sill,rear-sill,rear+sill,
		front+low-lip,front+low+lip,rear+low-rear_lip,rear+low+rear_lip,
		ridge-edge,ridge+edge])
	_hull(patch,_ink(.687))

func architecture(houses:Array):
	for house in houses:
		for part in house.parts:
			var rect:Rect2=part.dest
			var asian=part.name in ["dejima","hirado","japan","sakai","ming","minjiang","haedong","joseon"]
			if house.has("castle"):
				_portal(part,house.y)
			elif house.has("crossbar"):
				# The arms of a church stop well behind the front door.
				# Keep that ledge separate, or the cast spans both lawns.
				_block(house.crossbar,house.return_y,1.,asian)
				_block(Rect2(house.area.position+Vector2(0.,house.area.size.y*.32),house.area.size*Vector2(1.,.68)),house.y,.961,asian)
			elif house.has("timber"):
				# Project the occupied floor from the foot of the posts.
				# The steps are ground work, not another storey.
				var deck=minf(rect.end.y-2.,house.y+unit_rise(rect))
				_thatch(rect,deck)
				_pin(Vector2(house.gate,rect.end.y-2.),rect.size.x*.166,4.,.59)
			else:
				var line:float=house.y if part.role in ["entry","bays"] else rect.end.y-1.
				_block(rect,line,.976 if asian else 1.,asian,part.name in ["tule","bohio","bahia"] and part.idx!=2)

func shed(box:Rect2):
	_block(box,box.end.y-2.,.965,false,true)

# A prop has very little depth. Project the upright part into the same
# forward plane as the eaves, with its base still on the paving.
func prop(tex:Texture2D,box:Rect2,size_factor:float=1.,pad:float=.04):
	var foot=Vector2(box.get_center().x,box.end.y-box.size.y*pad)
	_pin(foot,box.size.x*.503,clampf(box.size.y*.115,1.3,6.9),.73)
	if phase==3:return
	var v=cast_vector(box.size.y*size_factor,64.)
	var yy=maxf(1.,box.size.y*(1.-pad))
	paper.draw_set_transform_matrix(Transform2D(Vector2.RIGHT,-v/yy,foot))
	paper.draw_texture_rect(tex,Rect2(Vector2(-box.size.x*.5,-yy),box.size),false,_ink(.623))
	paper.draw_set_transform_matrix(Transform2D.IDENTITY)

# Root abscissa, crown-centre abscissa, crown height above the ground,
# ground spread and growth habit. A tree is not a reflected billboard.
enum { BROAD, BUSH, THICKET, PALM, PAIR, GROVE, LOW, FAN, SPIRE }
const GROVES={
	"arbor":[[.51,.5,.641,.91,BROAD],[.496,.50,.54,.97,BUSH],[.5,.51,.46,.88,SPIRE],
		[.49,.50,.58,.96,BROAD],[.45,.52,.651,.948,BROAD],[.49,.49,.634,.928,BROAD],
		[.5,.5,.482,.891,SPIRE],[.48,.50,.508,.983,BUSH],[.49,.507,.544,.942,THICKET],
		[.43,.516,.663,.954,BROAD],[.508,.495,.611,.912,BROAD],[.49,.5,.517,.892,THICKET]],
	"orchard":[[.507,.48,.685,.940,PALM],[.47,.51,.52,.87,BUSH],[.49,.50,.68,.93,BROAD],
		[.465,.516,.657,.958,BROAD],[.461,.52,.703,.947,PAIR],[.501,.512,.588,.9,THICKET],
		[.5,.53,.61,.916,BROAD],[.48,.51,.555,.906,BUSH],[.5,.51,.556,.966,BUSH],
		[.48,.5,.416,.851,LOW],[.48,.498,.513,.923,BUSH],[.5,.49,.51,.938,FAN]],
	"ferry_gardens":[[.454,.526,.655,.952,BROAD],[.337,.509,.663,.984,BROAD],
		[.49,.51,.564,.957,THICKET],[.438,.5,.635,.945,BROAD],
		[.481,.5,.51,.944,THICKET],[.489,.504,.666,.947,BROAD]],
	"coastal_garden":[[.296,.48,.646,.947,BROAD],[.47,.51,.385,.903,LOW],[.41,.49,.264,.868,LOW],
		[.519,.521,.408,.915,LOW],[.49,.5,.722,.965,PAIR],[.438,.493,.631,.945,BROAD],
		[.602,.536,.201,.952,LOW],[.46,.5,.47,.861,FAN]],
	"tide_pile":[[.55,.49,.597,.968,BROAD],[.364,.474,.639,.935,BROAD],[.488,.492,.398,.91,LOW],
		[.44,.505,.394,.945,LOW],[.292,.504,.64,.946,PALM],[.495,.497,.725,.976,GROVE],
		[.48,.5,.627,.88,BROAD],[.51,.502,.567,.948,THICKET]]
}
func _limb(a:Vector2,b:Vector2,ra:float,rb:float,amount:float):
	if a.distance_squared_to(b)<.25:return
	var normal=(b-a).normalized().orthogonal()
	paper.draw_colored_polygon(PackedVector2Array([a+normal*ra,b+normal*rb,b-normal*rb,a-normal*ra]),_ink(amount,.16))

func _bole(base:Vector2,hub:Vector2,width:float,lean:float):
	var mid=base.lerp(hub,.41)-Vector2(lean*.23,0.)
	_limb(base,mid,width*1.33,width,.697)
	_limb(mid,hub,width*1.01,width*.677,.659)

# The projected fronds are bowed along the shaft and broken into leaflets.
# Their apparent depth depends on the camera, not on the length of a
# morning or afternoon shadow. The local variation is deterministic.
func _fronds(foot:Vector2, lean:float, height:float, spread:float, salt:float):
	var p=foot+Vector2(lean,0.)+cast_vector(height)
	var away=cast_vector(height*.24)
	_bole(foot,p,maxf(1.,spread*.043),lean)
	_pin(p,spread*.168,spread*.083,.674)
	for i in 15:
		var value=i*2.39996+salt
		var k=value+.182*sin(value*5.87)
		var line=Vector2.from_angle(k)
		var across=line.orthogonal()
		var amplitude=(.362+.122*sin(i*4.981+salt*5.))*spread
		var bend=sin(i*5.03+salt)*.415+.218
		var r=spread*(.046+.022*cos(i*5.18+salt))
		var poly=PackedVector2Array()
		var sections=13 if spread>78. else 7
		for j in 2*sections:
			var z=float(j if j<=sections else 2*sections-j)/float(sections)
			var side=1. if j<sections else -1.
			var part=.88+.16*sin(7.57*j+value)
			var tooth=1. if j%2==0 else (.625+.199*sin(1.72*j+value))
			var u=z
			if j!=0 and j!=sections:u+=.018*tooth*part
			var width=side*r*sin(PI*z)*part*tooth
			var xy=line*(amplitude*u)+across*(bend*u*(1.-u)*amplitude+width)
			poly.append(p+xy*Vector2(1.,.627)-away*z*z)
		# The far edge can turn back over itself at a very low sun. In that
		# case omit the individual quill, never fall back to a solid star.
		var indices=Geometry2D.triangulate_polygon(poly)
		if not indices.is_empty():paper.draw_colored_polygon(poly,_ink(.69+.104*sin(i*32.7+salt),1.))


# Slim evergreens throw two or three distinct tapered shadows. Their broad
# dimension is on the ground, so it is foreshortened across the sightline.
func _needles(foot:Vector2,height:float,radius:float,seed0:float,fir:bool):
	var ray=cast_vector(height)
	var cross=Vector2(-ray.y,.397*ray.x)/maxf(1.,Vector2(ray.y,.63*ray.x).length())
	var top=foot+ray
	_limb(foot,top,maxf(.82,.18*radius),.2,.552)
	var profile=PackedVector2Array()
	var n=22 if fir else 13
	for j in 2*n:
		var z=float(j if j<=n else n*2-j)/n
		var side=1. if j<=n else -1.
		var bulge=pow(maxf(.0,sin(z*PI)),.565)*(1.164-z*.522)
		if fir:bulge=pow(maxf(.0,1.-z),.83)*smoothstep(.0,.104,z)*1.23
		if j==0 or j==n:bulge=0.
		var jag=1.+.066*sin(3.78*j+seed0)
		if fir and j%2==1:jag*=.695
		var center=foot.lerp(top,z)
		profile.append(center+cross*(bulge*radius*side*jag))
	paper.draw_colored_polygon(profile,_ink(.732,1.))

# Project only the branching volume. Vertex colours retain local UV on
# the cropped atlas so that the distal leaves can have an irregular edge.
func _crown(tex:AtlasTexture,hub:Vector2,span:Vector2,lower:float,depth:float,alpha:float):
	var along=Vector2(span.x*.5,0.)
	var axis_y=Vector2(depth*.5,span.y*.5)
	var box=PackedVector2Array([hub-along-axis_y,hub+along-axis_y,hub+along+axis_y,hub-along+axis_y])
	var uv=PackedVector2Array()
	var colours=PackedColorArray()
	for uv0:Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
		uv.append((tex.region.position+tex.region.size*uv0*Vector2(1.,lower))/tex.atlas.get_size())
		colours.append(Color(1.,uv0.x,uv0.y,alpha))
	paper.draw_polygon(box,colours,uv,tex.atlas)

func plant(tex:AtlasTexture,area:Rect2,page:String,id:int):
	var cfg:Array=GROVES[page][id]
	var kind:int=cfg[4]
	var w=area.size.x
	var h=area.size.y
	var foot=Vector2(area.position.x+cfg[0]*w,area.end.y-maxf(1.,h*.024))
	var lean:float=w*(cfg[1]-cfg[0])
	var rise:float=h*cfg[2]
	var span:float=w*cfg[3]
	var ray=cast_vector(rise)
	var hub=foot+Vector2(lean,0.)+ray
	marks.append([foot,hub,lean,rise,page,id])
	var dense=kind in [THICKET,SPIRE,LOW,BUSH,FAN,PAIR,GROVE]
	var ground=(.37 if dense else .192)*w
	_pin(foot,ground,clampf(ground*.296,1.5,7.4),.72)
	if phase==3:return
	var salt=fposmod(foot.x*.276+foot.y*.192,TAU)
	match kind:
		PALM:
			_fronds(foot,lean,rise,span,salt)
		PAIR,GROVE:
			var group=kind==GROVE
			var double=page=="coastal_garden"
			var palms=[[.234,.249,.575,.552],[.482,.502,.718,.665],[.713,.731,.524,.54]] if group else (
				[[.423,.367,.708,.796],[.606,.742,.422,.587]] if double else [[.411,.268,.713,.683],[.51,.719,.492,.596]])
			for v in palms:
				var pin=Vector2(area.position.x+w*v[0],foot.y)
				_fronds(pin,(v[1]-v[0])*w,h*v[2],w*v[3],salt+v[0]*3.89)
		SPIRE:
			var multi=id==6
			var stems=[[.218,.676,.23],[.498,.919,.248],[.756,.588,.21]] if multi else [[.348,.927,.228],[.729,.757,.199]]
			for needle in stems:
				var first=Vector2(area.position.x+w*needle[0],foot.y)
				_needles(first,h*needle[1],w*needle[2],salt+needle[0],multi)
		LOW:
			if page=="coastal_garden" and id==6:
				prop(tex,area,.395,.085)
			else:
				_crown(tex,hub,Vector2(span*.971,span*.423),1.,ray.x*.15,.637)
		THICKET,FAN:
			for i in 4:
				var local=(i-1.5)*.13*span
				_limb(foot+Vector2(local,0),hub+Vector2(local*1.29,0),span*.046,span*.074,.364)
			_crown(tex,hub,Vector2(span,span*.593+rise*.19),.898,ray.x*.255,.789)
		_:
			var bush=kind==BUSH
			var radius=clampf(.051*span,1.,6.3)
			_bole(foot,hub,radius,lean)
			var fork=foot.lerp(hub,.407)
			_limb(fork,hub+Vector2(span*.225,.0),radius*.608,.82,.483)
			_limb(fork,hub-Vector2(span*.22,.04*span),radius*.521,.92,.489)
			_crown(tex,hub,Vector2(span,span*(.564 if bush else .59)),.88 if bush else .813,ray.x*.137,.832)

func yard(stock):
	for entry in stock.items:
		var r:Rect2=entry.box
		if entry.kind=="yard":
			var code:int=entry.id
			if code<8 or (code>=16 and code<=23):
				plant(entry.tex,r,"coastal_garden" if code<8 else "tide_pile",code%16)
				continue
			prop(entry.tex,r,.31,.078)
		elif entry.kind=="hearth" and entry.id==6:
			_pin(r.get_center()+Vector2(0.,r.size.y*.192),r.size.x*.485,r.size.y*.341,.78)
		else:
			prop(entry.tex,r,.765 if entry.kind=="terrace" else .593,.052)
