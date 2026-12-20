extends SceneTree
## Run on a graphics device with --resolution. Verify the rendered pixels
## after switching speakers and restoring the two MD display profiles.
const Display := preload("res://md_pixel_display.gd")
const Stage := preload("res://east_stage.gd")
const Portraits := preload("res://md_story_face.gd")
const ORIGINAL := ["约翰", "奥托", "恩斯特", "皮耶特罗", "阿里", "卡特琳娜"]
var checks := 0
var faults := 0
var count := 0
var stage: Stage

func _initialize() -> void:
	_run.call_deferred()

func verify(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		faults += 1
		push_error(why)

func test_frame(name: String, mode: String) -> void:
	var hint := name + " " + mode + " "
	var icon := stage.face
	verify(stage.who.text == name and icon.is_visible_in_tree(), hint + "speaker")
	var tx := icon.get_viewport_transform() * icon.get_global_transform()
	var area := Rect2(tx.origin, tx.get_scale() * icon.size)
	var sx := stage.sheet.get_viewport_transform() * stage.sheet.get_global_transform()
	var bounds := Rect2(sx.origin, sx.get_scale() * stage.sheet.size)
	var left := (stage.text.get_viewport_transform() * stage.text.get_global_transform()).origin.x
	verify(bounds.encloses(area) and area.end.x < left, hint + "paper and text")
	var native := mode in ["native", "scan"]
	if not native or name not in ORIGINAL:
		verify(icon.size == Vector2(56,64) and icon.scale == Vector2.ONE, hint + "reset")
		verify((icon.material != null) == native, hint + "material")
		return
	verify(icon.texture.get_size() == Vector2(40,48), hint + "wrong source")
	var scale := roundi(area.size.y / 48.0)
	var start := Vector2i(area.position.round())
	var size := Vector2i(40,48) * scale
	verify(scale >= 1 and area.position.distance_to(Vector2(start)) < .01, hint + "origin")
	verify(area.size.distance_to(Vector2(size)) < .01, hint + "non-square pixels")
	var tex: Texture2D = Portraits.CATALINA if name == "卡特琳娜" else icon.texture
	var src := tex.get_image()
	if src.is_compressed():
		verify(src.decompress() == OK, hint + "decompression")
	src.clear_mipmaps()
	src.convert(Image.FORMAT_RGB8)
	src.resize(size.x, size.y, Image.INTERPOLATE_NEAREST)
	var capture := root.get_texture().get_image()
	var rect := Rect2i(start, size)
	if not Rect2i(Vector2i.ZERO, capture.get_size()).encloses(rect):
		verify(false, hint + "outside window")
		return
	var actual := capture.get_region(rect)
	actual.convert(Image.FORMAT_RGB8)
	verify(actual.get_data() == src.get_data(), hint + "pixel mismatch")
	count += 1

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP DIALOGUE GPU test requires a rendering device")
		quit()
		return
	var host := Control.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layer := Display.new()
	layer.mount(host)
	layer.select("scan")
	await process_frame
	var lines := []
	for actor in ORIGINAL:
		lines.append([actor, "说", "看清那面旗了吗？"])
		lines.append(["李光缙", "说", "看清了。"])
	stage = Stage.new()
	stage.setup({"room":"guild", "step":0, "lines":lines})
	host.add_child(stage)
	Display.watch_face(stage.face)
	stage.set_process(false)
	for i in lines.size():
		if i > 0: stage.next()
		for mode in ["scan", "4x", "native", "crt", "scan"]:
			layer.select(mode)
			stage._process(2.8)
			await process_frame
			await RenderingServer.frame_post_draw
			test_frame(lines[i][0], mode)
	verify(count == ORIGINAL.size() * 3, "incomplete capture")
	print("DIALOGUE_PIXELS ", root.size, " frames ", count, " checks ", checks, " faults ", faults)
	host.queue_free()
	await process_frame
	quit(0 if faults == 0 else 2)
