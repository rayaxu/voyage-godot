extends RefCounted
## Fleet action effects are tied to the existing playback clock. Drawing
## uses fixed samples, never the battle generator or random global state.
const Hull=preload("res://hd/flotilla.gd")
const WARM=Color("ffdfa1")
const INK=Color("2c1c1b")
const WHITE=Color("fff9e6")
static func _r(i:int,a:float=0.) -> float:
	return fposmod(sin(float(i)*117.579+a)*7124.813,1.)
static func _spot(c:CanvasItem,at:Vector2,r:float,colour:Color,opacity:float):
	if opacity<.009 or r<.11:return
	c.draw_circle(at,r,Color(colour,clampf(opacity,0.,1.)),true,-1.,true)
static func _wash(c:CanvasItem,at:Vector2,r:float,ink:Color,power:float):
	for j in 5:
		_spot(c,at,r*(.21+.192*j),ink,(.42-.083*j)*power)
static func _ring(c:CanvasItem,p:Vector2,r:float,alpha:float):
	if alpha<.02:return
	for j in 4:
		var a=j*PI*.5+.12
		var trail=PackedVector2Array()
		for k in 12:
			var t=a+k*.113
			var unit=Vector2(cos(t),.52*sin(t))
			trail.append(p+unit*r*(.974+.042*sin(8.*t+.81*j)))
		c.draw_polyline(trail,Color(.486,.931,.984,alpha*.51),maxf(.85,r*.115),true)
		c.draw_polyline(trail,Color(.918,.982,.984,alpha*.68),maxf(.64,r*.047),true)
static func _flare(c:CanvasItem,p:Vector2,d:Vector2,u:float,t:float):
	if t<0. or t>.168:return
	var a=1.-t/.168
	var m=d.orthogonal()
	var base=p+d*u*(.20-.15*a)
	_wash(c,base,u*(.207+.155*a),Color("ff7a28"),a*.67)
	for k in 8:
		var n=_r(5*k+14)
		var tip=base+u*a*(d*(.12+.166*n)+m*(.19*_r(k)-.095))
		c.draw_line(p,tip,Color(1.,.445+.432*n,.12,.81*a),u*(.023+.059*n),true)
	c.draw_line(p+d*.011*u,base+d*.097*u,Color(1.,.96,.75,a),u*.075,true)
	_spot(c,p+d*.02*u,u*.083,WHITE,a*.923)
static func _smoke(c:CanvasItem,p:Vector2,d:Vector2,u:float,t:float,age:float,shade:float):
	if t<0. or t>age:return
	var n=t/age
	var a=(1.-smoothstep(.09,.988,n))*smoothstep(0.,.074,n)
	var across=d.orthogonal()
	for i in 18:
		var v=_r(i,shade)
		var w=_r(i+14,.721)
		var thin=sin(27.*i+shade)
		var r=(.016+.068*v+.083*n)*u
		var q=p+u*(d*(v*.15+(.075+.18*w)*n)+across*thin*(.096+.053*n)+Vector2(.157,-.213-w*.112)*n)
		_spot(c,q,r*1.49,Color("596b77"),a*.135)
		_spot(c,q,r,Color("b8b6aa"),a*.283)
		_spot(c,q+Vector2(-.18,-.41)*r,r*.772,Color("fff4dc"),a*(.241+.117*v))
