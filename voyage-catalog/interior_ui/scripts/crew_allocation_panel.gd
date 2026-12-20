class_name CrewAllocationPanel
extends VBoxContainer

signal allocation_confirmed(ship_index: int, sailing: int, lookout: int, combat: int)
signal closed()

const InteriorSkin := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const ROLE_NAMES := ["航行", "瞭望", "战斗"]
const ROLE_COLORS := [InteriorSkin.COL_BLUE, InteriorSkin.COL_GREEN, InteriorSkin.COL_CRIMSON_B]
const PRESET_NAMES := ["均衡", "全速航行", "全员瞭望", "全员战斗"]

enum Preset { BALANCED, SAILING, LOOKOUT, COMBAT }

var _ships: Array[Dictionary] = []
var _drafts: Array[Vector3i] = []
var _ship := -1
var _ship_scroll: ScrollContainer
var _ship_tabs: HBoxContainer
var _ship_name: Label
var _ship_stats: Label
var _presets: Array[Button] = []
var _role_values: Array[Label] = []
var _sliders: Array[HSlider] = []
var _adjustments: Array[Button] = []
var _status: Label
var _apply: Button


func _ready() -> void:
	if theme == null and not has_theme_stylebox("panel", "LedgerPanel"):
		theme = InteriorSkin.build_theme()
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 5)
	_build()
	_rebuild_ship_tabs()
	_refresh()


## Each ship has name, total, minimum, sailing, lookout and combat.
## index is optional and defaults to the position in ships. Edits are draft until applied.
func populate(data: Dictionary) -> void:
	var previous_index := _ship_index()
	_ships.clear()
	_drafts.clear()
	_ship = -1
	for source: Dictionary in data.get("ships", []):
		var index := int(source.get("index", _ships.size()))
		var total := maxi(0, int(source.get("total", 0)))
		var sailing := clampi(int(source.get("sailing", 0)), 0, total)
		var lookout := clampi(int(source.get("lookout", 0)), 0, total - sailing)
		var combat := clampi(int(source.get("combat", 0)), 0, total - sailing - lookout)
		_ships.append({"index": index, "name": str(source.get("name", "未命名船只")), "total": total,
			"minimum": maxi(0, int(source.get("minimum", 0)))})
		_drafts.append(Vector3i(total - lookout - combat, lookout, combat))
		if index == previous_index:
			_ship = _ships.size() - 1
	if _ship < 0 and not _ships.is_empty():
		_ship = 0
	if is_node_ready():
		_rebuild_ship_tabs()
		_refresh()


func _build() -> void:
	_ship_scroll = ScrollContainer.new()
	_ship_scroll.name = "ShipTabsScroll"
	_ship_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_ship_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_ship_scroll.follow_focus = true
	add_child(_ship_scroll)
	_ship_tabs = HBoxContainer.new()
	_ship_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ship_tabs.add_theme_constant_override("separation", 5)
	_ship_scroll.add_child(_ship_tabs)

	var summary := HBoxContainer.new()
	summary.add_theme_constant_override("separation", 8)
	add_child(summary)
	_ship_name = _label("", 17, InteriorSkin.COL_INK)
	_ship_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ship_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	summary.add_child(_ship_name)
	_ship_stats = _label("", 13, InteriorSkin.COL_SEPIA)
	summary.add_child(_ship_stats)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 5)
	add_child(preset_row)
	for caption: String in PRESET_NAMES:
		var preset := _presets.size()
		var button := _button(caption, 38)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_apply_preset.bind(preset))
		_presets.append(button)
		preset_row.add_child(button)

	for role in ROLE_NAMES.size():
		_add_role(role)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 6)
	add_child(footer)
	_status = _label("", 13, InteriorSkin.COL_SEPIA)
	_status.name = "MinimumCrewStatus"
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_status)
	var back := _button("返回", 42, 72)
	back.pressed.connect(func(): closed.emit())
	footer.add_child(back)
	_apply = _button("应用分工", 42, 112)
	_apply.theme_type_variation = "CrimsonButton"
	_apply.add_theme_color_override("font_focus_color", InteriorSkin.COL_PAPER_HI)
	_apply.pressed.connect(_submit)
	footer.add_child(_apply)


func _add_role(role: int) -> void:
	var well := PanelContainer.new()
	well.add_theme_stylebox_override("panel", InteriorSkin.make_9slice("panel_parchment_inset", 8, 8, 8, 8, 8, 3, 8, 3))
	well.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(well)
	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 2)
	well.add_child(content)
	var header := HBoxContainer.new()
	content.add_child(header)
	var name_label := _label(ROLE_NAMES[role], 15, ROLE_COLORS[role])
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(name_label)
	var value := _label("", 14, InteriorSkin.COL_INK)
	_role_values.append(value)
	header.add_child(value)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	content.add_child(row)
	for delta: int in [-5, -1, 1, 5]:
		var button := _button("%+d" % delta, 36, 44)
		button.tooltip_text = "%s %+d 人" % [ROLE_NAMES[role], delta]
		button.pressed.connect(_nudge.bind(role, delta))
		_adjustments.append(button)
		row.add_child(button)

	var slider := HSlider.new()
	slider.name = "RoleSlider%d" % role
	slider.custom_minimum_size = Vector2(92, 36)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.step = 1.0
	slider.scrollable = false
	slider.tooltip_text = ROLE_NAMES[role] + "人数"
	slider.add_theme_stylebox_override("slider", _track(InteriorSkin.COL_PAPER_DK))
	slider.add_theme_stylebox_override("grabber_area", _track(ROLE_COLORS[role]))
	slider.add_theme_stylebox_override("grabber_area_highlight", _track(ROLE_COLORS[role].lightened(0.12)))
	var thumb := InteriorSkin.get_tex("scroll_grabber_brass")
	for icon in ["grabber", "grabber_highlight", "grabber_disabled"]:
		slider.add_theme_icon_override(icon, thumb)
	slider.value_changed.connect(func(value_changed: float): _redistribute(role, roundi(value_changed)))
	_sliders.append(slider)
	row.add_child(slider)
	row.move_child(slider, 2)


