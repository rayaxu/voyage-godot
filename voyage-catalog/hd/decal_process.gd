extends RefCounted
## Two ships acquired identifying sail marks after their profile paintings
## were finished. A single two-dimensional canvas pass on first use adds
## their colours without changing either source page or depleting page slots.
const DYE = preload("res://hd/badgeplate.gdshader")
const MODELS = ["variant_ming_2", "variant_jp_2"]
static var _done := {}
static var _preparing := false

static func select_plate(key: String, texture: Texture2D) -> Texture2D:
	return _done.get(key, texture)

static func prepare(node:Node, library) -> void:
	if _preparing or _done.size()==MODELS.size() or not is_instance_valid(node): return
	if not node.is_inside_tree() or DisplayServer.get_name()=="headless":return
	_preparing=true
	var pending:={}
	for hull in MODELS:
		if _done.has(hull):continue
		var sheet = library.plate(hull)
		if not sheet is AtlasTexture:continue
		var area:Rect2=sheet.region
		var pov:=SubViewport.new()
		pov.name="ShipColour"+str(hull)
		pov.disable_3d=true
		pov.size=Vector2i(area.size)
		pov.transparent_bg=true
		pov.render_target_update_mode=SubViewport.UPDATE_ONCE
		pov.gui_disable_input=true
		pov.handle_input_locally=false
		var tile:=TextureRect.new()
		tile.texture=sheet
		tile.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
		tile.size=area.size
		var ink:=ShaderMaterial.new()
		ink.shader=DYE
		ink.set_shader_parameter("portion",Vector4(area.position.x,area.position.y,area.size.x,area.size.y))
		ink.set_shader_parameter("lantern",hull=="variant_jp_2")
		tile.material=ink
		pov.add_child(tile)
		node.add_child(pov,false,Node.INTERNAL_MODE_BACK)
		pending[hull]=pov
	await RenderingServer.frame_post_draw
	for hull:String in pending:
		var pov:SubViewport=pending[hull]
		if not is_instance_valid(pov):continue
		var result:=pov.get_texture().get_image()
		pov.queue_free()
		if result==null or result.is_empty() or result.get_used_rect().size.y<result.get_height()/2:continue
		result.generate_mipmaps()
		var plate:=AtlasTexture.new()
		plate.atlas=ImageTexture.create_from_image(result)
		plate.region=Rect2(Vector2.ZERO,Vector2(result.get_size()))
		plate.filter_clip=true
		plate.set_meta("hd_model",hull)
		plate.set_meta("paint",true)
		plate.set_meta("sail_badge",true)
		_done[hull]=plate
	_preparing=false
