class_name OfficerAssignmentPanel
extends PanelContainer

signal action_requested(action_id: String, payload: Dictionary)

const InteriorSkin := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Portraits := preload("res://character_portraits.gd")
const ATTRS := ["统率力", "航海术", "知识", "直觉", "勇气", "剑术", "魅力", "运气"]
const SKILLS := ["测量", "制图", "炮术", "会计", "交涉", "操帆"]
const TABS := ["舰队任命", "航海士一览", "招募酒馆来客"]

enum Page { APPOINTMENTS, ROSTER, RECRUIT }

var _page := Page.APPOINTMENTS
var _data := {}
var _selected: Dictionary[int, String] = {}
var _active: Dictionary = {}
var _choosing_captain := false
var _tabs: Array[Button] = []
var _list_header: Label
var _list: VBoxContainer
var _list_scroll: ScrollContainer
var _profile: VBoxContainer
var _actions: HBoxContainer
var _feedback_box: PanelContainer


func _ready() -> void:
	if theme == null and not has_theme_stylebox("panel", "LedgerPanel"):
		theme = InteriorSkin.build_theme()
	theme_type_variation = "WoodFramePanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build()
	_refresh()


## The tavern and lodging shortcuts pass recruiting = true.
func open_roster(snapshot: Dictionary, recruiting := false, officer_id := "") -> void:
	_page = Page.RECRUIT if recruiting else Page.APPOINTMENTS
	_selected[_page] = officer_id
	_choosing_captain = false
	populate(snapshot)


## Rebind after dispatch. In particular, rebind after declined recruit attempts.
func populate(snapshot: Dictionary) -> void:
	_data = snapshot.duplicate(true)
	if is_node_ready():
		_refresh()


func set_tab(page: Page) -> void:
	_page = page
	_choosing_captain = false
	if is_node_ready():
		_list_scroll.scroll_vertical = 0
		_refresh()


func _build() -> void:
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	add_child(layout)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	layout.add_child(top)
	var plaque := PanelContainer.new()
	plaque.theme_type_variation = "HangingPlaque"
	top.add_child(plaque)
	var title := _label(plaque, "航海士名册", 20, InteriorSkin.COL_GOLD_HI)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.custom_minimum_size.x = 142
	for page in TABS.size():
		var button := _button(top, TABS[page], 46)
		button.name = "OfficerTab%d" % page
		button.pressed.connect(set_tab.bind(page))
		_tabs.append(button)
	var close := _button(top, "关闭", 46, 62)
	close.name = "CloseOfficerRoster"
	close.pressed.connect(func(): action_requested.emit("close", {}))

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 8)
	layout.add_child(columns)
	var registry := _ledger(columns, "OfficerRegistry")
	registry.custom_minimum_size.x = 250
	var rail := VBoxContainer.new()
	rail.add_theme_constant_override("separation", 6)
	registry.add_child(rail)
	_list_header = _label(rail, "", 16, InteriorSkin.COL_CRIMSON)
	_list_header.name = "OfficerListHeading"
	_list_scroll = _scroll(rail)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	_list_scroll.add_child(_list)

	var detail := _ledger(columns, "OfficerDossier")
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var desk := VBoxContainer.new()
	desk.add_theme_constant_override("separation", 7)
	detail.add_child(desk)
	var dossier_scroll := _scroll(desk)
	dossier_scroll.name = "DossierScroll"
	_profile = VBoxContainer.new()
	_profile.name = "OfficerData"
	_profile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_profile.add_theme_constant_override("separation", 5)
	dossier_scroll.add_child(_profile)
	_actions = HBoxContainer.new()
	_actions.name = "OfficerActions"
	_actions.add_theme_constant_override("separation", 5)
	desk.add_child(_actions)

	_feedback_box = PanelContainer.new()
	_feedback_box.name = "RecruitFeedback"
	_feedback_box.theme_type_variation = "InsetPanel"
	desk.add_child(_feedback_box)


