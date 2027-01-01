extends VBoxContainer

const Opening := preload("res://joao_opening.gd")

var _game: Opening
var _host: Control
var _ship: OptionButton
var _officer: OptionButton
var _route: OptionButton
var _policy: OptionButton
var _guard: OptionButton
var _capital: SpinBox
var _quote: Label
var _dispatch: Button
var _appoint: Button
var _resident:=false


const Cues=preload("res://ledger_cues.gd")
const TEAL:=Color("#19584d")
const COLUMNS:=[1.05,1.45,0.85,1.95,0.86]
var _initial:Control
var _funds:Label
var _mode:=""

# Each visit builds one sheet. Keep navigation in the host and identify a
# fleet by the hull id, since recovery changes the order of the fleet list.
func mount(host:Control, game:Opening, body:VBoxContainer, receipt:String, draft:Dictionary)->void:
	_host=host
	_game=game
	var fleets:=game.trade_convoys.snapshot()
	_mode=draft.get("view","new" if fleets.is_empty() else "list")
	var chosen:String=draft.get("id","")
	var fleet:Dictionary={}
	for f in fleets:
		if f.ship.id==chosen:fleet=f
	if _mode in ["detail","book"] and fleet.is_empty():_mode="new" if fleets.is_empty() else "list"
	if _mode=="book" and not fleet.has("branch"):_mode="detail"
	var back:=Callable()
	var context:=game._snapshot_port_name(game.current_port_id())
	var title:="贸易分舰队"
	var height:=300
	if _mode=="list":
		context+="　共 %d 支"%fleets.size()
		height=246
	elif _mode=="new":
		title="组建分舰队"
		context="母港　"+context
		if not fleets.is_empty():back=_visit({"focus":"new"})
	elif _mode=="detail":
		title="分舰队　"+_name(fleet)
		context="母港　"+game._snapshot_port_name(fleet.home)
		back=_visit({"id":chosen})
	else:
		title="经营账簿　"+_name(fleet)
		context="累计盈亏　%+d"%fleet.net
		back=_visit({"view":"detail","id":chosen,"focus":"book"})
	body.get_child(0).text=title
	_host._book_rows(body,height,context,42.0,self)
	add_theme_constant_override("separation",6)
	if not receipt.is_empty():
		var note:Label=_host._ledger_text(body,receipt,16,Cues.CARMINE)
		note.name="ConvoyReceipt"
		body.move_child(note,get_parent().get_index())
	match _mode:
		"detail": _mount_fleet(fleet,body,draft.get("focus",""))
		"book": _mount_records(fleet.branch)
		"list": _mount_index(fleets,body,chosen,draft.get("focus",""))
		"new": _mount_dispatch(draft)
	_host._ledger_back(body,back)
	if is_instance_valid(_initial):
		_initial.grab_focus()
		if is_ancestor_of(_initial):get_parent().ensure_control_visible.call_deferred(_initial)


func page_fleets(step:int,focused:Control)->bool:
	return _mode=="list" and Cues.page_choices(self,step,focused)


func _visit(draft:Dictionary)->Callable:
	return _host._open_trade_convoys.bind("",draft)


func _name(fleet:Dictionary)->String:
	if fleet.has("charter"):return _game.merchant_board.label(fleet.charter)
	var short_name:=str(fleet.ship.name).strip_edges()
	if not short_name.is_empty():return short_name
	return _game.trade_convoys.ship_label(_game,fleet.ship).get_slice(" · ",0)


func _commander(fleet:Dictionary)->String:
	if fleet.has("charter"):
		return _game.merchant_board.president(fleet.charter).get("name","驻队会长")
	for officer in _game.recruit_roster.officers()+_game.merchant_board.officers(true):
		if officer.id==fleet.officer:return officer.name
	return "随队航海士"


func _status(fleet:Dictionary)->String:
	return sailing_status(_game,fleet)


static func sailing_status(game:Opening,fleet:Dictionary)->String:
	if fleet.state=="recalled":
		return "可归队" if game.current_port_id()==fleet.home else "在%s待归队"%game._snapshot_port_name(fleet.home)
	if fleet.state=="sailing":
		return "%s%s　%d 日"%["返" if fleet.recall and fleet.to==fleet.home else "往",game._snapshot_port_name(fleet.to),maxi(1,fleet.duration-fleet.elapsed)]+(" · 召回" if fleet.recall and fleet.to!=fleet.home else "")
	return ("待返航 · " if fleet.recall else "停靠")+game._snapshot_port_name(fleet.port)


