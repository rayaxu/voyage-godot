extends Node
const People=preload("res://hd/people.gd")
var actors=People.new()
var borders=preload("res://hd/borders.gd").new()
var paintings=preload("res://hd/portraits.gd").new()
const Art=preload("res://hd/bank.gd")
const Ningbo=preload("res://hd/ningbo.gd")
const Lisbon=preload("res://hd/lisbon.gd")
const City=preload("res://hd/town.gd")
const Gallery=preload("res://hd/painted.gd")
var proofs=false
const Promenade=preload("res://hd/street.gd")
const Ground=preload("res://hd/street_ground.gd")
signal display_changed
const SEA_LIGHT=["固定白昼","柔和昼夜","完整昼夜"]
const LIGHT_NAMES=["随游戏时间","清晨","白昼","黄昏","夜间"]
const PERIODS=["dawn","day","dusk","night"]
const DISPLAY="user://hd_edition_1228.cfg"
var port
var town
var ground
var active_key:=""
var host
var paper:CanvasItem
var paper_on:=false
var photo:=false
var _last:=0
var live_previews:=true
var indoor
var previous_room:Material
var previous_stage
var view_kind:=""
var inside_materials:={}
var masking:={}
const Rooms=preload("res://hd/rooms.gd")
var decorated:=""
const GREETING=preload("res://hd/tejo_greeting.gdshader")
const EDGE=preload("res://hd/counter.gdshader")
const STOOLS=preload("res://hd/stools.json")
const STOOL=preload("res://hd/stool.gdshader")

func _ready():
	name="VoyageHD"
	process_priority=111
	host=get_parent()
	var config:=ConfigFile.new()
	if config.load(DISPLAY)==OK:

		Art.on=bool(config.get_value("display","high_resolution",true))
		Art.round_faces=bool(config.get_value("display","round_faces",true))
		Art.paint_battle=bool(config.get_value("display","paint_battle",true))
		Art.paint_finds=bool(config.get_value("display","paint_finds",true))
		var saved_art=config.get_value("display","portrait_style","f")
		Art.portrait_style=saved_art if saved_art in ["a","b","c","d","e","f"] else "f"
		Art.round_walkers=bool(config.get_value("display","round_walkers",true))
		Art.illustrated_faces=bool(config.get_value("display","faces_2d",true))
		Art.illustrated_walkers=bool(config.get_value("display","walkers_2d",true))
		Art.cues=clampi(int(config.get_value("display","air_at_sea",2)),0,2)
		Art.sea_light=clampi(int(config.get_value("display","sea_light",1)),0,2)

	var style_choice:Variant=config.get_value("display","tactics_ink",0)
	Art.tactics_ink=style_choice if typeof(style_choice)==TYPE_INT and style_choice in [0,1,2] else 0
	Art.course_dial=_read_switch(config,"course_dial")
	Art.hold_style=_read_switch(config,"hold_style")
	Art.rubbing_style=_read_switch(config,"rubbing_style")
	Art.ocean=read_surface(config)
	paintings.begin(host)
	borders.begin(host)

static func read_surface(config:ConfigFile) -> int:
	var saved=config.get_value("display","ocean",Art.DEFAULT_OCEAN)
	if typeof(saved) != TYPE_INT or saved < 0 or saved >= Art.SEA_CODES.size():
		return Art.DEFAULT_OCEAN
	# The previous build recorded E even if only the lighting was changed.
	# After the first selection, explicit E and E2 choices both persist.
	if saved == 4 and not config.has_section_key("display","ocean_revision"):
		return Art.DEFAULT_OCEAN
	return saved

func remember():
	var config:=ConfigFile.new()
	config.load(DISPLAY)
	config.set_value("display","high_resolution",Art.on)
	config.set_value("display","round_faces",Art.round_faces)
	config.set_value("display","portrait_style",Art.portrait_style)
	config.set_value("display","paint_battle",Art.paint_battle)
	config.set_value("display","paint_finds",Art.paint_finds)
	config.set_value("display","round_walkers",Art.round_walkers)
	config.set_value("display","faces_2d",Art.illustrated_faces)
	config.set_value("display","walkers_2d",Art.illustrated_walkers)
	config.set_value("display","ocean",Art.ocean)
	config.set_value("display","ocean_revision",2)
	config.set_value("display","air_at_sea",Art.cues)
	config.set_value("display","sea_light",Art.sea_light)

	config.set_value("display","tactics_ink",Art.tactics_ink)
	config.set_value("display","course_dial",Art.course_dial)
	config.set_value("display","hold_style",Art.hold_style)
	config.set_value("display","rubbing_style",Art.rubbing_style)
	config.save(DISPLAY)

