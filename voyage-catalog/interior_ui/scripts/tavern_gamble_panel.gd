class_name TavernGamblePanel
extends Control

signal balance_delta_requested(delta: int, summary: String)
signal closed()

const InteriorSkin := preload("res://interior_ui/scripts/interior_ui_theme.gd")
const PortSkin := preload("res://port_ui/scripts/port_ui_theme.gd")
const Portraits := preload("res://character_portraits.gd")
const World := preload("res://uw2_core/world_state.gd")
const Gamble := preload("res://uw2_core/tavern_gamble.gd")
const TavernSession := preload("res://uw2_core/facilities/tavern_session.gd")
const BETS := [100, 500, 1000, 5000, 10000]
const MODES := {Gamble.BLACKJACK: "二十一点（21 点）", Gamble.POKER: "扑克牌局"}
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const SUITS := ["♠", "♥", "♣", "♦"]
const POKER_HANDS := ["高牌", "一对", "两对", "三条", "顺子", "同花", "葫芦", "四条", "同花顺"]
const OUTCOMES := {
	"win": "你赢了", "natural": "天生二十一点", "push": "平局", "loss": "庄家胜出",
	"bust": "你爆牌了", "forfeit": "已放弃本局",
}

var _state: World
var _region := ""
var _game := Gamble.BLACKJACK
var _bet := 100
var _round: Dictionary = {}
var _discards: Array[int] = []
var _error := ""
var _leaving := false
var _mode_buttons: Dictionary[String, Button] = {}
var _chips: Dictionary[int, Button] = {}
var _modal: PanelContainer
var _background: Control
var _background_mode: ProcessMode
var _background_focus: FocusBehaviorRecursive
var _return_focus: Control
var _cash: Label
var _stake: Label
var _dealer_portrait: TextureRect
var _player_portrait: TextureRect
var _dealer_score: Label
var _player_score: Label
var _dealer_cards: HBoxContainer
var _player_cards: HBoxContainer
var _banner: Label
var _deal: Button
var _hit: Button
var _stand: Button
var _again: Button
var _leave_button: Button


## Bind the active tavern visit. The core writes state.cash, then the panel sends
## the per-action delta and receipt to the host.
func bind_state(state: World, region := "") -> void:
	_state = state
	_region = region
	_round = {}
	_discards.clear()
	_leaving = false
	_error = ""
	if _at_table() and state.gamble.get("visit_id") == state.facility_visit.visit_id:
		var saved := Gamble.snapshot(state)
		if saved.get("game") in MODES:
			_round = saved
			_game = _round.game
			_bet = int(_round.stake) if int(_round.stake) in BETS else BETS[0]
	if is_node_ready():
		_refresh()


func bind_session(session: TavernSession, region := "") -> void:
	bind_state(session._state if session != null else null, region)


## Mount as a sibling of the room (or of its input surface), then open over it.
func open_over(background: Control) -> void:
	_restore_background()
	if is_instance_valid(background) and background != self and not background.is_ancestor_of(self):
		_background = background
		_background_mode = background.process_mode
		_background_focus = background.focus_behavior_recursive
		_return_focus = get_viewport().gui_get_focus_owner()
		background.process_mode = Node.PROCESS_MODE_DISABLED
		background.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	show()
	_leave_button.grab_focus()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if theme == null:
		theme = InteriorSkin.build_theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_build()
	_refresh()
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			_restore_background()
	)


func _exit_tree() -> void:
	_restore_background()


func _restore_background() -> void:
	if is_instance_valid(_background):
		_background.process_mode = _background_mode
		_background.focus_behavior_recursive = _background_focus
	_background = null
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus()
	_return_focus = null


func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_leave()