func _option(parent:Control,key:String,caption:String,run:Callable,tip:="")->Button:
	var act:Button=_host._menu_button(parent,caption,run,32)
	act.name=key
	act.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if _host.md_ui.enabled:Cues.unframe(act)
	_host._book_tip(act,tip)
	return act


func _mount_index(fleets:Array,body:VBoxContainer,chosen:String,focus:String)->void:
	var header:=MarginContainer.new()
	header.add_theme_constant_override("margin_left",16)
	header.add_theme_constant_override("margin_right",get_parent().get_v_scroll_bar().get_combined_minimum_size().x)
	body.add_child(header)
	body.move_child(header,get_parent().get_index())
	var cols:HBoxContainer=_host._book_columns(header,["船队","领队","母港","动向","可领"],COLUMNS,true,"",[4])
	Cues.currency_header(cols.get_child(4))
	_host._company_columns(cols,{0:"选一支船队查看详情。",3:"航行中的日数为预计剩余航期。",4:"可在任一公会或码头领取。"})
	var total:=0
	var index:=0
	for f:Dictionary in fleets:
		index+=1
		total+=int(f.payout)
		var cells:=[_name(f),_commander(f),_game._snapshot_port_name(f.home),_status(f),str(f.payout) if f.payout>0 else "—"]
		var pick:Button=_host._menu_button(self,"",_visit({"view":"detail","id":f.ship.id}),36)
		pick.name="ConvoyRow%d"%index
		pick.set_meta("ship_id",f.ship.id)
		pick.accessibility_name="　".join(cells)
		var line:HBoxContainer=_host._book_columns(pick,cells,COLUMNS,false,"",[4])
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.offset_left=16
		line.mouse_filter=Control.MOUSE_FILTER_PASS
		for cell in line.get_children():
			cell.mouse_filter=Control.MOUSE_FILTER_PASS
			var label:Label=cell.get_child(-1)
			label.autowrap_mode=TextServer.AUTOWRAP_OFF
			label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
			_host._book_tip(label,label.text)
		if f.recall:line.get_child(3).get_child(-1).add_theme_color_override("font_color",Cues.CARMINE)
		if f.payout>0:line.get_child(4).get_child(-1).add_theme_color_override("font_color",TEAL)
		if f.has("charter"):_host._company_columns(line,{0:_name(f)+"常驻本区，不能召回。"})
		Cues.table(pick,line)
		if not _initial or chosen==f.ship.id:_initial=pick
	var bar:=HBoxContainer.new()
	body.add_child(bar)
	if _game.trade_convoys.regular_count()<_game.trade_convoys.LIMIT:
		var send:=_option(bar,"ConvoyNew","组建分舰队",_visit({"view":"new"}))
		send.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
		send.custom_minimum_size.x=150
		if focus=="new":_initial=send
	else:
		_host._ledger_text(bar,"分舰队编制已满。",15,Cues.OCHRE)
	var sum:Label=_host._ledger_text(bar,"合计可领　%d 金"%total,16,TEAL)
	sum.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	sum.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	sum.name="ConvoyTotal"
	sum.visible=total>0


