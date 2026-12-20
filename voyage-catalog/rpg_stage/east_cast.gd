extends RefCounted
## Original 16 x 16 cast. The top and front are lit. Shoulder, hem and foot
## travel are applied to indexed rows to keep the left/right gait in sync.
const DRAWINGS=preload("res://data/east_cast.json")
const RESIDENTS=preload("res://data/street_cast.json")
const DIRS:=["down","up","left","right"]

# The two stride poses are drawn as contiguous rows. The loose sleeve
# travels with the hand; the skirt closes above the trailing heel.
static func _stride(row:String, y:int, lead:bool, profile:bool, long_skirt:bool)->String:
	if y>=14:
		if long_skirt:
			if y==15:return "..kkkkkk..kkk..." if lead else "...kkk..kkkkkk.."
			return ("..kk"+row.substr(4,7)+"kk..." if lead else "...kk"+row.substr(4,7)+"kk..")
		if profile:
			if y==14:return "...khhk.khhk...." if lead else "....khhk.khhk..."
			return "..kkkkk..kkkk..." if lead else "...kkkk..kkkkk.."
		if y==14:return "...khhkkkkkk...." if lead else "....kkkkkhhk...."
		return "...kkkk........." if lead else "........kkkk...."
	if profile:
		if y==12:
			return "..kptk"+row.substr(6,6)+"...." if lead else "....k"+row.substr(5,5)+"ptk..."
		if y==11:
			return "..k"+row[5]+row.substr(4,8)+"...." if lead else row.substr(0,11)+row[6]+"k..."
	elif y in [10,11,12]:
		if lead:
			return row.substr(1,3)+row[3]+row.substr(4,12)
		return row.substr(0,12)+row[11]+"k.."
	return row

static func sheet(id:String)->Texture2D:
	var actor: Dictionary = RESIDENTS.data[id] if id.begins_with("street_") else DRAWINGS.data[id]
	var long_skirt := id in ["ines","tang"] or bool(actor.get("skirt",false))
	var palette:={"k":Color("#242424"),"W":Color.WHITE,"p":Color("#ffda91"),"t":Color("#da9149")}
	if actor.has("skin"):
		var sun: PackedStringArray = actor.skin.split(" ")
		palette.p = Color(sun[0])
		palette.t = Color(sun[1])
	var tones:PackedStringArray=actor.palette.split(" ")
	for i in tones.size():palette["hlABCgGfF"[i]]=Color(tones[i])
	var atlas:=Image.create(48,64,false,Image.FORMAT_RGBA8)
	for n in 4:
		var profile:=n>=2
		var rows:Array=actor["right" if profile else DIRS[n]]
		for col in 3:
			var step:=col!=0
			var lead:=col==1
			var offset:=Vector2i(col*16,n*16)
			for y in 16:
				var row:String=rows[y]
				if step:row=_stride(row,y,lead,profile,long_skirt)
				assert(row.length()==16,id+" row "+str(y))
				for x in 16:
					var ink:=row[x]
					if ink==".":continue
					atlas.set_pixelv(offset+Vector2i(15-x if n==2 else x,y),palette[ink])
	return ImageTexture.create_from_image(atlas)
