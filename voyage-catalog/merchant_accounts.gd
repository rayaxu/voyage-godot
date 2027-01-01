extends RefCounted
## One cashbox per company. Branch ships carry stock and a small purse, never
## a second copy of headquarters' money. All amounts are integral gold.
const Rules = preload("res://voyage_rules.gd")
const FIELDS := [
	"opening","buys","revenue","cogs","lost","rebate","legacy","stores","wages","hull","guards",
	"damage","upkeep","ships","offices","aid","debt","sailings","loads","returns","empty_back",
	"empty_out","losses","ocean","aborted","units","grant_count","last_sales","month_sales","service","tax_saved"
]
const SIGNED := ["last_net","month_net","adjustment"]
const MAX_BOOK := 900000000000000
const VERSION := 1

static func capital() -> int:
	return Rules.integer("商会/trade/capital",12000)

static func init(b) -> void:
	if b.state.has("trade"):return
	b.state.trade={}
	b.state.trade_version=VERSION
	for id in b.firms:
		var bank:Dictionary=b.state.fleets.get_or_add(id,{"ready":0,"profit":0,"trips":0})
		var book:={}
		for field in FIELDS+SIGNED:book[field]=0
		# The old bank was retained earnings only, with no purchasing float.
		# Give the same operating float once on registration or first migration.
		bank.profit=int(bank.profit)+capital()
		book.opening=int(bank.profit)
		b.state.trade[id]=book

static func trading(q:Dictionary) -> int:
	return int(q.revenue)+int(q.rebate)-int(q.cogs)-int(q.lost)-int(q.stores)-int(q.wages)-int(q.hull)-int(q.guards)-int(q.damage)-int(q.upkeep)

static func equity(q:Dictionary) -> int:
	return int(q.opening)+int(q.adjustment)+trading(q)+int(q.legacy)+int(q.aid)-int(q.ships)-int(q.offices)

static func free_cash(b,id:String) -> int:
	return int(b.state.fleets[id].profit)

static func investable(b,id:String,keep:int) -> int:
	var q:Dictionary=b.state.trade[id]
	# Seed money and relief are not expansion grants. Investment needs both
	# earned capital and liquid funds after covering signed orders.
	var earned:=trading(q)+int(q.legacy)+int(q.adjustment)+int(q.opening)-capital()-int(q.ships)-int(q.offices)
	return mini(earned,free_cash(b,id)-keep-int(q.debt))

static func credit(b,id:String,amount:int,field:String) -> void:
	var q:Dictionary=b.state.trade[id]
	var bank:Dictionary=b.state.fleets[id]
	if field!="":q[field]=int(q[field])+amount
	var repaid:=mini(amount,int(q.debt))
	q.debt=int(q.debt)-repaid
	bank.profit=int(bank.profit)+amount-repaid
	if field=="revenue":q.month_sales=int(q.month_sales)+amount

static func debit(b,id:String,amount:int,field:String) -> void:
	var q:Dictionary=b.state.trade[id]
	var bank:Dictionary=b.state.fleets[id]
	if field!="":q[field]=int(q[field])+amount
	var paid:=mini(amount,int(bank.profit))
	bank.profit=int(bank.profit)-paid
	q.debt=int(q.debt)+amount-paid

# Cargo is bought one vessel at a time at the successive counter prices.
# Only split manifests need a vector of receipts. Losses consume the aft lot
# first, so the value of the remaining forward cargo is unambiguous.
static func stock(f:Dictionary)->int:
	if not f.has("trade"):return 0
	if not f.trade.has("lots"):return int(f.trade.buy)*int(f.freight.units)
	var value:=0
	for lot in f.trade.lots:value+=int(lot[0])*int(lot[1])
	return value

