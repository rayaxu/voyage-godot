extends RefCounted
## MD harbour. The four columns never change order or lose focus if a
## resource is unaffordable. The clerk explains the limit on confirmation.
const Tiles := preload("res://md_counter_tiles.gd")
const Purse := preload("res://md_purse.gd")
const KINDS := ["water", "food", "materials", "ammo"]
var host
var vessel := 0
var unloading := false
var selected := 0
var purse: Purse
var buttons: Array[Button] = []
var note: Label
var digits: Button
var amount := 0
var cursor := 0
var maximum := 0
var price := 0

func _init(view, index: int):
	host = view
	vessel = index

func _choice(parent: Control, title: String, action: Callable, height := 34) -> Button:
	var button: Button = host._menu_button(parent, title, action, height)
	host.md_ui._flat(button)
	host.md_ui._paper_focus(button)
	button.add_theme_color_override("font_color", Color("#291a17"))
	preload("res://fonts/md_type.gd").apply(button)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button

func _name() -> String:
	return host.game.ship_name if vessel == 0 else host.game.fleet_prizes[vessel-1].name

func _sheet() -> VBoxContainer:
	var body: VBoxContainer = host.md_ui.counter_sheet("", "MDProvisionShip", 588)
	body.get_parent().custom_minimum_size.y = 382
	body.add_theme_constant_override("separation", 7)
	host._popup_back = host.md_ui._supplies
	return body

const Digits := preload("res://fonts/md_digits.gd")
const Paper := preload("res://interior_ui/scripts/md_parchment.gd")

