extends CanvasLayer
class_name SailingHUD

## Emitted when the player switches sail speed (0 = Stop, 1 = Half, 2 = Full)
signal sail_level_changed(level: int)
## Emitted when any nautical command button is pressed ("lookout", "measure", "chart", "crew", "dock")
signal command_pressed(cmd_id: String)
## Emitted when the player taps the mini-map, so a host can swap its scale.
signal minimap_tapped

@export_group("Display & Safe Area")
## Enable in desktop editor to simulate Samsung Galaxy S23 Ultra landscape camera punch-hole margin
@export var simulate_s23u_safe_area_in_editor: bool = false
@export var base_padding_px: int = 8
@export var simulated_punch_hole_margin_px: int = 24

@onready var safe_margin: MarginContainer = $SafeAreaMargin
@onready var portrait_tex: TextureRect = $SafeAreaMargin/RootControl/TopLeftStatus/StatusRow/PortraitFrame/PortraitTex
@onready var date_label: Label = %DateLabel
@onready var days_label: Label = %DaysLabel
@onready var food_label: Label = %FoodLabel
@onready var water_label: Label = %WaterLabel
@onready var crew_label: Label = %CrewLabel
@onready var hull_label: Label = %HullLabel

@onready var log_banner: PanelContainer = %LogBanner
@onready var log_label: Label = %LogLabel

@onready var wind_needle: TextureRect = %WindNeedle
@onready var wind_label: Label = %WindLabel
@onready var coord_label: Label = %CoordLabel
@onready var minimap_canvas: Control = %MinimapCanvas

@onready var btn_sail_stop: Button = %BtnSailStop
@onready var btn_sail_half: Button = %BtnSailHalf
@onready var btn_sail_full: Button = %BtnSailFull
@onready var heading_label: Label = %HeadingLabel

@onready var btn_lookout: Button = %BtnLookout
@onready var btn_measure: Button = %BtnMeasure
@onready var btn_chart: Button = %BtnChart
@onready var btn_crew: Button = %BtnCrew
@onready var btn_dock: Button = %BtnDock

var _sail_level: int = 2
var _wind_target_rad: float = deg_to_rad(225.0)
var _log_timer: SceneTreeTimer = null
var _ship_minimap_norm: Vector2 = Vector2(0.55, 0.52)
## Optional painter for the mini-map. When set, it replaces the built-in demo
## chart so a host project can draw its own coastline; see hud_bridge.gd.
var minimap_provider: Callable

func _ready() -> void:
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)

	btn_sail_stop.pressed.connect(func(): set_sail_level(0, true))
	btn_sail_half.pressed.connect(func(): set_sail_level(1, true))
	btn_sail_full.pressed.connect(func(): set_sail_level(2, true))

	btn_lookout.pressed.connect(func(): _emit_cmd("lookout"))
	btn_measure.pressed.connect(func(): _emit_cmd("measure"))
	btn_chart.pressed.connect(func(): _emit_cmd("chart"))
	btn_crew.pressed.connect(func(): _emit_cmd("crew"))
	btn_dock.pressed.connect(func(): _emit_cmd("dock"))

	minimap_canvas.draw.connect(_on_minimap_draw)
	minimap_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	minimap_canvas.gui_input.connect(_on_minimap_input)
	wind_needle.pivot_offset = wind_needle.custom_minimum_size * 0.5
	wind_needle.rotation = _wind_target_rad
	log_banner.visible = false
	set_sail_level(_sail_level, false)

func _process(delta: float) -> void:
	wind_needle.rotation = lerp_angle(wind_needle.rotation, _wind_target_rad, clampf(delta * 6.0, 0.0, 1.0))
	minimap_canvas.queue_redraw()

## Automatically adapts HUD margins to Samsung Galaxy S23 Ultra (and any notch/punch-hole display)
func _apply_safe_area() -> void:
	var left_pad := base_padding_px
	var right_pad := base_padding_px
	var top_pad := base_padding_px
	var bottom_pad := base_padding_px

	if OS.has_feature("mobile"):
		var safe_rect: Rect2i = DisplayServer.get_display_safe_area()
		var win_size: Vector2i = DisplayServer.window_get_size()
		var vp_size: Vector2 = get_viewport().get_visible_rect().size
		if win_size.x > 0 and win_size.y > 0:
			var scale_x := vp_size.x / float(win_size.x)
			var scale_y := vp_size.y / float(win_size.y)
			left_pad += int(round(safe_rect.position.x * scale_x))
			top_pad += int(round(safe_rect.position.y * scale_y))
			right_pad += int(round((win_size.x - safe_rect.end.x) * scale_x))
			bottom_pad += int(round((win_size.y - safe_rect.end.y) * scale_y))
	elif simulate_s23u_safe_area_in_editor:
		left_pad += simulated_punch_hole_margin_px
		right_pad += int(simulated_punch_hole_margin_px * 0.5)

	safe_margin.add_theme_constant_override("margin_left", left_pad)
	safe_margin.add_theme_constant_override("margin_right", right_pad)
	safe_margin.add_theme_constant_override("margin_top", top_pad)
	safe_margin.add_theme_constant_override("margin_bottom", bottom_pad)

