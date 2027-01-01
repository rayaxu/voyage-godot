extends VBoxContainer
## One vessel per page keeps watches and provisions together, including
## on keyboard or controllers that cannot grab an unfocusable scrollbar.
const Digits := preload("res://fonts/md_digits.gd")
const Tiles=preload("res://md_counter_tiles.gd")
const Art=preload("res://ship_art.gd")
const Styles=preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Paper=preload("res://interior_ui/scripts/md_parchment.gd")
const Regional=preload("res://regional_ships.gd")
# Draw the water in front of the keel in the book only. Each plate has a
# different scale and horizon, so find a broad row of wood above open water.
class HullPlate extends Control:
	const Drafts=preload("res://hd/side_keels.json")
	var texture:Texture2D
	static var bounds:Dictionary={}
	var wet:=Rect2i()
	var _show_hd:=false
	var _model:=""
	var _original:=""
	var _shipyard:=false
	var _pulse:=0.
	var _on_sea:=false
	func ship_plate(id:String,native:String="",yard_mode:bool=false,ocean:bool=false):
		_show_hd=Art.Models.Art.on
		_model=id
		_original=native if native!="" else id
		_shipyard=yard_mode
		_on_sea=ocean
		var key:=_model if _show_hd and not Art.Models.resolve(_model).is_empty() else _original
		show_hull(Art.register_plate(key,_shipyard),key in Art.MODELS)
	func _process(delta:float):
		if _model!="" and _show_hd!=Art.Models.Art.on:
			ship_plate(_model,_original,_shipyard,_on_sea)
		if _on_sea and _show_hd and is_visible_in_tree():
			_pulse+=delta
			queue_redraw()

	func _paint():
		var dimensions:=texture.get_size()
		var z:=minf(size.x/dimensions.x,size.y/dimensions.y)
		if z<=0:return
		var c:=size*.5
		var roll:=0.
		if _on_sea:
			c.y+=sin(_pulse*1.413)*1.078
			roll=sin(_pulse*1.1)*.0047
			var sea=get_parent()
			if sea.has_method("track_keel"):
				sea.track_keel(texture,position+c,dimensions*z,roll)
		draw_set_transform(c,roll,Vector2.ONE*z)
		draw_texture(texture,-dimensions*.5)
		if _on_sea and texture.has_meta("paint"):
			_blade_ripples(dimensions,z)
		draw_set_transform(Vector2.ZERO)

	func _blade_ripples(dimensions:Vector2,z:float):
		var line:Array=Drafts.data.get(str(texture.get_meta("hd_model","")),[])
		if line.size()<6:return
		for oar in line[5]:
			var u:float=oar[0]
			var at:=dimensions*(Vector2(u,oar[1])-Vector2(.5,.5))
			var phase:=_pulse*1.87-u*21.+sin(u*67.)
			var r:=maxf(float(oar[2])*dimensions.x*.66,2.1/z)
			var lift:=sin(phase)*.67
			var wet:=at+Vector2(0,lift-.77)
			var w:=r*(1.16+cos(phase)*.22)
			var s:=Color(.55,.855,.91,.42+.19*sin(phase-.6))
			draw_polyline(PackedVector2Array([
				wet+Vector2(-w*1.33,-.35/z),wet+Vector2(-w*.44,.44/z),
				wet+Vector2(w*.09,.5/z),wet+Vector2(w*.69,.17/z)
			]),s,1./z,true)
			if cos(phase)>.0:
				var t:=(.43+.4*sin(phase))*.35
				var p:=wet+Vector2(r*.42,1.43/z)
				draw_polyline(PackedVector2Array([p+Vector2(-r,t),p+Vector2(.25*r,.36/z),p+Vector2(w,.1/z)]),Color(.53,.872,.963,.31*cos(phase)),.8/z,true)

	func show_hull(plate:Texture2D, native := false)->void:
		texture=plate
		if plate!=null and plate.has_meta("hd_model"):
			texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			wet=Rect2i()
			queue_redraw()
			return
		texture_filter=TEXTURE_FILTER_NEAREST
		wet=Rect2i()
		if plate==null or native:
			queue_redraw()
			return
		var key:=plate.get_instance_id()
		if not bounds.has(key):bounds[key]=_find_keel(plate)
		wet=bounds[key]
		queue_redraw()

	static func _find_keel(plate:Texture2D)->Rect2i:
		var src:=plate.get_image()
		if src==null or (src.is_compressed() and src.decompress()!=OK):return Rect2i()
		var w:=src.get_width()
		var h:=src.get_height()
		var bottom:=-1
		var left:=w
		var right:=0
		var draft:=maxi(3,roundi(h*0.035))
		for y in range(h-6,roundi(h*0.50),-1):
			var wood:=0
			var a:=w
			var b:=0
			for x in range(2,w-2,2):
				var c:=src.get_pixel(x,y)
				if c.a>0.8 and c.r>c.b+0.025 and c.r>c.g*0.94:
					a=mini(a,x)
					b=x
					wood+=2
			if wood<w*0.055:continue
			if bottom<0:bottom=y
			left=mini(left,a)
			right=maxi(right,b)
			if bottom-y>=draft:
				return Rect2i(left,y,right-left,bottom-y)
		return Rect2i()

	func _draw()->void:
		if texture==null:return
		if texture.has_meta("hd_model"):
			_paint()
			return
		var dims:=texture.get_size()
		var zoom:=minf(size.x/dims.x,size.y/dims.y)
		if zoom<=0:return
		draw_set_transform((size-dims*zoom)*0.5,0,Vector2.ONE*zoom)
		draw_texture(texture,Vector2.ZERO)
		if not wet.has_area():return
		var depth:=wet.size.y
		var base:=wet.position.y
		var sea_start:=minf(wet.end.y+6,dims.y-4)
		var sample_height:=minf(dims.y-sea_start,depth+7)
		var stride:=maxi(2,roundi(1.15/zoom))
		for x in range(maxi(0,wet.position.x-16),mini(int(dims.x),wet.end.x+16),stride):
			var edge:=minf(x-wet.position.x,wet.end.x-x)
			var opacity:=clampf((edge+16.0)/12.0,0,1)
			var crest:=sin(x*0.09)+sin(x*0.39)*0.65
			var y:=base+roundi(crest)
			var p:=Vector2(x,y)
			var band:=Rect2(p,Vector2(stride,depth+6))
			var sample:=Rect2(x,sea_start,stride,sample_height)
			draw_texture_rect_region(texture,band,sample,Color(1,1,1,opacity))
			draw_rect(Rect2(p,Vector2(stride,depth*0.65)),Color(0.01,0.10,0.22,opacity*0.48))
			if crest>0.12 or edge<14:
				draw_rect(Rect2(p,Vector2(stride,2.5)),Color(0.83,0.97,1,opacity*0.86))
			if sin(x*0.23)>0.52:
				draw_rect(Rect2(p+Vector2(0,depth*0.8+crest),Vector2(stride,1.8)),Color(0.50,0.88,1,opacity*0.74))

