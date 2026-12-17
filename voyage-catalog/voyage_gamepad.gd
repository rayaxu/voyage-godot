extends CanvasLayer
## Shared controller adapter. Capture before the stage, then dispatch to the live controls.
const PAD_DIR := {JOY_BUTTON_DPAD_UP: Vector2.UP, JOY_BUTTON_DPAD_DOWN: Vector2.DOWN,
	JOY_BUTTON_DPAD_LEFT: Vector2.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT}
const MOVE_KEYS := {Vector2.UP: KEY_W, Vector2.DOWN: KEY_S, Vector2.LEFT: KEY_A, Vector2.RIGHT: KEY_D}
const SIDE := {Vector2.UP: SIDE_TOP, Vector2.DOWN: SIDE_BOTTOM, Vector2.LEFT: SIDE_LEFT, Vector2.RIGHT: SIDE_RIGHT}
const DEAD_ZONE := 0.32
const AXIS_NOISE := 0.10

var host
var device := -1
var left := Vector2.ZERO
var wait_for_neutral := false
var right := Vector2.ZERO
var buttons := {}
var held := Vector2.ZERO
var repeat_delay := 0.0
var moving_stage: Node
var stage_key := KEY_NONE
var focus_mode := false
var pointer_mode := false
var cursor := Vector2.ZERO
var pointer_down := false
var ring := Panel.new()
var pointer := Polygon2D.new()
var owner_id := 0
var engaged := false
var choice_field: OptionButton
var choice_list: PanelContainer
var choice_cursor := -1


func _ready() -> void:
	host = get_parent()
	layer = 100
	var style := StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	style.border_color = Color("#ffcb52")
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	style.draw_center = false
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.add_theme_stylebox_override("panel", style)
	ring.hide()
	add_child(ring)
	pointer.polygon = PackedVector2Array([Vector2.ZERO, Vector2(5, 18), Vector2(9, 10), Vector2(17, 8)])
	pointer.color = Color("#ffe399")
	var edge := Line2D.new()
	edge.points = pointer.polygon
	edge.closed = true
	edge.width = 1.6
	edge.default_color = Color("#481b0c")
	pointer.add_child(edge)
	pointer.hide()
	add_child(pointer)
	Input.joy_connection_changed.connect(_connection_changed)
	_sync_interface.call_deferred()


func _sync_interface() -> void:
	if is_inside_tree() and host == get_tree().current_scene:
		host.md_ui.switch(OS.has_feature("pc") or not Input.get_connected_joypads().is_empty())


func _connection_changed(id: int, connected: bool) -> void:
	if not connected and (id == device or Input.get_connected_joypads().is_empty()):
		if is_instance_valid(host.sea): host.sea.stop_sailing()
		_reset()
	_sync_interface.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and is_node_ready():
		_reset()


func _reset() -> void:
	_close_choices(false)
	if pointer_down: _click(false)
	buttons.clear()
	left = Vector2.ZERO
	wait_for_neutral = false
	right = Vector2.ZERO
	held = Vector2.ZERO
	_move(Vector2.ZERO)
	device = -1
	engaged = false
	pointer_mode = false
	focus_mode = false
	pointer.hide()
	ring.hide()


