extends RefCounted
## The Tejo painting shares the old port's 32 by 32 map. Only UVs vary.
## Landmarks are in original PortUI units -> coordinates on the painted sheet.
const Art=preload("res://hd/bank.gd")
const SURFACE=preload("res://hd/tejo_surface.gdshader")
const COVER=preload("res://hd/tejo_cover.gdshader")
const STEP=8
const SAMPLES=129
const SIZE=1254.
const NORTH=[0,0,96,111,176,210,256,307,288,346,368,446,448,544,480,583,528,638,576,695,672,800,768,918,816,979,864,1040,960,1154,1024,1254]
const SOUTH=[0,0,16,27,64,85,112,151,160,215,184,246,208,281,248,318,288,346,368,449,448,547,480,583,528,638,576,695,640,767,720,865,800,964,832,993,880,1074,960,1176,1024,1254]
const WHARF=[0,0,16,27,64,85,112,151,160,215,184,246,208,281,248,318,288,346,368,449,448,547,480,583,528,638,576,696,624,757,672,819,720,871,800,964,832,994,880,1070,960,1181,1024,1254]
const END=[0,0,288,351,512,609,768,916,1024,1254]
const RISE=[0,0,160,192,192,223,224,264,256,304,320,381,352,418,384,454,416,492,480,564,512,609,536,630,544,642,576,675,608,715,640,747,704,839,728,860,800,947,864,1035,896,1086,1024,1254]
const WEST=[0,0,160,192,192,223,224,264,256,304,320,381,352,418,384,454,416,492,512,592,536,630,544,642,576,675,608,715,640,747,704,839,728,860,800,947,864,1035,896,1086,1024,1254]
const EAST=[0,0,160,192,192,223,224,264,320,376,352,413,416,492,480,564,544,642,576,675,608,715,640,747,672,783,728,860,800,947,864,1035,896,1086,1024,1254]
# Separate eave and window stations. The canvas has a wider right
# transept, with the aisle off-centre; keep the door on its original tile.
const CHAPEL=[0,0,16,31,40,55,48,65,56,76,64,84,112,151,160,214,168,234,176,246,184,257,208,281]
const THRESHOLDS={0:Vector2(449,839),1:Vector2(1074,715),2:Vector2(1070,947),3:Vector2(757,947),4:Vector2(449,609),5:Vector2(638,192),6:Vector2(446,381),7:Vector2(979,492),8:Vector2(865,715),9:Vector2(180,381),10:Vector2(151,839)}
# Small enameled plaques next to the oak doors, not standing on the paths.
# Each coordinate is on the original game map.
const PLAQUES={
 0:Vector2(289,683),1:Vector2(830,588),2:Vector2(799,780),3:Vector2(578,778),
 4:Vector2(288,493),5:Vector2(471,130),6:Vector2(287,301),7:Vector2(768,396),
 8:Vector2(640,589),9:Vector2(99,301),10:Vector2(59,683)}
var ui
var region:="iberia"
var door_count:=11
var log_warnings:=false
var background:TextureRect
var surface:=ShaderMaterial.new()
var town_texture:Texture2D
var estate:Texture2D
var entrance:=Vector2.ZERO
var shadow:Node2D
var signs:Node2D
var phase:=-1
var old_filter:int
var old_tint:Color
var links:={}
var previous:={}
var contacts:={}
static var table:ImageTexture

static func sample(axis:Array,v:float)->float:
	for i in range(2,axis.size(),2):
		if v<=axis[i]:return remap(v,axis[i-2],axis[i],axis[i-1],axis[i+1])
	return float(axis[-1])

