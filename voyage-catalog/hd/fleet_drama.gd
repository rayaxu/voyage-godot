extends RefCounted
## Maritime theatre in the HD layer. EastWaters owns every cue, elapsed time,
## message, outcome and movement mark. Snapshot the hull codes only. Do not
## retain a campaign, draw candidates into the save, advance time or call rand.
const F=preload("res://hd/flotilla.gd")
const R=preload("res://hd/sail_rig.gd")
const Channel=preload("res://hd/channel_fleets.gd")
const Tender=preload("res://hd/boat_tender.gd")
const PORT_CLOTH=Color("#813a25")
const MAST=Color("#48251c")
var captain=""
var company:Array[String]=[]
var charter:Array[String]=[]
var lens=Channel.new()
var business=preload("res://hd/sea_business.gd").new()
var tender=Tender.new()
var guide:Array=[]
var last_marks:=[]
var log_marks:=false
var t:=0.
var sea
var c:Control
var scene:Dictionary
var after_dark:=false

func bind_game(g):
	company.clear()
	charter.clear()
	if g==null:return
	captain=str(g.captain_id)
	add_model(str(g._fleet_class))
	# Malacca's two chartered ships come from the Lisbon agreement. Do not
	# substitute the player's ordinary escorts for those temporary allies.
	if captain=="urano" and g.get("east")!=null and g.east.turnabout!=null:
		for friend in g.east.turnabout.allies():
			charter.append(F.resolve(str(friend.type)))

func add_model(code:String):
	var key=F.resolve(code)
	if not key.is_empty():company.append(key)

func owner(index:=0)->String:
	if index<company.size():return company[index]
	if index==0:return "red_seal" if captain=="urano" or sea.malacca or sea.pursuit!="" else "haicang"
	if index<=charter.size():return charter[index-1]
	return "caravela_latina"

func run(on:Control,water,s:Dictionary,now:float,cut:float,page:=0,page_age:=0.):
	business.set_time(page,page_age,cut,log_marks)
	cue_seconds=smoothstep(.0,5.2,cut)
	c=on
	t=now
	sea=water
	scene=s
	last_marks.clear()
	after_dark=sea.lantern_run or sea.pursuit=="wake"
	if sea.channel:
		lens.armada(self,sea.channel.current)
	elif sea.malacca:
		strait()
	else:
		offshore()

func boat(model:String,point:Vector2,bearing:int,span:float,moving:bool,phase:float,hero=false,ambient=Color.WHITE,force=1.)->Vector2:
	var key=F.resolve(model)
	if key=="":key="nao"
	bearing=posmod(bearing,8)
	var d:=Vector2.UP.rotated(bearing*PI*.25)
	var sea_state:=2 if sea.storm else 0
	var q=point+Vector2(0.,.128*span)
	var size=span/(F.size_class(key)*(2.51 if hero else 2.06))
	var ink=Color("#8794cb") if after_dark else ambient
	# No generic stern light here. During the escape, a single lamp left
	# glowing on the wrong ship would give away the siblings.
	var at=t+phase
	F.chart(c,key,q,Vector2.ONE*size,d,at,hero,sea_state,moving,ink,0.,Color.TRANSPARENT,Vector2.ZERO,force)
	var spec:Dictionary=R.PROFILE.data[key].face[bearing]
	var mast:Vector2=Vector2(spec.mast[0]-spec.pin[0],spec.mast[1]-spec.pin[1])*span/float(spec.span)
	var beat=at*(3.14 if sea_state==2 else 2.13)+(0. if hero else .64*int(F.Catalog.data[key].hull))
	var hook=q+Vector2.DOWN*sin(beat)*span*(.026 if sea_state==2 else .009)+mast.rotated(cos(beat*.716)*(.031 if sea_state==2 else .009))
	if log_marks:last_marks.append([key,bearing,point,span,hook,moving])
	return hook

