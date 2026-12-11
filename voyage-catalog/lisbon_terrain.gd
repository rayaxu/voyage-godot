extends RefCounted

# MD JP E040F0DA. See extract_lisbon_coast.py for the indexed world map and atlas.
const WORLD := Vector2i(2160, 1080)
const HULL_SIZE := Vector2i(2, 2)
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


## The top-left is continuous. Edges that lie on a tile boundary can touch the
## bank, so a hull still fits exactly inside a two-cell channel.
func is_water_at(point: Vector2) -> bool:
	if not point.is_finite() or point.y < 0.0 or point.y > WORLD.y - HULL_SIZE.y:
		return false
	var first := Vector2i(point.floor())
	return _is_water_rect(first, Vector2i(point.ceil()) - first + HULL_SIZE)


func _is_water_rect(first: Vector2i, extent: Vector2i) -> bool:
	if extent == HULL_SIZE:
		return is_water(first)
	if first.y < 0 or first.y + extent.y > WORLD.y:
		return false
	for y in range(first.y, first.y + extent.y):
		var row := y * WORLD.x
		for x in range(first.x, first.x + extent.x):
			if _indices[3 * (row + posmod(x, WORLD.x))] >= 128:
				return false
	return true


## Sweep the entire hull in unwrapped coordinates and stop at first contact.
func water_step(from: Vector2, to: Vector2) -> Vector2:
	if not is_water_at(from) or not to.is_finite():
		return Vector2.INF
	if from == to:
		return to
	var dx := to.x - from.x
	var dy := to.y - from.y
	var step := Vector2i(signf(dx), signf(dy))
	var first := Vector2i(from.floor())
	if step.x < 0 and from.x == first.x:
		first.x -= 1
	if step.y < 0 and from.y == first.y:
		first.y -= 1
	# Between boundary crossings the overlapped tile rectangle is constant.
	var extent := HULL_SIZE + Vector2i(int(step.x != 0 or from.x != first.x), int(step.y != 0 or from.y != first.y))
	var edge := first + Vector2i(maxi(step.x, 0), maxi(step.y, 0))
	var safe := from
	while _is_water_rect(first, extent):
		var cross_x := INF if step.x == 0 else (edge.x - from.x) / dx
		var cross_y := INF if step.y == 0 else (edge.y - from.y) / dy
		var crossing := minf(cross_x, cross_y)
		if crossing >= 1.0:
			return to
		var crosses_x := cross_x == crossing
		var crosses_y := cross_y == crossing
		safe = Vector2(edge.x if crosses_x else from.x + dx * crossing,
			edge.y if crosses_y else from.y + dy * crossing)
		var crossed := Vector2i(step.x if crosses_x else 0, step.y if crosses_y else 0)
		first += crossed
		edge += crossed
	return safe


## Fit an older fractional pose around its known integer water anchor, keeping
## the sub-cell coordinate along a clear axis whenever possible.
func fit_water_position(point: Vector2, anchor: Vector2) -> Vector2:
	if is_water_at(point):
		return point
	if not is_water_at(anchor):
		return Vector2.INF
	var horizontal := water_step(anchor, Vector2(point.x, anchor.y))
	var vertical := water_step(anchor, Vector2(anchor.x, point.y))
	return horizontal if horizontal.distance_squared_to(point) <= vertical.distance_squared_to(point) else vertical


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
