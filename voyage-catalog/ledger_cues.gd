extends RefCounted
## Cues for options printed on otherwise borderless sheets.
## Never turn text a player can only read into a cursor destination.
const Tiles=preload("res://md_counter_tiles.gd")
const Art=preload("res://hd/artbook.gd")
const OCHRE:=Color("#804821")
const CARMINE:=Color("#902411")
const COUNTER_FORMS:=[
	&"MDHire",&"MDHireAmount",&"MDHireQuote",&"MDSeaRations",&"MDRaidAmount",&"MDHarborAlias",
	&"MDReportList",&"MDReportCard",&"MDBankAmount",&"MDBankCheck",&"MDLogDecision"
]
const BOOKS:=[
	&"CompanyPanel",&"CompanyDetail",&"CharterHistory",&"PortGazette",
	&"CourtWarPetition",&"GuildJobsPanel",&"GuildJobDetails",&"VoyageBookPanel",
	&"VoyageLogPanel",&"VoyageFolio",&"PortLocationPanel",&"PortLookupPanel",
	&"MerchantRealmCommissions",&"MerchantVoyageEvents",&"MerchantRealmWarPreview",
	&"CrewCommandsPanel",&"CargoMenuPanel",&"CargoFormationPanel",&"CrewRationsPanel",
	&"IsthmusPanel",&"CanalProject",&"ConfirmCanalProject",&"OfficerWagesPanel",
	&"MerchantRealmYard",&"AlternateYard",&"CheckShipRefund",&"TradeConvoyPanel",
	&"TownInfoPanel",&"NationInfoPanel",&"CargoListPanel",&"CargoInfoPanel",
	&"EquipmentPanel",&"OfficerRosterPage",&"CaptainArchive",&"ArchiveProfiles",&"ConfirmArchive",
	&"SailorTransferPanel",&"PortSupportPanel",&"FleetOverviewPanel",&"LoadSavePanel",
	&"DiscoveriesPanel",&"ExpeditionLog",&"MooringPanel"
]

static func is_book(panel:StringName)->bool:
	return panel in BOOKS or panel in COUNTER_FORMS

static func plain(b:Button,popup:Node,primary:bool)->void:
	if not is_instance_valid(popup) or not is_book(popup.name) or not popup.is_ancestor_of(b):return
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	# An ink label and a pointer suffice for tabs and the single footer.
	# Keep the clickable area. Only remove the rectangular focus plate.
	if popup.name in COUNTER_FORMS or popup.name in [&"VoyageLogPanel",&"VoyageFolio",
			&"TradeConvoyPanel",&"VoyageBookPanel",&"CargoMenuPanel",&"CrewRationsPanel",&"SailorTransferPanel",
			&"CargoFormationPanel",&"ArchiveProfiles",&"LoadSavePanel",&"CaptainArchive",
			&"MooringPanel",&"PortGazette",&"GuildJobsPanel",&"GuildJobDetails",
			&"MerchantVoyageEvents",&"MerchantRealmCommissions",&"PortLocationPanel",&"PortLookupPanel"] or b.get_parent().name==&"ReadingTabs" or b.text in ["返回","关闭","上一页"]:
		unframe(b)
	if b.get_parent().name==&"ReadingTabs":
		b.draw.connect(_chapter.bind(b,primary))
	elif popup.name in [&"SailorTransferPanel",&"MDBankAmount"] and b.text in ["◀","▶","−","+","▲","▼"]:
		return
	elif not b.text.is_empty():
		b.draw.connect(_action.bind(b,false))
		b.set_meta(&"ledger_link",true)

static func link(b:Button)->void:
	unframe(b)
	b.set_meta(&"ledger_link",true)
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.draw.connect(_action.bind(b,false))

static func unframe(b:Button)->void:
	var clear:=StyleBoxEmpty.new()
	for state in ["focus","hover","pressed","hover_pressed"]:
		b.add_theme_stylebox_override(state,clear)
	b.add_theme_color_override("font_focus_color",CARMINE)
	b.add_theme_color_override("font_hover_color",CARMINE)
	b.set_meta(&"own_focus_style",true)

