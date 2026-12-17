extends RefCounted
## Controller presentation. Keep the running world, rooms and modal callbacks alive.
const Parchment := preload("res://interior_ui/scripts/md_parchment.gd")
const Profiles := preload("res://captain_profiles.gd")
const ASSETS := "res://art/md_interface/"
const INK := Color("#291a17")
var host
var enabled := false
var date: Label
var clock: Label
enum TitleStep { INTRO, PROMPT, MENU }
var title_step := TitleStep.INTRO


func _init(view):
	host = view


func switch(active: bool) -> void:
	if enabled == active: return
	enabled = active
	if host._is_opening_menu():
		if is_instance_valid(host._port_popup):
			host._port_popup.tree_exited.connect(_refresh_opening.bind(host.page), CONNECT_ONE_SHOT | CONNECT_DEFERRED)
			return
		host._render()
		return
	if is_instance_valid(host._command_overlay): host._close_port_popup()
	host._apply_outer_safe_area()
	apply()


func _refresh_opening(previous: String) -> void:
	if is_instance_valid(host) and host.page == previous and not is_instance_valid(host._port_popup):
		host._render()


func apply() -> void:
	if is_instance_valid(date): date.queue_free()
	if is_instance_valid(clock): clock.queue_free()
	date = null
	clock = null
	if is_instance_valid(counter) and counter.is_inside_tree():
		counter.hide()
		counter.queue_free()
	counter = null
	menu_open = false
	if host.page != "play":
		counter_detail = ""
		return
	if enabled:
		host._body.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		host._body.remove_theme_stylebox_override("panel")
	if is_instance_valid(host._command_triggers):
		host._command_triggers.visible = not enabled
	# Changing devices during the journal or credits must not rewind playback.
	if is_instance_valid(host._log_next): host._log_next.visible = not enabled
	if is_instance_valid(host._ending_actions): host._ending_actions.visible = not enabled
	var town = host.port_ui
	var sea = host.sea
	if is_instance_valid(town):
		town.set_md_interface(enabled)
	if is_instance_valid(sea):
		sea.md_interface = enabled
		sea._update_dock()
		sea.queue_redraw()
		host._refresh_sailing_layout()
	if is_instance_valid(host._interior):
		host._interior.set_md_interface(enabled)
		host._interior.show_md_counter(false)
		if is_instance_valid(host._interior._live_stage):
			host._interior._live_stage.controller_walk = enabled
			host._interior._live_stage.set_process_input(true)
	prepare_battle()
	_prepare_counter()
	if not enabled: return
	var world = sea if is_instance_valid(sea) else town
	if not is_instance_valid(world): return
	date = _stamp(world, false)
	if world == town: clock = _stamp(world, true)
	refresh()


func _stamp(world: Control, bottom: bool) -> Label:
	var label := Label.new()
	label.name = "MDClock" if bottom else "MDDate"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 18)
	world.add_child(label)
	label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT if bottom else Control.PRESET_TOP_RIGHT)
	label.offset_left = -108 if bottom else -222
	label.offset_right = -18
	label.offset_top = -44 if bottom else 12
	label.offset_bottom = -12 if bottom else 44
	return label


func refresh() -> void:
	if enabled:
		_update_counter()
		fit_battle()
	if not enabled or not is_instance_valid(date) or host.game == null: return
	var stamp: String = host.game.calendar_text()
	# The normal voyage panel is hidden in controller mode. Leave its persistent
	# hazards visible even after the one-shot sound has stopped.
	if host.game.is_at_sea():
		var warning := PackedStringArray()
		if host.game.sea_health.rats: warning.append("鼠患")
		if host.game.sea_health.scurvy: warning.append("坏血病")
		if not warning.is_empty(): stamp += "\n" + "　".join(warning)
	date.text = stamp
	date.offset_bottom = 72 if stamp.contains("\n") else 44
	if is_instance_valid(clock):
		var tick: int = host.game.seville_tick
		# JP's first tavern exit redraws 09/10/11 for ticks 17/18/19.
		# Only this street HUD has the quirk. Never change the simulation clock.
		if host.game.captain_id == "joao" and host.game.location == "street" and tick in [17, 18, 19]:
			tick += tick - host.game.OPENING_TICK
		clock.text = "%02d:%02d" % [tick / 2, tick % 2 * 30]


func _picture(parent: Node, id: String, area: Rect2) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = load(ASSETS + id + ".res")
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.position = area.position
	picture.size = area.size
	parent.add_child(picture)
	return picture


func _stage() -> Control:
	var black := ColorRect.new()
	black.color = Color.BLACK
	host._body.add_child(black)
	var stage := Control.new()
	stage.size = Vector2(512, 448)
	black.add_child(stage)
	var fit := func():
		var ratio := minf(black.size.x / 512, black.size.y / 448)
		stage.scale = Vector2.ONE * ratio
		stage.position = ((black.size - stage.size * ratio) * 0.5).round()
	black.resized.connect(fit)
	fit.call()
	return stage