static func chart_point(point:Vector2)->Vector2:
	var x:=point.x
	var y:=point.y
	var u:=sample(NORTH,x)
	var v:=sample(RISE,y)
	if y>320.:
		var north_step:=smoothstep(320.,368.,y)
		if x<=288.:
			# Finish the horizontal bend inside the paved corner. In particular,
			# the trunks of both cypresses use one continuous vertical axis.
			var strip:=sample([0,0,16,27,64,85,112,151,128,172,144,185,160,194,176,210,208,281,248,318,288,346],x)
			var below_cypress:=smoothstep(488.,512.,y)
			var roadway:=smoothstep(376.,432.,y)
			u=lerpf(strip,sample(SOUTH,x),lerpf(below_cypress,roadway,smoothstep(148.,177.,x)))
			north_step=0.
		var slope:=lerpf(north_step,smoothstep(424.,472.,y),smoothstep(528.,632.,x))
		u=lerpf(u,sample(SOUTH,x),slope)
	if y>640.:
		u=lerpf(u,sample(WHARF,x),smoothstep(648.,664.,y))
	if x<=208. and y>488. and y<792.:
		var weight:=smoothstep(488.,504.,y)*(1.-smoothstep(712.,792.,y))
		u=lerpf(u,sample(CHAPEL,x),weight)
	if y>800.:u=lerpf(u,sample(END,x),smoothstep(800.,864.,y))
	if x<280.:v=lerpf(v,sample(WEST,y),1.-smoothstep(248.,280.,x))
	# Only interpolate in the grass and street between buildings. Each
	# roof must use its own alignment all the way across, including the eaves.
	if x>456.:
		var seam:=smoothstep(576.,640.,x) if y<=640. else smoothstep(456.,480.,x)
		v=lerpf(v,sample(EAST,y),seam)
	# The shop has a stall taking up its right bay. Register its off-centre
	# threshold separately from the projecting roof and the straight paving.
	if x>=96. and x<=256. and y>264. and y<328.:
		var gate_x:=sample([96,111,128,134,160,161,176,180,192,200,224,253,256,307],x)
		var influence:=smoothstep(264.,272.,y)*(1.-smoothstep(320.,328.,y))
		u=lerpf(u,gate_x,influence)
	return Vector2(u,v)

static func coordinates()->ImageTexture:
	if table!=null:return table
	var points=Image.create_empty(SAMPLES,SAMPLES,false,Image.FORMAT_RGF)
	for row in SAMPLES:
		for column in SAMPLES:
			var p:=chart_point(Vector2(column*STEP,row*STEP))
			points.set_pixel(column,row,Color(p.x,p.y,0.,1.))
	table=ImageTexture.create_from_image(points)
	return table

func init(port,_key:String,period:int):
	ui=port
	background=ui._town_map_rect
	old_filter=ui._actor_layer.texture_filter
	old_tint=ui._actor_layer.modulate
	town_texture=Art.load_sheet("tejo")
	var threshold:Array=Art.town("lisbon").doors["7"]
	entrance=Vector2((threshold[0]+.5)*32.,threshold[1]*32.)
	estate=Art.load_sheet("tejo_ferreiro")
	surface.shader=SURFACE
	surface.set_shader_parameter("ferreiro",estate)
	surface.set_shader_parameter("garden",Art.load_sheet("tejo_garden"))
	surface.set_shader_parameter("portal",entrance)
	surface.set_shader_parameter("coordinates",coordinates())
	shadow=Node2D.new()
	shadow.name="LisbonFooting"
	background.add_child(shadow)
	background.move_child(shadow,0)
	signs=Node2D.new()
	signs.name="LisbonGuildSigns"
	signs.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	background.add_child(signs)
	background.move_child(signs,1)
	signs.draw.connect(_draw_plaques)
	clock(period)
	refresh()

