extends RefCounted
## Six commands share the small corner of the sea used by the old console.
## Targeting and observation borrow the full chart. Only an engine order
## can advance the clock or spend a vessel's action.
const Paper = preload("res://interior_ui/scripts/md_parchment.gd")
var host
const Digits = preload("res://fonts/md_digits.gd")
var view
var panel: PanelContainer
var stack: VBoxContainer
var compass: HBoxContainer
var line: PanelContainer
var prompt: Button
var switcher: Button
var overview: Button
var wait_button: Button
var hint: Label
var course_prompt: Control
var standby := ""
var old_compass_index := -1
var hidden: Array[Control] = []
var enabled := false

func attach(battle, instruments:PanelContainer, owner_view) -> void:
	host = owner_view
	_pad_ref=host.get_node_or_null("VoyageGamepad") if is_instance_valid(host) else null
	view=battle
	panel=instruments
	stack=panel.get_child(0)
	compass=panel.find_child("WindCompass",true,false).get_parent()
	old_compass_index=compass.get_index()
	var tabs: GridContainer=view._command_tabs
	overview=view._tactile_button("OverviewTab","观察")
	overview.pressed.connect(open_overview)
	tabs.add_child(overview)
	wait_button=view._tactile_button("StandByTab","待机")
	for key in ["hold","end_turn","end_round"]:
		if view._state.actions.any(func(row):return row.id==key):
			standby=key
			break
	wait_button.disabled=standby.is_empty()
	if standby.begins_with("end_"): wait_button.text="结束"
	wait_button.pressed.connect(ask_wait)
	tabs.add_child(wait_button)
	var log_label:=view.find_child("BattleLog",true,false) as Label
	line=log_label.get_parent()
	var contents:=HBoxContainer.new()
	line.add_child(contents)
	log_label.reparent(contents,false)
	log_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	log_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	hint=view._cursor_status
	hint.reparent(contents,false)
	hint.custom_minimum_size.x=246
	log_label.clip_text=true
	log_label.autowrap_mode=TextServer.AUTOWRAP_OFF
	hint.clip_text=true
	hint.autowrap_mode=TextServer.AUTOWRAP_OFF
	hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	hint.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	prompt=view._tactile_button("ShowBattleOrders","指令")
	prompt.custom_minimum_size=Vector2(80,31)
	prompt.size_flags_horizontal=Control.SIZE_SHRINK_END
	prompt.pressed.connect(_step_back)
	switcher=view._tactile_button("ChangeBattleShip","换舰 L1/R1")
	var layout=preload("res://voyage_layout.gd")
	var binding=layout.hint(view,"menu")
	switcher.tooltip_text="换舰或选择攻击方式。%s 下一项，Shift + %s 上一项。手柄用 %s 和 %s。"%[binding,binding,layout.hint(view,"previous",true),layout.hint(view,"following",true)]
	switcher.custom_minimum_size=Vector2(114,31)
	switcher.pressed.connect(_next_ship_or_attack)
	contents.add_child(switcher)
	contents.add_child(prompt)
	for child in stack.get_children():
		if child!=compass and child!=tabs and child!=view._command_dock and child.visible:
			hidden.append(child)
	set_active(true)

func set_active(active:bool) -> void:
	if not active and is_instance_valid(course_prompt): answer_course(false)
	enabled=active
	view.refresh_chart_captions()
	var frame := view.get_node_or_null("BattleFrame") as PanelContainer
	if frame != null:
		if active:
			# One black perimeter like the MD sea board, no nested map frames.
			var rim := StyleBoxFlat.new()
			rim.bg_color = Color.BLACK
			rim.set_content_margin_all(14)
			frame.add_theme_stylebox_override("panel", rim)
		else:
			frame.remove_theme_stylebox_override("panel")
	view._map.queue_redraw()
	view._map.focus_mode=Control.FOCUS_ALL
	panel.show()
	var tabs:GridContainer=view._command_tabs
	for child in hidden: child.visible=not active
	stack.move_child(compass,stack.get_child_count()-1 if active else old_compass_index)
	overview.visible=active
	wait_button.visible=active
	switcher.visible=active and view.can_switch_ship()
	prompt.visible=active
	if active:
		panel.add_theme_stylebox_override("panel",Paper.paper())
		line.add_theme_stylebox_override("panel",Paper.paper())
		line.custom_minimum_size.y=66
		hint.add_theme_color_override("font_color",Paper.ACTIVE)
		view.find_child("BattleLog",true,false).add_theme_color_override("font_color",Paper.INK)
		var clock:=panel.find_child("BattleClock",true,false) as Label
		Digits.readout(clock,16)
		for b: Button in panel.find_children("*","Button",true,false)+[prompt,switcher]:
			Paper.choice(b)
			b.custom_minimum_size.y=31
			b.add_theme_font_size_override("font_size",18 if b.get_parent()==tabs else 16)
		view._command_dock.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
		panel.custom_minimum_size=Vector2(206,0)
		panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		panel.offset_left=-224
		panel.offset_right=-12
		panel.offset_bottom=-12
	else:
		panel.remove_theme_stylebox_override("panel")
		line.remove_theme_stylebox_override("panel")
		line.custom_minimum_size.y=0
		hint.add_theme_color_override("font_color",view.InteriorTheme.COL_PAPER_HI)
		view._command_dock.custom_minimum_size.y=0
		view._command_dock.size_flags_vertical=Control.SIZE_EXPAND_FILL
		for b: Button in panel.find_children("*","Button",true,false):
			for key in ["disabled","normal","focus","hover","pressed","hover_pressed"]:
				b.remove_theme_stylebox_override(key)
				b.remove_theme_color_override("font_"+key+"_color")
			b.remove_theme_color_override("font_color")
			b.custom_minimum_size.y=42
			b.add_theme_font_size_override("font_size",16)
	refresh()

