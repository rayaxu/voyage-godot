extends RefCounted
## Stage business is attached to a specific line, independent of its wording.
const INK=Color("#361a19")
const IVORY=Color("#ffe5a3")
const TEAK=Color("#974620")
const GOLD=Color("#ffc764")
const RED=Color("#a32320")
const SEAL=Color("#d84e29")
const DECK=preload("res://art/rooms/sakai_shipyard.png")
const SEALS={
	"ming0":{0:"deed",1:"deed",3:"deed",7:"deed",10:"deed"},
	"ming4":{8:"half"},
	"ming5":{13:"ledger",14:"ledger"},
	"ming7":{0:"deed",9:"letter"},
	"ming8":{0:"chart",1:"deed",3:"deed",11:"chart"},
	"ming9":{15:"chart"},
	"ming12":{0:"chart",3:"book",5:"deed",8:"deed",10:"book"},
	"urano0":{6:"deed",7:"deed",13:"deed",14:"deed"},
	"urano1":{1:"deed"},
	"urano2":{5:"deed"},
	"urano4":{2:"deed",4:"deed"},
	"urano5":{10:"letter"},
	"urano6":{4:"book",8:"book"},
	"urano7":{1:"deed"},
	"urano9":{2:"letter",3:"letter",18:"deed"},
	"urano11":{0:"deed",4:"chart"},
	"urano13":{2:"letter"},
	"ming_b6":{0:"letter",1:"letter"},
	"ming_b8":{0:"letter",1:"letter",7:"letter"},
	"urano_b13_return":{2:"book",3:"book",9:"book"}
}

static func prop(scene:Dictionary,index:int)->String:
	# A cached draw may be flushed after next() has signalled the last line.
	if index<0 or index>=scene.get("lines",[]).size():return ""
	if scene.get("raised",false):return "book" if index<7 else ""
	if scene.get("printed",false) and scene.has("patrol"):
		if scene.patrol and index in [6,7]:return "letter"
		if not scene.patrol and index in [4,5,6]:return "key"
	if scene.get("return_visit",false) or scene.get("printed",false):return ""
	if scene.get("second_port",false):
		return "deed" if scene.voyage_key=="urano12" and index in [1,2,4] else ""
	var id:String=scene.get("voyage_key",scene.get("bond_key",""))
	if id=="ming12" and scene.lines[index][0]=="李寓西" and index>=11:return "deed"
	if id=="ming11":
		if scene.get("approach",false):return "chart" if index==2 else ""
		if index>=6 and index<scene.lines.size():
			return "open" if scene.lines[index][0]=="沈棠" else "letter"
		return ""
	if id=="ming10" and scene.get("approach",false):
		return {1:"open",5:"letter",6:"letter",15:"ledger"}.get(index,"")
	if id=="urano10":
		if scene.get("approach",false):
			if index==4:return "deed" if scene.get("receipt",false) else "ledger"
			return "ledger" if index==3 else ""
		if index==9:return "torn"
		if index==10 and scene.get("basket",false):return "basket"
	return SEALS.get(id,{}).get(index,"")