func _input(event: InputEvent) -> void:
	if not (event is InputEventJoypadMotion or event is InputEventJoypadButton):
		if engaged and (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey) and event.device >= 0 and event.is_pressed():
			_reset()
		return
	# Do not let the built-in ui_accept or ui_left process the same event twice.
	get_viewport().set_input_as_handled()
	if Input.has_meta(&"voyage_replay") and event.device in Input.get_connected_joypads(): return
	if device != -1 and device != event.device:
		if not event is InputEventJoypadButton or not event.pressed: return
		_reset()
	if event is InputEventJoypadMotion:
		if event.axis < JOY_AXIS_LEFT_X or event.axis > JOY_AXIS_RIGHT_Y: return
		# Ignore background inputs when the game has lost focus.
		if device == -1 and event.device in Input.get_connected_joypads() and not get_window().has_focus(): return
		device = event.device
		# Reject cross-axis jitter even when the other axis is fully deflected.
		var value := 0.0 if absf(event.axis_value) < AXIS_NOISE else float(event.axis_value)
		if event.axis in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
			right[event.axis - JOY_AXIS_RIGHT_X] = value
			if right.length() > DEAD_ZONE:
				engaged = true
				if not pointer_mode:
					cursor = get_viewport().get_visible_rect().size * 0.5
					pointer_mode = true
					focus_mode = false
					held = Vector2.ZERO
					_move(Vector2.ZERO)
			return
		left[event.axis] = value
		if left.length() <= DEAD_ZONE: wait_for_neutral = false
		_direction()
		return
	device = event.device
	var code: int = event.button_index
	if PAD_DIR.has(code):
		if event.pressed: buttons[code] = true
		else: buttons.erase(code)
		_direction()
		return
	if is_instance_valid(choice_list):
		if event.pressed and code in [JOY_BUTTON_A, JOY_BUTTON_B]:
			_close_choices(code == JOY_BUTTON_A)
		return
	if code == JOY_BUTTON_A and pointer_down and not event.pressed:
		_click(false)
		return
	if not event.pressed: return
	engaged = true
	if pointer_mode and code == JOY_BUTTON_A:
		_click(true)
		return
	if pointer_mode:
		if pointer_down: _click(false)
		pointer_mode = false
		if code == JOY_BUTTON_B: return
	_move(Vector2.ZERO)
	held = Vector2.ZERO
	match code:
		JOY_BUTTON_A: _accept()
		JOY_BUTTON_B:
			if is_instance_valid(host._east_page) and host._east_page.is_visible_in_tree():
				if host._east_page.has_method("back_to_orders"):host._east_page.back_to_orders()
				return
			if _shore() != null and _shore().back(): return
			if host.md_ui.battle_back(): return
			if focus_mode and not host._has_gameplay_modal():
				focus_mode = false
				get_viewport().gui_release_focus()
			elif is_instance_valid(host.port_ui) and host.port_ui._speech_panel.visible:
				host.port_ui._close_speech()
			elif host._cancel_gameplay_modal():
				return
			elif is_instance_valid(host._sea_dialogue) and host._sea_dialogue.is_visible_in_tree():
				var next: Button = host._sea_dialogue.next
				if is_instance_valid(next) and next.is_visible_in_tree() and not next.disabled:
					next.pressed.emit()
			elif host.page in ["select", "catalog"]:
				host._navigate("title")
			elif host.md_ui.back_at_counter():
				return
			elif is_instance_valid(host.sea) and not host._has_gameplay_modal():
				if host.md_ui.enabled:
					host.md_ui.commands(false, "", true)
				else:
					host.sea.stop_sailing()
			elif host.page == "play":
				host._cancel_facility()
		JOY_BUTTON_X: _tap_key(KEY_B)
		JOY_BUTTON_Y: _tap_key(KEY_C if is_instance_valid(host.sea) else KEY_I)
		JOY_BUTTON_START:
			if host.page == "title":
				if host.md_ui.enabled and host.md_ui.title_step != host.md_ui.TitleStep.MENU:
					host.md_ui.advance_title()
				elif host.md_ui.enabled:
					_accept()
				else:
					host._navigate("select")
			elif host.page != "select":
				_tap_key(KEY_F1)
		JOY_BUTTON_BACK:
			if host.page == "play" and host._commands_available(): host.toggle_speed()
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			if host._fleet_page(-1 if code==JOY_BUTTON_LEFT_SHOULDER else 1):return
			focus_mode = true
			_focus_step(Vector2.ZERO, -1 if code == JOY_BUTTON_LEFT_SHOULDER else 1)


func _direction() -> void:
	var axis := Vector2.ZERO
	for button in buttons: axis += PAD_DIR[button]
	if buttons.is_empty() and not wait_for_neutral and left.length() > DEAD_ZONE:
		axis = left.normalized()
	if axis.is_equal_approx(held): return
	if is_instance_valid(choice_list):
		if axis != Vector2.ZERO and _cardinal(axis) != _cardinal(held):
			_step_choice(-1 if _cardinal(axis) in [Vector2.UP, Vector2.LEFT] else 1)
			repeat_delay = 0.36
		held = axis
		return
	var prev := _cardinal(held)
	held = axis
	if axis == Vector2.ZERO:
		_move(Vector2.ZERO)
		return
	engaged = true
	if pointer_down: _click(false)
	pointer_mode = false
	# JP also dismisses a lookout's report with a fresh helm input.
	# Do not steer through a yes/no choice or a held direction.
	if host.md_ui.enabled and is_instance_valid(host._port_popup) and host._port_popup.name == &"SightingReport":
		host._close_port_popup()
	if _walking():
		owner_id = _context_id()
		_move(axis.normalized())
	elif _cardinal(axis) != prev:
		repeat_delay = 0.36
		_focus_step(_cardinal(axis))


func _cardinal(axis: Vector2) -> Vector2:
	if absf(axis.x) > absf(axis.y): return Vector2(signf(axis.x), 0)
	return Vector2(0, signf(axis.y))


