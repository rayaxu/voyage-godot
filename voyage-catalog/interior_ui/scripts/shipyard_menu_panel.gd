class_name ShipyardMenuPanel
extends HBoxContainer
const Regional = preload("res://regional_ships.gd")

signal action_requested(action_id: String, payload: Dictionary)

const InteriorSkin := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Purse := preload("res://md_purse.gd")
const Tiles := preload("res://md_counter_tiles.gd")
const METRICS := {"耐久":"gunports", "转向":"turn", "推进":"sail", "货舱":"cargo", "炮门":"small_gun"}
const ShipArt := preload("res://ship_art.gd")
const TILE_GAP := 8

var _data := {}
var _category_id := ""
var _item_id := ""
var _service_id := ""
var _menu: VBoxContainer
var _detail: VBoxContainer
var totals: VBoxContainer
var _due: Label
var _right_host: Control
var _tiles: Array[Button] = []
var _amounts: Dictionary[String, LineEdit] = {}
var _option: OptionButton
var _name_input: LineEdit
var _estimate: Label
var _confirm: Button
var _action_id := ""
var _payload := {}


func _ready() -> void:
	if theme == null and not has_theme_stylebox("panel", "LedgerPanel"):
		theme = InteriorSkin.build_theme()
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)
	_menu = VBoxContainer.new()
	_menu.name = "ShipyardInstructions"
	_menu.add_theme_constant_override("separation", 5)
	_menu.resized.connect(_resize_tiles)
	add_child(_menu)
	_detail = VBoxContainer.new()
	_detail.name = "ShipyardDetails"
	_detail.theme = theme
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 4)
	add_child(_detail)
	_place_detail.call_deferred()
	_render()


## Mount the command list and the workbench into InteriorView's corresponding bodies.
func mount_split_wings(left_host: Control, right_host: Control) -> void:
	if not is_instance_valid(left_host) or not is_instance_valid(right_host) or left_host == right_host:
		return
	if left_host == self or right_host == self or is_ancestor_of(left_host) or is_ancestor_of(right_host):
		return
	_right_host = right_host
	if get_parent() == null:
		left_host.add_child(self)
	elif get_parent() != left_host:
		reparent(left_host, false)
	if _detail != null:
		_place_detail()


func unmount_split_wings() -> void:
	_right_host = null
	if _detail != null:
		_place_detail()


func _place_detail() -> void:
	var split := is_instance_valid(_right_host)
	var target: Control = _right_host if split else self
	_menu.custom_minimum_size.x = 0 if split else 240
	_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL if split else Control.SIZE_FILL
	if _detail.get_parent() != target:
		_detail.reparent(target, false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(totals): totals.queue_free()
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_detail) and _detail.get_parent() != self:
		_detail.queue_free()


## Refresh after every model action, retaining the selected category, vessel and refit.
func populate(snapshot: Dictionary) -> void:
	_data = snapshot.duplicate(true)
	if is_node_ready():
		_render()


func _clear(host: Control) -> void:
	for child in host.get_children():
		host.remove_child(child)
		child.queue_free()


func _render() -> void:
	_tiles.clear()
	_clear(_menu)
	_clear(_detail)
	if is_instance_valid(totals): _clear(totals)
	_due = null
	_amounts.clear()
	_option = null
	_name_input = null
	_confirm = null
	var categories: Array = _data.get("categories", [])
	if categories.is_empty():
		return
	var purse := Purse.new()
	var header := totals if is_instance_valid(totals) else _detail
	header.add_child(purse)
	_due = _label(header, "", 15, InteriorSkin.COL_INK)
	_due.name = "YardDue"
	_due.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_due.visible = false
	purse.present_amounts(int(_data.balance),int(_data.get("bank_account",0)))
	var category := _find(categories, _category_id)
	if category.is_empty():
		_render_main(categories)
	else:
		_render_submenu(category)


