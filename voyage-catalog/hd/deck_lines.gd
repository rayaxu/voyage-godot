extends RefCounted
## All locations in EastStage's 960 × 540 dialogue coordinate system.
## Tethers end on the actual cast's interpolated positions, also when a
## player advances the line before the optional movement has completed.
const People=preload("res://hd/east.gd")
const INK=Color("38261e")
const HEARTH=Color("f1bd69")
const CLOTH=Color("eedab4")
const BRASS=Color("cf9246")
const SHADE=Color(.06,.04,.11,.23)
var measures={}
func start():
	measures.clear()
func strand(s,a:Vector2,b:Vector2,sag:float,width=2.9,light=HEARTH,track:=""):
	var curve=PackedVector2Array()
	var shade=PackedVector2Array()
	var sinew=PackedVector2Array()
	var bight=Vector2.ZERO
	for i in 25:
		var w=i/24.
		var pt=a.lerp(b,w)+Vector2(0,4.*w*(1.-w)*sag)
		if i==12:bight=pt
		curve.append(pt)
		shade.append(pt+Vector2(1.7,3.1))
		sinew.append(pt-Vector2(.2,.44))
	s.draw_polyline(shade,SHADE,width+.75,true)
	s.draw_polyline(curve,INK,width+.58,true)
	s.draw_polyline(curve,light,width*.59,true)
	if width>=2.5:s.draw_polyline(sinew,Color(1,.92,.58,.76),.55,true)
	if track!="":measures[track]=[a.x,a.y,b.x,b.y,bight.y,width]
func linen(s,r:Rect2,line:Color,shine:Color,edge:=1.):
	s.draw_rect(r.grow(edge),INK)
	s.draw_rect(r,line)
	s.draw_line(r.position,r.position+Vector2(r.size.x,0),shine,.98,true)
