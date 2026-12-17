extends Control

signal finished
signal changed
const END_TIME := 108.0
# MD credits at 60 Hz. A line is 24 picture pixels high and travels one
# pixel in seven frames. The two paragraphs share the same six-line layout.
const CAPTIONS := [
	"大航海时代……\n那时候，许多水手\n驾着小小的帆船，\n驶向陌生的大海。\n前方的航路，\n海图上还找不到。",
	"一路上，有人同行，\n也有人就此别过。\n有欢喜，有艰险，\n也有片刻的安宁。\n他们始终不肯放弃，\n终于得偿所愿。"
]
var captain := "joao"
var commissioner:=false
var closing:=""
var seconds := 0.0
var picture := TextureRect.new()
var caption := Label.new()
var scroll_window:Control
var portrait := TextureRect.new()

func _has_letter() -> bool:
	return captain in ["ming","urano"] and not closing.is_empty()
var phase := -1

func _ready() -> void:
	clip_contents=true
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop:=ColorRect.new()
	backdrop.color=Color.BLACK
	backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	add_child(picture)
	portrait.mouse_filter=Control.MOUSE_FILTER_IGNORE
	portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(portrait)
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_color_override("font_color",Color("#f3e4bc"))
	caption.add_theme_color_override("font_outline_color",Color("#201914"))
	caption.add_theme_constant_override("outline_size",3)
	if captain in ["ming","urano"]:
		add_child(caption)
	else:
		scroll_window=Control.new()
		scroll_window.mouse_filter=Control.MOUSE_FILTER_IGNORE
		scroll_window.clip_contents=true
		add_child(scroll_window)
		var face:=FontVariation.new()
		face.base_font=preload("res://fonts/NotoSansSC.ttf")
		face.variation_embolden=0.65
		caption.add_theme_font_override("font",face)
		caption.autowrap_mode=TextServer.AUTOWRAP_OFF
		caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
		scroll_window.add_child(caption)
	_refresh()

func _process(delta: float) -> void:
	if not is_visible_in_tree() or not get_window().has_focus():return
	advance(delta)

func advance(delta: float) -> void:
	seconds=clampf(seconds+delta,0,END_TIME)
	if seconds>=END_TIME:
		set_process(false)
		finished.emit()
		return
	_refresh()

func skip_scene() -> void:
	var marks:=[38.0,78.0,99.0,END_TIME]
	if _has_letter():marks.insert(1,56.0)
	for mark: float in marks:
		if mark>seconds:
			advance(mark-seconds)
			return

func _refresh() -> void:
	var next:=0 if seconds<38 else (1 if seconds<78 else (2 if seconds<99 else 3))
	if next!=phase:
		phase=next
		var key: String=["epilogue_"+captain,"epilogue_"+captain,"ending_fin","ending_koei"][phase]
		picture.texture=load("res://art/story/%s.png"%key)
		changed.emit()
	var letter:=_has_letter() and phase==1 and seconds>=56
	portrait.visible=letter
	picture.modulate=Color.WHITE
	if _has_letter() and phase==1:
		picture.modulate=Color.WHITE.lerp(Color(.15,.15,.15),smoothstep(54,58,seconds))
	caption.visible=phase<2
	if not caption.visible:return
	var extent:=Vector2(256,169) if phase<2 and captain in ["ming","urano"] else Vector2(256,136)
	var zoom:=minf(size.x/extent.x,size.y/extent.y)
	if zoom<=0:return
	var origin:=(size-extent*zoom)*0.5
	if scroll_window!=null:
		_scroll_caption(origin,extent,zoom)
		return
	var x:=9
	var within:=seconds-(38 if phase==1 else 0)
	if captain=="ming":
		var duty:="光缙领命巡海，" if commissioner else "光缙辞官归商，"
		caption.text=["许栋兵败，\n东海商路重开。\n"+duty+"\n长风号再度起航。","《海国见闻录》\n再版那年，\n东湾船夫的字\n也刻进了书里。"][phase]
	elif captain=="urano":
		caption.text=["牙买加自由船坞，\n檐下那面白羽旗，\n翻过来，依旧是\n阿澄的三道回针。","哈瓦那来的船，\n认得湾口的灯。\n公账的头一笔，\n片羽丸，母港。"][phase]
	if letter:
		if portrait.texture==null:
			var tile:=AtlasTexture.new()
			tile.atlas=preload("res://art/portraits_npc/east_bonds.png")
			var dim:=tile.atlas.get_size()*.5
			tile.region=Rect2(Vector2(1,0 if captain=="ming" else 1)*dim,dim)
			portrait.texture=tile
		portrait.position=origin+Vector2(24,49)*zoom
		portrait.size=Vector2(68,71)*zoom
		caption.text=closing
		x=104
		within=seconds-56
	caption.add_theme_font_size_override("font_size",maxi(11,roundi(10*zoom)))
	caption.size=Vector2((150 if letter else (119 if x<100 else 126))*zoom,112*zoom)
	caption.position=origin+Vector2(x,38-clampf(within-5,0,22)*0.8)*zoom
	var end_at:=33.0
	if _has_letter() and phase==1:
		end_at=21.0 if letter else 18.0
		if letter:caption.position=origin+Vector2(x,84)*zoom-Vector2(0,caption.get_minimum_size().y*.5)
	caption.modulate.a=minf(clampf(within/2,0,1),clampf((end_at-within)/3,0,1))
	portrait.modulate.a=caption.modulate.a

func _scroll_caption(origin:Vector2, extent:Vector2, zoom:float)->void:
	# Clip to the painted rectangle, so widescreen bars stay black. Leave
	# Catalina's hand and the coins at the foot of the picture uncovered.
	scroll_window.position=origin.round()
	scroll_window.size=(extent*zoom).round()
	var left:=captain in ["joao","catalina","pietro"]
	var x:=8.0 if left else 132.0
	var font_px:=maxi(1,floori(10.0*zoom))
	if caption.text!=CAPTIONS[phase] or caption.get_theme_font_size("font_size")!=font_px:
		caption.text=CAPTIONS[phase]
		caption.add_theme_font_size_override("font_size",font_px)
	var spacing:=roundi(24*zoom)-caption.get_theme_font("font").get_height(font_px)
	if caption.get_theme_constant("line_spacing")!=roundi(spacing):
		caption.add_theme_constant_override("line_spacing",roundi(spacing))
	# Use elapsed time so reopening a save or skipping a scene stays in sync.
	var y:=112.0-seconds*60.0/7.0 if phase==0 else 40.0-(seconds-48.0)*60.0/7.0
	caption.position=Vector2(x*zoom,y*zoom).round()
	caption.size=Vector2(102,144)*zoom
