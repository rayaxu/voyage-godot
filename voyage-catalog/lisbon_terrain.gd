extends RefCounted

# MD JP E040F0DA. See extract_lisbon_coast.py for the indexed world map and atlas.
const WORLD := Vector2i(2160, 1080)
const CHUNK_CELLS := 24
const TILE_PX := 8
const CHUNK_PX := CHUNK_CELLS * TILE_PX
const WORLD_IMAGE = preload("res://data/world_sea_tiles.png")
const ATLAS_IMAGE = preload("res://data/world_sea_atlas.png")

const FOG_ATLAS = preload("res://data/world_sea_fog_atlas.png")
var fog_active := false:
	set(value):
		if fog_active != value:
			fog_active = value
			_chunks.clear()

static var _indices := PackedByteArray()
var _chunks: Dictionary[Vector2i, ImageTexture] = {}


func _init() -> void:
	if _indices.is_empty():
		_indices = WORLD_IMAGE.get_data()


func is_water(cell: Vector2i) -> bool:
	if cell.y < 0 or cell.y >= WORLD.y - 1:
		return false
	var x := posmod(cell.x, WORLD.x)
	var next_x := (x + 1) % WORLD.x
	var upper := cell.y * WORLD.x
	var lower := upper + WORLD.x
	return _indices[3 * (upper + x)] < 128 and _indices[3 * (upper + next_x)] < 128 \
		and _indices[3 * (lower + x)] < 128 and _indices[3 * (lower + next_x)] < 128


func shore_tile(cell: Vector2i) -> int:
	if cell.y < 0 or cell.y >= WORLD.y: return -1
	return int(_indices[3 * (cell.y * WORLD.x + posmod(cell.x, WORLD.x)) + 1])


func chunk_texture(chunk: Vector2i) -> ImageTexture:
	var key := Vector2i(posmod(chunk.x, WORLD.x / CHUNK_CELLS), chunk.y)
	if _chunks.has(key):
		return _chunks[key]
	# Only the small textures near the camera need to be resident.
	if _chunks.size() >= 32:
		_chunks.erase(_chunks.keys()[0])
	var image := Image.create_empty(CHUNK_PX, CHUNK_PX, false, Image.FORMAT_RGB8)
	var atlas: Image = FOG_ATLAS if fog_active else ATLAS_IMAGE
	var first := key * CHUNK_CELLS
	for y in CHUNK_CELLS:
		for x in CHUNK_CELLS:
			var index := 3 * ((first.y + y) * WORLD.x + first.x + x)
			var tile := _indices[index + 1]
			var palette := _indices[index + 2]
			var source := Vector2i(tile % 16, palette * 16 + tile / 16) * TILE_PX
			image.blit_rect(atlas, Rect2i(source, Vector2i(TILE_PX, TILE_PX)), Vector2i(x, y) * TILE_PX)
	var texture := ImageTexture.create_from_image(image)
	_chunks[key] = texture
	return texture
