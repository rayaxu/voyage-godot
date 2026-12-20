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


func mount(host: Control, game: Opening, receipt: String, draft := {}) -> void:
	_host = host
	_game = game
	add_theme_constant_override("separation", 8)
	if not receipt.is_empty():
		_host._ledger_text(self, receipt)
	var fleets := _game.trade_convoys.snapshot()
	for fleet: Dictionary in fleets:
		_mount_fleet(fleet)
	if fleets.size() >= _game.trade_convoys.LIMIT or (not fleets.is_empty() and _game.trade_convoys.candidate_ships(_game).is_empty()):
		return
	var ships := _game.trade_convoys.candidate_ships(_game)
	var routes := _game.trade_convoys.routes(_game)
	if ships.is_empty() or routes.is_empty() or _game.balance < _game.trade_convoys.MIN_CAPITAL:
		if ships.is_empty():
			_host._ledger_text(self, "需要一艘已配水手的护航船。请先卸下商品，并为新货留出舱位。")
		if routes.is_empty():
			_host._ledger_text(self, "本港没有可经营的贸易航线。")
		if _game.balance < _game.trade_convoys.MIN_CAPITAL:
			_host._ledger_text(self, "至少需要 %d 金币营运金。" % _game.trade_convoys.MIN_CAPITAL)
		return
	_guard=OptionButton.new()
	_ship=OptionButton.new()
	_officer=OptionButton.new()
	_route=OptionButton.new()
	_capital=SpinBox.new()
	_resident=_game.merchant_board.active()
	var home:=_game.current_port_id()
	if _resident:
		var zone:=_game.merchant_board.region(home)
		_host._ledger_text(self,"%s驻队　母港 · %s　领队自动选港、换货和补给。"%[_game.trade_convoys.Office.name_of(zone),_game._snapshot_port_name(home)],17)
		_host._ledger_text(self,"贸易船最多装六成。扣除分成与维护后，按方针分红及留利，最多增购两艘。",15)
	else:
		_host._ledger_text(self,"登记商会后可派驻常设船队。当前可安排自动往返，贸易船最多装六成。")
	var crew:=_row()
	_select(crew,_ship,"贸易船",2.1)
	for ship: Dictionary in ships:
		_add_item(_ship,"%s · %d 人 · 最多 %d 箱"%[ship.name,ship.staff,ship.hold],ship.id)
		if ship.id == draft.get("ship", ""): _ship.select(_ship.item_count - 1)
	_select(crew,_officer,"领队",1.0)
	_select(_row(),_guard,"护航船",1.0)
	var trip:=_row()
	if _resident:
		_select(trip,_route,"范围",2.1)
		_add_item(_route,"限本经营区",false)
		var suez:bool=_game.merchant_board.region(home) in [2,3,10] and (_game.canal_mask()&1)!=0
		_add_item(_route,"可往苏伊士对岸及相邻大区" if suez else "可往相邻大区",true)
		_policy=OptionButton.new()
		_select(_row(),_policy,"方针",1.0)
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
	_capital.custom_minimum_size.y = 38
	_capital.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	trip.add_child(_capital)
	_quote = _host._ledger_text(self, "")
	_appoint = _host._button(self, "航海士任命", _open_appointments)
	_appoint.name = "ConvoyAppointments"
	_dispatch = _host._button(self, "拨款并派遣", _send, true)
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


