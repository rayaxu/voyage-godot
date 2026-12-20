extends SceneTree
## Compare two renders of the same frame. Use a midtone **inside** the
## parchment too, so a luma-only exemption cannot accidentally pass.
const Display = preload("res://md_pixel_display.gd")
const Paper = preload("res://interior_ui/scripts/md_parchment.gd")
var target: SubViewport
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		push_error("BEAM " + label)
		failures += 1

func _slab(parent: Node, area: Rect2, ink: Color) -> ColorRect:
	var box := ColorRect.new()
	parent.add_child(box)
	box.position = area.position
	box.size = area.size
	box.color = ink
	return box

func _capture() -> Image:
	for t in 3: await process_frame
	await RenderingServer.frame_post_draw
	return target.get_texture().get_image()

func _same_patch(left: Image, right: Image, rect: Rect2i) -> bool:
	return left.get_region(rect).get_data() == right.get_region(rect).get_data()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("SCANLINE_PAPER_SKIPPED needs an actual rendering device")
		quit()
		return
	target = SubViewport.new()
	target.size = Vector2i(960, 540)
	target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(target)
	var host := Control.new()
	target.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ink := Color8(98, 101, 98)
	_slab(host, Rect2(0, 0, 960, 540), ink)
	_slab(host, Rect2(280, 4, 200, 130), Color8(238, 238, 238))
	var layer := CanvasLayer.new()
	layer.layer = 50
	host.add_child(layer)
	var panel := Panel.new()
	layer.add_child(panel)
	panel.add_theme_stylebox_override("panel", Paper.paper())
	panel.position = Vector2(45, 160)
	panel.size = Vector2(380, 120)
	_slab(panel, Rect2(40, 40, 48, 36), ink)
	var display := Display.new()
	display.mount(host)
	display.select("native")
	var raw := await _capture()
	display.select("scan")
	var rendered := await _capture()
	_expect(display._count == 1, "original sheet")
	_expect(_same_patch(raw, rendered, Rect2i(280, 4, 200, 130)), "white wall")
	_expect(_same_patch(raw, rendered, Rect2i(45, 160, 380, 120)), "text, portrait, corners")
	var ref := raw.get_pixel(90, 90).r8
	_expect(ref == 98, "source color")
	var energy := 0.0
	var low := 255
	var high := 0
	for y in range(60, 63):
		var val := rendered.get_pixel(90, y).r8
		energy += val * val
		low = mini(low, val)
		high = maxi(high, val)
	_expect(low < ref and high > ref and high - low < 10, "trace visible and mild")
	_expect(absf(sqrt(energy / 3.0) - ref) < 1.0, "row energy maintained")
	panel.position.x += 440
	var moved := await _capture()
	_expect(_same_patch(rendered, moved, Rect2i(85, 200, 48, 36)) == false, "released old region")
	_expect(moved.get_pixel(527, 200).r8 == ref and moved.get_pixel(527, 201).r8 == ref, "followed moving region")
	panel.hide()
	rendered = await _capture()
	_expect(display._count == 0, "hidden panel")
	_expect(rendered.get_pixel(527, 200) != rendered.get_pixel(527, 201) or rendered.get_pixel(527, 201) != rendered.get_pixel(527, 202), "background restored")
	panel.queue_free()
	var choice := PanelContainer.new()
	host.add_child(choice)
	choice.position = Vector2(2, 354)
	choice.size = Vector2(410, 160)
	choice.add_theme_stylebox_override("panel", Paper.inset())
	var with_menu := await _capture()
	_expect(display._count == 1, "new menu and duplicate style")
	display.select("native")
	var plain_menu := await _capture()
	_expect(_same_patch(with_menu, plain_menu, Rect2i(2, 354, 410, 160)), "inset menu")
	_expect(display._panels.is_empty(), "no tracker for plain mode")
	display.select("scan")
	var restored := await _capture()
	_expect(_same_patch(with_menu, restored, Rect2i(0, 0, 960, 540)), "switch back without a changed frame")
	choice.remove_theme_stylebox_override("panel")
	choice.theme_type_variation = &"ScrollDialoguePanel"
	await _capture()
	_expect(display._count == 1, "scroll theme")
	choice.queue_free()
	await _capture()
	_expect(display._count == 0, "removed menu")
	target.queue_free()
	await process_frame
	await process_frame
	print("SCANLINE_PAPER ", checks, " checks, ", failures, " errors")
	quit(0 if failures == 0 else 1)
