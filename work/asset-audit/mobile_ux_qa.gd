extends SceneTree
## Run with Godot 4.5.2, GL Compatibility and --audio-driver Dummy from voyage-catalog.
## --headless runs the input and layout checks. GPU readback requires a display.

const Interior := preload("res://interior_ui/scripts/interior_view.gd")
const Market := preload("res://interior_ui/scripts/market_panel.gd")
const Crew := preload("res://interior_ui/scripts/crew_allocation_panel.gd")
const Equipment := preload("res://interior_ui/scripts/equipment_drawer.gd")
const InteriorSkin := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Portraits := preload("res://character_portraits.gd")
const Crt := preload("res://opening_crt.gdshader")
const RoomStage := preload("res://rpg_stage/rpg_stage.gd")
const MARKET_ART := preload("res://art/lisbon/market.png")
const TRIAL_ART := preload("res://art/story/lisbon_trial.png")
const YARD_ART := preload("res://art/lisbon/yard.png")
const CAPTURE_DIR := "F:/dsh/tools/godot-appdata"
const MARKET_QUOTE := "老爷，里斯本的岩盐是出了名的好货。您带来的橄榄油，本港也愿意收下。"

const MARKET_DATA := {"cargo_free": 86, "balance": 12480, "goods": [
	{"id": 1, "name": "岩盐", "buy": 24, "sell": 20, "owned": 14, "special": true, "rate": 88, "buy_limit": 21},
	{"id": 2, "name": "橄榄油", "buy": 78, "sell": 70, "owned": 12, "rate": 102, "cargo_free": 8},
	{"id": 3, "name": "葡萄酒", "buy": 92, "sell": 84, "owned": 8, "rate": 104},
	{"id": 4, "name": "羊毛", "buy": 64, "sell": 58, "rate": 98},
	{"id": 5, "name": "胡椒", "sell": 125, "rate": 124},
	{"id": 6, "name": "肉豆蔻", "sell": 94, "rate": 132},
]}
const CREW_DATA := {"ships": [
	{"index": 0, "name": "圣母玛利亚号", "total": 42, "minimum": 14, "sailing": 24, "lookout": 10, "combat": 8},
	{"index": 3, "name": "圣加布里埃尔号", "total": 17, "minimum": 8, "sailing": 9, "lookout": 5, "combat": 3},
]}
const EQUIPMENT_DATA := {"weapon": "刺剑", "armor": "皮甲", "items": [
	{"name": "刺剑", "slot": "weapon"},
	{"name": "皮甲", "slot": "armor"},
	{"name": "阔剑", "slot": "weapon"},
	{"name": "望远镜", "slot": ""},
]}

var _viewport: SubViewport
var _view: Interior
var _safe: Rect2
var _size: Vector2i
var _rendered: bool
var _failures := 0
var _assertions := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(35.0).timeout.connect(func():
		push_error("Mobile UX QA did not complete")
		quit(1)
	)
	_rendered = DisplayServer.get_name() != "headless"
	for resolution in [Vector2i(960, 540), Vector2i(1158, 540)]:
		_size = resolution
		var phone := _size.x > 1000
		_safe = Rect2(Vector2(34, 10), Vector2(_size) - Vector2(60, 24)) if phone else \
			Rect2(Vector2(8, 8), Vector2(_size) - Vector2(18, 16))
		_viewport = SubViewport.new()
		_viewport.size = _size
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(_viewport)
		await _test_room()
		await _test_action_tiles()
		await _test_independent_scrolls()
		await _test_live_motion()
		await _test_market()
		await _test_crew()
		_show_market_room()
		await _test_equipment()
		if "--check-r6tile-captures" in OS.get_cmdline_user_args():
			_check_capture_files(phone)
		_viewport.queue_free()
		await _settle()
	print("ASSERTIONS: ", _assertions)
	print("FAILURES: ", _failures)
	quit(1 if _failures else 0)


