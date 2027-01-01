extends RefCounted
## Top-left cell of a 30×14 MD chart window. Keep the central 16×8 cells
## clear for ships. The mainland must be on the same side as in free sailing.
const ORIGIN={
	0:Vector2i(97,351),44:Vector2i(1801,491),82:Vector2i(607,554),
	85:Vector2i(597,527),86:Vector2i(793,596),92:Vector2i(604,545),
	94:Vector2i(879,461),98:Vector2i(977,364),99:Vector2i(936,405),
	50:Vector2i(1834,537),130:Vector2i(899,438),131:Vector2i(949,376),
	135:Vector2i(905,425),136:Vector2i(901,400)
}
const Terrain=preload("res://lisbon_terrain.gd")
const Hull=preload("res://data/lisbon_ship.png")
var chart:=Terrain.new()
var port:int
var channel:RefCounted
var malacca:=false
var lantern_run:=false
var signalling:=false
var courier:=false
var signal_time:=0.0
var black_flag:=false:
	set(value):
		if value!=black_flag:signal_time=0.0
		black_flag=value
var drift:=false
var rescue_step:=0
var use_pail:=false
var pursuit:=""
var returning:=false
var ocean:Vector2i
var reading_chart:=false
var canoe:=false
var guide_phase:=0
var storm:=false
var boats:Array[Dictionary]=[]
var course:=""
var age:=0.0

func setup(scene:Dictionary,key:String)->Texture2D:
	port=int(scene.get("port",99))
	reading_chart=key.begins_with("chart_")
	if reading_chart:
		age=0
		port=int(key.trim_prefix("chart_"))
	storm=key in ["rain","squall"]
	canoe=port==50 and key=="rain"
	guide_phase=0
	boats.clear()
	course=""
	channel=preload("res://east_channel.gd").new() if key=="channel" else null
	drift=scene.get("field","")=="drift"
	pursuit=scene.get("pursuit","")
	returning=scene.get("returning",false)
	ocean=ORIGIN.get(port,ORIGIN[99])
	lantern_run=key=="sea" and scene.get("voyage_key","")=="ming10" and scene.get("approach",false)
	signalling=lantern_run
	black_flag=false
	courier=key=="sea" and scene.get("voyage_key","")=="ming10" and not scene.get("approach",false)
	malacca=scene.get("voyage_key","")=="urano10" and key=="sea"
	if malacca:ocean=Vector2i(678,572)
	if channel:ocean=Vector2i(56,337)
	if drift:ocean=Vector2i(1817,511)
	if not pursuit.is_empty():
		ocean={"wake":Vector2i(920,439),"bounty":Vector2i(678,572),"witness":Vector2i(50,552)}[pursuit]
	return chart.chunk_texture(Vector2i(Vector2(ocean)/Terrain.CHUNK_CELLS))

func direct(cue:String)->void:
	if lantern_run and cue!="追":signalling=false
	if reading_chart:return
	if malacca:
		if course!=cue:age=0.
		course=cue
		return
	if channel:
		channel.direct(cue)
		return
	if not pursuit.is_empty():
		_pursuit_move(cue)
		return
	if not canoe and not drift and course==cue and not boats.is_empty():return
	var points:=[Vector2(329,236),Vector2(574,179)]
	if boats.is_empty():
		for pos in points:
			boats.append({"pos":pos,"heading":2})
	match cue:
		"追": points=[Vector2(465,196),Vector2(676,180)]
		"救": points=[Vector2(463,230),Vector2(538,214)]
		"迎": points=[Vector2(420,184),Vector2(546,198)]
		"布": points=[Vector2(370,153),Vector2(394,290)]
		"散": points=[Vector2(286,153),Vector2(671,293)]
		_:
			if not course.is_empty():return
	if drift:
		var approaching:=minf(1.0,rescue_step/4.0)
		var vessel:=Vector2(350,197).lerp(Vector2(440,221),approaching)
		if rescue_step>=5 and not use_pail:vessel=Vector2(465,196)
		points.assign([vessel,Vector2(569-6*minf(5,rescue_step),210)])
	if canoe:
		# Both craft head into the bay. The guide starts to port and
		# gives the paddle signal off the bow, then comes alongside.
		if course.is_empty():
			boats[0].pos=Vector2(294,208)
			boats[1].pos=Vector2(340,305)
		# Advance along the same arc; an anxious line from a crewmate
		# must not send the vessels back to their first marks.
		guide_phase+=1
		var f:=minf(1.0,guide_phase/13.0)
		var lead:=Vector2(294+322*f,208-60*sin(f*PI)+12*f)
		var follow:=Vector2(340+202*f,305-86*f)
		points.assign([lead,follow])
	course=cue
	age=0
	for i in boats.size():
		var a:=boats[i]
		a.start=a.pos
		a.end=points[i]
		var dir:Vector2=a.end-a.pos
		if dir.length()>0:a.heading=posmod(roundi(atan2(dir.x,-dir.y)/(PI/4.0)),8)
		a.duration=maxf(1.5 if canoe else .25,dir.length()/100.0)

