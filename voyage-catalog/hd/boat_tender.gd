extends RefCounted
## The little harbour boat, two heads in the water and a lamp are chart
## symbols. Every prop has its own local coordinates on the deck or water.
const INK=Color("#261a1c")
const WOOD=Color("#8a4b30")
const DECK=Color("#c58648")
const GILT=Color("#ffdb84")
const FOAM=Color("#bcf2f2b0")
const RIM=Color("#501f19")
const SKIN=Color("#eaac67")
func bar(c:Control,a:Vector2,b:Vector2,colour:Color,w:float):
	c.draw_line(a,b,colour,w,true)

func veil(c:Control,p:Vector2,r:float):
	for j in 6:
		var f:float=(6-j)/6.
		c.draw_circle(p,r*f,Color(1.,.52,.075,.034+(1.-f)*.09),true,-1,true)

func light(c:Control,p:Vector2,t:float,patch:=false):
	veil(c,p,17.+sin(5*t)*1.6)
	c.draw_circle(p,4.1,INK,true,-1,true)
	c.draw_circle(p,3.1,Color("#ffa833"),true,-1,true)
	c.draw_circle(p-Vector2(.36,.58),1.88,Color("#fff5aa"),true,-1,true)
	if patch:bar(c,p+Vector2(-2.,.94),p+Vector2(2.,.94),Color("#d63e18"),1.41)
	bar(c,p+Vector2(-2.,-3.),p+Vector2(2.,-3.),INK,.96)
	for i in 4:
		var q:=p+Vector2(sin(t*3.+i*2.7)*2.,12+i*2.8)
		var a:=Vector2(3.35-i*.42,0.)
		bar(c,q-a,q+a,Color(1.,.735,.21,.68-.136*i),1.3)

func gong(c:Control,p:Vector2,t:float,sound:bool):
	var x=p+Vector2(0,1.2*sin(4.1*t))
	c.draw_circle(x,6.3,INK,true,-1,true)
	c.draw_circle(x,5.2,Color("#bd7625"),true,-1,true)
	c.draw_arc(x,4.1,-2.74,.28,12,GILT,1.48,true)
	c.draw_circle(x,2.66,Color("#84431b"),true,-1,true)
	c.draw_circle(x-Vector2(.2,.85),1.68,GILT,true,-1,true)
	if sound:
		var u=fmod(.992*t,1.)
		c.draw_arc(x,6.6+8.66*u,-.84,.46,16,Color(1.,.9,.63,.69*(1.-u)),1.3,true)

func form(c:Control,points:Array,color:Color):
	var verts:=PackedVector2Array(points)
	c.draw_colored_polygon(verts,color)
	verts.append(verts[0])
	c.draw_polyline(verts,INK,.97,true)

func water(c:Control,p:Vector2,t:float,b:float):
	for i in 3:
		var k:=float(i)
		var z=p+Vector2(-.5*k,k*.9)
		bar(c,z-Vector2(b-k*4.,.66),z+Vector2(b-k*4.,.34),Color(.014,.13,.244,.42),3.-.5*k)
	for side in [-1.,1.]:
		for i in 2:
			var loc=p+Vector2(side*(b*(.74+.16*i)+1.8*sin(t*3.8+i)),.6+i*2)
			c.draw_arc(loc,3.+i,.36,2.5,9,FOAM,1.,true)

func launch(c:Control,point:Vector2,t:float,guide:bool,lit:bool,plain:=false):
	var roll:=sin(t*3.2)*1.21
	var p:=point+Vector2(0,roll)
	water(c,p+Vector2(0,6.5),t,21.)
	c.draw_set_transform(p,sin(t*2.77)*.025)
	var rim:=[Vector2(-22,-4),Vector2(-15,-6),Vector2(10,-6),Vector2(24,-7),Vector2(17,5),Vector2(8,8),Vector2(-14,6)]
	form(c,rim,WOOD)
	form(c,[rim[0],rim[1],rim[2],rim[3],Vector2(12,1),Vector2(-13,1)],Color("#bc7746"))
	for i in 5:
		var x=-12.+6.1*i
		bar(c,Vector2(x,-5.),Vector2(x,0.),Color("#66351d"),1.2)
	bar(c,Vector2(-18,-1),Vector2(13,.5),GILT,1.25)
	bar(c,Vector2(-14,3.),Vector2(15,4.),Color("#51271d"),1.36)
	bar(c,Vector2(11,1),Vector2(23,-6),GILT,1.46)
	var a=Vector2(-2.,-3.)
	bar(c,a+Vector2(-.8,-8),a,INK,8.)
	bar(c,a+Vector2(-.8,-7.5),a,Color("#ae4124") if guide else Color("#426186"),5.6)
	c.draw_circle(a-Vector2(.4,8.8),4.,INK,true,-1,true)
	c.draw_circle(a-Vector2(-.3,8.2),2.98,SKIN,true,-1,true)
	bar(c,a+Vector2(-4,-10.5),a+Vector2(3,-10.5),Color("#e0a04e") if guide else Color("#22283c"),2.47)
	var hand=a+Vector2(4,-2)
	bar(c,a+Vector2(0,-4),hand,SKIN,1.8)
	var u:=fmod(t,3.)
	var raised:=smoothstep(1.51,1.93,u)*(1.-smoothstep(2.82,3.,u)) if guide else 0.
	var stroke:=Vector2(9.2+4.*sin(t*3.4),15.)
	stroke=stroke.lerp(Vector2(14.5,-12.6),raised)
	var blade:Vector2=hand+stroke
	bar(c,hand-stroke*.38,blade,INK,2.87)
	bar(c,hand-stroke*.36,blade,DECK,1.46)
	bar(c,blade-stroke*.31,blade,INK,4.49)
	bar(c,blade-stroke*.29,blade,GILT,2.63)
	if raised<=.15:bar(c,blade+Vector2(-3,1),blade+Vector2(4,1),FOAM,1.25)
	if not guide and not plain:
		var base=Vector2(-13,-9)
		bar(c,base+Vector2(-1,6),base+Vector2(-1,-4),INK,1.36)
		c.draw_circle(base,3.5,INK,true,-1,true)
		if lit:light(c,base,t)
	c.draw_set_transform(Vector2.ZERO)

