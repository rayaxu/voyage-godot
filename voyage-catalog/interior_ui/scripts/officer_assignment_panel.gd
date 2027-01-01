class_name OfficerAssignmentPanel
extends PanelContainer

signal action_requested(action_id: String, payload: Dictionary)

const DeckDuties := preload("res://deck_duties.gd")
var _duty:="vice"
const Digits := preload("res://fonts/md_digits.gd")
const InteriorSkin := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Portraits := preload("res://character_portraits.gd")
const Tiles := preload("res://md_counter_tiles.gd")
const Paper := preload("res://interior_ui/scripts/md_parchment.gd")
# JP dossier fills its two columns top to bottom. The last cell is the admiral's rank.
const ATTRS := [["统率力", "lead"], ["勇气", "courage"], ["航海术", "nav"], ["剑术", "sword"],
	["知识", "know"], ["魅力", "charm"], ["直觉", "intuition"]]
const SKILLS := [["测量", "survey"], ["制图", "chart"], ["炮术", "gunnery"],
	["会计", "account"], ["交涉", "negotiate"], ["操帆", "sail"]]
const DOSSIER_PAGES := ["能力", "爵位与名声", "职务表"]
const TABS := ["舰队任命", "航海士一览", "招募酒馆来客"]

enum Page { APPOINTMENTS, ROSTER, RECRUIT }

var _page := Page.APPOINTMENTS
var _dossier_page := 0
var _dossier_tabs: Array[Button] = []
var _legend_button: Button
var _legend_open := false
var _dossier_scroll: ScrollContainer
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
	add_theme_stylebox_override("panel", Paper.inset(23, 15))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build()
	_refresh()


## The tavern and lodging shortcuts pass recruiting = true.
func open_roster(snapshot: Dictionary, recruiting := false, officer_id := "") -> void:
	_page = Page.RECRUIT if recruiting else Page.APPOINTMENTS
	_dossier_page = 0 if recruiting else 2
	_legend_open = false
	_selected[_page] = officer_id
	_choosing_captain = false
	populate(snapshot)


## Rebind after dispatch. In particular, rebind after declined recruit attempts.
func populate(snapshot: Dictionary) -> void:
	_data = snapshot.duplicate(true)
	if is_node_ready():
		_refresh()


func set_tab(page: Page) -> void:
	if page!=Page.RECRUIT and _page!=Page.RECRUIT and not _active.is_empty():
		_selected[page]=_active.id
	_dossier_page=2 if page==Page.APPOINTMENTS else 0
	_page = page
	_legend_open = false
	_choosing_captain = false
	if is_node_ready():
		_list_scroll.scroll_vertical = 0
		_refresh()


func cycle_roster_page(step: int) -> bool:
	if _tabs.is_empty() or not is_visible_in_tree(): return false
	set_tab(posmod(_page + step, _tabs.size()) as Page)
	_tabs[_page].grab_focus()
	return true


func cycle_dossier_page(step: int) -> bool:
	if _active.is_empty() or not is_node_ready() or not is_visible_in_tree():
		return false
	_set_dossier_page(posmod(_dossier_page + step, DOSSIER_PAGES.size() if _page==Page.APPOINTMENTS else 2))
	_dossier_tabs[_dossier_page].grab_focus()
	return true


func _set_dossier_page(index: int) -> void:
	_dossier_page = index
	_choosing_captain=false
	_legend_open = false
	_dossier_scroll.scroll_vertical = 0
	_refresh_profile()
	_refresh_actions()


