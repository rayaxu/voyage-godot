extends SceneTree

const Interior := preload("res://interior_ui/scripts/interior_view.gd")
const Portraits := preload("res://character_portraits.gd")
const Counter := preload("res://provision_counter.gd")
const Game := preload("res://joao_opening.gd")
const OpeningScene := preload("res://opening.tscn")
const Outfitter := preload("res://outfitter.gd")
const LINE_A := "“等灯塔亮起，我们便跟着潮水驶出港湾。”领航员把海图推到船长面前，指着北岸连续的浅滩，叮嘱大家天黑后务必沿着浮标慢行。"
const LINE_B := "到了外海，先记下风向和星位，再核对淡水与粮食。倘若风平浪静，就让水手轮班休息；若听见钟声，所有人立刻回到甲板。"
const DIALOGUE := LINE_A + " / " + LINE_B + "\n" + LINE_A + "/" + LINE_B + "\n" + LINE_A + LINE_B
const PROFILES := [Vector2i(960, 540), Vector2i(1158, 540), Vector2i(1280, 720)]

var _viewport: SubViewport
var _profile := ""
var _assertions := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(40.0).timeout.connect(func():
		push_error("R8 QA timed out")
		quit(1))
	_check_atlas()
	for resolution: Vector2i in PROFILES:
		_profile = "%dx%d" % [resolution.x, resolution.y]
		_viewport = SubViewport.new()
		_viewport.size = resolution
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(_viewport)
		var interior := Interior.new()
		_viewport.add_child(interior)
		await _check_dialogue(interior)
		await _check_provisions(interior)
		interior.queue_free()
		await _settle()
		await _check_opening_wiring()
		_viewport.queue_free()
		await _settle()
	print("ASSERTIONS: ", _assertions)
	print("FAILURES: ", _failures)
	quit(1 if _failures else 0)


func _check_dialogue(interior: Interior) -> void:
	var calls: Array[String] = []
	var visibility: Array[bool] = []
	interior._story_dialogue.visibility_changed.connect(
		func(): visibility.append(interior._story_dialogue.visible))
	var portrait := Portraits.for_person("亨利八世")
	interior.set_story_dialogue("领航员", DIALOGUE, portrait, [
		{"label": "启航", "callback": func(): calls.append("sail")},
		{"label": "留港", "callback": func(): calls.append("stay")},
	])
	interior.set_story_notice("海图已收好。")
	await _settle()
	visibility.clear()
	var text := interior._story_text_lbl
	var scroll := interior._story_words
	var font := text.get_theme_font("font")
	var font_size := text.get_theme_font_size("font_size")
	var pages := Interior.paginate_dialogue(DIALOGUE, floorf(scroll.size.x) - 2, font, font_size)
	_check(pages.size() >= 3 and "".join(pages).replace("\n", "") == (LINE_A + LINE_B).repeat(3),
		"measured pages keep every Chinese character and remove redundant source breaks")
	_check(Interior.paginate_dialogue("请坐。 / 请用茶。", 300, font, font_size) == ["请坐。\n请用茶。"]
		and Interior.paginate_dialogue("配给 15/30 / 顺风\r\n出港。", 300, font, font_size) == ["配给 15/30顺风出港。"],
		"source breaks that fit survive and literal ratios remain intact")
	var panel := interior._story_dialogue
	var panel_rect := panel.get_global_rect()
	for i in pages.size():
		var final := i == pages.size() - 1
		_check(text.text == pages[i] and _fits(text, scroll) and panel.size.y == Interior.STORY_DIALOGUE_HEIGHT,
			"story page %d shows both lines within the compact scroll" % (i + 1))
		_check(interior._story_page_indicator.text == "%d/%d" % [i + 1, pages.size()]
			and interior.story_actions().is_visible_in_tree() == final and calls.is_empty(),
			"story page %d gates choices and keeps the callback pending" % (i + 1))
		if not final:
			match i:
				0: _click(interior._story_page_next)
				1: _key(KEY_SPACE)
				_: _key(KEY_ENTER)
			await _settle()
	var choice := interior.story_actions().get_child(0).get_child(0) as Button
	_click(choice)
	_check(calls == ["sail"] and visibility.is_empty() and interior._story_dialogue == panel
		and panel.get_global_rect() == panel_rect, "page turns preserve the scroll and the final choice runs once")

	var advances: Array[bool] = []
	interior.story_advance_requested.connect(func(): advances.append(true))
	interior.set_story_dialogue("领航员", DIALOGUE, portrait)
	await _settle()
	for i in range(pages.size() - 1):
		_key(KEY_ENTER)
		await _settle()
		_check(interior._story_pages.current == i + 1 and advances.is_empty(),
			"Enter turns the page before advancing the story")
	_key(KEY_SPACE)
	_check(advances == [true], "Space triggers the original Continue signal on the final page")

	interior.set_facility_header("icon_water", "出港所", "", "掌柜", "掌柜　" + DIALOGUE, portrait)
	await _settle()
	var quote := interior._fac_npc_quote
	var quote_scroll := interior._fac_quote_scroll
	var original_size := _viewport.size
	_viewport.size = Vector2i(1158, 540) if original_size == Vector2i(960, 540) else Vector2i(960, 540)
	await _settle()
	var collected := ""
	for i in interior._fac_pages.pages.size():
		_check(_fits(quote, quote_scroll) and interior._fac_dialogue.size.y == Interior.FACILITY_DIALOGUE_HEIGHT,
			"facility page %d reflows after resizing and stays within two lines" % (i + 1))
		collected += quote.text.replace("\n", "")
		_click(interior._fac_page_next)
		await _settle()
	_check(collected == (LINE_A + LINE_B).repeat(3), "the resized greeting exposes all text without repeating the speaker")
	_viewport.size = original_size
	interior.set_facility_quote("欢迎光临 / 淡水免费\n粮食有售。")
	await _settle()
	_check(quote.text == "欢迎光临淡水免费粮食有售。" and not interior._fac_page_next.visible
		and _fits(quote, quote_scroll), "short greetings collapse unnecessary line breaks")


