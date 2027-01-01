extends CanvasLayer
## Shared controller adapter. Capture before the stage, then dispatch to the live controls.
# The controller consumes pad events before a sheet can receive _input.
# Allow transient receipt displays to finish first, without dropping the key.
signal command_started

const PAD_DIR := {JOY_BUTTON_DPAD_UP: Vector2.UP, JOY_BUTTON_DPAD_DOWN: Vector2.DOWN,
	JOY_BUTTON_DPAD_LEFT: Vector2.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT}
const MOVE_KEYS := {Vector2.UP: KEY_W, Vector2.DOWN: KEY_S, Vector2.LEFT: KEY_A, Vector2.RIGHT: KEY_D}
const SIDE := {Vector2.UP: SIDE_TOP, Vector2.DOWN: SIDE_BOTTOM, Vector2.LEFT: SIDE_LEFT, Vector2.RIGHT: SIDE_RIGHT}
const DEAD_ZONE := 0.32
const AXIS_NOISE := 0.10

var host
var circle_accept := true
var _stick_sector := -1
var _pending_turn := -1
var _turn_delay := 0.0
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
var keyboard_choices:=false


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
	_forget_helm()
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
	if get_viewport().has_meta(&"naval_playback"):
		if event is InputEventJoypadMotion or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
		_clear_battle_hold()
		return
	if not (event is InputEventJoypadMotion or event is InputEventJoypadButton):
		# A keyboard dismissal must not lose a still-deflected stick.
		if is_instance_valid(host._port_popup) and host._port_popup.name==&"SightingReport": return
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
		if absf(value)>DEAD_ZONE:command_started.emit()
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
	if event.pressed:command_started.emit()
	var code: int = event.button_index
	# Map the physical east/south pair once, before popup, pointer and menu handling.
	if circle_accept and code in [JOY_BUTTON_A,JOY_BUTTON_B]:
		code = JOY_BUTTON_B if code == JOY_BUTTON_A else JOY_BUTTON_A
	if is_instance_valid(host._port_popup) and host._port_popup.name==&"SightingReport":
		if not event.pressed:buttons.erase(code)
		elif code in [JOY_BUTTON_A,JOY_BUTTON_B]:host._acknowledge_sighting()
		held=Vector2.ZERO
		return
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
	if _helm_chart:_flush_helm(true)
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
	var hands = host.md_ui.Gestures.focused(host)
	if hands != null:
		match code:
			JOY_BUTTON_A: hands.accept()
			JOY_BUTTON_B: hands.cancel()
			JOY_BUTTON_LEFT_SHOULDER: hands.step(-1)
			JOY_BUTTON_RIGHT_SHOULDER: hands.step(1)
			JOY_BUTTON_Y:
				if not hands.cancelling and host.page == "play" and not host._has_gameplay_modal() and host._sail_info_available(): host._open_sail_ship_info()
		return
	if code in [JOY_BUTTON_A,JOY_BUTTON_B] and preload("res://ledger_cues.gd").number_press(_focused(),code==JOY_BUTTON_A):
		return
	match code:
		JOY_BUTTON_A: _accept()
		JOY_BUTTON_B:
			if is_instance_valid(host._east_page) and host._east_page.is_visible_in_tree():
				if host._east_page.has_method("back_to_orders"):host._east_page.back_to_orders()
				return
			if _shore() != null and _shore().back(): return
			var fight = _cursor_battle()
			if fight != null and fight.has_method("cancel_cursor") and fight.cancel_cursor():return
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
					host.music.menu_chime("ui_cursor")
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
			var chart = _cursor_battle()
			if chart != null and chart.cycle_ship(-1 if code==JOY_BUTTON_LEFT_SHOULDER else 1): return
			if _turn_page(-1 if code==JOY_BUTTON_LEFT_SHOULDER else 1):return
			focus_mode = true
			_focus_step(Vector2.ZERO, -1 if code == JOY_BUTTON_LEFT_SHOULDER else 1)


func _cursor_battle():
	if is_instance_valid(host._port_popup):return null
	var east=host._east_page.get("_chart") if is_instance_valid(host._east_page) else null
	for fight in [east,host._negotiated_battle,host.md_ui.battle]:
		if not is_instance_valid(fight) or not fight.is_visible_in_tree():continue
		if is_instance_valid(fight.get("_inspection")):return null
		if fight.has_method("steer_cursor"):return fight
	return null