func survivor(c:Control,p:Vector2,t:float,red:bool):
	var d=Vector2(1.62*sin(6.*t),-3.)
	bar(c,p+Vector2(-6,1),p+Vector2(6,1),RIM if red else Color("#234363"),3.6)
	bar(c,p+Vector2(-5,1),p-Vector2(7,0)+d,SKIN,1.83)
	bar(c,p+Vector2(5,1),p+Vector2(6,-1)-d*.43,SKIN,1.9)
	c.draw_circle(p-Vector2(0,3),4.4,INK,true,-1,true)
	c.draw_circle(p-Vector2(.2,2.32),3.,SKIN,true,-1,true)
	bar(c,p-Vector2(3.,4.2),p+Vector2(2.4,-4.85),INK,1.6)
	c.draw_arc(p-Vector2(0,4.96),8.7,.6,2.6,9,FOAM,1.2,true)

func recover(c:Control,w,t:float,rail:Vector2):
	var u:=1. if w.rescue_step>=7 else clampf(w.age/1.25,0,1)
	var bob=sin(4.*t)*1.64
	var raft:Vector2=w.boats[1].pos+Vector2(0.,bob)
	water(c,raft+Vector2.DOWN*9,t,20)
	c.draw_set_transform(raft,.05*sin(3.*t))
	form(c,[Vector2(-21,8),Vector2(-16,1),Vector2(-3,-4),Vector2(14,-2),Vector2(22,7),Vector2(14,10),Vector2(-16,11)],WOOD)
	bar(c,Vector2(-16,4.),Vector2(-2,-1),DECK,2.3)
	bar(c,Vector2(-2,-1.),Vector2(13,1.),DECK,2.12)
	bar(c,Vector2(-19,8.5),Vector2(18,7.),RIM,1.32)
	for x in [-11,-2,9]:bar(c,Vector2(x,-.2),Vector2(x+2,9.),Color("#46241e"),.86)
	c.draw_set_transform(Vector2.ZERO)
	var oar=raft+Vector2(28.,17.-bob*1.9)
	bar(c,oar,oar+Vector2(16.,3.),INK,2.4)
	bar(c,oar,oar+Vector2(16.,3.),DECK,1.16)
	bar(c,oar+Vector2(12.,2.5),oar+Vector2(16.,3.),GILT,2.5)
	var boys=raft+Vector2(-13.,18.)
	if w.rescue_step>=6:boys=boys.lerp(rail,u)
	if w.rescue_step>=5 and (w.rescue_step<6 or u<1.):
		var end=rail.lerp(boys-Vector2(5,-3),1. if w.rescue_step>=6 else clampf(w.age/.7,0.,1.))
		var strand=PackedVector2Array()
		for i in 15:
			var k=i/14.
			strand.append(rail.lerp(end,k)+Vector2(0,sin(PI*k)*(7.+bob)))
		c.draw_polyline(strand,INK,2.34,true)
		c.draw_polyline(strand,GILT,1.13,true)
		if w.use_pail:
			c.draw_circle(end,5.,RIM,true,-1,true)
			c.draw_arc(end,4.1,0.,TAU,15,GILT,1.42,true)
	if w.rescue_step<6 or u<.87:
		survivor(c,boys,t,true)
		survivor(c,boys+Vector2(17.,.6-bob),t+1.,false)
	if w.rescue_step>=5 and not w.use_pail:
		for j in 3:
			var centre=rail+Vector2(15+13*j,-41+6*j+sin(t*3.)*2)
			c.draw_arc(centre,8.,3.69,5.63,12,FOAM,1.76,true)