func _walking() -> bool:
	if focus_mode or host.page != "play" or host._has_gameplay_modal(): return false
	if host.md_ui.menu_open or (is_instance_valid(host._interior) and host._interior.md_detail): return false
	if is_instance_valid(host.port_ui) and host.port_ui.is_visible_in_tree():
		return not host.port_ui.is_cutscene_active()
	if is_instance_valid(host.sea) and host.sea.is_visible_in_tree(): return true
	return is_instance_valid(host._live_stage) and host._live_stage._can_free_walk()


func _context_id() -> int:
	# Shoulder-button focus belongs to the current panel. A village and
	# a shore camp share the same sea node; both must release the helm.
	for node in [host._east_page, host._port_popup, host._sea_commands_panel, host._village_panel, _shore(), host._live_stage, host.sea, host.port_ui]:
		if is_instance_valid(node) and node.is_visible_in_tree(): return node.get_instance_id()
	return 0


func _move(axis: Vector2) -> void:
	if is_instance_valid(host.port_ui):
		host.port_ui.gamepad_direction = axis
	if is_instance_valid(host.sea):
		host.sea.set_gamepad_course(axis)
	var stage = host._live_stage
	var key: Key = MOVE_KEYS.get(_cardinal(axis), KEY_NONE) if is_instance_valid(stage) else KEY_NONE
	if key == stage_key and stage == moving_stage: return
	if stage_key != KEY_NONE and is_instance_valid(moving_stage):
		moving_stage._input(_key_event(stage_key, false))
	stage_key = key
	moving_stage = stage
	if key != KEY_NONE: stage._input(_key_event(key, true))


# A native OptionButton popup owns a separate Window and can swallow pad
# input. Keep controller choices on the same canvas as the focused field.
func _open_choices(field: OptionButton) -> void:
	if field.item_count < 1: return
	choice_field = field
	choice_cursor = field.selected
	choice_list = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#faecc6")
	style.border_color = Color("#8c602d")
	style.set_border_width_all(2)
	style.set_content_margin_all(9)
	choice_list.add_theme_stylebox_override("panel", style)
	add_child(choice_list)
	var label := Label.new()
	label.name = "Choices"
	label.add_theme_color_override("font_color", Color("#49321e"))
	label.add_theme_font_size_override("font_size", 17)
	choice_list.add_child(label)
	if choice_cursor < 0 or field.is_item_disabled(choice_cursor):
		_step_choice(1)
	else:
		_draw_choices()


func _step_choice(delta: int) -> void:
	if not is_instance_valid(choice_field):
		_close_choices(false)
		return
	for i in choice_field.item_count:
		choice_cursor = posmod(choice_cursor + delta, choice_field.item_count)
		if not choice_field.is_item_disabled(choice_cursor) and not choice_field.get_popup().is_item_separator(choice_cursor):
			_draw_choices()
			return
	_close_choices(false)


func _draw_choices() -> void:
	var total := choice_field.item_count
	var first := clampi(choice_cursor - 3, 0, maxi(0, total - 7))
	var rows := PackedStringArray()
	for i in range(first, mini(first + 7, total)):
		var marker := "▶ " if i == choice_cursor else "　"
		var suffix := "（不可选）" if choice_field.is_item_disabled(i) else ""
		rows.append(marker + choice_field.get_item_text(i) + suffix)
	rows.append("─  %d / %d    A 确定    B 返回" % [choice_cursor + 1, total])
	var label := choice_list.get_node("Choices") as Label
	label.text = "\n".join(rows)
	choice_list.reset_size()
	var bounds := get_viewport().get_visible_rect().size
	var point := choice_field.get_global_rect().position
	choice_list.position = point.clamp(Vector2.ZERO, (bounds - choice_list.size - Vector2(6, 6)).max(Vector2.ZERO))


func _close_choices(commit: bool) -> void:
	if not is_instance_valid(choice_list): return
	choice_list.hide()
	choice_list.queue_free()
	choice_list = null
	var field := choice_field
	choice_field = null
	held = Vector2.ZERO
	if not is_instance_valid(field) or not field.is_visible_in_tree(): return
	if commit and choice_cursor >= 0 and choice_cursor < field.item_count and not field.is_item_disabled(choice_cursor):
		field.select(choice_cursor)
		field.item_selected.emit(choice_cursor)


