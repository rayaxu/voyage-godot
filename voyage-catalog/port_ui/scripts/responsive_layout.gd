class_name PortResponsiveLayout
extends RefCounted

## Dual-Platform Layout Calculator for Top-Down Walkable Port UI:
##  1. PC Desktop (16:9, 960x540 base):
##     - WASD / Arrow Keys + Click-to-Walk on map (Virtual D-Pad hidden)
##     - Bottom-Right 5-button command dock matching the Sailing HUD exact rhythm
##  2. Samsung Galaxy S23 Ultra (19.3:9 landscape, 3088x1440 -> 1158x540 logical):
##     - Left-Thumb Antique Brass Virtual D-Pad (118x118) + Tap-to-Walk
##     - Right-Thumb 5 enlarged buttons (64x62, Crimson Sail 74x62)
##     - Automatic punch-hole (left 34px), curved glass (right 26px), and gesture pill (bottom 14px) safe areas

enum ProfileMode { AUTO, PC_16_9, S23U_TOUCH }

class LayoutMetrics:
	var is_touch_profile: bool = false
	var safe_left: float = 8.0
	var safe_right: float = 10.0
	var safe_top: float = 8.0
	var safe_bottom: float = 8.0

	var show_dpad: bool = false
	var dpad_size: float = 118.0

	var cmd_btn_size: Vector2 = Vector2(48, 50)
	var sail_btn_size: Vector2 = Vector2(56, 50)
	var cmd_gap: int = 4

	var show_hotkeys: bool = true
	var drawer_width: float = 556.0
	var drawer_height: float = 326.0
	var row_height: int = 28
	var profile_tag: String = "PC 16:9 键鼠"


static func compute(viewport_size: Vector2, mode: int = ProfileMode.AUTO) -> LayoutMetrics:
	var m := LayoutMetrics.new()
	var aspect := viewport_size.x / maxf(viewport_size.y, 1.0)
	var has_touch := OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()

	var use_s23u := false
	match mode:
		ProfileMode.S23U_TOUCH:
			use_s23u = true
		ProfileMode.PC_16_9:
			use_s23u = false
		_:
			use_s23u = has_touch or aspect >= 1.98

	m.is_touch_profile = use_s23u

	if use_s23u:
		m.profile_tag = "S23 Ultra 19.3:9 触控"
		var real_safe := _query_logical_safe_insets(viewport_size)
		m.safe_left   = maxf(34.0, real_safe.x)
		m.safe_top    = maxf(10.0, real_safe.y)
		m.safe_right  = maxf(26.0, real_safe.z)
		m.safe_bottom = maxf(14.0, real_safe.w)

		m.show_dpad = true
		m.dpad_size = 118.0

		var usable_w := viewport_size.x - m.safe_left - m.safe_right
		if usable_w >= 960.0:
			# Generous ~8.5mm physical right-thumb buttons balancing the left D-pad!
			m.cmd_btn_size  = Vector2(64, 62)
			m.sail_btn_size = Vector2(74, 62)
			m.cmd_gap       = 6
		else:
			m.cmd_btn_size  = Vector2(54, 56)
			m.sail_btn_size = Vector2(64, 56)
			m.cmd_gap       = 4

		m.show_hotkeys = false
		m.drawer_width = minf(632.0, usable_w - 40.0)
		m.drawer_height = 340.0
		m.row_height = 34
	else:
		m.profile_tag = "PC 16:9 键鼠"
		m.safe_left   = 8.0
		m.safe_top    = 8.0
		m.safe_right  = 10.0
		m.safe_bottom = 8.0

		m.show_dpad = false
		m.cmd_btn_size  = Vector2(48, 50)
		m.sail_btn_size = Vector2(56, 50)
		m.cmd_gap       = 4

		m.show_hotkeys = true
		m.drawer_width = minf(560.0, viewport_size.x - 48.0)
		m.drawer_height = 324.0
		m.row_height = 28

	return m


static func _query_logical_safe_insets(viewport_size: Vector2) -> Vector4:
	# Desktop safe-area rectangles describe the monitor, not the game window.
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var screen_size := Vector2(DisplayServer.window_get_size())
	if screen_size.x <= 0 or screen_size.y <= 0:
		return Vector4.ZERO
	var safe_rect := Rect2(DisplayServer.get_display_safe_area())
	if safe_rect.size.x <= 0 or safe_rect.size.y <= 0:
		return Vector4.ZERO

	var sx := viewport_size.x / screen_size.x
	var sy := viewport_size.y / screen_size.y
	return Vector4(
		maxf(0.0, safe_rect.position.x * sx),
		maxf(0.0, safe_rect.position.y * sy),
		maxf(0.0, (screen_size.x - (safe_rect.position.x + safe_rect.size.x)) * sx),
		maxf(0.0, (screen_size.y - (safe_rect.position.y + safe_rect.size.y)) * sy)
	)
