extends RefCounted

const COURT := preload("res://court.gd")
const Inquiries=preload("res://east_inquiries.gd")
const RECORDS := {
	"joao": {
		"port":99,"visitors":["ming","urano"],"room":"lantern","title":"长崎夜雨",
		"hint":"长崎的雨还没停。洛克说，他见过那块新补的船板。",
		"lines":[
			["洛克","举","少爷，看灯下这张拓样。右舷第三块板是我们昨天补的，这排钉眼我认得。"],
			["约翰","趋","这么说，另一艘用的是假船印。李先生，你那份清册上登了两艘吗？"],
			["李光缙","交","清册上只登了一艘。外面的船上还有等着靠岸的人，先接他们上堤。"],
			["浦野新八郎","来","那面旗本是阿澄缝给我的。船上的人若怕报姓名，我去划船接。他们认得我。"],
			["约翰","趋","船板我认得，码头簿上也能替你们签字作保。先把船民的名字找回来。"],
		],
		"reply":["李光缙","交","舱里的人都上岸了。船印拓片和你记下的钉眼，一份留在长崎，一份我带去问收货人。"],
		"options":["抄下钉眼和船印","替获救船民捎信"],
		"results":["洛克在两张拓片上标明右舷钉眼，船民各自认领行李。","一封报平安的短笺送交过港船主，由他们转往泉州。"],
		"fame":[60,35],"kind":"adventure","standing":[2,4]
	},
	"ali": {
		"port":98,"visitors":["ming"],"room":"sakai_shipyard","title":"堺港的重票",
		"hint":"李寓西带来两张从同一银号兑过的票。",
		"lines":[
			["李寓西","来","两张回执都写着兑讫，银号、担保人和收货押印分毫不差，可这船明明只卸过一次货。"],
			["阿里","交","先把银号的底联找出来。白银过秤，少半分都要入账，哪会白白全额兑付两回？"],
			["李寓西","急","底联上的卸货港竟写着博多！有人冒用了我们寄存银两的船号。"],
			["阿里","趋","按实际靠泊的港口换张新运单。肯摊开收货簿给你查的船行，才值得跑这趟返程。"],
		],
		"reply":["阿里","交","银号和卸货仓号我都记在同一页了，带回去对原账。旧票原样退给货主。"],
		"options":["把仓号交给受托货行","给两地银号各留一份副本"],
		"results":["新回单按博多实卸的一船货入账。","两地银号用底联核掉了重复兑付的旧票。"],
		"fame":[70,40],"kind":"trade","standing":[2,4]
	},
	"pietro": {
		"port":9,"visitors":["ming"],"room":"manor","title":"比萨的拼图",
		"hint":"有人把写着「黄金」的海图送进了比萨的收藏家宅邸。",
		"lines":[
			["皮耶特罗","交","你看，两处铅坠描线压在同一笔上。这张图是拿几段水文记录拼出来的。"],
			["李光缙","来","我原以为图角那串数字是造船年份，细看之下，竟标的是水深？"],
			["皮耶特罗","趋","半年前，有个水手带着同样一段图找过我。请他认认那片落潮石滩，收藏家才知道哪一纸该退回。"],
			["李光缙","交","我只带走测深副本。至于这番发现，请收藏家照旧署你的名字。"],
		],
		"reply":["皮耶特罗","退","那水手明早也来。只要他肯指出测深的位置，那条航线你尽管带回去。"],
		"options":["请水手口述测深来历","给收藏家补送勘误"],
		"results":["水手亲指了拼图中真正经过的航段。","收藏家的收录册补记了误标的两处水文。"],
		"fame":[75,50],"kind":"adventure","standing":[3,2]
	},
	"ernst": {
		"port":33,"visitors":["ming","urano"],"room":"guild","title":"阿姆斯特丹的第二张图",
		"hint":"少了一处泊点，同一张图的航路就会差上半日。",
		"lines":[
			["恩斯特","交","两张图一叠，水道合得上，风向却不同。你们把落潮时露出的礁石画成岸线了。"],
			["李光缙","来","难怪抄图的人说里面没有泊位。他来时正值逆风，没能转进水湾。"],
			["阿澄","交","在原图旁添张潮表吧。我得知道哪边还能补水，总不能只写「东岸」两个字。"],
			["恩斯特","趋","刮南风就贴着礁外下锚。每条船都抄一份，图上把两次测量的日期留全。"],
		],
		"reply":["恩斯特","交","这是按第二次测量补上的泊点。交给船头领路的人用，可别压在箱底。"],
		"options":["抄成带潮表的副图","核订绘图日期并归档"],
		"results":["航图添上了避风泊点和两种潮位的水深。","两次测量分别注明来历，后过此岸的船可查旧记录。"],
		"fame":[85,60],"kind":"adventure","standing":[3,2]
	},
	"catalina": {
		"port":1,"visitors":["ming","urano"],"room":"guild","title":"塞维利亚的同名船",
		"hint":"一张通缉抄件被塞进公会的船契柜。",
		"lines":[
			["阿澄","急","通缉抄件写的是我哥哥的船。船名对，桅数不对。"],
			["卡特琳娜","交","这图上的后桅画得比主桅还粗。画图的人分明见过另一艘船，随手就填了你们的名字。"],
			["浦野新八郎","来","船契正本就在这里。万一官府派人来查，要不要交出去？"],
			["卡特琳娜","趋","先收好。什么时候拿出来对质，由你们自己定。来查档的只给看抄件，谁也不许拆你们的印。"],
		],
		"reply":["卡特琳娜","交","回来取原契就报桅数。若人不在港，就凭盖过两家印的存根去问。"],
		"options":["封存正本并记下见证人","另留同名船的辨认记录"],
		"results":["公会留下一张存根，两名见证人签押证明封口未拆。","通缉抄件注明桅数存疑，原始船契仍由船主持有。"],
		"fame":[40,55],"kind":"trade","standing":[4,3]
	},
	"otto": {
		"port":29,"visitors":["ming"],"room":"guild","title":"伦敦的两道签押",
		"hint":"一位远道来的提督带了两份盖印的扣船文书。",
		"lines":[
			["李光缙","来","签印并无二致，第二份却连扣留的中立商船都列上了。"],
			["奥托","交","第一份是护航许可。第二份被人擅自添了扣船条款，连登记号都没有。"],
			["李光缙","急","若外海真有舰队候着，这份文书该给谁看？"],
			["奥托","趋","交给中立船东，由他们自己定何时出港。我可以替他们查船、排航次，但可不会替你宣布开战。"],
		],
		"reply":["奥托","交","按商船名册核对过了。出港次序写在背面，船东们都认了这份副本。"],
		"options":["给中立船东登记护航名单","把两次签发记录送交审查"],
		"results":["名单由船主分别确认，船队依约错开出发时刻。","两次签押送交公会核验，扣船抄件添了一行异议。"],
		"fame":[55,40],"kind":"trade","standing":[4,3]
	}
}