func _mount_dispatch(draft:Dictionary)->void:
	var ships:=_game.trade_convoys.candidate_ships(_game)
	if ships.is_empty():
		var why:="先添一艘僚舰，再派领队出海。"
		if not _game.fleet_prizes.is_empty():why="暂无可派的僚舰。请先配好水手、卸下商品并留出货舱。"
		_host._ledger_text(self,why,16)
		return
	if _game.balance<_game.trade_convoys.MIN_CAPITAL:
		_host._book_line(self,"现金不足","现有 %d 金，组建至少需要 %d 金。"%[_game.balance,_game.trade_convoys.MIN_CAPITAL])
		return
	var routes:=_game.trade_convoys.routes(_game)
	if routes.is_empty():
		_host._ledger_text(self,"本港没有可经营的贸易航线。",16)
		return


	_guard=OptionButton.new()
	_ship=OptionButton.new()
	_officer=OptionButton.new()
	_route=OptionButton.new()
	_capital=SpinBox.new()
	_resident=_game.merchant_board.active()
	var home:=_game.current_port_id()
	var zone_name:="往返贸易"
	if _resident:zone_name=_game.trade_convoys.Office.name_of(_game.merchant_board.region(home))+"驻队"
	_funds=_host._ledger_text(self,"",16,Cues.OCHRE)
	_funds.name="ConvoyBudget"
	_funds.set_meta("kind",zone_name)
	_host._book_tip(_funds,"领队自动选港、换货和补给。每船最多载六成，留利可添置两艘船。" if _resident else "登记商会后可以派驻区域经营。贸易船最多载六成。")


	var crew:=_row()
	_select(crew,_ship,"贸易船",2.1)
	_initial=_ship
	for ship: Dictionary in ships:
		_add_item(_ship,"%s　%d 人  可载 %d 箱"%[str(ship.name).get_slice(" · 耐久",0),ship.staff,ship.hold],ship.id)
		_ship.set_item_tooltip(_ship.item_count-1,ship.name)
		if ship.id == draft.get("ship", ""): _ship.select(_ship.item_count - 1)
	_select(crew,_officer,"领队",1.0)
	var escort_row:=_row()
	_select(escort_row,_guard,"护航船",2.1)
	var trip:=_row()
	if _resident:
		_select(trip,_route,"范围",2.1)
		_add_item(_route,"限本经营区",false)
		var suez:bool=_game.merchant_board.region(home) in [2,3,10] and (_game.canal_mask()&1)!=0
		_add_item(_route,"可往苏伊士对岸及相邻大区" if suez else "可往相邻大区",true)
		_policy=OptionButton.new()
		_select(escort_row,_policy,"方针",1.0)
		_add_policies(_policy)
		_restore_selection(_policy,draft.get("policy","auto"))
		if _game.merchant_board.region(home)==6 and (_game.canal_mask()&2)!=0:
			_host._ledger_text(self,"巴拿马已通航，领队会比较运河两岸的货价。",15)
	else:
		_select(trip,_route,"目的港",2.1)
		for route: Dictionary in routes:
			_add_item(_route,"%s · %s · 往返基准 %d 日"%[route.name,Opening.MerchantBoard.Canals.name_at(_game,home,route.port) if route.passage else route.basin,route.days],route.port)
	_caption(trip,"营运金")
	_capital.min_value = _game.trade_convoys.MIN_CAPITAL
	_capital.max_value = mini(_game.balance, _game.trade_convoys.MAX_CAPITAL)
	_capital.value = int(draft.get("capital", 1000))
	_capital.custom_minimum_size.y = 33
	_capital.name="ConvoyCapital"
	_host._book_tip(_capital,"可拨 %d 至 %d 金。"%[_capital.min_value,_capital.max_value])
	var field:=_capital.get_line_edit()
	field.alignment=HORIZONTAL_ALIGNMENT_RIGHT
	if _host.md_ui.enabled:
		Cues.number(_capital)
		_host._book_tip(field,_capital.tooltip_text)
	_capital.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	trip.add_child(_capital)
	# The long ship selectors can extend beyond the previous row. Use the
	# actual partners on the form, independent of translated text widths.
	_ship.focus_neighbor_right=_ship.get_path_to(_officer)
	_officer.focus_neighbor_left=_officer.get_path_to(_ship)
	_ship.focus_neighbor_bottom=_ship.get_path_to(_guard)
	_guard.focus_neighbor_top=_guard.get_path_to(_ship)
	_guard.focus_neighbor_bottom=_guard.get_path_to(_route)
	_route.focus_neighbor_top=_route.get_path_to(_guard)
	if _resident:
		_guard.focus_neighbor_right=_guard.get_path_to(_policy)
		_policy.focus_neighbor_left=_policy.get_path_to(_guard)
	else:
		field.focus_neighbor_top=field.get_path_to(_officer)
		_officer.focus_neighbor_bottom=_officer.get_path_to(field)
		_guard.focus_neighbor_right=_guard.get_path_to(field)
	if _resident:
		_policy.focus_neighbor_bottom=_policy.get_path_to(field)
		field.focus_neighbor_top=field.get_path_to(_policy)
		_policy.focus_neighbor_top=_policy.get_path_to(_officer)
		_officer.focus_neighbor_bottom=_officer.get_path_to(_policy)
	_route.focus_neighbor_right=_route.get_path_to(field)
	field.focus_neighbor_left=field.get_path_to(_route)
	add_child(HSeparator.new())
	_quote = _host._ledger_text(self,"",16)
	_quote.name="ConvoyEstimate"
	_appoint = _option(self, "ConvoyAppointments", "航海士任命", _open_appointments)
	_appoint.name = "ConvoyAppointments"
	_dispatch = _option(self, "ConvoyDispatch", "拨款并派遣", _send)
	_dispatch.add_theme_color_override("font_color",TEAL)
	if _resident:_dispatch.text="委任驻区经营"
	_ship.item_selected.connect(func(_index: int): _load_officers())
	_guard.item_selected.connect(func(_index: int): _refresh_quote())
	_officer.item_selected.connect(func(_index: int): _refresh_quote())
	_route.item_selected.connect(func(_index: int): _refresh_quote())
	if _resident:_policy.item_selected.connect(func(_index:int):_refresh_quote())
	_capital.value_changed.connect(func(_value: float): _refresh_quote())
	_restore_selection(_route, draft.get("route"))
	_load_officers(draft.get("guard", ""))