func _draw_plaques():
	for id in PLAQUES:
		var p:Vector2=PLAQUES[id]
		var side:float=24. if id==5 else 22.
		var badge=Art.atlas("signs",id,Art.RECTS.data.signs)
		var rect=Rect2(p-Vector2.ONE*side*.5,Vector2.ONE*side)
		if id!=5:
			var toe=Vector2(p.x, Art.TOWNS.data.lisbon.doors[str(id)][1]*32.+.4)
			signs.draw_set_transform(toe+Vector2(.8,.2),0.,Vector2(1.,.28))
			signs.draw_circle(Vector2.ZERO,8.,Color(.09,.04,.0,.37),true,-1.,true)
			signs.draw_set_transform_matrix(Transform2D.IDENTITY)
			signs.draw_line(toe,p,Color("442812"),5.3,true)
			signs.draw_line(toe-Vector2(.95,1.8),p-Vector2(.95,0.),Color("b17a43"),1.6,true)
			signs.draw_line(toe+Vector2(-2.,-1.),toe+Vector2(2.,-1.),Color("654127"),1.7,true)
		signs.draw_texture_rect(badge,Rect2(rect.position+Vector2(1.4,2.0),rect.size),false,Color(.09,.05,.02,.51))
		signs.draw_texture_rect(badge,rect,false)

func _set_contact(actor:TextureRect,foot:Vector2,mask:ShaderMaterial):
	var plane:ColorRect=contacts.get(actor)
	if plane==null:
		plane=ColorRect.new()
		plane.name="Shadow"
		plane.mouse_filter=Control.MOUSE_FILTER_IGNORE
		plane.size=Vector2(72,28)
		plane.material=mask.duplicate(false)
		plane.material.set_shader_parameter("shade",true)
		shadow.add_child(plane)
		contacts[actor]=plane
	plane.visible=true
	plane.position=foot-Vector2(36,10)
	plane.material.set_shader_parameter("origin",plane.position)
	plane.material.set_shader_parameter("feet",foot)
	plane.material.set_shader_parameter("cast_dir",[Vector2(-19,5),Vector2(5,2),Vector2(21,5),Vector2(0,1)][phase])

func clock(period:int):
	if phase==period:return
	phase=period
	surface.set_shader_parameter("period",phase)
	signs.modulate=Art.sign_tint(phase)

func refresh():
	if background.texture!=town_texture or background.material!=surface:
		background.texture=town_texture
		background.material=surface
		background.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		ui._roof_overlay.texture=null
		ui._roof_overlay.material=null
		ui._actor_layer.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	for actor in ui._actor_layer.get_children():
		if not (actor is TextureRect) or not actor.visible or not actor.texture:continue
		if not links.has(actor):
			var cover:=ShaderMaterial.new()
			cover.shader=COVER
			cover.set_shader_parameter("coordinates",table)
			cover.set_shader_parameter("scenery",town_texture)
			cover.set_shader_parameter("portal",entrance)
			cover.set_shader_parameter("ferreiro",estate)
			previous[actor]=actor.material
			links[actor]=cover
		var mat:ShaderMaterial=links[actor]
		if actor.material!=mat:actor.material=mat
		var toe:Vector2=actor.position+actor.size*Vector2(.5,1.)
		mat.set_shader_parameter("origin",actor.position)
		mat.set_shader_parameter("feet",toe)
		_set_contact(actor,toe,mat)
	for actor in links.keys():
		if not is_instance_valid(actor):
			if contacts.has(actor):contacts[actor].queue_free()
			contacts.erase(actor)
			links.erase(actor)
			previous.erase(actor)
		elif contacts.has(actor) and (not actor.visible or not actor.texture):contacts[actor].hide()

func dispose():
	for obj in [shadow,signs]:
		if is_instance_valid(obj):
			obj.hide()
			obj.queue_free()
	if is_instance_valid(ui) and is_instance_valid(ui._actor_layer):
		ui._actor_layer.texture_filter=old_filter
		ui._actor_layer.modulate=old_tint
	for obj in links:
		if is_instance_valid(obj) and obj.material==links[obj]:obj.material=previous[obj]
	contacts.clear()
	links.clear()
	previous.clear()
	ui=null
	background=null
