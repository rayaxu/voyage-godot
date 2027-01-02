extends Control
## The hourglass is the only range indicator. Opening a command wheel must
## leave the chart readout unchanged, including in the pixel view.
const Art := preload("res://hd/bank.gd")
const Sheet := preload("res://hd/nautical_instruments.png")
const Book := preload("res://hd/artbook.gd")
const Tiles := preload("res://md_counter_tiles.gd")
const Numbers := preload("res://fonts/md_digits.gd").LIGHT
const Letters := preload("res://fonts/ChillBitmap16.res")
const Parchment := preload("res://interior_ui/scripts/md_parchment.gd")
const Paper := preload("res://hd/paper.gd")
const INK := Color("21190f")
const GOLD := Color("ffe09b")
const HAZARD := Color("ff8665")
# Transparent painted atlas. Keep the brass needle pivot at the exact rose
# center. The three quantities use different aspect ratios, not square crops.
const COMPASS := Rect2(37,15,560,560)
const SYMBOLS := [Rect2(674,22,545,564),Rect2(0,702,622,504),Rect2(733,636,414,606)]
const WIDTHS := [25.,29.,19.]
const RADIUS := 26.
const DIAL_CENTER := Vector2(28.,28.)
var _stock: Dictionary
var _hd := false
var _wind := -1
var _force := 0
var _tray := Rect2()
var _text := PackedStringArray()
var _starts := PackedFloat32Array()
var _inks := PackedColorArray()
var _hint := PackedStringArray()
var _wind_label := ""
var _hover := -1
var _hover_since := -1
var _pointer := Vector2.INF
var _detail := -1
var _paper: StyleBox
var _instruments := Node2D.new()


func _init() -> void:
	name = "SeaSupplies"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Only the illustrations are mipmapped. Keep the MD numerals sharp.
	_instruments.name = "Brass"
	_instruments.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_instruments.show_behind_parent = true
	_instruments.draw.connect(_paint)
	add_child(_instruments)


