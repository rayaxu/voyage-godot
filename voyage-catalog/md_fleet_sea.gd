extends Control
## Fleet inspection at sea. The water pattern comes from a clear 8x8 tile
## on a fleet plate. Offset the repeats to the plate, not the viewport edge.
const Tiles = preload("res://md_counter_tiles.gd")
const Art = preload("res://ship_art.gd")
const Faces = preload("res://character_portraits.gd")
const SKY = Color("#8baaee")
const HAZE = Color("#acceee")
const ICE = Color("#eeeeee")
const HORIZON = 156
const SEA_SCALE = 3
const PIXEL_SEA = preload("res://regional_water.gdshader")
var painting:ColorRect
var sea: Texture2D
var header: HBoxContainer
var picture: Control
var caption: HBoxContainer
var nameplate: Label
var ship_type: Label
var marker: Label
var face: TextureRect
var skipper: Label
var levels: VBoxContainer
var metrics: HBoxContainer
var equipment: HBoxContainer
var book
var members: Array


const Drafts = preload("res://hd/side_keels.json")
var _keel_id = ""
var _water_style = -1

# The active cell is an AtlasTexture. Only its source rectangle can be
# reflected, regardless of the order in which the book was paged through.
func track_keel(hull:Texture2D, center:Vector2, span:Vector2, roll:float) -> void:
	if not painting.visible or painting.size.x<=0. or painting.size.y<=0.:return
	var ink:ShaderMaterial = painting.material
	var id:String = hull.get_meta("hd_model", "")
	if not hull is AtlasTexture or not Drafts.data.has(id):
		_keel_id=""
		ink.set_shader_parameter("card",Vector4.ZERO)
		return
	if id!=_keel_id:
		_keel_id=id
		var page:Texture2D = hull.atlas
		var r:Rect2 = hull.region
		var location:=r.position/page.get_size()
		var width:=r.size/page.get_size()
		var k:Array = Drafts.data[id]
		ink.set_shader_parameter("broadside",page)
		ink.set_shader_parameter("region",Vector4(location.x,location.y,width.x,width.y))
		ink.set_shader_parameter("ends",Vector2(k[0],k[1]))
		ink.set_shader_parameter("sheer",Vector3(k[2],k[3],k[4]))
	var mode:int = Art.Models.Art.ocean
	if _water_style!=mode:
		_water_style=mode
		ink.set_shader_parameter("palette",2 if mode==6 else (3 if mode==7 else (1 if mode>=5 else 0)))
	var base:Vector2=(center-.5*span)/painting.size
	var width:Vector2=span/painting.size
	ink.set_shader_parameter("card",Vector4(base.x,base.y,width.x,width.y))
	ink.set_shader_parameter("heel",roll*span.x/span.y)


func mount(owner_book) -> void:
	book=owner_book
	painting=ColorRect.new()
	painting.mouse_filter=Control.MOUSE_FILTER_IGNORE
	painting.material=ShaderMaterial.new()
	painting.material.shader=preload("res://hd/vitrine.gdshader")
	painting.material.set_shader_parameter("ink",preload("res://hd/ocean.gd").grain())
	painting.show_behind_parent=true
	add_child(painting)
	painting.visible=Art.Models.Art.on
	name="MDSeaRegister"
	mouse_filter=MOUSE_FILTER_IGNORE
	texture_filter=TEXTURE_FILTER_NEAREST
	texture_repeat=TEXTURE_REPEAT_ENABLED
	size_flags_vertical=SIZE_EXPAND_FILL
	var tile:=Tiles.texture("fleet_caravela_latina").get_image().get_region(Rect2i(0,0,8,8))
	sea=ImageTexture.create_from_image(tile)
	var view=book.host
	members=view._officer_roster_snapshot().members
	header=HBoxContainer.new()
	header.name="Status"
	header.alignment=BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation",18)
	add_child(header)
	face=TextureRect.new()
	face.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.custom_minimum_size=Vector2(80,96)
	face.texture_filter=TEXTURE_FILTER_NEAREST
	face.size_flags_vertical=SIZE_SHRINK_CENTER
	header.add_child(face)
	var owner_column:=VBoxContainer.new()
	owner_column.alignment=BoxContainer.ALIGNMENT_CENTER
	owner_column.custom_minimum_size.x=130
	header.add_child(owner_column)
	skipper=view._label(owner_column,"",18,Color("#002020"))
	skipper.clip_text=true
	skipper.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	levels=VBoxContainer.new()
	owner_column.add_child(levels)
	metrics=HBoxContainer.new()
	metrics.add_theme_constant_override("separation",22)
	metrics.alignment=BoxContainer.ALIGNMENT_CENTER
	header.add_child(metrics)
	equipment=HBoxContainer.new()
	equipment.add_theme_constant_override("separation",14)
	equipment.size_flags_vertical=SIZE_SHRINK_CENTER
	header.add_child(equipment)
	caption=HBoxContainer.new()
	caption.add_theme_constant_override("separation",22)
	caption.alignment=BoxContainer.ALIGNMENT_CENTER
	add_child(caption)
	nameplate=view._label(caption,"",21,Color.WHITE)
	ship_type=view._label(caption,"",17,Color("#ffeeac"))
	marker=view._label(caption,"",17,Color.WHITE)
	for label in [nameplate,ship_type,marker]:
		label.add_theme_color_override("font_outline_color",Color("#002044"))
		label.add_theme_constant_override("outline_size",3)
	resized.connect(_layout)

