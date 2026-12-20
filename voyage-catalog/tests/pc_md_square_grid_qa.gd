extends SceneTree
## Render through the real CanvasItem shader with fractional parent transforms.
## Alternating red and green identify EVERY source edge independently. A face
## with a skin-coloured cheek could hide a duplicated column from this test.
const FACE := preload("res://md_story_face.gdshader")
const SPANS := [85.33333, 80.0, 100.0, 106.66667, 113.77778, 133.3333, 160.0, 177.7778, 213.33333, 240.0,
	56.0, 59.73333, 64.0, 68.25, 74.66667, 79.64444, 93.33333, 112.0, 124.4444, 149.3333, 168.0, 224.0,
	40.0, 42.66667, 50.0, 53.33333, 56.88889, 66.66667, 88.88889, 128.0, 136.5333, 102.4, 144.25, 216.0, 48.0, 320.0]
const SHIFTS := [Vector2(.93333, .4), Vector2(0, .5), Vector2(.05, 0), Vector2(.31, .86),
	Vector2(.5, .23), Vector2(.4, .125), Vector2(.73333, .97), Vector2(.8125, .55)]
var _samples := {}
var _tested := 0
var _bad := 0
var _atlas: AtlasTexture
var _base: Texture2D

func _initialize() -> void:
	_run.call_deferred()

func _stripes(n: int) -> Texture2D:
	if _samples.has(n): return _samples[n]
	var image := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			image.set_pixel(x, y, Color(float(x % 2), float(y % 2), float((x + y) % 2)))
	_samples[n] = ImageTexture.create_from_image(image)
	return _samples[n]

func _lay_out(parent: Control, index: int, cell: int) -> Rect2i:
	var extent := float(SPANS[index % SPANS.size()])
	var phase := index / SPANS.size()
	var point: Vector2 = Vector2((cell % 4) * 320, (cell / 4) * 360) + SHIFTS[phase % SHIFTS.size()]
	var from_atlas := phase >= SHIFTS.size()
	var step := maxi(ceili(extent / 68.0), roundi(extent / 55.0))
	var count := clampi(roundi(extent / float(step)), 1, 68)
	var holder := Node2D.new()
	holder.position = point
	holder.scale = Vector2.ONE * (extent / 80.0)
	parent.add_child(holder)
	var rect := TextureRect.new()
	rect.texture = _atlas if from_atlas else _base
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.size = Vector2(80, 80)
	var mat := ShaderMaterial.new()
	mat.shader = FACE
	mat.set_shader_parameter("md_face", _stripes(count))
	if from_atlas: mat.set_shader_parameter("region", Vector4(144, 72, 72, 72) / 256.0)
	rect.material = mat
	holder.add_child(rect)
	return Rect2i(Vector2i(point.round()), Vector2i.ONE * roundi(extent))

func _even(image: Image, area: Rect2i, step: int, vertical: bool) -> bool:
	# An incomplete block at the very edge is legitimate. Any transition
	# in the interior must be exactly one whole pitch after its neighbour.
	var inset := maxi(step, 2)
	var end := area.size.x - inset
	var phase := -1
	for row in [inset, end / 4, end / 2, end * 3 / 4, end - 1]:
		var previous := -1
		var last := -1
		for col in range(inset, end):
			var pt := area.position + (Vector2i(row, col) if vertical else Vector2i(col, row))
			var pixel := image.get_pixelv(pt)
			var value := int((pixel.g if vertical else pixel.r) > .5)
			if previous >= 0 and previous != value:
				if last >= 0 and col - last != step: return false
				if phase == -1: phase = col % step
				elif col % step != phase: return false
				last = col
			previous = value
		if last < end - step: return false
	return true

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP SQUARE GRID needs a rendering device")
		quit()
		return
	var port := SubViewport.new()
	port.size = Vector2i(1280, 720)
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(port)
	var source := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	source.fill(Color.WHITE)
	_base = ImageTexture.create_from_image(source)
	_atlas = AtlasTexture.new()
	_atlas.atlas = _base
	_atlas.region = Rect2(144, 72, 72, 72)
	var count := SPANS.size() * SHIFTS.size() * 2
	for first in range(0, count, 8):
		var panel := Control.new()
		port.add_child(panel)
		var boxes: Array[Rect2i] = []
		for n in mini(8, count - first):
			boxes.append(_lay_out(panel, first + n, n))
		await process_frame
		await RenderingServer.frame_post_draw
		var image := port.get_texture().get_image()
		for n in boxes.size():
			var size_px := float(SPANS[(first + n) % SPANS.size()])
			var step := maxi(ceili(size_px / 68.0), roundi(size_px / 55.0))
			var horizontal := _even(image, boxes[n], step, false)
			var vertical := _even(image, boxes[n], step, true)
			_tested += 1
			if horizontal and vertical: continue
			_bad += 1
			if _bad <= 5: print("UNEQUAL DOTS ", first + n, " width ", size_px, " pitch ", step, " xy ", [horizontal, vertical])
		panel.free()
	print("SQUARE_GRID ", _tested, " tests ", _bad, " uneven")
	port.queue_free()
	await process_frame
	quit(0 if _bad == 0 and _tested == count else 2)
