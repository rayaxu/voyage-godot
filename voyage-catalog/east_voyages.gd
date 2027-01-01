extends RefCounted
const NAVIGATOR := {
    "name": "林致远",
    "id": "lin_zhiyuan",
    "nationality": "大明",
    "stats": {
      "年龄": 24, "统率力": 83, "航海术": 94, "知识": 80, "直觉": 91,
      "勇气": 88, "剑术": 76, "魅力": 72, "运气": 81, "航海等级": 12, "战斗等级": 9
    },
    "loyalty": 100,
    "skills": 28,
    "wage": 0
  }
const MEIHUA := {
	"name": "李美华", "id": "meihua", "nationality": "大明",
	"stats": {
		"统率力": 66, "航海术": 65, "知识": 55, "直觉": 63,
		"勇气": 73, "剑术": 51, "魅力": 65, "运气": 60,
		"航海等级": 4, "战斗等级": 2,
	},
	"loyalty": 100, "skills": 0, "wage": 0,
}
# The signed deed opens her coastal posting. The Yingtian farewell ends it.
const MEIHUA_FIRST_CHAPTER := 1
const MEIHUA_WESTBOUND_CHAPTER := 5

const IDS := ["ming","urano"]
const EDITION := 2
static var MING_FIRST_BATTLE_GOLD: int:
	get:return preload("res://voyage_rules.gd").integer("规则/story/money",30000)
# Persist the briefing, never a button press. Reloading before a victory
# leaves the captain in port, free to refit or decline the sortie.
var ming_briefed := false
var ming_sortie := false

# The first release did not mark its saves. Its chapter 13 is still mid-voyage.
# Step zero has no completed chapter to reinterpret and is safe to start.
static func incompatible_story(id: Variant, data: Variant) -> bool:
	if id not in IDS or not data is Dictionary: return false
	if data.has("edition"): return data.edition != EDITION
	return data.get("step", 0) != 0 or data.has("first_choice")

const BOOK = preload("res://data/east_voyages.json")
const Pursuit = preload("res://east_pursuit.gd")
var pursuits := 0
const Armada=preload("res://east_armada.gd")
const Fieldwork=preload("res://east_fieldwork.gd")
var armada:=false
var malacca_invested:=false
const ReturnVoyage=preload("res://east_return.gd")
# A chapter can have a second port or a closing scene. Keep the first
# decision until the second half has been read, then append it exactly once.
var first_choice:=-1
var turnabout: ReturnVoyage:
	get: return ReturnVoyage.new(int(choices[9]) if choices.length()>9 else 0)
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
	"ming1":[["sea",45],["sea",65]], "ming12":[["ming",4],["trade",100]],
	"urano1":[["ming",3],["sea",45]], "urano2":[["ming",2],["trade",60]]
}

func meihua_aboard(id: String) -> bool:
	return id == "ming" and step >= MEIHUA_FIRST_CHAPTER and step < MEIHUA_WESTBOUND_CHAPTER


func complete(id: String) -> bool:
	return id in IDS and step == BOOK.data[id].size()

func save_state() -> Dictionary:
	var data:={"bonds":bonds.path,"deferred":deferred,"sign_pending":sign_pending,"step":step,"choices":choices,"meetings":meetings.duplicate()}
	if step or first_choice>=0:data.edition=EDITION
	if first_choice>=0:data.first_choice=first_choice
	if ming_briefed:data.ming_briefed=true
	if armada:data.armada=true
	if malacca_invested:data.malacca_invested=true
	if field.route!=-1 or field.origin!=-1:data.field=field.save_state()
	if pursuits:data.pursuits=pursuits
	return data