func _test_room() -> void:
	_view = Interior.new()
	var pending_ledger := Label.new()
	_view.set_ledger_content(pending_ledger)
	_view.set_ledger_content(null)
	_check(pending_ledger.get_parent() == null, "legacy content can be replaced before the interior is mounted")
	pending_ledger.free()
	_view.set_room_artwork(MARKET_ART, "里斯本 · 交易所")
	_view.set_notice("存款 +500 G", "success")
	_viewport.add_child(_view)
	_show_market_room()
	await _settle()
	_check_facility_axes()
	var facility_art := _view.active_art()
	_check(facility_art.texture == MARKET_ART and _view._fac_plaque_lbl.text == "里斯本 · 皇家交易所",
		"legacy room artwork and name are available through active_art")
	var notice := _view._fac_notice_panel
	_check(notice.is_visible_in_tree() and _view._fac_notice_label.text == "存款 +500 G"
		and _view._fac_notice_label.get_theme_color("font_color") == InteriorSkin.COL_GREEN
		and _view._fac_right_panel.is_ancestor_of(notice)
		and notice.get_global_rect().end.y <= (_view.right_wing_body().get_parent() as Control).get_global_rect().position.y
		and not notice.get_global_rect().intersects(_view._fac_quote_scroll.get_global_rect())
		and _view._fac_npc_quote.text == MARKET_QUOTE, "receipt is pinned atop the right wing and leaves the dialogue intact")
	_view.set_notice("")
	_check(not notice.visible and _view._fac_npc_quote.text == MARKET_QUOTE, "empty receipt hides the dedicated bar")
	var facility_rect := facility_art.get_global_rect()
	_view.set_dialogue_visible(false)
	_view.set_wings_visible(false)
	await _settle()
	_check(not _view._fac_dialogue.is_visible_in_tree() and not _view._fac_ledger_panel.is_visible_in_tree()
		and not _view._fac_right_panel.is_visible_in_tree() and _view.facility_dock_host().is_visible_in_tree()
		and _view.find_child("FacilityWallpaper", true, false).is_visible_in_tree()
		and facility_art.get_global_rect().is_equal_approx(facility_rect),
		"hiding the wings and dialogue exposes the velvet and keeps the room and dock fixed")
	_view.set_dialogue_visible(true)
	_view.set_wings_visible(true)
	await _settle()
	_check(_view._fac_dialogue.is_visible_in_tree() and _view._fac_ledger_panel.is_visible_in_tree()
		and _view._fac_right_panel.is_visible_in_tree() and _view._fac_npc_quote.text == MARKET_QUOTE
		and facility_art.get_global_rect().is_equal_approx(facility_rect), "restoring the wings also preserves the dialogue and axis")

	var mask := _add_crt(facility_art)
	var stage := ColorRect.new()
	stage.color = Color("#ceac79")
	var actor_action := Button.new()
	actor_action.text = "对话"
	actor_action.position = Vector2(72, 72)
	actor_action.size = Vector2(86, 36)
	var visits: Array[bool] = []
	actor_action.pressed.connect(func(): visits.append(true))
	stage.add_child(actor_action)
	_view.set_live_stage(stage, "里斯本 · 活体舞台")
	await _settle()
	_check(_view.active_art() == facility_art and facility_art.texture == null and stage.get_parent() == facility_art
		and stage.get_global_rect().is_equal_approx(facility_art.get_global_rect()) and stage.get_index() < mask.get_index()
		and _view._fac_room_backdrop.visible and _view._fac_plaque_lbl.text == "里斯本 · 活体舞台",
		"live stage fills the clipped facility frame below the original CRT layer and plaque")
	_tap(actor_action)
	_check(visits.size() == 1, "CRT layer passes pointer input through to stage actors")
	if _rendered:
		await RenderingServer.frame_post_draw
		var filtered := _viewport.get_texture().get_image()
		mask.hide()
		await _settle()
		await RenderingServer.frame_post_draw
		var raw := _viewport.get_texture().get_image()
		var art_region := Rect2i(facility_art.get_global_rect().grow(-4.0))
		var dialogue_region := Rect2i(_view._fac_quote_scroll.get_global_rect())
		_check(filtered.get_region(art_region).get_data() != raw.get_region(art_region).get_data()
			and filtered.get_region(dialogue_region).get_data() == raw.get_region(dialogue_region).get_data(),
			"GPU CRT changes the live stage and preserves dialogue pixels")
		mask.show()

	_view.set_story_dialogue("亨利八世", "欢迎来到伦敦。", null)
	await _settle()
	var story_rect := _view.active_art().get_global_rect()
	_check(stage.get_parent() == _view.active_art() and _view.active_art() != facility_art
		and stage.get_global_rect().is_equal_approx(_view.active_art().get_global_rect())
		and facility_art.texture == MARKET_ART and actor_action.position == Vector2(72, 72)
		and _view._story_text_lbl.text == "欢迎来到伦敦。", "switching mode keeps the stage and actor state in the story frame")
	_view.set_dialogue_visible(false)
	await _settle()
	_check(not _view._story_dialogue.is_visible_in_tree() and not _view.story_actions().is_visible_in_tree()
		and _view.active_art().get_global_rect().is_equal_approx(story_rect)
		and is_equal_approx(story_rect.get_center().x, _size.x * 0.5), "the story gate also hides its actions and holds its exact center")
	_view.set_dialogue_visible(true)
	_check(_view._story_dialogue.is_visible_in_tree() and _view._story_text_lbl.text == "欢迎来到伦敦。",
		"the story gate restores the existing speaker and line")
	_view.set_room_artwork(TRIAL_ART, "伦敦王宫")
	_view.clear_live_stage()
	_check(stage.get_parent() == null and _view.active_art().texture == TRIAL_ART
		and _view._story_plaque_lbl.text == "伦敦王宫", "clear releases the stage and restores latest static artwork")
	_view.set_live_stage(stage)
	var replacement := Control.new()
	_view.set_live_stage(replacement)
	_check(stage.get_parent() == null and replacement.get_parent() == _view.active_art()
		and _view._story_plaque_lbl.text == "伦敦王宫", "a replacement stage keeps the fallback title by default")
	stage.free()
	replacement.queue_free()
	await _settle()
	_check(_view.active_art().texture == TRIAL_ART, "freeing a mounted stage restores the static image")
	mask.queue_free()
	_show_market_room()


func _check_facility_axes() -> void:
	var left := _view._fac_ledger_panel.get_global_rect()
	var right := _view._fac_right_panel.get_global_rect()
	var frame := (_view.active_art().get_parent().get_parent() as Control).get_global_rect()
	var dialogue := _view._fac_dialogue.get_global_rect()
	var dock := _view.facility_dock_host().get_global_rect()
	var offset := absf(frame.get_center().x - _size.x * 0.5)
	_check(offset <= 24.0 and is_equal_approx(frame.get_center().x, dialogue.get_center().x),
		"room midpoint %.2f px vs viewport %.2f px, offset %.2f px" % [frame.get_center().x, _size.x * 0.5, offset])
	_check(_safe.encloses(left) and _safe.encloses(frame) and _safe.encloses(right) and _safe.encloses(dock)
		and left.end.x <= frame.position.x and right.position.x >= frame.end.x and not left.intersects(right)
		and not left.intersects(dock) and not right.intersects(dock) and not dialogue.intersects(dock),
		"wings, central frame and dock fit independently in the safe area")
	_check(_view._fac_dock_buttons.size() == 5 and _view._fac_dock_buttons.all(
		func(button: Button): return button.size.y >= 38.0), "all five dock buttons are at least 38 px tall")