func _restore_selection(menu: OptionButton, value: Variant) -> void:
	for i in menu.item_count:
		if is_same(menu.get_item_metadata(i), value):
			menu.select(i)
			break


func _mount_fleet(fleet:Dictionary,body:VBoxContainer,focus:String)->void:
	var id:String=fleet.ship.id
	var manager:=_game.trade_convoys
	var home:=_game._snapshot_port_name(fleet.home)
	var branch:Dictionary=fleet.get("branch",{})
	var here:={"view":"detail","id":id}
	var office:=""
	if branch.is_empty():
		office="%s ⇄ %s"%[home,_game._snapshot_port_name(fleet.target)]
	else:
		office=manager.Office.name_of(branch.zone)+(" · 归附常驻" if fleet.has("charter") else (" · 可跨区" if branch.wide else " · 常驻"))
	var tip:="原会长在%s常驻，不能召回。仍可调整方针、领取收益。"%home if fleet.has("charter") else ""
	_host._book_heading(self,_commander(fleet)+"　"+_status(fleet),office,tip)
	var vessel_text:String=manager.ship_label(_game,fleet.ship)
	if not fleet.has("charter"):vessel_text=vessel_text.trim_prefix(_name(fleet)+" · ")
	_host._book_line(self,"贸易船",vessel_text+"　水手 %d 人"%fleet.ship.staff)
	if fleet.has("guard"):_host._book_line(self,"护航船",manager.ship_label(_game,fleet.guard.ship))
	if not branch.is_empty():
		for hull in branch.extra:
			_host._book_line(self,"自购船",manager.ship_label(_game,hull.ship)+"　可载 %d 箱"%floori(hull.fittings.layout.hold*0.6))
	if fleet.state=="recalled" and _game.current_port_id()!=fleet.home:
		_host._book_line(self,"归队","到%s办理船只和领队归队。"%home,Cues.CARMINE)
	if fleet.state!="recalled":
		var report:String=fleet.event
		if fleet.state=="sailing" and not fleet.get("hazard",{}).is_empty():
			report+="　%s　遇袭率 %d%%"%[fleet.hazard.reason,fleet.hazard.chance]
		if report.begins_with("驻区经营，领队将在每日开航前比较行情"):report=""
		if not report.is_empty():_host._book_line(self,"近况",report)
	if not fleet.get("last_loss","").is_empty():
		_host._book_line(self,"上次损失",_loss_text(fleet.last_loss),Cues.CARMINE)
	var amounts:="营运金 %d"%fleet.cash
	if not branch.is_empty() and branch.reserve>0:amounts+="（含留利 %d）"%branch.reserve
	if fleet.net!=0:amounts+="　累计盈亏 %+d"%fleet.net
	if fleet.payout>0:amounts+="　可领 %d"%fleet.payout
	_host._book_line(self,"收支",amounts).name="ConvoyFunds"
	var actions:=HBoxContainer.new()
	body.add_child(actions)
	actions.add_theme_constant_override("separation",10)
	if not branch.is_empty():
		if not fleet.recall:
			var policy:=OptionButton.new()
			policy.name="ConvoyPolicy"
			var line:=_row()
			_select(line,policy,"方针",1.0)
			_add_policies(policy)
			_restore_selection(policy,branch.policy)
			_host._book_tip(policy,manager.Office.POLICIES[branch.policy][1])
			policy.item_selected.connect(func(_index:int):
				var selected:String=policy.get_selected_metadata()
				if selected==branch.policy:return
				_commit(manager.set_office_policy.bind(_game,id,selected),"经营方针已改为%s。"%manager.Office.POLICIES[selected][0],{"view":"detail","id":id,"focus":"policy"}))
			if focus=="policy":_initial=policy
		var history:=_option(actions,"ConvoyRecords","账簿与航线",_visit({"view":"book","id":id}))
		if not _initial:_initial=history
	elif not fleet.recall and _game.merchant_board.active():
		_option(actions,"ConvoyConvert","改为驻区经营",_commit.bind(manager.convert.bind(_game,id),"已改为驻区经营。",here),"改由领队选港经营，原定期航线终止。")
	if fleet.payout>0:
		var claim:=_option(actions,"ConvoyClaim","领取收益",_collect.bind(id,here),"可领 %d 金。"%fleet.payout)
		if focus=="claim":_initial=claim
	if not fleet.recall and not fleet.has("charter"):
		var recall:=_option(actions,"ConvoyRecall","召回至"+home,_commit.bind(manager.recall.bind(_game,id),"已下令召回。",here),"船队返抵母港后，须亲自到港办理归队。")
		recall.add_theme_color_override("font_color",Cues.CARMINE)
	elif fleet.state=="recalled" and _game.current_port_id()==fleet.home:
		_option(actions,"ConvoyRecover","办理归队",_commit.bind(manager.recover.bind(_game,id),"船只、领队及余款已归队。"),"归队时一并收回营运金和未领收益。")
	actions.visible=actions.get_child_count()>0


