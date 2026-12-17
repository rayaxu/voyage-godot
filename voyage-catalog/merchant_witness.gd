extends RefCounted

# One witness and one rescue receipt per campaign. Neither grants permission
# to enter a hostile port. A receipt only shortens a real delay after reopening.
const DIRECTORY=preload("res://data/merchant_companies.json")
const FLAGS=preload("res://court.gd").COUNTRY_FLAGS
const NATIONS=preload("res://court.gd").COUNTRY_NAMES
const OLD:="E21"
const RESCUE:="E22"

static func returned(game,company:Dictionary,engagement:Dictionary,settlement:Dictionary)->String:
	var b=game.merchant_board
	if not b.active() or not engagement.war or engagement.defense or settlement.result!="win":return ""
	var book:Dictionary=b.state.world.voyage
	if book.seen.has(OLD) or book.has("witness"):return ""
	var nation:=FLAGS.find(b.firms[company.id].flag)
	if nation<0 or not game.merchant_realm.hostile(nation):return ""
	var command:="%s-%s-%d-0"%["trade",company.id,company.departure]
	if not settlement.captured_ships.any(func(ship):return ship.id==command and ship.hull>0):return ""
	book.witness={"captain":company.captain,"day":game._bank_elapsed_days}
	return "商会领船人%s获释，搭岸船回乡。"%b.registry[company.captain].name

static func lost_fleet(game)->Dictionary:
	for f in game.trade_convoys.snapshot():
		if f.state!="recalled" and not str(f.get("last_loss","")).is_empty():return f
	return {}

static func eligible(game,id:String,book:Dictionary)->bool:
	var b=game.merchant_board
	if id==OLD:
		var who:String=book.get("witness",{}).get("captain","")
		if not b.registry.has(who) or b.state.hires.has(who):return false
		var home:=FLAGS.find(b.firms[b.registry[who].company].flag)
		return not game.merchant_realm.hostile(home) and not b.World.Wars.fighting(b,game.country_id,home) \
			and not lost_fleet(game).is_empty()
	return id==RESCUE and int(book.facts.get("rescued",0))>0

static func note(game,id:String,lead:String)->String:
	var b=game.merchant_board
	var book:Dictionary=b.state.world.voyage
	if id==OLD:
		var who:String=book.witness.captain
		var f:Dictionary=b.Voyage.Rare.convoy(game,lead)
		var subject:String="原分舰队已离任" if f.is_empty() else str(f.ship.name)
		return "%s商会的%s，写的是%s那次海损。"%[b.label(b.registry[who].company),b.registry[who].name,subject]
	if id==RESCUE:return "%s船长送来的旧救生凭单。"%NATIONS[int(book.facts.rescued)-1]
	return ""

static func rescue(game,lead:String)->void:
	var b=game.merchant_board
	var contract:Dictionary=game.merchant_realm.state.contract
	if contract.get("id","")!=lead or lead.is_empty():return
	var nation:int=game.merchant_realm.terms(lead).get("enemy",-1)
	var book:Dictionary=b.state.world.voyage
	if nation<0 or nation>=NATIONS.size() or nation==6 or book.seen.has(RESCUE) or book.facts.has("rescued"):return
	book.facts.rescued=nation+1

static func finish(game,id:String,branch:int,option:int,lead:String)->String:
	var b=game.merchant_board
	var book:Dictionary=b.state.world.voyage
	if id==OLD:
		var fleet:Dictionary=b.Voyage.Rare.convoy(game,lead)
		if option==1:
			var fame:int=game.economy.grant_trade_fame(45)
			return "水手把实情写进了港口的公簿。贸易声望 +%d。"%fame
		if fleet.is_empty():return "原船班组已经散了。证词留给船员，未向别船发钱。"
		if branch==0:
			var paid:=mini(220,2147483647-int(fleet.cash))
			fleet.cash+=paid
			return "货主认了这份口供，退给%s营运金 %d 金。"%[fleet.ship.name,paid]
		var boost:=mini(12,100-int(fleet.morale))
		fleet.morale+=boost
		return "海损已查明，船员洗清了嫌疑。%s士气 +%d。"%[fleet.ship.name,boost]
	if option==1:
		var amount:int=game.economy.grant_trade_fame(60)
		return "船长把旧凭单交给港口的孤寡会。贸易声望 +%d。"%amount
	book.bond={"end":game._bank_elapsed_days+180,"serial":0,"days":0,"limit":7 if branch==0 else 5}
	return bond_text(game)

static func bond_text(game)->String:
	var book:Dictionary=game.merchant_board.state.world.voyage
	if not book.has("bond"):return ""
	var data:Dictionary=book.bond
	var name:String=NATIONS[int(book.facts.rescued)-1]
	var term:="尚未指定船单" if data.serial==0 else "已记第 %d 号订单，停运 %d 日"%[data.serial,data.days]
	return "%s船长担保　%s。仅抵该国封锁造成的船期损失，解封后最多追回 %d 日。余 %d 日。"%[name,term,data.limit,maxi(0,int(data.end)-game._bank_elapsed_days)]

static func blockade(game,realm,begin:int,stop:int,opens:bool)->int:
	var b=game.merchant_board
	if not b.active():return 0
	var book:Dictionary=b.state.world.voyage
	if not book.has("bond"):return 0
	var bond:Dictionary=book.bond
	if begin>=bond.end:return 0
	var order:Dictionary=realm.state.order
	var nation:=int(book.facts.rescued)-1
	var blocked:bool=realm.ShipContract.blockade(game)>=0
	if blocked and stop>begin and game.merchant_realm.hostile(nation) and bond.serial in [0,realm.state.serial]:
		bond.serial=realm.state.serial
		bond.days=mini(int(bond.limit),int(bond.days)+maxi(0,mini(stop,bond.end)-begin))
	if not opens or stop>=bond.end or bond.serial!=realm.state.serial or bond.days<1:return 0
	var credit:=mini(int(order.days_left),int(bond.days))
	b._note("第 %d 号船单获旧识担保，复航追回船期 %d 日。"%[bond.serial,credit])
	book.erase("bond")
	return credit

static func valid(data:Dictionary,day:int,number:Callable)->bool:
	if data.has("witness"):
		var w:Variant=data.witness
		if not w is Dictionary or w.size()!=2 or not number.call(w.get("day"),0,day):return false
		if not w.get("captain") is String or not DIRECTORY.data.officers.any(func(p):return p.id==w.captain):return false
		w.day=int(w.day)
	if data.seen.has(OLD) and not data.has("witness"):return false
	if data.facts.has("rescued"):
		if not data.seen.has("E04") or data.facts.rescued==7 or not number.call(data.facts.rescued,1,NATIONS.size()):return false
	elif data.seen.has(RESCUE):return false
	if data.has("bond"):
		var row:Variant=data.bond
		if not row is Dictionary or row.size()!=4 or not data.seen.has(RESCUE):return false
		if data.pending.get("id")==RESCUE or data.letters.any(func(r):return r.id==RESCUE):return false
		if not number.call(row.get("limit"),5,7) or int(row.limit)==6 or not number.call(row.get("end"),day+1,day+180):return false
		if not number.call(row.get("days"),0,row.limit) or not number.call(row.get("serial"),0,600000000):return false
		if (row.serial==0)!=(row.days==0):return false
		for field in row:row[field]=int(row[field])
	return true