# Screen order is always the siblings, the pursuer and (in the Atlantic)
# Otto. Keep sail sizes identical. His light crosses behind their stern.
func _pursuit_move(cue:String)->void:
	if course==cue:return
	var ally:=pursuit=="witness"
	var marks:={
		"追":[Vector2(425,228),Vector2(690,198),Vector2(856,68)],
		"迎":[Vector2(395,224),Vector2(565,223),Vector2(763,91)],
		"布":[Vector2(404,262),Vector2(512,154),Vector2(770,75)],
		"救":[Vector2(410,239),Vector2(510,219),Vector2(695,147)],
		"援":[Vector2(391,243),Vector2(640,213),Vector2(515,126)],
		"递":[Vector2(392,255),Vector2(762,214),Vector2(467,189)],
		"拦":[Vector2(334,238),Vector2(711,203),Vector2(596,211)],
		"散":[Vector2(204,210),Vector2(826,171),Vector2(625,162)]
	}
	var points:Array=marks[cue]
	if not ally:
		points[2]=points[1]+Vector2(-49 if cue=="散" else 48,102)
	elif not returning:
		points.append(Vector2(71,238) if cue in ["散","拦"] else Vector2(149,173))
	if boats.is_empty():
		for i in points.size():
			var start:Vector2=points[i]+Vector2(68 if i==0 else 98,12)
			if returning and i==1 and pursuit=="witness":start=Vector2(846,207)
			boats.append({"pos":start,"heading":6})
	course=cue
	age=0
	for i in boats.size():
		var a:=boats[i]
		a.start=a.pos
		a.end=points[i]
		var delta:Vector2=a.end-a.start
		a.heading=posmod(roundi(atan2(delta.x,-delta.y)/(PI/4.0)),8)
		a.duration=maxf(.55,delta.length()/136.0)


func tick(delta:float)->void:
	age+=delta
	if black_flag:signal_time+=delta
	if channel:channel.tick(delta)
	for a in boats:
		a.pos=a.start.lerp(a.end,minf(1,age/a.duration))