func _collect(id:String,here:Dictionary)->void:
	var before:=_game.balance
	var error:=_game.trade_convoys.claim(_game,id)
	if not error.is_empty():
		_quote_error(error)
		return
	_host._trade_convoy_receipt("已领取 %d 金，现有 %d 金。"%[_game.balance-before,_game.balance],here)


func _loss_text(text:String)->String:
	if text.begins_with("第 ") and text.contains(" 日 · "):
		var day:=text.get_slice(" 日 · ",0).trim_prefix("第 ")
		if day.is_valid_int() and int(day)>0 and int(day)<=_game._bank_elapsed_days+1:
			var date:=_game.calendar_date(int(day)-1)
			return "%d 年 %d 月 %d 日　"%[date.x,date.y,date.z]+text.substr(text.find(" 日 · ")+5)
	return text


func _mount_records(branch:Dictionary)->void:
	if branch.years.is_empty() and branch.routes.is_empty():
		_host._ledger_text(self,"尚无结算记录。",16)
		return
	if not branch.years.is_empty():
		var years:Array=branch.years.keys()
		years.sort_custom(func(a:String,b:String):return int(a)>int(b))
		var widths:=[1.2,1.15,1.2,1.3]
		_host._book_columns(self,["年度","往返次数","购船支出","经营盈亏"],widths,true,"",[1,2,3])
		for year:String in years:
			var entry:Dictionary=branch.years[year]
			_host._book_columns(self,[year+" 年",entry.voyages,entry.investment if entry.investment else "—","%+d"%entry.net],widths,false,"",[1,2,3])
	if not branch.last.is_empty():_host._book_line(self,"添船",branch.last)
	if not branch.routes.is_empty():
		_host._book_heading(self,"近期航线","已到访 %d 个外港"%branch.ports.size())
		var widths:=[1.6,1.5,1.0]
		_host._book_columns(self,["结算日期","往返港","盈亏"],widths,true,"",[2])
		for i in range(branch.routes.size()-1,-1,-1):
			var route:Dictionary=branch.routes[i]
			var date:=_game.calendar_date(route.day)
			_host._book_columns(self,["%d 年 %d 月 %d 日"%[date.x,date.y,date.z],_game._snapshot_port_name(route.port),"%+d"%route.net],widths,false,"",[2])