static func write_off(b,f:Dictionary,units:int) -> void:
	if not f.has("trade") or units<=0:return
	var count:=mini(units,int(f.freight.units))
	var amount:=int(f.trade.buy)*count
	if f.trade.has("lots"):
		amount=0
		var remaining:=count
		var lots:Array=f.trade.lots
		while remaining>0:
			var last:Array=lots.back()
			var lost:=mini(remaining,int(last[0]))
			amount+=lost*int(last[1])
			remaining-=lost
			last[0]=int(last[0])-lost
			if last[0]==0:lots.pop_back()
		if lots.size()<2:f.trade.erase("lots")
	var q:Dictionary=b.state.trade[f.id]
	q.lost=int(q.lost)+amount
	f.trade.result=int(f.trade.result)-amount
	f.trade.loss=int(f.trade.loss)+amount
	f.freight.units=int(f.freight.units)-count
	if f.freight.units==0:
		f.freight.good=-1
		f.trade.buy=0

static func wreck(b,f:Dictionary,downtime:int,cost:int) -> void:
	var slot:String=f.get("slot",f.id)
	var q:Dictionary=b.state.trade[f.id]
	if f.has("trade"):
		write_off(b,f,int(f.freight.units))
		# A carried purse was reserved on departure. Its loss is an expense,
		# not a second withdrawal from the bank.
		q.damage=int(q.damage)+int(f.freight.purse)
		cost-=int(f.freight.purse)
	q.aborted=int(q.aborted)+1
	debit(b,f.id,cost+downtime*18,"damage")
	var funds:=int(f.profit) if slot==f.id else 0
	b.state.get("recall",{}).erase(slot)
	b.state.fleets[slot]={"ready":int(b.state.day)+downtime,"profit":funds,"trips":int(f.trips)}

static func close_month(b) -> void:
	for q in b.state.trade.values():
		var total:=trading(q)
		q.last_sales=q.month_sales
		q.last_net=total-int(q.month_net)
		q.month_net=total
		q.month_sales=0

static func accrue_service(b,elapsed:int) -> void:
	for f in b.state.fleets.values():
		if f.has("trade") and f.ready>=b.state.day:
			b.state.trade[f.id].service+=elapsed

static func relief(b) -> void:
	var target:=Rules.integer("商会/relief/target",4500)
	var ceiling:=Rules.integer("商会/relief/ceiling",3000)
	for id in b.firms:
		var q:Dictionary=b.state.trade[id]
		if b.absorbed(id):continue
		if target<=0 or ceiling<=0 or equity(q)>=target:continue
		if b.state.chairs.values().has(id) or b.owned_slots(id).size()>2:continue
		var eligible:=true
		for key in b.state.scores:
			var sales:=int(b.state.scores[key].get(id,0))
			if sales>0 and sales*100>=int(b.ranking(int(key)).total)*20:
				eligible=false
				break
		if not eligible:continue
		var amount:=mini(ceiling,target-equity(q))
		credit(b,id,amount,"aid")
		q.grant_count=int(q.grant_count)+1

static func valid(b,d:Dictionary) -> bool:
	if d.get("trade_version",0)!=VERSION or not d.get("trade") is Dictionary or d.trade.size()!=b.firms.size():return false
	for id in b.firms:
		var archive:Dictionary=d.world.get("absorbed",{}).get(id,{})
		if d.fleets.has(id)!=archive.is_empty() or not d.trade.get(id) is Dictionary:return false
		var q:Dictionary=d.trade[id]
		if q.size()!=FIELDS.size()+SIGNED.size():return false
		for field in FIELDS+SIGNED:
			var v:Variant=q.get(field)
			if not (v is int or v is float) or not is_finite(v) or absf(v)>MAX_BOOK or v!=int(v):return false
			if v<0 and not field in SIGNED:return false
			q[field]=int(v)
		var cash:=int(d.fleets[id].profit) if archive.is_empty() else int(archive.reserve)
		if cash>0 and q.debt>0:return false
		var held:=0
		var purse:=0
		for slot in d.fleets:
			if slot.get_slice("@",0)!=id:continue
			var f:Dictionary=d.fleets[slot]
			if f.has("trade"):
				held+=stock(f)
				purse+=int(f.freight.purse)
		if q.buys!=q.cogs+q.lost+held or cash+held+purse-q.debt!=equity(q):return false
		if q.revenue<q.last_sales+q.month_sales:return false
	return true