func _track(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = InteriorSkin.COL_BRONZE
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.set_content_margin(SIDE_TOP, 6)
	style.set_content_margin(SIDE_BOTTOM, 6)
	return style


func _rebuild_ship_tabs() -> void:
	for child in _ship_tabs.get_children():
		_ship_tabs.remove_child(child)
		child.queue_free()
	_ship_scroll.visible = _ships.size() > 1
	for index in _ships.size():
		var button := _button(_ships[index].name, 38, 100)
		button.name = "Ship_%d" % _ships[index].index
		button.tooltip_text = button.text
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_select_ship.bind(index))
		_ship_tabs.add_child(button)


func turn_page(step: int) -> bool:
	if _ships.size() < 2 or not _ship_tabs.is_visible_in_tree(): return false
	_select_ship(posmod(_ship + step, _ships.size()))
	var tab := _ship_tabs.get_child(_ship) as Button
	tab.grab_focus()
	return true


func _select_ship(index: int) -> void:
	_ship = index
	_refresh()


func _apply_preset(preset: Preset) -> void:
	if _ship >= 0:
		_drafts[_ship] = _preset_counts(preset, _ships[_ship].total, _ships[_ship].minimum)
		_refresh()


func _preset_counts(preset: Preset, total: int, minimum: int) -> Vector3i:
	match preset:
		Preset.SAILING: return Vector3i(total, 0, 0)
		Preset.LOOKOUT: return Vector3i(0, total, 0)
		Preset.COMBAT: return Vector3i(0, 0, total)
	@warning_ignore("integer_division")
	var sailing := mini(total, maxi(minimum, (total + 2) / 3))
	@warning_ignore("integer_division")
	var lookout := (total - sailing + 1) / 2
	return Vector3i(sailing, lookout, total - sailing - lookout)


func _nudge(role: int, delta: int) -> void:
	if _ship >= 0:
		_redistribute(role, _drafts[_ship][role] + delta)


func _redistribute(role: int, value: int) -> void:
	if _ship < 0:
		return
	var counts := _drafts[_ship]
	var target := clampi(value, 0, _ships[_ship].total)
	var delta := target - counts[role]
	var next := (role + 1) % 3
	var last := (role + 2) % 3
	# Split the transfer evenly where both other roles have the crew to give.
	var transfer := clampi(roundi(delta / 2.0), delta - counts[last], counts[next])
	counts[next] -= transfer
	counts[last] -= delta - transfer
	counts[role] = target
	_drafts[_ship] = counts
	_refresh()


func _refresh() -> void:
	var active := _ship >= 0
	var total := int(_ships[_ship].total) if active else 0
	var minimum := int(_ships[_ship].minimum) if active else 0
	var counts := _drafts[_ship] if active else Vector3i.ZERO
	_ship_name.text = _ships[_ship].name if active else "暂无船只"
	_ship_name.tooltip_text = _ship_name.text
	_ship_stats.text = "水手 %d 人  ·  最低操船 %d 人" % [total, minimum] if active else ""
	for index in _ship_tabs.get_child_count():
		(_ship_tabs.get_child(index) as Button).theme_type_variation = "ActiveParchmentButton" if index == _ship else ""
	for index in _presets.size():
		_presets[index].disabled = total == 0
		var selected := total > 0 and counts == _preset_counts(index, total, minimum)
		_presets[index].theme_type_variation = "ActiveParchmentButton" if selected else ""
	var pct := Vector3i.ZERO
	if total > 0:
		var first := roundi(100.0 * counts.x / total)
		var through_second := roundi(100.0 * (counts.x + counts.y) / total)
		pct = Vector3i(first, through_second - first, 100 - through_second)
	for role in _sliders.size():
		_role_values[role].text = "%d 人  ·  %d%%" % [counts[role], pct[role]]
		# Apply the value before lowering max_value so a ship switch cannot emit a stray edit.
		if _sliders[role].max_value != total:
			_sliders[role].set_value_no_signal(0.0)
			_sliders[role].max_value = total
		_sliders[role].set_value_no_signal(counts[role])
		_sliders[role].editable = total > 0
	for button in _adjustments:
		button.disabled = total == 0
	var shortfall := maxi(0, minimum - counts.x)
	_status.text = ("操船人手不足 · 还差 %d 人" % shortfall if shortfall > 0 else "操船人数达标") if active else ""
	_status.add_theme_color_override("font_color", InteriorSkin.COL_CRIMSON if shortfall > 0 else InteriorSkin.COL_GREEN)
	_apply.disabled = not active


func _ship_index() -> int:
	return int(_ships[_ship].index) if _ship >= 0 else -1


func _submit() -> void:
	if _ship >= 0:
		var counts := _drafts[_ship]
		allocation_confirmed.emit(_ship_index(), counts.x, counts.y, counts.z)


func _button(caption: String, height: int, width := 0) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(width, height)
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_focus_color", InteriorSkin.COL_INK)
	return button


func _label(caption: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
