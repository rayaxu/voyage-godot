extends SceneTree
## From the repository root in PowerShell:
##   $env:APPDATA = 'F:\dsh\tools\godot-appdata-crt'
##   godot --path voyage-catalog --rendering-method gl_compatibility --audio-driver Dummy --script ../work/asset-audit/crt_shader_qa.gd
## Add --headless --check-only for a GDScript parse check. The render checks need a GL context.

const CRT_SHADER := "res://opening_crt.gdshader"
const OUTPUT_DIR := "F:/dsh/tools/godot-appdata-crt"
const OUTPUT_SIZE := Vector2i(1920, 1080)
const RENDER_SIZES := [
	Vector2i(960, 540), Vector2i(1008, 567), OUTPUT_SIZE, Vector2i(3088, 1440), Vector2i(3840, 2160),
]
const LOGICAL_HEIGHT := 540.0
const ART_PATHS := ["res://art/lisbon/market.png", "res://art/story/lisbon_trial.png"]
const CAPTIONS := ["里斯本交易所", "里斯本审判"]
const ART_TOPS := [59.0, 331.0]
const DEFAULTS := {
	&"scanline_count": 270.0,
	&"scanline_strength": 0.17,
	&"scanline_tint": Color(0.13, 0.07, 0.035),
	&"phosphor_radius": 0.85,
	&"phosphor_mix": 0.36,
	&"glow_strength": 0.11,
	&"glow_tint": Color(1.0, 0.74, 0.48),
	&"grille_count": 320.0,
	&"grille_strength": 0.025,
	&"vignette_strength": 0.05,
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		_fail("Run under GL Compatibility with a graphics display for GPU readback.")
		return
	print("CRT QA ", Engine.get_version_info().string, " / ", RenderingServer.get_current_rendering_driver_name())
	var shader := load(CRT_SHADER) as Shader
	if shader == null or not _check_defaults(shader):
		_fail("Could not compile the CRT shader or verify its uniform defaults.")
		return
	var art: Array[ImageTexture] = []
	for path: String in ART_PATHS:
		var source := Image.load_from_file(ProjectSettings.globalize_path(path))
		if source == null or source.is_empty():
			_fail("Could not load source PNG %s." % path)
			return
		art.append(ImageTexture.create_from_image(source))

	var material := ShaderMaterial.new()
	material.shader = shader
	var comparison: Image
	for resolution: Vector2i in RENDER_SIZES:
		var viewport := SubViewport.new()
		viewport.size = resolution
		var scale_factor := resolution.y / LOGICAL_HEIGHT
		viewport.size_2d_override = Vector2i(roundi(resolution.x / scale_factor), int(LOGICAL_HEIGHT))
		viewport.size_2d_override_stretch = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		if not await _check_scanlines(viewport, shader):
			_fail("Scanline phase or antialiasing failed at %s." % str(resolution))
			return
		var panes := _build_comparison(viewport, art, material)
		var capture := await _capture(viewport)
		if capture == null or capture.get_size() != resolution:
			_fail("No GPU readback at %s." % str(resolution))
			return
		for pane: Rect2 in panes:
			if not _check_art(capture, pane, scale_factor):
				_fail("Artwork brightness or horizontal softness failed at %s." % str(resolution))
				return
		if not _check_captions(capture, scale_factor):
			_fail("Caption pixels differ between the two columns at %s." % str(resolution))
			return
		if resolution == OUTPUT_SIZE:
			comparison = capture
		viewport.queue_free()

	var output := OUTPUT_DIR.path_join("crt_compare.png")
	if comparison == null or comparison.save_png(output) != OK:
		_fail("Could not save %s." % output)
		return
	print("CRT QA PASS ", output)
	quit()


func _check_defaults(shader: Shader) -> bool:
	for parameter: StringName in DEFAULTS:
		var expected: Variant = DEFAULTS[parameter]
		var value: Variant = RenderingServer.shader_get_parameter_default(shader.get_rid(), parameter)
		var matches := false
		if value is Color and expected is Color:
			matches = value.is_equal_approx(expected)
		elif value is float and expected is float:
			matches = is_equal_approx(value, expected)
		if not matches:
			push_error("CRT uniform %s expected %s, received %s" % [parameter, expected, value])
			return false
	return true


func _check_scanlines(viewport: SubViewport, shader: Shader) -> bool:
	var gray := ColorRect.new()
	gray.color = Color(0.63, 0.63, 0.63)
	gray.size = Vector2(16.0, LOGICAL_HEIGHT)
	viewport.add_child(gray)
	var beam_only := ShaderMaterial.new()
	beam_only.shader = shader
	for effect: StringName in [&"glow_strength", &"grille_strength", &"vignette_strength", &"phosphor_mix"]:
		beam_only.set_shader_parameter(effect, 0.0)
	_add_overlay(gray, beam_only)
	var capture := await _capture(viewport)
	gray.queue_free()
	if capture == null or capture.get_size() != viewport.size:
		return false

	var height := capture.get_height()
	var total := 0.0
	var squares := 0.0
	var correlation := 0.0
	var beam_power := 0.0
	var cycles_per_pixel := float(DEFAULTS[&"scanline_count"]) / height
	for y in height:
		var luma := capture.get_pixel(6, y).get_luminance()
		var beam := -cos(TAU * cycles_per_pixel * (y + 0.5))
		total += luma
		squares += luma * luma
		correlation += luma * beam
		beam_power += beam * beam
	var amplitude := correlation / maxf(beam_power, 0.00001)
	var variance := squares / height - pow(total / height, 2)
	var residual := sqrt(maxf(0.0, variance - correlation * amplitude / height))
	print("CRT scanline %s amplitude %.4f residual %.4f" % [str(viewport.size), amplitude, residual])
	if cycles_per_pixel >= 0.47:
		return sqrt(maxf(0.0, variance)) < 1.0 / 255.0
	return amplitude > 0.03 and residual < 2.0 / 255.0


func _build_comparison(viewport: SubViewport, art: Array[ImageTexture], material: ShaderMaterial) -> Array[Rect2]:
	var logical_size := Vector2(viewport.size_2d_override)
	var background := ColorRect.new()
	background.color = Color("#231a15")
	background.size = logical_size
	viewport.add_child(background)
	var divider := ColorRect.new()
	divider.color = Color("#5f4836")
	divider.position = Vector2(logical_size.x * 0.5 - 0.5, 16.0)
	divider.size = Vector2(1.0, LOGICAL_HEIGHT - 32.0)
	viewport.add_child(divider)
	_add_label(viewport, "MD 原图 · 最近邻", logical_size.x * 0.25, 12.0, 20)
	_add_label(viewport, "CRT · PVM 扫描线", logical_size.x * 0.75, 12.0, 20)

	var panes: Array[Rect2] = []
	for row in art.size():
		for column in 2:
			var center_x := logical_size.x * (0.25 + 0.5 * column)
			_add_label(viewport, CAPTIONS[row], center_x, ART_TOPS[row] - 19.0, 13)
			var picture := TextureRect.new()
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picture.texture = art[row]
			picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			picture.size = art[row].get_size() * 1.25
			picture.position = Vector2(center_x - picture.size.x * 0.5, ART_TOPS[row])
			viewport.add_child(picture)
			if column == 0:
				panes.append(picture.get_rect())
				continue
			if row > 0:
				# The first screen reader gets the automatic copy. This artwork is drawn later.
				var buffer := BackBufferCopy.new()
				buffer.copy_mode = BackBufferCopy.COPY_MODE_RECT
				# GL Compatibility 4.5.2 uses the rectangle in render target pixels.
				var to_target := picture.get_viewport_transform() * picture.get_global_transform()
				buffer.rect = (to_target * Rect2(Vector2.ZERO, picture.size)).grow(2.0)
				picture.add_child(buffer)
			_add_overlay(picture, material)
	return panes


func _add_label(parent: Node, caption: String, center_x: float, top: float, font_size: int) -> void:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("#f2dfbb"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(center_x - 150.0, top)
	label.size.x = 300.0
	parent.add_child(label)


func _add_overlay(picture: Control, material: ShaderMaterial) -> void:
	var overlay := ColorRect.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.material = material
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.add_child(overlay)


func _capture(viewport: SubViewport) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func _check_art(capture: Image, pane: Rect2, scale_factor: float) -> bool:
	var start := Vector2i((pane.position * scale_factor).ceil()) + Vector2i(2, 2)
	var end := Vector2i((pane.end * scale_factor).floor()) - Vector2i(2, 2)
	var half := capture.get_width() >> 1
	var levels := Vector2.ZERO
	var edge_energy := Vector2.ZERO
	for y in range(start.y, end.y, 5):
		var previous := Vector2(capture.get_pixel(start.x - 1, y).get_luminance(),
			capture.get_pixel(start.x - 1 + half, y).get_luminance())
		for x in range(start.x, end.x):
			var luma := Vector2(capture.get_pixel(x, y).get_luminance(), capture.get_pixel(x + half, y).get_luminance())
			var step := luma - previous
			levels += luma
			edge_energy += step * step
			previous = luma
	var brightness := levels.y / maxf(levels.x, 0.0001)
	var sharpness := edge_energy.y / maxf(edge_energy.x, 0.0001)
	print("CRT art %s y=%d brightness %.3f horizontal energy %.3f" % [capture.get_size(), start.y, brightness, sharpness])
	return brightness > 0.88 and brightness < 1.08 and sharpness > 0.2 and sharpness < 0.96


func _check_captions(capture: Image, scale_factor: float) -> bool:
	var half := capture.get_width() >> 1
	var half_width := ceili(100.0 * scale_factor)
	for art_top: float in ART_TOPS:
		var top := floori((art_top - 19.0) * scale_factor)
		var bottom := floori(art_top * scale_factor)
		var left := Rect2i((half >> 1) - half_width, top, 2 * half_width, bottom - top)
		var right := Rect2i(left.position + Vector2i(half, 0), left.size)
		if capture.get_region(left).get_data() != capture.get_region(right).get_data():
			return false
	return true


func _fail(message: String) -> void:
	push_error("CRT QA: " + message)
	quit(1)
