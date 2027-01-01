extends Node
## The last internal sibling sees physical events before VoyageGamepad,
## the HD shortcuts and the active scene. Re-enter through the viewport
## so that the normal GUI, helm and combat handlers still make the choice.
const Layout=preload("res://voyage_layout.gd")
const Sheet=preload("res://key_sheet.gd")
const TRANSLATED:=&"voyage_translated"
var host
var pad
var values:Dictionary
var notice:=""
var sheet
var keyboard:={}
var buttons:={}
var originals:={}
var held:={}
var triggers:={}
var blocked:={}
var pad_held:={}
var custom_navigation:=false

func install(owner_view,prefs:ConfigFile):
	name="VoyageKeys"
	host=owner_view
	pad=host.get_node("VoyageGamepad")
	process_mode=Node.PROCESS_MODE_ALWAYS
	var prefs_in=Layout.read_saved(prefs)
	notice=prefs_in.notice
	_set_layout(prefs_in.values)
	host.add_child(self,false,Node.INTERNAL_MODE_BACK)

func _ready():
	get_viewport().set_meta(Layout.TAG,self)
	Input.joy_connection_changed.connect(_device_changed)

func _exit_tree():
	if Layout.router(self)==self:get_viewport().remove_meta(Layout.TAG)

func _notification(what):
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT and is_node_ready():
		_clear()
		if is_instance_valid(sheet):sheet.interrupt()

func _device_changed(id:int,connected:bool):
	if not connected:
		for key in [triggers,pad_held,blocked]:
			for token in key.keys():
				if token is Vector2i and token.x==id:key.erase(token)
		if is_instance_valid(sheet):sheet.interrupt()

func _clear():
	held.clear()
	pad_held.clear()
	blocked.clear()
	triggers.clear()

func _set_layout(data:Dictionary):
	values=data.duplicate(true)
	custom_navigation=false
	var baseline:=Layout.defaults()
	for id in ["up","down","left","right","ok","space","back"]:
		if data[id]!=baseline[id]:custom_navigation=true
	keyboard.clear()
	buttons.clear()
	for id in Layout.KEYS:
		var row=Layout.KEYS[id]
		originals[row[1]]=true
		if row[2]!=Layout.NONE:originals[row[2]]=true
		for code in values[id]:
			if code!=Layout.NONE:keyboard[code]=row[1]
	for id in Layout.PAD:
		var code:int=values[id][0]
		if code!=Layout.NONE:buttons[code]=id
	# The controller, editor and ship viewer still agree on the same
	# logical two-button layout. Do not swap a second time in those views.
	pad.circle_accept=values.accept[0]!=JOY_BUTTON_A and values.cancel[0]!=JOY_BUTTON_B

func open_sheet():
	if is_instance_valid(sheet):return
	if not is_instance_valid(host._port_popup):return
	if get_viewport().has_meta(&"naval_playback"):return
	for code in held:blocked[code]="opening"
	for token in pad_held:blocked[token]=true
	held.clear()
	pad_held.clear()
	pad._reset()
	sheet=Sheet.new()
	sheet.name="KeySettings"
	sheet.route=self
	sheet.return_to=get_viewport().gui_get_focus_owner()
	var page=host._port_popup
	page.tree_exiting.connect(sheet.detach,CONNECT_ONE_SHOT)
	add_child(sheet)

func commit(data:Dictionary)->bool:
	if not Layout.write_saved(data):return false
	_set_layout(data)
	notice=""
	return true

func walk_vector()->Vector2:
	if is_instance_valid(sheet):return Vector2.ZERO
	var down:=held.values()
	return Vector2(int(down.has(KEY_RIGHT))-int(down.has(KEY_LEFT)),int(down.has(KEY_DOWN))-int(down.has(KEY_UP)))

func _input(event:InputEvent):
	if event.device==-3 or event.has_meta(TRANSLATED):return
	if is_instance_valid(sheet):
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT:
			_eat()
			if event.pressed:sheet.back()
			return
		if event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
			return
	elif not host.is_visible_in_tree() or host.process_mode==Node.PROCESS_MODE_DISABLED:return
	if pad.keyboard_choices and event is InputEventMouseButton and event.pressed:
		pad._close_choices(false)
		_eat()
		return
	if event is InputEventKey:
		_key(event)
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if (Input.has_meta(&"voyage_replay") or not get_window().has_focus()) and event.device in Input.get_connected_joypads():
			_eat()
			return
		if event is InputEventJoypadButton:_pad(event.device,event.button_index,event.pressed,event)
		else:_axis(event)
	elif is_instance_valid(sheet):_eat()

func _eat():
	get_viewport().set_input_as_handled()

func _inject(event:InputEvent):
	var view:=get_viewport()
	view.set_input_as_handled()
	event.set_meta(TRANSLATED,true)
	view.push_input(event,true)
	view.set_input_as_handled()