func _refresh() -> void:
	var people: Array = _data.get("candidates" if _page == Page.RECRUIT else "members", [])
	var preferred: String = _selected.get(_page, "")
	# A tavern visit opens on a person actually in the room when one is present.
	_active = {}
	if not preferred.is_empty():
		for person: Dictionary in people:
			if person.id == preferred:
				_active = person
				break
	if _active.is_empty() and not people.is_empty():
		_active = people[0]
		if _page == Page.RECRUIT:
			for person: Dictionary in people:
				if person.recruitable:
					_active = person
					break
		_selected[_page] = _active.id
	for index in _tabs.size():
		_tabs[index].theme_type_variation = "ActiveParchmentButton" if index == _page else ""
	_list_header.text = "%s来客 · %d" % [_data.get("port_name", "本港"), people.size()] if _page == Page.RECRUIT else (
		"在册航海士   %d / %d" % [int(_data.get("count", 0)), int(_data.get("limit", 30))])
	_clear(_list)
	for person: Dictionary in people:
		_person_button(person)
	_refresh_profile()
	_refresh_actions()
	_refresh_feedback()


func _person_button(person: Dictionary) -> void:
	var selected: bool = person.id == _active.get("id", "")
	var button := _button(_list, "", 64)
	button.name = "Officer_" + str(person.id)
	button.tooltip_text = "%s · %s" % [person.name, person.role]
	button.theme_type_variation = "ActiveParchmentButton" if selected else ""
	button.pressed.connect(func():
		_selected[_page] = person.id
		_choosing_captain = false
		_refresh()
	)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 7)
	button.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8
	row.offset_right = -8
	row.offset_top = 5
	row.offset_bottom = -5
	_portrait(row, person, Vector2(40, 48))
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 2)
	row.add_child(words)
	var identity := HBoxContainer.new()
	identity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_child(identity)
	var full_name := _label(identity, person.name, 15, InteriorSkin.COL_INK)
	full_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	full_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	full_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge(identity, person.role, person.role_id != "reserve", 11)
	_label(words, "航 %d   战 %d   商 %d%s" % [person.nav_lv, person.combat_lv, person.trade_lv,
		"*" if person.derived.has("trade_lv") else ""], 12, InteriorSkin.COL_SEPIA)


