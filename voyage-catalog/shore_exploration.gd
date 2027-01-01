extends PanelContainer

const Flag := preload("res://md_camp_flag.gd")
const Paper := preload("res://interior_ui/scripts/md_parchment.gd")
const Type := preload("res://fonts/md_type.gd")
const Report := preload("res://md_sea_report.gd")
const Terrain = preload("res://lisbon_terrain.gd")
const VoyageMusic := preload("res://voyage_music.gd")
const Charts = preload("res://treasure_charts.gd")
const DIRECTIONS := {"北":Vector2i.UP,"东北":Vector2i(1,-1),"东":Vector2i.RIGHT,"东南":Vector2i(1,1),
	"南":Vector2i.DOWN,"西南":Vector2i(-1,1),"西":Vector2i.LEFT,"西北":Vector2i(-1,-1)}
const REPAIR_PARTS := {"hull":"船体", "rudder":"转向", "propulsion":"推进"}
signal closed
signal searched
signal waited(ticks: int)
var game
var ship := Vector2i.ZERO
var selection := Vector2i(-1,-1)
var contents: VBoxContainer
var _wait_elapsed := 0.0
var _waiting := false
var _wait_clock: Label

var controller := false
var _aiming := false
var _choice := false
var _bearing := 0
var _village := -1
var _host
var _flag_frame := 0
var _flag_ticks := 0.0
var _at_site := false
var _flag: Control
var _landing_button: Button
var _return_to: Callable


func _classic() -> bool:
	return controller and is_instance_valid(_host)


func open(model, position: Vector2, pad_mode := false, view = null) -> void:
	_host = view
	controller = pad_mode
	game = model
	ship = Vector2i(position.floor())
	contents = VBoxContainer.new()
	add_child(contents)
	if controller:
		set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		grow_horizontal = Control.GROW_DIRECTION_BEGIN
		grow_vertical = Control.GROW_DIRECTION_BOTH
		offset_right = -20
		offset_left = -20
	else:
		set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	if game.camp_cell != game.NO_CAMP:
		selection = game.camp_cell
		if _classic(): _show_flag()
		site_menu()
	elif controller:
		_bearing = get_parent().landing_bearing
		aim()
	else:
		menu()

func _clear() -> void:
	_aiming = false
	_choice = false
	_return_to = Callable()
	_at_site = false
	_set_paper()
	if is_instance_valid(_flag) and not _classic(): _flag.hide()
	for node in contents.get_children():
		contents.remove_child(node)
		node.queue_free()

