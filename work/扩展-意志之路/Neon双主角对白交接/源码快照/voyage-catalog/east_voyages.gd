extends RefCounted
const IDS := ["ming","urano"]
const BOOK = preload("res://data/east_voyages.json")
const Pursuit = preload("res://east_pursuit.gd")
var pursuits := 0
const Armada=preload("res://east_armada.gd")
const Fieldwork=preload("res://east_fieldwork.gd")
var armada:=false
var turnabout:=preload("res://east_return.gd").new()
# Set on leaving the Lisbon hearing. Never send an old save already
# crossing the Indian Ocean back to Europe.
var london_due:=false
var field:=Fieldwork.new()
var step := 0
var bonds:=preload("res://east_bonds.gd").new()
var choices := ""
var meetings := {}
var deferred := false
# Stay out of the shipyard scene until departure. After returning, the two
# already read their uncle's letter and chose the spot for the flag.
var sign_pending := false
const VISITS = preload("res://east_visits.gd")
# Choices affect the two crews' standing without granting a second item or ship.
const OUTCOMES = {
	"ming1":[["sea",45],["sea",65]], "ming3":[["trade",65],["jp",3]],
	"ming10":[["trade",80],["ming",3]], "ming13":[["trade",75],["sea",75]],
	"ming15":[["ming",4],["trade",100]], "urano1":[["ming",3],["sea",45]],
	"urano2":[["ming",2],["trade",60]], "urano7":[["trade",80],["sea",60]]
}

func complete(id: String) -> bool:
	return id in IDS and step == BOOK.data[id].size()

func save_state() -> Dictionary:
	var data:={"bonds":bonds.path,"deferred":deferred,"sign_pending":sign_pending,"step":step,"choices":choices,"meetings":meetings.duplicate()}
	if turnabout.leg>0:data.turnabout={"leg":turnabout.leg,"partner":turnabout.partner}
	if armada:data.armada=true
	if london_due:data.london_due=true
	if field.route!=-1 or field.origin!=-1:data.field=field.save_state()
	if pursuits:data.pursuits=pursuits
	return data

func restore(id: String, saved: Variant) -> bool:
	if not saved is Dictionary: return false
	var x: Variant = saved.get("step",0)
	if not (x is int or x is float) or x!=int(x) or x<0 or x>(BOOK.data[id].size() if id in IDS else 0): return false
	var path: Variant = saved.get("choices","")
	if not path is String or path.length()!=int(x): return false
	for i in int(x):
		if path[i] not in ["0","1"] or (path[i]=="1" and not BOOK.data[id][i].has("options")): return false
	if not saved.get("meetings",{}) is Dictionary: return false
	for key in saved.get("meetings",{}):
		if not key is String or not key.begins_with("visit/"):return false
		var file:String=key.trim_prefix("visit/")
		if not VISITS.RECORDS.has(file):
			if not VISITS.Inquiries.FILES.has(file):return false
			var side:Dictionary=VISITS.Inquiries.FILES[file]
			if id!=side.captain or int(x)<side.first:return false
		var pick:Variant = saved.meetings[key]
		if not (pick is float or pick is int) or (pick!=0 and pick!=1):return false
	if id=="urano" and x>14 and path[14]!="0":return false
	if not saved.get("deferred",false) is bool: return false
	deferred=saved.get("deferred",false)
	if not saved.get("sign_pending",deferred) is bool:return false
	sign_pending=saved.get("sign_pending",deferred)
	if deferred and not sign_pending:return false
	if sign_pending and (id!="urano" or x!=14):return false
	if not Pursuit.valid(saved.get("pursuits",0),id,int(x)):return false
	if not saved.get("armada",false) is bool:return false
	if saved.get("armada",false) and (id!="ming" or x<12):return false
	if not saved.get("london_due",false) is bool:return false
	london_due=saved.get("london_due",false)
	armada=saved.get("armada",false)
	if london_due and (armada or id!="ming" or x!=12):return false
	if not turnabout.restore(saved.get("turnabout",{}),id,int(x)):return false
	if not field.restore(saved.get("field",{}),id,int(x)):return false
	pursuits=int(saved.get("pursuits",0))
	if not bonds.restore(id,int(x),saved.get("bonds","")):return false
	step=int(x)
	choices=path
	meetings=saved.get("meetings",{}).duplicate()
	for key in meetings:meetings[key]=int(meetings[key])
	return true

