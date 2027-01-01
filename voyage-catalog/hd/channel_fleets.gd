extends RefCounted
## A distant Channel watch, seen from the spectator's own quarterdeck.
## The same five EastChannel beats drive every drawing at every text speed.
const R=preload("res://hd/sail_rig.gd")
const ENGLISH=["md_ship_14","md_ship_10","channel_patrol","md_ship_12","md_ship_10","nao","md_ship_14","md_ship_10"]
const SPANISH=["md_ship_10","nao","md_ship_10","carrack","md_ship_10","md_ship_16","carrack","md_ship_10"]
var c:Control
var t:=0.
var fog_sails:=0
var fire_pairs:=0
var carry:=1.
var marks:=PackedVector2Array()
var first_fire:=-1.
var night_log:=false
var distance_pages:={}
var plume_tex:GradientTexture2D
func fog(p:Vector2,width:float,height:float,tint:Color):
	if plume_tex==null:
		var g:=Gradient.new()
		g.set_offsets(PackedFloat32Array([.0,.24,.48,.75,1.]))
		g.set_colors(PackedColorArray([Color.WHITE,Color(1,1,1,.968),Color(1,1,1,.71),Color(1,1,1,.2),Color(1,1,1,0)]))
		plume_tex=GradientTexture2D.new()
		plume_tex.width=96
		plume_tex.height=96
		plume_tex.gradient=g
		plume_tex.fill=GradientTexture2D.FILL_RADIAL
		plume_tex.fill_from=Vector2(.5,.5)
		plume_tex.fill_to=Vector2(1.,.5)
	var dim:=Vector2(width,height)
	c.draw_texture_rect(plume_tex,Rect2(p-dim*.5,dim),false,tint)

func bank(meet:float,split:float):
	fog_sails=0
	for tier in 3:
		var sz:=16+tier*4
		var gap:=float(sz)+3.0
		for side in 2:
			var count:int=21-tier*3 if side==1 else 13-tier*2
			for k in count:
				var x:=gap*k+(10+meet*78 if side==0 else 528-meet*83)+tier*3
				var y:=6+tier*23+4*sin(.48*k+tier)+2.5*sin(k*2.1+t*.47)
				x+=sin(k*5.1+tier)*3+split*5*cos(k*.4)
				var p:=Vector2(x+sz*.5,y+sz*.5)
				var key:String=(ENGLISH if side==0 else SPANISH)[(k+tier*5)%8]
				var heading=2 if side==0 else 6
				var label=key+str(heading)
				if not distance_pages.has(label):
					var h=R.select_page(key,heading,-1)
					if h.is_empty():continue
					distance_pages[label]=h.body
				var shade:=Color("#adceda").lerp(Color("#fff1d2") if side==1 else Color.WHITE,.19*tier+.39*meet)
				shade.a=(.65+.125*tier)*(.68+meet*.32)
				var size:=Vector2.ONE*(sz*1.135)
				c.draw_line(p+Vector2(-sz*.35,sz*.32),p+Vector2(sz*.35,sz*.32),Color(.027,.128,.22,.33),1.65,true)
				c.draw_texture_rect(distance_pages[label],Rect2(p-.5*size,size),false,shade)
				if tier>0:
					var mark=p+Vector2(-.1,-.39)*sz
					c.draw_line(mark,mark+Vector2(4.6,-.7),Color("#c14332" if side else "#fff5ca"),1.9,true)
				fog_sails+=1
	for n in 13:
		var u:=float(n)/12.
		var a=.18+.12*sin(1.1*n)+.07*sin(.33*t+n)
		fog(Vector2(u*998+26.*sin(t*.132+n),11+10*sin(u*5.1+t*.14)),292,80,Color(.741,.86,.87,a+.05))
	if meet<1.:
		for i in 9:
			var point=Vector2(510+72*i+20*sin(.8*i+t*.34),32+14*sin(.36*t+i))
			fog(point,345.,147.,Color(.848,.883,.815,.59*(1.-meet)))

