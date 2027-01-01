extends RefCounted
## All effects read already-computed actions. Coordinates and the 0.5 s
## presentation clock are owned by the battle view. No random combat draws.
const MD=preload("res://md_battle_tiles.gd")
const Ship=preload("res://hd/flotilla.gd")
const IVORY=Color("fff5ce")
const BRASS=Color("efbf64")
const PITCH=Color("292431")
const PAPER=Color("ffefd4")
const SEA=Color("80d4ed")
const FIRE=Color("ff6f38")
const NAVY=Color("163952")
const GOLD=Color("ffe181")
static func badge(map:CanvasItem,at:Vector2,r:float,friendly:bool,num:int):
	var colour=Color("1a4b7f") if friendly else Color("932522")
	var top=at-Vector2(.337,.328)*r
	var h=clampf(r*.253,9.,25.)
	var width=h*.436 if num<10 else h*.626
	var shape=PackedVector2Array([top-Vector2(width,h*.476),top+Vector2(width,-h*.476),top+Vector2(width,h*.28),top+Vector2(0.,h*.576),top+Vector2(-width,h*.28)])
	map.draw_colored_polygon(shape,colour)
	shape.append(shape[0])
	map.draw_polyline(shape,PITCH,2.861,true)
	map.draw_polyline(shape,IVORY if friendly else BRASS,1.064,true)
	digits(map,top-Vector2(0,h*.044),h*(.611 if num<10 else .58),str(num),Color.WHITE,PITCH)
static func glyph(map:CanvasItem,p:Vector2,height:float,index:int,hue:Color,dark:Color,weight=.112):
	const RAW=[
	[.29,-.31,.128,-.47,-.128,-.47,-.29,-.31,-.29,.314,-.128,.47,.128,.47,.29,.314,.29,-.31],
	[-.241,-.208,.036,-.486,.036,.467,1.85,.0,-.238,.47,.259,.47],
	[-.289,-.247,-.293,-.323,-.119,-.47,.129,-.47,.289,-.313,.289,-.102,-.289,.368,-.289,.47,.289,.47,.289,.339],
	[-.298,-.326,-.124,-.473,.131,-.473,.268,-.318,.268,-.14,.11,-.02,-.109,-.02,.11,-.02,.297,.127,.297,.309,.139,.467,-.133,.467,-.298,.313],
	[.154,.481,.154,-.472,.08,-.472,-.311,.052,-.311,.147,.308,.147],
	[.282,-.473,-.257,-.473,-.257,-.041,.137,-.041,.278,.105,.278,.311,.124,.467,-.127,.467,-.285,.311],
	[.238,-.471,.091,-.471,-.288,-.112,-.288,.303,-.13,.469,.132,.469,.288,.303,.288,.114,.136,-.061,-.288,-.061],
	[-.286,-.29,-.286,-.468,.293,-.468,.293,-.35,-.086,.467],
	[-.102,-.041,.1,-.041,.273,-.167,.273,-.332,.11,-.48,-.114,-.48,-.278,-.332,-.278,-.167,-.102,-.041,-.288,.109,-.288,.307,-.127,.478,.127,.478,.288,.307,.288,.109,.1,-.041],
	[.291,.025,-.133,.025,-.285,-.143,-.285,-.31,-.133,-.468,.13,-.468,.291,-.31,.291,.122,-.078,.468,-.247,.468]]
	var row:Array=RAW[index]
	for edge in [true,false]:
		var path=PackedVector2Array()
		for i in range(0,row.size(),2):
			if row[i]>1:
				map.draw_polyline(path,dark if edge else hue,height*weight*(1.95 if edge else 1.),true)
				path=PackedVector2Array()
				continue
			path.append(p+Vector2(row[i],row[i+1])*height)
		map.draw_polyline(path,dark if edge else hue,height*weight*(1.95 if edge else 1.),true)
static func digits(map:CanvasItem,p:Vector2,high:float,strval:String,color:Color=IVORY,stroke:Color=NAVY):
	for i in strval.length():
		var x=(i-(strval.length()-1)*.5)*high*.862
		glyph(map,p+Vector2(x,0.),high,int(strval[i]),color,stroke,.142)