# Text columns sit on top of a button. A separate fixed gutter makes the
# pointer line up on every row. Labels with tooltip text still pass clicks.
static func table(b:Button,row:Control)->void:
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.set_meta(&"ledger_link",true)
	b.draw.connect(_action.bind(b,true))
	for control in row.find_children("*","Control",true,false):
		control.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	row.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND

# Fields use the same ink-rule as the title. Keep the full hit target and
# a stronger underline for keyboard/controller focus, even on pale paper.
static func ruled(control:Control)->void:
	control.set_meta("own_focus_style",true)
	for state in ["normal","disabled","focus","hover","pressed","hover_pressed","read_only"]:
		var rule:=StyleBoxFlat.new()
		rule.bg_color=Color.TRANSPARENT
		rule.content_margin_left=6.0
		rule.content_margin_right=7.0
		var active:bool=state in ["focus","hover","pressed","hover_pressed"]
		rule.border_color=CARMINE if active else Color("#b48a53")
		rule.border_width_bottom=2 if active else 1
		control.add_theme_stylebox_override(state,rule)
	control.add_theme_color_override("font_focus_color",CARMINE)
	control.add_theme_color_override("font_hover_color",CARMINE)
	control.add_theme_color_override("font_color",Color("#382619"))


static func _label_width(b:Button)->float:
	return ceilf(b.get_theme_font("font").get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x)

static func _chapter(b:Button,current:bool)->void:
	if b.disabled:return
	var half:=floorf(b.size.x*0.5)
	var span:=minf(half-5,ceilf(_label_width(b)*0.5)+9)
	var y:=floorf(b.size.y)-4
	if span<5:return
	if current:
		b.draw_rect(Rect2(half-span,y-1,2*span,2),CARMINE)
		b.draw_rect(Rect2(half-2,y-2,4,4),OCHRE)
		b.draw_rect(Rect2(half-1,y-1,2,2),Color("#ffda77"))
	else:
		b.draw_rect(Rect2(half-span,y,span*2,1),Color("#ad874d"))
	if b.has_focus():
		var left:=floorf((b.size.x-_label_width(b))*0.5)
		if left>=16:_cursor(b,left-15)

static func _cursor(b:Button,x:float)->void:
	var tex:Texture2D=Art.printed("token/pointer",Tiles.texture("pointer"))
	if tex!=null:b.draw_texture_rect(tex,Rect2(x,floorf(b.size.y*0.5)-9,10,18),false)

static func _action(b:Button,table_row:bool)->void:
	if b.has_meta(&"ledger_seal"):return
	var cursor:=Control.CURSOR_ARROW if b.disabled else Control.CURSOR_POINTING_HAND
	if b.mouse_default_cursor_shape!=cursor:b.mouse_default_cursor_shape=cursor
	if b.disabled:return
	var inset:=17.0 if table_row else floorf((b.size.x-_label_width(b))*0.5)
	if inset<13:return
	var x:=maxf(1,inset-14)
	var y:=floorf(b.size.y*0.5)
	if b.has_focus() or b.is_hovered():
		_cursor(b,x)
	elif b.text in ["返回","关闭","上一页"]:
		b.draw_polyline(PackedVector2Array([Vector2(x+4,y-3),Vector2(x+1,y),Vector2(x+4,y+3)]),OCHRE,1.5)
		b.draw_polyline(PackedVector2Array([Vector2(x+1,y),Vector2(x+9,y),Vector2(x+9,y-4)]),OCHRE,1.5)
	else:
		# A small open chevron reads as a link even on a monochrome display.
		b.draw_polyline(PackedVector2Array([Vector2(x+2,y-4),Vector2(x+6,y),Vector2(x+2,y+4)]),OCHRE,2.0)

