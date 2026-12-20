extends Node

const PANEL_NAME := &"PCOptionsPanel"
const CONFIG := "user://pc_options.cfg"
const RESOLUTIONS := [Vector2i(960,540),Vector2i(1280,720),Vector2i(1600,900),Vector2i(1920,1080)]
const COMMANDS := {
	KEY_UP:"上／向北", KEY_DOWN:"下／向南", KEY_LEFT:"左／向西", KEY_RIGHT:"右／向东",
	KEY_ENTER:"确认／靠岸", KEY_ESCAPE:"返回", KEY_TAB:"指令菜单",
	KEY_I:"船只或港口情报", KEY_C:"瞭望", KEY_X:"收帆",
}
const RESERVED := [KEY_W,KEY_A,KEY_S,KEY_D,KEY_B,KEY_SPACE,KEY_KP_ENTER,KEY_PAUSE,KEY_F1]
const Parchment := preload("res://interior_ui/scripts/md_parchment.gd")
const Weather := preload("res://sailing_weather.gd")
const Music := preload("res://voyage_music.gd")

var prefs := ConfigFile.new()
var _host: Control
var _capture_target:=KEY_NONE
var _capture_button: Button
var _notice: Label
var _replaying:=false
var _active_keys: Dictionary={}

static func _controller(host:Control):
	var existing:=host.get_node_or_null("PCSettings")
	if is_instance_valid(existing):return existing
	var options:=new()
	options.name="PCSettings"
	options._host=host
	options.prefs.load(CONFIG)
	host.add_child(options)
	return options

static func apply_saved(host:Control)->void:
	var options=_controller(host)
	options._apply_audio()
	options._apply_controller()
	options._apply_weather()
	if options.prefs.has_section("video"):options._apply_display()

static func set_music_muted(host:Control,value:bool)->void:
	var options=_controller(host)
	options._change("audio","music_muted",value)

static func show_options(host:Control)->void:
	_controller(host)._show()

func _change(section:String,key:String,value:Variant)->void:
	if section=="audio" and not prefs.has_section_key("audio","effects_muted") and key!="effects_muted":
		prefs.set_value("audio","effects_muted",_host.music.sfx_muted)
	prefs.set_value(section,key,value)
	if section=="audio":_apply_audio()
	elif section=="video":_apply_display()
	elif section=="controller":_apply_controller()
	elif section=="gameplay":_apply_weather()
	var saved:=prefs.save(CONFIG)
	if is_instance_valid(_notice):
		_notice.text="" if saved==OK else "无法保存设置。"

func _apply_weather()->void:
	Weather.storm_balance=prefs.get_value("gameplay","storm_balance",true)!=false

func _apply_controller()->void:
	var pad=_host.get_node_or_null("VoyageGamepad")
	if pad!=null:pad.circle_accept=prefs.get_value("controller","circle",true)==true

func _apply_audio()->void:
	var music=_host.music
	music.set_music_muted(prefs.get_value("audio","music_muted",music.muted)==true)
	music.set_sfx_muted(prefs.get_value("audio","effects_muted",music.sfx_muted)==true)
	music.set_levels(_volume("music"),_volume("effects"))
	music.set_soundtrack(prefs.get_value("audio", "soundtrack", Music.HD))
	_host._refresh_command_labels()

func _volume(channel:String)->float:
	var fallback := Music.DEFAULT_EFFECTS_PERCENT if channel == "effects" else 100.0
	var value: Variant = prefs.get_value("audio", channel, fallback)
	return clampf(value, 0, 100) if (value is int or value is float) and is_finite(value) else fallback

func _resolution_index()->int:
	var value:Variant=prefs.get_value("video","resolution",0)
	return value if value is int and value>=0 and value<RESOLUTIONS.size() else 0

func _apply_display()->void:
	if DisplayServer.get_name()=="headless":return
	var window:=_host.get_window()
	var fullscreen:bool=prefs.get_value("video","fullscreen",false)==true
	if fullscreen:
		if window.mode!=Window.MODE_FULLSCREEN:window.mode=Window.MODE_FULLSCREEN
		return
	window.mode=Window.MODE_WINDOWED
	var area:=DisplayServer.screen_get_usable_rect(window.current_screen)
	var selected:Vector2i=RESOLUTIONS[_resolution_index()]
	var scale:=minf(1.0,minf(float(area.size.x)/selected.x,float(area.size.y)/selected.y))
	var actual:=Vector2i(Vector2(selected)*scale)
	window.size=actual
	window.position=area.position+(area.size-actual)/2

