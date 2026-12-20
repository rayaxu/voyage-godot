extends RefCounted

# MD JP E040F0DA. See extract_lisbon_coast.py for the indexed world map and atlas.
const CanalProjects := preload("res://canal_projects.gd")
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

# The JP storm changes only the two terrain banks. Slot 0 still draws
# towns, and all three banks share the same 4-bit tile patterns. Read
# indices through bank 0, since banks 1 and 2 merge some distinct inks.
var storm_active := false:
	set(value):
		if storm_active != value:
			storm_active = value
			_chunks.clear()

static var _storm_atlas: Image

static func storm_atlas() -> Image:
	if _storm_atlas != null: return _storm_atlas
	const BANK := 16 * TILE_PX
	const CRAM := [
		0x000000, 0x8b6541, 0xac8962, 0xcdaa8b, 0x412000, 0x8b6541, 0xcdaa8b,
		0x200000, 0x624420, 0xac8962, 0xeeceac, 0xac8962, 0xeeceac, 0xeeeeac,
	]
	const BASE := [
		0x000000, 0xac8941, 0x622020, 0xcdcecd, 0x8b898b, 0x8b89ee, 0x4144cd,
		0x41ee41, 0x00aa00, 0x202020, 0xeeeeee, 0xcd2000, 0xeece8b, 0xeeeeac,
	]
	var lookup := {}
	for index in BASE.size():
		lookup[BASE[index]] = Color.hex((CRAM[index] << 8) | 255)
	var atlas := Image.create_empty(BANK, 3 * BANK, false, Image.FORMAT_RGB8)
	var bounds := Rect2i(0, 0, BANK, BANK)
	atlas.blit_rect(ATLAS_IMAGE, bounds, Vector2i.ZERO)
	var ink := Image.create_empty(BANK, BANK, false, Image.FORMAT_RGB8)
	for y in BANK:
		for x in BANK:
			var original := ATLAS_IMAGE.get_pixel(x, y)
			ink.set_pixel(x, y, lookup.get(original.to_rgba32() >> 8, original))
	for bank in [1, 2]:
		atlas.blit_rect(ink, bounds, Vector2i(0, bank * BANK))
	_storm_atlas = atlas
	return _storm_atlas


static var _indices := PackedByteArray()
var canal_mask := 0
var _chart_indices := PackedByteArray()
var _chunks: Dictionary[Vector2i, ImageTexture] = {}


func _init() -> void:
	if _indices.is_empty():
		_indices = WORLD_IMAGE.get_data()
	_chart_indices = _indices


func sync_canals(mask: int) -> bool:
	if canal_mask == mask:
		return false
	canal_mask = mask
	_chart_indices = _indices if mask == 0 else _indices.duplicate()
	var cells := CanalProjects.water_cells(mask)
	var affected := {}
	for cell: Vector2i in cells:
		_chart_indices[_tile_index(cell)] = 0
		affected[cell] = true
		for direction: Vector2i in CanalProjects.SHORE_NEIGHBORS:
			affected[cell + direction] = true
	for cell: Vector2i in affected:
		var index := _tile_index(cell)
		if _chart_indices[index] != 0:
			continue
		var shore := 0
		for i in CanalProjects.SHORE_NEIGHBORS.size():
			var direction: Vector2i = CanalProjects.SHORE_NEIGHBORS[i]
			shore |= int(not raw_water(cell + direction)) << i
		var climate: int = CLIMATE[cell.y / CHUNK_CELLS]
		var region := climate + 1 if climate <= 4 else 9 - climate
		_chart_indices[index + 1] = 15 if shore == 0 else 16 * region + shore
	_chunks.clear()
	return true


func _tile_index(cell: Vector2i) -> int:
	return 3 * (cell.y * WORLD.x + posmod(cell.x, WORLD.x))


func raw_water(cell: Vector2i) -> bool:
	return cell.y >= 0 and cell.y < WORLD.y and _chart_indices[_tile_index(cell)] < 128


func canal_lines() -> Array:
	var result := []
	for project: Dictionary in CanalProjects.PROJECTS.values():
		if (canal_mask & int(project.flag)) != 0:
			result.append(project.line)
	return result