func _build() -> void:
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	add_child(layout)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	layout.add_child(top)
	var title := _label(top, "航海士名册", 16, Paper.INK)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.custom_minimum_size.x = 142
	for page in TABS.size():
		var button := _button(top, TABS[page], 46)
		button.name = "OfficerTab%d" % page
		button.pressed.connect(set_tab.bind(page))
		_tabs.append(button)
	var close := _button(top, "关闭", 46, 70)
	close.name = "CloseOfficerRoster"
	close.pressed.connect(func(): action_requested.emit("close", {}))

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 32)
	layout.add_child(columns)
	var registry := _ledger(columns, "OfficerRegistry")
	registry.custom_minimum_size.x = 222
	var rail := VBoxContainer.new()
	rail.add_theme_constant_override("separation", 6)
	registry.add_child(rail)
	_list_header = _label(rail, "", 16, InteriorSkin.COL_CRIMSON)
	_list_header.name = "OfficerListHeading"
	_list_scroll = _scroll(rail)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 7)
	_list_scroll.add_child(_list)

	var detail := _ledger(columns, "OfficerDossier")
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var desk := VBoxContainer.new()
	desk.add_theme_constant_override("separation", 7)
	detail.add_child(desk)
	var sheet_tabs := HBoxContainer.new()
	sheet_tabs.name = "OfficerDossierTabs"
	sheet_tabs.add_theme_constant_override("separation", 4)
	desk.add_child(sheet_tabs)
	for index in DOSSIER_PAGES.size():
		var tab := _button(sheet_tabs, DOSSIER_PAGES[index], 34)
		tab.name = "OfficerDossierTab%d" % index
		tab.pressed.connect(_set_dossier_page.bind(index))
		_dossier_tabs.append(tab)
	_legend_button = _button(sheet_tabs, "图例", 34, 64)
	_legend_button.name = "OfficerLegendButton"
	_legend_button.tooltip_text = "显示或收起本页图标的文字说明"
	_legend_button.pressed.connect(_toggle_legend)
	_dossier_scroll = _scroll(desk)
	_dossier_scroll.name = "DossierScroll"
	_profile = VBoxContainer.new()
	_profile.name = "OfficerData"
	_profile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_profile.add_theme_constant_override("separation", 5)
	_dossier_scroll.add_child(_profile)
	_actions = HBoxContainer.new()
	_actions.name = "OfficerActions"
	_actions.add_theme_constant_override("separation", 5)
	desk.add_child(_actions)

	_feedback_box = PanelContainer.new()
	_feedback_box.name = "RecruitFeedback"
	_feedback_box.theme_type_variation = "InsetPanel"
	desk.add_child(_feedback_box)


func add_payroll(callback: Callable) -> void:
	var top := _tabs[0].get_parent() as HBoxContainer
	var button := _button(top, "航海士薪金", 46, 124)
	button.name = "OfficerWagesButton"
	button.pressed.connect(callback)
	top.move_child(button, _tabs.back().get_index() + 1)


func _refresh() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	var restore := is_instance_valid(focus) and (_list.is_ancestor_of(focus) or _actions.is_ancestor_of(focus))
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
		_tab_ink(_tabs[index], index == _page)
	_list_header.text = "%s来客 · %d" % [_data.get("port_name", "本港"), people.size()] if _page == Page.RECRUIT else (
		"在册航海士   %d / %d" % [int(_data.get("count", 0)), int(_data.get("limit", preload("res://recruit_roster.gd").MAX_OFFICERS))])
	_clear(_list)
	for person: Dictionary in people:
		_person_button(person)
	_refresh_profile()
	_refresh_actions()
	_refresh_feedback()
	if restore and not _active.is_empty():
		var selected := _list.get_node_or_null("Officer_" + str(_active.id)) as Button
		if selected:
			# New buttons still sit at y=0 until the list is laid out. Let
			# follow_focus run once, after the new positions are known.
			_list_scroll.follow_focus = false
			selected.grab_focus()
			if not get_tree().process_frame.is_connected(_reveal_current):
				get_tree().process_frame.connect(_reveal_current, CONNECT_ONE_SHOT)


func _reveal_current() -> void:
	if not is_inside_tree(): return
	_list_scroll.follow_focus = true
	var current := get_viewport().gui_get_focus_owner()
	if current != null and current.get_parent() == _list:
		_list_scroll.ensure_control_visible(current)


