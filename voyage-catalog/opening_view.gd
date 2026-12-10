extends Control

const Profiles = preload("res://captain_profiles.gd")
const Portraits := preload("res://character_portraits.gd")
const SHOP_ICONS := preload("res://art/shop_items.png")
const FINDING_ICONS := preload("res://art/village_findings.png")
const Opening = preload("res://joao_opening.gd")
const Sea = preload("res://lisbon_sea.gd")
const HudBridge = preload("res://hud_bridge.gd")
const PortUIScene = preload("res://port_ui/scenes/port_ui.tscn")
const PortUIBridge = preload("res://port_ui_bridge.gd")
const PortDockScene = preload("res://port_dock.gd")
const Interior = preload("res://interior_ui/scripts/interior_view.gd")
const InteriorTheme = preload("res://interior_ui/scripts/interior_ui_theme.gd")
const PortLayout = preload("res://port_ui/scripts/responsive_layout.gd")
const PortTheme = preload("res://port_ui/scripts/port_ui_theme.gd")
const StoryPlayer = preload("res://story_player.gd")
const Street = preload("res://lisbon_street.gd")
const Slots = preload("res://opening_slots.gd")
const CatalogScene = preload("res://catalog.tscn")
const SCALE4X = preload("res://opening_scale4x.gdshader")
const CRT = preload("res://opening_crt.gdshader")
const INK := Color("#102a35")
const PAPER := Color("#f3e4bc")
const GOLD := Color("#e2b567")
const CAPTIONS := {
	"summons": "法雷尔宅邸外", "street": "里斯本街区", "manor": "法雷尔宅邸",
	"home": "法雷尔宅邸", "inn_intro": "红鲸亭", "inn": "红鲸亭",
	"shop": "里斯本道具店", "market": "里斯本交易所", "guild": "里斯本公会",
	"yard": "里斯本造船厂", "church": "里斯本教堂", "pier": "里斯本出港所",
}
const PLATES := {
	"summons": "street", "street": "street", "manor": "residence", "home": "residence",
	"inn_intro": "tavern", "inn": "tavern", "shop": "outfitter", "market": "market", "guild": "guild",
	"yard": "yard", "church": "church", "pier": "pier",
}

class CRTMask extends ColorRect:
	@onready var _back_buffer := BackBufferCopy.new()

	func _ready() -> void:
		_back_buffer.copy_mode = BackBufferCopy.COPY_MODE_RECT
		_back_buffer.show_behind_parent = true
		add_child(_back_buffer)
		set_notify_transform(true)
		resized.connect(_sync_back_buffer)
		visibility_changed.connect(_sync_back_buffer)
		get_viewport().size_changed.connect(_sync_back_buffer)
		_sync_back_buffer()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready():
			_sync_back_buffer()

	func _sync_back_buffer() -> void:
		if not is_visible_in_tree():
			return
		# GL Compatibility 4.5.2 reads the copy rect in render target pixels.
		var to_target := get_viewport_transform() * get_global_transform()
		_back_buffer.rect = (to_target * Rect2(Vector2.ZERO, size)).grow(2.0)


var game: Opening
var sea: Sea
var hud: SailingHUD
var hud_bridge: HudBridge
var port_ui: Control
var _facility_dock: Control
var _interior: Interior
var _outer_margin: MarginContainer
var _background: ColorRect
var _menu_desk: TextureRect
var _menu_theme: Theme
## 换页时盖一层墨色快速淡出，遮住硬切；不吃输入。
var _fade: ColorRect
var _fade_location := ""
var street: Street
var street_cell := Street.MANOR
var slots := Slots.new()
var music:=preload("res://voyage_music.gd").new()
var page := "title"
var crt := true
var notice := ""
var _column: VBoxContainer
var _header: HBoxContainer
var _body: Control
var _status: Label
var _hd_material := ShaderMaterial.new()
var _mode: Button
var _sea_dialogue: Control
var _village_panel: PanelContainer
var _sailing_status: Label
var _sea_chart_button: Button
var _sea_watch_button: Button
var _sea_shore_button: Button
var _epilogue: Control
var _ending_seek := 0.0
var _daily_seen := ""
var _sea_save_tick := 0.0
var _last_sea_checkpoint: Dictionary = {}
var _last_sea_clock := -1
var _last_departure: Dictionary = {}


func _ready() -> void:
	get_tree().quit_on_go_back = false
	if "--check" in OS.get_cmdline_user_args():
		add_child(CatalogScene.instantiate())
		return
	add_child(music)
	var prefs := ConfigFile.new()
	if FileAccess.file_exists("user://display.cfg") and prefs.load("user://display.cfg") == OK:
		crt = prefs.get_value("display", "crt", crt) == true
		music.set_muted(prefs.get_value("audio","muted",false)==true)
	_background = ColorRect.new()
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)
	_menu_desk = _menu_texture(InteriorTheme.get_tex("bg_walnut_desk"))
	_menu_desk.name = "OpeningWalnutDesk"
	_menu_desk.stretch_mode = TextureRect.STRETCH_TILE
	_menu_desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_menu_desk)
	_menu_theme = InteriorTheme.build_theme()
	_menu_theme.set_color("font_disabled_color", "Button", InteriorTheme.COL_SEPIA)
	_outer_margin = MarginContainer.new()
	_outer_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_outer_margin)
	get_viewport().size_changed.connect(_apply_outer_safe_area)
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 8)
	_outer_margin.add_child(_column)
	_make_fade()
	_render()


func _apply_outer_safe_area() -> void:
	var layout := PortLayout.compute(get_viewport_rect().size)
	var padding := 0 if _is_opening_menu() and layout.is_touch_profile else 16
	_outer_margin.add_theme_constant_override("margin_left", maxi(padding, ceili(layout.safe_left)))
	_outer_margin.add_theme_constant_override("margin_right", maxi(padding, ceili(layout.safe_right)))
	_outer_margin.add_theme_constant_override("margin_top", maxi(padding, ceili(layout.safe_top)))
	_outer_margin.add_theme_constant_override("margin_bottom", maxi(padding, ceili(layout.safe_bottom)))
	_refresh_sailing_layout()


func _make_fade() -> void:
	_fade = ColorRect.new()
	_fade.color = INK
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.modulate.a = 0.0
	add_child(_fade)
	# 先入树再套锚点，否则按 0 尺寸算偏移，会变成一条看不见的零宽矩形。
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## 换页（进出设施、回城内）时闪一层墨色，0.18 秒淡出，替代硬切。
func _flash_transition() -> void:
	if _fade == null:
		return
	_fade.modulate.a = 0.85
	var tween := create_tween()
	tween.tween_property(_fade, "modulate:a", 0.0, 0.18)


func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _label(parent: Control, value: String, size_px: int, tint := PAPER) -> Label:
	var label := Label.new()
	if _interior != null and _interior.is_ancestor_of(parent):
		tint = InteriorTheme.COL_CRIMSON if tint == GOLD else InteriorTheme.COL_INK
		size_px = mini(size_px, 15)
	label.text = value
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label


func _button(parent: Control, value: String, callback: Callable, primary := false) -> Button:
	var button := Button.new()
	if _interior != null and _interior.is_ancestor_of(parent):
		button.text = value
		button.custom_minimum_size.y = 40 if _interior._is_touch else 32
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if primary:
			button.theme_type_variation = "CrimsonButton"
		button.pressed.connect(callback)
		parent.add_child(button)
		return button
	var base := StyleBoxFlat.new()
	base.bg_color = GOLD if primary else Color("#24434d")
	base.set_corner_radius_all(4)
	base.content_margin_left = 12
	base.content_margin_right = 12
	button.add_theme_stylebox_override("normal", base)
	var hover := base.duplicate() as StyleBoxFlat
	hover.bg_color = base.bg_color.lightened(0.15)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(key, INK if primary else PAPER)
	button.custom_minimum_size.y = 43
	button.text = value
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _add_quantity_action(row: HBoxContainer, amount: SpinBox, width: int, label: String,
		callback: Callable, primary := false) -> Button:
	row.add_child(amount)
	var button := _button(row, label, callback, primary)
	var height := maxf(36.0, button.custom_minimum_size.y)
	amount.custom_minimum_size = Vector2(width, height)
	amount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	button.custom_minimum_size = Vector2(120, height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return button


func _render() -> void:
	var menu := _is_opening_menu()
	_background.color = InteriorTheme.COL_INK if menu else INK.darkened(0.32)
	_menu_desk.visible = menu
	_fade.color = InteriorTheme.COL_INK if menu else INK
	# 地点变了才闪一下，同页内刷新（买卖、翻页）不打断视线。
	var location := game.location if game != null else ""
	if not _fade_location.is_empty() and location != _fade_location:
		_flash_transition()
	_fade_location = location
	if game != null and game.daily_place().is_empty():
		_daily_seen = ""
	if is_instance_valid(_epilogue):_ending_seek=_epilogue.seconds
	_epilogue=null
	music.set_context(page,game)
	sea = null
	_village_panel = null
	_sea_dialogue = null
	_sailing_status = null
	_sea_chart_button = null
	_sea_watch_button = null
	_sea_shore_button = null
	street = null
	_sea_save_tick = 0.0
	_last_sea_checkpoint = {}
	_last_sea_clock = -1
	_remove_interior()
	_facility_dock = null
	_clear(_column)
	_column.theme = _menu_theme if menu else null
	_apply_outer_safe_area()
	if menu:
		_render_opening_menu()
	else:
		_render_game_page()
	_status = _label(_column, notice, 16, InteriorTheme.COL_PAPER_HI if menu else PAPER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.visible = not menu or not notice.is_empty()
	if _interior != null and not notice.is_empty():
		_message(notice)
	_update_display()


func _is_opening_menu() -> bool:
	return page == "title" or page == "select"


func _render_opening_menu() -> void:
	var ribbon := PanelContainer.new()
	ribbon.name = "OpeningRibbon"
	_column.add_child(ribbon)
	_header = HBoxContainer.new()
	_header.add_theme_constant_override("separation", 8)
	ribbon.add_child(_header)
	var heading := _label(_header, "航海敕令" if page == "title" else _section(), 20, InteriorTheme.COL_INK)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var audio_button := _menu_button(_header, "音乐　关" if music.muted else "音乐　开", func():
		music.set_muted(not music.muted)
		_save_preferences()
		_render()
	)
	audio_button.tooltip_text = "切换背景音乐"
	_mode = _menu_button(_header, "", _toggle_display)
	if page == "select":
		_menu_button(_header, "返回标题", _return_to_title)
	_body = MarginContainer.new()
	_body.name = "OpeningContent"
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.add_child(_body)
	if page == "title":
		_title_page()
	else:
		_select_page()


func _render_game_page() -> void:
	_header = HBoxContainer.new()
	_column.add_child(_header)
	var heading := _label(_header, "大航海时代 II　／　" + _section(), 22, GOLD)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode = _button(_header, "", _toggle_display)
	if page == "play":
		_button(_header, "即时存档", _save_manual)
		_button(_header, "航海士", _show_officer_roster)
		if game != null and game._crew_management_allowed("flagship"):
			_button(_header, "船员分工", _open_fleet_fittings.bind(true))
	_button(_header, "回标题", _return_to_title)
	_body = PanelContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var panel := StyleBoxFlat.new()
	panel.bg_color = INK
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		panel.set_content_margin(side, 12)
	_body.add_theme_stylebox_override("panel", panel)
	_column.add_child(_body)
	match page:
		"play":
			_play_page()
		"catalog":
			_body.add_child(CatalogScene.instantiate())


func _section() -> String:
	match page:
		"select": return "选择主角"
		"catalog": return "航海资料库"
		_: return game.captain_name if game != null else ""


func _split() -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	_body.add_child(row)
	var frame := Control.new()
	frame.custom_minimum_size.x = 312
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_stretch_ratio = 1.1
	row.add_child(frame)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(scroll)
	# 右栏做成一张'卡片'：铺满高度、带金线边框，避免大片空黑。
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(card)
	var panel := StyleBoxFlat.new()
	panel.bg_color = INK.lightened(0.06)
	panel.border_color = GOLD.darkened(0.35)
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(3)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		panel.set_content_margin(side, 12)
	card.add_theme_stylebox_override("panel", panel)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 9)
	card.add_child(side)
	return [frame, side]


func _art(frame: Control, key: String, caption := "", folder := "lisbon") -> void:
	var picture := TextureRect.new()
	picture.texture = load("res://art/%s/%s.png" % [folder, key])
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	# 铺满整个画面框（等比裁切），不再留出上下/左右的纯黑边。
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.offset_bottom = -30 if not caption.is_empty() else 0
	frame.add_child(picture)
	_add_mask(picture)
	if not caption.is_empty():
		var label := _label(frame, caption, 15, GOLD)
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## 行情展示使用当前港口的规则，领船之前也可查阅。
func _market_board(side: VBoxContainer) -> void:
	var port := game.current_port_id()
	var state := game.economy.port_state(port)
	var commerce := int(state.get("commerce", 0))
	var exempt := game.has_tax_permit(int(state.get("owner", 0)))
	var names: Array = game.MARKET_DATA.data.names
	var special := int(Opening.MarketRates.RULES.data.ports[port].special)
	var local: Array[Dictionary] = []
	var imports: Array[Dictionary] = []
	for id in names.size():
		var buy := game.market_rates.price(port, id, true, commerce, exempt)
		var sell := game.market_rates.price(port, id, false, commerce, exempt)
		var quote := {"id": id, "buy": buy, "sell": sell, "rate": game.market_rates.percent(port, id)}
		if buy > 0:
			if id == special:
				local.push_front(quote)
			else:
				local.append(quote)
		elif sell > 0 and id != special:
			imports.append(quote)

	var board := VBoxContainer.new()
	board.name = "MarketBoard"
	board.add_theme_constant_override("separation", 4)
	side.add_child(board)
	var local_title := "本港可购"
	if special < names.size() and (local.is_empty() or local[0].id != special):
		local_title += "　·　特产 %s 暂无报价" % names[special]
	_market_group(board, "LocalGoods", local_title, local, names, special)
	imports.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.sell > b.sell if a.sell != b.sell else a.id < b.id
	)
	if not imports.is_empty():
		_market_group(board, "ImportGoods", "本港高价收购 · 按卖价排列", imports.slice(0, 4), names, special)