# Tie a line to the visible side of this specific hull, not a radius
# around its map centre. Some diagonal sails are offset by half a beam.
func rail(key:String,point:Vector2,bearing:int,span:float,right:bool,phase:=0.,hero:=true)->Vector2:
	var model=F.resolve(key)
	if model=="":model="nao"
	var spec:Dictionary=R.PROFILE.data[model].face[posmod(bearing,8)]
	var edge:Array=spec.edge
	var k:=mini(5,maxi(0,floori(edge.size()*.095)))*2
	if right:k=edge.size()-2-k
	var beat=(t+phase)*(3.14 if sea.storm else 2.13)+(0. if hero else .64*int(F.Catalog.data[model].hull))
	var fall=sin(beat)*span*(.026 if sea.storm else .009)
	var roll=cos(beat*.716)*(.031 if sea.storm else .009)
	var local=Vector2(edge[k]-spec.pin[0],edge[k+1]-spec.pin[1])*span/float(spec.span)
	local.y-=span*.061
	return point+Vector2(0.,.128*span+fall)+local.rotated(roll)

func flag(hook:Vector2,style:String,px:float,phase:=0.,rise:=1.):
	if rise<=0.:return
	var w:=px
	var h:=px*.64
	var billow:=.06*w*sin(t*3.8+phase)
	var roll:=Vector2(w,-w*.14+billow)
	var link:=hook-Vector2(0,h+.30*px)
	var down:=Vector2(0.,h)
	var land:=link+down*1.35*(1.-rise)
	var edge=PackedVector2Array([land,land+roll*.53+Vector2(0,billow),land+roll,land+roll+down,land+roll*.52+down+Vector2(0,billow),land+down])
	var tint:Color={"merchant":Color("#deab45"),"feather":Color("#fffade"),"england":Color("#fff8d8"),"spain":Color("#ffedbe"),"black":Color("#1a1b2a"),"lord":Color("#f4ad39"),"bronze":Color("#ebb44e"),"blue":Color("#8edced")}.get(style,Color("#ffd16c"))
	c.draw_line(hook+Vector2.DOWN*1.8,link-Vector2(0,.75),MAST,maxf(1.,px*.091),true)
	c.draw_colored_polygon(edge,tint)
	c.draw_polyline(PackedVector2Array([edge[0],edge[1],edge[2],edge[3],edge[4],edge[5],edge[0]]),Color("#473126a1"),.95,true)
	match style:
		"feather":
			var tip=land+roll*.79+down*.17
			var foot=land+roll*.21+down*.85
			c.draw_line(foot,tip,Color("#424568"),1.33,true)
			for j in 4:
				var end=foot.lerp(tip,.19+.19*j)
				c.draw_line(end+Vector2(-.02*w,-.19*w),end,Color("#425276"),1.1,true)
				c.draw_line(end,end+Vector2(.16*w,.02*w),Color("#425276"),1.,true)
		"england":
			c.draw_line(land+.5*down,land+roll+.5*down,Color("#ba3426"),.166*w,true)
			c.draw_line(land+.41*roll,land+.41*roll+down,Color("#b32d22"),.166*w,true)
		"spain":
			c.draw_line(land+down*.075,land+roll+down*.925,Color("#a52f23"),.132*w,true)
			c.draw_line(land+down*.925,land+roll+down*.075,Color("#a52f23"),.132*w,true)
		"lord":
			c.draw_line(land+.8*down,land+roll+.8*down,PORT_CLOTH,.2*w,true)
			c.draw_circle(land+.36*roll+down*.38,w*.16,Color("#251e20"),true,-1,true)
		"black":
			c.draw_line(land+.16*down,land+roll+.16*down,Color("#74616f"),.061*w,true)
		_:
			c.draw_line(land+down*.8,land+roll+down*.8,Color("#8e4326") if style=="bronze" else Color("#294e77"),.096*w,true)
	c.draw_circle(link,.9,Color("#e5b65f"),true,-1,true)

