extends "res://tests/merchant_raids_qa.gd"

func check_expeditions() -> void:
	var g = voyage()
	var b = g.merchant_board
	var living = b.World.Living
	var state: Dictionary = living.book(b)
	g.diplomacy._change_relation(0, 1, 9 - g.diplomacy.relation(0, 1))
	b.World.Wars.sync(g, g._bank_elapsed_days, {"0:1": 0})
	g._advance_bank_calendar(30)
	var target: Dictionary = {}
	for row in traffic.movements(g):
		if row.id.begins_with("merchant/living/expedition/"):
			target = row
			break
	assert(not target.is_empty(), "both countries launch contactable expeditions")
	var id: String = target.id.trim_prefix("merchant/")
	var expedition: Dictionary = state.fleets[id]
	assert(expedition.ships >= 8)
	var due: int = expedition.due
	var war: Dictionary = b.state.world.wars.get("0:1", {})
	assert(not war.is_empty())
	var other = resume(g)
	other._advance_bank_calendar(due - int(b.state.day))
	assert(living.pressure(other.merchant_board, war, int(expedition.nation)) > 0, "on-time arrival reinforces the war")
	expedition.ships = 20
	assert(g.contact_fleet(target.id, target.position), "larger fleet uses normal encounter entry")
	var snapshot: Dictionary = g.fleet_battle.snapshot()
	assert(snapshot.enemy_fleet.size() == 20 and snapshot.battlefield.reserve_enemy == 5)
	g = resume(g)
	assert(g.fleet_battle.snapshot().enemy_fleet.size() == 20)
	assert(g.act("end_round") and g.act("end_round"))
	assert(not g.fleet_battle.snapshot().enemy_fleet[19].reserve)
	var won: Dictionary = encode(g)
	won.fleet_battle.enemy.hull = 0
	for ship in won.fleet_battle.enemy_escorts: ship.hull = 0
	won.fleet_battle.result = "win"
	won.fleet_battle.resolution = "fleet_defeated"
	g = Game.new()
	assert(g.restore(won) and g.act("fleet_finish"))
	assert(g.merchant_board.state.engagement.is_empty() and g.fleet_battle == null)
	assert(not g.act("fleet_finish"))
	print("EXPEDITION_ARRIVAL_LARGE_BATTLE_RESTORE_OK")

func check_pirates_and_rescue() -> void:
	var g = voyage()
	var b = g.merchant_board
	var living = b.World.Living
	var f: Dictionary = b.state.fleets.values().filter(func(row): return row.has("zone") and living.Tracks.data.has(living._track(row)) and row.freight.units > 24)[0]
	var state: Dictionary = living.book(b)
	var zone := str(int(f.zone))
	state.bases[zone] = {"source": f.source, "to": f.to, "strength": 5, "blocked": 0}
	var original: int = f.freight.units
	living._launch(b, g, "pirate", zone, 6, int(f.zone), f, 5, 8)
	# The attack can occur after a save. In that case JSON has decoded the zone as a float.
	var reloaded=resume(g)
	var saved_board=reloaded.merchant_board
	var raider: Dictionary=living.book(saved_board).fleets.values()[0]
	living._pirate_raid(saved_board,reloaded,raider)
	var reopened=resume(reloaded)
	var beacon:Dictionary=find_target(reopened,"living/rescue/")
	assert(beacon.id.begins_with("merchant/living/rescue/"+zone+"/"))
	var pirate: Dictionary = state.fleets.values()[0]
	living._pirate_raid(b, g, pirate)
	assert(f.freight.units < original and state.bases[zone].strength == 6)
	var key: String = g.market_rates.bulletin_key(int(f.to), 13)
	assert(g.market_rates.bulletins[key].shift > 0, "regional crisis creates a market premium")
	var rescue: Dictionary = find_target(g, "living/rescue/")
	assert(not rescue.is_empty() and rescue.rescue)
	var fame: int = g.economy.trade_fame
	assert(not living.rescue(g, rescue.id, rescue.position + Vector2(18,0)), "rescue requires proximity")
	assert(living.rescue(g, rescue.id, rescue.position))
	assert(g.economy.trade_fame == fame + 30)
	assert(not living.rescue(g, rescue.id, rescue.position), "rescue only pays once")
	g = resume(g)
	assert(not living.rescue(g, rescue.id, rescue.position))
	print("PIRATE_RAID_CRISIS_RESCUE_RESTORE_OK")

