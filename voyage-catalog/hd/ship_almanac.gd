extends Control
## The optional chart study has no campaign, save slots, or preference writes.
## Every view calls the normal renderer, including the animated outriggers.
const Art=preload("res://hd/bank.gd")
const F=preload("res://hd/flotilla.gd")
const Rig=preload("res://hd/sail_rig.gd")
const Sea=preload("res://hd/ocean.gd")
const Paper=preload("res://hd/paper.gd")
const LEDGER=preload("res://hd/keel_index.json")
const FONT=preload("res://fonts/NotoSansSC.ttf")
const PORTS={"data":[]}
const INK=Color("372414")
const BARK=Color("85471e")
const BROWN=Color("65442e")
const CARMIN=Color("8b2f18")
const GOLD=Color("f6ce83")
const WHITE=Color("fff2d8")
const ASH=Color("b5d1d4")
const NIGHT=Color("082231")
const TINT=Color("0a2638de")
const DIRS=["北","东北","东","东南","南","西南","西","西北"]
const GROUP=["全部","原版","地区与特订","衍生","桨船"]
const PAGE=8
const LEFT=256.
signal dismissed
var embedded=false
var circle_accept=true
var _preview_surface:int=Art.CLEAR_SEA
var _preview_hd:bool=true
const Helm=preload("res://regional_helm_sprites.gd")
const Hull=preload("res://data/lisbon_ship.png")
const Water=preload("res://art/naval/water.png")
var _leaving:=false
var voyage_model=null
var _chart_anchor=Vector2(940,484)
var sea=Sea.new()
var timer=0.
var selected="zhenghe_treasure"
var subset:Array=[]
var group=0
var bearing=2
var sec=0.
var auto_turn=false
var active=true
var pane=0
var chart_size=220.
var paper:StyleBox
var normal:=FontVariation.new()
var strong:=FontVariation.new()
var aim=Vector2(-999,-999)
var controls:Array=[]
var held=Vector2i.ZERO
var repeat=0.
var mode_width=960.
var mode_height=540.
var sway=Vector2.ZERO
var stamp=0
var pad_mode=false
var cursor:int:
	get:return subset.find(selected)
var pick:Dictionary:
	get:return LEDGER.data[selected]
func _ready():
	name="ShipAlmanac"
	if not embedded and Engine.max_fps==0:Engine.max_fps=60
	normal.base_font=FONT
	normal.variation_opentype={0x77676874:445}
	strong.base_font=FONT
	strong.variation_opentype={0x77676874:670}
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview_hd=Art.on if embedded else true
	if not embedded:Art.on=true
	for arg in OS.get_cmdline_user_args():
		if not embedded and arg.begins_with("--hull="):
			var code=arg.trim_prefix("--hull=")
			for key in LEDGER.data:
				if code==key or LEDGER.data[key].n==code:selected=key
	browse(0)
	var sheet=Art.load_sheet("parchment")
	if sheet:paper=Paper.new().adapt(StyleBoxTexture.new(),sheet,.141,26)
	sea.freeze=true
	sea.mount(self,false)
	sea.set_process(false)
	sea._process(0.)
	sea.shader_mat.set_shader_parameter("coast",false)
	sea.strength=.64
	sea.breeze=Vector2(.43,.9)
	sea.pulse_sky(0.,true)
	_surface()

func _surface():
	_preview_hd=Art.on
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if _preview_hd else CanvasItem.TEXTURE_FILTER_NEAREST
	sea.visible=_preview_hd
	if _preview_hd:sea.apply_surface(_preview_surface)

func browse(next:int):
	group=posmod(next,GROUP.size())
	subset.clear()
	for key in LEDGER.data:
		var item=LEDGER.data[key]
		if group==0 or item.kind==GROUP[group] or (group==4 and item.oars):subset.append(key)
	subset.sort_custom(func(a,b):return LEDGER.data[a].n<LEDGER.data[b].n)
	select_ship(selected if subset.has(selected) else subset[0])
func select_ship(key:String):
	if not subset.has(key):return
	selected=key
	if pane==2 and pick.base==selected:pane=1
	timer=0.
func turn(delta:int):
	auto_turn=false
	timer=0.
	bearing=posmod(bearing+delta,8)