func harbour(s,deck):
	var side=deck.size_box.position.x
	var start=Vector2(223.,245.)
	var grip=Vector2(side+21.,252.)
	var time=deck.hour
	var table=deck.pier
	var dimensions=table.get_size()
	# The two masonry faces and the two wooden faces are alternate panels
	# in the same atlas as the harbour frontage.
	var art=Rect2(10.,399.,605.,224.) if deck.release else Rect2(636.,394.,611.,222.)
	var where=Rect2(2.,191.,239.,85.)
	var shade=Color("6f7e98") if deck.late else (Color("c9b5a6") if deck.release else Color("dbdce0"))
	var shaded=where
	shaded.position+=Vector2(4.,4.)
	s.draw_texture_rect_region(table,shaded,art,Color(.02,.07,.14,.54))
	s.draw_texture_rect_region(table,where,art,shade)
	var pin=Vector2(193.,207.) if deck.release else Vector2(211.,221.)
	var belay=Vector2(side+10.,184. if deck.release else 199.)
	linen(s,Rect2(pin-Vector2(5,7),Vector2(10,13)),Color("805936"),Color("af7a46"),1.)
	s.draw_circle(pin+Vector2(0,-6),6.,INK,true,-1,true)
	s.draw_circle(pin+Vector2(0,-6),5.,Color("ac7541"),true,-1,true)
	s.draw_arc(pin+Vector2(0,-6),4.7,-PI,-.4,12,HEARTH,1.23,true)
	if deck.lanyard>.01:
		var from=belay.lerp(pin,deck.lanyard)
		strand(s,from,belay,(7. if deck.release else 18.)*deck.lanyard,3.4,BRASS,"系缆")
		if deck.lanyard>.94:s.draw_arc(pin-Vector2(0,1),5.7,-.1,PI+.1,14,HEARTH,1.8,true)
	if deck.late:
		lantern(s,Vector2(181,214),true,time,.83)
		if deck.cut in [8,9]:
			var p=deck.along(Vector2(.26,.94))
			halo(s,p,21.,.17+.066*sin(time*5.))
		return
	if deck.release:
		if deck.cut>=3:
			# A hint of the shore fire off to the left. No one is drawn inside it.
			for i in 12:
				var k=fposmod(time*.43+i*.16,1.)
				var ember=Vector2(112.+i*6.+29.*k,202.-136.*k)
				s.draw_circle(ember,.65+float(i%3)*.32,Color(1,.64,.23,.7*(1.-k)),true,-1,true)
			halo(s,Vector2(132,206),46.+sin(time*14.)*2.,.25)
		if deck.landing>.02:
			var length=grip.x-start.x
			var r=deck.landing
			var lowered=smoothstep(.72,1.,r)
			var point=Vector2(grip.x-length*r,grip.y-15.*r-20.*sin(PI*r))
			var upper=point+Vector2(0,-15.)
			var bottom=grip+Vector2(0,-15.)
			var sink=maxf(0.,sin(time*2.7))*2.6 if deck.cut in [6,7,8,9,10] else .38
			upper.y+=sink*lowered
			for row in 3:
				var u=upper+Vector2(0,row*8.)
				var v=bottom+Vector2(0,row*8.)
				s.draw_line(u+Vector2(2,6),v+Vector2(2,6),SHADE,10,true)
				s.draw_line(u,v,INK,9,true)
				s.draw_line(u,v,Color("996238") if row!=1 else Color("ae8253"),7.2,true)
				s.draw_line(u+Vector2(0,-2),v+Vector2(0,-2),Color("e1ac70"),1.,true)
				# Short irregular streaks run along the planks, not across the grain.
				for streak in 11:
					var head=fposmod(.33*row+.232*streak,1.)
					var h=Vector2(0,-1.13+fposmod(row*.65+streak*1.4,3.4))
					s.draw_line(u.lerp(v,head)+h,u.lerp(v,minf(1.,head+.052+.014*(streak%3)))+h,Color(.28,.1,.033,.43) if streak%3!=2 else Color(1.,.81,.47,.56),.66,true)
				for j in 4:
					s.draw_circle(u.lerp(v,.07+j*.288),1.,INK,true,-1,true)
			for j in 6:
				var p=upper.lerp(bottom,.075+.17*j)
				s.draw_line(p-Vector2(0,4),p+Vector2(0,20),INK,3.8,true)
				s.draw_line(p-Vector2(0,4),p+Vector2(0,19),Color("c99465"),2.,true)
			if deck.cut>=6 and deck.cut<11:
				var edge=upper.lerp(bottom,.42)
				s.draw_polyline(PackedVector2Array([edge+Vector2(-3,20),edge+Vector2(2,15),edge+Vector2(-2,10),edge+Vector2(1,6)]),INK,1.55,true)
			measures["跳板"]=[upper.x,upper.y,bottom.x,bottom.y]
		if deck.cut>=3 and People.Art.illustrated_walkers:
			var roles=["ming_sailor","ming_trader","ming_scribe","ming_matron"]
			# Arc length along a shared plank, so the rear ranks cannot
			# walk through a slower passenger on either of the two bends.
			var lead=deck.passenger_line
			var spacing=lerpf(28.,36.,smoothstep(0.,155.,lead))
			for i in 4:
				var trace=lead-spacing*i
				var pt=_quay_foot(trace)
				if pt.x<103.:continue
				var step=int((deck.hour+i*.137)*9.) if deck.advancing else -1
				var face="down" if trace>175. else "right"
				if lead>=290.:face="up" if i<2 else "right"
				if i==3 and cradle(s,pt,step,trace>167.):
					roles[i]="carrying_infant"
				else:People.actor(s,roles[i],pt,face,step)
				deck.passengers.append([roles[i],pt.x,pt.y,trace])
func _quay_foot(t:float):
	if t<18.:return Vector2(200.+t,225.+minf(1.,maxf(0.,t/18.))*5.)
	if t<151.:return Vector2(218.,230.).lerp(Vector2(351.,246.),(t-18.)/133.)
	if t<172.:return Vector2(351.,246.).lerp(Vector2(371.,252.),(t-151.)/21.)
	return Vector2(371.,252.)+Vector2(.6,.8)*(t-172.)