func _add_policies(menu:OptionButton)->void:
	for policy:String in _game.trade_convoys.Office.POLICIES:
		_add_item(menu,_game.trade_convoys.Office.POLICIES[policy][0],policy)

func _row() -> HBoxContainer:
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	add_child(row)
	return row

func _caption(row: Control, caption: String) -> void:
	var label: Label=_host._ledger_text(row,caption)
	label.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	label.custom_minimum_size.x=54
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER

func _select(row: Control,control: OptionButton,caption: String,ratio: float) -> void:
	_caption(row,caption)
	control.fit_to_longest_item=false
	control.clip_text=true
	control.custom_minimum_size.y=33
	control.accessibility_name=caption
	if _host.md_ui.enabled:Cues.ruled(control)
	control.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	control.size_flags_stretch_ratio=ratio
	row.add_child(control)
	if control==_ship or control==_guard:control.resized.connect(_fit_vessel.bind(control))


static func _add_item(control: OptionButton, caption: String, id: Variant) -> void:
	control.add_item(caption)
	control.set_item_metadata(control.item_count - 1, id)


func _load_officers(escort := "") -> void:
	_officer.clear()
	var ship_id: String = _ship.get_selected_metadata()
	_guard.clear()
	_add_item(_guard,"单船航行","")
	for guard in _game.trade_convoys.guard_ships(_game,ship_id):
		var hull:String=_game.trade_convoys.ship_label(_game,guard)
		var guns:="炮 %d  弹 %d"%[guard.guns,guard.ammo] if guard.guns or guard.ammo else "无炮"
		_add_item(_guard,"%s　%d 人  %s"%[hull.get_slice(" · 耐久",0),guard.staff,guns],guard.id)
		_guard.set_item_tooltip(_guard.item_count-1,hull)
	for officer: Dictionary in _game.trade_convoys.candidate_officers(_game, ship_id):
		_add_item(_officer, officer.name, officer.id)
	_restore_selection(_guard, escort)
	if _officer.item_count == 0:
		_officer.text = "待任命"
	_refresh_quote()


func _open_appointments() -> void:
	var draft := {"ship": _ship.get_selected_metadata(), "guard": _guard.get_selected_metadata(),
		"capital": int(_capital.value), "route": _route.get_selected_metadata()}
	if _resident:draft.policy=_policy.get_selected_metadata()
	draft.view="new"
	_host._show_officer_roster(false, _host._open_trade_convoys.bind("", draft))


# 船名只在收起时略写。选择列表保留全名和型号，提示另列耐久。
func _fit_vessel(menu:OptionButton)->void:
	if menu.selected<0:return
	var raw:=menu.get_item_text(menu.selected)
	var part:=raw.rfind("　")
	if part<0:
		menu.tooltip_text=""
		return
	var title:=raw.left(part)
	var stats:=raw.substr(part)
	var f:=menu.get_theme_font("font")
	var pts:=menu.get_theme_font_size("font_size")
	var space:=maxf(100,menu.size.x-34)-f.get_string_size(stats,HORIZONTAL_ALIGNMENT_LEFT,-1,pts).x
	if f.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,pts).x>space:
		var stop:=title.rfind(" · ")
		if stop>0:title=title.left(stop)
	var short_title:=title
	var keep:=title.length()
	while keep>3 and f.get_string_size(short_title,HORIZONTAL_ALIGNMENT_LEFT,-1,pts).x>space:
		keep-=1
		short_title=title.left(keep-2)+"…"+title.right(2)
	menu.text=short_title+stats
	menu.tooltip_text=menu.get_item_tooltip(menu.selected)


