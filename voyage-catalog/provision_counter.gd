extends VBoxContainer

signal completed(receipt: String)

const InteriorSkin := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const LOAD_CAPTIONS := {"water": "补水", "food": "补粮", "materials": "装资材", "ammo": "装炮弹"}
const PRESETS := {15: "均衡15天", 30: "均衡30天", -1: "补满水粮"}
const CONTROL_HEIGHT := 44

const Purse := preload("res://md_purse.gd")
const Tiles := preload("res://md_counter_tiles.gd")
var purse := Purse.new()
var game: RefCounted
var quantity := QuantityField.new()
var operation := OperationToggle.new()
var vessel := OptionButton.new()
var summary := Label.new()
var water_button := Button.new()
var food_button := Button.new()
var materials_button := Button.new()
var ammo_button := Button.new()

@onready var _buttons := {
	"water": water_button, "food": food_button, "materials": materials_button, "ammo": ammo_button,
}
var _presets: Dictionary[int, Button] = {}
var _steppers: Dictionary[int, Button] = {}
var _maximum: Button
var _use_maximum := false


func _ready() -> void:
	theme = InteriorSkin.build_theme()
	theme.set_type_variation("CompactButton", "Button")
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := theme.get_stylebox(state, "Button").duplicate() as StyleBox
		style.content_margin_left = 4
		style.content_margin_right = 4
		theme.set_stylebox(state, "CompactButton", style)

	add_theme_constant_override("separation", 2)
	var ship_status := HBoxContainer.new()
	ship_status.add_theme_constant_override("separation", 6)
	purse.narrow = true
	add_child(purse)
	add_child(ship_status)

	vessel.add_item("旗舰 · " + str(game.ship_name))
	for ship: Dictionary in game.fleet_prizes:
		vessel.add_item(str(ship.name))
	vessel.visible = not game.fleet_prizes.is_empty()
	vessel.fit_to_longest_item = false
	vessel.clip_text = true
	vessel.custom_minimum_size.y = CONTROL_HEIGHT
	vessel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ship_status.add_child(vessel)
	vessel.item_selected.connect(_selection_changed)
	summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	summary.add_theme_color_override("font_color", InteriorSkin.COL_SEPIA)
	ship_status.add_child(summary)

	var presets := HBoxContainer.new()
	add_child(presets)
	for days: int in PRESETS:
		var button := _compact_button(PRESETS[days])
		button.pressed.connect(_buy_preset.bind(days))
		presets.add_child(button)
		_presets[days] = button

	add_child(operation)
	operation.item_selected.connect(_selection_changed)
	_build_quantity_row()

	var tiles := GridContainer.new()
	tiles.columns = 2
	tiles.add_theme_constant_override("h_separation", 8)
	tiles.add_theme_constant_override("v_separation", 3)
	add_child(tiles)
	for kind: String in _buttons:
		var button: Button = _buttons[kind]
		button.custom_minimum_size = Vector2(96, 64)
		button.theme_type_variation = "CompactButton"
		button.icon = Tiles.texture(kind)
		button.texture_filter = TEXTURE_FILTER_NEAREST
		button.add_theme_constant_override("icon_max_width", 19)
		button.add_theme_font_size_override("font_size", 14)
		button.focus_entered.connect(_show_cost.bind(kind))
		button.mouse_entered.connect(_show_cost.bind(kind))
		button.focus_exited.connect(purse.preview.bind(-1))
		button.mouse_exited.connect(purse.preview.bind(-1))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		tiles.add_child(button)
		button.pressed.connect(_buy.bind(kind))
	for pair in [[water_button, food_button], [materials_button, ammo_button]]:
		pair[0].focus_neighbor_right = pair[0].get_path_to(pair[1])
		pair[1].focus_neighbor_left = pair[1].get_path_to(pair[0])
	for pair in [[water_button, materials_button], [food_button, ammo_button]]:
		pair[0].focus_neighbor_bottom = pair[0].get_path_to(pair[1])
		pair[1].focus_neighbor_top = pair[1].get_path_to(pair[0])
	# The side counter is 234px at 960×540. Do not let the preview
	# stretch the row while moving between the four supply buttons.
	purse.estimate.reparent(self,false)
	_refresh()


func _show_cost(kind: String) -> void:
	if operation.selected == 1 or _buttons[kind].disabled:
		purse.preview(-1)
		return
	var count := int(game.supply_limit(kind, vessel.selected)) if _use_maximum else int(quantity.value)
	purse.preview(game.balance - count * game.supply_price(kind))