func ring(s,p:Vector2,r:float):
	s.draw_circle(p,r+1.25,INK,true,-1,true)
	s.draw_circle(p,r,BRASS,true,-1,true)
	s.draw_arc(p,r-.6,-PI,-.4,12,Color("f8de9f"),1.4,true)
	s.draw_circle(p,r*.5,Color("473231"),true,-1,true)
func lead(s,at:Vector2):
	s.draw_line(at+Vector2(.75,.1),at+Vector2(.75,9.),INK,7.,true)
	s.draw_line(at,at+Vector2(.7,8.2),Color("7c818d"),4.55,true)
	s.draw_line(at-Vector2(1.,0),at+Vector2(-.5,6.5),Color("dcf6ed"),1.2,true)
	s.draw_circle(at+Vector2(.6,9.),3.,Color("443932"),true,-1,true)
	s.draw_line(at+Vector2(-2.8,9.),at+Vector2(2.5,9.),Color("cbb080"),2.,true)
func coil(s,p:Vector2,lead_side:Vector2):
	for j in 4:
		var poly=PackedVector2Array()
		for i in 33:
			var a=TAU*i/32.
			poly.append(p+Vector2(cos(a)*(13.-j*2.),sin(a)*(8.-j*1.24)-j*.14))
		s.draw_polyline(poly,INK,3.1,true)
		s.draw_polyline(poly,HEARTH,1.56,true)
	var exit=p+Vector2(13.*signf(lead_side.x-p.x),.5)
	strand(s,exit,lead_side,4.,2.9,HEARTH,"铅坠")
	lead(s,lead_side)
func instrument(s,d):
	var pin=Vector2(484.,159.)
	if d.measuring:
		# During the shoal discussion the weighted line lies at the pilot's
		# feet. The actors inspect it without dragging it across the planks.
		var mark=d.stage.actors.get("李寓西",{}).get("seat",Vector2(520.,225.))
		var palm=mark+Vector2(-6.,7.)
		var place=mark+Vector2(-29.,10.)
		coil(s,place,palm)
		grit(s,palm)
		return
	if not d.soundings:return
	var near=d.stage.actors.get("伊内斯",{}).get("pos",Vector2(416.,229.))
	var far=d.stage.actors.get("阿澄",{}).get("pos",Vector2(546.,229.))
	var hand=near+Vector2(11.,-10.)
	var knot=far+Vector2(-11.,-10.) if d.cut<10 else Vector2(d.size_box.end.x-11.,212.)
	linen(s,Rect2(476.,131.,16.,43.),Color("764125"),Color("c59858"),2.)
	linen(s,Rect2(472.,128.,24.,7.),Color("a06237"),HEARTH,1.6)
	s.draw_line(Vector2(478,138),Vector2(478,173),BRASS,1.65,true)
	ring(s,pin,5.3)
	var sink=sin(d.hour*4.)*1.35
	if d.cut>=14 or (d.cut==13 and d.stage.chosen!=1):
		coil(s,Vector2(546.,216.),Vector2(570.,234.))
	else:
		var taut=smoothstep(.13,.59,s.age) if d.cut==7 else float(d.cut>7)
		var depth=lerpf(15.5,5.,taut)
		# The crew braces the first person before securing the lead when
		# the player chooses to lend the clasp. Never paint a second rope.
		var pick=13 if d.stage.chosen==1 else 12
		var recovered=smoothstep(.26,1.1,s.age) if d.cut==pick else 0.
		if recovered>=.94:
			coil(s,Vector2(546.,216.),Vector2(570.,234.))
			return
		if recovered>0.:
			# Keep the left end in hand until the free end has dropped.
			var free=smoothstep(.38,.99,recovered)
			hand=hand.lerp(Vector2(535.,216.),free)
			knot=knot.lerp(Vector2(570.,234.),recovered)
			pin=pin.lerp(Vector2(548.,213.),recovered)
			pin.y+=sin(PI*recovered)*14.
			depth+=8.*sin(PI*recovered)
		strand(s,pin,hand,depth+sink,2.8,HEARTH,"绳左")
		strand(s,pin,knot,depth-sink,2.8,HEARTH,"绳右")
		if recovered>.05:lead(s,knot)
