extends SceneTree

const Opening := preload("res://opening.tscn")
const View := preload("res://opening_view.gd")
const Game := preload("res://joao_opening.gd")
const Sea := preload("res://lisbon_sea.gd")
const STEP := 1.0 / 60.0

var viewport: SubViewport
var host: View
var sea: Sea
var pad: Node
var counts := {}


func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	preload("res://tests/replay_input.gd").isolate_helm()
	viewport = SubViewport.new()
	viewport.size = Vector2i(960, 540)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var game := Game.new()
	game.location = "pier"
	game._ship = true
	game._enrico = true
	game._sailors = 20
	game.configure_campaign_flagship("coastal_caravel")
	game._set_ship_supply(0, "food", 100)
	game._set_ship_supply(0, "water", 100)
	game.sailing_weather.seed = 1
	if not (game.act("sail") and game.act("confirm_sail") and game.is_at_sea()):
		quit(2)
		return
	host = Opening.instantiate()
	host.game = game
	host.page = "play"
	host.music.child_entered_tree.connect(_sound)
	viewport.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.crt = false
	host._update_display()
	host.md_ui.switch(not "--pc" in OS.get_cmdline_user_args())
	await process_frame
	await process_frame
	sea = host.sea
	pad = host.get_node("VoyageGamepad")
	pad.circle_accept = false
	sea.set_physics_process(false)
	sea._application_suspended = false
	pad.set_process(false)
	pad.circle_accept=true
	_reset_helm()
	_pbutton(JOY_BUTTON_DPAD_LEFT,true)
	_pbutton(JOY_BUTTON_DPAD_DOWN,true)
	_frames(1)
	_pbutton(JOY_BUTTON_DPAD_LEFT,false)
	_frames(1)
	_check(sea._ordered_course==Vector2.DOWN,"digital roll responds by next physics poll")
	_pbutton(JOY_BUTTON_DPAD_DOWN,false)
	_reset_helm()
	_pbutton(JOY_BUTTON_DPAD_LEFT,true)
	_pbutton(JOY_BUTTON_DPAD_DOWN,true)
	_frames(1)
	_pbutton(JOY_BUTTON_DPAD_LEFT,false)
	_pbutton(JOY_BUTTON_DPAD_DOWN,false)
	_frames(1)
	_check(sea._ordered_course.is_equal_approx(Vector2(-1,1).normalized()),"release both contacts keeps last diagonal")
	_reset_helm()
	_key(KEY_LEFT,true)
	_frames(1)
	_key(KEY_RIGHT,true)
	_frames(1)
	_key(KEY_LEFT,false)
	_key(KEY_RIGHT,false)
	_frames(1)
	_check(sea._ordered_course==Vector2.LEFT,"opposite keys preserve last bearing")
	_key(KEY_X,true)
	_key(KEY_X,false)
	_frames(1)
	_check(sea._ordered_course.is_zero_approx(),"explicit stop remains available")
	_axis(JOY_AXIS_LEFT_X,-0.8)
	_axis(JOY_AXIS_LEFT_Y,0.85)
	_axis(JOY_AXIS_LEFT_X,0.0)
	_axis(JOY_AXIS_LEFT_Y,0.0)
	_pad_process(4)
	_frames(2)
	_check(sea._ordered_course.is_equal_approx(Vector2(-1,1).normalized()),"analog center jitter keeps diagonal")
	for key in [KEY_ENTER,KEY_ESCAPE]:
		_reset_helm()
		_pbutton(JOY_BUTTON_DPAD_LEFT,true)
		_pbutton(JOY_BUTTON_DPAD_LEFT,false)
		_frames(1)
		_report()
		_pad_process(2)
		_axis(JOY_AXIS_LEFT_X,0.8)
		_key(KEY_RIGHT,true)
		_key(KEY_RIGHT,false)
		_key(KEY_ENTER,true,true)
		_pbutton(JOY_BUTTON_DPAD_DOWN,true)
		_pad_process(3)
		_check(is_instance_valid(host._port_popup) and sea.dialogue_paused,"directions and repeat leave notice open")
		await _shot("sighting")
		_check(not pad.ring.visible and is_instance_valid(viewport.gui_get_focus_owner()) and viewport.gui_get_focus_owner().has_meta("own_focus_style"),"triangle is the only acknowledgement cursor")
		if DisplayServer.get_name() != "headless":
			await create_timer(0.08).timeout
		_key(key,true)
		_key(key,false)
		_pad_process(1)
		_pbutton(JOY_BUTTON_DPAD_DOWN,false)
		_axis(JOY_AXIS_LEFT_X,0.78)
		_frames(2)
		_check(not is_instance_valid(host._port_popup) and not sea.dialogue_paused,"deliberate keyboard response")
		_check(pad.wait_for_neutral and sea._gamepad_course==Vector2.ZERO and sea._ordered_course==Vector2.LEFT,"no accidental turn when report closes")
		_axis(JOY_AXIS_LEFT_X,0.0)
		_axis(JOY_AXIS_LEFT_X,0.8)
		_check(sea._ordered_course==Vector2.RIGHT and not pad.wait_for_neutral,"recentered stick accepts a new course")
	for response in [JOY_BUTTON_A,JOY_BUTTON_B]:
		_reset_helm()
		_axis(JOY_AXIS_LEFT_X,-0.78)
		_report()
		_pad_process(1)
		_axis(JOY_AXIS_LEFT_X,0.9)
		if DisplayServer.get_name() != "headless":
			await create_timer(0.08).timeout
		_pbutton(response,true)
		_pbutton(response,false)
		_pad_process(1)
		_axis(JOY_AXIS_LEFT_X,0.92)
		_frames(1)
		_check(not is_instance_valid(host._port_popup) and not sea.dialogue_paused,"circle or cross closes report")
		_check(sea._ordered_course==Vector2.LEFT and pad.wait_for_neutral,"guard survives pad confirm or cancel")
		_axis(JOY_AXIS_LEFT_X,0.0)
	_reset_helm()
	if DisplayServer.get_name()!="headless":
		_check(counts.get("sea_event",0)==0 and counts.get("ui_cancel",0)==0,"no alarm or refusal on discovery")
		_check(counts.get("ui_confirm",0)==4,"Enter, Escape, circle and cross each acknowledge once")
	counts.clear()
	host._open_command_overlay(false)
	await _shot("wheel")
	await create_timer(0.08).timeout
	_pbutton(JOY_BUTTON_DPAD_UP,true)
	_pbutton(JOY_BUTTON_DPAD_UP,false)
	await process_frame
	_check(viewport.gui_get_focus_owner().name=="sail","pad chooses sail")
	_pbutton(JOY_BUTTON_B,true)
	_pbutton(JOY_BUTTON_B,false)
	await _shot("submenu")
	_pbutton(JOY_BUTTON_A,true)
	_pbutton(JOY_BUTTON_A,false)
	await process_frame
	if DisplayServer.get_name()!="headless":
		print("CUES ",counts)
		_check(counts.get("ui_cursor")==2 and counts.get("ui_confirm")==1 and counts.get("ui_cancel")==1,"open and move, confirm and cancel without duplicate cues")
		var playing:=0
		for node in host.music.get_children():
			if node is AudioStreamPlayer and node.playing and str(node.get_meta("sfx_id","")).begins_with("ui_"):playing+=1
		_check(playing<=1,"fast commands replace previous audio")
	host.music.set_muted(true)
	host.music.stop()
	host.music.stream=null
	viewport.queue_free()
	for n in 8:await process_frame
	print("HELM & REPORT ",checks," failures ",failures)
	quit(int(failures>0))

var checks:=0
var failures:=0

func _check(ok:bool, what:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(what)
	else:print("PASS ",what)

func _reset_helm() -> void:
	pad._reset()
	sea.stop_sailing()
	sea.departure_grace = 0.0
	sea._scroll_clock = null
	sea._anchor_seconds = 0.0
func _key(code: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echo
	viewport.push_input(event,true)

func _pbutton(code: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 17
	event.button_index = code
	event.pressed = pressed
	viewport.push_input(event,true)

func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 17
	event.axis = axis
	event.axis_value = value
	viewport.push_input(event,true)

func _frames(n: int) -> void:
	for repeat in n:
		sea._physics_process(STEP)

func _pad_process(n: int) -> void:
	for repeat in n:
		pad._process(STEP)

func _report() -> void:
	var discovered: Array[Dictionary] = [{"name":"波尔图", "fame":5}]
	host._report_sea_sightings(discovered)

func _sound(node: Node) -> void:
	if node.has_meta("sfx_id"):
		var id := str(node.get_meta("sfx_id"))
		counts[id] = counts.get(id,0) + 1

func _shot(id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	if image != null:
		image.save_png(OS.get_cmdline_user_args()[0].path_join(id+".png"))