func _build_quantity_row() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	add_child(row)
	for delta in [-10, -1, 1, 10]:
		var button := _compact_button("%+d" % delta)
		button.custom_minimum_size.x = 34
		button.pressed.connect(_step.bind(delta))
		row.add_child(button)
		_steppers[delta] = button
	row.add_child(quantity)
	row.move_child(quantity, 2)
	quantity.value_changed.connect(func(_value: float):
		_use_maximum = false
		_refresh())

	_maximum = _compact_button("MAX")
	_maximum.custom_minimum_size.x = 34
	_maximum.toggle_mode = true
	_maximum.pressed.connect(func():
		_use_maximum = not _use_maximum
		_refresh())
	row.add_child(_maximum)


func _compact_button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.theme_type_variation = "CompactButton"
	button.custom_minimum_size.y = CONTROL_HEIGHT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button


func focus_supply(kind := "water") -> void:
	var preferred: Button = _buttons.get(kind,water_button)
	if preferred.is_visible_in_tree() and not preferred.disabled:
		preferred.grab_focus()
		return
	for button: Button in [water_button, food_button, _steppers[-1], _presets[15]]:
		if button.is_visible_in_tree() and not button.disabled:
			button.grab_focus()
			return


func _selection_changed(_index: int) -> void:
	_use_maximum = false
	_refresh()


func _step(delta: int) -> void:
	_use_maximum = false
	quantity.set_value_no_signal(quantity.value + delta)
	_refresh()


func _refresh() -> void:
	var index := vessel.selected
	var unloading := operation.selected == 1
	quantity.max_value = game.hold_capacity() if index == 0 else game._escort_capacity(game.fleet_prizes[index - 1])
	var space: int = game.ship_hold_space(index)
	summary.text = "空舱 %d 桶" % space
	summary.tooltip_text = "资金 %d 金币" % game.balance
	purse.present(game, -1, 4, false)

	var limits: Dictionary[String, int] = {}
	var largest := 0
	for kind: String in _buttons:
		limits[kind] = game.discard_limit(kind, index) if unloading else game.supply_limit(kind, index)
		largest = maxi(largest, limits[kind])
	_use_maximum = _use_maximum and largest > 0
	if _use_maximum:
		quantity.set_value_no_signal(largest)
	_maximum.set_pressed_no_signal(_use_maximum)
	_maximum.disabled = largest == 0
	_maximum.tooltip_text = "按各项可卸数量" if unloading else "按各项可装数量"
	for delta: int in _steppers:
		_steppers[delta].disabled = not _use_maximum and (
			quantity.value <= 1 if delta < 0 else quantity.value >= quantity.max_value)

	var crew := _crew(index)
	for kind: String in _buttons:
		var button: Button = _buttons[kind]
		var count := limits[kind] if _use_maximum else int(quantity.value)
		var stock := "%s 桶" % game.stock_text(kind, index)
		if crew > 0 and kind in ["water", "food"]:
			stock += " · %d 天" % floori(float(game.ship_supply(index, kind)) / _daily_ration(kind, crew))
		var caption: String = "卸下" + game.SUPPLY_NAMES[kind] if unloading else LOAD_CAPTIONS[kind]
		var price: int = game.supply_price(kind)
		var rate := "不退款" if unloading else "%d 金币/桶" % price
		button.text = "%s ×%d\n%s\n%s" % [caption, count, stock, rate]
		button.tooltip_text = "%s %d 桶 · %s" % [caption, count,
			"不退款" if unloading else "合计 %d 金币" % (count * price)]
		button.disabled = count <= 0 or count > limits[kind]
		if button.has_focus(): _show_cost(kind)

	for days: int in _presets:
		var plan := Vector2i.ZERO if unloading else _preset_plan(days, index)
		_presets[days].disabled = plan == Vector2i.ZERO
		_presets[days].tooltip_text = _preset_receipt(plan, _preset_cost(plan)) if plan != Vector2i.ZERO else ""


func _crew(index: int) -> int:
	return game.sailors if index == 0 else int(game.fleet_prizes[index - 1].staff)


func _daily_ration(kind: String, crew: int) -> int:
	return game.SeaRations.daily_amount(crew,int(game.sea_ration_percent[kind]),false,game._fleet_class=="variant_ot_2", game.deck_bonus("cook"))


## Allocate each barrel to the shorter endurance, using the ship's actual ration
## rates, existing fractional stores and the shared hold and purse.
func _preset_plan(days: int, index: int) -> Vector2i:
	var crew := _crew(index)
	if not game.at_supply_pier() or (days > 0 and crew == 0):
		return Vector2i.ZERO
	var space: int = game.ship_hold_space(index)
	var funds: int = game.balance
	var prices := Vector2i(game.supply_price("water"), game.supply_price("food"))
	var stock := Vector2i(game.ship_supply(index, "water"), game.ship_supply(index, "food"))
	var daily := Vector2i(_daily_ration("water", crew), _daily_ration("food", crew))
	var target := daily * days
	var scale: int = game.SUPPLY_SCALE
	var plan := Vector2i.ZERO
	for _barrel in space:
		var water := funds >= prices.x and (days < 0 or stock.x < target.x)
		var food := funds >= prices.y and (days < 0 or stock.y < target.y)
		if not water and not food:
			break
		if water and (not food or stock.x * daily.y <= stock.y * daily.x):
			plan.x += 1
			stock.x += scale
			funds -= prices.x
		else:
			plan.y += 1
			stock.y += scale
			funds -= prices.y
	return plan