static func document(s:Control,kind:String,hand:Vector2,side:int,age:float)->void:
	var p:=hand.round()+Vector2(13*side,-8-roundf(4*smoothstep(.08,.33,age)))
	if kind=="key":
		s.draw_rect(Rect2(p-Vector2(3,8),Vector2(6,16)),INK)
		s.draw_rect(Rect2(p+Vector2(0,3),Vector2(7,6)),INK)
		s.draw_rect(Rect2(p+Vector2(-1,0),Vector2(2,7)),GOLD)
		s.draw_rect(Rect2(p+Vector2(1,5),Vector2(4,2)),GOLD)
		s.draw_circle(p-Vector2(0,5),6,INK)
		s.draw_circle(p-Vector2(0,5),4,GOLD)
		s.draw_circle(p-Vector2(0,5),2,TEAK)
		return
	if kind=="basket":
		s.draw_arc(p,6,PI,TAU,8,TEAK,3)
		s.draw_rect(Rect2(p-Vector2(9,1),Vector2(18,9)),INK)
		s.draw_rect(Rect2(p-Vector2(7,0),Vector2(14,6)),GOLD)
		for i in [-4,0,4]:s.draw_rect(Rect2(p+Vector2(i,1),Vector2(2,5)),TEAK)
		s.draw_rect(Rect2(p-Vector2(9,2),Vector2(18,2)),IVORY)
		return
	if kind=="torn":
		for signum in [-1,1]:
			var corner:=p+Vector2(signum*(4+roundf(4*smoothstep(.1,.75,age)))-4,-5+signum*2)
			s.draw_rect(Rect2(corner,Vector2(9,13)),INK)
			s.draw_rect(Rect2(corner+Vector2.ONE,Vector2(7,11)),Color("#f2c462"))
			for j in 3:s.draw_rect(Rect2(corner+Vector2(2,3+3*j),Vector2(4,1)),TEAK)
		return
	var w:=10 if kind=="half" else 18
	# A thumb stays on the near corner. The prop never travels through empty air.
	s.draw_rect(Rect2(p-Vector2(w/2,7),Vector2(w,14)),INK)
	s.draw_rect(Rect2(p-Vector2(w/2-2,5),Vector2(w-4,10)),IVORY)
	s.draw_rect(Rect2(p-Vector2(w/2-2,5),Vector2(w-4,2)),Color("#ffffdc"))
	match kind:
		"letter":
			for signum in [-1,1]:
				s.draw_rect(Rect2(p+Vector2(4*signum-2,-3),Vector2(4,2)),TEAK)
			s.draw_rect(Rect2(p+Vector2(-2,-1),Vector2(4,4)),RED)
		"ledger":
			s.draw_rect(Rect2(p-Vector2(7,5),Vector2(14,10)),Color("#ecc249"))
			s.draw_rect(Rect2(p-Vector2(5,5),Vector2(2,10)),TEAK)
			s.draw_rect(Rect2(p+Vector2(1,-4),Vector2(4,7)),IVORY)
			s.draw_rect(Rect2(p+Vector2(2,-3),Vector2(2,4)),TEAK)
		"open":
			for i in 3:s.draw_rect(Rect2(p+Vector2(-5,i*3-3),Vector2(10-i*2,1)),TEAK)
			s.draw_rect(Rect2(p+Vector2(3,2),Vector2(3,3)),SEAL)
		"book":
			s.draw_rect(Rect2(p+Vector2(-7,-5),Vector2(14,10)),Color("#35608a"))
			s.draw_rect(Rect2(p+Vector2(-5,-5),Vector2(2,10)),Color("#92b9ae"))
			s.draw_rect(Rect2(p+Vector2(1,-5),Vector2(4,6)),IVORY)
		"chart":
			for j in 5:
				s.draw_rect(Rect2(p+Vector2(2*(j%3),-5+j*2),Vector2(7-2*(j%3),2)),Color("#509595"))
			s.draw_rect(Rect2(p+Vector2(-3,0),Vector2(2,2)),RED)
		_:
			for j in (1 if w==10 else 3):
				s.draw_rect(Rect2(p+Vector2(3-w/2+j*4,-3),Vector2(2,6)),Color("#876348"))
			s.draw_rect(Rect2(p+Vector2(w/2-6,1),Vector2(4,4)),SEAL)
	s.draw_rect(Rect2(p+Vector2(-6 if side>0 else 2,3),Vector2(4,4)),Color("#f9b160"))

# Two rubbings pass through the light, followed by Sumi's torn pennant.
static func samples(s:Control,cast:Dictionary,beat:int)->void:
	if beat in [1,2,3]:
		var pin:Vector2=cast["洛克"].pos.round()+Vector2(9,-18)
		for j in 2:
			var corner:=pin+Vector2(11*j,2*j)
			s.draw_rect(Rect2(corner,Vector2(13,15)),INK)
			s.draw_rect(Rect2(corner+Vector2.ONE,Vector2(11,13)),IVORY)
			for y in [3,7,11]:s.draw_rect(Rect2(corner+Vector2(2,y),Vector2(9,1)),Color("#bf9568"))
			if j==0:
				for k in 3:s.draw_rect(Rect2(corner+Vector2(2+k*3,5+k%2*3),Vector2(2,2)),INK if k<2 else TEAK)
	if beat in [4,5] and cast.has("阿澄"):
		var cloth:Vector2=cast["阿澄"].pos.round()-Vector2(21,20)
		s.draw_rect(Rect2(cloth,Vector2(17,14)),INK)
		s.draw_rect(Rect2(cloth+Vector2.ONE,Vector2(15,12)),Color("#243672"))
		for i in 5:
			s.draw_rect(Rect2(cloth+Vector2(3+2*i,10-2*i),Vector2(4,2)),IVORY)
			if i in [1,3]:s.draw_rect(Rect2(cloth+Vector2(4+2*i,12-2*i),Vector2(2,2)),IVORY)