func touch(key:String,n=0):
	match key:
		"ship":select_ship(subset[posmod(cursor+n,subset.size())])
		"jump":select_ship(subset[clampi(n,0,subset.size()-1)])
		"page":
			var total=ceili(float(subset.size())/PAGE)
			touch("jump",posmod(floori(float(cursor)/PAGE)+n,total)*PAGE+cursor%PAGE)
		"group":browse(group+n)
		"direction":turn(n-bearing)
		"wheel":turn(n)
		"auto":
			auto_turn=not auto_turn
			timer=0.
		"anchor":active=not active
		"duo":pane=(pane+1)%(2 if pick.base==selected else 3)
		"style":
			if not _preview_hd:return
			_preview_surface=Art.CLEAR_SEA+posmod(_preview_surface-Art.CLEAR_SEA+1,Art.SEA_CODES.size()-Art.CLEAR_SEA)
			sea.apply_surface(_preview_surface)
		"back":
			if pane>0:pane=0
			elif embedded:
				if not _leaving:
					_leaving=true
					dismissed.emit()
			else:get_tree().quit()
		_:return
	stamp+=1
	queue_redraw()
func swing(axis:Vector2i):
	if axis.x!=0:touch("wheel",axis.x)
	elif axis.y!=0:touch("ship",axis.y)
func _input(event):
	if embedded:
		get_viewport().set_input_as_handled()
		if _leaving:return
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			if Input.has_meta(&"voyage_replay") and event.device in Input.get_connected_joypads():return
			if not get_window().has_focus() and event.device in Input.get_connected_joypads():return
	if event is InputEventMouseMotion:
		aim=event.position
		pad_mode=false
		return
	if event is InputEventMouseButton and event.pressed:
		aim=event.position
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:touch("ship",-1)
			MOUSE_BUTTON_WHEEL_DOWN:touch("ship",1)
			MOUSE_BUTTON_LEFT:
				for c in controls:
					if c[0].has_point(aim):
						touch(c[1],c[2])
						break
			MOUSE_BUTTON_RIGHT:
				if embedded or pane>0:touch("back")
				else:turn(-1)
			_:return
	elif event is InputEventKey and event.pressed:
		pad_mode=false
		aim=Vector2(-900,-900)
		if event.echo and event.keycode not in [KEY_DOWN,KEY_UP,KEY_S,KEY_W,KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D]:return
		match event.keycode:
			KEY_W,KEY_UP:touch("ship",-1)
			KEY_S,KEY_DOWN:touch("ship",1)
			KEY_A,KEY_LEFT:touch("wheel",-1)
			KEY_D,KEY_RIGHT:touch("wheel",1)
			KEY_SPACE,KEY_ENTER,KEY_KP_ENTER:touch("auto")
			KEY_G:touch("group",1)
			KEY_TAB:touch("group",-1 if event.shift_pressed else 1)
			KEY_PAGEUP,KEY_Q:touch("page",-1)
			KEY_PAGEDOWN,KEY_E:touch("page",1)
			KEY_HOME:touch("jump",0)
			KEY_END:touch("jump",subset.size()-1)
			KEY_C:touch("duo")
			KEY_F7:touch("style")
			KEY_P:touch("anchor")
			KEY_ESCAPE:touch("back")
			_:return
	elif event is InputEventJoypadButton and event.pressed:
		pad_mode=true
		aim=Vector2(-900,-900)
		match event.button_index:
			JOY_BUTTON_DPAD_UP:touch("ship",-1)
			JOY_BUTTON_DPAD_DOWN:touch("ship",1)
			JOY_BUTTON_DPAD_LEFT:touch("wheel",-1)
			JOY_BUTTON_DPAD_RIGHT:touch("wheel",1)
			JOY_BUTTON_LEFT_SHOULDER:touch("page",-1)
			JOY_BUTTON_RIGHT_SHOULDER:touch("page",1)
			JOY_BUTTON_B:touch("auto" if circle_accept else "back")
			JOY_BUTTON_X:touch("duo")
			JOY_BUTTON_Y:touch("group",1)
			JOY_BUTTON_A:touch("back" if circle_accept else "auto")
			JOY_BUTTON_START:touch("anchor")
			JOY_BUTTON_BACK:touch("style")
			_:return
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
		if event.axis==JOY_AXIS_LEFT_X:sway.x=event.axis_value
		else:sway.y=event.axis_value
		var press=Vector2i.ZERO
		if maxf(absf(sway.x),absf(sway.y))>.62:
			press=Vector2i(signf(sway.x),0) if absf(sway.x)>absf(sway.y) else Vector2i(0,signf(sway.y))
		if press!=held:
			held=press
			if held!=Vector2i.ZERO:
				pad_mode=true
				swing(held)
			repeat=.41
	else:return
	get_viewport().set_input_as_handled()
