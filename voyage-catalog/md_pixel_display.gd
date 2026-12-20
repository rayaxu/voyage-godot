extends CanvasLayer
## One pass above the game's canvases. Never sample adjacent texels or alter input.
## Only drawing surfaces (not the simulation) use the physical pixel scale.
signal profile_changed
const KINDS := ["crt", "4x", "native", "scan"]
const NAMES := ["CRT 扫描线", "4× 像素", "MD 原色", "MD 淡扫描线"]
const TAG := &"_voyage_pixel_profile"
const SHADER := preload("res://md_pixel_display.gdshader")
var _paper := ColorRect.new()
var _ink := ShaderMaterial.new()
var _profile := ""
const FACE_GROUP := &"_voyage_md_faces"
var _faces := preload("res://md_story_face.gd").new()

# A TextureRect can be re-used as the speaker changes. Its draw signal
# follows texture assignments, including atlas changes within one sheet.
static func watch_face(rect: TextureRect) -> void:
	if not rect.is_inside_tree():
		var entered := watch_face.bind(rect)
		if not rect.tree_entered.is_connected(entered): rect.tree_entered.connect(entered, CONNECT_ONE_SHOT)
		return
	var node := rect.get_parent()
	while node:
		if node.has_meta(TAG):
			var display = node.get_meta(TAG)
			display._track_face(rect)
			return
		node = node.get_parent()

func _track_face(rect: TextureRect) -> void:
	if not _ink.shader or rect.is_in_group(FACE_GROUP): return
	rect.add_to_group(FACE_GROUP)
	rect.draw.connect(_filter_face.bind(rect))
	_filter_face(rect)

func _filter_face(rect: TextureRect) -> void:
	_faces.apply(rect, visible)

func _refresh_faces() -> void:
	if not _ink.shader: return
	for rect in get_tree().get_nodes_in_group(FACE_GROUP):
		if get_parent().is_ancestor_of(rect): _filter_face(rect)


# Only scan mode watches for new panels. Use live rectangles so choices,
# inspect sheets and the moving talk window do not acquire a dark grille.
const PAPER_SLOTS := 12 # Keep in sync with paper_bounds in the shader.
const PaperSkin = preload("res://interior_ui/scripts/md_parchment.gd")
var _panels: Array[Control] = []
var _sent := PackedVector4Array()
var _count := 0

# x is the physical height of one art texel, y the phase origin in pixels.
# Menus without art use the old screen-wide pitch. Groups follow node lifetime.
const RASTER_GROUP := &"_voyage_md_rasters"
var _grid := Vector2.ZERO

static func raster(view: CanvasItem, step: float, anchor: Vector2, priority: float) -> Vector3:
	var tx := view.get_viewport_transform() * view.get_global_transform()
	var physical := tx.get_scale().y * step
	# Some tall rooms must scale fractionally to keep the doorway on screen.
	# A mismatched beam walks across their texels. Leave the palette on its own.
	var pitch := roundf(physical)
	if absf(physical - pitch) > .001: pitch = 1.0
	pitch = maxf(1.0, pitch)
	return Vector3(pitch, fposmod(roundf((tx * anchor).y), pitch), priority)

func _sync_raster() -> void:
	var best := Vector3.ZERO
	for view in get_tree().get_nodes_in_group(RASTER_GROUP):
		if view.get_meta(TAG, null) != self or view.get_viewport() != get_viewport(): continue
		if view.is_queued_for_deletion() or not view.is_visible_in_tree(): continue
		var next: Vector3 = view._md_raster()
		if next.z >= best.z: best = next
	var grid := Vector2(best.x, best.y)
	if grid == _grid: return
	_grid = grid
	_ink.set_shader_parameter("art_grid", grid)

func _watch_panels(active: bool) -> void:
	if active:
		if get_tree().node_added.is_connected(_track_panel): return
		get_tree().node_added.connect(_track_panel)
		for type_name in ["Panel", "PanelContainer"]:
			for node in get_parent().find_children("*", type_name, true, false):
				_track_panel(node)
		RenderingServer.frame_pre_draw.connect(_sync_paper)
		_sync_paper()
	else:
		if get_tree().node_added.is_connected(_track_panel):
			get_tree().node_added.disconnect(_track_panel)
		if RenderingServer.frame_pre_draw.is_connected(_sync_paper):
			RenderingServer.frame_pre_draw.disconnect(_sync_paper)
		_panels.clear()

func _exit_tree() -> void:
	_watch_panels(false)

