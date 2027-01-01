extends RefCounted
## The native window uses tiles 0x680–0x695, including the curled lower
## right corner. Repeat the two-tile edge motif, never stretch the pixels.
const Tiles := preload("res://md_counter_tiles.gd")
const INK := Color("#202020")
const ACTIVE := Color("#972810")
const PAPER := Color("#eeeeac")
static var _skin: StyleBoxTexture

static func paper() -> StyleBoxTexture:
	if _skin != null: return _skin
	var pixels := Tiles.texture("paper").get_image()
	pixels.resize(96,96,Image.INTERPOLATE_NEAREST)
	_skin = StyleBoxTexture.new()
	_skin.texture = ImageTexture.create_from_image(pixels)
	for edge in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		_skin.set_texture_margin(edge,32)
		_skin.set_content_margin(edge,22 if edge in [SIDE_LEFT,SIDE_RIGHT] else 16)
	_skin.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	_skin.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return _skin

static func inset(horizontal := 12, vertical := 12) -> StyleBoxTexture:
	var sheet := paper().duplicate() as StyleBoxTexture
	for edge in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		sheet.set_content_margin(edge,horizontal if edge in [SIDE_LEFT,SIDE_RIGHT] else vertical)
	return sheet

static func selection() -> StyleBoxFlat:
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color("#f6e4a2")
	focus.border_color = Color("#853322")
	focus.set_border_width_all(1)
	return focus

static func choice(button: Button, framed := false) -> void:
	var empty := StyleBoxEmpty.new()
	var highlight: StyleBox = selection() if framed else empty
	for state in ["normal", "disabled", "focus","hover","pressed","hover_pressed"]:
		button.add_theme_stylebox_override(state,empty if state in ["normal","disabled"] else highlight)
	for state in ["focus","hover","pressed","hover_pressed"]:
		button.add_theme_color_override("font_"+state+"_color",ACTIVE)
	button.add_theme_color_override("font_color",INK)
	button.add_theme_color_override("font_disabled_color",Color("#928455"))
	button.set_meta("own_focus_style",true)
	if framed or button.has_meta("md_pointer"): return
	button.set_meta("md_pointer",true)
	button.draw.connect(_draw_pointer.bind(button))

static func _draw_pointer(button: Button) -> void:
	if not button.has_focus() or button.disabled or button.has_meta("awaiting_stock"): return
	var width := button.get_theme_font("font").get_string_size(button.text,HORIZONTAL_ALIGNMENT_LEFT,-1,button.get_theme_font_size("font_size")).x
	var x := maxf(0,floorf((button.size.x-width)*0.5)-17) if button.alignment==HORIZONTAL_ALIGNMENT_CENTER else 0.0
	button.draw_texture_rect(preload("res://hd/artbook.gd").printed("token/pointer",Tiles.texture("pointer")),Rect2(x,floorf(button.size.y/2.0)-12,12,24),false)
