extends Node2D
## A world-space wake. Water moves slowly away from the centre of each
## recorded wake section even after the ship drops anchor. The chronological
## spine has continuous tangents, so corners don't throw the wake sideways.
const MIST=preload("res://hd/keelwater.gdshader")
const LIMIT=3.14
var data=ShaderMaterial.new()
var samples:Array=[]
var pivot=Vector2.ZERO
var heading=Vector2.UP
var prev=Vector2.INF
var tape=0.
var speed=0.
var time=0.
var gap=0.
var force=.0
var used=0
var size_ratio=1.
var lighter=false
var medium=Vector2.ONE
# The MD-style chart steps only on tile boundaries. The logical hull still
# moves in fractions of a tile. Do not derive rowing or bow foam from camera
# velocity: an upwind square-rigger can cross a single tile in two seconds.
var last_hull:=Vector2.INF
var hull_gap:=0.0
var hull_rate:=0.0
var row_weight:=0.0
var moving:=false
var coast_cursor:=Vector2.INF
var last_motion_time:=-1.0
var last_sample:=false

func drive(hull:Vector2,wet:Vector2,pressed:bool,step:float,t:float) -> void:
	if step<=0. or not hull.is_finite() or not wet.is_finite():return
	if not last_hull.is_finite() or not coast_cursor.is_finite() or t<last_motion_time or diff(hull,last_hull).length_squared()>7.84 or diff(wet,coast_cursor).length_squared()>9.:
		clear_path()
		last_hull=hull
		coast_cursor=wet
		prev=wet
		time=t
		last_motion_time=t
		return
	last_motion_time=t
	hull_gap+=step
	var advance:=diff(hull,last_hull)
	var distance:=advance.length()
	last_hull=hull
	# The voyage clock normally produces one pulse every eight 60 Hz ticks.
	# Some ticks span a chart service or a more expensive fleet update.
	if not pressed:
		hull_rate=0.
		hull_gap=0.
		moving=false
	elif distance>.0001:
		var value:=clampf(distance/maxf(1./120.,hull_gap),.12,9.)
		var mixin:=1. if not moving else clampf(1.-exp(-hull_gap*7.4),.13,.84)
		hull_rate=lerpf(hull_rate,value,mixin)
		moving=true
		hull_gap=0.
	elif hull_gap>.32:
		hull_rate*=exp(-step*14.)
		if hull_gap>.55 or hull_rate<.028:
			hull_rate=0.
			moving=false
	row_weight=move_toward(row_weight,1. if moving else 0.,step*(6.5 if moving else 7.5))
	# The keel stays precisely at the chart's graphic anchor. Only the path
	# behind it is interpolated. At a berth do not create fresh foam for a
	# camera that is still finishing its last eight-pixel scroll.
	var remainder:=diff(wet,coast_cursor)
	if not pressed:
		coast_cursor=prev if prev.is_finite() else wet
	elif remainder.length_squared()>.0000001:
		var alpha:=1.-exp(-step*18.)
		coast_cursor+=remainder*alpha
		coast_cursor.x=fposmod(coast_cursor.x,2160.)
	else:coast_cursor=wet
	trace(coast_cursor,step,t,hull_rate)
	last_sample=true

func setup(dots):
	material=data
	data.shader=MIST
	data.set_shader_parameter("drops",dots)
	name="Keelwater"
func clear_path():
	samples.clear()
	prev=Vector2.INF
	tape=0.
	speed=0.
	gap=0.
	hull_gap=0.
	hull_rate=0.
	last_hull=Vector2.INF
	coast_cursor=Vector2.INF
	last_motion_time=-1.
	last_sample=false
	moving=false
	row_weight=0.
	used=0
	queue_redraw()
func diff(a:Vector2,b:Vector2)->Vector2:
	var p=a-b
	p.x=wrapf(p.x,-1080.,1080.)
	return p
func trace(p:Vector2,step:float,t:float,observed:=-1.):
	time=t
	if not prev.is_finite() or time<0. or (not samples.is_empty() and samples[0].t>time):
		clear_path()
		prev=p
		return
	var ds=diff(p,prev)
	var span=ds.length()
	if span>2.8:
		clear_path()
		prev=p
		return
	gap+=step
	if observed>=0.:speed=observed
	if span>.0001:
		heading=ds/span
		if observed<0.:speed=lerpf(speed,clampf(span/maxf(.001,gap),.5,9.),clampf(1.-exp(-gap*15.),.12,.56))
		var weight=clampf(.35+.18*speed,.38,1.) if observed<0. else lerpf(.47,1.,smoothstep(.06,4.58,speed))
		if samples.is_empty() or gap>.46:
			samples.push_front({"p":prev,"t":time-step,"d":heading,"s":tape,"w":weight,"start":true})
		tape+=span
		if samples[0].start or tape-samples[0].s>=.112:
			samples.push_front({"p":p,"t":time,"d":heading,"s":tape,"w":weight,"start":false})
		gap=0.
	elif observed<0. and gap>.095:speed=move_toward(speed,0.,step*5.67)
	while samples.size()>164 or (not samples.is_empty() and time-samples.back().t>=LIMIT):samples.pop_back()
	prev=p