func _test_action_tiles() -> void:
	var taps: Array[String] = []
	var grid := _view.create_action_tile_grid(_view.left_wing_body())
	var ordinary := _view.add_action_tile(grid, "请水手喝酒 · 10 金币", func(): taps.append("drink"))
	var primary := _view.add_action_tile(grid, "商业投资", func(): taps.append("invest"), true, "icon_bank", "500 金币")
	var long_caption := "答应和航海士前往下一个港口完成公会委托"
	var wrapped := _view.add_action_tile(grid, long_caption, func(): taps.append("guild"))
	await _settle()
	var expected := Vector2(120, 90) if _size.x > 1000 else Vector2(104, 78)
	_check(grid.columns == 2 and grid.get_theme_constant("h_separation") == 8
		and grid.get_theme_constant("v_separation") == 8 and grid.size_flags_horizontal == Control.SIZE_EXPAND_FILL,
		"the action grid has two columns with eight-pixel gaps")
	_check(grid.get_children().all(func(button: Button): return button.size.is_equal_approx(expected)),
		"facility actions have the target %s profile size" % expected)
	_check_tile_contents(grid, "facility actions")
	_check_controls(_view._fac_ledger_panel, "facility action grid")
	_check_facility_axes()
	var parts = ordinary.get_node("ActionTileContent")
	var main = primary.get_node("ActionTileContent")
	var long_title: Label = wrapped.get_node("ActionTileContent")._title
	_check(parts._title.text == "请水手喝酒" and parts._subtitle.text == "10 金币"
		and parts._icon.texture == InteriorSkin.get_tex("icon_inn")
		and main._icon.texture == InteriorSkin.get_tex("icon_bank") and main._subtitle.text == "500 金币",
		"caption prices split automatically and an explicit icon and subtitle take precedence")
	_check(long_title.text == long_caption and long_title.get_line_count() == 2 and long_title.get_visible_line_count() == 2,
		"a long caption fits on two complete lines")
	var tile_center := ordinary.get_global_rect().get_center()
	_move_pointer(tile_center)
	_mouse_button(tile_center, true)
	_check(ordinary.is_pressed() and ordinary.has_focus()
		and parts._title.get_theme_color("font_color") == InteriorSkin.COL_INK,
		"the hovered, focused and pressed parchment tile keeps dark ink")
	_mouse_button(tile_center, false)
	_tap(primary)
	_tap(wrapped)
	_check(taps == ["drink", "invest", "guild"] and primary.theme_type_variation == "CrimsonButton"
		and main._title.get_theme_color("font_color") == InteriorSkin.COL_PAPER_HI,
		"the whole tile is clickable and the crimson CTA uses warm white")

	_view.set_story_dialogue("领航员", "我们该怎么做？", null, [
		{"label": "接受公会的委托", "callback": func(): taps.append("accept")},
		{"label": "选择另一艘船", "callback": func(): taps.append("ship")},
		{"label": "返回", "callback": func(): taps.append("return")},
	])
	await _settle()
	var choices := _view.story_actions().get_child(0) as GridContainer
	_check(choices != null and choices.columns == 2 and choices.get_child_count() == 3
		and (choices.get_child(0) as Button).theme_type_variation == "CrimsonButton",
		"story branches share the action grid and emphasize the first choice")
	if choices:
		_check_tile_contents(choices, "story choices")
		_check_controls(_view._story_dialogue, "story choice grid")
		_tap(choices.get_child(1))
	_check(taps.back() == "ship" and absf(_view.active_art().get_global_rect().get_center().x - _size.x * 0.5) <= 24.0,
		"story tiles use their own callbacks and preserve the room midpoint")
	_view.set_story_dialogue("领航员", "出发吧。", null)
	await _settle()
	var advance := _view.story_actions().get_child(0) as Button
	_check(advance != null and advance.text == "继续 ▶" and advance.theme_type_variation == "CrimsonButton"
		and advance.size.x >= 104.0 and advance.size.y >= (40.0 if _size.x > 1000 else 34.0)
		and _view._story_dialogue.get_global_rect().encloses(advance.get_global_rect()),
		"Continue fits the compact scroll at its target size")
	_show_market_room()
	_view.clear_ledger()
	await _settle()


func _check_tile_contents(grid: GridContainer, label: String) -> void:
	var fits := true
	var preceding: Array[Rect2] = []
	for tile: Control in grid.get_children():
		if not tile is Button:
			continue
		var rect := tile.get_global_rect()
		var ratio := rect.size.x / maxf(1.0, rect.size.y)
		fits = (fits and rect.size.y >= 64.0 and ratio >= 0.95 and ratio <= 1.85
			and grid.get_global_rect().encloses(rect)
			and not preceding.any(func(previous: Rect2): return previous.intersects(rect)))
		for child: Label in tile.find_children("*", "Label", true, false):
			if child.visible:
				fits = fits and rect.encloses(child.get_global_rect())
		preceding.append(rect)
	_check(fits and not preceding.is_empty(), label + " fit within their tiles without overlap")


func _test_independent_scrolls() -> void:
	_view.set_notice("已记入账簿", "success")
	for wing in [_view.left_wing_body(), _view.right_wing_body()]:
		for item in 16:
			var button := Button.new()
			button.text = "账目 %d" % item
			button.custom_minimum_size.y = 36
			wing.add_child(button)
	await _settle()
	var left := _view.left_wing_body().get_parent() as ScrollContainer
	var right := _view.right_wing_body().get_parent() as ScrollContainer
	var notice := _view._fac_notice_panel.get_global_rect()
	left.scroll_vertical = 60
	right.scroll_vertical = 110
	await _settle()
	_check(left.scroll_vertical == 60 and right.scroll_vertical == 110 and left.get_v_scroll_bar().visible
		and right.get_v_scroll_bar().visible and _view._fac_notice_panel.get_global_rect().is_equal_approx(notice),
		"both wings scroll independently beneath the pinned right-wing receipt")
	_view.set_wings_visible(false)
	_view.set_wings_visible(true)
	await _settle()
	_check(left.scroll_vertical == 60 and right.scroll_vertical == 110, "folding away preserves both ledger scroll positions")
	_view.clear_ledger()
	_view.set_notice("")
	await _settle()


