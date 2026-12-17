extends RefCounted

const Passages=preload("res://merchant_passages.gd")
const Witness=preload("res://merchant_witness.gd")
const ROWS := {
	"E21":{
		"id":"E21","at":27,"port":"波尔多","title":"签名还跟从前一样",
		"body":"「您缴我船的那天，给我留了回家的小艇。今日这封信，您且看完再烧。」\n信里夹着一页卸货簿，日期恰好对上了分舰队报损的那一天。",
		"options":[{"action":"托他拿原簿去找货主"},{"action":"请他替船上的水手作证"}],
		"pass":"你把那页簿子塞回信里。两家商会刚刚罢手，别再把他卷进来。","days":23,
		"follow":[
			{"at":27,"port":"波尔多","title":"货主亲笔销账",
			"body":"「货是半路丢的，哪能扣船长的钱？」货主把两百二十枚金币倒在桌上，还要你在收条上签个名。",
			"options":[{"action":"退回原分舰队营运账"},{"action":"不要钱，请码头公示实情"}]},
			{"at":28,"port":"南特","title":"两个船长对了口供",
			"body":"「咱俩往日争得厉害。若连我的口供都不算，还有谁能替您家水手说话？」码头书记听罢，把罚单撕了。",
			"options":[{"action":"把销案的消息先带给原船班组"},{"action":"请书记把证词挂在港口"}]}
		]
	},
	"E22":{
		"id":"E22","at":44,"port":"哈瓦那","title":"一张晾干的救生凭单",
		"body":"「您那天从海里捞起的人，如今在船行替人保货。我的东家认得这张纸。往后咱们两国若又封了港，您要造的船，我能替您留个坞位。」",
		"options":[{"action":"托他替船厂留坞位"},{"action":"请他联络复航后的领港员"}],
		"pass":"你在凭单背面写了几个字，托来人捎回去。人平安就好。","days":15,
		"follow":[
			{"at":49,"port":"韦拉克鲁斯","title":"船坞里留了一道空档",
			"body":"「封港时我也没法送船。一旦开港，最多能替您补回七天。半年之内只保一艘，您看成么？」",
			"options":[{"action":"收下担保，解封后最多追回七日"},{"action":"转赠港口孤寡会"}]},
			{"at":48,"port":"圣多明各","title":"复航头一天",
			"body":"「头一天有船来接，排队能少等五日。凭单是记名的，限半年内一艘船用。」",
			"options":[{"action":"收下担保，解封后最多追回五日"},{"action":"转赠港口孤寡会"}]}
		]
	},
	"E19":{
		"id":"E19","at":33,"port":"阿姆斯特丹","title":"同一天，两张海图",
		"body":"一个图师摊开两张纸。两处浅滩，一张画在航道东头，一张画在西头。落款竟是同一天。\n「船长，您报过海图。肯再走一趟伦敦和安特卫普，替咱们试试水深么？」",
		"options":[{"action":"邀领港员同行，先谈公图"},{"action":"自备铅锤，先谈领港契"}],
		"pass":"图师卷起两张图，另候一位要过海峡的船长。","days":18,
		"follow":[
			{"at":33,"port":"阿姆斯特丹","title":"铅锤底下的白沙",
			"body":"「一边带上来的全是白沙，一边却是黑泥。连着潮时一看，哪还会认错！」领港员问你要不要把图挂在码头。",
			"options":[{"action":"挂出公图，区内支队受益九十日"},{"action":"改签九十日领港契，三趟各收 180 金"}]},
			{"at":29,"port":"伦敦","title":"两位图师都来了",
			"body":"「人家把涨潮时的水道抄在了退潮的图上，险些闹出人命。」领港行送来一纸船契，图师也带了刻版的钱来。",
			"options":[{"action":"签九十日领港契，三趟各收 180 金"},{"action":"请图师刻印，区内支队受益九十日"}]}
		]
	},
	"E20":{
		"id":"E20","at":86,"port":"马六甲","title":"胡椒堆到了门外",
		"body":"「这袋先别扛进去！仓门怕是关不上了。」掌柜隔着麻袋喊道，「几家商会的香料挤在一季到埠。您肯趁低价收些胡椒，还是替我给果阿捎句话？」",
		"options":[{"action":"看本港折价的胡椒，自己挑货"},{"action":"请果阿的收货行开价"}],
		"pass":"你辞了掌柜。伙计卸下门板，拿绳子捆住最外头的两垛。","days":16,
		"follow":[
			{"at":85,"port":"果阿","title":"一小包样货",
			"body":"果阿来的纸包里只有十几粒胡椒。「饱满，没发霉。您若还有，我再收二十箱。要不，谈谈生姜？」",
			"options":[{"action":"接果阿二十箱胡椒的限量收购"},{"action":"引荐姜商，果阿改收生姜"}]},
			{"at":86,"port":"马六甲","title":"卸下来的门板",
			"body":"「劳您问价，仓门总算又安上去了。」掌柜托人问你，余下两排货架，留给胡椒还是生姜？",
			"options":[{"action":"接马六甲二十箱胡椒的限量收购"},{"action":"引荐姜商，马六甲改收生姜"}]}
		]
	},
	"E17": {
		"id":"E17", "at":27, "port":"波尔多", "title":"失踪册上的回港船",
		"body":"风暴后，邻港按转抄的旗号把这艘旗舰列为失踪。船已经靠岸，货主仍收不到撤销通知。书记请你核对原始航海日志。",
		"options":[
			{"action":"委托公证船号与航海日志"},
			{"action":"让港口沿原航线更正通告"},
		],
		"pass":"书记先登记了回港情况，余下的通告由船行自行核对。",
		"days":24,
		"follow":[
			{"at":27,"port":"波尔多","title":"盖印的回港凭单",
				"body":"公证人比对了入港簿，递来撤销通知与一张补偿凭单。",
				"options":[{"action":"领取港务补偿"},{"action":"把核验记录交给商会传阅"}]},
			{"at":28,"port":"南特","title":"送到两处码头的更正",
				"body":"邻港的领港员确认了回港船只。船东愿公布领港记录，修船作坊也在征集材料。",
				"options":[{"action":"公开领港记录"},{"action":"帮修船作坊发布收货告示"}]},
		],
	},
	"E18": {
		"id":"E18", "at":0, "port":"里斯本", "title":"分舰队的学徒簿",
		"body":"「这本子您收好。头一页是想跟船的年轻人，末几页嘛……」船长压低嗓子，「是码头上多收咱们的那几笔钱。」",
		"options":[
			{"action":"出钱请老水手带学徒"},
			{"action":"请船长带着航次账簿核对港费"},
		],
		"pass":"商会把两份建议交还船长，分舰队按原计划运营。",
		"days":27,
		"follow":[
			{"at":0,"port":"里斯本","title":"学徒交回的值班簿",
				"body":"「最小的那个，如今独自也敢值夜了。船厂说，您拿到商会的造船图，就让他来见您。要不，把这本子留下给别的船主看？」",
				"options":[{"action":"留在原船，托船长引荐新人"},{"action":"把值班簿借给公会传抄"}]},
			{"at":0,"port":"里斯本","title":"账房退回的码头钱",
				"body":"「一个泊位，收了两回钱。」账房把多收的银子一枚枚数在桌上，「您收着，还是叫人抄几份分给同行，也省得再有人上当？」",
				"options":[{"action":"退回原船营运账"},{"action":"出钱把账页抄给同行"}]},
		],
	},
}

