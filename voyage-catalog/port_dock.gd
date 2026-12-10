extends Control
class_name PortDock

## 城内/设施页通用的右下五钮（与港口 UI 同一套羊皮纸外观）。
## 独立挂载，所以在交易所、道具店这类页面里也不会丢掉这排按钮。

signal command(id: String)

const InteriorSkin := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Layout := preload("res://port_ui/scripts/responsive_layout.gd")
const PortSkin := preload("res://port_ui/scripts/port_ui_theme.gd")
const BUTTON_SIZE := Vector2(64, 58)
const SAIL_SIZE := Vector2(74, 58)
const MARGIN := 10

const ITEMS := [
	{"id": "context", "label": "返回", "icon": "icon_enter", "key": "Esc"},
	{"id": "quicknav", "label": "速行", "icon": "icon_quicknav", "key": "M"},
	{"id": "fleet", "label": "船队", "icon": "icon_fleet", "key": "F"},
	{"id": "logbook", "label": "日志", "icon": "icon_logbook", "key": "L"},
	{"id": "sail", "label": "出航", "icon": "icon_sail", "key": "Q"},
]

var embedded := false
var _row: HBoxContainer
var _buttons: Array[Button] = []
var _labels: Array[Label] = []


func _ready() -> void:
	if not embedded:
		theme = PortSkin.build_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	if embedded:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		get_viewport().size_changed.connect(_fit_embedded)
		_fit_embedded()


func _build() -> void:
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	_row.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_row)
	if embedded:
		_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_row.position = Vector2(-(MARGIN + float(ITEMS.size()) * (BUTTON_SIZE.x + 4.0) + 10.0),
			-(MARGIN + SAIL_SIZE.y))

	for item: Dictionary in ITEMS:
		var crimson: bool = item["id"] == "sail"
		var button := Button.new()
		button.custom_minimum_size = SAIL_SIZE if crimson else BUTTON_SIZE
		if crimson:
			button.theme_type_variation = "CrimsonButton"
		button.pressed.connect(func() -> void: command.emit(str(item["id"])))
		if embedded:
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_row.add_child(button)
		_buttons.append(button)

		var box := VBoxContainer.new()
		box.set_anchors_preset(Control.PRESET_FULL_RECT)
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_theme_constant_override("separation", 2)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(box)

		var icon := TextureRect.new()
		icon.texture = PortSkin.get_tex(str(item["icon"]))
		icon.custom_minimum_size = Vector2(18, 18)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(icon)

		var label := Label.new()
		label.text = str(item["label"])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color",
			InteriorSkin.COL_PAPER_HI if crimson else InteriorSkin.COL_INK)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(label)
		_labels.append(label)


func _fit_embedded() -> void:
	var touch := Layout.compute(get_viewport_rect().size).is_touch_profile
	for button in _buttons:
		button.custom_minimum_size = Vector2(50, 56) if touch else Vector2(46, 48)
	custom_minimum_size = _row.get_combined_minimum_size()


## 第一枚键的文案随场景变化（回城内 →「返回」，出港所 →「出航」等）。
func set_context_label(text: String) -> void:
	if not _labels.is_empty() and not text.is_empty():
		_labels[0].text = text


func button_count() -> int:
	return _buttons.size()
