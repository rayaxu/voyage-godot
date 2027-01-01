extends CanvasLayer
## Modal, local draft. No action is rebound until the player applies it.
const Layout=preload("res://voyage_layout.gd")
const Paper=preload("res://interior_ui/scripts/md_parchment.gd")
const Type=preload("res://fonts/md_type.gd")
const Book=preload("res://hd/artbook.gd")
const Tiles=preload("res://md_counter_tiles.gd")
const INK:=Color("392311")
const FADE:=Color("775638")
const RED:=Color("8d2616")
const FOREST:=Color("245341")
const PAD:=4
const WAIT:=12
const SIZE:=Vector2(688,494)
var route
var return_to
var old_pause:=false
var leaving:=false
var paper:Control
var heading:Label
var note:Label
var box:Control
var footer:Control
var tabs:=[]
var grid:=[]
var column:=0
var row:=1
var page:=0
var data:Dictionary
var selected:String
var selected_slot:=0
var mode:="edit"
var dim:Control
var answers:=[]
var response:=0
var pending:=Callable()
var count:Label
var until:=0
var stick:=Vector2.ZERO
var stick_axis:=Vector2i.ZERO
var repeat_at:=0
var labels:={}
var status:Label
var warning_until:=0

func _ready():
	layer=116
	process_mode=Node.PROCESS_MODE_ALWAYS
	data=route.values.duplicate(true)
	old_pause=get_tree().paused
	get_tree().paused=true
	var shade:=ColorRect.new()
	shade.name="Shade"
	shade.color=Color(0.05,0.025,0.01,0.69)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paper=_paper(shade,SIZE)
	var seal:=TextureRect.new()
	seal.position=Vector2(27,16)
	seal.size=Vector2(27,27)
	seal.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	seal.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	seal.texture=Book.printed("token/nav",Tiles.texture("nav"))
	seal.mouse_filter=Control.MOUSE_FILTER_IGNORE
	paper.add_child(seal)
	heading=_text(paper,"按键设置",62,16,156,26,RED)
	status=_text(paper,"",230,16,430,26,FADE,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in Layout.GROUPS.size():
		var tab=_btn(paper,Layout.GROUPS[i],24+128*i,51,128,30,_page.bind(i))
		tab.name="Tab"+str(i)
		tab.focus_entered.connect(_at.bind(0,i))
		tabs.append(tab)
	_rule(paper,24,81,640,Color("976239"))
	box=_area(paper,24,85,640,332)
	_rule(paper,24,419,640,Color("976239"))
	note=_text(paper,"",24,421,640,26,FADE,HORIZONTAL_ALIGNMENT_CENTER)
	footer=_area(paper,24,448,640,30)
	_page(0)
	if route.notice:notice(route.notice,RED)

func _exit_tree():
	if not leaving:get_tree().paused=old_pause

func detach():
	if leaving:return
	leaving=true
	hide()
	get_tree().paused=old_pause
	if is_instance_valid(route):
		route.sheet=null
		if is_instance_valid(return_to) and return_to.is_inside_tree() and return_to.is_visible_in_tree():
			return_to.grab_focus()
	queue_free()

func _area(parent,x,y,w,h):
	var c:=Control.new()
	c.position=Vector2(x,y)
	c.size=Vector2(w,h)
	c.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c

func _paper(parent,sz):
	var c:=Panel.new()
	c.add_theme_stylebox_override("panel",Paper.paper())
	c.size=sz
	parent.add_child(c)
	c.set_anchors_preset(Control.PRESET_CENTER)
	c.offset_left=-sz.x*0.5
	c.offset_top=-sz.y*0.5
	c.offset_right=sz.x*0.5
	c.offset_bottom=sz.y*0.5
	return c

func _rule(parent,x,y,w,colour):
	var c:=ColorRect.new()
	c.color=colour
	c.position=Vector2(x,y)
	c.size=Vector2(w,1)
	c.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)