func _market_group(board: VBoxContainer, node_name: String, title: String, quotes: Array[Dictionary], names: Array, special: int) -> void:
	_label(board, title, 15, GOLD)
	if quotes.is_empty():
		_label(board, "本港暂未开放本地商品报价。", 13)
		return
	var table := GridContainer.new()
	table.name = node_name
	table.columns = 4
	table.add_theme_constant_override("v_separation", 1)
	board.add_child(table)
	for caption in ["商品", "行情", "买入", "卖出"]:
		_market_cell(table, caption, caption != "商品", GOLD)
	for quote in quotes:
		var featured: bool = quote.id == special
		var color := GOLD if featured else PAPER
		_market_cell(table, str(names[quote.id]) + (" · 特产" if featured else ""), false, color)
		_market_cell(table, "%d%%" % quote.rate, true, color)
		_market_cell(table, str(quote.buy) if quote.buy > 0 else "—", true, color)
		_market_cell(table, str(quote.sell), true, color)
	board.add_child(HSeparator.new())


func _market_cell(table: GridContainer, text: String, numeric: bool, tint: Color) -> void:
	var cell := _label(table, text, 13, tint)
	if numeric:
		cell.custom_minimum_size.x = 65
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	else:
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _add_mask(parent: Control, nearest_only := false) -> void:
	var mask := CRTMask.new()
	mask.name = "CRTMask"
	var shader_material := ShaderMaterial.new()
	shader_material.shader = CRT
	mask.material = shader_material
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mask.visible = crt
	parent.add_child(mask)
	mask.add_to_group("voyage_crt_masks")
	if nearest_only:
		return
	_register_display_art(parent)
	for child in parent.find_children("*","Control",true,false):
		if child is TextureRect or child.has_meta("md_art_surface"):
			_register_display_art(child)


func _register_display_art(layer: Control) -> void:
	layer.add_to_group("voyage_display_art")
	layer.material = null if crt else _hd_material