func _refresh_profile() -> void:
	_clear(_profile)
	if _active.is_empty():
		var empty := "此时本港暂无可会见的来客。" if _page == Page.RECRUIT else "舰队尚无航海士档案。"
		_label(_profile, empty, 16, InteriorSkin.COL_SEPIA).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return
	var person := _active
	var derived: Dictionary = person.derived
	var identity := PanelContainer.new()
	identity.theme_type_variation = "InsetPanel"
	_profile.add_child(identity)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	identity.add_child(header)
	var portrait_frame := PanelContainer.new()
	portrait_frame.add_theme_stylebox_override("panel", InteriorSkin.make_9slice("frame_wood_brass_9slice", 8, 8, 8, 8, 4, 4, 4, 4))
	header.add_child(portrait_frame)
	var portrait := _portrait(portrait_frame, person, Vector2(80, 96))
	portrait.name = "DossierPortrait"
	var summary := VBoxContainer.new()
	summary.alignment = BoxContainer.ALIGNMENT_CENTER
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.add_theme_constant_override("separation", 3)
	header.add_child(summary)
	var full_name := _label(summary, person.name, 25, InteriorSkin.COL_CRIMSON)
	full_name.name = "OfficerName"
	full_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	full_name.tooltip_text = person.name
	var age := "%d 岁%s" % [person.age, "*" if derived.has("age") else ""]
	var origin := _label(summary, "国籍 %s    年龄 %s" % [person.nationality, age], 15, InteriorSkin.COL_SEPIA)
	origin.name = "OfficerOrigin"
	origin.tooltip_text = str(derived.get("age", origin.text))
	var post := HBoxContainer.new()
	summary.add_child(post)
	_badge(post, person.role, true, 13)
	var vessel := _label(post, str(person.get("venue", person.ship_name)), 15, InteriorSkin.COL_INK)
	vessel.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vessel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vessel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vessel.tooltip_text = vessel.text
	var loyalty_label := "忠诚" if person.already_joined else "好感"
	var terms := _label(summary, "%s %d / 100    月薪 %d 金币" % [loyalty_label, person.loyalty, person.salary], 15, InteriorSkin.COL_SEPIA)
	terms.name = "OfficerTerms"

	var levels := HBoxContainer.new()
	levels.name = "OfficerLevels"
	levels.add_theme_constant_override("separation", 5)
	_profile.add_child(levels)
	_level(levels, "航海 Lv", int(person.nav_lv), str(derived.get("nav_lv", "")))
	_level(levels, "战斗 Lv", int(person.combat_lv), str(derived.get("combat_lv", "")))
	_level(levels, "商业 Lv", int(person.trade_lv), str(derived.get("trade_lv", "")))

	if not derived.is_empty():
		terms.text += "　* 推算值"

	var abilities := CenterContainer.new()
	_profile.add_child(abilities)
	var radar := Control.new()
	radar.name = "OfficerRadar"
	radar.custom_minimum_size = Vector2(128, 128) if get_viewport_rect().size.aspect() < 1.98 else Vector2(104, 104)
	radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radar.draw.connect(_draw_radar.bind(radar, person.attrs))
	abilities.add_child(radar)
	var grid := GridContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.name = "OfficerAbilities"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 196)
	grid.add_theme_constant_override("v_separation", 5)
	abilities.add_child(grid)
	# Read down the left and right sides in the same order as the compass axes.
	for key: String in ["统率力", "航海术", "运气", "知识", "魅力", "直觉", "剑术", "勇气"]:
		_ability(grid, key, int(person.attrs[key]), str(derived.get(key, "")))

	var skills := HBoxContainer.new()
	skills.name = "OfficerSkills"
	skills.add_theme_constant_override("separation", 5)
	_profile.add_child(skills)
	_label(skills, "特技", 15, InteriorSkin.COL_CRIMSON).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for key: String in SKILLS:
		var known := bool(person.skills[key])
		var key_caption := "%s%s" % [key, "*" if derived.has(key) else ""]
		var badge := _badge(skills, "%s %s" % ["已习" if known else "未习", key_caption], known, 12)
		badge.tooltip_text = key_caption + (" · " + str(derived[key]) if derived.has(key) else "")


func _level(parent: Control, caption: String, value: int, estimate: String) -> void:
	var panel := PanelContainer.new()
	panel.theme_type_variation = "InsetPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var row := HBoxContainer.new()
	panel.add_child(row)
	_label(row, caption + ("*" if not estimate.is_empty() else ""), 14, InteriorSkin.COL_SEPIA).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(row, str(value), 16, InteriorSkin.COL_INK)
	panel.tooltip_text = estimate


func _draw_radar(chart: Control, attrs: Dictionary) -> void:
	var center := chart.size * 0.5
	var radius := minf(center.x, center.y) - 12.0
	var rim := PackedVector2Array()
	var values := PackedVector2Array()
	var font := chart.get_theme_default_font()
	for i in ATTRS.size():
		var axis := Vector2.UP.rotated(TAU * i / ATTRS.size())
		rim.append(axis * radius)
		values.append(center + axis * radius * clampf(float(attrs[ATTRS[i]]) / 100.0, 0.0, 1.0))
		chart.draw_line(center, center + axis * radius, Color(InteriorSkin.COL_BRONZE, 0.42), 1, true)
		var anchor := center + axis * (radius + 7) + Vector2(-7, 5)
		chart.draw_string(font, anchor, ATTRS[i].left(1), HORIZONTAL_ALIGNMENT_CENTER, 14, 12, InteriorSkin.COL_INK)
	rim.append(rim[0])
	for level in range(1, 5):
		var ring := PackedVector2Array()
		for point in rim:
			ring.append(center + point * level / 4.0)
		chart.draw_polyline(ring, Color(InteriorSkin.COL_BRONZE, 0.8 if level == 4 else 0.35), 1, true)
	if not Geometry2D.triangulate_polygon(values).is_empty():
		chart.draw_colored_polygon(values, Color(InteriorSkin.COL_GREEN, 0.38))
	for point in values:
		chart.draw_circle(point, 2.3, InteriorSkin.COL_CRIMSON)
	values.append(values[0])
	chart.draw_polyline(values, InteriorSkin.COL_GREEN, 1.6, true)


