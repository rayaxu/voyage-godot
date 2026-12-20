extends "res://tests/md_battle_orders_qa.gd"
const Checkpoint=preload("res://tests/jp_interception_qa.gd")

func _run() -> void:
	Replay.isolate_helm()
	root.size = Vector2i(960, 540)
	var opening := OpeningScene.instantiate() as OpeningView
	var game := Game.new()
	game.location = "pier"
	game._ship = true
	game._enrico = true
	game._sailors = 28
	game.configure_campaign_flagship("coastal_caravel")
	game._set_ship_supply(0, "food", 100)
	game._set_ship_supply(0, "water", 100)
	_check(game.act("sail") and game.act("confirm_sail"), "fixture sails from Lisbon")
	opening.game = game
	opening.page = "play"
	root.add_child(opening)
	opening.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _layout()
	opening.md_ui.switch(true)
	opening.music.set_muted(true)
	opening.game.sailing_weather.direction=3
	opening.game.sailing_weather.strength=5

	for route in ["fire","board","pass","pivot","back","undo"]:
		var battle:=Checkpoint.make_battle()
		var view:=await _mount(opening,battle)
		if not _check(view!=null and view.is_cursor_active(),"cursor "+route):continue
		_check(view._cursor_orders.size()==7 and view._cursor_orders[view._focus_cell()].id=="move_pivot","six moves plus own ship")
		if route=="fire":
			_check(view._classic_chart(),"MD battle map enabled")
			await _capture("pursuit_open")
		if route=="undo":
			var before:=battle.save_state()
			for x in 3:await _pad(JOY_BUTTON_DPAD_LEFT)
			_check(view._preview_route().values()==[5,4,4],"left three times follows the available course")
			await _pad(JOY_BUTTON_DPAD_LEFT)
			_check(view._cursor_cell==Vector2i(10,15) and not view._deciding_plot(),"fork requires an explicit side")
			await _capture("pursuit_fork")
			await _pad(JOY_BUTTON_DPAD_UP)
			_check(view._cursor_cell==Vector2i(9,14) and view._deciding_plot(),"upper branch prompts")
			await _capture("pursuit_north")
			await _pad(JOY_BUTTON_A)
			_check(view._cursor_cell==Vector2i(10,15) and not view._deciding_plot(),"cancel undoes one leg")
			await _pad(JOY_BUTTON_DPAD_DOWN)
			_check(view._cursor_cell==Vector2i(9,15) and view._deciding_plot(),"lower branch prompts")
			await _pad(JOY_BUTTON_DPAD_RIGHT)
			await _pad(JOY_BUTTON_B)
			_check(view._cursor_cell==Vector2i(10,15) and not view._deciding_plot(),"negative hand returns to fork")
			for n in 3:
				await _pad(JOY_BUTTON_A)
				_check(view._preview_route().size()==2-n and view.is_cursor_active(),"one leg per key")
			_check(before==battle.save_state(),"undo does not expend time, ammo, RNG or an order")
			continue
		if route in ["pivot","back"]:
			await _pad(JOY_BUTTON_B)
			_check(battle.snapshot().choose_heading,"pivot mode")
			if route=="back":
				await _pad(JOY_BUTTON_A)
				_check(not battle.snapshot().choose_heading and battle.snapshot().turn==1,"cancel pivot")
			else:
				await _pad(JOY_BUTTON_DPAD_UP)
				await _pad(JOY_BUTTON_B)
				_check(battle.snapshot().follow_up and battle._station(battle._player).face==0,"turn and target")
			continue
		await _pad(JOY_BUTTON_DPAD_LEFT)
		if route=="fire":await _pad(JOY_BUTTON_DPAD_UP)
		var cell:=Vector2i(12,13 if route=="fire" else 14)
		_check(view._cursor_cell==cell,"move cursor "+route+" "+str(view._cursor_cell))
		var preview:=view._preview_route()
		_check(preview.keys()==([Vector2i(12,14),Vector2i(12,13)] if route=="fire" else [Vector2i(12,14)]),"render actual steps")
		_check(preview.values()==([5,0] if route=="fire" else [5]),"show correct arrowhead")
		if route=="fire":await _capture("pursuit_course")
		if route=="board":await _capture("pursuit_step")
		if route!="fire":await _pad(JOY_BUTTON_B)
		_check(view._deciding_plot() and battle.snapshot().turn==1,"ask first, no action committed")
		await _pad(JOY_BUTTON_B)
		var now:=opening.find_child("FleetBattle",true,false) as BattleView
		if not _check(battle.snapshot().follow_up and battle.snapshot().player.cell==cell and now.is_cursor_active(),"move to target phase "+route):continue
		if route=="pass":
			await _pad(JOY_BUTTON_A)
			_check(not battle.snapshot().follow_up and battle.snapshot().turn==2 and battle.snapshot().player.ammo==50,"stand down after movement")
			continue
		for i in (3 if route=="fire" else 1):await _pad(JOY_BUTTON_DPAD_LEFT)
		if route=="board":await _pad(JOY_BUTTON_DPAD_UP)
		var slot:=3 if route=="fire" else 1
		var id:String=route+"_"+str(slot)
		_check(now._cursor_orders.get(now._cursor_cell,{}).get("id","")==id,"selected "+id+" "+str(now._cursor_cell))
		await _capture("pursuit_"+route)
		await _pad(JOY_BUTTON_B)
		var result:=battle.snapshot()
		_check(not result.follow_up and result.turn==2,"next turn "+route)
		if route=="fire":
			_check(result.player.ammo==49 and result.enemy_fleet[slot].hull<80,"salvo")
		else:
			_check(result.enemy_fleet[slot].crew<180 and result.player.ammo==50,"boarding")
	opening.free()
	# The dummy mixer releases the last Ogg playback on its next mix
	# cycle. Keep the test tree alive briefly after closing the scene.
	if DisplayServer.get_name() != "headless":
		await create_timer(0.18).timeout
	print("INTERCEPTION PAD ",_checks," checks, failures ",_failures)
	quit(int(_failures>0))

