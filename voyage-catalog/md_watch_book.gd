extends VBoxContainer
## The MD assigns two percentages; the balance is the boarding party.
## Keep these percentages through confirmation, even on a very small ship.
const Tiles := preload("res://md_counter_tiles.gd")
const Art := preload("res://ship_art.gd")
const Paper := preload("res://interior_ui/scripts/md_parchment.gd")
const ROLES := ["航行", "瞭望", "甲板"]
var host
var ships: Array[Dictionary]
var index := 0
var stage := -1
var digit := 0
var draft := [0,0]
var editor: Button
var table: VBoxContainer


func mount(view, parent: VBoxContainer, roster: Array[Dictionary]) -> void:
	host = view
	ships = roster
	name = "CrewAllocationPanel"
	parent.add_child(self)
	parent.get_parent().add_theme_stylebox_override("panel", Paper.paper())
	add_theme_constant_override("separation",8)
	_roster()


func _clear() -> void:
	editor = null
	for node in get_children():
		remove_child(node)
		node.queue_free()


func _line(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(row)
	return row


func _caption(parent: Control, text: String, width := 0, color := Paper.INK) -> Label:
	var label: Label = host._label(parent,text,16,color)
	var numeric := text.replace(" / ","").trim_suffix("%")
	if numeric.is_valid_int():
		var pixels := 16 if width == 0 or text.replace(" ","").length()*16 <= width else 12
		preload("res://fonts/md_digits.gd").readout(label,pixels)
	label.custom_minimum_size.x = width
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	return label


func _button(parent: Control, text: String, action: Callable) -> Button:
	var item: Button = host._menu_button(parent,text,action,38)
	Paper.choice(item)
	if text.is_empty(): item.alignment = HORIZONTAL_ALIGNMENT_LEFT
	item.size_flags_horizontal = SIZE_EXPAND_FILL
	return item


func _roster() -> void:
	_clear()
	stage = -1
	host._popup_back = host.md_ui.commands.bind(false,"crew",true)
	var heading := _line(self)
	_caption(heading,"船名",160)
	var crew := CenterContainer.new()
	crew.custom_minimum_size.x = 101
	heading.add_child(crew)
	crew.add_child(Tiles.icon("sailors", 1.5))
	for caption in ROLES: _caption(heading,caption,58,Paper.ACTIVE)
	_caption(heading,"船长",96)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = mini(5,ships.size()) * 42
	add_child(scroll)
	table = VBoxContainer.new()
	table.size_flags_horizontal = SIZE_EXPAND_FILL
	table.add_theme_constant_override("separation",2)
	scroll.add_child(table)
	for i in ships.size():
		var vessel := ships[i]
		var button := _button(table, "",_select.bind(i))
		button.name = "WatchShip_%d"%i
		button.custom_minimum_size.y = 40
		var fields := _line(button)
		fields.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fields.mouse_filter = MOUSE_FILTER_IGNORE
		var title:=_caption(fields,str(vessel.name),160)
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_caption(fields,"%d / %d"%[vessel.crew,vessel.crew_max],101)
		var watch: Array = host.game.crew_watch(vessel.id)
		var helm := roundi(vessel.crew*float(watch[0])/100.0)
		var hands := roundi(vessel.crew*float(watch[0]+watch[1])/100.0)
		for number in [helm,hands-helm,vessel.crew-hands]:
			_caption(fields,str(number),58)
		var captain: String = host._captain_display_name() if i==0 else host.game.crew_officer(vessel.id,"captain")
		if i>0 and not captain.is_empty():
			for mate in host.game.fleet_officers():
				if mate.id==captain:
					captain=mate.name
					break
		button.tooltip_text = vessel.name+"　"+captain
		button.accessibility_name = button.tooltip_text
		var name_tag:=_caption(fields,captain.get_slice("·",0) if not captain.is_empty() else "—",96)
		name_tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.focus_entered.connect(_highlight.bind(button,true))
		button.focus_exited.connect(_highlight.bind(button,false))
		button.mouse_entered.connect(_highlight.bind(button,true))
		button.mouse_exited.connect(_highlight.bind(button,false))
	var footer:=_line(self)
	_button(footer,"调配水手",host._open_sailor_transfer.bind(host._open_crew_allocation))
	_button(footer,"任命航海士",host._show_officer_roster)
	var rations:=_button(footer,"水粮配给",host.md_ui._ration_start)
	rations.name = "CrewRationsButton"
	rations.disabled = ships.is_empty()
	_button(footer,"返回",host._popup_back)
	if not ships.is_empty():
		var item := table.get_child(index) as Button
		item.grab_focus()
		# Focus can return before the freshly built list has a scroll range.
		table.sort_children.connect(scroll.ensure_control_visible.bind(item),CONNECT_DEFERRED|CONNECT_ONE_SHOT)
	else: footer.get_child(0).grab_focus()


func _highlight(button: Button, active: bool) -> void:
	for label in button.find_children("*","Label",true,false):
		if label.get_theme_font("font") == preload("res://fonts/md_digits.gd").LIGHT: continue
		label.add_theme_color_override("font_color",Paper.ACTIVE if active or button.has_focus() else Paper.INK)


func _select(ship_index: int) -> void:
	index = ship_index
	draft = [0,0]
	_page(0)


func _page(step: int) -> void:
	_clear()
	stage = step
	digit = 0
	var vessel := ships[index]
	host._popup_back = _back
	var top := _line(self)
	var model:Dictionary=host.game.FleetYard.Shipyard.native_shipyard_model(vessel.type)
	var art:=preload("res://fleet_info_book.gd").HullPlate.new()
	art.custom_minimum_size=Vector2(128,96)
	art.ship_plate(str(vessel.type),str(model.get("id",vessel.type)),true)
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	top.add_child(art)
	var info:=VBoxContainer.new()
	top.add_child(info)
	_caption(info,vessel.name,178,Paper.ACTIVE)
	var totals:=_line(info)
	totals.add_child(Tiles.icon("sailors",1.5))
	_caption(totals,"%d / %d"%[vessel.crew,vessel.crew_max])
	totals.add_child(Tiles.icon("cargo",1.5))
	_caption(totals,"%d / %d"%[vessel.occupied,vessel.hold])
	var gun:=int(host.game.SAILING_GUN_IDS.get(vessel.gun_kind,2)) if vessel.guns>0 else 0
	top.add_child(Tiles.icon("cannon_%02d"%gun,2.0))
	top.add_child(Tiles.icon("figure_%02d"%(int(vessel.figure)+1),2.0))
	var old: Array = host.game.crew_watch(vessel.id)
	for i in 3:
		var row:=_line(self)
		_caption(row,ROLES[i],80,Paper.ACTIVE if step==i else Paper.INK)
		_caption(row,"%d%%"%old[i],72)
		row.add_child(Tiles.icon("pointer",1.5))
		var amount: int = draft[i] if i<2 else 100-draft[0]-draft[1]
		_caption(row,"%d%%"%amount if i<step or step==2 else "—",72,Paper.ACTIVE).name="WatchNew_%d"%i
	if step<2:
		editor = _button(self,"",_page.bind(step+1))
		editor.name="WatchPercent"
		host.md_ui.bind_arrows(editor,adjust)
		Paper.choice(editor,true)
		editor.grab_focus()
		adjust(Vector2.ZERO)
	else:
		_caption(self,"这样分派吗？")
		var actions: HBoxContainer = host.md_ui.binary(self, "确定", _apply, "重填", _select.bind(index))
		actions.get_child(0).name="ConfirmWatch"


func _back() -> void:
	if stage>0: _page(stage-1)
	else: _roster()


func _apply() -> void:
	host._apply_watch_percent(ships[index],int(draft[0]),int(draft[1]))


func adjust(axis: Vector2) -> bool:
	if not is_instance_valid(editor) or not editor.has_focus():return false
	var limit:int = 100 if stage==0 else 100-int(draft[0])
	if digit==0 and axis.x<0:
		draft[stage]=limit
	else:
		digit=posmod(digit+int(axis.x),3)
	var digits: String = "%03d"%draft[stage]
	if axis.y!=0:
		var place: int=[100,10,1][digit]
		var rest:=int(draft[stage])-int(digits[digit])*place
		var last:=mini(9,floori(float(limit-rest)/place))
		draft[stage]=rest+posmod(int(digits[digit])-int(axis.y),last+1)*place
	if stage==0: draft[1]=mini(draft[1],100-draft[0])
	digits="%03d"%draft[stage]
	editor.text="%s（0–%d%%）　%s%%"%[ROLES[stage],limit,digits.left(digit)+"【"+digits[digit]+"】"+digits.substr(digit+1)]
	return true