var host
var roster:Array[Dictionary]=[]
var index:=0
var sheet:VBoxContainer
var count:Label
var picture:HullPlate
var title:Label
var hull:Label
var morale:Label
var feature:Label
var compact := false
var flip:Button
var raise_flag:Button
var feedback:Label
var atlas
var surface: PanelContainer
var panel_space: CenterContainer
var inset: Vector4
var paper_size: Vector2
var plaque: PanelContainer
var leaves: Array[Control] = []
var nav: HBoxContainer

func _sea_mode(active: bool) -> void:
	if not is_instance_valid(atlas): return
	atlas.visible=active
	for leaf in leaves: leaf.visible=not active
	if active:
		surface.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		panel_space.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		surface.custom_minimum_size=get_viewport_rect().size
		add_theme_constant_override("separation",0)
	else:
		if picture.get_parent()!=plaque:
			picture.reparent(plaque,false)
			picture.material=null
			picture.custom_minimum_size=Vector2(192,144)
			picture.size=picture.custom_minimum_size
		panel_space.offset_left=inset.x
		panel_space.offset_top=inset.y
		panel_space.offset_right=inset.z
		panel_space.offset_bottom=inset.w
		surface.custom_minimum_size=paper_size
		surface.add_theme_stylebox_override("panel",Paper.paper())
		add_theme_constant_override("separation",10)
	for option: Button in nav.get_children():
		Paper.choice(option)
		if active:
			option.add_theme_color_override("font_color",Color("#eeeeee"))
			for state in ["font_focus_color","font_hover_color","font_pressed_color"]:
				option.add_theme_color_override(state, Color("#ffce41"))
			option.add_theme_color_override("font_outline_color",Color("#002044"))
			option.add_theme_constant_override("outline_size",3)
		else:
			option.remove_theme_constant_override("outline_size")
			option.remove_theme_color_override("font_outline_color")


