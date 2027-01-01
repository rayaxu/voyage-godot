extends RefCounted
## Texture data is kept in unmodified source sheets and sampled by region.
const TOWNS = preload("res://hd/towns.json")
const RECTS = preload("res://hd/facade_rects.json")
static var _items := {}
static var _regions := {}
const CAPACITY=40
static var _used:={}
# A full roster can reference more than 40 sheets at once. Reuse a
# texture the row is still drawing even if the LRU has dropped its copy.
# Weak references never pin extra sheets after the rows have closed.
static var _visible_pages:={}
static var _evicted_pages:=0
static func reset():
	_visible_pages.clear()
	_evicted_pages=0
	_used.clear()
	_regions.clear()
	_items.clear()
static func _touch(key:String):
	_used[key]=Engine.get_process_frames()
	if _used.size()>CAPACITY:
		var cold:=""
		var age:int=Engine.get_process_frames()+1
		for k:String in _used:
			if _used[k]<age and k!=key:
				cold=k
				age=_used[k]
		if cold=="":return
		_used.erase(cold)
		if cold.begins_with("p26_") or cold.begins_with("ff_") or cold.begins_with("k8_"):
			_visible_pages[cold]=weakref(_items[cold])
			_evicted_pages+=1
			if _evicted_pages>=32:
				_evicted_pages=0
				for page in _visible_pages.keys():
					if _visible_pages[page].get_ref()==null:_visible_pages.erase(page)
		_items.erase(cold)
		for a:String in _regions.keys():
			if a.begins_with(cold+":"):_regions.erase(a)
static var on := true
static var period := -1
## A–E keep their original settings values. E2 shares the E pigments and
## wake, with its own wind-responsive mix of short waves and highlights.
const SEA_CODES := ["A", "B", "C", "D", "E", "E2", "E3", "E4", "E5"]
const CLEAR_SEA := 5
const DEFAULT_OCEAN := CLEAR_SEA
static var ocean := DEFAULT_OCEAN
static func palette_for(index:int) -> int:
	return 4 if is_open_water(index) else index

static func is_open_water(index:int) -> bool:
	return index>=CLEAR_SEA and index<SEA_CODES.size()
static var sea_light := 1
static var cues := 2
static var tactics_ink:=0
static var course_dial:=0
static var hold_style:=0
static var rubbing_style:=0
# Independent display switches. These never change an actor or portrait ID.
# Keep 0 (current), 1 (native) and 2 (legacy) stable. The additional
# art editions share every game ID. Only the actual painting changes.
const FOLIOS=preload("res://hd/folios.json")
const VOLUME=preload("res://hd/logbook_1228.json")
static var paint_battle:=true
static var paint_finds:=true
static func journal(key:String):
	var pair:Array=VOLUME.data.locations.get(key,[])
	if pair.size()!=2:return null
	return atlas(pair[0],int(pair[1]),VOLUME.data.page[pair[0]])
const PAINTINGS=["c","","","a","b","d","e","f"]
const PAINT_NAMES=["C　厚水粉","原有像素","初版手绘","A　精绘像素","B　赛璐璐","D　钢笔淡彩","E　日系油画","F　航海绘本"]
const PAINT_ORDER=[7,3,4,0,5,6,1,2]
static var portrait_style:="f"
const ROUND=preload("res://hd/rounds.json")
const ACTORS=preload("res://hd/performers.json")
static var round_walkers:=true
static var round_faces:=true
static var illustrated_walkers := true
static var illustrated_faces := true
static func walk_index()->int:
	return 1 if not illustrated_walkers else 0 if round_walkers else 2
static func face_index()->int:
	if not illustrated_faces:return 1
	if not round_faces:return 2
	return maxi(PAINTINGS.find(portrait_style),0)
static func set_face_index(index:int):
	if index<0 or index>=PAINTINGS.size():return
	illustrated_faces=index!=1
	if index!=1:round_faces=index!=2
	if not PAINTINGS[index].is_empty():portrait_style=PAINTINGS[index]
static func painted_pose(key:String):
	if portrait_style=="c" or not round_faces or not illustrated_faces or key=="oracle/basra":return null
	if portrait_style=="f":return journal(key)
	var pair:Array=FOLIOS.data.variants.get(portrait_style,{}).get(key,[])
	if pair.size()!=2 or not FOLIOS.data.page.has(pair[0]):return null
	return atlas(pair[0],int(pair[1]),FOLIOS.data.page[pair[0]])
static func pose_key(key:String,other_side:=false,second_step:=false)->Dictionary:
	if round_walkers and ROUND.data.casts.has(key):
		if second_step and ROUND.data.stride.has(key):return ROUND.data.stride[key]
		if other_side and ROUND.data.opposite.has(key):return ROUND.data.opposite[key]
		return ROUND.data.casts[key]
	if other_side and ACTORS.data.opposite.has(key):return ACTORS.data.opposite[key]
	return ACTORS.data.casts[key]