func _test_live_motion() -> void:
	var room := RoomStage.new()
	room.play_facility_entry("market", "joao")
	room.set_process(false)
	_view.set_live_stage(room, "里斯本 · 皇家交易所")
	await _settle()
	var room_rect := room.get_global_rect()
	_check(room.is_walking() and not _view._fac_dialogue.visible and not _view._fac_ledger_panel.visible
		and not _view._fac_right_panel.visible, "live facility entry hides the greeting and both wings")
	room._process(5.0)
	await _settle()
	var counter := room.actor_cell("captain")
	_check(not room.is_walking() and _view._fac_dialogue.visible and _view._fac_ledger_panel.visible
		and _view._fac_right_panel.visible and room.get_global_rect().is_equal_approx(room_rect),
		"the actual arrival restores the counter without shifting the room")
	var free_cell := Vector2(9, 9)
	var floor_point := room._room_layer.get_global_transform_with_canvas() * room._foot_at(free_cell)
	_move_pointer(floor_point)
	_mouse_button(floor_point, true)
	_mouse_button(floor_point, false)
	await _settle()
	_check(room.is_walking() and not _view._fac_dialogue.visible and not _view._fac_right_panel.visible,
		"tapping walkable floor folds the wings during free movement")
	room._process(5.0)
	await _settle()
	_check(room.actor_cell("captain") == free_cell and _view._fac_return_to_counter.is_visible_in_tree()
		and not _view._fac_ledger_panel.visible, "roaming leaves the wings folded away from the counter")
	_tap(_view._fac_return_to_counter)
	room._process(5.0)
	await _settle()
	_check(room.actor_cell("captain") == counter and _view._fac_ledger_panel.visible and _view._fac_right_panel.visible
		and _view._fac_dialogue.visible and room.get_global_rect().is_equal_approx(room_rect),
		"returning to the counter unfolds the ledger at the original center")

	_view.set_mode(Interior.Mode.STORY)
	room.mode = RoomStage.Mode.STORY
	room.play_steps([
		{"op": "walk", "actor": "captain", "path": [Vector2(11, 8)]},
		{"op": "wait", "sec": 0.25},
		{"op": "beat", "id": "counter.arrived"},
	])
	_view.set_story_dialogue("交易所主人", "欢迎光临。", Portraits.for_facility("market"))
	await _settle()
	var story_rect := room.get_global_rect()
	_check(room.is_walking() and not _view._story_dialogue.visible, "live story dialogue waits for the actor to arrive")
	room._process(1.0)
	await _settle()
	_check(not room.is_walking() and not _view._story_dialogue.visible, "a timed story beat keeps dialogue hidden after walking")
	room._process(1.0)
	await _settle()
	_check(room.current_beat == "counter.arrived" and _view._story_dialogue.visible
		and room.get_global_rect().is_equal_approx(story_rect), "dialogue appears at the beat without moving the story stage")
	_view.clear_live_stage()
	room.free()
	_show_market_room()


func _show_market_room() -> void:
	_view.set_header_status("里斯本 · 皇家交易所", "1522年5月17日 14:00 · 约翰·法雷尔", 12480, "舱 34/120", 24, 18, 42)
	_view.set_room_artwork(MARKET_ART, "里斯本 · 皇家交易所")
	_view.set_facility_header("icon_market", "皇家交易所账簿", "商业度 840 · 物价指数 102%",
		"交易所主人", MARKET_QUOTE, Portraits.for_facility("market"))


func _add_crt(art: Control) -> ColorRect:
	var mask := ColorRect.new()
	var material := ShaderMaterial.new()
	material.shader = Crt
	mask.material = material
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var buffer := BackBufferCopy.new()
	buffer.copy_mode = BackBufferCopy.COPY_MODE_RECT
	buffer.rect = art.get_global_rect().grow(2.0)
	buffer.show_behind_parent = true
	mask.add_child(buffer)
	art.add_child(mask)
	return mask