func _text(parent,text,x,y,w,h,tint:=INK,align:=HORIZONTAL_ALIGNMENT_LEFT):
	var c:=Label.new()
	Type.apply(c)
	c.text=text
	c.add_theme_color_override("font_color",tint)
	c.horizontal_alignment=align
	c.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	c.clip_text=true
	c.mouse_filter=Control.MOUSE_FILTER_IGNORE
	c.position=Vector2(x,y)
	c.size=Vector2(w,h)
	parent.add_child(c)
	return c

func _skin(bg:Color,edge:=Color.TRANSPARENT):
	var s:=StyleBoxFlat.new()
	s.bg_color=bg
	if edge.a>0:
		s.set_border_width_all(1)
		s.border_color=edge
	return s

func _tint(b,fill:Color,tint:Color):
	var active=_skin(Color("f8dd95"),Color("8e411d"))
	b.add_theme_stylebox_override("normal",_skin(fill))
	b.add_theme_color_override("font_color",tint)
	for state in ["hover","pressed","hover_pressed","focus"]:
		b.add_theme_stylebox_override(state,active)
		b.add_theme_color_override("font_"+state+"_color",RED)

func _btn(parent,title,x,y,w,h,action):
	var b:=Button.new()
	Type.apply(b)
	b.text=title
	b.clip_text=true
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.set_meta("own_focus_style",true)
	b.position=Vector2(x,y)
	b.size=Vector2(w,h)
	_tint(b,Color("72480d15"),INK)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _empty(parent):
	for c in parent.get_children():
		parent.remove_child(c)
		c.queue_free()

func _page(idx:int,at:=1,col:=0):
	page=posmod(idx,Layout.GROUPS.size())
	_empty(box)
	_empty(footer)
	labels.clear()
	grid=[tabs]
	for i in tabs.size():
		_tint(tabs[i],RED if i==page else Color("81541712"),Color("fff3c9") if i==page else INK)
		var suffix="  *" if Layout.PAGES[i].any(func(id):return id!="" and data[id]!=route.values[id]) else ""
		tabs[i].text=Layout.GROUPS[i]+suffix
	var gamepad:=page==PAD
	var thirds:bool=not gamepad and Layout.PAGES[page].any(func(id):return id!="" and data[id].size()==3)
	var width:=144 if thirds else 202
	var start:=640-(3 if thirds else 2)*width
	if gamepad:
		for i in 2:
			_text(box,"操作",i*328+10,0,116,24,FADE)
			_text(box,"手柄按键",i*328+152,0,159,24,FADE,HORIZONTAL_ALIGNMENT_CENTER)
		_rule(box,0,24,312,Color("9f7546a0"))
		_rule(box,328,24,312,Color("9f7546a0"))
	else:
		_text(box,"操作",12,0,150,24,FADE)
		for i in (3 if thirds else 2):
			_text(box,["主键","副键","附加键"][i],start+i*width,0,width,24,FADE,HORIZONTAL_ALIGNMENT_CENTER)
		_rule(box,0,24,640,Color("9f7546a0"))
	for i in 10:
		var id:String=Layout.PAGES[page][i]
		if id=="":continue
		var y=27+30*i
		grid.append([])
		if gamepad:
			for j in 2:
				var act:String=Layout.PAGES[page][i+10*j]
				_row_title(act,10+j*328,y,139)
				_cell(act,0,j*328+152,y,160,grid.size()-1)
		else:
			_row_title(id,12,y,start-18)
			for j in data[id].size():
				_cell(id,j,start+j*width+3,y,width-6,grid.size()-1)
	var titles=["清除按键", "恢复手柄" if gamepad else "恢复键盘", "返回", "应用"]
	var methods=[_clear_slot,_defaults,back,_apply]
	if gamepad:
		titles.insert(1,"互换确认与取消")
		methods.insert(1,_swap)
	grid.append([])
	var foot_width:=int(640/titles.size())
	for i in titles.size():
		var b=_btn(footer,titles[i],i*foot_width,0,foot_width-4,29,methods[i])
		b.name=["Clear","Swap","Default","Return","Apply"][i if gamepad or i==0 else i+1]
		if i==titles.size()-1:_tint(b,FOREST,Color("fff4ce"))
		b.focus_entered.connect(_at.bind(grid.size()-1,i))
		grid.back().append(b)
	var shortcuts="Ctrl + S 保存　　PgUp / PgDn 翻页"
	if gamepad:shortcuts=_pad_hint("start")+" 选中应用　　"+_pad_hint("previous")+" / "+_pad_hint("following")+" 翻页"
	status.text=("尚未应用　　" if data!=route.values else "")+shortcuts
	status.add_theme_color_override("font_color",RED if data!=route.values else FADE)
	_select(at,col)

