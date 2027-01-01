extends RefCounted
## Extra HD symbols. The source of truth for all actions, ranges and previews
## is the native order list. These drawings never advance, append or sort it.
const Art=preload("res://hd/bank.gd")
const Tile=preload("res://md_battle_tiles.gd")
const Ships=preload("res://hd/flotilla.gd")
const INK=Color("192336")
const MID=Color("704023")
const YELLOW=Color("fcd569")
const PAGE=Color("ffefb9")
const SILK=Color("fff6db")
const EAST=Color("074566")
const RED=Color("8c2122")
const BLADE=Color("ff9b61")
const SKY=Color("a5efea")

static func enabled()->bool:
	return Art.on and Art.paint_battle and Art.tactics_ink>0

static func _stroke(c:CanvasItem,line:PackedVector2Array,col:Color,r:float,shadow:float=1.0):
	c.draw_polyline(line,Color(INK,shadow),r+1.95,true)
	c.draw_polyline(line,col,r,true)

static func _token(c:CanvasItem,p:Vector2,r:float,inner:Color,rim:Color):
	c.draw_circle(p,r+1.,INK,true,-1,true)
	c.draw_circle(p,r,rim,true,-1,true)
	c.draw_circle(p,maxf(.5,r-maxf(.9,r*.14)),inner,true,-1,true)

static func _rhombus(c:CanvasItem,p:Vector2,r:float,col:Color,ring:bool=false):
	var vertices=PackedVector2Array([p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r])
	c.draw_colored_polygon(vertices,col)
	vertices.append(vertices[0])
	c.draw_polyline(vertices,Color(INK,.86),1.25,true)
	if ring:c.draw_circle(p,r*.37,EAST,true,-1,true)

static func stamp(c:Control,p:Vector2,u:float,code:int)->bool:
	if not enabled():return false
	var ring=Art.tactics_ink==2
	var pen=clampf(u*.032,1.14,2.45)
	if code==Tile.REACH or code==Tile.NEXT:
		var near=code==Tile.NEXT
		if ring:
			var r=u*(.246 if near else .196)
			c.draw_circle(p,r,Color("37283077" if near else "133c6a80"),true,-1,true)
			c.draw_arc(p,r,-PI,PI,28,Color(INK,.64),pen+1.5,true)
			c.draw_arc(p,r,-PI,PI,28,Color(BLADE,.94) if near else Color(SKY,.60),pen,true)
			if near:_rhombus(c,p,r*.39,PAGE,false)
			else:c.draw_circle(p,pen,YELLOW,true,-1,true)
		elif near:
			# Points available on the next leg have gold corners. Outer
			# destinations stay small so a course can be read in heavy traffic.
			for d in [Vector2(-1.,-1.),Vector2(1.,-1.),Vector2(1.,1.),Vector2(-1.,1.)]:
				var v=p+d*u*.217
				var trail=PackedVector2Array([v-Vector2(d.x,0)*u*.104,v,v-Vector2(0,d.y)*u*.104])
				_stroke(c,trail,YELLOW,pen,.84)
			_rhombus(c,p,u*.094,BLADE)
		else:
			_rhombus(c,p,clampf(.119*u,4.,7.5),Color(PAGE,.99),false)
	elif code==Tile.BOARD or code==Tile.FIRE:
		_aim(c,p,u,code==Tile.BOARD)
	elif code==Tile.SELECTED:
		for d in [Vector2(-1.,-1.),Vector2(1.,-1.),Vector2(1.,1.),Vector2(-1.,1.)]:
			var v=p+d*u*.457
			var a=Vector2(d.x,0)*u
			var b=Vector2(0,d.y)*u
			var shape=PackedVector2Array([v-a*.218,v-a*.048,v-b*.048,v-b*.218])
			_stroke(c,shape,PAGE,pen*1.58)
	elif code>=Tile.ARROW and code<Tile.SELECTED:
		var d=Vector2.UP.rotated(deg_to_rad(Ships.FACES[code-Tile.ARROW]))
		var side=d.orthogonal()*u
		var forward=d*u
		if ring:
			c.draw_line(p-forward*.364,p+forward*.162,INK,pen*3.,true)
			c.draw_line(p-forward*.364,p+forward*.162,PAGE,pen*1.66,true)
			_stroke(c,PackedVector2Array([p-forward*.069-side*.173,p+forward*.165,p-forward*.069+side*.173]),YELLOW,pen*1.8)
		else:
			var arrow=PackedVector2Array([p+forward*.251,p-forward*.164+side*.16,p-forward*.071,p-forward*.164-side*.16])
			c.draw_colored_polygon(arrow,YELLOW)
			c.draw_colored_polygon(PackedVector2Array([arrow[0],arrow[1],arrow[2]]),SILK)
			arrow.append(arrow[0])
			c.draw_polyline(arrow,INK,pen,true)
	else:return false
	return true

