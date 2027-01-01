extends VBoxContainer
## One draft for the town and sea menus. Only the final button changes the crew.
var host
var fleet: Array[Dictionary]
var origin: int
var destination: int
var amount := 1
var limit := 0
var labels: Array[Button] = []
var preview: Label
var status: Label
var apply: Button
var maximum: Button
var typed := ""
var settled := false


func setup(view, back: Callable, source: int, target: int) -> void:
	host = view
	fleet = host.game.fleet_yard_roster()
	host._popup_back = back
	add_theme_constant_override("separation", 7)
	if fleet.size() < 2:
		host._ledger_text(self, "至少需要两艘船才能调配水手。", 17)
		host._ledger_back(self, back)
		return
	origin = clampi(source, 0, fleet.size() - 1)
	destination = clampi(target, 0, fleet.size() - 1)
	if origin == destination:
		destination = (origin + 1) % fleet.size()
	_field("调出", "SailorSource")
	_field("调入", "SailorTarget")
	_field("人数", "SailorCount")
	preview = host._ledger_text(self, "", 17)
	preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status = host._ledger_text(self, "", 15)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var actions := HBoxContainer.new()
	add_child(actions)
	maximum = host._menu_button(actions, "最多", _max_amount)
	apply = host._menu_button(actions, "确认调配", _commit, 40, true)
	apply.name = "ConfirmSailors"
	var cancel: Button = host._menu_button(actions, "返回", back)
	for action in [maximum, apply, cancel]:
		action.size_flags_horizontal = SIZE_EXPAND_FILL
	_refresh()
	labels[0].grab_focus()


func _field(title: String, key: String) -> void:
	var row := HBoxContainer.new()
	add_child(row)
	var caption: Label = host._ledger_text(row, title, 16)
	caption.size_flags_horizontal = SIZE_SHRINK_BEGIN
	caption.custom_minimum_size.x = 48
	var index := labels.size()
	for delta in [-1, 0, 1]:
		if delta == 0:
			var field: Button = host._menu_button(row, "", _next.bind(index))
			field.name = key
			if host.md_ui.enabled:
				var ink:=preload("res://ledger_cues.gd")
				field.draw.connect(ink._action.bind(field,false))
			field.size_flags_horizontal = SIZE_EXPAND_FILL
			field.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			field.set_meta("sailor_step", _step.bind(index))
			field.gui_input.connect(_key.bind(index))
			field.focus_exited.connect(func(): typed = "")
			labels.append(field)
		else:
			var text := ("−" if delta < 0 else "+") if index == 2 else ("◀" if delta < 0 else "▶")
			var arrow: Button = host._menu_button(row, text, _step.bind(delta, index))
			arrow.custom_minimum_size.x = 50
			arrow.focus_mode = FOCUS_NONE


func _next(index: int) -> void:
	if index < 2: labels[index + 1].grab_focus()
	elif not apply.disabled: apply.grab_focus()


func _key(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and index == 2:
		if event.pressed:
			typed = ""
			labels[2].grab_focus()
		accept_event()
		return
	if not event is InputEventKey or not event.pressed: return
	if event.keycode in [KEY_LEFT, KEY_RIGHT]:
		_step(-1 if event.keycode == KEY_LEFT else 1, index)
	elif index == 2 and limit > 0 and (event.keycode == KEY_BACKSPACE or event.unicode in range(48, 58)):
		if event.keycode == KEY_BACKSPACE: typed = typed.left(-1)
		else: typed = str(mini(limit, (typed + char(event.unicode)).to_int()))
		settled = false
		amount = maxi(1, typed.to_int())
		_refresh()
	else: return
	accept_event()


func _step(delta: int, index: int) -> void:
	typed = ""
	settled = false
	if index == 2:
		if limit == 0: return
		amount = limit if amount <= 1 and delta < 0 else clampi(amount + delta, 1, limit)
	else:
		# If the selected ship is already in the other slot, reverse the route.
		var old := origin if index == 0 else destination
		var next := posmod(old + delta, fleet.size())
		if index == 0:
			if next == destination: destination = old
			origin = next
		else:
			if next == origin: origin = old
			destination = next
		amount = 1
	_refresh()
	labels[index].grab_focus()
	host.music.menu_chime("ui_cursor")


func _max_amount() -> void:
	settled = false
	typed = ""
	amount = limit
	_refresh()
	labels[2].grab_focus()


func _refresh(receipt := "") -> void:
	var a := fleet[origin]
	var b := fleet[destination]
	limit = host.game.sailor_transfer_limit(origin, destination)
	amount = clampi(amount, 1, limit) if limit > 0 and not settled else 0
	for i in 2:
		var ship := a if i == 0 else b
		var slot := origin if i == 0 else destination
		labels[i].text = "%d　%s　%d / %d 人" % [slot + 1, ship.name, ship.crew, ship.crew_max]
		labels[i].tooltip_text = labels[i].text
	labels[2].text = "%d 人　（最多 %d 人）" % [amount, limit]
	preview.text = "调配后　调出船 %d 人　　调入船 %d 人" % [a.crew - amount, b.crew + amount]
	if amount == 0: preview.text = "全队水手共 %d 人" % host.game._fleet_crew_count()
	apply.disabled = amount == 0
	maximum.disabled = limit == 0
	if not receipt.is_empty():
		status.text = receipt
	elif b.crew >= b.crew_max: status.text = "调入船已满员，请换一艘船。"
	elif a.crew <= 0: status.text = "调出船没有水手。"
	elif limit == 0: status.text = "旗舰和航行中的船只须留一名水手。"
	elif (a.crew - amount) * int(host.game.crew_watch(a.id)[0]) < 100:
		status.text = "调出船将无人值航，请重新分工或补足水手。"
	else: status.text = ""
	status.visible=not status.text.is_empty()
	labels[2].tooltip_text="左右调整人数，也可直接输入数字。"


func _commit() -> void:
	if not is_visible_in_tree() or apply.disabled: return
	var current: Array[Dictionary] = host.game.fleet_yard_roster()
	if current != fleet or amount <= 0 or amount > host.game.sailor_transfer_limit(origin, destination):
		host._back_from_port_popup()
		host._message("船况有变，请重新调配。")
		return
	var count := amount
	if host.game.is_at_sea():
		var result: Dictionary = host._runtime_bridge.execute_sea_command(host.game, "transfer",
			{"from_idx": origin, "to_idx": destination, "crew": count}, host.sea)
		if not result.ok:
			status.show()
			status.text = result.message
			return
		host._refresh_sailing_status()
	elif not host.game.transfer_town_sailors(origin, destination, count):
		status.show()
		status.text = "当前无法调配水手。"
		return
	fleet = host.game.fleet_yard_roster()
	typed = ""
	settled = true
	var receipt := "已从 %d 号船调往 %d 号船，共 %d 人。" % [origin + 1, destination + 1, count]
	if not host._autosave(): receipt = "调配已生效，自动存档失败，请手动保存。"
	_refresh(receipt)
	labels[0].grab_focus()