# Selecting an existing officer changes the dossier and commands. Keep
# the list rows, their focus and the portrait textures until data changes.
func _select_person(person: Dictionary) -> void:
	var previous := str(_active.get("id",""))
	for key: String in [previous, str(person.id)]:
		if key.is_empty(): continue
		var row := _list.get_node_or_null("Officer_" + key) as Button
		if row:
			var background := row.get_theme_stylebox("normal") as StyleBoxFlat
			if background:
				background.bg_color = Color("#ded68c") if key == person.id else Color.TRANSPARENT
	_selected[_page] = person.id
	_active = person
	var selected := _list.get_node_or_null("Officer_" + str(person.id)) as Button
	if selected:
		if not selected.has_focus() and selected.focus_mode != Control.FOCUS_NONE:
			selected.grab_focus()
		if not get_tree().process_frame.is_connected(_reveal_current):
			get_tree().process_frame.connect(_reveal_current, CONNECT_ONE_SHOT)
	_legend_open = false
	_choosing_captain = false
	_refresh_profile()
	_refresh_actions()
	_refresh_feedback()


func _person_button(person: Dictionary) -> void:
	var selected: bool = person.id == _active.get("id", "")
	var button := _button(_list, "", 64)
	button.name = "Officer_" + str(person.id)
	button.tooltip_text = "%s · %s" % [person.name, person.role]
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#ded68c") if selected else Color.TRANSPARENT
	button.add_theme_stylebox_override("normal", fill)
	var hover := fill.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#e7dc96")
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.pressed.connect(_select_person.bind(person))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 7)
	button.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 16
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
	var full_name := _label(words, person.name, 16, InteriorSkin.COL_INK)
	full_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	full_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	full_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label(words, person.role, 12, InteriorSkin.COL_SEPIA)


func _refresh_profile() -> void:
	_clear(_profile)
	_profile.add_theme_constant_override("separation", 5)
	for index in _dossier_tabs.size():
		var tab := _dossier_tabs[index]
		tab.disabled = _active.is_empty()
		tab.visible = index!=2 or _page==Page.APPOINTMENTS
		_tab_ink(tab, index == _dossier_page)
	_legend_button.visible = _dossier_page!=2
	_legend_button.disabled = _active.is_empty() or (_dossier_page == 1 and _active.role_id != "admiral")
	_legend_button.text = "收起" if _legend_open else "图例"
	if _active.is_empty():
		var empty := "此时本港暂无可会见的来客。" if _page == Page.RECRUIT else "舰队尚无航海士档案。"
		_label(_profile, empty, 16, InteriorSkin.COL_SEPIA).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return
	var person := _active
	var derived: Dictionary = person.derived
	if _dossier_page==2:
		_dossier_scroll.scroll_vertical=0
		_show_deck(person)
		return
	_profile_identity(person, derived)
	_dossier_scroll.scroll_vertical = 0
	if _legend_open and not _legend_button.disabled:
		_build_legend(person, derived)
	elif _dossier_page == 0:
		_ability_page(person, derived)
	else:
		_reputation_page(person)


func _profile_identity(person: Dictionary, derived: Dictionary) -> void:
	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 86
	header.add_theme_constant_override("separation", 12)
	_profile.add_child(header)
	_portrait(header, person, Vector2(65, 76)).name = "DossierPortrait"
	var summary := VBoxContainer.new()
	summary.alignment = BoxContainer.ALIGNMENT_CENTER
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.add_theme_constant_override("separation", 5)
	header.add_child(summary)
	var full_name := _label(summary, person.name, 16, InteriorSkin.COL_INK)
	full_name.name = "OfficerName"
	full_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	full_name.tooltip_text = person.name
	var origin := _label(summary, "%d 岁　出身 %s" % [person.age, person.nationality], 16, InteriorSkin.COL_INK)
	origin.name = "OfficerOrigin"
	origin.mouse_filter = Control.MOUSE_FILTER_PASS
	origin.tooltip_text = str(derived.get("age", origin.text))
	var duty := str(person.get("venue", person.ship_name))
	var allegiance := "忠诚" if person.already_joined else "好感"
	var terms := _label(summary, "%s · %s　%s %d　月薪 %d 金币" % [duty, person.role, allegiance, person.loyalty, person.salary],
		16, InteriorSkin.COL_INK)
	terms.name = "OfficerTerms"
	terms.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	terms.mouse_filter = Control.MOUSE_FILTER_PASS
	terms.tooltip_text = "%s · %s　%s %d / 100　月薪 %d 金币" % [duty, person.role,
		"忠诚" if person.already_joined else "好感", person.loyalty, person.salary]


