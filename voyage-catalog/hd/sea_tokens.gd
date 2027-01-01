extends RefCounted
## The six bearing drawings already face their cell. The map remains
## nearest-filtered for the MD symbols. Cache a filtered texture at the
## final pixel pitch so the rigging survives a 32-pixel display.
const Art = preload("res://hd/bank.gd")
const Pixel = preload("res://md_pixel_display.gd")
const Ships = preload("res://hd/flotilla.gd")
const Badges = preload("res://md_battle_tiles.gd")
const Effects = preload("res://hd/battle.gd")
# Each model has its own lossless six-cell page. Page eviction only
# limits decoded memory. Already scaled tiles live in a separate LRU
# and the number of ships in a battle is independent of either cache.
const PAGE_LIMIT := 20
const TILE_LIMIT := 180
static var _sheets: Dictionary = {}
static var _tiles: Dictionary = {}

static func target_key(model:String,face:int)->String:
	if not Art.on or not Art.paint_battle or model.is_empty():return ""
	var key := "ship/%s/%d" % [Ships.resolve(model),posmod(face,6)]
	return key if Art.VOLUME.data.locations.has(key) else ""

static func chart_model(record:Dictionary)->String:
	# Use the actual vessel, including named variants, before the
	# conventional large/small defaults used by scripted encounters.
	for field in ["type","model","name"]:
		var value:=str(record.get(field,""))
		if value.is_empty():continue
		var resolved:=Ships.resolve(value)
		if not resolved.is_empty():return resolved
	return "md_ship_10" if int(record.get("crew_max",0))>=180 else "carrack"

static func _page(name:String)->Image:
	var atlas:Image=_sheets.get(name)
	if atlas==null:
		atlas=Art._unpack(name)
		if atlas==null:return null
		atlas.clear_mipmaps()
		if _sheets.size()>=PAGE_LIMIT:_sheets.erase(_sheets.keys()[0])
	else:
		_sheets.erase(name)
	_sheets[name]=atlas
	return atlas

static func piece(key:String,px:int)->Texture2D:
	if px<1 or px>256 or not key.begins_with("ship/"):return null
	var pair:Array=Art.VOLUME.data.locations.get(key,[])
	if pair.size()!=2 or not str(pair[0]).begins_with("ff_v29_navy_"):return null
	var token:=key+"/"+str(px)
	var texture:Texture2D=_tiles.get(token)
	if texture!=null:
		_tiles.erase(token)
		_tiles[token]=texture
		return texture
	var atlas:=_page(pair[0])
	if atlas==null:return null
	var row:Array=Art.VOLUME.data.page[pair[0]][int(pair[1])]
	var rect:=Rect2i(int(row[0]),int(row[1]),int(row[2]),int(row[3]))
	var sprite:=atlas.get_region(rect)
	if px!=rect.size.x:sprite.resize(px,px,Image.INTERPOLATE_LANCZOS)
	texture=ImageTexture.create_from_image(sprite)
	if _tiles.size()>=TILE_LIMIT:_tiles.erase(_tiles.keys()[0])
	_tiles[token]=texture
	return texture

static func draw_unit(map:Control,model:String,bearing:int,center:Vector2,cell:float)->bool:
	var key:=target_key(model,bearing)
	if key.is_empty():return false
	var pitch:=Pixel.target_scale(map)
	var size:=clampi(roundi(cell*pitch*1.034),12,256)
	var image:=piece(key,size)
	if image==null:return false
	# A CanvasItem's draw list can outlive the tile cache. Keep a reference
	# for each visible size until this map redraws or leaves the tree.
	Ships._keep_chart_page(map,key+"/"+str(size),image)
	var extent:=Pixel.equal_axes(map,float(size)/pitch)
	var origin:=Pixel.align(center-extent*.5,map)
	# Only the lower hull touches the water. Keep the masts free of
	# drop shadows. Never modify the source art or a ship's position.
	var fall:=maxf(1.,roundf(float(size)*.027))/pitch
	var foot:=floori(size*.62)
	var top:=extent.y*float(foot)/size
	var span:=Vector2(extent.x,extent.y-top)
	map.draw_texture_rect_region(image,Rect2(origin+Vector2(0,top+fall),span),Rect2(0,foot,size,size-foot),Color(.02,.11,.29,.46))
	map.draw_texture_rect(image,Rect2(origin,extent),false)
	return true

# Paint the original fleet symbols after the target frame has been
# drawn. Otherwise the upper left edge can erase the flagship emblem.
static func flag(map:Control,center:Vector2,cell:float,number:int,friend:bool):
	if number<1 or number>10:
		Effects.badge(map,center,cell,friend,number)
		return
	var pitch:=Pixel.target_scale(map)
	var step:=maxf(1.,roundf(cell*pitch/20.))
	var extent:=Pixel.equal_axes(map,8.*step/pitch)
	var origin:=Pixel.align(center-Pixel.equal_axes(map,.413*cell),map)
	map.draw_texture_rect(Badges.number(number,friend),Rect2(origin,extent),false)