func _row_title(id,x,y,w):
	var title=Layout.title(id)
	labels[id]=_text(box,title,x,y,w,27,INK)

func _cell(id,slot,x,y,w,r):
	var b=_btn(box,Layout.label(data[id][slot],page==PAD),x,y,w,27,_capture.bind(id,slot))
	b.name=id+"_"+str(slot)
	b.set_meta("action",id)
	b.set_meta("slot",slot)
	var changed=slot>=route.values[id].size() or data[id][slot]!=route.values[id][slot]
	var ink=FOREST if changed else FADE if data[id][slot]==Layout.NONE else INK
	_tint(b,Color("30754e29") if changed else Color("8c550f16"),ink)
	b.focus_entered.connect(_at.bind(r,grid[r].size()))
	b.tooltip_text=_help(id)
	grid[r].append(b)

func _pad_hint(id):
	return Layout.label(route.values[id][0],true).get_slice(" / ",0)

func _help(id):
	if Layout.KEYS.has(id):return Layout.KEYS[id][3]
	var command=Layout.PAD[id][2]
	if command!="":return "可选　"+str(Layout.KEYS[command][3])
	return "左摇杆控制移动，右摇杆控制指针。可绑定扳机和摇杆按键。"

func _select(r:int,c:int):
	r=posmod(r,grid.size())
	c=clampi(c,0,grid[r].size()-1)
	grid[r][c].grab_focus()
	_at(r,c)

func _at(r:int,c:int):
	if mode!="edit" or leaving:return
	row=r
	column=c
	var b=grid[r][c]
	for key in labels:labels[key].add_theme_color_override("font_color",INK)
	if r==0:
		notice("选中分类后按确定，或直接翻页。")
		return
	if r==grid.size()-1:
		match b.name:
			&"Clear":
				if labels.has(selected):labels[selected].add_theme_color_override("font_color",RED)
				notice("清除「%s」的 %s。"%[Layout.title(selected),Layout.label(data[selected][selected_slot],page==PAD)])
			&"Default":notice("只恢复手柄，键盘配置不变。" if page==PAD else "恢复全部键盘操作，手柄配置不变。")
			&"Swap":notice("互换手柄确认与取消，其他按键保持不变。")
			&"Return":notice("返回游戏设置。尚未应用的改动可以放弃。")
			&"Apply":notice("保存键盘与手柄配置，所有船长共用。")
		return
	selected=b.get_meta("action")
	selected_slot=b.get_meta("slot")
	labels[selected].add_theme_color_override("font_color",RED)
	notice(_help(selected))

func notice(text,tint:=FADE):
	note.text=text
	note.add_theme_color_override("font_color",tint)

func _step(x:int,y:int):
	if mode=="confirm":
		response=1-response
		answers[response].grab_focus()
	elif mode=="edit":
		if y:
			var r:=posmod(row+y,grid.size())
			var c:=column
			if r==0:c=page
			elif row==0:c=0 if y>0 else grid.back().size()-1
			elif row==grid.size()-1:c=0 if page!=PAD else int(column>1)
			elif r==grid.size()-1:c=grid.back().size()-1
			_select(r,c)
		elif x:
			_select(row,posmod(column+x,grid[row].size()))
	route.host.music.menu_chime("ui_cursor")

func _mask():
	dim=ColorRect.new()
	dim.name="Question"
	dim.color=Color(0.09,0.04,0.01,0.62)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return _paper(dim,Vector2(568,156))