func _emit_cmd(cmd_id: String) -> void:
	command_pressed.emit(cmd_id)

func set_sail_level(level: int, emit_sig: bool = true) -> void:
	_sail_level = clampi(level, 0, 2)
	btn_sail_stop.button_pressed = (_sail_level == 0)
	btn_sail_half.button_pressed = (_sail_level == 1)
	btn_sail_full.button_pressed = (_sail_level == 2)
	if emit_sig:
		sail_level_changed.emit(_sail_level)

## Replaces the demo face in the status bar with the captain the player picked.
func set_captain_portrait(texture: Texture2D) -> void:
	if portrait_tex == null or texture == null:
		return
	portrait_tex.texture = texture
	portrait_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED


func update_voyage_status(date_str: String, days: int, food: int, water: int, crew: int, hull: int) -> void:
	date_label.text = date_str
	days_label.text = "第%d日" % days
	food_label.text = str(food)
	water_label.text = str(water)
	crew_label.text = str(crew)
	hull_label.text = str(hull)

func update_navigation(heading_rad: float, knots: float, lat_deg: int, lon_deg: int, minimap_norm: Vector2) -> void:
	var dir_name := _angle_to_cn_dir(heading_rad)
	heading_label.text = "%s · %d节" % [dir_name, int(round(knots))]
	var ns := "N" if lat_deg >= 0 else "S"
	var ew := "E" if lon_deg >= 0 else "W"
	coord_label.text = "%s%02d° %s%02d°" % [ns, abs(lat_deg), ew, abs(lon_deg)]
	_ship_minimap_norm = minimap_norm.clamp(Vector2(0.08, 0.08), Vector2(0.92, 0.92))

func set_wind(wind_angle_rad: float, force_level: int) -> void:
	_wind_target_rad = wind_angle_rad
	wind_label.text = "风力 %d" % force_level

func show_log_message(text: String, duration_sec: float = 2.8) -> void:
	log_label.text = text
	log_banner.visible = true
	_log_timer = get_tree().create_timer(duration_sec)
	var current_timer := _log_timer
	current_timer.timeout.connect(func():
		if _log_timer == current_timer:
			log_banner.visible = false
	)

func _angle_to_cn_dir(rad: float) -> String:
	var deg := fposmod(rad_to_deg(rad), 360.0)
	var dirs := ["正东", "东南", "正南", "西南", "正西", "西北", "正北", "东北"]
	return dirs[int(round(deg / 45.0)) % 8]

## Draws an authentic 16th-century parchment Portolan mini-map inside the top-right box
func _on_minimap_input(event: InputEvent) -> void:
	var tapped := false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		tapped = true
	elif event is InputEventScreenTouch and event.pressed:
		tapped = true
	if tapped:
		minimap_tapped.emit()
		minimap_canvas.accept_event()


func _on_minimap_draw() -> void:
	if minimap_provider.is_valid():
		minimap_provider.call(minimap_canvas)
		return
	var sz := minimap_canvas.size
	# Aged sea-chart parchment water tint
	minimap_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color("#3b648c"))
	# Faint Portolan rhumb lines
	minimap_canvas.draw_line(Vector2(0, sz.y * 0.5), Vector2(sz.x, sz.y * 0.5), Color(0.94, 0.89, 0.75, 0.22), 1.0)
	minimap_canvas.draw_line(Vector2(sz.x * 0.5, 0), Vector2(sz.x * 0.5, sz.y), Color(0.94, 0.89, 0.75, 0.22), 1.0)
	# Antique olive coastline landmass (Iberia demo)
	var coast := PackedVector2Array([
		Vector2(0, 0), Vector2(sz.x * 0.44, 0), Vector2(sz.x * 0.34, sz.y * 0.32),
		Vector2(sz.x * 0.30, sz.y * 0.72), Vector2(0, sz.y * 0.78)
	])
	minimap_canvas.draw_colored_polygon(coast, Color("#c8b27c"))
	minimap_canvas.draw_polyline(coast, Color("#261a12"), 1.0)
	# Port marker (Lisbon gold dot)
	minimap_canvas.draw_rect(Rect2(Vector2(sz.x * 0.29, sz.y * 0.40), Vector2(3, 3)), Color("#e8c850"))
	# Blinking vermilion ship marker
	if int(Time.get_ticks_msec() / 420) % 2 == 0:
		var sp := Vector2(sz.x * _ship_minimap_norm.x, sz.y * _ship_minimap_norm.y)
		minimap_canvas.draw_rect(Rect2(sp - Vector2(2, 2), Vector2(4, 4)), Color("#a63228"))
		minimap_canvas.draw_rect(Rect2(sp - Vector2(1, 1), Vector2(2, 2)), Color("#f8f3e2"))
