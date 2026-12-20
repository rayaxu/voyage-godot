extends "res://tests/merchant_raids_qa.gd"

func _view(game) -> Control:
	var view := View.new()
	view.game = game
	view.page = "play"
	root.add_child(view)
	await process_frame
	view.sea.set_physics_process(false)
	view.sea._anchor_seconds = 0.0
	view.sea.dialogue_paused = false
	view.sea.set_regular_fleet_day(game._sea_days, true)
	return view

func _sea_fleet(g) -> Dictionary:
	var living = g.merchant_board.World.Living
	return g.merchant_board.state.fleets.values().filter(func(row):
		return row.has("zone") and living.Tracks.data.has(living._track(row)))[0]

func _check_rescue() -> void:
	var g = voyage()
	var b = g.merchant_board
	var living = b.World.Living
	var f := _sea_fleet(g)
	living._launch(b, g, "rescue", str(int(f.zone)), 0, int(f.zone), f, 0, 6)
	var target: Dictionary = find_target(g, "living/rescue/")
	var view := await _view(g)
	var sea = view.sea
	sea._ship = target.position + Vector2(3, 0)
	view._open_sea_commands("fleets", target.id)
	await process_frame
	assert(view._sea_commands_panel.classic and view.find_child("RescueFleet", true, false) == null)
	view._close_sea_commands()
	await process_frame
	sea._ship = target.position
	view._open_sea_commands("signal", target.id)
	await process_frame
	var button := view.find_child("RescueFleet", true, false) as Button
	assert(button != null and button.text == "派艇救援")
	button.pressed.emit()
	await process_frame
	assert(g.fleet_battle == null and g.economy.trade_fame == 180)
	assert(not sea.merchant_targets().any(func(row): return row.id == target.id))
	assert(not find_target(resume(g), "living/rescue/").has("id"))
	view.queue_free()
	await process_frame
	print("MD_SIGNAL_RESCUE_DISTANCE_AND_RESTORE_OK")

func _check_battle() -> void:
	var g = voyage()
	var b = g.merchant_board
	g.diplomacy._change_relation(0, 1, 9 - g.diplomacy.relation(0, 1))
	b.World.Wars.sync(g, g._bank_elapsed_days, {"0:1": 0})
	g._advance_bank_calendar(30)
	var target: Dictionary = find_target(g, "living/expedition/")
	var view := await _view(g)
	view.sea._ship = target.position
	view._open_sea_commands("attack", target.id)
	await process_frame
	var button := view.find_child("AttackFleet", true, false) as Button
	assert(button != null and button.text == "确认接战")
	button.pressed.emit()
	await process_frame
	assert(g.fleet_battle != null and view.find_child("FleetBattle", true, false) != null)
	assert(resume(g).fleet_battle.snapshot() == g.fleet_battle.snapshot())
	view.queue_free()
	await process_frame
	print("MD_ATTACK_EXPEDITION_PANEL_AND_RESTORE_OK")

func _check_reprisals() -> void:
	var g = voyage()
	var b = g.merchant_board
	var f := _sea_fleet(g)
	b.state.incidents[f.id] = {"heat": 2, "until": int(b.state.day) + 90}
	b.World.Living.reprisal(g, f)
	g._advance_bank_calendar(2)
	var target: Dictionary = find_target(g, "living/reprisal/")
	var view := await _view(g)
	var sea = view.sea
	sea._ship = target.position + Vector2(4, 0)
	assert(not sea._check_reprisal())
	assert(not sea._check_reprisal(0.01))
	sea._ship = target.position
	assert(sea._check_reprisal() and g.fleet_battle != null)
	assert(g.merchant_board.state.engagement.id == str(target.id).trim_prefix("merchant/"))
	view.queue_free()
	await process_frame
	print("AUTO_REPRISAL_DISTANCE_OK")

func run() -> void:
	await _check_rescue()
	await _check_battle()
	await _check_reprisals()
	print("LIVING_SEA_VIEW_OK")
	quit()
