extends Texture2D
## Company crests inside a line of type or a popup are not TextureRects.
## Preserve their original advance even when swapping pictures with F8.
const Paint=preload("res://hd/portraits.gd")
const Art=preload("res://hd/bank.gd")
const GROUP=&"sea_inline_flags"
var base:Texture2D
var brush:Texture2D
var key:=""
var calls:=0
var high:=false
static func registered(container:Control,original:Texture2D)->Texture2D:
	if original==null:return null
	var item=new()
	item.base=original
	item.key=Paint.identity(original)
	if not container.is_in_group(GROUP):container.add_to_group(GROUP)
	if not container.has_meta(GROUP):
		container.set_meta(GROUP,container.texture_filter)
	item.stroke()
	if container is OptionButton:
		var popup=container.get_popup()
		if not popup.has_meta(GROUP):popup.set_meta(GROUP,popup.canvas_item_default_texture_filter)
		if Art.on:popup.canvas_item_default_texture_filter=Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	container.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if Art.on else int(container.get_meta(GROUP))
	return item
func stroke()->Texture2D:
	high=Art.on
	if not high:return base
	if not brush:brush=Paint.sample(key)
	return brush if brush else base
func _get_width()->int:return base.get_width() if base else 1
func _get_height()->int:return base.get_height() if base else 1
func _has_alpha()->bool:return true
func _draw(to:RID,p:Vector2,tint:Color,flip:bool)->void:
	_draw_rect(to,Rect2(p,base.get_size()),false,tint,flip)
func _draw_rect(to:RID,dest:Rect2,tiled:bool,tint:Color,flip:bool)->void:
	calls+=1
	var emblem=stroke()
	if emblem==base:
		base.draw_rect(to,dest,tiled,tint,flip)
		return
	var ratio=emblem.get_size()
	var fit=ratio*minf(dest.size.x/ratio.x,dest.size.y/ratio.y)
	emblem.draw_rect(to,Rect2(dest.get_center()-fit*.5,fit),false,tint,flip)
func _draw_rect_region(to:RID,dest:Rect2,src:Rect2,tint:Color,flip:bool,clip:bool)->void:
	calls+=1
	var emblem=stroke()
	if emblem==base:
		base.draw_rect_region(to,dest,src,tint,flip,clip)
		return
	var xy=emblem.get_size()/base.get_size()
	emblem.draw_rect_region(to,dest,Rect2(src.position*xy,src.size*xy),tint,flip,clip)
