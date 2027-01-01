extends RefCounted

const Ships=preload("res://merchant_ship_contract.gd")
const Paper=preload("res://interior_ui/scripts/md_parchment.gd")
const Rights=preload("res://merchant_privileges.gd")
const Realm = preload("res://merchant_realm.gd")

# Surface an actionable letter even if a newer headline has displaced it.
# Reading the log must not itself open, announce or settle a letter.
static func letter_hint(game)->String:
	var expected:=""
	var ready:=""
	var sender:=""
	for row in game.merchant_board.Voyage.inbox(game):
		var scene:Dictionary=row.scene
		if row.ready:
			sender=scene.port
			if row.letter:
				var issue:String=game.merchant_board.Voyage.choice_issue(game,row.id,row.lead,true)
				ready="%s回信已到，下次靠港可阅"%sender if game.is_at_sea() else "%s回信已到 · %s"%[sender,scene.title if issue.is_empty() else issue]
			else:
				ready="%s商会等你回话 · %s"%[sender,scene.title]
			break
		if not row.letter:
			expected="请到%s回话 · %s"%[scene.port,scene.title]
		elif expected.is_empty():
			var left:=int(row.due)-int(game._bank_elapsed_days)
			expected="%s回信约 %d 日后到"%[scene.port,left] if left>0 else "%s封港，回信暂缓"%scene.port
	if not game.merchant_board.active():return expected
	var nearest:Dictionary={}
	for order in game.merchant_board.state.world.voyage.orders.values():
		var place:=int(order.port)
		var left:=int(order.end)-int(game._bank_elapsed_days)
		if left<=0:continue
		if not game.is_at_sea() and game.current_port_id()==place and game._can_use_port_services():
			var quote:Dictionary=game.merchant_board.Voyage.order_quote(game,place,order.good,game.merchant_stock(order.good))
			if not quote.is_empty():
				var supply: String="可交%s %d 箱 · 余 %d 日"%[game.merchant_board.Markets.data.names[int(order.good)],int(quote.units),left]
				return supply if ready.is_empty() else "%s有信 · %s"%[sender,supply]
		if nearest.is_empty() or int(order.end)<int(nearest.end):nearest=order
	if not ready.is_empty():return ready
	if not expected.is_empty() or nearest.is_empty():return expected
	return "%s收%s · 余 %d 日"%[game.merchant_board.Map.data[int(nearest.port)].name,game.merchant_board.Markets.data.names[int(nearest.good)],int(nearest.end)-int(game._bank_elapsed_days)]