func _ability(parent: Control, key: String, value: int, estimate: String) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.x = 108
	row.tooltip_text = estimate
	parent.add_child(row)
	var label := _label(row, key, 15, InteriorSkin.COL_SEPIA)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var number := _label(row, "%d%s" % [value, "*" if not estimate.is_empty() else ""], 16, InteriorSkin.COL_GREEN if value > 80 else InteriorSkin.COL_INK)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _refresh_actions() -> void:
	_clear(_actions)
	_actions.visible = _page != Page.ROSTER and not _active.is_empty()
	if not _actions.visible:
		return
	if _page == Page.RECRUIT:
		_recruit_actions()
		return
	var available := bool(_data.get("can_assign", false))
	var assignable: bool = available and _active.role_id != "admiral"
	var escorts: Array = _data.get("ships", []).filter(func(ship: Dictionary): return ship.id != "flagship")
	if _choosing_captain and assignable and not escorts.is_empty():
		_captain_picker(escorts)
		return
	var captain := _button(_actions, "舰长（选船）", 46, 112)
	captain.name = "AppointCaptain"
	captain.disabled = not assignable or escorts.is_empty()
	if escorts.is_empty():
		captain.tooltip_text = "需要一艘僚船才能任命舰长"
	captain.pressed.connect(func():
		_choosing_captain = true
		_refresh_actions()
	)
	for post in [["vice", "副官"], ["accountant", "会计"], ["navigator", "首席航海士"]]:
		var command := _button(_actions, post[1], 46)
		command.name = "Appoint_" + str(post[0])
		command.disabled = not assignable or _active.role_id == post[0]
		if post[0] == "vice":
			command.tooltip_text = "任命旗舰副官，协助提督研判海况"
		command.pressed.connect(_assign.bind(str(post[0]), "flagship"))
	var relieve := _button(_actions, "卸任候补", 46)
	relieve.name = "RelieveOfficer"
	relieve.disabled = not assignable or _active.role_id == "reserve"
	relieve.pressed.connect(func(): action_requested.emit("relieve_officer", {"officer_id": _active.id}))
	var crew := _button(_actions, "船员分工", 46)
	crew.name = "CrewAllocationShortcut"
	crew.disabled = not available
	crew.pressed.connect(func(): action_requested.emit("crew_allocation", {}))


func _captain_picker(escorts: Array) -> void:
	var ships := OptionButton.new()
	ships.name = "CaptainVessel"
	ships.fit_to_longest_item = false
	ships.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ships.custom_minimum_size.y = 46
	ships.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ships.get_popup().add_theme_constant_override("v_separation", 24)
	for ship: Dictionary in escorts:
		ships.add_item(ship.name)
		ships.set_item_metadata(ships.item_count - 1, ship.id)
	_actions.add_child(ships)
	var commit := _button(_actions, "确认任命舰长", 46, 126)
	commit.name = "ConfirmCaptain"
	commit.theme_type_variation = "CrimsonButton"
	commit.pressed.connect(func():
		_choosing_captain = false
		_assign("captain", str(ships.get_selected_metadata()))
	)
	var cancel := _button(_actions, "取消", 46, 66)
	cancel.pressed.connect(func():
		_choosing_captain = false
		_refresh_actions()
	)


func _assign(post: String, vessel: String) -> void:
	action_requested.emit("assign_crew_officer", {"officer_id": _active.id, "post": post, "vessel_id": vessel})