func _ask(title,text,accept,callback):
	mode="confirm"
	pending=callback
	var panel=_mask()
	_text(panel,title,25,21,518,27,RED,HORIZONTAL_ALIGNMENT_CENTER)
	_text(panel,text,25,52,518,31,INK,HORIZONTAL_ALIGNMENT_CENTER)
	_rule(panel,35,89,498,Color("987044aa"))
	answers=[_btn(panel,"取消",122,100,150,32,_dismiss),
		_btn(panel,accept,296,100,150,32,_agree)]
	answers[0].name="No"
	answers[1].name="Yes"
	response=0
	answers[0].grab_focus()

func _dismiss():
	if is_instance_valid(dim):
		dim.hide()
		dim.queue_free()
		dim=null
	pending=Callable()
	answers.clear()
	mode="edit"
	count=null
	_select(row,column)

func _agree():
	var action:=pending
	_dismiss()
	if action.is_valid():action.call()

func _apply():
	if not route.commit(data):
		notice("无法写入按键设置，原配置仍有效。请检查存档目录。",RED)
		return
	var host=route.host
	detach()
	var options=host.get_node_or_null("PCSettings")
	if is_instance_valid(options):options.keys_applied()

func back():
	if mode!="edit":
		_dismiss()
		return
	if route.values!=data:
		_ask("返回游戏设置","放弃尚未应用的按键改动？","放弃改动",detach)
	else:detach()

func interrupt():
	stick=Vector2.ZERO
	stick_axis=Vector2i.ZERO
	if mode!="edit":_dismiss()

func _defaults():
	_ask("恢复默认","恢复所有手柄按键？" if page==PAD else "恢复四页键盘按键？","恢复",_restore)

func _restore():
	var clean=Layout.defaults()
	for id in (Layout.PAD if page==PAD else Layout.KEYS):data[id]=clean[id]
	_page(page)
	notice("已恢复默认。选择「应用」保存。",FOREST)

func _swap():
	var before=data.cancel
	data.cancel=data.accept
	data.accept=before
	_page(PAD)
	notice("确认与取消已互换。选择「应用」保存。",FOREST)

func _clear_slot():
	if not selected:return
	if mode=="capture":_dismiss()
	var source_row=Layout.PAGES[page].find(selected)
	_select(1+source_row%10,int(source_row/10) if page==PAD else selected_slot)
	_offer(Layout.NONE)

func _offer(code):
	var result:=Layout.change(data,selected,selected_slot,code)
	if not result.has("layout"):
		notice(result.note,RED)
		return
	if result.confirm:
		_ask("按键已占用",result.confirm,"确认调整",_put.bind(result.layout))
	else:_put(result.layout)

func _put(layout):
	data=layout
	_page(page,row,column)
	notice("已修改「%s」。选择「应用」保存。"%Layout.title(selected),FOREST)

func _capture(id,slot):
	if mode!="edit":return
	var current=Layout.PAGES[page].find(id)
	_select(1+current%10,int(current/10) if page==PAD else slot)
	mode="capture"
	var panel=_mask()
	var heading_text="按下手柄按键" if page==PAD else "按下新的"+["主键","副键","附加键"][slot]
	_text(panel,Layout.title(id)+"　·　"+heading_text,20,20,528,28,RED,HORIZONTAL_ALIGNMENT_CENTER)
	count=_text(panel,"",15,50,538,32,INK,HORIZONTAL_ALIGNMENT_CENTER)
	warning_until=0
	until=Time.get_ticks_msec()+WAIT*1000
	_tick()
	_rule(panel,36,88,496,Color("987044aa"))
	_btn(panel,"取消",68 if page!=PAD else 124,99,132,32,_dismiss).name="CancelCapture"
	_btn(panel,"清除按键",218 if page!=PAD else 312,99,132,32,_clear_slot).name="ClearCapture"
	if page!=PAD:
		_btn(panel,"设为 Esc",368,99,132,32,_captured.bind(KEY_ESCAPE)).name="SetEscape"
	get_viewport().gui_release_focus()

func _captured(code):
	_dismiss()
	_offer(code)