func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		sway=Vector2.ZERO
		held=Vector2i.ZERO
func _process(dt):
	if _preview_hd!=Art.on:_surface()
	if held!=Vector2i.ZERO:
		repeat-=dt
		if repeat<=0.:
			swing(held)
			repeat=.14
	if auto_turn:
		timer+=dt
		if timer>=1.31:
			bearing=(bearing+1)%8
			timer=fmod(timer,1.31)
	sec+=dt
	sea.clock=sec
	sea.frame(Rect2(Vector2.ZERO,size),Rect2(_chart_anchor,size/27.),0)
	sea.shader_mat.set_shader_parameter("ripple_offset",Vector2(.038,.073)*sec)
	queue_redraw()
func words(txt:String,x:float,y:float,sz:int,color:Color,mid=false,bold=false,max_width=1000.):
	var font=strong if bold else normal
	var dx=font.get_string_size(txt,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
	while dx>max_width and sz>10:
		sz-=1
		dx=font.get_string_size(txt,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
	draw_string(font,Vector2(round(x-dx*.5 if mid else x),round(y)),txt,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,color)
func hit(box:Rect2,key:String,arg=0):
	controls.append([box,key,arg])
	return box.has_point(aim)
func pinwheel(center:Vector2,r:float,ink:Color,warm:Color,angle=0.):
	draw_arc(center,r*.83,0,TAU,44,ink,1.,true)
	draw_arc(center,r*.86,0,TAU,44,ink,1.,true)
	for a in 8:
		var d=Vector2.UP.rotated(PI*.25*a+angle)
		var f=r*(.58 if a%2 else 1.)
		draw_colored_polygon([center,center+d*f,center+d.orthogonal()*f*.19],warm)
		draw_colored_polygon([center,center+d*f,center-d.orthogonal()*f*.19],ink)
	draw_circle(center,r*.12,ink)
func ui_button(box:Rect2,label:String,key:String,value=0,flag=false):
	var hot=hit(box,key,value)
	var bg=Color("79562b") if flag else (Color("155370") if hot else Color("0e3348"))
	draw_rect(box,bg)
	draw_rect(box,GOLD if flag or hot else Color("617376"),false,1.)
	words(label,box.get_center().x,box.get_center().y+5,14,WHITE if not hot else GOLD,true,true,box.size.x-7)
func place(model:String,pin:Vector2,extent:float,dir:int,move:bool,old=false):
	if not _preview_hd and not old:
		var sprite=Helm.for_model(model,Hull)
		var span=16.0*maxf(1.0,roundf(extent/16.0))
		var frame=int(sec*5.0)%2 if move else 0
		draw_texture_rect_region(sprite,Rect2(pin.round()-Vector2.ONE*span*.5,Vector2.ONE*span),Rect2(dir*16,frame*16,16,16))
		return
	var aim0=Vector2.UP.rotated(PI*.25*dir)
	var cell=Vector2.ONE*extent/(2.51*F.size_class(model))
	# Normal sailing anchors the keel. Here each specimen is centred inside
	# its own cell, leaving clearance for the mast and both oar banks.
	var offset=Vector2.ZERO
	if not old and Rig.PROFILE.data.has(model):
		var frame=Rig.PROFILE.data[model].face[dir]
		offset=(Vector2(frame.pin[0],frame.pin[1])-Vector2(128,128))/float(frame.span)
	else:
		var frame=F.Rowing.data.models[model].frames[dir] if move and F.Rowing.data.models.has(model) else F.Catalog.data[model].frames[dir]
		offset=(Vector2(frame[0],frame[1])-Vector2(128,128))/(float(frame[2])*10.)-aim0*.027
	F.chart(self,model,pin+offset*extent,cell,aim0,sec,true,0,move,Color.WHITE,0.,Color.TRANSPARENT,Vector2.ZERO,1.,old and _preview_hd)
func _desk():
	var box=Rect2(8,8,LEFT-12,mode_height-16)
	draw_rect(Rect2(0,0,LEFT+4,mode_height),NIGHT)
	if paper:draw_style_box(paper,box)
	else:draw_rect(box,Color("f3dfa9"))
	pinwheel(Vector2(45,41),19.,BARK,CARMIN)
	words("航 船 图 鉴",74,49,22,INK,false,true)
	var selected_group=GROUP[group]+"  ·  "+str(subset.size())+" 型"
	if hit(Rect2(23,62,53,32),"group",-1) or hit(Rect2(76,62,161,32),"group",1):
		draw_rect(Rect2(23,62,214,32),Color("aa76352b"))
	words("‹",28,83,23,BARK,false,true)
	words(selected_group,130,83,15,BROWN,true,true)
	words("›",222,83,23,BARK,false,true)
	var h=(mode_height-164)/PAGE
	var first=floori(float(cursor)/PAGE)*PAGE
	for i in PAGE:
		var y=95+i*h
		draw_line(Vector2(25,y),Vector2(236,y),Color("94653448"))
		var which=first+i
		if which>=subset.size():continue
		var k=subset[which]
		var on=k==selected
		var row=Rect2(23,y+1,214,h-2)
		var hot=hit(row,"jump",which)
		if on or hot:draw_rect(row,Color("ab58262d") if not on else Color("af642d47"))
		if on:draw_rect(Rect2(23,y+1,3,h-2),CARMIN)
		var top=y+h*.5
		words(LEDGER.data[k].n.substr(1),32,top+5,13,CARMIN if on else BROWN,false,on)
		place(k,Vector2(74,round(top)),minf(33,h*.74),2,false)
		words(F.Catalog.data[k].name,100,top+6,16,CARMIN if on else INK,false,on,134)
	draw_line(Vector2(25,mode_height-69),Vector2(236,mode_height-69),BARK)
	for side in [-1,1]:
		var b=Rect2(29 if side<0 else 185,mode_height-62,47,33)
		if hit(b,"page",side):draw_rect(b,Color("ba6a353b"))
		words("上页" if side<0 else "下页",b.get_center().x,b.get_center().y+6,15,BROWN,true,true)
	words("%d / %d"%[floori(float(cursor)/PAGE)+1,ceili(float(subset.size())/PAGE)],130,mode_height-40,15,INK,true,true)
func _draw():
	mode_width=size.x
	mode_height=size.y
	if mode_width<950 or mode_height<530 or subset.is_empty():return
	controls.clear()
	if not _preview_hd:draw_texture_rect(Water,Rect2(Vector2.ZERO,size),true)
	var l=LEFT+4
	var space=mode_width-l
	var middle=l+space*.5
	var low=mode_height-165
	var upper=67
	draw_rect(Rect2(l,0,space,upper),NIGHT)
	draw_line(Vector2(l,upper),Vector2(mode_width,upper),GOLD,1)
	words(pick.n,l+17,40,15,GOLD,false,true)
	words(F.Catalog.data[selected].name,l+66,43,24,WHITE,false,true,216)
	var desc="桨帆船" if pick.oars else "帆船"
	if pick.base!=selected:desc=F.Catalog.data[pick.base].name+"衍生"
	words(desc,l+291,40,14,ASH,false,false,199)
	var side=mode_width-182
	var h=Rect2(side,15,166,35)
	if hit(h,"style"):draw_rect(h,Color("184660"))
	draw_rect(h,Color("839ba2"),false,1)
	words(preload("res://voyage_layout.gd").hint(self,"ocean",true)+"    "+Art.SEA_CODES[_preview_surface]+"  "+Sea.DESC[_preview_surface] if _preview_hd else "原版像素",h.get_center().x,38,14,WHITE,true,true)
	var my=(upper+low)*.5
	var available=low-upper
	var label_y=low-14
	var span=minf(280,available*.716)
	if pane==0:
		place(selected,Vector2(middle,my-1),span,bearing,active)
		pinwheel(Vector2(l+64,upper+64),43.,Color("edf4e6b8"),GOLD,bearing*PI*.25)
		var dir=Vector2.UP.rotated(PI*.25*bearing)
		var end=Vector2(l+64,upper+64)+dir*49.
		var tangent=dir.orthogonal()*5.
		draw_line(Vector2(l+64,upper+64),end-dir*5.,Color("ffb951"),3.,true)
		draw_colored_polygon([end,end-dir*13.+tangent,end-dir*13.-tangent],Color("ffb951"))
		words("航向  "+DIRS[bearing],l+64,upper+132,16,WHITE,true,true)
		var xx=mode_width-65
		var py=my-91
		draw_rect(Rect2(xx-44,py,88,183),Color("071c2e66"))
		for i in 2:
			var px=32 if i==0 else 48
			place(selected,Vector2(xx,py+34+85*i),px,bearing,active)
			words(str(px)+" px",xx,py+69+91*i,14,WHITE,true)
		if hit(Rect2(middle-span*.6,my-span*.57,span*1.2,span*1.13),"duo"):draw_circle(Vector2(middle,my),span*.56,Color("ffffff08"))
	else:
		for i in 2:
			var x=l+space*(.25+.5*i)
			var old=i==0 and pane==1
			var id=selected if i==1 or old else pick.base
			var label="旧航行图" if old else ("新航行图" if pane==1 else F.Catalog.data[id].name)
			if not _preview_hd and pane==1:label="高清" if old else "原版像素"
			place(id,Vector2(x,my-14),span*.91,bearing,active,old)
			draw_rect(Rect2(x-103,label_y-21,206,26),Color("051e32a0"))
			words(label,x,label_y-2,15,GOLD if i else WHITE,true,true)
		draw_line(Vector2(middle,upper+16),Vector2(middle,low-15),Color("d5e3eb3d"))
	draw_rect(Rect2(l,low,space,99),Color("0a304ac5"))
	draw_line(Vector2(l,low),Vector2(mode_width,low),GOLD,1.)
	var ww=(space-20)/8
	for i in 8:
		var center=l+10+ww*(i+.5)
		var b=Rect2(center-ww*.5,low+3,ww,94)
		var hot=hit(b,"direction",i)
		if i==bearing or hot:
			draw_rect(b,Color("326986a2"))
			draw_rect(Rect2(b.position.x,low,ww,3),GOLD)
		place(selected,Vector2(center,low+38),53.,i,active)
		words(DIRS[i],center,low+87,14,GOLD if bearing==i else ASH,true,bearing==i)
	var y=low+99
	draw_rect(Rect2(l,y,space,66),NIGHT)
	var x=l+13
	var names=[["‹  左转","wheel",-1,79],["右转  ›","wheel",1,79],["停止转舵" if auto_turn else "自动转舵","auto",0,103],["停航" if active else "开航","anchor",0,77],[("新旧对照" if _preview_hd else "高清对照") if pane==0 else ("母型对照" if pane==1 and pick.base!=selected else "单船查看"),"duo",0,110]]
	for action in names:
		ui_button(Rect2(x,y+4,action[3],30),action[0],action[1],action[2],(action[1]=="auto" and auto_turn) or (action[1]=="anchor" and not active))
		x+=action[3]+7
	var layout=preload("res://voyage_layout.gd")
	var shortcuts=[]
	for key in (["pad_up","pad_down","pad_left","pad_right","previous","following","inspect","accept","command","start","cancel"] if pad_mode else ["up","down","left","right","depart","act","menu","space","look","anchor","back"]):
		shortcuts.append(layout.hint(self,key,true))
	words("选船  %s%s    转向  %s%s    翻页  %s / %s    分类  %s    自动  %s    对照  %s    停航  %s"%shortcuts.slice(0,10),l+15,y+56,13,ASH)
	words(shortcuts[10]+"  "+("返回" if pane or embedded else "退出"),mode_width-61,y+29,14,WHITE,true)
	hit(Rect2(mode_width-110,y+4,100,33),"back")
	_desk()