func belt(s,d):
	var a:Vector2=s.actors["浦野新八郎"].pos
	var b:Vector2=s.actors["伊内斯"].pos
	var c:Vector2=s.actors["阿澄"].pos
	var n=d.cut
	var pin=a+Vector2(-10,-10)
	if n==11:pin=pin.lerp(b+Vector2(9,-10),smoothstep(.03,.59,s.age))
	elif n==12:pin=b+Vector2(-9,-10)
	elif n>12:pin=(b+Vector2(-9,-10)).lerp(Vector2(d.size_box.position.x+9.,213.),1. if n>13 else smoothstep(0.,.48,s.age))
	strand(s,b+Vector2(-3 if n>11 else 4,-10),pin,4.,4.,Color("ba5833"),"腰带")
	ring(s,pin,3.6)
	if n>=12 and c.distance_to(a)<37.:
		clasp(s,a,c,s.age)

func halo(s,at:Vector2,r:float,power:float):
	for i in 14:
		var t=(i+.5)/14.
		s.draw_circle(at,r*(1.-.94*t),Color(1.,.61,.16,power*(.042+.16*t*t)),true,-1,true)
func plain_lantern(s,at:Vector2,covered:bool,time:float,dim=1.):
	var flux=1.+.042*sin(time*7.)+.023*sin(time*11.2)
	halo(s,at,(41. if covered else 54.)*flux,.49*dim)
	var r=Rect2(at-Vector2(5,7),Vector2(10,14))
	s.draw_arc(at+Vector2(0,-8),3.4,PI,TAU,12,INK,1.9,true)
	linen(s,r,Color("eb8c35"),HEARTH,1.5)
	for side in [-1,1]:
		s.draw_line(at+Vector2(side*4,-7),at+Vector2(side*4,7),Color("723726"),1.3,true)
		linen(s,Rect2(at+Vector2(-6,7*side-1),Vector2(12,2)),Color("6e3b20"),BRASS,.75)
	s.draw_line(at+Vector2(0,-4),at+Vector2(0,4),Color("fff9b8"),4.,true)
	if covered:
		s.draw_polyline(PackedVector2Array([at+Vector2(-6.,1.),at+Vector2(-6.,-7.),at+Vector2(5.,-6.)]),CLOTH,2.3,true)
	halo(s,at,10*flux,.53*dim)
	measures["灯"]=[at.x,at.y,covered,flux]
func rain(s,d):
	var rect=d.MARGIN
	var time=d.hour
	for i in 94:
		var z=(i%7)/6.
		var x=rect.position.x+7.+fposmod(i*181.-time*(67.+32.*z),rect.size.x-13.)
		var y=rect.position.y+fposmod(i*157.+time*(240.+70.*z),rect.size.y-12.)
		var start=Vector2(x,y)
		var end=start+Vector2(-2.6,9.)*(.65+.57*z)
		s.draw_line(start,end,Color(.64,.82,.94,.085+.19*z),1.05,true)
		if y>187. and absf(x-480.)<120. and (i%7==1):
			var pt=fposmod(time*3.+i*.127,1.)
			var splash=PackedVector2Array()
			for j in 10:
				var theta=TAU*j/9.
				splash.append(Vector2(x+6.*pt*cos(theta),y+2.5*pt*sin(theta)))
			s.draw_polyline(splash,Color(.81,.87,.96,.24*(1.-pt)),.76,true)