# The previous books counted separate port calls (17 / 16) as chapters.
# Upgrade a copy. A London visit and a Malacca victory are independent of
# where the player last docked. Keep a completed book closed.
static func _upgrade(id:String,old:Dictionary)->Dictionary:
	var ming:=id=="ming"
	var n:Variant=old.get("step",0)
	var answers:Variant=old.get("choices","")
	var personal:Variant=old.get("bonds","")
	var allowed:=[1,3,10,11,13,15] if ming else [1,2,7,10]
	var milestones:=[6,7,9,11,13,15,16] if ming else [10,11,12,13,14,15]
	if not (n is int or n is float) or n!=int(n) or n<1 or n>(17 if ming else 16):return {}
	if not answers is String or answers.length()!=n or old.has("first_choice"):return {}
	if not personal is String or personal.length()>milestones.size():return {}
	for i in int(n):
		if answers[i]!="0" and (answers[i]!="1" or i not in allowed):return {}
	for i in personal.length():
		if personal[i] not in ["0","1"] or n<milestones[i]:return {}
	for key in ["london_due","armada","sign_pending","deferred"]:
		if not old.get(key,false) is bool:return {}
	var observed:bool=old.get("armada",false)
	if observed and (not ming or n<12):return {}
	if old.get("london_due",false) and (observed or not ming or n!=12):return {}
	if old.get("deferred",false) and not old.get("sign_pending",true):return {}
	if old.get("sign_pending",old.get("deferred",false)) and (ming or n!=14):return {}
	if not Pursuit.valid(old.get("pursuits",0),id,int(n)):return {}
	if not ming and n<10 and int(old.get("pursuits",0))&4:return {}
	if not Fieldwork.new().restore(old.get("field",{}),id,int(n)):return {}
	if ming and n<8 and not old.get("field",{}).is_empty():return {}
	var data:=old.duplicate(true)
	data.edition=EDITION
	data.erase("london_due")
	var route:=""
	if ming:
		if old.has("turnabout"):return {}
		var mapped:=[0,1,2,2,3,3,4,4,5,6,7,8,9,9,9,9,9,13]
		data.step=10 if observed and n<17 else mapped[int(n)]
		if n==7:data.first_choice=0
		route="0".repeat(data.step)
		if n>1:route[1]=answers[1]
		if n>11:route[8]=answers[11]
		if n==17:route[12]=answers[15]
		data.armada=data.step>=10
		data.bonds=personal.left(4)+(personal.substr(5) if n==17 else "")
	else:
		var back:Variant=old.get("turnabout",{})
		if not back is Dictionary:return {}
		var leg:=0
		var partner:=0
		if not back.is_empty():
			for key in ["leg","partner"]:
				var val:Variant=back.get(key)
				if not (val is int or val is float) or val!=int(val):return {}
			leg=int(back.leg)
			if n<10 or leg<1 or leg>6 or (n>10 and leg!=6):return {}
			if int(back.partner) not in ([-1] if leg<4 else [0,1]):return {}
			if leg>=4:partner=int(back.partner)
		data.erase("turnabout")
		data.step=mini(int(n),7)
		if n==8:data.first_choice=0
		if n==9:data.step=8
		if n==10:data.step=11 if leg==6 else (10 if leg>=4 else 9)
		if n>10:data.step=14 if n==16 else 12
		route=answers.left(3)+"0".repeat(maxi(0,data.step-3))
		if data.step>=10:route[9]=str(partner)
		if data.step>=12:route[11]=answers[10]
		# A rescue on the old Pacific route cannot count as a Caribbean rescue.
		if n<16:data.erase("field")
		data.bonds=personal.left(3)+personal.substr(4) if n==16 else personal.left(1)
		data.sign_pending=false
		data.deferred=false
	data.choices=route
	return data