static func show_voyage_events(view, message := "", from_log := false) -> void:
	var game = view.game
	var board = game.merchant_board
	if not board.active(): return
	if not game.is_at_sea(): board.Voyage.announce_letters(game)
	var body: VBoxContainer = view._open_ledger("海上传闻与行情", "MerchantVoyageEvents",Vector2(684,0))
	body.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	var rows: VBoxContainer = view._book_rows(body,335,game.calendar_text(),48)
	var day: int = game._bank_elapsed_days
	if not message.is_empty(): view._ledger_text(rows,message,18,view.InteriorTheme.COL_CRIMSON)
	board.OldHull.show(view,rows,from_log)
	var pledge:String=board.Voyage.Rare.Witness.bond_text(game)
	if not pledge.is_empty():view._ledger_text(rows,pledge,16,view.InteriorTheme.COL_CRIMSON)
	var pilot:String=board.Voyage.Rare.Passages.summary(game)
	if not pilot.is_empty():view._ledger_text(rows,pilot,16,view.InteriorTheme.COL_CRIMSON)
	for row in board.Voyage.inbox(game):
		if row.id=="E19" and row.letter:
			var task:String=board.Voyage.Rare.Passages.missing(board.state.world.voyage)
			if row.due>day and not task.is_empty():view._ledger_text(rows,task,16)
		var scene: Dictionary = row.scene
		view._ledger_text(rows,"%s · %s　%s"%[scene.port,scene.title,"回信" if row.letter else "来信"],18,view.InteriorTheme.COL_CRIMSON)
		if not row.letter:
			var elapsed:=maxi(0,day-int(row.due))
			view._ledger_text(rows,"已候 %d 日。满三十日后再靠港，商会便自行定夺。"%elapsed,15)
		if row.due > day:
			view._ledger_text(rows,"回信预计 %d 日后送达。"%(row.due-day))
			continue
		if not row.ready or game.is_at_sea():
			var why:="可在靠港后查阅。" if game.is_at_sea() else "寄信港暂不通航。可等复航，或将这封信归档。" if row.letter else "请到%s查阅。"%scene.port
			view._ledger_text(rows,why)
			if not game.is_at_sea() and game._port_interaction_available():
				view._button(rows,"归档，不再等候" if row.letter else "不介入",_voyage_act.bind(view,row.id,2,row.letter,from_log))
			continue
		view._ledger_text(rows,scene.body)
		if row.lead != "":
			var lead: String = board.Voyage.Rare.lead_text(game,row.id,row.lead)
			if row.id in ["E04","E06","E07","E14"]:lead=board.Voyage.Letters.caption(game,row.id,row.lead)
			view._company_text(rows,"关联记录　"+lead,15)
		if not game._port_interaction_available(): continue
		var issue: String = board.Voyage.choice_issue(game,row.id,row.lead,row.letter)
		if not issue.is_empty():
			view._ledger_text(rows,issue,15)
		for i in 2:
			var charge: int = 0 if row.letter else board.Voyage.cost(row.id,i)
			var label: String = scene.options[i].action
			if charge: label += " · 支付 %d 金"%charge
			var button: Button = view._button(rows,label,_voyage_act.bind(view,row.id,i,row.letter,from_log))
			button.name="Mail_%s_%s_%d"%[row.id,"reply" if row.letter else "first",i]
			button.disabled = game.balance < charge or not issue.is_empty()
		view._button(rows,"不介入",_voyage_act.bind(view,row.id,2,row.letter,from_log))
	var calls:Array=board.Voyage.Calls.lines(game)
	var apprentice:String=board.Voyage.Rare.introduction(board)
	if not apprentice.is_empty():calls.append(apprentice)
	if not calls.is_empty():
		view._book_heading(rows,"故人之约")
		for line in calls:view._ledger_text(rows,line)
	var prices:=false
	for key in game.market_rates.bulletins:
		var bulletin: Dictionary = game.market_rates.bulletins[key]
		if int(bulletin.end) <= day: continue
		var port: int = key.get_slice("/",0).to_int()
		var good: int = key.get_slice("/",1).to_int()
		if not prices:view._book_heading(rows,"各港行情")
		prices=true
		view._book_columns(rows,[board.Map.data[port].name,board.Markets.data.names[good],"%s %d 个百分点"%["上涨" if bulletin.shift>0 else "下跌",absi(int(bulletin.shift))],"余 %d 日"%(int(bulletin.end)-day)],[1.18,1.15,1.5,0.8],false,"",[3])
		view._ledger_text(rows,bulletin.title,15,view.BOOK_SEPIA)
	var has_orders:=false
	for order in board.state.world.voyage.orders.values():
		if order.end <= day: continue
		var good := int(order.good)
		var port := int(order.port)
		if not has_orders:view._book_heading(rows,"各港收购")
		has_orders=true
		view._ledger_text(rows,"%s · %s　还收 %d 箱%s　每箱 %d 金　余 %d 日"%[board.Map.data[port].name,
			order.title,int(order.left),board.Markets.data.names[good],int(order.price),int(order.end)-day],16)
		if not game.is_at_sea() and game.current_port_id() == port and game._can_use_port_services():
			var quote: Dictionary = board.Voyage.order_quote(game,port,good,game.merchant_stock(good))
			if not quote.is_empty():
				view._button(rows,"交割 %d 箱 · %d 金"%[quote.units,quote.gold],_voyage_order.bind(view,port,good,from_log))
	if not rows.get_child_count():view._ledger_text(rows,"暂无待办来信或新行情。",16,view.BOOK_SEPIA)
	var archive: Array = board.state.world.voyage.archive
	if not archive.is_empty():
		view._book_heading(rows,"往来记录")
		for item in archive:
			view._ledger_text(rows,item.title,16,view.BOOK_SEPIA)
			view._ledger_text(rows,item.text,16)
	view._ledger_back(body,view._open_voyage_log.bind(view._last_log_section) if from_log else view._open_company.bind("news"))

static func _voyage_order(view,port:int,good:int,from_log:bool) -> void:
	var result: String = view.game.merchant_board.Voyage.deliver_order(view.game,port,good)
	if not result.is_empty(): view._save_receipt("",false)
	show_voyage_events(view,result if not result.is_empty() else "货单或船货已变化。",from_log)

static func _voyage_act(view,id:String,choice:int,letter:bool,from_log:bool) -> void:
	var result: String = view.game.merchant_board.Voyage.choose(view.game,id,choice,letter)
	if not result.is_empty(): view._save_receipt("",false)
	show_voyage_events(view,result if not result.is_empty() else "当前无法办理。",from_log)

static func commission_parties(game, terms: Dictionary) -> String:
	var enemy: String = Realm.Court.COUNTRY_NAMES[int(terms.enemy)]
	var sponsor: String = game.merchant_board.label("self")
	if terms.has("issuer"):
		sponsor = Realm.Court.COUNTRY_NAMES[int(terms.issuer)] + "商会"
	return "委托方 · %s　　交战目标 · %s" % [sponsor, enemy]