static func _fire(c:CanvasItem,from:Vector2,to:Vector2,u:float,time:float,flight:float):
	var d=(to-from).normalized()
	var side=d.orthogonal()
	for i in 3:
		var delay=i*.047
		var age=time-delay
		if age<0.:continue
		var start=from+u*(d*.195+side*(i-1)*.163+Vector2.DOWN*.061)
		var end=to+u*(side*(i-1)*.096-d*.084)
		_smoke(c,start,d,u,age,.851,.41*i)
		_flare(c,start,d,u,age)
		var progress=age/(flight-delay)
		if progress>1.:continue
		var arc=Vector2.UP*u*(.069+.068*i)
		var head=start.lerp(end,progress)+arc*(4.*progress*(1.-progress))
		var q=clampf(progress-.164,.0,1.)
		var tail=start.lerp(end,q)+arc*(4.*q*(1.-q))
		c.draw_line(tail,head,Color(.99,.865,.60,.48),maxf(.70,u*.029),true)
		c.draw_line(tail.lerp(head,.652),head,Color(.995,.964,.79,.86),maxf(.72,u*.042),true)
		_spot(c,head,u*(.036 if i!=1 else .049),Color("1f2427"),.984)
		_spot(c,head-u*Vector2(.012,.014),u*(.015 if i!=1 else .022),WARM,.95)
static func _spray(c:CanvasItem,p:Vector2,u:float,t:float,which:int):
	for i in 24:
		var k=i+19*which
		var power=_r(k,.44)
		var n=t/(.38+power*.233)
		if n>1. or n<0.:continue
		var side=(1. if i%2==0 else -1.)
		var rise=.139+.42*power
		var speed=Vector2(side*(.125+.247*_r(k)),.274*(_r(k,5.)-.347))
		var a=1.-smoothstep(.48,1.,n)
		var o=p+Vector2(.207*side,.079+_r(k,.7)*.101)*u
		var tip=o+u*(speed*n+Vector2.UP*rise*(4.*n*(1.-n)))
		var q=clampf(n-.108-.112*(1.-power),0.,1.)
		var tail=o+u*(speed*q+Vector2.UP*rise*(4.*q*(1.-q)))
		c.draw_line(tail,tip,Color(.485,.82,.967,a*.72),maxf(.94,u*.038),true)
		c.draw_line(tail.lerp(tip,.4),tip,Color(.953,1.,1.,a),maxf(.62,u*.020),true)
		_spot(c,tip,u*.022,Color("f5ffff"),a)
static func _hit(c:CanvasItem,p:Vector2,d:Vector2,u:float,t:float,heavy:bool):
	var n=clampf(t/.79,0.,1.)
	_ring(c,p+u*Vector2.DOWN*.12,u*(.334+.342*n),1.-n)
	_spray(c,p,u,t,2)
	if heavy:_spray(c,p+u*Vector2.LEFT*.15,u*.991,t-.173,4)
	var base=p-d*u*.109
	_smoke(c,base,d,u,t,.8,.46)
	if n<=.4:
		_wash(c,base,u*(.241+.167*n),Color("e57220"),.72*(1.-2.5*n))
		_spot(c,base,u*.106,Color("fff4c1"),clampf(1.-6.*n,0.,1.))
	for j in 16:
		var b=_r(j)
		var a=clampf(t/(.39+.178*b),0.,1.)
		if a>=1.:continue
		var along=d.rotated((_r(j,.417)-.5)*5.45)
		var spot=base+u*(along*(.164+.403*_r(j,.37))*a+Vector2.UP*(.261+.136*b)*(4.*a*(1.-a)))
		var tip=spot+along.rotated(a*PI)*u*(.018+.061*b)
		c.draw_line(spot,tip,Color(.40,.238,.114,1.-a),maxf(.79,u*.033),true)
		c.draw_line(spot,tip,Color(1.,.822,.386,1.-a),maxf(.53,u*.013),true)

