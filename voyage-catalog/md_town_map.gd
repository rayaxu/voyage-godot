extends RefCounted

const TILE := 16
const WORLD_SIZE := Vector2i(512, 512)

var _atlas: Texture2D
var _tiles := PackedByteArray()


func load_port(port: String) -> bool:
	var texture := load("res://art/towns/%s.png" % port) as Texture2D
	var rows: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s_tiles.json" % port))
	if texture == null or texture.get_size() != Vector2(256, 256) or not rows is Array or rows.size() != 32:
		return false
	var tiles := PackedByteArray()
	for row: Variant in rows:
		if not row is String or row.length() != 64 or not row.is_valid_hex_number(false):
			return false
		tiles.append_array(row.hex_decode())
	_atlas = texture
	_tiles = tiles
	return true


func draw_on(canvas: CanvasItem, viewport: Rect2) -> void:
	var first := Vector2i((viewport.position / TILE).floor()).clamp(Vector2i.ZERO, Vector2i(32, 32))
	var end := Vector2i((viewport.end / TILE).ceil()).clamp(Vector2i.ZERO, Vector2i(32, 32))
	for y in range(first.y, end.y):
		for x in range(first.x, end.x):
			var tile := int(_tiles[y * 32 + x])
			@warning_ignore("integer_division")
			var source := Rect2((tile % 16) * TILE, (tile / 16) * TILE, TILE, TILE)
			canvas.draw_texture_rect_region(_atlas, Rect2(x * TILE, y * TILE, TILE, TILE), source)
