extends Control

signal finished
signal changed
const END_TIME := 108.0
const CAPTIONS := [
	"大航海时代……\n无数航海者驾着小船，\n驶向没有海图的\n未知大洋。",
	"多少相逢，多少离别。\n一路上纵有千难万险，\n不屈的意志\n引领他们走向成功。"
]
var captain := "joao"
var seconds := 0.0
var picture := TextureRect.new()
var caption := Label.new()
var phase := -1

func _ready() -> void:
	clip_contents=true
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(picture)
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_color_override("font_color",Color("#f3e4bc"))
	caption.add_theme_color_override("font_outline_color",Color("#201914"))
	caption.add_theme_constant_override("outline_size",3)
	add_child(caption)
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
	caption.visible=phase<2
	if not caption.visible:return
	var extent:=Vector2(256,136)
	var zoom:=minf(size.x/extent.x,size.y/extent.y)
	if zoom<=0:return
	var origin:=(size-extent*zoom)*0.5
	var x:=12 if captain in ["joao","catalina","pietro"] else 126
	var within:=seconds-(38 if phase==1 else 0)
	caption.text=CAPTIONS[phase]
	caption.add_theme_font_size_override("font_size",maxi(11,roundi(10*zoom)))
	caption.size=Vector2((119 if x<100 else 126)*zoom,112*zoom)
	caption.position=origin+Vector2(x,38-clampf(within-5,0,22)*0.8)*zoom
	caption.modulate.a=minf(clampf(within/2,0,1),clampf((33-within)/3,0,1))
