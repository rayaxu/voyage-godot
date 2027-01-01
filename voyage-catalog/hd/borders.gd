extends RefCounted
const Art=preload("res://hd/bank.gd")
const Book=preload("res://hd/artbook.gd")
const Native=preload("res://interior_ui/scripts/md_parchment.gd")
const Border=preload("res://hd/paper.gd")
const Faces=preload("res://hd/portraits.gd")
const GROUP=&"hd_surfaces"
const CLICK=&"hd_button_tile"
const EMBLEMS=&"sea_inline_flags"
const OLD_ICON=&"default_illustration"
const RAW=&"hd_folio"
const PAPER_FILTER=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
var host
var tree
var active:=false
var faces:=true
var round_faces:=true
var medium:="c"
var busy:={}
func begin(node):
	host=node
	tree=node.get_tree()
	active=Art.on
	for k in ["Panel","PanelContainer","Button"]:
		for child in node.find_children("*",k,true,false):mount(child)
	tree.node_added.connect(mount)
func mount(node):
	if not (node is Panel or node is PanelContainer or node is Button):return
	if not is_instance_valid(host) or not host.is_ancestor_of(node) or node.is_in_group(GROUP):return
	node.add_to_group(GROUP)
	var cb=observe.bind(node)
	if not node.draw.is_connected(cb):node.draw.connect(cb)
	if active:observe(node)
func refresh():
	if Art.on==active and faces==Art.illustrated_faces and round_faces==Art.round_faces and medium==Art.portrait_style:return
	var changed=faces!=Art.illustrated_faces or round_faces!=Art.round_faces or medium!=Art.portrait_style
	medium=Art.portrait_style
	round_faces=Art.round_faces
	faces=Art.illustrated_faces
	active=Art.on
	for node in tree.get_nodes_in_group(EMBLEMS):
		if not host.is_ancestor_of(node):continue
		node.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if active else int(node.get_meta(EMBLEMS))
		if node is OptionButton:
			node.get_popup().canvas_item_default_texture_filter=Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if active else int(node.get_popup().get_meta(EMBLEMS))
			for i in node.item_count:
				var icon=node.get_item_icon(i)
				if icon and icon.has_method("stroke"):icon.emit_changed()
		node.queue_redraw()
	for node in tree.get_nodes_in_group(GROUP):
		if not host.is_ancestor_of(node):continue
		if changed and node.has_meta(OLD_ICON) and Faces.depicted(Faces.identity(node.get_meta(OLD_ICON).input)):
			restore(node)
		apply(node)
		node.queue_redraw()
func stop():
	active=false
	if is_instance_valid(tree) and tree.node_added.is_connected(mount):tree.node_added.disconnect(mount)
	if is_instance_valid(tree) and is_instance_valid(host) and host.is_inside_tree():
		for node in tree.get_nodes_in_group(GROUP):
			if not host.is_ancestor_of(node):continue
			if node.draw.is_connected(observe.bind(node)):node.draw.disconnect(observe.bind(node))
			restore(node)
			node.remove_from_group(GROUP)
	tree=null
	host=null
func restore(node):
	if node.has_meta(RAW):
		var old=node.get_meta(RAW)
		if node.texture_filter==PAPER_FILTER:node.texture_filter=old.prior_filter
		node.remove_meta(RAW)
		if node.get_theme_stylebox(&"panel")==old.replacement:
			if old.override:node.add_theme_stylebox_override(&"panel",old.paper)
			else:node.remove_theme_stylebox_override(&"panel")
	if node.has_meta(OLD_ICON):
		var old=node.get_meta(OLD_ICON)
		node.remove_meta(OLD_ICON)
		if node.icon==old.paint:node.icon=old.input
		if old.cap:node.add_theme_constant_override(&"icon_max_width",old.maximum)
		else:node.remove_theme_constant_override(&"icon_max_width")
		node.texture_filter=old.filter