func _catalog():
	if host.page!="catalog" or is_instance_valid(host._port_popup):return null
	return host._body.get_node_or_null("Catalog")


func _turn_page(step:int)->bool:
	if host._fleet_page(step) or host.md_ui.change_course_page(Vector2(step,0)):return true
	var catalog=_catalog()
	if catalog!=null:
		catalog.pad_category(step)
		return true
	var scope:=_focus_scope()
	if not is_instance_valid(scope):return false
	# Fleet inspection is a two-page book over the battle map. Shoulders
	# change the table and the focused tab together, including story battles.
	var sheet := scope if scope.name == "BattleInfoSheet" else scope.find_child("BattleInfoSheet",true,false)
	if is_instance_valid(sheet) and sheet.is_visible_in_tree() and sheet.get_parent().has_method("turn_inspection_page"):
		sheet.get_parent().turn_inspection_page()
		return true
	var quote_board=scope.find_child("MarketBulletin",true,false)
	if is_instance_valid(quote_board) and quote_board.is_visible_in_tree():
		return quote_board.turn(step)
	if host._turn_paper_page(step): return true
	if scope == host._sea_commands_panel: return scope.turn_page(step)
	if scope == host._port_popup:
		var crew := scope.find_child("CrewAllocationPanel",true,false)
		if is_instance_valid(crew) and crew.is_visible_in_tree() and crew.has_method("turn_page"):
			return crew.turn_page(step)
	elif scope == host and is_instance_valid(host._market_panel):
		if host._market_panel.turn_page(step): return true
	var atlas=scope.find_child("ChartAtlas",true,false)
	if is_instance_valid(atlas) and atlas.is_visible_in_tree():
		var i:=posmod(int(atlas.layer)+step,atlas.tabs.size())
		atlas.tabs[i].pressed.emit()
		atlas.tabs[i].grab_focus()
		return true
	var strip:=scope.find_child("ReadingTabs",true,false)
	if is_instance_valid(strip) and strip.is_visible_in_tree() and strip.get_child_count()>0:
		var index:=posmod(int(strip.get_meta("page",0))+step,strip.get_child_count())
		var tab:=strip.get_child(index) as Button
		if is_instance_valid(tab) and not tab.disabled:tab.pressed.emit()
		return true
	var roster=scope.find_child("OfficerAssignmentPanel", true, false)
	var active:=get_viewport().gui_get_focus_owner()
	if is_instance_valid(roster) and roster.is_visible_in_tree() and roster.has_method("cycle_dossier_page"):
		var dossier: Control = roster.find_child("OfficerDossier", true, false)
		if is_instance_valid(active) and is_instance_valid(dossier) and dossier.is_ancestor_of(active):
			if roster.cycle_dossier_page(step): return true
		return roster.cycle_roster_page(step)
	var fight=_cursor_battle()
	if fight!=null and is_instance_valid(fight.get("_command_tabs")):
		var row=fight._command_tabs
		var focus:=get_viewport().gui_get_focus_owner()
		var base:=maxi(0,int(fight._command_page)-1)
		if is_instance_valid(focus) and focus.get_parent()==row:base=focus.get_index()
		# Only page through categories. Observation and waiting are commands.
		var target:=row.get_child(posmod(base+step,fight.COMMAND_TABS.size())) as Button
		if target!=null and not target.disabled:
			target.grab_focus()
			target.pressed.emit()
		return true
	return host._turn_journal(step,true)


func release_report_input() -> void:
	buttons.clear()
	held = Vector2.ZERO
	wait_for_neutral = left.length()>DEAD_ZONE
	_move(Vector2.ZERO)


# A stick packet reaches Godot as separate X and Y events. Resolving each
# immediately plots two legs on a diagonal and a third one on release.
# Defer *only* the tactical cursor long enough to pair the two components.
# The rest of the controller keeps its original timing.
const CHART_SETTLE:=0.030
var _helm_pending:=Vector2.ZERO
var _helm_last:=Vector2.ZERO
var _helm_chart:=0
var _helm_wait:=0.0
var _helm_easing:=false

func _forget_helm() -> void:
	_helm_pending=Vector2.ZERO
	_helm_last=Vector2.ZERO
	_helm_chart=0
	_helm_wait=0.0
	_helm_easing=false