const COSTS := {"E17":[90,0],"E18":[140,0]}
const MIN_DAY := 75
const MIN_SEA_DAYS := 24


static func eligible(game, id: String, state: Dictionary, passage: int) -> bool:
	if game._bank_elapsed_days < MIN_DAY or int(state.sailing_days) < MIN_SEA_DAYS:
		return false
	if id in ["E21","E22"]:return Witness.eligible(game,id,state)
	if id in ["E19","E20"]:return Passages.eligible(game,id,state)
	match id:
		"E17":
			var storm_day := int(state.facts.get("storm", 0))
			return (game._ship and passage >= 4 and storm_day > 0
				and state.facts.get("storm_passage",-1) == game._departure_day + 1
				and game._bank_elapsed_days + 1 - storm_day <= 24
				and game._flagship_hull() < game._flagship_hull_max())
		"E18":
			return not veteran(game).is_empty()
	return false


static func veteran(game) -> Dictionary:
	for fleet: Dictionary in game.trade_convoys.snapshot():
		if fleet.home == 0 and fleet.voyages >= 4 and fleet.state != "recalled" and fleet.ship.staff > 0:
			return fleet
	return {}


static func key(fleet: Dictionary) -> String:
	if fleet.is_empty(): return ""
	return ("%s/%s" % [fleet.ship.id, fleet.officer]).sha256_text()


static func convoy(game, lead: String) -> Dictionary:
	for fleet: Dictionary in game.trade_convoys.snapshot():
		if fleet.state != "recalled" and key(fleet) == lead:
			return game.trade_convoys._find(fleet.ship.id)
	return {}