func current(g) -> Dictionary:
	if g.captain_id not in IDS or complete(g.captain_id): return {}
	if london_due or Armada.ready(g):return Armada.story()
	if turnabout.active():return turnabout.scene(g)
	if turnabout.leg==6 and step==10:
		var result:Dictionary=BOOK.data.urano[10].duplicate()
		result.hint="里斯本 · 销契，听恩斯特讲西边的海湾"
		result.title="六　图外有家"
		return result
	return BOOK.data[g.captain_id][step]

func hint(g) -> String:
	var s:=current(g)
	if deferred: return "再次出海，回到圣巴巴拉后决定去留。"
	if s.is_empty(): return "航海记完"
	var note:=""
	for id:String in VISITS.Inquiries.FILES:
		if VISITS.Inquiries.eligible(id,g.captain_id,step) and not meetings.has("visit/"+id):
			note="　可选："+str(VISITS.Inquiries.FILES[id].title)+"（当地航海日志）"
	if not london_due and Armada.available(g):note+="　可选：伦敦入港，赴奥托之约。"
	return str(s.title)+"　"+str(s.hint)+note+field.journal(g)

func ready(g) -> bool:
	var s:=current(g)
	if deferred or s.is_empty() or g.is_at_sea() or g.voyage_lost: return false
	if s.has("armada"):return Armada.ready(g)
	if g.current_port_id()!=int(s.port): return false
	if s.has("slot"):return g._open_facility_slot()==int(s.slot)
	return not g.location.ends_with("_room")

func finish(g,choice: int) -> bool:
	if not ready(g) or choice<0 or choice>=current(g).get("options",[""]).size():return false
	if turnabout.active():return turnabout.advance(choice)
	if Armada.ready(g):
		armada=true
		london_due=false
		return true
	if g.captain_id=="urano" and step==14 and choice==1:
		deferred=true
		sign_pending=true
		return true
	sign_pending=false
	var key:String=g.captain_id+str(step)
	# Asumi's bottle belongs to the prologue, never to a reload, harbour
	# visit or a later replay of her memories.
	if key=="urano0" and g.inventory.size()<g.Outfitter.PACK_LIMIT:
		g.inventory.append(g.Outfitter.STORM_OIL)
	if OUTCOMES.has(key):
		var amount:int=OUTCOMES[key][choice][1]
		match OUTCOMES[key][choice][0]:
			"sea":g.chart.fame+=maxi(0,mini(amount,50000-int(g.adventure_fame)))
			"trade":g.economy.grant_trade_fame(amount)
			"ming":g.diplomacy.adjust_merchant_standing(7,amount)
			"jp":g.diplomacy.adjust_merchant_standing(8,amount)
	# The water book is verified on land, never when reading the same page again.
	if key=="urano12":
		if choices[10]=="0":g.chart.fame+=maxi(0,mini(85,50000-int(g.adventure_fame)))
		else:g.economy.grant_trade_fame(85)
	if key=="ming11":london_due=true
	if key=="urano9":turnabout.leg=1
	choices+=str(choice)
	step+=1
	return true