func observe(node):
	if not active:return
	if node is Button:
		if not node.icon and not node.has_meta(OLD_ICON):return
		if node.has_meta(OLD_ICON) and node.icon==node.get_meta(OLD_ICON).paint:return
	else:
		if node.has_meta(RAW):
			if node.get_meta(RAW).replacement==node.get_theme_stylebox(&"panel"):return
		elif not node.has_theme_stylebox_override(&"panel") and node.theme_type_variation not in [&"ScrollDialoguePanel",&"LedgerPanel",&"WoodFramePanel"]:return
	# Fonts, focus and mouse state are never overwritten. Drawing is a
	# notification so apply style changes after the current canvas pass.
	if node.is_queued_for_deletion():return
	if busy.has(node.get_instance_id()):return
	busy[node.get_instance_id()]=true
	_defer.call_deferred(node.get_instance_id())
func _defer(id):
	busy.erase(id)
	if not is_instance_id_valid(id):return
	var node=instance_from_id(id)
	if not is_instance_valid(host) or not is_instance_valid(node) or not node.is_inside_tree() or node.is_queued_for_deletion() or not host.is_ancestor_of(node):return
	apply(node)
func apply(node):
	if not active:
		restore(node)
		return
	if node is Button:
		if node.has_meta(OLD_ICON):
			if node.icon==node.get_meta(OLD_ICON).paint:return
			restore(node)
		if not node.icon:return
		var key=Faces.identity(node.icon)
		if not key or (not Art.illustrated_faces and Faces.depicted(key)):return
		var drawing=Faces.sample(key)
		if not drawing:return
		var original:Texture2D=node.icon
		var maximum=node.get_theme_constant(&"icon_max_width")
		var width=maximum if maximum>0 else roundi(original.get_width())
		var icon=Sized.new()
		icon.use_texture(original,drawing)
		node.set_meta(OLD_ICON,{"input":original,"paint":icon,"cap":node.has_theme_constant_override(&"icon_max_width"),"maximum":maximum,"filter":node.texture_filter})
		node.add_theme_constant_override(&"icon_max_width",width)
		node.icon=icon
		node.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		return
	var old=node.get_theme_stylebox(&"panel")
	if node.has_meta(RAW):
		var previous=node.get_meta(RAW)
		if old==previous.replacement:return
		if node.texture_filter==PAPER_FILTER:node.texture_filter=previous.prior_filter
		node.remove_meta(RAW)
	if not old is StyleBoxTexture or not old.texture:return
	var new_box
	# Preserve custom wood, inset and portrait frames. A street conversation
	# can have the original rolled sheet without an explicit panel override.
	var dialogue=node.theme_type_variation==&"ScrollDialoguePanel" and old.texture.resource_path=="res://interior_ui/assets/ui/panel_scroll_rolled.png"
	if old.texture==Native.paper().texture or dialogue:
		var p=Book.sample("frame/skin")
		if p:new_box=Border.new().adapt(old,p)
	if new_box and new_box.get_minimum_size()==old.get_minimum_size():
		node.set_meta(RAW,{"replacement":new_box,"paper":old,"override":node.has_theme_stylebox_override(&"panel"),"prior_filter":node.texture_filter})
		node.texture_filter=PAPER_FILTER
		node.add_theme_stylebox_override(&"panel",new_box)

class Sized extends Texture2D:
	var bounds:=Vector2i.ZERO
	var picture:Texture2D
	var calls:=0
	func use_texture(raw:Texture2D,painted:Texture2D):
		bounds=raw.get_size()
		picture=painted
	func _get_width()->int:return bounds.x
	func _get_height()->int:return bounds.y
	func _has_alpha()->bool:return true
	func _draw(to:RID,p:Vector2,tint:Color,flip:bool) -> void:
		_draw_rect(to,Rect2(p,bounds),false,tint,flip)
	func _draw_rect(to:RID,dest:Rect2,_tile:bool,tint:Color,flip:bool) -> void:
		calls+=1
		var ratio=picture.get_size()
		var fit=ratio*minf(dest.size.x/ratio.x,dest.size.y/ratio.y)
		picture.draw_rect(to,Rect2(dest.get_center()-fit*.5,fit),false,tint,flip)
	func _draw_rect_region(to:RID,dest:Rect2,src:Rect2,tint:Color,flip:bool,clip:bool) -> void:
		calls+=1
		var ratio=picture.get_size()/Vector2(bounds)
		picture.draw_rect_region(to,dest,Rect2(src.position*ratio,src.size*ratio),tint,flip,clip)
