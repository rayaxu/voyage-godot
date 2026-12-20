extends SceneTree
## Render through the real MD layer, including changing the tile of a reused
## TextureRect on the very next frame. Exits explicitly in release builds.
const Display := preload("res://md_pixel_display.gd")
const Paper := preload("res://interior_ui/scripts/md_parchment.gd")
var vp: SubViewport
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		push_error("FACE " + why)
		failures += 1

func _frame() -> Image:
	await RenderingServer.frame_post_draw
	return vp.get_texture().get_image()

func _record(pic: Image, tag: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		check(pic.save_png(args[0].path_join("faces_" + tag + ".png")) == OK, tag)

func _tile(t: Texture2D, i: int, inset: int) -> AtlasTexture:
	var at := AtlasTexture.new()
	at.atlas = t
	var half := t.get_size() * .5
	at.region = Rect2(Vector2(i % 2, floori(i / 2.0)) * half, half).grow(-inset)
	at.filter_clip = true
	return at

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP GPU test needs a rendering device")
		quit()
		return
	vp = SubViewport.new()
	vp.size = Vector2i(960, 420)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var host := Control.new()
	vp.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", Paper.paper())
	host.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var display := Display.new()
	display.mount(host)
	display.select("native")
	var art: Array[Texture2D] = [preload("res://art/captains/ming.png"),preload("res://art/captains/urano.png")]
	for n in [2,3,4,6,20]:
		art.append(load("res://art/portraits_npc/resident_%02d.png" % n))
	art.append(preload("res://art/portraits_npc/shiina.png"))
	for n in 4: art.append(_tile(preload("res://art/portraits_npc/east_expressions.png"), n, 2))
	for n in 4: art.append(_tile(preload("res://art/portraits_npc/east_bonds.png"), n, 0))
	var old := preload("res://art/story/rocco.png")
	art.append(old)
	art.append(preload("res://art/captains/joao.png"))
	var boxes: Array[TextureRect] = []
	for i in art.size():
		var box := TextureRect.new()
		box.name = "Face%d" % i
		box.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		box.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		box.position = Vector2(18 + (i%8)*116, 16 + floori(i/8.0)*134)
		box.size = Vector2(112,112)
		box.texture = art[i]
		panel.add_child(box)
		Display.watch_face(box)
		Display.watch_face(box)
		boxes.append(box)
	await process_frame
	var first := await _frame()
	_record(first, "native")
	var known := {}
	for i in art.size():
		var box := boxes[i]
		check(box.texture == art[i], "source preserved %d" % i)
		if i >= 16:
			check(box.material == null, "original MD art untouched")
			continue
		if not box.material:
			check(false, "missing face adapter %d" % i)
			continue
		var pix: Texture2D = box.material.get_shader_parameter("md_face")
		var indexed := pix.get_image()
		var colors := {}
		for y in indexed.get_height():
			for x in indexed.get_width():
				colors[indexed.get_pixel(x,y).to_rgba32()] = true
		var unique := first.get_region(Rect2i(box.position, box.size)).get_data()
		var ident := hash(unique)
		check(indexed.get_size() == Vector2i(56,56), "whole-pixel pitch %d" % i)
		check(colors.size() in range(8,17), "palette %d" % i)
		check(not known.has(ident), "tile repeated at %d" % i)
		known[ident] = true
	display.select("scan")
	var scan := await _frame()
	check(scan.get_data() == first.get_data(), "portrait and paper stable on mode change")
	var swap := boxes[0]
	for idx in [9,10,15,13,8,3,0]:
		swap.texture = art[idx]
		var changed := await _frame()
		var other := boxes[idx]
		check(changed.get_region(Rect2i(swap.position, swap.size)).get_data() == first.get_region(Rect2i(other.position, other.size)).get_data(), "same frame, no stale expression %d" % idx)
	swap.texture = old
	await _frame()
	check(swap.material == null and swap.texture == old, "return to original cast")
	swap.texture = art[0]
	await _frame()
	for mode in ["4x","crt"]:
		display.select(mode)
		var source := await _frame()
		for box in boxes: check(box.material == null, "legacy modes keep source")
		if mode == "4x": _record(source, "source")
	display.select("native")
	var restored := await _frame()
	check(restored.get_data() == first.get_data(), "native restored")
	# Border pixels may split symmetrically by at most half a texel.
	for span in [40,56,63,68,69,72,80,96,112,138,153,168,216,224]:
		swap.size = Vector2(span,span)
		await _frame()
		var face: Texture2D = swap.material.get_shader_parameter("md_face")
		var step := maxi(1, roundi(float(span) / face.get_width()))
		check(absi(face.get_width() * step - span) * 2 <= step, "covered face %d" % span)
	vp.queue_free()
	await process_frame
	await process_frame
	print("FACE_CHECK ", checks, " checks, ", failures, " failures")
	quit(0 if failures == 0 else 1)