static func officer_name(game, id: String) -> String:
	for person: Dictionary in game.recruit_roster.officers() + game.merchant_board.officers():
		if person.id == id:
			return person.name
	return "分舰队船长"


static func lead_text(game, id: String, lead: String) -> String:
	if id in ["E21","E22"]:return Witness.note(game,id,lead)
	if id != "E18": return lead
	var fleet := convoy(game, lead)
	return "当时的分舰队已离任" if fleet.is_empty() else "%s · %s" % [fleet.ship.name, officer_name(game, fleet.officer)]


static func finish(game, id: String, branch: int, option: int, lead: String) -> String:
	if id in ["E21","E22"]:return Witness.finish(game,id,branch,option,lead)
	if id in ["E19","E20"]:return Passages.finish(game,id,branch,option)
	if id == "E17":
		if branch == 0 and option == 0:
			var payment: int = game.credit_cash(310)
			return "港务所撤销失踪记录，凭单实付补偿 %d 金。" % payment
		if branch == 1 and option == 1:
			game.merchant_board.Voyage.publish(game,28,45,22,18,"港务更正后修船工场补货")
			return "南特修船作坊已公布十八日的木材补货报价。"
		var award: int = game.economy.grant_trade_fame(65 if branch == 0 else 45)
		return "码头核验记录正式归档，贸易声望 +%d。" % award
	var fleet := convoy(game, lead)
	if option == 0:
		if fleet.is_empty():
			return "原船班组已不在役。来信存档，商会保留航次核验记录。"
		if branch == 0:
			var increase := mini(14, 100 - int(fleet.morale))
			fleet.morale += increase
			var b=game.merchant_board
			b.state.world.voyage.apprentice="waiting"
			refer(b)
			return "%s添了帮手，分舰队士气 +%d。"%[fleet.ship.name,increase]+introduction(b)
		var refund := mini(240, 2147483647 - int(fleet.cash))
		fleet.cash += refund
		return "重复的码头费已退入%s的分舰队营运账，共 %d 金。" % [fleet.ship.name, refund]
	var award: int = game.economy.grant_trade_fame(70 if branch == 0 else 55)
	return "公会把抄本分给了几家船行，贸易声望 +%d。" % award

# One introduction from the existing workforce, never another officer.
static func refer(b)->void:
	var book:Dictionary=b.state.world.voyage
	if book.get("apprentice","")!="waiting" or b.state.licenses.is_empty():return
	var candidate:Dictionary={}
	for p in b.people.values():
		if p.tier not in ["见习","初阶"] or not b.World.enters(b,p.company,b.region(0),{"offices":{}}):continue
		if b.state.hires.has(p.id) or b.state.invitations.has(p.id):continue
		if candidate.is_empty() or p.navigation<candidate.navigation:candidate=p
	if candidate.is_empty():
		book.erase("apprentice")
		b._note("里斯本造船所捎来口信。学徒簿上几位年轻人都已和你相识。")
		return
	book.apprentice=candidate.id
	b.state.invitations[candidate.id]=true
	b._note(introduction(b))

static func introduction(b)->String:
	var who:String=b.state.world.voyage.get("apprentice","")
	if who=="waiting":return "学徒簿尚在船厂。取得首张商会船图后，老船长会替你引荐一人。"
	if who.is_empty() or b.state.hires.has(who):return ""
	var person:Dictionary=b.people[who]
	var wait:int=b.away(who)
	return "学徒簿上有%s的签名。%s商会，%s，聘金 %d 金。%s"%[person.name,b.label(person.company),person.tier,2*int(person.wage),"约 %d 日后回港，届时去里斯本酒馆面谈。"%wait if wait>0 else "可到里斯本酒馆面谈。"]

static func valid_trainee(b,d:Dictionary)->bool:
	var book:Dictionary=d.world.voyage
	if not book.has("apprentice"):return true
	if not book.seen.has("E18") or not book.apprentice is String:return false
	if book.pending.get("id")=="E18" or book.letters.any(func(mail):return mail.id=="E18"):return false
	var who:String=book.apprentice
	if who=="waiting":return d.licenses.is_empty()
	if d.licenses.is_empty() or not b.people.has(who) or b.people[who].tier not in ["初阶","见习"]:return false
	if not b.World.enters(b,b.people[who].company,b.region(0),{"offices":{}}):return false
	return d.hires.has(who) or d.invitations.has(who)