func restore(id: String, saved: Variant) -> bool:
	if not saved is Dictionary: return false
	if id in IDS and not saved.has("edition") and saved.get("step",0)!=0:
		saved=_upgrade(id,saved)
		if saved.is_empty():return false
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
	if saved.has("turnabout") or saved.has("london_due"):return false
	if incompatible_story(id, saved):return false
	var first:Variant=saved.get("first_choice",-1)
	if not (first is int or first is float) or first!=int(first) or first< -1 or first>1:return false
	if first>=0:
		if id not in IDS or x>=BOOK.data[id].size():return false
		var chapter:Dictionary=BOOK.data[id][int(x)]
		if not chapter.has("continuation") or first>=chapter.get("options",[""]).size():return false
		if id=="urano" and x==13 and first!=0:return false
	first_choice=int(first)
	if id=="urano" and x==14 and path[13]!="0":return false
	if not saved.get("deferred",false) is bool: return false
	deferred=saved.get("deferred",false)
	if not saved.get("sign_pending",deferred) is bool:return false
	sign_pending=saved.get("sign_pending",deferred)
	if deferred and not sign_pending:return false
	if sign_pending and (id!="urano" or x!=13 or first_choice>=0):return false
	if not Pursuit.valid(saved.get("pursuits",0),id,int(x)):return false
	armada=id=="ming" and x>Armada.CHAPTER
	if not saved.get("armada",false) is bool or saved.get("armada",false)!=armada:return false
	if not saved.get("malacca_invested",false) is bool:return false
	malacca_invested=saved.get("malacca_invested",false)
	if malacca_invested and (id!="ming" or x<5):return false
	if not field.restore(saved.get("field",{}),id,int(x)):return false
	if id=="urano" and x==12 and first_choice<0 and field.route!=-1:return false
	pursuits=int(saved.get("pursuits",0))
	if not bonds.restore(id,int(x),saved.get("bonds",""),first_choice>=0):return false
	if not saved.get("ming_briefed",false) is bool:return false
	ming_briefed=saved.get("ming_briefed",false)
	if ming_briefed and (id!="ming" or x!=1):return false
	ming_sortie=false
	step=int(x)
	choices=path
	meetings=saved.get("meetings",{}).duplicate()
	for key in meetings:meetings[key]=int(meetings[key])
	return true

func current(g) -> Dictionary:
	if g.captain_id not in IDS or complete(g.captain_id): return {}
	var chapter:Dictionary=BOOK.data[g.captain_id][step]
	return chapter.continuation if first_choice>=0 else chapter

func _escort_port(g)->bool:
	return g.captain_id=="ming" and step==1 and not g.is_at_sea() and not g.voyage_lost and g.current_port_id()==int(current(g).port)

func needs_muster(g)->bool:
	return _escort_port(g) and not ming_briefed and g.balance>=MING_FIRST_BATTLE_GOLD and not g.location.ends_with("_room") and not g._departure_confirmation

func finish_muster(g)->bool:
	if not needs_muster(g):return false
	ming_briefed=true
	return true

func can_escort(g)->bool:
	return _escort_port(g) and ming_briefed and not ming_sortie and not g._departure_confirmation and g._ready_to_depart()

func begin_escort(g)->bool:
	if not can_escort(g):return false
	ming_sortie=true
	return true

func hint(g) -> String:
	var s:=current(g)
	if deferred: return "再次出海，回到牙买加后决定去留。"
	if s.is_empty(): return "航海记完"
	if s.get("battle", "") == "ming1":
		if ming_sortie:return "闽江口 · 护送粮船驶向北方。"
		if ming_briefed:return "福州 · 出港后有海战。换船、补员、备足水粮和炮弹后，在码头选「出航」→「出港护粮」。"
		return "近海经商，携金达到 %d 后入福州港，与李美华商议护粮。随身 %d，存款不计。" % [MING_FIRST_BATTLE_GOLD,g.balance]
	var entry:=journal_entry(g)
	return "%s　%s\n%s"%[entry.title,entry.place,entry.objective]


func _journal_visit(g) -> String:
	var visit:=""
	for id:String in VISITS.Inquiries.FILES:
		if VISITS.Inquiries.eligible(id,g.captain_id,step) and not meetings.has("visit/"+id):
			visit=str(VISITS.Inquiries.FILES[id].title)
	return visit