func role(i:int)->String:
	if sea.canoe:return owner()
	if i==0:
		if sea.black_flag and not sea.courier:return "md_ship_10"
		return owner()
	match sea.pursuit:
		"wake":return "md_ship_24" if i==1 else "eight_oar_ship"
		"bounty":return "jong" if i==1 else "nan_yang_cutter"
		"witness":
			if i==2:return "md_ship_10"
			return "md_ship_12" if i==1 else "md_ship_06"
	if sea.black_flag and not sea.courier:return "md_ship_10"
	if sea.courier:return "shachuan"
	if scene.get("voyage_key","") in ["ming3","urano3"]:return "caravela_latina"
	if sea.port==99:return "caravela_latina"
	match scene.get("voyage_key",""):
		"ming2":return "red_seal"
		"urano2":return "haicang"
		"ming1":return "haicang" if scene.get("approach",false) else "shachuan"
		"urano8":return "md_ship_11" if scene.get("approach",false) else "gujarat"
	if scene.get("voyage_key","")=="ming11":
		return "md_ship_10" if scene.get("approach",false) else "carrack"
	if sea.port==92:return "md_ship_11"
	if sea.port==130:return "haicang"
	return "guangchuan"

# Only companion drawings. Use the authored stage time, including a
# fast page advance, and preserve the existing lamp and flag cue order.
func escort_details():
	var tag:String=scene.get("voyage_key","")
	var inwards:bool=scene.get("approach",false)

	if sea.courier and sea.boats.size()>1:
		# The rice boat is already at the rail. The passenger boat and
		# fishing craft stay on its starboard quarter through the cutaway.
		var lead:Dictionary=sea.boats[1]
		var sailing:bool=lead.pos.distance_to(lead.end)>.18
		boat("guangchuan",lead.pos+Vector2(141.,58.),lead.heading,46.,sailing,.83)
		boat("hainan_ship",lead.pos+Vector2(38.,101.),lead.heading,36.,sailing,.48)
		return
	if not inwards:return
	var s:float=cue_seconds
	match tag:
		"ming1":
			# A second pennant, identical to the first. The transport must
			# remain northbound, with a clear channel between it and the raider.
			var p=boat("haicang",Vector2(717.-86.*s,119.),6,51.,s<1.,.65)
			flag(p,"blue",14.,.63)
			boat("shachuan",Vector2(456.,356.-93.*s),0,52.,s<1.,.5)
		"ming10":
			# Three convoys, no combat silhouette behind the blinking lamp.
			boat("shachuan",Vector2(793.,224.-117.*s),0,47.,s<1.,.8)
			boat("guangchuan",Vector2(853.,301.-138.*s),0,49.,s<1.,.33)
			boat("hainan_ship",Vector2(773.,383.-134.*s),0,38.,s<1.,.11)
		"ming11":
			boat("md_ship_10",Vector2(614.-44.*s,83.),6,51.,s<1.,.6)
			var b=boat("md_ship_10",Vector2(606.-39.*s,351.),6,53.,s<1.,.87)
			flag(b,"black",17.,.61)
			boat("shachuan",Vector2(207.+86.*s,345.),2,42.,s<1.,.8)
		"urano8":
			boat("md_ship_11",Vector2(179.+66.*s,330.),2,49.,s<1.,.84)
			boat("gujarat",Vector2(112.+42.*s,196.-95.*s),0,42.,s<1.,.47)
			boat("hainan_ship",Vector2(129.+49.*s,274.-83.*s),0,34.,s<1.,.5)

