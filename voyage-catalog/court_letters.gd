extends RefCounted
## Assignment destination and return address differ. Use the issuing desk,
## even while the captain is reading this from the other side of the world.
const Court=preload("res://court.gd")
const GOODS=preload("res://overseas_registry.gd")

static func office(n:int)->String:
	match n:
		Court.MING:return "应天皇宫"
		Court.JAPAN:return "堺奉行所"
	return Court.country_name(n)+"王宫"

static func authority(n:int)->String:
	match n:
		Court.MING:return "官署"
		Court.JAPAN:return "奉行"
	return "王室"

static func seal(n:int)->String:
	if n==Court.MING:return "应天皇宫"
	if n==Court.JAPAN:return "堺奉行"
	return Court.country_name(n)+"王室"

static func title(n:int)->String:
	match n:
		Court.MING:return "官阶"
		Court.JAPAN:return "位阶"
	return "爵位"

static func summons(n:int)->String:
	match n:
		Court.MING:return "应天府的差役捎来一张帖，叫你去应天皇宫听差。"
		Court.JAPAN:return "堺奉行所送来一封引见帖，请你带上帖子去见奉行。"
	return "收到王宫召见通知，请到%s首都觐见。"%Court.country_name(n)

static func journal(g)->String:
	var job:Dictionary=g.court.commission
	if job.is_empty():
		if g.court.invitation<0:return ""
		return summons(g.court.invitation)
	var n:=int(job.nation)
	var dest:=office(n)
	var count:=int(job.target)
	var order:=""
	match job.kind:
		"cargo":
			var have:int=g.merchant_stock(job.good)
			order="交%s %d 箱，船上已有 %d 箱。"%[GOODS.markets.data.names[int(job.good)],count,have]
		"alliance":order="同盟港须有 %d 处，现有 %d 处。"%[count,g.economy.allied_port_count(n)]
		"treasure":order="寻回%s，可向公会打听。"%g.royal_relic_name()
		"discovery":order="寻一处前人未记的见闻。"
		"naval":order="击败一支%s海军舰队。"%Court.country_name(job.adversary)
		"letter","treaty":
			var purpose:="呈递国书" if job.kind=="letter" else "商议条约"
			order="赴%s%s。"%[office(job.adversary),purpose]
		"adventure":order="冒险声望须达 %d。"%count
		"piracy":order="海盗声望须达 %d。"%count
	if g.court.commission_ready(n,g._court_fame(),g.economy.allied_port_count(n),g.merchant_stock(job.good),g.discoveries.findings_count()):
		if job.kind in ["letter","treaty"]:return "回书已收妥，送回%s复命。"%dest
		if job.kind!="cargo":return "差事已办妥，回%s复命。"%dest
	return dest+"　"+order

static func briefing(g)->String:
	var job:Dictionary=g.court.commission
	var ming:bool=job.nation==Court.MING
	var target:=int(job.target)
	var other:=int(job.get("adversary",-1))
	var country:=Court.country_name(other)
	match job.kind:
		"cargo":
			var name:String=GOODS.markets.data.names[int(job.good)]
			if ming:return "库里还缺%s %d 箱。凑齐了送来，凭这张帖交割。"%[name,target]
			return "下趟回堺，替我捎 %d 箱%s。送到奉行所来点货。"%[target,name]
		"alliance":
			return ("这几处海口还得劳你去谈。凑足 %d 处同盟港，便回来交差。" if ming else "要有 %d 处港口肯跟咱们结盟，我才好向上头交代。")%target
		"discovery":
			return "你常往海外走，替我添一条旧志里没有的见闻。记准了地名。" if ming else "这本航海记翻得都起毛了。下趟回来，给我捎些从没听过的见闻吧。"
		"treasure":
			return ("有件%s，失了下落。你从公会问起，寻着了便带回来。" if ming else "我找%s找了好几年。听说有船主见过，替我去公会打听打听。")%g.royal_relic_name()
		"naval":
			return ("沿海来的塘报，你也看了。须得挫一挫%s海军的锐气，打退一支舰队再来复命。" if ming else "%s海军又来拦船了。劳你赶走一支舰队，可别把商船也打了。")%country
		"letter":return "这封国书，烦你亲手送到%s。回书也得由你带回来。"%office(other)
		"treaty":return "劳你到%s议一议条约。等对方落了印，再来回话。"%office(other)
	return journal(g)

static func completed(kind:String,n:int,values:Dictionary)->String:
	var ming:=n==Court.MING
	match kind:
		"cargo":return "数目相合。把收条给他。" if ming else "最后一箱也点过了。船长，辛苦了。"
		"treasure":return "果真是%s！拿匣子来，仔细收好。"%values.relic_name
		"discovery":
			if not str(values.finding_name).is_empty():return "原来叫%s。等一等，我把地名也记上。"%values.finding_name
			return "先别收图。你说的那地方，指给我瞧瞧。"
		"letter","treaty":return "封缄完好。快请通事来。" if ming else "劳你跑了这一趟。回信我这就拆。"
		"naval":return "报捷的船昨儿便到了。随你出海的弟兄，伤亡如何？" if ming else "商船今早进了堺。你回来得比他们还迟，船可要修？"
		"alliance":return "一共 %d 处，港名都在册上了。"%values.allies_actual
	return ""