func scene_data(g) -> Dictionary:
	var s:=current(g).duplicate(true)
	if s.has("armada") or s.has("crossing"):return s
	var key:String=g.captain_id+str(step)
	s.voyage_key=key
	# Return from the window to the yard before the siblings raise the flag.
	if key=="urano14":s.lines[20].append("cartagena_shipyard")
	if OUTCOMES.has(key):
		for i in 2:
			var effect:Array=OUTCOMES[key][i]
			s.results[i]+="　%s +%d（至上限为止）"%[{"sea":"冒险声望","trade":"贸易声望","jp":"日本好感","ming":"大明好感"}[effect[0]],effect[1]]
	for line:Array in s.lines:
		var body:String=line[2]
		if body.begins_with("#"):
			var mark:=1
			while mark<body.length() and body[mark].is_valid_int():mark+=1
			var at:=int(body.substr(1,mark-1))
			line[2]=body.substr(mark).split("/")[int(choices[at])]
	if key=="urano12":
		s.lines[-1][2]+="　（%s声望＋85，至上限为止）"%("冒险" if choices[10]=="0" else "贸易")
	if key in ["ming11","urano10"] and meetings.has("visit/ernst"):
		for line:Array in s.lines:
			if line[0]!="恩斯特" or (key=="ming11" and not line[2].begins_with("我叫恩斯特")):continue
			line[2]="阿姆斯特丹一别，咱们又见面了。"+("还记得潮表吗？" if meetings["visit/ernst"]==0 else "两次测量的日期我都留着呢。")
			if key=="urano10":line[2]+="看这只墨圈。"
			break
	if key=="urano14" and sign_pending:
		s.title="七　檐下的木牌"
		s.return_visit=true
		s.lines=[
			["阿澄","来","哥，进门低头！"],
			["浦野新八郎","趋","哎哟！……谁把招牌挂得这么低？"],
			["阿澄","交","你呀。上回你说，省得我踩凳子。"],
			["浦野新八郎","交","上头怎么还是空的？"],
			["阿澄","趋","说好了，头一笔归你。喏，墨给你磨好了。"],
			["浦野新八郎","来","我比画比画。浦野……阿澄。"],
			["阿澄","交","慢着，哥。这字要是这么大，你的名字往哪儿搁？"],
			["浦野新八郎","交","我写底下。你把木牌扶稳些。"],
			["阿澄","趋","那我可要把旗子拿来了。真挂了？"]]
		s.alt_faces=[1,2,6,8]
		return s
	if key=="urano10" and pursuits&4:
		s.lines[3][2]="在这儿。浪打进舱里，包了五层也没能护住那个印。"
		s.lines[8][2]="这个也请您收好。正面是假的，背面才是奥托提督的亲笔。"
		s.lines[9][2]="两面都得抄下来。原件我另封一袋。……他那颗牙好些了么？"
		s.lines[10][2]="您可认得那位牙医？提督托我捎句话……我可不敢当面说。"
		s.lines[11][2]="哥，你还怕人家拔了你的牙呀？咦，门外那位抱着图的，是恩斯特先生吧？"
	if key=="ming11":
		s.lines[25][2]="李先生，趁我去查签发准引的商馆，你们先往伦敦走一趟。咱们在果阿碰头。"
		s.lines[24][2]="下回若到伦敦，来找我。李先生不是想看看英格兰的战船么？"
		for i in s.results.size():s.results[i]+="　下一站，伦敦。"
	if key=="ming8" and field.route>=0:
		s.lines[0][2]="你们在南海量了水深？可记下是涨潮还是退潮？" if field.route==0 else "这处候潮的泊地选得不错。只是别光凭一棵树认路。"
	if key=="ming9" and field.delivered>=Fieldwork.GOAL:
		s.lines[3][2]="你瞧我这两张收条，一买一卖，各有各的价。可你这两张票，连斤两都一模一样！"
	if key=="ming15":
		if field.route>=0:s.lines[6][2]="船要走远，沿途就得有个歇脚处。大人瞧，这是我在南海亲手量的水深。" if field.route==0 else "船要走远，沿途就得有个歇脚处。大人瞧，这是我们在南海寻到的候潮泊地。"
		if field.delivered>=Fieldwork.GOAL:s.lines[7][2]="大人请看，同是十二箱%s，左边是进价，右边是卖价。若沿路再抽两回税，您猜我下趟往哪儿走？"%g.MARKET_DATA.data.names[field.article]
	if key=="urano12" and field.route>=0:
		s.lines[7][2]="小的脚肿了，大的守着他，一口饭也不肯先吃。都在我们舱里！" if field.route==0 else "抓着空桶的那两个？都在舱里呢。大的还说要替我把桶灌满。"
		s.lines[10][2]="你弟弟听见你说话了！瞧，扶着舱门正往这边望呢！"
	if key in ["urano4","urano6"] or (key=="urano12" and turnabout.leg==6):turnabout.early(s,key)
	if key=="urano10":turnabout.departure(s,g)
	if armada:Armada.followup(s,key)
	VISITS.Inquiries.followup(s,key,meetings)
	return s