# Journal instructions follow the actual gate of each scene. Use the same
# destination spelling as the world chart, keeping story aliases secondary.
const JOURNAL_ACTIONS := {
	"ming":[
		"到酒馆见老舵工。",
		"入港与李美华商议护粮。",
		"回福州港追查片羽丸。入港前备好水手和炮弹。",
		"到长崎查找冒牌货船。入港前做好海战准备。",
		"进公会，把假印交给杨大人。",
		"进造船厂，找米拉姆商量泊位。",
		"进交易所找米拉姆。不必先买货。",
		"进公会，请阿里核对两张关单。",
		"到里斯本拜访法雷尔家，打听船契的来历。",
		"到伦敦码头，随奥托的领港船前往海峡。",
		"到马六甲接应林致远和船民。入港前做好海战准备。",
		"赶回泉州为长风商栈解围。入港前备战。",
		"进皇宫，呈上《请修海防疏》和西洋船图。"
	],
	"urano":[
		"在博多向船行买下片羽丸。",
		"进交易所卸货。",
		"在福州海口护住船民。入港前备战。",
		"到长崎查清假船印的来历。入港前备战。",
		"到奉行所递状。",
		"回博多找船行，准备连夜离港。",
		"进造船厂找米拉姆。",
		"进造船厂，赎回修船工具。",
		"到古里掩护粮船出港。入港前备战。",
		"到里斯本的装订铺收信，再到酒馆约船。",
		"备好水手和炮弹，到造船厂会合，迎战群鸦丸。",
		"在里斯本销契，再启程前往哈瓦那。",
		"进公会，把潮簿交给书坊。",
		"到牙买加的自由船坞决定去留。"
	]
}
const JOURNAL_FOLLOWUP := {
	"ming0":"进造船厂，找李寓西签下长风号的船契。",
	"ming4":"进皇宫领命。",
	"ming12":"回泉州看《海国见闻录》付梓。",
	"urano7":"进公会，接下引船的差事。",
	"urano12":"到牙买加接应哈瓦那商船。入港前备战。",
	"urano13":"在牙买加翻开船坞的第一本公账。"
}

func journal_entry(g) -> Dictionary:
	var s:=current(g)
	if deferred or s.is_empty():return {}
	var id:String=g.captain_id
	var port:=int(s.port)
	var place:String=g._snapshot_port_name(port)
	if port==92:place="卡利卡特（古里）　印度西岸"
	var action:=str(s.hint)
	if step<JOURNAL_ACTIONS[id].size():
		action=JOURNAL_ACTIONS[id][step] if first_choice<0 else JOURNAL_FOLLOWUP.get(id+str(step),action)
	var chapter:=str(s.title).split("　",false,1)
	var title:=str(s.title)
	if chapter.size()==2:title="第%s章　%s"%[chapter[0],chapter[1]]
	if s.get("battle","")=="ming1":
		if ming_sortie:
			place="闽江口"
			action="护送粮船北上。"
		elif ming_briefed:
			action="备齐人手、水粮和炮弹。在码头选「出航」再选「出港护粮」。"
		elif g.balance<MING_FIRST_BATTLE_GOLD:
			action="入港须携带 %d 金，还差 %d 金。存款不计。"%[MING_FIRST_BATTLE_GOLD,MING_FIRST_BATTLE_GOLD-g.balance]
		else:
			action="带足 %d 金入港，与李美华商议护粮。"%MING_FIRST_BATTLE_GOLD
	var note:=""
	if id=="ming" and step==6:
		note="在马六甲，你请领港人米拉姆带你去古里。"
	return {"title":title,"place":place,"objective":action,"why":note,"visit":_journal_visit(g),"notes":field.journal_notes(g)}


