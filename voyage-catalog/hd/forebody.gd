extends Control
## Painted upper decks. The original cue clock owns every gesture. The wind
## and wharf animation advance in display time; neither touches the voyage RNG.
const Swell=preload("res://hd/ocean.gd")
const Art=preload("res://hd/bank.gd")
const Cast=preload("res://hd/east.gd")
const RAIL=preload("res://hd/deck_lines.gd")
const OLD="tableau_deck"
const SIBLINGS="hydro_feather"
const MING="hydro_hullming"
const ENEMY="hydro_atake"
const SCREEN=Rect2(0,0,960,439)
const COMPASS=Vector2(480,221)
const ZOOM=1.24
const MARGIN=Rect2(COMPASS-COMPASS/ZOOM,Vector2(960,439)/ZOOM)
const DIM=Color("101b34")
var stage
var surface
var ship: Texture2D
var pier: Texture2D
var rope=RAIL.new()
var cabin=preload("res://hd/lower_compartment.gd").new()
var selected:String=""
var voyage:String=""
var last_style:=-1
var soundings:=false
var at_berth:=false
var battle:=false
var late:=false
var measuring:=false
var release:=false
var shadow:Color
var size_box=Rect2()
var hour:=0.
var swell:=0.
var landing:=0.
var frames:=0
var painted:=0
var cut:=0
var lanyard:=1.
var stern:=1.
var passengers=[]
var passenger_line=0.
var advancing=false
var prior=-1.
var monitor=false
var log_cue={}
var compare=false
var original=false
var no_access=false
var lash:=Vector2.ZERO
func setup(source):
	stage=source
	name="ForedeckWater"
	mouse_filter=MOUSE_FILTER_IGNORE
	size=SCREEN.size
	clip_contents=true
	show_behind_parent=true
	hide()
	stage.add_child(self)
func possible()->bool:
	return not original and Art.on and (stage._on_deck() or (stage.place=="sakai_entry" and (stage.scene.has("bond_index") or stage.scene.has("field") or stage.scene.get("voyage_key","")=="urano10")))
func present():
	if not possible():
		if visible:hide()
		return
	voyage=stage.scene.get("voyage_key","")
	soundings=stage.place=="sakai_entry" and stage.scene.has("bond_index")
	measuring=stage.place=="sakai_entry" and stage.scene.has("field")
	battle=voyage=="urano10"
	late=voyage=="urano0"
	at_berth=stage._on_deck()
	release=voyage=="urano1"
	var key=MING if measuring else (ENEMY if battle else SIBLINGS)
	if compare:key=OLD
	if selected!=key:
		selected=key
		ship=Art.load_sheet(key)
	if not ship:
		hide()
		no_access=true
		return
	if at_berth and not pier:pier=Art.load_sheet("ferry_quays")
	if surface==null:
		surface=Swell.new()
		surface.mount(self,true)
		surface.set_process(false)
		surface.freeze=true
		surface.enabled=true
		surface.shader_mat.set_shader_parameter("coast",false)
		surface.shader_mat.set_shader_parameter("combat",false)
		surface.show()
	position=stage.stage.position
	scale=stage.stage.scale
	hour=stage.elapsed
	cut=stage.index
	var pitch=stage.age
	if last_style!=Art.ocean:
		last_style=Art.ocean
		surface.apply_surface(Art.ocean)
	var sky=Swell.STILL
	if late:sky=Swell.DARK.lerp(Swell.AURORA,.22)
	elif soundings:sky=Swell.DARK.lerp(Swell.STILL,.29)
	elif battle:sky=Swell.EVE.lerp(Swell.STILL,.28)
	elif release:sky=Swell.STILL.lerp(Swell.EVE,.36)
	surface.shader_mat.set_shader_parameter("time_bands",sky)
	surface.strength=1.7 if soundings else (.60 if at_berth else 1.06)
	surface.clock=hour
	surface.breeze=Vector2(-.34,.94)
	surface.shader_mat.set_shader_parameter("ripple_offset",Vector2(-.01,.034 if at_berth else (.21 if soundings else .12))*hour)
	surface.shader_mat.set_shader_parameter("easesea",.95 if soundings else (.15 if at_berth else .34))
	surface.frame(SCREEN,Rect2(Vector2(936,416),SCREEN.size/47.),2 if soundings else 0)
	var height=MARGIN.size.y-14.
	var breadth=height*(.994 if battle else (.87 if measuring else .81))
	size_box=Rect2(480.-breadth*.5,MARGIN.position.y+14.,breadth,height)
	shadow=Color("93a6c8") if late else Color("ceddeb")
	if soundings:shadow=Color("73889d")
	elif release:shadow=Color("ddbda7")
	elif battle:shadow=Color("e4b999")
	elif measuring:shadow=Color("ede6e4")
	swell=sin(hour*1.97)*1.48+sin(hour*3.27)*.28 if soundings else (sin(hour*1.9)*.82 if battle else 0.)
	lanyard=(1.-smoothstep(.12,1.1,pitch)) if late and cut==18 else 1.
	landing=0.
	if release and cut>=4:landing=1. if cut>4 else smoothstep(.04,.77,pitch)
	if release and cut>=3:
		var marker=[-80.,-20.,0.,0.,32.,52.,61.,68.,74.,82.,89.,196.,253.,291.,291.][mini(14,cut)]
		if cut==4 and landing<.97:marker=0.
		if prior<0.:passenger_line=-54. if cut==3 else float(marker)
		var change=maxf(0.,hour-prior)
		passenger_line=move_toward(passenger_line,marker,change*94.)
		advancing=absf(passenger_line-marker)>.08
		prior=hour
	else:prior=-1.
	cabin.prepare(self)
	if not visible:show()
	stage.queue_redraw()