func settle_pursuit(g,kind:String)->bool:
	if g.captain_id!="urano" or not g.is_at_sea() or kind.is_empty() or Pursuit.PASSAGES.get(step,"")!=kind:return false
	var bit:int=Pursuit.BITS[kind]
	if pursuits&bit:return false
	pursuits|=bit
	return true

func encounter(g)->String:
	if g.captain_id=="urano" and turnabout.leg==5:return "urano10"
	var key:String=g.captain_id+str(step)
	return key if key in ["ming1","ming5","ming14","urano9"] else ""

# The magistrate's writ follows the siblings only in the two named ports.
# Resolve from durable story decisions. Opening a menu or loading in port
# must not start another inspection or levy a fee.
func inspection_ticks(captain:String,port:int)->int:
	if captain!="urano" or step<5 or port not in [98,131]:return 0
	var petition:=int(meetings.get("visit/petition",-1))
	if petition==0:return 0 if port==98 else 2
	if petition==1:return 0 if port==131 else 2
	if step>=11:return 2
	return 6 if port==98 else 4

func inspection_hint(captain:String,port:int)->String:
	if captain!="urano" or step<5 or port not in [98,131]:return ""
	var delay:=inspection_ticks(captain,port)
	if not delay:
		return "堺奉行核过父亲的旧契，准予放行。" if port==98 else "博多五家船户联保，免去盘查。"
	var reason:="追牒未撤" if step<11 else "凭里斯本证词验契"
	return "%s，入港另需 %d 小时。"%[reason,delay/2]

func writ_log(captain:String)->String:
	if captain!="urano" or step<5:return ""
	var note:="长崎照常进出。"
	if pursuits&1:note+="　博多巡船已甩脱。"
	if pursuits&2:note+="　取得雇船的赏格。"
	if pursuits&4:note+="　奥托已在假令背面签押。"
	if turnabout.leg>0:note+="　"+turnabout.log_line()
	elif step<11:note+="　向西寻访旧船契。"
	if not meetings.has("visit/petition") and VISITS.Inquiries.eligible("petition",captain,step):note+="　可在博多的航海日志申请重审。"
	var summary:="椎名家的赏格已废，幕府追牒仍在。" if turnabout.leg==6 else "堺、博多验契，海外另有悬赏。"
	return "浦野家追牒　%s\n堺　%s\n博多　%s\n%s"%[summary,
		inspection_hint(captain,98),inspection_hint(captain,131),note]

func memories(g,include_turnabout:=true)->Array[String]:
	var pages:Array[String]=[]
	if include_turnabout and turnabout.leg>0:pages.append("· "+turnabout.log_line())
	if armada:pages.append("· 英吉利海峡目睹无敌舰队交锋，收存英格兰船图。" if step<16 else "· 船图与《请修海防疏》已呈送朝廷。")
	if field.route>=0:pages.append("· 南海测水，添注航程。" if g.captain_id=="ming" else "· 近岸遇断桨，救起小舟上的兄弟。")
	if field.delivered>=Fieldwork.GOAL:pages.append("· 已把十二箱货的两地收条贴进《海国见闻录》。")
	for i in step:
		var s:Dictionary=BOOK.data[g.captain_id][i]
		if s.has("options"):
			pages.append("· "+str(s.results[int(choices[i])]))
	return pages
