extends RefCounted
## Bearing to the one site pinned in the player's world atlas.
## All arithmetic is in the same local canvas space as the painted sea.
## Never move the chart cursor or convert the pin to an autopilot destination.
const Art=preload("res://hd/bank.gd")
const Ships=preload("res://hd/flotilla.gd")
const INK=Color("402218")
const LIT=Color("ffe29b")
static func mode()->int:
	return 1 if "--course-dial" in OS.get_cmdline_user_args() else Art.course_dial

static func measure(chart:Rect2,cell:Vector2,point:Vector2,model:String,d:Vector2,md:bool)->Dictionary:
	var extent=chart.size
	var scale=clampf(minf(extent.x/960.,extent.y/540.),.84,1.6)
	var length=15.0*scale
	var radius=cell.y*2.51*Ships.size_class(Ships.resolve(model))
	# The chart sprite is anchored at its waterline. Center the bearing on
	# the painted silhouette; a constant 29 px from the map pin was behind
	# the sails on a northerly course. Keep a fixed radius through a tack.
	var centre=point-Vector2.DOWN*(radius*.286)
	var reach=radius*.775+3.0*scale+length
	var dir=d.normalized()
	var alt=mode()==1
	var dial=0.
	if alt:
		# Stand beside the wind rose rather than covering its force dots.
		# Use the same margin if the wind rose itself is disabled.
		var brass=clampf(minf(extent.x*.032,extent.y*.055),19.,51.)
		dial=clampf(brass*.625,15.,29.)
		var inset=2.*brass+21. if md and Art.cues!=0 else 11.
		centre=(chart.position+Vector2(inset+dial,10.+(brass if md and Art.cues!=0 else dial))).round()
		length=dial*1.22
		reach=dial*.784
	return {"direction":dir,"base":centre,"tip":centre+dir*reach,"length":length,"dial":dial,"width":length*(.307 if alt else .41),"safe":reach-length}

static func paint(c:CanvasItem,chart:Rect2,cell:Vector2,anchor:Vector2,model:String,direction:Vector2,md:bool):
	if direction.is_zero_approx():return
	var loc=measure(chart,cell,anchor,model,direction,md)
	var d:Vector2=loc.direction
	var tip:Vector2=loc.tip
	var sz:float=loc.length
	var p:Vector2=loc.base
	var disk:float=loc.dial
	var sw=clampf(sz*.084,1.,2.)
	if disk>0.:
		c.draw_circle(p+Vector2(.65,1.2),disk+1.3,Color(.018,.082,.102,.61),true,-1.,true)
		c.draw_circle(p,disk,INK,true,-1.,true)
		c.draw_circle(p,disk-.8,Color("e7b458"),true,-1.,true)
		c.draw_circle(p,disk-2.2,Color("683617"),true,-1.,true)
		c.draw_circle(p,disk-3.0,Color("123949"),true,-1.,true)
		for q in [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]:
			c.draw_line(p+q*(disk-2.6),p+q*(disk-5.3),Color("f9ce87"),1.1,true)
	var waist=tip-d*(sz*.714)
	var edge=d.orthogonal()*float(loc.width)
	var shape=PackedVector2Array([tip,tip-d*sz+edge,waist,tip-d*sz-edge])
	c.draw_colored_polygon(shape,LIT)
	c.draw_colored_polygon(PackedVector2Array([tip,waist,shape[3]]),Color("edac43"))
	var rim=shape.duplicate()
	rim.append(tip)
	c.draw_polyline(rim,INK,sw*1.25,true)
	c.draw_line(tip-d*(sw*1.6),waist,Color("fff2bc"),.79*sw,true)
