extends RefCounted
## Raw MD tiles decoded with the palette of each corresponding JP menu.
const DATA := "res://data/md_counter_tiles.json"
static var _tiles: Dictionary = {}
static var _cache: Dictionary = {}

static func texture(key: String) -> Texture2D:
	if _cache.has(key):
		return _cache[key]
	if key in ["bank","luck"]:
		_cache[key] = ImageTexture.create_from_image(_extra_tile(key))
		_cache[key].set_meta(&"hd_subject","token/"+key)
		return _cache[key]
	if _tiles.is_empty():
		_tiles = JSON.parse_string(FileAccess.get_file_as_string(DATA)).tiles
	if not _tiles.has(key) and not _tiles.has("ship_barcha"):
		_tiles.merge(JSON.parse_string(FileAccess.get_file_as_string("res://data/md_ship_tiles.json")))
	if not _tiles.has(key):
		push_error("Missing MD tile " + key)
		return null
	var image := Image.new()
	if image.load_png_from_buffer(Marshalls.base64_to_raw(_tiles[key])) != OK:
		push_error("Invalid MD tile " + key)
		return null
	# The keyed paper index doubles as the sailors' skin and small
	# highlights. Only the paper connected to an edge is background.
	# Navigation symbols and lettering intentionally have open counters.
	if key in ["sailors","crew","cannon","small_gun","water","food","ammo","cargo"]:
		_restore_interior(image)
	_cache[key] = ImageTexture.create_from_image(image)
	_cache[key].set_meta(&"hd_subject","token/"+key)
	return _cache[key]


static func _restore_interior(image: Image) -> void:
	const PAPER := Color("#eeeeac")
	var size := image.get_size()
	var bounds := Rect2i(Vector2i.ZERO, size)
	var exterior := {}
	var queue: Array[Vector2i] = []
	for x in size.x:
		queue.append(Vector2i(x,0))
		queue.append(Vector2i(x,size.y-1))
	for y in range(1,size.y-1):
		queue.append(Vector2i(0,y))
		queue.append(Vector2i(size.x-1,y))
	while not queue.is_empty():
		var at: Vector2i = queue.pop_back()
		if not bounds.has_point(at) or exterior.has(at) or image.get_pixelv(at).a > 0:
			continue
		exterior[at] = true
		for step: Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			queue.append(at + step)
	for x in range(1,size.x-1):
		for y in range(1,size.y-1):
			if image.get_pixel(x,y).a == 0 and not exterior.has(Vector2i(x,y)):
				image.set_pixel(x,y,PAPER)

# JP inventory, market and quay all have an opaque 16 × 16 #4144cd
# tile behind coins and ingots. The additional PC savings chest uses
# that same backing. The separate luck die keeps a transparent edge.
# The original status panel hides luck. A die identifies the extra PC field.
static func _extra_tile(key: String) -> Image:
	const PALETTE := {".":"00000000", "k":"202020", "b":"622020", "r":"cd2000",
		"o":"ac8941", "g":"eece8b", "w":"eeeeee", "a":"834120"}
	const DIE := [
		"................",
		"......kkkkk.....",
		"...kkkwwwwwkk...",
		"..kwwgbwwwwwgk..",
		".kggwwwwwbggoak.",
		".kwwggwwgggooak.",
		".kwwwwgggooboak.",
		".kgwwwwwkooooak.",
		".kgwrrwwkobooak.",
		".kgwrrwwkooooak.",
		".kgwwwwwkbooak..",
		".kggwwwwkooak...",
		"..kkggggooak....",
		"....kkgggak.....",
		"......kkak......",
		"........k......."]
	const CHEST := [
		"................",
		"...kkkkkkkkkk...",
		"..kgwgogwgogwkb.",
		".kgogrrgogrrgok.",
		".kwgrrrwgrrrgokb",
		".kogrbbgobbbgokb",
		".kggggkkkggggkkb",
		".kkkkkgwgkkkkkkb",
		".kwgrbgkgbrrgokb",
		".kogrbgkgbrrgokb",
		".kogrboookbbgokb",
		".kogbbbbbbbbgok.",
		".kgggggggggggok.",
		".bkkkkkkkkkkkkb.",
		"..bb........bb..",
		"................"]
	var rows := DIE if key=="luck" else CHEST
	var chest := Image.create(16,16,false,Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var mark: String = rows[y][x]
			chest.set_pixel(x,y,Color("#4144cd") if key=="bank" and mark=="." else Color(PALETTE[mark]))
	return chest


static func icon(key: String, scale_factor := 1.0) -> TextureRect:
	var tile := TextureRect.new()
	tile.name = "Tile_" + key
	tile.texture = texture(key)
	tile.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tile.custom_minimum_size = tile.texture.get_size() * scale_factor
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tile
