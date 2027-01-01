extends RefCounted
## Two views of the same search. The boarding party remains controlled by
## EastStage. Surviving passengers are witnesses only; no extra event flags.
const Art=preload("res://hd/bank.gd")
const People=preload("res://hd/east.gd")
const Sketch=preload("res://hd/passengers.json")
const HOME=Rect2(249,58,462,308)
const LAMP_DESK=Vector2(543,265)
const DIM=Color(.59,.625,.77)
const FAMILIES=[
	# atlas slot, x, feet y, stature. The first three are the line at the quay.
	["ming_sailor",415.,169.,0.,"left"],
	["ming_trader",297.,271.,0.,"right"],
	["ming_scribe",332.,302.,0.,"right"],
	[0,311.,207.,34.3],
	[1,342.,199.,29.4],
	[2,377.,212.,28.],
	[3,345.,239.,23.5],
	[4,489.,181.,34.3],
	[5,645.,211.,34.],
	[6,604.,202.,29.],
	[7,452.,168.,29.3],
	[8,661.,256.,28.7],
	[9,530.,165.,34.3],
	[10,620.,275.,25.8],
	[11,638.,310.,28.],
]
var permitted:bool=Art.hold_style==0 and "--open-deck" not in OS.get_cmdline_user_args()
var room:Texture2D
var sheets:Array=[]
var active=false
var blackout=0.
var fraction=0.
var shown=false
var target=false
var pier=false
var last:=-1.
var holding:Vector2
var count=0
var spots=[]
var warm:Vector2
func prepare(d):
	var present=d.at_berth and d.voyage in ["ming2","urano2"] and Art.illustrated_walkers and not d.compare
	var threshold=3 if d.voyage=="ming2" else 2
	var now=present and d.cut>=threshold and d.cut<8
	if not present:
		pier=false
		last=-1.
		shown=false
		target=false
		active=false
		fraction=0.
		blackout=0.
		return
	pier=true
	if permitted and room==null:
		room=Art.load_sheet("hydro_below")
		sheets=[Art.load_sheet("hydro_porters"),Art.load_sheet("hydro_boarders")]
	var on=now and permitted and room!=null and sheets.size()==2 and sheets[0]!=null and sheets[1]!=null
	if last<0.:
		fraction=float(on)
		last=d.hour
	var delta=maxf(d.hour-last,0.)
	target=on
	fraction=move_toward(fraction,1. if target else 0.,delta*2.6)
	shown=fraction>=.5
	active=now
	blackout=1.-smoothstep(0.,1.,absf(fraction*2.-1.))
	last=d.hour
func lamplight(s,d):
	var at=s.actors.get("阿澄",{}).get("pos",Vector2(526.,244.))
	var shift=Vector2(18.8,-9.4)
	if d.voyage=="ming2" and d.cut<=1:
		shift.y=lerpf(-23.,-9.4,smoothstep(.33,.95,s.age))
	if d.voyage=="urano2" and d.cut==4:
		shift.y=lerpf(-9.4,-11.2,smoothstep(0.,.67,s.age))
	holding=at+shift
	if d.cut>=5:
		var a=smoothstep(.0,.64,s.age) if d.cut==5 else 1.
		holding=holding.lerp(LAMP_DESK,a)
	warm=holding
func glow(s,d):
	if not pier:return
	if shown:
		var flash=.024*sin(8.7*d.hour)+.011*sin(11.1*d.hour)
		for i in 21:
			var t=(i+.5)/21.

			# A lamp warms the interior. Leave the daylight from the ladder
			# cool, to make the opening readable in the dark.
			var loc=warm.lerp(Vector2(491,224),.5*(1.-t))
			s.draw_circle(loc,(1.+flash)*lerpf(99.,23.,t),Color(.98,.58,.15,.012+t*t*.012),true,-1,true)
		for i in 18:
			var t=fposmod(i*.235+d.hour*.072,1.)
			var lamp=Vector2(597.+i*3.2+sin(t*4.+i*3.)*1.64,155.+t*52.)
			s.draw_circle(lamp,.48 if i%2==0 else .71,Color(1.,.87,.56,sin(PI*t)*.5),true,-1,true)
	if d.cut>=1 and s.actors.has("阿澄"):
		var at=s.actors["阿澄"].pos.round()
		if d.cut<5 or (d.cut==5 and s.age<.38):
			var hand=at+Vector2(8.,-10.)
			d.rope.lamp_handle(s,warm-Vector2(0,11),hand)
		d.rope.lantern(s,warm,true,d.hour,.54 if not shown else .76,1)
		d.rope.measures["提灯"]=[at.x,at.y,warm.x,warm.y]
