extends VBoxContainer
## One vessel per page keeps watches and provisions together, including
## on keyboard or controllers that cannot grab an unfocusable scrollbar.
const Art=preload("res://ship_art.gd")
const Styles=preload("res://interior_ui/scripts/interior_ui_theme.gd")
const Paper=preload("res://interior_ui/scripts/md_parchment.gd")
const Regional=preload("res://regional_ships.gd")
var host
var roster:Array[Dictionary]=[]
var index:=0
var sheet:VBoxContainer
var count:Label
var picture:TextureRect
var title:Label
var hull:Label
var feature:Label

func mount(owner_view,body:VBoxContainer)->void:
	host=owner_view
	roster=host.game.fleet_yard_roster()
	name="FleetBook"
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
	var plaque:=PanelContainer.new()
	var frame:=StyleBoxFlat.new()
	frame.bg_color=Styles.COL_PAPER_DK
	frame.border_color=Styles.COL_BRONZE
	frame.set_border_width_all(2)
	frame.set_content_margin_all(4)
	plaque.add_theme_stylebox_override("panel",frame)
	left.add_child(plaque)
	picture=TextureRect.new()
	picture.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size=Vector2(200,150)
	plaque.add_child(picture)
	hull=host._label(left,"",16,Styles.COL_SEPIA)
	hull.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	sheet=VBoxContainer.new()
	sheet.add_theme_constant_override("separation",7)
	sheet.alignment=BoxContainer.ALIGNMENT_CENTER
	main.add_child(sheet)
	sheet.size_flags_horizontal=SIZE_EXPAND_FILL
	add_child(HSeparator.new())
	feature=host._ledger_text(self,"",16,Styles.COL_GREEN)
	var nav:=HBoxContainer.new()
	add_child(nav)
	var prev:Button=host._menu_button(nav,"上一艘",step.bind(-1))
	var close:Button=host._menu_button(nav,"返回",host._close_port_popup)
	var following:Button=host._menu_button(nav,"下一艘",step.bind(1))
	for b in [prev,close,following]:b.size_flags_horizontal=SIZE_EXPAND_FILL
	prev.visible=roster.size()>1
	following.visible=prev.visible
	close.grab_focus()
	step(0)

func step(delta:int)->void:
	if roster.is_empty():return
	index=posmod(index+delta,roster.size())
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
	picture.texture=Art.plate(str(model.get("id",ship.type)))
	picture.get_parent().visible=picture.texture!=null
	var model_name:String=model.get("name",ship.type)
	if model_name==ship.name:model_name=str(Regional.entries.get(ship.type,{}).get("base",model_name))
	hull.text="%s · %s"%["旗舰" if index==0 else "护航船",model_name]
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