func _find(rows: Array, id: String) -> Dictionary:
	for row: Dictionary in rows:
		if str(row.id) == id:
			return row
	return {}


func _render_main(categories: Array) -> void:
	var grid := _grid(_menu, TILE_GAP)
	grid.name = "ShipyardMainGrid"
	for category: Dictionary in categories:
		var button := _button(grid, "", 44)
		button.name = "Category_used" if category.id == "buy_used" else "Category_" + str(category.id)
		button.disabled = not bool(category.enabled)
		button.tooltip_text = "%s · %s" % [category.title, category.reason] if button.disabled else category.title
		button.pressed.connect(_open_category.bind(str(category.id)))
		var face := VBoxContainer.new()
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.alignment = BoxContainer.ALIGNMENT_CENTER
		face.add_theme_constant_override("separation", 2)
		button.add_child(face)
		face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		face.offset_left = 5
		face.offset_right = -5
		var icon := _texture(face, InteriorSkin.get_tex(category.icon), Vector2(24, 24))
		icon.modulate = Color(0.72, 0.64, 0.54, 0.8) if button.disabled else Color.WHITE
		var caption := _label(face, category.title, 15, InteriorSkin.COL_SEPIA if button.disabled else InteriorSkin.COL_INK)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if button.disabled:
			var reason := _label(face, category.reason, 11, InteriorSkin.COL_SEPIA)
			reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_tiles.append(button)
	_resize_tiles.call_deferred()
	_label(_detail, "船厂账簿", 22, InteriorSkin.COL_CRIMSON)
	var ship_models: Array = categories[0].items
	if not ship_models.is_empty():
		var illustration := _texture(_detail, ShipArt.register_plate(ship_models[0].model, true), Vector2(0, 134))
		illustration.name = "YardShipPlate"
		ShipArt.bind_plate(illustration,ship_models[0].model,true)
		illustration.tooltip_text = ship_models[0].name
	var ledger := _inset(_detail)
	_metric(ledger, "本港工业", str(_data.industry))
	_metric(ledger, "舰队船位", "%d / %d" % [_data.fleet_count, _data.fleet_limit])
	if not str(_data.get("notice", "")).is_empty():
		_note(_detail, _data.notice)


func _resize_tiles() -> void:
	if _tiles.is_empty() or _menu.size.x < 120:
		return
	var height := maxf(44, floorf((_menu.size.x - TILE_GAP) * 0.375))
	for button in _tiles:
		button.custom_minimum_size.y = height


func _open_category(id: String) -> void:
	_category_id = id
	_item_id = ""
	_service_id = ""
	_render()
	for section: Control in [_menu, _detail]:
		var host: Node = section.get_parent() if section == _detail else get_parent()
		if host != null and host.get_parent() is ScrollContainer:
			host.get_parent().set_deferred("scroll_vertical", 0)


func _render_submenu(category: Dictionary) -> void:
	var back := _button(_menu, "← 返回造船总菜单", 46)
	back.name = "BackToShipyardMenu"
	back.pressed.connect(_open_category.bind(""))
	_label(_menu, category.title, 17, InteriorSkin.COL_CRIMSON)
	if category.id=="build" and _data.has("regional_mode"):
		var mode:=int(_data.regional_mode)
		var toggle:=_button(_menu,Regional.MODES[mode]+"  ›",40)
		toggle.name="RegionalMode"
		toggle.tooltip_text="切换本存档的船型目录。图纸试航暂免商会及特产条件，保留工业、金价、工期与限购。"
		toggle.pressed.connect(func():_emit_action("regional_mode",{}))
		if mode>0 and _data.port_id==2:
			_note(_menu,"金角湾号 · 工业 950 · "+("已获引荐" if _data.horn_unlocked else "完成讨伐海盗委托"))
		if mode==2:_note(_menu,"试航 · 暂免商会和特产条件",InteriorSkin.COL_CRIMSON)
	var items: Array = category.items
	if items.is_empty():
		_note(_detail, category.reason)
		if not str(_data.get("notice", "")).is_empty():
			_note(_detail, _data.notice)
		return
	if category.id == "remodel":
		_render_refit_menu(items)
		return
	var selected := _find(items, _item_id)
	if selected.is_empty():
		selected = items[0]
		_item_id = selected.id
	for item: Dictionary in items:
		var text := str(item.name)
		if category.id == "repair":
			text += "\n" + str(item.status)
			text += " · %s" % item.reason if item.has("reason") else " · %d 金币" % int(item.price)
		elif item.has("price") and category.id != "build":
			text += "　%d 金币" % int(item.price)
		if item.has("status") and category.id != "repair":
			text += "　" + str(item.status)
		var button := _button(_menu, text, 44, item.id == selected.id)
		button.name = "Vessel_" + str(item.id)
		if category.id == "repair":
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			button.tooltip_text = text
		button.pressed.connect(_select_item.bind(str(item.id)))
	_render_details(category.id, selected)


