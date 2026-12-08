extends SceneTree

const Game = preload("res://joao_opening.gd")
const MarketRates = preload("res://market_rates.gd")
const GOOD := 33
const FILLER := 0
const SHIP_SPACE := [20, 25]
const STOCK := 45

var failures := 0


func _initialize() -> void:
	var fixture_dir: String = get_script().resource_path.get_base_dir().path_join("ali-native-rates-a")
	var fleet := load_fixture(fixture_dir.path_join("ending-checkpoint/joao-manual-0.json"))
	var game := load_fixture(fixture_dir.path_join("wealth-checkpoint/joao-manual-0.json"))
	if failures or not check(not fleet.fleet_prizes.is_empty(), "Fixture supplies a second vessel"):
		quit(1)
		return
	game.fleet_prizes.assign([fleet.fleet_prizes[0].duplicate(true)])
	game.fleet_prizes[0].staff = 5
	game.location = "istanbul_room"
	game.seville_slot = 0
	game.seville_tick = 24
	game.market_rates = MarketRates.new()
	game.market_rates.rng_state = 12345
	game.balance = 100000
	for ship in SHIP_SPACE.size():
		var manifest := game.ship_manifest(ship)
		manifest.clear()
		manifest[str(FILLER)] = game.ship_hold_space(ship) - SHIP_SPACE[ship]
	check(game.cargo_ships() == [0, 1] and game.merchant_space(GOOD) == STOCK
		and game.market_price(GOOD, true) > 0, "Synthetic two-vessel trading inventory is usable")
	game = cold_read(game, "Read the synthetic two-vessel fixture")
	if not failures:
		test_buy(game)
		test_sell(game)
	print("Cross-vessel trade: ", failures, " failures")
	quit(int(failures > 0))


func check(ok: bool, label: String) -> bool:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1
	return ok


func load_fixture(path: String) -> Game:
	var game := Game.new()
	var entry: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(entry is Dictionary and game.restore(entry.game), "Load fixture " + path.get_file())
	return game


func state(game: Game) -> String:
	return JSON.stringify(game.to_save(), "", true, true)


func cold_read(game: Game, label: String) -> Game:
	var before := state(game)
	var path := "user://trade-atomicity-fixture.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not check(file != null, "Open isolated trade save for writing"):
		return game
	file.store_string(before)
	file.close()
	var record: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var reopened := Game.new()
	var loaded := reopened.restore(record)
	var restored: Dictionary = JSON.parse_string(state(reopened))
	if not check(loaded and restored == record, label):
		if loaded:
			for key: String in record:
				if record[key] != restored.get(key):
					print("Reload difference: ", key)
		else:
			print("Restore rejected the synthetic save")
	return reopened


func rejects_atomically(game: Game, buying: bool, request: int, feasible: int, label: String) -> Dictionary:
	var before := state(game)
	var quote := game.trade_quote(GOOD, buying, request)
	check(quote.units == feasible and state(game) == before,
		"%s quote shows %d/%d feasible without changing the save" % [label, quote.units, request])
	check(not game.trade(GOOD, buying, request) and state(game) == before,
		label + " refusal preserves balance, both manifests, supplies and market rates")
	return quote


func test_buy(game: Game) -> void:
	var plan := game.trade_quote(GOOD, true, STOCK)
	if not check(plan.units == STOCK and plan.lots.size() == 2
		and plan.lots[0].units == SHIP_SPACE[0] and plan.lots[1].units == SHIP_SPACE[1],
		"Full buy quote splits 20/25 across the two vessels"):
		return
	var initial_price_state := game.market_rates.save_state()
	game.balance = int(plan.total) - 1
	var partial := rejects_atomically(game, true, STOCK, STOCK - 1, "Short by one coin")
	check(partial.lots.size() == 2 and partial.lots[0].units == SHIP_SPACE[0],
		"Short cash accepts a full first lot and quotes only part of the second")
	game = cold_read(game, "Cold read after refusing the cash-short buy")
	rejects_atomically(game, true, STOCK, STOCK - 1, "Cash-short buy after cold read")

	game.balance = 100000
	rejects_atomically(game, true, STOCK + 1, STOCK, "Buy exceeds combined free space")
	plan = game.trade_quote(GOOD, true, STOCK)
	check(game.trade(GOOD, true, STOCK) and game.balance == plan.cash_after
		and game.ship_manifest(0).get(str(GOOD)) == SHIP_SPACE[0]
		and game.ship_manifest(1).get(str(GOOD)) == SHIP_SPACE[1]
		and game.market_rates.save_state() != initial_price_state,
		"Exact cross-vessel buy debits once, fills both holds and changes market rates")
	game = cold_read(game, "Cold read after one successful buy")
	rejects_atomically(game, true, STOCK, 0, "Repeat a successful buy with both holds full")
	check(game.merchant_stock(GOOD) == STOCK, "Failed repeat did not add a second batch")


func test_sell(game: Game) -> void:
	for ship in SHIP_SPACE.size():
		var manifest := game.ship_manifest(ship)
		manifest.clear()
		manifest[str(GOOD)] = SHIP_SPACE[ship]
	var refusal := rejects_atomically(game, false, STOCK + 1, STOCK, "Sell exceeds combined cargo stock")
	check(refusal.lots.size() == 2, "Short stock quote covers the manifests on both ships")
	game = cold_read(game, "Cold read after refusing the stock-short sale")
	rejects_atomically(game, false, STOCK + 1, STOCK, "Stock-short sale after cold read")

	var initial_price_state := game.market_rates.save_state()
	var plan := game.trade_quote(GOOD, false, STOCK)
	check(game.trade(GOOD, false, STOCK) and game.balance == plan.cash_after
		and game.merchant_stock(GOOD) == 0 and game.ship_manifest(0).is_empty()
		and game.ship_manifest(1).is_empty() and game.market_rates.save_state() != initial_price_state,
		"Exact cross-vessel sale credits once, empties both holds and changes market rates")
	game = cold_read(game, "Cold read after one successful sale")
	rejects_atomically(game, false, STOCK, 0, "Repeat a successful sale with no cargo left")
