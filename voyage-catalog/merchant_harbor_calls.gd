extends RefCounted

# Small favours wait in port, separate from the two reply slots. They do not
# run a mission or touch main-story flags. Only a passage from another port counts.
const CALLS:={
	"E01":[
		[98,"两枚真印","银号把两枚真印摁在木牌上。掌柜抹掉中间那枚，抬头问你：「新到的银子，肯卖我几箱么？」","order",32,8],
		[99,"账本里的夹页","「小的替三家跑腿，认不得字。可这只手的拇指缺了半截，哪能按出个圆印？」伙计在堂上伸出了手。","fame",48],
		[94,"借据上的手印","船工领了工钱，把那张欠条还给你。「我娘说，钱还得慢些不打紧，手印得当面擦去。」","fame",86],
	],
	"E03":[
		[67,"钟下面的字","钟口洗去一层绿锈，露出一行小字。领港员读到一半便停了。他认得那只船，答应亲自带人去找。","watch",3,60],
		[82,"认字的人","老妪用指尖描了描日志上的船名。「字是我儿子写的。他每回写到末尾，总把这一撇拖得老长。」","fame",50],
		[92,"撕掉的一联","账房将两张票沿着毛边拼拢，原来正好是一张。「亏你还收着。」他撕了重开的那联，叫人打了壶酒。","morale",7],
		[85,"一笔水脚钱","公堂上，书记念出两笔同日同船的水脚钱。后排三位船主站了起来，也从怀里摸出了票子。","fame",44],
	],
	"E08":[
		[122,"芦苇里的小艇","内湾还留着一块空白。船进雾里，有人在苇荡中敲了两下木板，接应的小艇便划了出来。","repair",10],
		[122,"礁头的白痕","落潮时，领舟人领孩子们沿礁头走了一遍。他们在图边添上一行小字，记下哪一块石头先露出水面。","fame",48],
		[122,"借半边船台","船台上正晒着新绞的绳索。见你来了，老木匠把绳子挽到一边，朝舷板招招手。","repair",14],
		[122,"岸灯复明","守灯人在码头挂起一盏新灯。有人拿着收回的钱买来一小桶油，轻轻搁在门口。","morale",10],
	],
	"E10":[[57,"压在图下的铅锤","引水人用一段打了结的细绳系住铅锤。「船底再深半尺，就贴着这道礁过去。」","watch",2,45]],
	"E12":[
		[48,"木桶的主人","你认出栈桥上晾着的半幅帆。帆下有人朝你挥手，脚边放着一只同样的木桶。","fame",56],
		[50,"木桶上的烙印","箍桶匠拿出烙铁往桶上一比，笑了。「这批桶全卖给了装糖的船。这儿倒还缺些好木料。」","order",45,12],
	],
	"E13":[
		[88,"还没靠岸","缆绳还没抛上去，岸边先传来一句「松缆！」老水手摘下帽子，鹦鹉正藏在里面。","morale",5],
		[86,"改名那天","码头小贩学会了两句鸟话。一听有人喊旧船名，半条街的人都知道该往哪条船上送货。","fame",26],
	],
	"E15":[
		[8,"夹在墙里的旧石","船厂后墙也有这道刻痕。老船匠说，师傅当年给学徒留了个记号，好让他们认得回来的路。","repair",12],
		[13,"压舱石做的凳子","船匠给石头配了两只木脚。等船的孩子排排坐着，听他讲当年怎么把这块石头搬上船。","order",45,15],
	],
	"E16":[
		[122,"双羽旗下","旧船主把信读了三遍，才肯抬起头。「家里添了个女娃，取的名跟她奶奶一样。叫您见笑了。」","morale",9],
		[122,"码头上的回信","石阶上坐着个白头老水手，手里攥着你的告示。「掌柜是我爹。他走得早，这封信，我替他回。」","fame",42],
	],
}

static func leave(g,id:String,index:int)->String:
	var b=g.merchant_board
	var book:Dictionary=b.state.world.voyage
	var entry:Array=CALLS[id][index]
	var due:int=g._bank_elapsed_days+180
	book.get_or_add("calls",{})[id]={"index":index,"end":due}
	return "半年内另从外港驶入%s，可去听听《%s》的下文。"%[b.Map.data[entry[0]].name,entry[1]]

static func expire(book:Dictionary,day:int)->void:
	for key in book.get("calls",{}).keys():
		if book.calls[key].end<=day:book.calls.erase(key)
	for key in book.get("watch",{}).keys():
		if book.watch[key].end<=day:book.watch.erase(key)
	for key in ["calls","watch"]:
		if book.has(key) and book[key].is_empty():book.erase(key)

