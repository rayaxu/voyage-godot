extends RefCounted
## A single chart-scale long shot. Motion holds between dialogue cues.
const Hull=preload("res://data/lisbon_ship.png")
var phase:=""
var age:=0.0
var current:=0.0
var start:=0.0
var goal:=0.0
var duration:=1.0

func direct(cue:String)->void:
	if phase==cue:return
	phase=cue
	start=current
	goal=float(["列","近","烟","散","余"].find(cue))
	duration=1.9 if phase in ["近","散"] else 1.1
	age=0.0

func tick(delta:float)->void:
	age+=delta
	current=lerpf(start,goal,smoothstep(0.0,duration,age))

func _flag(c:Control,p:Vector2,side:int)->void:
	var at:=p-Vector2(6,31)
	c.draw_rect(Rect2(at-Vector2(2,0),Vector2(2,17)),Color("#511c11"))
	c.draw_rect(Rect2(at,Vector2(16,10)),Color("#fff6dd"))
	if side==0:
		c.draw_rect(Rect2(at+Vector2(6,0),Vector2(3,10)),Color("#bb3223"))
		c.draw_rect(Rect2(at+Vector2(0,4),Vector2(16,3)),Color("#bb3223"))
	else:
		for i in 5:
			for y in [2*i,8-2*i]:
				c.draw_rect(Rect2(at+Vector2(3*i,y),Vector2(4,2)),Color("#b32618"))

func _ship(c:Control,p:Vector2,heading:int,side:int,time:float)->void:
	var a:Vector2=(p+Vector2(0,roundf(sin(time*2.3+p.x*.01)))).round()
	var size:=48 if side>=0 else 64
	var frame:=int(time*3+p.y)%2
	c.draw_texture_rect_region(Hull,Rect2(a-Vector2.ONE*size*.5,Vector2.ONE*size),
		Rect2(16*heading,frame*16,16,16),Color("#ffedcf") if side==1 else Color.WHITE)
	if side>=0:_flag(c,a,side)

func _smoke(c:Control,p:Vector2,progress:float,offset:int)->void:
	if progress<=0 or progress>=1:return
	for i in 11:
		var d:=float(i)/11
		var a:Vector2=p+Vector2(94*progress+sin(17*i+offset)*34,-62*progress-d*25+sin(9*i)*12)
		var size:=2*roundi(2+progress*9+d*2)
		var tint:=Color("#f6e8c5") if i%3 else Color("#8f98a5")
		tint.a=(1.0-progress)*.91
		c.draw_rect(Rect2(a.round()-Vector2.ONE*size/2,Vector2(size,size)),tint)
		c.draw_rect(Rect2(a.round()-Vector2(.72,.28)*size,Vector2(1.42,.56)*size),tint)

# A bank of distant sails along the horizon. They resolve into individual
# ships as the mist clears. Keep foreground and background in separate bands.
func _distant(c:Control,seconds:float,meet:float,split:float)->void:
	var pale:=Color("#bed3d6")
	for tier in 3:
		var sz:=16+tier*4
		var gap:=float(sz)+3.0
		for side in 2:
			var count:int=21-tier*3 if side==1 else 13-tier*2
			for k in count:
				var x:=gap*k+(-48+meet*95 if side==0 else 620-meet*158)+tier*3
				var y:=6+tier*23+4*sin(.48*k+tier)+2.5*sin(k*2.1+seconds*.47)
				x+=sin(k*5.1+tier)*3+split*12*cos(k*.4)
				var p:=Vector2(x,y).round()
				var shade:=pale.lerp(Color.WHITE,.16*tier+.39*meet)
				var head:=2 if side==0 else 6
				c.draw_texture_rect_region(Hull,Rect2(p,Vector2.ONE*sz),Rect2(head*16,16*(int(seconds*2+k)%2),16,16),shade)
				if tier>0:
					c.draw_rect(Rect2(p+Vector2(8,-1),Vector2(7,4)),Color("#c14837" if side else "#f7ecdd"))
	if meet<1.0:
		for strip in 21:
			var t:=float(strip)/20
			var left:=480+108*sin(t*TAU+.64*seconds)
			var cloud:=Color("#d9e5dc")
			cloud.a=(1.0-meet)*(.17+.6*sin(PI*t))
			c.draw_rect(Rect2(int(left),strip*4,600,5),cloud)
		c.draw_rect(Rect2(0,0,960,80),Color(.7,.83,.88,.14*(1-meet)))

func draw(c:Control,seconds:float)->void:
	var meet:=clampf(current,0,1)
	var split:=clampf(current-2,0,1)
	var ebb:=clampf(current-3,0,1)
	_distant(c,seconds,meet,split)
	for i in 24:
		var row:=i%6
		var col:=floori(i/6.0)
		var edge:=absf(float(row)-2.5)
		var pos:=Vector2(639+edge*25+col*69-112*meet+74*split+ebb*38,115+row*50+col*12)
		pos+=Vector2(sin(i*27.0)*16,cos(i*21.0)*6)*split
		if i!=2 or current<2.75:_ship(c,pos,7 if split>.3 else 6,1,seconds)
	for i in 16:
		var row:=i%5
		var col:=floori(i/5.0)
		var at:=Vector2(165+row*26-col*77+118*meet-87*split-ebb*38,116+row*58+col*19)
		_ship(c,at,1 if split>.5 else 2,0,seconds)
	if current>1.42 and current<3.79:
		for i in 7:
			var progress:=clampf((current-1.42)*.48-i*.036,0,1)
			_smoke(c,Vector2(430+(i%3)*44,165+i*31),progress,i)
	if current>2.72:
		var wreck:=Vector2(535+32*split,222+25*ebb).round()
		c.draw_rect(Rect2(wreck,Vector2(40,7)),Color("#683622"))
		c.draw_rect(Rect2(wreck+Vector2(12,-18),Vector2(5,19)),Color("#e4a34b"))
		for i in 4:c.draw_rect(Rect2(wreck+Vector2(-3+i*11,8+2*(i%2)),Vector2(8,2)),Color("#abbfaf"))
	_ship(c,Vector2(445+22*split,397),0,-1,seconds)