static func coin(row:Control,index:int)->TextureRect:
	var tile:=Tiles.icon("coins")
	tile.custom_minimum_size=Vector2(19,19)
	tile.accessibility_name="金币"
	tile.tooltip_text="金额以金币计"
	tile.mouse_filter=Control.MOUSE_FILTER_PASS
	row.add_child(tile)
	row.move_child(tile,index)
	return tile

# Keep the currency mark with the column name, including right-aligned columns.
static func currency_header(cell:HBoxContainer)->void:
	var text:=cell.get_child(-1) as Label
	text.autowrap_mode=TextServer.AUTOWRAP_OFF
	text.size_flags_horizontal=Control.SIZE_SHRINK_END
	cell.alignment=BoxContainer.ALIGNMENT_END
	coin(cell,0)

static func whole_rows(rows:VBoxContainer,cap:float)->float:
	var end:=0.0
	var gap:=rows.get_theme_constant("separation")
	for item:Control in rows.get_children():
		if not item.visible:continue
		var bottom:=end+item.get_combined_minimum_size().y
		if bottom>cap:break
		end=bottom+gap
	# A single long paragraph must still be readable with free scrolling.
	return minf(cap,end) if cap-end<80 else cap

static func fit_rows(rows:VBoxContainer,minimum:float=65.0,step:=0.0)->void:
	var scroll:=rows.get_parent() as ScrollContainer
	var cap:=scroll.custom_minimum_size.y
	var fit:=func():
		if not is_instance_valid(rows) or not is_instance_valid(scroll):return
		var limit:=cap
		if step>0 and cap>=step:
			limit=floorf(cap/step)*step-rows.get_theme_constant("separation")
		var extent:=rows.get_minimum_size().y
		if extent>cap and step==0.0:
			limit=whole_rows(rows,cap)
		var target:=clampf(extent+2,minf(limit,minimum),limit)
		if scroll.custom_minimum_size.y!=target:scroll.custom_minimum_size.y=target
	rows.minimum_size_changed.connect(fit)
	fit.call_deferred()

# For a keyboard page turn, begin at an intact row whenever possible.
# The extra blank space belongs to the bottom margin, not to the last ship.
static func align_tail(rows:VBoxContainer)->void:
	var scroll:=rows.get_parent() as ScrollContainer
	if not is_instance_valid(scroll) or scroll.size.y<=0:return
	var natural:=rows.get_minimum_size().y
	var cut:=natural-scroll.size.y
	var pad:=0.0
	if cut>0:
		for cell in rows.get_children():
			if not cell.visible:continue
			if cell.position.y>=cut:break
			var remaining:float=cell.position.y+cell.size.y-cut
			if remaining>0 and remaining<80:pad=remaining+rows.get_theme_constant("separation")
	var goal:=natural+pad if pad>0 else 0.0
	if rows.custom_minimum_size.y!=goal:rows.custom_minimum_size.y=goal

static func turn(scroll:ScrollContainer,dest:int,step:int)->int:
	var limit:=floori(scroll.get_v_scroll_bar().max_value-scroll.get_v_scroll_bar().page)
	if dest<=0 or dest>=limit or scroll.get_child_count()==0:return dest
	var rows:=scroll.get_child(0) as VBoxContainer
	if not is_instance_valid(rows):return dest
	var result:=dest
	var best:=39
	for item in rows.get_children():
		if not item.visible:continue
		var at:=roundi(item.position.y)
		if (at-scroll.scroll_vertical)*step<=0 or at<0 or at>limit:continue
		if absi(dest-at)<best:
			best=absi(dest-at)
			result=at
	return result


# Sheet amounts use Godot's numeric input for mouse and keyboard. On a pad
# select a digit in that very same field, without opening another window.
static func number(spin:SpinBox)->void:
	var field:=spin.get_line_edit()
	ruled(field)
	field.focus_mode=Control.FOCUS_ALL
	field.set_meta(&"ledger_amount",true)
	field.focus_exited.connect(finish_amount.bind(field,false))
	field.gui_input.connect(func(event:InputEvent):
		if field.has_meta(&"ledger_edit") and (event is InputEventKey or (event is InputEventMouseButton and event.pressed)):
			finish_amount(field,false)
	)