func _test_market() -> void:
	var market := Market.new()
	var buys: Array[Vector2i] = []
	var sales: Array[Vector2i] = []
	var bulk: Array[bool] = []
	var investments: Array[bool] = []
	market.buy_requested.connect(func(id: int, qty: int): buys.append(Vector2i(id, qty)))
	market.sell_requested.connect(func(id: int, qty: int): sales.append(Vector2i(id, qty)))
	market.sell_all_requested.connect(func(): bulk.append(true))
	market.invest_requested.connect(func(): investments.append(true))
	market.populate(MARKET_DATA)
	market.mount_split_wings(_view.left_wing_body(), _view.right_wing_body())
	await _settle()
	_check(market._catalog.get_parent() == _view.left_wing_body() and market._checkout.get_parent() == _view.right_wing_body()
		and market._confirm.disabled and market._tabs[Market.Page.BUY].text == "买进"
		and market._tabs[Market.Page.OVERVIEW].text == "行情", "mount_split_wings places the catalog and checkout independently")
	_check(market._sell_all.visible and market._sell_all.text.contains("1,792 G"), "the buy page also exposes the exact bulk preview")
	_tap(market._sell_all)
	_check(bulk.size() == 1 and buys.is_empty() and sales.is_empty(), "the buy page can request a bulk sale before selecting any item")
	_check(market._goods_grid.columns == 2 and market._row_buttons.size() == 4
		and market._row_buttons[1].find_children("*", "Label", true, false).any(
		func(label: Label): return label.text == "特产") and market._row_buttons.values().all(
		func(button: Button): return button.size.y >= 76.0), "buy cards show the specialty stamp in a grid")
	var specialty := {}
	for label: Label in market._row_buttons[1].find_children("*", "Label", true, false):
		specialty[label.text] = label
	var olive_rate := market._row_buttons[2].find_children("*", "Label", true, false).filter(
		func(label: Label): return label.text == "+2%")
	_check(specialty.has("24 G") and specialty.has("持有 14 箱") and specialty.has("-12%")
		and specialty["-12%"].get_theme_color("font_color") == InteriorSkin.COL_GREEN
		and olive_rate.size() == 1 and olive_rate[0].get_theme_color("font_color") == InteriorSkin.COL_CRIMSON,
		"goods show their large unit price, holdings and green or crimson rate")
	_check_tile_contents(market._goods_grid, "buy cards")
	_check_facility_axes()
	_tap(market._row_buttons[1])
	_check(market._quantity.text == "1" and market._row_buttons[1].theme_type_variation == "ActiveParchmentButton"
		and market._row_buttons[1].get_node("SelectionFrame").visible
		and not market._row_buttons[2].get_node("SelectionFrame").visible
		and buys.is_empty() and market._limit_label.text.contains("最多可买 21 箱"), "a tap selects the good without trading")
	await _settle()
	_check(_tap_quantity(market, "+10") == 11, "+10 adds ten crates")
	_check(_tap_quantity(market, "-1") == 10, "-1 removes one crate")
	_check(_tap_quantity(market, "-10") == 1, "-10 clamps at one crate")
	_check(_tap_quantity(market, "+1") == 2, "+1 adds one crate")
	_tap(market._maximum)
	_check(market._quantity.text == "21" and _tap_quantity(market, "+10") == 21,
		"fill and +10 clamp to the exact port purchase limit")
	market._quantity.text = "999"
	market._quantity.text_submitted.emit(market._quantity.text)
	_check(market._quantity.text == "21", "direct numeric entry uses the same clamp")
	market._quantity.text = "10"
	market._quantity.text_submitted.emit(market._quantity.text)
	await _settle()
	_check(market._confirm.text == "确认买入 10 箱（240 G）", "buy confirmation shows the exact total")
	_tap(market._confirm)
	_tap(market._invest)
	_check(buys == [Vector2i(1, 10)] and investments.size() == 1, "buy and investment buttons emit the documented requests")
	_view.set_notice("已买入岩盐 10 箱 · 支付 240 G", "success")
	await _settle()
	_check_controls(_view._fac_ledger_panel, "buy catalog")
	_check_controls(_view._fac_right_panel, "buy checkout")
	_check(market._sell_all.size.y >= 56.0 and market._maximum.size.y >= 44.0 and market._confirm.size.y >= 54.0
		and market._invest.size.y >= 44.0 and market._steppers.all(func(button: Button):
			return button.size.x >= 48.0 and button.size.y >= 46.0 and button.size.x / button.size.y < 1.5),
		"checkout has a large sell-all, four near-square steppers and thick bottom CTAs")
	_check_market_contrast(market)
	_check_controls(_view._top_ribbon, "market ribbon")
	_check_controls(_view.facility_dock_host(), "market dock")
	var longer_catalog := MARKET_DATA.duplicate(true)
	for id in range(7, 20):
		longer_catalog.goods.append({"id": id, "name": "货物 %d" % id, "buy": 25, "sell": 22})
	var desk_rect := market._desk.get_global_rect()
	market.populate(longer_catalog)
	await _settle()
	var listing_area := market._scroll.get_global_rect()
	listing_area.size.x -= market._scroll.get_v_scroll_bar().size.x
	_check(market._row_buttons.values().filter(
		func(button: Button): return listing_area.encloses(button.get_global_rect())).size() >= 6,
		"at least six goods are fully visible before scrolling")
	market._scroll.ensure_control_visible(market._row_buttons[19])
	await _settle()
	_tap(market._row_buttons[19])
	_check(market._scroll.scroll_vertical > 0 and market._selected[Market.Page.BUY] == 19
		and market._desk.get_global_rect().is_equal_approx(desk_rect),
		"scrolling the catalog by %d px leaves the checkout fixed" % market._scroll.scroll_vertical)
	_check_controls(_view._fac_ledger_panel, "scrolled catalog")
	market.populate(MARKET_DATA)
	market._scroll.scroll_vertical = 0
	await _settle()

	_tap(market._row_buttons[2])
	await _settle()
	_tap(market._maximum)
	_check(market._quantity.text == "8", "fill respects per-good hold space")
	var low_cash := MARKET_DATA.duplicate(true)
	low_cash.balance = 156
	market.populate(low_cash)
	await _settle()
	_check(market._quantity.text == "2" and market._confirm.text == "确认买入 2 箱（156 G）",
		"a new snapshot preserves selection and reclamps to available gold")
	market.populate(MARKET_DATA)
	_tap(market._tabs[Market.Page.SELL])
	await _settle()
	_check(market._tabs[Market.Page.SELL].text == "卖出(34)" and market._row_buttons.size() == 3
		and market._sell_all.text == "一键全部卖出\n（共 34 箱 · 预计入账 1,792 G）", "sell-all sums the quoted value of every held good")
	_tap(market._sell_all)
	_check(bulk.size() == 2 and sales.is_empty(), "sell-all emits its own request without selecting a row")
	_tap(market._row_buttons[2])
	await _settle()
	_check(market._maximum.text == "卖完该品" and _tap_quantity(market, "+10") == 11,
		"individual sale uses the shared quantity deck")
	_tap(market._maximum)
	_check(market._quantity.text == "12" and market._confirm.text == "确认卖出 12 箱（840 G）", "sell out clamps to owned crates")
	_tap(market._confirm)
	_check(sales == [Vector2i(2, 12)], "individual sale emits exact good ID and quantity")
	_check_controls(_view._fac_ledger_panel, "sell catalog")
	_check_controls(_view._fac_right_panel, "sell checkout")
	_check_tile_contents(market._goods_grid, "sell cards")
	_check(market._row_buttons[2].find_children("*", "Label", true, false).any(
		func(label: Label): return label.text == "小计 840 G"), "sell cards show the quoted subtotal")
	var sell_area := market._scroll.get_global_rect()
	var sell_bar := market._scroll.get_v_scroll_bar()
	_check(not sell_bar.visible and market._row_buttons.values().all(
		func(button: Button): return sell_area.encloses(button.get_global_rect())),
		"all three cargo quotes fit without scrolling")

	_tap(market._tabs[Market.Page.OVERVIEW])
	await _settle()
	var pages := market._list.get_child(0)
	_check(pages.get_child_count() == 1 and pages.get_child(0).get_child(0).get_child_count() == 8
		and not market._desk.visible and market._overview_summary.visible and market._sell_all.visible,
		"overview lists every quote in one wing and shows the cargo summary in the other")
	_check_controls(_view._fac_ledger_panel, "overview catalog")
	_check_controls(_view._fac_right_panel, "overview checkout")
	_tap(market._tabs[Market.Page.SELL])
	await _settle()
	_check(market._quantity.text == "12", "returning to the sell tab keeps the chosen item and quantity")
	var restricted := MARKET_DATA.duplicate(true)
	restricted.goods[1].sell_limit = 6
	restricted.goods.append({"id": 7, "name": "限售货物", "owned": 7})
	market.populate(restricted)
	await _settle()
	_check(market._quantity.text == "6" and market._confirm.text.contains("420 G") and market._tabs[Market.Page.SELL].text == "卖出(41)"
		and market._sell_all.text.contains("28 箱") and market._sell_all.text.contains("1,372 G"),
		"the sell limit and nonmarketable cargo are reflected in both trade previews")
	_tap(market._row_buttons[7])
	_tap(market._confirm)
	_check(market._confirm.disabled and sales == [Vector2i(2, 12)], "a good without a sell price emits no individual sale")
	var card_size := market._row_buttons[2].size
	market.populate({"goods": [MARKET_DATA.goods[1]]})
	await _settle()
	_check(market._goods_grid.columns == 2 and market._row_buttons[2].size.is_equal_approx(card_size),
		"a lone good still occupies only one tile")
	market.populate({})
	await _settle()
	_tap(market._sell_all)
	_check(market._sell_all.disabled and market._sell_all.text == "当前船舱无待售货物"
		and bulk.size() == 2 and market._confirm.disabled, "empty hold disables both kinds of sale")
	market.unmount_split_wings()
	_view.left_wing_body().remove_child(market)
	var legacy_host := _wide_ledger(market)
	market.populate(MARKET_DATA)
	await _settle()
	_check(market._catalog.get_parent() == market and market._checkout.get_parent() == market
		and market._tabs[Market.Page.SELL].text == "卖出船货 (34箱)" and market._list_header.visible,
		"the same market remounts in a single container with the legacy table")
	_tap(market._row_buttons[2])
	await _settle()
	_tap(market._maximum)
	_check(market._quantity.text == "12", "single-container mounting preserves trade input")
	legacy_host.queue_free()
	await _settle()


