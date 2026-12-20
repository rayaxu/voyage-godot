extends RefCounted
# Portrait, local trade, sprite sheet, and a line heard between market reports.
const CAST := {
	"闽浙":[[16,"市舶司书办","street_scribe","船引上写几张帆，便须几张。若是换过桅，先到衙里改了。"],[17,"牙人","street_broker","买杉料，先瞧断口。外头刷得再亮，也瞒不住心里那点朽。"],[18,"海船东主","street_shipowner","这阵风往东洋去正好。回程若误了风，可得多备几月口粮。"]],
	"东洋":[[6,"船匠","sakai_shipwright","拿锤柄在舷上轻叩几下。听，空得像破鼓的那一截，得换啦。"],[7,"布庄客商","nagasaki_clerk","隔海送来的棉布，包里总搁一纸乡信。递信可比卖布费脚程。"],[19,"船宿女将","sakai_innkeeper","船宿门前那盏灯，是给夜归的水手留的。莫吹熄了。"]],
	"南洋":[[8,"香料行主","street_spices","这篮丁香还带着潮气，再晒两日才好装船。"],[30,"引水人","street_pilot","瞧见水色转浅，赶紧唤我。这里的礁石只肯在退潮时露个头。"],[21,"渡船夫","street_ferry","过海峡的客人且坐一坐。等那阵白雨过去，便轮到咱们了。"]],
	"朝鲜":[[6,"船匠","street_wright","新船下水前，要先把木楔敲上一遍。少紧一枚，便得舀一路的水。"],[7,"布商","street_gat","我这细苎布是家里织的。客官，隔着一层布，望得见对岸那面旗么？"],[19,"客栈老板娘","street_hostess","灶上还温着一锅汤。那几个赶夜潮的，一进门准要喊饿。"]],
	"琉球":[[18,"通事","street_shipowner","这封信我得译两回。先给泉州来的船主念，再念给堺来的掌柜听。"],[6,"修船匠","street_wright","进那霸的船底常叫礁石刮伤。吃水深的，得等潮涨足了再进来。"],[19,"染坊女主人","street_island","这一缸蓝还浅。您明日来，我把布晾在门前，隔条街就能认出来。"]],
	"印度":[[22,"领港员","basra_host","来时顺风的船，归时却要等。你问我几时启碇？要问天上的云。"],[23,"织坊主人","safa","上好的细棉一匹能穿过指环。先生，可要亲手试试？"],[11,"船队管事","gulf_innkeeper","要寻西去的商队，请到岸边认那面蓝旗。"]],
	"非洲":[[10,"商栈东主","cayenne_innkeeper","你拿彩珠换货，得让人家先挑颜色。各处中意的都不一样。"],[24,"渔人","cayenne_guest","大船问水深，小舟看鱼群。咱们等的倒是同一阵潮。"],[25,"象牙行商","basra_lodger","别只问开价。运到海边来，路上还有许多脚夫要领工钱。"]],
	"近东":[[11,"驼队领队","basra_host","从内陆来的货，到了这里才换船。若要买，趁日头还没升高。"],[26,"香料商","istanbul_lodger","胡椒、肉桂一同装箱？到岸时，两样都串了味。"],[27,"染坊女主人","istanbul_server","晒场上那一排蓝布，明早就要过海了。"]],
	"西印度":[[15,"渔人","cayenne_host","风浪起来，先把小艇拖上沙滩。昨夜的潮水直涨到我家门口。"],[29,"编篓人","cayenne_innkeeper","果子别堆得太深，底下的压坏了，连篓子也得扔。"],[30,"木工","cayenne_guest","刚卸下来的木料别急着钉，搁上几日，才知道它往哪边弯。"]],
	"加州":[[31,"领桨人","cayenne_host","海雾起来莫追那点亮光。先停桨，听浅滩上浪头碎在哪一边。"],[29,"编篓人","cayenne_innkeeper","篓里的小贝壳是用来记数的。你还了几根桨，我就放几颗。"],[30,"修舟人","cayenne_guest","把船搁在沙上，等潮水退净，我来帮你找漏水的缝。"]],
	"欧洲":[[13,"码头工","sailor","听见钟响了么？下一班搬运工该来接手了。"],[12,"面包师","barcelona_server","长航的硬饼得烤两道。上船前掰开看，里面可不能留一点水汽。"],[28,"远来客商","merchant","我带了两地的价单。等船到了，那价钱怕是又换过几回了。"]]
}

static func region(p: int) -> String:
	if p in [94,95,97,130,135,136,137,140]:return "闽浙"
	if p in [98,99,131]:return "东洋"
	if p in [132,139]:return "朝鲜"
	if p==138:return "琉球"
	if p in [81,82,83,85,92]:return "印度"
	if p in [133,134,143,96] or p in range(84,94):return "南洋"
	if p==122:return "加州"
	if p in range(42,57):return "西印度"
	if p in range(59,72) or p==144:return "非洲"
	if p in range(72,81) or p in range(18,26) or p in [2,4,5,145]:return "近东"
	return "欧洲"

static func assign(npc: Dictionary, port: String, index: int) -> void:
	var ids:={"lisbon":0,"seville":1,"istanbul":2,"bordeaux":27,"panama":46,"pernambuco":52,"rio":53,"cayenne":56,"madeira":57,"massawa":74,"basra":76,"sakai":98,"nagasaki":99}
	var p:=int(ids.get(port,port.trim_prefix("port_").to_int()))
	var row:Array=CAST[region(p)][(p+index)%3]
	# Reserve principal faces for story roles, even if the party is ashore.
	assert(row[0] not in [2,3,4,5,9,14,20])
	npc.portrait="res://art/portraits_npc/resident_%02d.png"%row[0]
	npc.name=row[1]
	npc.walker=row[2]
	npc.dialog=row[3]