var ocean_label:Label
var signal_until:=.0
func render_mode(high:bool,notify:=true):
	if Art.on==high:return
	Art.on=high
	remember()
	for plate in get_tree().get_nodes_in_group(&"switchable_ship_plates"):
		if not plate.is_queued_for_deletion():preload("res://ship_art.gd").refresh_plate(plate)
	if Art.on:
		host._update_display()
		sync_scene()
	else:
		sync_scene()
		host._update_display()
	display_changed.emit()
	if notify:_show_choice("手绘高清" if high else "像素    "+host._display_mode_name())
func choose_surface(index:int,notify:=true):
	if index<0 or index>=Art.SEA_CODES.size():return
	Art.ocean=index
	remember()
	display_changed.emit()
	if notify:_show_choice("海面 "+Art.SEA_CODES[Art.ocean]+"    "+preload("res://hd/ocean.gd").DESC[Art.ocean])

func choose_book(enabled:bool,battle:bool):
	if battle:Art.paint_battle=enabled
	else:Art.paint_finds=enabled
	remember()
	sync_scene()
	display_changed.emit()
	if battle:
		var combat=host.find_child("FleetBattle",true,false)
		if is_instance_valid(combat) and is_instance_valid(combat._map):combat._map.queue_redraw()

func choose_faces(index:int):
	if index<0 or index>=Art.PAINTINGS.size():return
	Art.set_face_index(index)
	# A paused dialogue must resize even before the actor speaks again.
	if is_instance_valid(host) and is_instance_valid(host._east_page) and host._east_page.has_method(&"_update_face_filter"):
		host._east_page._update_face_filter()
	remember()
	sync_scene()
	display_changed.emit()
func choose_walkers(index:int):
	if index not in [0,1,2]:return
	Art.illustrated_walkers=index!=1
	if index!=1:Art.round_walkers=index==0
	remember()
	sync_scene()
	display_changed.emit()
static func _read_switch(config:ConfigFile,key:String)->int:
	var v=config.get_value("display",key,0)
	return 1 if typeof(v)==TYPE_INT and v==1 else 0

func choose_tactical_ink(index:int):
	Art.tactics_ink=clampi(index,0,2)
	remember()
	display_changed.emit()
func choose_pointer(index:int):
	Art.course_dial=clampi(index,0,1)
	remember()
	display_changed.emit()
func choose_cabin(index:int):
	Art.hold_style=clampi(index,0,1)
	remember()
	display_changed.emit()
func choose_detail(index:int):
	Art.rubbing_style=clampi(index,0,1)
	remember()
	display_changed.emit()
func choose_cues(index:int):
	Art.cues=clampi(index,0,2)
	remember()
	display_changed.emit()
func choose_light(index:int):
	Art.sea_light=clampi(index,0,2)
	remember()
	display_changed.emit()
func preview_hour(index:int,notify:=true):
	Art.period=clampi(index,-1,3)
	sync_scene()
	display_changed.emit()
	if notify:_show_choice("光照预览    "+LIGHT_NAMES[Art.period+1])
func _input(event:InputEvent):
	if not event is InputEventKey or not event.pressed or event.echo:return
	if event.keycode not in [KEY_F7,KEY_F8,KEY_F9]:return
	if event.ctrl_pressed or event.alt_pressed or event.shift_pressed or event.meta_pressed:return
	if event.keycode==KEY_F7 and Art.on:choose_surface((Art.ocean+1)%Art.SEA_CODES.size())
	elif event.keycode==KEY_F8:
		if is_instance_valid(ocean_label):ocean_label.hide()
		render_mode(not Art.on,false)
	elif event.keycode==KEY_F9 and Art.on:preview_hour((Art.period+2)%5-1)
	else:return
	get_viewport().set_input_as_handled()

func _show_choice(message:String):
	if not is_instance_valid(ocean_label):
		var group=CanvasLayer.new()
		group.layer=107
		add_child(group)
		ocean_label=Label.new()
		group.add_child(ocean_label)
		ocean_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
		ocean_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		ocean_label.position.y=35
		ocean_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		ocean_label.add_theme_font_size_override("font_size",21)
		ocean_label.add_theme_color_override("font_color",Color("ffe7a8"))
		ocean_label.add_theme_color_override("font_outline_color",Color("142937"))
		ocean_label.add_theme_constant_override("outline_size",5)
	ocean_label.text=message
	ocean_label.show()
	signal_until=1.88
func _phase() -> int:
	if Art.period>=0:return Art.period
	if is_instance_valid(host.port_ui) and host.port_ui.is_visible_in_tree():
		return maxi(0,PERIODS.find(str(host.port_ui.state.get("lighting_period","day"))))
	var tick:int=host.game.seville_tick
	return 3 if tick<8 or tick>=40 else 0 if tick<16 else 1 if tick<32 else 2

