extends RefCounted
const Art=preload("res://hd/bank.gd")
const Rooms=preload("res://hd/rooms.gd")
const People=preload("res://hd/people.gd")
const Roster=preload("res://hd/performers.json")
const MAPPING={"rice_room":"sakai_manor","yingtian_hall":"quanzhou_pier","lantern":"nagasaki_pier"}
const SpriteBody=preload("res://hd/body.gd")
const EAST_NAMES={"sailor":"oldhand","ming":"ming","urano":"urano"}
static var locations={}
static func find_region(t):
	if locations.is_empty():
		for key in Art.TOWNS.data:
			var item=Art.TOWNS.data[key]
			locations[int(item.get("id",-1))]=Rooms.district(key)
	var index:int=int(t.scene.get("port",-1))
	if index>=0 and locations.has(index):return locations[index]
	if t.place=="rice_room":return "japan"
	if t.place=="yingtian_hall" or t.place=="quanzhou_pier":return "ming"
	if t.place.begins_with("nagasaki") or t.place.begins_with("sakai"):return "japan"
	return Rooms.district(Art.locality)

static func scene_key(t)->String:
	if t._bindery():return "drama_lisbon"
	if t.place=="quanzhou_pier" and t.scene.get("printed",false):return "drama_woodblocks"
	if t.place=="yingtian_hall" or (t.place=="quanzhou_pier" and t.scene.get("voyage_key","")=="ming4"):return "drama_yamen"
	var base:String=MAPPING.get(t.place,t.place)
	return Rooms.asset_for(find_region(t),base)

static func scene(t,area:Rect2,tint:Color)->bool:
	if not Art.on:return false
	var key:String=scene_key(t)
	if key=="":return false
	var tex=Art.load_sheet(key)
	if tex==null:return false
	var dim:Vector2=tex.get_size()
	var clip:Vector4=Rooms.box(key)
	var full:=Rect2(dim*Vector2(clip.x,clip.y),dim*Vector2(clip.z,clip.w))
	var cut:=full.intersection(Rect2(Vector2.ZERO,dim))
	var pos:=Rect2(area.position+area.size*(cut.position-full.position)/full.size,area.size*cut.size/full.size)
	t.draw_texture_rect_region(tex,pos,cut,tint)
	return true

static func actor(t,key:String,pos:Vector2,dir:String,step:int)->bool:
	if not Art.on or not Art.illustrated_walkers:return false
	var id:String=EAST_NAMES.get(key,key)
	if not Roster.data.casts.has(id):return false
	var pinned:=id=="tang"
	var char_info:Dictionary=Art.pose_key(id,dir==("left" if pinned else "right"))
	var horizontal:bool=dir in ["left","right"]
	var stride:bool=step>=0 and step%2==1
	var extra:bool=not horizontal and step>=0 and step%4==3
	var other_boot:bool=extra and Art.round_walkers and Art.ROUND.data.stride.has(id)
	var mirror:bool=(dir=="right" if horizontal else ((extra and not other_boot)!=pinned))
	if other_boot:
		char_info=Art.pose_key(id,false,true)
	var sheet:String=char_info.sheet
	var frame:int=int(char_info.first)+(4 if horizontal else 2 if dir=="up" else 0)+int(stride)
	var clips:Array=Art.pose_rects(sheet)
	var face:=Art.atlas(sheet,frame,clips)
	if not face:return false
	var unit:float=35.8 if id in ["ming","urano","otto"] else 33.8 if id not in ["sumi","tang"] else 32.6
	var h:float=unit+(0. if stride else .5)
	var w:float=h*face.get_width()/face.get_height()
	var pivot:float=float(clips[frame][4])
	var r:=Rect2(pos.x-w*(1.-pivot if mirror else pivot),pos.y-h,w,h)
	var cap_flip:=pinned and not horizontal
	var cap_x:=pos.x-w*(1.-pivot if cap_flip else pivot)
	for f in 3:
		var oval:=PackedVector2Array()
		for j in 14:
			var corner:float=TAU*float(j)/14.
			oval.append(pos-Vector2(0,1)+Vector2(cos(corner),sin(corner))*Vector2(6.+f*2.,1.52+f*.72))
		t.draw_colored_polygon(oval,Color(.075,.058,.081,.15-.03*f))
	SpriteBody.ink_pose(t,face,r,mirror,cap_flip,int(clips[frame][5]),cap_x,Color.WHITE)
	return true

## The room, scenery and painterly props respect the original actor marks.
## Additional light and water flecks never obscure the path along the bridge.
static func caption(t,origin:Vector2,city:String)->bool:
	if not Art.on or not Art.load_sheet("drama_yamen"):return false
	var text="府天应" if city=="应天" else "府波宁"
	var pos=origin+Vector2(170,38.65)
	t.draw_string(t.get_theme_default_font(),pos+Vector2(.61,.95),text,HORIZONTAL_ALIGNMENT_CENTER,78.,16,Color("#512711"))
	t.draw_string(t.get_theme_default_font(),pos,text,HORIZONTAL_ALIGNMENT_CENTER,78.,16,Color("#ffde7c"))
	return true

static func table(t,printshop:bool=false)->bool:
	if not Art.on:return false
	var book=Art.load_sheet("drama_bindery")
	if not book:return false
	var size=Vector2(71,47)
	var pos=Vector2(480,0)
	pos.y=252.5 if printshop else 300.0
	var area=Rect2(pos-size*.5,size)
	for j in range(1,5):
		t.draw_rect(Rect2(area.position+Vector2(3+j,9+j*.88),size-Vector2(7,10)),Color(.069,.027,.019,.135))
	t.draw_texture_rect(book,area,false,Color("#f1d2ae") if printshop else Color.WHITE)
	return true

static func crossing(t,seconds:float,evening:bool)->bool:
	if not Art.on:return false
	var backdrop=Art.load_sheet("drama_causeway")
	if not backdrop:return false
	var corner=Vector2(224,29)
	var size=Vector2(512,384)
	t.draw_texture_rect(backdrop,Rect2(corner,size),false,Color(.644,.623,.781) if evening else Color.WHITE)
	for k in 46:
		var y=195.+float((37*k)%76)
		var x=fposmod(59.*k+seconds*(5.3+float(k%7)*.55),196.)+11.
		var h=sin(k*4.72+seconds*(1.15+k%4*.217))
		if h<.2:continue
		if k%2==0:x+=291.
		var p=corner+Vector2(x,y+sin(1.26*seconds+float(k))*1.4)
		var off=Vector2(2.1+7.27*h,.59*sin(seconds+k))
		var middle=p+off*.5+Vector2(0.,-.67)
		var bright=Color(1.,.823,.534,.48*h) if evening else Color(.964,.991,1.,.595*h)
		t.draw_polyline(PackedVector2Array([p,middle,p+off]),bright,.74+h*.36,true)
	if evening:
		for i in 4:
			var lamp=corner+Vector2([99,198,312,411][i],80)
			var glow=.85+.03*cos(seconds*4.3+i)
			for ring in range(10,0,-1):
				t.draw_circle(lamp,4.1*ring,Color(1.,.571,.182,.0127*glow))
			t.draw_circle(lamp,4.35,Color(1.,.871,.456,.447*glow),true,-1,true)
	return true