static func entry(game) -> Dictionary:
	if not game.merchant_board.active() or not game._ship or game.is_at_sea():
		return {}
	var special:=Inquiries.offer(game)
	if not special.is_empty():return special
	for id in RECORDS:
		var record: Dictionary=RECORDS[id]
		var playing_original: bool=game.captain_id==id
		if not playing_original and game.captain_id not in record.visitors:continue
		# A logbook visit cannot reveal the false ship or the writ in advance.
		if not playing_original and id=="joao" and game.east.step<4:continue
		if game.captain_id=="urano" and id=="catalina" and game.east.step<5:continue
		if game.current_port_id()!=record.port:continue
		var key:="visit/"+str(id)
		if game.east.meetings.has(key) or not game._port_interaction_available():return {}
		if playing_original and not _original_ready(game,id):return {}
		var scene:=record.duplicate(true)
		scene.id=id
		if not playing_original:
			if id=="ernst":_atlas_visit(scene,game)
			scene.lines.append(scene.reply)
		return scene
	return {}


static func _atlas_visit(scene:Dictionary,game)->void:
	var ming:bool=game.captain_id=="ming"
	var leaf:=8 if ming else 11
	var name:="李光缙" if ming else "浦野新八郎"
	var prior:bool=game.east.step>leaf
	var greeting:="我正要去里斯本。能先请您看一眼这两页图吗？"
	var answer:="墨迹还没干，怎么把沙嘴和泊地涂成了一色？"
	if prior:
		greeting="自从里斯本一别，我就等着有人来挑这张图的错。"
		var first:bool=game.east.choices[leaf]=="0"
		if ming:
			answer="古里那道候潮湾，先生画的墨圈我还认得。" if first else "给古里渔舟刻的那张浅道图，铜版可还在？"
		else:
			answer="我替你留着三道桨号的空位。" if first else "我和阿澄沿路记着各港的水源。"
	scene.lines=[
		["恩斯特","来",greeting],[name,"趋",answer],
		["李寓西" if ming else "阿澄","交","两张图，两个日子。若再添上潮水时辰，船主就不必赌运气了。"],
		["恩斯特","交","好。墨卡托要一份留底，过港的船也在等。先抄哪一份？"]]
	scene.reply=[name,"来","给船上的要耐水，送去归档的要留着每一处改笔。"]

static func history(game) -> Array[Dictionary]:
	var visits: Array[Dictionary]=[]
	var all:=RECORDS.merged(Inquiries.FILES)
	for id in all:
		var decision: Variant=game.east.meetings.get("visit/"+str(id),-1)
		if not (decision is int or decision is float) or (decision != 0 and decision != 1):continue
		var record: Dictionary=all[id]
		visits.append({"title":record.title,"result":record.results[int(decision)]})
	return visits


static func _original_ready(game,id:String) -> bool:
	match id:
		"joao":return game.nagasaki.stage == game.Nagasaki.COMPLETE
		"ali":return game.ali.stage >= game.Ali.REPAY_VENICE
		"pietro":return game.pietro.stage >= game.Pietro.MEDAL_OFFER
		"ernst":return game.ernst.stage >= game.Ernst.SURVEYING
		"catalina":return game.campaign.stage >= game.Catalina.WARRANT
		"otto":return game.otto.stage >= game.Otto.ROYAL_ORDER
	return false


static func complete(game,id:String,choice:int) -> String:
	if choice not in [0,1]:return ""
	var scene:=entry(game)
	if scene.get("id","")!=id:return ""
	game.east.meetings["visit/"+id]=choice
	var amount:=int(scene.fame[choice])
	var awarded:int
	if scene.kind=="trade":
		awarded=game.economy.grant_trade_fame(amount)
	else:
		awarded=mini(amount,50000-int(game.adventure_fame))
		game.chart.fame+=awarded
	var favor_nation:=COURT.MING
	if Inquiries.FILES.has(id):
		favor_nation=int(game.CAPTAIN_NATIONS[game.captain_id])
	elif game.captain_id in scene.visitors:
		favor_nation=int(game.CAPTAIN_NATIONS[id])
	elif id=="catalina":
		favor_nation=COURT.JAPAN
	var favor:int=game.diplomacy.adjust_merchant_standing(favor_nation,int(scene.standing[choice]))
	var receipt:String=scene.results[choice]
	if awarded>0:receipt+="　%s声望 +%d。"%["贸易" if scene.kind=="trade" else "冒险",awarded]
	if favor>0:receipt+="　%s好感 +%d。"%[COURT.country_name(favor_nation),favor]
	return receipt
