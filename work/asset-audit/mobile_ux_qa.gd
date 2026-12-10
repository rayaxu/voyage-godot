extends SceneTree
## Run with Godot 4.5.2, GL Compatibility and --audio-driver Dummy from voyage-catalog.
## --headless runs the input and layout checks. GPU readback and PNG export require a display.

const Interior := preload("res://interior_ui/scripts/interior_view.gd")
const Market := preload("res://interior_ui/scripts/market_panel.gd")
const Crew := preload("res://interior_ui/scripts/crew_allocation_panel.gd")
const Equipment := preload("res://interior_ui/scripts/equipment_drawer.gd")
const InteriorSkin := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Portraits := preload("res://character_portraits.gd")
const Crt := preload("res://opening_crt.gdshader")
const MARKET_ART := preload("res://art/lisbon/market.png")
const TRIAL_ART := preload("res://art/story/lisbon_trial.png")
const YARD_ART := preload("res://art/lisbon/yard.png")
const OUTPUT := "F:/dsh/tools/godot-appdata"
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
		var market := await _test_market()
		if phone and _rendered:
			await _capture("r2c-market-s23u.png")
		var crew := await _test_crew()
		if phone and _rendered:
			await _capture("r2c-crew-s23u.png")
		_view.set_ledger_content(market)
		crew.queue_free()
		_show_market_room()
		await _test_equipment()
		_viewport.queue_free()
		await _settle()
	print("ASSERTIONS: ", _assertions)
	print("FAILURES: ", _failures)
	quit(1 if _failures else 0)


func _test_room() -> void:
	_view = Interior.new()
	_view.set_room_artwork(MARKET_ART, "里斯本 · 交易所")
	_view.set_notice("存款 +500 G", "success")
	_viewport.add_child(_view)
	_show_market_room()
	await _settle()
	var facility_art := _view.active_art()
	_check(facility_art.texture == MARKET_ART and _view._fac_plaque_lbl.text == "里斯本 · 皇家交易所",
		"legacy room artwork and name are available through active_art")
	var notice := _view._fac_notice_panel
	_check(notice.is_visible_in_tree() and _view._fac_notice_label.text == "存款 +500 G"
		and _view._fac_notice_label.get_theme_color("font_color") == InteriorSkin.COL_GREEN
		and notice.get_global_rect().position.y >= _view._fac_ledger_title.get_global_rect().end.y
		and not notice.get_global_rect().intersects(_view._fac_quote_scroll.get_global_rect())
		and _view._fac_npc_quote.text == MARKET_QUOTE, "receipt stays under ledger title and leaves proprietor dialogue intact")
	_view.set_notice("")
	_check(not notice.visible and _view._fac_npc_quote.text == MARKET_QUOTE, "empty receipt hides the dedicated bar")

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
	_check(stage.get_parent() == _view.active_art() and _view.active_art() != facility_art
		and stage.get_global_rect().is_equal_approx(_view.active_art().get_global_rect())
		and facility_art.texture == MARKET_ART and actor_action.position == Vector2(72, 72)
		and _view._story_text_lbl.text == "欢迎来到伦敦。", "switching mode keeps the stage and actor state in the story frame")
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


