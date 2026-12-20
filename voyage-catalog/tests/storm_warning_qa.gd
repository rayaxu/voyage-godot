extends SceneTree

const Game = preload("res://joao_opening.gd")
const Scene = preload("res://opening.tscn")
const OIL = Game.Outfitter.STORM_OIL
const PORT := 99


func _initialize() -> void:
	call_deferred("_run")


func sailed_from_lisbon() -> Game:
	var game := Game.new()
	for action: String in ["next", "next", "go_home", "accept", "yard", "take_ship", "back",
			"church", "recruit", "back", "pier", "sail", "confirm_sail"]:
		assert(game.act(action), action)
	return game


func nagasaki(seed_value: int) -> Game:
	var game := sailed_from_lisbon()
	game.discoveries.japan_unlocked = true
	assert(game.dock_foreign("nagasaki"))
	game.seville_tick = 16
	game.sailing_weather.seed = seed_value
	game._fleet_hull = mini(50, game._flagship_hull_max())
	return game


func depart(game: Game) -> void:
	assert(game.act("door_3"))
	assert(game.act("sail"))
	assert(game.departure_notice.contains("外海有起暴风雨的风险"))
	assert(game.act("confirm_sail"))
	assert(game.is_at_sea())


func first_warning(game: Game) -> int:
	for tick in 12:
		game.update_sailing_weather(Game.Harbors.berth(PORT))
		if game.pending_forecast == "warning": return tick
		game.pass_sea_ticks(1)
	return -1


func timing_check() -> void:
	# Same departure clock. The first crew spent midnight at sea, the
	# second slept at the inn. Compare the first warning and two impacts.
	for stayed in [false, true]:
		var g := nagasaki(777)
		g._advance_bank_calendar(1)
		if stayed:
			assert(g.act("door_4") and g.act("inn_stay", 8))
		g.sailing_weather.seed = 777
		assert(g.seville_tick == 16)
		var saved := g.sailing_weather.save_state()
		g.sailing_weather = Game.SailingWeather.new()
		assert(g.sailing_weather.restore(saved))
		g.sailing_weather.enter_port()
		depart(g)
		var events: Array[int] = []
		var damage: Array[int] = []
		for tick in 26:
			var previous := g._flagship_hull()
			var was_pending := g.sailing_weather.storm_pending
			g.update_sailing_weather(Game.Harbors.berth(PORT))
			if not was_pending and g.sailing_weather.storm_pending or previous != g._flagship_hull():
				events.append(tick)
				if previous != g._flagship_hull(): damage.append(previous-g._flagship_hull())
			var seed_before := g.sailing_weather.seed
			g.update_sailing_weather(Game.Harbors.berth(PORT))
			assert(seed_before == g.sailing_weather.seed)
			if events.size() == 3: break
			g.pass_sea_ticks(1)
		print("NAGASAKI balance=",Game.SailingWeather.storm_balance," inn=",stayed," warning and impacts ",events," damage ",damage)
		assert(events == ([1,2,3] if stayed and not Game.SailingWeather.storm_balance else [8,16,24]))
		if reference.is_empty(): reference.assign(damage)
		assert(damage==reference)
	var w := Game.SailingWeather.new()
	w.begin_day(1, 16)
	w.enter_port()
	w.begin_passage(1, 32)
	assert(w.weather_due(81))
	w.begin_passage(2, 16)
	w.period = 14
	assert(not w.weather_due(113) and w.weather_due(120))
	w.begin_day(2, 0)
	w.begin_passage(2, 16)
	assert(not w.weather_due(113))


var reference: Array[int] = []

func _run() -> void:
	assert(Game.SailingWeather.storm_balance)
	timing_check()
	Game.SailingWeather.storm_balance=false
	timing_check()
	var direct := nagasaki(777)
	var rested := nagasaki(777)
	var original_day := rested._bank_elapsed_days
	var weather_seed := rested.sailing_weather.seed
	for day in range(1, 4):
		assert(rested.act("door_4"))
		assert(rested.act("inn_stay", 8))
		weather_seed = Game._next_facility_word(weather_seed)
		assert(rested.location == "nagasaki" and rested._bank_elapsed_days == original_day + day)
		assert(rested.seville_tick == 16 and rested.sailing_weather.seed == weather_seed)
	print("NAGASAKI stayed 3 nights, calendar ", original_day, " → ", rested._bank_elapsed_days,
		", seed 777 → ", rested.sailing_weather.seed, ", wake 08:00")
	depart(direct)
	depart(rested)
	var direct_warning := first_warning(direct)
	var rested_warning := first_warning(rested)
	print("NAGASAKI forecast ticks, immediate ", direct_warning, ", after 3 nights ", rested_warning)
	assert(direct_warning != rested_warning)

	var view := Scene.instantiate()
	root.add_child(view)
	Game.SailingWeather.storm_balance=false
	view.slots.directory = "user://storm_warning_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(view.slots.directory)
	view.music.set_muted(true)
	view.md_ui.switch(true)
	view.game = nagasaki(777)
	view.page = "play"
	view._render()
	assert(view.game.act("door_3"))
	assert(view.game.act("sail"))
	view._apply_action("confirm_sail", "", 8, 0)
	assert(not view._last_departure.is_empty())
	view.sea._application_suspended = true
	var game: Game = view.game
	var starting_hull := game._flagship_hull()
	assert(game.weather_reporter().is_empty())
	var warning_tick := first_warning(game)
	assert(warning_tick == direct_warning and warning_tick >= 0)
	assert(game._flagship_hull() == starting_hull and game.sailing_weather.storm_pending)
	game.inventory.append(OIL)
	assert(view.sea._observe_sailing_weather())
	assert(view._port_popup.name == "StormWarning" and view.sea.dialogue_paused)
	assert(game._flagship_hull() == starting_hull)
	view._port_popup.find_child("CalmStorm", true, false).pressed.emit()
	assert(game.pending_forecast.is_empty() and not game.sailing_weather.storm and game.sailing_weather.oil_days > 0)
	assert(not view.sea.dialogue_paused and game._flagship_hull() == starting_hull)

	game._fleet_hull = 1
	game.sailing_weather.oil_days = 0
	game.sailing_weather.storm = true
	game.sailing_weather.last_weather_tick = -1
	assert(view.sea._observe_sailing_weather())
	assert(game.voyage_lost and game._flagship_hull() == 0)
	assert(view.find_child("VoyageRecovery", true, false) == null)
	view.find_child("ContinueFromLoss", true, false).pressed.emit()
	assert(view.find_child("VoyageRecovery", true, false) != null)
	# The synthetic Nagasaki scenario bypasses Joao's Japan story gate.
	# Recover a valid pre-departure snapshot through the same screen.
	var lisbon := sailed_from_lisbon()
	assert(lisbon.dock_lisbon())
	view._last_departure = lisbon.to_save()
	var recover := view.find_child("VoyageLoss", true, false).get_children().filter(
		func(child): return child is Button and child.text == "读取出港前存档")
	assert(recover.size() == 1)
	recover[0].pressed.emit()
	assert(not view.game.voyage_lost and view.game.current_port_id() == 0)
	print("STORM WARNING, OIL, SHIPWRECK AND RECOVERY PASSED")
	quit()