func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(InteriorSkin.COL_INK, 0.67)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	_modal = PanelContainer.new()
	_modal.name = "GambleTable"
	_modal.theme_type_variation = "LedgerPanel"
	_modal.custom_minimum_size = Vector2(792, 482)
	center.add_child(_modal)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	_modal.add_child(layout)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	layout.add_child(header)
	var plaque := PanelContainer.new()
	plaque.theme_type_variation = "HangingPlaque"
	header.add_child(plaque)
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 7)
	plaque.add_child(title)
	title.add_child(_icon(PortSkin.get_tex("icon_tavern"), Vector2(22, 22)))
	title.add_child(_label("酒馆赌桌", 22, InteriorSkin.COL_GOLD_HI))
	for mode: String in MODES:
		var tab := _button(MODES[mode], Vector2(140, 44), 15)
		tab.name = "BlackjackMode" if mode == Gamble.BLACKJACK else "PokerMode"
		tab.pressed.connect(_select_mode.bind(mode))
		header.add_child(tab)
		_mode_buttons[mode] = tab
	var purse := PanelContainer.new()
	purse.theme_type_variation = "InsetPanel"
	purse.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(purse)
	var purse_row := HBoxContainer.new()
	purse_row.alignment = BoxContainer.ALIGNMENT_CENTER
	purse_row.add_theme_constant_override("separation", 8)
	purse.add_child(purse_row)
	purse_row.add_child(_icon(PortSkin.get_tex("icon_gold"), Vector2(18, 18)))
	_cash = _label("", 17, InteriorSkin.COL_INK)
	_cash.name = "Cash"
	purse_row.add_child(_cash)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 10)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(columns)
	_build_felt(columns)
	_build_chips(columns)

	var actions := HBoxContainer.new()
	actions.name = "GambleActions"
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10)
	layout.add_child(actions)
	_deal = _action(actions, "Deal", "发牌开局", _deal_round)
	_hit = _action(actions, "Hit", "要牌", _hit_card)
	_stand = _action(actions, "Stand", "停牌", _finish_turn)
	_again = _action(actions, "Again", "再来一局", _reset_table)
	_leave_button = _action(actions, "Leave", "离桌返回", _leave)


func _build_felt(parent: HBoxContainer) -> void:
	var frame := PanelContainer.new()
	frame.theme_type_variation = "WoodFramePanel"
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(frame)
	var felt := PanelContainer.new()
	var felt_style := InteriorSkin.make_9slice("panel_parchment_inset", 8, 8, 8, 8, 10, 9, 10, 9)
	felt_style.modulate_color = InteriorSkin.COL_GREEN.lerp(InteriorSkin.COL_INK, 0.21)
	felt.add_theme_stylebox_override("panel", felt_style)
	frame.add_child(felt)
	var hands := VBoxContainer.new()
	hands.add_theme_constant_override("separation", 6)
	felt.add_child(hands)
	var dealer := _hand_row(hands, "庄家")
	_dealer_portrait = dealer.portrait
	_dealer_score = dealer.score
	_dealer_cards = dealer.cards
	hands.add_child(HSeparator.new())
	var player := _hand_row(hands, "玩家")
	_player_portrait = player.portrait
	_player_score = player.score
	_player_cards = player.cards
	var receipt := PanelContainer.new()
	receipt.theme_type_variation = "InsetPanel"
	hands.add_child(receipt)
	_banner = _label("", 15, InteriorSkin.COL_INK)
	_banner.name = "RoundBanner"
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	receipt.add_child(_banner)


func _hand_row(parent: VBoxContainer, caption: String) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	row.custom_minimum_size.y = 78
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	var portrait := _icon(null, Vector2(Portraits.SIZE))
	row.add_child(portrait)
	var ledger := VBoxContainer.new()
	ledger.custom_minimum_size.x = 68
	ledger.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ledger.add_theme_constant_override("separation", 3)
	row.add_child(ledger)
	ledger.add_child(_label(caption, 16, InteriorSkin.COL_PAPER_HI))
	var score := _label("—", 14, InteriorSkin.COL_GOLD_HI)
	ledger.add_child(score)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 5)
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(cards)
	return {"portrait": portrait, "score": score, "cards": cards}


func _build_chips(parent: HBoxContainer) -> void:
	var well := PanelContainer.new()
	well.theme_type_variation = "InsetPanel"
	well.custom_minimum_size.x = 198
	parent.add_child(well)
	var bets := VBoxContainer.new()
	bets.add_theme_constant_override("separation", 7)
	well.add_child(bets)
	var heading := _label("下注筹码", 17, InteriorSkin.COL_SEPIA)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bets.add_child(heading)
	bets.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.name = "BetChips"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 7)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	bets.add_child(grid)
	for gold: int in BETS:
		var chip := _button(_gold(gold), Vector2(84, 63), 15)
		chip.name = "Bet%d" % gold
		chip.pressed.connect(_select_bet.bind(gold))
		grid.add_child(chip)
		_chips[gold] = chip
	_stake = _label("", 16, InteriorSkin.COL_CRIMSON)
	_stake.name = "Stake"
	_stake.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bets.add_child(_stake)