func draw(canvas:Control,seconds:float,underpainted:bool=false)->void:
	if reading_chart:
		_plate(canvas)
		return
	var frame:=int(seconds*3)%2
	var visible:=Rect2(Vector2(ocean),Vector2(30,14))
	var chunk:=Vector2i(visible.position/Terrain.CHUNK_CELLS)
	var tint:=Color("#7278a6") if lantern_run or pursuit=="wake" else (Color("#9ca7d8") if storm else Color.WHITE)
	if not underpainted:
		for y in 2:
			for x in 3:
				var cell:=chunk+Vector2i(x,y)
				var bounds:=Rect2(Vector2(cell*Terrain.CHUNK_CELLS),Vector2.ONE*Terrain.CHUNK_CELLS)
				var part:=visible.intersection(bounds)
				if not part.has_area():continue
				canvas.draw_texture_rect_region(chart.chunk_texture(cell),
					Rect2((part.position-visible.position)*32,part.size*32),
					Rect2((part.position-bounds.position)*Terrain.TILE_PX,part.size*Terrain.TILE_PX),tint)
	if malacca:
		_harbour(canvas,seconds)
		return
	if channel:
		channel.draw(canvas,seconds)
		return
	for i in boats.size():
		var a:Dictionary=boats[i]
		if lantern_run and i==1:
			_lantern_skiff(canvas,a.pos,seconds)
			continue
		if drift and i==1:
			_drift(canvas,seconds)
			continue
		if canoe and i==0:
			_guide(canvas,a.pos,seconds)
			continue
		canvas.draw_texture_rect_region(Hull,Rect2(a.pos.round()-Vector2(32,32),Vector2(64,64)),Rect2(a.heading*16,16*frame,16,16),tint)
		if black_flag and not courier:_pennant(canvas,a.pos,frame,1.0)
		if pursuit=="wake" and (i==1 or course!="散"):
			canvas.draw_rect(Rect2(a.pos.round()+Vector2(12,2),Vector2(8,8)),Color("#a13825"))
			canvas.draw_rect(Rect2(a.pos.round()+Vector2(14,4),Vector2(4,4)),Color("#ffdc83"))
		if pursuit=="witness" and i==2:
			var flag:Vector2=a.pos.round()+Vector2(-6,-34)
			canvas.draw_rect(Rect2(flag,Vector2(18,12)),Color("#f8edcd"))
			canvas.draw_rect(Rect2(flag+Vector2(7,0),Vector2(4,12)),Color("#ba3021"))
			canvas.draw_rect(Rect2(flag+Vector2(0,4),Vector2(18,4)),Color("#ba3021"))

	# The courier is astern of the rescued boats, never one of them.
	if courier:
		var leaving:=black_flag and course in ["救","散"]
		var slip:=smoothstep(0.,1.5,age) if leaving else 0.
		var point:=Vector2(741+291*slip,119+roundf(2*sin(seconds*2.)))
		_ship(canvas,point,2,seconds,48,Color.WHITE,1.,false)
		if black_flag and slip<.9:_pennant(canvas,point,frame,smoothstep(.0,.44,signal_time))
	elif black_flag:
		for i in 2:
			var point:=Vector2(392+148*i,315-14*i).lerp(Vector2(532+178*i,289+26*i),smoothstep(.0,3.0,signal_time))
			_ship(canvas,point,2,seconds+i*.31,56,Color.WHITE,1.,false)
			_pennant(canvas,point,(frame+i)%2,1.0)

func _pennant(canvas:Control,at:Vector2,frame:int,rise:float)->void:
	var mast:=at.round()+Vector2(0,-46)
	canvas.draw_rect(Rect2(mast,Vector2(2,29)),Color("#513327"))
	for band in 6:
		var flap:=2 if band>=3 and frame==1 else 0
		var top:=mast+Vector2(2+4*band,roundf(18*(1.0-rise))-flap)
		canvas.draw_rect(Rect2(top,Vector2(4,14 if band<4 else 10)),Color("#130f20"))
		canvas.draw_rect(Rect2(top+Vector2(0,2),Vector2(4,2)),Color("#3e3249"))

# A dugout at chart scale. The dark hull and bright gunwale are drawn
# as integer cells like the map tiles. Never put a port sprite on this map.
const SKIFF=[
	"......##......",
	"......ss......",
	".....#r#......",
	".....#ro#.....",
	"##...#ro....##",
	".#gggggggggg#.",
	"..#bbbbbbbo#..",
	"...########...",
	"..ww.wwww.ww.."]
const PAINT={"#":Color("#241522"),"s":Color("#e49a49"),"r":Color("#b72f24"),
	"o":Color("#fbd991"),"g":Color("#ffbf69"),"b":Color("#914824"),"w":Color("#86bcdb")}
const CAPSIZED:=[
	".....######.....",
	"...##oooooo##...",
	"..#oggggggggg#..",
	".#gbbbbbbbbbbg#.",
	"##brrbbbbbbrrb##",
	"w#####ww#####ww.",
	"..www....ww...ww"]
