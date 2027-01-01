extends Node
## Optional local art tour. The standard launch instantiates the original
## opening scene with no overlay, shortcuts, changed location or sample state.
## Selecting a second stop deliberately creates a fresh sample, never a warp
## or a save edit. Visual settings are the only shared preview preferences.
const Opening=preload("res://opening.tscn")
const Game=preload("res://joao_opening.gd")
const Art=preload("res://hd/bank.gd")
const Faces=preload("res://hd/portraits.gd")
const Sea=preload("res://hd/ocean.gd")
const DISTRICTS={
	"ming":"大明","japan":"日本","joseon":"朝鲜","ryukyu":"琉球","annam":"安南",
	"malay":"南洋","india":"印度","gulf":"阿拉伯海","swahili":"东非",
	"westafrica":"西非","maghreb":"北非","ottoman":"奥斯曼","aegean":"希腊与黑海",
	"iberia":"伊比利亚","adriatic":"地中海","channel":"英法沿岸","hanse":"汉萨沿岸",
	"nordic":"北欧","caribbean":"新大陆","california":"加利福尼亚"
}
const FONT=preload("res://fonts/ChillBitmap16.res")
const TEST_FOLDER="user://visits"
const GOLD=Color("6d4222")
const INK=Color("422618")
var opened=false
var touring=false
var jumping=false
var district=0
var port="port_135"
var stops:Dictionary={}
var host
var card:Control
var city_buttons=[]
var names:Label
var area_buttons=[]
var sea_buttons=[]
var last_focus
var overlay
var current=""

static func port_group(key:String):
	return Faces.locale(key)
func _ready():
	if "--fleet" in OS.get_cmdline_user_args():
		set_process_input(false)
		add_child(preload("res://hd/ship_almanac.gd").new())
		return
	touring="--tour" in OS.get_cmdline_user_args()
	if not touring:
		set_process_input(false)
		get_tree().change_scene_to_packed.call_deferred(Opening)
		return
	for d in DISTRICTS:stops[d]=[]
	for key in Art.TOWNS.data:
		var area=port_group(key)
		stops[area].append(key)
	# Start at the first hand-painted location so the style comparison
	# can be made without tutorials or late-game saves.
	stops.ming.erase("port_135")
	stops.ming.push_front("port_135")
	var error=DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_FOLDER))
	if error!=OK:
		push_error("无法建立独立游览目录，已中止游览。")
		get_tree().quit(1)
		return
	var landing="port_135"
	if "--wake" in OS.get_cmdline_user_args():landing="sea"
	for op in OS.get_cmdline_user_args():
		if op.begins_with("--visit=") and Art.TOWNS.data.has(op.substr(8)):landing=op.substr(8)
	_change(landing,-1)
func _input(event):
	if not touring or jumping:return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_F10:
			get_viewport().set_input_as_handled()
			choose(not opened)
			return
		if opened:
			if event.keycode==KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				choose(false)
			elif event.keycode in [KEY_PAGEUP,KEY_PAGEDOWN,KEY_Q,KEY_E]:
				var offset=-1 if event.keycode in [KEY_PAGEUP,KEY_Q] else 1
				select_region(posmod(district+offset,DISTRICTS.size()),false)
				get_viewport().set_input_as_handled()
	if opened and event is InputEventJoypadButton and event.pressed:
		if event.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
			select_region(posmod(district+(1 if event.button_index==JOY_BUTTON_RIGHT_SHOULDER else -1),DISTRICTS.size()),false)
			get_viewport().set_input_as_handled()
		elif event.button_index==JOY_BUTTON_A:
			choose(false)
			get_viewport().set_input_as_handled()
		elif event.button_index==JOY_BUTTON_B:
			var target=get_viewport().gui_get_focus_owner()
			if target is Button and overlay.is_ancestor_of(target):
				target.pressed.emit()
				get_viewport().set_input_as_handled()