func _preset_cost(plan: Vector2i) -> int:
	return plan.x * game.supply_price("water") + plan.y * game.supply_price("food")


func _preset_receipt(plan: Vector2i, cost: int) -> String:
	return "淡水 +%d · 粮食 +%d · %dG" % [plan.x, plan.y, cost]


func _buy_preset(days: int) -> void:
	if operation.selected == 1:
		return
	var index := vessel.selected
	var plan := _preset_plan(days, index)
	if plan == Vector2i.ZERO:
		_refresh()
		return
	var cost := _preset_cost(plan)
	var balance: int = game.balance
	var water: int = game.ship_supply(index, "water")
	var prior_notice: String = game.last_action_notice
	if plan.x > 0 and not game.resupply("water", plan.x, index):
		_refresh()
		return
	if plan.y > 0 and not game.resupply("food", plan.y, index):
		game._set_ship_supply(index, "water", water)
		game.balance = balance
		game.last_action_notice = prior_notice
		_refresh()
		return
	var receipt := _preset_receipt(plan, cost)
	game.last_action_notice = receipt
	_use_maximum = false
	_refresh()
	completed.emit(receipt)


func _buy(kind: String) -> void:
	var index := vessel.selected
	var unloading := operation.selected == 1
	var count := int(quantity.value)
	if _use_maximum:
		count = game.discard_limit(kind, index) if unloading else game.supply_limit(kind, index)
	var cost: int = count * game.supply_price(kind)
	var ok: bool = game.discard_supply(kind, count, index) if unloading else game.resupply(kind, count, index)
	if not ok:
		_refresh()
		return
	_use_maximum = false
	quantity.set_value_no_signal(count)
	_refresh()
	var receipt := "已卸下 %s ×%d" if unloading else "已装船 %s ×%d"
	receipt = receipt % [game.SUPPLY_NAMES[kind], count]
	completed.emit(receipt if unloading else "%s · %dG" % [receipt, cost])


class QuantityField extends LineEdit:
	signal value_changed(value: float)

	var _value := 1.0
	var max_value := 1:
		set(limit):
			max_value = maxi(1, limit)
			if _value > max_value:
				set_value_no_signal(max_value)
	var value: float:
		get:
			return _value
		set(amount):
			var before := _value
			set_value_no_signal(amount)
			if _value != before:
				value_changed.emit(_value)

	func _ready() -> void:
		text = str(int(_value))
		alignment = HORIZONTAL_ALIGNMENT_CENTER
		custom_minimum_size = Vector2(38, CONTROL_HEIGHT)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		select_all_on_focus = true
		virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
		tooltip_text = "数量（桶）"
		accessibility_name = tooltip_text
		add_theme_constant_override("minimum_character_width", 2)
		for state in ["normal", "focus"]:
			var style := get_theme_stylebox(state).duplicate() as StyleBox
			style.content_margin_left = 4
			style.content_margin_right = 4
			add_theme_stylebox_override(state, style)
		focus_exited.connect(_commit)
		text_submitted.connect(func(_text: String):
			_commit()
			release_focus())

	func set_value_no_signal(amount: float) -> void:
		_value = clampf(roundf(amount), 1, max_value)
		text = str(int(_value))

	func _commit() -> void:
		value = float(text.to_int()) if text.is_valid_int() else _value


class OperationToggle extends HBoxContainer:
	signal item_selected(index: int)

	var selected := 0:
		set(index):
			if index not in [0, 1]:
				return
			selected = index
			for i in get_child_count():
				var button := get_child(i) as Button
				button.set_pressed_no_signal(i == selected)

	func _ready() -> void:
		var captions := ["装船", "卸下"]
		for i in captions.size():
			var button := Button.new()
			button.text = captions[i]
			button.toggle_mode = true
			button.custom_minimum_size.y = CONTROL_HEIGHT
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.add_theme_stylebox_override("pressed", get_theme_stylebox("normal", "ActiveParchmentButton"))
			button.pressed.connect(_choose.bind(i))
			add_child(button)
		get_child(1).tooltip_text = "卸下的补给不退款"
		select(selected)

	func select(index: int) -> void:
		selected = index

	func _choose(index: int) -> void:
		var changed := index != selected
		select(index)
		if changed:
			item_selected.emit(index)