func _ability_page(person: Dictionary, derived: Dictionary) -> void:
	var ledger := HBoxContainer.new()
	ledger.add_theme_constant_override("separation", 24)
	_profile.add_child(ledger)
	var folio := _section(ledger, "OfficerTraining")
	var abilities := _section(ledger, "OfficerAbilities")
	abilities.size_flags_stretch_ratio = 1.6
	var levels := _section(folio, "OfficerLevels")
	levels.add_theme_constant_override("separation", 7)
	folio.add_theme_constant_override("separation", 12)
	_readout(levels, "航海等级 / 经验", "%d / %d" % [person.nav_lv,person.get("nav_xp",0)],
		"nav_lv", str(derived.get("nav_lv", ""))).name = "NavLevelXP"
	_readout(levels, "战斗等级 / 经验", "%d / %d" % [person.combat_lv,person.get("combat_xp",0)],
		"battle_lv", str(derived.get("combat_lv", ""))).name = "CombatLevelXP"

	var slots := _readout_grid(folio, 3, 7)
	slots.name = "OfficerSkills"
	for skill in SKILLS:
		var key: String = skill[0]
		var known := bool(person.skills[key])
		var tile := Tiles.icon(skill[1] if known else "unlearned", 2.0)
		tile.name = "Skill_" + str(skill[1])
		tile.custom_minimum_size.y = 48
		tile.mouse_filter = Control.MOUSE_FILTER_PASS
		tile.tooltip_text = _skill_help(key, known, derived)
		slots.add_child(tile)

	var stats := _readout_grid(abilities, 2, 24)
	stats.add_theme_constant_override("v_separation", 15)
	for row in ATTRS:
		var key: String = row[0]
		var value := int(person.attrs[key])
		var number := _readout(stats, key, str(value), row[1], str(derived.get(key, "")),
			"", 22, true)
		number.name = "Ability_" + str(row[1])
		Digits.readout(number, 16, value > 80)
		number.custom_minimum_size.x = 48
		var glyph := number.get_parent().get_child(0) as TextureRect
		glyph.custom_minimum_size = Vector2(36, 24)
	if person.role_id == "admiral":
		var status: Dictionary = _data.get("admiral_status", {})
		var rank := _label(stats, "爵位　" + str(status.get("rank", "无")), 16, InteriorSkin.COL_INK)
		rank.name = "AbilityRank"
		rank.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _reputation_page(person: Dictionary) -> void:
	var desk := HBoxContainer.new()
	desk.name = "OfficerReputation"
	desk.add_theme_constant_override("separation", 40)
	_profile.add_child(desk)
	var data: Dictionary = _data.get("admiral_status", {})
	if person.role_id != "admiral" or data.is_empty():
		var service := _section(desk, "OfficerService")
		_label(service, "爵位与名声　—", 15, InteriorSkin.COL_INK)
		return

	var account := _section(desk, "OfficerAccount")
	account.add_theme_constant_override("separation", 6)
	_readout(account, "当前效力国", str(data.get("allegiance", "未登记")), "", "", "效力").name = "OfficerAllegiance"
	_readout(account, "爵位", str(data.get("rank", "无")), "", "", "爵位").name = "OfficerRank"
	var cash := int(data.get("cash",0))
	const INGOT := preload("res://md_purse.gd").INGOT
	_readout(account, "随身金币", str(cash % INGOT), "coins").name = "OfficerCash"
	@warning_ignore("integer_division")
	_readout(account, "随身金锭，每块折一万金币", str(cash / INGOT), "ingot").name = "OfficerIngots"
	_readout(account, "存款", str(data.get("bank", "—")), "bank").name = "OfficerBank"

	var fame := _section(desk, "OfficerFame", "名声")
	fame.add_theme_constant_override("separation", 6)
	var totals: Dictionary = data.get("fame", {})
	_readout(fame, "贸易名声", str(totals.get("trade", "—")), "trade_fame").name = "OfficerTradeFame"
	_readout(fame, "海盗名声", str(totals.get("piracy", "—")), "pirate_fame").name = "OfficerPiracyFame"
	_readout(fame, "冒险名声", str(totals.get("adventure", "—")), "adventure_fame").name = "OfficerAdventureFame"

	var contributions := _section(desk, "OfficerContributions", "各国贡献")
	contributions.size_flags_stretch_ratio = 1.12
	for country: Dictionary in data.get("contributions", []):
		var entry := _readout(contributions, str(country.name), str(country.value), "", "", str(country.name), 18, true)
		var badge := TextureRect.new()
		badge.name = "Crest_%s" % country.name
		badge.texture = preload("res://merchant_crests.gd").texture("self", int(country.get("nation",-1)))
		badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		badge.custom_minimum_size = Vector2(18,18)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		entry.get_parent().add_child(badge)
		entry.get_parent().move_child(badge,0)
		entry.get_parent().get_child(1).custom_minimum_size.x=52