const BROTHERS:=[
	"..##..",
	".####.",
	".#os#.",
	"..ss..",
	"sooos.",
	".www.."]
const PAIL:=[".###.","#ogo#","#bbb#","#ogo#",".###."]
const OAR:=["........###..","###ggrrggrro#",".........###."]

# This is a wide sea shot, separate from the ten active combat slots.
func _harbour(canvas:Control,seconds:float)->void:
	var sail:=smoothstep(.0,1.05,age) if course=="袭" else 0.
	for squad in 3:
		var side:=squad-1
		# Miram sees the western signal first. Keep the flagship's colors aloft.
		var delay:=.0 if side<0 else .65
		var fallen:=1.0 if course=="袭" else smoothstep(delay,delay+.49,age) if course=="停" else 0.
		for i in 10:
			var row:=i/5
			var x:=480+side*301+(i%5-2)*52+(row-1)*side*13
			var y:=70+row*81+absi(side)*74+absi(i%5-2)*7
			var flag:bool=side==0 and i==7
			_ship(canvas,Vector2(x,y),4-side,seconds+i*.4+squad,64 if flag else 48,Color("#ffc852"),0. if side==0 else fallen,flag)
	for i in 3:
		var x:float=480+(i-1)*(99-24*sail)
		var y:float=335+absi(i-1)*49-107*sail
		_ship(canvas,Vector2(x,y),0,seconds+i*.28,64,Color("#5dd6ff"),0.,false)

func _ship(canvas:Control,pos:Vector2,heading:int,time:float,px:int,dye:Color,lower:float,chief:bool)->void:
	var p:=(pos+Vector2(0,roundf(2.*sin(time*2.)))).round()
	canvas.draw_texture_rect_region(Hull,Rect2(p-Vector2.ONE*px*.5,Vector2.ONE*px),Rect2(heading*16,16*(int(time*3)%2),16,16))
	if lower>=1.:return
	var a:=p+Vector2(0,-px*.5-11+roundf(lower*16))
	var flap:=2 if sin(time*5.)>0 else 0
	canvas.draw_rect(Rect2(a,Vector2(2,12)),Color("#502c1a"))
	canvas.draw_rect(Rect2(a+Vector2(2,0),Vector2(10,6)),dye)
	canvas.draw_rect(Rect2(a+Vector2(12,flap),Vector2(4,4)),dye)
	if chief:
		canvas.draw_rect(Rect2(a+Vector2(2,6),Vector2(10,6)),Color("#96371d"))
		canvas.draw_rect(Rect2(a+Vector2(4,2),Vector2(5,5)),Color("#291b18"))

func _stamp(canvas:Control,rows:Array,at:Vector2,scale_px:int)->void:
	var p:=at.round()
	for y in rows.size():
		for x in rows[y].length():
			var c:String=rows[y][x]
			if c!=".":canvas.draw_rect(Rect2(p+Vector2(x,y)*scale_px,Vector2.ONE*scale_px),PAINT[c])

# The dinghy floats free throughout. Draw both brothers at chart scale,
# hauling them alongside only after either rescue is chosen.
func _drift(canvas:Control,seconds:float)->void:
	var t:=1.0 if rescue_step>=7 else clampf(age/1.25,0,1)
	var bob:=roundf(2.0*sin(seconds*4))
	var keel:Vector2=boats[1].pos.round()+Vector2(-22,bob)
	var rail:Vector2=boats[0].pos.round()+Vector2(24,16)
	_stamp(canvas,CAPSIZED,keel,3)
	_stamp(canvas,OAR,keel+Vector2(48,27-bob*2),3)
	var boys:=keel+Vector2(1,19)
	if rescue_step>=6:boys=boys.lerp(rail,t)
	if rescue_step>=5 and (rescue_step<6 or t<1):
		var landing:=boys+Vector2(-5,3)
		var tip:=rail.lerp(landing,1.0 if rescue_step>=6 else clampf(age/.7,0,1))
		var dist:=ceili(rail.distance_to(tip)/2.0)
		for i in dist:
			var u:=float(i)/dist
			var p:=rail.lerp(tip,u)+Vector2(0,sin(u*PI)*(8+bob))
			canvas.draw_rect(Rect2(p.round(),Vector2(3,2)),PAINT["o"])
		if use_pail:_stamp(canvas,PAIL,tip-Vector2(5,5),2)
	if rescue_step<6 or t<.87:
		_stamp(canvas,BROTHERS,boys,2)
		_stamp(canvas,BROTHERS,boys+Vector2(16,1-bob),2)
	if rescue_step>=5 and not use_pail:
		for row in 3:
			var wave:=rail+Vector2(12+row*12+roundf(4*sin(seconds*3)), -59+row*7)
			for j in 6:
				canvas.draw_rect(Rect2(wave+Vector2(3*j,roundf(2*sin(j+seconds*4))),Vector2(3,3)),PAINT["w"])