func _mount_fleet(fleet: Dictionary) -> void:
	var ship_id: String = fleet.ship.id
	var manager := _game.trade_convoys
	var home := _game._snapshot_port_name(fleet.home)
	# 驻队每天开航时才选港，登记时的 target 只是旧航线字段的占位。
	var route := "母港 · " + home if fleet.has("branch") else "%s ⇄ %s" % [home, _game._snapshot_port_name(fleet.target)]
	_host._ledger_text(self, "%s　%s" % [manager.ship_label(_game,fleet.ship), route], 18)
	if fleet.has("branch"):
		var b: Dictionary=fleet.branch
		_host._ledger_text(self,"%s常驻 · 已经营 %d 个外港 · 地区贡献 %d · 留利 %d 金 · 已增购 %d 艘"%[manager.Office.name_of(b.zone),b.ports.size(),b.score,b.reserve,b.extra.size()])
		var skills:=manager.Office.leadership(_game,fleet.officer)
		_host._ledger_text(self,"领队能力　经商 %d　航海 %d　统率 %d"%[skills[0],skills[1],skills[2]])
		if fleet.recall:
			_host._ledger_text(self,"经营方针 · "+manager.Office.POLICIES[b.policy][0])
		else:
			var policy:=OptionButton.new()
			_select(_row(),policy,"方针",1.0)
			_add_policies(policy)
			_restore_selection(policy,b.policy)
			_host._ledger_text(self,manager.Office.POLICIES[b.policy][1],15)
			policy.item_selected.connect(func(_index:int):
				var selected:String=policy.get_selected_metadata()
				_commit(manager.set_office_policy.bind(_game,ship_id,selected),"经营方针已改为%s。"%manager.Office.POLICIES[selected][0]))
		_mount_records(b)
		for hull in b.extra:_host._ledger_text(self,"自购船 · %s　耐久 %d/%d　载货上限 %d 箱"%[hull.ship.name,hull.ship.hull,hull.ship.hull_max,floori(hull.fittings.layout.hold*0.6)])
		if not b.last.is_empty():_host._ledger_text(self,b.last)
	elif not fleet.recall and _game.merchant_board.active():
		_host._button(self,"改由领队驻区经营",_commit.bind(manager.convert.bind(_game,ship_id),"已委任驻区经营。"))
	var officer_name := fleet.officer as String
	for officer: Dictionary in _game.recruit_roster.officers()+_game.merchant_board.officers():
		if officer.id == fleet.officer:
			officer_name = officer.name
			break
	var status := "停泊在" + _game._snapshot_port_name(fleet.port)
	if fleet.state == "sailing":
		status = "前往%s，尚需 %d 日" % [_game._snapshot_port_name(fleet.to), fleet.duration - fleet.elapsed]
	if fleet.recall:
		status += " · 已召回" if fleet.state == "recalled" else " · 召回途中"
	_host._ledger_text(self, "%s · %s\n营运金 %d　可领 %d　累计盈亏 %+d　往返 %d 次\n%s" % [
		officer_name, status, fleet.cash, fleet.payout, fleet.net, fleet.voyages, fleet.event])
	if fleet.has("guard"): _host._ledger_text(self,"随行护航 · "+manager.ship_label(_game,fleet.guard.ship))
	if not fleet.get("hazard",{}).is_empty(): _host._ledger_text(self,"%s · 本程遇袭率 %d%%"%[fleet.hazard.reason,fleet.hazard.chance])
	if not fleet.get("last_loss","").is_empty(): _host._ledger_text(self,"最近损失 · "+fleet.last_loss)
	if fleet.payout > 0:
		_host._button(self, "领取收益", _commit.bind(manager.claim.bind(_game, ship_id), "已结账。"))
	if not fleet.recall:
		_host._button(self, "召回至" + home, _commit.bind(manager.recall.bind(_game, ship_id), "已发出召回令。"))
	elif fleet.state == "recalled" and _game.current_port_id() == fleet.home:
		_host._button(self, "办理船只和航海士归队",
			_commit.bind(manager.recover.bind(_game, ship_id), "船只、航海士和剩余资金已归队。"), true)

func _mount_records(branch:Dictionary)->void:
	var records:=VBoxContainer.new()
	_host._button(self,"查阅年度账簿与航线",func():records.visible=not records.visible)
	add_child(records)
	records.hide()
	if branch.years.is_empty():
		_host._ledger_text(records,"暂无年度结算。")
	else:
		var years:Array=branch.years.keys()
		years.sort_custom(func(a:String,b:String):return int(a)>int(b))
		for year:String in years:
			var annual:Dictionary=branch.years[year]
			_host._ledger_text(records,"%s 年　经营盈亏 %+d 金　购船 %d 金　往返 %d 次"%[year,annual.net,annual.investment,annual.voyages])
	if branch.routes.is_empty():
		_host._ledger_text(records,"暂无完成的往返航线。")
	else:
		for i in range(branch.routes.size()-1,-1,-1):
			var route:Dictionary=branch.routes[i]
			var date:=_game.calendar_date(route.day)
			_host._ledger_text(records,"%d 年 %d 月 %d 日　往返 %s　盈亏 %+d 金"%[date.x,date.y,date.z,_game._snapshot_port_name(route.port),route.net])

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
	control.custom_minimum_size.y=38
	control.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	control.size_flags_stretch_ratio=ratio
	row.add_child(control)