func _refresh_quote() -> void:
	_fit_vessel(_ship)
	_fit_vessel(_guard)
	_funds.text="%s　　现款 %d 金　　拨款后余 %d 金"%[_funds.get_meta("kind"),_game.balance,_game.balance-int(_capital.value)]
	_quote.tooltip_text=""
	_dispatch.disabled = _officer.item_count == 0
	_appoint.visible = _dispatch.disabled
	_officer.disabled = _dispatch.disabled
	_dispatch.visible = not _dispatch.disabled
	if _dispatch.disabled:
		_quote.text = "暂无可派的领队。可先卸下已雇航海士的职务，或到酒馆、旅馆招募。"
		var captain := _game.crew_officer(_ship.get_selected_metadata(), "captain")
		if not captain.is_empty():
			for hire in _game.recruit_roster.officers() + _game.merchant_board.officers():
				if hire.id == captain:
					_quote.text = "请先调回这艘船上除舰长以外的航海士，再派队出海。"
					return
			for person in _game.fleet_officers():
				if person.id != captain: continue
				_quote.text = "%s须随本队航行。请在「航海士任命」中另选一名已雇航海士，接替这艘船的舰长。" % person.name
				break
		return
	if _resident:
		var policy:String=_policy.get_selected_metadata()
		var quote:=_game.trade_convoys.office_preview(_game,_ship.get_selected_metadata(),_officer.get_selected_metadata(),int(_capital.value),_guard.get_selected_metadata(),_route.get_selected_metadata(),policy)
		var description:String=_game.trade_convoys.Office.POLICIES[policy][1]
		_host._book_tip(_policy,description)
		if quote.is_empty():
			_quote.text="暂未找到符合方针的航线，领队会留港复查行情。"
		else:
			var via:=Opening.MerchantBoard.Canals.name_at(_game,_game.current_port_id(),quote.port)
			var first:="承运" if quote.plan.get("carriage",false) else "运"
			var back:="回程暂无合适的货物。"
			if int(quote.get("home_estimate",0))>0:
				back="回程带%s，约赚 %d 金。"%[_game.MARKET_DATA.data.names[quote.home_good],quote.home_estimate]
			_quote.text=(via+" · " if not via.is_empty() else "")+"拟往%s，%s %d 箱%s，去程 %d 日，遇袭率 %d%%。"%[_game._snapshot_port_name(quote.port),first,quote.plan.units,_game.MARKET_DATA.data.names[quote.plan.good],quote.days,quote.risk.chance]
			_quote.text+="\n扣除往返航费，去程约赚 %d 金。%s"%[quote.plan.profit,back]
			_host._book_tip(_quote,"抵港按当日行情换货。船员分成和维护按舰数与领队统率计提。")
		return
	var plan := _game.trade_convoys.preview(_game, _ship.get_selected_metadata(),
		_route.get_selected_metadata(), int(_capital.value), _officer.get_selected_metadata(), _guard.get_selected_metadata())
	if plan.is_empty():
		_quote.text = "按当前行情预计会在母港待命，直至出现合适的货物。"
	else:
		_quote.text = "首程买入 %d 箱%s　进货 %d 金　预计净赚 %d 金" % [
			plan.units, _game.MARKET_DATA.data.names[plan.good], plan.cost, plan.profit]


		_quote.text+="\n航期 %d 日　%s　遇袭率 %d%%"%[plan.days,plan.risk.reason,plan.risk.chance]


func _send() -> void:
	if _resident:
		_commit(_game.trade_convoys.station.bind(_game,_ship.get_selected_metadata(),_officer.get_selected_metadata(),int(_capital.value),_guard.get_selected_metadata(),_route.get_selected_metadata(),_policy.get_selected_metadata()),"已拨款，领队将自行选港经营。",{"id":_ship.get_selected_metadata()})
		return
	var order := _game.trade_convoys.dispatch.bind(_game, _ship.get_selected_metadata(),
		_officer.get_selected_metadata(), _route.get_selected_metadata(), int(_capital.value), _guard.get_selected_metadata())
	_commit(order, "已拨款，明日启航。",{"id":_ship.get_selected_metadata()})


func _commit(action: Callable, success: String, destination:Dictionary={}) -> void:
	var error: String = action.call()
	if not error.is_empty():
		_quote_error(error)
		return
	_host._trade_convoy_receipt(success,destination)


func _quote_error(error: String) -> void:
	_host._message(error, "warning")
