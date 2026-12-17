extends SceneTree

const Game = preload("res://joao_opening.gd")
const Events = preload("res://merchant_voyage_events.gd")

func _initialize() -> void:
	call_deferred("_run")

func _game() -> Game:
	var game := Game.new()
	game.location = "square"
	game.seville_tick = 18
	game._forced_entry_cost_ticks = 1
	game._commissioned = true
	game._ship = true
	game._enrico = true
	game._tavern_gift = true
	game._visited_mother = true
	game._sailors = 20
	game._water_tenths = 100
	game._food_tenths = 100
	game.balance = 250000
	assert(game.act("guild"))
	assert(game.company_action("register"))
	game.discoveries.japan_unlocked = true
	game.discoveries.changan_locked = false
	return game

func _at(game:Game,port:int) -> void:
	if port==0:
		game.location = "market"
		game._active_visit = {}
		return
	var town := str(Game.TOWN_IDS.find_key(port))
	if town != "<null>":
		game.location = town
		return
	game.location = "regional_pier"
	game.regional_id = port

func _start(game:Game,row:Dictionary) -> void:
	_at(game,int(row.at))
	var v:Dictionary = game.merchant_board.state.world.voyage
	v.pending = {"id":row.id,"day":game._bank_elapsed_days,"lead":""}

func _run() -> void:
	var base := _game()
	var old: Dictionary = JSON.parse_string(JSON.stringify(base.to_save()))
	old.merchant_board.world.erase("voyage")
	old.market_rates.erase("bulletins")
	assert(Game.new().restore(old), "pre-event save migration")
	var game := _game()
	_at(game,0)
	game._active_visit = {}
	game.cargo["42"] = 12
	var normal := game.trade_quote(42,false,6)
	assert(normal.units == 6, "baseline sale")
	var before := game.market_rates.base_percent(0,42)
	Events.publish(game,0,42,25,20,"测试需求")
	Events.publish(game,1,15,-20,20,"测试供过于求")
	var raised := game.trade_quote(42,false,6)
	assert(raised.total > normal.total, "live sale premium")
	assert(game.market_rates.percent(1,15) < game.market_rates.base_percent(1,15), "decrease")
	var roundtrip: Dictionary = JSON.parse_string(JSON.stringify(game.to_save()))
	var restored := Game.new()
	assert(restored.restore(roundtrip), "load with rates")
	assert(restored.trade_quote(42,false,6).total == raised.total, "quote unchanged after loading")
	var paid := restored.settle_trade(42,false,6)
	assert(paid.paid == raised.total and restored.merchant_stock(42)==6, "actual sale settles live quote")
	assert(game.market_rates.base_percent(0,42)==before, "temporary premium independent")
	restored._advance_bank_calendar(20)
	assert(restored.market_rates.bulletins.is_empty(), "live expiry")
	print("MARKET normal ",normal.total," → ",raised.total," paid ",paid.paid)
	var launched := _game()
	_at(launched,0)
	Events.market_fill(launched,0,15,true)
	Events.remember(launched,"eastern")
	launched._advance_bank_calendar(12)
	launched._sea_days = 9
	launched._departed = true
	launched.location = "sea"
	launched.merchant_realm.depart(1)
	assert(launched.dock_lisbon(), "normal Lisbon arrival")
	_at(launched,0)
	assert(launched.merchant_board.state.world.voyage.pending.id == "E02", "actual arrival trigger")
	assert(not launched.market_rates.bulletins.is_empty(), "actual market arrival trigger")
	assert(not Events.choose(launched,"E02",0,false).is_empty())
	var order: Dictionary = launched.merchant_board.state.world.voyage.orders["0/42"]
	var until := int(order.end)
	launched.cargo["42"] = 4
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(launched.to_save()))
	var loaded := Game.new()
	assert(loaded.restore(snapshot), "pending letter and shared order survive save")
	assert(loaded.merchant_board.state.world.voyage.orders["0/42"].left == 24)
	assert(not Events.deliver_order(loaded,0,42).is_empty())
	assert(loaded.merchant_stock(42) == 0)
	assert(loaded.merchant_board.state.world.voyage.orders["0/42"].left == 20)
	assert(int(loaded.merchant_board.state.world.voyage.orders["0/42"].end) == until)
	assert(Events.deliver_order(loaded,0,42).is_empty(), "can't pay for same cargo twice")
	var paths := 0
	for row in Events.SCRIPT.data:
		for first in 3:
			var tries := 3 if first < 2 and not row.follow.is_empty() else 1
			for second in tries:
				game = _game()
				_start(game,row)
				var text := Events.choose(game,row.id,first,false)
				assert(not text.is_empty(),"%s %d first choice" % [row.id,first])
				assert(Events.choose(game,row.id,first,false).is_empty(),"%s duplicate choice" % row.id)
				if tries==3:
					var letter:Dictionary = game.merchant_board.state.world.voyage.letters[0]
					assert(int(letter.due)>=12 and int(letter.due)<=30)
					assert(Events.choose(game,row.id,second,true).is_empty(),"early reply")
					game._advance_bank_calendar(int(letter.due))
					_at(game,0)
					Events.announce_letters(game)
					assert(letter.announced, "%s notice" % row.id)
					assert(not Events.choose(game,row.id,second,true).is_empty(),"%s %d reply" % [row.id,second])
					assert(Events.choose(game,row.id,second,true).is_empty(),"%s duplicate reply" % row.id)
				paths+=1
	var scene := preload("res://opening.tscn").instantiate()
	root.add_child(scene)
	scene.game = loaded
	preload("res://merchant_realm_view.gd").show_voyage_events(scene)
	assert(scene.find_child("MerchantVoyageEvents",true,false) != null, "actual scene UI")
	print("EVENT_SEQUENCE_PASS ",paths)
	assert(paths==80)
	quit()
