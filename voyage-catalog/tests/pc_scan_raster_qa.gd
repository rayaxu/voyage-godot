extends SceneTree
## Check the rendered colours, not just the uniforms. Synthetic art under
## a display verifies correct phase, lifetime and viewport isolation.
const Grid := preload("res://md_pixel_display.gd")
var checks := 0
var bad := 0
var canvas: SubViewport

class TestLayer:
	extends Control
	var pitch := 4.0
	var anchor := 3.0
	var level := 25.0
	func _ready() -> void:
		Grid.register(self, queue_redraw)
	func _md_raster() -> Vector3:
		return Grid.raster(self, pitch, Vector2(0,anchor),level)

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		bad += 1
		push_error("GRID " + msg)

func rows() -> PackedInt32Array:
	await process_frame
	await RenderingServer.frame_post_draw
	var picture := canvas.get_texture().get_image()
	var out := PackedInt32Array()
	for y in range(150):
		out.append(picture.get_pixel(180,y).r8)
	return out

func check_ramp(host: Control) -> void:
	# Include every half-step in each channel, and distinct colours per
	# channel to catch accidental channel swaps.
	var chart := Image.create(256, 1, false, Image.FORMAT_RGBA8)
	for x in 256:
		chart.set_pixel(x, 0, Color8(x, 255 - x, (x * 19) % 256))
	var swatch := TextureRect.new()
	swatch.texture = ImageTexture.create_from_image(chart)
	swatch.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	swatch.size = Vector2(768, 30)
	host.add_child(swatch)
	await process_frame
	await RenderingServer.frame_post_draw
	var shot := canvas.get_texture().get_image()
	const RB := [0, 32, 65, 98, 139, 172, 205, 238]
	const G := [0, 32, 68, 101, 137, 170, 206, 238]
	for x in 256:
		var pixel := shot.get_pixel(3 * x + 1, 15)
		var red := mini(7, int((x + 17) / 34.0))
		var green := mini(7, int((255 - x + 17) / 34.0))
		var blue := mini(7, int(((x * 19) % 256 + 17) / 34.0))
		check(pixel.r8 == RB[red] and pixel.g8 == G[green] and pixel.b8 == RB[blue], "swatch %d" % x)
	host.remove_child(swatch)
	swatch.free()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP requires a rendering device")
		quit()
		return
	canvas = SubViewport.new()
	canvas.size = Vector2i(960,540)
	canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(canvas)
	var host := Control.new()
	canvas.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var field := ColorRect.new()
	field.color = Color8(98,101,98)
	host.add_child(field)
	field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var display := Grid.new()
	display.mount(host)
	var plane := TestLayer.new()
	host.add_child(plane)
	display.select("native")
	await check_ramp(host)
	var plain := await rows()
	display.select("scan")
	for k: int in [2,3,4,5,6,8,10]:
		plane.pitch = k
		plane.anchor = k - 1
		var stripe := await rows()
		var start := k - 1
		var consistent := true
		for i in range(start, stripe.size() - k):
			if stripe[i] != stripe[i + k]: consistent = false
		check(consistent, "period %d" % k)
		var peak := stripe[start + floori(k*.5)]
		check(peak > stripe[start], "contrast %d" % k)
		var mean := 0.0
		var regular := true
		for j in k:
			mean += stripe[start+j]*stripe[start+j]
			if k > 2 and stripe[start+j] != stripe[start+k-1-j]: regular = false
		check(regular, "centred light %d" % k)
		check(absf(sqrt(mean/k) - plain[0]) < .55, "energy %d" % k)
		plane.anchor += 1.0
		var shifted := await rows()
		check(stripe.slice(0,149) == shifted.slice(1), "phase %d" % k)
	plane.pitch = 2.57
	var off := await rows()
	check(off == plain, "avoid fractional beat")
	plane.pitch = 5.0
	plane.anchor = 1.0
	var street := await rows()
	var room := TestLayer.new()
	room.level = 35.0
	host.add_child(room)
	var room_lines := await rows()
	check(display._grid == Vector2(4,3) and room_lines != street, "front stage")
	room.hide()
	check(await rows() == street, "hidden room")
	room.show()
	check(await rows() == room_lines, "reshown")
	room.queue_free()
	check(await rows() == street, "released room")
	var second := Control.new()
	canvas.add_child(second)
	var unrelated := Grid.new()
	unrelated.mount(second)
	var extra := TestLayer.new()
	extra.level = 60
	second.add_child(extra)
	check(await rows() == street, "isolate hosts")
	plane.queue_free()
	await rows()
	check(display._grid == Vector2.ZERO, "screen fallback")
	canvas.queue_free()
	await process_frame
	await process_frame
	print("GRID_CHECK ", checks, " checks, ", bad, " errors")
	quit(0 if bad == 0 else 1)