func _rebuild(game, stock: Dictionary) -> void:
	_hd = Art.on
	_stock = stock
	var days: int = stock.days
	var barrels := float(game.SUPPLY_SCALE)
	var remaining := "—" if days < 0 else "%d天" % days
	if days == 0 and stock.water and stock.food and stock.manned: remaining = "<1天"
	_text = PackedStringArray([str(roundi(stock.water/barrels)), str(roundi(stock.food/barrels)), remaining])
	var water := _tone(stock.water,stock.water_need)
	var food := _tone(stock.food,stock.food_need+stock.spoilage)
	_inks = PackedColorArray([water,food,HAZARD if days>=0 and days<2 else GOLD])
	_starts.clear()
	var span := 0.
	for i in 3:
		_starts.append(span)
		var width := Numbers.get_string_size(_text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		span += (32. if _hd else 24.) + width + (21. if i<2 else 0.)
	_tray = Rect2(64. if _force > 0 else 0., 0., span, 34.)
	size = Vector2(_tray.end.x,68. if _force>0 else 34.)
	_hint = PackedStringArray(["淡水 %s 桶　粮食 %s 桶　水手 %d 人" % [_text[0],_text[1],stock.crew]])
	if days < 0: _hint.append("按当前规则，水粮不消耗")
	elif not stock.manned: _hint.append("水手已全部倒下")
	elif stock.water == 0 or stock.food == 0: _hint.append(game.supply_warning(stock) + "，请尽快补给")
	if stock.spoilage > 0: _hint.append("已计入鼠患造成的粮食损耗")
	_instruments.queue_redraw()
	queue_redraw()


func _tone(left: int, daily: int) -> Color:
	if not left or left < 2*daily: return HAZARD
	return GOLD if left < 4*daily else Color.WHITE


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_pointer = event.position
	elif event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventKey:
		_pointer = Vector2.INF


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_pointer = Vector2.INF


func refresh(host, stock: Dictionary) -> void:
	var game = host.game
	var weather = game.sailing_weather
	var power := clampi(weather.strength,0,7) if Art.on and Art.cues!=0 and weather.period>=0 else 0
	if _hd != Art.on or _stock != stock or power != _force or _wind != weather.direction:
		if _hd != Art.on: _paper = null
		_force = power
		_wind = weather.direction
		_wind_label = "风吹向%s　风力 %d 级" % [game.SailingWeather.DIRECTIONS[posmod(_wind,8)],_force]
		_rebuild(game, stock)
	position = (host.sea._map_rect().position + Vector2(13.,11.)).round()
	var over := -1
	if (_pointer.is_finite() and is_visible_in_tree() and not is_instance_valid(host._command_overlay)
			and not host._has_gameplay_modal()):
		var local := get_global_transform_with_canvas().affine_inverse()*_pointer
		if _tray.has_point(local): over = 0
		elif _force>0 and local.distance_to(DIAL_CENTER) <= RADIUS+4.: over = 1
	if over != _hover:
		_hover = over
		_hover_since = Time.get_ticks_msec()
	var detail := over if Time.get_ticks_msec()-_hover_since >= 240 else -1
	if detail != _detail:
		_detail = detail
		queue_redraw()

# The dial only appears with measurable wind. The red end points *with* the
# wind, just like the chart current. The seven settings sit below the bezel.
func _rose(c: CanvasItem) -> void:
	var at := DIAL_CENTER
	var d := Vector2.UP.rotated(_wind*PI*.25)
	var across := d.orthogonal()
	c.draw_circle(at+Vector2(.4,1.5),RADIUS,Color(.025,.052,.10,.66),true,-1.,true)
	c.draw_texture_rect_region(Sheet,Rect2(at-Vector2.ONE*RADIUS,Vector2.ONE*RADIUS*2.),COMPASS)
	var rim := RADIUS*.95
	c.draw_arc(at,rim,3.74,4.21,12,Color(1.,.96,.71,.86),.9,true)
	# One tapering gleam on the sunward edge and a quieter reflected arc.
	# Keep these still so they never compete with an actual change in wind.
	c.draw_arc(at,rim,.39,.64,8,Color(1.,.91,.55,.84),.83,true)
	var h := at+Vector2(-.703,-.711)*rim
	c.draw_circle(h,2.7,Color(1.,.86,.42,.17),true,-1.,true)
	var points_of_light:=PackedVector2Array()
	for i in 8:
		var length := 3.35 if i%4==0 else (2.55 if i%2==0 else .80)
		points_of_light.append(h+Vector2.UP.rotated(.16+i*PI*.25)*length)
	c.draw_colored_polygon(points_of_light,Color("fffde6"))
	var red := at+d*RADIUS*.88
	var white := at-d*RADIUS*.52
	var side := across*RADIUS*.141
	var points := PackedVector2Array([white,at+side,red,at-side])
	c.draw_colored_polygon(points,Color("fff1c9"))
	c.draw_colored_polygon(PackedVector2Array([at,at+side,red]),Color("ff502a"))
	c.draw_colored_polygon(PackedVector2Array([at,red,at-side]),Color("ac1612"))
	c.draw_line(red,at+side,Color("ffb66b"),.85,true)
	points.append(white)
	c.draw_polyline(points,INK,1.,true)
	c.draw_circle(at,3.3,INK,true,-1.,true)
	c.draw_circle(at,2.4,Color("c67a1b"),true,-1.,true)
	c.draw_circle(at-Vector2(.6,.7),1.26,Color("fff6be"),true,-1.,true)
	for i in 7:
		var gem := at+Vector2.DOWN.rotated((i-3)*.215)*(RADIUS+5.)
		c.draw_circle(gem,2.45,Color("171e26"),true,-1.,true)
		c.draw_circle(gem,1.78,Color("f4ae44") if i<_force else Color("3b5261"),true,-1.,true)
		if i<_force: c.draw_circle(gem-Vector2(.28,.36),1.12,Color("fff9b8"),true,-1.,true)


func _paint() -> void:
	if not _hd or _text.is_empty(): return
	var c := _instruments
	if _force>0: _rose(c)
	for i in 3:
		var region: Rect2 = SYMBOLS[i]
		var span := region.size * (float(WIDTHS[i])/region.size.x)
		var middle := _tray.position+Vector2(_starts[i]+14.,17.)
		var frame := Rect2(middle-span*.5,span)
		c.draw_texture_rect_region(Sheet,Rect2(frame.position+Vector2(.4,1.2),span),region,Color(0,0,0,.76))
		c.draw_texture_rect_region(Sheet,frame,region)


func _caption(font: Font, pen: Vector2, value: String, tint: Color) -> void:
	draw_string_outline(font,pen,value,HORIZONTAL_ALIGNMENT_LEFT,-1,16,5,Color.BLACK)
	draw_string(font,pen,value,HORIZONTAL_ALIGNMENT_LEFT,-1,16,tint)


func _draw() -> void:
	if _text.is_empty(): return
	for i in 3:
		var x := _tray.position.x + _starts[i]
		if i>0:
			var dot := Vector2(x-10,17)
			draw_circle(dot,2.,Color("342317"),true,-1.,true)
			draw_circle(dot,1.27,GOLD,true,-1.,true)
		if not _hd:
			if i < 2:
				draw_texture(Tiles.texture("water" if i == 0 else "food"),Vector2(x+3,9))
			else:
				_hourglass(Vector2(x+11.,17.))
		var pen := Vector2(x+(32. if _hd else 24.),17.+roundf((Numbers.get_ascent(16)-Numbers.get_descent(16))*.5))
		_caption(Numbers,pen,_text[i],_inks[i])
	if _detail >= 0:
		var lines := _hint if _detail==0 else PackedStringArray([_wind_label])
		if _paper == null:
			_paper = Parchment.paper()
			var skin = Book.sample("frame/skin") if _hd else null
			if skin: _paper = Paper.new().adapt(Parchment.paper(),skin,.14,22.)
		var width := 0.
		for line in lines:
			width = maxf(width,Letters.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x)
		var origin := Vector2(_tray.position.x-6.,37.) if _detail==0 else Vector2(-4.,66.)
		var rect := Rect2(origin,Vector2(width+32,20+22*lines.size()))
		draw_style_box(_paper,rect)
		for i in lines.size():
			draw_string(Letters,origin+Vector2(16,26+22*i),lines[i],HORIZONTAL_ALIGNMENT_LEFT,-1,16,INK if i==0 else Color("934021"))


# Classic 16-pixel companion to the two MD counters.
func _hourglass(center: Vector2) -> void:
	var unit := .8
	draw_set_transform(center,0.,Vector2.ONE*unit)
	var gold := Color("dd8730")
	for s in [-1.,1.]:
		var post := Vector2(s*7.5,0)
		draw_line(post+Vector2.UP*9.,post+Vector2.DOWN*9.,INK,3.,false)
		draw_line(post+Vector2.UP*9.,post+Vector2.DOWN*9.,GOLD,1.,false)
		var rim := Vector2(0.,9.*s)
		draw_line(rim+Vector2.LEFT*10,rim+Vector2.RIGHT*10,INK,5.,false)
		draw_line(rim+Vector2.LEFT*9,rim+Vector2.RIGHT*9,gold,3.,false)
		draw_line(rim+Vector2(-8,-.8),rim+Vector2(7,-.8),GOLD,1.,false)
		var bulb := PackedVector2Array([Vector2(-5.5,7*s),Vector2(-5,4*s),Vector2(-1,0),Vector2(1,0),Vector2(5,4*s),Vector2(5.5,7*s)])
		draw_colored_polygon(bulb,Color("c9f5ff"))
		draw_polyline(bulb,INK,1.45,false)
		draw_line(Vector2(-3.5,5.8*s),Vector2(-2,3.5*s),Color.WHITE,1.,false)
	draw_colored_polygon(PackedVector2Array([Vector2(-3,-4),Vector2(3,-4),Vector2(0,0)]),gold)
	draw_colored_polygon(PackedVector2Array([Vector2(-4,6),Vector2(4,6),Vector2(0,3)]),gold)
	draw_line(Vector2(0,-1),Vector2(0,4),Color("f6ab21"),1.,false)
	draw_set_transform(Vector2.ZERO)
