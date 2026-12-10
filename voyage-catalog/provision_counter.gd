extends VBoxContainer

signal completed(receipt: String)

var game: RefCounted
var quantity := SpinBox.new()
var operation := OptionButton.new()
var vessel := OptionButton.new()
var summary := Label.new()
var water_button := Button.new()
var food_button := Button.new()
var materials_button := Button.new()
var ammo_button := Button.new()
@onready var _buttons := {
	"water": water_button, "food": food_button, "materials": materials_button, "ammo": ammo_button,
}


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(summary)
	var row := HBoxContainer.new()
	add_child(row)
	var caption := Label.new()
	caption.text = "数量（桶）"
	row.add_child(caption)
	vessel.add_item("旗舰 · "+str(game.ship_name))
	for ship: Dictionary in game.fleet_prizes:vessel.add_item(str(ship.name))
	vessel.visible = not game.fleet_prizes.is_empty()
	vessel.fit_to_longest_item = false
	vessel.clip_text = true
	vessel.custom_minimum_size.y = 44
	add_child(vessel)
	move_child(vessel, row.get_index())
	vessel.item_selected.connect(func(_index: int): _refresh())
	operation.add_item("装船")
	operation.add_item("卸下（不退款）")
	operation.custom_minimum_size.y = 44
	operation.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(operation)
	operation.item_selected.connect(func(_idx: int): _refresh())
	quantity.min_value = 1
	quantity.max_value = game.hold_capacity()
	quantity.value = 1
	quantity.update_on_text_changed = true
	quantity.custom_minimum_size = Vector2(100, 44)
	quantity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(quantity)
	var buttons := GridContainer.new()
	buttons.columns = 2
	add_child(buttons)
	for kind: String in _buttons:
		var button: Button = _buttons[kind]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 44
		buttons.add_child(button)
		button.pressed.connect(_buy.bind(kind))
	quantity.value_changed.connect(func(_value: float): _refresh())
	_refresh()


func _refresh() -> void:
	var index:=vessel.selected
	quantity.max_value=game.hold_capacity() if index==0 else game._escort_capacity(game.fleet_prizes[index-1])
	summary.text = "资金　%d 金币　　空舱　%d\n淡水　%s　　粮食　%s　　资材　%s　　炮弹　%s　　商品　%d" % [
		game.balance, game.ship_hold_space(index), game.stock_text("water", index), game.stock_text("food", index),
		game.stock_text("materials", index), game.stock_text("ammo", index), game._manifest_units(game.ship_manifest(index))]
	var count := int(quantity.value)
	var unloading := operation.selected == 1
	var load_labels := {"water": "补水", "food": "补粮", "materials": "装资材", "ammo": "装炮弹"}
	for kind: String in _buttons:
		var button: Button = _buttons[kind]
		if unloading:
			button.text = "卸下%s × %d" % [game.SUPPLY_NAMES[kind], count]
			button.disabled = count > game.discard_limit(kind, index)
		else:
			button.text = "%s · %d 金币" % [load_labels[kind], count * game.supply_price(kind)]
			button.disabled = count > game.supply_limit(kind, index)


func _buy(kind: String) -> void:
	var count := int(quantity.value)
	var unloading := operation.selected == 1
	var ok: bool = game.discard_supply(kind,count,vessel.selected) if unloading else game.resupply(kind,count,vessel.selected)
	if ok:
		_refresh()
		completed.emit("%s　%s × %d" % ["已卸下" if unloading else "已装船", game.SUPPLY_NAMES[kind], count])