func _toggle_legend() -> void:
	_legend_open = not _legend_open
	_refresh_profile()
	if not _legend_open:
		_dossier_scroll.scroll_vertical = 0


func _build_legend(person: Dictionary, derived: Dictionary) -> void:
	var legend := _section(_profile, "OfficerLegend", "图例")
	var items := _readout_grid(legend, 4, 10)
	items.add_theme_constant_override("v_separation", 8)
	if _dossier_page == 0:
		for entry in [["航海等级 / 经验", "nav_lv"], ["战斗等级 / 经验", "battle_lv"]]+ATTRS:
			_legend_entry(items, entry[0], entry[1])
		_legend_entry(items, "运气　%d" % int(person.attrs["运气"]), "luck")
		for skill in SKILLS:
			_legend_entry(items, _skill_help(skill[0], bool(person.skills[skill[0]]), derived).get_slice("\n", 0),
				skill[1] if person.skills[skill[0]] else "unlearned")
	else:
		for entry in [["金币", "coins"], ["金锭（万）", "ingot"], ["存款", "bank"], ["贸易名声", "trade_fame"],
				["海盗名声", "pirate_fame"], ["冒险名声", "adventure_fame"]]:
			_legend_entry(items, entry[0], entry[1])
	_dossier_scroll.ensure_control_visible.call_deferred(legend)


func _legend_entry(parent: Control, caption: String, icon: String) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	if not icon.is_empty():
		row.add_child(Tiles.icon(icon))
	_label(row, caption, 16, InteriorSkin.COL_INK).vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _skill_help(key: String, known: bool, derived: Dictionary) -> String:
	return key + (" · 已习" if known else " · 未习") + ("\n" + str(derived[key]) if derived.has(key) else "")


func _section(parent: Control, node_name: String, heading := "") -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = node_name
	column.add_theme_constant_override("separation", 1)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	if not heading.is_empty():
		_label(column, heading, 16, InteriorSkin.COL_INK)
	return column


