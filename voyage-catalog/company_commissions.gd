extends RefCounted

# All steps are explicit guild handovers. No extra cargo is spawned and
# original guild/crown freight cannot be submitted a second time.
const Registry=preload("res://overseas_registry.gd")
const Ships=preload("res://regional_ships.gd")
# Port, purpose, optional consideration, amount. Positive integers are goods.
const RUNS={
	"pt_1":[[57,"领马德拉西岸测深册"],[58,"补记圣克鲁斯潮差"],[0,"向制图师交回双港水文图"]],
	"pt_2":[[7,"领粮栈仓单"],[57,"卸下谷物赈济码头工",13,12],[0,"支付栈桥木工工钱","cash",650]],
	"pt_3":[[26,"与商队领船会合"],[58,"分给掉队船只口粮","food",3],[0,"交回两家商会的联运单"]],
	"es_1":[[1,"领取远洋汇票"],[44,"支付兑票保证金","cash",800],[1,"送还哈瓦那的回执"]],
	"es_2":[[6,"收取急件"],[12,"请岛上驿站加盖邮戳"],[3,"将封好的商函交给代理人"]],
	"es_3":[[44,"领取群岛补给清单"],[50,"送交饮水","water",4],[48,"向小岛驿站卸粮","food",4],[1,"带回两岛的签收簿"]],
	"ot_1":[[18,"接收地峡转运清册"],[75,"取得东岸货栈的印鉴"],[2,"核对两岸提单"]],
	"ot_2":[[72,"领取缺水船的泊位记录"],[74,"救济滞港商船","water",5],[18,"向另一艘商船补水","water",5]],
	"en_1":[[141,"领取北航线灯标图"],[30,"核对潮位"],[31,"核对外港灯塔"],[29,"递交修订后的灯标图"]],
	"en_2":[[31,"向渔民打听失联船只"],[141,"领取漂回岸上的船钟"],[30,"把船钟交还船主家属"]],
	"it_1":[[9,"领取比萨合股账册"],[13,"结清威尼斯垫款","cash",500],[8,"向热那亚股东支付尾款","cash",500]],
	"it_2":[[14,"领取引航员的水道手稿"],[11,"核对外港暗礁"],[16,"提交海湾引航记录"],[13,"带回三港航路图"]],
	"nl_1":[[32,"接收联合货栈的调拨单"],[35,"向汉堡货栈转交粗呢",58,6],[33,"交回仓栈钥匙"]],
	"nl_2":[[33,"领取修船厂派工单"],[29,"支援搁浅商船","materials",3],[32,"为返航船补齐修船料","materials",3]],
	"ming_1":[[143,"收取外商货契"],[95,"验看转口货样",60,5],[94,"请泉州船行核印"]],
	"ming_2":[[130,"向福州木行领取运材单"],[136,"交付第一批闽杉",46,6],[137,"交付第二批闽杉",46,6],[94,"交付余下闽杉",46,6]],
	"ming_3":[[137,"领取苏州织坊的出货单"],[135,"交付第一批苏州丝织品",54,5],[140,"交付第二批苏州丝织品",54,5],[137,"送回外港收据"]],
	"jp_1":[[131,"领取两地互市凭据"],[135,"交付博多纹织",48,5],[98,"带回宁波木版书",52,5]],
	"jp_2":[[138,"领取岛间航路草图"],[131,"出资修复博多岸灯","cash",450],[98,"为堺港灯塔添购灯油","cash",450]],
	"jp_3":[[140,"接回滞留的归乡船员"],[138,"为归乡船员补足口粮","food",4],[99,"把幸存者送回长崎"]]
}
const SUPPLY={"food":"粮食","water":"饮水","materials":"修船料"}

static func text(step:Array) -> String:
	var port:String=Registry.ports.data[step[0]].name
	var line:=port+" · "+str(step[1])
	if step.size()==2:return line
	var kind=step[2]
	if kind is int:
		var row:Dictionary=Registry.EXTRA.data.goods[kind-46] if kind>=46 else {}
		var source:String=Registry.ports.data[row.origin].name if not row.is_empty() else "马赛"
		return line+"（%s购入%s %d 箱）"%[source,Registry.markets.data.names[kind],step[3]]
	if kind is String and kind=="cash":return line+"（%d 金）"%step[3]
	return line+"（%s %d 桶）"%[SUPPLY[kind],step[3]]

