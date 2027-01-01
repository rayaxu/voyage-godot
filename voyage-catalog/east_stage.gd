extends Control
## One cue per spoken line. Animation can finish while the reader pauses.
signal finished(choice: int)
const HDStage=preload("res://hd/east.gd")
const HDArt=preload("res://hd/bank.gd")
var _hd:bool=false
const Props=preload("res://east_stage_props.gd")
const Bank=preload("res://rpg_stage/actor_sprite_bank.gd")
const ROLES={
	"老水手":["sailor",6],
	"许栋":["xu_dong","xu_dong"],
	"周恪":["zhou_ke","zhou_ke"],
	"陈老五":["chen_laowu","chen_laowu"],
	"林致远":["lin_zhiyuan","lin_zhiyuan"],
	"巴尔加斯":["vargas","vargas"],

	"椎名宗景":["shiina",18],
	"沈棠":["tang",0],"伊内斯":["ines",1],
	"李光缙":["ming","ming"],"浦野新八郎":["urano","urano"],"阿澄":["sumi",2],
	"李寓西":["yuxi",3],"李美华":["meihua",4],"杨辛":["yangxin",5],
	"奉行":["magistrate",20],"米拉姆":["miram",9],"领舟人":["guide",14],
	"约翰":["joao","joao"],"洛克":["rocco","rocco"],"恩斯特":["ernst","ernst"],
	"皮耶特罗":["pietro","pietro"],"卡特琳娜":["catalina","catalina"],"奥托":["otto","otto"],"阿里":["ali","ali"]
}
const Paper=preload("res://interior_ui/scripts/md_parchment.gd")
const INK=Color("#321f14")
const RED=Color("#9b3018")
const SEAS=["channel","rain","sea","squall","chart_92","chart_50"]
var scene:Dictionary
var alternate_lines:=PackedInt32Array()
# In either captain's account the demonstration begins when Rocco lifts the
# lamp. Extra greetings before that cue never show the samples prematurely.
var lamp_cue := -1

func _sample_beat() -> int:
	return index - lamp_cue + 1 if lamp_cue >= 0 else -1
var stage:=Control.new()
var text:=Label.new()
var who:=Label.new()
var face:=TextureRect.new()
var face_origin:=Node2D.new()
var buttons:=HBoxContainer.new()
var room:Texture2D
var place:=""
var elapsed:=0.0
var age:=0.0
var index:=-1
var actors:={}
const Waters=preload("res://east_waters.gd")
var water:=Waters.new()
var relay_origin:={}
var speaker:=""
var cue:=""
var chosen:=-1
var deciding:=false
var choice_y:=355.0
var debrief:=false
var entered:=-1
var cut_time:=0.0
var speech_lead:=0.0
var sheet:=Panel.new()
var paint_ratio:=1.0
var backdrop:=Control.new()
var hd_proof=preload("res://hd/twilight_samples.gd").new()
var hd_deck=preload("res://hd/forebody.gd").new()
var hd_sea=preload("res://hd/sea_scene.gd").new()
var answer_paper:=Panel.new()
var last_speaker:=""
var listener:=""
var aside:=false

func setup(data:Dictionary)->void:
	scene=data.duplicate(true)
	alternate_lines=PackedInt32Array(scene.get("alt_faces",[]))
	lamp_cue = -1
	if scene.get("room","") == "lantern" and scene.get("voyage_key","") in ["ming3","urano3"]:
		lamp_cue = scene.lines.find_custom(func(line): return line[0]=="洛克" and line[1]=="举")

func _label(line:Label,area:Rect2,pt:int,color:Color)->void:
	line.position=area.position
	line.size=area.size
	line.add_theme_font_size_override("font_size",pt)
	line.add_theme_color_override("font_color",color)
	line.mouse_filter=MOUSE_FILTER_IGNORE
	stage.add_child(line)

const MDGrid=preload("res://md_pixel_display.gd")

func _ready()->void:
	MDGrid.register(self,_refresh_pixels)
	name="EastStage"
	_hd=HDArt.on
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if _hd else CanvasItem.TEXTURE_FILTER_NEAREST
	if not get_parent() is Container:set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	stage.size=Vector2(960,540)
	stage.mouse_filter=MOUSE_FILTER_IGNORE
	add_child(stage)
	resized.connect(_fit)
	backdrop.mouse_filter=MOUSE_FILTER_IGNORE
	backdrop.size=Vector2(960,439)
	stage.add_child(backdrop)
	hd_sea.setup(self)
	hd_deck.setup(self)
	answer_paper.size=Vector2(646,81)
	answer_paper.mouse_filter=MOUSE_FILTER_IGNORE
	answer_paper.add_theme_stylebox_override("panel",Paper.paper())
	stage.add_child(answer_paper)
	sheet.mouse_filter=MOUSE_FILTER_IGNORE
	sheet.add_theme_stylebox_override("panel",Paper.paper())
	stage.add_child(sheet)
	face.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.size=Vector2(56,64)
	face.mouse_filter=MOUSE_FILTER_IGNORE
	stage.add_child(face_origin)
	face_origin.add_child(face)
	_label(who,Rect2(104,452,690,23),16,RED)
	text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_label(text,Rect2(104,477,784,47),17,INK)
	stage.add_child(buttons)
	buttons.alignment=BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation",14)
	_fit()
	next()

func _fit()->void:
	var ratio:=minf(size.x/960.0,size.y/540.0)
	stage.scale=Vector2.ONE*ratio
	if ratio<=0:return
	stage.position=((size-stage.size*ratio)*.5).round()
	if hd_deck.visible:hd_deck.position_water()
	# The room remains centred above a bottom-anchored reading area.
	var gutter:=stage.position/ratio
	var baseline:=439.0+gutter.y
	sheet.position=Vector2(4-gutter.x,baseline)
	sheet.size=Vector2(952+2*gutter.x,100)
	_fit_portrait()
	# Journal receipts have no portrait. Keep the right margin for the arrow.
	var left:=104.0 if face.visible else 32.0
	who.position=Vector2(left-gutter.x,baseline+13)
	text.position=Vector2(left-gutter.x,baseline+38)
	_fit_speech()
	if not deciding:_place_arrow()
	_update_paint_scale()
	queue_redraw()

