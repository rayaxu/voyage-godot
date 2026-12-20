extends Node
## Two-button MD prompt. Gameplay still owns the two buttons and their callbacks.
## Keep the labels for accessibility and mouse tooltips. Only the tiles are drawn.
const Hands := preload("res://md_hand_tiles.gd")
const CELL := 48
const PHASE := 9
const RELEASE := 18

var host
var yes: Button
var no: Button
var icons: Array[TextureRect] = []
var selected := 0
var ticks := 0.0
var cancelling := false
var last_pose := -1
var armed := false
var opening_frames := 13


static func focused(view):
	var button: Control = view.get_viewport().gui_get_focus_owner()
	if not is_instance_valid(button) or not button.has_meta(&"md_hands"): return null
	var prompt = button.get_meta(&"md_hands")
	if not is_instance_valid(prompt) or prompt.host != view or not prompt.active(): return null
	return prompt


func active() -> bool:
	if not is_inside_tree() or not can_process() or not is_instance_valid(no): return false
	if not yes.is_visible_in_tree() or not no.is_visible_in_tree(): return false
	return not is_instance_valid(host._port_popup) or host._port_popup.is_ancestor_of(yes)


func mount(view, affirmative: Button, negative: Button) -> void:
	host = view
	yes = affirmative
	no = negative
	var row := yes.get_parent() as BoxContainer
	assert(row != null and no.get_parent() == row and row.get_child_count() == 2)
	if row.vertical: row.vertical = false
	row.move_child(yes, 0)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 0)
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name = "MDGesture"
	yes.add_child(self)
	for button: Button in [yes, no]:
		var side := int(button == no)
		button.set_meta(&"own_focus_style", true)
		button.set_meta(&"md_hands", self)
		button.focus_mode = Control.FOCUS_ALL
		button.focus_neighbor_top = NodePath(".")
		button.focus_neighbor_bottom = NodePath(".")
		button.focus_neighbor_left = button.get_path_to(yes)
		button.focus_neighbor_right = button.get_path_to(no)
		button.focus_previous = button.focus_neighbor_left
		button.focus_next = button.focus_neighbor_right
		button.custom_minimum_size = Vector2.ONE * CELL
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.clip_text = true
		button.autowrap_mode = TextServer.AUTOWRAP_OFF
		button.add_theme_font_size_override("font_size", 1)
		button.add_theme_constant_override("outline_size", 0)
		button.add_theme_color_override("font_outline_color", Color.TRANSPARENT)
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "disabled", "focus", "hover", "pressed", "hover_pressed"]:
			button.add_theme_stylebox_override(state, empty)
			button.add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", Color.TRANSPARENT)
		var icon := TextureRect.new()
		icon.name = "MDHandTile"
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(icon)
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icons.append(icon)
		button.gui_input.connect(_hover.bind(button))
		button.focus_entered.connect(_select.bind(side))
		button.pressed.connect(_answer.bind(side))
	refresh()


func refresh() -> void:
	cancelling = false
	armed = yes.has_focus()
	ticks = 0.0
	yes.tooltip_text = yes.text
	no.tooltip_text = no.text
	selected = int(no.has_focus())
	_pose(selected)
	host.music.menu_opened(yes, opening_frames)


func _hover(event: InputEvent, button: Button) -> void:
	if cancelling or not active() or button.disabled: return
	if event is InputEventMouseMotion and event.relative.length_squared() > 0.0 and not button.has_focus():
		button.grab_focus()


func _select(side: int) -> void:
	if cancelling or not active(): return
	if armed and selected != side:
		host.music.menu_chime("ui_cursor")
	selected = side
	ticks = 0.0
	_pose(selected)
	armed = true


func _answer(side: int) -> void:
	if not cancelling:
		host.music.menu_chime("ui_confirm" if side == 0 else "ui_cancel")


func step(direction: int) -> void:
	if cancelling: return
	if direction < 0 and not yes.disabled: yes.grab_focus()
	if direction > 0 and not no.disabled: no.grab_focus()


func accept() -> void:
	if cancelling: return
	var button := yes if selected == 0 else no
	if not button.disabled: button.pressed.emit()


func cancel() -> void:
	if cancelling or no.disabled: return
	if selected == 1:
		no.pressed.emit()
		return
	# B from the affirmative side animates the negative hand twice before
	# returning. Never let a second press reach the next room or transaction.
	cancelling = true
	ticks = 0.0
	host.music.menu_chime("ui_cancel")
	no.grab_focus()
	for button: Button in [yes, no]: button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pose(-1)


func _pose(side: int) -> void:
	if last_pose == side: return
	last_pose = side
	icons[0].texture = Hands.texture(int(side == 0))
	icons[1].texture = Hands.texture(2 + int(side == 1))


func _process(delta: float) -> void:
	if not active(): return
	ticks += delta * 60.0
	var frame := floori(ticks + 0.00001)
	if not cancelling:
		_pose(selected if frame % (2 * PHASE) < PHASE else -1)
	elif frame >= RELEASE:
		for button: Button in [yes, no]: button.mouse_filter = Control.MOUSE_FILTER_STOP
		# The target may keep the same controls, e.g. the captain dossier.
		no.pressed.emit()
		if is_inside_tree() and cancelling: refresh()
	else:
		_pose(1 if (frame >= 6 and frame < 10) or frame >= 14 else -1)


func _input(event: InputEvent) -> void:
	if not active() or (not yes.has_focus() and not no.has_focus()): return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		get_viewport().set_input_as_handled()
		cancel()
	elif event is InputEventKey and event.pressed:
		var vp := get_viewport()
		var key: Key = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
		match key:
			KEY_LEFT, KEY_RIGHT: step(1 if key == KEY_RIGHT else -1)
			KEY_UP, KEY_DOWN, KEY_TAB, KEY_PAGEDOWN, KEY_PAGEUP: pass
			KEY_ESCAPE, KEY_B:
				if not event.echo: cancel()
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				if not event.echo: accept()
			_:
				if not cancelling: return
		vp.set_input_as_handled()