func salvo(pos:Vector2,west:bool,sec:float,k:int):
	if sec<.0 or sec>1.:return
	fire_pairs+=1
	var toward:float=-1. if west else 1.
	var muzzle:=pos+Vector2(16.*toward,5)
	var burn:float=(1.-smoothstep(.01,.145,sec))*carry
	if burn>.01:
		fog(muzzle,44.,30.,Color(1.,.418,.045,burn*.8))
		for n in 3:
			var a=muzzle+Vector2(sin(n*PI*.5)*3,4.3*n-5)
			var b=a+Vector2(toward*(9+3*cos(n+2*k)),sin(k+3*n)*2.6)*burn
			c.draw_line(a,b,Color(1.,.55,.13,.96*burn),4,true)
			c.draw_line(a,b*.76+a*.24,Color(1.,.971,.74,burn),2.25,true)
	var roll=lerpf(0.,32.,sec)
	var life=carry*smoothstep(.018,.143,sec)*(1.-smoothstep(.38,1.,sec))
	for i in 9:
		var r:=float(i)/8.
		var drift=Vector2((15.+9.*cos(k))*sec+sin(i*8.2+k)*roll*.52,-32*sec-7*r+sin(3.*i+k)*roll*.26)
		var puff=muzzle+drift+Vector2(toward*(2+11*r+35*sec),-1)
		var scale=(4.5+2.2*sin(i+2.*k))*(1.+2.15*sec)
		var shade=Color("#708293").lerp(Color("#efe1bf"),.21+r*.59)
		shade.a=.68*life
		fog(puff,3.8*scale,2.85*scale,shade)
		shade=shade.lightened(.42)
		shade.a=life*.23
		c.draw_circle(puff-Vector2(.13,.35)*scale,scale*.73,shade,true,-1,true)

func derelict(at:Vector2,current:float):
	var fall:=smoothstep(2.47,3.68,current)
	var fade:=clampf(1.0-fall,0.,1.)
	if fade>0.:
		var hull=R.select_page("md_ship_10",6,-1)
		var dim=Vector2(52,52-25*fall)
		c.draw_set_transform(at+Vector2(0,11*fall),-.37*fall)
		c.draw_texture_rect(hull.body,Rect2(-dim*.5,dim),false,Color(.78,.55,.42,fade))
		c.draw_set_transform(Vector2.ZERO)
	fog(at,60,22,Color(.06,.135,.197,.67))
	for j in 5:
		var p:=at+Vector2(j*8.-17,4+3*sin(t*2+j))
		var end:=p+Vector2(5.+float(j%2)*4.,sin(j*8.)*2.)
		c.draw_line(p,end,Color("#5d3525"),3.,true)
		c.draw_line(p+Vector2.DOWN*2.,end+Vector2.DOWN*2.4,Color("#a8e1dd"),.9,true)
	if current>=4. and fade<=0.:
		c.draw_line(at+Vector2(1,2),at+Vector2(-10,-11),Color("#573a24"),2.,true)
		c.draw_line(at+Vector2(1,2),at+Vector2(-10,-11),Color("#d19557"),.84,true)
		return
	var intensity=1.-smoothstep(3.5,4.,current)
	# A tilted mizzen still stands while the hull falls away below it.
	var wood:=at+Vector2(2.,1.)
	c.draw_line(wood,wood+Vector2(-10.,-11.-13.*fade),Color("#613320"),2.4,true)
	c.draw_line(wood,wood+Vector2(-10.,-11.-13.*fade),Color("#b97740"),.78,true)
	for j in 10:
		var f0=fmod(t*.47+j/10.,1.)
		var crown:=at+Vector2(37.*f0+sin(j*19.2)*f0*8.,-6.-53.*f0)
		var shade:=Color("#392f2c").lerp(Color("#5c5950"),f0)
		shade.a=(1.-f0)*intensity*.60
		fog(crown,14.+32.*f0,13.+28.*f0,shade)
		shade.a*=.33
		c.draw_circle(crown,3.8+7.*f0,shade,true,-1,true)
	for j in 8:
		var spot:=at+Vector2(3.1*j-11,1.+1.7*sin(t*6.-j))
		var flicker=sin(t*7.+j*9.1)*.19+cos(t*9.-j*5.6)*.2
		var h:float=intensity*(6.+9.*sin((j+.5)*PI/8.))*(1.+flicker)
		# Once the tip is sub-pixel the warm haze alone is visible.
		# Keep the two sides of each horizontal cross section separate.
		# Four points with a diagonal base used to self-intersect when
		# the tip came down, occasionally losing one flicker entirely.
		if h<.68:continue
		var width:float=minf(2.48,h*.73)
		var tip:Vector2=spot+Vector2(minf(1.,h*.24)+minf(3.5,h*.8)*flicker+.41*h,-h)
		var bend:Vector2=spot.lerp(tip,.57)-Vector2(width*(.28+.21*cos(t*3.+j*.98)),0.)
		var bottom:=Vector2(width,0.)
		var waist:=bottom*.46
		fog(spot+Vector2.UP*h*.45,19.,20.,Color(1.,.31,.04,.45*intensity))
		var vermilion:=Color(.92,.27,.067,intensity)
		c.draw_colored_polygon(PackedVector2Array([spot-bottom,bend-waist,bend+waist,spot+bottom]),vermilion)
		c.draw_colored_polygon(PackedVector2Array([bend-waist,tip,bend+waist]),vermilion)
		c.draw_colored_polygon(PackedVector2Array([spot-bottom*.76,spot.lerp(bend,1.12),spot+bottom*.82]),Color(1.,.72,.11,intensity))
		c.draw_line(spot,spot.lerp(bend,.51),Color(1.,.94,.53,.93*intensity),minf(1.45,width),true)
		var spark=fmod(.62*t+float(j)*.317,1.)
		var ash=tip+Vector2(10.*spark+2.4*sin(t+j),-18.*spark)
		c.draw_line(ash,ash+Vector2(1.,-2.),Color(1.,.734,.29,.96*intensity*(1.-spark)),1.,true)

