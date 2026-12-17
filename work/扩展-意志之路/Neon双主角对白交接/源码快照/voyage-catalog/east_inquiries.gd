extends RefCounted
## Optional investigations use the existing journal. Old saves need no new field.
const FILES={
	"warehouse":{
		"captain":"ming","port":130,"first":4,"last":12,"room":"nagasaki_market",
		"title":"福州 · 落空的约","hint":"船户失约。沿旧货栈的传票或卸货水门追查。",
		"options":["取两联仓票对印","潜入水门拓暗记"],
		"results":["仓票两联同号异印，货栈具结存案。古里三批船提早一回合备妥后两批。","水门暗记与假印同缺一角。古里先行粮船可借水门近道，每回合多行一格。"],
		"fame":[65,65],"kind":"trade","standing":[2,2],
		"lines":[
			["李美华","急","茶换了三回。约好来认船的老艄公，连影子也不见。"],
			["李光缙","趋","店家可还记得他订的哪张桌？"],
			["李美华","来","临河的。你扶一扶那张短脚凳子。"],
			["李寓西","交","垫脚的纸倒叠得齐整……是货栈的过秤票。"],
			["李光缙","来","故意留下来的？"],
			["李美华","趋","早上他孙儿来过。买两盏茶，把钱压在这里就跑了。"],
			["李寓西","交","票上半方朱印。找着栈房存的另一联，才知是不是一家。"],
			["李光缙","趋","问栈房，一开口便能猜到是谁给的票。","quanzhou_pier"],
			["李寓西","来","我拿整月的水脚账去盘。他们领过几回钱，总有笔数。"],
			["李美华","来","若从河走，趁更船换灯，钻进水门，便看得见卸货的暗记。"],
			["李光缙","交","那老艄公不来，想是有难处。从此别去他门口守了。"],
			["李寓西","趋","还有半个时辰闭栈。你领我往哪头走？"]
		],
		"after":[
			[["李寓西","交","掌柜算到第七笔，自己抱账出来了。瞧这两联。","market"],
			 ["李光缙","趋","纸缝合得上，朱印却各缺半边。有人换过印。"],
			 ["李美华","交","我带掌柜去具结。簿上只写栈号，别写那孩子的名。"]],
			[["李美华","趋","靠着水门等。那人一走，先把纸按到门环下。","pier"],
			 ["李光缙","交","拓下来了。小半枚船印，左下缺了个角。"],
			 ["李寓西","急","落闸了！走旧水沟。回去我把这道水门也描进图里。"]]
		]
	},
	"petition":{
		"captain":"urano","port":131,"first":11,"last":14,"room":"sakai_shipyard",
		"title":"博多 · 重开船契案","hint":"携里斯本的见证抄件，从船行后门递状。兄妹仍可继续远航。",
		"options":["请撤父亲的连署","为受牵连的船户具保"],
		"results":["浦野父亲的连署被勘明为伪。原契归还家中，堺港免查，博多仍验契一小时。","船户获准取回船具。五家船户为兄妹联保，博多免查，堺港仍验契一小时。"],
		"fame":[70,95],"kind":"adventure","standing":[5,2],
		"lines":[
			["阿澄","急","哥，从后门进。门上还是那一块歪木牌。"],
			["浦野新八郎","来","小时候咱俩拿它当舵，爹说掰断了拿我的饭钱赔。"],
			["阿澄","交","舅父的信藏在木牌后面。你听，信上有句话给你。"],
			["阿澄","来","“店里换了东家。若还认欠下的饭钱，今日来听勘。”"],
			["浦野新八郎","趋","那他知道我们回来了。船别系死，留个人看潮。"],
			["奉行","来","你兄妹尚在追牒之上。可知堂下递状，出门未必自由？","sakai_manor"],
			["浦野新八郎","交","小人晓得。先请看西洋来的这份抄件。"],
			["奉行","趋","字我不认得。你父落印的日子，倒看得分明。"],
			["阿澄","交","那一日家父下葬已过四十九天。墓前的木牌还在。"],
			["奉行","来","当日船上的伙计，怎没人早来辨认？"],
			["浦野新八郎","来","连船带网都叫扣了。靠那口饭过冬的人，不敢来。"],
			["奉行","趋","本堂今日只重勘一款。要雪父名，还是要领回船具？"]
		],
		"after":[
			[["奉行","交","连署一款，朱笔勾去。你兄妹私出外海一节，仍候传。"],
			 ["阿澄","来","你摸摸这纸，哥。爹的名字底下，终于什么也没压着。","sakai_shipyard"],
			 ["浦野新八郎","退","留给舅父。替我告诉他，那块木牌的饭钱，下趟再还。"]],
			[["奉行","交","准船户凭具保状领物。契纸留船行，你兄妹的事未完。"],
			 ["阿澄","急","哥，你听！河里有橹声了。","sakai_shipyard"],
			 ["浦野新八郎","退","一、二……五条。爹教我划船，就是跟着这几家的船尾。"]]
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
			s.lines.insert(7,["阿澄","交","福州的原账在李先生手里。他的亲笔收条也在这里。" if g.east.choices[2]=="0" else "福州那本原账一直在我手里。请对一对船契的裁口。"])
		else:
			s.lines.insert(2,["李光缙","来","封船的条子还在。船可以等，人不能押着问。" if g.east.choices[3]=="0" else "船已放行，咱们剩下的只有抄本。别惊动岸上的人。"])
		return s
	return {}

static func followup(s:Dictionary,key:String,meetings:Dictionary)->void:
	if key=="ming12" and meetings.has("visit/warehouse"):
		if s.has("alt_faces"):
			for i in s.alt_faces.size():
				if int(s.alt_faces[i])>=4:s.alt_faces[i]=int(s.alt_faces[i])+1
		s.lines.insert(4,["李光缙","交","福州有两联同号仓票，正好对印。掌柜愿具结作证。" if meetings["visit/warehouse"]==0 else "这是福州水门的拓片。将这缺角同印痕叠起来看看。"])
	if key=="urano14" and meetings.has("visit/petition"):
		s.lines[3][2]="爹的旧契收到了。舅父说，船行门口的木牌，还等我去修。" if meetings["visit/petition"]==0 else "那五家船户又出海了。舅父说，今年的头一网，给咱们留了两尾。"