func _process(_delta):
	if live_previews:sync_scene()
	if signal_until>0.:
		signal_until-=_delta
		if signal_until<=0.:ocean_label.hide()

func _exit_tree():
	borders.stop()
	paintings.release()
	actors.dispose()
	_detach()
	_clear_room()

func _detach():
	actors.dispose()
	if town!=null:town.dispose()
	town=null
	active_key=""
	if is_instance_valid(port) and not port.is_queued_for_deletion() and port.is_inside_tree():
		var street=port
		if is_instance_valid(street._town_map_rect):
			street.use_ground(null)
			var key:String=street.state.get("lighting_period","day")
			var textures:Dictionary=street._md_period_textures.get(key,{})
			if not textures.is_empty():
				street._town_map_rect.texture=textures.map
				street._town_map_rect.material=street._md_water_material
				street._town_map_rect.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
				street._roof_overlay.texture=textures.foreground
				street._roof_overlay.material=street._md_water_material
				street._roof_overlay.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
				street._actor_layer.modulate=Color.WHITE
				for actor in street._actor_layer.get_children():
					actor.material=null
					actor.self_modulate=Color.WHITE
	port=null
	ground=null

func _attach(t, key:String, phase:int) -> void:
	_detach()
	port=t
	active_key=key
	Art.locality=key
	ground=Ground.new()
	port.use_ground(ground)
	if key=="port_135":town=Ningbo.new()
	elif key=="lisbon":town=Lisbon.new()
	elif not proofs and Gallery.LIST.data.has(key):town=Gallery.new()
	elif Promenade.Fronts.LIST.data.has(key):town=Promenade.new()
	else:town=City.new()
	town.init(port,key,phase)

func sync_scene():
	if not is_instance_valid(host):return
	paintings.refresh(host.game)
	borders.refresh()
	if host.game==null:
		_set_paper_state(Art.on)
		return
	var phase:=_phase()
	var t=host.port_ui
	var active:bool=Art.on and is_instance_valid(t) and t.is_visible_in_tree() and t._md_mode and t._md_tiles.size()==1024 and Art.TOWNS.data.has(t.port_id)
	if active:
		if active_key!=str(t.port_id) or not is_instance_valid(port) or port!=t or town==null or not is_instance_valid(town.background):
			_attach(t,t.port_id,phase)
		town.clock(phase)
		town.refresh()
		t._actor_layer.modulate=Art.tint(phase).lerp(Color.WHITE,.35)
	elif town!=null:_detach()
	var stage=host._live_stage
	var indoors:bool=Art.on and is_instance_valid(stage) and stage.is_visible_in_tree() and stage._backdrop.texture!=null
	if indoors:
		Art.locality=Rooms.location(host.game)
		var room_name:String=Rooms.identify(stage)
		var art_key:=Rooms.stage_asset(host.game,Art.locality,room_name)
		if not art_key.is_empty():
			_set_room(stage,art_key,phase)
		elif is_instance_valid(indoor):_clear_room()
	elif is_instance_valid(indoor):_clear_room()
	# The same walk cycles drive both sets of cels. Never advance the event
	# clock or move a collision point in the renderer.
	if (active or indoors) and Art.illustrated_walkers:
		Art.locality=Rooms.location(host.game) if indoors else str(t.port_id)
		actors.update(host,t if active else null,stage if indoors else null,phase)
		if active and town.has_method("sort_walkers"):town.sort_walkers(actors.nodes)
	elif not actors.nodes.is_empty():actors.dispose()
	view_kind="port" if active else ("room" if is_instance_valid(indoor) else "")
	if Art.on and ((is_instance_valid(host._east_page) and host._east_page.is_visible_in_tree()) or is_instance_valid(host._east_visit_layer)):
		view_kind="story"
	if Art.on and is_instance_valid(host.sea) and host.sea.is_visible_in_tree():view_kind="sailing"
	if Art.on:
		var chart=get_tree().get_first_node_in_group(&"hd_chart_battle")
		if is_instance_valid(chart) and chart.is_visible_in_tree():view_kind="battle"
	_set_paper_state(Art.on)

func _set_paper_state(smooth:bool):
	if host._pixels!=null and is_instance_valid(host._pixels._paper):
		paper=host._pixels._paper
		if smooth:
			if not photo:paper_on=paper.visible
			paper.visible=false
			photo=true
		elif photo:
			paper.visible=paper_on
			photo=false

func _clear_room():
	for obj in masking:
		if is_instance_valid(obj):obj.material=masking[obj]
	masking.clear()
	if is_instance_valid(indoor):indoor.material=previous_room
	indoor=null
	decorated=""
	previous_stage=null
	previous_room=null

