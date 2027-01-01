extends RefCounted
## Ningbo's individually registered painting. Navigation belongs to the port.
const Art=preload("res://hd/bank.gd")
const COVER=preload("res://hd/actor_cover.gdshader")
const SHORE=preload("res://hd/harbour.gdshader")
const index=4
const revised=true
var region:="ming"
var door_count:=7
var log_warnings:=false
var _shadow:Node2D
var background
var town_texture:Texture2D
var surface:=ShaderMaterial.new()
var front:=ShaderMaterial.new()
var phase:=-1
var ui
var filter
var old_tint

func init(t, _key:String, time:int):
	ui=t
	filter=ui._actor_layer.texture_filter
	old_tint=ui._actor_layer.modulate
	background=ui._town_map_rect
	town_texture=Art.load_sheet("harbour_e")
	surface.shader=SHORE
	front.shader=SHORE
	front.set_shader_parameter("foreground",true)
	for mat in [surface,front]:
		mat.set_shader_parameter("tile_relief",Art.load_sheet("harbour"))
		mat.set_shader_parameter("detail_gain",.55)
		mat.set_shader_parameter("style",4)
		mat.set_shader_parameter("breeze",.50)
		mat.set_shader_parameter("sun_surface",town_texture)
	clock(time)
	refresh()

func dispose():
	if is_instance_valid(_shadow):
		_shadow.hide()
		_shadow.queue_free()
	if is_instance_valid(ui) and is_instance_valid(ui._actor_layer):
		ui._actor_layer.texture_filter=filter
		ui._actor_layer.modulate=old_tint
		for actor in ui._actor_layer.get_children():
			actor.self_modulate=Color.WHITE
			_update_cover(actor,ui,false)
	background=null
	ui=null

func clock(value:int):
	if phase==value:return
	phase=value
	for mat in [front,surface]:
		mat.set_shader_parameter("light_period",float(phase))

func refresh():
	var p:=phase
	if ui._town_map_rect.texture != town_texture or ui._town_map_rect.material != surface:
		for layer in [ui._town_map_rect,ui._roof_overlay]:
			layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if index == 3 else CanvasItem.TEXTURE_FILTER_LINEAR
			layer.texture = town_texture
		ui._town_map_rect.material = surface
		ui._roof_overlay.material = front
		ui._actor_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not is_instance_valid(_shadow) or _shadow.get_parent() != ui._town_map_rect:
		_shadow = Node2D.new()
		_shadow.name = "HarbourShadows"
		ui._town_map_rect.add_child(_shadow)
		ui._town_map_rect.move_child(_shadow,0)
		_shadow.draw.connect(_cast_shadows.bind(ui, _shadow))
	_shadow.visible = true
	_shadow.queue_redraw()
	ui._actor_layer.modulate = [Color(.92,.935,.97),Color(1.,.977,.921),Color(1.,.829,.677),Color(.74,.8,.96)][p]
	if revised and p!=1:
		ui._actor_layer.modulate = [Color(.92,.94,1.), Color.WHITE,Color(1.,.898,.857), Color(.695,.775,.97)][p]
	for actor in ui._actor_layer.get_children():
		if not actor.visible or not actor.texture: continue
		actor.self_modulate = _accent(actor, ui, p) if revised else Color.WHITE
		_update_cover(actor,ui,revised)

# Actors use the same map-local light centres as the painted layer.
func _update_cover(actor, ui, enabled: bool) -> void:
	if not actor is TextureRect: return
	var mat := actor.material as ShaderMaterial
	if not enabled:
		if mat and mat.shader==COVER: actor.material=null
		return
	if not mat:
		if actor.material!=null: return
		mat=ShaderMaterial.new()
		mat.shader=COVER
		actor.material=mat
	if mat.shader!=COVER: return
	var scale_factor: Vector2 = Vector2(1254.,1254.)/ui._town_map_rect.size
	mat.set_shader_parameter("origin",actor.position*scale_factor)
	mat.set_shader_parameter("actor_size",actor.size*scale_factor)
	if mat.get_shader_parameter("scenery")!=town_texture:
		mat.set_shader_parameter("scenery",town_texture)
		mat.set_shader_parameter("style",index)

func _accent(actor, ui, p: int) -> Color:
	if p!=3 and p!=2: return Color.WHITE
	var foot: Vector2 = _art_point(actor.position + actor.size * Vector2(.5,.932))
	var energy := 0.
	for center in [Vector2(805,505),Vector2(290,778),Vector2(333,506),Vector2(558,331),Vector2(492,930)]:
		var dist: Vector2 = (foot-center)/Vector2(87.,49.)
		var weight := 1.0 if center.x==805. else (.79 if center.x==290. else .34)
		energy=maxf(energy,weight*exp(-dist.length_squared()))
	if p==2: energy*=.18
	return Color(1.+.56*energy,1.+.25*energy,1.-.12*energy)

func _cast_shadows(ui, under: Node2D) -> void:
	var period := phase
	for actor in ui._actor_layer.get_children():
		if not actor.visible or not actor.texture:
			continue
		var foot: Vector2 = actor.position + actor.size * Vector2(.5,.932)
		if revised:
			var at: Vector2 = _art_point(foot)
			if Rect2(408.,427.,109.,68.).has_point(at): continue
			var covered:=false
			for grove in [Vector4(620,546,84,70),Vector4(947,544,97,62),Vector4(970,374,83,101),Vector4(934,150,112,90),Vector4(325,272,84,68),Vector4(178,382,46,68)]:
				if ((at-Vector2(grove.x,grove.y))/Vector2(grove.z,grove.w)).length_squared() < 1.:
					covered=true
					break
			if covered: continue
		if period != 1:
			# The small contact shadow stays put as sun and lantern shadows turn.
			var axis := Vector2(-1.,.25) if period==0 else Vector2(1.,.25)
			var reach := 22. if period==0 else 26.
			if period==3:
				var local: Vector2 = _art_point(foot)
				var source:=Vector2(805,462) if local.y<618. else Vector2(295,725)
				axis=(local-source).normalized()*Vector2(1.,.45)
				reach=10.*exp(-local.distance_squared_to(source)/27500.)
			for i in 14:
				var k:=i/13.
				under.draw_set_transform(foot+axis*reach*k-Vector2(0.,.8),0.,Vector2(1.,.34))
				under.draw_circle(Vector2.ZERO,8.5+2.2*k,Color(.038,.043,.105,(.081-.048*k) if period!=3 else .024),true,-1.,true)
			under.draw_set_transform(foot-Vector2(0.,.72),0.,Vector2(1.,.30))
			under.draw_circle(Vector2.ZERO,8.,Color(.035,.030,.064,.33),true,-1.,true)
			continue
		for i in 5:
			var f: float = float(i)/4.0
			under.draw_set_transform(foot + Vector2(2.4+f*1.8,-.7),-.04,Vector2(1.,.29))
			under.draw_circle(Vector2.ZERO,7.0+5.*f,Color(.12,.075,.05,.127-.064*f),true,-1.,true)

# Light probes sample the same registration as the background, never physics.
static func _art_point(pos: Vector2) -> Vector2:
	var p := pos*(1254./1024.)
	var x := p.x
	var y := p.y
	var wall := smoothstep(347.,377.,y)*(1.-smoothstep(523.,715.,y))
	p.x+=wall*(25.*smoothstep(343.,471.,x)*(1.-smoothstep(471.,573.,x)))
	p.x+=38.*smoothstep(903.,1017.,x)*(1.-smoothstep(1017.,1147.,x))*smoothstep(456.,575.,y)*(1.-smoothstep(777.,935.,y))
	return p