static func _hooks(c:CanvasItem,start:Vector2,aim:Vector2,u:float,time:float,flight:float):
	var d=(aim-start).normalized()
	var side=d.orthogonal()
	for sign in [-1.,1.]:
		var age=time-(.074 if sign>0. else 0.)
		if age<0.:continue
		var n=smoothstep(.0,flight-.086,age)
		var slack=1.-smoothstep(flight-.095,flight+.037,age)
		var a=1.-smoothstep(flight+.16,flight+.62,age)
		var p=start+u*(d*.125+side*.106*sign)
		var q=aim+u*(-d*.148+side*.164*sign)
		var hook=p.lerp(q,n)+Vector2.UP*u*(.21*4.*n*(1.-n))
		var line=PackedVector2Array()
		for k in 10:
			var f=k/9.
			line.append(p.lerp(hook,f)+Vector2.DOWN*u*4.*f*(1.-f)*(.098*slack+.014))
		c.draw_polyline(line,Color(.105,.074,.078,.94*a),maxf(1.52,u*.066),true)
		c.draw_polyline(line,Color(.994,.808,.496,a),maxf(.63,u*.022),true)
		c.draw_line(hook,hook+u*d*.082,Color(1.,.976,.877,a),u*.038,true)
		for k in [-1.,1.]:
			var edge=hook+u*(d*.052+side*.055*k)
			c.draw_polyline(PackedVector2Array([hook+u*d*.077,edge,edge-u*d*.067]),Color(.812,.961,.989,a),maxf(.91,u*.026),true)
	var t=time-flight
	if t<0.:return
	for j in range(3):
		var age=(t-j*.111)/.419
		if age<0. or age>1.:continue
		var cross=aim.lerp(start,.38)+Vector2(.105*j-.098,.054*j-.087)*u
		var v=Vector2(1.,.85 if j%2==0 else -.85).normalized()
		var tail=cross+v*u*lerpf(-.335,.359,smoothstep(.12,.997,age))
		var tip=cross+v*u*lerpf(-.147,.359,smoothstep(0.,.354,age))
		var a=1.-smoothstep(.42,1.,age)
		c.draw_line(tail,tip,Color(.285,.126,.041,.824*a),maxf(1.5,u*.091),true)
		c.draw_line(tail,tip,Color(.985,.762,.297,a),maxf(1.14,u*.062),true)
		c.draw_line(tail.lerp(tip,.33),tip,Color(1.,1.,.925,a),maxf(.81,u*.032),true)
		if j>0:
			_wash(c,cross,.136*u,Color("ffc335"),a*.647)
			for k in 7:
				var ray=Vector2.UP.rotated(k*TAU/7.+.521*j)
				c.draw_line(cross+ray*age*u*.188,cross+ray*age*u*(.24+.242*_r(j+k)),Color(1.,.845,.386,a),u*.028,true)

static func _wreck(c:CanvasItem,play,at:Vector2,u:float,t:float):
	var prop=play.current
	var model=play.ships[prop.target]
	var id=Hull.fallback(model)
	if id=="":return
	var bearing=3
	if prop.target<play.view._state.get("courses",[]).size():
		bearing=posmod(int(play.view._state.courses[prop.target]),6)
	var index=8+bearing
	var img=Hull.frame(id,index)
	if img==null:return
	var loc=Hull.Catalog.data[id].frames[index]
	var drop=smoothstep(.072,1.,clampf(t/.78,.0,1.))
	var scale=u*.095*clampf(Hull.size_class(id),.91,.991)/float(loc[2])
	var left=-Vector2(loc[0],loc[1])*scale
	var height=clampf((float(loc[1])+.377*u/scale)*(1.-drop),.0,float(img.get_height()))
	if height<1.:return
	var roll=(.19*sin(PI*drop)+drop*.122)*(-1. if bearing<3 else 1.)
	var sub=Vector2(0.,u*(.081+.304*drop))
	var face=Color.WHITE.lerp(Color(.46,.721,.799,.065),drop)
	c.draw_set_transform(at+sub,roll)
	var crop=Rect2(Vector2.ZERO,Vector2(float(img.get_width()),height))
	c.draw_texture_rect_region(img,Rect2(left,crop.size*scale),crop,face)
	c.draw_set_transform(Vector2.ZERO)
	if drop>.08:_ring(c,at+Vector2.DOWN*u*.125,u*(.316+.184*drop),1.-drop)

