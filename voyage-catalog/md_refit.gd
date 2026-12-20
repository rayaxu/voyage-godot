extends RefCounted
## One MD counter from service selection to the signed quote.
## The game, not this view, computes the hold, price and availability.
const Type := preload("res://fonts/md_type.gd")
const Yard := preload("res://fleet_shipyard.gd")
var view
var ui:
	get: return view.md_ui
var service: String
var ship: Dictionary
var option: Dictionary
var kind := ""
var first := 0
var second := 0
var keep_name := ""
var entry: LineEdit
var names: Array[String] = []
var fields: Array[Button] = []
var ranges: Array[Vector2i] = []
var proceed: Button
var order: Dictionary
var agreed: Dictionary

func open(host, id: String) -> void:
	view = host
	# Signal connections are weak. The panel owns this visit's callbacks.
	ui.counter.set_meta("refit_session", self)
	service = id
	_ships()

func _paper(back: Callable, line: String) -> BoxContainer:
	ui.refit_back = back
	view._interior.set_facility_quote(line)
	return ui._clear_counter()

func _ships() -> void:
	var list := _paper(ui._refit_options, "要替哪艘船动工？")
	for category: Dictionary in view.game.shipyard_menu_snapshot().categories:
		if category.id != "remodel": continue
		for hull: Dictionary in category.items:
			for item: Dictionary in hull.services:
				if item.id != service: continue
				var reason := str(item.get("reason",""))
				if hull.id == "flagship" and view.game.isthmus.hired(): reason = "借用的船只不能改造"
				ui._service(list, hull.name, _choose.bind(hull, item), not reason.is_empty())
				var row: Button = list.get_child(-1)
				row.tooltip_text = reason
				if not reason.is_empty():
					row.focus_mode = Control.FOCUS_NONE
					row.mouse_entered.connect(view._interior.set_facility_quote.bind(reason))
	# A hired flagship can be the only ship in port.
	if list.get_children().all(func(b): return b.disabled):
		view._interior.set_facility_quote("眼下没有能这样改造的船。")
		ui._service(list, "返回", ui._refit_options)
	ui._yard_focus(list)

func _choose(hull: Dictionary, item: Dictionary) -> void:
	ship = hull
	option = item
	kind = ""
	first = 0
	second = 0
	keep_name = ship.name
	match service:
		"guns": _guns()
		"rig": _rigs()
		"layout":
			first = ship.crew_max
			second = ship.gunports
			_edit()
		"rename": _edit()

func _guns() -> void:
	var installed := "未装火炮" if ship.guns == 0 else "%s %d 门" % [Yard.CANNONS[ship.gun_kind].name, ship.guns]
	var list := _paper(_ships, "%s　%s，可装 %d 门。想换哪种炮？" % [ship.name, installed, ship.gunports])
	for gun: Dictionary in option.options:
		ui._service(list, "%s　%d 金币" % [gun.name, gun.price], _arm.bind(gun.id))
		list.get_child(-1).focus_entered.connect(_gun_info.bind(gun))
	ui._yard_focus(list)

func _gun_info(gun: Dictionary) -> void:
	view._interior.set_facility_quote("%s　现装 %d 门，最多 %d 门。%s每门 %d 金币，射程 %d，威力 %d。" % [
		ship.name, ship.guns, ship.gunports, gun.name, gun.price, gun.range, gun.power])

func _arm(gun: String) -> void:
	kind = gun
	first = maxi(1, ship.guns)
	_edit()

func _rigs() -> void:
	var list := _paper(_ships, "%s　现用%s，想怎么换？" % [ship.name, view.game.YARD_RIGS[option.current].name])
	for rig: Dictionary in option.options:
		if rig.id != option.current:
			ui._service(list, rig.name, _choose_rig.bind(rig))
			list.get_child(-1).focus_entered.connect(view._interior.set_facility_quote.bind(
				"%s　%s，改装要 %d 金币。" % [ship.name, rig.note, rig.price]))
	ui._yard_focus(list)

func _choose_rig(rig: Dictionary) -> void:
	kind = rig.id
	_confirm(_rigs)

func _edit() -> void:
	var list := _paper(_guns if service == "guns" else _ships, "")
	names.clear()
	ranges.clear()
	fields.clear()
	if service == "rename":
		entry = LineEdit.new()
		entry.name = "ShipName"
		entry.set_meta("submit_on_pad", true)
		entry.max_length = 24
		entry.text = keep_name
		entry.placeholder_text = "输入新船名"
		Type.apply(entry)
		list.add_child(entry)
		entry.text_changed.connect(_name_changed)
		entry.text_submitted.connect(func(_value): _check())
	elif service == "layout":
		_number(list, "水手", maxi(ship.minimum_crew, ship.crew), ship.maximum_crew)
		_number(list, "炮门", 0, ship.maximum_gunports)
	else:
		_number(list, "火炮", 0, ship.gunports)
	ui._service(list, "核对", _check)
	proceed = list.get_child(-1)
	ui._service(list, "返回", ui.refit_back)
	_refresh()
	if service == "rename":
		entry.grab_focus()
		entry.select_all()
	else:
		fields[0].grab_focus()