func mount(owner_view,body:VBoxContainer)->void:
	host=owner_view
	compact=host.md_ui.enabled
	roster=host.game.fleet_yard_roster()
	name="FleetBook"
	size_flags_vertical=SIZE_EXPAND_FILL
	body.get_parent().add_theme_stylebox_override("panel",Paper.paper())
	body.add_child(self)
	add_theme_constant_override("separation",10)
	var heading:=HBoxContainer.new()
	add_child(heading)
	title=host._label(heading,"",21,Styles.COL_CRIMSON)
	title.size_flags_horizontal=SIZE_EXPAND_FILL
	title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	count=host._label(heading,"",16,Styles.COL_SEPIA)
	add_child(HSeparator.new())
	var main:=HBoxContainer.new()
	add_child(main)
	main.add_theme_constant_override("separation",19)
	var left:=VBoxContainer.new()
	main.add_child(left)
	left.alignment=BoxContainer.ALIGNMENT_CENTER
	plaque=PanelContainer.new()
	var frame:=StyleBoxFlat.new()
	frame.bg_color=Styles.COL_PAPER_DK
	frame.border_color=Styles.COL_BRONZE
	frame.set_border_width_all(2)
	frame.set_content_margin_all(4)
	plaque.add_theme_stylebox_override("panel",frame)
	left.add_child(plaque)
	picture=HullPlate.new()
	picture.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	picture.custom_minimum_size=Vector2(192,144)
	plaque.add_child(picture)
	hull=host._label(left,"",16,Styles.COL_SEPIA)
	hull.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	morale=host._label(left,"",16,Styles.COL_SEPIA)
	morale.name="CrewMorale"
	morale.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	sheet=VBoxContainer.new()
	sheet.add_theme_constant_override("separation",7)
	sheet.alignment=BoxContainer.ALIGNMENT_CENTER
	main.add_child(sheet)
	sheet.size_flags_horizontal=SIZE_EXPAND_FILL
	add_child(HSeparator.new())
	feature=host._ledger_text(self,"",16,Styles.COL_GREEN)
	for child in get_children(): leaves.append(child)
	surface=body.get_parent()
	panel_space=surface.get_parent()
	paper_size=surface.custom_minimum_size
	inset=Vector4(panel_space.offset_left,panel_space.offset_top,panel_space.offset_right,panel_space.offset_bottom)
	if host.md_ui.enabled and get_viewport_rect().size.x>=890 and get_viewport_rect().size.y>=486:
		atlas=preload("res://md_fleet_sea.gd").new()
		add_child(atlas)
		atlas.mount(self)
		move_child(feature,atlas.get_index())
	feedback=host._label(self,"",16,Styles.COL_CRIMSON)
	feedback.name="FlagshipReceipt"
	feedback.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	feedback.visible=false
	nav=HBoxContainer.new()
	add_child(nav)
	var prev:Button=host._menu_button(nav,"上一艘",step.bind(-1))
	flip=host._menu_button(nav,"详情",_flip)
	flip.name="VesselDetail"
	raise_flag=host._menu_button(nav,"设为旗舰",_raise_flag)
	raise_flag.name="SetFlagship"
	raise_flag.tooltip_text="按 %s 换旗，原旗舰留在舰队。水手和物资随原船保留。"%preload("res://voyage_layout.gd").hint(host,"flag")
	flip.focus_neighbor_bottom=flip.get_path_to(raise_flag)
	raise_flag.focus_neighbor_top=raise_flag.get_path_to(flip)
	var close:Button=host._menu_button(nav,"返回",host._close_port_popup)
	var following:Button=host._menu_button(nav,"下一艘",step.bind(1))
	for b in [prev,flip,raise_flag,close,following]:
		b.size_flags_horizontal=SIZE_EXPAND_FILL
		Paper.choice(b)
	prev.visible=roster.size()>1
	following.visible=prev.visible
	if compact: flip.grab_focus()
	else: close.grab_focus()
	step(0)

func _report(message: String) -> void:
	# Use the existing caption line over the water. A wrapping label laid out
	# while hidden can otherwise squeeze the ship up into the header.
	if compact and is_instance_valid(atlas):
		if feedback.get_parent()!=atlas.caption:
			feedback.reparent(atlas.caption,false)
			atlas.caption.move_child(feedback,0)
		atlas.nameplate.hide()
		atlas.ship_type.hide()
		feedback.add_theme_color_override("font_color",Color("#ffeb9b"))
		feedback.add_theme_color_override("font_outline_color",Color("#002044"))
		feedback.add_theme_constant_override("outline_size",3)
	else:
		if feedback.get_parent()!=self:
			feedback.reparent(self,false)
			move_child(feedback,nav.get_index())
		feedback.add_theme_color_override("font_color",Styles.COL_CRIMSON)
		feedback.remove_theme_constant_override("outline_size")
	feedback.text=message
	feedback.show()


