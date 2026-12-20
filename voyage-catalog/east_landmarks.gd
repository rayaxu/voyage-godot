extends RefCounted
## Additional street details live in the map's 16 px tile space. Each period
## is baked once with its own palette, behind pedestrians, never over the door.
const REED := 0x5b
const HOMES := [Vector2i(13,5),Vector2i(20,6),Vector2i(18,13),Vector2i(24,17),Vector2i(11,18)]

static func address(port:int,slot:int)->String:
	match Vector2i(port,slot):
		Vector2i(136,6):return "官署（公会）"
		Vector2i(135,6):return "转呈处（公会）"
		Vector2i(131,2):return "船行（造船厂）"
	return ""

static func settlement_rows(original:Array)->Array:
	# No inactive tavern, market, bank, guild or outfitter signs on the beach.
	var rows:=original.duplicate()
	for cell in HOMES:
		# Replace both the sign at the eaves and the dark opening of the
		# cloned shop. Only the three public buildings have thresholds.
		for dy in [0, 2]:
			var row: String = rows[cell.y + dy]
			var tile := REED if dy == 0 else 0x5e
			rows[cell.y + dy] = row.left(cell.x * 2) + ("%02x" % tile) + row.substr(cell.x * 2 + 2)
	return rows

const COLORS := {
	"o":"211715","u":"382418","b":"71401d","c":"ae6b2d","g":"e9ae47","l":"ffe4a4",
	"w":"fff4d2","r":"aa241c","s":"ed4f21","m":"660f0a","a":"223155","d":"141e3d",
	"p":"455886","h":"798fc1","i":"d0d4bc","t":"206260","v":"409583","k":"142e30"
}
const LANTERN := [
	"...u...","..ogo..",".mssrm.","mslsrrm","mslsrrm","mslsrrm",".srrrm.","..ogo..","...r...","..srr..","..r.r.."
]
const SEAL := [
	"....l....","ggggggggg","g........","g..g...g.","g.g.ggggg","ggg....g.","g.g..g.g.","g.g....g.","g.g...gg."
]
const ROLL := [
	".ooooooo.","oglllllgo",".owiiibo.",".oiawibu.",".owiiibu.",".oiawibu.",".owiiibu.",".oiiribu.","oglllllgo",".ooooooo."
]
const WAVE := [
	"......iww..","....iwii...","...iwi..i..","..iwih.....","..iwi....hi",".hii...hii.","ii..ihiw..h","..ihi...hii"
]
const SHELL := [
	"...ollllo...","..olcggclo..",".olgcggcglo.","olgclgglcglo","olgclgglcglo",".olgcggcglo.","..olcggclo..","...ogllgo...","....oooo...."
]
var surface:Image
var ink:Dictionary
var night:=false

# The original signposts include a square of the source street. Only
# transfer the wood when the ground is different in the new towns.
static func finish_facades(sheet: Image, atlas: Image, id: String, tiles: PackedByteArray) -> void:
	var wood: Rect2i
	var courtyard := false
	match id:
		"port_130", "port_135", "port_136", "port_137", "port_140":
			wood = Rect2i(5 * 16 + 5, 7 * 16, 6, 6)
			courtyard = true
		"port_131", "port_132", "port_138", "port_139":
			wood = Rect2i(9 * 16 + 6, 6 * 16, 4, 9)
		"port_144":
			wood = Rect2i(5, 6 * 16, 6, 8)
		_: return
	for i in range(tiles.size() - 32):
		var cell := Vector2i(i % 32, i >> 5) * 16
		if tiles[i] > 0 and tiles[i] < 16 and tiles[i + 32] in [0x10, 0x16, 0x1c, 0x33, 0x37]:
			sheet.blit_rect(atlas, wood, cell + Vector2i(wood.position.x % 16, 16))
		elif courtyard and tiles[i] == 0x6e and tiles[i - 1] == 0x6a and tiles[i + 1] == 0x6c:
			# A continuous red wall between the two round windows. Use
			# the native plaster and foundation strip in the current light.
			for dx in [4, 8, 12]:
				sheet.blit_rect(atlas, Rect2i(14 * 16, 6 * 16, 4, 16), cell + Vector2i(dx, 0))