static func _on_target(c:CanvasItem,p:Vector2,u:float,board:bool):
	# Place the command badge on the free side of the hull. The ship's
	# number occupies the opposite side of the tile.
	_possible(c,p,u,Color('ffc741' if board else '48ff70'),true)
	var o=p+Vector2(.326,-.309)*u
	var radius=.151*u
	var tint=Color("ffe990") if board else Color("c0f9cd")
	c.draw_circle(o,radius*1.12,PITCH,true,-1,true)
	c.draw_circle(o,radius,Color("813c29") if board else Color("255654"),true,-1,true)
	c.draw_arc(o,radius,0.,TAU,28,tint,1.18,true)
	if board:
		for s in [-1.,1.]:
			var v=Vector2(s*.498,-.566)*radius
			var h=v.orthogonal()
			c.draw_line(o-v*1.15,o+v,IVORY,maxf(1.2,radius*.207),true)
			c.draw_line(o-v*.578-h*.395,o-v*.578+h*.395,GOLD,maxf(.98,radius*.177),true)
	else:
		c.draw_arc(o,radius*.552,.0,TAU,24,tint,maxf(.85,radius*.163),true)
		for i in 4:
			var d=Vector2.UP.rotated(PI*.5*i)
			c.draw_line(o+d*radius*.407,o+d*radius*.91,tint,maxf(.85,radius*.164),true)
		c.draw_circle(o,.152*radius,IVORY,true,-1,true)
static func _possible(c:CanvasItem,p:Vector2,u:float,hue:=Color('ffea8b'),occupied:=false):
	var shape=PackedVector2Array()
	for s in [Vector2(-.67,-1.),Vector2(.67,-1.),Vector2(1.,-.67),Vector2(1.,.67),Vector2(.67,1.),Vector2(-.67,1.),Vector2(-1.,.67),Vector2(-1.,-.67)]:
		shape.append(p+s*u*(.427 if occupied else .315))
	shape.append(shape[0])
	c.draw_polyline(shape,Color(.061,.085,.163,.902),maxf(3.1,u*.079),true)
	c.draw_polyline(shape,hue,maxf(1.45,u*(.045 if occupied else .032)),true)
static func bracket(c:CanvasItem,p:Vector2,u:float,hue:Color):
	for s in [-1.,1.]:
		for k in [-1.,1.]:
			var q=p+Vector2(s,k)*u*.455
			var corner=PackedVector2Array([q-Vector2(s,0)*.241*u,q,q-Vector2(0,k)*.241*u])
			c.draw_polyline(corner,NAVY,maxf(3.8,u*.092),true)
			c.draw_polyline(corner,hue,maxf(2.1,u*.052),true)
static func mark(c:CanvasItem,p:Vector2,u:float,symbol:int):
	if symbol==MD.REACH:
		_possible(c,p,u)
	elif symbol==MD.BOARD or symbol==MD.FIRE:
		_on_target(c,p,u,symbol==MD.BOARD)
	elif symbol==MD.SELECTED:
		bracket(c,p,u,Color("ffffb4"))
	elif symbol==MD.NEXT:
		_possible(c,p,u,Color("f75232"))
	elif symbol>=MD.ARROW and symbol<MD.SELECTED:
		var d=Vector2.UP.rotated(deg_to_rad(Ship.FACES[symbol-MD.ARROW]))
		var b=d.orthogonal()
		var a=PackedVector2Array([p+b*.21*u-d*.063*u,p+d*.176*u,p-b*.21*u-d*.063*u])
		c.draw_polyline(a,NAVY,maxf(4.,u*.128),true)
		c.draw_polyline(a,GOLD,maxf(2.,u*.066),true)
	else:
		# Re-use the familiar attack symbols. Keep hit boxes tied to the original cell.
		var icon=MD.marker(symbol)
		if icon:c.draw_texture_rect(icon,Rect2(p-Vector2.ONE*u*.456,Vector2.ONE*u*.912),false)