func _flat(button: Button) -> void:
	for state in ["normal","focus","disabled","pressed","hover"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.add_theme_color_override("font_color",Color.WHITE)
	button.add_theme_color_override("font_focus_color",Color("#83ff46"))
	button.add_theme_color_override("font_hover_color",Color("#83ff46"))


func advance_title() -> void:
	if not enabled or host.page != "title" or title_step == TitleStep.MENU: return
	title_step += 1
	host._render()


func _title_gate(stage: Control) -> void:
	if title_step == TitleStep.INTRO:
		var movie := preload("res://md_intro.gd").new()
		stage.add_child(movie)
		movie.finished.connect(advance_title, CONNECT_ONE_SHOT)
	else:
		_picture(stage,"logo",Rect2(32,124,448,132))
	var prompt := Button.new()
	prompt.name = "SkipIntro" if title_step == TitleStep.INTRO else "PushStart"
	prompt.text = "" if title_step == TitleStep.INTRO else "按 START 键"
	prompt.set_meta("own_focus_style",true)
	_flat(prompt)
	prompt.add_theme_font_size_override("font_size",24)
	prompt.size = stage.size
	prompt.add_theme_constant_override("outline_size",3)
	prompt.add_theme_color_override("font_outline_color",Color.BLACK)
	prompt.pressed.connect(advance_title)
	stage.add_child(prompt)
	if title_step == TitleStep.PROMPT:
		prompt.position.y = 310
		prompt.size.y = 48
	prompt.grab_focus()


func opening() -> void:
	var stage := _stage()
	if host.page == "title":
		if title_step != TitleStep.MENU:
			_title_gate(stage)
			return
		_picture(stage,"logo",Rect2(32,124,448,132))
		var i := 0
		for option in [["新游戏",host._navigate.bind("select")],
				["继续自动存档",host._load_slot.bind("auto")],["读取即时存档",host._load_slot.bind("manual")],
				["航海资料库",host._navigate.bind("catalog")]]:
			var button: Button = host._menu_button(stage, option[0], option[1], 32)
			_flat(button)
			button.size = Vector2(160,34)
			button.position = Vector2(70 + (i % 2)*216, 318 + (i/2)*48)
			if i == 1 or i == 2:
				button.disabled = host.slots.candidates("auto" if i == 1 else "manual").is_empty()
				button.visible = not button.disabled
			if i == 0: button.grab_focus()
			i += 1
		return
	_picture(stage,"ship",Rect2(0,0,512,448))
	var grid := Control.new()
	grid.name = "CaptainFiles"
	stage.add_child(grid)
	grid.size = stage.size
	var index := 0
	for id in Profiles.ROWS:
		var card := Control.new()
		card.name = id
		card.size = Vector2(80,96)
		card.position = Vector2(36+120*(index%4),96+160*(index/4))
		grid.add_child(card)
		var btn: Button = host._menu_button(card,"选择"+Profiles.ROWS[id][0],host._choose_captain.bind(id))
		_flat(btn)
		btn.clip_text = true
		btn.size = card.size
		var art := TextureRect.new()
		art.texture = Profiles.portrait(id)
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.size = card.size
		btn.add_child(art)
		var shader := Shader.new()
		shader.code = "shader_type canvas_item;void fragment(){float c=dot(COLOR.rgb,vec3(.299,.587,.114));COLOR.rgb=vec3(c);}"
		var gray := ShaderMaterial.new()
		gray.shader = shader
		art.material = gray
		btn.focus_entered.connect(func(): art.material = null)
		btn.focus_exited.connect(func(): art.material = gray)
		btn.mouse_entered.connect(btn.grab_focus)
		if index == 0: btn.grab_focus()
		index += 1

func _paper() -> StyleBoxFlat:
	var sheet := StyleBoxFlat.new()
	sheet.bg_color = Color("#f6efb2")
	sheet.border_color = Color("#9c572b")
	sheet.set_border_width_all(3)
	sheet.set_corner_radius_all(5)
	sheet.shadow_color = Color("#1808009c")
	sheet.shadow_size = 4
	sheet.set_content_margin_all(12)
	return sheet


var course_page := 0
var course_pages := 0


var course_game := 0


func _course_list(page := -1, row := 0) -> void:
	if not host.game.can_navigate_to_port():
		var warning: VBoxContainer = host._open_ledger("自动航行", "CourseOfficerRequired", Vector2(400, 0))
		host._ledger_text(warning, "提督，要自动驶往其他港口，得先任命一位懂测量的副官。", 18)
		host._popup_back = commands.bind(false)
		host._menu_button(warning, "继续", host._popup_back).grab_focus()
		return
	if course_game != host.game.get_instance_id():
		course_game = host.game.get_instance_id()
		course_page = 0
	if page == -1: page = course_page
	var ports: Array[int] = []
	var start: Array = host.game.discoveries.STARTS.data[host.game.captain_id].ports
	for site: Dictionary in host.game.discoveries.PORTS.data:
		var id := int(site.id)
		if host.game.discoveries.site_locked(site) or not (site.known or id in start or host.game.discoveries.port_seen(id)):
			continue
		ports.append(id)
	course_pages = maxi(1, ceili(ports.size() / 5.0))
	course_page = posmod(page, course_pages)
	var body: VBoxContainer = host._open_ledger("选择目的港", "SeaCourseList", Vector2(310,0))
	host._popup_back = commands.bind(false)
	var list := VBoxContainer.new()
	body.add_child(list)
	var buttons: Array[Button] = []
	for i in range(course_page * 5, mini(ports.size(), (course_page + 1) * 5)):
		var id := ports[i]
		var button: Button = host._menu_button(list, host.game._snapshot_port_name(id), _set_course.bind(id), 40)
		button.set_meta("course_row", buttons.size())
		buttons.append(button)
	for i in buttons.size():
		buttons[i].focus_neighbor_top = buttons[i].get_path_to(buttons[i - 1])
		buttons[i].focus_neighbor_bottom = buttons[i].get_path_to(buttons[(i + 1) % buttons.size()])
	var footer := HBoxContainer.new()
	body.add_child(footer)
	host._menu_button(footer, "◀", _course_list.bind(posmod(course_page - 1, course_pages)))
	var page_no: Label = host._ledger_text(footer, "%d / %d" % [course_page + 1, course_pages], 16)
	page_no.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host._menu_button(footer, "▶", _course_list.bind(course_page + 1))
	if not buttons.is_empty(): buttons[mini(row, buttons.size() - 1)].grab_focus()


func change_course_page(axis: Vector2) -> bool:
	if axis.x == 0.0 or not is_instance_valid(host._port_popup) or host._port_popup.name != &"SeaCourseList":
		return false
	var focused: Control = host.get_viewport().gui_get_focus_owner()
	if not is_instance_valid(focused) or not focused.has_meta("course_row"): return false
	_course_list(posmod(course_page + int(axis.x),course_pages), int(focused.get_meta("course_row")))
	return true


func _land_cursor() -> void:
	host._close_port_popup()
	host._open_shore()


func _set_course(id: int) -> void:
	host._close_port_popup()
	if is_instance_valid(host.sea):
		host.sea._sail_to_port(id)


func commands(system: bool, category := "", records := false) -> bool:
	var body: VBoxContainer = host._open_port_popup("",Vector2.ZERO,"CommandOverlay")
	var overlay: ColorRect = host._port_popup
	host._command_overlay = overlay
	overlay.set_meta("system_menu",system)
	overlay.set_meta("classic",true)
	if is_instance_valid(host.sea):host._refresh_sailing_layout()
	overlay.color = Color.TRANSPARENT
	var frame: PanelContainer = body.get_parent()
	var at_sea := is_instance_valid(host.sea)
	if not system and category == "":
		var cross := Control.new()
		cross.custom_minimum_size = Vector2(168,170)
		body.add_child(cross)
		var origin := Vector2(56,56)
		var items := [["book","航海日志"],["fleet","船队概览"],["crew","船员分工"],["officer","航海士"],["cargo","积货"]]
		if at_sea and not records:
			items = [["helm","自动航行"],["sail","航行"],["fight","接战"],["anchor","上陆"],["talk","交涉"]]
		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.position = Vector2(-50,168)
		label.size = Vector2(268,32)
		label.add_theme_color_override("font_color",Color.WHITE)
		label.add_theme_color_override("font_outline_color",Color.BLACK)
		label.add_theme_constant_override("outline_size",4)
		cross.add_child(label)
		var directions := [Vector2.ZERO,Vector2.UP,Vector2.LEFT,Vector2.RIGHT,Vector2.DOWN]
		for i in items.size():
			var tile := Button.new()
			var key: String = items[i][0]
			var title: String = items[i][1]
			tile.name = key
			tile.tooltip_text = title
			tile.position = origin + directions[i]*56.0
			tile.size = Vector2(56,56)
			_flat(tile)
			cross.add_child(tile)
			_picture(tile,key,Rect2(0,0,56,56))
			tile.focus_entered.connect(func(): label.text = title)
			if key == "helm":
				tile.pressed.connect(_course_list)
			elif key == "anchor":
				tile.pressed.connect(_land_cursor)
			else:
				tile.pressed.connect(commands.bind(false,key,records))
			if i == 0: tile.grab_focus()
		var center: CenterContainer = frame.get_parent()
		center.anchor_top = 0.41
		return true
	frame.add_theme_stylebox_override("panel",Parchment.paper())
	var list := GridContainer.new()
	list.columns = 2 if system or category=="sail" else 1
	list.name = "CommandTileGrid"
	host._command_grid = list
	body.add_child(list)
	if not system:
		host._popup_back = commands.bind(false,"",records)
	if system:
		_row("即时存档",host._save_manual)
		_row("读取存档",host._open_load_menu)
		_row("航海图",host._open_voyage_chart)
		_row("港名检索",host._open_port_lookup.bind(false))
		_row("航速切换",host.toggle_speed)
		_row("画面切换",host._toggle_display)
		_row("音乐开关",host._toggle_command_music)
		_row("返回标题",host._return_to_title)
	elif category == "book":
		if at_sea:
			_row("发现物",host._open_discovery_list)
			_row("道具",host._open_equipment)
		_row("航海志",host._open_voyage_book)
		if not at_sea: _row("港口情报",host._open_town_info)
		if is_instance_valid(host.port_ui):
			for action in host.game.actions():
				if action.id == "wait_rendezvous": _row(action.label,host._act.bind(action.id))
	elif category == "officer":
		_row("人物情报与任命",host._show_officer_roster)
		_row("装备",host._open_equipment)
	elif category == "crew":
		_row("船员分工",host._open_crew_allocation)
		_row("航海士",host._show_officer_roster)
		if at_sea and records: _row("水粮配给",_ration_start)
	elif category == "fleet":
		_row("船队概览",host._show_facility_fleet)
		_row("航海图",host._open_voyage_chart)
	elif category == "cargo":
		_row("积货",host._open_cargo_menu)
		_row("装备",host._open_equipment)
	elif category == "sail":
		_row("瞭望",host._open_sea_commands.bind("lookout"))
		_row("测量",host._open_sea_commands.bind("survey"))
		_row("航海志",host._open_voyage_book)
		_row("船队概览",host._show_facility_fleet)
		_row("船员分工",host._open_crew_allocation)
		_row("航海士",host._show_officer_roster)
		_row("积货",host._open_cargo_menu)
		_row("装备",host._open_equipment)
		_row("入港",host._open_dock_orders)
		_row("抛锚休整",host._open_sea_commands.bind("rest"))
		_row("水粮配给",_ration_start)
		_row("编队",host._open_sea_commands.bind("formation"))
		_row("道具",host._open_sea_commands.bind("items"))
		_row("航海图",host._open_voyage_chart)
		_row("舰队情报",host._open_sail_ship_info)
	elif category == "anchor":
		_row("停船",host.sea.stop_sailing)
		_row("抛锚休整",host._open_sea_commands.bind("rest"))
		_row("上岸与藏宝图",host._open_shore)
	elif category == "fight":
		_row("攻击",host._open_sea_commands.bind("attack"))
		_row("舰队侦察",host._open_sea_commands.bind("fleets"))
	else:
		_row("信号",host._open_sea_commands.bind("signal"))
		_row("交涉",host._open_sea_commands.bind("fleets"))
	if at_sea and records and category == "crew":
		var first := list.get_child(0)
		var last := list.get_child(-1)
		first.focus_neighbor_top = first.get_path_to(last)
		last.focus_neighbor_bottom = last.get_path_to(first)
	elif not system: _row("系统",commands.bind(true))
	list.get_child(0).grab_focus()
	return true


var _ration_pick := [0,0]
var _ration_kind := 0
var _ration_digit := 0
var _raid_editor: Button
var _raid_digit := 0
var _raid_barrels := 0


func raid_amount(index: int, retry := false) -> void:
	var body: VBoxContainer = host._open_ledger("分配粮食","MDRaidAmount",Vector2(404,0))
	host._popup_back = host._close_port_popup
	_raid_digit = 0
	_raid_barrels = 0
	var limit := mini(host.game.raid_food,host.game.ship_hold_space(index))
	host._ledger_text(body,"待装 %d 桶　最多可装 %d 桶" % [host.game.raid_food,limit],18)
	if retry: host._ledger_text(body,"数量不合适，请重新输入。",16)
	_raid_editor = host._menu_button(body,"",_raid_confirm.bind(index))
	_raid_editor.grab_focus()
	adjust_raid(Vector2.ZERO)
	host._ledger_text(body,"左右选位，上下改数，确认装船，取消返回。",15)


func adjust_raid(axis: Vector2) -> bool:
	if not is_instance_valid(_raid_editor) or not is_instance_valid(host._port_popup): return false
	if not host._port_popup.is_ancestor_of(_raid_editor) or not _raid_editor.has_focus(): return false
	_raid_digit = posmod(_raid_digit + int(axis.x),2)
	var digits := "%02d" % _raid_barrels
	digits[_raid_digit] = str(posmod(int(digits[_raid_digit]) - int(axis.y),10))
	_raid_barrels = int(digits)
	_raid_editor.text = "装入　" + digits.left(_raid_digit) + "【" + digits[_raid_digit] + "】" + digits.substr(_raid_digit+1) + " 桶"
	return true


func _raid_confirm(index: int) -> void:
	if _raid_barrels < 1 or _raid_barrels > mini(host.game.raid_food,host.game.ship_hold_space(index)):
		raid_amount(index,true)
		return
	host._close_port_popup()
	host._raid_load(index,_raid_barrels)


var _ration_editor: Button


func _ration_start() -> void:
	_ration_pick = [0,0]
	_ration_page(0)


func _ration_return() -> void:
	commands(false,"crew",true)


func _ration_page(kind: int) -> void:
	_ration_kind = kind
	_ration_digit = 0
	var body: VBoxContainer = host._open_ledger("水粮配给","MDSeaRations",Vector2(404,0))
	host._popup_back = _ration_return
	for i in 2:
		var key: String = ["water","food"][i]
		var line := "%s　%d%%" % [host.game.SUPPLY_NAMES[key],host.game.sea_ration_percent[key]]
		if i < kind: line += "　→　%d%%" % _ration_pick[i]
		host._ledger_text(body,line,19)
	if kind == 2:
		host._ledger_text(body,"确定按这个比例配给吗？",17)
		host._menu_button(body,"确定",_ration_apply).grab_focus()
		host._menu_button(body,"重填",_ration_start)
		host._popup_back = _ration_start
		return
	_ration_editor = host._menu_button(body,"",_ration_page.bind(kind+1))
	_ration_editor.grab_focus()
	adjust_ration(Vector2.ZERO)
	host._ledger_text(body,"左右选位，上下改数，确认后继续。",15)


func adjust_ration(axis: Vector2) -> bool:
	if not is_instance_valid(_ration_editor) or not is_instance_valid(host._port_popup) or _ration_kind >= 2: return false
	if not host._port_popup.is_ancestor_of(_ration_editor): return false
	_ration_digit = posmod(_ration_digit + int(axis.x),3)
	var digits := "%03d" % _ration_pick[_ration_kind]
	if axis.y != 0:
		var d := posmod(int(digits[_ration_digit]) - int(axis.y),10)
		digits[_ration_digit] = str(d)
		_ration_pick[_ration_kind] = mini(100,int(digits))
		digits = "%03d" % _ration_pick[_ration_kind]
	digits = digits.left(_ration_digit) + "【" + digits[_ration_digit] + "】" + digits.substr(_ration_digit + 1)
	_ration_editor.text = "%s（0–100%%）　%s%%" % [["淡水","粮食"][_ration_kind],digits]
	return true


func _ration_apply() -> void:
	host.game.sea_ration_percent = {"water":float(_ration_pick[0]),"food":float(_ration_pick[1])}
	host._sync_voyage_rations()
	host._save_receipt("已登记水粮配给。")
	_ration_return()


func _paper_focus(button:Button)->void:
	var band := Parchment.selection()
	for state in ["focus", "hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, band)
		button.add_theme_color_override("font_" + state + "_color", Color("#fff4cc"))
	button.add_theme_color_override("font_disabled_color",Color("#947851"))
	button.set_meta("own_focus_style", true)


func _row(caption: String, callback: Callable) -> void:
	var row := Button.new()
	row.text = caption
	row.custom_minimum_size = Vector2(166,36)
	_flat(row)
	row.add_theme_font_size_override("font_size",20)
	row.add_theme_color_override("font_color",INK)
	_paper_focus(row)
	host._command_grid.add_child(row)
	row.pressed.connect(func():
		host._close_port_popup()
		callback.call()
	)

class ServicePanel extends PanelContainer:
	var actions: VBoxContainer

	func fit() -> void:
		var available := maxf(0, get_parent_control().size.y - 4)
		var wanted := actions.get_combined_minimum_size().y + get_theme_stylebox("panel").get_minimum_size().y
		offset_top = offset_bottom - minf(available, wanted)


var counter: ServicePanel
var counter_detail := ""
var menu_open := false
var counter_allowed := true
enum Lodging { NONE, GREET, MENU, DEFAULT_TIME, CUSTOM_TIME, GOODNIGHT, LOOKING, LEAD }
var lodging := Lodging.NONE
var wake_hour := 8
var wake_digit := 0


func _lodging_step(step: int) -> void:
	if not is_instance_valid(counter):
		return
	var list := counter.actions
	var room = host._interior
	lodging = step
	for item in list.get_children():
		list.remove_child(item)
		item.queue_free()
	match step:
		Lodging.LOOKING:
			room.set_facility_speaker(host.game.player_names[0],"多明戈在吗？",null)
			_service(list,"继续",_lodging_step.bind(Lodging.LEAD))
		Lodging.LEAD:
			room.set_facility_speaker("旅馆老板","您那位同伴刚和另一个人急匆匆地往造船厂去了。",null)
			_service(list,"继续",_finish_inn_lead)
		Lodging.GREET:
			room.set_facility_quote("%s公子，希望您能找到传说中的祭司王约翰王国！" % host.game.player_names[0])
			_service(list, "继续", _close_lodging)
		Lodging.MENU:
			room.set_facility_quote("客官，您要打听港口的消息，还是在这儿住一晚？")
			# JP initially highlights the unavailable capital report. Leave it
			# focusable, but never open a support ledger for a capital.
			_service(list, "港口情报", host._open_port_support)
			if "inn_port_info" not in host._action_ids():
				list.get_child(0).add_theme_color_override("font_color",Color("#947851"))
			_service(list, "住宿", _lodging_step.bind(Lodging.DEFAULT_TIME))
		Lodging.DEFAULT_TIME:
			wake_hour = 8
			room.set_facility_quote("明早 8:00 出发，可以吗？")
			_service(list, "好", _lodging_step.bind(Lodging.GOODNIGHT))
			_service(list, "另选时间", _lodging_step.bind(Lodging.CUSTOM_TIME))
		Lodging.CUSTOM_TIME:
			wake_hour = 0
			wake_digit = 0
			_service(list, "确定", _lodging_step.bind(Lodging.GOODNIGHT))
			_draw_hour()
		Lodging.GOODNIGHT:
			room.set_facility_quote("明天 %02d:00 出发。请好好休息吧。" % wake_hour)
			_service(list, "休息", host._act.bind("inn_stay", "", wake_hour))
	if counter.is_visible_in_tree():
		for item: Button in list.get_children():
			if not item.disabled:
				item.grab_focus()
				break


func _finish_inn_lead() -> void:
	if "to_street" not in host._action_ids(): return
	host.game.shipyard_lead_seen = true
	host._act("to_street")


func _close_lodging() -> void:
	counter_allowed = false
	host.get_viewport().gui_release_focus()
	_update_counter()
	_lodging_step(Lodging.MENU)


func _draw_hour() -> void:
	var digits := "%02d" % wake_hour
	var dial := ("【%s】%s" if wake_digit == 0 else "%s【%s】") % [digits[0], digits[1]]
	host._interior.set_facility_quote("您打算几点出发？（0 到 23 时）\n%s 时　左右选位，上下调整" % dial)


func adjust_lodging(axis: Vector2) -> bool:
	if not menu_open or not is_instance_valid(counter) or lodging != Lodging.CUSTOM_TIME or host._has_gameplay_modal():
		return false
	if axis.x != 0:
		wake_digit = 1 - wake_digit
	elif axis.y != 0:
		var tens := floori(wake_hour / 10.0)
		var ones := wake_hour % 10
		if wake_digit == 0:
			tens = posmod(tens - int(axis.y), 3)
			if tens == 2: ones = mini(3, ones)
		else:
			ones = posmod(ones - int(axis.y), 4 if tens == 2 else 10)
		wake_hour = tens * 10 + ones
	_draw_hour()
	return true


func _clear_counter() -> VBoxContainer:
	var list := counter.actions
	for item in list.get_children():
		list.remove_child(item)
		item.queue_free()
	return list


const MarketCounter := preload("res://md_market_counter.gd")
var market_order: MarketCounter


const MERCHANT_LESSON := [
	"哎呀，您看起来还是个做买卖的新手吧？",
	"要不要我给您讲讲做买卖的窍门？",
	"那我就把自己知道的这点门道告诉您吧。",
	"说来简单，最要紧的就是低价买进，高价卖出。",
	"那么，怎样才能买得便宜呢？",
	"头一条，先打听清楚当地的特产。特产往往产量大，价钱也就便宜。",
	"第二条，尽量还价。卖家不是一开始就肯亮出底价的。",
	"总有讨价还价的余地。",
	"最后，船上一定要备足粮食和淡水。",
	"每次进港，不妨先到出港所补足水粮，再去买卖货物。",
	"买了满船的货，才发现没地方装水粮，只好把货扔掉，那可就太不划算了。",
	"怎么样，这些话能帮上忙吗？在城里也要多向行人打听。",
	"说不定当中就有比我还懂买卖的人呢。"
]
var merchant_page := -1


func _merchant_lesson(page: int) -> void:
	if page >= MERCHANT_LESSON.size():
		merchant_page = -1
		host.game.merchant_lesson_seen = true
		host._save_receipt("")
		_market_choices()
		return
	merchant_page = page
	host._interior.set_facility_speaker("交易所老板",MERCHANT_LESSON[page],null)
	var list := _clear_counter()
	_service(list,"好" if page == 1 else "继续",_merchant_lesson.bind(page + 1))
	if page == 1: _service(list,"不用了",_merchant_lesson.bind(MERCHANT_LESSON.size()))
	if list.is_visible_in_tree(): list.get_child(0).grab_focus()


func _market_sale() -> void:
	market_order = MarketCounter.new(host)
	market_order.sale_ships()


func market_greeting() -> void:
	if host.game.captain_id == "joao" and host.game.current_port_id() == 59 and not host.game.merchant_lesson_seen:
		_merchant_lesson(0)
		return
	var list := _clear_counter()
	host._interior.set_facility_quote("欢迎光临！")
	_service(list, "继续", _market_choices)


func _market_choices() -> void:
	var list := _clear_counter()
	_service(list, "商品买入", _market_tax, host.game.market_trade_blocked)
	_service(list, "积货卖出", _market_sale, host.game.market_sell_rows().is_empty())
	_service(list, "商业投资", host._open_market_investment, not host._market_panel._can_invest)
	_service(list, "行情与物价", _market_page.bind(2))
	if list.is_visible_in_tree(): list.get_child(0).grab_focus()


func _market_page(page: int) -> void:
	details()
	host._market_panel._select_page(page)


func _market_tax() -> void:
	var list := _clear_counter()
	host._interior.set_facility_quote(host.game.market_terms_text())
	_service(list, "继续", _market_stock)
	list.get_child(0).grab_focus()


func _market_stock() -> void:
	_market_choices()
	market_order = MarketCounter.new(host)
	market_order.goods()


func shop_greeting() -> void:
	var list := _clear_counter()
	host._interior.set_facility_quote("欢迎光临。您想买些什么，还是有东西要卖？")
	_service(list, "继续", _shop_choices)


func _shop_choices(focus := true) -> void:
	var list := _clear_counter()
	_service(list, "购入", _shop_request.bind(true))
	_service(list, "卖出", _shop_request.bind(false))
	if focus and list.is_visible_in_tree(): list.get_child(0).grab_focus()


func _shop_request(buy: bool) -> void:
	var list := _clear_counter()
	host._interior.set_facility_quote("看看吧，也许有您喜欢的东西。" if buy else "您想卖点什么？")
	_service(list, "继续", _shop_stock.bind(buy))
	list.get_child(0).grab_focus()


# Keep the counter visible and put dialogue on the same baseline as its
# speaking portrait. Bottom anchors track aspect changes during a question.
func counter_line(panel: String, title: String, line: String, art: Texture2D,
		orders: Array, back: Callable) -> void:
	var bounds: Rect2 = host._interior._fac_dialogue.get_global_rect()
	var body: VBoxContainer = host._open_ledger("", panel, bounds.size)
	var frame := body.get_parent() as PanelContainer
	frame.add_theme_stylebox_override("panel", Parchment.paper())
	frame.custom_minimum_size = Vector2(0,bounds.size.y)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var center := frame.get_parent() as CenterContainer
	var size: Vector2 = host.get_viewport_rect().size
	center.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	center.offset_left = bounds.position.x
	center.offset_right = bounds.end.x - size.x
	center.offset_top = bounds.position.y - size.y
	center.offset_bottom = bounds.end.y - size.y
	# CenterContainer uses its children's minimum widths. Let the paper
	# follow the full width even when the player resizes the window.
	center.resized.connect(func(): frame.custom_minimum_size.x = center.size.x)
	frame.custom_minimum_size.x = bounds.size.x
	host._port_popup.color = Color("#180d0622")
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 12)
	strip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(strip)
	if art != null:
		var icon: TextureRect = host._menu_texture(art, Vector2(60,60))
		icon.name = "MarketSpeakerPortrait" if panel == "MDMarketDialogue" else "CounterPortrait"
		strip.add_child(icon)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_child(words)
	host._ledger_text(words,title,16,host.InteriorTheme.COL_CRIMSON).name = "MarketSpeaker" if panel == "MDMarketDialogue" else "CounterTitle"
	host._ledger_text(words,line,17).name = "MarketLine" if panel == "MDMarketDialogue" else "CounterLine"
	host._popup_back = back
	for order: Array in orders:
		var button: Button = host._menu_button(strip,order[0],order[1])
		button.custom_minimum_size.x = 90
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if order == orders.front(): button.grab_focus()


func counter_sheet(title: String, panel: String, width: int) -> VBoxContainer:
	var body: VBoxContainer = host._open_ledger(title, panel, Vector2(width,0))
	body.get_parent().add_theme_stylebox_override("panel", Parchment.paper())
	return body


func _shop_stock(buy: bool) -> void:
	_shop_choices(false)
	var prefix := "outfit_buy_" if buy else "outfit_sell_"
	var body: VBoxContainer = counter_sheet("购入" if buy else "卖出", "OutfitStock", 360)
	var rows: VBoxContainer = host._ledger_rows(body,240)
	for action in host.game.actions():
		var id := str(action.id)
		if not id.begins_with(prefix): continue
		var item: Dictionary = host.game.Outfitter.item(id.get_slice("_",2).to_int())
		var tile: Button = host._menu_button(rows,item.name,_shop_inspect.bind(id,buy),40)
		if rows.get_child_count() == 1: tile.grab_focus()
	if rows.get_child_count() == 0:
		host._ledger_text(rows, "没有可买的道具。" if buy else "您没有可卖的道具。",17)
		host._ledger_back(body)
	else:
		host._menu_button(body, "返回", host._close_port_popup, 40)


func _shop_inspect(id: String, buy: bool) -> void:
	var item: Dictionary = host.game.Outfitter.item(id.get_slice("_",2).to_int())
	var text := str(item.summary)
	if item.name == host.game.Outfitter.STORM_OIL:
		text = "海上遇着风暴，开一瓶就能平息风浪。可别忘在岸上。"
	counter_line("OutfitDescription", item.name + host.game.Outfitter.description(item), text,
		host.game.Outfitter.icon_texture(item.id), [["询价",_shop_quote.bind(id,buy)]], _shop_stock.bind(buy))


func _shop_quote(id: String, buy: bool) -> void:
	var item: Dictionary = host.game.Outfitter.item(id.get_slice("_",2).to_int())
	var price: int = item.price if buy else host.game.Outfitter.resale(item)
	var text := "%s %d 金币　现有 %d 金币" % ["售价" if buy else "收购价",price,host.game.balance]
	var back := _shop_stock.bind(buy)
	counter_line("OutfitQuote", item.name + host.game.Outfitter.description(item), text, host.game.Outfitter.icon_texture(item.id),
		[["确认购入" if buy else "确认卖出", _shop_commit.bind(id,buy)], ["取消",back]], back)


func _shop_commit(id: String, buy: bool) -> void:
	if not host.game.act(id): return
	host._close_port_popup()
	host._save_receipt("")
	var list := _clear_counter()
	host._interior.set_facility_quote(host.notice + "　现有 %d 金币。" % host.game.balance + ("还要买点别的吗？" if buy else ""))
	_service(list, "继续", _shop_stock.bind(true) if buy else _shop_choices)
	list.get_child(0).grab_focus()


# Observed on João's first visit to the São Jorge shipwright after delivery.
const YARD_LESSON := [
	"瞧你的样子，对船还不大在行吧？",
	"我干这一行已经四十年了。要不要听我讲讲船的事？",
	"那就先说说新造船和二手船的区别吧。",
	"造新船，可以自己挑选材料，再按自己的心意改造。",
	"不过，等船造好得花不少日子，价钱也不低。",
	"二手船买来就能用，价钱也便宜。至于成色嘛，可就有好有坏了。",
	"想当个独当一面的船长，总得按自己的习惯造一艘合用的船。",
	"船的大小，打从选定船型起就定下来了。",
	"要多带水手、多装大炮，留给货物的舱位自然就少了。",
	"反过来，要多装货物，就得尽量少带水手和大炮。",
	"造船、改船之前，先想清楚自己要拿这船做什么。"
]
var yard_page := -1
var repairing := false
var refit_back := Callable()
const Yard := preload("res://fleet_shipyard.gd")


func yard_greeting() -> void:
	if not is_instance_valid(counter): return
	if host.game.captain_id == "joao" and not host.game.yard_lesson_seen:
		_yard_lesson(0)
	else:
		var list := _clear_counter()
		host._interior.set_facility_speaker("造船厂老板","来我们造船厂有什么事？",null)
		_service(list,"继续",_yard_choices)
		if list.is_visible_in_tree(): list.get_child(0).grab_focus()


func _yard_lesson(page: int) -> void:
	if page >= YARD_LESSON.size():
		host.game.yard_lesson_seen = true
		host._save_receipt("")
		_yard_choices()
		return
	yard_page = page
	var list := _clear_counter()
	host._interior.set_facility_speaker("造船厂老板", YARD_LESSON[page], null)
	_service(list, "好" if page == 1 else "继续", _yard_lesson.bind(page + 1))
	if page == 1: _service(list, "不用了", _yard_lesson.bind(YARD_LESSON.size()))
	if list.is_visible_in_tree(): list.get_child(0).grab_focus()


func _yard_choices() -> void:
	yard_page = -1
	refit_back = Callable()
	repairing = false
	var list := _clear_counter()
	host._interior.set_facility_quote("想办点什么事？")
	for category: Dictionary in host.game.shipyard_menu_snapshot().categories:
		var callback := _repair_list if category.id == "repair" else _yard_detail.bind(category.id)
		_service(list,category.title,callback)
	_realm_yard_option(list)
	_yard_focus(list)


func _realm_yard_option(list: VBoxContainer) -> void:
	if host.game._at_fleet_shipyard() and host.game.merchant_board.active():
		_service(list,"异地船务",host._open_realm_yard)


func _yard_focus(list: VBoxContainer) -> void:
	var buttons := list.get_children().filter(func(b): return b is Button and not b.disabled)
	if buttons.is_empty(): return
	buttons[0].focus_neighbor_top = buttons[0].get_path_to(buttons[-1])
	buttons[-1].focus_neighbor_bottom = buttons[-1].get_path_to(buttons[0])
	if list.is_visible_in_tree(): buttons[0].grab_focus()


func _refit_options() -> void:
	var list := _clear_counter()
	refit_back = _yard_choices
	host._interior.set_facility_quote("要改造哪一部分？")
	for category: Dictionary in host.game.shipyard_menu_snapshot().categories:
		if category.id != "remodel" or category.items.is_empty(): continue
		for option: Dictionary in category.items[0].services:
			var available: bool = category.items.any(func(ship: Dictionary):
				return ship.services.any(func(s: Dictionary): return s.id == option.id and str(s.get("reason", "")).is_empty()))
			if option.id == "rig" and not available: continue
			_service(list, option.name, _figure_ask if option.id == "figurehead" else _refit_detail.bind(option.id), not available)
	if list.get_child_count() == 0: _service(list, "返回", _yard_choices)
	_yard_focus(list)


func _refit_detail(id: String) -> void:
	refit_back = Callable()
	details()
	host._shipyard_panel.populate(host.game.shipyard_menu_snapshot())
	host._shipyard_panel._open_category("remodel")
	host._shipyard_panel._select_refit(id)


func _figure_ask() -> void:
	refit_back = _refit_options
	var list := _clear_counter()
	host._interior.set_facility_quote("要给哪艘船装船首像？")
	_service(list, "继续", _figure_ships)
	_yard_focus(list)


func _figure_ships() -> void:
	refit_back = _refit_options
	var list := _clear_counter()
	host._interior.set_facility_quote("请选择船只。")
	for ship: Dictionary in host.game.fleet_yard_roster():
		_service(list, ship.name, _figure_ship.bind(ship.id))
	_yard_focus(list)


func _figure_ship(id: String) -> void:
	refit_back = _figure_ships
	var list := _clear_counter()
	host._interior.set_facility_quote("就是这艘吧？")
	_service(list, "继续", _figure_list.bind(id))
	_yard_focus(list)


func _figure_list(id: String) -> void:
	refit_back = _figure_ships
	var list := _clear_counter()
	host._interior.set_facility_quote("想装哪一种船首像？")
	var grid := GridContainer.new()
	grid.columns = 2
	list.add_child(grid)
	for i in Yard.FIGUREHEADS.size():
		var quote: Dictionary = host.game.fleet_yard_quote(id, "figure", i, 0, "")
		_service(grid, Yard.FIGUREHEADS[i], _figure_price.bind(id, i), quote.is_empty())
	for button in grid.get_children():
		if not button.disabled:
			button.grab_focus()
			return
	_figure_ships()


func _figure_price(id: String, index: int) -> void:
	var quote: Dictionary = host.game.fleet_yard_quote(id, "figure", index, 0, "")
	if quote.is_empty():
		_figure_ships()
		return
	refit_back = _figure_list.bind(id)
	var list := _clear_counter()
	host._interior.set_facility_quote("安装%s船首像要 %d 金币。成交吗？" % [Yard.FIGUREHEADS[index], quote.price])
	_service(list, "成交", _figure_confirm.bind(id, index, quote.price))
	_service(list, "取消", refit_back)
	_yard_focus(list)


func _figure_confirm(id: String, index: int, price: int) -> void:
	var quote: Dictionary = host.game.fleet_yard_quote(id, "figure", index, 0, "")
	if quote.is_empty() or int(quote.price) != price:
		_figure_ships()
		return
	var list := _clear_counter()
	if host.game.fleet_yard_service(id, "figure", index):
		host._save_receipt("已支付 %d 金币安装%s船首像。" % [price, Yard.FIGUREHEADS[index]])
		host._shipyard_panel.populate(host.game.shipyard_menu_snapshot())
		host._interior.set_facility_quote("%s船首像已经装好了。" % Yard.FIGUREHEADS[index])
	else:
		host._interior.set_facility_quote("带的钱不够，没法开工。")
	refit_back = _figure_ships
	_service(list, "继续", _figure_ships)
	_yard_focus(list)


func _yard_detail(id: String) -> void:
	if id == "remodel":
		_refit_options()
		return
	details()
	host._shipyard_panel.populate(host.game.shipyard_menu_snapshot())
	host._shipyard_panel._open_category(id)


func _repair_list() -> void:
	repairing = true
	var list := _clear_counter()
	host._interior.set_facility_quote("要修哪一艘船？")
	for ship: Dictionary in host.game.fleet_yard_roster():
		_service(list,ship.name,_repair_estimate.bind(ship.id))
	if list.get_child_count() == 0: _service(list,"返回",_yard_choices)
	if list.is_visible_in_tree(): list.get_child(0).grab_focus()


func _repair_estimate(id: String) -> void:
	var list := _clear_counter()
	var quote: Dictionary = host.game.fleet_yard_quote(id,"repair",0,0,"")
	if quote.is_empty():
		host._interior.set_facility_quote("这艘船没坏呀。")
		_service(list,"继续",_repair_list)
	else:
		host._interior.set_facility_quote("修好这艘船得花 %d 金币。要修吗？" % quote.price)
		_service(list,"修理",_repair_confirm.bind(id,quote.price))
		_service(list,"取消",_repair_list)
	list.get_child(0).grab_focus()


func _repair_confirm(id: String, amount: int) -> void:
	var quote: Dictionary = host.game.fleet_yard_quote(id,"repair",0,0,"")
	if quote.is_empty() or quote.price != amount:
		_repair_estimate(id)
		return
	if host.game.fleet_yard_service(id,"repair"):
		host._save_receipt("已支付 %d 金币修理船只。" % amount)
		host._shipyard_panel.populate(host.game.shipyard_menu_snapshot())
		_repair_list()
	else:
		var list := _clear_counter()
		host._interior.set_facility_quote("带的钱不够，没法开工。")
		_service(list,"继续",_repair_list)
		list.get_child(0).grab_focus()


# MD JP, early Seville port-office visit, one press per page.
const SAILING_LESSON := [
	"您当船长还没多久吧？",
	"要不要我给您讲讲，怎样才能让船开起来？",
	"好，那我先说说开船最起码得具备哪些条件。",
	"首先是水手。没有水手，船可开不了。",
	"到酒馆就能雇到水手。",
	"接着是粮食和淡水。这两样一断，水手们就会接连倒下，船也就动不了了。",
	"粮食和淡水，在我们出港所就能补给。",
	"最后是船长。每艘船都得有一位船长。",
	"只有一艘旗舰，当然由您来当船长。要是编成两三艘船的舰队，就得另找人掌舵了。",
	"从现在起，您不妨在酒馆和旅店里物色些同伴。",
	"说到底，只要备齐水手、粮食和淡水，再安排好船长，",
	"至少就不至于开不了船。您尽管放心。",
]
var sailing_page := -1


func _sailing_lesson(index: int) -> void:
	sailing_page = index
	if index >= SAILING_LESSON.size():
		sailing_page = -1
		host.game.sailing_lesson_seen = true
		host._save_receipt("")
		_harbor_options()
		return
	var list := _clear_counter()
	host._interior.set_facility_speaker("港务员", SAILING_LESSON[index], null)
	_service(list, "好" if index == 1 else "继续", _sailing_lesson.bind(index + 1))
	if index == 1: _service(list, "不用了", _sailing_lesson.bind(SAILING_LESSON.size()))
	if list.is_visible_in_tree(): list.get_child(0).grab_focus()


func harbor_greeting() -> void:
	if not is_instance_valid(counter) or host._sail_info_available(): return
	var list := _clear_counter()
	if host.game.captain_id == "joao" and host.game.current_port_id() == 1 and not host.game.sailing_lesson_seen and host.game.voyage_experience.navigation == 1:
		_sailing_lesson(0)
		return
	var bordeaux_tip: bool = host.game.current_port_id() == 27 and host.game.identity_armed and not host.game.tavern_seen
	var lisbon_invitation: bool = host.game.current_port_id() == 0 and host.game.country_id == 0 and host.game.court.invitation == 0
	if host.game.captain_id == "joao" and (bordeaux_tip or lisbon_invitation):
		host._interior.set_facility_quote("对了，听说葡萄牙的曼努埃尔国王正在找您呢。")
	else:
		host._interior.set_facility_quote("您好，打算出航吗？")
	_service(list, "继续", _harbor_options)
	if list.is_visible_in_tree(): list.get_child(0).grab_focus()


func _harbor_options() -> void:
	var list := _clear_counter()
	_service(list, "出航", _ask_depart)
	_service(list, "补给", _supplies)
	if host.game.isthmus.offered(host.game):
		_service(list,"还船取契" if host.game.isthmus.hired() else "陆路换海",host._open_isthmus)
	if not host.game.canal_pier_project().is_empty():
		_service(list, "运河工程", host._open_canal_project)
	if host.game.trade_convoys.can_manage(host.game):_service(list,"贸易分舰队",host._open_trade_convoys)
	if host.game.can_name_harbor():
		_service(list, "命名", _alias_greeting)
	else:
		var flagship_only: bool = host.game.fleet_prizes.is_empty() and host.game.moored_ships.is_empty()
		_service(list, "系留", host._open_mooring_panel, flagship_only)
	var first := list.get_child(0) as Button
	var last := list.get_child(-1) as Button
	if last.disabled: last = list.get_child(-2) as Button
	first.focus_neighbor_top = first.get_path_to(last)
	last.focus_neighbor_bottom = last.get_path_to(first)
	if list.is_visible_in_tree(): list.get_child(0).grab_focus()


func _alias_greeting() -> void:
	if not host.game.can_name_harbor(): return
	host._interior.set_facility_quote("要给这座港口起个别名吗？那就取个响亮的名字吧。")
	var list := _clear_counter()
	_service(list, "继续", _alias_editor)
	if list.is_visible_in_tree(): list.get_child(0).grab_focus()


func _alias_editor() -> void:
	var id: int = host.game.current_port_id()
	var original: String = host.game.discoveries.PORTS.data[id].name
	var sheet: VBoxContainer = host._open_ledger("补给港命名 · " + original, "MDHarborAlias", Vector2(490,0))
	var entry := LineEdit.new()
	entry.name = "HarborName"
	entry.max_length = 8
	entry.placeholder_text = "输入别名，最多八个字"
	entry.text = host.game.harbor_aliases.get(str(id), "")
	entry.caret_column = entry.text.length()
	sheet.add_child(entry)
	var keys := GridContainer.new()
	keys.columns = 8
	sheet.add_child(keys)
	for glyph: String in "东南西北新大小海青白金银红蓝绿黑龙星月日云风雪光湾角港岛山泉帆城":
		var type_letter := func(letter: String):
			entry.caret_column = entry.text.length()
			entry.insert_text_at_caret(letter)
		var key: Button = host._menu_button(keys, glyph, type_letter.bind(glyph), 34)
		key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var actions := HBoxContainer.new()
	sheet.add_child(actions)
	var close := func():
		host._close_port_popup()
		harbor_greeting()
		_update_counter()
	host._popup_back = close
	var note: Label = host._ledger_text(sheet, "可用方向键选字，也可直接输入。")
	var accept := func():
		if not host.game.set_harbor_alias(entry.text.strip_edges()):
			note.text = "请输入一至八个字的港口别名。"
			return
		close.call()
		host._save_receipt("港名已登记为「%s」。" % host.game._snapshot_port_name(id))
	for action: Array in [["退格", func(): entry.text = entry.text.left(-1)], ["原名", func(): entry.text = original], ["确定", accept], ["取消", close]]:
		var button: Button = host._menu_button(actions,action[0],action[1],36)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entry.text_submitted.connect(func(_value: String): accept.call())
	keys.get_child(0).grab_focus()


func _ask_depart() -> void:
	if "sail" in host._action_ids():
		host._act("sail")
	else:
		var list := _clear_counter()
		host._interior.set_facility_quote(host.game.departure_notice)
		_service(list, "继续", _harbor_options)
		list.get_child(0).grab_focus()


# With seven or more ships keep the buttons outside the movable list.
# Report the visible range for mouse-wheel, keyboard and controller alike.
func fleet_rows(body: VBoxContainer, count: int) -> VBoxContainer:
	if count <= 6: return body
	var rows: VBoxContainer = host._ledger_rows(body,280)
	var scroll := rows.get_parent() as ScrollContainer
	var title := body.get_child(0) as Label
	var original := title.text
	var bar := scroll.get_v_scroll_bar()
	var refresh := func(_value := 0.0):
		if rows.get_child_count() != count: return
		var first := 0
		var last := 0
		for i in count:
			var entry := rows.get_child(i) as Button
			var middle := entry.position.y + entry.size.y / 2.0
			if middle >= bar.value and middle < bar.value + bar.page:
				if first == 0: first = i + 1
				last = i + 1
		if first > 0:
			title.text = "%s　 %s%d–%d / %d 艘%s" % [original,"↑ " if first > 1 else "",first,last,count," ↓" if last < count else ""]
	bar.changed.connect(refresh)
	bar.value_changed.connect(refresh)
	rows.sort_children.connect(refresh)
	return rows


func _supplies() -> void:
	var game = host.game
	var body: VBoxContainer = counter_sheet("出港所 · 补给", "MDProvision", 512)
	host._ledger_text(body, "资金 %d 金币" % game.balance, 17)
	host._menu_button(body, "全部补给", _supply_confirm).grab_focus()
	var ships: Array = game.cargo_ships()
	var list := fleet_rows(body,ships.size())
	for i: int in ships:
		var ship: String = game.ship_name if i == 0 else game.fleet_prizes[i - 1].name
		var line := "%s　水 %d　粮 %d　空舱 %d" % [ship, game.ship_supply(i,"water") / game.SUPPLY_SCALE,
			game.ship_supply(i,"food") / game.SUPPLY_SCALE, game.ship_hold_space(i)]
		host._menu_button(list, line, _manual_supply.bind(i))
	host._menu_button(body, "返回柜台", host._close_port_popup)


func _manual_supply(index: int) -> void:
	host._close_port_popup()
	details()
	var panel = host._interior.find_child("SupplyCounter", true, false)
	if is_instance_valid(panel):
		panel.vessel.select(index)
		panel.vessel.item_selected.emit(index)
		panel.focus_supply()


func _supply_confirm() -> void:
	var plan: Dictionary = host.game.full_supply_quote()
	var room = host._interior
	var quote := "淡水 %d 桶，粮食 %d 桶，共需 %d 金币。确定补给吗？" % [
		plan.get("water",0), plan.get("food",0), plan.cost]
	var buttons := [["确定", _supply_pay.bind(plan)], ["取消", _supplies]]
	if plan.loads.is_empty() or plan.cost > host.game.balance:
		quote = "水粮没法成对添了。若还有空位，您可逐船添些。" if plan.loads.is_empty() else "全队补足要 %d 金币，还差 %d。不妨先挑一艘补给。" % [plan.cost, plan.cost - host.game.balance]
		buttons = [["返回", _supplies]]
	counter_line("MDProvisionQuote", room._fac_npc_name.text, quote, room._fac_npc_portrait.texture, buttons, _supplies)


func _supply_pay(plan: Dictionary) -> void:
	if not host.game.fill_stores(plan):
		_supplies()
		return
	host._close_port_popup()
	host._save_receipt("")
	host._render()
	host.md_ui.counter_allowed = true
	host.md_ui.harbor_greeting()
	host.md_ui._update_counter()


func pier_greeting() -> void:
	if not is_instance_valid(counter) or host._sail_info_available(): return
	host._interior.set_facility_speaker("港务员","您好，打算出航吗？",null)
	var list := counter.actions
	for item in list.get_children():
		item.hide()
	var proceed := func():
		apply()
		refresh()
	_service(list, "继续", proceed)


# Bordeaux, MD JP. A quote must not mark a discovery reported.
const COLLECTOR_INTRO := [
	"签约之前，先说说我想搜集的东西吧。",
	"要我详细说明吗？",
	"我想搜集的珍奇之物，都能在各地的村落中找到。",
	"发现村落后，请务必上陆探索。",
	"如果一无所获，不妨款待村民。他们会协助你们探索。",
	"一次不够，就再款待几次。",
	"村民越是亲近你们，就越容易找到珍奇之物。",
	"我想要的，正是你们这样千辛万苦才找到的宝物。",
]
var collector_active := false
var collector_back := Callable()
var collector_intro_key := ""


func _workshop_options() -> void:
	collector_active = true
	collector_back = Callable()
	var list := _clear_counter()
	var g = host.game
	var here: bool = g.chart.client == g.current_port_id()
	var actions: Array = host._action_ids()
	var title: String = g.Cartography.MASTERS[g.current_port_id()]
	host._interior.set_facility_speaker(title, "有新的测绘成果了吗？" if here else "您来地图工房有何贵干？", null)
	_service(list, "契约", _workshop_terms, not "sign_map" in actions)
	_service(list, "学习制图术", _workshop_learn, g.chart.trained)
	_service(list, "报告地理发现", _workshop_report, not here)
	_service(list, "查看测绘海图", host._open_voyage_chart, not here)
	if "appraise_treasure_map" in actions:
		_service(list, "鉴定藏宝图 · 20000 金币", host._act.bind("appraise_treasure_map"))
	_service(list, "离开", host._cancel_facility)
	if list.is_visible_in_tree():
		for item: Button in list.get_children():
			if not item.disabled:
				item.grab_focus()
				break


func _workshop_learn() -> void:
	var price: int = host.game.workshop_tuition()
	if price <= 0:
		_collector_say("航海术、知识和直感都要达到 75，才能学习制图术。", _workshop_options)
		return
	if price > host.game.balance:
		_collector_say("学费是 %d 金币，您身上的钱还不够。" % price, _workshop_options)
		return
	_collector_say("您要学习绘制海图的方法吗？", _collector_say.bind(
		"学费是 %d 金币。" % price, _collector_say.bind("您愿意支付吗？", host._act.bind("learn_map"), _workshop_options)))


func _workshop_terms() -> void:
	_collector_say("我会为您测绘的新海域支付报酬。", _collector_say.bind(
		"请只向本工房报告。愿意签下这份契约吗？", host._act.bind("sign_map"), _workshop_options))


func _workshop_report() -> void:
	if host.game.chart.pending == 0:
		_collector_say("这段时间还没有新的测绘成果啊。", _collector_say.bind("下次再接再厉吧。", _workshop_options))
	else:
		# MD JP ibReport1–4. Only the last confirmation commits the report.
		var receipt: Dictionary = host.game.chart.report_quote(host.game.current_port_id())
		if receipt.is_empty(): return
		_collector_say("一路辛苦了。", _collector_say.bind(
			"这是您的报酬，请收下 %d 金币。" % receipt.gold, _collector_say.bind(
			"下次也拜托您了。", host._act.bind("submit_map"))))


func _collector_open() -> void:
	collector_active = true
	var visit := _visit_key() + "/" + str(host.game._visit_sequence)
	if collector_intro_key != visit and not host.game.collector_contract:
		collector_intro_key = visit
		_collector_intro(0)
	else: _collector_options()


func _collector_say(line: String, proceed: Callable, decline := Callable()) -> void:
	var list := _clear_counter()
	var title: String = host.game.Cartography.MASTERS[host.game.current_port_id()] if host.game.at_workshop() else "收藏家"
	host._interior.set_facility_speaker(title,line,null)
	collector_back = decline if decline.is_valid() else proceed
	_service(list,"是" if decline.is_valid() else "继续",proceed)
	if decline.is_valid(): _service(list,"否",decline)
	if list.is_visible_in_tree(): list.get_child(0).grab_focus()


func _collector_intro(index: int) -> void:
	if index == COLLECTOR_INTRO.size():
		_collector_options()
		return
	_collector_say(COLLECTOR_INTRO[index],_collector_intro.bind(index+1),_collector_options if index == 1 else Callable())


func _collector_options() -> void:
	collector_back = Callable()
	var list := _clear_counter()
	var signed_here: bool = host.game.collector_contract and host.game.collector_port == 27
	host._interior.set_facility_speaker("收藏家","请说说旅途中的见闻吧。" if signed_here else "愿意和我签订契约吗？",null)
	_service(list,"契约",_contract_terms,signed_here)
	_service(list,"报告发现物",_collector_ask,not signed_here)
	_service(list,"冒险传闻",_collector_hint,not signed_here)
	_service(list,"离开",host._cancel_facility)
	if list.is_visible_in_tree(): list.get_child(1 if signed_here else 0).grab_focus()


func _contract_terms() -> void:
	_collector_say("只要和我家订有契约，你的发现就不能再转卖给别的贵族。",_contract_question)


func _contract_question() -> void:
	_collector_say("你愿意接受这个条件吗？",_contract_agree,_collector_options)


func _contract_agree() -> void:
	_collector_say("那我就期待你的好消息了！",host._act.bind("sign_collector"))


func _collector_hint() -> void:
	var discoveries = host.game.discoveries
	var rumor := "最近没有听到新的消息。"
	for site: Dictionary in discoveries.village_records():
		if discoveries.site_locked(site) or discoveries.has_finding(int(site.id)): continue
		rumor = "听说在%s附近有个村落。是真是假，还得你亲自走一趟。" % host.game.SeaObservation.bearing(Vector2(site.x,site.y),5)
		break
	_collector_say("说起来……",_collector_say.bind(rumor,_collector_options))


func _collector_ask() -> void:
	if host.game.discoveries.pending_reports().is_empty():
		_collector_say("有了新发现，别忘了来告诉我。",_collector_options)
	else: _collector_say("这次发现了什么？",_collector_list)


func _collector_list() -> void:
	var body: VBoxContainer = host._open_ledger("报告发现物","MDReportList",Vector2(370,0))
	var rows: VBoxContainer = host._ledger_rows(body,246)
	for item: Dictionary in host.game.discoveries.pending_reports():
		host._menu_button(rows,item.finding,_collector_card.bind(int(item.id)))
	host._ledger_back(body)
	if rows.get_child_count(): rows.get_child(0).grab_focus()


func _collector_card(id: int) -> void:
	var result: Dictionary = host.game.discoveries.report_quote(id,27)
	if result.is_empty(): return
	var body: VBoxContainer = host._open_ledger(result.finding,"MDReportCard",Vector2(410,0))
	var image := TextureRect.new()
	image.texture = host._finding_picture(id)
	image.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	body.add_child(image)
	var note: String = host._finding_note(id)
	if not note.is_empty(): host._ledger_text(body,note,16)
	host._popup_back = _collector_list
	host._menu_button(body,"继续",_collector_price.bind(result)).grab_focus()


func _collector_price(result: Dictionary) -> void:
	host._close_port_popup()
	var line := "那么，我付给你 %d 金币。" % result.gold
	_collector_say("哦，是%s吗？" % result.finding,_collector_say.bind(line,host._act.bind("report_%d" % result.id)))


var _hire_editor: Button
var _hire_ship := 0
var _hire_count := 0
var _hire_digit := 0


func _hire_start() -> void:
	var g = host.game
	var body: VBoxContainer = host._open_ledger("雇用水手", "MDHire", Vector2(440,0))
	host._popup_back = host._close_port_popup
	if g.hire_price() <= 0:
		host._ledger_text(body, "请先领船，再雇用水手。", 18)
		host._ledger_back(body, host._popup_back)
		return
	host._ledger_text(body, "要召集水手吗？每人需要 %d 金币。" % g.hire_price(), 18)
	if g.fleet_prizes.is_empty():
		host._menu_button(body, "召集", _hire_amount.bind(0)).grab_focus()
	else:
		var rows: VBoxContainer = host._ledger_rows(body, 235)
		for i in range(g.fleet_prizes.size()+1):
			var vessel: String = g.ship_name if i == 0 else g.fleet_prizes[i-1].name
			var item: Button = host._menu_button(rows, "%s　可雇 %d 人" % [vessel,g.hire_limit(i)], _hire_amount.bind(i))
			if i == 0: item.grab_focus()
	host._menu_button(body, "取消", host._popup_back)


func _hire_amount(ship: int) -> void:
	var g = host.game
	var limit: int = g.hire_limit(ship)
	var body: VBoxContainer = host._open_ledger("雇用水手", "MDHireAmount", Vector2(440,0))
	host._popup_back = _hire_start
	if limit <= 0:
		host._ledger_text(body, "现款不足。" if g.balance < g.hire_price() else "这艘船已经满员了。", 18)
		host._ledger_back(body, _hire_start)
		return
	_hire_ship = ship
	_hire_count = 0
	_hire_digit = str(limit).length()-1
	var vessel: String = g.ship_name if ship == 0 else g.fleet_prizes[ship-1].name
	host._ledger_text(body, "%s　每人 %d 金币，雇用几人？" % [vessel, g.hire_price()], 18)
	_hire_editor = host._menu_button(body, "", _hire_quote)
	_hire_editor.grab_focus()
	adjust_hire(Vector2.ZERO)
	host._ledger_text(body, "左右选位，上下改数，输入 0 返回。", 15)


func adjust_hire(axis: Vector2) -> bool:
	if not is_instance_valid(_hire_editor) or not is_instance_valid(host._port_popup): return false
	if not host._port_popup.is_ancestor_of(_hire_editor): return false
	var limit: int = host.game.hire_limit(_hire_ship)
	var width := str(limit).length()
	_hire_digit = posmod(_hire_digit + int(axis.x), width)
	var digits := str(_hire_count).pad_zeros(width)
	if axis.y != 0:
		digits[_hire_digit] = str(posmod(int(digits[_hire_digit])-int(axis.y), 10))
		_hire_count = mini(limit, int(digits))
		digits = str(_hire_count).pad_zeros(width)
	digits = digits.left(_hire_digit) + "【" + digits[_hire_digit] + "】" + digits.substr(_hire_digit+1)
	_hire_editor.text = "人数（0–%d）　%s" % [limit,digits]
	return true


func _hire_quote() -> void:
	if _hire_count == 0:
		_hire_start()
		return
	var body: VBoxContainer = host._open_ledger("雇用水手", "MDHireQuote", Vector2(440,0))
	host._popup_back = _hire_amount.bind(_hire_ship)
	host._ledger_text(body, "雇用 %d 名水手，共需 %d 金币。" % [_hire_count,_hire_count*host.game.hire_price()], 18)
	host._menu_button(body, "确定", _hire_pay).grab_focus()
	host._menu_button(body, "重填", host._popup_back)


func _hire_pay() -> void:
	if not host.game.hire_sailors(_hire_count, _hire_ship):
		_hire_start()
		return
	host._close_port_popup()
	host._render()
	host._save_receipt("已雇用 %d 名水手。" % _hire_count)


func _prepare_counter() -> void:
	collector_active = false
	collector_back = Callable()
	merchant_page = -1
	yard_page = -1
	refit_back = Callable()
	repairing = false
	sailing_page = -1
	lodging = Lodging.NONE
	counter = null
	menu_open = false
	counter_allowed = true
	var room = host._interior
	if not enabled or not is_instance_valid(room) or not room._facility_stage.visible:
		counter_detail = ""
		return
	if not is_instance_valid(room._live_stage):
		return
	counter = ServicePanel.new()
	counter.name = "MDCounter"
	counter.add_theme_stylebox_override("panel", Parchment.paper())
	counter.mouse_filter = Control.MOUSE_FILTER_STOP
	room.md_counter_slot.add_child(counter)
	counter.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	counter.offset_bottom = -2
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	counter.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var slot: int = host._facility_slot()
	if slot == 7 and host.game._at_collector() and host.game.captain_id == "joao" and host.game.current_port_id() == 27:
		counter.actions = list
		_collector_open()
	elif slot == 7 and host.game.captain_id == "joao" and host.game.at_workshop():
		counter.actions = list
		_workshop_options()
	elif slot == 9 and host.game._at_outfitter() and not host.game._may_claim_rapier():
		counter.actions = list
		counter_allowed = false
		_shop_choices()
	elif slot == 4 and "inn_stay" in host._action_ids():
		counter.actions = list
		var hero = host.game
		var greeting: bool = hero.captain_id == "joao" and hero.current_port_id() == 0 and hero._tavern_gift and not hero._departed
		if hero.captain_id == "joao" and hero.location == "bordeaux_room" and hero.tavern_seen and not hero.shipyard_lead_seen and hero.crown.stage == 0:
			_lodging_step(Lodging.LOOKING)
		else:
			_lodging_step(Lodging.GREET if greeting else Lodging.MENU)
	elif slot == 0 and is_instance_valid(host._market_panel):
		counter.actions = list
		counter_allowed = false
		_market_choices()
	elif slot == 3 and host._standard_pier() and not host._sail_info_available():
		counter.actions = list
		counter_allowed = false
		_harbor_options()
	elif slot == 2 and host.game.current_port_id()==host.game.Harbors.SANTA_BARBARA:
		# This settlement only has a repair berth. Its normal yard snapshot is empty.
		for action:Dictionary in host.game.actions():
			if action.id in ["fleet_yard_repair","wait_open"]:
				_service(list,action.label,host._act.bind(action.id))
	elif slot == 2 and host.game._departed and host.game._at_fleet_shipyard() and is_instance_valid(host._shipyard_panel):
		counter.actions = list
		counter_allowed = false
		_yard_choices()
	elif slot == 2:
		_service(list,"造船与修理",details)
		_realm_yard_option(list)
	else:
		for button: Button in room._fac_ledger_body.find_children("*","Button",true,false):
			if not button.has_node("ActionTileContent") or not button.visible or button.is_queued_for_deletion(): continue
			if slot == 1 and button.text == "雇用水手":
				_service(list,button.text,_hire_start,button.disabled)
				continue
			var source := button
			var invoke := func():
				if is_instance_valid(source) and not source.disabled:
					if slot == 8: details()
					source.pressed.emit()
			_service(list,button.text,invoke,button.disabled)
		if room._fac_right_body.get_child_count() > 0 and (slot != 1 or not host.game.recruitment_port().is_empty()):
			var action: String = {1:"招募水手",3:"补给与装载",4:"住宿",8:"银行业务",10:"捐献"}.get(slot,"办理业务")
			_service(list,action,_hire_start if slot == 1 else details)
	if slot == 3 and not host.game.departure_notice.is_empty():
		room.set_facility_quote(host.game.departure_notice)
	if list.get_child_count() == 0:
		_service(list,"办理业务",details)
	if not collector_active and lodging == Lodging.NONE and not (slot in [0, 3, 9] and not counter_allowed):
		_service(list,"离开",host._cancel_facility)
	# The list can grow after wrapping. Keep it within the room row and scroll
	# to the focused action, even on small screens and after a hot-plug.
	counter.actions = list
	if room._live_stage.get_meta("resume_walk", false):
		room._live_stage.remove_meta("resume_walk")
		room.set_dialogue_visible(false)
		counter_allowed = false
	list.minimum_size_changed.connect(counter.fit)
	room.md_counter_slot.resized.connect(counter.fit)
	counter.fit()
	counter.hide()
	if counter_detail != _visit_key(): counter_detail = ""
	room.md_detail = not counter_detail.is_empty()
	room._refresh_stage_chrome()
	_update_counter()


func _visit_key() -> String:
	return str(host.game.get_instance_id()) + "/" + str(host.game.location)


func _service(list: Container, caption: String, action: Callable, disabled := false) -> void:
	var button := Button.new()
	button.text = caption
	button.disabled = disabled
	button.custom_minimum_size = Vector2(0,35)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_flat(button)
	button.add_theme_font_size_override("font_size",18)
	button.add_theme_color_override("font_color",INK)
	_paper_focus(button)
	button.pressed.connect(action)
	list.add_child(button)


func _update_counter() -> void:
	if not is_instance_valid(counter) or not is_instance_valid(host._interior) or not is_instance_valid(host._interior._live_stage): return
	var room = host._interior
	var show_list: bool = counter_allowed and not room.md_detail and room._fac_ledger_panel.visible and room._fac_dialogue.visible
	var stage_active: bool = not show_list and not room.md_detail
	if room._live_stage.is_processing_input() != stage_active:
		room._live_stage.set_process_input(stage_active)
	if menu_open == show_list: return
	menu_open = show_list
	# A captain arriving along the counter can trigger service before
	# pressing Up. Face the clerk, but leave side conversations alone.
	var stage=room._live_stage
	if show_list and host._facility_npc_id.is_empty() and stage.has_actor("captain") and stage.actor_cell("captain").is_equal_approx(Vector2(room._counter_cell(stage))):
		stage._cancel_free_input()
		stage.set_actor_facing("captain",stage._room.get("interact_face","up"))
	room.show_md_counter(show_list)
	counter.visible = show_list
	if show_list and not host._has_gameplay_modal():
		for button: Button in counter.find_children("*","Button",true,false):
			if button.visible and not button.disabled:
				button.grab_focus()
				break


func details() -> void:
	if not is_instance_valid(counter): return
	counter_detail = _visit_key()
	host._interior.md_detail = true
	host._interior._refresh_stage_chrome()
	_update_counter()
	host.get_viewport().gui_release_focus()


func back_at_counter() -> bool:
	if not is_instance_valid(counter) or host._has_gameplay_modal(): return false
	if menu_open and collector_active:
		if collector_back.is_valid(): collector_back.call()
		else: host._cancel_facility()
		return true
	if menu_open and merchant_page >= 0:
		_merchant_lesson(MERCHANT_LESSON.size() if merchant_page == 1 else merchant_page + 1)
		return true
	if menu_open and yard_page >= 0:
		_yard_lesson(YARD_LESSON.size() if yard_page == 1 else yard_page + 1)
		return true
	if menu_open and refit_back.is_valid():
		refit_back.call()
		return true
	if menu_open and repairing:
		_yard_choices()
		return true
	if menu_open and sailing_page >= 0:
		_sailing_lesson(SAILING_LESSON.size() if sailing_page == 1 else sailing_page + 1)
		return true
	if menu_open and lodging != Lodging.NONE:
		match lodging:
			Lodging.LOOKING: _lodging_step(Lodging.LEAD)
			Lodging.LEAD: _finish_inn_lead()
			Lodging.DEFAULT_TIME: _lodging_step(Lodging.CUSTOM_TIME)
			Lodging.CUSTOM_TIME: _lodging_step(Lodging.DEFAULT_TIME)
			Lodging.GOODNIGHT: host._act("inn_stay", "", wake_hour)
			_: _close_lodging()
		return true
	if host._interior.md_detail:
		counter_detail = ""
		host._interior.md_detail = false
		host._interior._refresh_stage_chrome()
	elif menu_open:
		if host._sail_info_available() or (host._facility_slot() == 5 and host.game.current_port_id() == 0):
			return host._cancel_facility()
		counter_allowed = false
		host.get_viewport().gui_release_focus()
		if host._facility_slot() == 10 and host.game.current_port_id() == 0:
			var body: VBoxContainer = host._open_ledger("神父", "ChurchBlessing", Vector2(400, 0))
			host._ledger_text(body, "因父、及子、及圣神之名。阿门。", 18)
			host._ledger_back(body)
	else:
		return false
	_update_counter()
	return true

enum CaptainStep { PROFILE, ASK_NAME, EDIT_NAME, CONFIRM }


func captain_steps(id: String, body: VBoxContainer, prompt: Label, entry: LineEdit, yes: Button, no: Button) -> void:
	var show_step := func(step: int):
		body.set_meta("captain_step",step)
		entry.visible = step == CaptainStep.EDIT_NAME
		prompt.visible = step != CaptainStep.PROFILE or id == "joao"
		prompt.text = ["风起时，便驶向海的尽头。","要更改姓名吗？","请输入船长姓名","准备妥当，开始航程吗？"][step]
		if step == CaptainStep.CONFIRM:
			prompt.text = "%s　·　%s" % [entry.text if not entry.text.strip_edges().is_empty() else Profiles.ROWS[id][1],prompt.text]
		yes.text = ["选择此人","更改姓名","确定姓名","开始航程"][step]
		no.text = ["返回重选","保留原名","取消更改","返回档案"][step]
		if entry.visible:
			entry.grab_focus()
			entry.select_all()
		else:
			yes.grab_focus()
	var back := func():
		match body.get_meta("captain_step"):
			CaptainStep.PROFILE: host._close_port_popup()
			CaptainStep.ASK_NAME:
				entry.text = Profiles.ROWS[id][1]
				show_step.call(CaptainStep.CONFIRM)
			CaptainStep.EDIT_NAME:
				entry.text = Profiles.ROWS[id][1]
				show_step.call(CaptainStep.ASK_NAME)
			CaptainStep.CONFIRM: show_step.call(CaptainStep.PROFILE)
	host._popup_back = back
	no.pressed.connect(back)
	var confirm := func():
		match body.get_meta("captain_step"):
			CaptainStep.PROFILE: show_step.call(CaptainStep.ASK_NAME)
			CaptainStep.ASK_NAME: show_step.call(CaptainStep.EDIT_NAME)
			CaptainStep.EDIT_NAME: show_step.call(CaptainStep.CONFIRM)
			CaptainStep.CONFIRM: host._confirm_captain(id,entry.text)
	yes.pressed.connect(confirm)
	entry.text_submitted.connect(func(_value: String): show_step.call(CaptainStep.CONFIRM))
	show_step.call(CaptainStep.PROFILE)


func profile(body: VBoxContainer, name_field: LineEdit, start: Button, cancel: Button) -> void:
	var grid := host.find_child("CaptainFiles",true,false) as Control
	if is_instance_valid(grid):
		grid.hide()
		host._port_popup.tree_exiting.connect(grid.show, CONNECT_ONE_SHOT)
	host._port_popup.color = Color.TRANSPARENT
	var frame: PanelContainer = body.get_parent()
	frame.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	var dossier := body.get_node("CaptainDossier") as HBoxContainer
	if dossier:
		var words: Control = dossier.get_child(1)
		var sheet := PanelContainer.new()
		sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sheet.add_theme_stylebox_override("panel",_paper())
		dossier.add_child(sheet)
		words.reparent(sheet,false)
	for child in body.get_children():
		if child is HSeparator or (child is Label and child.text == "船长档案"): child.hide()
		elif child is Label: child.add_theme_color_override("font_color",Color.WHITE)
	name_field.add_theme_stylebox_override("normal",_paper())
	for choice in [start,cancel]:
		_flat(choice)
		choice.add_theme_font_size_override("font_size",19)


func dock_prompt(body: VBoxContainer, port_name: String, cancel: Button, dock: Button, inspection := "") -> void:
	var prompt:="要停靠%s吗？" % port_name
	if not inspection.is_empty():prompt+="\n"+inspection
	port_question(body,prompt,cancel,dock)

func port_question(body: VBoxContainer, prompt: String, cancel: Button, confirm: Button) -> void:
	host._port_popup.color = Color.TRANSPARENT
	var frame: PanelContainer = body.get_parent()
	var center: CenterContainer = frame.get_parent()
	center.anchor_top = 0.57
	frame.custom_minimum_size.x = minf(570,host.size.x - 32)
	frame.add_theme_stylebox_override("panel",Parchment.paper())
	var label: Label = body.get_child(0)
	body.get_child(1).hide()
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	body.add_child(line)
	body.move_child(line,0)
	var portrait: TextureRect = host._menu_texture(Profiles.portrait(host.game.captain_id),Vector2(64,78))
	line.add_child(portrait)
	label.reparent(line,false)
	label.text = prompt
	if "\n" in prompt:label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for button in [cancel,confirm]:
		_flat(button)
		button.add_theme_color_override("font_color",INK)
		_paper_focus(button)

var battle
var instruments: PanelContainer
var battle_row: HBoxContainer


func prepare_battle() -> void:
	var root: Node = host._negotiated_battle if is_instance_valid(host._negotiated_battle) else host._body
	var panel := root.find_child("BattleInstruments",true,false) as PanelContainer
	if not is_instance_valid(panel):
		battle = null
		return
	if enabled and panel.get_parent() is HBoxContainer:
		battle_row = panel.get_parent()
		instruments = panel
		battle = battle_row.get_parent()
		while is_instance_valid(battle) and not battle.has_method("_set_command_page"):
			battle = battle.get_parent()
		if not is_instance_valid(battle): return
		panel.reparent(battle._map,false)
		if is_instance_valid(battle._command_tabs): battle._command_tabs.get_child(0).grab_focus()
		panel.add_theme_stylebox_override("panel",_paper())
		panel.custom_minimum_size.x = 222
		panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		panel.offset_left = -238
		panel.offset_right = -12
		panel.offset_bottom = -12
		fit_battle()
	elif not enabled and is_instance_valid(battle_row) and instruments == panel:
		panel.reparent(battle_row,false)
		panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
		panel.remove_theme_stylebox_override("panel")
		panel.custom_minimum_size.x = 284
		battle = null


func fit_battle() -> void:
	if not enabled or not is_instance_valid(battle) or not is_instance_valid(instruments): return
	var expanded: bool = is_instance_valid(battle._command_dock) and battle._command_dock.visible
	var top := -442.0 if expanded else -312.0
	if instruments.offset_top != top: instruments.offset_top = top


func battle_back() -> bool:
	if not enabled or not is_instance_valid(battle): return false
	if is_instance_valid(battle._inspection):
		battle._close_inspection()
		return true
	if is_instance_valid(battle._command_tabs) and battle._command_page != 0:
		battle._set_command_page(0)
		battle._command_tabs.get_child(0).grab_focus()
		return true
	return false