static func settle(game,step:Array) -> bool:
	if game.current_port_id()!=step[0]:return false
	if step.size()==2:return true
	var kind=step[2]
	var count:int=step[3]
	if kind is String and kind=="cash":
		if game.balance<count:return false
		game.balance-=count
		return true
	if kind is int:return game.take_goods(kind,count)
	var needed:int=count*game.SUPPLY_SCALE
	if game.fleet_supply(kind)<needed:return false
	for index in game.cargo_ships():
		var stock:int=game.ship_supply(index,kind)
		var amount:=mini(stock,needed)
		game._set_ship_supply(index,kind,stock-amount)
		needed-=amount
		if needed==0:break
	return true

static func handle(game,action:String,id:String) -> String:
	var board=game.merchant_board
	var state:Dictionary=board.state
	if not RUNS.has(id):return ""
	var h:Dictionary=Ships.entries[board.firms[id].ship]
	if state.licenses.has(h.id):return ""
	var progress:Dictionary=state.expeditions
	if action=="commission":
		if progress.has(id) or id not in board.entrants(board.region(game.current_port_id())):return ""
		progress[id]=0
		return "已承接%s。下一站　%s"%[h.contract,text(RUNS[id][0])]
	if action!="handover" or not progress.has(id):return ""
	var index:=int(progress[id])
	if not settle(game,RUNS[id][index]):return ""
	if index+1<RUNS[id].size():
		progress[id]=index+1
		return "已办妥。下一站　"+text(RUNS[id][index+1])
	progress.erase(id)
	state.partners[id]=int(state.partners.get(id,0))+1
	state.licenses[h.id]=true
	board.Voyage.Rare.refer(board)
	board._update_rights(board.region(game.current_port_id()),id)
	return "已取得%s图纸，可到%s船厂订造，要求工业 %d。"%[h.name,h.yard,h.industry]

static func draw(view,rows,game,z:int,tavern:bool) -> void:
	var board=game.merchant_board
	var state:Dictionary=board.state
	view._ledger_text(rows,"在经营区公会承接，到各站公会按序交接。没有时限，可同时办理多家委托。母港区首席与该会合作后可直接领图。")
	var ids:Array=state.expeditions.keys()
	for id in board.entrants(z):
		if not ids.has(id):ids.append(id)
	for id in ids:
		var h:Dictionary=Ships.entries[board.firms[id].ship]
		var title:="%s · %s　%s（%s船厂 · 工业 %d）"%[board.label(id),h.contract,h.name,h.yard,h.industry]
		if state.licenses.has(h.id):
			view._company_text(rows,"已获图纸　"+title,15,view.InteriorTheme.COL_INK,id)
			continue
		view._company_text(rows,title,16,view.InteriorTheme.COL_INK,id)
		var index:=int(state.expeditions.get(id,-1))
		var route:=PackedStringArray()
		for i in RUNS[id].size():
			route.append(("✓ " if i<index else "▶ " if i==index else "　")+text(RUNS[id][i]))
		view._ledger_text(rows,"\n".join(route))
		if tavern:continue
		if index<0:view._button(rows,"承接"+h.contract,view._company_act.bind("commission",id))
		elif game.current_port_id()==RUNS[id][index][0]:
			view._button(rows,"办理 · "+text(RUNS[id][index]),view._company_act.bind("handover",id))
	view._ledger_text(rows,"特产船型 · 将下列货品卖到外港，达到累计数量后，可在对应船厂订造。",16)
	for h in Ships.entries.values():
		if h.get("sales",{}).is_empty():continue
		var details:=PackedStringArray()
		for g in Registry.EXTRA.data.goods:
			if h.sales.has(g.key):details.append("%s %d/%d"%[g.name,state.exports.get(g.key,0),h.sales[g.key]])
		view._ledger_text(rows,"%s · %s船厂　%s"%[h.name,h.yards[0].name,"、".join(details)])