func position_water():
	position=stage.stage.position
	scale=stage.stage.scale
func border(s):
	var p=s.stage.position
	var corner=p+SCREEN.size*s.stage.scale
	if p.y>0:s.draw_rect(Rect2(0,0,s.size.x,p.y),Color.BLACK)
	if p.x>0:
		s.draw_rect(Rect2(0,0,p.x,s.size.y),Color.BLACK)
		s.draw_rect(Rect2(corner.x,0,s.size.x-corner.x,s.size.y),Color.BLACK)
	s.draw_rect(Rect2(0,corner.y,s.size.x,s.size.y-corner.y),Color.BLACK)
func along(point:Vector2)->Vector2:
	return size_box.position+size_box.size*point
func slant(k:float,side:int):
	if selected==SIBLINGS:
		if k<.06:return lerpf(.052,.216,k/.06)
		return lerpf(.216,.487,clampf((k-.06)/.22,0.,1.))
	if selected==ENEMY:return lerpf(.40,.488,clampf(k*10.,0.,1.))
	if selected==OLD:return lerpf(.045,.31,sqrt(clampf(k*1.9,0.,1.)))
	return .262+.232*(1.-pow(1.-minf(1.,k*1.15),3.4))
func waterline(s):
	for side in [-1,1]:
		for i in 9:
			var q=fposmod(hour*(.08 if at_berth else (.44 if soundings else .24))+.118*i+side*.081,.85)
			var k=q+.11
			var pulse=(.54+.44*cos(hour*1.97+i*2.5+side))*smoothstep(0.,.1,q)*smoothstep(0.,.1,.85-q)
			var foam=Color(.74,.94,1.,pulse*(.63 if soundings else (.18 if at_berth else .44)))
			var stroke=PackedVector2Array()
			for j in 11:
				var u=j/10.
				var y=k+.038*u
				var x=slant(y,side)*size_box.size.x+4.+u*(2. if at_berth else 8.)+sin(i+u*9.-hour*3.)*1.34
				stroke.append(Vector2(480.+x*side,size_box.position.y+y*size_box.size.y))
			s.draw_polyline(stroke,foam,1.64,true)
			if not at_berth:
				s.draw_circle(stroke[7]+Vector2(3.5*side,-1),.92,foam,true,-1,true)
				s.draw_circle(stroke[3]+Vector2(5.*side,-2.4),.71,foam,true,-1,true)
func paint(s):
	frames+=1
	passengers.clear()
	log_cue.clear()
	rope.start()
	waterline(s)
	var drop=size_box
	drop.position.x+=3.2
	drop.size.x+=5.
	drop.position.y+=4.
	drop.size.y-=4.
	s.draw_texture_rect(ship,drop,false,Color(.039,.087,.146,.46))
	if selected==OLD:
		_early(s)
	else:
		s.draw_texture_rect(ship,size_box,false,shadow)
	if at_berth and pier:rope.harbour(s,self)
	if soundings or measuring:rope.instrument(s,self)
	if battle:rope.cinders(s,self)
	cabin.opened(s,self)
	if monitor:log_cue={"lower":cabin.shown,"people":cabin.count,"floodlight":cabin.blackout,"villagers":cabin.spots.duplicate(true),"name":selected,"seq":cut,"deck":str(size_box),"frame":frames,"props":rope.measures.duplicate(true),"extras":passengers.duplicate(true),"time":hour,"entrance":landing,"quay":at_berth,"sway":swell}
	painted+=1
func after(s):
	if soundings:rope.rain(s,self)
	if late:rope.courtesy(s,self)
	if battle:rope.after_fire(s,self)
	cabin.glow(s,self)
	cabin.fade(s,self)
func _early(s):
	# Comparison plate uses the existing European ship illustration. The clear
	# planking is extended through the acting area; props stay at the rails.
	var r=MARGIN
	var h=r.size.y*.90
	var w=h*ship.get_width()/ship.get_height()
	var paired=Rect2(480.-w*.5,r.position.y,w,h)
	var parts=[[0.,.409,0.,.43],[.409,.525,.43,.585],[.409,.525,.585,.75],[.409,.525,.75,.915],[.409,.525,.915,1.]]
	for item in parts:
		var from=Rect2(0.,ship.get_height()*item[0],ship.get_width(),ship.get_height()*(item[1]-item[0]))
		var to=Rect2(paired.position.x,r.position.y+item[2]*r.size.y,w,(item[3]-item[2])*r.size.y)
		s.draw_texture_rect_region(ship,to,from,shadow)
