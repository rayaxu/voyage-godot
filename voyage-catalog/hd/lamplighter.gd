extends RefCounted
## World-space lamps. The quay can register its own shore reflections.
const Light=preload("res://hd/lantern_pool.gdshader")
const Fronts=preload("res://hd/portico.gd")
var emitters:=[]
var wall_flames:=[]
var apertures:Node2D
# Values select the lamp pass in lantern_pool. Keep quay lights at .60.
const SCATTER=.50
const CORE=.70
var hearth=Vector2(-2048.,-2048.)
var mat:=ShaderMaterial.new()
func _init():
	mat.shader=Light

func pool(point:Vector2,radii:Vector2,strength:float,kind:float=0.25):
	var pigment=Color(1.,.536,.223,kind)
	if kind>.45:pigment=Color(1.,.611,.276,kind)
	if kind>.8:pigment=Color(1.,.604,.247,kind)
	pigment.r*=strength
	pigment.g*=strength
	pigment.b*=strength
	emitters.append([Rect2(point-radii,radii*2.),pigment])

func on_pier(point:Vector2,foot:Vector2,water:Vector2,along:bool):
	pool(point,Vector2(31.,32.),.865,.6)
	pool(foot,Vector2(57.,42.),.369)
	if along:pool(water+Vector2(0.,24.),Vector2(23.,42.),.656,.93)
	else:pool(water+Vector2(20.,4.),Vector2(21.,30.),.58,.93)

func install(st):
	st.light.material=mat
	apertures=Node2D.new()
	apertures.name="WallLanterns"
	apertures.material=mat
	st.masonry.add_child(apertures)
	apertures.draw.connect(_draw_apertures)
	mat.set_shader_parameter("hearth",hearth)
	for b in st.designs:
		var foot=Vector2(b.gate,b.y)
		var busy=b.slot in [1,4,0]
		var tall=b.slot==10 or b.slot==5
		var factor=.245 if busy else (.105 if tall else .166)
		if b.has("timber"):factor*=.71
		var span=clampf(b.area.size.x*.457,47.,84.)
		pool(foot+Vector2(0.,5.),Vector2(span,49. if busy else 39.),factor)
		pool(foot+Vector2(0.,22.),Vector2(54.,51.),factor*.43)
		if b.has("cross") or b.has("timber"):continue
		for part in b.parts:
			if part.role not in ["bays","entry"]:continue
			var lights=Fronts.RECT.data[part.name][part.idx][6]
			for window in lights:
				var r:Rect2=part.dest
				var p=Fronts.project_detail(part,Vector2(window[0],window[1]))
				if window[2]<0.:
					var d=clampf(r.size.x*absf(window[2])*2.82,24.,38.)
					pool(p,Vector2(d,d),.717,SCATTER)
					var lamp=emitters.back()
					wall_flames.append([lamp[0],Color(lamp[1],CORE)])
					pool(Vector2(p.x,foot.y-9.),Vector2(46.,49.),.223)
					pool(Vector2(p.x+3.,foot.y+8.),Vector2(47.,28.),.162)
				elif window[1]>.615 and absf(p.x-b.gate)>13.:
					pool(p,Vector2(27.,31.),.143 if busy else .086)
					pool(Vector2(p.x,foot.y+2.),Vector2(26.,24.),.093 if busy else .049)
func _draw_apertures():
	for pt in wall_flames:apertures.draw_rect(pt[0],pt[1])
func set_period(phase:int):
	# Update before either layer paints. No one-frame flash when sleeping.
	apertures.visible=phase>=2
	mat.set_shader_parameter("late",1. if phase==3 else .245)
func paint(canvas:Node2D,phase:int):
	if phase<2:return
	for pt in emitters:canvas.draw_rect(pt[0],pt[1])