static func loosen(s:Control,cast:Dictionary,age:float)->void:
	var knot:Vector2=cast["浦野新八郎"].pos.round()+Vector2(15,-11)
	var open:=smoothstep(.46,1.18,age)
	var grip:=roundf(3*sin(clampf((age-.34)*1.2,0.,1.)*PI))
	for side in [-1,1]:
		var end:=knot+Vector2(3+roundf(5*open),side*roundf(6*open))
		s.draw_line(knot+Vector2(-3,side*2),end,TEAK,4)
		s.draw_line(knot+Vector2(-3,side*2),end,GOLD,2)
		if age>.36:s.draw_rect(Rect2(end+Vector2(2-grip,-2),Vector2(5,4)),Color("#ffda91"))

static func yamen(s:Control,origin:Vector2,city:String)->void:
	# Two lattice screens, matching bases and a horizontal inscription.
	for x in [20,334]:
		var a:=origin+Vector2(x,26)
		s.draw_rect(Rect2(a,Vector2(62,42)),INK)
		for col in 5:
			for row in 3:
				s.draw_rect(Rect2(a+Vector2(2+12*col,2+13*row),Vector2(10,11)),Color("#ac7850"))
				s.draw_rect(Rect2(a+Vector2(4+12*col,4+13*row),Vector2(8,9)),Color("#ffda97"))
		s.draw_rect(Rect2(a+Vector2(-2,42),Vector2(66,4)),TEAK)
	var plaque:=origin+Vector2(168,19)
	s.draw_rect(Rect2(plaque-Vector2(2,2),Vector2(84,40)),INK)
	s.draw_rect(Rect2(plaque,Vector2(80,36)),GOLD)
	s.draw_rect(Rect2(plaque+Vector2(2,2),Vector2(76,32)),TEAK)
	s.draw_rect(Rect2(plaque+Vector2(4,4),Vector2(72,28)),Color("#262331"))
	var caption:="府天应" if city=="应天" else "府波宁"
	s.draw_string(s.get_theme_default_font(),plaque+Vector2(4,25),caption,HORIZONTAL_ALIGNMENT_CENTER,72,18,IVORY)
	for x in [158,254]:
		for i in range(4):
			var p:=origin+Vector2(x,(125 if x==158 else 124)-i*4)
			s.draw_rect(Rect2(p,Vector2(20,5)),INK)
			s.draw_rect(Rect2(p+Vector2(2,1),Vector2(16,2)),Color("#6881a0") if i==3 else IVORY)

# Slatted casks on the weather deck. Transparent corners show the planks.
const CASK=[
	"....XXXXXXXX....",
	"..XXHHHHHHHHXX..",
	".XHHccxxxxccHHX.",
	".XHcXXccccXXcbX.",
	".XHHcxxxxxxccbX.",
	".XcHHHHHHHHccbX.",
	"XXbccbccbccbxbXX",
	"XgGGgggggggxxxXX",
	"XbbHHbHcbccbbxxX",
	"XcbHHbHcbccbbxxX",
	"XcbHHbHcbccbbxxX",
	"XgGGgggggggxxxXX",
	"XXbccbccbccbxbXX",
	".XbccbccbccbxbX.",
	"..XXbbbbbbbbXX..",
	"....XXXXXXXX....",
]
const CASK_COLORS={"X":INK,"x":Color("#49302d"),"b":Color("#733e25"),"c":Color("#b37336"),
	"H":Color("#e3ae66"),"g":Color("#706476"),"G":Color("#cdc0a1")}
static func _barrel(s:Control,p:Vector2)->void:
	for y in CASK.size():
		var row:String=CASK[y]
		var x:=0
		while x<row.length():
			var end:=x+1
			while end<row.length() and row[end]==row[x]:end+=1
			if row[x]!=".":s.draw_rect(Rect2(p+Vector2(2*x,2*y),Vector2(2*(end-x),2)),CASK_COLORS[row[x]])
			x=end