func _select_item(id: String) -> void:
	_item_id = id
	_render()


func _render_refit_menu(vessels: Array) -> void:
	var options := _grid(_menu, 5)
	options.name = "RemodelCategories"
	var eligible: Array = []
	for service: Dictionary in vessels[0].services:
		var service_id := str(service.id)
		var choices := vessels.filter(func(vessel: Dictionary):
			var refit := _find(vessel.services, service_id)
			return not refit.is_empty() and str(refit.get("reason", "")).is_empty()
		)
		if service_id == "rig" and choices.is_empty():
			continue
		var button := _button(options, service.name, 44, service.id == _service_id)
		button.name = "Refit_" + str(service.get("service", service_id))
		button.disabled = choices.is_empty()
		if button.disabled:
			button.tooltip_text = str(service.get("reason", "没有适用船只"))
		button.pressed.connect(_select_refit.bind(service_id))
		if service.id == _service_id:
			eligible = choices
	if eligible.is_empty():
		_note(_detail, "请选择改造项目")
		return
	var selected := _find(eligible, _item_id)
	if selected.is_empty():
		_item_id = ""
	var selector := _choices(_menu, "选择要改造的船只", eligible, _item_id)
	selector.name = "RemodelVessel"
	if selected.is_empty():
		selector.select(-1)
		selector.text = "选择要改造的船只"
	selector.item_selected.connect(func(index: int): _select_item(str(eligible[index].id)))
	if selected.is_empty():
		_note(_detail, "请选择船只")
	else:
		_render_details("remodel", selected)


func _select_refit(id: String) -> void:
	if id != _service_id:
		_item_id = ""
	_service_id = id
	_render()