# The agreed long-short signal is sent twice, only on first sighting.
func lamp_lit(t:float)->bool:
	if not signalling or t<0.0 or t>=2.4:return false
	var beat:=fmod(t,1.2)
	return beat<.55 or (beat>=.73 and beat<.93)

func _lantern_skiff(canvas:Control,point:Vector2,seconds:float)->void:
	var p:=_skiff(canvas,point,seconds)
	var c:=p+Vector2(12,5)
	canvas.draw_rect(Rect2(c-Vector2(2,2),Vector2(4,10)),PAINT["#"])
	canvas.draw_rect(Rect2(c-Vector2(5,4),Vector2(10,9)),PAINT["#"])
	if lamp_lit(age):
		canvas.draw_circle(c,15,Color("#ffb44a44"))
		canvas.draw_rect(Rect2(c-Vector2(4,3),Vector2(8,7)),Color("#ffac2c"))
		canvas.draw_rect(Rect2(c-Vector2(2,2),Vector2(4,5)),Color("#ffffd1"))
		for i in 3:
			canvas.draw_rect(Rect2(c+Vector2(i-3,26+4*i),Vector2(8-2*i,2)),Color("#ffdb8cb0"))

func _skiff(canvas:Control,point:Vector2,seconds:float)->Vector2:
	var p:Vector2=point.round()+Vector2(-21,-17+roundf(sin(seconds*4.0)*1.5))
	for row in SKIFF.size():
		for x in 14:
			var c:String=SKIFF[row][x]
			if c!=".":canvas.draw_rect(Rect2(p+Vector2(x,row)*3,Vector2(3,3)),PAINT[c])
	return p

func _guide(canvas:Control,point:Vector2,seconds:float)->void:
	var p:=_skiff(canvas,point,seconds)
	var beat:=fmod(seconds,3.0)
	var tip:=Vector2(4,-4)
	if beat<1.9:
		tip=Vector2(2+roundf(2*sin(beat*TAU)),4)
	var grip:=p+Vector2(22,13)
	for i in range(-2,6):
		var q:=grip+(tip*i).round()
		canvas.draw_rect(Rect2(q,Vector2(4,4)),Color("#492424"))
		canvas.draw_rect(Rect2(q,Vector2(3,3)),Color("#ffe7a2"))
	if beat>=1.9:
		canvas.draw_rect(Rect2(p+Vector2(37,-8),Vector2(8,5)),Color("#ffdc92"))
	else:
		canvas.draw_rect(Rect2(grip+tip*5+Vector2(1,3),Vector2(7,2)),Color("#dcffff"))

func weather(canvas:Control,seconds:float)->void:
	if not storm:return
	# Fine rain in the palette of the present shot, independent of reading speed.
	for i in 96:
		var p:=Vector2(6+posmod(i*349-int(seconds*91),948),posmod(i*167+int(seconds*312),430))
		canvas.draw_line(p,p+Vector2(-2,6),Color(.73,.85,1,.35),1)