func check_growth_and_reprisal() -> void:
	var g = voyage()
	var b = g.merchant_board
	var living = b.World.Living
	var f: Dictionary = b.state.fleets.values().filter(func(row): return row.has("zone") and living.Tracks.data.has(living._track(row)))[0]
	var normal: Dictionary = Raids.strength(g, f)
	f.trips = 30
	f.profit = 9000
	var grown: Dictionary = Raids.strength(g, f)
	assert(grown.traders >= 10 and grown.guards > normal.guards)
	b.state.incidents[f.id] = {"heat": 2, "until": int(b.state.day) + 90}
	living.reprisal(g, f)
	living.reprisal(g, f)
	assert(living.book(b).fleets.size() == 1)
	assert(find_target(g, "living/reprisal/").is_empty(), "fleet must depart first")
	g._advance_bank_calendar(2)
	assert(not find_target(g, "living/reprisal/").is_empty(), "reprisal sails separately from cargo convoy")
	var legacy: Dictionary = encode(g)
	legacy.merchant_board.world.erase("living")
	var old = Game.new()
	assert(old.restore(legacy) and living.book(old.merchant_board).fleets.is_empty())
	print("ESCORT_GROWTH_REPRISAL_LEGACY_OK")

func check_independent_service_and_rebuilding() -> void:
	var g = voyage()
	var b = g.merchant_board
	var growth = b.World.Growth
	var f: Dictionary = b.state.fleets.values().filter(func(row): return row.has("zone") and row.get("due", 1000) < 25)[0]
	var captain: Dictionary = b.registry[f.captain]
	var original: int = captain.navigation
	growth.records(b).service[captain.id] = 44
	f.trips = 30
	f.profit = 9000
	var full_strength: int = Raids.strength(g, f).traders
	growth.record_loss(b, f.id, growth.EXPANSION_LIMIT)
	assert(Raids.strength(g, f).traders < full_strength, "rebuilding ties up convoy capacity")
	var due: int = f.due
	g._advance_bank_calendar(due - int(b.state.day))
	assert(growth.navigation(b, captain) == original + 1 and captain.navigation == original)
	assert(growth.rebuilding(b, f.id) < growth.EXPANSION_LIMIT)
	assert(Raids.strength(g, f).traders == full_strength, "completed freight run restores operating strength")
	var loaded = resume(g)
	assert(growth.records(loaded.merchant_board) == growth.records(b))
	var old: Dictionary = encode(g)
	old.merchant_board.world.erase("growth")
	var legacy = Game.new()
	assert(legacy.restore(old) and growth.records(legacy.merchant_board).service.is_empty())
	print("NPC_VOYAGE_EXPERIENCE_AND_COMPANY_RECOVERY_OK")

func check_merchant_archive_shape() -> void:
	var inactive: Dictionary = encode(Game.new()).merchant_board
	assert(not inactive.world.has("living") and not inactive.world.has("growth"))
	var g = voyage()
	var board = g.merchant_board
	var quoted: Dictionary = encode(g)
	var prior: Dictionary = quoted.merchant_board.duplicate(true)
	assert(not prior.world.has("living") and not prior.world.has("growth"))
	var raw = Game.new()
	assert(raw.restore(quoted) and encode(raw).merchant_board == prior)
	var shape: Dictionary = quoted.duplicate(true)
	shape.merchant_board.world.living = board.World.Living.initial()
	shape.merchant_board.world.growth = board.World.Growth.initial()
	assert(raw.restore(shape) and encode(raw).merchant_board == shape.merchant_board)
	assert(raw.restore(quoted))
	var officer: String = raw.merchant_board.registry.keys()[0]
	raw.merchant_board.World.Growth.records(raw.merchant_board).service[officer] = 3
	var entered: Dictionary = encode(raw)
	assert(not entered.merchant_board.world.has("living") and entered.merchant_board.world.growth.service[officer] == 3)
	var again = Game.new()
	assert(again.restore(entered) and encode(again).merchant_board == entered.merchant_board)
	print("MERCHANT_ARCHIVE_EXACT_FIELDS_OK")

func run() -> void:
	check_expeditions()
	check_pirates_and_rescue()
	check_growth_and_reprisal()
	check_independent_service_and_rebuilding()
	check_merchant_archive_shape()
	print("LIVING_SEA_OK")
	quit()