func choose(on):
	if jumping or opened==on or not is_instance_valid(host):return
	opened=on
	if on:
		last_focus=get_viewport().gui_get_focus_owner()
		host.process_mode=Node.PROCESS_MODE_DISABLED
		if overlay==null:draw_book()
		overlay.show()
		select_region(district)
	else:
		overlay.hide()
		host.process_mode=Node.PROCESS_MODE_INHERIT
		if is_instance_valid(last_focus) and last_focus.is_visible_in_tree():last_focus.grab_focus()

func request(next_port:String,style:int=-1):
	if jumping:return
	jumping=true
	call_deferred("_change",next_port,style)

func _change(next_port:String,style:int):
	jumping=true
	opened=false
	if is_instance_valid(overlay):overlay.hide()
	if is_instance_valid(host):
		host.slots.finish_sea_write()
		host.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	host=Opening.instantiate()
	host.display_style="native"
	host.slots.directory=TEST_FOLDER
	add_child(host)
	if is_instance_valid(overlay):move_child(host,0)
	host._clear(host._column)
	host.display_style="native"
	host._pixels.select("native")
	host.md_ui.switch(true)
	var view=host.hd_view
	var sea=next_port=="sea"
	if style>=0:
		view.render_mode(true,false)
		view.choose_surface(style,false)
	var g=Game.new()
	g.start_east("ming")
	g.generate_new_treasure_layout(1849)
	g.notes.visit(g)
	host.game=g
	host.page="play"
	host._street_facing="down"
	current=next_port
	if sea:
		g.seville_tick=19
		var steps=g.facility_steps()[3]
		g.act("door_3")
		host.street_cell=steps
		g.act("sail")
		host._render()
		await get_tree().process_frame
		await get_tree().process_frame
		host._apply_action("confirm_sail","",8,0)
		await get_tree().process_frame
		await get_tree().process_frame
		view._show_choice("泉州外海    F7 切换海面    F10 选港")
	else:
		district=DISTRICTS.keys().find(port_group(next_port))
		port=next_port
		var info=Art.town(port)
		var cell=info.doors.get("0",info.doors["3"])
		g._departed=true
		g.east.step=5 if port=="lisbon" else 8
		g.east.choices="00000" if port=="lisbon" else "00000000"
		g.court.rank=1
		g.location="square" if port=="lisbon" else port
		g.seville_tick=22
		host.street_cell=Vector2i(int(cell[0]),int(cell[1]))
		host._render()
		if is_instance_valid(host.port_ui):host.port_ui._update_world_camera(true)
		await get_tree().process_frame
		if is_instance_valid(host.port_ui):host.port_ui._update_world_camera(true)
		view._show_choice(str(info.name)+"    F8 画面    F9 时辰    F10 选港")
	print("ART_TOUR_READY ",next_port," ",g.location," ",host.slots.directory)
	jumping=false

func letter(text:String,xx,yy,length,height,ink:Color=INK,size:int=16,alignment=HORIZONTAL_ALIGNMENT_LEFT):
	var label=Label.new()
	label.add_theme_font_override("font",FONT)
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",ink)
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment=alignment
	label.text=text
	label.position=Vector2(xx,yy)
	label.size=Vector2(length,height)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	card.add_child(label)
	return label
func line(xx,yy,width,height,ink=GOLD):
	var mark=ColorRect.new()
	mark.color=ink
	mark.size=Vector2(width,height)
	mark.position=Vector2(xx,yy)
	mark.mouse_filter=Control.MOUSE_FILTER_IGNORE
	card.add_child(mark)