# If a final short sentence spills onto the last line, wrap at the
# sentence boundary. Keep the original text intact for logs and saves.
func _fit_speech()->void:
	var width:=sheet.position.x+sheet.size.x-68.0-text.position.x
	text.size.x=width
	var line:=text.text
	var end:=line.rfind("。")+1
	if end<=0 or end>=line.length() or "\n" in line:return
	var font:=text.get_theme_font("font")
	var pt:=text.get_theme_font_size("font_size")
	# A final question that just fits can touch the advance marker with the
	# bitmap font. Leave a full glyph between the last sentence and the cue.
	if font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x<=width-pt:return
	var first:=font.get_string_size(line.left(end),HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
	var last:=font.get_string_size(line.substr(end),HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
	if last<first and first<width:text.size.x=ceilf(first)

func _place_arrow()->void:
	buttons.position=sheet.position+Vector2(sheet.size.x-67,43)

func _button(s:String,cb:Callable)->void:
	var b:=Button.new()
	b.text=s
	b.set_meta("own_focus_style",true)
	b.custom_minimum_size=Vector2(196,38) if deciding else Vector2(34,38)
	b.add_theme_font_size_override("font_size",17 if deciding else 14)
	if deciding:
		Paper.choice(b,true)
	else:
		for state in ["normal","focus","hover","pressed","hover_pressed"]:
			b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		for key in ["font_color","font_hover_color","font_focus_color","font_pressed_color","font_hover_pressed_color"]:
			b.add_theme_color_override(key,RED)
	buttons.add_child(b)
	b.pressed.connect(cb)
	if buttons.get_child_count()==1:b.grab_focus()

func _reset()->void:
	for b in buttons.get_children():
		buttons.remove_child(b)
		b.queue_free()
	deciding=false
	answer_paper.hide()
	_place_arrow()
	buttons.size=Vector2(38,38)

func _choose(i:int)->void:
	if chosen>=0 or not deciding or i<0 or i>=scene.options.size():return
	chosen=i
	_reset()
	if scene.has("after"):
		scene.lines.append_array(scene.after[i])
		debrief=true
		next()
		return
	_receipt()

func _receipt()->void:
	if water.drift:water.rescue_step=7
	who.text="航海手记"
	face.visible=false
	text.text=scene.results[chosen]
	_fit()
	_button("▼",next)
	queue_redraw()

func _gui_input(event:InputEvent)->void:
	if not deciding and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		accept_event()
		next()

func next()->void:
	if index>=scene.lines.size() or deciding:return
	_reset()
	if debrief and index==scene.lines.size()-1:
		debrief=false
		_receipt()
		return
	index+=1
	if index>=scene.lines.size():
		finished.emit(maxi(chosen,0))
		return
	# Resolve the previous blocking before another walking cue, even under fast input.
	for actor:Dictionary in actors.values():actor.pos=actor.dest
	var line:Array=scene.lines[index]
	var requested:String=line[3] if line.size()>3 else (scene.room if index==0 else place)
	if requested!=place:
		place=requested
		entered=index
		cut_time=0.0
		actors.clear()
		aside=false
		last_speaker=""
		speaker=""
		if glass:shade.hide()
		if _bridge():
			room=Props.RIVER
		elif place=="yingtian_hall":
			room=preload("res://art/rooms/quanzhou_pier.png")
		elif place=="rice_room":
			room=preload("res://art/rooms/sakai_manor.png")
		elif place=="lantern":
			room=preload("res://art/rooms/nagasaki_pier.png")
			_night_room()
		else:
			room=water.setup(scene,place) if place in SEAS else load("res://art/rooms/%s.png"%place)
			if _shore_light():_night_room()
		_update_paint_scale()
	# Hold the rescue boats in their actual positions during the cut to Shuangyu.
	var relay:bool=scene.get("voyage_key","")=="ming10" and not scene.get("approach",false)
	var orders:bool=relay and line[0]=="许栋"
	if orders and relay_origin.is_empty():
		relay_origin={"room":room,"water":water}
		water=Waters.new()
		room=water.setup({"port":135},"sea")
		entered=index
		cut_time=0.0
	elif not orders and not relay_origin.is_empty():
		water=relay_origin.water
		room=relay_origin.room
		relay_origin.clear()
		entered=index
		cut_time=0.0
	hd_sea.present()
	hd_deck.present()
	if relay:
		water.black_flag=orders or water.black_flag or (line[0]=="林致远" and line[1]=="迎")
	# A letter has a portrait and a voice, but only its reader is on the quay.
	var reading:bool=scene.get("voyage_key","")=="ming11" and line[0]=="沈棠"
	var performer:String="李光缙" if reading else line[0]
	if performer!=speaker:last_speaker=speaker
	speaker=line[0]
	cue=line[1]
	who.text=scene.get("alias",{}).get(speaker,speaker)
	if scene.get("flashback",false):who.text+="　〔往事〕"
	if orders:who.text+="　〔双屿〕"
	elif relay and index==entered and index>0:who.text+="　〔马六甲〕"
	if reading or (scene.has("bond_index") and speaker=="沈棠" and int(scene.step) in [6,8]):
		who.text="沈棠　〔杭州来信〕"
	if place=="lantern" and speaker=="洛克" and cue in ["举","照"]:watch=true
	text.text=line[2]
	_fit_speech()
	age=0
	var role:Array=ROLES[speaker]
	# Pass the role with the control, never with a shared resident texture.
	# A letter can be read by someone other than its author.
	face.set_meta(&"hd_script_role",str(role[0]))
	var expression=preload("res://hd/portrait_moods.gd").resolve(scene,index,speaker,cue)
	# An actor can speak twice in a row with the very same underlying
	# pixel texture. Changing the expression alone must also redraw it.
	var changed_pose=not face.has_meta(&"hd_portrait_mood") or face.get_meta(&"hd_portrait_mood")!=expression
	if changed_pose:face.set_meta(&"hd_portrait_mood",expression)
	face.texture=_portrait(role)
	if changed_pose:face.queue_redraw()
	speaker=performer
	_update_face_filter()
	_direct()
	if not place in SEAS:_arrival()
	# Let the eye catch the entrance before the line appears. Keep fast paging available.
	speech_lead=.18 if relay and index==entered and index>0 else 0.0
	if index==entered and place not in SEAS and index<scene.lines.size()-1:
		speech_lead=.1 if cue in ["急","追","救"] else .32
	_set_paper_alpha(0. if speech_lead>0 else 1.)
	if place=="lantern":_lamp(0.0)
	if _shore_light():_signal(0.0)
	if chosen<0 and scene.has("options") and index==scene.lines.size()-1:
		for actor:Dictionary in actors.values():
			if actor.dest.y>350 and not _bindery():actor.dest=actor.seat
		deciding=true
		choice_y=16.0 if actors.values().any(func(a):return maxf(a.origin.y,a.dest.y)>353) else 355.0
		answer_paper.position=Vector2(157,choice_y)
		answer_paper.show()
		buttons.position=Vector2(149,choice_y+20)
		buttons.size=Vector2(662,40)
		for i in scene.options.size():_button(scene.options[i],_choose.bind(i))
	else:
		_button("▼",next)
	queue_redraw()

# Foot positions are in the source room's pixel space. Each pair faces across
# a free aisle. Never route from a shared door through a counter or another guest.
const MARKS={
	"lantern":[[80,141],[119,141],[102,167],[146,169],[68,170],[155,139],[28,145]],
	"nagasaki_pier":[[80,141],[119,141],[102,167],[146,169],[68,170],[155,139],[28,145]],
	"yingtian_hall":[[77,118],[132,118],[105,144],[156,144]],
	"quanzhou_pier":[[80,116],[127,116],[102,142],[152,141],[54,140],[52,108]],
	"sakai_shipyard":[[78,108],[128,108],[104,135],[145,145],[55,145]],
	"shipyard":[[62,146],[130,146],[95,160],[34,160],[162,160]],
	"pier":[[76,128],[124,128],[104,151],[151,150],[54,151]],
	"ceuta_pier":[[74,139],[127,139],[45,117],[162,131],[101,151]],
	"jorge_shipyard":[[82,135],[122,153],[93,168],[168,164]],
	"jorge_market":[[118,105],[165,105],[119,143]],
	"market":[[98,141],[140,141],[118,165],[75,165]],
	"sunda_shipyard":[[76,107],[124,107],[105,129],[59,127]],
	"tavern":[[100,119],[145,119],[150,145],[73,119]],
	"cayenne_inn":[[83,134],[133,134],[107,158],[56,151]],
	"bank":[[83,160],[143,160],[110,172],[48,172]],
	"manor_foyer":[[78,92],[116,92],[83,128],[111,128]],
	"manor":[[65,110],[96,110],[65,147],[96,147],[80,181]],
	"palace":[[105,111],[134,111],[105,148],[134,148]],
	"guild":[[83,111],[125,111],[103,143],[160,139],[51,139],[193,118]],
	"havana_pier":[[69,136],[123,136],[95,156],[152,135]],
	"rice_room":[[72,125],[128,125]],
	"sakai_manor":[[76,125],[121,125],[99,153]],
	"cartagena_shipyard":[[57,116],[133,133],[76,157],[118,157]],
	"sakai_entry":[[48,86],[96,86],[72,118],[48,137]],
	"nagasaki_market":[[91,133],[126,133],[104,153],[66,153]],
	"madeira_pier":[[69,132],[125,132],[101,151],[164,129]]
}

func _seat(n:int)->Vector2:
	var marks:Array=MARKS.get(place,[[75,120],[125,120],[100,145],[155,145],[47,145]])
	var pos:Array=marks[n%marks.size()]
	return Vector2(480,221)-room.get_size()+Vector2(pos[0],pos[1])*2

func _home_letter()->bool:
	return scene.get("voyage_key","")=="ming11" and place=="quanzhou_pier" and not scene.get("approach",false)

func _bindery()->bool:
	return place=="havana_pier" and ((scene.has("bond_index") and int(scene.step)==9) or scene.get("at_bindery",false))

func _bridge()->bool:
	return place=="pier" and scene.get("bond_key","") in ["ming_b4_return","ming_b12"]

func _refresh_pixels()->void:
	_update_face_filter()
	_update_paint_scale()
	queue_redraw()

func _fit_portrait()->void:
	# Work in output pixels. A 40 by 48 face must fit in full, with an
	# integer number of dots per texel, including at fractional UI scales.
	var center:=sheet.position+Vector2(56,50)
	# A painted face has its own smooth 56 by 64 canvas. The underlying
	# 40 by 48 texture is a role ID here, not the final portrait size.
	var painted:=HDArt.on and HDArt.illustrated_faces and HDArt.round_faces
	if not painted and face.texture and face.texture.get_size()==Vector2(40,48) and MDGrid.enabled(self):
		var tx:=stage.get_viewport_transform()*stage.get_global_transform()
		var px:=tx.get_scale().abs()
		if minf(px.x,px.y)>.01:
			var step:=maxi(1,roundi(64.0*px.y/48.0))
			var limit:=floori(minf(76.0*px.x/40.0,84.0*px.y/48.0))
			if limit>=1:
				step=mini(step,limit)
				var extent:=Vector2(40,48)
				var origin:Vector2=(tx*center-extent*float(step)*.5).round()
				face.size=extent
				face.scale=Vector2.ONE*float(step)/px
				# Keep subpixel placement until the viewport stretches the
				# canvas. A Control would round in logical points first.
				face_origin.position=tx.affine_inverse()*origin
				face.position=Vector2.ZERO
				return
	# Square portraits, changing expressions and legacy display modes
	# return to the standard slot when the speaker or display changes.
	face.size=Vector2(56,64)
	face.scale=Vector2.ONE
	face_origin.position=Vector2.ZERO
	face.position=center-Vector2(28,32)

func _update_face_filter()->void:
	_fit_portrait()
	var soft:bool=face.texture is AtlasTexture and (_hd or not MDGrid.enabled(self))
	face.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR if soft else CanvasItem.TEXTURE_FILTER_NEAREST

func _on_deck()->bool:
	var id:String=scene.get("voyage_key","")
	return (id=="urano0" and place=="nagasaki_pier") or (id in ["ming2","urano2","urano1"] and place=="quanzhou_pier")

func _mark(key:String)->Vector2:
	var story:String=scene.get("voyage_key","")
	if story=="urano4" and place in ["sakai_manor","rice_room"]:
		if key=="浦野新八郎":return Vector2(536,277) if place=="rice_room" else Vector2(515,300)
		if key=="奉行":return Vector2(475,245)
		if key=="椎名宗景":return Vector2(424,277)
	if _on_deck():
		return {"浦野新八郎":Vector2(439,244),"阿澄":Vector2(526,244),"李光缙":Vector2(482,298),"李美华":Vector2(482,298)}[key]
	if story=="ming10" and place=="sunda_shipyard":
		return {"李光缙":Vector2(431,258),"李寓西":Vector2(528,258),"米拉姆":Vector2(496,325)}[key]
	if story=="ming_tavern":
		return {"李光缙":Vector2(432,359),"老水手":Vector2(493,359),"李寓西":Vector2(432,405)}[key]
	if story=="ming0" and place=="shipyard":
		return {"李光缙":Vector2(438,343),"李寓西":Vector2(522,343),"李美华":Vector2(480,379)}[key]
	if story=="ming0" and place=="quanzhou_pier":
		return _seat(["李光缙","李寓西","李美华","周恪","许栋"].find(key))
	if place=="lantern" and story in ["ming3","urano3"]:
		return {"洛克":Vector2(432,293),"约翰":Vector2(540,291),"李光缙":Vector2(593,346),
			"浦野新八郎":Vector2(414,346),"阿澄":Vector2(477,342),"李寓西":Vector2(369,306)}[key]
	if place=="yingtian_hall" and key=="杨辛":return Vector2(496,155)
	if story=="ming11" and place=="quanzhou_pier":
		return {"李光缙":Vector2(447,292),"李美华":Vector2(507,292),"李寓西":Vector2(411,241),"林致远":Vector2(546,242)}[key]
	if story=="urano10":
		if place=="sunda_shipyard":
			return {"阿澄":Vector2(524,241),"浦野新八郎":Vector2(447,241),"阿里":Vector2(405,185),"米拉姆":Vector2(544,185)}[key]
		if place=="ceuta_pier":
			return {"阿澄":Vector2(482,342),"浦野新八郎":Vector2(418,320),"米拉姆":Vector2(537,322)}[key]
	if story=="urano12" and place=="pier" and scene.get("second_port",false):
		return {"浦野新八郎":Vector2(441,294),"巴尔加斯":Vector2(548,282),"阿澄":Vector2(489,344),"领舟人":Vector2(564,341)}[key]
	if _chart_desk():return {"李美华":Vector2(431,277),"李光缙":Vector2(529,277),"李寓西":Vector2(480,320)}[key]
	if scene.get("bond_key","")=="urano_b13" and place=="cartagena_shipyard":
		return {"阿澄":Vector2(369,349),"浦野新八郎":Vector2(406,332),"伊内斯":Vector2(552,332)}[key]
	if scene.get("bond_key","") in ["ming_b12","ming_b12_return"] and place=="tavern":
		return Vector2(530,251) if key=="沈棠" else Vector2(430,251)
	if _bridge():
		if scene.step==4:
			return {"李寓西":Vector2(398,345),"李光缙":Vector2(478,357),"沈棠":Vector2(480,181)}[key]
		return Vector2(417,351) if key=="沈棠" else Vector2(480,290)
	if _bindery():
		return {"伊内斯":Vector2(434,313),"浦野新八郎":Vector2(526,313),"阿澄":Vector2(480,358),"恩斯特":Vector2(422,359)}[key]
	# Keep the reader on the same side when cutting to Hangzhou and back.
	if scene.get("bond_key","") in ["ming_b6","ming_b8"] and place!="tavern":
		if key=="李光缙":return _seat(0)
		if key in ["约翰","米拉姆","李美华"]:return _seat(1)
	return _seat(actors.size())

func _direct()->void:
	if place in SEAS:
		if water.drift:
			water.rescue_step=index
			water.use_pail=chosen==1
		water.direct(cue)
		return
	if index==entered and _home_letter():
		# Meihua is carrying the letter. Tang stays in Hangzhou.
		for key:String in ["李光缙","李寓西"]:
			var station:=_mark(key)
			actors[key]={"pos":station,"seat":station}
	elif index==entered:
		# Reserve both marks first. Pick the approach after resolving the listener.
		for i in range(index+1,scene.lines.size()):
			var other:Array=scene.lines[i]
			if other.size()>3 and other[3]!=place:break
			if other[0]!=speaker:
				if other[1]!="急":actors[other[0]]={"pos":_mark(other[0]),"seat":_mark(other[0])}
				break
	if index==entered and _bindery() and (scene.get("bond_key","")=="urano_b11" or scene.get("voyage_key","")=="urano11"):
		# Both siblings came to collect the papers. Do not dismiss either at the receipt.
		for key:String in ["浦野新八郎","阿澄"]:
			var mark:=_mark(key)
			actors[key]={"pos":mark,"seat":mark}
	if index==entered and scene.get("voyage_key","")=="ming8" and place=="guild":
		var guest:=_mark("李光缙")
		actors["李光缙"]={"pos":guest,"seat":guest}
	if index==entered and scene.get("voyage_key","")=="urano1":
		var brother:=_mark("浦野新八郎")
		actors["浦野新八郎"]={"pos":brother,"seat":brother}
	if _bridge() and scene.step==4 and index==entered:
		var reader:=_mark("李光缙")
		actors["李光缙"]={"pos":reader,"seat":reader}
	if index==entered and scene.get("voyage_key","")=="urano10" and scene.get("approach",false):
		# The recipients of the warning are present before they speak.
		var companion:="米拉姆" if place=="sunda_shipyard" else "阿澄"
		actors[companion]={"pos":_mark(companion),"seat":_mark(companion)}
	if scene.get("voyage_key","")=="urano12" and place=="pier" and index==6:
		# Separate the surrender from the later invitation. Reset the gaze and
		# fade through the cut without restarting the dialogue or music.
		actors.erase("巴尔加斯")
		entered=index
		cut_time=0.
	if scene.get("voyage_key","")=="ming10" and place=="sunda_shipyard":
		if index==4:
			actors["米拉姆"]={"pos":Vector2(480,221)-room.get_size()+Vector2(224,398),"seat":_mark("米拉姆")}
		elif index==7:
			actors.erase("米拉姆")
			last_speaker="李寓西"
	if not actors.has(speaker):
		var seat:=_mark(speaker)
		var entry:=Vector2.ZERO if index==entered else Vector2(0,16)
		actors[speaker]={"pos":seat+entry,"seat":seat}
	var prologue:String=scene.get("voyage_key","")
	if index==0 and prologue in ["ming_tavern","ming0"]:
		actors["李光缙"].pos=Vector2(400,425) if prologue=="ming_tavern" else Vector2(480,409)
	if cue=="避":aside=true
	if cue=="返":aside=false
	listener=last_speaker
	if scene.get("voyage_key","")=="urano10" and place=="sunda_shipyard" and scene.get("approach",false) and index==3:listener="米拉姆"
	if place=="lantern" and speaker=="阿澄" and _sample_beat()==4:listener="洛克"
	if aside and listener=="阿澄":listener="浦野新八郎" if speaker=="伊内斯" else "伊内斯"
	if listener.is_empty():
		for key in actors:
			if key!=speaker:
				listener=key
				break
	for key in actors:
		var a:Dictionary=actors[key]
		a.erase("turn")
		a.erase("turn_ratio")
		a.origin=a.pos
		a.dest=a.seat
		if key==speaker:
			if cue in ["交","趋","急","迎","追","照"] and actors.has(listener):
				var span:float=a.seat.distance_to(actors[listener].seat)
				a.dest=a.seat.move_toward(actors[listener].seat,clampf(span-48,0,14 if cue=="交" else 8))
			elif cue=="退":a.dest=a.seat+Vector2(0,10)
			for peer in actors:
				if peer!=key and a.dest.distance_to(actors[peer].seat)<40:a.dest=a.seat
		if scene.get("voyage_key","")=="urano10" and place=="sakai_entry":
			var sign_x:float=1.0 if key=="椎名宗景" else -1.0
			a.dest.x=480.0+sign_x*float([46,42,36,30,23,16][index])
			a.dest.y=236 if index>=6 else 230
		if place=="yingtian_hall" and key=="杨辛":a.dest=Vector2(496,155)
		if place=="yingtian_hall" and scene.get("voyage_key","")=="ming12":
			if key=="杨辛" and index==8:
				a.dest=Vector2(496,159)
				a.duration=.52
				continue
			if key=="李光缙":
				a.dest=Vector2(536,231 if index in [0,1,5,6,7,8] else 245)
			if key=="李寓西" and index>=11:a.dest=Vector2(440,249 if key==speaker else 272)
		if place=="lantern" and scene.get("voyage_key","") in ["ming3","urano3"]:
			if key=="阿澄" and _sample_beat() in [4,5]:a.dest=Vector2(476,311)
			if key=="洛克" and _sample_beat() in [4,5]:a.dest=Vector2(439,294)
		if scene.get("voyage_key","")=="urano10" and place=="sunda_shipyard" and not scene.get("approach",false):
			if index>=12:
				if key=="浦野新八郎":a.dest=Vector2(469,249)
				if key=="阿澄":a.dest=Vector2(504 if index==13 else 518,249)
				if key in ["米拉姆","阿里"]:a.dest=a.seat+Vector2(29 if key=="阿里" else 0,-20)
		if scene.get("voyage_key","")=="urano12" and place=="pier" and scene.get("second_port",false):
			if key=="巴尔加斯" and index>=5:a.dest=Vector2(620,284)
			if key=="领舟人" and index>=7:a.dest=Vector2(533,320)
		if _chart_desk():a.dest=a.seat
		if scene.get("bond_key","")=="urano_b12":
			# Sumi braces the line. Her brother steps under the block when
			# Ines calls him over, and backs away after freeing the rope.
			match key:
				"浦野新八郎":
					if index in range(7,14):a.dest=Vector2(484,199 if index>=8 else 219)
				"阿澄":a.dest=Vector2(550 if index>=7 else 538,254 if index>=10 else 227)
				"伊内斯":a.dest=Vector2(432,201 if index>=6 else 220)
			# Two possible rescues. Keep the players in order across the deck.
			if chosen==1:
				match key:
					"伊内斯":a.dest=Vector2(407 if index==11 else 396,226)
					"浦野新八郎":a.dest=Vector2(441 if index==11 else 429,226)
					"阿澄":a.dest=Vector2(511 if index==11 else 462,232)
			elif chosen==0 and index>=13:
				match key:
					"伊内斯":a.dest=Vector2(436,248 if index==13 else 281)
					"浦野新八郎":a.dest=Vector2(484,259 if index==13 else 294)
					"阿澄":a.dest=Vector2(536,286)
		if _shore_light() and key=="浦野新八郎" and index-entered in [2,3]:
			a.dest=Vector2(514,321)
		if _bindery():
			# Keep the two sleeves at the edge of the workbench. Sumi stays
			# on the near side of the desk so she never walks through it.
			var x:=_mark(key).x
			if key==speaker and cue in ["趋","交"]:x=move_toward(x,480,3)
			a.dest=Vector2(x,_mark(key).y)
		if place=="cartagena_shipyard" and scene.get("bond_key","")=="urano_b13":
			# The workshop table occupies the middle row. Round it before meeting.
			if key=="阿澄":
				a.dest=Vector2(479,401) if aside else Vector2(369,349)
			elif index>=3:
				var left:bool=key=="浦野新八郎"
				var inner:=index>=6
				a.dest=Vector2((456 if left else 506) if inner else (406 if left else 552),332)
		if scene.get("bond_key","")=="ming_b12" and place=="tavern" and chosen==0 and debrief:
			a.dest=Vector2(489 if key=="沈棠" else 455,251)
		if _bridge():
			# Cross the river on the boards. Hold at the foot of the bridge
			# while the others speak, without stepping out onto the water.
			a.dest=a.seat
			if scene.step==4:
				if key=="沈棠":a.dest=Vector2(480,[181,227,277,309][mini(index,3)])
				if key=="李寓西" and index>=3:a.dest=Vector2(350,345)
			elif key=="李光缙" and index>=1:
				a.dest=Vector2(480,338) if index==1 else Vector2(463,351)
		if prologue=="ming10" and place=="sunda_shipyard":
			# Take the answer at the end of the aisle, then leave the two men alone.
			if key=="米拉姆":
				a.dest=Vector2(480,221)-room.get_size()+Vector2(224,398) if index==6 else a.seat
			if key=="李寓西":
				if index in [5,6]:a.dest=Vector2(510,290)
				elif index in [7,8]:a.dest=Vector2(528,276)
				elif index==15:a.dest=Vector2(518,340)
		if _chart_desk() and scene.has("patrol") and index in [5,6,7]:
			if key=="李寓西":a.dest=Vector2(494,309)
			elif key=="李光缙":a.dest=Vector2(525,286)
		a.duration=clampf(a.origin.distance_to(a.dest)/(117.0 if cue=="急" else 84.0),.16,1.1)
		if index==0 and key=="李光缙" and prologue in ["ming_tavern","ming0"]:
			a.duration=1.15
			a.turn=Vector2(400,389) if prologue=="ming_tavern" else Vector2(480,373)
		if prologue=="urano0" and place=="sakai_shipyard" and key=="阿澄" and index==1:
			a.origin=Vector2(496,383)
			a.pos=a.origin
			a.turn=Vector2(496,304)
			a.duration=.89
		if prologue=="urano0" and place=="sakai_shipyard" and index==7:
			a.dest=Vector2(466 if key=="浦野新八郎" else 502,365)
			a.duration=.78 if key=="阿澄" else .95
		if prologue=="ming0" and place=="shipyard" and key=="李光缙":
			if index==9 or index==10:
				a.dest=Vector2(439,389)
				a.duration=.40 if index==9 else .16
			elif index==11:
				a.dest=Vector2(441,352)
				a.duration=.45

# Foot positions in background pixels. Approach the counter from the aisle,
# never from behind the shopkeeper. Outdoor cuts use the edge of the quay.
const ARRIVALS={
	"sakai_shipyard":[112,169],"nagasaki_pier":[128,202],"lantern":[128,202],
	"quanzhou_pier":[96,171],"yingtian_hall":[96,171],"sakai_manor":[99,193],
	"rice_room":[99,193],"jorge_shipyard":[144,199],"sunda_shipyard":[112,199],
	"guild":[110,170],"market":[136,200],"jorge_market":[118,194],
	"manor_foyer":[96,146],"manor":[81,184],"pier":[64,171],"ceuta_pier":[72,170],
	"cartagena_shipyard":[99,186],"havana_pier":[76,170],"tavern":[96,202],
	"cayenne_inn":[108,172],"madeira_pier":[104,166],"nagasaki_market":[96,160],
	"bank":[110,192],"palace":[120,184],"shipyard":[104,197]
}

func _clear_walk(a:Vector2,b:Vector2,walker:String)->bool:
	var half:=room.get_size()
	var offset:=Vector2(480,221)-half
	for i in range(13):
		var foot:=a.lerp(b,i/12.0)
		var p:=(foot-offset)*.5
		if p.x<9 or p.x>=half.x-9 or p.y<20 or p.y>=half.y-2:return false
		for key in actors:
			if key==walker:continue
			var gap:Vector2=(actors[key].dest-foot).abs()
			if gap.x<30 and gap.y<30:return false
		if place=="jorge_market" and (p.x<111 or (p.x>130 and p.y<155)):return false
		if place=="jorge_shipyard" and p.x>98 and p.y<152:return false
		if place=="ceuta_pier" and p.y<123:return false
		if place=="sakai_shipyard" and p.x<46 and p.y>114:return false
		if place in ["nagasaki_pier","lantern"] and p.x>130 and p.x<159 and p.y>149 and p.y<176:return false
		if place in ["sakai_manor","rice_room"] and (p.x<86 and p.y<137 or p.x>130 and p.y>132):return false
		if place=="tavern" and (p.x<86 or p.x>138) and p.y>127 and p.y<158:return false
		if place=="cartagena_shipyard" and p.x>63 and p.x<126 and p.y<139:return false
		if place=="havana_pier" and p.y<117 and p.x<158:return false
		if place=="cayenne_inn" and p.x<104 and p.y<118:return false
		if place=="sunda_shipyard" and (p.x>147 or p.x<50):return false
		if place=="guild" and (p.x>143 and p.x<175 and p.y<110):return false
	return true

func _arrival()->void:
	if index!=entered or actors.is_empty() or not ARRIVALS.has(place):return
	var id:String=scene.get("voyage_key","")
	if index==0 and id in ["ming_tavern","ming0"]:return
	if _on_deck():
		var boarding:="李光缙" if id in ["ming2","urano2"] else speaker
		if not actors.has(boarding):
			var mark:=_mark(boarding)
			actors[boarding]={"pos":mark,"seat":mark,"origin":mark,"dest":mark}
		var step:Dictionary=actors[boarding]
		step.origin=Vector2(482,369) if boarding=="李光缙" else Vector2(step.dest.x,310)
		step.pos=step.origin
		step.duration=.72
		return
	if _bridge():
		var key:="李寓西" if scene.step==4 else "李光缙"
		if actors.has(key):
			var arriving:Dictionary=actors[key]
			arriving.origin=Vector2(330,345) if scene.step==4 else Vector2(480,229)
			arriving.pos=arriving.origin
			arriving.duration=.84
		return
	# Keep the letter's two readers in place on reverse cuts.
	if scene.get("bond_key","") in ["ming_b6","ming_b8"] and index>0:return
	if id=="urano4" and place in ["sakai_manor","rice_room"]:
		if not actors.has("浦野新八郎"):
			var mark:=_mark("浦野新八郎")
			actors["浦野新八郎"]={"pos":mark,"seat":mark,"origin":mark,"dest":mark}
		var visitor:Dictionary=actors["浦野新八郎"]
		visitor.origin=Vector2(582,350) if place=="rice_room" else Vector2(482,409)
		visitor.turn=Vector2(visitor.dest.x,350)
		visitor.turn_ratio=.43
		visitor.pos=visitor.origin
		visitor.duration=.87 if place=="rice_room" else 1.28
		return
	var walker:=speaker
	if place=="lantern" and lamp_cue>=0 and actors.has(listener):
		walker=listener
	elif cue not in ["急","追","救"] and actors.has(listener):
		if speaker in ["奉行","杨辛","米拉姆","阿里","约翰","伊内斯","椎名宗景","巴尔加斯","李美华","老水手","沈棠"] or (speaker=="周恪" and id=="ming0"):
			walker=listener
	if _bindery() and scene.get("bond_key","")=="urano_b11":
		var brother:Dictionary=actors["浦野新八郎"]
		brother.origin=Vector2(526,367)
		brother.pos=brother.origin
		brother.duration=.62
	if _bindery() and id=="urano11":
		# The same shop, moments later. Step up to collect the two deeds.
		var recipient:Dictionary=actors["浦野新八郎"]
		recipient.origin=recipient.dest+Vector2(24,0)
		recipient.pos=recipient.origin
		recipient.duration=.34
		return
	if walker=="杨辛":return
	var a:Dictionary=actors[walker]
	var mark:Array=ARRIVALS[place]
	var door:=Vector2(480,221)-room.get_size()+Vector2(mark[0],mark[1])*2
	var end:Vector2=a.dest
	var rush:=cue in ["急","追","救"]
	# A visitor at the door, a turn around the corner, or a short approach
	# when the cut is already inside a crowded shop.
	var bend:=Vector2(door.x,end.y)
	var starts:=[door,Vector2(end.x,door.y),end+Vector2(0,48),end+Vector2(0,32),end+Vector2(34 if end.x>480 else -34,0)]
	for start:Vector2 in starts:
		if start.distance_to(end)<23 or start.distance_to(end)>176:continue
		var corner:=start==door and absf(end.x-door.x)>12 and absf(end.y-door.y)>15 and _clear_walk(start,bend,walker) and _clear_walk(bend,end,walker)
		if not corner and not _clear_walk(start,end,walker):continue
		a.origin=start
		a.pos=start
		var distance:=start.distance_to(end)
		if corner:
			a.turn=bend
			distance=start.distance_to(bend)+bend.distance_to(end)
			a.turn_ratio=start.distance_to(bend)/distance
		a.duration=clampf(distance/(172.0 if rush else 123.0),.38,1.38)
		break

func _walk(a:Dictionary)->void:
	if age>=a.duration:
		a.pos=a.dest
	elif a.has("turn"):
		var pivot:float=a.duration*a.get("turn_ratio",.48/1.15)
		if age<pivot:a.pos=a.origin.lerp(a.turn,age/pivot)
		else:a.pos=a.turn.lerp(a.dest,(age-pivot)/(a.duration-pivot))
	else:a.pos=a.origin.lerp(a.dest,age/a.duration)

func _set_paper_alpha(value:float)->void:
	# The lamp and night shader must already be in place on the first frame.
	for node:Control in [sheet,face,who,text,buttons]:node.modulate.a=value

func _process(delta:float)->void:
	if _hd!=HDArt.on:
		_hd=HDArt.on
		if glass:glass.set_shader_parameter("rich",_hd)
		texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if _hd else CanvasItem.TEXTURE_FILTER_NEAREST
		_update_face_filter()
		_update_paint_scale()
		queue_redraw()
	elapsed+=delta
	age+=delta
	cut_time+=delta
	if place in SEAS:water.tick(delta)
	hd_sea.present()
	hd_deck.present()
	if speech_lead>0.0 and sheet.modulate.a<1.0:
		_set_paper_alpha(smoothstep(speech_lead,speech_lead+.12,age))
	for a:Dictionary in actors.values():_walk(a)
	if place=="lantern":_lamp(delta)
	if _shore_light():_signal(delta)
	if _on_deck() or _shore_light() or (_bridge() and (_hd or floori(elapsed*5)!=floori((elapsed-delta)*5))) or place in ["lantern","sakai_entry"] or (place in SEAS and not water.reading_chart) or age-delta<1.6:queue_redraw()

# Keep text, choice hitboxes and movement in the authored coordinates.
# Only the drawn room and its lamp follow the integral pixel grid.
func _room_art()->bool:
	return room!=null and place not in SEAS and not _bridge() and not _on_deck()

func _art_scale()->Vector2:
	var value:=stage.scale*paint_ratio
	return MDGrid.equal_axes(self,value.y) if not _hd and MDGrid.enabled(self) and _room_art() else value

func _paint_origin(paint:Vector2)->Vector2:
	var center:=Vector2(480,221)
	var origin:=stage.position+center*(stage.scale-paint)
	if hd_deck.visible:return origin
	if MDGrid.enabled(self) and _room_art():
		var corner:=(center-room.get_size())*paint
		var top:=origin+corner
		# A 1366x768 screen has exactly 624 rows above the parchment.
		# Fit the 208-pixel room at 3x, keeping the entrance in view.
		var floor_y:=stage.position.y+stage.scale.y*439.0-room.get_height()*paint.y*2.0
		top.y=clampf(top.y,stage.position.y,maxf(stage.position.y,floor_y))
		origin=MDGrid.align(top,self)-corner
	return origin

func _md_raster()->Vector3:
	if not room:return Vector3.ZERO
	var paint:=_art_scale()
	var anchor:=_paint_origin(paint)
	if _room_art():anchor+=(Vector2(480,221)-room.get_size())*paint
	return MDGrid.raster(self,2.0*paint.y,anchor,50.0)

func _update_paint_scale()->void:
	paint_ratio=1.125 if _hd and _bridge() else 1.0
	if hd_deck.possible():paint_ratio=hd_deck.ZOOM
	elif _hd and _room_art():
		paint_ratio=minf(1.25, minf(912./(room.get_width()*2.),434./(room.get_height()*2.)))
	elif stage.scale.x>0.0 and MDGrid.enabled(self) and _room_art():
		var density:=MDGrid.target_scale(self)*stage.scale.x
		var source:=room.get_size()
		var limit:=minf(960.0/(source.x*MDGrid.equal_axes(self,1.0).x),439.0/source.y)
		var step:=minf(roundf(2.0*density),floorf(limit*density+.0001))
		if step>=2.0 or (step>=1.0 and step>=density*1.42):paint_ratio=step/(2.0*density)
	if is_instance_valid(shade) and shade.visible:
		shade.pivot_offset=shade.size*.5
		shade.scale=Vector2.ONE*paint_ratio

func _draw()->void:
	if not room:return
	if hd_deck.visible:hd_deck.border(self)
	else:draw_rect(Rect2(Vector2.ZERO,size),Color.BLACK)
	draw_set_transform(stage.position,0,stage.scale)
	if place in SEAS:
		if not hd_sea.visible:
			water.draw(self,elapsed)
			water.weather(self,elapsed)
	else:
		var dim:=room.get_size()*2
		var paint:=_art_scale()
		var origin:=_paint_origin(paint)
		draw_set_transform(origin,0,paint)
		var storm_cabin:bool=place=="sakai_entry" and (scene.has("bond_index") or scene.has("field") or scene.get("voyage_key","")=="urano10")
		var sway:=roundf(2*sin(elapsed*2.0)) if storm_cabin else 0.0
		if hd_deck.visible:draw_set_transform(origin+Vector2(hd_deck.swell,0)*paint,0,paint)
		elif storm_cabin:draw_set_transform(origin+Vector2(sway,0)*paint,0,paint)
		if _bridge():
			if not HDStage.crossing(self,elapsed,int(scene.step)==12):Props.crossing(self,elapsed,scene.step==12)
		elif not _on_deck() and not hd_deck.visible:
			var area:=Rect2(Vector2(480,221)-dim/2,dim)
			var ink:=Color("#7687ad") if storm_cabin else Color.WHITE
			if not HDStage.scene(self,area,ink):draw_texture_rect(room,area,false,ink)
		if place=="yingtian_hall" or (place=="quanzhou_pier" and scene.get("voyage_key","")=="ming4"):
			var city:="应天" if place=="yingtian_hall" else "宁波"
			var corner:=Vector2(480,221)-dim/2
			if not HDStage.caption(self,corner,city):Props.yamen(self,corner,city)
		if _bindery():
			if not HDStage.table(self):draw_texture_rect_region(room,Rect2(448,277,64,48),Rect2(8,32,32,24))
			if scene.has("bond_index") and int(scene.step)==9 and index in [3,4,5]:
				# A cream cuff and a few drops of paste along the right edge.
				draw_rect(Rect2(506,296,10,6),Color("#fff1cb"))
				draw_rect(Rect2(504,300,2,2),Color.WHITE)
		if hd_deck.visible:hd_deck.paint(self)
		elif _on_deck():Props.deck(self,Vector2(336,53),water.chart.chunk_texture(Vector2i(85,22)),elapsed,-1,actors)
		elif storm_cabin:Props.deck(self,Vector2(480,221)-dim/2,water.chart.chunk_texture(Vector2i(85,22)),elapsed,-1 if scene.get("voyage_key","")=="urano10" else (14 if scene.has("field") else index),actors)
		if place=="rice_room":_rice_table()
		if _chart_desk():_draw_chart()
		if _workshop_sign():
			var hung:=_sign_hung()
			_sign_on_table(Vector2(32,-170) if hung else Vector2.ZERO)
			if chosen==0:_feather_flag(Vector2(444,63))
		if place=="cartagena_shipyard" and (scene.get("raised",false) or scene.get("bond_key","")=="urano_b13_return"):
			_feather_flag(Vector2(444,63))
			# The painted board now hangs by its hooks under the roof, off the desk.
			_sign_on_table(Vector2(32,-170),true)
		if _shore_light():_feather_flag(Vector2(478,79))
		_cast()
		if _shore_light():_draw_signal()
		if storm_cabin and actors.has("伊内斯"):
			var hand:Vector2=actors["伊内斯"].pos.round()
			var side:=-1 if hand.x<480 else 1
			var lower:=smoothstep(.0,.65,age) if index==3 else float(index>3)
			var lamp:=hand+Vector2(side*15,-29+roundf(17*lower))
			if chosen==1:
				if hd_deck.visible:hd_deck.rope.belt(self,hd_deck)
				else:Props.belt(self,actors,index+1,age)
				# Leave the covered lamp on the timber once both hands are needed.
				lamp=Vector2(417,189).lerp(Vector2(397,167),smoothstep(0.,.57,age) if index==11 else 1.).round()
			if hd_deck.visible:hd_deck.rope.lantern(self,lamp,index>=4,elapsed)
			else:Props.cabin_light(self,lamp,index>=4,elapsed)
		if hd_deck.visible:hd_deck.after(self)
		draw_set_transform(stage.position,0,stage.scale)
	if scene.get("voyage_key","")=="urano10" and place=="sakai_entry" and index==5:
		draw_rect(Rect2(0,0,960,439),Color(0,0,0,smoothstep(.34,.92,age)))
	if entered>0 and cut_time<.18:draw_rect(Rect2(0,0,960,439),Color(0,0,0,1-cut_time/.18))

func _rice_table()->void:
	# The two retainers stand on opposite sides of a low lacquer table.
	draw_rect(Rect2(448,234,64,34),Color("#321812"))
	draw_rect(Rect2(450,236,60,28),Color("#ad6042"))
	draw_rect(Rect2(452,238,56,24),Color("#56221a"))
	for x in [450,504]:draw_rect(Rect2(x,268,6,4),Color("#311d1c"))
	var grains:=[Vector2(460,240),Vector2(464,244),Vector2(462,248),Vector2(466,252),Vector2(470,254),
		Vector2(482,244),Vector2(486,242),Vector2(490,240),Vector2(480,246),
		Vector2(484,252),Vector2(486,256),Vector2(472,258),Vector2(478,258),Vector2(494,258)]
	for i in grains.size():
		var p:Vector2=grains[i]
		draw_rect(Rect2(p,Vector2(4,2)),Color("#fff1bb"))
		if index-entered>=2 and i>=9:draw_rect(Rect2(p+Vector2(2,2),Vector2(2,2)),Color("#e4b565"))

func _cast()->void:
	var cast:=actors.keys()
	cast.sort_custom(func(a,b):return actors[a].pos.y<actors[b].pos.y)
	for key in cast:
		var a:Dictionary=actors[key]
		if key=="阿澄" and aside and (cue!="避" or age>=a.duration):continue
		var p:Vector2=a.pos.round()
		var moving:bool=age<a.duration and a.origin!=a.dest
		var target:Vector2=a.dest if moving else (actors[speaker].pos if speaker!=key else (actors[listener].pos if actors.has(listener) else p+Vector2.DOWN))
		if moving and a.has("turn") and age<a.duration*a.get("turn_ratio",.48/1.15):target=a.turn
		var d:Vector2=target-p
		var direction:=("up" if d.y<0 else "down") if absf(d.y)>absf(d.x) else ("left" if d.x<0 else "right")
		if scene.get("voyage_key","")=="urano10" and place=="sunda_shipyard" and index==13 and not moving:
			if key in ["浦野新八郎","阿澄"]:direction="left"
		var sprite:=Bank.get_frame(ROLES[key][0],direction,floori(age*10) if moving else -1)
		# Keep the simulation, gaze and timing unchanged. Match the sprite to
		# the source room's raster (its vertical origin is at the odd line 221).
		if MDGrid.enabled(self) and _room_art():
			var base:=Vector2(480,221)-room.get_size()
			p=base+((p-base)*.5).round()*2.0
		if not HDStage.actor(self,str(ROLES[key][0]),p,direction,floori(age*10) if moving else -1):
			if sprite:draw_texture_rect(sprite,Rect2(p-Vector2(16,32),Vector2(32,32)),false)
	if place=="lantern":
		if not hd_proof.render(self,_sample_beat()):
			if lamp_cue>=0:Props.samples(self,actors,_sample_beat())
			_wick()
	if scene.get("voyage_key","")=="urano10" and place=="sunda_shipyard" and index==13:
		Props.loosen(self,actors,age)
	if scene.get("voyage_key","")=="urano10" and place=="ceuta_pier":
		Props.document(self,"ledger",actors["阿澄"].pos,1,age)
	if cue=="拍":
		var hand:Vector2=actors[speaker].pos.round()+Vector2(-12,-14)
		for j in 2:
			var raised:=roundf(6*absf(sin(minf(age,1.2)*5.236))) if j==1 else 0.0
			draw_rect(Rect2(hand+Vector2(0,-3*j-raised),Vector2(10,3)),Color("#673422"))
			draw_rect(Rect2(hand+Vector2(0,-3*j-raised),Vector2(8,1)),Color("#ffca69"))
	if cue=="牵" and actors.has(listener) and actors[speaker].pos.distance_to(actors[listener].pos)<=44:
		var mid:Vector2=((actors[speaker].pos+actors[listener].pos)*.5).round()+Vector2(0,-9)
		var grip:=roundi(4*smoothstep(0.,.52,age))
		for side in [-1,1]:
			var hand:=mid+Vector2(side*(6-grip),0)
			var sleeve:=Color("#c44824") if side<0 else Color("#24aa85")
			draw_rect(Rect2(mid+Vector2(-11 if side<0 else 3,-3),Vector2(8,6)),Color("#331921"))
			draw_rect(Rect2(mid+Vector2(-10 if side<0 else 4,-2),Vector2(7,4)),sleeve)
			draw_rect(Rect2(hand+Vector2(-2,-2),Vector2(5,4)),Color("#ffda91"))
			draw_rect(Rect2(hand+Vector2(-2,1),Vector2(5,1)),Color("#b66d49"))
	var item:=Props.prop(scene,index)
	if not item.is_empty() and not deciding and face.visible:
		var hand:Vector2=actors[speaker].pos
		var side:=-1 if hand.x>=480 else 1
		if actors.has(listener) and actors[listener].pos.x!=hand.x:
			side=1 if actors[listener].pos.x>hand.x else -1
		var held:=age
		if _home_letter() and index==entered:
			# Let him reach the counter before she offers the envelope.
			held-=float(actors["李光缙"].duration)
			if held<0.0:return
		Props.document(self,item,hand,side,held)

# This overlay multiplies only the MD room and cast, never the portrait or text.
var shade:ColorRect
var lift:=0.0
var watch:=false
var spark:=Vector2.ZERO
var glass:ShaderMaterial

func _night_room()->void:
	if not glass:
		shade=ColorRect.new()
		glass=ShaderMaterial.new()
		glass.shader=Shader.new()
		glass.shader.code="""shader_type canvas_item;
render_mode unshaded, blend_mul;
uniform vec2 light_pos;
uniform bool rich=false;
uniform vec2 room_size;
uniform float power;
void fragment(){
	vec2 p=rich?UV*room_size:floor(UV*room_size*.5)*2.;
	float r=distance(p,light_pos);
	float fall=1.0-smoothstep(0.,161.,r);
	float near_lamp=1.0-smoothstep(1.,66.,r);
	float glow=floor((fall*0.74+near_lamp*0.55)*13.)/13.;
	if(rich)glow=fall*.78+near_lamp*.54;
	vec3 moon=vec3(.30,.36,.54);
	COLOR=vec4(moon+power*glow*vec3(.89,.60,.27),1.);
}"""
		glass.set_shader_parameter("rich",_hd)
		shade.material=glass
		shade.mouse_filter=MOUSE_FILTER_IGNORE
		stage.add_child(shade)
		stage.move_child(shade,0)
	shade.position=Vector2(480,221)-room.get_size()
	shade.size=room.get_size()*2
	glass.set_shader_parameter("room_size",shade.size)
	shade.show()
	watch=false
	lift=0.0

func _lamp(delta:float)->void:
	if not actors.has("洛克"):return
	lift=move_toward(lift,1.0 if watch else 0.0,delta*1.8)
	var h:=smoothstep(0.,1.,lift)
	if lamp_cue<0 and index>=11 and scene.get("port",0)==99:h*=.65
	var beat := _sample_beat()
	if beat>=4:
		var near:=smoothstep(0.,.5,age) if beat==4 else 1.-smoothstep(0.,.5,age) if beat==6 else float(beat==5)
		h*=1.-.7*near
	spark=actors["洛克"].pos.round()+Vector2(18,-14-round(23*h))
	glass.set_shader_parameter("light_pos",spark-shade.position)
	glass.set_shader_parameter("power",(.14+.86*lift)*(1.+.04*sin(elapsed*7.)+.018*sin(elapsed*17.)))

func _wick()->void:
	if lift<.04:return
	draw_rect(Rect2(spark-Vector2(5,6),Vector2(10,13)),Color("#4b2417"))
	draw_rect(Rect2(spark-Vector2(3,4),Vector2(6,9)),Color("#f98624"))
	draw_rect(Rect2(spark-Vector2(2,2),Vector2(4,5)),Color("#fff5a7"))
	draw_rect(Rect2(spark-Vector2(0,3),Vector2(2,5)),Color("#ffffff"))
	draw_line(spark+Vector2(-2,7),spark+Vector2(-8,8+lift*10),Color("#db9a56"),2)

const EXPRESSIONS={"浦野新八郎":Vector2(0,0),"阿澄":Vector2(1,0),"李光缙":Vector2(0,1),"李寓西":Vector2(1,1)}
func _portrait(role:Array)->Texture2D:
	if preload("res://character_portraits.gd").EAST_FACES.has(speaker):return preload("res://character_portraits.gd").for_person(speaker)
	if speaker=="椎名宗景":return preload("res://art/portraits_npc/shiina.png")
	if EXPRESSIONS.has(speaker):
		var alt:=alternate_lines.has(index)
		if debrief and scene.has("bond_index"):
			if speaker=="李光缙":alt=int(scene.step)==4 or (scene.step==12 and chosen==0)
			if speaker=="浦野新八郎":alt=int(scene.step)==12 or (scene.step==13 and chosen==0)
			if speaker=="阿澄":alt=int(scene.step) in [12,13]
		if scene.get("id","")=="petition" and speaker in ["浦野新八郎","阿澄"]:alt=cue!="笑"
		if alt:
			var portrait:=AtlasTexture.new()
			portrait.atlas=preload("res://art/portraits_npc/east_expressions.png")
			var dim:=portrait.atlas.get_size()*.5
			portrait.region=Rect2(EXPRESSIONS[speaker]*dim,dim).grow(-2)
			portrait.filter_clip=true
			return portrait
	if speaker in ["沈棠","伊内斯"]:
		var tile:=AtlasTexture.new()
		tile.atlas=preload("res://art/portraits_npc/east_bonds.png")
		var extent:=tile.atlas.get_size()*.5
		var warm:bool=cue in ["笑","牵","拍"]
		tile.region=Rect2(Vector2(1 if warm else 0,int(role[1]))*extent,extent)
		return tile
	var path:="res://art/portraits_npc/resident_%02d.png"%role[1] if role[1] is int else ("res://art/captains/%s.png"%role[1] if role[1] in ["ming","urano"] else "res://art/story/%s.png"%role[1])
	return load(path)


func _chart_desk()->bool:
	return place=="quanzhou_pier" and scene.get("printed",false)

func _workshop_sign()->bool:
	return place=="cartagena_shipyard" and scene.get("voyage_key","")=="urano13" and not scene.get("raised",false)

func _shore_light()->bool:
	return place=="madeira_pier" and scene.get("voyage_key","")=="urano13"

# A first copy slides across the chart. The pebble marks the old well.
func _draw_chart()->void:
	if not HDStage.table(self,true):draw_texture_rect_region(room,Rect2(448,245,64,32),Rect2(88,56,16,16))
	draw_rect(Rect2(454,243,52,26),INK)
	draw_rect(Rect2(456,245,48,22),Color("#ffe2a0"))
	for p in [Vector2(456,247),Vector2(484,245)]:
		draw_rect(Rect2(p,Vector2(2,18)),Color("#e6b77a"))
	for i in 10:
		var x:int=464+2*[0,3,5,5,6,7,10,11,11,13][i]
		draw_rect(Rect2(x,245+i*2,504-x,2),Color("#77afad"))
		draw_rect(Rect2(x,245+i*2,4,2),Color("#735d46"))
	draw_rect(Rect2(484,249,4,2),Color("#ffe2a0"))
	draw_rect(Rect2(488,253,2,2),Color("#ffe2a0"))
	draw_rect(Rect2(468,259,4,4),RED)
	var at:=Vector2(482,257)
	if scene.get("printed",false):
		var corner:=Vector2(416,240).lerp(Vector2(444,245),smoothstep(.0,.65,age) if index==0 else 1.0).round()
		for i in 3:
			var p:=corner-Vector2(0,i*3)
			draw_rect(Rect2(p,Vector2(29,19)),INK)
			draw_rect(Rect2(p+Vector2(2,1),Vector2(25,16)),Color("#e7c979"))
		draw_rect(Rect2(corner+Vector2(1,-5),Vector2(27,15)),Color("#283b67"))
		draw_rect(Rect2(corner+Vector2(18,-4),Vector2(6,12)),Color("#fff2c3"))
		for i in 4:draw_rect(Rect2(corner+Vector2(2,-4+4*i),Vector2(5,2)),Color("#eddaa0"))
	if index<5:at=Vector2(444,259)
	if index==5:at=Vector2(444,259).lerp(at,smoothstep(.2,.88,age)).round()
	draw_rect(Rect2(at+Vector2(-6,-2),Vector2(12,8)),INK)
	draw_rect(Rect2(at+Vector2(-4,-2),Vector2(8,6)),Color("#797c76"))
	draw_rect(Rect2(at+Vector2(-2,-2),Vector2(4,2)),Color("#eee2c5"))

func _sign_hung()->bool:
	# During a return visit they take the blank board down to write on it.
	return chosen>=0 or (scene.get("return_visit",false) and index<4)

func _sign_on_table(shift:=Vector2.ZERO,painted:=false)->void:
	draw_rect(Rect2(shift+Vector2(434,235),Vector2(92,26)),Color("#401f10"))
	draw_rect(Rect2(shift+Vector2(436,237),Vector2(88,20)),Color("#e5a75b"))
	draw_rect(Rect2(shift+Vector2(436,237),Vector2(88,2)),Color("#ffe4a0"))
	for x in [438,516]:
		draw_rect(Rect2(shift+Vector2(x,245),Vector2(6,2)),Color("#b57439"))
		draw_rect(Rect2(shift+Vector2(x+2,243),Vector2(2,2)),INK)
	if painted or chosen==0:
		var elder:String=scene.get("alias",{}).get("浦野新八郎","浦野新八郎")
		elder=elder.trim_prefix("浦野")
		if elder.is_empty():elder="浦野"
		var brush:=get_theme_default_font()
		draw_string(brush,shift+Vector2(445,252),"阿澄",HORIZONTAL_ALIGNMENT_CENTER,30,14,INK)
		if brush.get_string_size(elder,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x<=40:
			draw_string(brush,shift+Vector2(476,252),elder,HORIZONTAL_ALIGNMENT_CENTER,40,12,INK)
		else:
			# A personal seal fits even when the player's chosen name is long.
			draw_rect(Rect2(shift+Vector2(488,240),Vector2(14,14)),RED)
			draw_string(brush,shift+Vector2(488,252),elder.left(1),HORIZONTAL_ALIGNMENT_CENTER,14,12,Color("#ffdda0"))

func _feather_flag(pin:Vector2)->void:
	var navy:=Color("#242349")
	draw_rect(Rect2(pin-Vector2(24,2),Vector2(48,4)),INK)
	draw_rect(Rect2(pin-Vector2(22,2),Vector2(44,2)),Color("#eaab55"))
	draw_rect(Rect2(pin-Vector2(18,0),Vector2(36,32)),INK)
	draw_rect(Rect2(pin-Vector2(16,0),Vector2(32,30)),navy)
	for x in [-14,8,10]:
		draw_rect(Rect2(pin+Vector2(x,0),Vector2(2,30)),Color("#3e4776"))
	for i in 10:
		var tip:=pin+Vector2(8-2*i,4+2*i)
		var w:=2*mini(i,mini(4,9-i))
		draw_rect(Rect2(tip,Vector2(w+2,2)),Color("#fff4ce"))
		if i in [2,3,5,6,7]:draw_rect(Rect2(tip-Vector2(4,0),Vector2(4,2)),Color("#e3e1d3"))
	for i in 3:draw_rect(Rect2(pin+Vector2(-12+4*i,26),Vector2(2,2)),Color("#eea163"))

func _signal(delta:float)->void:
	# Sumi shields the wick until the ship answers. The warm light rises
	# with the lantern and follows her on the last two lines.
	lift=move_toward(lift,1.0 if index-entered>=2 else 0.,delta*1.9)
	var hand:Vector2=actors["阿澄"].pos if actors.has("阿澄") else _seat(2)
	spark=(hand+Vector2(18,-14-roundf(19*smoothstep(0.,1.,lift)))).round()
	glass.set_shader_parameter("light_pos",spark-shade.position)
	glass.set_shader_parameter("power",.17+lift*(.97+.035*sin(8.*elapsed)))

func _draw_signal()->void:
	if not actors.has("阿澄"):return
	draw_rect(Rect2(spark-Vector2(6,8),Vector2(12,16)),Color("#472512"))
	draw_rect(Rect2(spark-Vector2(4,6),Vector2(8,12)),Color("#b67e42"))
	_wick()