func _tap_quantity(market: Market, caption: String) -> int:
	for button in market._steppers:
		if button.text == caption:
			_tap(button)
	return int(market._quantity.text)


func _test_crew() -> void:
	var other_ledger := Label.new()
	other_ledger.text = "其他柜台业务"
	_view.set_facility_tabs([{"id": "legacy", "label": "账簿"}], "legacy")
	_view.set_ledger_content(other_ledger)
	_check(other_ledger.get_parent() == _view.right_wing_body() and not _view._fac_tab_row.visible,
		"legacy ledger content mounts in a scrollable wing and suppresses legacy tabs")
	_view.set_ledger_content(null)
	_check(other_ledger.get_parent() == null and _view._fac_tab_row.visible,
		"unmounting legacy content restores its tabs")
	other_ledger.free()
	_view.set_facility_tabs([], "")
	var crew := Crew.new()
	var confirmations: Array[Array] = []
	var returns: Array[bool] = []
	crew.allocation_confirmed.connect(func(ship: int, sailing: int, lookout: int, combat: int):
		confirmations.append([ship, sailing, lookout, combat])
	)
	crew.closed.connect(func(): returns.append(true))
	crew.populate(CREW_DATA)
	var host := _wide_ledger(crew)
	_view.set_notice("")
	_view.set_header_status("里斯本 · 造船所", "1522年5月17日 14:00 · 约翰·法雷尔", 12480, "舱 34/120", 24, 18, 59)
	_view.set_room_artwork(YARD_ART, "里斯本 · 造船所")
	_view.set_facility_header("icon_shipyard", "船员分工", "舰队 · 2 艘船",
		"造船厂老板", "出航前请点好水手。海面起了风，掌帆和瞭望都少不得人。", Portraits.for_facility("shipyard"))
	await _settle()
	_check(crew._ship_tabs.get_child_count() == 2 and crew._ship_stats.text.contains("最低操船 14 人"),
		"crew panel fills the ledger with fleet tabs and minimum sailing count")
	var presets := [Vector3i(14, 14, 14), Vector3i(42, 0, 0), Vector3i(0, 42, 0), Vector3i(0, 0, 42)]
	for index in presets.size():
		_tap(crew._presets[index])
		_check(_counts(crew) == presets[index], "%s sets its exact crew distribution" % crew._presets[index].text)
	_check(crew._status.text.contains("缺") or crew._status.text.contains("还差 14 人"), "all combat immediately warns about sailing manning")
	_tap(crew._adjustments[8])
	_check(_counts(crew) == Vector3i(3, 2, 37), "-5 transfers crew to the other two roles")
	_tap(crew._adjustments[7])
	_check(_counts(crew) == Vector3i(1, 7, 34), "+5 takes exactly five sailors from the other roles")
	_tap(crew._adjustments[5])
	_tap(crew._adjustments[6])
	_check(_counts(crew).y == 7 and _conserved(crew, 42), "-1 and +1 adjust exactly and keep the total conserved")
	var before_drag := _counts(crew)
	var slider_box := crew._sliders[0].get_global_rect()
	_drag(slider_box.get_center(), slider_box.get_center() + Vector2(slider_box.size.x * 0.26, 0))
	_check(_counts(crew).x > before_drag.x and _conserved(crew, 42), "a pointer drag on the large slider redistributes crew")
	var stress_ok := true
	for repeat in 4:
		for role in 3:
			for target in [0, 1, 21, 39, 42, 7]:
				crew._sliders[role].value = target
				stress_ok = _conserved(crew, 42) and stress_ok
	_check(stress_ok, "72 slider changes preserve a nonnegative and exact headcount")
	var saved := _counts(crew)
	_tap(crew._ship_tabs.get_child(1))
	await _settle()
	_check(_counts(crew) == Vector3i(9, 5, 3) and crew._ship_stats.text.contains("最低操船 8 人"), "switching ships loads that vessel's counts")
	_tap(crew._apply)
	_check(confirmations == [[3, 9, 5, 3]], "apply emits ship index and counts in role order")
	_tap(crew._ship_tabs.get_child(0))
	_check(_counts(crew) == saved, "per-ship draft survives switching between vessels")
	_tap(_find_button(crew, "返回"))
	_check(returns.size() == 1, "return emits closed")
	crew.populate({"ships": [{"name": "空船", "total": 0, "minimum": 9}]})
	_check(not crew._ship_scroll.visible and _conserved(crew, 0) and not crew._sliders[0].editable
		and crew._status.text.contains("还差 9 人"), "a single unmanned ship hides tabs and disables the sliders")
	crew.populate(CREW_DATA)
	await _settle()
	_check(crew._status.text == "操船人数达标", "sufficient sailing crew shows a positive status")
	_check_controls(crew, "crew panel")
	host.queue_free()
	await _settle()