func _refresh() -> void:
	var active: bool = _round.get("phase") == "player"
	var settled: bool = _round.get("phase") == "settled"
	var poker := _game == Gamble.POKER
	var can_bet := _at_table() and not active
	var cash := _state.cash if _state != null else 0
	_cash.text = "现金 " + _gold(cash)
	_stake.text = ("本局 " if active or settled else "赌注 ") + _gold(int(_round.get("stake", _bet)))
	_dealer_portrait.texture = Portraits.for_facility("tavern", _region)
	_player_portrait.texture = Portraits.for_officer(_state.officers.get(_state.admiral_id(), {})) if _state != null else null
	for mode in _mode_buttons:
		var tab := _mode_buttons[mode]
		tab.theme_type_variation = "ActiveParchmentButton" if _game == mode else ""
		tab.disabled = active
	for gold in _chips:
		var chip := _chips[gold]
		chip.theme_type_variation = "ActiveParchmentButton" if _bet == gold else ""
		chip.disabled = not can_bet or gold > cash
	_deal.disabled = not can_bet or settled or _bet > cash
	_hit.visible = not poker
	_hit.disabled = not active
	_stand.text = "换牌并摊牌" if poker else "停牌"
	_stand.disabled = not active
	_again.disabled = not settled
	_set_primary(_deal, not active and not settled)
	_set_primary(_hit, active and not poker)
	_set_primary(_stand, active and poker)
	_set_primary(_again, settled)

	var dealer: Array = _round.get("dealer", [])
	var player: Array = _round.get("player", [])
	_render_hand(_dealer_cards, dealer, (5 if poker else 1) if active else 0)
	_render_hand(_player_cards, player, 0, poker and active)
	_dealer_score.text = _score(dealer, poker, active)
	_player_score.text = _score(player, poker)
	_refresh_banner()


func _render_hand(row: HBoxContainer, cards: Array, backs: int, pickable := false) -> void:
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	var count := cards.size() + backs
	if count == 0:
		row.add_child(_label("尚未发牌", 14, InteriorSkin.COL_GOLD_HI))
		return
	# Fit the longest possible blackjack hand on the table at the PC width.
	var width := minf(56, floorf((366.0 - (count - 1) * 5.0) / count))
	var card_size := Vector2(width, 76)
	for index in count:
		var hidden := index >= cards.size()
		var caption := "◆"
		var ink := InteriorSkin.COL_GOLD_HI
		if not hidden:
			var card: int = cards[index]
			@warning_ignore("integer_division")
			var suit := card / 13
			caption = "%s\n%s" % [RANKS[card % 13], SUITS[suit]]
			ink = InteriorSkin.COL_CRIMSON if suit in [1, 3] else InteriorSkin.COL_INK
		if pickable:
			var button := _button(caption, card_size, 17)
			button.name = "Discard%d" % index
			button.toggle_mode = true
			button.set_pressed_no_signal(index in _discards)
			button.tooltip_text = "选择换掉这张牌"
			for color in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
				button.add_theme_color_override(color, ink)
			button.toggled.connect(_toggle_discard.bind(index, button))
			row.add_child(button)
		else:
			var face := PanelContainer.new()
			face.name = "CardBack%d" % index if hidden else "Card%d" % index
			face.custom_minimum_size = card_size
			var texture := "btn_crimson_pressed" if hidden else "btn_normal"
			face.add_theme_stylebox_override("panel", InteriorSkin.make_9slice(texture, 9, 9, 9, 9, 2, 3, 2, 3))
			var ranks := _label(caption, 19 if width >= 38 else 16, ink)
			ranks.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			ranks.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			face.add_child(ranks)
			row.add_child(face)


func _score(cards: Array, poker: bool, concealed := false) -> String:
	if cards.is_empty():
		return "暗牌" if concealed else "—"
	if poker:
		return POKER_HANDS[Gamble.poker_score(cards)[0]]
	return ("明牌 %d 点" if concealed else "%d 点") % Gamble.blackjack_total(cards)