# A ship that lost all hands to boarding is struck, not sunk. Retain
# its hull long enough to strike colours and then clear the chart cell.
static func _struck(play,target:int,at:Vector2,t:float):
	var c=play.view._map
	var u=float(play.view._view_scale)
	var id=Hull.fallback(play.ships[target])
	if id=="":return
	var bearing=3 if target>=play.split else 0
	if target<play.view._state.get("courses",[]).size():
		bearing=posmod(int(play.view._state.courses[target]),6)
	var index=8+bearing
	var img=Hull.frame(id,index)
	if img==null:return
	var loc=Hull.Catalog.data[id].frames[index]
	var a=1.-smoothstep(.493,.773,t)
	var scale=u*.1*clampf(.963*Hull.size_class(id),.86,.984)/float(loc[2])
	var pos=at+Vector2.DOWN*u*.076-Vector2(loc[0],loc[1])*scale
	var cool=smoothstep(0.,.423,t)
	var tint=Color.WHITE.lerp(Color(.733,.775,.84,1.),cool)
	c.draw_texture_rect(img,Rect2(pos,img.get_size()*scale),false,Color(tint,a))
	if t>.008:
		var pole=at+Vector2(.221,-.073)*u
		var height=pole+Vector2.UP*(.15+.34*smoothstep(0.,.24,t))*u
		c.draw_line(pole,height,Color(.152,.09,.062,a),u*.042,true)
		c.draw_line(pole,height,Color(.91,.687,.424,a),u*.017,true)
		var edge=Vector2(.255,.021*sin(t*24.))*u
		var flag=PackedVector2Array([height,height+edge*.5+Vector2.DOWN*u*.032,height+edge,height+edge+Vector2.DOWN*u*.174,height+edge*.5+Vector2.DOWN*u*.192,height+Vector2.DOWN*u*.16])
		c.draw_colored_polygon(flag,Color(.99,.976,.926,a))
		c.draw_line(flag[3],flag[4],Color(.476,.642,.815,a),.97,true)

static func action(play):
	var c=play.view._map
	var order=play.current
	var p=play.actor_point()
	var end=play.point(order.aim)
	var u=float(play.view._view_scale)
	var time=play.elapsed-play.LAUNCH
	var duration=play.IMPACT-play.LAUNCH
	if order.kind=="board":
		if play.struck and Hull.Art.REALISTIC_TACTICS:
			if order.target_crew<=0 and order.target_hull>0:_struck(play,order.target,end,time-duration)
			if order.crew<=0 and order.hull>0:_struck(play,order.actor,p,time-duration)
		_hooks(c,p,end,u,time,duration)
	elif order.kind=="fire":
		if play.struck and order.target_hull<=0 and Hull.Art.REALISTIC_TACTICS:
			_wreck(c,play,end,u,time-duration)
		_fire(c,p,end,u,time,duration)
		if play.struck:
			_hit(c,end,(end-p).normalized(),u,time-duration,order.target_hull<=0)

static func wake(play):
	var c=play.view._map
	var u=float(play.view._view_scale)
	var leg=play.current
	var timing=play.elapsed-play.SELECT
	if timing<.005:return
	# Follow traversed bends. Cells still ahead of the bow stay clear.
	for j in leg.faces.size():
		var a=play.point(leg.cells[j])
		var b=play.point(leg.cells[j+1])
		var d=(b-a).normalized()
		var side=d.orthogonal()
		for k in 15:
			var f=float(k)/15.
			var age=timing-(j+f)*play.PER_HEX
			if age<=0. or age>.63:continue
			var w=(1.-smoothstep(.02,.617,age))*(1.-smoothstep(play.duration-.138,play.duration,play.elapsed))
			var where=a.lerp(b,f)
			for sign in [-1.,1.]:
				var origin=where+u*side*sign*(.202+.457*age+.041*sin(k*2.17))-d*u*.248
				var alpha=_r(k+7*j,sign)
				_spot(c,origin,u*.083,Color("98e4ff"),.16*w)
				var tip=origin+d*u*(.028+.079*alpha)
				c.draw_line(origin,tip,Color(.805,.957,1.,w*(.31+alpha*.605)),maxf(.59,u*.029),true)
				_spot(c,tip+side*u*sign*.039,u*.018,WHITE,w*.6)