func _readout_grid(parent: Control, columns: int, gap: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", gap)
	grid.add_theme_constant_override("v_separation", 3)
	parent.add_child(grid)
	return grid


func _readout(parent: Control, caption: String, value: String, icon := "", estimate := "", short := "",
		line_height := 22, group_value := false) -> Label:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.tooltip_text = caption + ("\n" + estimate if not estimate.is_empty() else "")
	row.add_theme_constant_override("separation", 7)
	row.custom_minimum_size.y = line_height
	parent.add_child(row)
	if not icon.is_empty():
		var tile := Tiles.icon(icon, 1.5)
		tile.mouse_filter = Control.MOUSE_FILTER_PASS
		tile.tooltip_text = row.tooltip_text
		row.add_child(tile)
	if not short.is_empty():
		var word := _label(row, short, 14 if line_height < 20 else 16, InteriorSkin.COL_INK)
		word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if group_value:
			word.custom_minimum_size.x = 36
	var number := _label(row, value, 14 if line_height < 20 else 16, InteriorSkin.COL_INK)
	if value.is_valid_int() and not value.begins_with("-"):
		Digits.readout(number, 12)
	# Right-justify the entire account column, including large savings.
	# In the native dossier the ability numbers remain next to their icons.
	var is_column := parent.name in [&"OfficerAccount", &"OfficerFame", &"OfficerContributions"]
	if is_column:
		number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if value.is_valid_int():
			Digits.readout(number, 16 if value.length() <= 6 else (12 if value.length() <= 10 else 8))
	else:
		number.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		number.custom_minimum_size.x = 42
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return number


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
	var captain := _button(_actions, "舰长（选船）", 46, 116)
	captain.name = "AppointCaptain"
	captain.disabled = not assignable or escorts.is_empty()
	if escorts.is_empty():
		captain.tooltip_text = "需要一艘僚船才能任命舰长"
	captain.pressed.connect(func():
		_choosing_captain = true
		_refresh_actions()
		var pick := _actions.get_node("ConfirmCaptain" if escorts.size()==1 else "CaptainVessel") as Button
		pick.grab_focus()
	)
	if _dossier_page==2:
		var apply:=_button(_actions,"任命"+_duty_name(_duty),46)
		apply.name="AppointDuty"
		apply.disabled=not assignable or _active.role_id==_duty
		apply.tooltip_text="由%s接任，原任者转为候补。"%_active.name
		apply.pressed.connect(_assign.bind(_duty,"flagship"))
	else:
		var assign:=_button(_actions,"安排职务",46)
		assign.name="ShowDutyTable"
		assign.pressed.connect(func():
			_set_dossier_page(2)
			_profile.get_node("Duty_"+_duty).grab_focus()
		)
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
	Paper.choice(ships)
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
		_actions.get_node("AppointCaptain").grab_focus()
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


# Leave controls in the ledger's normal columns. Only the bitmap is
# centred at an integral dot pitch after the viewport's actual stretch.
class FaceSlot extends Control:
	const Grid := preload("res://md_pixel_display.gd")
	const DOTS := Vector2(40, 48)
	var anchor := Node2D.new()
	var image: TextureRect
	var normal: Vector2
	var large: bool
	var _full_slot := false

	func _init(picture: TextureRect, extent: Vector2) -> void:
		image = picture
		# The replacement painting can fill a fractional display scale.
		# Leave both the column width and the pixel art's snap rule intact.
		image.set_meta(&"ledger_portrait_fit", _set_full_slot)
		normal = extent
		large = extent.y > DOTS.y
		custom_minimum_size = normal
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		add_child(anchor)
		anchor.add_child(image)

	func _ready() -> void:
		Grid.register(self, _fit)
		resized.connect(_fit)
		set_notify_transform(true)
		_fit()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready(): _fit()

	func _set_full_slot(value: bool) -> void:
		if _full_slot == value: return
		_full_slot = value
		_fit()

	func _fit() -> void:
		if not is_inside_tree(): return
		var active := Grid.enabled(self)
		var slot := DOTS * 2.0 if active and large else normal
		if custom_minimum_size != slot:
			custom_minimum_size = slot
		var tx := get_viewport_transform() * get_global_transform()
		var px := tx.get_scale().abs()
		if active and not _full_slot and image.texture and image.texture.get_size() == DOTS and minf(px.x, px.y) > .01:
			# A name row has a five-point inset and a seven-point gutter.
			# Permit only four points of that space for the outermost texel.
			var limit := slot if large else slot + Vector2(8, 10)
			var pitch := floori(minf(limit.x * px.x / DOTS.x, limit.y * px.y / DOTS.y) + .0001)
			if pitch >= 1:
				image.size = DOTS
				image.scale = Vector2.ONE * float(pitch) / px
				anchor.position = Grid.align((slot - DOTS * image.scale) * .5, self)
				return
		anchor.position = Vector2.ZERO
		image.size = slot
		image.scale = Vector2.ONE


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
	portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if minimum.y > Portraits.SIZE.y or (texture and texture.get_size() == Vector2(Portraits.SIZE)):
		parent.add_child(FaceSlot.new(portrait, minimum))
	else:
		portrait.custom_minimum_size = minimum
		parent.add_child(portrait)
	preload("res://md_pixel_display.gd").watch_face(portrait)
	return portrait


func _ledger(parent: Control, node_name: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	# Both columns share the curled page. Keep their node paths for controller navigation.
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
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


func _tab_ink(button: Button, active: bool) -> void:
	button.add_theme_color_override("font_color", Paper.ACTIVE if active else Paper.INK)


func _button(parent: Control, caption: String, height: int, width := 0) -> Button:
	var button := Button.new()
	button.text = caption
	button.tooltip_text = caption
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.custom_minimum_size = Vector2(width, height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL if width == 0 else Control.SIZE_FILL
	preload("res://fonts/md_type.gd").apply(button)
	Paper.choice(button)
	parent.add_child(button)
	return button


func _label(parent: Control, caption: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preload("res://fonts/md_type.gd").apply(label, font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


# One table for the admiral's whole fleet. Established positions keep their
# actual tests (skill bits / intuition) rather than gaining synthetic bonuses.
const STAFF := {
	"vice":["副官","自动领航","有测量特技可自动领航。兼看天候。",16],
	"accountant":["会计","买货还价","有会计特技可帮忙还价。",2],
	"navigator":["首席航海士","预判海况","与副官中直觉较高者报告海况。",0]
}
func _duty_name(post:String) -> String:
	return STAFF[post][0] if STAFF.has(post) else DeckDuties.caption(post)

func _duty_value(post:String,who:Dictionary)->int:
	if who.is_empty():return 0
	if not STAFF.has(post):return DeckDuties.effect(post,who)
	if post=="navigator":return int(who.attrs.get("直觉",0))
	return int((int(who.get("posted_skills",0)) & int(STAFF[post][3]))!=0)

func _duty_text(post:String,value:int)->String:
	if not STAFF.has(post):return DeckDuties.describe(post,value)
	if post=="navigator":return "直觉 %d"%value if value else "—"
	return "可" if value else "—"

func _why(post:String)->String:
	return STAFF[post][2] if STAFF.has(post) else DeckDuties.basis(post)

func _show_deck(person:Dictionary) -> void:
	var crew:Dictionary={}
	var watch:Dictionary=_data.ships[0] if not _data.get("ships",[]).is_empty() else {}
	for officer:Dictionary in _data.members:crew[officer.id]=officer
	var top:=HBoxContainer.new()
	top.add_theme_constant_override("separation",0)
	_profile.add_child(top)
	var active:bool=person.role_id!="admiral"
	_watch_cell(top,"旗舰职务",116,Paper.ACTIVE)
	_watch_cell(top,"在任航海士",144,Paper.ACTIVE,true)
	_watch_cell(top,"职掌",105,Paper.ACTIVE)
	_watch_cell(top,"当前",87,Paper.ACTIVE)
	_watch_cell(top,"任命后" if active else "",92,Paper.ACTIVE)
	_profile.add_theme_constant_override("separation",0)
	var jobs:Array=STAFF.keys()+DeckDuties.SLOTS
	if person.role_id in jobs:_duty=person.role_id
	for key:String in jobs:
		if key=="vice" or key=="sailmaster":
			var rule:=ColorRect.new()
			rule.custom_minimum_size.y=1
			rule.mouse_filter=Control.MOUSE_FILTER_IGNORE
			rule.color=Color("#94552073" if key=="vice" else "#94552040")
			_profile.add_child(rule)
		var member:Dictionary=crew.get(watch.get(key,""),{})
		var old:=_duty_value(key,member)
		var fitted:=_duty_value(key,person) if active else 0
		var current:bool=person.id==member.get("id")
		var command:=_button(_profile,"",23)
		command.name="Duty_"+key
		command.alignment=HORIZONTAL_ALIGNMENT_LEFT
		command.tooltip_text=_duty_name(key)+"　"+_why(key)
		if not member.is_empty():command.tooltip_text+="\n在任　"+member.name
		command.clip_text=true
		var tint:=StyleBoxFlat.new()
		var selected:=StyleBoxFlat.new()
		selected.bg_color=Color("#b0933430") if _duty==key and active else Color.TRANSPARENT
		command.add_theme_stylebox_override("normal",selected)
		tint.bg_color=Color("#a1762d28")
		command.add_theme_stylebox_override("focus",tint)
		command.add_theme_stylebox_override("hover",tint)
		var row:=HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.add_theme_constant_override("separation",0)
		row.mouse_filter=Control.MOUSE_FILTER_IGNORE
		command.add_child(row)
		_watch_cell(row,_duty_name(key),116,Paper.ACTIVE if current else Paper.INK)
		_watch_cell(row,member.get("name","·"),144,InteriorSkin.COL_SEPIA if member.is_empty() else Paper.INK,true)
		_watch_cell(row,STAFF[key][1] if STAFF.has(key) else DeckDuties.ROLES[key][4],105,Paper.INK)
		_watch_cell(row,_duty_text(key,old) if not member.is_empty() else "",87,Paper.INK)
		var prospect:=_duty_text(key,fitted) if active else ""
		var ink:=Color("#146145") if fitted>old else Paper.ACTIVE if fitted<old else InteriorSkin.COL_SEPIA
		_watch_cell(row,"在任" if current else prospect,92,ink)
		command.focus_entered.connect(_preview_duty.bind(key))
		command.mouse_entered.connect(_preview_duty.bind(key))
		command.mouse_exited.connect(_reset_duty_help)
		command.pressed.connect(_pick_duty.bind(key))
	var summary:=_label(_profile,"",15,InteriorSkin.COL_SEPIA)
	summary.name="DutyBasis"
	summary.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	summary.clip_text=true
	_preview_duty(_duty)

func _watch_cell(row:HBoxContainer,value:String,width:int,ink:Color,expand:=false) -> void:
	var label:=_label(row,value,16,ink)
	label.custom_minimum_size.x=width
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.clip_text=true
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	if expand:label.size_flags_horizontal=Control.SIZE_EXPAND_FILL

func _reset_duty_help()->void:
	var target:=get_viewport().gui_get_focus_owner()
	if target and _profile.is_ancestor_of(target) and str(target.name).begins_with("Duty_"):
		_preview_duty(str(target.name).trim_prefix("Duty_"))
	else:_preview_duty(_duty)

func _preview_duty(post:String) -> void:
	var caption:=_profile.get_node_or_null("DutyBasis") as Label
	if caption:caption.text=_duty_name(post)+"　·　"+_why(post)

func _pick_duty(post:String) -> void:
	_choosing_captain=false
	_duty=post
	for btn in _profile.get_children():
		if btn is Button:
			btn.get_theme_stylebox("normal").bg_color=Color("#b0933430") if btn.name=="Duty_"+post and _active.role_id!="admiral" else Color.TRANSPARENT
	_preview_duty(post)
	_refresh_actions()
	var apply:=_actions.get_node_or_null("AppointDuty") as Button
	if apply and not apply.disabled:apply.grab_focus()
	elif _active.role_id==post and _actions.has_node("RelieveOfficer"):_actions.get_node("RelieveOfficer").grab_focus()