func courtesy(s,d):
	# Twin white feathers on a small indigo pennon, attached to the bow
	# cleat. Keep the emblem away from the actors and the speaking panel.
	var pin=d.along(Vector2(.059,.398))
	var pole=pin-Vector2(0,52)
	s.draw_line(pin,pole,INK,4.1,true)
	s.draw_line(pin-Vector2(.6,0),pole-Vector2(.6,0),HEARTH,1.55,true)
	s.draw_circle(pole,2.7,BRASS,true,-1,true)
	var length=34.
	var peak=pole+Vector2(1.,3.)
	var tile=PackedVector2Array()
	var bottom=PackedVector2Array()
	for i in 13:
		var u=i/12.
		var y=sin(u*4.4+d.hour*2.6)*1.9*u
		var t=peak-Vector2(length*u,y)
		tile.push_back(t)
		bottom.insert(0,t+Vector2(0,19.))
	tile.append_array(bottom)
	s.draw_colored_polygon(tile,Color("1b3563"))
	s.draw_polyline(tile,Color("95a2c2"),.78,true)
	for i in 2:
		var t=(.37+.265*i)
		var heave=sin(t*4.4+d.hour*2.6)*1.9*t
		var k=peak+Vector2(-length*t+3.,13.2-heave)
		var stem=Vector2(-6.4,-10.)
		# Overlapping barbs, dark shaft and pale quill, no text on the banner.
		var fin=PackedVector2Array([k,k+Vector2(-4.1,-2.),k+Vector2(-5.6,-4.),k+Vector2(-4.2,-4.),k+Vector2(-6.2,-5.6),k+stem,k+Vector2(-2.5,-8.35),k+Vector2(-.4,-6.),k+Vector2(-.35,-3.8),k+Vector2(-1.6,-4.3),k+Vector2(-.05,-2.2)])
		s.draw_colored_polygon(fin,Color("fff4d8"))
		s.draw_line(k,k+stem*.82,Color("98acd7"),.88,true)
		s.draw_line(k+Vector2(1.41,2.4),k+stem*.33,Color.WHITE,1.,true)
func cinders(s,d):
	var l=d.along(Vector2(.068,.112))
	halo(s,l,31+sin(d.hour*6.)*3.,.58)
	var t=d.hour
	for j in 9:
		var u=fposmod(t*.53+j*.137,1.)
		var p=l+Vector2(10.*sin(float(j))-.5-22.*u,-u*33.)
		s.draw_circle(p,.71+.45*(j%3),Color(1,.66,.09,.9*(1.-u*u)),true,-1,true)
func after_fire(s,d):
	for i in 12:
		var phase=fposmod(d.hour*.126+i*.22,1.)
		var p=d.along(Vector2(.071+.036*sin(i*1.76)-phase*.29,.115+.023*cos(i*2.81)-phase*.12))
		s.draw_circle(p,4.+31.*phase,Color(.17,.13,.16,.083*(1.-phase)),true,-1,true)

const CRADLE=[Rect2(210,17,389,686),Rect2(881,17,389,686),Rect2(1571,14,352,690)]
func cradle(s,feet:Vector2,stride:int,turn:bool):
	var pad=People.Art.load_sheet("hydro_grandma")
	if not pad:return false
	var moved=not turn and stride>=0 and stride%2==1
	var column=2 if turn else int(moved)
	var clip=CRADLE[column]
	var h=34.2 if moved else 35.1
	var w=h*(1.28 if turn else 1.20)*clip.size.x/clip.size.y
	var r=Rect2(feet.x-w*(.523 if column<2 else .5),feet.y-h+.4,w,h)
	for k in 3:
		var ellipse=PackedVector2Array()
		for j in 16:
			var theta=TAU*j/16.
			ellipse.append(feet-Vector2(0,1)+Vector2(cos(theta)*(6.+2.*k),sin(theta)*(1.52+k*.72)))
		s.draw_colored_polygon(ellipse,Color(.075,.058,.081,.15-.03*k))
	# Give the shawl and pale bun a thin warm outline at the dialogue scale.
	for bias in [Vector2(.7,.4),Vector2(-.7,.4),Vector2(0,-.65)]:
		s.draw_texture_rect_region(pad,Rect2(r.position+bias,r.size),clip,Color(.13,.072,.08,.86))
	s.draw_texture_rect_region(pad,r,clip,Color(1.06,1.036,1.02))
	measures["襁褓"]=[feet.x,feet.y,column]
	return true
