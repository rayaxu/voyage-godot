extends RefCounted
## Two rubbings and the indigo fragment in the Nagasaki room. All cues
## follow the existing action relative to Rocco's lift, in either campaign.
const Bank=preload("res://hd/bank.gd")
const Lamps=preload("res://hd/deck_lines.gd")
const IVORY=Color("f6dc9e")
const INK=Color("381e18")
var quiet=false
var margin=Bank.rubbing_style==1 or "--margin-sketch" in OS.get_cmdline_user_args()
var monitor=false
var notes={}
var lamp=Lamps.new()
var charcoal:Texture2D
var pennant:Texture2D
func remember(k,v):
	if monitor:notes[k]=v
func rub(s,p:Vector2,w:float,slot:int,opacity:=1.):
	if opacity<=.004:return
	var clip:Rect2=RUBBINGS[slot]
	var h=w*clip.size.y/clip.size.x
	var box=Rect2(p-Vector2(w,h)*.5,Vector2(w,h))
	var inner=box.grow(-w*.083)
	var penumbra=Rect2(box.position+Vector2(w*.028,w*.041),box.size)
	s.draw_texture_rect_region(charcoal,penumbra,clip,Color(.04,.027,.05,.64*opacity))
	s.draw_texture_rect_region(charcoal,box,clip,Color(1.,1.,1.,opacity))
	if slot==0:
		var size=maxf(.96,w*.043)
		for i in 3:
			var faded=i==2
			var mark=inner.position+inner.size*[Vector2(.195,.42),Vector2(.455,.53),Vector2(.78,.41)][i]
			var r=size*(.83 if faded else 1.)
			var ink=Color("875c37") if faded else INK
			var center=Color("ba8850") if faded else Color("483022")
			s.draw_circle(mark,r*1.16,Color(ink,.93*opacity),true,-1,true)
			s.draw_circle(mark,r*.76,Color(center,.89*opacity),true,-1,true)
			if w>=34.:
				s.draw_arc(mark,r*1.26,-.19,2.28,10,Color(IVORY,.82*opacity),r*.32,true)
				for q in 4:
					s.draw_line(mark+Vector2(-.85,q*.4-.59)*r,mark+Vector2(.64,q*.4-.61)*r,Color(ink,.54*opacity),.66,true)
func torn_corner(s,p:Vector2,w:float,turn:float,opacity:=1.):
	if opacity<=.004:return
	var right=turn<.5
	var breath=cos(PI*turn)
	var width=w*maxf(.042,absf(breath))
	var height=w*.749
	var r=Rect2(p-Vector2(width,height)*.5,Vector2(width if right else -width,height))
	var shade=Color(1.,.985,.96,opacity) if right else Color(.91,.85,.83,opacity)
	shade=shade.lerp(Color(.54,.59,.73,opacity),minf(1.,1.-absf(breath)))
	s.draw_texture_rect(pennant,Rect2(r.position+Vector2(.025*w,.039*w),r.size),false,Color(.035,.024,.052,.76*opacity))
	s.draw_texture_rect(pennant,r,false,shade)
func table(s,beat:int,ink:float,rag:float,turn:float):
	# The portable lamp over the stage is composited separately. Each item
	# stays strictly inside the room's unused black side margin at any scale.
	var avail=480.-s.room.get_width()-13.
	if avail<114.:return
	var h=clampf(avail*.48,51.,104.)
	var centre=Vector2(avail*.5,220.)
	var mix=maxf(ink,rag)
	if mix<.01:return
	var width=1.82*h
	for i in 16:
		var f=(i+.5)/16.
		var location=centre+Vector2(-6.,-4.+3.*sin(s.elapsed*3.8))
		s.draw_circle(location,h*(1.25-.83*f),Color(1.,.58,.17,mix*(.007+f*f*.026)),true,-1,true)
	if ink>.005:
		var drift=(1.-ink)*14.
		var at=centre-Vector2(.398*h,drift+.328*h)
		var other=centre+Vector2(.357*h,drift+.267*h)
		rub(s,at,h,0,ink)
		rub(s,other,h,1,ink)
	if rag>.005:
		var at=centre+Vector2(0.,(1.-rag)*10.)
		torn_corner(s,at,width,turn,rag)
	remember("margin",[centre.x,centre.y,width,avail,mix])

const RUBBINGS=[Rect2(16,114,850,671),Rect2(904,114,850,671)]
func render(s,beat:int)->bool:
	notes.clear()
	if quiet or not Bank.on or s.lamp_cue<0 or not s.actors.has("洛克"):return false
	if beat<1:return true
	if not charcoal:charcoal=Bank.load_sheet("hydro_rubbing")
	if not pennant:pennant=Bank.load_sheet("hydro_indigo")
	if not charcoal or not pennant:return false
	var elder=s.actors["洛克"].pos.round()
	var hand=elder+Vector2(10.,-11.)
	var age=s.age
	var fan=smoothstep(.04,.64,age) if beat==1 else 1.
	var rubbed=fan if beat<3 else ((1.-smoothstep(.48,1.,age)) if beat==3 else 0.)
	var drop=smoothstep(.035,.47,age) if beat==4 else float(beat>4)
	var rag=smoothstep(.02,.48,age) if beat==3 else (1.-smoothstep(.01,.53,age) if beat==6 else float(beat in [4,5]))
	var turn=smoothstep(.48,.866,age) if beat==4 else float(beat>=5)
	if margin:
		# Delay the magnification until the player has seen the flag.
		var article=smoothstep(.55,1.10,age) if beat==3 else rag
		table(s,beat,rubbed,article,turn)
	if rubbed>.005:
		var pin=hand+Vector2(6.,1.)
		rub(s,pin,19.,0,rubbed)
		rub(s,pin+Vector2(16.*fan,3.5*fan),19.,1,rubbed)
		remember("rubbing",[pin.x,pin.y,rubbed,fan])
	if s.lift>.03:
		var elbow=elder+Vector2(8.2,-10.9)
		lamp.lamp_handle(s,s.spark+Vector2(-.3,5.6),elbow,Color("796643"))
		lamp.lantern(s,s.spark,false,s.elapsed,.79)
		remember("lantern",[s.spark.x,s.spark.y])
	if rag>.005 and s.actors.has("阿澄"):
		var fingers=s.actors["阿澄"].pos.round()
		var center=fingers+Vector2(-18.,-11.5-.77*drop)
		var near=clampf(1.-center.distance_to(s.spark)/56.,.0,1.)
		if near>.001:lamp.halo(s,center,16.,.27*near)
		torn_corner(s,center,24.2,turn,rag)
		remember("fragment",[center.x,center.y,rag,turn])
	return true
