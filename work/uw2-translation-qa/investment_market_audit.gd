extends SceneTree

const Opening = preload("res://joao_opening.gd")
const Rates = preload("res://market_rates.gd")
var errors := 0
var thresholds := 0
var goods_checked := 0
var ports_checked := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr(label)
		errors += 1

func listed(game: Opening, id: int) -> bool:
	for good in game.market_goods():
		if int(good.id)==id and int(good.buy)>0: return true
	return false

func advance_month(game: Opening) -> void:
	var date := game.calendar_date(game._bank_elapsed_days)
	while game.calendar_date(game._bank_elapsed_days).y==date.y:
		game._advance_bank_calendar(1)

func reach(game: Opening, port: int, goal: int) -> bool:
	var current := int(game.economy.port_state(port).commerce)
	while current<goal:
		var points := mini(goal-current,166)
		var cost := points*300
		var cash := game.balance
		if not game.invest(cost).get("ok",false): return false
		var pending := game.economy.port_state(port)
		if game.balance!=cash-cost or pending.commerce!=current or pending.commerce_pending!=cost: return false
		advance_month(game)
		current += points
		var settled := game.economy.port_state(port)
		if settled.commerce!=current or settled.commerce_pending!=0: return false
	return true

func _initialize() -> void:
	for town: String in Opening.TOWN_IDS:
		var game := Opening.new()
		game.location = "market" if town=="lisbon" else town+"_room"
		game.seville_slot = 0
		game.seville_tick = 24
		game._ship = true
		game.balance = 1000000
		var port := game.current_port_id()
		var initial := game.economy.port_state(port)
		if initial.protected: continue
		var rules: Dictionary = Rates.RULES.data.ports[port]
		var tiers := {}
		for key: String in rules.offers:
			var threshold := int(rules.offers[key][0])
			if threshold<=initial.commerce: continue
			if not tiers.has(threshold): tiers[threshold] = []
			tiers[threshold].append(int(key))
		var ordered := tiers.keys()
		ordered.sort()
		if not ordered.is_empty(): ports_checked += 1
		for threshold: int in ordered:
			check(reach(game,port,threshold-1),town+" investment below threshold")
			for good: int in tiers[threshold]:
				check(not listed(game,good) and game.trade_limit(good,true)==0,town+" premature sale")
			check(reach(game,port,threshold),town+" investment to threshold")
			for good: int in tiers[threshold]:
				check(listed(game,good) and game.trade(good,true,1) and game.trade(good,false,1),"%s unlocked good %d" % [town,good])
				goods_checked += 1
			thresholds += 1
	print("Ports %d, thresholds %d, newly offered port/good pairs %d, failures %d" % [ports_checked,thresholds,goods_checked,errors])
	quit(int(errors>0 or goods_checked==0))
