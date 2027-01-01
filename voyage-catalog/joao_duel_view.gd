extends Control

signal selected(index: int)
const Art=preload("res://hd/bank.gd")
var _hd_visible=false
var scenery:Texture2D
var _stage_name="port"
func _process(_delta:float):
	if _hd_visible!=Art.on:
		_hd_visible=Art.on
		queue_redraw()

const ANTONIO := preload("res://art/duel/antonio.png")
const WOOD := preload("res://art/duel/wood.png")
const BRICK := preload("res://art/duel/brick.png")
const FLEET_SEAL := preload("res://port_ui/assets/ui/wax_seal_crimson.png")
const InteriorTheme := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const PortLayout := preload("res://port_ui/scripts/responsive_layout.gd")
const CARD_ART := {
	"突刺": preload("res://art/duel/thrust.png"),
	"劈砍": preload("res://art/duel/slash.png"),
	"重击": preload("res://art/duel/heavy.png"),
	"格挡": preload("res://art/duel/guard.png"),
	"闪避": preload("res://art/duel/dodge.png"),
	"招架": preload("res://art/duel/parry.png"),
}
var _on_deck := false
var _backdrop: Texture2D
var _margin: MarginContainer
var _accepting_cards := false


func _ready() -> void:
	get_viewport().size_changed.connect(_apply_safe_margin)
	item_rect_changed.connect(_apply_safe_margin)
	_apply_safe_margin()


func show_duel(model: Variant, captain_id := "joao") -> void:
	var profiles := preload("res://captain_profiles.gd")
	var player_name: String = profiles.ROWS[captain_id][1]
	var player_art: Texture2D = profiles.portrait(captain_id)
	var state: Dictionary = model if model is Dictionary else model.snapshot()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	clip_contents = true
	if theme == null:
		theme = InteriorTheme.build_theme()
	_margin = MarginContainer.new()
	add_child(_margin)
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_safe_margin()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_margin.add_child(column)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(row)

	var our_score := int(state.get("joao_score", 100))
	var their_score := int(state.get("antonio_score", 100))
	var opponent: String = state.get("opponent_name", "antonio")
	var fleet_duel := opponent == "generic"
	_on_deck = opponent in ["catalina", "hayreddin", "generic", "amazon"]
	_stage_name="sea" if _on_deck else "cliff" if opponent in ["rudolf","matthew"] else "port"
	_backdrop = _stage_backdrop("sea") if _on_deck else null
	queue_redraw()
	var opponent_on_left := opponent in ["catalina", "hayreddin", "rudolf", "matthew", "amazon"]
	var score_scale := 10 if opponent_on_left else 1
	if opponent_on_left:
		if opponent == "amazon":
			var path := "res://art/officers/%s.png" % state.portrait_id
			var face: Texture2D = load(path) if ResourceLoader.exists(path) else null
			_fighter(row, state.hostile_name, face, their_score * score_scale, InteriorTheme.COL_CRIMSON)
		elif opponent != "catalina":
			var portrait_path := "res://art/officers/md_crew_064.png" if opponent == "hayreddin" else "res://art/story/%s.png" % opponent
			var portrait: Texture2D = load(portrait_path) if ResourceLoader.exists(portrait_path) else null
			var title:String = {"matthew":"马修·罗伊","rudolf":"死神鲁道夫","hayreddin":"海雷丁·雷斯"}[opponent]
			_fighter(row, title, portrait, their_score * score_scale, InteriorTheme.COL_CRIMSON)
		else:
			_fighter(row, "卡特琳娜·艾兰茨", preload("res://art/story/catalina.png"), their_score * score_scale, InteriorTheme.COL_CRIMSON)
	else:
		_fighter(row, player_name, player_art, our_score, InteriorTheme.COL_SEPIA)
	var center := VBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 6)
	row.add_child(center)
	var attack: bool = state.get("phase", "attack") == "attack"
	var round_number := int(state.get("round", 1))
	var result := String(state.get("result", ""))
	_text_panel(center, "第 %d 回合 · %s" % [round_number, "进攻" if attack else "防守"], 22, InteriorTheme.COL_CRIMSON)
	var exchange: Dictionary = state.get("last_exchange", {})
	if not exchange.is_empty():
		var player_card: Dictionary = exchange.get("player_card", {})
		var opponent_card: Dictionary = exchange.get("opponent_card", {})
		var change := int(exchange.get("score_change", 0)) * score_scale
		_text_panel(center, "%s  %d　对　%s  %d\n己方战势 %+d" % [
			player_card.get("action", ""), player_card.get("value", 0),
			opponent_card.get("action", ""), opponent_card.get("value", 0), change,
		], 17)
	if opponent_on_left:
		_fighter(row, player_name, player_art, our_score * score_scale, InteriorTheme.COL_SEPIA)
	else:
		var hostile_name := str(state.get("hostile_name", ""))
		if hostile_name.is_empty():
			hostile_name = "敌方指挥官"
		var enemy_art: Texture2D = null if fleet_duel else ANTONIO
		if fleet_duel and state.has("branch_officer"):
			enemy_art = preload("res://character_portraits.gd").for_officer(state.branch_officer)
		_fighter(row, hostile_name if fleet_duel else "安东尼奥·卡恩", enemy_art,
			their_score, InteriorTheme.COL_CRIMSON)

	var bar := ProgressBar.new()
	bar.max_value = our_score + their_score if our_score + their_score > 0 else 200
	bar.value = their_score if opponent_on_left else our_score
	bar.show_percentage = false
	bar.custom_minimum_size.y = 12
	bar.add_theme_stylebox_override("background", _surface(InteriorTheme.COL_CRIMSON))
	bar.add_theme_stylebox_override("fill", _surface(InteriorTheme.COL_BRASS))
	column.add_child(bar)
	var rack := PanelContainer.new()
	rack.theme_type_variation = &"WoodFramePanel"
	column.add_child(rack)
	var wood := TextureRect.new()
	wood.texture = InteriorTheme.get_tex("bg_walnut_desk")
	wood.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wood.stretch_mode = TextureRect.STRETCH_TILE
	wood.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rack.add_child(wood)
	var rack_column := VBoxContainer.new()
	rack_column.add_theme_constant_override("separation", 6)
	rack.add_child(rack_column)
	_accepting_cards = result.is_empty()
	var instruction := "选择一张进攻牌" if attack else "选择一张防守牌"
	if not _accepting_cards:
		instruction = {"win": "决斗胜利", "loss": "决斗落败", "draw": "决斗平局"}.get(result, "决斗落败")
	_label(rack_column, instruction, 18, InteriorTheme.COL_PAPER_HI)
	var hand := HBoxContainer.new()
	hand.add_theme_constant_override("separation", 8)
	rack_column.add_child(hand)
	var cards: Array = state.get("cards", [])
	if _accepting_cards:
		for index in range(cards.size()):
			_card(hand, cards[index], index, attack)