static func render(sheet:Image,id:String,period:String)->void:
	if id not in ["port_94","port_95","port_131","port_135","port_136","port_122","quay_122"]:return
	var artist:=new()
	artist.surface=sheet
	var light:Color={"dawn":Color(0.82,0.76,0.75),"dusk":Color(0.87,0.63,0.46),"night":Color(0.36,0.39,0.61)}.get(period,Color.WHITE)
	artist.night=period=="night"
	artist.ink={}
	for key in COLORS:artist.ink[key]=Color(COLORS[key])*light
	match id:
		"port_131":artist.boatyard(72,336)
		"port_94":artist.temple(272,96)
		"port_95":artist.temple(416,224)
		"port_135":
			artist.court(232,144,false)
			# The northwest temple has an actual entrance at (3,9).
			artist.temple(16,128)
		"port_136":artist.court(168,160,true)
		"quay_122":artist.trail(296,32,true)
		"port_122":
			artist.trail(168,416,false)
			artist.meeting(120,240)
			artist.dock(248,384)

func box(x:int,y:int,width:int,height:int,key:String)->void:
	surface.fill_rect(Rect2i(x,y,width,height),ink[key])

func stamp(x:int,y:int,rows:Array,lit:=false)->void:
	for j in rows.size():
		for i in rows[j].length():
			var key:String=rows[j][i]
			if key==".":continue
			var color:Color=ink[key]
			if lit and night and key in ["s","r","l","g"]:color=Color(COLORS[key])
			surface.set_pixel(x+i,y+j,color)

func temple(x:int,y:int)->void:
	box(x,y,16,16,"u")
	box(x+1,y+1,14,14,"g")
	box(x+2,y+2,12,12,"d")
	stamp(x+2,y+2,[".....l......","....glg.....","..ggllllg...","...gwwlg....","....gll.....",".ggllllllg..","..lgwwlgl...","...gllgg....","ggllllllllgg","..lgllggl...","..g.g..gg...","..ggggggg..."],true)

func court(x:int,y:int,capital:bool)->void:
	var width:=18 if capital else 14
	var top:=y-29 if capital else y-31
	var border:="g" if capital else "i"
	box(x-width-1,top-1,width*2+2,17,"o")
	box(x-width,top,width*2,14,"b")
	box(x-width,top,width*2,1,"l")
	box(x-width+1,top+1,width*2-2,12,border)
	box(x-width+2,top+2,width*2-4,10,"d" if capital else "k")
	for side:int in [-1,1]:
		var px:=x+side*(width-6)
		var tint:="g" if capital else "v"
		for h in 3:
			box(px-2+h,top+6-h,1,1,tint)
			box(px+2-h,top+6-h,1,1,tint)
			box(px-2+h,top+6+h,1,1,tint)
			box(px+2-h,top+6+h,1,1,tint)
		box(px,top+6,1,1,border)
		var pole:=x+side*(width+4)
		box(pole-1,top+9,3,2,"o")
		box(pole,top+10,1,4,"u")
		if capital:stamp(pole-3,top+13,LANTERN,true)
		else:
			box(pole-3,top+12,7,14,"k")
			box(pole-2,top+12,5,13,"t")
			box(pole-2,top+13,1,11,"v")
			box(pole-2,top+22,5,1,"i")
			stamp(pole-1,top+15,[".i.","i.i",".i.","i.i",".i."])
	stamp(x-4,top+3,SEAL if capital else ROLL)

func boatyard(x:int,y:int)->void:
	var low:=y-17
	box(x-15,low-1,48,3,"d")
	box(x-16,low,49,1,"c")
	for j in 3:
		var edge:=x-13+j*14
		box(edge,low+1,14,9,"d")
		box(edge,low+1,13,8,"a")
		box(edge+1,low+2,1,7,"p")
		box(edge+2,low+7,10,1,"h")
		box(edge+4,low+2,5,1,"i")
		box(edge+5,low+3,3,2,"i")
		box(edge+6,low+5,1,1,"i")
	box(x+31,y-43,3,38,"o")
	box(x+31,y-43,1,38,"c")
	box(x+32,y-42,16,2,"u")
	box(x+33,y-41,14,1,"g")
	box(x+34,y-40,12,23,"d")
	box(x+34,y-40,11,22,"a")
	box(x+34,y-40,1,22,"h")
	box(x+35,y-39,10,1,"i")
	stamp(x+34,y-35,WAVE)
	box(x+35,y-21,10,1,"h")

