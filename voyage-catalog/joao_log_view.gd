extends Control

## MD JP end journal. One page per save checkpoint. The four flashbacks
## animate actor tiles over the room layer, using offsets in NTSC frames.
signal next_page
const BookArt=preload("res://hd/bank.gd")
var ink=preload("res://hd/journal.gd").new()
var painted=false

const PAGES := preload("res://art/story/joao_log_pages.png")
const ACTORS := preload("res://art/story/joao_log_actors.png")
const TRACKS := preload("res://art/story/joao_log_tracks.json")
const FACES := preload("res://character_portraits.gd")
const LENGTH := [505, 768, 1543, 768, 991, 768, 577, 768, 733, 768]
const CUES := {
	2: [[696,828,false,"约翰","我是约翰·法雷尔。让我弹支鲁特琴，向您道谢吧。"],
		[828,960,true,"卡特琳娜","我这是怎么了，竟会出手救法雷尔家的人……"],
		[1152,1280,true,"洛克","海盗卡特琳娜！我知道你就在这里！"],
		[1280,1410,true,"洛克","我们是直属埃泽基尔司令的缉捕队！"]],
	4: [[510,640,false,"塔法里一世","且慢，梅孔贝。把真相告诉这些客人吧。"],
		[640,774,false,"塔法里一世","让一切永远蒙在鼓里，对我和这些客人都太残酷了。"]],
	6: [[150,286,true,"恩里科","我要去远方传教了。此去不知何时再见，祝你一路顺风。"]],
	8: [[228,360,true,"卡特琳娜","约翰，这里交给我！趁现在带这姑娘逃出去！"],
		[360,492,false,"约翰","卡特琳娜，这份恩情我记下了！"]],
}

var page := 0
var day_count := 0
var player_name := ""
var elapsed := 0.0
var track_index := 0
var cue_index := -1
var caption := Label.new()
var portrait := TextureRect.new()
var paper := Panel.new()
var canvas := Control.new()
var advancing := false


static func ocean() -> AtlasTexture:
	var tile := AtlasTexture.new()
	tile.set_meta(&"hd_subject","memo/1")
	tile.atlas = PAGES
	tile.region = Rect2(256,0,256,224)
	return tile


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	canvas.size = Vector2(512,448)
	add_child(canvas)
	canvas.draw.connect(_paint)
	canvas.add_child(paper)
	paper.size = Vector2(480,124)
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color("#f5edb5")
	skin.set_border_width_all(4)
	skin.set_corner_radius_all(9)
	skin.border_color = Color("#8d5425")
	paper.add_theme_stylebox_override("panel", skin)
	paper.hide()
	canvas.add_child(portrait)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.size = Vector2(80,96)
	portrait.hide()
	canvas.add_child(caption)
	caption.add_theme_font_size_override("font_size",23 if page == 0 else 21)
	caption.add_theme_constant_override("line_spacing", 4)
	caption.add_theme_color_override("font_color",Color("#342415"))
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if not CUES.has(page):
		caption.position = Vector2(76,54)
		caption.size = Vector2(358,336)
		if page == 0:
			caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			caption.text = "%s\n\n%d 天的航海足迹" % [player_name,day_count]
		else:
			caption.text = preload("res://joao_finale.gd").LINES.epilogue[page].get_slice("　",1)
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	var zoom := minf(size.x/512.0,size.y/448.0)
	canvas.scale = Vector2.ONE * zoom
	canvas.position = ((size - canvas.size * zoom) * 0.5).floor()


func advance() -> void:
	if advancing: return
	advancing = true
	next_page.emit()


func _process(delta: float) -> void:
	if painted!=BookArt.on:
		painted=BookArt.on
		canvas.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if painted else CanvasItem.TEXTURE_FILTER_NEAREST
		canvas.queue_redraw()
	if advancing or not is_visible_in_tree() or not get_window().has_focus(): return
	elapsed += delta * 60.0
	if elapsed >= LENGTH[page]:
		advance()
		return
	seek_view()

func seek_view()->void:
	if not CUES.has(page): return
	var frames: Array = TRACKS.data[(page >> 1)-1]
	var previous := track_index
	while track_index + 1 < frames.size() and frames[track_index+1][0] <= elapsed:
		track_index += 1
	if previous != track_index: canvas.queue_redraw()
	var index: int = CUES[page].find_custom(func(row: Array) -> bool: return elapsed >= row[0] and elapsed < row[1])
	if index == cue_index: return
	cue_index = index
	paper.visible = index >= 0
	portrait.visible = paper.visible
	caption.visible = paper.visible
	if index < 0: return
	var row: Array = CUES[page][index]
	paper.position = Vector2(16, 12 if row[2] else 312)
	portrait.position = paper.position + Vector2(14,14)
	portrait.texture = FACES.for_person(row[3],"joao","lisbon")
	caption.position = paper.position + Vector2(106,6)
	caption.size = Vector2(360,112)
	caption.text = str(row[4]).replace("约翰·法雷尔",player_name).replace("约翰，",player_name.get_slice("·",0)+"，")


func _paint() -> void:
	var sheet := (page >> 1) + 1 if CUES.has(page) else 0
	var origin := Vector2((sheet % 2) * 256, (sheet >> 1) * 224)
	if not ink.base(canvas,sheet,Rect2(Vector2.ZERO,canvas.size)):
		canvas.draw_texture_rect_region(PAGES,Rect2(Vector2.ZERO,canvas.size),Rect2(origin,Vector2(256,224)))
	if not CUES.has(page): return
	for sprite: Array in TRACKS.data[sheet-2][track_index][1]:
		var cell := int(sprite[2])
		var dst := Rect2(int(sprite[0])*2,int(sprite[1])*2,32,32)
		if not ink.part(canvas,cell,dst):
			canvas.draw_texture_rect_region(ACTORS,dst,Rect2(cell%16*16,(cell>>4)*16,16,16))
