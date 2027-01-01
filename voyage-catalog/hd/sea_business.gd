extends RefCounted
## Cue-driven foreground action for the two eastern voyages. Work from
## local line/age in a single setting. Even if a page is skipped or held,
## there are no sleeping Tween, Timer or sound callbacks to leak into port.
const INK=Color("#331f1d")
const GOLD=Color("#ffe69e")
const RIM=Color("#613424")
const GLOW=Color("#bde9f8")
var line=0
var age=0.
var cut=0.
var notes=[]
var tracing=false

func set_time(page:int,seconds:float,elapsed:float,capture:bool):
	line=page
	age=seconds
	cut=elapsed
	tracing=capture
	notes.clear()

func note(action:String,amount:=1.):
	if tracing:notes.append([action,snappedf(amount,.001)])

func phase(first:int,duration:float,delay:=0.)->float:
	if first!=line:return float(line>first)
	return smoothstep(delay,duration+delay,age)

func pennants(f,pole:Vector2,i:int):
	var w=f.sea
	var tag:String=f.scene.get("voyage_key","")
	if w.pursuit=="witness" and not w.returning:
		# The ship to starboard changes colours. Otto's genuine naval
		# ensign stays aloft after both impostors strike theirs.
		if i==1 or i==3:
			var drop:=1.-smoothstep(.0,.58,w.age) if w.course=="拦" else 1.
			var merchant:=1.-phase(0,.28,.39) if i==1 else 0.
			var colours:=phase(0,.39,.72) if i==1 else 1.
			if merchant>0.:
				f.flag(pole,"merchant",15.,.73,merchant)
				note("trade_cloth",merchant)
			if colours*drop>0.:
				f.flag(pole,"england",15.,float(i)*.44,drop*colours)
				note("false_colours",drop*colours)
		if i==2:note("admiral")
	if tag in ["ming2","urano2","ming3","urano3"]:
		# Even from opposite viewpoints it is the same white feather.
		if (tag=="ming2" and i==1) or (tag in ["urano2","urano3"] and i==0):
			f.flag(pole,"feather",17.,.6)
			note("feather")
	if tag=="ming11" and f.scene.get("approach",false) and i==1:
		f.flag(pole,"black",18.,.3)
		note("black_mast")

func line_to(c:Control,a:Vector2,b:Vector2,fraction:float,sag:float,twine:=false):
	if fraction<.002:return
	var rope:=PackedVector2Array()
	var end:=a.lerp(b,fraction)
	for i in 19:
		var u:=i/18.
		rope.append(a.lerp(end,u)+Vector2(0.,sin(PI*u)*(sag-15.*sin(PI*fraction))))
	c.draw_polyline(rope,INK,2.83,true)
	c.draw_polyline(rope,GOLD,1.21,true)
	if twine:
		for j in [3,6,9,12,15]:
			c.draw_circle(rope[j],2.07,INK,true,-1,true)
			c.draw_circle(rope[j],1.21,Color("#f7c46d"),true,-1,true)

func floating_board(c:Control,p:Vector2,d:Vector2):
	c.draw_line(p,d,INK,5.3,true)
	c.draw_line(p,d,Color("#ba7546"),3.5,true)
	c.draw_line(p-Vector2(0,.96),d-Vector2(0,1.),Color("#f5c772"),.83,true)
	c.draw_line(p+Vector2(1.,2.2),d-Vector2(2.,-2.6),Color("#e8ffffb0"),1.,true)

func grain(f):
	var c:Control=f.c
	var now:float=f.t
	var bob=sin(now*3.71)
	var h:Vector2=f.sea.boats[0].pos
	var plank:=Vector2(290.,279.+1.5*bob)
	var hand:Vector2=f.rail(f.owner(),h,f.sea.boats[0].heading,58.,false)
	var lift:=phase(3,.84)
	var hold:=phase(1,.59)
	var man:=plank.lerp(hand,lift)
	floating_board(c,plank+Vector2(-24.,-11.),plank+Vector2(5.,-16.-bob*1.5))
	floating_board(c,plank+Vector2(-23.,12.),plank+Vector2(-8.,13.+bob))
	if lift<.992:
		var to:=man+Vector2(5.,.5)
		line_to(c,hand,to,hold,7.2*(1.-lift)+1.2*bob,true)
		f.tender.survivor(c,man,now,false)
		# One tied sack still in the man's hands.
		var sack:=man+Vector2(-9.,-.9+.57*bob)
		f.tender.form(c,[sack+Vector2(-6,2),sack+Vector2(-3,-5),sack+Vector2(1,-6),sack+Vector2(6,-3),sack+Vector2(6,3),sack+Vector2(-3,4)],Color("#ddb673"))
		c.draw_line(sack-Vector2(2,5),sack-Vector2(4,9),RIM,4.,true)
		c.draw_line(sack-Vector2(2,6),sack-Vector2(4,9),GOLD,2.6,true)
		note("sack",lift)
		if hold>0.:note("knots",hold)
	if line>=9:
		# An escapee seen at the shoal, apart from the rescuer's own vessel.
		var u:=phase(9,.94)
		var mast=f.boat("haicang",Vector2(345.-89.*u,118.+9.*u),6,48.,u<1.,.66)
		f.flag(mast,"blue",14.,.43)
		note("stuck")
	if line>=10:
		var at:=Vector2(679.,339.+bob)
		f.tender.survivor(c,at,now,true)
		floating_board(c,at+Vector2(7.,4.),at+Vector2(27.,2.+bob))
		if line>=11:
			var point:Vector2=h+Vector2(17.,25.)
			f.tender.launch(c,point.lerp(at-Vector2(46.,1.),phase(11,1.63)),now,false,false,true)
			note("second_skiff")