func _raise_flag() -> void:
	if index<=0 or index>=roster.size():return
	var result:Dictionary=host._try_set_flagship(index,roster[index].id)
	if result.ok:
		roster=host.game.fleet_yard_roster()
		index=0
		flip.grab_focus()
		_refresh()
	_report(result.message)


func _flip() -> void:
	compact = not compact
	_refresh()

func _metric(row: Container, key: String, value: String, description: String) -> void:
	var cell := HBoxContainer.new()
	cell.add_theme_constant_override("separation", 6)
	cell.size_flags_horizontal = SIZE_EXPAND_FILL
	cell.tooltip_text = description
	cell.mouse_filter = MOUSE_FILTER_STOP
	row.add_child(cell)
	var icon := Tiles.icon(key, 2)
	cell.add_child(icon)
	var amount: Label = host._label(cell, value, 19, Paper.INK)
	amount.mouse_filter = MOUSE_FILTER_IGNORE
	amount.name = "Value_" + key
	if value.replace(" ", "").replace("/", "").is_valid_int() or value.is_valid_float():
		Digits.readout(amount, 16)

func _gear(row: Container, key: String, description: String, amount: String) -> void:
	var cell := HBoxContainer.new()
	cell.add_theme_constant_override("separation", 8)
	cell.tooltip_text = description
	cell.mouse_filter = MOUSE_FILTER_STOP
	cell.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(cell)
	cell.add_child(Tiles.icon(key, 2))
	var label: Label = host._label(cell, amount, 17, Paper.INK)
	if key.begins_with("cannon_"): Digits.readout(label, 16)
	label.mouse_filter = MOUSE_FILTER_IGNORE

func _card(ship: Dictionary) -> void:
	var game = host.game
	var stats := GridContainer.new()
	stats.columns = 2
	stats.add_theme_constant_override("h_separation", 16)
	stats.add_theme_constant_override("v_separation", 8)
	sheet.add_child(stats)
	_metric(stats, "turn", str(int(ship.rudder)), "转向")
	_metric(stats, "gunports", "%d / %d" % [ship.hull, ship.hull_max], "耐久")
	_metric(stats, "sail", str(int(ship.propulsion)), "推进")
	_metric(stats, "sailors", "%d / %d" % [ship.crew, ship.crew_max], "船员")
	_metric(stats, "cargo", "%d / %d" % [ship.occupied, ship.hold], "货舱")
	_metric(stats, "ammo", str(ship.ammo), "炮弹")
	var gear := HBoxContainer.new()
	gear.add_theme_constant_override("separation", 16)
	sheet.add_child(gear)
	var gun := int(game.SAILING_GUN_IDS.get(ship.gun_kind, 2)) if ship.guns > 0 else 0
	var model: String = game.FleetYard.CANNONS[ship.gun_kind].name if gun else "未装炮"
	_gear(gear, "cannon_%02d" % gun, model, "%d / %d" % [ship.guns, ship.gunports])
	var figure := int(ship.figure) + 1
	var carving: String = game.FleetYard.FIGUREHEADS[figure - 1] if figure else "未装船首像"
	_gear(gear, "figure_%02d" % figure, "船首像　" + carving, carving if figure else "")
	var store := HBoxContainer.new()
	store.add_theme_constant_override("separation", 16)
	sheet.add_child(store)
	for kind in ["water", "food"]:
		var daily: int = game._ship_ration(index, kind) if ship.crew > 0 else 0
		var days := "%d天" % floori(float(game.ship_supply(index, kind))/daily) if daily > 0 else "—"
		_metric(store, kind, "%s　%s" % [game.stock_text(kind, index), days], game.SUPPLY_NAMES[kind] + "、可用天数")



func step(delta:int)->void:
	if roster.is_empty():return
	index=posmod(index+delta,roster.size())
	_refresh()

var _last_art:=false
func _process(_delta):
	if _last_art!=Art.Models.Art.on and is_visible_in_tree() and not roster.is_empty() and is_instance_valid(flip):_refresh()