func _menu_texture(texture: Texture2D, minimum := Vector2.ZERO) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.custom_minimum_size = minimum
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _menu_button(parent: Control, value: String, callback: Callable, height := 40, primary := false) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = height
	button.add_theme_font_size_override("font_size", 16)
	if primary:
		button.theme_type_variation = "CrimsonButton"
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _title_page() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_body.add_child(row)
	var artwork := AspectRatioContainer.new()
	artwork.ratio = 256.0 / 224.0
	artwork.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	artwork.size_flags_stretch_ratio = 1.26
	row.add_child(artwork)
	var frame := PanelContainer.new()
	frame.name = "TitleArtFrame"
	frame.theme_type_variation = "WoodFramePanel"
	artwork.add_child(frame)
	var picture := _menu_texture(preload("res://art/captains/title_voyage.png"))
	picture.name = "TitleVoyageArt"
	frame.add_child(picture)
	_add_mask(picture)

	var ledger := PanelContainer.new()
	ledger.name = "TitleLedger"
	ledger.theme_type_variation = "LedgerPanel"
	ledger.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(ledger)
	var side := VBoxContainer.new()
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.custom_minimum_size.x = 280
	side.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	side.add_theme_constant_override("separation", 10)
	ledger.add_child(side)
	side.add_child(_menu_texture(InteriorTheme.get_tex("wax_seal_crimson"), Vector2(44, 44)))
	var title := _label(side, "大航海时代 II", 36, InteriorTheme.COL_INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	side.add_child(_menu_texture(InteriorTheme.get_tex("divider_brass_ornate"), Vector2(160, 9)))
	_menu_button(side, "新游戏", _navigate.bind("select"), 48, true)
	_menu_button(side, "继续自动存档", _load_slot.bind("auto"), 44).disabled = slots.candidates("auto").is_empty()
	_menu_button(side, "读取即时存档", _load_slot.bind("manual"), 44).disabled = slots.candidates("manual").is_empty()
	_menu_button(side, "航海资料库", _navigate.bind("catalog"), 44)


func _select_page() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "CaptainScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(scroll)
	var grid := GridContainer.new()
	grid.name = "CaptainFiles"
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	for id: String in Profiles.ROWS:
		grid.add_child(_captain_file(id))


func _captain_file(id: String) -> PanelContainer:
	var profile: Array = Profiles.ROWS[id]
	var card := PanelContainer.new()
	card.name = id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	card.add_child(content)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	content.add_child(header)
	var frame := PanelContainer.new()
	frame.theme_type_variation = "WoodFramePanel"
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(frame)
	var portrait := _menu_texture(Profiles.portrait(id), Vector2(64, 80))
	portrait.name = "CaptainPortrait"
	frame.add_child(portrait)
	_add_mask(portrait, true)

	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.alignment = BoxContainer.ALIGNMENT_CENTER
	identity.add_theme_constant_override("separation", 2)
	header.add_child(identity)
	_label(identity, profile[1], 19, InteriorTheme.COL_INK).name = "CaptainName"
	_label(identity, "%s　%d 岁" % [profile[2], profile[3]], 14, InteriorTheme.COL_CRIMSON).name = "CaptainOrigin"
	var inset := PanelContainer.new()
	inset.theme_type_variation = "InsetPanel"
	inset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	identity.add_child(inset)
	var scene_art := _menu_texture(load("res://art/captains/%s_scene.png" % id), Vector2(132, 38))
	scene_art.name = "CaptainScene"
	inset.add_child(scene_art)
	_add_mask(scene_art)

	var bio := _label(content, profile[4], 14, InteriorTheme.COL_SEPIA)
	bio.name = "CaptainBio"
	bio.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bio.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu_button(content, "选择" + profile[0], _choose_captain.bind(id))
	return card


func _choose_captain(id: String) -> void:
	if slots.candidates("auto").is_empty():
		_start_game(id)
		return
	var dialog := ConfirmationDialog.new()
	dialog.dialog_text = "开始新航程后将更新自动存档。已有的即时存档可从标题读取。"
	dialog.ok_button_text = "开始新航程"
	dialog.cancel_button_text = "返回"
	dialog.confirmed.connect(_start_game.bind(id))
	dialog.visibility_changed.connect(func(): if not dialog.visible: dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()


func _start_game(id := "joao") -> void:
	_ending_seek=0.0
	_last_departure = {}
	game = Opening.new()
	street_cell = Street.MANOR
	if id == "ernst":
		game.start_ernst()
		street_cell = Vector2i(10,24)
	if id == "catalina":
		game.start_catalina()
		street_cell = Vector2i(28,25)
	if id == "pietro":
		game.start_pietro()
		street_cell = Vector2i(9,23)
	if id=="ali":
		game.start_ali()
		street_cell=Vector2i(23,11)
	if id == "otto":
		game.start_otto()
		street_cell = Vector2i(13, 8)
	game.generate_new_treasure_layout(randi())
	_navigate("play")
	_autosave()


## 对白总检：把 data/story_zh.json 的 4,451 条按消息编号逐条上屏，
## 用来肉眼过一遍译文在真实对话框里的表现（立绘、名牌、换行）。
var story_preview_active := false
var story_preview_captain := "otto"
var story_preview_index := 0


func open_story_preview(captain := "otto") -> void:
	story_preview_active = true
	story_preview_captain = captain
	story_preview_index = 0
	page = "play"
	_render()


func _story_preview_page() -> void:
	var records: Array = StoryPlayer.playthrough(story_preview_captain)
	if records.is_empty():
		story_preview_active = false
		_render()
		return
	story_preview_index = clampi(story_preview_index, 0, records.size() - 1)
	var entry: Dictionary = records[story_preview_index]
	var panes := _split()
	# 左栏放说话人的大立绘（没有立绘就写明），右栏是文案与翻页按钮。
	if entry["portrait"] != null:
		var big := TextureRect.new()
		big.texture = entry["portrait"]
		big.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		big.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		panes[0].add_child(big)
	else:
		var none := _label(panes[0], "（这一句没有立绘）", 15, GOLD)
		none.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var stage_title := str((entry["stage"] as Dictionary).get("title", "（无段名）"))
	_label(panes[1], "对白总检 · %s" % story_preview_captain, 22, GOLD)
	_label(panes[1], "msg %s（%d / %d）" % [entry["id"], story_preview_index + 1, records.size()], 16, GOLD)
	_label(panes[1], str(entry["speaker"]), 20, GOLD)
	var stage_label := _label(panes[1], stage_title, 15, GOLD)
	stage_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var words := _label(panes[1], str(entry["text"]) if not bool(entry["name_only"]) else "（仅名牌）", 20)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panes[1].add_child(row)
	var prev := _button(row, "上一句", _story_preview_step.bind(-1))
	prev.disabled = story_preview_index == 0
	_button(row, "下一句", _story_preview_step.bind(1))
	_button(row, "跳过 10", _story_preview_step.bind(10))
	_button(row, "换剧本", _story_preview_cycle)
	_button(row, "退出", _story_preview_exit)


func _story_preview_step(delta: int) -> void:
	var records: Array = StoryPlayer.playthrough(story_preview_captain)
	story_preview_index = clampi(story_preview_index + delta, 0, maxi(0, records.size() - 1))
	_render()


func _story_preview_cycle() -> void:
	var names: Array = StoryPlayer.CAPTAINS
	var at := names.find(story_preview_captain)
	story_preview_captain = str(names[(at + 1) % names.size()])
	story_preview_index = 0
	_render()


func _story_preview_exit() -> void:
	story_preview_active = false
	_render()


func _play_page() -> void:
	if story_preview_active:
		_story_preview_page()
		return
	if game.voyage_lost:
		var panes := _split()
		_art(panes[0], "pier", "出港所")
		var defeat := "旗舰战败" if game.fleet_defeated else "船队失去航行能力"
		_label(panes[1], "约翰的航海日记在此中断" if game.pursuit.stage == 15 else defeat, 26, GOLD)
		if not _last_departure.is_empty():
			_button(panes[1], "读取出港前存档", _recover_departure, true)
		_button(panes[1], "读取即时存档", _load_slot.bind("manual")).disabled = slots.candidates("manual").is_empty()
		return
	if game.has_reached_ending():
		var panes := _split()
		_epilogue=preload("res://epilogue_view.gd").new()
		_epilogue.name="Epilogue"
		_epilogue.captain=game.captain_id
		_epilogue.seconds=_ending_seek
		_epilogue.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		panes[0].add_child(_epilogue)
		_add_mask(_epilogue.picture)
		_epilogue.finished.connect(_return_to_title)
		_label(panes[1], game.captain_name + "航海记　完", 30, GOLD)
		var standing:=game.adventure_fame
		var category:="冒险"
		if game.captain_id in ["otto","catalina"]:
			standing=game.piracy_fame
			category="海盗"
		elif game.captain_id=="ali":
			standing=game.economy.trade_fame
			category="贸易"
		_label(panes[1], "%s声望　%d" % [category,standing], 20)
		_button(panes[1],"跳至下一幕",func():
			_epilogue.skip_scene()
			if is_instance_valid(_epilogue) and music.playing:music.seek(_epilogue.seconds)
		)
		_button(panes[1], "返回标题", _return_to_title)
		return
	if game.otto.duel != null:
		var combat := preload("res://joao_duel_view.gd").new()
		combat.name="MatthewDuel"
		_body.add_child(combat)
		combat.show_duel(game.otto.duel,game.captain_id)
		combat.selected.connect(func(index:int):_act("otto_card_%d"%index))
		_add_mask(combat)
		return
	if game.campaign.duel != null:
		var combat := preload("res://joao_duel_view.gd").new()
		combat.name="RudolfDuel"
		_body.add_child(combat)
		combat.show_duel(game.campaign.duel,game.captain_id)
		combat.selected.connect(func(index: int):_act("campaign_card_%d"%index))
		_add_mask(combat)
		return
	if game.finale.is_duel():
		var combat := preload("res://joao_duel_view.gd").new()
		combat.name = "RudolfDuel"
		_body.add_child(combat)
		combat.show_duel(game.finale.duel)
		combat.selected.connect(func(index: int): _act("card_%d" % index))
		_add_mask(combat)
		return
	if game.crown.in_duel():
		var combat := preload("res://joao_duel_view.gd").new()
		combat.name = "CrownDuel"
		_body.add_child(combat)
		combat.show_duel(game.crown.duel)
		combat.selected.connect(func(index: int): _act("card_%d" % index))
		_add_mask(combat)
		return
	if not game.is_at_sea() and _has_room_story():
		_show_port_dialogue()
		return
	if game.is_at_sea():
		sea = Sea.new()
		sea.restored_aksum = game.massawa_restored()
		if game.massawa.stage == Opening.Massawa.BATTLE:
			sea.defense_wave = game.massawa.battles_completed
		if game.finale.stage == Opening.Finale.SEEK_ALLIES:
			sea.mission_fleet_id = 15
			sea.mission_fleet_position = Opening.Harbors.berth(game.finale.south_port)
		elif game.finale.stage == Opening.Finale.SEEK_MARTINEZ:
			sea.mission_fleet_id = 60
			sea.mission_fleet_position = Vector2(1922, 656) # JP MD $0E189D.
		if game.captain_id == "catalina" and game.campaign.target.x >= 0:
			sea.mission_fleet_id = 1000
			sea.mission_fleet_label = game.campaign.mission_name()
			sea.mission_fleet_position = game.campaign.target
		if game.captain_id == "otto" and game.otto.target.x >= 0:
			sea.mission_fleet_id = 1001
			sea.mission_fleet_label = game.otto.mission_name()
			sea.mission_fleet_position = game.otto.target
		sea.forecast_ready.connect(_begin_weather_report)
		sea.fleet_contact.connect(_begin_defense_encounter)
		sea.regular_fleets = game.fleet_contacts
		sea.voyage_model = game
		sea.regular_fleet_contact.connect(_begin_regular_encounter)
		sea.discoveries = game.discoveries
		sea.village_landing.connect(_visit_village)
		sea.returned_to_lisbon.connect(_dock)
		sea.arrived.connect(_arrive)
		_body.add_child(sea)
		_sailing_status = Label.new()
		_sailing_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sailing_status.position = Vector2(12, 36)
		_sailing_status.add_theme_constant_override("outline_size", 4)
		_sailing_status.add_theme_color_override("font_outline_color", INK)
		sea.add_child(_sailing_status)
		sea.distance_sailed.connect(_on_sailing)
		sea.time_at_anchor.connect(_at_anchor)
		var chart_button := Button.new()
		_sea_chart_button = chart_button
		chart_button.text = "航海图"
		sea.add_child(chart_button)
		chart_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		chart_button.offset_left = -100
		chart_button.offset_right = -10
		chart_button.offset_top = 10
		chart_button.offset_bottom = 44
		chart_button.pressed.connect(_open_voyage_chart)
		var watch_button := Button.new()
		_sea_watch_button = watch_button
		watch_button.text = "观测"
		sea.add_child(watch_button)
		watch_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		watch_button.offset_left = -183
		watch_button.offset_right = -106
		watch_button.offset_top = 10
		watch_button.offset_bottom = 44
		watch_button.pressed.connect(_open_sea_watch)
		if not game.sea_event_active and game.discoveries.village_id < 0:
			var shore_button := Button.new()
			_sea_shore_button = shore_button
			shore_button.text = "上岸与藏宝图"
			sea.add_child(shore_button)
			shore_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
			shore_button.offset_left = 10
			shore_button.offset_right = 150
			shore_button.offset_top = -58
			shore_button.offset_bottom = -10
			shore_button.pressed.connect(_open_shore)
		_refresh_sailing_status()
		_mount_touch_hud()
		_refresh_sailing_layout()
		_add_mask(sea)
		if not game.ali.scene.is_empty():
			sea.dialogue_paused=true
			_hide_sailing_view()
			_show_sea_story("pier", "lisbon")
			return
		if game.otto.battle != null or not game.otto.scene.is_empty():
			sea.dialogue_paused = true
			_hide_sailing_view()
			if game.otto.battle != null:
				var fight := preload("res://naval_battle_view.gd").new()
				_body.add_child(fight)
				fight.show_battle(game.otto.battle, true,game.captain_id)
				fight.selected.connect(func(id): _act("otto_settle" if id == "fleet_finish" else id))
				_add_mask(fight)
			else:
				_show_sea_story("massawa_sortie")
			return
		if game.campaign.battle != null or not game.campaign.scene.is_empty():
			sea.dialogue_paused = true
			_hide_sailing_view()
			if game.campaign.battle != null:
				var fight := preload("res://naval_battle_view.gd").new()
				_body.add_child(fight)
				fight.show_battle(game.campaign.battle,true,game.captain_id)
				fight.selected.connect(func(id): _act("campaign_settle" if id == "fleet_finish" else id))
				_add_mask(fight)
			else:
				_show_sea_story("catalina_formation")
			return
		if game.fleet_battle != null:
			sea.dialogue_paused = true
			_hide_sailing_view()
			var battle := preload("res://naval_battle_view.gd").new()
			battle.name = "FleetBattle"
			_body.add_child(battle)
			battle.show_battle(game.fleet_battle, true,game.captain_id)
			battle.selected.connect(_act)
			_add_mask(battle)
			return
		if game.finale.is_sea_scene():
			sea.dialogue_paused = true
			_hide_sailing_view()
			if game.finale.is_battle():
				var battle := preload("res://naval_battle_view.gd").new()
				battle.name = "MartinezBattle"
				_body.add_child(battle)
				battle.show_battle(game.naval)
				battle.selected.connect(_act)
				_add_mask(battle)
				return
			_show_sea_story("massawa_sortie")
		elif game.massawa.is_sea_scene():
			sea.dialogue_paused = true
			_hide_sailing_view()
			var plate := "massawa_sortie"
			if game.massawa.is_battle():
				var moved := Opening.Massawa.BATTLE_EDGE_MOVES - game.massawa.edge_steps_remaining
				var prefix := "massawa" if game.massawa.battles_completed == 0 else "massawa_second"
				plate = prefix + ("_battle" if moved == 0 else "_maneuver_%d" % moved)
			_show_sea_story(plate)
		elif game.pursuit.is_sea_scene():
			sea.dialogue_paused = true
			_hide_sailing_view()
			if game.pursuit.in_duel():
				var battle := preload("res://joao_duel_view.gd").new()
				battle.name = "CatalinaDuel"
				_body.add_child(battle)
				battle.show_duel(game.pursuit.duel)
				battle.selected.connect(func(index: int): _act("card_%d" % index))
				_add_mask(battle)
			else:
				_show_sea_story("catalina_formation" if game.pursuit.stage == 16 else "madeira_encounter")
		else:
			_sync_sea_event()
			if not sea.dialogue_paused and game.discoveries.village_id >= 0:
				_show_village()
		return
	if _is_facility():
		_show_facility()
		return
	var actions := game.actions()
	if game.location == "square" or game.location in Opening.FOREIGN_TOWNS:
		if _show_port_town(actions):
			return
	var panes := _split()
	if game.location in ["street", "square"] or game.location in Opening.FOREIGN_TOWNS:
		street = Street.new()
		street.captain_id = game.captain_id
		street.conversations = game.street_conversations()
		if not game.foreign_port().is_empty():
			street.port = game.foreign_port()
			street.cell = game.facility_steps()[3]
			street.entrances = {}
			var steps := game.facility_steps()
			for slot in steps:
				street.entrances["door_%d" % slot] = steps[slot]
			street.entrances["sail"] = steps[3]
		street.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		panes[0].add_child(street)
		street.set_position_cell(street_cell)
		for action in actions:
			street.scene_actions.append(str(action.id))
		street.entered.connect(_act)
		_add_mask(street)
		street.grab_focus()
	else:
		_art(panes[0], PLATES.get(game.location, "lisbon"), CAPTIONS.get(game.location, "里斯本街景"))
	var side: VBoxContainer = panes[1]
	_label(side, game.title_text(), 26, GOLD)
	var text := game.narrative_text()
	if not text.is_empty():
		_label(side, text, 20).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if is_instance_valid(street):
		_label(side, "点街面或用方向键行走，点建筑入口进屋。", 16, GOLD).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_port_actions(side, actions)


func _show_port_town(actions: Array[Dictionary]) -> bool:
	var column := VBoxContainer.new()
	_body.add_child(column)
	var town := Control.new()
	town.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(town)
	if not _mount_port_ui(town):
		_body.remove_child(column)
		column.queue_free()
		return false
	var shortcuts := HFlowContainer.new()
	shortcuts.theme = PortTheme.build_theme()
	column.add_child(shortcuts)
	for action in actions:
		var button := Button.new()
		button.text = action.label
		button.custom_minimum_size.y = 32
		button.pressed.connect(_act.bind(str(action.id)))
		shortcuts.add_child(button)
	shortcuts.visible = not actions.is_empty()
	return true


func _show_facility() -> void:
	var title := game.title_text()
	if game.location in FACILITY_PAGES and game.location not in ["manor", "home", "palace", "regional_pier"]:
		title = "里斯本 · " + title
	var interior := _mount_interior(Interior.Mode.FACILITY, title)
	var slot := _facility_slot()
	var facility: String = FACILITY_KEYS[slot] if slot >= 0 and slot < FACILITY_KEYS.size() else "home"
	var region := _portrait_region()
	var text := game.narrative_text()
	var daily := _daily_greeting()
	var parts := _dialogue_parts(text)
	var npc: String = parts[0]
	var quote: String = parts[1]
	if not daily.is_empty():
		if quote.is_empty():
			npc = game.daily_speaker()
			quote = daily
		elif quote != daily:
			quote += "\n" + daily
	if quote.is_empty() and slot == 0 and not game.trading_port().is_empty():
		quote = "今日货价按成交时的行情结算。"
	var icon: String = FACILITY_ICONS.get(slot, "icon_pier")
	var portrait := Portraits.for_person(npc, game.captain_id, region)
	if portrait == null:
		portrait = Portraits.for_facility(facility, region)
		if npc.is_empty():
			npc = Portraits.facility_host_name(facility, region)
	var subtitle := ""
	if slot == 0 and not game.facility_open(0):
		subtitle = "交易所休市"
	elif slot == 9 and game.Outfitter.is_night(game.seville_tick):
		var has_secret := PortUIBridge.shop_items(game).any(func(item: Dictionary): return item.secret)
		subtitle = Opening.Seville.clock_text(game.seville_tick) + (" · 秘宝夜柜" if has_secret else " · 夜间营业")
	interior.set_facility_header(icon, title, subtitle, npc, quote, portrait)
	_add_mask(interior._fac_npc_portrait, true)
	_set_interior_art(interior, _room_art(), title)
	_sync_facility_dock()
	var side := interior.get_ledger_body()
	if game.at_workshop() and game.chart.client == game.current_port_id():
		_button(side, "查看测绘海图", _open_voyage_chart)
	if not game.trading_port().is_empty():
		var market := preload("res://iberian_market_view.gd").new()
		market.name = "TradeCounter"
		market.game = game
		side.add_child(market)
		market.completed.connect(_save_receipt)
	elif slot == 0:
		_market_board(side)
	if not game.investment_sector().is_empty():
		_investment_counter(side)
	if game._at_fleet_shipyard():
		_button(side, "维修与改装", _open_fleet_fittings.bind(false))
	if game.at_bank():
		var bank := preload("res://iberian_bank_view.gd").new()
		bank.name = "BankCounter"
		bank.game = game
		side.add_child(bank)
		bank.completed.connect(_save_receipt)
	if game.at_supply_pier():
		var supplies := preload("res://provision_counter.gd").new()
		supplies.name = "SupplyCounter"
		supplies.game = game
		side.add_child(supplies)
		supplies.completed.connect(func(receipt: String):
			var amount := supplies.quantity.value
			var mode := supplies.operation.selected
			var selected_ship:=supplies.vessel.selected
			_render()
			var counter = find_child("SupplyCounter", true, false)
			counter.vessel.select(selected_ship)
			counter.vessel.item_selected.emit(selected_ship)
			counter.quantity.value = amount
			counter.operation.select(mode)
			counter.operation.item_selected.emit(mode)
			_save_receipt(receipt)
		)
	if game.at_supply_pier() and not game.prize_ship_name.is_empty():
		var officer := str({"enrico":"恩里科", "rocco":"洛克"}.get(game.prize_captain, "未任命"))
		_label(side, "俘获船 · 拉·雷亚尔型　船长 · " + officer, 17, GOLD)
		var ship_name := LineEdit.new()
		ship_name.text = game.prize_ship_name
		ship_name.max_length = 24
		side.add_child(ship_name)
		_button(side, "更改船名", func():
			if game.rename_prize(ship_name.text) and _autosave(): _message("已登记船名：" + game.prize_ship_name)
		)
	if not game.recruitment_port().is_empty():
		_add_recruitment(side)
	if not game.officer_offers().is_empty():
		_button(side, "会见航海士", func(): _show_officer_roster(true))
	if not game.departure_notice.is_empty():
		var warning := _label(side, game.departure_notice, 17, GOLD)
		warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_port_actions(side, game.actions())
	_add_fleet_stamp(side)


func _add_port_actions(side: VBoxContainer, actions: Array) -> void:
	var used_ship_name: LineEdit
	for i in actions.size():
		var action: Dictionary = actions[i]
		if str(action.id).begins_with("fleet_yard_used_"):
			if used_ship_name == null:
				used_ship_name = LineEdit.new()
				used_ship_name.name = "UsedShipName"
				used_ship_name.placeholder_text = "现船船名（留空沿用船型名）"
				used_ship_name.max_length = 24
				side.add_child(used_ship_name)
			_button(side, action.label, func(): _act(str(action.id), used_ship_name.text))
			continue
		if action.id == "worship_donate":
			var row := HBoxContainer.new()
			side.add_child(row)
			var amount := SpinBox.new()
			amount.name = "ChurchDonation"
			amount.max_value = game.balance
			amount.suffix = "金币"
			amount.update_on_text_changed = true
			_add_quantity_action(row, amount, 132, "捐款", func(): _act("worship_donate", "", 8, int(amount.value)))
			continue
		if action.id == "inn_stay":
			_lodging_counter(side)
			continue
		if action.id == "court_aid_ship" and game.diplomacy.royal_ship(game.fleet_flag()) >= 0 and game.fleet_prizes.size() < Opening.NavalBattle.FLEET_LIMIT - 1:
			var name_entry := LineEdit.new()
			name_entry.placeholder_text = "赠船船名（留空沿用船型名）"
			name_entry.max_length = 24
			side.add_child(name_entry)
			_button(side, action.label, func(): _act("court_aid_ship", name_entry.text))
			continue
		var walk_to_door: bool = is_instance_valid(street) and (street.entrances.has(action.id) or street.conversations.has(action.id) or action.id == "go_home")
		var callback := street.go_to.bind(str(action.id)) if walk_to_door else _act.bind(str(action.id))
		if str(action.id).begins_with("outfit_buy_"):
			callback = _inspect_shop_item.bind(str(action.id))
		if str(action.id).begins_with("host_gift_"):
			callback = _confirm_host_gift.bind(str(action.id), str(action.label))
		if action.id in ["fortune_life","fortune_career","fortune_love","fortune_partner"]:
			callback = _confirm_fortune.bind(str(action.id),str(action.label))
		var button := _button(side, action.label, callback, i == 0)
		if str(action.id).begins_with("report_"):
			button.icon = _finding_picture(str(action.id).trim_prefix("report_").to_int())
			button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if str(action.id).begins_with("outfit_buy_"):
			var item_id := str(action.id).get_slice("_",2).to_int()
			var picture := AtlasTexture.new()
			picture.atlas = SHOP_ICONS
			@warning_ignore("integer_division")
			picture.region = Rect2i(item_id % 10 * 32,item_id / 10 * 32,32,32)
			button.icon = picture
			button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			if _interior != null and game.Outfitter.is_night(game.seville_tick) and item_id not in game.Outfitter.stock(game.current_port_id(), 16):
				button.theme_type_variation = "CrimsonButton"
				button.text = "秘宝 · " + button.text


func _add_fleet_stamp(side: VBoxContainer) -> void:
	var panel := PanelContainer.new()
	panel.name = "FleetStamp"
	panel.theme_type_variation = "InsetPanel"
	side.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	panel.add_child(rows)
	var companions := "、".join(game.crew_names)
	var crew_line := "同行　" + companions if not companions.is_empty() else "同行　暂无"
	if not game.ship_name.is_empty():
		crew_line += "　·　旗舰 %s　·　%d 艘" % [game.ship_name, 1 + game.fleet_prizes.size()]
	_label(rows, crew_line, 13, GOLD).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var details := PackedStringArray()
	if game._ship:
		details.append(game.fleet_roster_text().replace("\n", "　·　"))
	if game.adventure_fame > 0: details.append("冒险声望 %d" % game.adventure_fame)
	if game.piracy_fame > 0: details.append("海盗声望 %d" % game.piracy_fame)
	if not game.equipped_weapon.is_empty(): details.append("武器 " + game.equipped_weapon)
	if not game.equipped_armor.is_empty(): details.append("护甲 " + game.equipped_armor)
	if not game.prize_ship_name.is_empty(): details.append("俘获船 " + game.prize_ship_name)
	if not game.inventory.is_empty(): details.append("持有 " + "、".join(game.inventory))
	var guild_status := game.guild_job_status()
	if not guild_status.is_empty(): details.append("公会委托 " + guild_status)
	if not details.is_empty():
		_label(rows, "　·　".join(details), 12).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _open_fleet_fittings(crew: bool) -> void:
	var window := preload("res://fleet_fit_window.gd").new()
	window.name = "FleetFitWindow"
	window.hide()
	var host: VBoxContainer
	if is_instance_valid(_interior):
		window.theme = _interior.theme
		if _interior.view_mode == Interior.Mode.FACILITY:
			host = _open_ledger_page("船员分工" if crew else "维修与改装")
	add_child(window)
	window.completed.connect(_save_receipt.bind(true))
	window.open(game, crew, host)


func _open_ledger_page(title: String) -> VBoxContainer:
	var ledger := _interior.get_ledger_body()
	var previous := ledger.get_node_or_null("LedgerPage")
	if previous != null:
		var close: Callable = previous.get_meta("close_page")
		close.call()
	var hidden: Array[Control] = []
	for child: Control in ledger.get_children():
		if child.visible:
			child.hide()
			hidden.append(child)
	var scroll: ScrollContainer = ledger.get_parent()
	var original_position := scroll.scroll_vertical
	var subpage := VBoxContainer.new()
	subpage.name = "LedgerPage"
	ledger.add_child(subpage)
	scroll.set_deferred("scroll_vertical", 0)
	var close_page := func():
		ledger.remove_child(subpage)
		subpage.queue_free()
		for child: Control in hidden:
			child.show()
		scroll.set_deferred("scroll_vertical", original_position)
	subpage.set_meta("close_page", close_page)
	var toolbar := HBoxContainer.new()
	subpage.add_child(toolbar)
	var heading := _label(toolbar, title, 15, GOLD)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(toolbar, "返回账簿", close_page)
	return subpage


func _foreign_room_art(slot: int) -> String:
	if game.foreign_port() == "lisbon" and slot == 7: return "residence"
	if game.location == "massawa_room" and slot == 7 and game.massawa.stage >= Opening.Massawa.SIEGE_RUMOR:
		return "room_12"
	return "room_%02d" % slot

func _has_room_story() -> bool:
	return not game._story_quiet() or (game.location in ["summons", "inn_intro", "manor"] and not game._departed)


func _show_port_dialogue() -> void:
	var title := game.title_text()
	var interior := _mount_interior(Interior.Mode.STORY, title)
	_set_interior_art(interior, _room_art(not game.crown.scene.is_empty()), title)
	_show_dialogue_text(interior)


func _show_sea_story(key: String, folder := "story") -> void:
	var interior := _mount_interior(Interior.Mode.STORY, "海上 · " + game.ship_name)
	_set_interior_art(interior, "res://art/%s/%s.png" % [folder, key], game.ship_name)
	_show_dialogue_text(interior)


func _hide_sailing_view() -> void:
	sea.hide()
	if is_instance_valid(hud):
		hud.hide()


func _room_art(crown_story := false) -> String:
	var folder := "lisbon"
	var key: String = PLATES.get(game.location, "pier")
	if game.location == "palace" or (game.location.ends_with("_room")
			and game.seville_slot == 5 and game.current_port_id() == 29):
		return "res://art/story/lisbon_trial.png"
	if crown_story and game.location == "home":
		key = "lisbon_family" if game.crown.stage == 2 else "lisbon_reward"
		folder = "story"
	elif crown_story and game.location == "bordeaux_room" and game.seville_slot == 2:
		folder = "story"
		key = "yard_encounter"
	elif game.location == "bank":
		key = "bank" if game.facility_open(Opening.BANK_SLOT) else "street"
	elif game.location == "massawa" or game.location.ends_with("_room"):
		folder = game.foreign_port()
		var slot := 3 if game.location == "massawa" else game.seville_slot
		key = "room_03" if crown_story and folder == "bordeaux" else _foreign_room_art(slot)
	return "res://art/%s/%s.png" % [folder, key]


func _set_interior_art(interior: Interior, path: String, title: String) -> void:
	var art_path := path if ResourceLoader.exists(path, "Texture2D") else "res://art/lisbon/pier.png"
	interior.set_room_artwork(load(art_path) as Texture2D, title)
	_add_mask(interior.active_art())


func _mount_interior(mode: int, title: String, interior: Interior = null) -> Interior:
	if interior == null:
		interior = Interior.new()
	interior.name = "InteriorView"
	interior.integrated = true
	interior.view_mode = mode
	interior.top_actions = {"officers": "航海士"}
	if game._crew_management_allowed("flagship"):
		interior.top_actions["crew"] = "船员分工"
	interior.top_actions.merge({"save": "即时存档", "crt": "4× 像素", "title": "回标题"})
	_interior = interior
	add_child(interior)
	interior.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(interior, _fade.get_index())
	_column.hide()
	interior.top_command.connect(_interior_top_command)
	var owner := game.country_id
	if not game.is_at_sea():
		owner = int(game.economy.port_state(game.current_port_id()).get("owner", owner))
	var crests := ["crest_portugal", "crest_spain", "crest_ottoman", "crest_england", "crest_italy", "crest_netherlands"]
	interior.set_flag_crest(crests[owner] if owner >= 0 and owner < crests.size() else "")
	_update_interior_status(title)
	return interior


func _remove_interior() -> void:
	if is_instance_valid(_interior):
		remove_child(_interior)
		_interior.queue_free()
	_interior = null
	_column.show()


func _interior_top_command(command: String) -> void:
	match command:
		"officers": _show_officer_roster()
		"crew": _open_fleet_fittings(true)
		"save": _save_manual()
		"crt": _toggle_display()
		"title": _return_to_title()


func _update_interior_status(title: String) -> void:
	var cargo := "未领船"
	if game._ship:
		var capacity := game.merchant_capacity()
		cargo = "舱 %d/%d" % [capacity - game.merchant_space(), capacity]
	_interior.set_header_status(title, "%s %s · %s" % [game.calendar_text(), Opening.Seville.clock_text(game.seville_tick), game.captain_name],
		game.balance, cargo, ceili(game.fleet_supply("food") / 10.0), ceili(game.fleet_supply("water") / 10.0), game._fleet_crew_count())


func _daily_greeting() -> String:
	var place := game.daily_place()
	if place != _daily_seen:
		_daily_seen = place
		game.note_daily_visit(place)
	return game.daily_greeting()


func _dialogue_parts(text: String) -> PackedStringArray:
	var end := text.find("　")
	if end > 0 and end < 24 and (text.find("\n") < 0 or end < text.find("\n")):
		var head := text.left(end)
		if not head.contains("。") and not head.contains("："):
			return PackedStringArray([head, text.substr(end + 1)])
	return PackedStringArray(["", text])


func _show_dialogue_text(interior: Interior) -> void:
	var greeting := _daily_greeting()
	var parts := _dialogue_parts(game.narrative_text())
	var text := parts[1]
	var prize := game.finale.prize_summary()
	if not prize.is_empty(): text = prize + "\n" + text
	if not greeting.is_empty(): text = greeting + "\n" + text
	var portrait := Portraits.for_person(parts[0], game.captain_id, _portrait_region())
	interior.set_story_dialogue(parts[0], text, portrait, [], false)
	_add_mask(interior._story_portrait, true)
	var side := interior.story_actions()
	var actions := game.actions()
	for index in actions.size():
		var action := actions[index]
		var id := str(action.id)
		var callback := _act.bind(id)
		var name_entry: LineEdit
		if game.campaign.scene == "seizure" and game.campaign.page == game.campaign.FLAGSHIP_NAMING_PAGE:
			_label(side, "旗舰船名", 14, GOLD)
			name_entry = LineEdit.new()
			name_entry.text = game.campaign.chosen_ship
			callback = func():
				if not name_entry.text.strip_edges().is_empty():
					game.campaign.chosen_ship = name_entry.text.strip_edges()
					_act(id)
		elif id == "take_prize" or (id.begins_with("finale_prize_") and id != "finale_prize_skip"):
			_label(side, "船名", 14, GOLD)
			name_entry = LineEdit.new()
			if id == "take_prize":
				name_entry.text = "拉·雷亚尔号"
			else:
				name_entry.placeholder_text = "留空沿用船型名"
			callback = func(): _act(id, name_entry.text)
		if name_entry != null:
			name_entry.max_length = 24
			side.add_child(name_entry)
		var button := _button(side, action.label, callback, index == 0)
		if name_entry != null:
			name_entry.text_submitted.connect(func(_value: String): button.pressed.emit())
		elif actions.size() == 1:
			button.grab_focus()


func _add_recruitment(side: VBoxContainer) -> void:
	var price := game.hire_price()
	_label(side, "普通水手　每人 %d 金币" % price, 17)
	var vessel := OptionButton.new()
	vessel.name = "SailorDestination"
	vessel.add_item("旗舰 · %s　%d / %d" % [game.ship_name, game.sailors, game.sailor_capacity(0)])
	for index in game.fleet_prizes.size():
		var ship: Dictionary = game.fleet_prizes[index]
		vessel.add_item("%d 号船 · %s　%d / %d" % [index + 2, ship.name, ship.staff, game.sailor_capacity(index + 1)])
	vessel.disabled = game.fleet_prizes.is_empty()
	vessel.fit_to_longest_item = false
	vessel.clip_text = true
	vessel.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	side.add_child(vessel)
	var row := HBoxContainer.new()
	side.add_child(row)
	var quantity := SpinBox.new()
	quantity.name = "SailorQuantity"
	quantity.min_value = 1
	quantity.max_value = maxi(1, game.hire_limit())
	quantity.value = 1
	quantity.update_on_text_changed = true
	var recruit := func():
		var count := int(quantity.value)
		if game.hire_sailors(count, vessel.selected):
			_render()
			_save_receipt("已雇用 %d 名水手。" % count)
	var hire := _add_quantity_action(row, quantity, 88, "雇用水手 · %d 金币" % price, recruit, true)
	hire.name = "RecruitSailors"
	hire.disabled = game.hire_limit() < 1
	vessel.item_selected.connect(func(index: int):
		var limit := game.hire_limit(index)
		quantity.max_value = maxi(1, limit)
		hire.disabled = limit < 1
	)
	quantity.value_changed.connect(func(value: float): hire.text = "雇用水手 · %d 金币" % (int(value) * price))


func _show_officer_roster(recruiting := false, pending_id := "") -> void:
	var heading := "会见航海士" if recruiting else "航海士名册"
	if is_instance_valid(_interior) and _interior.view_mode == Interior.Mode.FACILITY:
		var ledger_page := _open_ledger_page(heading)
		var roster := VBoxContainer.new()
		roster.name = "OfficerRoster"
		ledger_page.add_child(roster)
		_populate_officer_roster(roster, recruiting, pending_id)
		return
	var host: Control = _interior._safe_root if is_instance_valid(_interior) else _body
	var sailing_before := is_instance_valid(sea) and sea.dialogue_paused
	var before := host.get_node_or_null("OfficerRoster")
	if is_instance_valid(sea) and before == null:
		sea.dialogue_paused = true
	if before != null:
		sailing_before = before.get_meta("was_paused", false)
		host.remove_child(before)
		before.queue_free()
	var panel := PanelContainer.new()
	panel.name = "OfficerRoster"
	panel.set_meta("was_paused", sailing_before)
	if is_instance_valid(_interior):
		panel.theme_type_variation = "LedgerPanel"
	else:
		var background := StyleBoxFlat.new()
		background.bg_color = Color("#14282f")
		for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
			background.set_content_margin(side, 16)
		panel.add_theme_stylebox_override("panel", background)
	host.add_child(panel)
	var layout := VBoxContainer.new()
	panel.add_child(layout)
	var toolbar := HBoxContainer.new()
	layout.add_child(toolbar)
	var title := _label(toolbar, heading, 23, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(toolbar, "关闭名册", func():
		panel.queue_free()
		if is_instance_valid(sea): sea.dialogue_paused = sailing_before
	)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_populate_officer_roster(list, recruiting, pending_id)


func _populate_officer_roster(list: VBoxContainer, recruiting: bool, pending_id: String) -> void:
	var members := game.recruit_roster.officers()
	var cap: int = game.recruit_roster.MAX_OFFICERS
	var experience := game.voyage_experience
	var captain := HBoxContainer.new()
	list.add_child(captain)
	_add_person_portrait(captain, Portraits.for_person(game.captain_name, game.captain_id), Vector2(40, 48))
	_label(captain, "%s　航海等级 %d　战斗等级 %d" % [game.captain_name, experience.navigation, experience.combat], 20, GOLD)
	_label(list, "航海经验 %d　战斗经验 %d" % [experience.navigation_xp, experience.combat_xp], 17)
	_label(list, "随行航海士　%d / %d" % [game.officer_capacity_count(), cap], 19, GOLD)
	for name in game.crew_names.slice(1):
		var companion := HBoxContainer.new()
		list.add_child(companion)
		_add_person_portrait(companion, Portraits.for_person(name), Vector2(40, 48))
		_label(companion, name, 17)
	for officer in members:
		_add_officer_profile(list, officer)
		_label(list, "忠诚 %d　月薪 %d 金币" % [officer.loyalty, officer.wage], 17)
	if not recruiting:
		return
	for candidate in game.officer_offers():
		_add_officer_profile(list, candidate)
		var id: String = candidate.id
		if pending_id == id:
			_label(list, "月薪 %d 金币" % candidate.wage, 17)
			_button(list, "同意雇用%s" % candidate.name, func():
				if game.hire_officer(id): _record_officer_choice("%s已加入船队。" % candidate.name)
			)
			_button(list, "暂不雇用%s" % candidate.name, func(): _show_officer_roster(true))
			continue
		if int(candidate.facility) == 1:
			var treat := _button(list, "请%s喝酒 · %d 金币" % [candidate.name, candidate.drink_cost], func():
				if game.treat_officer(id): _record_officer_choice("请%s喝了一杯酒。" % candidate.name)
			)
			treat.disabled = game.balance < int(candidate.drink_cost)
		if game.treasure_seller(id) and game.court.commission.phase==3:
			var sale:=_button(list,"购买%s · 1000 金币"%game.royal_chart_name(),func():
				if game.buy_treasure_chart(id):_record_officer_choice("已收到藏宝图。")
			)
			sale.disabled=game.balance<1000 or game.inventory.size()>=game.Outfitter.PACK_LIMIT
		var invite := _button(list, "邀请%s" % candidate.name, func():
			var response := game.officer_response(candidate)
			if response.is_empty():
				_show_officer_roster(true, id)
			else:
				_message(response)
		)
		invite.disabled = game.officer_capacity_count() >= cap or (game.treasure_seller(id) and game.court.commission.phase<4)


func _add_person_portrait(row: HBoxContainer, texture: Texture2D, minimum: Vector2) -> void:
	if texture == null:
		return
	var portrait := TextureRect.new()
	portrait.name = "PersonPortrait"
	portrait.texture = texture
	portrait.custom_minimum_size = minimum
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(portrait)
	_add_mask(portrait, true)


func _add_officer_profile(list: VBoxContainer, officer: Dictionary) -> void:
	var row := HBoxContainer.new()
	if _interior != null and _interior.is_ancestor_of(list):
		var card := PanelContainer.new()
		card.theme_type_variation = "InsetPanel"
		list.add_child(card)
		card.add_child(row)
	else:
		list.add_child(row)
	_add_person_portrait(row, Portraits.for_officer(officer), Vector2(40, 48))
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(details)
	_label(details, officer.name, 20, GOLD)
	var stats: Dictionary = officer.get("stats", {})
	var values := PackedStringArray()
	for field in stats:
		values.append("%s %s" % [field, stats[field]])
	if not values.is_empty():
		_label(details, "　".join(values), 17).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _record_officer_choice(message: String) -> void:
	_render()
	if _autosave():
		_message(message)
	_show_officer_roster(true)


func _pause_for_sea_window(window: Window) -> void:
	var helm := sea
	helm.dialogue_paused = true
	window.tree_exiting.connect(func():
		if is_instance_valid(helm):
			helm.dialogue_paused = false
	)


func _open_sea_watch() -> void:
	if not is_instance_valid(sea) or sea.dialogue_paused: return
	var window := AcceptDialog.new()
	window.title = "海面观测"
	window.ok_button_text = "返回航行"
	window.close_requested.connect(window.queue_free)
	window.confirmed.connect(window.queue_free)
	add_child(window)
	_pause_for_sea_window(window)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	window.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	var land := sea.watch_land()
	if not land.is_empty():
		_label(body, "港口　" + "、".join(land), 18, PAPER)
	var fleets := sea.watch_contacts()
	for contact in fleets:
		_label(body, "%s　%s" % [str(contact.name), str(contact.affiliation)], 18, PAPER)
	if land.is_empty() and fleets.is_empty():
		_label(body, "视野内没有可辨认的港口或舰队。", 18, PAPER)
	var position := sea._ship
	var result := _label(body, "", 18, PAPER)
	for item in Opening.SeaObservation.instruments(game.inventory):
		var reading := Opening.SeaObservation.bearing(position, int(item.detail))
		_button(body, "使用" + str(item.name), func(): result.text = reading)
	if game.sailing_weather.oil_days > 0:
		_label(body,"圣香油防护剩余 %d 天" % game.sailing_weather.oil_days,17,PAPER)
	if Opening.Outfitter.POCKET_WATCH in game.inventory:
		_button(body,"使用怀表",func(): result.text = Opening.Seville.clock_text(game.seville_tick))
	if Opening.Outfitter.CAT in game.inventory:
		_button(body,"看看猫",func(): result.text = "喵——")
	var displayed := {}
	for item: String in game.inventory:
		if not displayed.has(item) and Opening.Outfitter.identify(item).get("kind", -1) == Opening.Outfitter.CONSUMABLE_KIND:
			displayed[item] = true
			_button(body,"使用" + item,func():
				if game.use_sea_consumable(item, position):
					_refresh_sailing_status()
					_autosave()
					window.hide()
					window.queue_free()
			)
	var maps := Opening.TreasureCharts.held(game.inventory)
	if not maps.is_empty():
		_button(body,"藏宝图",_show_sea_charts.bind(body,maps))
	window.popup_centered_clamped(Vector2i(420, 330), 0.9)


func _show_sea_charts(previous: VBoxContainer, maps: Array[String]) -> void:
	previous.hide()
	var reader := VBoxContainer.new()
	reader.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	previous.get_parent().add_child(reader)
	_show_sea_chart_list(reader,previous,maps)


func _show_sea_chart_list(reader: VBoxContainer, previous: VBoxContainer, maps: Array[String]) -> void:
	_clear(reader)
	reader.add_child(Opening.TreasureCharts.selector(maps,_show_sea_treasure_chart.bind(reader,previous,maps)))
	_button(reader,"返回观测",func():
		reader.hide()
		reader.queue_free()
		previous.show()
	)


func _show_sea_treasure_chart(chart: String, reader: VBoxContainer, previous: VBoxContainer, maps: Array[String]) -> void:
	var site := game.treasure_chart_site(chart)
	if site.x < 0: return
	_clear(reader)
	_label(reader,chart,20,PAPER)
	reader.add_child(Opening.TreasureCharts.picture(site))
	_button(reader,"收起藏宝图",_show_sea_chart_list.bind(reader,previous,maps))


func _open_voyage_chart() -> void:
	if game.is_at_sea() and (not is_instance_valid(sea) or sea.dialogue_paused): return
	var chart_window := preload("res://cartography_window.gd").new()
	add_child(chart_window)
	if game.is_at_sea():
		_pause_for_sea_window(chart_window)
	chart_window.open_chart(game.chart)


## Mounts the port UI over the Lisbon street page. Falls back to the side-view
## street walker (return false) when this port has no MD town dataset, so old
## ports and foreign towns keep working untouched.
const FACILITY_PAGES := ["market", "shop", "guild", "bank", "inn", "yard", "church",
	"palace", "pier", "home", "manor", "regional_pier"]
const FACILITY_ICONS := {
	0: "icon_market", 1: "icon_tavern", 2: "icon_shipyard", 3: "icon_pier",
	4: "icon_tavern", 5: "icon_palace", 6: "icon_guild", 7: "icon_chart",
	8: "icon_bank", 9: "icon_itemshop", 10: "icon_church",
}
const FACILITY_KEYS := ["market", "tavern", "shipyard", "pier", "inn", "palace", "guild",
	"home", "bank", "outfitter", "church"]


func _facility_slot() -> int:
	if game.location.ends_with("_room"): return game.seville_slot
	if game.location == "regional_pier": return 3
	if game.location in ["home", "manor"]: return 7
	return int(Opening.LISBON_SLOTS.get(game.location, -1))


func _portrait_region() -> String:
	if game.location == "regional_pier":
		var port: Variant = Opening.TOWN_IDS.find_key(game.current_port_id())
		return str(port) if port != null else ""
	return game.foreign_port()


func _is_facility() -> bool:
	return game != null and (game.location in FACILITY_PAGES or game.location.ends_with("_room"))


func _sync_facility_dock() -> void:
	var embedded := is_instance_valid(_interior) and _interior.view_mode == Interior.Mode.FACILITY
	if not _is_facility() or (not embedded and (page == "play" or not _body)):
		if is_instance_valid(_facility_dock):
			_facility_dock.get_parent().remove_child(_facility_dock)
			_facility_dock.queue_free()
		_facility_dock = null
		return
	if is_instance_valid(_facility_dock):
		return
	var dock := PortDockScene.new()
	dock.embedded = true
	_facility_dock = dock
	var host: Control = _interior.facility_dock_host() if embedded else _body
	host.add_child(dock)
	dock.visible = embedded
	dock.command.connect(_port_dock_command)


func _port_dock_command(id: String) -> void:
	var ids := _action_ids()
	var back := "to_street" if "to_street" in ids else "back"
	if game.location == "regional_pier":
		if id == "sail" and "sail" in ids:
			_act("sail")
		elif "enter_harbor_town" in ids:
			_act("enter_harbor_town")
		return
	if id == "sail" and "sail" in ids:
		_act("sail")
		return
	_act(back)
	var town_actions := _action_ids()
	if id in ["fleet", "sail"]:
		var pier := "pier" if "pier" in town_actions else "door_3"
		if pier in town_actions: _act(pier)
	elif id == "logbook":
		var inn := "inn" if "inn" in town_actions else "door_1"
		if inn in town_actions: _act(inn)


func _action_ids() -> Array[String]:
	var ids: Array[String] = []
	for entry: Dictionary in game.actions():
		ids.append(str(entry.get("id", "")))
	return ids


func _mount_port_ui(parent: Control) -> bool:
	var pid := PortUIBridge.port_id(game)
	if not PortUIBridge.has_md_town(pid):
		return false
	if is_instance_valid(port_ui):
		port_ui.queue_free()
		port_ui = null
	var ui := PortUIScene.instantiate() as Control
	if ui == null:
		return false
	parent.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.bind_live_state(PortUIBridge.live_state(game, street_cell))
	_add_mask(ui._town_map_rect, true)
	ui.facility_opened.connect(func(fid: String) -> void:
		var action := PortUIBridge.facility_action(fid)
		if not action.is_empty():
			_act(_town_facility_action(action))
	)
	ui.purchase_handler = func(item: Dictionary) -> void:
		if not game._at_outfitter():
			_act(_town_facility_action("shop"))
		var action := str(item.get("action", ""))
		if not action.is_empty():
			_act(action)
	ui.depart_requested.connect(func(_state: Dictionary) -> void:
		_act(_town_facility_action("pier"))
	)
	port_ui = ui
	return true


func _town_facility_action(facility: String) -> String:
	if game.location in Opening.FOREIGN_TOWNS:
		return "door_%d" % Opening.LISBON_SLOTS[facility]
	return facility


## Mounts the portolan touch HUD over the sea chart and wires it to the voyage.
## Desktop keeps the existing helm and buttons; the HUD only appears where there
## is a touchscreen, so both layouts never fight for the same corner.
func _mount_touch_hud() -> void:
	if is_instance_valid(hud_bridge):
		hud_bridge.queue_free()
		hud_bridge = null
	if is_instance_valid(hud):
		hud.queue_free()
		hud = null
	var packed := load("res://hud/scenes/SailingHUD.tscn") as PackedScene
	if packed == null:
		return
	hud = packed.instantiate() as SailingHUD
	if hud == null:
		return
	hud.host_area = sea
	_body.add_child(hud)
	hud_bridge = HudBridge.new()
	add_child(hud_bridge)
	if not hud_bridge.bind(hud, sea, game):
		hud.queue_free()
		hud = null
		return
	hud_bridge.chart_requested.connect(_open_voyage_chart)
	hud_bridge.dock_requested.connect(func() -> void:
		if is_instance_valid(sea):
			sea.request_dock()
	)

func _refresh_sailing_layout() -> void:
	if not is_instance_valid(hud) or not is_instance_valid(sea):
		return
	var touch := PortLayout.compute(get_viewport_rect().size).is_touch_profile
	hud.visible = touch and sea.is_visible_in_tree() and not is_instance_valid(_sea_dialogue)
	if is_instance_valid(_sea_chart_button):
		_sea_chart_button.visible = not touch
	if is_instance_valid(_sea_watch_button):
		_sea_watch_button.offset_top = 110 if touch else 10
		_sea_watch_button.offset_bottom = 152 if touch else 44
	if is_instance_valid(_sea_shore_button):
		_sea_shore_button.offset_top = -110 if touch else -58
		_sea_shore_button.offset_bottom = -62 if touch else -10
	sea._hint.position.y = 64 if touch else 8
	_sailing_status.position.y = 92 if touch else 36
	sea._dock_button.offset_top = -110 if touch else -58
	sea._dock_button.offset_bottom = -62 if touch else -10
	sea._fleet_button.offset_top = sea._dock_button.offset_top
	sea._fleet_button.offset_bottom = sea._dock_button.offset_bottom
	sea._village_button.offset_top = -156 if touch else -104
	sea._village_button.offset_bottom = -114 if touch else -62


func _on_sailing(distance: float) -> void:
	var state := sea.ship_state()
	game.chart.observe(Vector2(state.x, state.y))
	var found := game.discoveries.scan(Vector2(state.x, state.y))
	if not sea.clocked_motion:
		var before := game._sea_days*48 + game.seville_tick
		game.sail_distance(distance)
		_advance_sea_fleets(game._sea_days*48 + game.seville_tick - before)
	if game.captain_id == "otto" and game.otto.target.x >= 0 and sea.mission_fleet_position != game.otto.target:
		sea.mission_fleet_id = 1001
		sea.mission_fleet_label = game.otto.mission_name()
		sea.mission_fleet_position = game.otto.target
		sea._update_dock()
		sea.queue_redraw()
	_report_sea_sightings(found)
	_after_sea_time(sea.clocked_motion)

func _report_sea_sightings(found: Array[Dictionary]) -> void:
	if found.is_empty(): return
	var names := PackedStringArray()
	var gain := 0
	for site: Dictionary in found:
		names.append(site.name)
		gain += int(site.fame)
	sea.show_discovery("发现%s　冒险声望 +%d" % ["、".join(names), gain])
	_autosave()

func _at_anchor(ticks: int) -> void:
	if not is_instance_valid(sea) or sea.dialogue_paused:return
	var before := game._sea_days*48 + game.seville_tick
	game.pass_sea_ticks(ticks)
	_advance_sea_fleets(game._sea_days*48 + game.seville_tick - before)
	if not game.sailing_weather.storm and not game.voyage_lost:
		var reach := game.sea_lookout_reach()
		var intuition := game.sea_lookout_intuition()
		var roll := posmod(hash(Vector3i(game._bank_elapsed_days, game.seville_tick, game.sailing_weather.seed)), 200)
		_report_sea_sightings(game.discoveries.scan(sea._ship, reach, intuition, roll))
	_after_sea_time()

func _advance_sea_fleets(ticks:int) -> void:
	if ticks > 0:
		var end := game._sea_days * 48 + game.seville_tick
		var wind := (game.sailing_weather.direction << 3) | game.sailing_weather.strength
		game.fleet_contacts.sail_ticks(end-ticks,ticks,Vector2i(sea._ship.floor()),wind)
		sea._update_fleet_button()
		sea.queue_redraw()
	if game.captain_id != "catalina" or game.campaign.stage != game.Catalina.PEROT_FIGHT:return
	game.campaign.pursue(sea._ship,ticks)
	sea.mission_fleet_position = game.campaign.target
	sea._update_dock()
	sea.queue_redraw()

func _after_sea_time(observe_weather := true) -> void:
	if observe_weather:
		game.update_sailing_weather(sea._ship)
	if game.voyage_lost:
		_render()
		_autosave()
	else:
		_refresh_sailing_status()
		if (not game.campaign.scene.is_empty() or not game.ali.scene.is_empty()) and not sea.dialogue_paused:
			var position := sea.ship_state()
			_render()
			sea.restore_ship(position)
			_autosave()
			return
		if (game.sea_event_active or not game.pending_forecast.is_empty()) and not sea.dialogue_paused:
			_sync_sea_event()
			_autosave()


func _open_shore() -> void:
	if not is_instance_valid(sea) or sea.dialogue_paused: return
	var helm := sea
	helm.dialogue_paused = true
	var shore := preload("res://shore_exploration.gd").new()
	shore.name = "ShoreCamp"
	helm.add_child(shore)
	var position := helm.ship_state()
	shore.open(game,Vector2(position.x,position.y))
	shore.searched.connect(_autosave)
	shore.closed.connect(func():
		helm.dialogue_paused = false
		helm.remove_child(shore)
		shore.queue_free()
	)
	shore.waited.connect(func(ticks: int):
		var before := game._sea_days*48 + game.seville_tick
		game.pass_sea_ticks(ticks)
		_advance_sea_fleets(game._sea_days*48 + game.seville_tick - before)
		if game.sea_event_active or game.voyage_lost or not game.campaign.scene.is_empty() or not game.ali.scene.is_empty() or not game.otto.scene.is_empty():
			game.leave_camp()
			shore.closed.emit()
			_after_sea_time(false)
		else:
			_refresh_sailing_status()
	)

func _visit_village(site_id: int) -> void:
	if game.sea_event_active or not game.discoveries.enter_village(site_id): return
	_show_village()
	_autosave()


@warning_ignore("integer_division")
func _finding_picture(site: int) -> Texture2D:
	# prefer the redrawn 128x128 plate, then the per-id original icon, then the
	# packed atlas, so an older checkout still renders
	var painted := "res://art/discovery_art/%d.png" % site
	if ResourceLoader.exists(painted):
		return load(painted) as Texture2D
	var path := "res://art/discoveries/%d.png" % site
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	var row := site - game.discoveries.FIRST_VILLAGE_ID
	var picture := AtlasTexture.new()
	picture.atlas = FINDING_ICONS
	picture.region = Rect2i(row%10*32,row/10*32,32,32)
	return picture


func _show_village(message := "") -> void:
	if is_instance_valid(_village_panel):
		sea.remove_child(_village_panel)
		_village_panel.queue_free()
	sea.dialogue_paused = true
	_village_panel = PanelContainer.new()
	sea.add_child(_village_panel)
	_village_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var choices := VBoxContainer.new()
	_village_panel.add_child(choices)
	_label(choices, "村落", 24, GOLD)
	if game.raid_food>0:
		if not message.is_empty():_label(choices,message,18)
		_label(choices,"待装粮食　%d 桶"%game.raid_food,18)
		var ships := OptionButton.new()
		for index in game.cargo_ships():
			var ship_name: String = game.ship_name if index==0 else game.fleet_prizes[index-1].name
			ships.add_item("%s　空舱 %d 桶"%[ship_name,game.ship_hold_space(index)],index)
		choices.add_child(ships)
		var barrels := SpinBox.new()
		barrels.name="RaidFoodAmount"
		choices.add_child(barrels)
		var load_food := _button(choices,"装入粮食",func():
			if game.load_raid_food(ships.get_selected_id(),int(barrels.value)):
				_show_village("粮食已装船。")
				_refresh_sailing_status()
				_autosave()
		)
		var update_amount := func(_row: int):
			barrels.max_value=mini(game.raid_food,game.ship_hold_space(ships.get_selected_id()))
			barrels.value=barrels.max_value
			load_food.disabled=barrels.max_value<1
		ships.item_selected.connect(update_amount)
		update_amount.call(0)
		_button(choices,"放弃剩余粮食",func():
			game.raid_food=0
			_show_village()
			_autosave()
		)
		return
	var site: int = game.discoveries.village_id
	if game.discoveries.has_finding(site):
		var row := HBoxContainer.new()
		choices.add_child(row)
		var image := TextureRect.new()
		image.name = "FindingPicture"
		image.texture = _finding_picture(site)
		image.custom_minimum_size = Vector2(64,64)
		image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.add_child(image)
		var record: Dictionary = game.discoveries.VILLAGES.data[site-game.discoveries.FIRST_VILLAGE_ID]
		_label(row, record.finding, 22)
		var name_ja := str(record.get("name_ja", ""))
		if not name_ja.is_empty():
			_label(row, name_ja, 16)
	if not message.is_empty(): _label(choices, message, 18)
	_button(choices, "探索", _explore_village)
	_button(choices, "款待村民 · 2 桶粮食", _entertain_village).disabled = not game.cargo_ships().any(func(index):return game.ship_supply(index,"food")>=20)
	_button(choices,"掠夺粮食",_confirm_village_raid)
	_button(choices,"等待",_wait_in_village)
	_button(choices, "返回船上", _leave_village)


func _explore_village() -> void:
	var result := game.explore_village()
	var message := ""
	match result.status:
		"found":
			message = "发现了%s。" % result.finding
			if result.crew_lost > 0: message += " 失去 %d 名水手。" % result.crew_lost
		"already_found": message = "已记录：%s。" % result.finding
		"need_hospitality": message = "村民还不愿透露消息。"
		_: message = "船上没有可以出发的水手。"
	_refresh_sailing_status()
	_show_village(message)
	_autosave()


func _entertain_village() -> void:
	if not game.entertain_village():return
	_refresh_sailing_status()
	_show_village("村民接受了款待。")
	_autosave()


func _confirm_village_raid() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title="掠夺粮食"
	dialog.dialog_text="要从村民手里抢夺粮食吗？"
	dialog.ok_button_text="掠夺"
	dialog.cancel_button_text="取消"
	dialog.confirmed.connect(func():
		var result := game.raid_village()
		if result.is_empty():return
		var note := "夺得了 %d 桶粮食。"%result.food
		if result.lost>0:note += " 村民反击，损失了 %d 名水手。"%result.lost
		_show_village(note)
		_refresh_sailing_status()
		_autosave()
	)
	dialog.visibility_changed.connect(func():if not dialog.visible:dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()


func _wait_in_village() -> void:
	_clear(_village_panel)
	var choices:=VBoxContainer.new()
	_village_panel.add_child(choices)
	var clock:=_label(choices,game.Seville.clock_text(game.seville_tick),22)
	_button(choices,"停止等待",func():_show_village();_autosave())
	var timer:=Timer.new()
	choices.add_child(timer)
	timer.wait_time=Sea.HALF_HOUR_SECONDS
	timer.timeout.connect(func():
		if not get_window().has_focus():return
		var before:int=game._sea_days*48+game.seville_tick
		game.pass_sea_ticks(1)
		_advance_sea_fleets(game._sea_days*48+game.seville_tick-before)
		if game.sea_event_active or game.voyage_lost or not game.campaign.scene.is_empty() or not game.ali.scene.is_empty() or not game.otto.scene.is_empty():
			_leave_village()
			_after_sea_time(false)
			return
		clock.text=game.Seville.clock_text(game.seville_tick)
		_refresh_sailing_status()
	)
	timer.start()


func _leave_village() -> void:
	game.discoveries.leave_village()
	sea.remove_child(_village_panel)
	_village_panel.queue_free()
	_village_panel = null
	sea.dialogue_paused = false
	_autosave()


func _begin_weather_report() -> void:
	_sync_sea_event()
	_autosave()


func _sync_sea_event() -> void:
	var reporter: Dictionary = {}
	if not game.pending_forecast.is_empty():
		reporter = game.weather_reporter()
		if reporter.is_empty(): game.pending_forecast = ""
	sea.dialogue_paused = game.sea_event_active or not reporter.is_empty()
	if not sea.dialogue_paused:
		if is_instance_valid(_sea_dialogue):
			_remove_interior()
			_sea_dialogue = null
			_refresh_sailing_layout()
		return
	if not is_instance_valid(_sea_dialogue):
		var event_view := preload("res://sea_dialogue.gd").new()
		_sea_dialogue = _mount_interior(Interior.Mode.STORY, "海上 · " + game.ship_name, event_view)
		_set_interior_art(event_view, "res://art/story/massawa_sortie.png", game.ship_name)
		_add_mask(event_view.portrait, true)
		event_view.continued.connect(_continue_sea_event)
		if is_instance_valid(hud):
			hud.hide()
		_update_display()
	if not game.sea_event_active:
		_sea_dialogue.show_page(reporter.name, "", game.weather_report_text(game.pending_forecast, reporter), reporter)
		return
	_sea_dialogue.show_page(game.sea_event_speaker(), game.sea_event_portrait(), game.sea_event_text())

func _continue_sea_event() -> void:
	if not game.sea_event_active and not game.pending_forecast.is_empty():
		game.pending_forecast = ""
		_sync_sea_event()
		_autosave()
	elif game.act("sea_event_next"):
		_sync_sea_event()
		_autosave()


func _refresh_sailing_status() -> void:
	sea.set_regular_fleet_day(game._sea_days, game.can_contact_fleets())
	var text := "航海 %d 天　水 %s　粮 %s　水手 %d" % [
		game._sea_days, game.stock_text("water",Opening.ALL_SHIPS), game.stock_text("food",Opening.ALL_SHIPS), game.sailors]
	text += "　%s　冒险声望 %d" % [game.calendar_text(), game.adventure_fame]
	if game.piracy_fame > 0: text += "　海盗声望 %d" % game.piracy_fame
	if game.sailing_weather.period >= 0:
		var condition := game.sailing_weather
		var course := Opening.SailingWeather.heading(sea._heading)
		text += "\n风向 吹向%s　风力 %d　航速 %d 节" % [Opening.SailingWeather.DIRECTIONS[condition.direction], condition.strength, game.sailing_knots(course)]
		if condition.storm: text += "　暴风雨"
	if not game.weather_notice.is_empty(): text += "\n" + game.weather_notice
	if game.sea_health.rats: text += "　鼠患"
	if game.sea_health.scurvy: text += "　坏血病"
	if not game.sea_item_notice.is_empty(): text += "\n" + game.sea_item_notice
	if game.finale.stage == Opening.Finale.SEEK_ALLIES:
		text += "\n在港外与西班牙舰队交涉。"
	elif game.finale.stage == Opening.Finale.SEEK_MARTINEZ:
		text += "\n马丁内斯的舰队在亚马孙河上游。"
	if game.massawa.stage == Opening.Massawa.BATTLE and not game.massawa.is_sea_scene():
		text += "\n向马萨瓦东南、亚丁外海航行，接近奥斯曼舰队可接战。"
	if not game.supply_notice.is_empty():
		text += "\n" + game.supply_notice
	if _sailing_status.text != text:
		_sailing_status.text = text


func _begin_defense_encounter() -> void:
	if not is_instance_valid(sea) or not sea.can_engage() or not game.is_at_sea(): return
	if game.sea_event_active or game.discoveries.village_id >= 0: return
	music.play_sfx("sea_alert")
	if game.captain_id == "catalina" and sea.mission_fleet_id == 1000:
		var pos := sea.ship_state()
		if game.campaign.engage(game,Vector2(pos.x,pos.y)):
			_render()
			sea.restore_ship(pos)
			_autosave()
		return
	if game.captain_id == "otto" and sea.mission_fleet_id == 1001:
		var pos := sea.ship_state()
		if game.otto.engage(game, Vector2(pos.x, pos.y)):
			_render()
			sea.restore_ship(pos)
			_autosave()
		return
	var met := game.finale.encounter(sea.mission_fleet_id) if sea.mission_fleet_id >= 0 else game.massawa.encounter()
	if not met: return
	var position := sea.ship_state()
	_render()
	sea.restore_ship(position)
	_autosave()


func _begin_regular_encounter(id: String) -> void:
	if not is_instance_valid(sea):
		return
	var position := sea.ship_state()
	if not game.contact_fleet(id, Vector2(position.x, position.y)):
		return
	_render()
	sea.restore_ship(position)
	_autosave()


func _confirm_host_gift(action: String, label: String) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.name = "HostGift"
	dialog.title = "赠送礼物"
	dialog.dialog_text = label + "？"
	dialog.ok_button_text = "送出"
	dialog.cancel_button_text = "算了"
	dialog.confirmed.connect(_act.bind(action), CONNECT_ONE_SHOT)
	dialog.visibility_changed.connect(func(): if not dialog.visible: dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered_clamped(Vector2i(380,160),0.9)

func _confirm_fortune(action: String, title: String) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.name = "FortuneFee"
	dialog.title = title
	dialog.dialog_text = "占卜一次要收 50 金币。要看看你的运势吗？"
	dialog.ok_button_text = "请占卜"
	dialog.cancel_button_text = "算了"
	dialog.confirmed.connect(_act.bind(action), CONNECT_ONE_SHOT)
	dialog.visibility_changed.connect(func(): if not dialog.visible: dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered_clamped(Vector2i(380,160),0.9)

func _inspect_shop_item(action: String) -> void:
	var item := Opening.Outfitter.item(action.get_slice("_",2).to_int())
	if item.name in game.inventory:
		_act(action)
		return
	var dialog := ConfirmationDialog.new()
	dialog.name = "ShopItemDetails"
	dialog.title = item.name
	dialog.dialog_text = "%s\n\n售价　%d 金币%s" % [item.summary,item.price,Opening.Outfitter.description(item)]
	dialog.dialog_autowrap = true
	dialog.ok_button_text = "确认买入"
	dialog.cancel_button_text = "返回柜台"
	dialog.confirmed.connect(_act.bind(action),CONNECT_ONE_SHOT)
	dialog.visibility_changed.connect(func(): if not dialog.visible: dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered_clamped(Vector2i(420,210),0.9)


func _act(id: String, prize_name := "", inn_hour: int = 8, donation: int = 0) -> void:
	var ship_position := sea.ship_state() if is_instance_valid(sea) else {}
	var before := game.location
	var before_slot := game.seville_slot
	var before_pier := game.regional_id
	if is_instance_valid(street):
		street_cell = street.cell
	var departure := game.to_save() if id in ["sail", "confirm_sail"] else {}
	if game.act(id, inn_hour, donation, prize_name):
		if id == "take_prize" and not prize_name.strip_edges().is_empty(): game.rename_prize(prize_name)
		if not departure.is_empty() and game.is_at_sea():
			departure.erase("departure_confirmation")
			_last_departure = departure
		if before.ends_with("_room") and game.location == before.trim_suffix("_room"):
			street_cell = game.facility_steps()[before_slot]
		elif id == "enter_harbor_town":
			street_cell = game.facility_steps()[3]
		elif game.location == "street" and before == "inn_intro":
			street_cell = Street.ENTRANCES.inn
		elif game.location == "square":
			street_cell = Street.ENTRANCES.get(before, Street.MANOR)
		notice = ""
		_render()
		if before == "sea" and is_instance_valid(sea) and not ship_position.is_empty():
			sea.restore_ship(ship_position)
		elif before.trim_suffix("_room") in Opening.FOREIGN_TOWNS and game.is_at_sea():
			sea.depart_from(before.trim_suffix("_room"))
		elif before == "regional_pier" and game.is_at_sea():
			sea.depart_from("pier_%d" % before_pier)
		if game.last_receipt.is_empty():
			_autosave()
		else:
			_save_receipt(game.last_receipt)


func _arrive(port: String) -> void:
	if port.begins_with("pier_"):
		var town: Variant = Opening.TOWN_IDS.find_key(port.trim_prefix("pier_").to_int())
		if town != null: port = str(town)
	if (port.begins_with("pier_") and game.dock_regional(port.trim_prefix("pier_").to_int())) or game.dock_foreign(port):
		street_cell = game.facility_steps()[3]
		notice = "已靠泊" + game.title_text()
		_render()
		_autosave()


func _dock() -> void:
	if game.dock_lisbon():
		if game.location == "lisbon": street_cell = game.facility_steps()[3]
		notice = "已靠泊里斯本"
		_render()
		_autosave()


func _navigate(target: String) -> void:
	page = target
	notice = ""
	_render()


func _return_to_title() -> void:
	if page == "play" and not _autosave():
		return
	game = null
	_navigate("title")


func _message(value: String) -> void:
	notice = value
	if is_instance_valid(_status):
		_status.text = value
		if _is_opening_menu():
			_status.visible = not value.is_empty()
	if is_instance_valid(_interior) and _interior.view_mode == Interior.Mode.FACILITY:
		_interior.set_facility_quote(value)
		_update_interior_status(_interior._lbl_room_title.text)
	elif is_instance_valid(_interior):
		_interior.set_story_notice(value)


func _save(slot: String) -> bool:
	if game == null or page != "play":
		return false
	var saved := game.to_save()
	if is_instance_valid(_epilogue):saved["epilogue_seconds"]=fmod(_epilogue.seconds,108.0)
	if game.is_at_sea() and not _last_departure.is_empty():
		saved["departure_snapshot"] = _last_departure
	var position_cell := street.cell if is_instance_valid(street) else street_cell
	var cell_key := game.location + "_cell" if game.location in Opening.FOREIGN_TOWNS else "street_cell"
	saved[cell_key] = [position_cell.x, position_cell.y]
	return slots.write(slot, saved, sea.ship_state() if is_instance_valid(sea) else {})


func _save_receipt(receipt: String, refresh := false) -> void:
	var saved := _autosave()
	if refresh:
		_render()
	if not saved:
		receipt += "\n自动存档失败，请在离开游戏前重新保存。"
	_message(receipt)


func _autosave() -> bool:
	if not _save("auto"):
		_message("自动存档失败，请检查可用存储空间。")
		return false
	if is_instance_valid(sea):
		_last_sea_checkpoint = sea.ship_state()
		_last_sea_clock = game._sea_days*48+game.seville_tick
	return true


func _save_manual() -> void:
	_message("即时存档已保存" if _save("manual") else "即时存档失败，请检查可用存储空间。")


func _load_slot(slot: String) -> void:
	for candidate in slots.candidates(slot):
		var next := Opening.new()
		if not next.restore(candidate.game):
			continue
		var ship_state := {}
		if next.is_at_sea() and not next.voyage_lost and not next.has_reached_ending():
			var chart := Sea.new()
			ship_state = chart.decode_ship_state(candidate.sea)
			chart.free()
			if ship_state.is_empty():
				continue
			if next.camp_cell != Opening.NO_CAMP and not next.shore_landing_allowed(Vector2i(ship_state.position.floor()), next.camp_cell):
				continue
		street_cell = next.facility_steps()[3] if next.location in Opening.FOREIGN_TOWNS else Street.MANOR
		var cell_key := next.location + "_cell" if next.location in Opening.FOREIGN_TOWNS else "street_cell"
		var point: Variant = candidate.game.get(cell_key)
		if point is Array and point.size() == 2 and point[0] is float and point[1] is float:
			street_cell = Vector2i(int(point[0]), int(point[1]))
		_last_departure = {}
		var snapshot: Variant = candidate.game.get("departure_snapshot")
		if next.is_at_sea() and snapshot is Dictionary and _valid_departure(snapshot):
			_last_departure = snapshot
		game = next
		var resume_time: Variant=candidate.game.get("epilogue_seconds",0.0)
		# Rendering normally carries the live credits clock forward. A loaded slot owns its own clock.
		_epilogue = null
		_ending_seek=clampf(float(resume_time),0,107.9) if (resume_time is float or resume_time is int) and is_finite(resume_time) else 0.0
		_navigate("play")
		if is_instance_valid(_epilogue) and music.playing:music.seek(_ending_seek)
		if not ship_state.is_empty():
			sea.apply_ship_state(ship_state)
		if next.camp_cell != Opening.NO_CAMP and not next.voyage_lost:
			_open_shore()
		slots.confirm_loaded(slot, int(candidate.bank))
		_message("已读取即时存档" if slot == "manual" else "已继续上次航程")
		return
	_message("存档无法读取，请尝试另一个存档。")


func _valid_departure(snapshot: Dictionary) -> bool:
	var saved_game := Opening.new()
	return saved_game.restore(snapshot) and (saved_game.at_supply_pier() or saved_game.location in Opening.FOREIGN_TOWNS)


func _recover_departure() -> void:
	var recovered := Opening.new()
	if not recovered.restore(_last_departure):
		_message("无法读取出港前存档。")
		return
	game = recovered
	street_cell = game.facility_steps()[3] if not game.foreign_port().is_empty() else Street.ENTRANCES.pier
	_last_departure = {}
	_navigate("play")
	if _autosave():
		_message("已回到本次出港前。")


func _toggle_display() -> void:
	crt = not crt
	_update_display()
	_save_preferences()

func _save_preferences() -> void:
	var prefs := ConfigFile.new()
	prefs.set_value("audio","muted",music.muted)
	prefs.set_value("display", "crt", crt)
	prefs.save("user://display.cfg")


func _update_display() -> void:
	_mode.text = "画面　CRT 扫描线" if crt else "画面　4× 像素"
	if is_instance_valid(_interior):
		var display: Button = _interior.top_buttons.get("crt")
		display.text = "CRT" if crt else "4× 像素"
		display.tooltip_text = _mode.text
	if DisplayServer.get_name()!="headless" and _hd_material.shader==null:
		_hd_material.shader = SCALE4X
	for layer in get_tree().get_nodes_in_group("voyage_display_art"):
		if is_ancestor_of(layer): layer.material = null if crt else _hd_material
	for mask in get_tree().get_nodes_in_group("voyage_crt_masks"):
		if is_ancestor_of(mask): mask.visible = crt


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST] and page == "play" and is_instance_valid(game):
		_autosave()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_inside_tree():
		if page == "title":
			get_tree().quit()
		else:
			_return_to_title()


func _process(delta: float) -> void:
	if not is_instance_valid(sea):
		return
	_sea_save_tick += delta
	if _sea_save_tick >= 15.0:
		_sea_save_tick = 0.0
		if sea.ship_state() != _last_sea_checkpoint or _last_sea_clock != game._sea_days*48+game.seville_tick:
			_autosave()

func _lodging_counter(side: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	side.add_child(row)
	var hour := SpinBox.new()
	hour.name = "InnWakeHour"
	hour.max_value = 23
	hour.value = 8
	hour.suffix = "时"
	hour.update_on_text_changed = true
	_add_quantity_action(row, hour, 88, "住宿至次日", func(): _act("inn_stay", "", int(hour.value)))


func _investment_counter(side: VBoxContainer) -> void:
	var sector:=game.investment_sector()
	var port_id:=game.current_port_id()
	var state:=game.economy.port_state(port_id)
	if state.is_empty():return
	var countries:=["葡萄牙","西班牙","奥斯曼","英格兰","意大利","荷兰","中立"]
	_label(side,"%s　商业 %d　工业 %d" % [countries[int(state.owner)],state.commerce,state.industry],17,GOLD)
	var limit:=game.economy.investment_limit(port_id,sector,game.balance)
	var row:=HBoxContainer.new()
	side.add_child(row)
	row.visible = limit > 0
	var amount:=SpinBox.new()
	amount.name="InvestmentAmount"
	amount.min_value=1
	amount.max_value=maxi(1,limit)
	amount.value=clampi(1000,1,maxi(1,limit))
	amount.update_on_text_changed=true
	var market := side.get_node_or_null("TradeCounter")
	if market != null:
		market.connect("completed",func(_receipt: String):
			var available := game.economy.investment_limit(port_id,sector,game.balance)
			amount.max_value = maxi(1,available)
			row.visible = available > 0
		)
	_add_quantity_action(row, amount, 145, "投资商业" if sector == "commerce" else "投资工业", func():
		var result:=game.invest(int(amount.value))
		if result.get("ok",false):
			var receipt := "已投资 %d 金币。%s，贸易声望 +%d。" % [result.cost,countries[int(result.owner)],result.trade_fame_gain]
			_save_receipt(receipt, true)
	)