func _layout() -> void:
	var hi:=Art.Models.Art.on
	painting.visible=hi
	if hi:
		painting.position=Vector2.ZERO
		painting.size=size+Vector2.DOWN*61.
		painting.material.set_shader_parameter("aspect",size.x/maxf(1.,size.y+61.))
		painting.material.set_shader_parameter("skyline",(HORIZON+39.)/maxf(1.,size.y+61.))
	header.position=Vector2(0,8)
	header.size=Vector2(size.x,HORIZON-18)
	caption.position=Vector2(0,size.y-38)
	caption.size=Vector2(size.x,34)
	if is_instance_valid(picture):
		if hi:
			var a:=minf(324.,maxf(96.,size.y-HORIZON-41.))
			picture.custom_minimum_size=Vector2(1.48*a,a)
			picture.size=picture.custom_minimum_size
		picture.position=((Vector2(size.x,size.y-54)-picture.size-Vector2(0,HORIZON))*0.5).floor()+Vector2(0,HORIZON)
	queue_redraw()

func inspect(ship:Dictionary, vessel:Control, native_plate:bool) -> void:
	var view=book.host
	var game=view.game
	picture=vessel
	if picture.get_parent()!=self: picture.reparent(self,false)
	picture.custom_minimum_size=Vector2(64,48)*SEA_SCALE if native_plate else Vector2(262,196)
	picture.size=picture.custom_minimum_size
	if not native_plate and not Art.Models.Art.on:
		var tint := ShaderMaterial.new()
		tint.shader=PIXEL_SEA
		picture.material=tint
	else: picture.material=null
	var assigned:String = game.captain_id if book.index==0 else game.crew_officer(ship.id,"captain")
	var officer:Dictionary={}
	for member:Dictionary in members:
		if member.id==assigned:
			officer=member
			break
	var portrait:Texture2D
	var path:String = officer.get("portrait_path","")
	if not path.is_empty() and not path.ends_with("generated_layers.png") and ResourceLoader.exists(path):
		portrait=load(path) as Texture2D
	if not officer.is_empty() and not Faces.is_portrait(portrait):portrait=Faces.for_officer(officer)
	if not officer.is_empty() and not Faces.is_portrait(portrait):portrait=Faces.for_person(str(officer.name))
	face.texture=portrait
	skipper.text=str(officer.get("name","未任命船长"))
	skipper.tooltip_text=skipper.text
	nameplate.text=ship.name
	ship_type.text=book.hull.text
	marker.text="%d / %d"%[book.index+1,book.roster.size()]
	for area:Control in [levels,metrics,equipment]:
		for child in area.get_children():
			area.remove_child(child)
			child.queue_free()
	book._metric(levels,"nav_lv",str(officer.get("nav_lv","—")),"航海等级")
	book._metric(levels,"battle_lv",str(officer.get("combat_lv","—")),"战斗等级")
	var motion := _column()
	book._metric(motion,"turn",str(int(ship.rudder)),"转向")
	book._metric(motion,"sail",str(int(ship.propulsion)),"推进")
	book._metric(motion,"gunports",str(ship.hull),"船体耐久")
	var complement := _column()
	book._metric(complement,"sailors",str(ship.crew),"在船水手")
	book._metric(complement,"cannon",str(ship.guns),"火炮")
	book._metric(complement,"cargo","%d/%d"%[ship.occupied,ship.hold],"货舱")
	var store := _column()
	for kind in ["water","food"]:
		book._metric(store,kind,game.stock_text(kind,book.index),game.SUPPLY_NAMES[kind])
	book._metric(store,"ammo",str(ship.ammo),"炮弹")
	for area: Control in [store,complement,motion]:
		for tile: TextureRect in area.find_children("*","TextureRect",true,false):
			var x:=tile.custom_minimum_size
			if x.y>32: tile.custom_minimum_size = Vector2(48,32)
	var gun:=int(game.SAILING_GUN_IDS.get(ship.gun_kind,2)) if ship.guns>0 else 0
	var carving:=int(ship.figure)+1
	_part("cannon_%02d"%gun,game.FleetYard.CANNONS[ship.gun_kind].name if gun else "未装炮")
	_part("figure_%02d"%carving,game.FleetYard.FIGUREHEADS[carving-1] if carving else "未装船首像")
	_layout()

func _part(key:String,hint:String) -> void:
	var tile:=Tiles.icon(key,2)
	tile.mouse_filter=MOUSE_FILTER_STOP
	tile.tooltip_text=hint
	equipment.add_child(tile)

func _column() -> VBoxContainer:
	var group:=VBoxContainer.new()
	group.alignment=BoxContainer.ALIGNMENT_CENTER
	group.add_theme_constant_override("separation",2)
	metrics.add_child(group)
	return group

func _draw()->void:
	if Art.Models.Art.on:return
	var water:=Vector2(0,HORIZON)
	draw_rect(Rect2(0,0,size.x,HORIZON),SKY)
	draw_rect(Rect2(0,HORIZON-16,size.x,12),HAZE)
	for x in range(-10,int(size.x)+44,2):
		var high:=posmod(x*11 + (x/30)*17,23)
		if high>9: draw_rect(Rect2(x,HORIZON-9-2*(high%3),6,2),ICE)
		if posmod(x/54,5) in [0,4]:
			draw_rect(Rect2(x,HORIZON-16-2*(high%5),8,2),HAZE)
	var origin:=picture.position if is_instance_valid(picture) else water
	var step:=8*SEA_SCALE
	var left:=fposmod(origin.x,step)-step
	var top:=fposmod(origin.y-HORIZON,step)-step
	# Use a single tiled draw call, clipped precisely at the horizon.
	var region:=Rect2(-left/SEA_SCALE,-top/SEA_SCALE,size.x/SEA_SCALE,(size.y+60-HORIZON)/SEA_SCALE)
	draw_texture_rect_region(sea,Rect2(water,Vector2(size.x,size.y+60-HORIZON)),region,Color.WHITE,false,false)