func is_water(cell: Vector2i) -> bool:
	if cell.y < 0 or cell.y >= WORLD.y - 1:
		return false
	var x := posmod(cell.x, WORLD.x)
	var next_x := (x + 1) % WORLD.x
	var upper := cell.y * WORLD.x
	var lower := upper + WORLD.x
	return _chart_indices[3 * (upper + x)] < 128 and _chart_indices[3 * (upper + next_x)] < 128 \
		and _chart_indices[3 * (lower + x)] < 128 and _chart_indices[3 * (lower + next_x)] < 128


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
			if _chart_indices[3 * (row + posmod(x, WORLD.x))] >= 128:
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
	return int(_chart_indices[_tile_index(cell) + 1])


# $08FA00, one climate code per 24 rows. Until sighted, a settlement
# uses the local land pattern ($01223C). Collision and shore data stay intact.
const CLIMATE := [0,1,1,1,1,1,1,1,2,2,2,2,2,2,2,3,3,3,3,3,4,4,4,4,4,4,4,4,4,4,5,5,5,5,5,6,6,6,6,6,7,7,7,7,8]
var _landmark_state := []
var _visible_landmarks := {}
var _new_quays:={}



func sync_landmarks(ledger: RefCounted) -> void:
	var state := [] if ledger == null else [ledger.get_instance_id(), ledger.sighting_revision, ledger.japan_unlocked, ledger.changan_locked]
	if state == _landmark_state: return
	_landmark_state = state
	_visible_landmarks = {} if ledger == null else ledger.visible_landmarks()
	_new_quays.clear()
	if ledger!=null and ledger.overseas_enabled:
		for p in preload("res://data/overseas.json").data.ports:
			var base:=Vector2i(p.x,p.y)
			if not _visible_landmarks.has(base):continue
			for i in 4:_new_quays[base+Vector2i(i%2,i>>1)]=188+i
	if ledger != null:
		for site: Dictionary in ledger.Expedition.villages:
			var base := Vector2i(site.x, site.y)
			if not _visible_landmarks.has(base): continue
			for i in 4: _new_quays[base + Vector2i(i % 2, i >> 1)] = 196 + i
	_chunks.clear()


func chunk_texture(chunk: Vector2i) -> ImageTexture:
	var key := Vector2i(posmod(chunk.x, WORLD.x / CHUNK_CELLS), chunk.y)
	if _chunks.has(key):
		return _chunks[key]
	# Only the small textures near the camera need to be resident.
	if _chunks.size() >= 32:
		_chunks.erase(_chunks.keys()[0])
	var image := Image.create_empty(CHUNK_PX, CHUNK_PX, false, Image.FORMAT_RGB8)
	var atlas: Image = storm_atlas() if storm_active else (FOG_ATLAS if fog_active else ATLAS_IMAGE)
	var first := key * CHUNK_CELLS
	for y in CHUNK_CELLS:
		for x in CHUNK_CELLS:
			var index := 3 * ((first.y + y) * WORLD.x + first.x + x)
			var tile := _chart_indices[index + 1]
			var palette := _chart_indices[index + 2]
			if tile >= 188 and tile <= 199 and not _landmark_state.is_empty():
				var anchor := Vector2i(first.x + x - (tile & 1), first.y + y - ((tile >> 1) & 1))
				if not _visible_landmarks.has(anchor):
					var climate: int = CLIMATE[key.y]
					tile = 128 + (climate + 1 if climate <= 4 else 9 - climate)
					var row := mini(CLIMATE.size() - 1, key.y + int(y == CHUNK_CELLS - 1))
					palette = 1 + int(CLIMATE[row]) % 2
			var under:=first+Vector2i(x,y)
			if _new_quays.has(under):
				tile=_new_quays[under]
				palette=0
			var source := Vector2i(tile % 16, palette * 16 + tile / 16) * TILE_PX
			image.blit_rect(atlas, Rect2i(source, Vector2i(TILE_PX, TILE_PX)), Vector2i(x, y) * TILE_PX)
	var texture := ImageTexture.create_from_image(image)
	_chunks[key] = texture
	return texture