func _compass_stroke(v:Vector2) -> Vector2:
	if v.is_zero_approx():return Vector2.ZERO
	# A small second component is ordinary axis noise near a cardinal.
	var h:=absf(v.x)
	var k:=absf(v.y)
	var line:=v.sign()
	if h<k*0.38:line.x=0
	elif k<h*0.38:line.y=0
	return line

func _order_stroke(fight,axis:Vector2) -> void:
	if fight.get_instance_id()!=_helm_chart:
		_forget_helm()
		_helm_chart=fight.get_instance_id()
	var step:=_compass_stroke(axis)
	if step==_helm_pending:return
	# After a diagonal, the first axis to settle is merely half a release.
	# If both arrive during the grace period, keep the original short tap.
	var prior:=_helm_pending if _helm_pending!=Vector2.ZERO else _helm_last
	var midway:bool=prior.x!=0 and prior.y!=0 and step.length_squared()==1 and prior.dot(step)>0
	if midway and _helm_pending!=Vector2.ZERO and not _helm_easing:
		return
	if step==_helm_last:
		_helm_pending=Vector2.ZERO
		_helm_easing=false
		return
	_helm_pending=step
	_helm_wait=CHART_SETTLE if not midway else CHART_SETTLE*2.
	_helm_easing=midway
	repeat_delay=.36

func _flush_helm(stopping:=false) -> void:
	if _helm_pending==Vector2.ZERO or (_helm_easing and stopping):
		if stopping:_forget_helm()
		return
	var chart=_cursor_battle()
	var step:=_helm_pending
	_helm_pending=Vector2.ZERO
	_helm_easing=false
	if chart==null or chart.get_instance_id()!=_helm_chart or not chart.has_method("is_cursor_active") or not chart.is_cursor_active():
		_forget_helm()
		return
	if step!=_helm_last:
		_helm_last=step
		chart.steer_cursor(step)
	if stopping:_forget_helm()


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
		if _helm_chart:_flush_helm(true)
		_move(Vector2.ZERO)
		return
	engaged = true
	if pointer_down: _click(false)
	pointer_mode = false
	if is_instance_valid(host._port_popup) and host._port_popup.name in [&"SightingReport",&"ArrivalNotice",&"NavigationPromotion"]:
		held=Vector2.ZERO
		return
	if _walking():
		owner_id = _context_id()
		_move(axis.normalized())
	elif _cursor_battle()!=null and _cursor_battle().has_method("is_cursor_active") and _cursor_battle().is_cursor_active():
		owner_id=_context_id()
		_order_stroke(_cursor_battle(),axis)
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
		if axis.is_zero_approx():
			_stick_sector=-1
			_pending_turn=-1
		elif host.sea.md_interface:
			# The MD movement clock advances in eight sectors. Keep its bearing
			# stable while a stick crosses the boundary by a few degrees.
			var sector:=roundi(axis.angle()/(PI/4.0))
			if buttons.is_empty() and _stick_sector>=0 and absf(angle_difference(axis.angle(),_stick_sector*PI/4.0))<deg_to_rad(25.0):
				sector=_stick_sector
			# Pads report diagonal releases as two events. Don't latch the
			# remaining axis as a fresh heading when both return to neutral.
			sector=posmod(sector,8)
			if buttons.is_empty() and _stick_sector>=0 and _stick_sector%2==1 and sector%2==0 and posmod(sector-_stick_sector,8) in [1,7]:
				if _pending_turn!=sector:
					_pending_turn=sector
					_turn_delay=0.035
				return
			_pending_turn=-1
			_stick_sector=sector
			axis=Vector2.from_angle(_stick_sector*PI/4.0).snapped(Vector2(0.0001,0.0001)).normalized()
		host.sea.set_gamepad_course(axis, not buttons.is_empty())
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
func _open_choices(field: OptionButton, by_keys:=false) -> void:
	keyboard_choices=by_keys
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
	var keys=preload("res://voyage_layout.gd")
	var legend:="%s 确定    %s 返回"%[keys.hint(self,"accept",true),keys.hint(self,"cancel",true)]
	if keyboard_choices:legend="%s 确定    %s 返回"%[keys.hint(self,"ok",true),keys.hint(self,"back",true)]
	rows.append("─  %d / %d    %s" % [choice_cursor + 1, total,legend])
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
	keyboard_choices=false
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
	var catalog=_catalog()
	if catalog!=null:
		catalog.pad_confirm()
		return
	var fight=_cursor_battle()
	if fight!=null and fight.confirm_cursor():return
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
	if target != null and target.has_meta("read_only_item"): return
	if target is LineEdit and target.get_meta("submit_on_pad", false):
		target.text_submitted.emit(target.text)
		return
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
	var hands = host.md_ui.Gestures.focused(host)
	if hands != null:
		hands.step(int(_cardinal(axis).x))
		return
	if preload("res://ledger_cues.gd").step_amount(_focused(),axis):return
	if axis.x != 0 and host._turn_journal(int(axis.x)): return
	if is_instance_valid(host._port_popup) and host._port_popup.name in [&"FleetOverviewPanel",&"PortGazette"] and axis.y!=0:
		var scroll:=host._port_popup.find_child("GazetteScroll" if host._port_popup.name==&"PortGazette" else "OverviewScroll",true,false) as ScrollContainer
		if is_instance_valid(scroll):
			scroll.scroll_vertical+=roundi(axis.y*100.0)
			return
	var catalog=_catalog()
	if catalog!=null:
		catalog.pad_browse(axis)
		return
	var fight=_cursor_battle()
	if fight!=null and axis!=Vector2.ZERO and fight.steer_cursor(axis):return
	if axis.x!=0 and axis.y!=0:axis=_cardinal(axis)
	if _shore() != null and _shore().turn_cursor(axis): return
	if host.md_ui.provision and host.md_ui.provision.adjust(axis): return
	if host.md_ui.market_order and host.md_ui.market_order.adjust(axis): return
	if axis==Vector2.LEFT and is_instance_valid(host._market_panel) and host._market_panel.maximize_at_left():return
	if host.md_ui.adjust_raid(axis): return
	if host.md_ui.adjust_ration(axis): return
	if is_instance_valid(host._port_popup) and host._port_popup.name == &"CrewCommandsPanel":
		var watch = host._port_popup.find_child("CrewAllocationPanel",true,false)
		if is_instance_valid(watch) and watch.has_method("adjust") and watch.adjust(axis): return
	if host.md_ui.bank.adjust(axis): return
	if host.md_ui.adjust_hire(axis): return
	if host.md_ui.change_course_page(axis): return
	if host.md_ui.adjust_lodging(axis): return
	var control := _focused()
	var target: Control
	if control != null:
		if axis.x != 0 and control.has_meta("sailor_step"):
			control.get_meta("sailor_step").call(int(axis.x))
			return
		if axis.x != 0 and control.has_meta("yard_step"):
			control.get_meta("yard_step").call(int(axis.x))
			return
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