func nagasaki(f):
	var c:Control=f.c
	var ming=f.scene.get("voyage_key","")=="ming3"
	# Put the third speaker in the very same anchorage in both accounts.
	var v:=Vector2(239.-26.*smoothstep(.2,3.2,cut),301.)
	var mast=f.boat("red_seal" if ming else "haicang",v,6,56.,cut<3.2,.37)
	if ming:f.flag(mast,"feather",17.,.71)
	note("third_party")
	var travel:=phase(1,1.35) if ming else 1.
	var anchor:=v+Vector2(35.,7.)
	var shelter:=Vector2(428.,347.)
	var point=anchor.lerp(shelter,travel)
	f.tender.launch(c,point,f.t,false,false,true)
	var child=Vector2(461.,352.).lerp(shelter+Vector2(13.,1.),phase(2,.46))
	if ming and phase(2,.46)<.96:
		f.tender.survivor(c,child,f.t,true)
		note("swimmer")
	else:note("safe")
	floating_board(c,Vector2(475.,364.),Vector2(503.,363.+sin(f.t*3.)*2.))
	floating_board(c,Vector2(484.,350.),Vector2(497.,346.+sin(f.t*3.1)))

func convoy(f):
	var now:float=f.t
	var c:Control=f.c
	var lamp:=phase(1,.4)
	var led:=smoothstep(.0,5.,cut)
	for j in 2:
		var p:=Vector2(185.+79.*j,238.+29.*j-144.*led)
		f.boat("shachuan" if j==0 else "guangchuan",p,0,46.,led<1.,.43*j)
		if lamp>0. and line<=3:
			f.tender.light(c,p+Vector2(7.,9.),now+.63*j)
			note("rice_lamp")
	# A second, smaller craft has fallen behind in the passage.
	var toss:=phase(3,.73)
	var tow:=phase(4,1.41)
	var clip:=Vector2(362.,359.).lerp(Vector2(392.,310.),tow)
	# The crippled boat is pulled stern first. Its sail must not
	# occlude the line or look as if it were tied by the bow.
	f.boat("hainan_ship",clip,5,41.,tow>0. and tow<1.,.12)
	if line>=2:
		var flake:=Vector2(408.+19.*phase(3,1.8),361.+3.*sin(now*3.8)+12.*tow)
		floating_board(c,flake,flake+Vector2(13.,-4.+1.85*sin(now*3.)))
		c.draw_line(flake+Vector2(-4.,1.),flake+Vector2(3.,-.7),GOLD,4.1,true)
		note("blade")
	if toss>.002:
		var a:Vector2=f.rail(f.owner(),f.sea.boats[0].pos,f.sea.boats[0].heading,58.,false)
		var b:Vector2=f.rail("hainan_ship",clip,5,41.,true,.12,false)
		line_to(c,a,b,toss,8.12-6.*tow+1.8*sin(3.28*now))
		note("tow",toss)
		if toss>=.99:
			c.draw_circle(b,2.31,INK,true,-1,true)
			c.draw_circle(b,1.37,GOLD,true,-1,true)

func announce(f):
	var tag:String=f.scene.get("voyage_key","")
	var start:bool=f.scene.get("approach",false)
	if f.sea.boats.size()<2 or f.sea.pursuit!="" or f.sea.drift:return
	match tag:
		"ming1":
			if not start:grain(f)
		"ming3","urano3":nagasaki(f)
		"urano8":
			if not start:convoy(f)
		"ming10":
			if f.sea.lantern_run and line>0:
				var p:Vector2=f.sea.boats[0].pos
				var at:Vector2=p+Vector2(21.,37.)
				var ends:=Vector2(598.,286.)
				f.tender.launch(f.c,at.lerp(ends,phase(1,1.2)),f.t,false,false,true)
				note("relief")
