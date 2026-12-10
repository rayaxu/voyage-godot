extends Window

const FleetYard := preload("res://fleet_shipyard.gd")
const Opening := preload("res://joao_opening.gd")
const SERVICES := {"repair": "修理船体", "arm": "更换炮组", "layout": "改造舱位", "figure": "安装船首像", "rename": "更改船名"}

signal completed(receipt: String)

var game: Opening
var _crew_mode := false
var _ships: Array[Dictionary] = []
var _ship := OptionButton.new()
var _service := OptionButton.new()
var _choice := OptionButton.new()
var _first := SpinBox.new()
var _second := SpinBox.new()
var _first_label := Label.new()
var _second_label := Label.new()
var _summary := Label.new()
var _estimate := Label.new()
var _name := LineEdit.new()
var _commit := Button.new()
var _officer := OptionButton.new()
var _post := OptionButton.new()
var _assign := Button.new()


func open(model: Opening, crew: bool, host: VBoxContainer = null) -> void:
	game = model
	_crew_mode = crew
	title = "船上分工" if crew else "造船厂 · 船只改装"
	size = Vector2i(440, 380)
	exclusive = true
	close_requested.connect(queue_free)
	var body := VBoxContainer.new()
	if host == null:
		body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 16)
		add_child(body)
	else:
		host.add_child(body)
		host.tree_exiting.connect(queue_free)
		for select: OptionButton in [_ship, _service, _choice, _officer, _post]:
			select.fit_to_longest_item = false
			select.clip_text = true
			select.custom_minimum_size.y = 40
		_commit.theme_type_variation = "CrimsonButton"
		_commit.custom_minimum_size.y = 40
	for control: Control in [_ship, _summary, _service, _choice, _first_label, _first,
			_second_label, _second, _name, _estimate, _commit, _post, _officer, _assign]:
		body.add_child(control)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_estimate.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.max_length = 24
	_name.placeholder_text = "输入新船名"
	_name.text_changed.connect(func(_text: String): _refresh())
	_commit.text = "登记分工" if crew else "确认付款"
	_assign.text = "任命"
	for key: String in SERVICES:
		_service.add_item(SERVICES[key])
		_service.set_item_metadata(_service.item_count - 1, key)
	_service.visible = not crew
	_post.visible = crew
	_officer.visible = crew
	_assign.visible = crew
	_ship.item_selected.connect(func(_index: int): _configure())
	_service.item_selected.connect(func(_index: int): _configure())
	_choice.item_selected.connect(func(_index: int): _refresh())
	_first.value_changed.connect(func(_value: float): _refresh())
	_second.value_changed.connect(func(_value: float): _refresh())
	_post.item_selected.connect(func(_index: int): _select_officer())
	_commit.pressed.connect(_confirm)
	_assign.pressed.connect(_appoint)
	_ships = game.fleet_yard_roster()
	for vessel: Dictionary in _ships:
		_ship.add_item(vessel.name)
	if _ships.is_empty():
		queue_free()
		return
	_configure()
	if host == null:
		popup_centered()


func _spin(box: SpinBox, label: Label, caption: String, minimum: int, maximum: int, value: int) -> void:
	box.visible = not caption.is_empty()
	label.visible = box.visible
	label.text = caption
	box.min_value = minimum
	box.max_value = maxi(minimum, maximum)
	box.set_value_no_signal(value)