func _key(event:InputEventKey):
	var raw:int=event.keycode if event.keycode else event.physical_keycode
	if blocked.has(raw):
		_eat()
		if not event.pressed:blocked.erase(raw)
		elif event.echo and is_instance_valid(sheet) and blocked[raw]=="navigate":
			sheet.on_key(raw,event)
		return
	if is_instance_valid(sheet):
		_eat()
		if event.pressed:
			if not event.echo:blocked[raw]="navigate" if sheet.mode=="edit" else "capture"
			sheet.on_key(raw,event)
		return
	var code:int=held.get(raw,KEY_NONE)
	if event.echo and code==KEY_NONE and keyboard.has(raw):
		var field=get_viewport().gui_get_focus_owner()
		if not (field is LineEdit or field is TextEdit):_eat()
		return
	if not event.pressed and code!=KEY_NONE:
		held.erase(raw)
		if held.values().has(code):
			_eat()
			return
	else:
		var focus=get_viewport().gui_get_focus_owner()
		if (focus is LineEdit or focus is TextEdit) and focus.editable and not (raw>=KEY_F1 and raw<=KEY_F12):
			return
		if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
			# Let the OS and text editors see their own key chords.
			if originals.has(raw) and keyboard.get(raw)!=raw:_eat()
			return
		if not keyboard.has(raw):
			if originals.has(raw):_eat()
			return
		code=keyboard[raw]
		if event.pressed:
			if not event.echo and held.values().has(code):
				held[raw]=code
				_eat()
				return
			held[raw]=code
	if _option_key(event,code):return
	if code==event.keycode and (event.physical_keycode==0 or event.physical_keycode==code):return
	var mapped=event.duplicate()
	mapped.keycode=code
	mapped.physical_keycode=code
	mapped.key_label=code
	mapped.unicode=0
	_inject(mapped)

# Native OptionButton popups own a separate Window. Keyboard and
# controller both use the existing in-canvas list once the player remaps
# navigation. Ordinary pointer clicks still open the native popup.
func _option_key(event,code:int)->bool:
	if not event.pressed:return false
	var opened:=is_instance_valid(pad.choice_list)
	if opened:
		if code in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]:
			pad._step_choice(-1 if code in [KEY_UP,KEY_LEFT] else 1)
		elif code in [KEY_ENTER,KEY_SPACE,KEY_ESCAPE] and not event.echo:
			pad._close_choices(code!=KEY_ESCAPE)
		_eat()
		return true
	if code not in [KEY_ENTER,KEY_SPACE] or event.echo or get_tree().paused:return false
	var target=get_viewport().gui_get_focus_owner()
	if not target is OptionButton or target.disabled or not target.is_visible_in_tree():return false
	if not custom_navigation:return false
	_eat()
	pad._open_choices(target,true)
	return true

func _axis(event:InputEventJoypadMotion):
	if event.axis in [JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT]:
		var code=Layout.LT if event.axis==JOY_AXIS_TRIGGER_LEFT else Layout.RT
		var key:=Vector2i(event.device,code)
		var was:=triggers.has(key)
		var active:=event.axis_value>(0.30 if was else 0.62)
		_eat()
		if active==was:return
		if active:triggers[key]=true
		else:triggers.erase(key)
		_pad(event.device,code,active,null)
	elif is_instance_valid(sheet):
		_eat()
		sheet.on_axis(event)

func _pad(device:int,raw:int,pressed:bool,event):
	var token:=Vector2i(device,raw)
	if blocked.has(token):
		_eat()
		if not pressed:blocked.erase(token)
		return
	if is_instance_valid(sheet):
		_eat()
		if pressed:
			blocked[token]=true
			sheet.on_pad(raw)
		return
	if not buttons.has(raw):
		if Layout.PAD_NAMES.has(raw):_eat()
		return
	var id:String=buttons[raw]
	if pressed:pad_held[token]=true
	else:pad_held.erase(token)
	var item=Layout.PAD[id]
	var code:int=item[1]
	if code==Layout.NONE:
		_eat()
		if get_viewport().has_meta(&"naval_playback"):return
		# This button already represents a game command. It is independent
		# of the current keyboard layout and never synthesizes OS input.
		var key:=InputEventKey.new()
		key.device=-3
		key.keycode=Layout.KEYS[item[2]][1]
		key.physical_keycode=key.keycode
		key.pressed=pressed
		_inject(key)
		return
	if not pad.circle_accept:
		if id=="accept":code=JOY_BUTTON_A
		if id=="cancel":code=JOY_BUTTON_B
	if code==raw and event!=null:return
	var mapped:=InputEventJoypadButton.new()
	mapped.device=device
	mapped.button_index=code
	mapped.pressed=pressed
	mapped.pressure=1.0 if pressed else 0.0
	_inject(mapped)