func meeting(x:int,y:int)->void:
	# The meeting house retains the same usable entrance as the shelter.
	for n in 2:
		var yy:=y-47+n*4
		box(x-39,yy,62,3,"u")
		for k in 15:
			var xx:=x-38+k*4
			box(xx,yy+1,3,1,"i" if k%2==0 else "r")
			box(xx+1,yy+2,1,1,"l")
	for post in [x-17,x+12]:
		box(post,y-32,5,31,"o")
		box(post+1,y-32,3,30,"b")
		box(post+1,y-31,1,29,"g")
		for dy in [7,9,23,25]:box(post,y-dy,5,1,"i")
	box(x-8,y-48,16,16,"b")
	box(x-7,y-47,14,14,"k")
	stamp(x-6,y-44,SHELL)

func dock(x:int,y:int)->void:
	for post in [x-22,x+18]:
		box(post,y-32,4,32,"o")
		box(post+1,y-32,2,31,"b")
		box(post+1,y-30,1,27,"g")
		for yy in [6,8,26,28]:box(post,y-yy,4,1,"i")
	box(x-24,y-32,48,4,"o")
	box(x-23,y-31,46,1,"g")
	box(x-22,y-30,44,1,"b")
	for ix in 7:
		var xx:=x+9+ix
		box(xx,y-25+ix,1,5,"c")
		box(xx,y-25+ix,1,1,"l")
		box(x+15-ix,y-25+ix,1,4,"u")
		box(x+15-ix,y-25+ix,1,1,"g")
	for j in 3:
		box(x-18,y-6+j*2,10,2,"u")
		box(x-18,y-6+j*2,9,1,"c")
		box(x-18,y-6+j*2,2,1,"l")

# The signs use the same tile scale as the quay office. The player can read
# the symbol above them looking north, or below their boots looking south.
func trail(x:int,y:int,inland:bool)->void:
	var top:=y-26 if inland else y-22
	if inland:
		# Worn sand through the grass, tapering toward the north edge.
		for i in 54:
			var half:=4+int(i/8.0)
			for j in range(-half,half+1):
				var p:=absi(i*83+j*37+i*j*7)%19
				if absi(j)==half and p<14 or i>48 and p<(i-48)*3:continue
				var c:Color=ink["l" if p<3 else ("c" if p==6 else "g")]
				surface.set_pixel(x+j,i,surface.get_pixel(x+j,i).lerp(c,0.8))
	for dx:int in [-10,9]:
		box(x+dx-2,y-3,6,3,"u")
		box(x+dx-1,y-4,4,3,"b")
		box(x+dx-1,top-1,3,y-top-1,"o")
		box(x+dx,top,1,y-top-3,"c")
		box(x+dx-1,top,2,1,"l")
		box(x+dx-1,top+3,3,2,"g")
	box(x-13,top+1,25,12,"u")
	box(x-13,top,25,1,"o")
	box(x-12,top+1,23,1,"l")
	box(x-12,top+2,23,10,"b")
	box(x-11,top+2,21,9,"d")
	box(x-11,top+2,21,1,"p")
	if inland:
		stamp(x-10,top+3,["....l....","...lgg...","..lgggg..",".lgggggg.","ggiiiiiig","..widii..","..widii..","..lidgg.."])
	else:
		stamp(x-10,top+3,["...lll...","...g.g...","..llggg..","....l....","g...l...g","gg..g..gg",".gg.g.gg.","...ggg..."])
	var arrow:=["...l...","..lgg..",".lgggg.","lgggggg","..lgg..","..lgg..","..ggg.."]
	if not inland:arrow.reverse()
	stamp(x+2,top+3,arrow,true)