# A closeup of the copy on the chart table. Use the actual coastline
# in the indexed sea tiles, without granting map discovery to the player.
const Paper=preload("res://interior_ui/scripts/md_parchment.gd")
const INK=Color("#623522")
const RED=Color("#9b321f")
var chart_paper:StyleBox
func _plate(canvas:Control)->void:
	var paper:StyleBox=Paper.paper()
	if preload("res://hd/bank.gd").on:
		if not chart_paper:
			var sheet=preload("res://hd/artbook.gd").sample("frame/skin")
			if sheet:chart_paper=preload("res://hd/paper.gd").new().adapt(Paper.paper(),sheet)
		if chart_paper:paper=chart_paper
	canvas.draw_style_box(paper,Rect2(121,12,718,416))
	var mark:=Vector2(497,216)
	var town:=Vector2i(628,552) if port==92 else Vector2i(1848,542)
	var start:=town-Vector2i(44,17)
	var origin:=Vector2(168,58)
	var dash:=Color("#a1643263")
	for y in 34:
		for x in 62:
			var point:=origin+Vector2(x,y)*10
			var cell:=start+Vector2i(x,y)
			if chart.raw_water(cell):
				if (x*53+y*139)%61==0:
					canvas.draw_line(point,point+Vector2(7,0),Color("#39727285"),2)
					canvas.draw_line(point+Vector2(5,4),point+Vector2(11,4),Color("#39727285"),2)
				continue
			canvas.draw_rect(Rect2(point,Vector2(10,10)),Color("#b7854260"))
			for dir in [Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN]:
				if not chart.raw_water(cell+dir):continue
				var p:=point+Vector2(5,5)+Vector2(dir)*5
				var edge:=Vector2(dir.y,dir.x)*5
				canvas.draw_line(p-edge,p+edge,INK,2)
				p+=Vector2(dir)*4
				canvas.draw_line(p-edge,p+edge,dash,1)
	var mid:=Vector2(251,162)
	for i in 16:
		var dir:=Vector2.RIGHT.rotated(PI*i/8)
		var ray:=minf((536 if dir.x>0 else 83)/maxf(.001,absf(dir.x)),(235 if dir.y>0 else 104)/maxf(.001,absf(dir.y)))
		canvas.draw_line(mid,mid+dir*ray,dash,1)
		var half:=dir.orthogonal()*6
		var needle:=mid+dir*(42 if i%4==0 else 27)
		if i%2==0:
			canvas.draw_colored_polygon(PackedVector2Array([mid+half,mid,needle]),RED if i%4==0 else INK)
			canvas.draw_polyline(PackedVector2Array([mid+half,needle,mid-half,mid+half]),INK,1)
	canvas.draw_arc(mid,33,0,TAU,40,INK,1)
	canvas.draw_circle(mid,5,INK)
	canvas.draw_circle(mid,3,Color("#e7bf70"))
	canvas.draw_rect(Rect2(origin,Vector2(620,340)),INK,false,2)
	canvas.draw_rect(Rect2(origin-Vector2(4,4),Vector2(628,348)),INK,false,1)
	var label:="古里　候潮泊地" if port==92 else "牙买加　避风湾"
	canvas.draw_string(canvas.get_theme_default_font(),Vector2(458,49),label,HORIZONTAL_ALIGNMENT_RIGHT,328,17,INK)
	var track:=[Vector2(319,349),Vector2(364,336),Vector2(416,306),Vector2(482,260),mark,Vector2(525,193),Vector2(563,188),Vector2(592,223)]
	if port==50:
		track=[Vector2(275,320),Vector2(310,273),Vector2(387,245),Vector2(448,248),mark,Vector2(496,176),Vector2(478,126),Vector2(511,91)]
	for i in track.size()-1:
		var a:Vector2=track[i]
		var b:Vector2=track[i+1]
		canvas.draw_dashed_line(a,b,Color("#255456"),2,7)
		canvas.draw_circle(a,3,INK)
	canvas.draw_arc(mark,24,0,TAU*minf(1,age*2.4),27,RED,3)
	canvas.draw_arc(mark+Vector2(1,2),23,.1,TAU*minf(1,age*2.4)+.1,27,RED,1)
	if port==50:
		for i in 3:
			var p:=mark+Vector2(-47+i*10,-40)
			canvas.draw_line(p,p+Vector2(6,-11 if i<2 else -4),RED,3)