func _configure() -> void:
	var vessel: Dictionary = _ships[_ship.selected]
	_summary.text = "%s · 船体 %d/%d · 船员 %d/%d · 炮 %d/%d · 弹药 %d · 货舱 %d/%d" % [
		vessel.name, vessel.hull, vessel.hull_max, vessel.crew, vessel.crew_max,
		vessel.guns, vessel.gunports, vessel.ammo, vessel.occupied, vessel.hold]
	_summary.text += "\n转向 %d　推进 %d" % [vessel.rudder,vessel.propulsion]
	if vessel.guns > 0:
		_summary.text += "\n炮组　" + str(FleetYard.CANNONS[vessel.gun_kind].name)
	if vessel.figure >= 0:
		_summary.text += "　船首像　" + FleetYard.FIGUREHEADS[vessel.figure]
	_choice.clear()
	_name.hide()
	if _crew_mode:
		_choice.hide()
		var watch := game.crew_watch(vessel.id)
		_spin(_first, _first_label, "航行（%）", 0, 100, watch[0])
		_spin(_second, _second_label, "瞭望（%）", 0, 100, watch[1])
		_post.clear()
		var roles := ["vice", "navigator", "accountant"] if vessel.id == "flagship" else ["captain"]
		for role: String in roles:
			_post.add_item(FleetYard.POSTS[role])
			_post.set_item_metadata(_post.item_count - 1, role)
		_post.select(0)
		_officer.clear()
		_officer.add_item("空缺")
		_officer.set_item_metadata(0, "")
		for member: Dictionary in game.fleet_officers():
			_officer.add_item(member.name)
			_officer.set_item_metadata(_officer.item_count - 1, member.id)
		_select_officer()
	else:
		var service: String = _service.get_selected_metadata()
		_spin(_first, _first_label, "", 0, 0, 0)
		_spin(_second, _second_label, "", 0, 0, 0)
		match service:
			"arm":
				for id: String in FleetYard.CANNONS:
					var cannon: Dictionary = FleetYard.CANNONS[id]
					_choice.add_item("%s · 每门 %d 金币" % [cannon.name, cannon.price])
					_choice.set_item_metadata(_choice.item_count - 1, id)
					if vessel.gun_kind == id: _choice.select(_choice.item_count - 1)
				_spin(_first, _first_label, "安装门数", 0, vessel.gunports, vessel.guns)
			"layout":
				_spin(_first, _first_label, "水手床位", vessel.minimum_crew, vessel.maximum_crew, vessel.crew_max)
				_spin(_second, _second_label, "火炮位置", 0, vessel.maximum_gunports, vessel.gunports)
			"figure":
				for index in FleetYard.FIGUREHEADS.size():
					_choice.add_item("%s · %d 金币" % [FleetYard.FIGUREHEADS[index], FleetYard.figurehead_price(index)])
			"rename":
				_name.text = vessel.name
				_name.show()
		_choice.visible = not _choice.item_count == 0
	_refresh()


func _select_officer() -> void:
	var current := game.crew_officer(_ships[_ship.selected].id, str(_post.get_selected_metadata()))
	_officer.select(0)
	for index in _officer.item_count:
		if _officer.get_item_metadata(index) == current:
			_officer.select(index)
			break


func _quote() -> Dictionary:
	var service: String = _service.get_selected_metadata()
	var first := _choice.selected if service == "figure" else int(_first.value)
	var detail := _service_detail(service)
	return game.fleet_yard_quote(_ships[_ship.selected].id, service, first, int(_second.value), detail)


func _service_detail(service: String) -> String:
	if service == "rename":
		return _name.text
	if service == "arm" and _choice.selected >= 0:
		return str(_choice.get_selected_metadata())
	return ""


func _refresh() -> void:
	if _ships.is_empty():
		return
	if _crew_mode:
		var deck := 100 - int(_first.value) - int(_second.value)
		_estimate.text = "甲板 %d%%" % deck if deck >= 0 else "航行和瞭望合计不能超过 100%。"
		_commit.disabled = deck < 0
		return
	var quote := _quote()
	_commit.disabled = quote.is_empty() or int(quote.price) > game.balance
	if quote.is_empty():
		_estimate.text = "该配置无法执行。"
		return
	_estimate.text = "应付 %d 金币" % quote.price
	if quote.has("layout"):
		_estimate.text += " · 货舱 %d" % quote.layout.hold
		var lost_crew := maxi(0, int(quote.ship.crew) - int(quote.layout.crew))
		var lost_guns := maxi(0, int(quote.ship.guns) - int(quote.layout.gunports))
		if lost_crew > 0:
			_estimate.text += "\n将遣散 %d 名水手。" % lost_crew
		if lost_guns > 0:
			_estimate.text += "\n将移除 %d 门火炮。" % lost_guns


func _confirm() -> void:
	var id: String = _ships[_ship.selected].id
	var ok: bool
	if _crew_mode:
		ok = game.set_crew_watch(id, int(_first.value), int(_second.value))
	else:
		var service: String = _service.get_selected_metadata()
		var first := _choice.selected if service == "figure" else int(_first.value)
		var detail := _service_detail(service)
		ok = game.fleet_yard_service(id, service, first, int(_second.value), detail)
	if ok:
		completed.emit("已登记分工。" if _crew_mode else "改装已完成。")
		queue_free()


func _appoint() -> void:
	if game.assign_crew_officer(_ships[_ship.selected].id, str(_post.get_selected_metadata()), str(_officer.get_selected_metadata())):
		completed.emit("职务已更新。")
		queue_free()