func _check_provisions(interior: Interior) -> void:
	var game := _pier_game()
	var counter := Counter.new()
	counter.game = game
	interior.right_wing_body().add_child(counter)
	var receipts: Array[String] = []
	counter.completed.connect(func(receipt: String): receipts.append(receipt))
	await _settle()
	var manual := [counter.water_button, counter.food_button, counter.materials_button, counter.ammo_button]
	var kinds := ["water", "food", "materials", "ammo"]
	var controls: Array = manual + counter._steppers.values() + counter._presets.values()
	controls.append_array(counter.operation.get_children())
	controls.append_array([counter.quantity, counter._maximum, counter.vessel])
	var wing_scroll := interior.right_wing_body().get_parent() as ScrollContainer
	_check(controls.all(func(control: Control):
		return control.size.y >= 44 and control.get_global_rect().end.x <= wing_scroll.get_global_rect().end.x + 0.5)
		and not wing_scroll.get_h_scroll_bar().visible, "pier controls fit the wing at touch height")
	_check(manual.all(func(tile: Button):
		return wing_scroll.get_global_rect().encloses(tile.get_global_rect())),
		"all four supply tiles are visible together with the fleet selector")
	_check(counter.water_button.text.contains("桶 · ") and counter.water_button.text.contains("金币/桶")
		and counter.summary.text.contains("空舱"), "tiles show stock, endurance, unit price and the ship's free space")

	for step in [[10, 11], [1, 12], [-1, 11], [-10, 1], [-10, 1]]:
		counter._steppers[step[0]].pressed.emit()
		_check(counter.quantity.value == step[1], "step %+d sets quantity to %d" % [step[0], step[1]])
	counter.quantity.value = 3
	for i in kinds.size():
		var stock := game.ship_supply(0, kinds[i])
		var gold := game.balance
		manual[i].pressed.emit()
		_check(game.ship_supply(0, kinds[i]) - stock == 30 and gold - game.balance == 3 * game.supply_price(kinds[i]),
			"manual load settles the exact %s quantity and price" % kinds[i])

	counter.vessel.select(1)
	counter.vessel.item_selected.emit(1)
	var flagship_water := game.ship_supply(0, "water")
	var gold := game.balance
	counter._presets[15].pressed.emit()
	_check(game.ship_supply(1, "water") == 155 and game.ship_supply(1, "food") == 77
		and game.ship_supply(0, "water") == flagship_water and game.balance == gold - 5 * game.supply_price("food")
		and receipts.back().contains("淡水 +11") and receipts.back().contains("粮食 +5"),
		"15 days buys the exact top-up for the escort's fractional stores and ration settings")
	counter._presets[30].pressed.emit()
	_check(game.ship_supply(1, "water") == 305 and game.ship_supply(1, "food") == 157,
		"30 days tops the same ship up to the longer voyage")
	counter._presets[-1].pressed.emit()
	var water := game.ship_supply(1, "water")
	var food := game.ship_supply(1, "food")
	_check(game.ship_hold_space(1) == 0 and absi(water - 2 * food) <= 20
		and counter._presets[-1].disabled and receipts.size() == 7,
		"fill balances endurance, fills the hold and emits one receipt per preset")

	counter.operation.get_child(1).pressed.emit()
	_check(counter.operation.selected == 1 and counter.operation.get_child(1).button_pressed
		and counter._presets[15].disabled, "the unload toggle synchronizes the public operation")
	counter.quantity.value = 1
	for i in kinds.size():
		game._set_ship_supply(1, kinds[i], game.ship_supply(1, kinds[i]) + 20)
	counter.operation.item_selected.emit(1)
	for i in kinds.size():
		var stock := game.ship_supply(1, kinds[i])
		var balance := game.balance
		manual[i].pressed.emit()
		_check(game.ship_supply(1, kinds[i]) == stock - 10 and game.balance == balance,
			"manual unload removes %s without a refund" % kinds[i])
	counter._maximum.pressed.emit()
	var water_max := game.discard_limit("water", 1)
	_check(counter.quantity.value >= water_max and not counter.water_button.disabled, "MAX quotes each unload tile by its own stock")
	counter.water_button.pressed.emit()
	_check(game.ship_supply(1, "water") == 5 and counter.quantity.value == water_max,
		"MAX unload preserves fractional water and publishes the actual amount")

	counter.operation.select(0)
	counter.operation.item_selected.emit(0)
	game.balance = 2 * game.supply_price("food")
	counter.vessel.item_selected.emit(1)
	counter._maximum.pressed.emit()
	_check(counter.food_button.text.begins_with("补粮 ×2\n") and counter.quantity.value > 2,
		"MAX limits each purchase by available cash and hold space")
	food = game.ship_supply(1, "food")
	counter.food_button.pressed.emit()
	_check(game.ship_supply(1, "food") == food + 20 and counter.quantity.value == 2
		and game.balance == 0 and counter.vessel.selected == 1, "MAX loads only the affordable barrels on the selected ship")


