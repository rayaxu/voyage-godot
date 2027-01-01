extends Control
## Re-present the small fixed battle paintings while retaining their source
## anchor coordinates and the display's native aspect. Legacy chapter saves
## can still visit each of the two sets of four manoeuvre plates.
const Art=preload("res://hd/bank.gd")
const Surface=preload("res://hd/ocean.gd")
const Fleet=preload("res://hd/flotilla.gd")
const CHARTS={"massawa_battle":[[120,104,2],[136,48,4],[136,96,4],[152,40,4],[184,40,0],[184,104,0],[216,40,4],[216,120,4]],
	"massawa_maneuver_1":[[120,112,4],[152,80,5],[152,112,5],[184,80,4]],
	"massawa_maneuver_2":[[120,112,4],[120,128,4],[152,112,5]],
	"massawa_maneuver_3":[[120,64,4],[88,128,5],[104,104,5],[120,128,5]],
	"massawa_maneuver_4":[[120,16,4],[72,104,4],[104,104,5],[120,96,4],[152,128,4]],
	"massawa_second_battle":[[120,104,2],[120,40,3],[168,96,3],[184,104,3],[200,64,3],[200,80,3]],
	"massawa_second_maneuver_1":[[120,112,4],[136,120,4],[184,112,4],[184,128,4]],
	"massawa_second_maneuver_2":[[120,112,4]],
	"massawa_second_maneuver_3":[[120,64,4],[184,112,3],[232,120,3]],
	"massawa_second_maneuver_4":[[120,16,4],[120,112,3],[200,72,4]],
	"madeira_encounter":[[120,111,4],[120,144,0]],
	"catalina_formation":[[46,37,2],[61,30,4]]}
var source:TextureRect
var plate:String
var field=Surface.new()
var model:String="caravela_latina"
var paper:Texture2D
var factor:float=0.
var origin:=Vector2.ZERO
var wait:=0.
var pause_clock:=false
func assign(page:TextureRect,route:String,ship:String):
	plate=route
	model=ship
	source=page
	paper=page.texture
	name="HDFormation"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	clip_contents=true
	page.add_child(self)
	page.move_child(self,0)
	field.mount(self,true)
	source.resized.connect(_layout)
	_layout()
	_sync_plate()
func _layout():
	if not is_instance_valid(source) or paper==null:return
	var span=source.size/paper.get_size()
	factor=maxf(span.x,span.y) if source.stretch_mode==TextureRect.STRETCH_KEEP_ASPECT_COVERED else minf(span.x,span.y)
	if factor<=0.:return
	var center=paper.get_size()*.5
	if plate=="madeira_encounter":
		factor*=2.38
		center=Vector2(120.,126.)
	# Water occupies the spare horizontal paper. Chart coordinates and the
	# original visible top/bottom of the old tactical frames stay intact.
	size=source.size.ceil()
	position=Vector2.ZERO
	origin=size*.5-center*factor
	var coverage=size/factor
	field.frame(Rect2(Vector2.ZERO,size),Rect2(Vector2(21.,-47.)-origin*(.153/factor),coverage*.153),0)
	queue_redraw()
func _sync_plate():
	visible=Art.on and is_instance_valid(source) and source.texture==paper and source.is_visible_in_tree() and factor>0.
func _process(delta):
	_sync_plate()
	if not visible or pause_clock:return
	wait+=minf(delta,.09)
	if wait>1./30.:
		wait=fmod(wait,1./30.)
		queue_redraw()
func _wind_indication(at:Vector2,friendly:bool):
	var p=at+Vector2(-.8,-6.94)*factor
	var ink=Color("bc3133" if friendly else "196446")
	var scale=factor*.78
	var bob=cos(.3+field.clock*3.+at.x*.016)*.32*scale
	var tail=p+Vector2(5.7*scale,bob)
	draw_line(p+Vector2(0.,2.9*scale),p-Vector2(0.,1.02*scale),Color("5f4025"),maxf(.45,.281*scale),true)
	var line=PackedVector2Array([p-Vector2(0.,.61*scale),tail,p+Vector2(0.,1.5*scale)])
	draw_colored_polygon(line,ink)
	draw_line(line[0],line[1],Color("ffdda1"),maxf(.35,.21*scale),true)
func _figure(at:Vector2,label:String,col:Color):
	var font=ThemeDB.fallback_font
	var n=maxi(9,roundi(7.40*factor))
	var text_width=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,n).x
	var start=(at-Vector2(text_width*.5,10.42*factor)).round()
	draw_string_outline(font,start,label,HORIZONTAL_ALIGNMENT_LEFT,-1,n,maxi(1,roundi(factor*1.15)),Color(.125,.038,.045,.94))
	draw_string(font,start,label,HORIZONTAL_ALIGNMENT_LEFT,-1,n,col)
func _draw():
	if not Art.on or not CHARTS.has(plate) or factor<=0.:return
	var group:Array=CHARTS[plate]
	for j in range(group.size()-1,-1,-1):
		var entry=group[j]
		var home=j==0
		var centred=origin+Vector2(entry[0],entry[1])*factor
		var vessel=model if home else "md_ship_10" if plate=="catalina_formation" else "md_ship_21" if "massawa" in plate else "nao"
		var angle=Vector2.UP.rotated(float(entry[2])*PI*.25)
		var unit=Vector2.ONE*factor*(6.30 if home else 7.61)/Fleet.size_class(vessel)
		Fleet.chart(self,vessel,centred,unit,angle,field.clock,home)
		_wind_indication(centred,home)
	if plate=="madeira_encounter":
		# Values are part of this historic illustration, never new damage rolled by the game.
		_figure(origin+Vector2(120.,111.)*factor,"27",Color("ff7849"))
		_figure(origin+Vector2(120.,144.)*factor,"20",Color("fffde0"))