func fade(s,d):
	if blackout>.001:
		s.draw_rect(d.MARGIN.grow(1.5),Color(.008,.011,.026,blackout))
func opened(s,d):
	count=0
	spots.clear()
	if not pier:return
	lamplight(s,d)
	if not shown:
		d.rope.portable(s,LAMP_DESK+Vector2(0,12),2,18.,Color("dfc3a6"))
		if active and not permitted:
			hatch(s,d)
		return
	s.draw_rect(d.MARGIN.grow(1.5),Color.BLACK)
	s.draw_texture_rect(room,HOME,false,DIM)
	d.rope.portable(s,LAMP_DESK+Vector2(0,12),2,18.,Color("e7ceab"))
	d.rope.portable(s,Vector2(287,320),3,19.,Color("a29ba0"))
	d.rope.halo(s,warm,94.,.22)
	draw_passengers(s,d)

func draw_passengers(s,d):
	var t=d.hour
	var mild=sin(t*2.34)*.5
	for k in FAMILIES.size():
		var guest=FAMILIES[k]
		var point=Vector2(guest[1],guest[2])
		if k<3:
			if not People.actor(s,guest[0],point,guest[4],-1):continue
		else:
			var id=int(guest[0])
			var cut=Sketch.data[id]
			var uv=Rect2(cut[0],cut[1],cut[2],cut[3])
			var h=guest[3]+.23*sin(t*(1.61+.113*k)+k*1.68)+mild*.11
			var width=h*uv.size.x/uv.size.y*(1.22 if h>26. else 1.19)
			var box=Rect2(point.x-width*.5,point.y-h,width,h)
			var plate=sheets[int(id/6)]
			var now=1.-smoothstep(38.,235.,point.distance_to(warm))
			var shade=Color("d5cbd9").lerp(Color("fff7de"),now*.95)
			var shadow=Vector2(1.,.47)+.78*(point-warm).normalized()
			var ext=[]
			for n in 14:
				var phase=TAU*n/14.
				ext.push_back(point+shadow-Vector2(0,2.)+Vector2(cos(phase)*width*.46,sin(phase)*2.34))
			s.draw_colored_polygon(PackedVector2Array(ext),Color(.04,.02,.06,.30))
			s.draw_texture_rect_region(plate,Rect2(box.position+shadow,box.size),uv,Color(.055,.022,.095,.77))
			s.draw_texture_rect_region(plate,Rect2(box.position-Vector2(.55,.16),box.size),uv,Color(.087,.047,.10,.65))
			s.draw_texture_rect_region(plate,box,uv,shade)
		if d.monitor:spots.push_back([str(guest[0]),point.x,point.y])
		count+=1
	var granny=Vector2(573.,262.)
	var shown_lamp=(d.voyage=="urano2" and d.cut>=4) or (d.voyage=="ming2" and d.cut>=5)
	if shown_lamp:granny.x+=.61*sin(t*14.4)+.19*sin(t*16.)
	if d.rope.cradle(s,granny,-1,true):
		if d.monitor:spots.push_back(["两人",granny.x,granny.y])
		count+=2
	d.rope.measures["舱内人数"]=[count]
func hatch(s,d):
	# Optional deck composition. A single passenger comes up with the child.
	var opening=3 if d.voyage=="urano2" else 4
	if d.cut<opening:return
	var age=s.age
	var rise=smoothstep(0.,.47,age) if d.cut==opening else 1.
	var path=smoothstep(.47,1.29,age) if d.cut==opening else 1.
	var at=Vector2(577.,362.).lerp(Vector2(562.,292.),path)
	if rise<1.:
		# The height of the visible part follows the top of the aft hatch.
		var sheet=Art.load_sheet("hydro_grandma")
		var uv=d.rope.CRADLE[2]
		var height=rise*35.1
		if height>1. and sheet!=null:
			var width=35.1*1.28*uv.size.x/uv.size.y
			var src=Rect2(uv.position,Vector2(uv.size.x,uv.size.y*rise))
			s.draw_texture_rect_region(sheet,Rect2(at.x-width*.5,at.y-height,width,height),src)
	elif d.rope.cradle(s,at,-1,true):
		count=2
