extends RefCounted
## A registered port illustration. The host does all navigation, interaction
## and collision. Coordinates represent original picture space, in pixels.
const Art=preload("res://hd/bank.gd")
const SURFACE=preload("res://hd/painted_surface.gdshader")
const COVER=preload("res://hd/painted_cover.gdshader")
const LIST=preload("res://hd/painted.json")
var old_filter
var old_tint
var phase:=-1
var surface=ShaderMaterial.new()
var table:ImageTexture
var shadow
var signs
var ui
var town_texture:Texture2D
var background:TextureRect
var links={}
var contacts={}
var previous={}
var spec:Dictionary
var designs:Array=[]
var region:String
var door_count:=0
var log_warnings:Array=[]
var cover_template:ShaderMaterial
var peak_error=0.
var least_jacobian=1.
var total_mesh_error=0.
var plants=0

static func _pack(rows:Array,capacity:int)->PackedVector4Array:
	var arr=PackedVector4Array()
	arr.resize(capacity)
	for j in mini(rows.size(),capacity):
		var e=rows[j]
		arr[j]=Vector4(e[0],e[1],e[2],e[3])
	return arr

# A local translation remains constant all the way across a front. The
# transition to the next facade is restricted to the open ground in between.
# This avoids splitting the image down the centre of a door.
func _register():
	var uv=Image.create(65,65,false,Image.FORMAT_RGF)
	var ratio=Vector2(town_texture.get_size())/1024.
	var shifts=[]
	for d in designs:
		var delta:Vector2=d.source-d.pivot*ratio
		peak_error=maxf(peak_error,delta.length())
		# The church has its own projection. Its long centre aisle must
		# not pull the masonry, road or tavern across the square upright.
		if spec.get("projection","")=="santa_ana" and d.slot==10:delta=Vector2(-4.,1.5)
		shifts.append(delta)
	for j in 65:
		for i in 65:
			var q=Vector2(i,j)*16.
			var out=q*ratio
			var total=.012
			var move=Vector2.ZERO
			for n in designs.size():
				var d=designs[n]
				var sep=(q-d.pivot).abs()
				if sep.length_squared()<.01:
					move=shifts[n]
					total=1.
					break
				if sep.x>384. or sep.y>352.:continue
				var off=Vector2(maxf(0.,sep.x-minf(68.,d.half)),maxf(0.,absf(q.y-d.pivot.y+41.)-55.))
				var w=1./(1.+off.length_squared()/849.)
				w*=w
				move+=shifts[n]*w
				total+=w
			var bounds=Vector2(minf(q.x,1024.-q.x),minf(q.y,1024.-q.y))
			out+=move/total*Vector2(smoothstep(0.,32.,bounds.x),smoothstep(0.,32.,bounds.y))
			if spec.get("projection","")=="santa_ana" and q.x>=144. and q.x<=512. and q.y>=144. and q.y<480.:
				# One transverse ridge over the full seven-cell rear block,
				# with the three-cell porch two steps farther down the nave.
				# Every line on the tiles is horizontal within the silhouette.
				var blend=clampf((q.x-152.)/72.,0.,1.)*(1.-smoothstep(448.,512.,q.x))*smoothstep(144.,208.,q.y)*(1.-smoothstep(416.,480.,q.y))
				var y=390.+(q.y-320.)*1.243
				if q.y>320.:
					var min_y=390.+(minf(q.y,384.)-320.)*1.625+maxf(0.,q.y-384.)*1.25
					var depth=smoothstep(238.,288.,q.x)*(1.-smoothstep(384.,430.,q.x))
					y=lerpf(390.+(q.y-320.)*1.253,min_y,depth*(1.-smoothstep(384.,464.,q.y)))
				out=out.lerp(Vector2(405.+(q.x-336.)*1.284,y),blend)
			uv.set_pixel(i,j,Color(out.x,out.y,0.,1.))
			if i>0 and j>0:
				var left=uv.get_pixel(i-1,j)
				var top=uv.get_pixel(i,j-1)
				var a=out-Vector2(left.r,left.g)
				var b=out-Vector2(top.r,top.g)
				var jac=a.cross(b)/(256.*ratio.x*ratio.y)
				if jac<least_jacobian and jac<.54:print("Surface compression ",q," ",a," ",b," ",jac)
				least_jacobian=minf(least_jacobian,jac)
	for d in designs:
		var px=uv.get_pixel(roundi(d.pivot.x/16.),roundi(d.pivot.y/16.))
		var err=Vector2(px.r,px.g)-d.source
		total_mesh_error=maxf(err.length(),total_mesh_error)
		d.axis=d.pivot+err/ratio-Vector2(0.,1.65)
	if total_mesh_error>.05 or least_jacobian<=.54:log_warnings.append("registration")
	table=ImageTexture.create_from_image(uv)

func init(port,key:String,period:int):
	ui=port
	background=ui._town_map_rect
	old_filter=ui._actor_layer.texture_filter
	old_tint=ui._actor_layer.modulate
	spec=LIST.data[key]
	var info=Art.town(key)
	region=info.region
	town_texture=Art.load_sheet(spec.art)
	var ratio=Vector2(town_texture.get_size())/1024.
	for k in info.doors:
		var e=info.doors[k]
		var d=spec.doors[k]
		var dest=Vector2(e[0]+.5,e[1])*32.
		var source=Vector2(d[0],d[1])
		var down=dest+(Vector2(d[2],d[3])-source)/ratio
		var h=float(info.houses[k][2])*15.-3.
		designs.append({"key":k,"slot":int(k),"pivot":dest,"source":source,"axis":dest,"half":h,"post":down})
	door_count=designs.size()
	_register()
	surface.shader=SURFACE
	surface.set_shader_parameter("coordinates",table)
	surface.set_shader_parameter("apron",spec.get("projection","")=="santa_ana")
	surface.set_shader_parameter("water_y",float(spec.get("water",880)))
	surface.set_shader_parameter("panes",_pack(spec.lamps,40))
	surface.set_shader_parameter("nlights",spec.lamps.size())
	cover_template=ShaderMaterial.new()
	cover_template.shader=COVER
	cover_template.set_shader_parameter("coordinates",table)
	cover_template.set_shader_parameter("scenery",town_texture)
	cover_template.set_shader_parameter("roofs",_pack(spec.roofs,32))
	cover_template.set_shader_parameter("nblocks",spec.roofs.size())
	cover_template.set_shader_parameter("groves",_pack(spec.groves,48))
	var roots=PackedFloat32Array()
	roots.resize(48)
	plants=spec.groves.size()
	for i in plants:roots[i]=spec.groves[i][4]
	cover_template.set_shader_parameter("roots",roots)
	cover_template.set_shader_parameter("ntrees",plants)
	shadow=Node2D.new()
	shadow.name="StreetFooting"
	background.add_child(shadow)
	background.move_child(shadow,0)
	signs=Node2D.new()
	signs.name="FacilitySigns"
	signs.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	background.add_child(signs)
	background.move_child(signs,1)
	signs.draw.connect(_draw_plaques)
	clock(period)
	refresh()
func _draw_plaques():
	for d in designs:
		var id:int=d.slot
		var p:Vector2=d.post-Vector2(0.,19.)
		var side:float=24. if id==5 else 22.
		var badge=Art.atlas("signs",id,Art.RECTS.data.signs)
		var rect=Rect2(p-Vector2.ONE*side*.5,Vector2.ONE*side)
		if id!=5:
			var toe=d.post+Vector2(0.,.4)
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
			var cover:ShaderMaterial=cover_template.duplicate(false)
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