func _show()->void:
	_capture_target=KEY_NONE
	var body:VBoxContainer=_host._open_ledger("电脑设置",PANEL_NAME,Vector2(570,0))
	body.get_parent().add_theme_stylebox_override("panel",Parchment.paper())
	var rows:VBoxContainer=_host._ledger_rows(body,310)
	var fullscreen:bool=prefs.get_value("video","fullscreen",false)==true
	var display:=_row(rows,"显示方式")
	var mode:=OptionButton.new()
	mode.add_item("窗口")
	mode.add_item("全屏")
	display.add_child(mode)
	mode.select(int(fullscreen))
	var resolution_row:=_row(rows,"窗口分辨率")
	var resolution:=OptionButton.new()
	for size:Vector2i in RESOLUTIONS:resolution.add_item("%d × %d"%[size.x,size.y])
	resolution_row.add_child(resolution)
	resolution.select(_resolution_index())
	resolution.disabled=fullscreen
	mode.item_selected.connect(func(index:int):
		resolution.disabled=index==1
		_change("video","fullscreen",index==1))
	resolution.item_selected.connect(func(index:int):_change("video","resolution",index))
	var style_row:=_row(rows,"画面风格")
	var style:=OptionButton.new()
	style.name="PixelStyle"
	for title:String in _host.PixelDisplay.NAMES:style.add_item(title)
	style.select(_host.PixelDisplay.KINDS.find(_host.display_style))
	style.tooltip_text="MD 原色统一像素色阶。MD 淡扫描线在原色上增加细横纹。"
	style.item_selected.connect(_host._select_display)
	style_row.add_child(style)
	var score_row := _row(rows, "配乐版本")
	var score := OptionButton.new()
	score.name = "Soundtrack"
	score.add_item("高音质原声")
	score.add_item("MD 原声")
	score.select(Music.SOUNDTRACKS.find(_host.music.soundtrack))
	score.tooltip_text = "切换背景音乐和住宿曲，所有船长共用。音效和存档不变。"
	score.item_selected.connect(func(index: int):
		_change("audio", "soundtrack", Music.SOUNDTRACKS[index]))
	score_row.add_child(score)
	_audio_row(rows,"音乐","music",_host.music.muted)
	_audio_row(rows,"音效","effects",_host.music.sfx_muted)
	var storm_row:=_row(rows,"风暴平衡模式")
	var balance:=CheckButton.new()
	balance.name="StormBalance"
	balance.button_pressed=Weather.storm_balance
	balance.text="每4小时判定" if balance.button_pressed else "日版频率"
	balance.tooltip_text="开启后，住宿当日风暴也按每4小时判定。关闭后恢复日版频率。单次伤害不变。"
	balance.toggled.connect(func(enabled:bool):
		_change("gameplay","storm_balance",enabled)
		balance.text="每4小时判定" if enabled else "日版频率")
	storm_row.add_child(balance)
	var pad_row:=_row(rows,"手柄按键")
	var layout:=OptionButton.new()
	layout.name="PadConfirmLayout"
	layout.add_item("○ 确定　× 取消")
	layout.add_item("× 确定　○ 取消")
	pad_row.add_child(layout)
	layout.select(0 if prefs.get_value("controller","circle",true)==true else 1)
	layout.item_selected.connect(func(index:int):_change("controller","circle",index==0))
	_host._ledger_text(rows,"附加键位",18)
	_notice=_host._ledger_text(rows,"选择一项后按键。Esc 取消，退格删除附加键。")
	for target:Key in COMMANDS:
		var row:=_row(rows,COMMANDS[target])
		_host._button(row,_binding_label(target),_begin_capture.bind(row,target))
	_host._button(rows,"清除附加键位",func():
		if prefs.has_section("keys"):prefs.erase_section("keys")
		var saved:=prefs.save(CONFIG)
		_show()
		if saved!=OK:_notice.text="无法保存设置。")
	_host._ledger_back(body)
	# The footer is outside the scroll area. Enter at the first setting so
	# a controller or keyboard can reach audio without tabbing off the sheet.
	var back := body.get_child(-1) as Button
	mode.focus_neighbor_top = mode.get_path_to(back)
	back.focus_neighbor_bottom = back.get_path_to(mode)
	mode.grab_focus()

