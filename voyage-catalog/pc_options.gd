extends Node

const PANEL_NAME := &"PCOptionsPanel"
const CONFIG := "user://pc_options.cfg"
const RESOLUTIONS := [Vector2i(960,540),Vector2i(1280,720),Vector2i(1600,900),Vector2i(1920,1080)]
const Bindings=preload("res://voyage_bindings.gd")
const Layout=preload("res://voyage_layout.gd")
const Parchment := preload("res://interior_ui/scripts/md_parchment.gd")
const Weather := preload("res://sailing_weather.gd")
const Music := preload("res://voyage_music.gd")

var prefs := ConfigFile.new()
var _host: Control
var route
var _notice: Label
var _open_keys:Button
var _editor:Button

static func _controller(host:Control):
	var existing:=host.get_node_or_null("PCSettings")
	if is_instance_valid(existing):return existing
	var options:=new()
	options.name="PCSettings"
	options._host=host
	options.prefs.load(CONFIG)
	# Older profiles tied the inn jingle to the selected soundtrack. Resolve
	# once, before any new music choice, and persist on the next normal edit.
	if not options.prefs.has_section_key("audio", "effects_edition"):
		var previous: Variant = options.prefs.get_value("audio", "soundtrack", Music.HD)
		var mix := Music.MD if previous is String and previous == Music.MD else Music.SOFT
		options.prefs.set_value("audio", "effects_edition", mix)
	host.add_child(options)
	options.route=Bindings.new()
	options.route.install(host,options.prefs)
	return options

static func apply_saved(host:Control)->void:
	var options=_controller(host)
	options._apply_audio()
	options._apply_weather()
	if options.prefs.has_section("video"):
		options._apply_display()
	else:
		options._first_window()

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
	elif section=="gameplay":_apply_weather()
	var saved:=prefs.save(CONFIG)
	if is_instance_valid(_notice):
		_notice.visible=saved!=OK
		_notice.text="" if saved==OK else "无法保存设置。"

func _apply_weather()->void:
	Weather.storm_balance=prefs.get_value("gameplay","storm_balance",true)!=false

func _apply_audio()->void:
	var music=_host.music
	music.set_music_muted(prefs.get_value("audio","music_muted",music.muted)==true)
	music.set_sfx_muted(prefs.get_value("audio","effects_muted",music.sfx_muted)==true)
	music.set_levels(_volume("music"),_volume("effects"))
	music.set_soundtrack(prefs.get_value("audio", "soundtrack", Music.HD))
	music.set_effect_mix(prefs.get_value("audio", "effects_edition", Music.SOFT))
	_host._refresh_command_labels()

func _volume(channel:String)->float:
	var fallback := Music.DEFAULT_EFFECTS_PERCENT if channel == "effects" else 100.0
	var value: Variant = prefs.get_value("audio", channel, fallback)
	return clampf(value, 0, 100) if (value is int or value is float) and is_finite(value) else fallback

# The gameplay canvas stays 960 x 540. On the first run, pick a desktop
# window that fits the work area including the title bar. Do not write any
# shared R35 preference until the player actually changes something.
static func suitable_window(work:Vector2i)->int:
	for n in range(RESOLUTIONS.size()-1,0,-1):
		var choice:Vector2i=RESOLUTIONS[n]
		if choice.x+30<=work.x and choice.y+52<=work.y:return n
	return 0

func _first_window()->void:
	if not OS.has_feature("windows") or DisplayServer.get_name()=="headless":return
	var window:=_host.get_window()
	if window==null or window.mode!=Window.MODE_WINDOWED:return
	if window.size!=RESOLUTIONS[0] or "--resolution" in OS.get_cmdline_args():return
	var area:=DisplayServer.screen_get_usable_rect(window.current_screen)
	if area.size.x<1 or area.size.y<1 or not area.intersects(Rect2i(window.position,window.size)):return
	var chosen:Vector2i=RESOLUTIONS[suitable_window(area.size)]
	if chosen==window.size:return
	window.size=chosen
	window.position=area.position+(area.size-chosen)/2

func _resolution_index()->int:
	var value:Variant=prefs.get_value("video","resolution",-1)
	if value is int and value>=0 and value<RESOLUTIONS.size():return value
	if is_instance_valid(_host) and _host.get_window():
		var actual:=RESOLUTIONS.find(_host.get_window().size)
		if actual>=0:return actual
	return 0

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

