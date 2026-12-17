extends CanvasLayer
class_name SailingHUD

const WindRose := preload("res://hud/scripts/wind_rose.gd")
const PortLayout := preload("res://port_ui/scripts/responsive_layout.gd")
const InteriorTheme := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const SAFE_AREA_POLL_SECONDS := 0.25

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

@onready var wind_rose: WindRose = %CompassDial
@onready var wind_label: Label = %WindLabel
@onready var coord_label: Label = %CoordLabel
@onready var minimap_canvas: Control = %MinimapCanvas
@onready var navigation_instruments: HBoxContainer = $SafeAreaMargin/RootControl/TopRightInstruments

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
var _max_banner_width := 480.0
var _display_safe_rect := Rect2i()
var _safe_area_elapsed := 0.0
var _ship_minimap_norm: Vector2 = Vector2(0.55, 0.52)
var _command_buttons: Array[Button]
## Optional painter for the mini-map. When set, it replaces the built-in demo
## chart so a host project can draw its own coastline; see hud_bridge.gd.
var minimap_provider: Callable
var host_area: Control

func _ready() -> void:
	_command_buttons = [btn_lookout, btn_measure, btn_chart, btn_crew, btn_dock]
	var button_theme := InteriorTheme.build_theme()
	for button in [btn_sail_stop, btn_sail_half, btn_sail_full] + _command_buttons:
		button.focus_mode = Control.FOCUS_NONE
		button.theme = button_theme
		button.add_theme_font_size_override("font_size", 14)
	for button in _command_buttons:
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 18)
	btn_dock.theme_type_variation = &"CrimsonButton"
	btn_dock.add_theme_color_override("font_focus_color", InteriorTheme.COL_PAPER_HI)
	btn_dock.add_theme_color_override("font_hover_pressed_color", InteriorTheme.COL_PAPER_LT)
	log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_label.text = ""
	log_banner.hide()
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	if is_instance_valid(host_area):
		host_area.item_rect_changed.connect(_apply_safe_area)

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
	wind_rose.set_wind(_wind_target_rad, false)
	set_sail_level(_sail_level, false)

func _process(delta: float) -> void:
	wind_rose.needle.rotation = lerp_angle(wind_rose.needle.rotation, _wind_target_rad, clampf(delta * 6.0, 0.0, 1.0))
	minimap_canvas.queue_redraw()
	if OS.has_feature("mobile"):
		_safe_area_elapsed += delta
		if _safe_area_elapsed >= SAFE_AREA_POLL_SECONDS:
			_safe_area_elapsed = 0.0
			# Insets can change when Android reverses landscape without resizing the viewport.
			if _display_safe_rect != DisplayServer.get_display_safe_area():
				_apply_safe_area()

## Automatically adapts HUD margins to Samsung Galaxy S23 Ultra (and any notch/punch-hole display)
func _apply_safe_area() -> void:
	var viewport := get_viewport()
	var bounds := viewport.get_visible_rect()
	var mobile := OS.has_feature("mobile")
	var touch := mobile or simulate_s23u_safe_area_in_editor or PortLayout.compute(bounds.size).is_touch_profile
	var limits := bounds.grow_individual(-34, -10, -26, -14) if touch else bounds.grow_individual(-8, -8, -10, -8)
	if mobile:
		_display_safe_rect = DisplayServer.get_display_safe_area()
		limits = _fit_display_safe_area(limits, Rect2(_display_safe_rect), viewport.get_screen_transform())
	if simulate_s23u_safe_area_in_editor:
		var left := maxf(limits.position.x, bounds.position.x + simulated_punch_hole_margin_px)
		limits = Rect2(Vector2(left, limits.position.y), Vector2(limits.end.x - left, limits.size.y))
	if is_instance_valid(host_area):
		limits = limits.intersection(host_area.get_global_rect())
	if not limits.has_area():
		return
	safe_margin.offset_left = ceilf(limits.position.x - bounds.position.x)
	safe_margin.offset_top = ceilf(limits.position.y - bounds.position.y)
	safe_margin.offset_right = floorf(limits.end.x - bounds.end.x)
	safe_margin.offset_bottom = floorf(limits.end.y - bounds.end.y)
	for edge in ["left", "right", "top", "bottom"]:
		safe_margin.add_theme_constant_override("margin_" + edge, base_padding_px)
	_max_banner_width = clampf(limits.size.x - 2.0 * (236.0 + base_padding_px + 12.0), 120.0, 480.0)
	_fit_log_banner()
	for button in [btn_sail_stop, btn_sail_half, btn_sail_full]:
		button.custom_minimum_size = Vector2(60, 42) if touch else Vector2(48, 32)
	for button in _command_buttons:
		var width := 66.0 if button == btn_dock else 58.0
		button.custom_minimum_size = Vector2(width, 48) if touch else Vector2(width - 8.0, 42)


