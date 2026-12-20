extends TextureRect
## Original MD intro. Decode one unique RGB frame at a time and release on skip.
signal finished
const Grid := preload("res://md_pixel_display.gd")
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
	Grid.register(self, _fit_frame)
	_fit_frame()

func _fit_frame() -> void:
	var texels := Vector2(256, 224)
	if Grid.enabled(self) and texture:
		texels = texture.get_size()
	size = texels * 2.0
	position = (Vector2(512, 448) - size) * 0.5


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
		_fit_frame()
	else:
		(texture as ImageTexture).update(frame)