func _row(parent:Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",5)
	parent.add_child(row)
	return row

func _cell(row:Container,text:String,wide:=false) -> Label:
	var label:Label = host._label(row,text,16,Paper.INK)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if wide:
		label.custom_minimum_size.x = 142
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	else:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if text.is_valid_int(): Digits.readout(label, 14 if text.length()<=4 else 12)
	return label

func _header(body: Control) -> void:
	var icons := _row(body)
	var prices := _row(body)
	_cell(icons,"",true)
	_cell(prices,"",true)
	for kind in KINDS:
		var icon := Tiles.icon(kind,2)
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		icon.tooltip_text = host.game.SUPPLY_NAMES[kind]
		icon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		icons.add_child(icon)
		var unit := int(host.game.supply_price(kind))
		_cell(prices,str(unit) if unit>0 else "")
	_cell(icons,"余舱").add_theme_color_override("font_color",Paper.ACTIVE)
	_cell(prices,"")

func _stores(body:VBoxContainer,editable:bool) -> void:
	var row := _row(body)
	row.custom_minimum_size.y = 38
	_cell(row,_name(),true)
	buttons.clear()
	for index in KINDS.size():
		var key: String = KINDS[index]
		var stock: String = host.game.stock_text(key,vessel)
		if not editable:
			_cell(row,stock)
			continue
		var button := _choice(row,stock,_prompt.bind(index))
		button.name = "Supply_" + key
		button.accessibility_name = host.game.SUPPLY_NAMES[key] + " " + button.text
		button.tooltip_text = button.accessibility_name
		if stock.is_valid_int():
			button.add_theme_font_override("font",Digits.LIGHT)
			button.add_theme_font_size_override("font_size",14 if stock.length()<=4 else 12)
			for state in ["","_focus","_pressed","_hover"]:
				button.add_theme_color_override("font"+state+"_color",Color.WHITE)
		button.focus_entered.connect(_select.bind(index))
		buttons.append(button)
	_cell(row,str(host.game.ship_hold_space(vessel))).name="SupplyFree"

func _status(body: VBoxContainer, previous := -1, editable := false) -> void:
	var game = host.game
	var capacity: int = game.hold_capacity() if vessel == 0 else game._escort_capacity(game.fleet_prizes[vessel-1])
	var space: int = game.ship_hold_space(vessel)
	var row := _row(body)
	var actions := VBoxContainer.new()
	actions.custom_minimum_size = Vector2(142,70)
	row.add_child(actions)
	if editable:
		var mode := _choice(actions, "卸下" if unloading else "装入", _toggle)
		mode.name = "SupplyMode"
		var automatic := _choice(actions, "自动补给", _auto)
		automatic.name = "SupplyAuto"
		automatic.disabled = unloading
		for i in buttons.size():
			var button := buttons[i]
			button.focus_neighbor_left = button.get_path_to(buttons[maxi(i-1,0)])
			button.focus_neighbor_right = button.get_path_to(buttons[mini(i+1,buttons.size()-1)])
			button.focus_neighbor_bottom = button.get_path_to(mode)
		mode.focus_neighbor_top = mode.get_path_to(buttons[selected])
	else:
		_cell(actions,"卸下" if unloading else "装入")
		_cell(actions,"自动补给")
	row.add_child(Tiles.icon("cargo",1.5))
	var used:Label=host._label(row,"%d/%d"%[capacity-space,capacity],16,Paper.INK)
	used.name="HoldUsed"
	used.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	Digits.readout(used,14)
	purse = host.md_ui.funds(body,previous,10,false)
	purse.custom_minimum_size.y = 28

func show(previous := -1, feedback := "") -> void:
	var body := _sheet()
	_header(body)
	_stores(body,true)
	_status(body,previous,true)
	note = host._ledger_text(body,"",16)
	note.name = "ProvisionNotice"
	note.size_flags_vertical = Control.SIZE_EXPAND_FILL
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_choice(body,"返回",host._popup_back)
	buttons[selected].grab_focus()
	_select(selected)
	if not feedback.is_empty(): note.text = feedback

func _select(index: int) -> void:
	selected = index
	var mode := buttons[index].get_parent().get_parent().find_child("SupplyMode", true, false) as Button
	if mode: mode.focus_neighbor_top = mode.get_path_to(buttons[index])
	var kind: String = KINDS[index]
	var limit: int = host.game.discard_limit(kind,vessel) if unloading else host.game.supply_limit(kind,vessel)
	note.text = "%s　最多可%s %d 桶。%s" % [host.game.SUPPLY_NAMES[kind], "卸下" if unloading else "装入",limit, "卸下的补给不退款。" if unloading else ""]

func _toggle() -> void:
	unloading = not unloading
	show()

func _auto() -> void:
	# Use the same allocation as fleet replenishment, restricted to this ship.
	var plan: Dictionary = host.game.full_supply_quote()
	var load_row := _ship_load(plan)
	if load_row.is_empty():
		note.text = "这艘船已经没有空舱了。"
		return
	var cost := _cost(load_row)
	var body := _sheet()
	host._popup_back = show
	_header(body)
	_stores(body,false)
	_status(body)
	purse.preview(host.game.balance - cost)
	host._ledger_text(body,"补水 %d 桶、食粮 %d 桶。共需 %d 金币。" % [load_row.water,load_row.food,cost],18)
	if cost <= host.game.balance:
		_choice(body,"确认补给",_fill.bind(plan)).grab_focus()
	else:
		host._ledger_text(body,"船长，手头还差 %d 金币。" % (cost - host.game.balance),17)
	var back := _choice(body,"返回",show)
	if cost > host.game.balance: back.grab_focus()

func _ship_load(plan: Dictionary) -> Dictionary:
	for item in plan.get("loads", []):
		if item.index == vessel: return item
	return {}

func _cost(load_row: Dictionary) -> int:
	return int(load_row.water) * host.game.supply_price("water") + int(load_row.food) * host.game.supply_price("food")

func _fill(plan: Dictionary) -> void:
	var before: int = host.game.balance
	if not host.game.fill_ship_stores(plan,vessel):
		show(-1,"补给单有变，请重新核对。")
		return
	_receipt(before, "水粮已装船。支付 %d 金币。" % (before-host.game.balance))

func _prompt(index: int) -> void:
	selected = index
	var kind: String = KINDS[index]
	maximum = host.game.discard_limit(kind,vessel) if unloading else host.game.supply_limit(kind,vessel)
	if maximum <= 0:
		note.text = "船上已没有可卸下的整桶。" if unloading else ("已经没有空舱了。" if host.game.ship_hold_space(vessel)==0 else "船长，手头的钱连一桶也不够。")
		return
	amount = 0
	cursor = 0
	price = 0 if unloading else host.game.supply_price(kind)
	var body := _sheet()
	host._popup_back = show
	_header(body)
	_stores(body,false)
	_status(body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	body.add_child(row)
	var art: Texture2D = host._interior._fac_npc_portrait.texture
	if art: row.add_child(host._menu_texture(art,Vector2(60,60)))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var quote := "卸下后不退款。" if unloading else ("水是免费的。" if price==0 else "每桶 %d 金币。" % price)
	host._ledger_text(words,"%s%s要%s几桶？（0–%d）" % [quote, host.game.SUPPLY_NAMES[kind], "卸下" if unloading else "装入", maximum],17)
	note = host._ledger_text(words,"",16)
	digits = _choice(body,"",_commit)
	digits.name = "SupplyDigits"
	digits.gui_input.connect(_key)
	digits.grab_focus()
	adjust(Vector2.ZERO)
	var actions := HBoxContainer.new()
	body.add_child(actions)
	_choice(actions, "最大", _maximum)
	_choice(actions, "确认", _commit)
	_choice(actions, "取消", show)

func _key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		var axis := Input.get_vector("ui_left","ui_right","ui_up","ui_down").round()
		match event.keycode:
			KEY_LEFT: axis = Vector2.LEFT
			KEY_RIGHT: axis = Vector2.RIGHT
			KEY_UP: axis = Vector2.UP
			KEY_DOWN: axis = Vector2.DOWN
		if axis != Vector2.ZERO and adjust(axis): digits.accept_event()

func _maximum() -> void:
	amount = maximum
	cursor = 0
	digits.grab_focus()
	adjust(Vector2.ZERO)

func adjust(axis: Vector2) -> bool:
	if not is_instance_valid(digits) or not digits.is_visible_in_tree() or not digits.has_focus(): return false
	var before := Vector2i(cursor, amount)
	var width := str(maximum).length()
	if axis.x < 0 and cursor == 0:
		amount = maximum
	else:
		cursor = posmod(cursor + int(axis.x), width)
	var place := int(pow(10,width-cursor-1))
	var digit := floori(float(amount)/place) % 10
	var rest := amount - digit*place
	var bound := mini(9,floori(float(maximum-rest)/place))
	amount = rest + posmod(digit-int(axis.y),bound+1)*place
	var s := str(amount).pad_zeros(width)
	digits.text = s.left(cursor)+"【"+s[cursor]+"】"+s.substr(cursor+1)
	note.text = "卸下 %d 桶" % amount if unloading else "合计 %d 金币" % (price*amount)
	purse.preview(host.game.balance - price*amount)
	if axis != Vector2.ZERO and before != Vector2i(cursor, amount): host.music.menu_chime("ui_cursor")
	return true

func _commit() -> void:
	if amount == 0:
		show()
		return
	var kind: String = KINDS[selected]
	var before: int = host.game.balance
	if not unloading and price != host.game.supply_price(kind):
		show(-1,"物价有变，请重新核对。")
		return
	var previous := PackedStringArray()
	if not unloading and kind in ["water","food"]:
		var remaining:int=host.game.ship_hold_space(vessel)
		var full:int=host.game.hold_capacity() if vessel==0 else host.game._escort_capacity(host.game.fleet_prizes[vessel-1])
		previous=PackedStringArray([host.game.stock_text(kind,vessel), str(remaining), "%d/%d"%[full-remaining,full]])
	var ok: bool = host.game.discard_supply(kind, amount, vessel) if unloading else host.game.resupply(kind, amount, vessel)
	if not ok:
		show(-1,"补给单有变，请重新核对。")
		return
	_receipt(before,host.game.last_action_notice)
	if not previous.is_empty():
		var refresh:=StockRefresh.new()
		host._port_popup.add_child(refresh)
		Purse.finish_on_pad(host,refresh.finish)
		refresh.begin(self,previous,kind=="water" and before==host.game.balance)

class StockRefresh extends Node:
	# These are display changes only. The save already contains the final
	# stocks and cash. A second input reveals the whole receipt at once.
	var supply:Button
	var space:Label
	var used:Label
	var notice:Label
	var purse:Control
	var now:PackedStringArray
	var complete:=false
	var frame:=0
	var tick:=0

	func _input(event:InputEvent) -> void:
		if event.is_pressed() or (event is InputEventJoypadMotion and absf(event.axis_value)>0.32):
			finish()

	func finish() -> void:
		if complete:return
		complete=true
		if is_instance_valid(supply):
			supply.text=now[0]
			supply.remove_meta("awaiting_stock")
			supply.queue_redraw()
		if is_instance_valid(space):space.text=now[1]
		if is_instance_valid(used):
			used.text=now[2]
			used.self_modulate.a=1.0
		if is_instance_valid(notice):notice.modulate.a=1.0
		if is_instance_valid(purse):purse.reveal()
		queue_free()

	func begin(order, old:PackedStringArray, free_water:bool) -> void:
		supply=order.buttons[order.selected]
		space=get_parent().find_child("SupplyFree",true,false)
		used=get_parent().find_child("HoldUsed",true,false)
		notice=order.note
		purse=order.purse
		now=PackedStringArray([supply.text,space.text,used.text])
		supply.text=old[0]
		space.text=old[1]
		used.text=old[2]
		notice.modulate.a=0.0
		supply.set_meta("awaiting_stock",true)
		supply.focus_exited.connect(finish,CONNECT_ONE_SHOT)
		# Water is 3 frames ahead of food. The old load is erased for
		# one video frame before its replacement, then the pointer returns.
		tick=7 if free_water else 10
		get_tree().process_frame.connect(_frame)

	func _frame() -> void:
		if complete or not is_inside_tree():return
		frame+=1
		if frame==tick-3:supply.text=now[0]
		if frame==tick-2:space.text=now[1]
		if frame==tick-1:used.self_modulate.a=0.0
		if frame==tick:
			used.text=now[2]
			used.self_modulate.a=1.0
		if frame==tick+5:finish()

func _receipt(before: int, text: String) -> void:
	host._save_receipt(text)
	show(before,text)