func clasp(s,a:Vector2,c:Vector2,age:float):
	# Two different sleeves close around the wrists as the deck pitches.
	var shake=sin(age*3.5)*.56
	var center=a.lerp(c,.51)+Vector2(0,-10.+shake)
	var first=a+Vector2(8.,-9.)
	var last=c+Vector2(-8.,-11.)
	for hand in [[first,center+Vector2(1.25,1.25),Color("465178")],[last,center-Vector2(1.55,.94),Color("ce7129")]]:
		var p=hand[0]
		var tip=hand[1]
		var sleeve=p.lerp(tip,.46)
		s.draw_line(p,sleeve,INK,5.6,true)
		s.draw_line(p,sleeve,hand[2],3.5,true)
		s.draw_line(sleeve,tip,INK,4.6,true)
		s.draw_line(sleeve,tip,Color("de9b64"),2.85,true)
		s.draw_circle(tip,2.4,INK,true,-1,true)
		s.draw_circle(tip,1.68,Color("eab484"),true,-1,true)
		s.draw_circle(tip-Vector2(.49,.6),.65,Color("ffe0a0"),true,-1,true)
	measures["拉住手腕"]=[first.x,first.y,last.x,last.y,center.x,center.y]
func grit(s,at:Vector2):
	# Pale sand pressed into the tallow on the base of the lead.
	for i in 6:
		var pt=at+Vector2(-2.+1.1*i,.34*sin(i*2.)+9.77)
		s.draw_circle(pt,1.08,Color("765432"),true,-1,true)
		s.draw_circle(pt-Vector2(.6,.5),.69,Color("f1dfac") if i%3!=2 else Color("a88655"),true,-1,true)

const BRASS_KIT=[Rect2(160,46,304,560),Rect2(768,66,335,538),Rect2(102,804,416,340),Rect2(653,732,560,437)]
func portable(s,loc:Vector2,kind:int,h:float,tint:=Color.WHITE):
	var image=People.Art.load_sheet("hydro_portable")
	if image==null:return false
	var clip=BRASS_KIT[kind]
	var width=h*clip.size.x/clip.size.y
	var r=Rect2(loc-Vector2(.5*width,.675*h if kind<=1 else .5*h),Vector2(width,h))
	s.draw_texture_rect_region(image,Rect2(r.position+Vector2(.81,1.11),r.size),clip,Color(.066,.04,.072,.71))
	s.draw_texture_rect_region(image,r,clip,tint)
	return true
func lamp_handle(s,hook:Vector2,palm:Vector2,fabric:=Color("cf7835")):
	var end=palm.lerp(hook,.36)
	s.draw_line(palm,end,INK,4.3,true)
	s.draw_line(palm,end,fabric,2.9,true)
	s.draw_line(end,hook,INK,2.81,true)
	s.draw_line(end,hook,BRASS,1.32,true)
	s.draw_circle(end,2.36,INK,true,-1,true)
	s.draw_circle(end-Vector2(.16,.3),1.72,Color("eab47e"),true,-1,true)
func lantern(s,at:Vector2,covered:bool,time:float,dim=1.,kind:=0):
	var flux=1.+.042*sin(time*7.)+.023*sin(time*11.2)
	var hot=flux*dim
	halo(s,at,(31. if covered else 41.)*flux,.36*dim)
	if not portable(s,at,kind,19.8 if kind==0 else 18.6,Color.WHITE if not covered else Color("f9e5df")):
		plain_lantern(s,at,covered,time,dim)
		return
	var live=at+Vector2(sin(time*9.3)*.28,-.64*flux)
	halo(s,live,10.*flux,.59*dim)
	s.draw_circle(live,1.15*flux,Color(1.,.97,.72,.82*dim),true,-1,true)
	measures["灯"]=[at.x,at.y,covered,flux,kind]