func prepare(center:Vector2,cell:Vector2,v:Rect2,course:Vector2,scale0:float,wind:Vector2,sun:Color,style:int,weather:int,soft_edge:bool=false):
	lighter=soft_edge and weather!=2
	data.set_shader_parameter("lighter",lighter)
	pivot=center
	medium=cell
	size_ratio=scale0
	if not course.is_zero_approx():heading=course.normalized()
	data.set_shader_parameter("datum",v.position)
	data.set_shader_parameter("step_units",Vector2.ONE/cell)
	data.set_shader_parameter("seconds",time)
	data.set_shader_parameter("wind_to",wind)
	data.set_shader_parameter("tint",Vector3(sun.r,sun.g,sun.b))
	data.set_shader_parameter("surf",(.67 if weather==1 else 1. if weather==2 else .949)*(.879 if style==0 else 1.))
	data.set_shader_parameter("tone",.74 if style==2 else .11)
	queue_redraw()
func _draw():
	used=0
	if samples.size()<2 or not prev.is_finite():return
	var pts=PackedVector2Array()
	var uvs=PackedVector2Array()
	var colors=PackedColorArray()
	var indices=PackedInt32Array()
	var length=samples.size()
	var prior=Vector2.ZERO
	var prevnormal=Vector2.ZERO
	# Average in the tangent direction on each separate path. The
	# window expands behind the stern, rounding the banks of a tight turn.
	# Measure distance before wrapping or summing near the date line.
	var spine=PackedVector2Array()
	var turns=PackedVector2Array()
	for j in length:
		spine.append(diff(samples[j].p,prev))
	var first=0
	var last=0
	for j in length:
		var one:Dictionary=samples[j]
		if j>last:first=j
		if last<=j:
			last=j
			while last+1<length and not samples[last].start:last+=1
		var delta_s=minf(tape-one.s,one.s-samples[last].s)
		var radius=clampi(1+int(delta_s*5.9),1,14)
		var reach=mini(int(radius),mini(j-first,last-j))
		var avg=spine[j]
		var weight=1.
		for k in range(1,reach+1):
			var w=1.-.64*float(k-1)/float(reach)
			avg+=w*(spine[j-k]+spine[j+k])
			weight+=2.*w
		turns.append(avg/weight)
	first=0
	last=0
	for j in length:
		var one:Dictionary=samples[j]
		var age=clampf((time-one.t)/LIMIT,0.,1.)
		var run=tape-one.s
		if j>last:first=j
		if last<=j:
			last=j
			while last+1<length and not samples[last].start:last+=1
		var rel=turns[j]
		# Centre the wake approximately a quarter of a ship length aft.
		# Smooth a bend using the chord across adjacent positions.
		var a=maxi(first,j-5)
		var b=mini(last,j+5)
		var along=(turns[a]-turns[b]).normalized()
		if along.is_zero_approx():along=one.d
		var aft=.26*size_ratio
		var track=rel-along*aft
		var normal=along.orthogonal()
		var windage=.011*sin(6.91*one.s+time*.74)
		var width=.52*size_ratio+minf(run,.34*run+.09)*.162+.873*sqrt(age)+windage
		width=clampf(width,.454,2.219)
		if lighter:width*=lerpf(.861,.576,smoothstep(.0,.44,age))
		# Keep the two banks from swapping sides on a reversal, and don't
		# connect separated strokes when the captain stops and restarts.
		var next=true
		if j!=0 and (samples[j-1].start or prevnormal.dot(normal)<.29 or (track-prior).length()>.82):next=false
		if j+1==length:age=maxf(age,.958)
		var factor=one.w*(1.-smoothstep(.0,.1,maxf(0.,age-.9)))
		var tint=Color(age,factor,clampf(run/18.,0.,1.))
		var n=pts.size()
		for sign0 in [-1.,1.]:
			pts.append(pivot+medium*(track+normal*width*sign0))
			uvs.append(Vector2(.5+.5*sign0,one.s))
			colors.append(tint)
		if n>=2 and next:
			indices.append_array(PackedInt32Array([n-2,n-1,n,n,n-1,n+1]))
		prevnormal=normal
		prior=track
		used+=1
	if not indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),indices,pts,colors,uvs)