static func deck(s:Control,origin:Vector2,sea:Texture2D,clock:float,beat:int,crew:Dictionary)->void:
	# A single deck in character scale. The sea moves beneath the hull.
	var tint:=Color("#a4a5d9")
	var frame:=Rect2(origin+Vector2(-82,0),Vector2(452,336))
	s.draw_rect(frame.grow(4),INK)
	s.draw_rect(frame.grow(2),Color("#7a5026"))
	for j in 2:
		for i in 2:
			var drift:=2*posmod(int(clock*15),8)
			s.draw_texture_rect_region(sea,Rect2(frame.position+Vector2(226*i,168*j),Vector2(226,168)),
				Rect2(10+64*i,drift+64*j,113,84),Color("#788cba"))
	# Top cap and raked shoulders. Give the rail a dark underside.
	var width:=0
	for row in 34:
		width=mini(120,64+row*4)
		var corner:=origin+Vector2(144-width,64+8*row)
		s.draw_rect(Rect2(corner-Vector2(8,0),Vector2(width*2+16,8)),INK)
		s.draw_texture_rect_region(DECK,Rect2(corner,Vector2(width*2,8)),
			Rect2(12,89+(4*row)%20,width,4),tint)
		for side in [-1,1]:
			var edge:=corner+Vector2(0 if side<0 else width*2-10,0)
			s.draw_rect(Rect2(edge,Vector2(10,8)),Color("#533126"))
			s.draw_rect(Rect2(edge+Vector2(2,0),Vector2(4,8)),Color("#bb8761"))
			if row%6==0:
				s.draw_rect(Rect2(edge-Vector2(2,4),Vector2(14,10)),INK)
				s.draw_rect(Rect2(edge-Vector2(0,4),Vector2(10,8)),Color("#bd9062"))
				s.draw_rect(Rect2(edge+Vector2(2,-2),Vector2(6,4)),Color("#77432b"))
			if row>=14:
				var base:=edge+Vector2(-8 if side<0 else 18,0)
				var phase:=posmod(row-int(clock*8)+side*3,13)
				var foam_width:int=[6,9,5,7,3,1,0,0,2,4,1,0,0][phase]
				if foam_width==0:continue
				s.draw_rect(Rect2(base+Vector2(-2*foam_width if side<0 else 0,0),Vector2(2*foam_width,8)),Color("#20558b"))
				for streak in 4:
					var tip:int=foam_width-1+(phase*5+streak*3+side)%4
					if tip<2:continue
					var h:=mini(tip,2+streak%2)
					s.draw_rect(Rect2(base+Vector2(2*(-tip if side<0 else tip-h),2*streak),Vector2(2*h,2)),
						Color("#b1e4ed") if tip>=5 and streak!=1 else Color("#4f98bf"))
					if tip>6 and streak%2==1:
						s.draw_rect(Rect2(base+Vector2(side*(2*tip+4),2*streak),Vector2(2,2)),Color("#95c7d0"))
	s.draw_rect(Rect2(origin+Vector2(72,58),Vector2(144,16)),INK)
	s.draw_rect(Rect2(origin+Vector2(74,60),Vector2(140,10)),Color("#674338"))
	s.draw_rect(Rect2(origin+Vector2(74,60),Vector2(140,2)),Color("#dfaf7e"))
	for i in 5:s.draw_rect(Rect2(origin+Vector2(80+30*i,64),Vector2(4,4)),INK)
	# Hook for the storm light on the port rail.
	s.draw_rect(Rect2(origin+Vector2(53,98),Vector2(14,6)),INK)
	s.draw_rect(Rect2(origin+Vector2(55,100),Vector2(10,2)),Color("#db9951"))
	s.draw_rect(Rect2(origin+Vector2(60,102),Vector2(2,6)),INK)
	# Two lashed barrels, a hatch and the foot of the broken stanchion.
	for i in 2:_barrel(s,origin+Vector2(44+32*i,278))
	_strand(s,origin+Vector2(42,297),origin+Vector2(108,297),3)
	for i in 4:s.draw_rect(Rect2(origin+Vector2(58+i*12,299),Vector2(2,4)),Color("#80452e"))
	s.draw_rect(Rect2(origin+Vector2(186,275),Vector2(52,42)),INK)
	for k in 6:
		s.draw_rect(Rect2(origin+Vector2(190+8*k,279),Vector2(4,34)),Color("#94603e"))
	for k in 3:
		s.draw_rect(Rect2(origin+Vector2(188,281+13*k),Vector2(48,4)),Color("#795031"))
	if beat<0:return
	var block:=origin+Vector2(148,106)
	s.draw_rect(Rect2(block+Vector2(-10,-30),Vector2(20,46)),INK)
	s.draw_rect(Rect2(block+Vector2(-8,-26),Vector2(16,38)),Color("#6e4127"))
	s.draw_rect(Rect2(block+Vector2(-6,-26),Vector2(4,34)),Color("#c79262"))
	s.draw_rect(Rect2(block+Vector2(-12,-30),Vector2(24,8)),INK)
	s.draw_rect(Rect2(block+Vector2(-10,-28),Vector2(20,4)),Color("#bd9164"))
	s.draw_rect(Rect2(block-Vector2(6,6),Vector2(12,14)),Color("#272235"))
	s.draw_rect(Rect2(block-Vector2(4,4),Vector2(8,10)),Color("#acb5af"))
	s.draw_rect(Rect2(block-Vector2(2,2),Vector2(4,6)),INK)
	if beat>=13:
		# Let the freed sounding lead settle beside the coil, clear of the steps.
		var coil:=origin+Vector2(190,158)
		_strand(s,coil,coil+Vector2(27,2),8)
		_strand(s,coil+Vector2(27,2),coil,2)
		_strand(s,coil,coil+Vector2(27,0),-4)
		_strand(s,coil+Vector2(27,0),coil+Vector2(32,23),3)
		s.draw_rect(Rect2(coil+Vector2(28,21),Vector2(8,12)),INK)
		s.draw_rect(Rect2(coil+Vector2(30,23),Vector2(4,8)),Color("#b4bcca"))
	else:
		var near=crew.get("伊内斯",{}).get("pos",origin+Vector2(80,176))
		var far=crew.get("阿澄",{}).get("pos",origin+Vector2(210,176))
		_strand(s,block,near+Vector2(12,-8),17 if beat<7 else 6)
		# Sumi belays her end before calling back to the helm.
		var end:Vector2=far+Vector2(-12,-8) if beat<10 else origin+Vector2(257,160)
		_strand(s,block,end,13 if beat<7 else 4)
	for i in 34:
		var drop:=frame.position+Vector2(2*posmod(67*i-int(clock*18),219),4+2*posmod(i*35+int(clock*98),158))
		s.draw_line(drop,drop+Vector2(-2,8),Color(.75,.86,1.,.34),2)