func ready(g) -> bool:
	var s:=current(g)
	if deferred or s.is_empty() or g.is_at_sea() or g.voyage_lost: return false
	if s.get("battle", "") == "ming1":return ming_sortie and _escort_port(g)
	if s.has("armada"):return Armada.ready(g)
	if g.current_port_id()!=int(s.port): return false
	if s.has("slot"):return g._open_facility_slot()==int(s.slot)
	return not g.location.ends_with("_room")

func finish(g,choice: int) -> bool:
	if not ready(g) or choice<0 or choice>=current(g).get("options",[""]).size():return false
	var key:String=g.captain_id+str(step)
	if key=="urano13" and first_choice<0 and choice==1:
		deferred=true
		sign_pending=true
		return true
	sign_pending=false
	# Asumi's bottle belongs to the prologue, never to a reload, harbour
	# visit or a later replay of her memories.
	if key=="urano0" and g.inventory.size()<g.Outfitter.PACK_LIMIT:
		g.inventory.append(g.Outfitter.STORM_OIL)
	if OUTCOMES.has(key) and first_choice<0:
		var amount:int=OUTCOMES[key][choice][1]
		match OUTCOMES[key][choice][0]:
			"sea":g.chart.fame+=maxi(0,mini(amount,50000-int(g.adventure_fame)))
			"trade":g.economy.grant_trade_fame(amount)
			"ming":g.diplomacy.adjust_merchant_standing(7,amount)
	if current(g).has("continuation"):
		first_choice=choice
		return true
	if first_choice>=0:
		choice=first_choice
		first_choice=-1
	if key=="ming9":armada=true
	if key=="ming0":
		g.receive_longwind()
		g.merchant_board._note("泉州长风商会开张。李寓西管账，李美华随长风号跑近海，可在航海士名册中任命为副官。")
	if key=="ming4":
		g.clear_officer_appointments(MEIHUA.id)
		g.merchant_board._note(aboard(g,"李美华在应天离船，回泉州独领长风船队。长风号将西行。"))
	if key=="ming10":g.merchant_board._note(aboard(g,"林致远登上长风号，加入航海士名册。许栋封锁东海商路。"))
	if key=="ming11":g.merchant_board._note("许栋被擒。李美华仍在泉州统领本地船队，长风商会恢复东海航运。")
	if key=="urano12":
		if choices[11]=="0":g.chart.fame+=maxi(0,mini(85,50000-int(g.adventure_fame)))
		else:g.economy.grant_trade_fame(85)
	if key=="ming1":
		ming_sortie=false
		ming_briefed=false
	choices+=str(choice)
	step+=1
	if key=="urano5": g.leave_japanese_service()
	return true

func _resolve_choices(lines:Array)->void:
	for line:Array in lines:
		var body:String=line[2]
		if body.begins_with("#"):
			var mark:=1
			while mark<body.length() and body[mark].is_valid_int():mark+=1
			var at:=int(body.substr(1,mark-1))
			line[2]=body.substr(mark).split("/")[int(choices[at])]

# Apply to the speaker's present ship only. The forged name on White Feather
# records and the other protagonist's ship remain historical references.
func aboard(g,words:String)->String:
	var vessel:String=g.ship_name
	if vessel.is_empty():return words
	if g.captain_id=="ming" and step>=1 and vessel!="长风号":
		return words.replace("长风号李光缙！","泉州长风商会李光缙！").replace("长风号",vessel)
	if g.captain_id=="urano" and step>=4 and vessel!="片羽丸":
		return words.replace("片羽丸吃水浅，跑得过他们。","我熟悉这片浅滩，能甩掉他们。").replace("片羽丸",vessel)
	return words

func _aboard_lines(g,lines:Array)->void:
	for line:Array in lines:
		line[2]=aboard(g,line[2])