# Use the last control actually engaged. An idle pad plugged into the PC
# should not erase Tab, and replayed pad button events should show L1/R1.
var _pad_ref
var _pad_seen:=false

func poll_controls() -> void:
	if not enabled or not is_instance_valid(switcher):return
	var now:bool=is_instance_valid(_pad_ref) and _pad_ref.engaged
	if now!=_pad_seen:_show_buttons()


func _show_buttons() -> void:
	_pad_seen=is_instance_valid(_pad_ref) and _pad_ref.engaged
	var layout=preload("res://voyage_layout.gd")
	var shortcut:String=" "+(layout.hint(view,"previous",true)+"/"+layout.hint(view,"following",true) if _pad_seen else layout.hint(view,"menu",true))
	# One visibility assignment per refresh. Temporarily hiding the
	# button drops a mouse press before its release in the attack menu.
	var show_switch:bool=view.can_switch_ship() and not is_instance_valid(course_prompt)
	var legend:="换舰"+shortcut
	var back:="指令"
	if view._aiming:
		back="返回"
		var picks:Array=view._attacks.get(view._cursor_cell,[])
		show_switch=picks.size()>1
		if picks.size()>1:
			var at:=picks.find(view._cursor_orders.get(view._cursor_cell,{}))
			var next_id:=str(picks[posmod(at+1,picks.size())].id).get_slice("_",0)
			var next_mode:=str({"fire":"炮击","board":"接舷","challenge":"单挑"}.get(next_id,"切换"))
			legend=("改"+next_mode if picks.size()==2 else "切换")+shortcut
	elif not view._manual_legs.is_empty() or (view._plotting() and view._cursor_cell!=view._focus_cell()):
		back="回航线" if view._attacks.has(view._cursor_cell) else "退一格"
	elif view._state.get("pursuit_helm",false):
		if view._state.get("choose_heading",false):back="返回"
		elif view._state.get("follow_up",false):back="结束行动"

	switcher.visible=show_switch
	if switcher.text!=legend:switcher.text=legend
	if prompt.text!=back:prompt.text=back


func _next_ship_or_attack() -> void:
	var keep:bool=view._aiming
	view.cycle_ship()
	if keep and is_instance_valid(view) and view.is_inside_tree() and view.is_cursor_active():
		view._map.grab_focus()


func _step_back() -> void:
	view.cancel_cursor()
	if is_instance_valid(view) and view.is_inside_tree() and view.is_cursor_active() and not view._deciding_plot():
		view._map.grab_focus()


func refresh() -> void:
	if not enabled or not is_instance_valid(panel): return
	if view.presenting(): return
	_show_buttons()
	var targeting: bool = view.is_cursor_active()
	# A focusable ancestor covers the buttons' centers, so Godot would
	# send every direction back to the map while the list is open.
	view._map.focus_mode=Control.FOCUS_ALL if targeting else Control.FOCUS_NONE
	panel.visible=not targeting and not is_instance_valid(view._inspection)
	prompt.visible=targeting and not is_instance_valid(course_prompt)
	if not panel.visible:return
	var expanded:bool=view._command_dock.visible
	var height:=0
	if expanded:
		var orders:GridContainer=view._order_grids[view._command_page]
		height=mini(ceilf(orders.get_combined_minimum_size().y),maxi(40,int(view._map.size.y)-260))
	if view._command_dock.custom_minimum_size.y!=height:view._command_dock.custom_minimum_size.y=height
	var top:float=-226.0-height-(6.0 if expanded else 0.0)
	if not is_equal_approx(panel.offset_top,top):panel.offset_top=top