var cue_seconds=0.
func offshore():
	escort_details()
	guide.clear()
	for i in sea.boats.size():guide.append(i)
	guide.sort_custom(func(a,b):return sea.boats[a].pos.y<sea.boats[b].pos.y)
	for i in guide:
		var a:Dictionary=sea.boats[i]
		var p:Vector2=a.pos
		var moving:bool=a.has("end") and p.distance_squared_to(a.end)>.05
		if sea.lantern_run and i==1:
			tender.launch(c,p,t,false,sea.lamp_lit(sea.age))
			continue
		if sea.drift and i==1:
			tender.recover(c,sea,t,rail(owner(),sea.boats[0].pos,sea.boats[0].heading,58.,true))
			continue
		if sea.canoe and i==0:
			tender.launch(c,p,t,true,false)
			continue
		var type=role(i)
		var is_lead:bool=(i==0 or sea.canoe) and not (sea.black_flag and not sea.courier)
		var pole=boat(type,p,a.heading,57. if sea.pursuit!="" else (54. if sea.canoe else 58.),moving,i*.286,is_lead)
		var chapter:String=scene.get("voyage_key","")
		var inwards:bool=scene.get("approach",false)
		business.pennants(self,pole,i)
		if chapter=="ming1" and inwards and i==1:flag(pole,"blue",14.,.63)
		if chapter=="urano8" and inwards and i==0 and sea.course=="散":
			tender.light(c,p+Vector2(7.,4.),t)
		if sea.black_flag and not sea.courier:flag(pole,"black",17.5,i)
		if sea.pursuit=="wake" and (i==1 or sea.course!="散"):
			business.note("lit_"+str(i))
			var d=Vector2.UP.rotated(a.heading*PI*.25)
			tender.light(c,p-d*16+Vector2.DOWN*4,t+i*.27,true)
		if sea.pursuit=="bounty" and i==1:
			tender.gong(c,p+Vector2.UP.rotated(a.heading*PI*.25)*19+Vector2.DOWN,t,sea.course=="追")
		if sea.pursuit=="witness" and i==2:
			flag(pole,"england",17.,1.)
	business.announce(self)
	if sea.courier:
		var leaving:bool=sea.black_flag and sea.course in ["救","散"]
		var slip:=smoothstep(0.,1.5,sea.age) if leaving else 0.
		var hook:=boat("nan_yang_cutter",Vector2(741.+291.*slip,119.),2,44.,leaving and slip<1.,.21)
		if sea.black_flag and slip<.9:flag(hook,"black",17.,.42,smoothstep(.0,.44,sea.signal_time))
	elif sea.black_flag:
		for i in 2:
			var p:=Vector2(392+148*i,315-14*i).lerp(Vector2(532+178*i,289+26*i),smoothstep(.0,3.,sea.signal_time))
			var hook:=boat("md_ship_10" if i==0 else "md_ship_06",p,2,49.,sea.signal_time<3.,.36*i)
			flag(hook,"black",16.,i+.29)

# Three ten-ship squadrons. The two ironclads guard the centre, together
# with four atakebune and four sekibune from the next encounter's manifest.
const CENTRE=["md_ship_24","md_ship_23","md_ship_22","md_ship_23","md_ship_24","md_ship_24","md_ship_23","md_ship_22","md_ship_23","md_ship_24"]
const WINGS=["md_ship_24","md_ship_23","red_seal","md_ship_24","md_ship_23","md_ship_23","md_ship_24","md_ship_23","md_ship_24","md_ship_24"]
func strait():
	var progress:=smoothstep(0.,1.05,sea.age) if sea.course=="袭" else 0.
	for squad in 3:
		var side=squad-1
		var delay:=0. if side<0 else .65
		var lowered:=1. if sea.course=="袭" else smoothstep(delay,delay+.49,sea.age) if sea.course=="停" else 0.
		for i in 10:
			var row:=floori(i/5.)
			var p:=Vector2(480+side*301+(i%5-2)*52+(row-1)*side*13,70+row*81+absi(side)*74+absi(i%5-2)*7)
			var lead:bool=side==0 and i==7
			var key:String=CENTRE[i] if side==0 else WINGS[i if side<0 else 9-i]
			var hook=boat(key,p,4-side,55. if lead else 44.,false,i*.4+squad,false,Color("#ffeed4"))
			if side==0 or lowered<1.:flag(hook,"lord" if lead else "bronze",18. if lead else 10.,i*.4+squad,1. if side==0 else 1.-lowered)
	for i in 3:
		var p:=Vector2(480+(i-1)*(99-24*progress),335+absi(i-1)*49-107*progress)
		var hook=boat(owner([1,0,2][i]),p,0,60. if i==1 else 51.,sea.course=="袭" and progress<1.,i*.28,i==1)
		# Only the flagship has a signal up before the command. Hoist
		# both chartered ships' colours in answer, at the start of the run.
		var rise:=1. if i==1 else (smoothstep(.0,.49,sea.age) if sea.course=="袭" else 0.)
		if rise>0.:
			flag(hook,"blue",15. if i==1 else 12.,.35*i,rise)
			business.note("blue_"+str(i),rise)