func scene_data(g) -> Dictionary:
	var s:=current(g).duplicate(true)
	if s.is_empty():return {}
	var key:String=g.captain_id+str(step)
	s.voyage_key=key
	if first_choice>=0:s.second_port=true
	if key=="ming0" and first_choice<0:s.voyage_key="ming_tavern"
	_resolve_choices(s.lines)
	if key in ["ming8","urano11"] and meetings.has("visit/ernst"):
		for line:Array in s.lines:
			if line[0]=="恩斯特" and line[2].begins_with("我叫恩斯特"):
				line[2]="阿姆斯特丹一别，我们又见面了。"+("还记得那份潮表吗？" if meetings["visit/ernst"]==0 else "两次测量的日期我都还留着。")
				break
	if key=="urano13" and sign_pending:
		s.return_visit=true
		s.lines=[
			["阿澄","来","哥，进门低头！"],
			["浦野新八郎","趋","嘶……谁把招牌挂得这么低？"],
			["阿澄","交","你呀。上回你说省得我踩凳子，我照你的高度先挂上去试了试。"],
			["浦野新八郎","交","上面怎么还是空的？"],
			["阿澄","趋","头一笔说好了归你。你看，墨都替你磨好了。"],
			["浦野新八郎","来","我比画比画。浦野……阿澄。"],
			["阿澄","交","慢着，哥。这字写得这么大，你的名字往哪里放？"],
			["浦野新八郎","交","我写底下。你把木牌扶稳些。"],
			["阿澄","趋","那我可要把旗子拿来了。真挂了？"]]
		s.alt_faces=[1,2,6,8]
		return s
	if key=="ming5" and field.route>=0:
		s.lines[0][2]="你们在南海量了水深？可记下是涨潮还是退潮？" if field.route==0 else "这处候潮的泊地选得不错。只是别光凭一棵树认路。"
	if key=="ming5" and malacca_invested:
		s.lines[6][2]="你看西滩。长风出钱修的泊位，头一批小艇已经来接我了。"
	if key=="ming5" and field.delivered>=Fieldwork.GOAL:
		s.lines[9][2]="收条在这里。十二箱货我们已经交清了，回程再替他们带米。"
	if key=="ming12" and first_choice>=0:
		# At the printer's, after the orders and before the boatman's correction.
		var offer:Array=s.appointments[first_choice]
		s.lines=s.lines.slice(0,4)+offer+s.lines.slice(4)
		s.patrol=first_choice==0
	if key=="ming12" and first_choice<0:
		if field.route>=0:s.lines[10][2]="这本给船户。南海退潮时的水深，下官亲手量过。" if field.route==0 else "这本给船户。南海候潮的泊地，下官亲自去过。"
		if field.delivered>=Fieldwork.GOAL:s.lines.insert(11,["李寓西","交","大人请看。同是十二箱%s，买价卖价差多少？两地收条一对便知。"%g.MARKET_DATA.data.names[field.article]])
	if key=="urano10":s.basket=choices[9]=="0"
	if key=="urano11" and pursuits&4:s.lines[0][2]="两张船契都销了。奥托签的那张和马六甲带回的旧契抄件，我也替你公证抄好了。"
	if key=="urano12" and first_choice>=0:
		if field.route>=0:s.lines.append(["浦野新八郎","来","对了，断桨那条船上的兄弟我们也救上来了，小艇就泊在湾口。"])
		s.lines[-1][2]+="（%s声望＋85）"%("冒险" if choices[11]=="0" else "贸易")
	VISITS.Inquiries.followup(s,key,meetings)
	_aboard_lines(g,s.lines)
	# Story variants may replace a receipt. Append the stat change last.
	if OUTCOMES.has(key) and first_choice<0:
		for i in 2:
			var effect:Array=OUTCOMES[key][i]
			s.results[i]+="　%s +%d（至上限为止）"%[{"sea":"冒险声望","trade":"贸易声望","jp":"日本好感","ming":"大明好感"}[effect[0]],effect[1]]
	return s

