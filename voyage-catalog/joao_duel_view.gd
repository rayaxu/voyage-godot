extends Control

signal selected(index: int)

const ANTONIO := preload("res://art/duel/antonio.png")
const JOAO := preload("res://art/duel/joao.png")
const WOOD := preload("res://art/duel/wood.png")
const BRICK := preload("res://art/duel/brick.png")
const CARD_ART := {
	"突刺": preload("res://art/duel/thrust.png"),
	"劈砍": preload("res://art/duel/slash.png"),
	"重击": preload("res://art/duel/heavy.png"),
	"格挡": preload("res://art/duel/guard.png"),
	"闪避": preload("res://art/duel/dodge.png"),
	"招架": preload("res://art/duel/parry.png"),
}
const PAPER := Color("#f9e4b3")
const GOLD := Color("#e9b765")
const NAVY := Color("#172d45")
const RUST := Color("#6e3125")
const PANEL := Color("#251910")

var _on_deck := false
var _margin: MarginContainer
var _accepting_cards := false


func show_duel(model: Variant,captain_id := "joao") -> void:
	var profiles=preload("res://captain_profiles.gd")
	var player_name: String=profiles.ROWS[captain_id][1]
	var player_art: Texture2D=profiles.portrait(captain_id)
	var state: Dictionary = model if model is Dictionary else model.snapshot()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	clip_contents = true
	_margin = MarginContainer.new()
	add_child(_margin)
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		_margin.add_theme_constant_override("margin_" + side, 14)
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
	_on_deck = opponent in ["catalina", "hayreddin","generic"]
	var opponent_on_left := opponent in ["catalina","hayreddin","rudolf","matthew"]
	var score_scale := 10 if opponent_on_left else 1
	if opponent_on_left:
		if opponent != "catalina":
			var portrait_path := "res://art/story/%s.png" % opponent
			var portrait: Texture2D = load(portrait_path) if ResourceLoader.exists(portrait_path) else null
			var title:String = {"matthew":"马修·罗伊","rudolf":"死神鲁道夫","hayreddin":"海雷丁·雷斯"}[opponent]
			_fighter(row, title, portrait, their_score * score_scale, RUST)
		else:
			_fighter(row, "卡特琳娜·艾兰茨", preload("res://art/story/catalina.png"), their_score * score_scale, RUST)
	else:
		_fighter(row, player_name, player_art, our_score, NAVY)
	var center := VBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(center)
	var attack: bool = state.get("phase", "attack") == "attack"
	var round_number := int(state.get("round", 1))
	var result := String(state.get("result", ""))
	_text_panel(center, "第 %d 回合　·　%s" % [round_number, "进攻" if attack else "防守"], 23, GOLD)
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
		_fighter(row, player_name, player_art, our_score * score_scale, NAVY)
	else:
		_fighter(row, state.get("hostile_name", "敌方指挥官") if fleet_duel else "安东尼奥·卡恩",
			null if fleet_duel else ANTONIO, their_score, RUST)

	var bar := ProgressBar.new()
	bar.max_value = our_score + their_score if our_score + their_score > 0 else 200
	bar.value = their_score if opponent_on_left else our_score
	bar.show_percentage = false
	bar.custom_minimum_size.y = 16
	bar.add_theme_stylebox_override("background", _surface(RUST.lightened(0.17)))
	bar.add_theme_stylebox_override("fill", _surface(Color("#468bc8")))
	column.add_child(bar)
	_accepting_cards = result.is_empty()
	var instruction := "选择一张进攻牌" if attack else "选择一张防守牌"
	if not _accepting_cards:
		instruction = "决斗胜利" if result == "win" else "决斗落败"
	_text_panel(column, instruction, 18, GOLD)
	var hand := HBoxContainer.new()
	hand.add_theme_constant_override("separation", 8)
	column.add_child(hand)
	var cards: Array = state.get("cards", [])
	if _accepting_cards:
		for index in range(cards.size()):
			_card(hand, cards[index], index, attack)


func _draw() -> void:
	var stage_height := floorf(size.y * 0.65)
	if _on_deck:
		draw_texture_rect(_stage_backdrop("sea"), Rect2(0, 0, size.x, stage_height), true)
	else:
		draw_texture_rect(WOOD, Rect2(0, 0, size.x, stage_height), true)
	draw_texture_rect(WOOD if _on_deck else BRICK, Rect2(0, stage_height, size.x, size.y - stage_height), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.10, 0.055, 0.022, 0.28))


## Painted stage when one exists (art/duel/stage_<where>.png), else the old plate.
static func _stage_backdrop(where: String) -> Texture2D:
	var path := "res://art/duel/stage_%s.png" % where
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return preload("res://art/duel/sea.png")


func _fighter(parent: Control, title: String, art: Texture2D, score: int, tint: Color) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 214
	panel.add_theme_stylebox_override("panel", _surface(tint))
	parent.add_child(panel)
	var stack := VBoxContainer.new()
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 4)
	panel.add_child(stack)
	var portrait := TextureRect.new()
	portrait.texture = art
	portrait.custom_minimum_size = Vector2(102, 118)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stack.add_child(portrait)
	_label(stack, title, 21, PAPER)
	_label(stack, "战势  %d" % score, 18, GOLD)


func _text_panel(parent: Control, value: String, font_size: int, tint := PAPER) -> void:
	var board := PanelContainer.new()
	board.add_theme_stylebox_override("panel", _surface(PANEL))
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
	button.add_theme_font_size_override("font_size", 22)
	button.custom_minimum_size.y = 90
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var base := Color("#f6d7a2") if attack else Color("#d3dedf")
	button.add_theme_stylebox_override("normal", _surface(base, Color("#a16038")))
	button.add_theme_stylebox_override("hover", _surface(base.lightened(0.22), GOLD))
	button.add_theme_stylebox_override("pressed", _surface(base.darkened(0.12), GOLD))
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, PANEL)
	button.pressed.connect(_select.bind(index))
	parent.add_child(button)


func _select(index: int) -> void:
	if _accepting_cards:
		_accepting_cards = false
		selected.emit(index)


func _surface(color: Color, border := Color("#9b744b")) -> StyleBoxFlat:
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