func _button(text: String, command: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 38
	if _classic() and not _aiming:
		Paper.choice(button)
		Type.apply(button)
		button.custom_minimum_size.x = 136
	if is_instance_valid(_host):
		_host.music.bind_choice(button, command.get_method() in [&"site_menu", &"_close_cursor"] and text.begins_with("返回"))
	contents.add_child(button)
	button.pressed.connect(command)
	if controller:
		var current := get_viewport().gui_get_focus_owner()
		if current == null or not is_ancestor_of(current): button.grab_focus()

func _caption(text: String) -> Label:
	var label := Label.new()
	label.text = text
	if _classic():
		label.add_theme_color_override("font_color", Paper.INK)
		Type.apply(label)
	contents.add_child(label)
	return label

func _set_paper() -> void:
	if not _classic(): return
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = -20
	offset_right = -20
	offset_top = -18
	offset_bottom = -18
	add_theme_stylebox_override("panel", Paper.inset(22, 20))
	contents.add_theme_constant_override("separation", 4)


func _question(text: String, yes: String, confirm: Callable, no: String, decline: Callable, delay := 12) -> void:
	_choice = true
	_return_to = decline
	if not _classic():
		_caption(text)
		_button(yes, confirm)
		_button(no, decline)
		return
	# In the MD version the red flag remains on the chart while the
	# officer and the two hands occupy the bottom of the screen.
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	Report.pin_bottom(self)
	_host.md_ui.binary(contents, yes, confirm, no, decline, false, delay)
	Report.officer(_host, contents, text)


func _show_flag() -> void:
	if not is_instance_valid(_flag):
		_flag = Control.new()
		_flag.name = "LandingFlag"
		_flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_flag.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_flag.draw.connect(_draw_flag)
		add_child(_flag)
		move_child(_flag, 0)
	_flag.show()
	_flag.queue_redraw()
	set_notify_transform(true)


func _flag_pole() -> Vector2:
	var sea = get_parent()
	var chart: Rect2 = sea._map_rect()
	var cell := Vector2(selection) + Vector2(0.5,0.5)
	return sea._project_chart_position(cell, chart, sea._visible_chart()).round()


func _draw_flag() -> void:
	# Align the foot of the pole with the selected landing cell.
	var corner := (_flag_pole() - position - _flag.position - Vector2(6,30)).round()
	_flag.draw_texture_rect(
		Flag.texture(_flag_frame), Rect2(corner, Vector2(32,32)), false)


func _input(event: InputEvent) -> void:
	if not _classic() or is_instance_valid(_host._port_popup) or _choice: return
	if not event.is_pressed(): return
	var vp := get_viewport()
	if event is InputEventKey:
		var key: Key = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
		if _aiming and key in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			if key in [KEY_LEFT, KEY_RIGHT]: turn_cursor(Vector2.LEFT if key == KEY_LEFT else Vector2.RIGHT)
			vp.set_input_as_handled()
		elif key in [KEY_ESCAPE, KEY_B] and not event.echo:
			if back(): vp.set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if back(): vp.set_input_as_handled()


func _process(delta: float) -> void:
	if not is_instance_valid(_flag) or not _flag.visible: return
	_flag_ticks = fmod(_flag_ticks + delta * VoyageMusic.NTSC_HZ, 8.0)
	var frame := int(_flag_ticks / 4.0)
	if frame != _flag_frame:
		_flag_frame = frame
		_flag.queue_redraw()


func aim() -> void:
	_clear()
	_aiming = true
	_button("", _choose_shore)
	_landing_button = contents.get_child(0)
	if _classic():
		set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		grow_horizontal = Control.GROW_DIRECTION_END
		grow_vertical = Control.GROW_DIRECTION_END
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		_landing_button.custom_minimum_size = Vector2(44,44)
		_landing_button.clip_text = true
		_landing_button.add_theme_font_size_override("font_size", 1)
		_landing_button.set_meta(&"own_focus_style", true)
		for state in ["normal","hover","focus","pressed","hover_pressed"]:
			_landing_button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	_show_flag()
	turn_cursor(Vector2.ZERO)
	_return_to = _close_cursor


func turn_cursor(axis: Vector2) -> bool:
	if _choice:
		if _classic(): return true
		# The MD yes/no choices run horizontally and ignore up/down.
		if axis.x != 0:
			var current := get_viewport().gui_get_focus_owner()
			contents.get_child(2 if current == contents.get_child(1) else 1).grab_focus()
		return true
	if not _aiming: return false
	if axis.x != 0 and is_instance_valid(_host): _host.music.menu_chime("ui_cursor")
	_bearing = posmod(_bearing + int(axis.x), DIRECTIONS.size())
	get_parent().landing_bearing = _bearing
	var direction: Vector2i = DIRECTIONS.values()[_bearing]
	selection = ship + Vector2i(game.NATIVE_LANDING_CURSORS[direction])
	selection.x = posmod(selection.x,Terrain.WORLD.x)
	_village = -1
	for site: Dictionary in game.discoveries.village_records():
		if not game.discoveries.has_sighted(int(site.id)) or game.discoveries.site_locked(site): continue
		var survey_cell := Vector2i(site.x, site.y)
		var offset := survey_cell - ship
		offset.x = posmod(offset.x + 1080, Terrain.WORLD.x) - 1080
		var expedition_approach: bool = site.get("expedition_village", false) and offset.abs().x <= 2 \
			and offset.abs().y <= 2 and offset.sign() == direction
		if expedition_approach or (posmod(selection.x - int(site.x), Terrain.WORLD.x) < 2 and selection.y - int(site.y) in [0,1]):
			_village = int(site.id)
			if expedition_approach: selection = survey_cell
			break
	var sounded := false
	if _village < 0:
		var target: Vector2i = game.shore_target(ship, direction)
		sounded = target == Vector2i(posmod(ship.x + direction.x * 3, Terrain.WORLD.x), ship.y + direction.y * 3) \
			and game.Outfitter.Expedition.LEAD_LINE in game.inventory
		if sounded or target in game._active_treasure_sites(): selection = target
	var action := ("测深后上陆" if sounded else "上陆") + "　◀ %s ▶" % DIRECTIONS.keys()[_bearing]
	if _classic():
		_landing_button.tooltip_text = action
		_landing_button.accessibility_name = action
		position = _flag_pole() - Vector2(12,36)
	else:
		_landing_button.text = action
	_flag.queue_redraw()
	return true


func _choose_shore() -> void:
	_clear()
	if _village < 0 and not game.shore_landing_allowed(ship, selection):
		_caption("提督，这里无法上陆。")
		_button("继续", _close_cursor)
		_return_to = _close_cursor
		return
	_question("要到村落上陆吗？" if _village >= 0 else "要上陆吗？",
		"上陆", _visit if _village >= 0 else land.bind(selection), "取消", _close_cursor if _classic() else aim)


func _visit() -> void:
	var helm = get_parent()
	var site := _village
	closed.emit()
	# The JP controller resumes the previous heading when leaving a village.
	# Clear held inputs, but retain the sailing order during the visit.
	helm._release_helm(controller)
	helm._cancel_destination()
	helm.village_landing.emit(site)


func _close_cursor() -> void:
	closed.emit()


func back() -> bool:
	if not controller: return false
	if _classic() and _at_site: return true
	if _classic() and not _waiting: _host.music.menu_chime("ui_cancel")
	if _waiting:
		# The voyage log remains accessible during a camp wait.
		var parent := get_parent()
		while parent != null and not parent.has_method("_open_command_overlay"):
			parent = parent.get_parent()
		if parent != null: parent.md_ui.commands(false, "", true)
	elif _return_to.is_valid():
		_return_to.call()
	elif game.camp_cell != game.NO_CAMP:
		site_menu()
	else:
		closed.emit()
	return true


func _confirm_depart() -> void:
	_clear()
	_question("要出航吗？", "出航", depart, "取消", site_menu, 11)


func storm_over(ended := true) -> void:
	if not _waiting: return
	_waiting = false
	_clear()
	var notice := "提督，总算熬过这场风暴了。" if ended else "提督，风暴来了！幸好我们已经上岸了。"
	if _classic():
		if ended:
			get_parent().hold_storm_chart = true
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		Report.pin_bottom(self)
		var strip := Report.officer(_host, contents, notice)
		Report.advance(_host, strip, start_wait)
	else:
		_caption(notice)
		_button("继续", start_wait)
	_return_to = start_wait


func menu() -> void:
	_clear()
	_add_maps()
	_button("选择上岸地点", shore)
	_button("返回船上", func(): closed.emit())

func show_map(chart: String) -> void:
	var site: Vector2i = game.treasure_chart_site(chart)
	if site.x < 0 or chart not in game.inventory: return
	_clear()
	_caption(chart)
	contents.add_child(Charts.picture(site))
	_button("收起藏宝图", _back_from_map)

func _add_maps() -> void:
	var maps := Charts.held(game.inventory)
	if not maps.is_empty(): contents.add_child(Charts.selector(maps,show_map))

func _back_from_map() -> void:
	if game.camp_cell != game.NO_CAMP: site_menu()
	else: menu()

func shore() -> void:
	_clear()
	_caption("选择靠岸的方位")
	var found := false
	var row := HBoxContainer.new()
	contents.add_child(row)
	for heading: String in DIRECTIONS:
		var target: Vector2i = game.shore_target(ship,DIRECTIONS[heading])
		if target.y < 0 or target.y >= Terrain.WORLD.y: continue
		target.x = posmod(target.x,Terrain.WORLD.x)
		if not game.shore_landing_allowed(ship,target): continue
		var button := Button.new()
		button.text = heading
		button.custom_minimum_size = Vector2(50,42)
		row.add_child(button)
		button.pressed.connect(land.bind(target))
		found = true
	if not found: _caption("这一带没有可以上岸的陆地。")
	_button("返回船上", func(): closed.emit())

func land(cell: Vector2i) -> void:
	if not game.begin_camp(ship,cell): return
	if controller and get_parent().has_method("_release_helm"):
		get_parent()._release_helm()
		get_parent()._cancel_destination()
	selection = cell
	site_menu()
	if is_instance_valid(_host):
		# 7–8 VBlanks between the C-button tone and the camp menu.
		_host.music.menu_opened(contents, 8, "shore_camp")
	else:
		VoyageMusic.sfx("shore_camp")
	searched.emit()

func site_menu(note := "") -> void:
	_waiting = false
	_clear()
	_at_site = true
	if not _classic() or not note.is_empty():
		_caption(note if not note.is_empty() else "船队已抛锚，水手乘小艇上岸。")
	var first_index := contents.get_child_count()
	_button("出航", _confirm_depart if controller else depart)
	_button("应急修理", repair_menu)
	_button("探索海岸", search)
	_button("待机", start_wait)
	if controller:
		var first := contents.get_child(first_index)
		var last := contents.get_child(-1)
		first.focus_neighbor_top = first.get_path_to(last)
		last.focus_neighbor_bottom = last.get_path_to(first)
	_add_maps()

func depart() -> void:
	game.leave_camp()
	searched.emit()
	closed.emit()

func search() -> void:
	var result: String = game.search_shore(ship,selection)
	if not result.is_empty():
		VoyageMusic.sfx("land")
		site_menu("找到了%s！" % result)
		# Existing treasure routes can still return straight to the ship.
		_button("返回船上", depart)
		searched.emit()
	elif game.camp_spring:
		water_menu()
	else:
		site_menu("搜索了这片海岸，没有找到泉水或宝物。")

func water_menu(note := "找到了清泉。") -> void:
	_clear()
	_caption(note)
	for index: int in game.cargo_ships():
		var space: int = game.ship_hold_space(index)
		var name: String = game.ship_name if index == 0 else game.fleet_prizes[index - 1].name
		_caption("%s　水 %s 桶　空位 %d" % [name,game.stock_text("water",index),space])
		if space == 0: continue
		var count := SpinBox.new()
		count.name = "SpringWaterAmount%d" % index
		count.min_value = 1
		count.max_value = space
		count.update_on_text_changed = true
		contents.add_child(count)
		_button("为%s装水" % name, collect_water.bind(index,count))
	_button("返回营地", site_menu)

func collect_water(index: int, count: SpinBox) -> void:
	var quantity := int(count.value)
	if game.camp_collect_water(index,quantity):
		water_menu("已装水 %d 桶。" % quantity)
		searched.emit()

func repair_menu(note := "") -> void:
	if note.is_empty():note="应急修理每桶资材修复 %d 点。"%(5+game.deck_bonus("carpenter"))
	_clear()
	_caption(note)
	_caption("舰队资材　%s 桶" % game.stock_text("materials",game.ALL_SHIPS))
	_button("全部应急修理", review_fleet_repair)
	for index: int in game.cargo_ships():
		var name: String = game.ship_name if index == 0 else game.fleet_prizes[index - 1].name
		for part: String in REPAIR_PARTS:
			var damage: int = game.camp_repair_damage(index,part)
			if damage > 0:
				_button("修复%s的%s · %d 点" % [name,REPAIR_PARTS[part],damage],repair_amount.bind(index,part))
	_button("返回营地", site_menu)

func review_fleet_repair() -> void:
	var needed := 0
	for index: int in game.cargo_ships():
		for part: String in REPAIR_PARTS:
			needed += ceili(game.camp_repair_damage(index,part) / (5.0 + game.deck_bonus("carpenter")))
	var available := floori(game.fleet_supply("materials") / float(game.SUPPLY_SCALE))
	if needed <= 0 or available <= 0:
		repair_menu("无需修理。" if needed <= 0 else "资材不足。")
		return
	_clear()
	_question("将使用 %d 桶资材%s。" % [mini(needed,available),"，资材耗尽时停止修理" if needed > available else ""],
		"确认全部修理", repair_fleet, "返回修理", repair_menu)

func repair_fleet() -> void:
	var restored := 0
	for index: int in game.cargo_ships():
		for part: String in REPAIR_PARTS:
			restored += game.camp_repair(index,part,game.camp_repair_limit(index,part))
	repair_menu("已修复 %d 点。" % restored)
	if restored > 0: searched.emit()

func repair_amount(index: int, part: String) -> void:
	var limit: int = game.camp_repair_limit(index,part)
	if limit == 0:
		repair_menu("资材不足。")
		return
	_clear()
	_caption("选择修复%s所用的资材桶数。" % REPAIR_PARTS[part])
	var amount := SpinBox.new()
	amount.name = "ShoreRepairAmount"
	amount.min_value = 1
	amount.max_value = limit
	amount.value = limit
	amount.update_on_text_changed = true
	contents.add_child(amount)
	_button("确认应急修理", repair.bind(index,part,amount))
	_button("返回修理", repair_menu)

func repair(index: int, part: String, amount: SpinBox) -> void:
	var restored: int = game.camp_repair(index,part,int(amount.value))
	repair_menu("已修复 %d 点。" % restored if restored > 0 else "资材不足。")
	if restored > 0: searched.emit()

func start_wait() -> void:
	if _classic() and get_parent().hold_storm_chart:
		get_parent().hold_storm_chart = false
		get_parent().sync_weather_chart()
	_clear()
	_waiting = true
	_wait_elapsed = 0.0
	_wait_clock = _caption(game.Seville.clock_text(game.seville_tick))
	_button("停止待机", site_menu)

func _physics_process(delta: float) -> void:
	if not _waiting: return
	var sea = get_parent()
	if sea.has_method("ship_position"):
		if not sea._application_suspended: wait_frames(delta)
	elif get_window().has_focus(): wait_frames(delta)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_RESIZED, NOTIFICATION_TRANSFORM_CHANGED] and is_instance_valid(_flag):
		_flag.queue_redraw()

func wait_frames(delta: float) -> void:
	if not _waiting: return
	_wait_elapsed += delta
	const HALF_HOUR := 8.0 / 60.0
	var ticks := floori((_wait_elapsed + 1e-9) / HALF_HOUR)
	if ticks <= 0: return
	_wait_elapsed = maxf(0.0, _wait_elapsed - ticks * HALF_HOUR)
	# A slow render can span a weather boundary. Stop at the first
	# half-hour that opens a report rather than jumping over its trigger.
	for i in ticks:
		waited.emit(1)
		if not _waiting or is_queued_for_deletion() or not is_inside_tree(): return
	if is_instance_valid(_wait_clock): _wait_clock.text = game.Seville.clock_text(game.seville_tick)
