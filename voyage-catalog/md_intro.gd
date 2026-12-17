extends TextureRect
## Original MD intro. Decode one unique RGB frame at a time and release on skip.
signal finished
var _timeline: PackedInt32Array
var _frames: Array
var _elapsed := 0.0
var _last := -1


func _ready() -> void:
	var movie := load("res://art/md_interface/intro.res") as Resource
	_timeline = movie.get_meta("timeline")
	_frames = movie.get_meta("frames")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	size = Vector2(512,448)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_elapsed += delta
	var tick := int(_elapsed * 60.0)
	if tick >= _timeline.size():
		set_process(false)
		finished.emit()
		return
	var idx := _timeline[tick]
	if idx == _last: return
	_last = idx
	var packed: PackedByteArray = _frames[idx]
	var pixels := packed.decompress(320*224*3, FileAccess.COMPRESSION_DEFLATE)
	var width := 320 if pixels.size() == 320*224*3 else 256
	var height := 192 if pixels.size() == 256*192*3 else 224
	var frame := Image.create_from_data(width,height,false,Image.FORMAT_RGB8,pixels)
	if texture == null or texture.get_size() != Vector2(width,height):
		texture = ImageTexture.create_from_image(frame)
	else:
		(texture as ImageTexture).update(frame)