# Indices 0–3 are stored in existing R35 files. A user-sized window
# is a readout, not a new preset. Never persist the transient row.
func _show_window_size(control:OptionButton)->void:
	if not is_instance_valid(control) or not is_instance_valid(_host):return
	var win:=_host.get_window()
	if win==null:return
	var actual:=win.size
	var preset:=RESOLUTIONS.find(actual)
	if control.disabled or win.mode==Window.MODE_FULLSCREEN:
		preset=_resolution_index()
	if preset<0:
		if control.item_count==RESOLUTIONS.size():
			control.add_item("")
			control.set_item_disabled(RESOLUTIONS.size(),true)
		preset=RESOLUTIONS.size()
		control.set_item_text(preset,"%d × %d　当前"%[actual.x,actual.y])
	elif control.item_count>RESOLUTIONS.size():
		control.remove_item(RESOLUTIONS.size())
	control.select(preset)

func _show()->void:
	var body:VBoxContainer=_host._open_ledger("电脑设置",PANEL_NAME,Vector2(570,0))
	body.get_parent().add_theme_stylebox_override("panel",Parchment.paper())
	var rows:VBoxContainer=_host._ledger_rows(body,340)
	_open_keys=_host._menu_button(rows,"按键设置",route.open_sheet,34)
	_open_keys.name="OpenKeySettings"
	_open_keys.tooltip_text="更换键盘主键、副键和手柄按键。"
	if _host.page in ["title","play"]:
		_editor=_host._menu_button(rows,"内容编辑",_host._open_content_editor,34)
		_editor.name="OpenEditor"
		_editor.focus_neighbor_top=_editor.get_path_to(_open_keys)
		_open_keys.focus_neighbor_bottom=_open_keys.get_path_to(_editor)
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
	resolution.name="WindowSize"
	resolution.disabled=fullscreen
	var win:=_host.get_window()
	var readout:=_show_window_size.bind(resolution)
	readout.call()
	win.size_changed.connect(readout)
	resolution.tree_exiting.connect(func():
		if is_instance_valid(win) and win.size_changed.is_connected(readout):
			win.size_changed.disconnect(readout))
	mode.item_selected.connect(func(index:int):
		resolution.disabled=index==1
		_change("video","fullscreen",index==1)
		readout.call_deferred())
	resolution.item_selected.connect(func(index:int):
		if index<0 or index>=RESOLUTIONS.size():return
		_change("video","resolution",index)
		readout.call_deferred())
	var renderer=preload("res://hd/bank.gd")
	var view=_host.hd_view
	var hd_row:=_row(rows,"画面风格")
	var edition:=Button.new()
	edition.name="Illustration"
	edition.custom_minimum_size=Vector2(235,34)
	edition.tooltip_text="点击或按确定切换，所有存档共用。也可按 F8。"
	hd_row.add_child(edition)
	var steps_row:=_row(rows,"行走小人")
	var steps:=OptionButton.new()
	steps.name="TownSprites"
	for key in ["圆身短靴","原有像素","初版手绘"]:steps.add_item(key)
	steps.tooltip_text="主角、路人和店内人物一起切换画风。行走节奏和落脚点保留。"
	steps_row.add_child(steps)
	steps.item_selected.connect(view.choose_walkers)
	var portrait_row:=_row(rows,"人物头像")
	var faces:=OptionButton.new()
	faces.name="CharacterPortraits"
	for art_id:int in renderer.PAINT_ORDER:faces.add_item(renderer.PAINT_NAMES[art_id],art_id)
	faces.tooltip_text="F 为航海绘本。切换头像不影响行走小人。"
	portrait_row.add_child(faces)
	faces.item_selected.connect(func(idx:int):view.choose_faces(faces.get_item_id(idx)))
	var proofs=HBoxContainer.new()
	proofs.name="FaceSamples"
	proofs.add_theme_constant_override("separation",3)
	portrait_row.add_child(proofs)
	var distinct=["joao","catalina","otto"]
	if _host.game and _host.game.captain_id not in distinct and renderer.ROUND.data.faces.has("captains/"+str(_host.game.captain_id)):
		distinct[2]=_host.game.captain_id
	for name_id in distinct:
		var sample:=TextureRect.new()
		sample.set_meta(&"hd_swatch",name_id)
		sample.name=name_id
		sample.custom_minimum_size=Vector2(40,48)
		sample.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		sample.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		sample.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sample.mouse_filter=Control.MOUSE_FILTER_IGNORE
		proofs.add_child(sample)
	var extra_row:=_row(rows,"试绘图")
	var boat:=CheckButton.new()
	boat.name="PaintFleet"
	boat.text="海战舰船"
	boat.tooltip_text="在海战棋盘上显示全部 74 种船的六向手绘图。关闭后使用像素船。"
	boat.toggled.connect(func(enabled:bool):view.choose_book(enabled,true))
	extra_row.add_child(boat)
	var book:=CheckButton.new()
	book.name="PaintDiscoveries"
	book.text="发现物"
	book.tooltip_text="切换航海资料馆与发现报告中的八幅插画。"
	book.toggled.connect(func(enabled:bool):view.choose_book(enabled,false))
	extra_row.add_child(book)
	var sea_row:=_row(rows,"海面风格")
	var sea:=OptionButton.new()
	sea.name="SeaSurface"
	for i in renderer.SEA_CODES.size():sea.add_item(renderer.SEA_CODES[i]+"　"+preload("res://hd/ocean.gd").DESC[i])
	sea.tooltip_text="F7 切换海面。默认 E2 群青轻浪。E3 细浪柔和，E4 近岸明亮，E5 长浪起伏。航速和天气不变。"
	sea_row.add_child(sea)
	var cues_row:=_row(rows,"海上风向")
	var cues:=OptionButton.new()
	cues.name="WindAtSea"
	for key in ["隐藏","只显示风向盘","风向盘和风纹"]:cues.add_item(key)
	cues.tooltip_text="红针指向风吹去的方向，亮点表示风力。无风时收起罗盘。"
	cues_row.add_child(cues)
	cues.item_selected.connect(view.choose_cues)
	var emblem_row:=_row(rows,"海战标记")
	var emblem:=OptionButton.new()
	emblem.name="SignalStyle"
	for item in ["原式方框","金角小旗","双色浮标"]:emblem.add_item(item)
	emblem.tooltip_text="手绘舰船开启后可选。小旗和浮标会在选中敌舰时显示船况。十字代表旗舰，数字代表僚舰。"
	emblem.item_selected.connect(view.choose_tactical_ink)
	emblem_row.add_child(emblem)
	var search_row:=_row(rows,"登船查验")
	var cabin:=OptionButton.new()
	cabin.name="CargoHold"
	for item in ["跟随下舱","留在甲板"]:cabin.add_item(item)
	cabin.tooltip_text="李光缙与新八郎在福州查船的演出。下次进入这场戏时生效。"
	cabin.item_selected.connect(view.choose_cabin)
	search_row.add_child(cabin)
	var clues_row:=_row(rows,"长崎拓样")
	var detail:=OptionButton.new()
	detail.name="RubbingDetail"
	for item in ["手中展示","附侧边放大图"]:detail.add_item(item)
	detail.tooltip_text="在长崎对照两条船时，侧边可放大钉眼和旗角纹样。"
	detail.item_selected.connect(view.choose_detail)
	clues_row.add_child(detail)
	var clock_row=_row(rows,"航海天色")
	var sun:=OptionButton.new()
	sun.name="SeaDawn"
	for key in view.SEA_LIGHT:sun.add_item(key)
	sun.tooltip_text="航行时一天过得很快。柔和昼夜只让天色略有变化。固定白昼适合长途航行，完整昼夜可见夜间灯火。F9 指定时段时优先预览。"
	clock_row.add_child(sun)
	var light_row=_row(rows,"光照预览")
	var hour:=OptionButton.new()
	hour.name="HarbourSun"
	for key in view.LIGHT_NAMES:hour.add_item(key)
	hour.tooltip_text="F9 仅预览画面。读时钟、开门、住宿和事件都遵照游戏内时间。重启时恢复自动。"
	light_row.add_child(hour)
	var style_row:=_row(rows,"像素滤镜")
	var style:=OptionButton.new()
	style.name="PixelStyle"
	for title:String in _host.PixelDisplay.NAMES:style.add_item(title)
	style.select(_host.PixelDisplay.KINDS.find(_host.display_style))
	style.tooltip_text="MD 原色统一像素色阶。MD 淡扫描线在原色上增加细横纹。"
	style.item_selected.connect(_host._select_display)
	style_row.add_child(style)
	var refresh_display=func():
		if not is_instance_valid(edition):return
		edition.text="高清　→　切换至原版像素" if renderer.on else "原版像素　→　切换至高清"
		style.disabled=renderer.on
		faces.disabled=not renderer.on
		boat.disabled=not renderer.on
		book.disabled=not renderer.on
		boat.set_pressed_no_signal(renderer.paint_battle)
		book.set_pressed_no_signal(renderer.paint_finds)
		faces.select(faces.get_item_index(renderer.face_index()))
		for sample in proofs.get_children():
			var subject:String="captains/"+str(sample.get_meta(&"hd_swatch"))
			var paint=preload("res://hd/portraits.gd").sample(subject) if renderer.on and renderer.illustrated_faces else null
			sample.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if paint else CanvasItem.TEXTURE_FILTER_NEAREST
			sample.texture=paint if paint else load("res://art/"+subject+".png")
		steps.disabled=not renderer.on
		steps.select(renderer.walk_index())
		sea.disabled=not renderer.on
		cues.disabled=not renderer.on
		cues.select(renderer.cues)
		emblem.disabled=not renderer.on or not renderer.paint_battle
		emblem.select(renderer.tactics_ink)
		cabin.disabled=not renderer.on
		cabin.select(renderer.hold_style)
		detail.disabled=not renderer.on
		detail.select(renderer.rubbing_style)
		sun.disabled=not renderer.on
		sun.select(renderer.sea_light)
		hour.disabled=not renderer.on
		sea.select(renderer.ocean)
		hour.select(renderer.period+1)
	edition.pressed.connect(func():view.render_mode(not renderer.on,false))
	sea.item_selected.connect(func(idx:int):view.choose_surface(idx,false))
	sun.item_selected.connect(func(idx:int):view.choose_light(idx))
	hour.item_selected.connect(func(idx:int):view.preview_hour(idx-1,false))
	view.display_changed.connect(refresh_display)
	edition.tree_exiting.connect(func():
		if is_instance_valid(view) and view.display_changed.is_connected(refresh_display):
			view.display_changed.disconnect(refresh_display))
	refresh_display.call()
	var separator := HSeparator.new()
	separator.custom_minimum_size.y = 4
	rows.add_child(separator)
	_audio_edition(rows, "音乐版本", "Soundtrack", "soundtrack", Music.SOUNDTRACKS,
		_host.music.soundtrack, "高清原声", "仅切换背景音乐，住宿曲跟随音效版本。")
	_audio_edition(rows, "音效版本", "EffectsEdition", "effects_edition", Music.EFFECT_MIXES,
		_host.music.effect_mix, "柔和混音", "柔和混音使用高清住宿曲，住宿、驻扎和登陆音量减半。MD 原版使用原版采样。")
	_audio_row(rows,"音乐音量","music",_host.music.muted)
	_audio_row(rows,"音效音量","effects",_host.music.sfx_muted)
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
	_notice=_host._ledger_text(rows,"",16)
	_notice.visible=false
	_host._ledger_back(body)
	var back := body.get_child(-1) as Button
	_open_keys.focus_neighbor_top=_open_keys.get_path_to(back)
	back.focus_neighbor_bottom=back.get_path_to(_open_keys)
	if is_instance_valid(_editor):
		mode.focus_neighbor_top=mode.get_path_to(_editor)
		_editor.focus_neighbor_bottom=_editor.get_path_to(mode)
	keys_applied(false)
	_open_keys.grab_focus()