func _number(list: BoxContainer, label: String, lo: int, hi: int) -> void:
	var index := fields.size()
	names.append(label)
	ranges.append(Vector2i(lo, hi))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	list.add_child(row)
	for delta in [-1, 0, 1]:
		if delta == 0:
			ui._service(row, label, _forward.bind(index))
			var field: Button = row.get_child(-1)
			fields.append(field)
			field.set_meta("yard_step", _step.bind(index))
			field.gui_input.connect(_key.bind(field, index))
		else:
			ui._service(row, "−" if delta < 0 else "+", _step.bind(delta, index))
			var key: Button = row.get_child(-1)
			key.custom_minimum_size.x = 35
			key.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			key.focus_mode = Control.FOCUS_NONE

func _key(event: InputEvent, field: Button, index: int) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT, KEY_RIGHT]:
		_step(-1 if event.keycode == KEY_LEFT else 1, index)
		field.accept_event()

func _forward(index: int) -> void:
	if index + 1 < fields.size(): fields[index+1].grab_focus()
	else: _check()

func _step(delta: int, index: int) -> void:
	var bounds := ranges[index]
	var value := first if index == 0 else second
	var next := clampi(value + delta, bounds.x, bounds.y)
	if index == 0: first = next
	else: second = next
	fields[index].grab_focus()
	if value != next:
		view.music.menu_chime("ui_cursor")
		_refresh()

func _name_changed(text: String) -> void:
	keep_name = text
	_refresh()

func _request() -> Dictionary:
	return {"vessel_id": ship.id, "service": option.get("service", service), "port_id": view.game.current_port_id(),
		"first": first, "second": second, "detail": keep_name.strip_edges() if service == "rename" else kind}

func _quote(payload: Dictionary) -> Dictionary:
	return view.game.fleet_yard_quote(payload.vessel_id, payload.service, payload.first, payload.second, payload.detail)

func _refresh() -> void:
	for i in fields.size():
		fields[i].text = "%s %d" % [names[i], first if i == 0 else second]
	var quote := _quote(_request())
	var text := ""
	match service:
		"guns":
			text = "%s　%s，现有 %d 门，可装 %d 门。" % [ship.name, Yard.CANNONS[kind].name, ship.guns, ship.gunports]
			if first == 0 and ship.guns != 0: text += "将卸下全部火炮。"
		"layout":
			var plan := Yard.refit_quote(ship.type, first, second)
			text = "%s　货舱 %d，已占 %d。" % [ship.name, ship.hold, ship.occupied]
			if plan.is_empty() or plan.hold < ship.occupied: text += "装不下现有的货物。"
			else:
				text += "改后货舱 %d。" % plan.hold
				if ship.guns > second: text += "须卸下 %d 门炮。" % (ship.guns-second)
		"rename":
			text = "%s　新船名最多二十四个字，改名免费。" % ship.name
	if not quote.is_empty() and service != "rename":
		text += "工料钱 %d 金币。" % quote.price
	elif quote.is_empty() and service != "rename" and not text.contains("装不下"):
		text += "尚未改动。"
	if not quote.is_empty() and quote.price > view.game.balance: text += "现款不足。"
	proceed.disabled = quote.is_empty() or quote.price > view.game.balance
	proceed.focus_mode = Control.FOCUS_NONE if proceed.disabled else Control.FOCUS_ALL
	view._interior.set_facility_quote(text)
	if not quote.is_empty() and quote.price > 0: ui.receipt_funds(-1, 0, false, quote.price)
	else: ui._remove_funds()

func _check() -> void:
	if not proceed.disabled: _confirm(_edit)

func _confirm(back: Callable) -> void:
	order = _request()
	agreed = _quote(order)
	if agreed.is_empty() or agreed.price > view.game.balance:
		_result("现款不足。" if not agreed.is_empty() else "船况有变，请再挑一次。", back)
		return
	var line := ""
	match service:
		"guns": line = "装%s %d 门" % [Yard.CANNONS[kind].name, first] if first else "卸下全部火炮"
		"layout":
			line = "水手 %d，炮门 %d，货舱 %d" % [first, second, agreed.layout.hold]
			if ship.guns > second: line += "，卸炮 %d 门" % (ship.guns-second)
		"rig": line = "换用%s" % view.game.YARD_RIGS[kind].name
		"rename": line = "改名为「%s」" % order.detail
	var list := _paper(back, "%s　%s，%s。就这样办吗？" % [ship.name, line,
		"共 %d 金币" % agreed.price if agreed.price else "不收钱"])
	if agreed.price: ui.receipt_funds(-1, 0, false, agreed.price)
	ui._counter_question(list, "成交", _commit, "取消", back)

func _commit() -> void:
	if order.is_empty(): return
	var submitted := order
	order = {}
	var before: int = view.game.balance
	if submitted.port_id != view.game.current_port_id() or _quote(submitted) != agreed:
		_result("船况有变，请再挑一次。", _ships)
		return
	var ok: bool = view.game.apply_shipyard_menu_action("fleet_yard_service", submitted)
	var text: String = view.game.consume_notice()
	if ok:
		view._save_receipt("")
		view._shipyard_panel.populate(view.game.shipyard_menu_snapshot())
		text = "已改名为「%s」。" % submitted.detail if service == "rename" else "%s　改造完毕，收您 %d 金币。" % [ship.name, before - view.game.balance]
	_result(text if not text.is_empty() else "眼下没法开工。", _ships)
	if ok and before != view.game.balance: ui.receipt_funds(before)

func _result(line: String, back: Callable) -> void:
	var list := _paper(back, line)
	ui._service(list, "继续", back)
	ui._yard_focus(list)