func _accept() -> void:
	if host.md_ui.enabled and host.page == "play" and not host._has_gameplay_modal():
		if is_instance_valid(host._log_next) and host._log_next.is_inside_tree():
			host._log_next.pressed.emit()
			return
		if is_instance_valid(host._epilogue) and host._epilogue.is_visible_in_tree():
			host._skip_ending_scene()
			return
	if is_instance_valid(host._negotiated_battle) and not is_instance_valid(host._port_popup) and host._negotiated_battle.confirm_cursor(): return
	if _walking():
		if is_instance_valid(host.port_ui):
			host.port_ui._trigger_context_action(false)
		elif is_instance_valid(host.sea):
			if host.md_ui.enabled: host._open_command_overlay()
			elif host.sea.can_dock(): host.sea.request_dock()
			elif host.sea.can_engage(): host.sea.request_dock()
			else: host._open_sea_commands("lookout")
		else:
			_tap_key(KEY_E)
		return
	if is_instance_valid(host.port_ui) and host.port_ui.is_cutscene_active() and not host._has_gameplay_modal():
		# A nested Enter can be swallowed by the current pad event. Use the
		# visible action itself, never advance a beat behind a modal or a walk.
		if is_instance_valid(host._town_next) and host._town_next.is_visible_in_tree() and not host._town_next.disabled:
			host._town_next.pressed.emit()
		elif host.port_ui.is_cutscene_motion_busy():
			host.port_ui.skip_cutscene_motion()
		return
	if is_instance_valid(host._live_stage) and host._live_stage.is_motion_busy() and not host._has_gameplay_modal():
		_tap_key(KEY_ENTER)
		return
	var target := _focused()
	if target == null:
		_focus_step(Vector2.ZERO)
		target = _focused()
	if target is BaseButton and not target.disabled:
		# The mouse wheel may have moved the selected row out of the window.
		# Reveal it on the first A press. Only a visible button can commit.
		var parent := target.get_parent()
		while parent != null and parent != host:
			if parent is ScrollContainer:
				var clip: Rect2 = parent.get_global_rect().grow(1)
				var box := target.get_global_rect()
				if not clip.intersects(box) or (box.size.y <= clip.size.y and
					(box.position.y < clip.position.y or box.end.y > clip.end.y)):
					parent.ensure_control_visible(target)
					return
			parent = parent.get_parent()
		if target is OptionButton:
			_open_choices(target)
		elif target.toggle_mode:
			target.button_pressed = not target.button_pressed
			target.pressed.emit()
		else:
			target.pressed.emit()
	else:
		_tap_key(KEY_ENTER)


func _shore() -> Node:
	if not is_instance_valid(host.sea) or is_instance_valid(host._port_popup): return null
	return host.sea.get_node_or_null("ShoreCamp")


func _focus_scope() -> Node:
	if is_instance_valid(host._east_visit_layer):return host._east_visit_layer
	if is_instance_valid(host._east_page) and host._east_page.is_visible_in_tree():
		if host._east_page.has_method("controller_scope"):return host._east_page.controller_scope()
		return host._east_page
	if _shore() != null: return _shore()
	if host.md_ui.enabled and is_instance_valid(host.md_ui.battle) and not is_instance_valid(host._port_popup):
		var fight = host.md_ui.battle
		if is_instance_valid(fight._inspection): return fight._inspection
		if is_instance_valid(host.md_ui.instruments): return host.md_ui.instruments
	for modal in [host._port_popup, host._sea_commands_panel, host._village_panel,
			host._negotiated_battle, host._tavern_gamble_panel]:
		if is_instance_valid(modal) and modal.is_visible_in_tree(): return modal
	if is_instance_valid(host.port_ui) and not host.port_ui.active_modal.is_empty():
		return host.port_ui._drawer_panel
	if host.md_ui.menu_open and is_instance_valid(host.md_ui.counter): return host.md_ui.counter
	return host._body if host.page in ["title", "select", "catalog"] else host


func _focused() -> Control:
	var control := get_viewport().gui_get_focus_owner()
	if not is_instance_valid(control) or not control.is_visible_in_tree(): return null
	if control is BaseButton and control.disabled: return null
	if not _focus_scope().is_ancestor_of(control): return null
	return control