func _refresh_banner() -> void:
	var ink := InteriorSkin.COL_INK
	if not _error.is_empty():
		_banner.text = _error
		ink = InteriorSkin.COL_CRIMSON
	elif _leaving:
		_banner.text = "离桌将放弃本局。再次按「离桌返回」确认。"
		ink = InteriorSkin.COL_CRIMSON
	elif _round.get("phase") == "settled":
		_banner.text = _receipt()
		var net := int(_round.net)
		ink = InteriorSkin.COL_GREEN if net > 0 else (InteriorSkin.COL_CRIMSON if net < 0 else InteriorSkin.COL_SEPIA)
	elif _round.get("phase") == "player":
		_banner.text = "选择要换掉的牌  %d / 3" % _discards.size() if _game == Gamble.POKER else "轮到你了 · 要牌或停牌"
	elif not _at_table():
		_banner.text = "请在酒馆内开局"
	elif _state.cash < _bet:
		_banner.text = "筹码不足，请选择可用赌注"
	else:
		_banner.text = "选择筹码，准备发牌"
	_banner.add_theme_color_override("font_color", ink)


func _select_mode(mode: String) -> void:
	if _game != mode and _round.get("phase") != "player":
		_game = mode
		_reset_table()


func _select_bet(gold: int) -> void:
	if _at_table() and _round.get("phase") != "player" and gold <= _state.cash:
		_bet = gold
		_reset_table()


func _reset_table() -> void:
	_round = {}
	_discards.clear()
	_error = ""
	_leaving = false
	_refresh()


func _deal_round() -> void:
	if not _deal.disabled:
		var before := _state.cash
		_apply_result(Gamble.start(_state, _game, _bet), before, "下注 " + _gold(_bet))


func _hit_card() -> void:
	if not _hit.disabled and _game == Gamble.BLACKJACK:
		var before := _state.cash
		_apply_result(Gamble.hit(_state), before)


func _finish_turn() -> void:
	if not _stand.disabled:
		var before := _state.cash
		var result := Gamble.draw_poker(_state, _discards) if _game == Gamble.POKER else Gamble.stand(_state)
		_apply_result(result, before)


func _toggle_discard(selected: bool, index: int, button: Button) -> void:
	_leaving = false
	_error = ""
	if not selected:
		_discards.erase(index)
	elif _discards.size() == 3:
		button.set_pressed_no_signal(false)
		_error = "每局最多换三张牌"
	else:
		_discards.append(index)
	_refresh_banner()


func _leave() -> void:
	if not is_visible_in_tree():
		return
	if _round.get("phase") == "player" and _at_table():
		_error = ""
		if not _leaving:
			_leaving = true
			_refresh_banner()
			return
		var before := _state.cash
		var result := Gamble.forfeit(_state)
		_apply_result(result, before)
		if not result.ok:
			return
	hide()
	closed.emit()


func _apply_result(result: Dictionary, before: int, summary := "") -> void:
	_leaving = false
	if not result.ok:
		_error = "可用现金不足" if result.code == "funds" else "当前无法操作这局牌"
		_refresh()
		return
	_error = ""
	_round = result
	if _round.phase == "settled":
		_discards.clear()
		summary = _receipt()
	_refresh()
	if _round.phase == "settled":
		_again.grab_focus()
	elif not summary.is_empty():
		var turn := _stand if _game == Gamble.POKER else _hit
		turn.grab_focus()
	if not summary.is_empty():
		balance_delta_requested.emit(_state.cash - before, summary)


func _receipt() -> String:
	var net := int(_round.net)
	var result := str(OUTCOMES.get(_round.outcome, "本局结束"))
	if net == 0:
		return result + " · 收支相抵"
	return "%s · 本局%s %s" % [result, "赢得" if net > 0 else "输掉", _gold(absi(net))]


func _at_table() -> bool:
	return _state != null and _state.at_facility(_state.port_id, Gamble.TAVERN_SLOT)


func _action(parent: HBoxContainer, node_name: String, caption: String, callback: Callable) -> Button:
	var button := _button(caption, Vector2(112, 84), 17)
	button.name = node_name
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _button(caption: String, minimum: Vector2, font_size: int) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = minimum
	button.add_theme_font_size_override("font_size", font_size)
	_set_primary(button, false)
	return button


func _set_primary(button: Button, primary: bool) -> void:
	button.theme_type_variation = "CrimsonButton" if primary else ""
	var ink := InteriorSkin.COL_PAPER_HI if primary else InteriorSkin.COL_INK
	for color in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(color, ink)
	button.add_theme_color_override("font_disabled_color", InteriorSkin.COL_INK)


func _label(caption: String, font_size: int, ink: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", ink)
	return label


func _icon(texture: Texture2D, minimum: Vector2) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = minimum
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _gold(value: int) -> String:
	var digits := str(value)
	for index in range(digits.length() - 3, 0, -3):
		digits = digits.insert(index, ",")
	return digits + " G"
