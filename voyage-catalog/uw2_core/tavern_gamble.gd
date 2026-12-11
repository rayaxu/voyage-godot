class_name UW2TavernGamble
extends RefCounted

const State := preload("res://uw2_core/world_state.gd")
const Catalog := preload("res://uw2_core/catalog.gd")

const TAVERN_SLOT := 1
const BLACKJACK := "blackjack"
const POKER := "poker"
const DICE := "dice"
const GAMES := [BLACKJACK, POKER, DICE]


static func start(state: State, game: String, stake: int) -> Dictionary:
	if not state.at_facility(state.port_id, TAVERN_SLOT):
		return _error("tavern_required")
	if state.gamble.get("phase") == "player":
		return _error("round_active")
	if game not in GAMES or stake <= 0:
		return _error("invalid_bet")
	if stake > state.cash:
		return _error("funds")
	var round_data := {
		"visit_id": state.facility_visit.visit_id, "game": game, "phase": "player",
		"stake": stake, "player": [], "dealer": [], "deck": [], "discarded": [],
		"outcome": "", "gross_payout": 0, "payout": 0,
	}
	if game != DICE:
		round_data.deck = _shuffle(state)
		for index in (2 if game == BLACKJACK else 5):
			round_data.player.append(round_data.deck.pop_back())
			round_data.dealer.append(round_data.deck.pop_back())
	state.cash -= stake
	state.gamble = round_data
	if game == BLACKJACK:
		var player_natural := blackjack_total(round_data.player) == 21
		var dealer_natural := blackjack_total(round_data.dealer) == 21
		if player_natural or dealer_natural:
			var outcome := "push" if player_natural == dealer_natural else ("natural" if player_natural else "loss")
			return _settle(state, outcome)
	return snapshot(state)


static func _shuffle(state: State) -> Array:
	var deck := range(52)
	for index in range(deck.size() - 1, 0, -1):
		var random := state.draw("tavern", index + 1)
		var card: int = deck[index]
		deck[index] = deck[random]
		deck[random] = card
	return deck


static func blackjack_total(cards: Array) -> int:
	var score := 0
	var aces := 0
	for card: int in cards:
		var rank := card % 13 + 1
		if rank == 1:
			aces += 1
		score += mini(rank, 10)
	return score + 10 if aces > 0 and score <= 11 else score


static func hit(state: State) -> Dictionary:
	if not _can_play(state, BLACKJACK):
		return _error("no_blackjack_turn")
	state.gamble.player.append(state.gamble.deck.pop_back())
	var score := blackjack_total(state.gamble.player)
	if score > 21:
		return _settle(state, "bust")
	if score == 21:
		return stand(state)
	return snapshot(state)


static func stand(state: State) -> Dictionary:
	if not _can_play(state, BLACKJACK):
		return _error("no_blackjack_turn")
	var dealer: Array = state.gamble.dealer
	var score := blackjack_total(dealer)
	while score < 17:
		dealer.append(state.gamble.deck.pop_back())
		score = blackjack_total(dealer)
	var player := blackjack_total(state.gamble.player)
	if score > 21:
		return _settle(state, "win")
	return _settle(state, _compare(player, score))


## Five-card draw. Discard up to three distinct zero-based hand indices.
static func draw_poker(state: State, discard: Array = []) -> Dictionary:
	if not _can_play(state, POKER):
		return _error("no_poker_turn")
	if discard.size() > 3 or not Catalog.integer_row(discard, discard.size(), 0, 4):
		return _error("invalid_discard")
	var indices: Array[int] = []
	for index: int in discard:
		if index in indices:
			return _error("invalid_discard")
		indices.append(index)
	indices.sort()
	_replace_cards(state.gamble, state.gamble.player, indices)
	var dealer: Array = state.gamble.dealer
	_replace_cards(state.gamble, dealer, _dealer_discard(dealer))
	return _settle(state, _compare_hands(poker_score(state.gamble.player), poker_score(dealer)))


static func _replace_cards(round_data: Dictionary, hand: Array, indices: Array) -> void:
	for index: int in indices:
		round_data.discarded.append(hand[index])
		hand[index] = round_data.deck.pop_back()


static func _card_rank(card: int) -> int:
	var rank := card % 13 + 1
	return 14 if rank == 1 else rank


static func _rank_counts(hand: Array) -> Dictionary:
	var counts := {}
	for card: int in hand:
		var rank := _card_rank(card)
		counts[rank] = int(counts.get(rank, 0)) + 1
	return counts