func reserved_width() -> float:
	if not enabled:return 0.0
	return minf(230.0,view._map.size.x*0.38)

func _overlay(key: String, tab:String) -> ColorRect:
	view._set_command_page(view.CommandPage.ROOT)
	var cover:=ColorRect.new()
	cover.name=key
	cover.color=Color.TRANSPARENT
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.set_meta("return_tab",tab)
	view.add_child(cover)
	view._inspection=cover
	refresh()
	return cover

func open_overview() -> void:
	if not view._accepting_actions or is_instance_valid(view._inspection):return
	var cover:=_overlay("BattleOverview","OverviewTab")
	var target:=Button.new()
	target.name="CloseOverview"
	target.flat=true
	target.tooltip_text="白色为本舰，浅黄为友舰，朱红为敌舰"
	for state in ["normal","hover","focus","pressed","disabled","hover_pressed"]:
		target.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	cover.add_child(target)
	target.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	target.pressed.connect(view._close_inspection)
	target.draw.connect(_plot.bind(target))
	target.grab_focus()

func _plot(target:Button) -> void:
	var chart:Control=view._map
	var width:=floorf(minf(chart.size.y-40,chart.size.x-40)*0.70)
	var field:=Rect2((chart.global_position-target.global_position+(chart.size-Vector2.ONE*width)*0.5).floor(),Vector2.ONE*width)
	target.draw_rect(field,Color(0.0,0.04,0.13,0.66))
	var board_size:Vector2i=view._overview_dimensions()
	var scale_factor:=minf(width/(board_size.x+1),width/(board_size.y+1))
	var active:Vector2i=view._focus_cell()
	var count:=0
	for fleet in [view._state.enemy_fleet,view._state.player_fleet]:
		for ship:Dictionary in fleet:
			if not view._draws_as_ship(ship): continue
			var cell:Vector2i=ship.cell
			var mark:=(field.get_center()+(Vector2(cell)+Vector2(0.5,0.5+float(cell.x&1)*0.5)-Vector2(board_size)*0.5)*scale_factor).round()
			var ink:=Color("#ff4120") if fleet==view._state.enemy_fleet else Color("#ffce41")
			if cell==active:ink=Color("#eeeeee")
			var r:=maxf(2.0,floorf(scale_factor*0.42))
			target.draw_rect(Rect2(mark-Vector2(r,r-2),Vector2(2*r,2*r-4)),ink)
			target.draw_rect(Rect2(mark-Vector2(r-2,r),Vector2(2*r-4,2*r)),ink)
			count+=1
	target.set_meta("plotted",count)

func ask_course() -> void:
	if not enabled or is_instance_valid(course_prompt): return
	var order: Dictionary = view._cursor_orders.get(view._cursor_cell, {})
	if not order.has("path"): return
	course_prompt = MarginContainer.new()
	course_prompt.name = "ConfirmBattleCourse"
	course_prompt.mouse_filter = Control.MOUSE_FILTER_STOP
	view._map.add_child(course_prompt)
	course_prompt.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	course_prompt.offset_left = -126
	course_prompt.offset_right = -30
	course_prompt.offset_top = -24
	course_prompt.offset_bottom = 24
	var choices: HBoxContainer = host.md_ui.binary(course_prompt, "前进", answer_course.bind(true),
		"退回一格", answer_course.bind(false))
	choices.get_child(0).name = "CourseYes"
	choices.get_child(1).name = "CourseNo"
	view._update_cursor_status()


func answer_course(accept: bool) -> void:
	if not is_instance_valid(course_prompt): return
	course_prompt.hide()
	course_prompt.queue_free()
	course_prompt = null
	if accept:
		view._select(view._cursor_orders[view._cursor_cell].id)
	else:
		view._map.grab_focus()
		view._undo_leg()


func ask_wait() -> void:
	if standby.is_empty() or not view._accepting_actions or is_instance_valid(view._inspection):return
	var cover:=_overlay("BattleWaiting","StandByTab")
	var paper:=PanelContainer.new()
	paper.add_theme_stylebox_override("panel",Paper.paper())
	cover.add_child(paper)
	paper.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	paper.offset_left=-280
	paper.offset_right=280
	paper.offset_top=-166
	paper.offset_bottom=-64
	var body:=VBoxContainer.new()
	paper.add_child(body)
	view._add_label(body,"WaitQuestion","本舰就地待命吗？" if standby=="hold" else "结束这一回合吗？",18,Paper.INK)
	var choices: HBoxContainer = host.md_ui.binary(body, "是", _wait, "否", view._close_inspection)
	choices.get_child(0).name = "StandByYes"
	choices.get_child(1).name = "StandByNo"

func _wait() -> void:
	view._close_inspection()
	view._select(standby)