func _apply_safe_margin() -> void:
	if _margin == null or not is_inside_tree():
		return
	var viewport := get_viewport_rect()
	var safe := PortLayout.compute(viewport.size)
	var bounds := get_global_rect()
	var gap_start := bounds.position - viewport.position
	var gap_end := viewport.end - bounds.end
	_margin.add_theme_constant_override("margin_left", maxi(14, ceili(safe.safe_left - gap_start.x)))
	_margin.add_theme_constant_override("margin_right", maxi(14, ceili(safe.safe_right - gap_end.x)))
	_margin.add_theme_constant_override("margin_top", maxi(14, ceili(safe.safe_top - gap_start.y)))
	_margin.add_theme_constant_override("margin_bottom", maxi(14, ceili(safe.safe_bottom - gap_end.y)))


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var rect := Rect2(Vector2.ZERO, size)
	scenery=_stage_backdrop(_stage_name) if Art.on else _backdrop
	if Art.on:scenery=preload("res://hd/artbook.gd").printed("duel/stage_"+_stage_name,scenery)
	if scenery != null:
		var original := scenery.get_size()
		var scale_to_cover := maxf(size.x / original.x, size.y / original.y)
		var crop := size / scale_to_cover
		draw_texture_rect_region(scenery, rect, Rect2((original - crop) * 0.5, crop))
	else:
		var stage_height := floorf(size.y * 0.65)
		draw_texture_rect(WOOD, Rect2(0, 0, size.x, stage_height), true)
		draw_texture_rect(BRICK, Rect2(0, stage_height, size.x, size.y - stage_height), true)
	draw_rect(rect, Color(InteriorTheme.COL_INK, 0.16))


## Painted stage when one exists (art/duel/stage_<where>.png), else the old plate.
static func _stage_backdrop(where: String) -> Texture2D:
	var path := "res://art/duel/stage_%s.png" % where
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return preload("res://art/duel/sea.png")


func _fighter(parent: Control, title: String, art: Texture2D, score: int, tint: Color) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 214
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.theme_type_variation = &"WoodFramePanel"
	parent.add_child(panel)
	var parchment := PanelContainer.new()
	panel.add_child(parchment)
	var stack := VBoxContainer.new()
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 4)
	parchment.add_child(stack)
	var portrait := TextureRect.new()
	if art:portrait.set_meta(&"hd_duelist",true)
	portrait.texture = art if art != null else FLEET_SEAL
	portrait.custom_minimum_size = Vector2(102, 122)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if art != null else TextureRect.STRETCH_KEEP_CENTERED
	stack.add_child(portrait)
	var nameplate := _label(stack, title, 20, InteriorTheme.COL_INK)
	nameplate.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(stack, "战势 %d" % score, 17, tint)


func _text_panel(parent: Control, value: String, font_size: int, tint := InteriorTheme.COL_INK) -> void:
	var board := PanelContainer.new()
	board.custom_minimum_size.x = 232
	board.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	board.theme_type_variation = &"InsetPanel"
	parent.add_child(board)
	_label(board, value, font_size, tint)


func _label(parent: Control, value: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label


func _card(parent: Control, card: Dictionary, index: int, attack: bool) -> void:
	var action := String(card.get("action", ""))
	var value := int(card.get("value", 0))
	var button := Button.new()
	button.name = "Card%d" % (index + 1)
	button.text = "%s  %d" % [action, value]
	button.icon = CARD_ART.get(action)
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 52)
	button.add_theme_font_size_override("font_size", 20)
	button.custom_minimum_size.y = 94
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if attack:
		button.theme_type_variation = &"CrimsonButton"
		button.add_theme_color_override("font_focus_color", InteriorTheme.COL_PAPER_HI)
		button.add_theme_color_override("font_hover_pressed_color", InteriorTheme.COL_PAPER_LT)
	button.pressed.connect(_select.bind(index))
	parent.add_child(button)


func _select(index: int) -> void:
	if _accepting_cards:
		_accepting_cards = false
		selected.emit(index)


func _surface(color: Color, border := InteriorTheme.COL_BRONZE) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	style.content_margin_left = 8
	style.content_margin_right = 8
	return style
