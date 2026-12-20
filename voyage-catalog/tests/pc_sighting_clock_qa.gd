extends "res://tests/gamepad_qa.gd"
## Force an unknown point inside close lookout range on one movement pulse.
## The rest of the tests cover actual sea routes, with no change to sites.
func _run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(960, 540)
	_viewport.gui_embed_subwindows = true
	root.add_child(_viewport)
	_view = OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory = "user://sighting-watch"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	await _settle()
	for mode in [true, false]:
		_view.md_ui.switch(mode)
		await watch(mode, false)
		await watch(mode, true)
	await _finish()

func watch(md: bool, automatic: bool) -> void:
	var game := Game.new()
	for action in ["next","next","go_home","accept","yard","take_ship","back","church","recruit","back","pier"]:
		if not _check(game.act(action), action):return
	game.sailing_weather.seed = 1
	game.sailing_lesson_seen = true
	if not _check(game.act("sail") and game.act("confirm_sail"), "depart"): return
	if automatic and not _check(game.assign_crew_officer("flagship","vice","md_crew_069") and game.can_navigate_to_port(),"measurement"):return
	await _mount(game)
	var sea = _view.sea
	sea.set_physics_process(false)
	sea.departure_grace = 0
	var before: Vector2 = sea._ship
	var tag := ("MD" if md else "wide") + (" chart" if automatic else " manual")
	var clock := game._bank_elapsed_days * 48 + game.seville_tick
	var target: Dictionary = {}
	for site: Dictionary in game.discoveries._sites:
		if not site.known and not site.get("expansion",false) and not game.discoveries.site_locked(site) and not game.discoveries.has_sighted(int(site.id)):
			target = site.duplicate(true)
			break
	if not _check(not target.is_empty(),tag+" test site"):return
	target.x=floori(before.x)
	target.y=floori(before.y)
	game.discoveries._sites=[target]
	if automatic:
		sea._sail_to_port(1)
		if not _check(sea._chart_course!=null,tag+" actual chart course"):return
	else:
		sea.set_gamepad_course(Vector2.DOWN)
	for f in 160:
		sea._physics_process(1.0/60)
		if is_instance_valid(_view._port_popup):break
	var position: Vector2 = sea._ship
	var after := game._bank_elapsed_days*48 + game.seville_tick
	print("SIGHT ",tag," ",before," -> ",position," ",clock," -> ",after)
	if not _check(is_instance_valid(_view._port_popup) and _view._port_popup.name=="SightingReport",tag+" modal"):return
	_check(before!=position and after==clock+1,tag+" exactly one paid half hour for the move")
	var records := _view.slots.candidates("auto")
	if not _check(not records.is_empty(),tag+" saved at sighting"):return
	var bank: Dictionary = records.front()
	_check(int(bank.game.bank_elapsed_days)*48 + int(bank.game.seville_tick)==after and
		Vector2(bank.sea.x,bank.sea.y).is_equal_approx(position),tag+" position and date saved together")
	var remaining=sea._scroll_clock.remaining if sea._scroll_clock!=null else -1
	for i in 80:sea._physics_process(1.0/60)
	_check(remaining<0 or remaining==sea._scroll_clock.remaining,tag+" timer frozen")
	_check(sea._ship==position and game._bank_elapsed_days*48+game.seville_tick==after,tag+" paused helm")
	await _press_pad(JOY_BUTTON_DPAD_UP)
	_check(is_instance_valid(_view._port_popup),tag+" direction cannot dismiss")
	await _press_pad(JOY_BUTTON_B)
	_check(not is_instance_valid(_view._port_popup),tag+" resume")
	for i in 160:
		sea._physics_process(1.0/60)
		if game._bank_elapsed_days*48+game.seville_tick>after:break
	_check(game._bank_elapsed_days*48+game.seville_tick==after+1 and not is_instance_valid(_view._port_popup),tag+" no repeat report")
	var next: Vector2 = sea._ship
	var next_seed := game.sailing_weather.seed
	_view._load_slot("auto",bank.bank)
	var resumed = _view.sea
	if not _check(is_instance_valid(resumed) and resumed!=sea,tag+" restore auto"):return
	resumed.set_physics_process(false)
	var game2: Game = _view.game
	var restored := game2._bank_elapsed_days*48 + game2.seville_tick
	_check(restored==after and resumed._ship.is_equal_approx(position),tag+" restored exact half-hour")
	_check(game2.discoveries.has_sighted(int(target.id)),tag+" discovery persists")
	if not automatic:resumed.set_gamepad_course(Vector2.DOWN)
	for frame in 160:
		resumed._physics_process(1.0/60)
		if game2._bank_elapsed_days*48+game2.seville_tick>restored:break
	print("SIGHT RESUME ",tag," ",restored," ",resumed._ship," expected ",next)
	_check(game2._bank_elapsed_days*48+game2.seville_tick==after+1 and not is_instance_valid(_view._port_popup),tag+" resume one step without replay")
	_check(game2.sailing_weather.seed==next_seed and resumed._ship.is_equal_approx(next),tag+" movement after restore")
	await _settle()