func _recruit_actions() -> void:
	var can_recruit := bool(_active.recruitable)
	var treat := str(_active.treat_action)
	if not treat.is_empty():
		var drink := _button(_actions, "请喝一杯 · %d 金币" % int(_active.drink_cost), 46)
		drink.name = "TreatOfficer"
		drink.disabled = not can_recruit
		drink.pressed.connect(_request_recruit.bind(treat))
	var chart := str(_active.get("chart_action", ""))
	if not chart.is_empty():
		var chart_button := _button(_actions, "购买藏宝图 · 1000 金币", 46)
		chart_button.tooltip_text = str(_active.chart_name)
		chart_button.pressed.connect(_request_recruit.bind(chart))
	var invite := _button(_actions, "邀请入伙" if can_recruit else "请到%s邀请" % _active.venue, 46)
	invite.name = "InviteOfficer"
	invite.theme_type_variation = "CrimsonButton"
	invite.disabled = not can_recruit
	invite.pressed.connect(_request_recruit.bind(str(_active.recruit_action)))


func _request_recruit(action: String) -> void:
	action_requested.emit(action, {"officer_id": _active.id})


func _refresh_feedback() -> void:
	_clear(_feedback_box)
	var feedback: Dictionary = _data.get("feedback", {})
	_feedback_box.visible = not feedback.is_empty()
	if feedback.is_empty():
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	_feedback_box.add_child(row)
	var face := feedback.duplicate()
	face.id = feedback.officer_id
	face.name = feedback.speaker
	_portrait(row, face, Vector2(40, 48)).name = "RecruitFeedbackPortrait"
	var text_box := VBoxContainer.new()
	text_box.alignment = BoxContainer.ALIGNMENT_CENTER
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_theme_constant_override("separation", 1)
	row.add_child(text_box)
	_label(text_box, feedback.speaker, 15, InteriorSkin.COL_GREEN if feedback.ok else InteriorSkin.COL_CRIMSON).name = "RecruitFeedbackSpeaker"
	var message := _label(text_box, feedback.message, 14, InteriorSkin.COL_INK)
	message.name = "RecruitFeedbackText"
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _portrait(parent: Control, person: Dictionary, minimum: Vector2) -> TextureRect:
	var portrait := TextureRect.new()
	var path := str(person.get("portrait_path", ""))
	var texture: Texture2D
	if not path.is_empty() and not path.ends_with("generated_layers.png") and ResourceLoader.exists(path, "Texture2D"):
		texture = load(path) as Texture2D
	if not Portraits.is_portrait(texture):
		texture = Portraits.for_officer(person)
	if not Portraits.is_portrait(texture):
		texture = Portraits.for_person(str(person.name))
	portrait.texture = texture
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.custom_minimum_size = minimum
	portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	parent.add_child(portrait)
	return portrait


func _badge(parent: Control, caption: String, known: bool, font_size: int) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#e8cb87") if known else Color("#ded0ac")
	style.border_color = InteriorSkin.COL_BRONZE if known else Color("#b8a27d")
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.set_content_margin(SIDE_LEFT, 6)
	style.set_content_margin(SIDE_RIGHT, 6)
	style.set_content_margin(SIDE_TOP, 2)
	style.set_content_margin(SIDE_BOTTOM, 2)
	chip.add_theme_stylebox_override("panel", style)
	parent.add_child(chip)
	_label(chip, caption, font_size, InteriorSkin.COL_INK if known else InteriorSkin.COL_SEPIA)
	return chip


func _ledger(parent: Control, node_name: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.theme_type_variation = "LedgerPanel"
	panel.add_theme_stylebox_override("panel", InteriorSkin.make_9slice("panel_ledger_page", 22, 16, 16, 16, 16, 9, 10, 9))
	parent.add_child(panel)
	return panel


func _scroll(parent: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	parent.add_child(scroll)
	return scroll


func _clear(host: Control) -> void:
	for child in host.get_children():
		host.remove_child(child)
		child.queue_free()


func _button(parent: Control, caption: String, height: int, width := 0) -> Button:
	var button := Button.new()
	button.text = caption
	button.tooltip_text = caption
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.custom_minimum_size = Vector2(width, height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL if width == 0 else Control.SIZE_FILL
	button.add_theme_font_size_override("font_size", 14)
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
