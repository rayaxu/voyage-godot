extends "res://tests/naval_battle_cursor_qa.gd"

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
	var battle:=Battle.new(_profile())
	var view:=await _mount(opening,battle)
	var original:=battle.save_state()
	_check(view.is_cursor_active(),"initial free targeting")
	await _capture("move")
	var at:=view._project_cell(view._focus_cell(),view._view_origin,view._view_scale)
	await _pad(JOY_BUTTON_A)
	await _capture("orders")
	var again:=view._project_cell(view._focus_cell(),view._view_origin,view._view_scale)
	_check(at.distance_to(again)<1.1,"no recenter when entering orders")
	_check(root.gui_get_focus_owner().name=="MoveTab" and not view.is_cursor_active(),"orders active")
	_check(view._command_tabs.get_child_count()==6,"two columns of three")
	for group in [view._state.player_fleet,view._state.enemy_fleet]:
		for ship in group:
			var origin:=view._project_cell(ship.cell,view._view_origin,view._view_scale)
			_check(not opening.md_ui.instruments.get_rect().grow(view._view_scale*0.65).has_point(origin),"orders clear of vessel")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	if _check(root.gui_get_focus_owner().name=="OverviewTab","D-pad reaches observation"):
		await _pad(JOY_BUTTON_B)
		await _capture("overview")
		if _check(is_instance_valid(view._inspection) and view._inspection.name=="BattleOverview","observation opens"):
			var plot:=view._inspection.find_child("CloseOverview",true,false)
			if DisplayServer.get_name()!="headless":
				_check(plot.get_meta("plotted",0)==7,"every ship visible in observation")
			await _pad(JOY_BUTTON_B)
			_check(not is_instance_valid(view._inspection) and root.gui_get_focus_owner().name=="OverviewTab","confirm returns")
			await _pad(JOY_BUTTON_B)
			await _pad(JOY_BUTTON_A)
			_check(not is_instance_valid(view._inspection) and root.gui_get_focus_owner().name=="OverviewTab","cancel returns")
			await _pad(JOY_BUTTON_DPAD_RIGHT)
			await _pad(JOY_BUTTON_B)
			await _capture("wait")
			_check(is_instance_valid(view._inspection) and view._inspection.name=="BattleWaiting","wait confirmation")
			await _pad(JOY_BUTTON_A)
			_check(battle.save_state()==original,"inspection and wait cancellation never advance time")
			await _pad(JOY_BUTTON_DPAD_UP)
			await _pad(JOY_BUTTON_DPAD_UP)
			await _pad(JOY_BUTTON_B)
			await _capture("attacks")
			await _pad(JOY_BUTTON_A)
			view._open_command_page(view.CommandPage.INFORMATION)
			await _layout()
			_check(is_instance_valid(view._inspection) and root.gui_get_focus_owner().name=="OwnFleetTab","inspect own fleet")
			await _pad(JOY_BUTTON_RIGHT_SHOULDER)
			await _capture("enemy_info")
			_check(root.gui_get_focus_owner().name=="EnemyFleetTab" and view._inspection_rows.get_child(0).get_child_count()==(view._state.enemy_fleet.size()+1)*view.INFO_COLUMNS.size(),"RB displays enemy table before confirm")
			await _pad(JOY_BUTTON_LEFT_SHOULDER)
			_check(root.gui_get_focus_owner().name=="OwnFleetTab" and view._inspection_rows.get_child(0).get_child_count()==(view._state.player_fleet.size()+1)*view.INFO_COLUMNS.size(),"LB displays own table before confirm")
			await _pad(JOY_BUTTON_A)
			_check(battle.save_state()==original,"fleet pages never consume a turn")
	for x in [14,15]:
		for i in 6:
			var start:=Vector2i(x,14)
			var cell:=Battle.Tactics.step(start,i)
			var hull:={"cell":[x,14],"name":"长风号","crew":82,"guns":8,"ammo":14}
			var other:={"cell":[cell.x,cell.y],"name":"敌方旗舰","crew":29,"guns":4}
			battle=Battle.new({"mode":"fleet","player":hull,"enemy":other})
			view=await _mount(opening,battle)
			var orig_crew:int=battle.snapshot().enemy.crew
			var point:=view._map.get_global_transform_with_canvas()*view._project_cell(cell,view._view_origin,view._view_scale)
			var motion:=InputEventMouseMotion.new()
			motion.position=point
			motion.global_position=point
			root.push_input(motion,true)
			await _layout()
			if x==14 and i==1:await _capture("board")
			_check(view._cursor_cell==cell and view._cursor_orders.get(cell,{}).get("id","")=="board_0" and "接舷" in view._cursor_status.text,"boarding beats fire "+str([x,i]))
			await _pad(JOY_BUTTON_B)
			_check(battle.snapshot().enemy.crew<orig_crew,"boarding resolved "+str([x,i]))
	opening.free()
	# The dummy mixer releases the last Ogg playback on its next mix
	# cycle. Keep the test tree alive briefly after closing the scene.
	if DisplayServer.get_name() != "headless":
		await create_timer(0.18).timeout
	print("MD NAVAL ",_checks," checks, failures ",_failures)
	quit(int(_failures>0))

func _capture(id:String)->void:
	await _layout()
	if DisplayServer.get_name()=="headless" or OS.get_cmdline_user_args().is_empty():return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(id+".png"))

func _profile() -> Dictionary:
	return {
		"mode": "fleet", "duel_variant": "generic", "duel_seed": 903,
		"sunset_enabled": true, "start_clock": 31,
		"player": {"cell": [6, 3], "type": "coastal_caravel", "name": "赫尔墨斯二号",
			"commander": "约翰·法雷尔", "hull": 32, "hull_max": 36, "crew": 20, "guns": 8, "ammo": 24},
		"player_escorts": [{"cell": [4, 3], "type": "nao", "name": "圣加布里埃尔号", "commander": "罗科",
			"hull": 54, "hull_max": 60, "crew": 32, "guns": 12, "ammo": 10}],
		"enemy": {"cell": [7, 8], "type": "md_ship_10", "name": "葡萄牙旗舰",
			"commander": "拉斐尔·塞拉诺", "hull": 60, "hull_max": 66, "crew": 80, "guns": 16, "ammo": 30},
		"enemy_escorts": [
			{"cell": [3, 8], "type": "brigantine", "name": "海燕号", "commander": "菲利佩"},
			{"cell": [6, 9], "type": "barcha", "name": "南风号", "commander": "迪奥戈"},
			{"cell": [8, 10], "type": "caravela_latina", "name": "晨星号", "commander": "曼努埃尔"},
			{"cell": [4, 11], "type": "md_ship_06", "name": "信使号", "commander": "安东尼奥"},
		],
	}