func _focus_step(axis: Vector2, cycle := 0) -> void:
	if axis.x != 0 and host._turn_journal(int(axis.x)): return
	if is_instance_valid(host._port_popup) and host._port_popup.name==&"FleetOverviewPanel" and axis.y!=0:
		var scroll:=host._port_popup.find_child("OverviewScroll",true,false) as ScrollContainer
		if is_instance_valid(scroll):
			scroll.scroll_vertical+=roundi(axis.y*100.0)
			return
	if is_instance_valid(host._negotiated_battle) and not is_instance_valid(host._port_popup) and host._negotiated_battle.steer_cursor(axis): return
	if _shore() != null and _shore().turn_cursor(axis): return
	if host.md_ui.market_order and host.md_ui.market_order.adjust(axis): return
	if host.md_ui.adjust_raid(axis): return
	if host.md_ui.adjust_ration(axis): return
	if host.md_ui.adjust_hire(axis): return
	if host.md_ui.change_course_page(axis): return
	if host.md_ui.adjust_lodging(axis): return
	var control := _focused()
	var target: Control
	if control != null:
		if control is Slider and axis.x != 0:
			control.value += axis.x * control.step
			return
		if cycle != 0:
			target = control.find_next_valid_focus() if cycle > 0 else control.find_prev_valid_focus()
		elif axis != Vector2.ZERO:
			target = control.find_valid_focus_neighbor(SIDE[axis])
	# Godot can still return disabled buttons as focusable controls. In a
	# stock list this used to strand every item after the first sold-out row.
	# Follow the same direction, with a cycle guard for explicit neighbours.
	var scope := _focus_scope()
	var skipped := {}
	while target is BaseButton and target.disabled and scope.is_ancestor_of(target):
		if skipped.has(target):
			target = null
			break
		skipped[target] = true
		if cycle != 0:
			target = target.find_next_valid_focus() if cycle > 0 else target.find_prev_valid_focus()
		else:
			target = target.find_valid_focus_neighbor(SIDE[axis])
	# Keep focus inside the current sheet, even when the engine would tab to the HUD.
	if target != null and not scope.is_ancestor_of(target):
		if cycle == 0: return
		target = null
	if target == null and (control == null or cycle != 0):
		var items := scope.find_children("*", "BaseButton", true, false)
		if cycle < 0: items.reverse()
		for item in items:
			if item.is_visible_in_tree() and not item.disabled and item.focus_mode != Control.FOCUS_NONE:
				target = item
				break
	if is_instance_valid(target):
		target.grab_focus()
		var node := target.get_parent()
		while node != null and node != host:
			# follow_focus has already queued the scroll. Doing it twice before
			# layout overshoots the selected row by a full scroll distance.
			if node is ScrollContainer and not node.follow_focus:
				node.ensure_control_visible(target)
			node = node.get_parent()


func _key_event(code: Key, pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.device = -3
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	return event


func _tap_key(code: Key) -> void:
	for pressed in [true, false]:
		get_viewport().push_input(_key_event(code, pressed), true)


func _click(pressed: bool) -> void:
	pointer_down = pressed
	var event := InputEventMouseButton.new()
	event.device = -3
	event.position = cursor
	event.global_position = cursor
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	get_viewport().push_input(event, true)


func _process(delta: float) -> void:
	if not engaged: return
	var dt := minf(delta / Engine.time_scale, 0.05)
	if is_instance_valid(choice_list):
		ring.hide()
		if not is_instance_valid(choice_field) or not choice_field.is_visible_in_tree():
			_close_choices(false)
		elif held != Vector2.ZERO:
			repeat_delay -= dt
			if repeat_delay <= 0:
				_step_choice(-1 if _cardinal(held) in [Vector2.UP, Vector2.LEFT] else 1)
				repeat_delay = 0.15
		return
	if owner_id != _context_id():
		# A held helm direction belongs to the voyage. Releasing the D-pad
		# in a new panel must not replay that direction as a menu command.
		wait_for_neutral = left.length() > DEAD_ZONE and is_instance_valid(host._east_page)
		_move(Vector2.ZERO)
		focus_mode = false
		held = Vector2.ZERO
		owner_id = _context_id()
	if not pointer_mode and not _walking() and _focused() == null and host.page in ["title", "select"]:
		_focus_step(Vector2.ZERO)
	if not _walking() and held != Vector2.ZERO:
		repeat_delay -= dt
		if repeat_delay <= 0:
			_focus_step(_cardinal(held))
			repeat_delay = 0.15
	pointer.visible = pointer_mode
	ring.hide()
	if pointer_mode:
		if right.length() > DEAD_ZONE:
			var move := right.normalized() * pow(minf(1, right.length()), 2) * dt * 540.0
			cursor = (cursor + move).clamp(Vector2.ZERO, get_viewport().get_visible_rect().size - Vector2.ONE)
			var event := InputEventMouseMotion.new()
			event.device = -3
			event.position = cursor
			event.global_position = cursor
			event.relative = move
			event.button_mask = MOUSE_BUTTON_MASK_LEFT if pointer_down else 0
			get_viewport().push_input(event, true)
		pointer.position = cursor
	elif not _walking():
		var control := _focused()
		if control != null and not control.has_meta("own_focus_style"):
			var rect := control.get_global_rect().grow(2)
			ring.position = rect.position
			ring.size = rect.size
			ring.show()
