extends PanelContainer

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

func open(model, position: Vector2) -> void:
	VoyageMusic.sfx("land")
	game = model
	ship = Vector2i(position.floor())
	contents = VBoxContainer.new()
	add_child(contents)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	if game.camp_cell != game.NO_CAMP:
		selection = game.camp_cell
		site_menu()
	else:
		menu()

func _clear() -> void:
	for node in contents.get_children():
		contents.remove_child(node)
		node.queue_free()

func _button(text: String, command: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 38
	contents.add_child(button)
	button.pressed.connect(command)

func _caption(text: String) -> Label:
	var label := Label.new()
	label.text = text
	contents.add_child(label)
	return label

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
	selection = cell
	site_menu()
	searched.emit()

func site_menu(note := "") -> void:
	_waiting = false
	_clear()
	_caption(note if not note.is_empty() else "船队已抛锚，水手乘小艇上岸。")
	_button("出航", depart)
	_button("应急修理", repair_menu)
	_button("探索海岸", search)
	_button("待机", start_wait)
	_add_maps()

func depart() -> void:
	game.leave_camp()
	searched.emit()
	closed.emit()

func search() -> void:
	var result: String = game.search_shore(ship,selection)
	if not result.is_empty():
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

func repair_menu(note := "应急修理每桶资材修复 5 点。") -> void:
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
			needed += ceili(game.camp_repair_damage(index,part) / 5.0)
	var available := floori(game.fleet_supply("materials") / float(game.SUPPLY_SCALE))
	if needed <= 0 or available <= 0:
		repair_menu("无需修理。" if needed <= 0 else "资材不足。")
		return
	_clear()
	_caption("将使用 %d 桶资材%s。" % [mini(needed,available),"，资材耗尽时停止修理" if needed > available else ""])
	_button("确认全部修理", repair_fleet)
	_button("返回修理", repair_menu)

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
	_clear()
	_waiting = true
	_wait_elapsed = 0.0
	_wait_clock = _caption(game.Seville.clock_text(game.seville_tick))
	_button("停止待机", site_menu)

func _physics_process(delta: float) -> void:
	if _waiting and get_window().has_focus(): wait_frames(delta)

func wait_frames(delta: float) -> void:
	if not _waiting: return
	_wait_elapsed += delta
	const HALF_HOUR := 8.0 / 60.0
	var ticks := floori((_wait_elapsed + 1e-9) / HALF_HOUR)
	if ticks <= 0: return
	_wait_elapsed = maxf(0.0, _wait_elapsed - ticks * HALF_HOUR)
	waited.emit(ticks)
	if is_instance_valid(_wait_clock): _wait_clock.text = game.Seville.clock_text(game.seville_tick)