func _row(parent:VBoxContainer,label:String)->HBoxContainer:
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	parent.add_child(row)
	_host._ledger_text(row,label)
	return row

func _audio_row(parent:VBoxContainer,label:String,channel:String,muted:bool)->void:
	var row:=_row(parent,label)
	var amount:=HSlider.new()
	amount.min_value=0
	amount.max_value=100
	amount.step=5
	amount.custom_minimum_size.x=140
	amount.value=_volume(channel)
	row.add_child(amount)
	var percent:Label=_host._ledger_text(row,"%d%%"%amount.value)
	percent.custom_minimum_size.x=48
	percent.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	var toggle:=CheckButton.new()
	toggle.text="静音"
	toggle.set_pressed_no_signal(muted)
	row.add_child(toggle)
	amount.value_changed.connect(func(value:float):
		percent.text="%d%%"%value
		_change("audio",channel,value))
	toggle.toggled.connect(func(value:bool):_change("audio",channel+"_muted",value))

func _key_for(target:Key)->Key:
	var value:Variant=prefs.get_value("keys",str(target),KEY_NONE)
	return value if value is int and _allowed_key(value) else KEY_NONE

func _binding_label(target:Key)->String:
	var alias:=_key_for(target)
	return "原键 %s　附加 %s"%[OS.get_keycode_string(target),"无" if alias==KEY_NONE else OS.get_keycode_string(alias)]

func _allowed_key(code:Key)->bool:
	if code in RESERVED or COMMANDS.has(code):return false
	return code in range(KEY_A,KEY_Z+1) or code in range(KEY_0,KEY_9+1) or code in range(KEY_F2,KEY_F12+1)

func _begin_capture(row:HBoxContainer,target:Key)->void:
	_capture_target=target
	_capture_button=row.get_child(-1) as Button
	_notice.text="请按附加键。Esc 取消，退格清除。"

func _capture(event:InputEventKey,code:Key)->void:
	if not event.pressed or event.echo:return
	if code==KEY_ESCAPE:
		_capture_target=KEY_NONE
		_notice.text="已取消。"
		return
	if code==KEY_BACKSPACE:
		_change("keys",str(_capture_target),KEY_NONE)
	elif event.alt_pressed or event.ctrl_pressed or event.meta_pressed or event.shift_pressed or not _allowed_key(code):
		_notice.text="请选择未保留的字母、数字或 F2 至 F12。"
		return
	else:
		for target:Key in COMMANDS:
			if target!=_capture_target and _key_for(target)==code:
				_notice.text="该键已分配给「%s」。"%COMMANDS[target]
				return
		_change("keys",str(_capture_target),code)
	_capture_button.text=_binding_label(_capture_target)
	_capture_target=KEY_NONE

func _input(event:InputEvent)->void:
	if _replaying or not event is InputEventKey:return
	var code:Key=event.keycode if event.keycode!=KEY_NONE else event.physical_keycode
	if _capture_target!=KEY_NONE:
		if is_instance_valid(_capture_button) and _capture_button.is_visible_in_tree() and is_instance_valid(_host._port_popup) and _host._port_popup.name==PANEL_NAME:
			get_viewport().set_input_as_handled()
			_capture(event,code)
			return
		_capture_target=KEY_NONE
	var target:Key=_active_keys.get(code,KEY_NONE)
	if not event.pressed:_active_keys.erase(code)
	elif target==KEY_NONE and not (event.alt_pressed or event.ctrl_pressed or event.meta_pressed or event.shift_pressed):
		for command:Key in COMMANDS:
			if _key_for(command)==code and code!=KEY_NONE:
				target=command
				_active_keys[code]=command
				break
	if target==KEY_NONE:return
	get_viewport().set_input_as_handled()
	var mapped:=InputEventKey.new()
	mapped.keycode=target
	mapped.physical_keycode=event.physical_keycode if event.physical_keycode!=KEY_NONE else code
	mapped.pressed=event.pressed
	mapped.echo=event.echo
	_replaying=true
	get_viewport().push_input(mapped,true)
	_replaying=false
	get_viewport().set_input_as_handled()