static func _strand(s:Control,start:Vector2,end:Vector2,sag:int)->void:
	var line:=PackedVector2Array()
	for i in 9:
		var t:=float(i)/8.0
		line.append((start.lerp(end,t)+Vector2.DOWN*sag*4*t*(1-t)).round())
	s.draw_polyline(line,Color("#402525"),4)
	s.draw_polyline(line,Color("#e4ae60"),2)

static func belt(s:Control,crew:Dictionary,beat:int,age:float)->void:
	var sailor:Vector2=crew["浦野新八郎"].pos.round()
	var binder:Vector2=crew["伊内斯"].pos.round()
	var sister:Vector2=crew["阿澄"].pos.round()
	var buckle:Vector2
	if beat==12:
		buckle=(sailor+Vector2(-10,-10)).lerp(binder+Vector2(9,-10),smoothstep(0.,.55,age)).round()
	elif beat==13:
		buckle=binder+Vector2(-10,-9)
	else:
		buckle=(binder+Vector2(-10,-9)).lerp(Vector2(366,213),1. if beat>14 else smoothstep(0.,.48,age)).round()
	var end:=binder+Vector2(-3 if beat>12 else 4,-9)
	s.draw_line(end,buckle,INK,6)
	s.draw_line(end,buckle,Color("#be6336"),2)
	s.draw_rect(Rect2(buckle-Vector2(5,5),Vector2(10,10)),INK)
	s.draw_rect(Rect2(buckle-Vector2(3,3),Vector2(6,6)),GOLD)
	s.draw_rect(Rect2(buckle-Vector2.ONE,Vector2(2,2)),INK)
	if beat>=13 and sister.distance_to(sailor)<37.:
		var grip:=(sailor+sister)*.5-Vector2(0,11)
		s.draw_rect(Rect2(grip-Vector2(7,4),Vector2(15,8)),INK)
		s.draw_rect(Rect2(grip-Vector2(6,2),Vector2(5,4)),Color("#515fc7"))
		s.draw_rect(Rect2(grip+Vector2(2,-2),Vector2(5,4)),Color("#ffac23"))
		s.draw_rect(Rect2(grip-Vector2(2,2),Vector2(5,4)),IVORY)