func _set_room(stage,key:String,p:int):
	if not is_instance_valid(indoor) or indoor!=stage._backdrop or decorated!=key:
		_clear_room()
		indoor=stage._backdrop
		decorated=key
		previous_stage=stage
		previous_room=indoor.material
	if not inside_materials.has(key):
		var mat=Rooms.mat(key)
		if not mat:
			_clear_room()
			return
		if inside_materials.size()>=6:inside_materials.erase(inside_materials.keys()[0])
		inside_materials[key]=mat
	indoor.material=inside_materials[key]
	indoor.material.set_shader_parameter("light_period",p)
	if key=="room_ferreiro_foyer":_greeting(stage,"joao","marco")
	elif key.ends_with("_sunda_shipyard") or key=="room_sakai_shipyard":_greeting(stage,"captain","shipwright")
	if STOOLS.data.has(key):
		_customer(stage,key)
	var counters=Rooms.counter(key)
	if Rooms.INN_RIMS.has(key) and stage._actors.has("lodger"):
		counters=counters.duplicate()
		counters["lodger"]=Rooms.INN_RIMS[key].y
	for id in counters:
		if not stage._actors.has(id):continue
		var clerk=stage._actors[id].sprite
		if not masking.has(clerk):
			masking[clerk]=clerk.material
			var mat:=ShaderMaterial.new()
			mat.shader=EDGE
			clerk.material=mat
		var limit:float=float(counters[id])-clerk.position.y
		if id=="fortune_teller":
			clerk.material.set_shader_parameter("sphere",5.9 if limit<1. else 0.)
		elif (id=="patron" and Rooms.RIMS.has(key)) or (id=="lodger" and Rooms.INN_RIMS.has(key)):
			var rim:Vector4=Rooms.INN_RIMS[key] if id=="lodger" else Rooms.RIMS[key]
			var pivot=rim.x-clerk.position.x
			if absf(pivot)<11. and (id!="lodger" or absf(limit)<=8.):
				limit=rim.y-clerk.position.y
				clerk.material.set_shader_parameter("table",Vector2(pivot,rim.z))
				clerk.material.set_shader_parameter("vessel",Vector2(pivot,rim.w))
			else:
				limit=40.
				clerk.material.set_shader_parameter("table",Vector2.ZERO)
				clerk.material.set_shader_parameter("vessel",Vector2.ZERO)
		elif key=="tavern" and id!="patron":
			# The rear lip in the Ming/Annam hall starts below the tiled
			# floor. Keep the last row of the sash in contact with the wood.
			limit=69.8-clerk.position.y
		elif key=="room_edo_tavern" and id!="patron":
			limit=71.2-clerk.position.y
		elif key=="room_india_tavern" and id!="patron":
			limit=67.4-clerk.position.y
		clerk.material.set_shader_parameter("sill",limit if limit>=-9. and limit<2. else 40.)

# Each drawing has its own registration of the tops of low bar stools.
# Keep the R35 collision, pathfinder and input target even while seated.
func _customer(stage,key:String):
	if not stage._actors.has("captain"):return
	var actor:Sprite2D=stage._actors.captain.sprite
	var book:Array=STOOLS.data[key]
	var rel:=Vector2.INF
	var feet:=actor.position
	var score:=INF
	for location in book[1]:
		var dy:float=location[1]-feet.y
		if dy>4.5 or dy< -10.5:continue
		var dx:float=location[0]-feet.x
		if absf(dx)>13.:continue
		var distance:=dx*dx+dy*dy
		if distance<score:
			rel=Vector2(dx,dy)
			score=distance
	if not rel.is_finite():
		if masking.has(actor):
			actor.material=masking[actor]
			masking.erase(actor)
		return
	if not masking.has(actor):
		masking[actor]=actor.material
		var mat:=ShaderMaterial.new()
		mat.shader=STOOL
		actor.material=mat
		actor.material.set_shader_parameter("bench",book.size()>2 and book[2]=="square")
		actor.material.set_shader_parameter("seat_size",Vector2(book[0][0],book[0][1]))
	actor.material.set_shader_parameter("local_seat",rel)

# The foyer and the four open workshops leave 8 px between the two feet.
# Keep both faces readable, then release the extra space as either actor steps aside.
func _greeting(stage,front:String,behind:String):
	if not stage._actors.has(front):return
	var son:Sprite2D=stage._actors[front].sprite
	if not masking.has(son):
		if not stage._actors.has(behind):return
		masking[son]=son.material
		var mat:=ShaderMaterial.new()
		mat.shader=GREETING
		son.material=mat
	var lift:=0.
	if stage._actors.has(behind):
		var steward:Sprite2D=stage._actors[behind].sprite
		if steward.visible:
			var gap:=son.position-steward.position
			lift=clampf(17.-gap.y,0.,9.)*smoothstep(-2.,7.,gap.y)*(1.-smoothstep(1.,15.,absf(gap.x)))
	son.material.set_shader_parameter("stand_back",lift)