static func hint(b,port:int)->String:
	var calls:Dictionary=b.state.world.voyage.get("calls",{})
	for id in calls:
		var entry:Array=CALLS[id][calls[id].index]
		if entry[0]==port:return "有位熟人在等你下趟回来。听说是为《%s》那件事。"%entry[1]
	return ""

static func lines(g)->Array[String]:
	var result:Array[String]=[]
	var b=g.merchant_board
	var book:Dictionary=b.state.world.voyage
	for id in book.get("calls",{}):
		var call:Dictionary=book.calls[id]
		var entry:Array=CALLS[id][call.index]
		result.append("《%s》　从外港驶入%s　余 %d 日"%[entry[1],b.Map.data[entry[0]].name,call.end-g._bank_elapsed_days])
	for key in book.get("watch",{}):
		var guard:Dictionary=book.watch[key]
		result.append("%s领航　分舰队区内新航次遇袭率减 %d 个百分点，最低 1%%　余 %d 日"%[b.Data.data.regions[int(key)].name,guard.reduction,guard.end-g._bank_elapsed_days])
	return result

static func guard_region(g,port:int,amount:int,days:int)->String:
	var b=g.merchant_board
	var zone:int=b.region(port)
	var guards:Dictionary=b.state.world.voyage.get_or_add("watch",{})
	var active:Dictionary=guards.get(str(zone),{})
	if not active.is_empty() and active.reduction>amount:return "当地领航人仍依旧约行事。"
	guards[str(zone)]={"reduction":amount,"end":maxi(g._bank_elapsed_days+days,int(active.get("end",0)))}
	return "%s领航人愿护送区内分舰队 %d 日，遇袭率减 %d 个百分点。"%[b.Data.data.regions[zone].name,days,amount]

static func watch(g,source:int,to:int)->int:
	var b=g.merchant_board
	if not b.active() or source==to or b.region(source)!=b.region(to):return 0
	var entry:Dictionary=b.state.world.voyage.get("watch",{}).get(str(b.region(source)),{})
	if entry.is_empty() or entry.end<=g._bank_elapsed_days:return 0
	return int(entry.reduction)

static func morale(g,amount:int)->String:
	var was:=int(g.crew_morale.get("flagship",100))
	var diff:=mini(100-was,amount)
	if diff==0:return "旗舰上的人正精神着，士气已满。"
	g.crew_morale.flagship=was+diff
	return "旗舰士气 +%d。"%diff

static func _reward(g,entry:Array)->String:
	var b=g.merchant_board
	var amount:=int(entry[4])
	match entry[3]:
		"morale":return morale(g,amount)
		"order":
			var port:=int(entry[0])
			var qty:=int(entry[5])
			if b.Voyage._order(g,port,amount,qty,24,entry[1]):
				return "当地另收 %d 箱%s，二十四日内凭单交货。"%[qty,b.Markets.data.names[amount]]
			return "货单已满。"+morale(g,4)
		"repair":
			var hull:=int(g._flagship_hull())
			var repair:=mini(int(g._flagship_hull_max())-hull,amount)
			if hull<=0 or repair<=0:return "船板无须修补。"+morale(g,4)
			g._fleet_hull=hull+repair
			return "旗舰补好 %d 点耐久。"%repair
		"watch":return guard_region(g,entry[0],amount,int(entry[5]))
	return "贸易声望 +%d。"%g.economy.grant_trade_fame(amount)

static func dock(g,book:Dictionary,port:int)->void:
	if book.voyage_origin<0 or book.voyage_origin==port:return
	var b=g.merchant_board
	var day:int=g._bank_elapsed_days
	for id in book.get("calls",{}).keys():
		var call:Dictionary=book.calls[id]
		var entry:Array=CALLS[id][call.index]
		if port!=entry[0] or day>=call.end:continue
		book.calls.erase(id)
		var text:String=entry[2]+_reward(g,entry)
		b.Voyage._archive(book,{"port":b.Map.data[port].name,"title":entry[1]},id,day,text)
		b.World.flash(b,g,day,"《%s》　%s"%[entry[1],text])
		b._note(text)

static func valid(book:Dictionary,day:int,number:Callable)->bool:
	for k in ["calls","watch"]:
		if not book.has(k):continue
		if not book[k] is Dictionary or book[k].size()>CALLS.size():return false
		for id in book[k]:
			var row:Variant=book[k][id]
			if not row is Dictionary or row.size()!=2 or not id is String:return false
			if not number.call(row.get("end"),day+1,day+(180 if k=="calls" else 60)):return false
			row.end=int(row.end)
			if k=="calls":
				if not CALLS.has(id) or not number.call(row.get("index"),0,CALLS[id].size()-1):return false
				row.index=int(row.index)
			else:
				if id not in ["0","9","11"] or not number.call(row.get("reduction"),2,3):return false
				row.reduction=int(row.reduction)
	return true