func button(text,xx,yy,width,height,ink,fn):
	var item=Button.new()
	item.position=Vector2(xx,yy)
	item.size=Vector2(width,height)
	item.add_theme_font_override("font",FONT)
	item.add_theme_font_size_override("font_size",16)
	item.add_theme_color_override("font_color",ink)
	item.add_theme_color_override("font_hover_color",Color("fff1c8"))
	item.add_theme_color_override("font_focus_color",Color("fff1c8"))
	item.add_theme_color_override("font_pressed_color",Color("fff1c8"))
	item.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	item.text=text
	for state in ["normal","hover","focus","pressed","hover_pressed"]:
		var panel=StyleBoxFlat.new()
		panel.bg_color=Color.TRANSPARENT if state=="normal" else Color("90402a")
		panel.set_corner_radius_all(2)
		panel.set_content_margin_all(1)
		item.add_theme_stylebox_override(state,panel)
	if fn.is_valid():item.pressed.connect(fn)
	card.add_child(item)
	return item
func halt():
	choose(false)
func draw_book():
	overlay=CanvasLayer.new()
	overlay.layer=160
	add_child(overlay)
	var shade=ColorRect.new()
	shade.color=Color("120e0ac9")
	overlay.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card=Control.new()
	shade.add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.offset_left=-411
	card.offset_top=-234
	card.offset_right=411
	card.offset_bottom=234
	var bg=Panel.new()
	var skin=preload("res://hd/paper.gd").new()
	var sheet=Art.load_sheet("parchment")
	if sheet:bg.add_theme_stylebox_override(&"panel",skin.adapt(StyleBoxTexture.new(),sheet))
	bg.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	bg.size=card.size
	bg.mouse_filter=Control.MOUSE_FILTER_IGNORE
	card.add_child(bg)
	var red=Color("903725")
	var warm=Color("815231")
	letter("列港巡览",36,17,150,44,red,32)
	letter("选择港口或海面后开始一次新的游览",207,25,449,29,warm)
	button("回到当前画面",665,22,133,32,red,halt)
	line(28,66,766,2)
	line(28,70,766,1)
	letter("地区",36,78,110,26,red)
	names=letter("",338,78,423,26,red)
	line(311,87,1,249,Color("a17338"))
	for i in DISTRICTS.size():
		var id=DISTRICTS.keys()[i]
		area_buttons.append(button(DISTRICTS[id],30+(i/10)*141,106+(i%10)*24,133,23,INK,select_region.bind(i,false)))
	for i in 15:
		city_buttons.append(button("",331+(i/5)*153,110+(i%5)*45,148,38,INK,go_port.bind(i)))
	line(28,355,766,1)
	letter("出海",36,368,96,26,red)
	var spacing := floori(700.0 / Art.SEA_CODES.size())
	for i in Art.SEA_CODES.size():
		var index:String=Art.SEA_CODES[i]
		var opt=button(index+"\n"+Sea.DESC[i],96+i*spacing,359,spacing-4,44,INK,request.bind("sea",i))
		opt.add_theme_constant_override("line_spacing",0)
		sea_buttons.append(opt)
	line(28,407,766,1)
	letter("Q / E 换地区    方向键选择    回车进入    Esc 返回",34,414,653,33,warm)
	letter("游览单独存档",551,414,136,33,warm,16,HORIZONTAL_ALIGNMENT_RIGHT)
func go_port(index:int):
	var port_names=stops[DISTRICTS.keys()[district]]
	if index<port_names.size():request(port_names[index])
func select_region(next:int,focus_town:bool=true):
	district=next
	var d=DISTRICTS.keys()[district]
	var list=stops[d]
	names.text=DISTRICTS[d]+"     "+str(list.size())+" 港"
	for i in area_buttons.size():
		var btn=area_buttons[i]
		btn.text=("◆ " if i==next else "")+DISTRICTS.values()[i]
		btn.add_theme_color_override("font_color",Color("893520") if i==next else INK)
	for i in city_buttons.size():
		var btn=city_buttons[i]
		btn.visible=i<list.size()
		if btn.visible:btn.text=Art.TOWNS.data[list[i]].name
	var start=0
	if list.has(port):start=list.find(port)
	if focus_town:
		if current=="sea" and district==DISTRICTS.keys().find(port_group(port)) and port!="":sea_buttons[Art.ocean].grab_focus()
		else:city_buttons[start].grab_focus()
	else:area_buttons[next].grab_focus()