func _refresh()->void:
	_last_art=Art.Models.Art.on
	feedback.visible=false
	if is_instance_valid(atlas):
		atlas.nameplate.show()
		atlas.ship_type.show()
	if index==0 and raise_flag.has_focus():flip.grab_focus()
	raise_flag.visible=index>0
	flip.text="详情" if compact else "图示"
	_sea_mode(compact)
	for child in sheet.get_children():
		sheet.remove_child(child)
		child.queue_free()
	var game=host.game
	var ship:Dictionary=roster[index]
	var model:Dictionary=game.FleetYard.Shipyard.native_shipyard_model(ship.type)
	if model.is_empty():
		model=game.FleetYard.Shipyard.native_shipyard_model("md_ship_10" if game.captain_id=="catalina" else "caravela_latina")
	title.text=ship.name
	count.text="舰队情报　%d / %d"%[index+1,roster.size()]
	var spirit := int(game.crew_morale.get(ship.id,100))
	morale.text = "士气　%d / 100" % spirit if int(ship.crew)>0 else "未配员"
	morale.add_theme_color_override("font_color", Styles.COL_CRIMSON if int(ship.crew)>0 and spirit<game.SeaRations.LOW_MORALE else Styles.COL_SEPIA)
	var model_id:=str(model.get("id",ship.type))
	picture.ship_plate(str(ship.type),model_id,false,compact and is_instance_valid(atlas))
	plaque.visible=picture.texture!=null
	var model_name:String=model.get("name",ship.type)
	if model_name==ship.name:model_name=str(Regional.entries.get(ship.type,{}).get("base",model_name))
	hull.text="%s · %s"%["旗舰" if index==0 else "护航船",model_name]
	feature.visible = not compact or not str(Regional.entries.get(ship.type, {}).get("ability", "")).is_empty()
	if compact and is_instance_valid(atlas):
		atlas.inspect(ship,picture,model_id in Art.MODELS)
	elif compact: _card(ship)
	else: _detail(ship)
	_ability(ship)
	if is_instance_valid(atlas):
		feature.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER if compact else HORIZONTAL_ALIGNMENT_LEFT
		if compact:
			feature.add_theme_color_override("font_color",Color("#ffeb9b"))
			feature.add_theme_color_override("font_outline_color",Color("#002044"))
			feature.add_theme_constant_override("outline_size",3)
		else:
			feature.remove_theme_color_override("font_outline_color")
			feature.remove_theme_constant_override("outline_size")

func _detail(ship: Dictionary) -> void:
	var game=host.game
	var numbers:=GridContainer.new()
	numbers.columns=2
	numbers.add_theme_constant_override("h_separation",40)
	numbers.add_theme_constant_override("v_separation",7)
	sheet.add_child(numbers)
	host._label(numbers,"船员 %d / %d 人"%[ship.crew,ship.crew_max],16)
	host._label(numbers,"耐久 %d / %d"%[ship.hull,ship.hull_max],16)
	host._label(numbers,"货舱 %d / %d"%[ship.occupied,ship.hold],16)
	host._label(numbers,"火炮 %d / %d"%[ship.guns,ship.gunports],16)
	var watch:Array=Array(game.crew_watch(ship.id))
	var sailing:=roundi(int(ship.crew)*float(watch[0])/100.0)
	var lookout:=roundi(int(ship.crew)*float(watch[0]+watch[1])/100.0)-sailing
	host._label(sheet,"值守　航行 %d 人　瞭望 %d 人　战斗 %d 人"%[sailing,lookout,int(ship.crew)-sailing-lookout],16,Styles.COL_SEPIA)
	sheet.add_child(HSeparator.new())
	for kind in ["water","food"]:
		var daily:int=game._ship_ration(index,kind) if int(ship.crew)>0 else 0
		var days:=floori(float(game.ship_supply(index,kind))/daily) if daily>0 else 0
		var remaining:="可用 %d 天"%days if daily>0 else "未配员"
		host._label(sheet,"%s　配给 %d%%　库存 %s 桶　%s"%[game.SUPPLY_NAMES[kind],game.sea_ration_percent[kind],game.stock_text(kind,index),remaining],16)

func _ability(ship: Dictionary) -> void:
	var game=host.game
	var spec:Dictionary=Regional.entries.get(ship.type,{})
	feature.text=str(spec.get("ability",""))
	if not feature.text.is_empty():
		feature.text=("旗舰特技　" if index==0 else "须任旗舰　")+feature.text
		if index==0 and ship.type=="variant_jp_3":
			var last:=int(game.merchant_realm.state.get("return_port",-1))
			if last>=0:feature.text+=" · "+game._snapshot_port_name(last)
		feature.add_theme_color_override("font_color",Styles.COL_GREEN if index==0 else Styles.COL_SEPIA)
	else:
		feature.text="推进 %d　　舵力 %d　　炮弹 %d"%[ship.propulsion,ship.rudder,ship.ammo]
		feature.add_theme_color_override("font_color",Styles.COL_SEPIA)