static func pose_rects(sheet:String)->Array:
	if ROUND.data.rects.has(sheet):return ROUND.data.rects[sheet]
	return ACTORS.data.rects[sheet]
static func desk_key(key:String)->Dictionary:
	if round_walkers and ROUND.data.stationary.has(key):return ROUND.data.stationary[key]
	return ACTORS.data.stationary[key]
const REALISTIC_TACTICS := false
static var locality := "lisbon"
static var captain := "joao"

const STAMP=0x35424856
static var fast_texture:=true
static var force_uncompressed:=false
static var cast_events=false
static var measurements=[]
static var decoded:=0
static var paged:=0
static func _unpack(key:String)->Image:
	if not fast_texture:return null
	var name="res://hd/gpu/"+key+".hbt"
	if not FileAccess.file_exists(name):return null
	var file=FileAccess.open(name,FileAccess.READ)
	if file==null or file.get_length()<60 or file.get_32()!=STAMP:return null
	var width=file.get_32()
	var height=file.get_32()
	var format=file.get_32()
	var length=file.get_32()
	var codec=file.get_32()
	if width<1 or height<1 or width>8192 or height>8192:return null
	if format not in [Image.FORMAT_RGBA8,Image.FORMAT_BPTC_RGBA] or codec!=1 or length>268435456 or length<16:return null
	if OS.has_feature("editor"):
		# Editor runs honour a newer or manually replaced source without
		# baking. Releases only carry the checked, pre-mipmapped sheet.
		var source="res://hd/media/"+key+".bin"
		if FileAccess.file_exists(source) and FileAccess.get_modified_time(source)>FileAccess.get_modified_time(name):
			if FileAccess.get_md5(source)!=file.get_buffer(32).get_string_from_ascii():return null
	file.seek(56)
	var size=file.get_32()
	if size+60!=file.get_length():return null
	var raw=file.get_buffer(size).decompress(length,FileAccess.COMPRESSION_ZSTD)
	if raw.size()!=length:return null
	var sheet=Image.create_from_data(width,height,true,format,raw)
	if not sheet or sheet.is_empty():return null
	if sheet.is_compressed() and (force_uncompressed or not RenderingServer.has_os_feature("bptc")):
		if sheet.decompress()!=OK:return null
	return sheet

static func load_sheet(key: String) -> Texture2D:
	if _items.has(key):
		_touch(key)
		return _items[key]
	if _visible_pages.has(key):
		var held:Texture2D=_visible_pages[key].get_ref()
		_visible_pages.erase(key)
		if held!=null:
			_items[key]=held
			_touch(key)
			return held
	var t=Time.get_ticks_usec() if cast_events else 0
	var source=_unpack(key)
	var cached=source!=null
	if cached:paged+=1
	else:
		var path:="res://hd/media/"+key+".bin"
		if not FileAccess.file_exists(path):return null
		var raw:=FileAccess.get_file_as_bytes(path)
		source=Image.new()
		if source.load_png_from_buffer(raw)!=OK:
			push_error("Cannot decode the HD atlas "+key)
			return null
		source.generate_mipmaps()
		decoded+=1
	var image:=ImageTexture.create_from_image(source)
	if cast_events:measurements.append([Engine.get_process_frames(),key,cached,(Time.get_ticks_usec()-t)/1000.])
	_items[key]=image
	_touch(key)
	return image
static func atlas(key: String, pos: int, rects: Array) -> Texture2D:
	var hash_key:=key+":"+str(pos)
	if _regions.has(hash_key):
		_touch(key)
		return _regions[hash_key]
	if pos<0 or pos>=rects.size():return null
	var base:=load_sheet(key)
	if base==null:return null
	var bounds:Array=rects[pos]
	var clip:=AtlasTexture.new()
	clip.atlas=base
	clip.filter_clip=true
	clip.region=Rect2(bounds[0],bounds[1],bounds[2],bounds[3])
	_regions[hash_key]=clip
	return clip

# Retain the dark field and warm gilding of the two hand-painted ports.
# This applies only to the little sign at the door, never the walls/foliage.
static func sign_tint(phase:int)->Color:
	return [Color(.94,.957,1.),Color.WHITE,Color(1.,.898,.883),Color(.87,.79,.747)][clampi(phase,0,3)]

static func tint(clock: int) -> Color:
	return [Color(.885,.934,.997),Color(1.,.998,.978),Color(1.,.87,.84),Color(.437,.526,.733)][clampi(clock,0,3)]

static func town(key: String) -> Dictionary:
	return TOWNS.data.get(key,{})