func _wide_ledger(content: Control) -> CenterContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.theme = _view.theme
	_viewport.add_child(center)
	var panel := PanelContainer.new()
	panel.theme_type_variation = "LedgerPanel"
	panel.custom_minimum_size = Vector2(580, 388)
	center.add_child(panel)
	panel.add_child(content)
	return center


func _check_market_contrast(market: Market) -> void:
	var buttons: Array[Button] = [market._sell_all, market._confirm, market._maximum, market._invest]
	buttons.append_array(market._tabs)
	buttons.append_array(market._steppers)
	var worst := INF
	for button in buttons:
		for state in ["normal", "hover", "pressed", "disabled"]:
			var style := button.get_theme_stylebox(state) as StyleBoxTexture
			if style == null or style.texture == null:
				worst = 0.0
				continue
			var background := style.texture.get_image()
			var ink := button.get_theme_color("font_color" if state == "normal" else "font_%s_color" % state)
			var fg := ink.srgb_to_linear().get_luminance()
			var bg := background.get_pixelv(background.get_size() / 2).srgb_to_linear().get_luminance()
			worst = minf(worst, (maxf(fg, bg) + 0.05) / (minf(fg, bg) + 0.05))
	_check(worst >= 4.5, "market captions retain at least 4.5:1 contrast against the button background (%.2f:1)" % worst)


func _check_capture_files(phone: bool) -> void:
	var files := ["r6tile-market-s23u.png", "r6tile-tavern-s23u.png"] if phone else ["r6tile-tavern-pc.png"]
	for filename in files:
		var image := Image.load_from_file(CAPTURE_DIR.path_join(filename))
		_check(image != null and image.get_size() == _size, filename + " has the expected GPU capture dimensions")


func _counts(crew: Crew) -> Vector3i:
	return Vector3i(roundi(crew._sliders[0].value), roundi(crew._sliders[1].value), roundi(crew._sliders[2].value))


func _conserved(crew: Crew, total: int) -> bool:
	var counts := _counts(crew)
	return counts.x >= 0 and counts.y >= 0 and counts.z >= 0 and counts.x + counts.y + counts.z == total