func _test_market() -> Market:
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
	_view.set_facility_tabs([{"id": "legacy", "label": "旧账簿"}], "legacy")
	_view.set_ledger_content(market)
	await _settle()
	_check(not _view._fac_ledger_scroll.visible and not _view._fac_tab_row.visible and market._confirm.disabled
		and market.find_children("*", "SpinBox", true, false).is_empty(), "market scrolls only its list and requires a selection")
	_check(market._row_buttons.size() == 4 and market._row_buttons[1].find_children("*", "Label", true, false).any(
		func(label: Label): return label.text == "特产"), "buy rows show local offers and the specialty badge")
	_tap(market._row_buttons[1])
	_check(market._quantity.text == "1" and market._row_buttons[1].theme_type_variation == "ActiveParchmentButton"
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
	_check_controls(market, "buy page")
	_check_controls(_view._top_ribbon, "market ribbon")
	_check_controls(_view.facility_dock_host(), "market dock")
	var longer_catalog := MARKET_DATA.duplicate(true)
	for id in range(7, 20):
		longer_catalog.goods.append({"id": id, "name": "货物 %d" % id, "buy": 25, "sell": 22})
	var desk_rect := market._desk.get_global_rect()
	market.populate(longer_catalog)
	await _settle()
	market._scroll.ensure_control_visible(market._row_buttons[19])
	await _settle()
	_tap(market._row_buttons[19])
	_check(market._scroll.scroll_vertical > 0 and market._selected[Market.Page.BUY] == 19
		and market._desk.get_global_rect().is_equal_approx(desk_rect), "scrolling a longer catalog leaves the quantity deck pinned")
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
	_check(market._tabs[Market.Page.SELL].text == "卖出船货 (34箱)" and market._row_buttons.size() == 3
		and market._sell_all.text == "一键全部卖出（共 34 箱 · 预计入账 1,792 G）", "sell-all sums the quoted value of every held good")
	_tap(market._sell_all)
	_check(bulk.size() == 1 and sales.is_empty(), "sell-all emits its own request without selecting a row")
	_tap(market._row_buttons[2])
	await _settle()
	_check(market._maximum.text == "卖完该品" and _tap_quantity(market, "+10") == 11,
		"individual sale uses the shared quantity deck")
	_tap(market._maximum)
	_check(market._quantity.text == "12" and market._confirm.text == "确认卖出 12 箱（840 G）", "sell out clamps to owned crates")
	_tap(market._confirm)
	_check(sales == [Vector2i(2, 12)], "individual sale emits exact good ID and quantity")
	_check_controls(market, "sell page")
	_check(not market._scroll.get_v_scroll_bar().visible and market._scroll.get_global_rect().encloses(
		market._row_buttons[3].get_global_rect()), "the three quoted ship goods fit above the pinned quantity deck")

	_tap(market._tabs[Market.Page.OVERVIEW])
	await _settle()
	var pages := market._list.get_child(0)
	_check(pages.get_child_count() == 2 and pages.get_child(0).get_child(0).get_child_count() == 5
		and pages.get_child(1).get_child(0).get_child_count() == 5 and not market._desk.visible,
		"overview shows quotes in two columns without the transaction deck")
	_check_controls(market, "overview page")
	_tap(market._tabs[Market.Page.SELL])
	await _settle()
	_check(market._quantity.text == "12", "returning to the sell tab keeps the chosen item and quantity")
	market.populate({})
	await _settle()
	_tap(market._sell_all)
	_check(market._sell_all.disabled and market._sell_all.text == "当前船舱无待售货物"
		and bulk.size() == 1 and market._confirm.disabled, "empty hold disables both kinds of sale")
	_view.set_ledger_content(null)
	_check(_view._fac_ledger_scroll.visible and _view._fac_tab_row.visible and market.get_parent() == null,
		"unmounting the panel restores the legacy ledger and tabs")
	_view.set_ledger_content(market)
	market.populate(MARKET_DATA)
	await _settle()
	_tap(market._row_buttons[2])
	await _settle()
	_tap(market._maximum)
	await _settle()
	return market


func _tap_quantity(market: Market, caption: String) -> int:
	for button in market._steppers:
		if button.text == caption:
			_tap(button)
	return int(market._quantity.text)


func _test_crew() -> Crew:
	var other_ledger := _view._ledger_content
	var crew := Crew.new()
	var confirmations: Array[Array] = []
	var returns: Array[bool] = []
	crew.allocation_confirmed.connect(func(ship: int, sailing: int, lookout: int, combat: int):
		confirmations.append([ship, sailing, lookout, combat])
	)
	crew.closed.connect(func(): returns.append(true))
	crew.populate(CREW_DATA)
	_view.set_ledger_content(crew)
	_view.set_notice("")
	_view.set_header_status("里斯本 · 造船所", "1522年5月17日 14:00 · 约翰·法雷尔", 12480, "舱 34/120", 24, 18, 59)
	_view.set_room_artwork(YARD_ART, "里斯本 · 造船所")
	_view.set_facility_header("icon_shipyard", "船员分工", "舰队 · 2 艘船",
		"造船厂老板", "出航前请点好水手。海面起了风，掌帆和瞭望都少不得人。", Portraits.for_facility("shipyard"))
	await _settle()
	_check(other_ledger.get_parent() == null and crew._ship_tabs.get_child_count() == 2 and crew._ship_stats.text.contains("最低操船 14 人"),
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
	return crew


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
	if _size.x == 960 and _rendered:
		await _capture("r2c-equip-pc.png")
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
				if scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED \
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


func _capture(filename: String) -> void:
	_move_pointer(Vector2(2, 2))
	await _settle()
	await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	var path := OUTPUT.path_join(filename)
	_check(image != null and image.get_size() == _size and image.save_png(path) == OK, "rendered " + path)


func _settle() -> void:
	for frame in 4:
		await process_frame


func _check(ok: bool, description: String) -> void:
	_assertions += 1
	if not ok:
		_failures += 1
	print("PASS  " if ok else "FAIL  ", "%dx%d " % [_size.x, _size.y], description.strip_edges())