static func cabin_light(s:Control,at:Vector2,covered:bool,clock:float)->void:
	var glow:=.13+.02*sin(clock*9.1)
	for i in 10:
		var r:=2*(10-i)
		s.draw_rect(Rect2(at-Vector2(2*r,r),Vector2(4*r,2*r)),Color(1,.54,.1,glow*.34))
	s.draw_rect(Rect2(at-Vector2(6,10),Vector2(12,20)),INK)
	s.draw_rect(Rect2(at-Vector2(4,6),Vector2(8,12)),Color("#d56e18"))
	s.draw_rect(Rect2(at-Vector2(2,4),Vector2(4,8)),Color("#fff5a6"))
	if covered:
		s.draw_rect(Rect2(at-Vector2(8,10),Vector2(16,4)),Color("#efe1c0"))
		s.draw_rect(Rect2(at-Vector2(8,8),Vector2(4,12)),Color("#d6bc9f"))

# Two visits to the same river crossing. Use the MD Chinese town atlas and
# the stage's two-times pixel grid. Local origin is the north-west bank.
const RIVER = preload("res://art/towns/port_95.png")
static func _tile(s:CanvasItem,p:Vector2,id:int,tint:=Color.WHITE)->void:
	s.draw_texture_rect_region(RIVER,Rect2(p,Vector2(32,32)),Rect2((id&15)*16,(id>>4)*16,16,16),tint)

const BANK_ROWS:=[
		"10105051525354101050515253541010",
		"101058595a5b5c121058595a5b5c1210",
		"1010575f676f701210575f676f701210",
		"10105d56895d5e11105d56895d5e1110",
		"1c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1c",
		"373737373737371c1c37373737373737",
		"4b4b4b4b4b4b4b41414b4b4b4b4b4b4b",
		"4b4b4b4b4b4b4b41414b4b4b4b4b4b4b",
		"4b4b4b4b4b4b4b41414b4b4b4b4b4b4b",
		"1c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1c",
		"1c1c1c1c1c1c1c1c1c1c1c1c1c1c1c1c",
		"101010101010101c1c10101010101010"]
static func crossing(s:CanvasItem,time:float,evening:bool)->void:
	var base:=Vector2(224,29)
	for y in BANK_ROWS.size():
		var cells:PackedByteArray=BANK_ROWS[y].hex_decode()
		for x in cells.size():
			var modulate:=Color("#bec8e2") if cells[x]==0x1c else Color("#efdecb")
			if x>8 and y<4 and cells[x]>=0x50:modulate=Color("#bcd6f0")
			_tile(s,base+Vector2(x,y)*32,cells[x],modulate)
	for x in [0,9]:
		s.draw_rect(Rect2(base+Vector2(x*32,284),Vector2(224,4)),Color("#1a173c"))
		s.draw_rect(Rect2(base+Vector2(x*32,288),Vector2(224,2)),Color("#e4cd88"))
	for k in 15:
		var x:=posmod(k*37+floori(time*5),198)+6
		var y:=196+(k*22)%82
		var p:=base+Vector2(x+288*(k%2),y)
		if (floori(time*3)+k)%5<3:
			s.draw_rect(Rect2(p,Vector2(8,2)),Color("#617ba7"))
			s.draw_rect(Rect2(p+Vector2(4,2),Vector2(8,2)),Color("#32508c"))
	# Lacquer rails and stone caps run along the planks, outside the path.
	for x in [222,288]:
		var edge:=base+Vector2(x,178)
		s.draw_rect(Rect2(edge,Vector2(6,114)),INK)
		s.draw_rect(Rect2(edge+Vector2(2,0),Vector2(2,112)),SEAL)
		for y in [0,36,72,108]:
			var post:=edge+Vector2(-2,y)
			s.draw_rect(Rect2(post,Vector2(10,14)),INK)
			s.draw_rect(Rect2(post+Vector2(2,2),Vector2(6,10)),RED)
			s.draw_rect(Rect2(post+Vector2(2,2),Vector2(6,4)),IVORY)
			s.draw_rect(Rect2(post+Vector2(2,6),Vector2(2,6)),TEAK)
	if evening:s.draw_rect(Rect2(base,Vector2(512,384)),Color("#40245866"))
	for x in [82,174,306,398]:
		var p:=base+Vector2(x,58)
		s.draw_rect(Rect2(p+Vector2(4,0),Vector2(2,32)),INK)
		s.draw_rect(Rect2(p+Vector2(2,6),Vector2(6,18)),INK)
		s.draw_rect(Rect2(p+Vector2(0,8),Vector2(10,14)),RED)
		s.draw_rect(Rect2(p+Vector2(2,8),Vector2(6,12)),SEAL)
		s.draw_rect(Rect2(p+Vector2(2,10),Vector2(4 if evening else 2,8)),IVORY if evening else GOLD)
