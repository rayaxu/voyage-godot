extends RefCounted
## Optional investigations use the existing journal. Old saves need no new field.
const FILES={
	"warehouse":{
		"captain":"ming","port":130,"first":3,"last":10,"room":"nagasaki_market",
		"title":"福州 · 落空的约","hint":"船户失约。沿旧货栈的传票或卸货水门追查。",
		"options":["取两联仓票对印","潜入水门拓暗记"],
		"results":["仓票两联同号异印，货栈具结存案。南海三批船提早一回合备妥后两批。","水门暗记与假印同缺一角。南海先行粮船可借水门近道，每回合多行一格。"],
		"fame":[65,65],"kind":"trade","standing":[2,2],
		"lines":[
			["李美华","急","茶换了三道，约好来认船的老艄公连个人影也不见。"],
			["李光缙","趋","店家可还记得他订的哪张桌？"],
			["李美华","来","临河那张。你扶一扶那条短脚凳。"],
			["李寓西","交","垫脚的纸倒叠得齐整……是货栈的过秤票。"],
			["李美华","趋","他孙子一早来买了两盏茶，把钱压在这里就跑了。"],
			["李寓西","交","票上只剩半方朱印。得找着栈房那一联才知道是不是同一家。"],
			["李光缙","趋","若径直去问栈房，他们一听便猜得出是谁留的票。","quanzhou_pier"],
			["李寓西","来","我拿整月的水脚账去盘，他们领过几回钱，总能核出眉目。"],
			["李美华","来","走水路也行。趁更船换灯摸进水门，就能看见他们卸货的暗记。"],
			["李寓西","趋","再过半个时辰就闭栈了。光缙，往哪边走？"]
		],
		"after":[
			[["李寓西","交","掌柜核到第七笔，自己抱着账册出来了。你看这两联。","market"],
			 ["李光缙","趋","纸缝合得上，两半朱印却对不拢。有人换过印。"],
			 ["李美华","交","我带掌柜去具结。簿上只写栈号，别写那孩子的名。"]],
			[["李美华","趋","靠着水门别动。那人一走，立刻把纸按到门环下。","pier"],
			 ["李光缙","交","拓下来了。小半枚船印，左下缺了个角。"],
			 ["李寓西","急","落闸了！走旧水沟。回去我把这道水门也描进图里。"]]
		]
	},
	"petition":{
		"captain":"urano","port":131,"first":12,"last":13,"room":"sakai_shipyard",
		"title":"博多 · 重开船契案","hint":"携里斯本的见证抄件，从船行后门递状。兄妹仍可继续远航。",
		"options":["请撤父亲的连署","为受牵连的船户具保"],
		"results":["浦野父亲的连署被勘明为伪。原契归还家中，堺港免查，博多仍验契一小时。","船户获准取回船具。五家船户为兄妹联保，博多免查，堺港仍验契一小时。"],
		"fame":[70,95],"kind":"adventure","standing":[5,2],
		"lines":[
			["阿澄","急","哥，从后门进。门上还是那一块歪木牌。"],
			["浦野新八郎","来","小时候我们俩拿它当舵，父亲说掰断了扣我的饭钱赔。"],
			["阿澄","交","舅父把信藏在木牌后面。你听，这句是写给你的。"],
			["阿澄","来","“店里换了东家。若还认欠下的饭钱，回港便来听勘。”"],
			["奉行","来","你兄妹仍在追牒之上。可知今日登门递状，未必走得出这扇门？","sakai_manor"],
			["浦野新八郎","交","我明白。还请大人先看马六甲追回、经西洋公证的这份旧契抄件。"],
			["奉行","趋","西洋字我不认得。你父落印的日子，倒看得分明。"],
			["阿澄","交","那一日家父下葬已过四十九天。墓前的木牌还在。"],
			["浦野新八郎","来","伙计们连船带网都被扣了。指望那口饭过冬的人，不敢来。"],
			["奉行","趋","奉行所今日只重勘一款。要雪父名，还是要领回船具？"]
		],
		"after":[
			[["奉行","交","连署一款，朱笔勾去。你兄妹私出外海一节，仍候传。"],
			 ["阿澄","来","哥你摸摸这纸。父亲的名字底下终于什么也没压着。","sakai_shipyard"],
			 ["浦野新八郎","退","留给舅父。替我告诉他，那块木牌的饭钱下趟再还。"]],
			[["奉行","交","准船户凭具保状领物。契纸留船行，你兄妹的事未完。"],
			 ["阿澄","急","哥，你听！河里有橹声了。","sakai_shipyard"],
			 ["浦野新八郎","退","一、二……五条。父亲教我划船，就是跟着这几家的船尾。"]]
		]
	}
}

static func eligible(id:String,captain:String,step:int)->bool:
	if not FILES.has(id):return false
	var f:Dictionary=FILES[id]
	return captain==f.captain and step>=f.first and step<=f.last

static func offer(g)->Dictionary:
	for id:String in FILES:
		var f:Dictionary=FILES[id]
		if not eligible(id,g.captain_id,g.east.step) or g.east.meetings.has("visit/"+id):continue
		if g.current_port_id()!=f.port or g.east.ready(g) or not g._port_interaction_available():continue
		var s:=f.duplicate(true)
		s.id=id
		if id=="petition":
			s.lines.insert(6,["阿澄","交","福州的原账在李先生手里。这是他的亲笔收条，请大人过目。" if g.east.choices[2]=="0" else "福州那本原账一直在我手里，请大人对一对船契的裁口。"])
		else:
			s.lines.insert(2,["李光缙","来","美华救起的船户还在等他。" if g.east.choices[1]=="0" else "我救起的船户还在等他。"])
		return s
	return {}

static func followup(s:Dictionary,key:String,meetings:Dictionary)->void:
	if key=="urano13" and not s.get("raised",false) and meetings.has("visit/petition"):
		s.lines[3][2]="舅父说父亲的旧契收好了，船行门口那块木牌还等我回去修。" if meetings["visit/petition"]==0 else "那五家船户又出海了。舅父说今年打的头一网还给我们留了两尾。"