func _check_atlas() -> void:
	var sheet := Outfitter.ICON_ATLAS.get_image()
	var exact := 0
	_check(sheet.get_size() == Vector2i(320, 256), "the MD sheet is a 10×8 grid of 32 px cells")
	for id in Outfitter.DATA.data.items.size():
		var record := Outfitter.item(id)
		var icon := Outfitter.icon_texture(id) as AtlasTexture
		var region := Outfitter.icon_region(id)
		_check(icon != null and icon.atlas == Outfitter.ICON_ATLAS and icon.region == Rect2(region)
			and icon.get_size() == Vector2(32, 32) and not sheet.get_region(region).is_invisible()
			and icon == Outfitter.icon_texture(str(record.name)), "catalog item %d %s has a populated atlas icon" % [id, record.name])
		@warning_ignore("integer_division")
		var native := Rect2i(id % 10 * 32, id / 10 * 32, 32, 32)
		if native.end.y <= sheet.get_height() and not sheet.get_region(native).is_invisible() and native == region:
			exact += 1
	_check(exact == 61 and Outfitter.icon_texture(-1) == null and Outfitter.icon_texture("missing") == null,
		"all 61 populated entries keep their original sprite and invalid items have no atlas region")


func _check_opening_wiring() -> void:
	var opening := OpeningScene.instantiate()
	_viewport.add_child(opening)
	opening.game = _pier_game()
	opening.game.inventory.assign(["刺剑", "锁子甲", "望远镜", "圣香油", "银发饰", "黄金徽章藏宝图"])
	opening.game.equipped_weapon = "刺剑"
	opening.game.equipped_armor = "锁子甲"
	opening.slots.directory = "user://r8-qa"
	DirAccess.make_dir_recursive_absolute(opening.slots.directory)
	opening.page = "play"
	opening._render()
	_finish_walk(opening)
	await _settle()
	var counter := opening._interior.find_child("SupplyCounter", true, false) as Counter
	if not _check(counter != null, "the real pier mounts a SupplyCounter"):
		opening.queue_free()
		return
	counter.vessel.select(1)
	counter.vessel.item_selected.emit(1)
	counter.quantity.value = 2
	counter.operation.select(1)
	counter.operation.item_selected.emit(1)
	var counter_id := counter.get_instance_id()
	counter.food_button.pressed.emit()
	_finish_walk(opening)
	await _settle()
	var returned := opening._interior.find_child("SupplyCounter", true, false) as Counter
	_check(returned != null and returned.get_instance_id() != counter_id and returned.quantity.value == 2
		and returned.operation.selected == 1 and returned.vessel.selected == 1
		and opening.game.ship_supply(1, "food") == 7, "opening_view re-renders and restores ship, operation and quantity")

	opening._open_equipment()
	await _settle()
	var drawer := opening._street_equipment as EquipmentDrawer
	if not _check(is_instance_valid(drawer), "the equipment command mounts a drawer"):
		opening.queue_free()
		return
	var icons := drawer.find_children("ItemIcon", "TextureRect", true, false)
	_check(drawer.is_visible_in_tree() and icons.size() == 8 and drawer._items.get_child_count() == 6,
		"the real drawer shows equipped slots and every item carried by the captain")
	_check(drawer._slot_icons.weapon.texture == Outfitter.icon_texture(3)
		and drawer._slot_icons.armor.texture == Outfitter.icon_texture(17),
		"both equipped cards use their specific MD sprites")
	_check(icons.all(func(icon: TextureRect):
		return icon.texture is AtlasTexture and icon.size == Vector2(32, 32) \
			and icon.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST \
			and icon.get_parent().get_global_rect().encloses(icon.get_global_rect())),
		"all equipped and pack icons mount at 32×32 with nearest filtering")
	var pack_scroll := drawer._items.get_parent() as ScrollContainer
	var last_icon := icons.back() as TextureRect
	pack_scroll.ensure_control_visible(last_icon)
	await _settle()
	_check(pack_scroll.get_global_rect().encloses(last_icon.get_global_rect()),
		"the last carried item and its icon fit in the pack viewport when scrolled into view")

	opening._close_port_popup()
	opening._remove_interior()
	if is_instance_valid(opening._live_stage):
		opening._live_stage.queue_free()
		opening._live_stage = null
	var story := opening._mount_interior(Interior.Mode.STORY, "出港前") as Interior
	var turns: Array[Dictionary] = [{"speaker": "领航员", "text": DIALOGUE}, {"speaker": "船长", "text": "收到。"}]
	opening._show_story_turn(story, turns, 0)
	await _settle()
	var host_continue := story.story_actions().get_child(0) as Button
	_check(story._story_page_next.is_visible_in_tree() and not host_continue.is_visible_in_tree(),
		"the real story host keeps its Continue action behind the page control")
	for i in range(story._story_pages.pages.size() - 1):
		_click(story._story_page_next)
		await _settle()
	_click(host_continue)
	await _settle()
	_check(opening._interior == story and story._story_text_lbl.text == "收到。",
		"the real host advances its dialogue after the final page")
	opening.queue_free()
	await _settle()