func _track_panel(node: Node) -> void:
	if not (node is Panel or node is PanelContainer): return
	if node.get_viewport() != get_viewport() or not get_parent().is_ancestor_of(node): return
	if node not in _panels: _panels.append(node)

func _is_paper(panel: Control) -> bool:
	if panel.theme_type_variation == &"ScrollDialoguePanel": return true
	if not panel.has_theme_stylebox_override(&"panel"): return false
	var skin := panel.get_theme_stylebox(&"panel") as StyleBoxTexture
	return skin != null and skin.texture == PaperSkin.paper().texture

func _sync_paper() -> void:
	if _paper.size.x < 1 or _paper.size.y < 1: return
	_sync_raster()
	var screen := _paper.get_global_transform_with_canvas().affine_inverse()
	var bounds := PackedVector4Array()
	var count := 0
	for i in range(_panels.size() - 1, -1, -1):
		var panel := _panels[i]
		if not is_instance_valid(panel) or not panel.is_inside_tree() or not get_parent().is_ancestor_of(panel):
			_panels.remove_at(i)
			continue
		if not panel.is_visible_in_tree() or not _is_paper(panel): continue
		var rect := screen * panel.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, panel.size)
		if not rect.has_area(): continue
		var a := rect.position / _paper.size
		var b := rect.end / _paper.size
		if count >= PAPER_SLOTS:
			# If a custom screen has more sheets, keep text legible across it.
			bounds[0] = Vector4(0, 0, 1, 1)
			count = 1
			break
		bounds.append(Vector4(a.x, a.y, b.x, b.y))
		count += 1
	bounds.resize(PAPER_SLOTS)
	if bounds == _sent and _count == count: return
	_sent = bounds
	_count = count
	_ink.set_shader_parameter("paper_bounds", bounds)
	_ink.set_shader_parameter("paper_count", count)

func mount(host: Control) -> void:
	name = "MDPixelDisplay"
	layer = 120
	visible = false
	host.set_meta(TAG, self)
	host.add_child(self, false, Node.INTERNAL_MODE_BACK)
	var capture := BackBufferCopy.new()
	capture.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(capture)
	_paper.name = "PixelPass"
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.focus_mode = Control.FOCUS_NONE
	add_child(_paper)
	_paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if DisplayServer.get_name() != "headless":
		_ink.shader = SHADER
		_paper.material = _ink
	get_viewport().size_changed.connect(_resize)

func select(kind: String) -> void:
	if kind == _profile: return
	_profile = kind
	visible = kind in ["native", "scan"]
	if _ink.shader:
		_ink.set_shader_parameter("scanlines", kind == "scan")
		_watch_panels(kind == "scan")
	profile_changed.emit()
	_refresh_faces()

func _resize() -> void:
	# A 960→1920 resize can leave the logical Control size unchanged.
	if visible:
		profile_changed.emit()
		_refresh_faces()

static func register(view: CanvasItem, refresh: Callable) -> void:
	var owner := view.get_parent()
	while owner != null:
		if owner.has_meta(TAG):
			var display = owner.get_meta(TAG)
			view.set_meta(TAG, display)
			if view.has_method(&"_md_raster") and not view.is_in_group(RASTER_GROUP):
				view.add_to_group(RASTER_GROUP)
			if not display.profile_changed.is_connected(refresh):
				display.profile_changed.connect(refresh)
			return
		owner = owner.get_parent()

static func enabled(view: CanvasItem) -> bool:
	if not view.has_meta(TAG): return false
	var display = view.get_meta(TAG)
	return is_instance_valid(display) and display.visible

static func target_scale(view: CanvasItem) -> float:
	return maxf(.01, (view.get_viewport_transform() * view.get_global_transform()).get_scale().y)

static func equal_axes(view: CanvasItem, scalar: float) -> Vector2:
	var axes := (view.get_viewport_transform() * view.get_global_transform()).get_scale()
	if axes.x <= 0.0 or axes.y <= 0.0: return Vector2.ONE * scalar
	return Vector2(scalar * axes.y / axes.x, scalar)

static func street_step(height: float) -> float:
	# One MD frame is 224 lines. Keep a 16 px sailor legible at 540p.
	return maxf(3.0 if height >= 512.0 else 1.0, roundf(height / 224.0))

static func align(pos: Vector2, view: CanvasItem) -> Vector2:
	var transform := view.get_viewport_transform() * view.get_global_transform()
	if is_zero_approx(transform.determinant()): return pos
	return transform.affine_inverse() * (transform * pos).round()