static func _aim(c:CanvasItem,p:Vector2,u:float,board:bool):
	var q=p+Vector2(.305,-.29)*u
	var r=clampf(.21*u,7.,15.)
	var pen=clampf(u*.029,1.12,2.24)
	var hue=YELLOW if board else SKY
	# A coloured waterline stays wholly below the command medallion.
	_stroke(c,PackedVector2Array([p+Vector2(-.36,.298)*u,p+Vector2(-.238,.408)*u,p+Vector2(.238,.408)*u,p+Vector2(.36,.298)*u]),hue,pen*1.19)
	_token(c,q,r,RED if board else EAST,hue)
	if board:
		for side in [-1.,1.]:
			var axis=Vector2(side*.476,-.55)*r
			c.draw_line(q-axis,q+axis,SILK,pen*1.19,true)
			var hand=q-axis*.536
			c.draw_line(hand-axis.orthogonal()*.378,hand+axis.orthogonal()*.378,YELLOW,pen,true)
	else:
		c.draw_arc(q,r*.52,0.,TAU,24,SILK,maxf(.9,pen*.78),true)
		for axis in [Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2.UP]:
			c.draw_line(q+axis*r*.339,q+axis*r*.744,SILK,pen,true)
		c.draw_circle(q,pen*.56,YELLOW,true,-1,true)


const Pen=preload("res://hd/battle.gd")

static func pennant(map:Control,at:Vector2,u:float,n:int,friendly:bool)->bool:
	if not enabled() or n<1 or n>10:return false
	var p=(at+Vector2(-.31,-.302)*u).round()
	var r=clampf(.186*u,6.75,13.)
	var field=EAST if friendly else RED
	var rim=PAGE if n==1 else (SKY if friendly else BLADE)
	if Art.tactics_ink==2:
		_token(map,p,r,field,rim)
	else:
		var vertices=PackedVector2Array([p+Vector2(-.88,-.895)*r,p+Vector2(.88,-.895)*r,p+Vector2(.88,.605)*r,p+Vector2(0,1.11)*r,p+Vector2(-.88,.605)*r])
		map.draw_colored_polygon(vertices,field)
		vertices.append(vertices[0])
		_stroke(map,vertices,rim,1.05)
	if n==1:
		# The + belongs to the flagship. Escorts run from 1 to 9.
		for axis in [Vector2.UP,Vector2.LEFT]:
			map.draw_line(p-axis*r*.529,p+axis*r*.529,YELLOW,r*.30,true)
		map.draw_circle(p,r*.197,SILK,true,-1,true)
	else:
		Pen.digits(map,p,r*1.096,str(n-1),SILK,field)
	return true

static func hint(chart)->String:
	if not enabled() or not chart._classic_chart() or not chart._state.fleet_mode:return ""
	var at:Vector2i=chart._cursor_cell
	var action:Dictionary=chart._cursor_orders.get(at,{})
	if action.has("path") or chart._deciding_plot() or chart._state.get("choose_heading",false):return ""
	var recipient=-1
	for i in chart._state.enemy_fleet.size():
		var rival:Dictionary=chart._state.enemy_fleet[i]
		if rival.cell==at and chart._draws_as_ship(rival):
			recipient=i
			break
	if recipient<0:return ""
	var ship:Dictionary=chart._state.enemy_fleet[recipient]
	var info="耐久%d　船员%d　火炮%d"%[ship.hull,ship.crew,ship.guns]
	var id=str(action.get("id","")).get_slice("_",0)
	var unit="敌旗舰" if recipient==0 else "敌%d号舰"%recipient
	var heading=unit+chart.quoted_ship(ship,recipient)
	if id in ["board","fire","challenge"]:
		var verb={"board":"接舷","fire":"炮击","challenge":"单挑"}[id]
		if not chart._manual_legs.is_empty():verb="原地"+verb
		return verb+"　"+heading+"\n"+info
	if id!="" or chart._aiming:return ""
	var own:Dictionary=chart._active_ship()
	var distance=chart.Battle.Tactics.distance(own.cell,at)
	var gap="%d格"%distance
	var why:String=chart._firing_note(ship)
	if not why.is_empty():return unit+"　"+gap+"　"+why.left(8)+"\n"+info
	if chart._state.get("battlefield",{}).get("spent",[]).has(chart._state.active_ship):
		why="本舰已行动"
	elif distance==1:
		why=str(chart._state.get("boarding_blocked","此刻无法接舷"))
	elif own.guns==0:why="本舰未装炮"
	elif own.ammo==0:why="弹药已尽"
	elif chart._battle!=null and distance>chart._battle._fire_range(own):why="炮程不足"
	elif chart._state.get("pursuit_helm",false):why="请侧舷对敌"
	else:why="无法攻击"
	return unit+"　"+gap+"　"+why.left(8)+"\n"+info