func settle_pursuit(g,kind:String)->bool:
	if g.captain_id!="urano" or not g.is_at_sea() or kind.is_empty() or Pursuit.PASSAGES.get(step,"")!=kind:return false
	var bit:int=Pursuit.BITS[kind]
	if pursuits&bit:return false
	pursuits|=bit
	return true

func encounter(g)->String:
	return current(g).get("battle","")

func approach(g)->Dictionary:
	var src:=current(g)
	var s:={"title":src.title,"port":src.port,"lines":src.before.duplicate(true),
		"room":src.get("before_room",src.room),"approach":true,"voyage_key":g.captain_id+str(step)}
	_resolve_choices(s.lines)
	_aboard_lines(g,s.lines)
	if encounter(g)=="urano10":
		s.receipt=choices[2]=="0"
		s.lines[-1][2]=s.lines[-1][2]%turnabout.second()
	return s

# The magistrate's writ follows the siblings only in the two named ports.
# Resolve from durable story decisions. Opening a menu or loading in port
# must not start another inspection or levy a fee.
func inspection_ticks(captain:String,port:int)->int:
	if captain!="urano" or step<5 or port not in [98,131]:return 0
	var petition:=int(meetings.get("visit/petition",-1))
	if petition==0:return 0 if port==98 else 2
	if petition==1:return 0 if port==131 else 2
	if step>=12:return 2
	return 6 if port==98 else 4

func inspection_hint(captain:String,port:int)->String:
	if captain!="urano" or step<5 or port not in [98,131]:return ""
	var delay:=inspection_ticks(captain,port)
	if not delay:
		return "堺奉行核过父亲的旧契，准予放行。" if port==98 else "博多五家船户联保，免去盘查。"
	var reason:="追牒未撤" if step<12 else "凭里斯本证词验契"
	return "%s，入港另需 %d 小时。"%[reason,delay/2]

func writ_log(captain:String)->String:
	if captain!="urano" or step<5:return ""
	var note:="长崎照常进出。"
	if pursuits&1:note+="　博多巡船已甩脱。"
	if pursuits&2:note+="　取得雇船的赏格。"
	if pursuits&4:note+="　奥托已在假令背面签押。"
	if step>=10:note+="　"+turnabout.log_line(step)
	else:note+="　向西寻访旧船契。"
	if not meetings.has("visit/petition") and VISITS.Inquiries.eligible("petition",captain,step):note+="　可在博多的航海日志申请重审。"
	var summary:="椎名家的赏格已废，幕府追牒仍在。" if step>=11 else "堺、博多验契，海外另有悬赏。"
	return "浦野家追牒　%s\n堺　%s\n博多　%s\n%s"%[summary,
		inspection_hint(captain,98),inspection_hint(captain,131),note]

func memories(g,include_turnabout:=true)->Array[String]:
	var pages:Array[String]=[]
	if include_turnabout and g.captain_id=="urano" and step>=10:pages.append("· "+turnabout.log_line(step))
	if armada:pages.append("· 英吉利海峡目睹无敌舰队交锋，收存英格兰船图。" if step<12 or (step==12 and first_choice<0) else "· 船图与《请修海防疏》已呈送朝廷。")
	if field.route>=0:pages.append("· 南海测水，添注航程。" if g.captain_id=="ming" else "· 近岸遇断桨，救起小舟上的兄弟。")
	if field.delivered>=Fieldwork.GOAL:pages.append("· 已把十二箱货的两地收条贴进《海国见闻录》。")
	if malacca_invested:pages.append("· 长风出资修整马六甲西滩泊位。船户答应帮忙修船。")
	if g.captain_id=="ming" and step>=11:pages.append("· 航海士林致远加入长风商会。")
	if g.captain_id=="urano" and step>=13:pages.append("· 巴尔加斯立约认下《白羽船约》，牙买加船户邀浦野兄妹开坞安家。")
	for i in step:
		var s:Dictionary=BOOK.data[g.captain_id][i]
		if s.has("options"):
			pages.append("· "+str(s.results[int(choices[i])]))
	return pages
