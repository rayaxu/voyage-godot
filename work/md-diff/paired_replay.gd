extends "capture_godot_mirror.gd"
## One request, one state sample. The JP driver waits for this sample before advancing.
var held := -1
var current_sequence := 0


func _run() -> void:
	output = OS.get_cmdline_user_args()[0]
	preload("res://tests/replay_input.gd").isolate_helm()
	seed(903)
	viewport = SubViewport.new()
	viewport.size = PC
	viewport.gui_embed_subwindows = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	view = OPENING.instantiate() as View
	viewport.add_child(view)
	view.slots.directory = "user://paired/%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(view.slots.directory)
	view.music.set_muted(true)
	view.md_ui.switch(true)
	view.crt = false
	view.show_dpad = false
	view._render()
	checkpoints[IDS[index]] = {"issues": [], "fixture": [], "observed": {}}
	await _settle()
	var deadline := Time.get_ticks_msec() + 180000
	var request := output.path_join("request.json")
	while Time.get_ticks_msec() < deadline:
		if not FileAccess.file_exists(request):
			await process_frame
			continue
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(request)) != OK or json.data.seq != current_sequence + 1:
			OS.delay_msec(2)
			continue
		var cmd: Dictionary = json.data
		current_sequence += 1
		deadline = Time.get_ticks_msec() + 180000
		if cmd.action == "quit":
			view.music.stop()
			viewport.queue_free()
			await process_frame
			quit(0)
			return
		await _step(cmd.action)
		if cmd.capture:
			await _settle(3)
			await RenderingServer.frame_post_draw
			var shot := viewport.get_texture().get_image()
			_require(shot.save_png(output.path_join("godot-%04d.png" % current_sequence)) == OK, "write GPU capture")
		var file := FileAccess.open(output.path_join("response.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify({"seq":current_sequence, "errors":failures, "state":_sample()}))
		file.close()
	push_error("The MD driver stopped responding.")
	quit(1)


func _sample() -> Dictionary:
	var state := {"screen":view.page}
	if view.page != "play" or view.game == null:
		state["dossier"] = _popup("CaptainConfirmDialog")
		return state
	var g := view.game
	state.merge({"cash":g.balance, "crew":g._fleet_crew_count(), "water":g.ship_supply(0,"water"),
			"food":g.ship_supply(0,"food"), "tick":g.seville_tick, "dairy":g.merchant_stock(11),
			"at_sea":g.is_at_sea(), "facility":g.location, "dock_prompt":_popup("PortDockConfirm")})
	if is_instance_valid(view.port_ui):
		var cell := view._current_street_cell()
		state["town_cell"] = [cell.x,cell.y]
		state["port"] = g.current_port_id()
	if is_instance_valid(view.sea):
		var pos := view.sea.ship_position()
		state["xy"] = [pos.x, pos.y]
		state["wind"] = [g.sailing_weather.direction, g.sailing_weather.strength]
	return state


func _step(op: String) -> void:
	if op.begins_with("frame_"):
		var code: int = {"d":JOY_BUTTON_DPAD_DOWN,"u":JOY_BUTTON_DPAD_UP,"r":JOY_BUTTON_DPAD_RIGHT,"l":JOY_BUTTON_DPAD_LEFT,"n":-1}[op.substr(6)]
		if code != held:
			if held != -1: _pad_button(held, false)
			if code != -1: _pad_button(code, true)
			held = code
		view.sea._physics_process(1.0 / 60.0)
		_require(view.sea._terrain.is_water_at(view.sea.ship_position()), "flagship hull stays on water")
		view._refresh_sailing_status()
		return
	if op.begins_with("profile_"):
		await _close_popups()
		var id := op.trim_prefix("profile_")
		var grid := view.find_child("CaptainFiles", true, false)
		_find_text(grid.get_node(id), "选择" + Profiles.ROWS[id][0]).grab_focus()
		await _pad_tap(JOY_BUTTON_A)
		_require(_popup("CaptainConfirmDialog"), op)
		return
	match op:
		"title": pass
		"dock":
			if not _require(_popup("PortDockConfirm"), "Seville docking prompt"): return
			await _pad_tap(JOY_BUTTON_A)
			await _settle(35)
			_require(is_instance_valid(view.port_ui) and view.game.current_port_id() == 1, "Seville street after A")
		"select":
			await _pad_tap(JOY_BUTTON_A)
			_require(view.page == "select", "new game")
			await _settle()
		"cancel_profile":
			await _pad_tap(JOY_BUTTON_B)
			_require(not _popup("CaptainConfirmDialog"), "return to selection")
		"market", "pier":
			await _close_popups()
			_fixture("square")
			await _settle()
			_require(await _enter(op), op)
			await _finish_motion()
			await _settle()
		"buy_offer":
			await _activate(_find_text(view._interior,"商品买入"), op)
			await _activate(view._market_panel._row_buttons[11], op)
			await _activate(_named("MarketShip_0"), op)
		"buy", "sell": await _activate(view._market_panel._confirm, op)
		"sell_offer":
			await _activate(view._market_panel._tabs[Market.Page.SELL], op)
			await _activate(view._market_panel._row_buttons[11], op)
		"water", "food":
			await _activate(_find_text(view._interior,"补给与装载"), op)
			var counter = view.find_child("SupplyCounter", true, false)
			counter.quantity.value = 1
			await _activate(counter.get(op + "_button"), op)
		"sea":
			held = -1
			await _at_sea()
		_: _require(false, "unknown operation " + op)


func _pad_button(code: int, pressed: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = 7
	ev.button_index = code
	ev.pressed = pressed
	viewport.push_input(ev, true)


func _pad_tap(code: int) -> void:
	_pad_button(code, true)
	_pad_button(code, false)
	await _settle()
