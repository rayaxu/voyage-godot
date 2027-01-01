extends RefCounted
## Merchant book ornament. One narrow mount keeps portrait dimensions and
## pointer behaviour the same on the two renderers. The corner studs never
## overlap the eyes or hairline.
const Artbook=preload("res://hd/artbook.gd")
const Tiles=preload("res://md_counter_tiles.gd")
const EDGE:=Color("#51270e")
const GOLD:=Color("#be8335")
const GLINT:=Color("#ffe695")

static func mount(image:TextureRect,small:=false)->Control:
	var mat:=MarginContainer.new()
	var padding:=1 if small else 4
	for side in ["left","top","right","bottom"]:
		mat.add_theme_constant_override("margin_"+side,padding)
	mat.mouse_filter=Control.MOUSE_FILTER_IGNORE
	mat.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	mat.draw.connect(_frame.bind(mat,small))
	mat.add_child(image)
	return mat

static func _frame(box:Control,small:bool)->void:
	var r:=Rect2(Vector2.ZERO,box.size)
	box.draw_rect(r,Color("#895121") if small else EDGE)
	if small:return
	box.draw_rect(r.grow(-1),GOLD)
	box.draw_line(Vector2(2,1.5),Vector2(r.end.x-2,1.5),GLINT)
	box.draw_line(Vector2(1.5,2),Vector2(1.5,r.end.y-2),GLINT)
	box.draw_rect(r.grow(-3),EDGE)
	for x in [2.0,r.end.x-2]:
		for y in [2.0,r.end.y-2]:
			var c:=Vector2(x,y)
			box.draw_rect(Rect2(c-Vector2(3,3),Vector2(6,6)),EDGE)
			box.draw_rect(Rect2(c-Vector2(2,2),Vector2(4,4)),GOLD)
			box.draw_rect(Rect2(c-Vector2(2,2),Vector2(3,1)),GLINT)
			box.draw_rect(Rect2(c-Vector2(1,1),Vector2(2,2)),Color("#883312"))

# Saturated silk bands distinguish seals from challenges. The focus mark
# and pictograms carry the same information without a colour distinction.
static func _plate(fill:Color,lit:bool)->StyleBoxFlat:
	var plate:=StyleBoxFlat.new()
	plate.bg_color=fill
	plate.border_color=Color("#7b3d11") if lit else EDGE
	plate.set_border_width_all(1)
	for edge in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		plate.set_content_margin(edge,35 if edge==SIDE_LEFT else 9 if edge==SIDE_RIGHT else 2)
	plate.anti_aliasing=false
	return plate

static func mark(button:Button,war:bool)->void:
	button.set_meta("own_focus_style",true)
	button.set_meta("ledger_seal",true)
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	var normal:=Color("#923621") if war else Color("#1b574d")
	var light:=Color("#a44026") if war else Color("#196755")
	for state in ["normal","disabled","hover","pressed","hover_pressed"]:
		var base=normal
		if state=="disabled":base=Color("#756752")
		elif state=="hover":base=light
		elif state.contains("pressed"):base=normal.darkened(.21)
		button.add_theme_stylebox_override(state,_plate(base,state=="hover"))
	button.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	for state in ["font_color","font_focus_color","font_hover_color","font_pressed_color","font_hover_pressed_color"]:
		button.add_theme_color_override(state,Color("#fff5ce"))
	button.add_theme_color_override("font_disabled_color",Color("#f3e5ca"))
	button.draw.connect(_insignia.bind(button,war))

static func _insignia(b:Button,war:bool)->void:
	var cursor_shape:=Control.CURSOR_ARROW if b.disabled else Control.CURSOR_POINTING_HAND
	if b.mouse_default_cursor_shape!=cursor_shape:b.mouse_default_cursor_shape=cursor_shape
	var lit:=b.has_focus() and not b.disabled
	var gold:=GLINT if lit or (b.is_hovered() and not b.disabled) else Color("#cd9953")
	b.draw_rect(Rect2(Vector2(1.5,1.5),b.size-Vector2(3,3)),gold,false,1)
	var h:=b.size.y
	var w:=b.size.x
	var glyph:=minf(24,floorf(h-10))
	var width:=b.get_theme_font("font").get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x
	var place:=maxf(17,floorf((w-width)/2.0)+13-glyph-6)
	var art:Texture2D
	if war:art=Artbook.printed("md_interface/fight.res",preload("res://art/md_interface/fight.res"))
	else:art=Artbook.printed("ui/icon_logbook",preload("res://port_ui/assets/ui/icon_logbook.png"))
	var tint:=Color.WHITE if not b.disabled else Color(.78,.74,.64,.78)
	if art!=null:
		b.draw_texture_rect(art,Rect2(place,floorf((h-glyph)/2.0),glyph,glyph),false,tint)
	if lit:
		var cursor:Texture2D=Artbook.printed("token/pointer",Tiles.texture("pointer"))
		b.draw_texture_rect(cursor,Rect2(5,floorf(h/2.0)-10,10,20),false)
		for x in [3.0,w-5.0]:
			for y in [3.0,h-5.0]:b.draw_rect(Rect2(x,y,2,2),GLINT)