func keys_applied(applied:=true):
	if not is_instance_valid(_open_keys):return
	if applied:_open_keys.text="按键设置　已保存"
	if is_instance_valid(_editor):
		_editor.text=("本局编辑　" if _host.page=="play" else "内容编辑　")+Layout.hint(self,"editor")
	for node in _host._port_popup.find_children("*","Control",true,false):
		if not node.has_meta("key_tip") and node.tooltip_text.contains("F"):
			node.set_meta("key_tip",node.tooltip_text)
		if node.has_meta("key_tip"):
			var tip:String=node.get_meta("key_tip")
			for id in ["art","ocean","light"]:
				tip=tip.replace(Layout.label(Layout.KEYS[id][1]),"{"+id+"}")
			node.tooltip_text=tip.format({"art":Layout.hint(self,"art"),"ocean":Layout.hint(self,"ocean"),"light":Layout.hint(self,"light")})
	if _host.has_method("_refresh_input_hints"):_host._refresh_input_hints()

func _row(parent:VBoxContainer,label:String)->HBoxContainer:
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	parent.add_child(row)
	_host._ledger_text(row,label)
	return row

func _audio_edition(rows: VBoxContainer, label: String, control_name: String, key: String,
		choices: Array, current: String, first: String, hint: String) -> void:
	var row := _row(rows, label)
	var picker := OptionButton.new()
	picker.name = control_name
	picker.add_item(first)
	picker.add_item("MD 原版")
	picker.custom_minimum_size.x = 140
	picker.select(choices.find(current))
	picker.tooltip_text = hint
	picker.item_selected.connect(func(index: int): _change("audio", key, choices[index]))
	row.add_child(picker)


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