func armada(f,current:float):
	c=f.c
	t=f.t
	fire_pairs=0
	marks.clear()
	var meet:=clampf(current,0,1)
	var split:=clampf(current-2,0,1)
	var ebb:=clampf(current-3,0,1)
	bank(meet,split)
	var flotillas:Array=[]
	var victim=Vector2.ZERO
	for i in 24:
		var row:=i%6
		var col:=floori(i/6.0)
		var edge:=absf(float(row)-2.5)
		var at:=Vector2(619+edge*24+col*64-108*meet+71*split+ebb*35,119+row*51+col*9)
		at+=Vector2(sin(i*27.0)*5.,cos(i*21.0)*1.25)*split
		if i==2:victim=at
		if i==2 and current>=2.47:continue
		flotillas.append([at,7 if split>.3 else 6,1,i])
	for i in 16:
		var row:=i%5
		var col:=floori(i/5.0)
		var at:=Vector2(222+row*22-col*63+104*meet-76*split-ebb*25,117+row*57+col*16)
		flotillas.append([at,1 if split>.5 else 2,0,i])
	flotillas.sort_custom(func(a,b):return a[0].y<b[0].y)
	var active:bool=f.sea.channel.age<f.sea.channel.duration and abs(f.sea.channel.start-f.sea.channel.goal)>.1
	for hull in flotillas:
		var k:int=hull[3]
		var west:bool=hull[2]==1
		var model:String=(SPANISH if west else ENGLISH)[k%8]
		if west and k==2:model="md_ship_10"
		var hook=f.boat(model,hull[0],hull[1],41.8 if west else 41.,active and (current<1. or current>2.),.164*k,false,Color("#ffdfae") if west else Color("#b0daf7"))
		f.flag(hook,"spain" if west else "england",11.25,.812*k)
		if night_log:marks.append(hull[0])
	# EastChannel.current holds at 2 while several people speak. Burn,
	# drift and disperse on elapsed time, even if the reader pauses here.
	if current<1.05:first_fire=-1.
	elif first_fire<0.:first_fire=t
	if first_fire>=0. and current<2.87:
		carry=1.-smoothstep(2.48,2.87,current)
		var age=t-first_fire
		for hull in flotillas:
			var k:int=hull[3]
			var west:bool=hull[2]==1
			if k>= (6 if west else 5):continue
			var start:=.09+float((k*3+(2 if west else 0))%5)*.148+(.52 if west else 0.)
			var seconds=age-start
			if seconds>=0:
				var beat=fmod(seconds,3.3+.13*k)
				salvo(hull[0],west,beat*.602,k)
			if not west and k in [0,2,3]:
				salvo(hull[0],west,(age-1.73-k*.146)*.723,k+8)
	if current>=2.47:
		var steady=Vector2(553.+ebb*13,215.+18*ebb)
		var loss=victim.lerp(steady,smoothstep(2.47,2.83,current))
		derelict(loss,current)
	f.boat(f.owner(),Vector2(445+22*split,397),0,58.,false,.15,true)
