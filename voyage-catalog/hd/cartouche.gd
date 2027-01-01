extends ColorRect
const Painter=preload("res://hd/cartouche.gdshader")
const Art=preload("res://hd/bank.gd")
const Ocean=preload("res://hd/ocean.gd")
var station
var surface
var coast
func prepare(node,terrain):
	name="Portolan"
	color=Color.WHITE
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	show_behind_parent=true
	station=node
	coast=terrain
	node.add_child(self)
	focus_mode=Control.FOCUS_NONE
	redraw()
func _process(_dt):
	if visible!=Art.on:refresh_state()
func refresh_state():
	redraw()
	station.queue_redraw()
func redraw():
	visible=Art.on
	if not is_visible_in_tree():return
	if not surface:
		surface=ShaderMaterial.new()
		surface.shader=Painter
		surface.set_shader_parameter("linen",Ocean.grain())
		surface.set_shader_parameter("relief",Ocean.layer(coast))
		surface.set_shader_parameter("mask_map",station.texture)
		material=surface
	var frame=station.frame()
	if not frame.has_area():return
	position=frame.position
	size=frame.size
	var span:=1./float(station.scale_level)
	var origin:Vector2=station.center/Vector2(2160.,1080.)-Vector2.ONE*span*.5
	surface.set_shader_parameter("projection",Vector4(origin.x,origin.y,span,span))
	surface.set_shader_parameter("extent",size)