func _tick():
	var t=until-Time.get_ticks_msec()
	if t<=0:
		_dismiss()
		notice("等待结束，未更改按键。")
		return
	if Time.get_ticks_msec()<warning_until:return
	count.text="Esc 或右键取消　·　退格清除　·　%d 秒"%ceili(t/1000.0)

func _accept():
	if mode=="edit":
		var b=grid[row][column]
		b.pressed.emit()
	elif mode=="confirm":answers[response].pressed.emit()

func on_key(raw:int,event:InputEventKey):
	if leaving:return
	if raw==KEY_ESCAPE:
		if not event.echo:back()
		return
	if mode=="capture":
		if event.echo:return
		warning_until=Time.get_ticks_msec()+1600
		if raw in [KEY_DELETE,KEY_BACKSPACE]:
			_clear_slot()
		elif page==PAD:
			count.text="请按手柄按钮，或用 Esc 取消。"
		elif event.ctrl_pressed or event.alt_pressed or event.meta_pressed or event.shift_pressed or not Layout.valid_key(raw):
			count.text="请使用单键。可选字母、数字、标点、方向键或功能键。"
		else:_captured(raw)
		return
	if mode=="edit" and raw==KEY_S and event.ctrl_pressed and not (event.alt_pressed or event.meta_pressed or event.shift_pressed or event.echo):
		_apply()
		return
	if event.ctrl_pressed or event.meta_pressed or event.alt_pressed:return
	var code=route.keyboard.get(raw,raw)
	# These navigation keys remain available inside the settings sheet
	# even after an unintended layout change.
	if raw in [KEY_ENTER,KEY_KP_ENTER,KEY_PAGEUP,KEY_PAGEDOWN,KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]:code=raw
	if event.echo and (mode!="edit" or code not in [KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT]):return
	match code:
		KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:_accept()
		KEY_ESCAPE:back()
		KEY_UP:_step(0,-1)
		KEY_DOWN:_step(0,1)
		KEY_LEFT:_step(-1,0)
		KEY_RIGHT:_step(1,0)
		KEY_PAGEDOWN,KEY_PAGEUP,KEY_TAB:
			if mode=="edit":_page(page+(-1 if code==KEY_PAGEUP or event.shift_pressed else 1))
		KEY_DELETE,KEY_BACKSPACE:
			if mode=="edit":_clear_slot()

func on_pad(raw:int):
	if leaving:return
	if mode=="capture":
		warning_until=Time.get_ticks_msec()+1600
		if page==PAD and Layout.PAD_NAMES.has(raw):_captured(raw)
		elif page!=PAD and route.buttons.get(raw)=="cancel":back()
		else:count.text="请选择支持的手柄按键。" if page==PAD else "请按键盘按键。"
		return
	match route.buttons.get(raw,""):
		"accept":_accept()
		"cancel":back()
		"pad_up":_step(0,-1)
		"pad_down":_step(0,1)
		"pad_left":_step(-1,0)
		"pad_right":_step(1,0)
		"previous":
			if mode=="edit":_page(page-1)
		"following":
			if mode=="edit":_page(page+1)
		"start":
			if mode=="edit":_select(grid.size()-1,grid.back().size()-1)

func on_axis(event):
	if event.axis not in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:return
	stick[event.axis]=event.axis_value
	var dir:=Vector2i.ZERO
	if absf(stick.x)>0.52 or absf(stick.y)>0.52:
		dir=Vector2i(int(signf(stick.x)),0) if absf(stick.x)>absf(stick.y) else Vector2i(0,int(signf(stick.y)))
	if dir!=stick_axis:
		stick_axis=dir
		repeat_at=Time.get_ticks_msec()+355
		if dir!=Vector2i.ZERO and mode!="capture":_step(dir.x,dir.y)

func _process(_delta):
	if leaving:return
	if mode=="capture":
		_tick()
	elif mode=="edit" and stick_axis!=Vector2i.ZERO and Time.get_ticks_msec()>=repeat_at:
		repeat_at=Time.get_ticks_msec()+145
		_step(stick_axis.x,stick_axis.y)
