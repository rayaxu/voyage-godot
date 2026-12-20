extends "res://tests/pc_storm_pad_qa.gd"

const Prompt := preload("res://md_gestures.gd")
# SHA-256 of the four independently decoded 24x24 MD VDP sprite frames.
const CHECKSUM := [
	"4f3846dc90df6c24cd1caa059ea3769d0d32b34d5dbf2bae3dc9ac39cf56f443",
	"b85a118d95a26a74d04ac9018f8e1b9dfc4b7b5ff2483021fabf149f0c14a8bf",
	"20705ce5febafb00f45a60605b5b23779f3057d43600cc4f5d07466956cb7ecd",
	"361ce27f799e6714709db102d1a5b97221adadd8b65d35def50f8c21ac989412",
]


func _inspect(where: String) -> bool:
	var answer = Prompt.focused(_view)
	if not _check(answer != null, where + " has decision focus"): return false
	var a: Rect2 = answer.yes.get_global_rect()
	var b: Rect2 = answer.no.get_global_rect()
	var screen := _viewport.get_visible_rect()
	print("HANDS ",where," ",a," ",b," ",[answer.yes.text, answer.no.text])
	_check(a.size == Vector2(48,48) and a.size == b.size and a.end.x == b.position.x and a.position.y == b.position.y, where + " adjacent tiles")
	_check(screen.encloses(a.merge(b)) and not a.intersects(b), where + " inside viewport")
	return true


func _run() -> void:
	if DisplayServer.get_name() != "headless": Engine.max_fps = 60
	preload("res://tests/replay_input.gd").isolate_helm()
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(960,540)
	_viewport.gui_embed_subwindows = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_view = OpeningScene.instantiate() as View
	_viewport.add_child(_view)
	_view.music.set_muted(true)
	_view.slots.directory = "user://hand-pad"
	DirAccess.make_dir_recursive_absolute(_view.slots.directory)
	_view.md_ui.switch(true)
	var pad = _view.get_node("VoyageGamepad")
	pad.circle_accept = true
	print("Hardware controllers reported: ", Input.get_connected_joypads().size())
	for i in 4:
		var texture := Prompt.Hands.texture(i)
		var context := HashingContext.new()
		context.start(HashingContext.HASH_SHA256)
		context.update(texture.get_image().get_data())
		_check(context.finish().hex_encode() == CHECKSUM[i], "VDP RGBA %d" % i)
	await _settle()
	for key in [JOY_BUTTON_START, JOY_BUTTON_START, JOY_BUTTON_B, JOY_BUTTON_B]:
		await _press_pad(key)
	if not _inspect("profile"):
		await _finish()
		return
	await _shot("01_profile")
	var hands = Prompt.focused(_view)
	var poses := PackedInt32Array()
	for frame in 37:
		poses.append(hands.last_pose)
		await process_frame
	print("PHASES ", poses)
	if DisplayServer.get_name() == "headless":
		var edges: Array = []
		for f in range(1, poses.size()):
			if poses[f-1] != poses[f]: edges.append(f)
		_check(edges.size() == 4 and edges[1]-edges[0] == 9 and edges[2]-edges[1] == 9 and edges[3]-edges[2] == 9, "alternates every 9 NTSC frames")
	await _press_pad(JOY_BUTTON_DPAD_LEFT)
	await _press_pad(JOY_BUTTON_DPAD_DOWN)
	_check(hands.yes.has_focus(), "no wrap from left or vertical focus leak")
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	await _press_pad(JOY_BUTTON_DPAD_RIGHT)
	_key(KEY_UP)
	_check(hands.no.has_focus(), "right edge clamps, keyboard up ignored")
	await _shot("02_profile_no")
	_key(KEY_LEFT)
	_check(hands.yes.has_focus(), "keyboard left returns to yes")
	await _press_pad(JOY_BUTTON_B)
	_check(Prompt.focused(_view).yes.text == "更改姓名", "circle advances to name prompt")
	await _shot("03_name")
	_button(JOY_BUTTON_A, true)
	_button(JOY_BUTTON_A, false)
	_check(hands.cancelling, "cross starts negative gesture")
	var pulses := PackedInt32Array()
	for frame in 22:
		if not hands.cancelling: break
		pulses.append(hands.last_pose)
		if frame == 4:
			_button(JOY_BUTTON_B,true)
			_button(JOY_BUTTON_B,false)
		await process_frame
	print("PULSES ", pulses)
	if DisplayServer.get_name() == "headless":
		_check(Array(pulses) == [-1,-1,-1,-1,-1,-1,1,1,1,1,-1,-1,-1,-1,1,1,1,1], "two negative pulses and finish at tick 18")
	_check(_view.page == "select" and hands.yes.text == "开始航程" and hands.yes.has_focus(), "negative answer keeps name, no double input")
	await _shot("04_sail")
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	await _settle()
	_check(hands.yes.text == "选择此人" and hands.yes.has_focus(), "select No and press Enter to return to file")
	_right_click()
	for step in 27:
		if _view._port_popup == null: break
		await process_frame
	_check(_view._port_popup == null and _view.page == "select", "right-click leaves the dossier")
	var g := Game.new()
	g.start_east("urano", true)
	g.east.finish(g, 0)
	g.location = "nagasaki"
	g.inventory.append(Game.Outfitter.STORM_OIL)
	g._departed = true
	g.sailing_lesson_seen = true
	_check(g.act("door_4") and g.act("inn_stay",8) and g.act("door_3"), "Nagasaki 08:00")
	g.sailing_weather.seed = 777
	g._fleet_hull = 50
	g._water_tenths = 130
	g._food_tenths = 130
	g.balance = 5000
	print("SUPPLY ",g.full_supply_quote())
	await _mount(g)
	if not _check(await _walk_to_quay(), "walk up to pier and request departure"):
		await _finish()
		return
	await _settle()
	if not _inspect("quay"):
		await _shot("quay_failed")
		await _finish()
		return
	await _shot("05_pier")
	var start := [g._bank_elapsed_days,g.seville_tick,g.balance,g._water_tenths,g._food_tenths]
	await _press_pad(JOY_BUTTON_Y)
	_check(is_instance_valid(_view._port_popup) and _view._port_popup.name == "SailShipInfoPanel", "inspection key still opens ship data")
	await _press_pad(JOY_BUTTON_A)
	await _settle()
	_check(g._departure_confirmation and Prompt.focused(_view) != null, "return from ship data to same decision")
	_key(KEY_ESCAPE)
	for f in 32:
		if not g._departure_confirmation: break
		await process_frame
	await _settle()
	_check(not g._departure_confirmation and _view.sea == null and start == [g._bank_elapsed_days,g.seville_tick,g.balance,g._water_tenths,g._food_tenths], "escape cancels, no sailing day, payment or supplies consumed")
	_view.md_ui._supply_confirm()
	await _settle()
	if _inspect("supply"):
		await _shot("06_supply")
		await _press_pad(JOY_BUTTON_DPAD_RIGHT)
		await _press_pad(JOY_BUTTON_B)
		_check(g.balance == start[2] and g._water_tenths == start[3] and g._food_tenths == start[4], "declining supply changes nothing")
		_check(_view._port_popup.name == &"MDProvision", "return to provision listing")
	await _finish()