func _clear_battle_hold() -> void:
	_forget_helm()
	buttons.clear()
	held = Vector2.ZERO
	left = Vector2.ZERO
	right = Vector2.ZERO
	repeat_delay = 0.0
	ring.hide()


func _process(delta: float) -> void:
	if get_viewport().has_meta(&"naval_playback"):
		_clear_battle_hold()
		return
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
		wait_for_neutral = left.length() > DEAD_ZONE and (wait_for_neutral or is_instance_valid(host._east_page))
		_move(Vector2.ZERO)
		focus_mode = false
		held = Vector2.ZERO
		owner_id = _context_id()
	if _helm_chart:
		var target=_cursor_battle()
		if pointer_mode or held==Vector2.ZERO or target==null or target.get_instance_id()!=_helm_chart or not target.has_method("is_cursor_active") or not target.is_cursor_active():
			_forget_helm()
		elif _helm_pending!=Vector2.ZERO:
			_helm_wait-=minf(dt,.020)
			if _helm_wait<=0:_flush_helm()
	if _pending_turn>=0:
		_turn_delay-=dt
		if not is_instance_valid(host.sea) or not _walking() or held.is_zero_approx():
			_pending_turn=-1
		elif _turn_delay<=0:
			_stick_sector=_pending_turn
			_pending_turn=-1
			_move(held.normalized())
	if not pointer_mode and not _walking() and _focused() == null and host.page in ["title", "select"]:
		_focus_step(Vector2.ZERO)
	if not _walking() and held != Vector2.ZERO:
		repeat_delay -= dt
		if repeat_delay <= 0:
			var fight=_cursor_battle()
			_focus_step(_compass_stroke(held) if fight!=null and fight.has_method("is_cursor_active") and fight.is_cursor_active() else _cardinal(held))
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