func _render_details(category: String, item: Dictionary) -> void:
	if category in ["build", "buy_used", "remodel", "repair", "ming_treasure"]:
		_render_hull(item)
	else:
		_label(_detail, item.name, 20, InteriorSkin.COL_CRIMSON)
	match category:
		"build":
			_metric(_detail, "工期", "%d 天" % item.days)
			var materials: Array = _data.materials
			if not materials.is_empty() and str(item.get("material", "")) != "ironclad":
				var material := _choices(_detail, "船材", materials, _data.material)
				material.item_selected.connect(func(index: int): _emit_action(str(materials[index].action), {}))
			if str(item.action).begins_with("fleet_yard_build_"):
				_name_input = _line_edit(_detail, "船名（可选）", "", 24)
				_number(_detail, "berths", "水手上限", item.minimum_crew, item.crew_max, item.crew_max)
				_number(_detail, "ports", "炮门", 0, item.gunports, item.gunports)
				var cargo := _button(_detail, "最大货舱", 40)
				cargo.pressed.connect(func():
					_amounts.berths.text = str(int(item.minimum_crew))
					_amounts.ports.text = "0"
					_refresh_quote()
				)
		"remodel": _render_refit_fields(item)
		"ming_treasure":
			_metric(_detail, "进度", str(item.status))
			_metric(_detail, "最低水手", str(item.minimum_crew))
			_note(_detail, str(item.progress))
		"sell":
			if item.has("successors") and not item.successors.is_empty():
				_option = _choices(_detail, "接任旗舰", item.successors, item.successors[0].id)
			if not str(item.get("warning", "")).is_empty():
				_note(_detail, item.warning, InteriorSkin.COL_CRIMSON)
		"invest":
			_metric(_detail, "当前工业", str(item.industry))
			_metric(_detail, "本月已投", "%d 金币" % item.pending)
			_metric(_detail, "可再投资", "%d 金币" % item.limit)
			_number(_detail, "amount", "金币", 1, item.limit, mini(1000, item.limit), 100)
	if category == "buy_used":
		_name_input = _line_edit(_detail, "船名（可选）", "", 24)
	_estimate = _note(_detail, "")
	_estimate.name = "ShipyardQuote"
	_confirm = _button(_detail, str(item.get("confirm", "确认改造")), 48)
	_confirm.name = "ShipyardConfirm"
	_confirm.theme_type_variation = "CrimsonButton"
	_confirm.pressed.connect(func():
		if not _confirm.disabled:
			_emit_action(_action_id, _payload)
	)
	_refresh_quote()
	if not str(_data.get("notice", "")).is_empty():
		_note(_detail, _data.notice)