@warning_ignore("integer_division")
static func poker_score(hand: Array) -> Array:
	if not Catalog.integer_row(hand, 5, 0, 51):
		return []
	var counts := _rank_counts(hand)
	var ranks := counts.keys()
	ranks.sort()
	ranks.reverse()
	var flush := true
	var suit := int(hand[0]) / 13
	for card: int in hand:
		flush = flush and card / 13 == suit
	var straight := 0
	if ranks.size() == 5:
		if ranks[0] - ranks[4] == 4:
			straight = ranks[0]
		elif ranks == [14, 5, 4, 3, 2]:
			straight = 5
	if flush and straight > 0:
		return [8, straight]
	var groups := ranks.duplicate()
	groups.sort_custom(func(first: int, second: int) -> bool:
		return first > second if counts[first] == counts[second] else counts[first] > counts[second]
	)
	var top: int = counts[groups[0]]
	var next: int = counts.get(groups[1] if groups.size() > 1 else 0, 0)
	if top == 4:
		return [7] + groups
	if top == 3 and next == 2:
		return [6] + groups
	if flush:
		return [5] + ranks
	if straight > 0:
		return [4, straight]
	if top == 3:
		return [3] + groups
	if top == 2:
		return [2 if next == 2 else 1] + groups
	return [0] + ranks


static func _dealer_discard(hand: Array) -> Array[int]:
	var indices: Array[int] = []
	if poker_score(hand)[0] >= 4:
		return indices
	var counts := _rank_counts(hand)
	if counts.size() < 5:
		for index in hand.size():
			if counts[_card_rank(hand[index])] == 1:
				indices.append(index)
	else:
		var order: Array[int] = [0, 1, 2, 3, 4]
		order.sort_custom(func(first: int, second: int) -> bool: return _card_rank(hand[first]) < _card_rank(hand[second]))
		indices.assign(order.slice(0, 3))
		indices.sort()
	return indices


static func _compare_hands(player: Array, dealer: Array) -> String:
	for index in mini(player.size(), dealer.size()):
		if player[index] != dealer[index]:
			return _compare(player[index], dealer[index])
	return "push"


static func roll_dice(state: State) -> Dictionary:
	if not _can_play(state, DICE):
		return _error("no_dice_turn")
	var player := [1 + state.draw("tavern", 6), 1 + state.draw("tavern", 6)]
	var dealer := [1 + state.draw("tavern", 6), 1 + state.draw("tavern", 6)]
	state.gamble.player = player
	state.gamble.dealer = dealer
	return _settle(state, _compare(player[0] + player[1], dealer[0] + dealer[1]))


static func forfeit(state: State) -> Dictionary:
	if not _can_play(state, str(state.gamble.get("game", ""))):
		return _error("no_active_round")
	return _settle(state, "forfeit")


static func _can_play(state: State, game: String) -> bool:
	return state.at_facility(state.port_id, TAVERN_SLOT) and state.gamble.get("phase") == "player" \
		and state.gamble.get("game") == game and state.gamble.visit_id == state.facility_visit.visit_id


static func _compare(player: int, dealer: int) -> String:
	if player == dealer:
		return "push"
	return "win" if player > dealer else "loss"


@warning_ignore("integer_division")
static func _settle(state: State, outcome: String) -> Dictionary:
	var round_data := state.gamble
	var stake: int = round_data.stake
	var gross := 0
	match outcome:
		"win":
			gross = stake * 2
		"natural":
			gross = stake + stake * 3 / 2
		"push":
			gross = stake
	round_data.phase = "settled"
	round_data.outcome = outcome
	round_data.gross_payout = gross
	round_data.payout = state.credit_cash(gross)
	return snapshot(state)


static func snapshot(state: State) -> Dictionary:
	var round_data := state.gamble
	if round_data.is_empty():
		return _error("no_round")
	var pending: bool = round_data.phase == "player"
	var dealer: Array = round_data.dealer.duplicate()
	var actions: Array = []
	match round_data.game:
		BLACKJACK:
			if pending:
				dealer = dealer.slice(0, 1)
				actions = ["hit", "stand", "forfeit"]
		POKER:
			if pending:
				dealer = []
				actions = ["draw_poker", "forfeit"]
		DICE:
			if pending:
				actions = ["roll_dice", "forfeit"]
	return {"ok": true, "game": round_data.game, "phase": round_data.phase, "stake": round_data.stake,
		"payout": round_data.payout, "gross_payout": round_data.gross_payout,
		"net": int(round_data.payout) - int(round_data.stake), "outcome": round_data.outcome,
		"player": round_data.player.duplicate(), "dealer": dealer, "actions": actions}


static func _error(code: String) -> Dictionary:
	return {"ok": false, "code": code}