func _pier_game() -> Game:
	var game := Game.new()
	game.location = "pier"
	game._ship = true
	game._sailors = 19
	game.balance = 20000
	game.configure_campaign_flagship("coastal_caravel")
	game._append_yard_vessel("r8-escort", "coastal_caravel",
		{"name": "海鸥号", "hull": 27, "crew": 30, "guns": 10, "movement": 3, "hold": 80})
	game._set_escort_crew(game.fleet_prizes[0], 9)
	game.sea_ration_percent.food = 50.0
	game._set_ship_supply(1, "water", 45)
	game._set_ship_supply(1, "food", 27)
	return game


func _finish_walk(opening: Control) -> void:
	if is_instance_valid(opening._live_stage):
		opening._live_stage.skip_active_walk()


func _fits(label: Label, scroll: ScrollContainer) -> bool:
	var shaped := TextParagraph.new()
	shaped.width = label.size.x
	shaped.break_flags = Interior.DIALOGUE_BREAK_FLAGS
	shaped.add_string(label.text, label.get_theme_font("font"), label.get_theme_font_size("font_size"))
	for i in shaped.get_line_count():
		if shaped.get_line_size(i).x > label.size.x:
			return false
	return label.get_line_count() <= 2 and label.get_visible_line_count() == label.get_line_count() \
		and label.get_minimum_size().y <= scroll.size.y and not scroll.get_v_scroll_bar().visible \
		and not scroll.get_h_scroll_bar().visible and shaped.get_line_count() <= 2


func _click(button: Button) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = button.get_global_rect().get_center()
		_viewport.push_input(event, true)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		_viewport.push_input(event, true)


func _settle() -> void:
	for frame in 5:
		await process_frame


func _check(ok: bool, description: String) -> bool:
	_assertions += 1
	if not ok:
		_failures += 1
		print("FAIL ", _profile, " ", description)
	return ok