static func show_commissions(view, message := "", selected := "") -> void:
	var game = view.game
	var realm: Realm = game.merchant_realm
	var body: VBoxContainer = view._open_ledger("商会联合委托", "MerchantRealmCommissions", Vector2(704,0))
	body.get_parent().add_theme_stylebox_override("panel",preload("res://interior_ui/scripts/md_parchment.gd").paper())
	var port: int = game.current_port_id()
	var counter: bool = game._can_use_merchant_counter(6)
	var active: Dictionary = realm.state.contract
	var offers := realm.visible_offers(game) if active.is_empty() else {}
	if not offers.is_empty():
		if not offers.has(selected):
			selected = offers.keys()[0]
			if counter:
				for id: String in offers:
					if realm.can_accept(game, id):
						selected = id
						break
		var tabs := HFlowContainer.new()
		tabs.name = "ReadingTabs"
		tabs.set_meta("page", offers.keys().find(selected))
		body.add_child(tabs)
		for id: String in offers:
			var offer: Dictionary = offers[id]
			var nation: String = Realm.Court.COUNTRY_NAMES[int(offer.enemy)]
			var caption := nation + ("战区" if offer.has("issuer") else "争端")
			var tab: Button = view._menu_button(tabs, caption, show_commissions.bind(view, "", id), 33, id == selected)
			tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tab.tooltip_text = offer.name
	var rows:VBoxContainer=view._book_rows(body,342 if not active.is_empty() else 297,"%s　%s"%[game._snapshot_port_name(port),game.calendar_text()],48)
	rows.add_theme_constant_override("separation",6)
	if not message.is_empty():view._ledger_text(rows,message,16,view.InteriorTheme.COL_CRIMSON)
	var licensed:bool=game.has_privateer_permit(game.fleet_flag())
	if active.is_empty() and offers.is_empty():
		var empty:Label=view._ledger_text(rows,"已知地区暂无联合委托。",16,view.BOOK_SEPIA)
		view._book_tip(empty,"海图开拓后可在此查阅当地委托。")
		if not realm.state.last.is_empty() and realm.state.last!=message:view._book_line(rows,"上次委托",realm.state.last)
	elif active.is_empty():
		if offers.has(selected):
			var offer:Dictionary=offers[selected]
			var days:=maxi(0,int(realm.state.cooldown.get(str(offer.enemy),0))-int(game._bank_elapsed_days))
			view._book_heading(rows,offer.name,"停火余 %d 天"%days if days else "约期 %d 天"%Realm.TERM)
			view._book_line(rows,"委托方",commission_parties(game,offer).trim_prefix("委托方 · "))
			var place:=Realm.port_name(offer.ports[0])+"公会"
			if offer.has("issuer"):
				place+="（首都）或"+Realm.port_name(offer.ports[1])+"公会（接应港）"
				view._company_text(rows,realm.sponsors_seen(game,offer.issuer)+"联合征援",16)
			view._book_line(rows,"签约地",place)
			view._book_line(rows,"民间援助","承接差遣，维持正常通航。")
			var nation:String=Realm.Court.COUNTRY_NAMES[int(offer.enemy)]
			var can_fight:=int(game.country_id)!=int(offer.enemy) and int(game.realm_port_nation(port))!=int(offer.enemy)
			if can_fight:
				view._book_line(rows,"正式参战","截断%s商运或击退其%s。敌港将封锁。"%[nation,_opponent(offer)])
			else:
				view._book_line(rows,"正式参战","本国或所在港口属于对方，不能在此参战。")
			if counter and realm.can_accept(game,selected):
				var choices:=HBoxContainer.new()
				rows.add_child(choices)
				view._menu_button(choices,"接受民间援助委托",_act.bind(view,"aid",selected),35).size_flags_horizontal=Control.SIZE_EXPAND_FILL
				if can_fight:
					view._menu_button(choices,"参战对抗%s · 预览影响"%nation,_preview.bind(view,selected),35,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		else:view._ledger_text(rows,"目前没有新的联合委托。",16)
		var permit=view._book_line(rows,"私掠证","本国私掠证已生效。" if licensed else "当前旗帜无有效证件。")
		view._book_tip(permit,"正式参战后可截断指定敌国商运。\n两国友好度低于 10 开战，回升至 50 或一方控制全区可争港口后议和。\n两国停战时联署结束，地方争端单独计算。")
		if not realm.state.last.is_empty() and realm.state.last!=message:view._book_line(rows,"上次委托",realm.state.last)
	else:
		var terms:Dictionary=realm.terms(active.id)
		view._book_heading(rows,terms.name,"%s　余 %d 天"%["正式参战" if active.mode=="war" else "民间援助",int(active.deadline)-int(game._bank_elapsed_days)])
		view._book_line(rows,"委托方",commission_parties(game,terms).trim_prefix("委托方 · "))
		current_assignment(view,rows,active)
		if realm.has_peace() and counter and port==int(terms.ports[0]):
			if not realm.state.discount:view._button(rows,"签署和约 · 减免一次异地订造代办费",_act.bind(view,"peace","discount"),true)
			view._button(rows,"签署和约 · 领取 %d 金补偿"%(3000 if active.mode=="war" else 1200),_act.bind(view,"peace","funds"))
		if active.task!="":
			var dest:=int(realm.task_ports(active.id,active.task)[1])
			if counter and port==dest:view._button(rows,"交割差遣",_act.bind(view,"deliver"))
			if counter:view._menu_button(rows,"退回差遣",_act.bind(view,"cancel_task"),32)
		else:
			view._book_heading(rows,"差遣","在始发港公会领取")
			for kind:String in Realm.TASKS:
				if kind in ["battle","shipping"]:continue
				var ports:=realm.task_ports(active.id,kind)
				var count:=int(active.counts.get(kind,0))
				var award:=realm.reward_preview(kind)
				var benefit:="战果 +%d　互信 +%d"%[award.x,award.y] if count<2 else "已办完"
				var line:=view._book_columns(rows,[Realm.TASKS[kind].name,Realm.port_name(ports[0])+" → "+Realm.port_name(ports[1]),benefit],[1.22,1.14,1.05]) as HBoxContainer
				if counter and port==int(ports[0]) and count<2:
					var take:Button=view._menu_button(line,"领取",_act.bind(view,"task",kind),30,true)
					take.custom_minimum_size.x=68
					take.accessibility_name="领取%s差遣"%Realm.TASKS[kind].name
				else:view._label(line,"",16).custom_minimum_size.x=68
		view._book_heading(rows,"约定")
		if terms.has("issuer"):
			view._company_text(rows,realm.sponsors_seen(game,terms.issuer)+"联署　接应港　"+Realm.port_name(active.station),16)
			view._book_tip(rows.get_child(-1),"接应港失守时差遣自动改道，两国停战时联署结束。")
		if active.mode=="war":
			var nation:String=Realm.Court.COUNTRY_NAMES[int(terms.enemy)]
			view._book_line(rows,"海上目标","%s旗商船或%s，各计两次。战舰须来自不同舰队。"%[nation,_opponent(terms)])
			view._book_line(rows,"港口封锁","%s港口封锁中。下次截断商运计 %d 点战果。"%[nation,realm.shipping_points()])
		view._book_line(rows,"议和","战果 70、互信 30 且办妥两类差遣。" + ("参战时战果达 100 也可议和。" if active.mode=="war" else ""))
		if counter:view._menu_button(rows,"退出委托 · 停火并放弃特许",_act.bind(view,"withdraw"),34)
	view._ledger_back(body,view._open_company.bind("news"))


static func _opponent(terms:Dictionary) -> String:
	return "武装商团护航舰" if int(terms.enemy)>=Realm.Court.MING else "海军巡航舰"


static func current_assignment(view,rows:Control,active:Dictionary) -> void:
	var realm:Realm=view.game.merchant_realm
	if realm.has_peace():
		view._book_line(rows,"议和","可到%s公会签署和约。"%Realm.port_name(realm.terms(active.id).ports[0]),view.InteriorTheme.COL_CRIMSON)
	if active.task!="":
		var dest:=int(realm.task_ports(active.id,active.task)[1])
		view._book_line(rows,"当前差遣","%s → %s公会%s"%[Realm.TASKS[active.task].name,Realm.port_name(dest),"　旗舰需带 8 桶粮食" if active.task=="escort" else ""])
	view._book_line(rows,"进展","战果 %d　互信 %d　已办 %d 类"%[active.progress,active.trust,active.counts.size()])


static func _preview(view, id: String) -> void:
	var terms:Dictionary=view.game.merchant_realm.visible_offers(view.game).get(id,{})
	if terms.is_empty():
		show_commissions(view,"这份委托已经撤回。")
		return
	var nation: String = Realm.Court.COUNTRY_NAMES[int(terms.enemy)]
	var body: VBoxContainer = view._open_ledger(terms.name, "MerchantRealmWarPreview")
	view._ledger_text(body, commission_parties(view.game, terms), 18, view.InteriorTheme.COL_CRIMSON)
	var threat := "敌方商团增派武装护航舰" if int(terms.enemy) >= Realm.Court.MING else "敌军巡航舰会拦截"
	view._ledger_text(body,"参战后 %s 与你的舰队临时敌对，%s，敌港停办进港和异地订造。期限 %d 天，可选择退出或达成和约。" % [nation,threat,Realm.TERM])
	if terms.has("issuer"):view._ledger_text(body,"两国提前停战，联署也会结束。主动退出只解除本会敌对，国家战争继续。")
	var licensed: bool = view.game.has_privateer_permit(view.game.fleet_flag())
	view._ledger_text(body,"截断商运前两次分别计 10、5 点战果。"+("持证袭击扣对方好感 10，获胜后本国好感加 5，海盗声望额外增加一半。" if licensed else "无证也可凭委托截断商运，不享有持证奖励。"))
	view._button(body, "确认参战 · 对抗%s" % nation, _act.bind(view, "war", id), true)
	view._ledger_back(body, show_commissions.bind(view, "", id))

static func _act(view, key: String, arg := "") -> void:
	var receipt: String = view.game.merchant_realm.action(view.game,key,arg)
	if not receipt.is_empty(): view._save_receipt("",false)
	show_commissions(view, receipt if not receipt.is_empty() else "无法办理，请核对公会、条件与舰队货物。", arg)

static func _agent(game,id:String) -> String:
	return "本商会分号" if id=="self" else game.merchant_board.label(id)+"商会"

static func voyage_status(view,rows) -> void:
	var game=view.game
	var r=game.merchant_realm
	if r.state.charter<0:return
	var home:=Realm.port_name(r.state.charter)
	view._ledger_text(rows,"自治港区 · %s　%s"%[home,Rights.status(game)],15).name="VoyageCharter"
	if r.state.remittance>0:view._ledger_text(rows,"公会暂存 %d 金，可到公会货单页领取。"%r.state.remittance)
	var order:Dictionary=r.state.order
	if order.is_empty():return
	var port:=Realm.port_name(Ships.destination(r))
	var status:="预计 %d 天后交付"%order.days_left
	if order.days_left==0:status="请到%s船厂验收"%port
	elif order.get("stored",false):status="原厂封存，须申请复工"
	elif Ships.blockade(game)>=0:
		status="%s封锁，暂停交付"%Realm.port_name(Ships.blockade(game))
		status+="。可到开放的船厂询问" if game.realm_port_blocked(r.state.charter) else "。可回%s船厂询问"%home
	view._ledger_text(rows,"异地订造 · 第 %d 号　%s → %s　%s"%[r.state.serial,Realm.port_name(order.source),port,status],16).name="VoyageCharterOrder"

static func _collect(view) -> void:
	if view.game.merchant_realm.collect_remittance(view.game)>0:view._save_receipt("",false)
	view._open_company()

static func charter_line(view,rows) -> void:
	var game=view.game
	var r=game.merchant_realm
	if r.state.charter<0:return
	view._ledger_text(rows,"自治港区 · "+Realm.port_name(r.state.charter)+"　"+Rights.status(game))
	if r.state.remittance>0:
		var btn=view._button(rows,"领取公会暂存款 · %d 金"%r.state.remittance,_collect.bind(view))
		btn.disabled=game.balance>=game.BANK_CASH_CAP

static func freight_line(view,rows,j:Dictionary) -> void:
	var game=view.game
	var b=game.merchant_board
	if j.has("carrier"):
		var c:Dictionary=j.carrier
		var sales:=int(j.qty-j.sold)*int(c.price)
		var receipt:=sales+int(c.freight)-Rights.charge(sales,c.freight)
		var timing:="封锁中，交期顺延" if game.realm_port_blocked(j.to) else "还需 %d 天"%[c.due-b.state.day]
		view._company_text(rows,"%s代运　%s　交割实收 %d 金"%[_agent(game,c.firm),timing,receipt],16,view.InteriorTheme.COL_CRIMSON,c.firm)
		return
	if Rights.wait_days(game)!=0:return
	var q:=Rights.quote_job(game,j)
	if not q.is_empty():
		var btn=view._button(rows,"跨港交割 · 查看代运报价",_preview_job.bind(view,j.id))
		btn.name="CharterFreightQuote"
	else:
		var reason:="仅限同区公会，需本地分号、地区首席或合作商会，航期须在限期内。"
		if j.paired:reason="联运双单须由本队交割。"
		elif j.bought<j.qty or game.merchant_stock(j.good)<j.qty-j.sold:reason="在起港购齐货物并装船后可办理代运。"
		elif game.current_port_id()==j.to:reason="已到目的港，请在交易所卖出。"
		elif game.realm_port_blocked(j.to):reason="目的港封锁，暂不能办理代运。"
		view._ledger_text(rows,reason)

static func _preview_job(view,id:String) -> void:
	var game=view.game
	var b=game.merchant_board
	for j in b.state.jobs:
		if j.id!=id:continue
		var q:=Rights.quote_job(game,j)
		if q.is_empty():break
		var body=view._open_ledger("自治港区 · 跨港交割","CharterFreightPreview")
		view._company_text(body,"%s承运　%s → %s　航期 %d 天"%[_agent(game,q.firm),Realm.port_name(q.from),Realm.port_name(j.to),q.days],17,view.InteriorTheme.COL_INK,q.firm)
		view._company_text(body,"委托方　%s商会　%s"%[b.label(j.firm),"合作" if j.partner else "独营"],16,view.InteriorTheme.COL_INK,j.firm)
		view._ledger_text(body,"本次移交 %s %d 箱　每箱 %d 金"%[b.Markets.data.names[j.good],q.units,q.price],17)
		view._ledger_text(body,"货款 %d 金　净运费 %d 金　代运费 %d 金"%[q.units*q.price,q.freight,q.fee],16)
		view._ledger_text(body,"到港实收 %d 金，封锁时顺延。"%q.net,18,view.InteriorTheme.COL_CRIMSON)
		view._ledger_text(body,"销售额记入原商会。合作单保留引荐，独营单不记航线。\n移交后不能撤回，将用掉本季特许。")
		view._button(body,"确认移交货物",_consign.bind(view,id,q),true).name="CharterFreightConfirm"
		view._ledger_back(body,view._open_company.bind("orders"))
		return
	view._open_company()

static func _consign(view,id:String,q:Dictionary) -> void:
	if Rights.consign(view.game,id,q):view._save_receipt("",false)
	else:view._message("货单、库存或报价已变化，请重新核对。","warning")
	view._open_company()

static func _transfer(view,serial:int,quote:Dictionary) -> void:
	var result:=Rights.transfer_ship(view.game,serial,quote)
	if not result.is_empty():view._save_receipt("",false)
	show_yard(view,result if not result.is_empty() else "转厂条件已变化，请核对资金和航路。")

static func show_yard(view, message := "", source := -1, model := "", material := "teak", by_time:=false) -> void:
	var game = view.game
	var realm: Realm = game.merchant_realm
	var body: VBoxContainer = view._open_ledger("自治港区 · 异地船务", "MerchantRealmYard")
	body.get_parent().add_theme_stylebox_override("panel",Paper.paper())
	var rows: VBoxContainer = view._ledger_rows(body, 228 if realm.reserved() else 245)
	var port: int = game.current_port_id()
	if not message.is_empty(): view._ledger_text(rows,message)
	if realm.reserved():view._ledger_text(rows,Rights.status(game))
	if int(realm.state.charter) < 0:
		view._ledger_text(rows,"在本地船厂签港区特许，需已登记商会、300 贸易声望和 %d 金。签约后可从亲访船厂订造，交付到这里。" % Realm.CHARTER_PRICE)
		if realm.can_charter(game): view._button(rows,"签约 · %d 金" % Realm.CHARTER_PRICE,_yard_act.bind(view,"charter"),true)
	elif int(realm.state.charter) != port and not (realm.reserved() and (Ships.at_counter(game) or port==Ships.destination(realm))):
		view._ledger_text(rows,"自治港区设在%s。这里的船型可在返抵自治港后询价。" % Realm.port_name(int(realm.state.charter)))
	elif realm.reserved():
		_existing_order(view,rows)
	else:
		if realm.state.discount: view._ledger_text(rows,"下笔订单免代办费。")
		var sources := OptionButton.new()
		sources.name="ShipSources"
		sources.tooltip_text="报价含原厂船价、8%% 代办费和每天 %d 金的送船费。\n航路取自本队实际靠港记录。"%Realm.SHIPPING_RATE
		rows.add_child(sources)
		sources.add_item("选择亲访过的船厂")
		var keys: Array = realm.state.yards.keys()
		keys.sort_custom(func(a,b):return int(a)<int(b))
		for key: String in keys:
			var id := key.to_int()
			if id == port: continue
			sources.add_item(Realm.port_name(id))
			sources.set_item_metadata(sources.item_count-1,id)
			if source == id: sources.select(sources.item_count-1)
		sources.item_selected.connect(func(index: int): show_yard(view,"",sources.get_item_metadata(index) if index > 0 else -1,"","teak",by_time))
		if sources.item_count==1:view._ledger_text(rows,"先到外港的船厂打听船价。")
		if source >= 0:
			var industry: int = int(game.economy.port_state(source).get("industry",0))
			var reason:=""
			if game.realm_port_blocked(source):reason="船厂所在港已封锁，暂不接单。"
			elif not game._fleet_yard.contract(str(source)).is_empty():reason="船台已有在建船单。"
			elif realm._route_days(game,source,port)<1:reason="至此没有通航记录，请亲自走一趟或等沿途解封。"
			if not reason.is_empty():
				view._ledger_text(rows,reason)
			else:
				var pick:=HBoxContainer.new()
				rows.add_child(pick)
				var woods:=OptionButton.new()
				pick.add_child(woods)
				for wood: String in Realm.Yard.campaign_materials(industry):
					woods.add_item(Realm.Yard.CAMPAIGN_MATERIALS[wood])
					woods.set_item_metadata(woods.item_count-1,wood)
					if wood == material: woods.select(woods.item_count-1)
				woods.item_selected.connect(func(index: int): show_yard(view,"",source,model,str(woods.get_item_metadata(index)),by_time))
				var sorting:=OptionButton.new()
				sorting.name="YardSort"
				pick.add_child(sorting)
				sorting.add_item("总价低者在前")
				sorting.add_item("交期短者在前")
				sorting.select(int(by_time))
				sorting.item_selected.connect(func(i:int):show_yard(view,"",source,model,material,i==1))
				view._ledger_text(pick,"　工业 %d"%industry)
				var offers:=[]
				for id: String in game._local_plans(source,industry):
					var q:=realm.order_quote(game,source,id,material)
					if not q.is_empty():offers.append({"id":id,"title":q.name,"total":q.total,"due":int(q.days)+int(q.transit)})
				offers.sort_custom(func(a,b):
					if by_time and a.due!=b.due:return a.due<b.due
					return a.total<b.total if a.total!=b.total else a.id<b.id)
				var models:=OptionButton.new()
				models.name="YardModels"
				rows.add_child(models)
				models.add_item("选择船型")
				for offer in offers:
					models.add_item("%s　%d 金　%d 天"%[offer.title,offer.total,offer.due])
					models.set_item_metadata(models.item_count-1,offer.id)
					if model==offer.id:models.select(models.item_count-1)
				models.item_selected.connect(func(i:int):show_yard(view,"",source,str(models.get_item_metadata(i)) if i>0 else "",material,by_time))
				if offers.is_empty():view._ledger_text(rows,"本厂没有符合条件的船型。限定船仍须亲赴原厂订造。")
				if models.selected>0:
					var quote:=realm.order_quote(game,source,model,material)
					var due:=int(quote.total)
					var shipping:=int(quote.transit)*Realm.SHIPPING_RATE
					var shortfall:=maxi(0,due-game.balance-maxi(0,game.bank_account))
					view._ledger_text(rows,"船价 %d 金　代办费 %d 金　运费 %d 金\n工期 %d 天　配送 %d 天　合计 %d 金"%[quote.price,due-int(quote.price)-shipping,shipping,quote.days,quote.transit,due],16)
					if not game.realm_ship_room():view._ledger_text(rows,"舰队没有空船位。")
					elif shortfall>0:view._ledger_text(rows,"合计存款与现钱，还差 %d 金。"%shortfall)
					else:view._button(rows,"确认托管并订造",_buy_ship.bind(view,model,source,material,quote),true).name="PlaceShipOrder"
	view._ledger_back(body)

static func _buy_ship(view,model:String,source:int,material:String,expected:Dictionary) -> void:
	if view.game.merchant_realm.order_quote(view.game,source,model,material)!=expected:
		show_yard(view,"船价或交期有变，烦请再看一遍。",source,model,material)
		return
	_yard_act(view,"order",model,source,material)

static func _yard_act(view, key: String, model := "", source := -1, material := "teak") -> void:
	var receipt: String = view.game.merchant_realm.action(view.game,key,model,source,material)
	if not receipt.is_empty(): view._save_receipt("",false)
	show_yard(view,receipt if not receipt.is_empty() else "无法办理，请核对船厂、资金和船位。",source,model,material)

static func _check_cancel(view,bill:Dictionary) -> void:
	var body:=view._open_ledger("第 %d 号船单 · 退契清账"%bill.serial,"CheckShipRefund",Vector2(500,0)) as VBoxContainer
	body.get_parent().add_theme_stylebox_override("panel",Paper.paper())
	var rows:=view._ledger_rows(body,148) as VBoxContainer
	view._ledger_text(rows,"%s船厂　已造 %d / %d 天　托管 %d 金"%[Realm.port_name(bill.from),bill.finished,bill.days,bill.paid],17)
	view._ledger_text(rows,"退还船价 %d 金　送船费 %d 金　代办费 %d 金"%[bill.hull,bill.shipping,bill.service])
	view._ledger_text(rows,"工料及代办费 %d 金　实退 %d 金"%[bill.retained,bill.total],18,view.InteriorTheme.COL_CRIMSON)
	view._ledger_text(rows,"存回银行 %d 金　现付 %d 金　公会暂存 %d 金"%[bill.bank,bill.cash,bill.pending])
	if bill.waiver:view._ledger_text(rows,"代办费减免可留到下笔船单。")
	if bill.can_settle:
		view._button(body,"撤单并收回船款",_cancel_order.bind(view,bill)).name="ConfirmShipRefund"
	else:
		view._ledger_text(rows,"暂存款已满，先到公会领款。船单仍在。")
	view._ledger_back(body,show_yard.bind(view))

static func _cancel_order(view,bill:Dictionary) -> void:
	var message:=Realm.ShipContract.cancel(view.game,bill)
	if not message.is_empty():view._save_receipt("",false)
	show_yard(view,message if not message.is_empty() else "船单或款项有变，请重新核账。")

static func _existing_order(view,rows) -> void:
	var game=view.game
	var r=game.merchant_realm
	var o:Dictionary=r.state.order
	var spec:=Realm.Yard.ordered_ship(o)
	var target:=Ships.destination(r)
	var serial:=int(r.state.serial)
	var paused:=Ships.blockade(game)
	var building:bool=o.days_left>o.transit
	var port:=Realm.port_name(target)
	view._ledger_text(rows,"第 %d 号　%s　%s → %s　已付 %d 金"%[serial,spec.name,Realm.port_name(o.source),port,o.paid],17)
	if o.days_left==0:
		if game.current_port_id()==target and r._yard_available(game,target):
			view._button(rows,"验收并加入舰队",_yard_act.bind(view,"collect"),true)
		else:view._ledger_text(rows,"船已到港，须到%s船厂验收。"%port)
		return
	var info:="余工 %d 天，送船 %d 天。"%[int(o.days_left)-int(o.transit),o.transit] if building else "船已启运，距交付还有 %d 天，不能撤单。"%o.days_left
	if paused>=0:
		info+="原厂封港，工期顺延。" if building and paused==o.source else "%s封锁，停在%s。"%[Realm.port_name(paused),Realm.port_name(Ships.station(r))]
	if o.get("stored",false):info="船料封存，尚余 %d 天工期。"%[int(o.days_left)-int(o.transit)]
	view._ledger_text(rows,info)
	if not Ships.at_counter(game):return
	if building and (paused>=0 or o.get("stored",false)):
		var stored:bool=o.get("stored",false)
		view._button(rows,"申请复工" if stored else "原厂封存 · 解封后也须手动复工",_storage.bind(view,serial,not stored)).name="StoreShip"
	if paused>=0 and not o.get("stored",false):
		if game.realm_port_blocked(Ships.station(r)):
			if building and Rights.wait_days(game)==0 and not o.has("pickup"):
				view._button(rows,"联合保船契 · 查询转厂",_alternates.bind(view,true)).name="OpenCharterTransfer"
			else:view._ledger_text(rows,"所在港口封锁，暂不能改送。解封后按原契续行。")
		else:
			view._button(rows,"查看可改送的中立港",_alternates.bind(view,false)).name="NeutralPorts"
	if building:
		var bill:=Ships.cancellation(game)
		if not bill.is_empty():
			view._button(rows,"查看撤单账目",_check_cancel.bind(view,bill)).name="ReviewShipRefund"
		else:view._ledger_text(rows,"旧船契未分列工期与各项支出，不能核退。原契照常有效。")

static func _storage(view,serial:int,hold:bool) -> void:
	var message:=Ships.store(view.game,serial,hold)
	if not message.is_empty():view._save_receipt("",false)
	show_yard(view,message if not message.is_empty() else "船单已变，请重查。")

static func _alternates(view,transfer:bool,index:=0) -> void:
	var game=view.game
	var r=game.merchant_realm
	var body:VBoxContainer=view._open_ledger("联合保船契 · 转厂" if transfer else "改送中立港","AlternateYard")
	body.get_parent().add_theme_stylebox_override("panel",Paper.paper())
	var rows:VBoxContainer=view._ledger_rows(body,152)
	var choices:=Rights.yards(game) if transfer else Ships.neutral_ports(game)
	if choices.is_empty() or index<0 or index>=choices.size():
		view._ledger_text(rows,"没找到亲访过、能造同型船且有空位的合作船厂。" if transfer else "没有可接船的中立港。须亲访当地船厂，并有实际走过的通航路线。")
	else:
		var picker:=OptionButton.new()
		picker.name="SelectAlternateYard"
		rows.add_child(picker)
		for c in choices:
			picker.add_item("%s船厂　送船 %d 天　补 %d 金"%[Realm.port_name(c.port),c.transit if transfer else c.days,c.charge if transfer else c.extra])
		picker.select(index)
		picker.item_selected.connect(func(i:int):_alternates(view,transfer,i))
		var q:Dictionary=choices[index]
		var cost:=int(q.charge if transfer else q.extra)
		var money:int=game.balance+maxi(0,game.bank_account)
		if transfer:
			var gain:="按约可省 %d 天"%q.saved if q.saved>=0 else "比等到解封多 %d 天"%-q.saved
			view._company_text(rows,"%s接办。余工 %d 天，%s。"%[_agent(game,q.firm),q.work,gain],16,view.InteriorTheme.COL_INK,q.firm)
			view._ledger_text(rows,"原料与已完工期随船单转交，花去本季一次特许。")
		else:
			view._ledger_text(rows,"由%s改送，余工 %d 天。短程不退原运费，请到%s验收。"%[Realm.port_name(q.origin),q.work,Realm.port_name(q.port)],16)
		var action:=_transfer.bind(view,int(r.state.serial),q) if transfer else _redirect.bind(view,q)
		var button=view._button(rows,("确认转厂" if transfer else "确认改送")+" · 补付 %d 金%s"%[cost,"（资金不足）" if money<cost else ""],action)
		button.name=("CharterTransfer" if transfer else "RedirectShip")+str(q.port)
		button.disabled=money<cost
	view._ledger_back(body,show_yard.bind(view))

static func _redirect(view,quote:Dictionary) -> void:
	var message:=Ships.redirect(view.game,quote)
	if not message.is_empty():view._save_receipt("",false)
	show_yard(view,message if not message.is_empty() else "航路或款项有变，请重新核账。")