static func spark(map:CanvasItem,at:Vector2,reach:float,fade:float):
	for i in 9:
		var v=Vector2.UP.rotated(i*TAU/9.+.37)
		var w=v.orthogonal()
		var len=reach*(1.+.37*sin(i*1.785))
		var tri=PackedVector2Array([at+v*len,at+w*reach*.26,at-w*reach*.26])
		map.draw_colored_polygon(tri,Color(FIRE,fade*.779))
		tri[0]=at+v*len*.69
		map.draw_colored_polygon(tri,Color(GOLD,fade))
	map.draw_circle(at,reach*.32,Color(IVORY,fade),true,-1,true)
static func fx(c:CanvasItem,kind:String,p:Vector2,r:float,t:float):
	var a=1.-t
	if t>=.998:return
	if kind=="muzzle" or kind=="sinking":
		var scale=r*(1.31 if kind=="sinking" else .736)
		for i in 11:
			var co=cos(float(i)*2.48+1.04)
			var reach=scale*(.083+.385*t)*(.76+.26*sin(float(i)))
			var q=p+Vector2(co*.483*(t+.194),(.072*sin(i)-.56*t*(.67+.43*sin(i*2.073))))*scale
			c.draw_circle(q,reach,Color(.243,.254,.263,.613*a),true,-1,true)
			c.draw_circle(q+Vector2.UP*reach*.321,reach*.822,Color(.908,.865,.748,.648*a),true,-1,true)
		spark(c,p,scale*(.581-.28*t),a*a)
	if kind=="sail_hit":
		for j in [-1.,1.]:
			var p0=p+Vector2(j*.437,-.343)*r
			var dir=Vector2(-.799*j,.663)*r
			var q=p0+dir*clampf(t*2.-.22,.0,1.)
			var end=p0+dir*clampf(t*2.67+.25,.0,1.)
			c.draw_line(q,end,Color(FIRE,.832*a),5.8,true)
			c.draw_line(q,end,Color(PAPER,a),2.5,true)
		if t<.70:spark(c,p,r*(.136+.201*t),a)
	if kind=="sinking" or kind=="splash":
		var span=r*(1.137 if kind=="sinking" else .83)
		for k in 2:
			c.draw_set_transform(p+Vector2.DOWN*r*.079,0.,Vector2(1.,.39))
			c.draw_arc(Vector2.ZERO,span*(.278+.52*t-.117*k),.0,TAU,42,Color(.788,.937,1.,a),maxf(1.,span*.046*a),true)
			c.draw_set_transform(Vector2.ZERO)
		for j in 21:
			var step=j/20.
			var b=p+Vector2((step-.5)*.43,.11*cos(step*17.))*span
			var u=(step-.5)*1.51
			var dx=u*span*(.226+.42*t)
			var height=(.633+.254*cos(j*2.57))*(1.-u*u)*span
			var top=b+Vector2(dx,-height*(4.*(1.-t)*t+.13*a))
			var tail=b.lerp(top,t*.811)
			c.draw_line(tail,top,Color(SEA,a*.82),maxf(.77,r*.061*a),true)
			c.draw_line(tail.lerp(top,.37),top,Color(IVORY,a),maxf(.8,r*.038*a),true)
			c.draw_circle(top+Vector2(.046*u,-.093)*r,r*.044*a,Color(.9,.985,1.,a),true,-1,true)
		if t<.23:spark(c,p,span*.273,a)
static func reef(map:CanvasItem,p:Vector2,r:float,cell:Vector2i):
	var tex=Ship.Art.atlas("chart_shore",8+posmod(cell.x+cell.y*7,4),preload("res://hd/chartmarks.json").data.get("shore",[]))
	if tex:
		var extent=tex.get_size()*(r*.95/maxf(tex.get_width(),tex.get_height()))
		map.draw_texture_rect(tex,Rect2(p-extent*.5,extent),false)
	else:
		map.draw_circle(p,r*.229,Color("997650"),true,-1,true)