static func finish_amount(field:LineEdit,undo:bool)->void:
	if not field.has_meta(&"ledger_edit"):return
	var edit:Dictionary=field.get_meta(&"ledger_edit")
	field.remove_meta(&"ledger_edit")
	var spin:=field.get_parent() as SpinBox
	if not spin:return
	if undo:spin.value=edit.before
	field.deselect()
	var suffix:="" if spin.suffix.is_empty() else " "+spin.suffix
	field.text=String.num(spin.value,1 if spin.step<1 else 0)+(suffix if not field.has_focus() else "")
	field.caret_column=field.text.length()

static func number_press(target:Control,accept:bool)->bool:
	if not (target is LineEdit and target.has_meta(&"ledger_amount")):return false
	var field:=target as LineEdit
	if field.has_meta(&"ledger_edit"):
		finish_amount(field,not accept)
		return true
	if not accept or not field.editable:return false
	var spin:=field.get_parent() as SpinBox
	if not spin:return false
	spin.apply()
	var scale:=10 if spin.step<1 else 1
	var places:=str(roundi(spin.max_value*scale)).length()
	# Start with the thousands on a purse, the units on a barrel count.
	var at:=maxi(0,places-4) if spin.max_value>=10000 else maxi(0,places-1-int(scale==10))
	field.set_meta(&"ledger_edit",{"before":spin.value,"at":at,"places":places,"scale":scale})
	return step_amount(field,Vector2.ZERO)


static func step_amount(target:Control,axis:Vector2)->bool:
	if not (target is LineEdit and target.has_meta(&"ledger_edit")):return false
	var field:=target as LineEdit
	var spin:=field.get_parent() as SpinBox
	if not spin:return false
	var edit:Dictionary=field.get_meta(&"ledger_edit")
	var count:=int(edit.places)
	var scale:=int(edit.scale)
	var at:=int(edit.at)
	if axis.x<0 and at==0:
		spin.value=spin.max_value
	elif axis.x!=0:
		at=posmod(at+int(axis.x),count)
		edit.at=at
	elif axis.y!=0:
		var digits:=str(roundi(spin.value*scale)).pad_zeros(count)
		digits[at]=str(posmod(int(digits[at])-int(axis.y),10))
		spin.value=float(int(digits))/scale
	var display:=str(roundi(spin.value*scale)).pad_zeros(count)
	if scale==10:
		display=display.insert(count-1,".")
		if at==count-1:at+=1
	field.text=display
	field.caret_column=at+1
	field.select(at,at+1)
	return true


static func page_choices(rows:VBoxContainer,step:int,focused:Control)->bool:
	if rows.get_child_count()<2:return false
	var scroll:=rows.get_parent() as ScrollContainer
	var stride:=roundi(rows.get_child(1).position.y-rows.get_child(0).position.y)
	if stride<=0:return false
	var bar:=scroll.get_v_scroll_bar()
	var limit:=maxi(0,roundi(bar.max_value-bar.page))
	var count:=maxi(1,floori((bar.page+rows.get_theme_constant("separation"))/stride))
	var dest:=clampi(scroll.scroll_vertical+step*count*stride,0,limit)
	# Only move focus when an entry already had it. Keep the index anchored
	# to the very same record when drilling down and returning via Cancel.
	if is_instance_valid(focused) and focused.get_parent()==rows and focused is Button:
		var next:=clampi(focused.get_index()+step*count,0,rows.get_child_count()-1)
		var top:=ceili(float(dest)/stride)
		next=clampi(next,top,mini(top+count-1,rows.get_child_count()-1))
		rows.get_child(next).grab_focus()
	scroll.scroll_vertical=dest
	return true