static func _fit_display_safe_area(limits: Rect2, display_safe: Rect2, viewport_to_screen: Transform2D) -> Rect2:
	if display_safe.has_area():
		var intersection := limits.intersection(viewport_to_screen.affine_inverse() * display_safe)
		if intersection.has_area():
			return intersection
	return limits

func _emit_cmd(cmd_id: String) -> void:
	command_pressed.emit(cmd_id)

func set_sail_level(level: int, emit_sig: bool = true) -> void:
	_sail_level = clampi(level, 0, 2)
	btn_sail_stop.set_pressed_no_signal(_sail_level == 0)
	btn_sail_half.set_pressed_no_signal(_sail_level == 1)
	btn_sail_full.set_pressed_no_signal(_sail_level == 2)
	if emit_sig:
		sail_level_changed.emit(_sail_level)

## Replaces the demo face in the status bar with the captain the player picked.
func set_captain_portrait(texture: Texture2D) -> void:
	if portrait_tex == null or texture == null:
		return
	portrait_tex.texture = texture
	portrait_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED


func update_voyage_status(date_str: String, days: int, food: float, water: float, crew: int, hull: int) -> void:
	date_label.text = date_str
	days_label.text = "第%d日" % days
	food_label.text = String.num(food, 1).trim_suffix(".0")
	water_label.text = String.num(water, 1).trim_suffix(".0")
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
	if not wind_rose.needle.visible or force_level == 0:
		wind_rose.set_wind(wind_angle_rad, force_level > 0)
	wind_label.text = "风力 %d" % force_level

func show_wind_report(force_level: int) -> void:
	show_log_message("海面无风" if force_level == 0 else "风吹向%s · 风力 %d" % [_angle_to_cn_dir(_wind_target_rad), force_level])

func show_log_message(text: String, duration_sec: float = 2.8) -> void:
	log_label.text = text.strip_edges() if duration_sec > 0 else ""
	log_banner.visible = not log_label.text.is_empty()
	_log_timer = null
	if not log_banner.visible:
		return
	_fit_log_banner()
	_log_timer = get_tree().create_timer(duration_sec)
	var current_timer := _log_timer
	current_timer.timeout.connect(func():
		if _log_timer == current_timer:
			log_banner.hide()
			log_label.text = ""
			_log_timer = null
	)

func _fit_log_banner() -> void:
	var font := log_label.get_theme_font("font")
	var font_size := log_label.get_theme_font_size("font_size")
	var text_width := 0.0
	for line in log_label.text.split("\n"):
		text_width = maxf(text_width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	var half_width := clampf(text_width + 28.0, 120.0, _max_banner_width) * 0.5
	log_banner.offset_left = -half_width
	log_banner.offset_right = half_width
	log_banner.offset_bottom = 26.0

func _angle_to_cn_dir(rad: float) -> String:
	var deg := fposmod(rad_to_deg(rad), 360.0)
	var dirs := ["正东", "东南", "正南", "西南", "正西", "西北", "正北", "东北"]
	return dirs[int(round(deg / 45.0)) % 8]

## Draws an authentic 16th-century parchment Portolan mini-map inside the top-right box
func _on_minimap_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var tapped := false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		tapped = true
	elif event is InputEventScreenTouch and event.pressed and not event.canceled:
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