func _test_equipment() -> void:
	_check(not _view.top_buttons.has("equipment"), "facility ribbon adds equipment when an equipment snapshot is provided")
	_view.set_equipment_data(EQUIPMENT_DATA)
	var drawer := _view._equipment_drawer
	var local_actions: Array[String] = []
	var host_actions: Array[String] = []
	var closed_events: Array[bool] = []
	drawer.action_requested.connect(func(id: String): local_actions.append(id))
	_view.equipment_action_requested.connect(func(id: String): host_actions.append(id))
	drawer.closed.connect(func(): closed_events.append(true))
	await _settle()
	_check(not drawer.is_visible_in_tree() and _view.find_children("*", "Button", true, false).all(
		func(button: Button): return not button.is_visible_in_tree() or not button.text.begins_with("卸下")),
		"the facility opens without equipment actions in its ledger")
	_check_controls(_view._top_ribbon, "ribbon with equipment trigger")
	_tap(_view.top_buttons["equipment"])
	await _settle()
	_check(drawer.is_visible_in_tree() and _view._equipment_layer.visible and drawer._close_button.has_focus()
		and drawer._slot_labels.weapon.text == "刺剑" and drawer._slot_labels.armor.text == "皮甲"
		and drawer._items.get_child_count() == 4, "ribbon opens the drawer with both slots and all carried items")
	_check_controls(drawer, "equipment drawer")
	_check(not (drawer._items.get_parent() as ScrollContainer).get_v_scroll_bar().visible,
		"the drawer shows the four carried items without clipping")
	var action_buttons := drawer.find_children("*", "Button", true, false)
	for action: String in ["equip_阔剑", "unequip", "unequip_armor"]:
		for button: Button in action_buttons:
			if button.get_meta("action_id", "") == action:
				_tap(button)
	_check(local_actions == ["equip_阔剑", "unequip", "unequip_armor"] and local_actions == host_actions,
		"equip and unequip buttons emit matching drawer and host action IDs")
	var replacement := EQUIPMENT_DATA.duplicate(true)
	replacement.weapon = "阔剑"
	replacement.armor = ""
	_view.set_equipment_data(replacement)
	_check(drawer.is_visible_in_tree() and drawer._slot_labels.weapon.text == "阔剑" and drawer._slot_labels.armor.text == "空置",
		"the open drawer reflects an updated equipment snapshot")
	_view.set_equipment_data(EQUIPMENT_DATA)
	await _settle()
	var background_taps: Array[String] = []
	_view.dock_command.connect(func(id: String): background_taps.append(id))
	_tap(_view._fac_dock_buttons[0])
	_check(background_taps.is_empty() and drawer.is_visible_in_tree(), "modal drawer blocks touches aimed at the facility below")
	_tap(drawer._close_button)
	_check(closed_events.size() == 1 and not drawer.is_visible_in_tree() and _view.top_buttons["equipment"].has_focus(),
		"drawer closes and restores ribbon focus")
	_tap(_view.top_buttons["equipment"])
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	_viewport.push_input(escape, true)
	_check(not drawer.is_visible_in_tree(), "Escape dismisses the equipment overlay")


func _check_controls(scope: Control, context: String) -> void:
	var controls := scope.find_children("*", "Button", true, false)
	controls.append_array(scope.find_children("*", "LineEdit", true, false))
	controls.append_array(scope.find_children("*", "HSlider", true, false))
	var positions: Array[Rect2] = []
	var visible_count := 0
	var errors: Array[String] = []
	if not _safe.grow(1).encloses(scope.get_global_rect()):
		errors.append("panel exceeds safe area")
	for scroll: ScrollContainer in scope.find_children("*", "ScrollContainer", true, false):
		if scroll.is_visible_in_tree() and not scope.get_global_rect().grow(1).encloses(scroll.get_global_rect()):
			errors.append("%s scroll viewport exceeds panel bounds" % scroll.name)
	for control: Control in controls:
		if not control.is_visible_in_tree():
			continue
		var height := 34
		var width := 0
		if scope is Market:
			height = 40 if control == scope._sell_all else (34 if control is Button and control in scope._tabs else 36)
		elif scope is Crew:
			height = 30 if control is HSlider else 36
			width = 38 if control is Button and control in scope._adjustments else 0
		elif scope is Equipment:
			height = 36
		var rect := control.get_global_rect()
		var clip := _safe
		var ancestor := control.get_parent()
		while ancestor is Control:
			if ancestor is ScrollContainer:
				var scroll := ancestor as ScrollContainer
				var scroll_region := scroll.get_global_rect()
				if scroll.get_v_scroll_bar().visible:
					scroll_region.size.x -= scroll.get_v_scroll_bar().size.x
				if scroll.get_h_scroll_bar().visible:
					scroll_region.size.y -= scroll.get_h_scroll_bar().size.y
				if scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED \
						and (rect.position.x < scroll_region.position.x - 1 or rect.end.x > scroll_region.end.x + 1):
					errors.append("%s exceeds scroll width" % control.name)
				if scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED and clip == _safe \
						and (rect.position.y < scroll_region.position.y - 1 or rect.end.y > scroll_region.end.y + 1):
					errors.append("%s exceeds scroll height" % control.name)
				clip = clip.intersection(scroll_region)
			ancestor = ancestor.get_parent()
		if rect.size.y + 0.01 < height or rect.size.x + 0.01 < width:
			errors.append("%s touch size %s" % [control.name, rect.size])
		var shown := rect.intersection(clip.grow(1)) if clip != _safe else rect
		if not shown.has_area():
			continue
		visible_count += 1
		if not _safe.grow(1).encloses(shown) or not scope.get_global_rect().grow(1).encloses(shown):
			errors.append("%s outside %s at %s" % [control.name, scope.get_global_rect(), shown])
		if positions.any(func(previous: Rect2): return previous.intersects(shown.grow(-0.1))):
			errors.append("%s overlaps a preceding control at %s" % [control.name, shown])
		positions.append(shown)
	_check(visible_count > 0 and errors.is_empty(), "%s: %d controls meet touch size, bounds and separation %s" % [
		context, visible_count, "" if errors.is_empty() else str(errors)])


func _find_button(scope: Node, caption: String) -> Button:
	for button: Button in scope.find_children("*", "Button", true, false):
		if button.text == caption:
			return button
	return null


func _tap(control: Control) -> void:
	if not is_instance_valid(control):
		_check(false, "click target exists")
		return
	var point := control.get_global_rect().get_center().floor()
	_move_pointer(point)
	_mouse_button(point, true)
	_mouse_button(point, false)


func _drag(start: Vector2, end: Vector2) -> void:
	_move_pointer(start)
	_mouse_button(start, true)
	_move_pointer(end, start, MOUSE_BUTTON_MASK_LEFT)
	_mouse_button(end, false)


func _move_pointer(point: Vector2, origin := Vector2.ZERO, mask := 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.relative = point - origin
	event.button_mask = mask
	_viewport.push_input(event, true)


func _mouse_button(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	_viewport.push_input(event, true)


func _settle() -> void:
	for frame in 4:
		await process_frame


func _check(ok: bool, description: String) -> void:
	_assertions += 1
	if not ok:
		_failures += 1
	print("PASS  " if ok else "FAIL  ", "%dx%d " % [_size.x, _size.y], description.strip_edges())