func _render_hull(item: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_inset(_detail).add_child(row)
	var art := ShipArt.register_plate(str(item.get("model", "")), true)
	if art != null:
		ShipArt.bind_plate(_texture(row, art, Vector2(64, 48)),str(item.get("model","")),true)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(identity)
	var name_label := _note(identity, item.name, InteriorSkin.COL_CRIMSON, 17)
	if item.has("ship_note"):_note(identity,item.ship_note,InteriorSkin.COL_SEPIA,13)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var grid := _grid(_detail, 8)
	_metric(grid, "耐久", "%d / %d" % [item.hull, item.hull_max])
	_metric(grid, "载重", str(int(item.get("capacity", int(item.hold) + int(item.crew_max) + int(item.gunports)))))
	_metric(grid, "推进", str(int(item.propulsion)))
	_metric(grid, "转向", str(int(item.rudder)))
	_metric(grid, "货舱", str(int(item.hold)))
	_metric(grid, "炮门", str(int(item.gunports)))


func _render_refit_fields(item: Dictionary) -> void:
	var service := _find(item.services, _service_id)
	_label(_detail, service.name, 16, InteriorSkin.COL_CRIMSON)
	if not str(service.get("reason", "")).is_empty():
		return
	match _service_id:
		"layout":
			_number(_detail, "first", "水手", maxi(item.minimum_crew, item.crew), maxi(item.maximum_crew, item.crew_max), item.crew_max)
			_number(_detail, "second", "炮门", 0, maxi(item.maximum_gunports, item.gunports), item.gunports)
		"guns":
			_option = _choices(_detail, "炮种", service.options, service.current)
			_number(_detail, "first", "炮数", 0, item.gunports, maxi(1, item.guns))
		"figurehead", "rig":
			_option = _choices(_detail, "式样", service.options, service.current)
		"rename":
			_name_input = _line_edit(_detail, "新船名", item.name, 24)


func _refresh_quote() -> void:
	if not is_instance_valid(_confirm):
		return
	var category := _find(_data.categories, _category_id)
	var item := _find(category.items, _item_id)
	var reason := str(item.get("reason", ""))
	var price := int(item.get("price", 0))
	var description := ""
	_action_id = str(item.get("action", ""))
	_payload = {}
	var option: Dictionary = {} if _option == null or _option.selected < 0 else _option.get_selected_metadata()
	var name_input := _name_input.text.strip_edges() if _name_input != null else ""
	match _category_id:
		"build":
			if _action_id.begins_with("fleet_yard_build_"):
				var berths := _amount("berths")
				var ports := _amount("ports")
				var hold := Regional.hold(item.model,item.capacity,berths,ports)
				_payload.design = {"crew":berths, "gunports":ports, "name":name_input}
				description = "水手上限 %d · 炮门 %d · 货舱 %d" % [berths, ports, hold]
				if berths < item.minimum_crew or berths > item.crew_max or ports < 0 or ports > item.gunports or hold < 0:
					reason = "水手上限 %d–%d，炮门 0–%d" % [item.minimum_crew, item.crew_max, item.gunports]
		"buy_used": _payload.ship_name = name_input
		"repair": _payload = {"vessel_id": item.id, "service": "repair"}
		"sell":
			_payload = {"vessel_id": item.id, "successor_id": option.get("id", "")}
			description = "预计收入 %d 金币" % price
		"invest":
			price = _amount("amount")
			_payload.amount = price
			if price < 1 or price > int(item.limit):
				reason = "请输入有效的投资金额"
		"remodel":
			var service := _find(item.services, _service_id)
			_action_id = "fleet_yard_service"
			price = int(service.get("price", 0))
			reason = str(service.get("reason", ""))
			var first := _amount("first")
			var second := _amount("second")
			var detail := str(option.get("id", ""))
			if reason.is_empty():
				match _service_id:
					"layout":
						var hold := Regional.hold(item.model,service.volume,first,second)
						description = "新货舱 %d · 已占 %d" % [maxi(0, hold), item.occupied]
						if (first < maxi(item.minimum_crew, item.crew) or first > int(item.maximum_crew)
								or second < 0 or second > int(item.maximum_gunports) or hold < int(item.occupied)):
							reason = "配比需容纳在船水手与货物"
						elif first == int(item.crew_max) and second == int(item.gunports) and hold == int(item.hold):
							reason = "请选择新配比"
					"guns":
						price = maxi(0, first) * int(option.price)
						description = "射程 %d · 威力 %d" % [option.range, option.power]
						if first < 0 or first > int(item.gunports):
							reason = "炮数不得超过炮门数"
						elif first == int(item.guns) and (first == 0 or detail == str(service.current)):
							reason = "已是当前武装"
					"figurehead", "rig":
						price = int(option.price)
						first = int(option.id) if _service_id == "figurehead" else 0
						description = str(option.get("note", ""))
						if option.id == service.current:
							reason = "已是当前式样"
					"rename":
						detail = name_input
						if detail.is_empty() or detail == item.name:
							reason = "请输入不同的船名"
			_payload = {"vessel_id": item.id, "service": service.get("service", _service_id), "first": first,
				"second": second, "detail": detail}
	if _category_id != "sell" and reason.is_empty() and price > int(_data.balance):
		reason = "现款不足"
	var available := int(_data.balance)
	var selling := _category_id == "sell"
	_due.visible = price > 0
	_due.text = ("卖价 " if selling else "费用 ") + str(price)
	if not selling and available >= price:
		_due.text += "　余 %d" % (available - price)
	var estimate := "费用 %d 金币" % price
	if _category_id == "sell":
		estimate = description
	elif _category_id == "repair" and not item.has("action"):
		estimate = item.status
	elif not description.is_empty():
		estimate = description + "\n" + estimate
	if is_instance_valid(totals) and _due.visible:
		if selling: estimate = ""
		else: estimate = estimate.trim_suffix("费用 %d 金币" % price).strip_edges()
	_estimate.text = (estimate + "\n" + reason).strip_edges()
	_estimate.visible = not _estimate.text.is_empty()
	_confirm.disabled = not reason.is_empty() or _action_id.is_empty()


func _emit_action(id: String, data: Dictionary) -> void:
	var payload := data.duplicate()
	payload.port_id = _data.port_id
	action_requested.emit(id, payload)


func _amount(key: String) -> int:
	var field := _amounts.get(key) as LineEdit
	return 0 if field == null else (field.text.to_int() if field.text.is_valid_int() else -1)


func _number(parent: Control, key: String, caption: String, lower: int, upper: int, value: int, step := 1) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var label := _label(row, caption, 13, InteriorSkin.COL_SEPIA)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var field := _line_edit(row, caption, str(value), 6)
	field.name = "ShipyardAmount_" + key
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_amounts[key] = field
	for delta in [-step, step]:
		var button := _button(row, "−" if delta < 0 else "+", 44)
		button.name = "ShipyardAmount_%s_%s" % [key, "Less" if delta < 0 else "More"]
		button.custom_minimum_size.x = 44
		button.size_flags_horizontal = Control.SIZE_FILL
		button.tooltip_text = "%s %+d" % [caption, delta]
		button.pressed.connect(func():
			field.text = str(clampi(_amount(key) + delta, lower, upper))
			_refresh_quote()
		)
	row.move_child(field, 2)


func _line_edit(parent: Control, hint: String, value: String, max_length: int) -> LineEdit:
	var field := LineEdit.new()
	field.custom_minimum_size = Vector2(42, 44)
	field.expand_to_text_length = false
	field.max_length = max_length
	field.placeholder_text = hint
	field.text = value
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.text_changed.connect(func(_text: String): _refresh_quote())
	parent.add_child(field)
	return field


func _choices(parent: Control, caption: String, choices: Array, current: Variant) -> OptionButton:
	var option := OptionButton.new()
	option.custom_minimum_size.y = 44
	option.fit_to_longest_item = false
	option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	option.tooltip_text = caption
	option.get_popup().add_theme_constant_override("v_separation", 24)
	for choice: Dictionary in choices:
		option.add_item(choice.name)
		var index := option.item_count - 1
		option.set_item_metadata(index, choice)
		if choice.id == current:
			option.select(index)
	option.item_selected.connect(func(_index: int): _refresh_quote())
	parent.add_child(option)
	return option


func _button(parent: Control, caption: String, height: int, selected := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.tooltip_text = caption
	button.custom_minimum_size.y = height
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if parent == _menu:
		preload("res://fonts/md_type.gd").apply(button)
		preload("res://interior_ui/scripts/md_parchment.gd").choice(button)
		if selected: button.add_theme_color_override("font_color", InteriorSkin.COL_CRIMSON)
	else:
		button.add_theme_font_size_override("font_size", 14)
		if selected: button.theme_type_variation = "ActiveParchmentButton"
	parent.add_child(button)
	return button


func _label(parent: Control, caption: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _note(parent: Control, caption: String, color := InteriorSkin.COL_SEPIA, font_size := 13) -> Label:
	var label := _label(parent, caption, font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _metric(parent: Control, caption: String, value: String) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	if caption in METRICS:
		var icon := Tiles.icon(METRICS[caption])
		icon.accessibility_name = caption
		icon.tooltip_text = caption
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(icon)
	else:
		_label(row, caption, 12, InteriorSkin.COL_SEPIA).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var quantity := _label(row, value, 14, InteriorSkin.COL_INK)
	if value.replace(" / ", "").is_valid_int():
		preload("res://fonts/md_digits.gd").readout(quantity, 12 if value.length() <= 7 else 8)


func _inset(parent: Control) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "InsetPanel"
	parent.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	panel.add_child(body)
	return body


func _grid(parent: Control, gap: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", gap)
	grid.add_theme_constant_override("v_separation", gap)
	parent.add_child(grid)
	return grid


func _texture(parent: Control, texture: Texture2D, minimum: Vector2) -> TextureRect:
	var view := TextureRect.new()
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.texture = texture
	if texture and texture.get_size() == Vector2(64,48): view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view.custom_minimum_size = minimum
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	parent.add_child(view)
	return view