static func _add_item(control: OptionButton, caption: String, id: Variant) -> void:
	control.add_item(caption)
	control.set_item_metadata(control.item_count - 1, id)


func _load_officers(escort := "") -> void:
	_officer.clear()
	var ship_id: String = _ship.get_selected_metadata()
	_guard.clear()
	_add_item(_guard,"单船航行","")
	for guard in _game.trade_convoys.guard_ships(_game,ship_id):
		_add_item(_guard,"%s · %d 人 · 炮 %d · 弹 %d"%[_game.trade_convoys.ship_label(_game,guard),guard.staff,guard.guns,guard.ammo],guard.id)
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
	_host._show_officer_roster(false, _host._open_trade_convoys.bind("", draft))


func _refresh_quote() -> void:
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
		if quote.is_empty():
			_quote.text=description+"\n暂未找到符合方针的航线，领队会留港复查行情。"
		else:
			var via:=Opening.MerchantBoard.Canals.name_at(_game,_game.current_port_id(),quote.port)
			var first:="承运" if quote.plan.get("carriage",false) else "运"
			var back:="眼下没有合算的回货。"
			if int(quote.get("home_estimate",0))>0:
				back="回程拟带%s，约赚 %d 金。"%[_game.MARKET_DATA.data.names[quote.home_good],quote.home_estimate]
			_quote.text=description+"\n"+(via+" · " if not via.is_empty() else "")+"拟往%s，%s %d 箱%s，去程 %d 日，遇袭率 %d%%。"%[_game._snapshot_port_name(quote.port),first,quote.plan.units,_game.MARKET_DATA.data.names[quote.plan.good],quote.days,quote.risk.chance]
			_quote.text+="\n去程扣除往返航费后约赚 %d 金。%s"%[quote.plan.profit,back]
			_quote.text+="\n抵港按当日行情换货。船员分成和维护按舰数与领队统率计提。"
		return
	var plan := _game.trade_convoys.preview(_game, _ship.get_selected_metadata(),
		_route.get_selected_metadata(), int(_capital.value), _officer.get_selected_metadata(), _guard.get_selected_metadata())
	if plan.is_empty():
		_quote.text = "按当前行情预计会在母港待命，直至出现合适的货物。"
	else:
		_quote.text = "当前首程预计购入 %d 箱%s，进货 %d 金，扣除往返航费后预计净赚 %d 金。" % [
			plan.units, _game.MARKET_DATA.data.names[plan.good], plan.cost, plan.profit]


		_quote.text+="\n首程 %d 日 · %s · 遇袭率 %d%%。按实际载荷和慢船估算航期。"%[plan.days,plan.risk.reason,plan.risk.chance]


func _send() -> void:
	if _resident:
		_commit(_game.trade_convoys.station.bind(_game,_ship.get_selected_metadata(),_officer.get_selected_metadata(),int(_capital.value),_guard.get_selected_metadata(),_route.get_selected_metadata(),_policy.get_selected_metadata()),"领队已接手本区经营，可随时查看分红和船队近况。")
		return
	var order := _game.trade_convoys.dispatch.bind(_game, _ship.get_selected_metadata(),
		_officer.get_selected_metadata(), _route.get_selected_metadata(), int(_capital.value), _guard.get_selected_metadata())
	_commit(order, "已拨款并登记，分舰队将按游戏日推进。")


func _commit(action: Callable, success: String) -> void:
	var error: String = action.call()
	if not error.is_empty():
		_quote_error(error)
		return
	_host._trade_convoy_receipt(success)


func _quote_error(error: String) -> void:
	_host._message(error, "warning")
